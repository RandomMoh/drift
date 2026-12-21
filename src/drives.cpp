#include "drives.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QFileInfo>
#include <QLocale>
#include <QProcess>
#include <QStorageInfo>

namespace {

const QString kService = QStringLiteral("org.freedesktop.UDisks2");
const QString kBlock = QStringLiteral("org.freedesktop.UDisks2.Block");
const QString kFilesystem = QStringLiteral("org.freedesktop.UDisks2.Filesystem");
const QString kLoop = QStringLiteral("org.freedesktop.UDisks2.Loop");

QString gvfsLabel(const QString &dirName) {
    // e.g. "sftp:host=server.local,user=moh" -> "server.local (sftp)"
    const qsizetype colon = dirName.indexOf(':');
    if (colon <= 0)
        return dirName;
    const QString scheme = dirName.left(colon);
    const QString rest = dirName.mid(colon + 1);
    QString host, share;
    for (const QString &part : rest.split(',', Qt::SkipEmptyParts)) {
        if (part.startsWith(QLatin1String("host=")))
            host = part.mid(5);
        else if (part.startsWith(QLatin1String("share=")))
            share = part.mid(6);
    }
    if (!host.isEmpty() && !share.isEmpty())
        return QStringLiteral("%1/%2 (%3)").arg(host, share, scheme);
    if (!host.isEmpty())
        return QStringLiteral("%1 (%2)").arg(host, scheme);
    return dirName;
}

} // namespace

Drives::Drives(bool useSystemBus, QObject *parent) : QAbstractListModel(parent), m_bus(useSystemBus) {
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(300);
    connect(&m_debounce, &QTimer::timeout, this, &Drives::refresh);
    if (!m_bus)
        return;

    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (!runtime.isEmpty()) {
        m_gvfsDir = runtime + QStringLiteral("/gvfs");
        if (QFileInfo(m_gvfsDir).isDir())
            m_gvfsWatcher.addPath(m_gvfsDir);
        connect(&m_gvfsWatcher, &QFileSystemWatcher::directoryChanged, this, &Drives::refreshNetwork);
    }

    qDBusRegisterMetaType<InterfaceMap>();
    qDBusRegisterMetaType<ObjectMap>();
    auto bus = QDBusConnection::systemBus();
    // A drive coming or going, or changing what is mounted on it.
    bus.connect(kService, QStringLiteral("/org/freedesktop/UDisks2"), QStringLiteral("org.freedesktop.DBus.ObjectManager"),
                QStringLiteral("InterfacesAdded"), this, SLOT(onBusSignal(QDBusMessage)));
    bus.connect(kService, QStringLiteral("/org/freedesktop/UDisks2"), QStringLiteral("org.freedesktop.DBus.ObjectManager"),
                QStringLiteral("InterfacesRemoved"), this, SLOT(onBusSignal(QDBusMessage)));
    bus.connect(kService, QString(), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), this,
                SLOT(onBusSignal(QDBusMessage)));
    refresh();
}

QHash<int, QByteArray> Drives::roleNames() const {
    return {{NameRole, "name"},       {DeviceRole, "device"},   {SizeTextRole, "sizeText"}, {FreeTextRole, "freeText"},
            {MountedRole, "mounted"}, {MountPathRole, "mountPath"}, {FsTypeRole, "fsType"}, {UsedRole, "used"},
            {BusyRole, "busy"}};
}

QVariant Drives::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() >= m_volumes.size())
        return {};
    const Volume &v = m_volumes.at(index.row());
    switch (role) {
    case NameRole: return v.name;
    case DeviceRole: return v.device;
    case SizeTextRole: return QLocale().formattedDataSize(v.size, 1, QLocale::DataSizeSIFormat);
    case FreeTextRole:
        return (v.mountPath.isEmpty() || v.freeBytes < 0)
                   ? QString()
                   : QLocale().formattedDataSize(v.freeBytes, 1, QLocale::DataSizeSIFormat);
    case MountedRole: return !v.mountPath.isEmpty();
    case MountPathRole: return v.mountPath;
    case FsTypeRole: return v.fsType;
    case UsedRole:
        if (v.mountPath.isEmpty() || v.totalBytes <= 0 || v.freeBytes < 0)
            return -1.0;
        return 1.0 - double(v.freeBytes) / double(v.totalBytes);
    case BusyRole: return v.busy;
    }
    return {};
}

bool Drives::isSystemMount(const QString &root) {
    // Where the system itself lives: a volume mounted here is the computer,
    // not a drive to browse.
    static const QStringList roots{"/", "/boot", "/efi", "/home", "/var", "/usr", "/opt", "/srv", "/root", "/tmp", "/nix", "/snap", "/swap"};
    return roots.contains(root)
           || std::any_of(roots.begin() + 1, roots.end(), [&](const QString &r) { return root.startsWith(r + '/'); })
           || root.startsWith("/.");
}

QList<Drives::Volume> Drives::parse(const ObjectMap &objects, const QHash<QString, QStringList> &mountsByDevice) {
    QList<Volume> volumes;
    for (auto it = objects.begin(); it != objects.end(); ++it) {
        const InterfaceMap &interfaces = it.value();
        if (!interfaces.contains(kFilesystem) || !interfaces.contains(kBlock) || interfaces.contains(kLoop))
            continue;
        const QVariantMap block = interfaces.value(kBlock);
        if (block.value("HintIgnore").toBool() || block.value("IdUsage").toString() != "filesystem")
            continue;
        const qint64 size = block.value("Size").toLongLong();
        if (size <= 0)
            continue;

        Volume v;
        v.object = it.key().path();
        v.device = QString::fromUtf8(block.value("Device").toByteArray()).section(QChar(0), 0, 0);
        if (v.device.isEmpty())
            v.device = "/dev/" + v.object.section('/', -1);
        v.size = size;
        v.fsType = block.value("IdType").toString();
        QStringList mounts = mountsByDevice.value(v.device);
        if (std::any_of(mounts.begin(), mounts.end(), isSystemMount))
            continue;
        std::sort(mounts.begin(), mounts.end(), [](const QString &a, const QString &b) { return a.size() < b.size(); });
        v.mountPath = mounts.value(0);
        const QString label = block.value("IdLabel").toString();
        v.name = label.isEmpty() ? tr("%1 Volume").arg(QLocale().formattedDataSize(size, 1, QLocale::DataSizeSIFormat)) : label;
        volumes << v;
    }
    std::sort(volumes.begin(), volumes.end(), [](const Volume &a, const Volume &b) { return a.device < b.device; });
    return volumes;
}

QVariantList Drives::parseGvfsDir(const QString &gvfsDir) {
    QVariantList list;
    if (gvfsDir.isEmpty() || !QFileInfo(gvfsDir).isDir())
        return list;
    const auto entries = QDir(gvfsDir).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
    for (const QFileInfo &fi : entries) {
        list << QVariantMap{
            {QStringLiteral("name"), gvfsLabel(fi.fileName())},
            {QStringLiteral("path"), fi.filePath()},
        };
    }
    return list;
}

void Drives::refreshNetwork() {
    const QVariantList next = parseGvfsDir(m_gvfsDir);
    if (next != m_networkMounts) {
        m_networkMounts = next;
        emit networkMountsChanged();
    }
}

void Drives::refresh() {
    refreshNetwork();
    if (!m_bus || !QDBusConnection::systemBus().isConnected())
        return;
    auto message = QDBusMessage::createMethodCall(kService, QStringLiteral("/org/freedesktop/UDisks2"),
                                                  QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("GetManagedObjects"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<ObjectMap> reply = *w;
        if (reply.isError())
            return;
        QHash<QString, QStringList> mounts;
        QHash<QString, QPair<qint64, qint64>> spaceByMount;
        for (const QStorageInfo &info : QStorageInfo::mountedVolumes()) {
            const QString device = QString::fromUtf8(info.device());
            const QString real = QFileInfo(device).canonicalFilePath();
            mounts[real.isEmpty() ? device : real] << info.rootPath();
            if (info.isValid())
                spaceByMount.insert(info.rootPath(), {info.bytesAvailable(), info.bytesTotal()});
        }
        QList<Volume> next = parse(reply.value(), mounts);
        for (Volume &v : next) {
            const int old = rowOf(v.object);
            v.busy = old >= 0 && m_volumes.at(old).busy;
            if (!v.mountPath.isEmpty()) {
                const auto it = spaceByMount.constFind(v.mountPath);
                if (it != spaceByMount.constEnd()) {
                    v.freeBytes = it.value().first;
                    v.totalBytes = it.value().second;
                }
            }
        }
        setVolumes(next);
    });
}

void Drives::setVolumes(const QList<Volume> &volumes) {
    const int before = m_volumes.size();
    bool sameTopology = (before == volumes.size());
    for (int i = 0; sameTopology && i < before; ++i) {
        if (m_volumes.at(i).object != volumes.at(i).object)
            sameTopology = false;
    }
    if (sameTopology) {
        m_volumes = volumes;
        if (before > 0)
            emit dataChanged(index(0), index(before - 1));
        return;
    }
    beginResetModel();
    m_volumes = volumes;
    endResetModel();
    if (before != m_volumes.size())
        emit countChanged();
}

QVariantList Drives::mountedDrives() const {
    QVariantList list;
    for (const Volume &v : m_volumes) {
        if (!v.mountPath.isEmpty()) {
            list << QVariantMap{
                {QStringLiteral("name"), v.name},
                {QStringLiteral("path"), v.mountPath},
            };
        }
    }
    return list;
}

int Drives::rowOf(const QString &object) const {
    for (int i = 0; i < m_volumes.size(); ++i)
        if (m_volumes.at(i).object == object)
            return i;
    return -1;
}

void Drives::setBusy(const QString &object, bool busy) {
    const int row = rowOf(object);
    if (row < 0)
        return;
    m_volumes[row].busy = busy;
    emit dataChanged(index(row), index(row), {BusyRole});
}

void Drives::open(int row) {
    if (row < 0 || row >= m_volumes.size() || m_volumes.at(row).busy)
        return;
    const Volume v = m_volumes.at(row);
    if (!v.mountPath.isEmpty()) {
        emit opened(v.mountPath);
        return;
    }
    setBusy(v.object, true);
    auto message = QDBusMessage::createMethodCall(kService, v.object, kFilesystem, QStringLiteral("Mount"));
    message << QVariantMap();
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(message, 300000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, object = v.object](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QString> reply = *w;
        setBusy(object, false);
        if (reply.isError())
            emit failed(reply.error().message());
        else
            emit opened(reply.value());
        refresh();
    });
}

void Drives::unmount(int row) {
    if (row < 0 || row >= m_volumes.size() || m_volumes.at(row).busy || m_volumes.at(row).mountPath.isEmpty())
        return;
    const Volume v = m_volumes.at(row);
    setBusy(v.object, true);
    auto message = QDBusMessage::createMethodCall(kService, v.object, kFilesystem, QStringLiteral("Unmount"));
    message << QVariantMap();
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(message, 300000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, object = v.object, mountPath = v.mountPath](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<> reply = *w;
        setBusy(object, false);
        if (reply.isError())
            emit failed(reply.error().message());
        else
            emit unmounted(mountPath);
        refresh();
    });
}

void Drives::unmountNetwork(const QString &mountPath) {
    if (mountPath.isEmpty())
        return;
    auto *proc = new QProcess(this);
    connect(proc, &QProcess::finished, this, [this, proc, mountPath](int code) {
        if (code != 0)
            emit failed(tr("Couldn't unmount %1.").arg(QFileInfo(mountPath).fileName()));
        else
            emit unmounted(mountPath);
        proc->deleteLater();
        refreshNetwork();
    });
    proc->start(QStringLiteral("gio"), {QStringLiteral("mount"), QStringLiteral("-u"), mountPath});
}

void Drives::onBusSignal(const QDBusMessage &message) {
    if (message.member() == QLatin1String("PropertiesChanged")) {
        const QString interface = message.arguments().value(0).toString();
        if (!interface.endsWith(".Filesystem") && !interface.endsWith(".Block") && !interface.endsWith(".Partition"))
            return;
    }
    m_debounce.start();
}

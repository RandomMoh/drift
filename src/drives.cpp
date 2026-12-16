#include "drives.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QFileInfo>
#include <QLocale>
#include <QStorageInfo>

namespace {

const QString kService = QStringLiteral("org.freedesktop.UDisks2");
const QString kBlock = QStringLiteral("org.freedesktop.UDisks2.Block");
const QString kFilesystem = QStringLiteral("org.freedesktop.UDisks2.Filesystem");
const QString kLoop = QStringLiteral("org.freedesktop.UDisks2.Loop");

} // namespace

Drives::Drives(bool useSystemBus, QObject *parent) : QAbstractListModel(parent), m_bus(useSystemBus) {
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(300);
    connect(&m_debounce, &QTimer::timeout, this, &Drives::refresh);
    if (!m_bus)
        return;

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
    case FreeTextRole: {
        if (v.mountPath.isEmpty())
            return QString();
        const QStorageInfo info(v.mountPath);
        return QLocale().formattedDataSize(info.bytesAvailable(), 1, QLocale::DataSizeSIFormat);
    }
    case MountedRole: return !v.mountPath.isEmpty();
    case MountPathRole: return v.mountPath;
    case FsTypeRole: return v.fsType;
    case UsedRole: {
        if (v.mountPath.isEmpty())
            return -1.0;
        const QStorageInfo info(v.mountPath);
        return info.bytesTotal() > 0 ? 1.0 - double(info.bytesAvailable()) / double(info.bytesTotal()) : -1.0;
    }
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
        // The device node, as UDisks2 gives it (a NUL-terminated byte array). Its
        // object path escapes characters, so dm-0 is spelled dm_2d0 there.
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

void Drives::refresh() {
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
        for (const QStorageInfo &info : QStorageInfo::mountedVolumes()) {
            // /dev/mapper/name and /dev/dm-0 are one device: compare the real node.
            const QString device = QString::fromUtf8(info.device());
            const QString real = QFileInfo(device).canonicalFilePath();
            mounts[real.isEmpty() ? device : real] << info.rootPath();
        }
        QList<Volume> next = parse(reply.value(), mounts);
        // A volume being mounted keeps its busy mark through the refresh.
        for (Volume &v : next) {
            const int old = rowOf(v.object);
            v.busy = old >= 0 && m_volumes.at(old).busy;
        }
        setVolumes(next);
    });
}

void Drives::setVolumes(const QList<Volume> &volumes) {
    const int before = m_volumes.size();
    beginResetModel();
    m_volumes = volumes;
    endResetModel();
    if (before != m_volumes.size())
        emit countChanged();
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
    // The password prompt can take a while: wait up to five minutes for it.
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
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, object = v.object](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<> reply = *w;
        setBusy(object, false);
        if (reply.isError())
            emit failed(reply.error().message());
        refresh();
    });
}

void Drives::onBusSignal(const QDBusMessage &message) {
    // Properties change all the time (temperatures, statistics); only a
    // volume's own interfaces matter.
    if (message.member() == QLatin1String("PropertiesChanged")) {
        const QString interface = message.arguments().value(0).toString();
        if (!interface.endsWith(".Filesystem") && !interface.endsWith(".Block") && !interface.endsWith(".Partition"))
            return;
    }
    m_debounce.start();
}

#include "backend.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDesktopServices>
#include <QDir>
#include <QEventLoopLocker>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QGuiApplication>
#include <QLocale>
#include <QMimeData>
#include <QMimeDatabase>
#include <QProcess>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QUrl>
#include <QtConcurrent>

#include "fileops.h"

namespace {

const QString kGnomeCopied = QStringLiteral("x-special/gnome-copied-files");

} // namespace

Backend::Backend(const QString &settingsFile, const QString &startPath, bool useSystemBus, QObject *parent)
    : QObject(parent), m_drives(useSystemBus) {
    m_settings.reset(settingsFile.isEmpty() ? new QSettings("drift", "drift") : new QSettings(settingsFile, QSettings::IniFormat));
    m_viewMode = m_settings->value("viewMode", 0).toInt();
    m_model.setShowHidden(m_settings->value("showHidden", false).toBool());
    m_model.setSort(m_settings->value("sortColumn", 0).toInt(), m_settings->value("sortDescending", false).toBool());
    connect(&m_model, &FolderModel::showHiddenChanged, this, [this] { m_settings->setValue("showHidden", m_model.showHidden()); });
    connect(&m_model, &FolderModel::sortChanged, this, [this] {
        m_settings->setValue("sortColumn", m_model.sortColumn());
        m_settings->setValue("sortDescending", m_model.sortDescending());
    });
    connect(&m_model, &FolderModel::countChanged, this, &Backend::refreshFree);

    m_noticeTimer.setSingleShot(true);
    connect(&m_noticeTimer, &QTimer::timeout, this, [this] {
        m_notice.clear();
        emit noticeChanged();
    });
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, &Backend::clipboardChanged);

    // Opening a drive from the sidebar mounts it first, then goes there.
    connect(&m_drives, &Drives::opened, this, &Backend::goTo);
    connect(&m_drives, &Drives::failed, this, [this](const QString &message) { notify(message, true); });

    const QString start = normalized(startPath.isEmpty() ? QDir::homePath() : startPath);
    navigate(QFileInfo(start).isDir() ? start : QDir::homePath());
    m_history = {m_path};
    m_index = 0;
}

QString Backend::normalized(const QString &input) const {
    QString p = input.trimmed();
    if (p.startsWith("file://"))
        p = QUrl(p).toLocalFile();
    if (p == "~" || p.startsWith("~/"))
        p = QDir::homePath() + p.mid(1);
    if (QDir::isRelativePath(p))
        p = QDir(m_path.isEmpty() ? QDir::homePath() : m_path).absoluteFilePath(p);
    return QDir::cleanPath(p);
}

void Backend::navigate(const QString &path) {
    m_path = path;
    m_model.load(path);
    refreshFree();
    emit pathChanged();
}

void Backend::goTo(const QString &where) {
    const QString p = normalized(where);
    const QFileInfo info(p);
    if (!info.exists()) {
        notify(tr("%1 doesn't exist.").arg(p), true);
        return;
    }
    if (!info.isDir()) {
        if (!QDesktopServices::openUrl(QUrl::fromLocalFile(p)))
            notify(tr("Nothing here can open %1.").arg(info.fileName()), true);
        return;
    }
    if (p == m_path) {
        m_model.reload();
        return;
    }
    m_history = m_history.mid(0, m_index + 1);
    m_history << p;
    if (m_history.size() > 200)
        m_history.removeFirst();
    m_index = m_history.size() - 1;
    navigate(p);
    emit historyChanged();
}

void Backend::back() {
    if (!canGoBack())
        return;
    --m_index;
    navigate(m_history.at(m_index));
    emit historyChanged();
}

void Backend::forward() {
    if (!canGoForward())
        return;
    ++m_index;
    navigate(m_history.at(m_index));
    emit historyChanged();
}

void Backend::up() {
    if (!canGoUp())
        return;
    const QString child = m_path;
    goTo(QFileInfo(m_path).absolutePath());
    // Going up leaves you looking at the folder you came out of.
    m_model.selectAfterLoad({child});
}

void Backend::refresh() {
    m_model.reload();
    m_drives.refresh();
}

QVariantList Backend::pathParts() const {
    QVariantList parts;
    parts << QVariantMap{{"name", "/"}, {"path", "/"}};
    QString walked;
    for (const QString &segment : m_path.split('/', Qt::SkipEmptyParts)) {
        walked += '/' + segment;
        parts << QVariantMap{{"name", segment}, {"path", walked}};
    }
    return parts;
}

QString Backend::trashFolder() const {
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/Trash/files";
}

bool Backend::inTrash() const {
    const QString trash = trashFolder();
    return m_path == trash || m_path.startsWith(trash + '/');
}

QString Backend::placePath(const QString &id) const {
    if (id == "home")
        return QDir::homePath();
    if (id == "trash") {
        // Made on first use, as the trash specification asks.
        const QString files = trashFolder();
        QDir().mkpath(files);
        QDir().mkpath(QFileInfo(files).absolutePath() + "/info");
        return files;
    }
    static const QHash<QString, QStandardPaths::StandardLocation> locations{
        {"desktop", QStandardPaths::DesktopLocation},   {"documents", QStandardPaths::DocumentsLocation},
        {"downloads", QStandardPaths::DownloadLocation}, {"music", QStandardPaths::MusicLocation},
        {"pictures", QStandardPaths::PicturesLocation}, {"videos", QStandardPaths::MoviesLocation}};
    if (!locations.contains(id))
        return {};
    const QString path = QStandardPaths::writableLocation(locations.value(id));
    // An unset folder answers with home itself; it isn't a place of its own.
    return (path == QDir::homePath() || !QFileInfo(path).isDir()) ? QString() : path;
}

void Backend::setViewMode(int mode) {
    if (mode == m_viewMode)
        return;
    m_viewMode = mode;
    m_settings->setValue("viewMode", mode);
    emit viewModeChanged();
}

void Backend::refreshFree() {
    const QStorageInfo info(m_path);
    const qint64 free = info.isValid() ? info.bytesAvailable() : -1;
    if (free != m_free) {
        m_free = free;
        emit freeChanged();
    }
}

void Backend::notify(const QString &text, bool isError) {
    m_notice = text;
    m_noticeIsError = isError;
    m_noticeTimer.start(isError ? 7000 : 3500);
    emit noticeChanged();
}

void Backend::setBusy(int delta) {
    const bool was = busy();
    m_busy += delta;
    if (was != busy())
        emit busyChanged();
}

// Opening

void Backend::activate(int row) {
    const Entry e = m_model.entryAt(row);
    if (e.path.isEmpty())
        return;
    if (e.isDir)
        goTo(e.path);
    else if (!QDesktopServices::openUrl(QUrl::fromLocalFile(e.path)))
        notify(tr("Nothing here can open %1.").arg(e.name), true);
}

void Backend::openSelected() {
    const QStringList paths = m_model.selectedPaths();
    if (paths.size() == 1) {
        activate(m_model.indexOfPath(paths.first()));
        return;
    }
    // Several at once: files open in their apps, folders in windows of their own.
    for (const QString &p : paths) {
        if (QFileInfo(p).isDir())
            openInNewWindow(p);
        else if (!QDesktopServices::openUrl(QUrl::fromLocalFile(p)))
            notify(tr("Nothing here can open %1.").arg(QFileInfo(p).fileName()), true);
    }
}

void Backend::openInNewWindow(const QString &path) {
    QProcess::startDetached(QCoreApplication::applicationFilePath(), {path});
}

void Backend::openTerminal() {
    if (!QProcess::startDetached("xdg-terminal-exec", {}, m_path))
        notify(tr("Couldn't open a terminal."), true);
}

// The clipboard

bool Backend::clipboardHasFiles() const {
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    if (!data || !data->hasUrls())
        return false;
    for (const QUrl &url : data->urls())
        if (url.isLocalFile())
            return true;
    return false;
}

void Backend::putOnClipboard(bool cut) {
    const QStringList paths = m_model.selectedPaths();
    if (paths.isEmpty())
        return;
    QList<QUrl> urls;
    QByteArray gnome = cut ? "cut" : "copy";
    for (const QString &p : paths) {
        urls << QUrl::fromLocalFile(p);
        gnome += '\n' + QUrl::fromLocalFile(p).toEncoded();
    }
    // The same two formats Nautilus and Dolphin use, so files move between apps.
    auto *data = new QMimeData;
    data->setUrls(urls);
    data->setData(kGnomeCopied, gnome);
    QGuiApplication::clipboard()->setMimeData(data);
}

void Backend::copySelected() {
    putOnClipboard(false);
}

void Backend::cutSelected() {
    putOnClipboard(true);
}

void Backend::runJob(std::function<JobResult()> work, std::function<void(const JobResult &)> finished) {
    // Closing the window mid-copy must not stop the copy.
    auto *locker = new QEventLoopLocker;
    auto *watcher = new QFutureWatcher<JobResult>(this);
    setBusy(1);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, locker, finished] {
        const JobResult result = watcher->result();
        watcher->deleteLater();
        delete locker;
        setBusy(-1);
        finished(result);
        refreshFree();
    });
    watcher->setFuture(QtConcurrent::run(work));
}

void Backend::paste(const QString &into) {
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    if (!data)
        return;
    QStringList sources;
    for (const QUrl &url : data->urls())
        if (url.isLocalFile())
            sources << url.toLocalFile();
    if (sources.isEmpty())
        return;
    const bool cut = data->data(kGnomeCopied).startsWith("cut");
    const QString target = into.isEmpty() ? m_path : into;

    runJob(
        [sources, cut, target] {
            JobResult r;
            for (const QString &source : sources) {
                const QFileInfo info(source);
                if (!info.exists() && !info.isSymLink()) {
                    if (r.error.isEmpty())
                        r.error = QObject::tr("%1 isn't there any more.").arg(info.fileName());
                    continue;
                }
                // Moving a file into the folder it is already in changes nothing.
                if (cut && info.absolutePath() == target) {
                    r.created << source;
                    continue;
                }
                const bool realDir = info.isDir() && !info.isSymLink();
                if (realDir && (target == source || target.startsWith(source + '/'))) {
                    if (r.error.isEmpty())
                        r.error = QObject::tr("A folder can't be put inside itself.");
                    continue;
                }
                const QString destination = target + '/' + FileOps::uniqueName(target, info.fileName(), realDir);
                QString error;
                if (cut ? FileOps::moveEntry(source, destination, &error) : FileOps::copyEntry(source, destination, &error)) {
                    ++r.done;
                    r.created << destination;
                } else if (r.error.isEmpty()) {
                    r.error = error;
                }
            }
            return r;
        },
        [this, cut, target](const JobResult &r) {
            if (!r.error.isEmpty())
                notify(r.error, true);
            else if (r.done > 0)
                notify(tr("%Ln items pasted", "", r.done));
            if (target == m_path) {
                m_model.selectAfterLoad(r.created);
                m_model.reload();
            }
            if (cut && r.error.isEmpty())
                QGuiApplication::clipboard()->clear();
        });
}

// Removing

void Backend::trashSelected() {
    const QStringList paths = m_model.selectedPaths();
    if (paths.isEmpty())
        return;
    auto *process = new QProcess(this);
    setBusy(1);
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        notify(tr("Couldn't move to the trash: gio isn't installed."), true);
        setBusy(-1);
        process->deleteLater();
    });
    connect(process, &QProcess::finished, this, [this, process, count = int(paths.size())](int code) {
        setBusy(-1);
        if (code != 0) {
            const QString why = QString::fromUtf8(process->readAllStandardError()).section('\n', 0, 0).trimmed();
            notify(why.isEmpty() ? tr("Couldn't move to the trash.") : why, true);
        } else {
            notify(tr("%Ln items moved to the trash", "", count));
        }
        process->deleteLater();
        m_model.reload();
        refreshFree();
    });
    process->start("gio", QStringList{"trash", "--"} + paths);
}

void Backend::deleteSelected() {
    const QStringList paths = m_model.selectedPaths();
    if (paths.isEmpty())
        return;
    runJob(
        [paths] {
            JobResult r;
            for (const QString &p : paths) {
                QString error;
                if (FileOps::removeEntry(p, &error))
                    ++r.done;
                else if (r.error.isEmpty())
                    r.error = error;
            }
            return r;
        },
        [this](const JobResult &r) {
            if (!r.error.isEmpty())
                notify(r.error, true);
            else
                notify(tr("%Ln items deleted", "", r.done));
            m_model.reload();
        });
}

void Backend::emptyTrash() {
    auto *process = new QProcess(this);
    setBusy(1);
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        notify(tr("Couldn't empty the trash: gio isn't installed."), true);
        setBusy(-1);
        process->deleteLater();
    });
    connect(process, &QProcess::finished, this, [this, process](int code) {
        setBusy(-1);
        if (code != 0)
            notify(tr("Couldn't empty the trash."), true);
        process->deleteLater();
        m_model.reload();
    });
    process->start("gio", {"trash", "--empty"});
}

// Names

QString Backend::nameError(const QString &name, const QString &original) const {
    const QString n = name.trimmed();
    if (n.isEmpty())
        return tr("Enter a name.");
    if (n.contains('/'))
        return tr("A name can't contain a slash.");
    if (n == "." || n == "..")
        return tr("That name can't be used.");
    if (n.toUtf8().size() > 255)
        return tr("That name is too long.");
    if (n != original) {
        const QFileInfo existing(m_path + '/' + n);
        if (existing.exists() || existing.isSymLink())
            return tr("Something with that name is already here.");
    }
    return {};
}

QString Backend::rename(const QString &path, const QString &newName) {
    const QFileInfo info(path);
    const QString error = nameError(newName, info.fileName());
    if (!error.isEmpty())
        return error;
    const QString name = newName.trimmed();
    if (name == info.fileName())
        return {};
    const QString destination = info.absolutePath() + '/' + name;
    if (!QDir().rename(path, destination)) {
        notify(tr("Couldn't rename it. You may not have permission."), true);
        return tr("Couldn't rename it. You may not have permission.");
    }
    m_model.selectAfterLoad({destination});
    m_model.reload();
    return {};
}

QString Backend::newFolder(const QString &name) {
    const QString error = nameError(name, {});
    if (!error.isEmpty())
        return error;
    const QString destination = m_path + '/' + name.trimmed();
    if (!QDir().mkdir(destination)) {
        notify(tr("Couldn't create the folder. You may not have permission."), true);
        return tr("Couldn't create the folder. You may not have permission.");
    }
    m_model.selectAfterLoad({destination});
    m_model.reload();
    return {};
}

// Information

QVariantMap Backend::properties(const QString &path) const {
    const QFileInfo info(path);
    QVariantMap map;
    map["name"] = info.fileName();
    map["location"] = info.absolutePath();
    map["isDir"] = info.isDir();
    if (info.isDir()) {
        map["type"] = tr("Folder");
        const int items = QDir(path).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System).size();
        map["contents"] = tr("%Ln items", "", items);
    } else {
        map["type"] = QMimeDatabase().mimeTypeForFile(info, QMimeDatabase::MatchExtension).comment();
        map["size"] = formatSize(info.size()) + " (" + QLocale().toString(info.size()) + " B)";
    }
    if (info.isSymLink())
        map["linkTarget"] = info.symLinkTarget();
    map["modified"] = QLocale().toString(info.lastModified(), QLocale::LongFormat);
    map["owner"] = info.owner();

    // rwxr-xr-x, as ls writes it.
    const QFileDevice::Permissions p = info.permissions();
    const struct { QFileDevice::Permission flag; char letter; } bits[] = {
        {QFileDevice::ReadOwner, 'r'}, {QFileDevice::WriteOwner, 'w'}, {QFileDevice::ExeOwner, 'x'},
        {QFileDevice::ReadGroup, 'r'}, {QFileDevice::WriteGroup, 'w'}, {QFileDevice::ExeGroup, 'x'},
        {QFileDevice::ReadOther, 'r'}, {QFileDevice::WriteOther, 'w'}, {QFileDevice::ExeOther, 'x'}};
    QString text;
    for (const auto &bit : bits)
        text += (p & bit.flag) ? QChar(bit.letter) : QChar('-');
    map["permissions"] = text;
    return map;
}

QString Backend::formatSize(qint64 bytes) const {
    return QLocale().formattedDataSize(bytes, 1, QLocale::DataSizeSIFormat);
}

QString Backend::thumbSource(const QString &path) const {
    return "image://thumb/" + QString::fromLatin1(path.toUtf8().toBase64(QByteArray::Base64UrlEncoding));
}

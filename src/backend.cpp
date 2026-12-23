#include "backend.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDateTime>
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
#include <QSet>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QUrl>
#include <QtConcurrent>
#include <algorithm>

#include "desktopapps.h"
#include "dragpreview.h"

namespace {

const QString kGnomeCopied = QStringLiteral("x-special/gnome-copied-files");

QString folderTitle(const QString &path) {
    if (path == QLatin1String("/"))
        return QStringLiteral("/");
    if (path == QDir::homePath())
        return QObject::tr("Home");
    return QFileInfo(path).fileName();
}

QString computeBatchTarget(const QString &oldName, bool isDir, const QString &findText, const QString &replaceText,
                           const QString &prefix, const QString &suffix, bool number, int index, int width) {
    QString base = oldName;
    QString ext;
    if (!isDir) {
        const qsizetype dot = oldName.lastIndexOf('.');
        if (dot > 0) {
            base = oldName.left(dot);
            ext = oldName.mid(dot);
        }
    }
    if (!findText.isEmpty())
        base.replace(findText, replaceText);
    QString out = prefix + base + suffix;
    if (number) {
        const QString num = QString::number(index).rightJustified(width, QLatin1Char('0'));
        out = out.isEmpty() ? num : (out + QLatin1Char(' ') + num);
    }
    return out + ext;
}

} // namespace

Backend::Backend(const QString &settingsFile, const QString &startPath, bool useSystemBus, QObject *parent)
    : QObject(parent), m_drives(useSystemBus) {
    m_settings.reset(settingsFile.isEmpty() ? new QSettings("drift", "drift") : new QSettings(settingsFile, QSettings::IniFormat));
    m_viewMode = m_settings->value("viewMode", 0).toInt();
    m_sidebarVisible = m_settings->value("sidebarVisible", true).toBool();
    m_sidebarWidth = std::clamp(m_settings->value("sidebarWidth", 240).toInt(), 170, 340);
    m_previewVisible = m_settings->value("previewVisible", false).toBool();
    m_gridSize = std::clamp(m_settings->value("gridSize", 112).toInt(), 84, 180);
    m_restoreSession = m_settings->value("restoreSession", true).toBool();
    m_bookmarks = m_settings->value("bookmarks").toStringList();
    m_recentPaths = m_settings->value("recentPaths").toStringList();
    const bool showHidden = m_settings->value("showHidden", false).toBool();
    const int sortCol = m_settings->value("sortColumn", 0).toInt();
    const bool sortDesc = m_settings->value("sortDescending", false).toBool();
    m_model.setShowHidden(showHidden);
    m_model.setSort(sortCol, sortDesc);
    m_secondaryModel.setShowHidden(showHidden);
    m_secondaryModel.setSort(sortCol, sortDesc);

    connect(&m_model, &FolderModel::showHiddenChanged, this, [this] {
        m_settings->setValue("showHidden", m_model.showHidden());
        m_secondaryModel.setShowHidden(m_model.showHidden());
    });
    connect(&m_model, &FolderModel::sortChanged, this, [this] {
        m_settings->setValue("sortColumn", m_model.sortColumn());
        m_settings->setValue("sortDescending", m_model.sortDescending());
    });
    connect(&m_model, &FolderModel::countChanged, this, &Backend::refreshFree);
    connect(&m_secondaryModel, &FolderModel::countChanged, this, &Backend::refreshFree);

    m_noticeTimer.setSingleShot(true);
    connect(&m_noticeTimer, &QTimer::timeout, this, [this] {
        m_notice.clear();
        m_toastUndo = false;
        emit noticeChanged();
    });
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, [this] {
        syncClipboardCut();
        emit clipboardChanged();
    });

    connect(&m_measureWatcher, &QFutureWatcherBase::finished, this, [this] {
        const auto res = m_measureWatcher.result();
        if (res.first != m_measuredPath || res.second.cancelled)
            return;
        m_measuredBytes = res.second.bytes;
        m_measuredItems = res.second.items;
        m_measuringSize = false;
        emit folderSizeChanged();
    });
    connect(&m_previewWatcher, &QFutureWatcherBase::finished, this, [this] {
        const auto res = m_previewWatcher.result();
        if (res.first != m_previewGen)
            return;
        m_previewInfo = res.second;
        emit previewInfoChanged();
    });

    // Opening a drive from the sidebar mounts it first, then goes there.
    connect(&m_drives, &Drives::opened, this, &Backend::goTo);
    connect(&m_drives, &Drives::unmounted, this, [this](const QString &mountPath) {
        if (mountPath.isEmpty())
            return;
        if (m_path == mountPath || m_path.startsWith(mountPath + '/'))
            goToInPane(0, QDir::homePath());
        if (m_splitView && (m_secondaryPath == mountPath || m_secondaryPath.startsWith(mountPath + '/')))
            goToInPane(1, QDir::homePath());
    });
    connect(&m_drives, &Drives::failed, this, [this](const QString &message) { notify(message, true); });

    // Restore prior session tabs only when launched with no explicit folder argument.
    QStringList restored;
    if (startPath.isEmpty() && m_restoreSession) {
        for (const QString &p : m_settings->value("sessionTabs").toStringList())
            if (QFileInfo(p).isDir())
                restored << QDir::cleanPath(p);
    }
    if (!restored.isEmpty()) {
        for (const QString &p : restored)
            m_tabs << Tab{p, {p}, 0, {}};
        m_activeTab = std::clamp(m_settings->value("sessionActiveTab", 0).toInt(), 0, int(m_tabs.size()) - 1);
        const Tab &t = m_tabs.at(m_activeTab);
        m_history = t.history;
        m_index = t.index;
        navigate(t.path, 0, false);
    } else {
        const QString start = normalized(startPath.isEmpty() ? QDir::homePath() : startPath);
        const QString initial = QFileInfo(start).isDir() ? start : QDir::homePath();
        m_history = {initial};
        m_index = 0;
        m_tabs = {{initial, m_history, 0, {}}};
        m_activeTab = 0;
        navigate(initial, 0, false);
    }
    syncClipboardCut();
}

Backend::~Backend() {
    if (m_measureCancel)
        m_measureCancel->store(true, std::memory_order_relaxed);
    m_measureWatcher.waitForFinished();
    m_previewWatcher.waitForFinished();
}

QString Backend::normalized(const QString &input) const {
    QString p = input.trimmed();
    if (p.startsWith("file://"))
        p = QUrl(p).toLocalFile();
    if (p == "~" || p.startsWith("~/"))
        p = QDir::homePath() + p.mid(1);
    if (QDir::isRelativePath(p)) {
        const QString base = activePath().isEmpty() ? QDir::homePath() : activePath();
        p = QDir(base).absoluteFilePath(p);
    }
    return QDir::cleanPath(p);
}

void Backend::recordRecent(const QString &path) {
    if (path.isEmpty() || path == trashFolder() || path.startsWith(trashFolder() + '/'))
        return;
    m_recentPaths.removeAll(path);
    m_recentPaths.prepend(path);
    while (m_recentPaths.size() > 15)
        m_recentPaths.removeLast();
    m_settings->setValue("recentPaths", m_recentPaths);
    emit recentPathsChanged();
}

void Backend::syncActiveTab() {
    if (m_activeTab >= 0 && m_activeTab < m_tabs.size()) {
        m_tabs[m_activeTab].path = m_path;
        m_tabs[m_activeTab].history = m_history;
        m_tabs[m_activeTab].index = m_index;
        m_tabs[m_activeTab].filter = m_model.filter();
    }
}

void Backend::saveSession() {
    if (!m_restoreSession)
        return;
    QStringList paths;
    for (const Tab &t : m_tabs)
        paths << t.path;
    m_settings->setValue("sessionTabs", paths);
    m_settings->setValue("sessionActiveTab", m_activeTab);
}

void Backend::navigate(const QString &path, int direction, bool record) {
    m_navDirection = direction;
    m_path = path;
    m_model.load(path);
    syncActiveTab();
    if (record) {
        saveSession();
        recordRecent(path);
    }
    refreshFree();
    emit pathChanged();
    emit activePathChanged();
    emit tabsChanged();
}

void Backend::navigateSecondary(const QString &path) {
    m_secondaryPath = path;
    m_secondaryModel.load(path);
    recordRecent(path);
    refreshFree();
    emit secondaryPathChanged();
    emit activePathChanged();
}

bool Backend::canGoBack() const {
    return (m_splitView && m_activePane == 1) ? m_secondaryIndex > 0 : m_index > 0;
}

bool Backend::canGoForward() const {
    return (m_splitView && m_activePane == 1) ? (m_secondaryIndex + 1 < m_secondaryHistory.size())
                                              : (m_index + 1 < m_history.size());
}

void Backend::goToInPane(int pane, const QString &where) {
    const QString p = normalized(where);
    if (p == trashFolder()) {
        QDir().mkpath(p);
        QDir().mkpath(trashInfoFolder());
    }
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
    if (pane == 1 && m_splitView) {
        if (p == m_secondaryPath) {
            m_secondaryModel.reload();
            return;
        }
        m_secondaryHistory = m_secondaryHistory.mid(0, m_secondaryIndex + 1);
        m_secondaryHistory << p;
        if (m_secondaryHistory.size() > 200)
            m_secondaryHistory.removeFirst();
        m_secondaryIndex = m_secondaryHistory.size() - 1;
        navigateSecondary(p);
        emit historyChanged();
        return;
    }
    if (p == m_path) {
        m_model.reload();
        return;
    }
    const int dir = p.startsWith(m_path + '/') ? 1 : (m_path.startsWith(p + '/') ? -1 : 1);
    m_history = m_history.mid(0, m_index + 1);
    m_history << p;
    if (m_history.size() > 200)
        m_history.removeFirst();
    m_index = m_history.size() - 1;
    navigate(p, dir);
    emit historyChanged();
}

void Backend::goTo(const QString &where) {
    goToInPane(m_splitView ? m_activePane : 0, where);
}

void Backend::revealPath(const QString &path) {
    const QFileInfo fi(path);
    if (!fi.exists())
        return;
    const QString parent = fi.absolutePath();
    goTo(parent);
    activeModel()->selectAfterLoad({fi.filePath()});
    if (activePath() == parent)
        activeModel()->selectPaths({fi.filePath()});
}

void Backend::back() {
    if (!canGoBack())
        return;
    if (m_splitView && m_activePane == 1) {
        --m_secondaryIndex;
        navigateSecondary(m_secondaryHistory.at(m_secondaryIndex));
    } else {
        --m_index;
        navigate(m_history.at(m_index), -1);
    }
    emit historyChanged();
}

void Backend::forward() {
    if (!canGoForward())
        return;
    if (m_splitView && m_activePane == 1) {
        ++m_secondaryIndex;
        navigateSecondary(m_secondaryHistory.at(m_secondaryIndex));
    } else {
        ++m_index;
        navigate(m_history.at(m_index), 1);
    }
    emit historyChanged();
}

void Backend::up() {
    if (!canGoUp())
        return;
    const QString child = activePath();
    goTo(QFileInfo(child).absolutePath());
    activeModel()->selectAfterLoad({child});
}

void Backend::refresh() {
    m_model.reload();
    if (m_splitView)
        m_secondaryModel.reload();
    m_drives.refresh();
}

void Backend::reloadIfShowing(const QString &dir) {
    const QString clean = QDir::cleanPath(dir);
    if (clean == m_path)
        m_model.reload();
    if (m_splitView && clean == m_secondaryPath)
        m_secondaryModel.reload();
}

// Tabs

QVariantList Backend::tabs() const {
    QVariantList list;
    for (int i = 0; i < m_tabs.size(); ++i) {
        const Tab &t = m_tabs.at(i);
        list << QVariantMap{
            {QStringLiteral("title"), t.path == trashFolder() ? tr("Trash") : folderTitle(t.path)},
            {QStringLiteral("path"), t.path},
            {QStringLiteral("active"), i == m_activeTab},
        };
    }
    return list;
}

void Backend::newTab(const QString &where) {
    syncActiveTab();
    const QString target = where.isEmpty() ? m_path : normalized(where);
    const QString resolved = QFileInfo(target).isDir() ? target : m_path;
    m_tabs << Tab{resolved, {resolved}, 0, {}};
    setActivePane(0);
    switchTab(m_tabs.size() - 1);
}

void Backend::closeTab(int index) {
    if (m_tabs.size() <= 1)
        return;
    const int target = (index < 0 || index >= m_tabs.size()) ? m_activeTab : index;
    m_tabs.removeAt(target);
    if (target < m_activeTab) {
        --m_activeTab;
        saveSession();
        emit tabsChanged();
        return;
    }
    if (target == m_activeTab) {
        m_activeTab = std::min(m_activeTab, int(m_tabs.size()) - 1);
        const Tab &t = m_tabs.at(m_activeTab);
        m_history = t.history;
        m_index = t.index;
        m_model.setFilter(t.filter);
        navigate(t.path, 0);
        emit historyChanged();
    } else {
        saveSession();
        emit tabsChanged();
    }
}

void Backend::switchTab(int index) {
    if (index < 0 || index >= m_tabs.size() || index == m_activeTab)
        return;
    syncActiveTab();
    m_activeTab = index;
    const Tab &t = m_tabs.at(m_activeTab);
    m_history = t.history;
    m_index = t.index;
    m_model.setFilter(t.filter);
    navigate(t.path, 0);
    emit historyChanged();
}

void Backend::nextTab() {
    if (m_tabs.size() > 1)
        switchTab((m_activeTab + 1) % m_tabs.size());
}

void Backend::prevTab() {
    if (m_tabs.size() > 1)
        switchTab((m_activeTab - 1 + m_tabs.size()) % m_tabs.size());
}

// Bookmarks

QVariantList Backend::bookmarks() const {
    QVariantList list;
    for (const QString &p : m_bookmarks) {
        if (!QFileInfo(p).isDir())
            continue;
        list << QVariantMap{{QStringLiteral("name"), folderTitle(p)}, {QStringLiteral("path"), p}};
    }
    return list;
}

bool Backend::isBookmarked(const QString &path) const {
    const QString target = path.isEmpty() ? activePath() : QDir::cleanPath(path);
    return m_bookmarks.contains(target);
}

void Backend::saveBookmarks() {
    m_settings->setValue("bookmarks", m_bookmarks);
    emit bookmarksChanged();
}

void Backend::toggleBookmark(const QString &path) {
    const QString target = QDir::cleanPath(path.isEmpty() ? activePath() : path);
    if (!QFileInfo(target).isDir())
        return;
    if (m_bookmarks.contains(target)) {
        m_bookmarks.removeAll(target);
        saveBookmarks();
        notify(tr("Removed %1 from Places").arg(folderTitle(target)));
    } else {
        m_bookmarks << target;
        saveBookmarks();
        notify(tr("Pinned %1 to Places").arg(folderTitle(target)));
    }
}

bool Backend::addBookmarks(const QStringList &paths) {
    QStringList added;
    for (const QString &raw : paths) {
        const QString target = normalized(raw);
        if (target.isEmpty() || !QFileInfo(target).isDir() || m_bookmarks.contains(target))
            continue;
        m_bookmarks << target;
        added << target;
    }
    if (added.isEmpty())
        return false;
    saveBookmarks();
    if (added.size() == 1)
        notify(tr("Pinned %1 to Places").arg(folderTitle(added.first())));
    else
        notify(tr("Pinned %Ln folders to Places", "", int(added.size())));
    return true;
}

void Backend::removeBookmark(const QString &path) {
    const QString target = QDir::cleanPath(path);
    if (m_bookmarks.removeAll(target) > 0)
        saveBookmarks();
}

QVariantList Backend::pathParts() const {
    QVariantList parts;
    const QString cur = activePath();
    const QString home = QDir::homePath();
    if (cur == trashFolder()) {
        parts << QVariantMap{{"name", tr("Trash")}, {"path", cur}, {"isHome", false}};
        return parts;
    }
    if (cur == home || cur.startsWith(home + '/')) {
        parts << QVariantMap{{"name", tr("Home")}, {"path", home}, {"isHome", true}};
        const QString rel = cur.mid(home.size());
        QString walked = home;
        for (const QString &segment : rel.split('/', Qt::SkipEmptyParts)) {
            walked += '/' + segment;
            parts << QVariantMap{{"name", segment}, {"path", walked}, {"isHome", false}};
        }
        return parts;
    }
    parts << QVariantMap{{"name", "/"}, {"path", "/"}, {"isHome", false}};
    QString walked;
    for (const QString &segment : cur.split('/', Qt::SkipEmptyParts)) {
        walked += '/' + segment;
        parts << QVariantMap{{"name", segment}, {"path", walked}, {"isHome", false}};
    }
    return parts;
}

QString Backend::trashFolder() const {
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/Trash/files";
}

QString Backend::trashInfoFolder() const {
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/Trash/info";
}

bool Backend::inTrash() const {
    const QString trash = trashFolder();
    const QString cur = activePath();
    return cur == trash || cur.startsWith(trash + '/');
}

QString Backend::placePath(const QString &id) const {
    if (id == "home")
        return QDir::homePath();
    if (id == "trash")
        return trashFolder();
    static const QHash<QString, QStandardPaths::StandardLocation> locations{
        {"desktop", QStandardPaths::DesktopLocation},   {"documents", QStandardPaths::DocumentsLocation},
        {"downloads", QStandardPaths::DownloadLocation}, {"music", QStandardPaths::MusicLocation},
        {"pictures", QStandardPaths::PicturesLocation}, {"videos", QStandardPaths::MoviesLocation}};
    if (!locations.contains(id))
        return {};
    const QString path = QStandardPaths::writableLocation(locations.value(id));
    return (path == QDir::homePath() || !QFileInfo(path).isDir()) ? QString() : path;
}

void Backend::setViewMode(int mode) {
    if (mode == m_viewMode)
        return;
    m_viewMode = mode;
    m_settings->setValue("viewMode", mode);
    emit viewModeChanged();
}

void Backend::setSidebarVisible(bool visible) {
    if (visible == m_sidebarVisible)
        return;
    m_sidebarVisible = visible;
    m_settings->setValue("sidebarVisible", visible);
    emit sidebarVisibleChanged();
}

void Backend::setSidebarWidth(int width) {
    const int clamped = std::clamp(width, 170, 340);
    if (clamped == m_sidebarWidth)
        return;
    m_sidebarWidth = clamped;
    m_settings->setValue("sidebarWidth", clamped);
    emit sidebarWidthChanged();
}

void Backend::setPreviewVisible(bool visible) {
    if (visible == m_previewVisible)
        return;
    m_previewVisible = visible;
    m_settings->setValue("previewVisible", visible);
    emit previewVisibleChanged();
}

void Backend::setSplitView(bool split) {
    if (split == m_splitView)
        return;
    m_splitView = split;
    if (m_splitView) {
        if (m_secondaryPath.isEmpty() || !QFileInfo(m_secondaryPath).isDir()) {
            m_secondaryHistory = {m_path};
            m_secondaryIndex = 0;
            navigateSecondary(m_path);
        }
    } else if (m_activePane != 0) {
        m_activePane = 0;
        emit activePaneChanged();
    }
    emit splitViewChanged();
    emit pathChanged();
    emit activePathChanged();
    emit historyChanged();
}

void Backend::setActivePane(int pane) {
    const int target = (m_splitView && pane == 1) ? 1 : 0;
    if (target == m_activePane)
        return;
    m_activePane = target;
    refreshFree();
    emit activePaneChanged();
    emit pathChanged();
    emit activePathChanged();
    emit historyChanged();
}

void Backend::setGridSize(int size) {
    const int clamped = std::clamp(size, 84, 180);
    if (clamped == m_gridSize)
        return;
    m_gridSize = clamped;
    m_settings->setValue("gridSize", clamped);
    emit gridSizeChanged();
}

void Backend::setRestoreSession(bool restore) {
    if (restore == m_restoreSession)
        return;
    m_restoreSession = restore;
    m_settings->setValue("restoreSession", restore);
    emit restoreSessionChanged();
}

void Backend::refreshFree() {
    const QStorageInfo info(activePath());
    const qint64 free = info.isValid() ? info.bytesAvailable() : -1;
    if (free != m_free) {
        m_free = free;
        emit freeChanged();
    }
}

void Backend::notify(const QString &text, bool isError, bool toastUndo) {
    m_notice = text;
    m_noticeIsError = isError;
    m_toastUndo = toastUndo && !isError && !m_undoStack.isEmpty();
    m_noticeTimer.start(isError ? 6500 : (m_toastUndo ? 6000 : 3200));
    emit noticeChanged();
}

void Backend::pushUndo(UndoAction action) {
    m_undoStack << std::move(action);
    while (m_undoStack.size() > 50)
        m_undoStack.removeFirst();
    m_redoStack.clear();
    emit undoChanged();
}

void Backend::setBusy(int delta) {
    const bool was = busy();
    m_busy += delta;
    if (was != busy())
        emit busyChanged();
}

// Transfer Job Tracking

QVariantList Backend::jobs() const {
    QVariantList out;
    for (const ActiveJob &j : m_jobs) {
        const double frac = j.totalBytes > 0 ? std::clamp(double(j.doneBytes) / double(j.totalBytes), 0.0, 1.0) : -1.0;
        const qint64 ms = std::max<qint64>(1, j.timer.elapsed());
        const qint64 bps = j.doneBytes > 0 ? (j.doneBytes * 1000) / ms : 0;
        const QString speed = bps > 0 ? tr("%1/s").arg(formatSize(bps)) : QString();
        out << QVariantMap{
            {QStringLiteral("id"), j.id},
            {QStringLiteral("label"), j.label},
            {QStringLiteral("currentFile"), j.currentFile},
            {QStringLiteral("doneBytes"), j.doneBytes},
            {QStringLiteral("totalBytes"), j.totalBytes},
            {QStringLiteral("doneText"), formatSize(j.doneBytes)},
            {QStringLiteral("totalText"), j.totalBytes > 0 ? formatSize(j.totalBytes) : QString()},
            {QStringLiteral("progress"), frac},
            {QStringLiteral("speedText"), speed},
            {QStringLiteral("cancellable"), bool(j.cancelled)},
        };
    }
    return out;
}

double Backend::totalProgress() const {
    qint64 done = 0, total = 0;
    for (const ActiveJob &j : m_jobs) {
        done += j.doneBytes;
        total += j.totalBytes;
    }
    return total > 0 ? std::clamp(double(done) / double(total), 0.0, 1.0) : -1.0;
}

int Backend::beginTransferJob(const QString &label, qint64 totalBytes, std::shared_ptr<std::atomic_bool> cancelFlag) {
    ActiveJob job;
    job.id = m_nextJobId++;
    job.label = label;
    job.totalBytes = totalBytes;
    job.cancelled = std::move(cancelFlag);
    job.timer.start();
    m_jobs << job;
    emit jobsChanged();
    return job.id;
}

void Backend::updateTransferJob(int id, qint64 doneBytes, const QString &currentFile) {
    for (ActiveJob &j : m_jobs) {
        if (j.id == id) {
            j.doneBytes = doneBytes;
            if (!currentFile.isEmpty())
                j.currentFile = currentFile;
            emit jobsChanged();
            return;
        }
    }
}

void Backend::finishTransferJob(int id) {
    for (int i = 0; i < m_jobs.size(); ++i) {
        if (m_jobs.at(i).id == id) {
            m_jobs.removeAt(i);
            emit jobsChanged();
            return;
        }
    }
}

void Backend::cancelJob(int id) {
    for (ActiveJob &j : m_jobs) {
        if (j.id == id && j.cancelled) {
            j.cancelled->store(true, std::memory_order_relaxed);
            return;
        }
    }
}

// Opening

void Backend::activateInPane(int pane, int row) {
    FolderModel *m = (m_splitView && pane == 1) ? &m_secondaryModel : &m_model;
    const Entry e = m->entryAt(row);
    if (e.path.isEmpty())
        return;
    if (e.isDir)
        goToInPane(pane, e.path);
    else if (!QDesktopServices::openUrl(QUrl::fromLocalFile(e.path)))
        notify(tr("Nothing here can open %1.").arg(e.name), true);
}

void Backend::activate(int row) {
    activateInPane(m_splitView ? m_activePane : 0, row);
}

void Backend::openSelected() {
    FolderModel *m = activeModel();
    const QStringList paths = m->selectedPaths();
    if (paths.size() == 1) {
        activate(m->indexOfPath(paths.first()));
        return;
    }
    for (const QString &p : paths) {
        if (QFileInfo(p).isDir())
            newTab(p);
        else if (!QDesktopServices::openUrl(QUrl::fromLocalFile(p)))
            notify(tr("Nothing here can open %1.").arg(QFileInfo(p).fileName()), true);
    }
}

void Backend::openInNewWindow(const QString &path) {
    QProcess::startDetached(QCoreApplication::applicationFilePath(), {QStringLiteral("--new-window"), path});
}

void Backend::openInOtherPane(const QString &path) {
    if (path.isEmpty() || !QFileInfo(path).isDir())
        return;
    if (!m_splitView)
        setSplitView(true);
    const int other = m_activePane == 0 ? 1 : 0;
    goToInPane(other, path);
}

void Backend::openTerminal(const QString &where) {
    const QString dir = where.isEmpty() ? activePath() : normalized(where);
    if (!QProcess::startDetached("xdg-terminal-exec", {}, dir))
        notify(tr("Couldn't open a terminal."), true);
}

QVariantList Backend::appsForPath(const QString &path) const {
    return DesktopApps::appsVariantList(path);
}

void Backend::openWith(const QString &desktopPath, const QString &desktopId, const QStringList &paths, bool setDefault) {
    if (paths.isEmpty())
        return;
    if (setDefault && !desktopId.isEmpty())
        DesktopApps::setDefaultApp(desktopId, paths.first());
    if (!DesktopApps::launchApp(desktopPath, paths))
        notify(tr("Couldn't open with that application."), true);
}

// Clipboard

bool Backend::clipboardHasFiles() const {
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    if (!data || !data->hasUrls())
        return false;
    for (const QUrl &url : data->urls())
        if (url.isLocalFile())
            return true;
    return false;
}

void Backend::syncClipboardCut() {
    QSet<QString> cutPaths;
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    if (data && data->data(kGnomeCopied).startsWith("cut")) {
        for (const QUrl &url : data->urls())
            if (url.isLocalFile())
                cutPaths.insert(QDir::cleanPath(url.toLocalFile()));
    }
    m_model.setCutPaths(cutPaths);
    m_secondaryModel.setCutPaths(cutPaths);
}

void Backend::putOnClipboard(bool cut) {
    const QStringList paths = activeModel()->selectedPaths();
    if (paths.isEmpty())
        return;
    QList<QUrl> urls;
    QByteArray gnome = cut ? "cut" : "copy";
    for (const QString &p : paths) {
        urls << QUrl::fromLocalFile(p);
        gnome += '\n' + QUrl::fromLocalFile(p).toEncoded();
    }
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

void Backend::copyPath(const QString &path) {
    QString text = path;
    if (text.isEmpty()) {
        const QStringList selected = activeModel()->selectedPaths();
        text = selected.isEmpty() ? activePath() : selected.join('\n');
    }
    QGuiApplication::clipboard()->setText(text);
    notify(tr("Path copied"));
}

void Backend::runJob(std::function<JobResult()> work, std::function<void(const JobResult &)> finished) {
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

QStringList Backend::pasteConflicts(const QString &into) const {
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    if (!data)
        return {};
    const QString target = QDir::cleanPath(into.isEmpty() ? activePath() : into);
    const bool cut = data->data(kGnomeCopied).startsWith("cut");
    QStringList conflicts;
    for (const QUrl &url : data->urls()) {
        if (!url.isLocalFile())
            continue;
        const QFileInfo src(url.toLocalFile());
        if (cut && QDir::cleanPath(src.absolutePath()) == target)
            continue;
        const QFileInfo dest(FileOps::joinPath(target, src.fileName()));
        if (dest.exists() || dest.isSymLink())
            conflicts << src.fileName();
    }
    return conflicts;
}

void Backend::paste(const QString &into, int conflictPolicy) {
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
    const QString target = QDir::cleanPath(into.isEmpty() ? activePath() : into);
    const auto policy = static_cast<FileOps::ConflictPolicy>(std::clamp(conflictPolicy, 0, 2));

    auto cancelFlag = std::make_shared<std::atomic_bool>(false);
    qint64 totalBytes = 0;
    for (const QString &s : sources)
        totalBytes += QFileInfo(s).isDir() ? 0 : QFileInfo(s).size();
    const int jobId = beginTransferJob(cut ? tr("Moving items") : tr("Copying items"), totalBytes, cancelFlag);

    runJob(
        [this, sources, cut, target, policy, cancelFlag, jobId] {
            JobResult r;
            qint64 copiedSoFar = 0;
            QElapsedTimer throttle;
            throttle.start();
            FileOps::TransferControl ctrl;
            ctrl.cancelled = cancelFlag.get();
            ctrl.conflict = policy;
            ctrl.onProgress = [&](qint64 delta, const QString &file) {
                copiedSoFar += delta;
                if (delta == 0 || throttle.elapsed() >= 70) {
                    throttle.restart();
                    QMetaObject::invokeMethod(this, [this, jobId, copiedSoFar, file] {
                        updateTransferJob(jobId, copiedSoFar, file);
                    }, Qt::QueuedConnection);
                }
            };
            for (const QString &source : sources) {
                if (ctrl.isCancelled()) {
                    r.cancelled = true;
                    break;
                }
                const QFileInfo info(source);
                if (!info.exists() && !info.isSymLink()) {
                    if (r.error.isEmpty())
                        r.error = QObject::tr("%1 isn't there any more.").arg(info.fileName());
                    continue;
                }
                if (cut && QDir::cleanPath(info.absolutePath()) == target) {
                    r.created << source;
                    continue;
                }
                const bool realDir = info.isDir() && !info.isSymLink();
                if (realDir && (target == source || target.startsWith(source + '/'))) {
                    if (r.error.isEmpty())
                        r.error = QObject::tr("A folder can't be put inside itself.");
                    continue;
                }
                QString destination = FileOps::joinPath(target, info.fileName());
                const QFileInfo destInfo(destination);
                const bool exists = destInfo.exists() || destInfo.isSymLink();
                if (exists) {
                    if (policy == FileOps::ConflictPolicy::Skip) {
                        continue;
                    } else if (policy == FileOps::ConflictPolicy::Replace && destination != source) {
                        QString rmErr;
                        if (!FileOps::removeEntry(destination, &rmErr)) {
                            if (r.error.isEmpty())
                                r.error = rmErr;
                            continue;
                        }
                    } else {
                        destination = FileOps::joinPath(target, FileOps::uniqueName(target, info.fileName(), realDir));
                    }
                }
                QString error;
                const bool ok = cut ? FileOps::moveEntryWithProgress(source, destination, ctrl, &error)
                                    : FileOps::copyEntryWithProgress(source, destination, ctrl, &error);
                if (ok) {
                    ++r.done;
                    r.created << destination;
                    if (cut)
                        r.movedPairs << qMakePair(source, destination);
                } else if (ctrl.isCancelled()) {
                    r.cancelled = true;
                    break;
                } else if (r.error.isEmpty()) {
                    r.error = error;
                }
            }
            return r;
        },
        [this, cut, target, jobId, sources](const JobResult &r) {
            finishTransferJob(jobId);
            bool pushedUndo = false;
            if (cut && !r.movedPairs.isEmpty()) {
                pushUndo({UndoAction::Move, tr("Move"), r.movedPairs});
                pushedUndo = true;
            }
            if (r.cancelled)
                notify(tr("Transfer cancelled"));
            else if (!r.error.isEmpty())
                notify(r.error, true);
            else if (r.done > 0)
                notify(tr("%Ln items pasted", "", r.done), false, pushedUndo);
            if (target == m_path)
                m_model.selectAfterLoad(r.created);
            if (m_splitView && target == m_secondaryPath)
                m_secondaryModel.selectAfterLoad(r.created);
            reloadIfShowing(target);
            for (const QString &s : sources)
                reloadIfShowing(QFileInfo(s).absolutePath());
            if (cut && r.error.isEmpty() && !r.cancelled)
                QGuiApplication::clipboard()->clear();
        });
}

void Backend::dropPaths(const QStringList &paths, const QString &targetDir, bool copy, int conflictPolicy) {
    if (paths.isEmpty() || targetDir.isEmpty())
        return;
    const QString target = normalized(targetDir);
    if (target == trashFolder()) {
        QStringList clean;
        for (const QString &p : paths)
            clean << normalized(p);
        const QString tDir = trashFolder();
        const QSet<QString> beforeTrash = [&] {
            const auto list = QDir(tDir).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
            return QSet<QString>(list.begin(), list.end());
        }();
        auto *process = new QProcess(this);
        setBusy(1);
        connect(process, &QProcess::finished, this, [this, process, count = int(clean.size()), tDir, beforeTrash](int code) {
            setBusy(-1);
            if (code == 0) {
                QList<QPair<QString, QString>> pairs;
                for (const QString &name : QDir(tDir).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System))
                    if (!beforeTrash.contains(name))
                        pairs << qMakePair(FileOps::joinPath(tDir, name), QString());
                if (!pairs.isEmpty())
                    pushUndo({UndoAction::Trash, tr("Move to trash"), pairs});
                notify(tr("%Ln items moved to the trash", "", count), false, !pairs.isEmpty());
            } else {
                notify(tr("Couldn't move to the trash."), true);
            }
            process->deleteLater();
            refresh();
            refreshFree();
        });
        process->start("gio", QStringList{"trash", "--"} + clean);
        return;
    }
    if (!QFileInfo(target).isDir())
        return;
    QStringList sources;
    for (const QString &raw : paths) {
        const QString p = normalized(raw);
        if (!p.isEmpty())
            sources << p;
    }
    if (sources.isEmpty())
        return;

    const auto policy = static_cast<FileOps::ConflictPolicy>(std::clamp(conflictPolicy, 0, 2));
    auto cancelFlag = std::make_shared<std::atomic_bool>(false);
    qint64 totalBytes = 0;
    for (const QString &s : sources)
        totalBytes += QFileInfo(s).isDir() ? 0 : QFileInfo(s).size();
    const int jobId = beginTransferJob(copy ? tr("Copying items") : tr("Moving items"), totalBytes, cancelFlag);

    runJob(
        [this, sources, target, copy, policy, cancelFlag, jobId] {
            JobResult r;
            qint64 copiedSoFar = 0;
            QElapsedTimer throttle;
            throttle.start();
            FileOps::TransferControl ctrl;
            ctrl.cancelled = cancelFlag.get();
            ctrl.conflict = policy;
            ctrl.onProgress = [&](qint64 delta, const QString &file) {
                copiedSoFar += delta;
                if (delta == 0 || throttle.elapsed() >= 70) {
                    throttle.restart();
                    QMetaObject::invokeMethod(this, [this, jobId, copiedSoFar, file] {
                        updateTransferJob(jobId, copiedSoFar, file);
                    }, Qt::QueuedConnection);
                }
            };
            for (const QString &source : sources) {
                if (ctrl.isCancelled()) {
                    r.cancelled = true;
                    break;
                }
                const QFileInfo info(source);
                if (!info.exists() && !info.isSymLink())
                    continue;
                if (!copy && QDir::cleanPath(info.absolutePath()) == target)
                    continue;
                const bool realDir = info.isDir() && !info.isSymLink();
                if (realDir && (target == source || target.startsWith(source + '/'))) {
                    if (r.error.isEmpty())
                        r.error = QObject::tr("A folder can't be put inside itself.");
                    continue;
                }
                QString destination = FileOps::joinPath(target, info.fileName());
                const QFileInfo destInfo(destination);
                if (destInfo.exists() || destInfo.isSymLink()) {
                    if (policy == FileOps::ConflictPolicy::Skip) {
                        continue;
                    } else if (policy == FileOps::ConflictPolicy::Replace && destination != source) {
                        QString rmErr;
                        if (!FileOps::removeEntry(destination, &rmErr)) {
                            if (r.error.isEmpty())
                                r.error = rmErr;
                            continue;
                        }
                    } else {
                        destination = FileOps::joinPath(target, FileOps::uniqueName(target, info.fileName(), realDir));
                    }
                }
                QString error;
                const bool ok = copy ? FileOps::copyEntryWithProgress(source, destination, ctrl, &error)
                                     : FileOps::moveEntryWithProgress(source, destination, ctrl, &error);
                if (ok) {
                    ++r.done;
                    r.created << destination;
                    if (!copy)
                        r.movedPairs << qMakePair(source, destination);
                } else if (ctrl.isCancelled()) {
                    r.cancelled = true;
                    break;
                } else if (r.error.isEmpty()) {
                    r.error = error;
                }
            }
            return r;
        },
        [this, target, copy, jobId, sources](const JobResult &r) {
            finishTransferJob(jobId);
            bool pushedUndo = false;
            if (!copy && !r.movedPairs.isEmpty()) {
                pushUndo({UndoAction::Move, tr("Move"), r.movedPairs});
                pushedUndo = true;
            }
            if (r.cancelled)
                notify(tr("Transfer cancelled"));
            else if (!r.error.isEmpty())
                notify(r.error, true);
            else if (r.done > 0)
                notify(copy ? tr("%Ln items copied", "", r.done) : tr("%Ln items moved", "", r.done), false, pushedUndo);
            if (target == m_path)
                m_model.selectAfterLoad(r.created);
            if (m_splitView && target == m_secondaryPath)
                m_secondaryModel.selectAfterLoad(r.created);
            reloadIfShowing(target);
            for (const QString &s : sources)
                reloadIfShowing(QFileInfo(s).absolutePath());
        });
}

void Backend::copyToOtherPane() {
    if (!m_splitView)
        return;
    const QStringList paths = activeModel()->selectedPaths();
    const QString dest = (m_activePane == 0) ? m_secondaryPath : m_path;
    dropPaths(paths, dest, true);
}

void Backend::moveToOtherPane() {
    if (!m_splitView)
        return;
    const QStringList paths = activeModel()->selectedPaths();
    const QString dest = (m_activePane == 0) ? m_secondaryPath : m_path;
    dropPaths(paths, dest, false);
}

void Backend::duplicateSelected() {
    const QStringList paths = activeModel()->selectedPaths();
    if (paths.isEmpty())
        return;
    const QString target = activePath();
    runJob(
        [paths, target] {
            JobResult r;
            for (const QString &source : paths) {
                const QFileInfo info(source);
                const bool realDir = info.isDir() && !info.isSymLink();
                const QString destination = FileOps::joinPath(target, FileOps::uniqueName(target, info.fileName(), realDir));
                QString error;
                if (FileOps::copyEntry(source, destination, &error)) {
                    ++r.done;
                    r.created << destination;
                } else if (r.error.isEmpty()) {
                    r.error = error;
                }
            }
            return r;
        },
        [this, target](const JobResult &r) {
            if (!r.error.isEmpty())
                notify(r.error, true);
            else if (r.done > 0)
                notify(tr("%Ln items duplicated", "", r.done));
            if (target == m_path)
                m_model.selectAfterLoad(r.created);
            if (m_splitView && target == m_secondaryPath)
                m_secondaryModel.selectAfterLoad(r.created);
            reloadIfShowing(target);
        });
}

// Removing, Trash & Undo/Redo

void Backend::trashSelected() {
    const QStringList paths = activeModel()->selectedPaths();
    if (paths.isEmpty())
        return;
    const QString tDir = trashFolder();
    const QSet<QString> beforeTrash = [&] {
        const auto list = QDir(tDir).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
        return QSet<QString>(list.begin(), list.end());
    }();
    auto *process = new QProcess(this);
    setBusy(1);
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        notify(tr("Couldn't move to the trash: gio isn't installed."), true);
        setBusy(-1);
        process->deleteLater();
    });
    connect(process, &QProcess::finished, this, [this, process, count = int(paths.size()), tDir, beforeTrash](int code) {
        setBusy(-1);
        if (code != 0) {
            const QString why = QString::fromUtf8(process->readAllStandardError()).section('\n', 0, 0).trimmed();
            notify(why.isEmpty() ? tr("Couldn't move to the trash.") : why, true);
        } else {
            QList<QPair<QString, QString>> pairs;
            for (const QString &name : QDir(tDir).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System))
                if (!beforeTrash.contains(name))
                    pairs << qMakePair(FileOps::joinPath(tDir, name), QString());
            if (!pairs.isEmpty())
                pushUndo({UndoAction::Trash, tr("Move to trash"), pairs});
            notify(tr("%Ln items moved to the trash", "", count), false, !pairs.isEmpty());
        }
        process->deleteLater();
        refresh();
        refreshFree();
    });
    process->start("gio", QStringList{"trash", "--"} + paths);
}

QVariantMap Backend::trashInfo(const QString &path) const {
    const QString infoPath = FileOps::joinPath(trashInfoFolder(), QFileInfo(path).fileName() + ".trashinfo");
    const DesktopApps::TrashMeta meta = DesktopApps::parseTrashInfo(infoPath);
    if (!meta.valid)
        return {};
    QString formattedDate = meta.deletionDate;
    const QDateTime dt = QDateTime::fromString(meta.deletionDate, Qt::ISODate);
    if (dt.isValid())
        formattedDate = QLocale().toString(dt, QLocale::ShortFormat);
    return {{QStringLiteral("originalPath"), meta.originalPath}, {QStringLiteral("deletionDate"), formattedDate}};
}

void Backend::restoreTrashPaths(const QStringList &trashPaths) {
    if (trashPaths.isEmpty())
        return;
    const QString infoDir = trashInfoFolder();
    runJob(
        [trashPaths, infoDir] {
            JobResult r;
            for (const QString &tp : trashPaths) {
                const QFileInfo fi(tp);
                const QString infoFile = FileOps::joinPath(infoDir, fi.fileName() + ".trashinfo");
                const DesktopApps::TrashMeta meta = DesktopApps::parseTrashInfo(infoFile);
                if (!meta.valid) {
                    if (r.error.isEmpty())
                        r.error = QObject::tr("Couldn't restore %1.").arg(fi.fileName());
                    continue;
                }
                const QFileInfo orig(meta.originalPath);
                QDir().mkpath(orig.absolutePath());
                const bool realDir = fi.isDir() && !fi.isSymLink();
                const QString dest = FileOps::joinPath(orig.absolutePath(), FileOps::uniqueName(orig.absolutePath(), orig.fileName(), realDir));
                QString error;
                if (FileOps::moveEntry(tp, dest, &error)) {
                    QFile::remove(infoFile);
                    ++r.done;
                    r.created << dest;
                } else if (r.error.isEmpty()) {
                    r.error = error;
                }
            }
            return r;
        },
        [this](const JobResult &r) {
            if (!r.error.isEmpty())
                notify(r.error, true);
            else if (r.done > 0)
                notify(tr("%Ln items restored", "", r.done));
            if (!inTrash() && !r.created.isEmpty())
                activeModel()->selectAfterLoad(r.created);
            refresh();
        });
}

void Backend::restoreSelected() {
    if (!inTrash())
        return;
    restoreTrashPaths(activeModel()->selectedPaths());
}

void Backend::undoLastAction() {
    if (m_undoStack.isEmpty())
        return;
    const UndoAction act = m_undoStack.takeLast();
    emit undoChanged();
    m_notice.clear();
    m_toastUndo = false;
    emit noticeChanged();

    if (act.kind == UndoAction::Trash) {
        QStringList trashPaths;
        for (const auto &p : act.pairs)
            trashPaths << p.first;
        restoreTrashPaths(trashPaths);
        return;
    }

    if (act.kind == UndoAction::Move) {
        runJob(
            [act] {
                JobResult r;
                for (int i = act.pairs.size() - 1; i >= 0; --i) {
                    const QString &orig = act.pairs.at(i).first;
                    const QString &curr = act.pairs.at(i).second;
                    if (!QFileInfo::exists(curr) && !QFileInfo(curr).isSymLink())
                        continue;
                    QDir().mkpath(QFileInfo(orig).absolutePath());
                    QString err;
                    if (FileOps::moveEntry(curr, orig, &err)) {
                        r.movedPairs.prepend(qMakePair(orig, curr));
                        r.created << orig;
                        ++r.done;
                    } else if (r.error.isEmpty()) {
                        r.error = err;
                    }
                }
                return r;
            },
            [this, act](const JobResult &r) {
                if (!r.movedPairs.isEmpty()) {
                    m_redoStack << UndoAction{act.kind, act.label, r.movedPairs};
                    emit undoChanged();
                    activeModel()->selectAfterLoad(r.created);
                    refresh();
                    notify(tr("Undid %1").arg(act.label.toLower()));
                } else if (!r.error.isEmpty()) {
                    notify(r.error, true);
                }
            });
        return;
    }

    if (act.kind == UndoAction::Rename) {
        QList<QPair<QString, QString>> reversed;
        QStringList restored;
        QString err;
        for (int i = act.pairs.size() - 1; i >= 0; --i) {
            const QString &orig = act.pairs.at(i).first;
            const QString &curr = act.pairs.at(i).second;
            if (!QFileInfo::exists(curr) && !QFileInfo(curr).isSymLink())
                continue;
            QDir().mkpath(QFileInfo(orig).absolutePath());
            if (FileOps::moveEntry(curr, orig, &err)) {
                reversed.prepend(qMakePair(orig, curr));
                restored << orig;
            }
        }
        if (!reversed.isEmpty()) {
            m_redoStack << UndoAction{act.kind, act.label, reversed};
            emit undoChanged();
            activeModel()->selectAfterLoad(restored);
            refresh();
            notify(tr("Undid %1").arg(act.label.toLower()));
        } else if (!err.isEmpty()) {
            notify(err, true);
        }
        return;
    }

    if (act.kind == UndoAction::NewFolder || act.kind == UndoAction::NewFile) {
        QString err;
        for (const auto &p : act.pairs) {
            if (QFileInfo::exists(p.first))
                FileOps::removeEntry(p.first, &err);
        }
        m_redoStack << act;
        emit undoChanged();
        refresh();
        notify(tr("Undid %1").arg(act.label.toLower()));
    }
}

void Backend::redoLastAction() {
    if (m_redoStack.isEmpty())
        return;
    const UndoAction act = m_redoStack.takeLast();
    emit undoChanged();

    if (act.kind == UndoAction::Move) {
        runJob(
            [act] {
                JobResult r;
                for (const auto &p : act.pairs) {
                    if (!QFileInfo::exists(p.first) && !QFileInfo(p.first).isSymLink())
                        continue;
                    QString err;
                    if (FileOps::moveEntry(p.first, p.second, &err)) {
                        r.movedPairs << p;
                        r.created << p.second;
                        ++r.done;
                    } else if (r.error.isEmpty()) {
                        r.error = err;
                    }
                }
                return r;
            },
            [this, act](const JobResult &r) {
                if (!r.movedPairs.isEmpty()) {
                    m_undoStack << UndoAction{act.kind, act.label, r.movedPairs};
                    emit undoChanged();
                    activeModel()->selectAfterLoad(r.created);
                    refresh();
                    notify(tr("Redid %1").arg(act.label.toLower()));
                } else if (!r.error.isEmpty()) {
                    notify(r.error, true);
                }
            });
        return;
    }

    if (act.kind == UndoAction::Rename) {
        QList<QPair<QString, QString>> donePairs;
        QStringList created;
        QString err;
        for (const auto &p : act.pairs) {
            if (!QFileInfo::exists(p.first) && !QFileInfo(p.first).isSymLink())
                continue;
            if (FileOps::moveEntry(p.first, p.second, &err)) {
                donePairs << p;
                created << p.second;
            }
        }
        if (!donePairs.isEmpty()) {
            m_undoStack << UndoAction{act.kind, act.label, donePairs};
            emit undoChanged();
            activeModel()->selectAfterLoad(created);
            refresh();
            notify(tr("Redid %1").arg(act.label.toLower()));
        } else if (!err.isEmpty()) {
            notify(err, true);
        }
        return;
    }

    if (act.kind == UndoAction::NewFolder || act.kind == UndoAction::NewFile) {
        for (const auto &p : act.pairs) {
            if (act.kind == UndoAction::NewFolder)
                QDir().mkdir(p.first);
            else {
                QFile f(p.first);
                if (f.open(QIODevice::WriteOnly | QIODevice::NewOnly))
                    f.close();
            }
        }
        m_undoStack << act;
        emit undoChanged();
        refresh();
        notify(tr("Redid %1").arg(act.label.toLower()));
    }
}

void Backend::deleteSelected() {
    const QStringList paths = activeModel()->selectedPaths();
    if (paths.isEmpty())
        return;
    const bool trash = inTrash();
    const QString infoDir = trashInfoFolder();
    runJob(
        [paths, trash, infoDir] {
            JobResult r;
            for (const QString &p : paths) {
                QString error;
                if (FileOps::removeEntry(p, &error)) {
                    if (trash)
                        QFile::remove(FileOps::joinPath(infoDir, QFileInfo(p).fileName() + ".trashinfo"));
                    ++r.done;
                } else if (r.error.isEmpty()) {
                    r.error = error;
                }
            }
            return r;
        },
        [this](const JobResult &r) {
            if (!r.error.isEmpty())
                notify(r.error, true);
            else
                notify(tr("%Ln items deleted", "", r.done));
            refresh();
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
        else
            notify(tr("Trash emptied"));
        process->deleteLater();
        refresh();
        refreshFree();
    });
    process->start("gio", {"trash", "--empty"});
}

// Archives

void Backend::compressSelected() {
    const QStringList paths = activeModel()->selectedPaths();
    if (paths.isEmpty())
        return;
    const QString targetDir = activePath();
    const QString base = paths.size() == 1 ? QFileInfo(paths.first()).completeBaseName() : folderTitle(targetDir);
    const QString fallback = base.isEmpty() ? QStringLiteral("archive") : base;
    QStringList names;
    for (const QString &p : paths)
        names << QFileInfo(p).fileName();

    runJob(
        [targetDir, fallback, names] {
            JobResult r;
            const QString archiveName = FileOps::uniqueName(targetDir, fallback + ".tar.gz", false);
            const QString dest = FileOps::joinPath(targetDir, archiveName);
            QProcess proc;
            proc.setWorkingDirectory(targetDir);
            proc.start(QStringLiteral("bsdtar"), QStringList{"-a", "-cf", dest, "--"} + names);
            if (!proc.waitForFinished(-1) || proc.exitCode() != 0) {
                QFile::remove(dest);
                r.error = QObject::tr("Couldn't create the archive.");
            } else {
                r.done = 1;
                r.created << dest;
            }
            return r;
        },
        [this, targetDir](const JobResult &r) {
            if (!r.error.isEmpty())
                notify(r.error, true);
            else if (r.done > 0)
                notify(tr("Archive created"));
            if (targetDir == m_path)
                m_model.selectAfterLoad(r.created);
            if (m_splitView && targetDir == m_secondaryPath)
                m_secondaryModel.selectAfterLoad(r.created);
            reloadIfShowing(targetDir);
        });
}

void Backend::extractArchive(const QString &path) {
    if (path.isEmpty())
        return;
    const QFileInfo fi(path);
    const QString parentDir = fi.absolutePath();
    QString stem = fi.fileName();
    for (const char *extRaw : {".tar.gz", ".tar.xz", ".tar.bz2", ".tar.zst", ".tgz", ".zip", ".7z", ".rar", ".tar", ".gz"}) {
        const QString ext = QString::fromLatin1(extRaw);
        if (stem.endsWith(ext, Qt::CaseInsensitive) && stem.size() > ext.size()) {
            stem.chop(ext.size());
            break;
        }
    }
    runJob(
        [path, parentDir, stem] {
            JobResult r;
            const QString folderName = FileOps::uniqueName(parentDir, stem, true);
            const QString dest = FileOps::joinPath(parentDir, folderName);
            if (!QDir().mkdir(dest)) {
                r.error = QObject::tr("Couldn't extract %1.").arg(QFileInfo(path).fileName());
                return r;
            }
            QProcess proc;
            proc.start(QStringLiteral("bsdtar"), {"-xf", path, "-C", dest});
            if (!proc.waitForFinished(-1) || proc.exitCode() != 0) {
                QDir(dest).removeRecursively();
                r.error = QObject::tr("Couldn't extract %1.").arg(QFileInfo(path).fileName());
            } else {
                r.done = 1;
                r.created << dest;
            }
            return r;
        },
        [this, parentDir](const JobResult &r) {
            if (!r.error.isEmpty())
                notify(r.error, true);
            else if (r.done > 0)
                notify(tr("Extracted archive"));
            if (parentDir == m_path)
                m_model.selectAfterLoad(r.created);
            if (m_splitView && parentDir == m_secondaryPath)
                m_secondaryModel.selectAfterLoad(r.created);
            reloadIfShowing(parentDir);
        });
}

// Names & Batch Rename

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
        const QFileInfo existing(FileOps::joinPath(activePath(), n));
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
    const QString destination = FileOps::joinPath(info.absolutePath(), name);
    if (!QDir().rename(path, destination)) {
        notify(tr("Couldn't rename it. You may not have permission."), true);
        return tr("Couldn't rename it. You may not have permission.");
    }
    pushUndo({UndoAction::Rename, tr("Rename"), {{path, destination}}});
    activeModel()->selectAfterLoad({destination});
    reloadIfShowing(info.absolutePath());
    return {};
}

QVariantList Backend::previewBatchRename(const QStringList &paths, const QString &findText, const QString &replaceText,
                                         const QString &prefix, const QString &suffix, bool number, int startNumber) const {
    QVariantList list;
    const int width = QString::number(std::max(1, startNumber + int(paths.size()) - 1)).size();
    QSet<QString> seenTargets;
    QSet<QString> sourceSet(paths.begin(), paths.end());

    for (int i = 0; i < paths.size(); ++i) {
        const QFileInfo fi(paths.at(i));
        const QString before = fi.fileName();
        const QString after = computeBatchTarget(before, fi.isDir(), findText, replaceText, prefix, suffix, number, startNumber + i, width).trimmed();
        const QString destPath = FileOps::joinPath(fi.absolutePath(), after);
        bool conflict = false;
        if (after.isEmpty() || after.contains('/') || after == "." || after == ".." || after.toUtf8().size() > 255) {
            conflict = true;
        } else if (seenTargets.contains(destPath)) {
            conflict = true;
        } else if (destPath != paths.at(i) && !sourceSet.contains(destPath)
                   && (QFileInfo::exists(destPath) || QFileInfo(destPath).isSymLink())) {
            conflict = true;
        }
        seenTargets.insert(destPath);
        list << QVariantMap{
            {QStringLiteral("path"), paths.at(i)},
            {QStringLiteral("before"), before},
            {QStringLiteral("after"), after},
            {QStringLiteral("changed"), before != after},
            {QStringLiteral("conflict"), conflict},
        };
    }
    return list;
}

QString Backend::applyBatchRename(const QStringList &paths, const QString &findText, const QString &replaceText,
                                  const QString &prefix, const QString &suffix, bool number, int startNumber) {
    const QVariantList plan = previewBatchRename(paths, findText, replaceText, prefix, suffix, number, startNumber);
    for (const QVariant &v : plan) {
        if (v.toMap().value("conflict").toBool())
            return tr("Resolve name conflicts before renaming.");
    }
    // Two-phase rename via unique temporary names prevents cycle/swap collisions.
    struct Step { QString orig, temp, dest; };
    QList<Step> steps;
    const qint64 stamp = QDateTime::currentMSecsSinceEpoch();
    for (int i = 0; i < plan.size(); ++i) {
        const QVariantMap row = plan.at(i).toMap();
        if (!row.value("changed").toBool())
            continue;
        const QString orig = row.value("path").toString();
        const QString dir = QFileInfo(orig).absolutePath();
        const QString dest = FileOps::joinPath(dir, row.value("after").toString());
        const QString tmp = FileOps::joinPath(dir, QStringLiteral(".drift-rename-%1-%2").arg(stamp).arg(i));
        steps << Step{orig, tmp, dest};
    }
    if (steps.isEmpty())
        return {};
    for (const Step &s : steps) {
        if (!QDir().rename(s.orig, s.temp)) {
            notify(tr("Couldn't rename it. You may not have permission."), true);
            return tr("Couldn't rename it. You may not have permission.");
        }
    }
    QList<QPair<QString, QString>> pairs;
    QStringList renamedPaths;
    for (const Step &s : steps) {
        QDir().rename(s.temp, s.dest);
        pairs << qMakePair(s.orig, s.dest);
        renamedPaths << s.dest;
    }
    pushUndo({UndoAction::Rename, tr("Batch rename"), pairs});
    activeModel()->selectAfterLoad(renamedPaths);
    reloadIfShowing(QFileInfo(steps.first().dest).absolutePath());
    notify(tr("%Ln items renamed", "", int(pairs.size())), false, true);
    return {};
}

QString Backend::newFolder(const QString &name) {
    const QString error = nameError(name, {});
    if (!error.isEmpty())
        return error;
    const QString dir = activePath();
    const QString destination = FileOps::joinPath(dir, name.trimmed());
    if (!QDir().mkdir(destination)) {
        notify(tr("Couldn't create the folder. You may not have permission."), true);
        return tr("Couldn't create the folder. You may not have permission.");
    }
    pushUndo({UndoAction::NewFolder, tr("New folder"), {{destination, {}}}});
    activeModel()->selectAfterLoad({destination});
    reloadIfShowing(dir);
    return {};
}

QString Backend::newFile(const QString &name) {
    const QString error = nameError(name, {});
    if (!error.isEmpty())
        return error;
    const QString dir = activePath();
    const QString destination = FileOps::joinPath(dir, name.trimmed());
    QFile f(destination);
    if (!f.open(QIODevice::WriteOnly | QIODevice::NewOnly)) {
        notify(tr("Couldn't create the file. You may not have permission."), true);
        return tr("Couldn't create the file. You may not have permission.");
    }
    f.close();
    pushUndo({UndoAction::NewFile, tr("New file"), {{destination, {}}}});
    activeModel()->selectAfterLoad({destination});
    reloadIfShowing(dir);
    return {};
}

bool Backend::setExecutable(const QString &path, bool executable) {
    QFile f(path);
    QFileDevice::Permissions p = f.permissions();
    const QFileDevice::Permissions execBits = QFileDevice::ExeOwner | QFileDevice::ExeGroup | QFileDevice::ExeOther;
    if (executable)
        p |= QFileDevice::ExeOwner;
    else
        p &= ~execBits;
    if (!f.setPermissions(p)) {
        notify(tr("Couldn't change permissions."), true);
        return false;
    }
    reloadIfShowing(QFileInfo(path).absolutePath());
    return true;
}

// Information, Folder Size & Preview

void Backend::measureFolderSize(const QString &path) {
    if (m_measureCancel) {
        m_measureCancel->store(true, std::memory_order_relaxed);
        m_measureCancel.reset();
    }
    const QFileInfo fi(path);
    if (path.isEmpty() || !fi.isDir() || fi.isSymLink()) {
        m_measuredPath.clear();
        m_measuredBytes = -1;
        m_measuredItems = 0;
        m_measuringSize = false;
        emit folderSizeChanged();
        return;
    }
    m_measuredPath = path;
    m_measuredBytes = -1;
    m_measuredItems = 0;
    m_measuringSize = true;
    auto flag = std::make_shared<std::atomic_bool>(false);
    m_measureCancel = flag;
    emit folderSizeChanged();
    m_measureWatcher.setFuture(QtConcurrent::run([path, flag] {
        return qMakePair(path, FileOps::measurePath(path, flag.get()));
    }));
}

QVariantMap Backend::properties(const QString &path) const {
    const QFileInfo info(path);
    QVariantMap map;
    map["path"] = path;
    map["name"] = info.fileName().isEmpty() ? path : info.fileName();
    map["location"] = info.absolutePath();
    map["isDir"] = info.isDir();
    map["isExecutable"] = !info.isDir() && info.isExecutable();
    if (info.isDir()) {
        map["kind"] = QStringLiteral("folder");
        map["type"] = tr("Folder");
        const int items = QDir(path).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System).size();
        map["contents"] = tr("%Ln items", "", items);
    } else {
        static QMimeDatabase mimes;
        const QMimeType mime = mimes.mimeTypeForFile(info, QMimeDatabase::MatchExtension);
        const QString comment = mime.comment();
        map["type"] = (comment.isEmpty() || comment.compare("unknown", Qt::CaseInsensitive) == 0) ? tr("File") : comment;
        map["size"] = formatSize(info.size()) + " (" + QLocale().toString(info.size()) + " B)";
        const int row = m_model.indexOfPath(path);
        const int row2 = m_secondaryModel.indexOfPath(path);
        map["kind"] = row >= 0 ? m_model.entryAt(row).kind
                               : (row2 >= 0 ? m_secondaryModel.entryAt(row2).kind : QStringLiteral("file"));
    }
    if (info.isSymLink())
        map["linkTarget"] = info.symLinkTarget();
    map["modified"] = QLocale().toString(info.lastModified(), QLocale::LongFormat);
    map["owner"] = info.owner();

    const QFileDevice::Permissions p = info.permissions();
    const struct { QFileDevice::Permission flag; char letter; } bits[] = {
        {QFileDevice::ReadOwner, 'r'}, {QFileDevice::WriteOwner, 'w'}, {QFileDevice::ExeOwner, 'x'},
        {QFileDevice::ReadGroup, 'r'}, {QFileDevice::WriteGroup, 'w'}, {QFileDevice::ExeGroup, 'x'},
        {QFileDevice::ReadOther, 'r'}, {QFileDevice::WriteOther, 'w'}, {QFileDevice::ExeOther, 'x'}};
    QString text;
    for (const auto &bit : bits)
        text += (p & bit.flag) ? QChar(bit.letter) : QChar('-');
    map["permissions"] = text;
    if (path.startsWith(trashFolder() + '/')) {
        const QVariantMap ti = trashInfo(path);
        if (!ti.isEmpty()) {
            map["trashOriginal"] = ti.value("originalPath");
            map["trashDeleted"] = ti.value("deletionDate");
        }
    }
    return map;
}

void Backend::requestPreview(const QString &path) {
    const quint64 gen = ++m_previewGen;
    if (path.isEmpty()) {
        if (!m_previewInfo.isEmpty()) {
            m_previewInfo.clear();
            emit previewInfoChanged();
        }
        return;
    }
    const int row = m_model.indexOfPath(path);
    const int row2 = m_secondaryModel.indexOfPath(path);
    const QString kindHint = row >= 0 ? m_model.entryAt(row).kind
                                      : (row2 >= 0 ? m_secondaryModel.entryAt(row2).kind : QString());
    const QString trashDir = trashFolder();
    const QString trashInfoDir = trashInfoFolder();

    m_previewWatcher.setFuture(QtConcurrent::run([path, kindHint, trashDir, trashInfoDir, gen] {
        const QFileInfo info(path);
        const QLocale locale;
        QVariantMap map;
        map["path"] = path;
        map["name"] = info.fileName().isEmpty() ? path : info.fileName();
        map["location"] = info.absolutePath();
        map["isDir"] = info.isDir();
        map["isExecutable"] = !info.isDir() && info.isExecutable();
        QString kind = kindHint;
        if (info.isDir()) {
            kind = QStringLiteral("folder");
            map["kind"] = kind;
            map["type"] = QObject::tr("Folder");
            const int items = QDir(path).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System).size();
            map["contents"] = QObject::tr("%Ln items", "", items);
        } else {
            QMimeDatabase mimes;
            const QMimeType mime = mimes.mimeTypeForFile(info, QMimeDatabase::MatchExtension);
            const QString comment = mime.comment();
            map["type"] = (comment.isEmpty() || comment.compare("unknown", Qt::CaseInsensitive) == 0) ? QObject::tr("File") : comment;
            map["size"] = locale.formattedDataSize(info.size(), 1, QLocale::DataSizeSIFormat) + " (" + locale.toString(info.size()) + " B)";
            if (kind.isEmpty())
                kind = QStringLiteral("file");
            map["kind"] = kind;
        }
        if (info.isSymLink())
            map["linkTarget"] = info.symLinkTarget();
        map["modified"] = locale.toString(info.lastModified(), QLocale::LongFormat);
        map["owner"] = info.owner();
        const QFileDevice::Permissions p = info.permissions();
        const struct { QFileDevice::Permission flag; char letter; } bits[] = {
            {QFileDevice::ReadOwner, 'r'}, {QFileDevice::WriteOwner, 'w'}, {QFileDevice::ExeOwner, 'x'},
            {QFileDevice::ReadGroup, 'r'}, {QFileDevice::WriteGroup, 'w'}, {QFileDevice::ExeGroup, 'x'},
            {QFileDevice::ReadOther, 'r'}, {QFileDevice::WriteOther, 'w'}, {QFileDevice::ExeOther, 'x'}};
        QString text;
        for (const auto &bit : bits)
            text += (p & bit.flag) ? QChar(bit.letter) : QChar('-');
        map["permissions"] = text;
        if (path.startsWith(trashDir + '/')) {
            const QString infoPath = FileOps::joinPath(trashInfoDir, info.fileName() + ".trashinfo");
            const DesktopApps::TrashMeta meta = DesktopApps::parseTrashInfo(infoPath);
            if (meta.valid) {
                QString formattedDate = meta.deletionDate;
                const QDateTime dt = QDateTime::fromString(meta.deletionDate, Qt::ISODate);
                if (dt.isValid())
                    formattedDate = locale.toString(dt, QLocale::ShortFormat);
                map["trashOriginal"] = meta.originalPath;
                map["trashDeleted"] = formattedDate;
            }
        }
        const bool isPdf = info.suffix().compare(QLatin1String("pdf"), Qt::CaseInsensitive) == 0;
        map["isImage"] = (kind == QLatin1String("image") || kind == QLatin1String("video") || isPdf);
        map["isArchive"] = (kind == QLatin1String("archive"));
        QString snippet;
        if (!info.isDir() && !isPdf && (kind == QLatin1String("text") || kind == QLatin1String("code") || kind == QLatin1String("file"))
            && info.size() > 0 && info.size() <= 2 * 1024 * 1024) {
            QFile f(path);
            if (f.open(QIODevice::ReadOnly)) {
                const QByteArray sample = f.read(3072);
                if (!sample.contains('\0'))
                    snippet = QString::fromUtf8(sample);
            }
        }
        map["textSnippet"] = snippet;
        return qMakePair(gen, map);
    }));
}

QVariantMap Backend::previewData(const QString &path) const {
    if (path.isEmpty())
        return {};
    QVariantMap map = properties(path);
    const QFileInfo info(path);
    const QString kind = map.value("kind").toString();
    const bool isPdf = info.suffix().compare(QLatin1String("pdf"), Qt::CaseInsensitive) == 0;
    map["isImage"] = (kind == QLatin1String("image") || kind == QLatin1String("video") || isPdf);
    map["isArchive"] = (kind == QLatin1String("archive"));
    QString snippet;
    if (!info.isDir() && !isPdf && (kind == QLatin1String("text") || kind == QLatin1String("code") || kind == QLatin1String("file"))
        && info.size() > 0 && info.size() <= 2 * 1024 * 1024) {
        QFile f(path);
        if (f.open(QIODevice::ReadOnly)) {
            const QByteArray sample = f.read(3072);
            if (!sample.contains('\0'))
                snippet = QString::fromUtf8(sample);
        }
    }
    map["textSnippet"] = snippet;
    return map;
}

QString Backend::formatSize(qint64 bytes) const {
    return QLocale().formattedDataSize(bytes, 1, QLocale::DataSizeSIFormat);
}

QString Backend::thumbSource(const QString &path) const {
    return "image://thumb/" + QString::fromLatin1(path.toUtf8().toBase64(QByteArray::Base64UrlEncoding));
}

QString Backend::dragPreviewSource(const QStringList &paths) const {
    const QString id = DragPreviewProvider::encodeId(paths);
    return id.isEmpty() ? QString() : (QStringLiteral("image://drag/") + id);
}

QString Backend::uriListForPaths(const QStringList &paths) const {
    QByteArray out;
    for (const QString &p : paths)
        out += QUrl::fromLocalFile(p).toEncoded() + "\r\n";
    return QString::fromLatin1(out);
}

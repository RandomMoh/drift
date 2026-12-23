#pragma once

#include <QQuickTextDocument>
#include <QColor>
#include <QElapsedTimer>
#include <QFutureWatcher>
#include <QObject>
#include <QSettings>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <atomic>
#include <functional>
#include <memory>

#include "drives.h"
#include "fileops.h"
#include "foldermodel.h"
#include "searcher.h"
#include "spacemap.h"

// Where the window is, what it can do there, and the work that follows a click.
class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(FolderModel *model READ model CONSTANT)
    Q_PROPERTY(FolderModel *secondaryModel READ secondaryModel CONSTANT)
    Q_PROPERTY(FolderModel *activeModel READ activeModel NOTIFY activePaneChanged)
    Q_PROPERTY(Drives *drives READ drives CONSTANT)
    Q_PROPERTY(FileSearcher *searcher READ searcher CONSTANT)
    Q_PROPERTY(QString path READ path NOTIFY pathChanged)
    Q_PROPERTY(QString secondaryPath READ secondaryPath NOTIFY secondaryPathChanged)
    Q_PROPERTY(QString activePath READ activePath NOTIFY activePathChanged)
    Q_PROPERTY(QVariantList pathParts READ pathParts NOTIFY pathChanged)
    Q_PROPERTY(int navDirection READ navDirection NOTIFY pathChanged)
    Q_PROPERTY(bool canGoBack READ canGoBack NOTIFY historyChanged)
    Q_PROPERTY(bool canGoForward READ canGoForward NOTIFY historyChanged)
    Q_PROPERTY(bool canGoUp READ canGoUp NOTIFY activePathChanged)
    Q_PROPERTY(bool inTrash READ inTrash NOTIFY activePathChanged)
    Q_PROPERTY(int viewMode READ viewMode WRITE setViewMode NOTIFY viewModeChanged)
    Q_PROPERTY(bool sidebarVisible READ sidebarVisible WRITE setSidebarVisible NOTIFY sidebarVisibleChanged)
    Q_PROPERTY(int sidebarWidth READ sidebarWidth WRITE setSidebarWidth NOTIFY sidebarWidthChanged)
    Q_PROPERTY(bool previewVisible READ previewVisible WRITE setPreviewVisible NOTIFY previewVisibleChanged)
    Q_PROPERTY(bool splitView READ splitView WRITE setSplitView NOTIFY splitViewChanged)
    Q_PROPERTY(int activePane READ activePane WRITE setActivePane NOTIFY activePaneChanged)
    Q_PROPERTY(int gridSize READ gridSize WRITE setGridSize NOTIFY gridSizeChanged)
    Q_PROPERTY(bool restoreSession READ restoreSession WRITE setRestoreSession NOTIFY restoreSessionChanged)
    Q_PROPERTY(bool clipboardHasFiles READ clipboardHasFiles NOTIFY clipboardChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY jobsChanged)
    Q_PROPERTY(int jobCount READ jobCount NOTIFY jobsChanged)
    Q_PROPERTY(double totalProgress READ totalProgress NOTIFY jobsChanged)
    Q_PROPERTY(qint64 freeBytes READ freeBytes NOTIFY freeChanged)
    // How full the disk under the open folder is, 0 to 1, or -1 when unknown.
    Q_PROPERTY(double diskUsed READ diskUsed NOTIFY freeChanged)
    Q_PROPERTY(QString notice READ notice NOTIFY noticeChanged)
    Q_PROPERTY(bool noticeIsError READ noticeIsError NOTIFY noticeChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY undoChanged)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY undoChanged)
    Q_PROPERTY(bool toastCanUndo READ toastCanUndo NOTIFY noticeChanged)
    Q_PROPERTY(QString undoText READ undoText NOTIFY undoChanged)
    Q_PROPERTY(QVariantList tabs READ tabs NOTIFY tabsChanged)
    Q_PROPERTY(int activeTab READ activeTab NOTIFY tabsChanged)
    Q_PROPERTY(int tabCount READ tabCount NOTIFY tabsChanged)
    Q_PROPERTY(QVariantList bookmarks READ bookmarks NOTIFY bookmarksChanged)
    // Files put aside to copy or move later: [{path, name, kind}].
    // What quick look shows (see Look::read), empty while it is closed.
    Q_PROPERTY(QVariantMap look READ look NOTIFY lookChanged)
    Q_PROPERTY(SpaceMap *spaceMap READ spaceMap CONSTANT)
    Q_PROPERTY(SpaceMap *secondarySpaceMap READ secondarySpaceMap CONSTANT)
    Q_PROPERTY(QVariantList shelf READ shelf NOTIFY shelfChanged)
    Q_PROPERTY(QStringList recentPaths READ recentPaths NOTIFY recentPathsChanged)
    Q_PROPERTY(QString measuredPath READ measuredPath NOTIFY folderSizeChanged)
    Q_PROPERTY(qint64 measuredBytes READ measuredBytes NOTIFY folderSizeChanged)
    Q_PROPERTY(int measuredItems READ measuredItems NOTIFY folderSizeChanged)
    // What the measured folder is made of, by kind of file.
    Q_PROPERTY(QVariantList measuredKinds READ measuredKinds NOTIFY folderSizeChanged)
    Q_PROPERTY(bool measuringSize READ measuringSize NOTIFY folderSizeChanged)
    Q_PROPERTY(QVariantMap previewInfo READ previewInfo NOTIFY previewInfoChanged)

public:
    // Tests pass their own settings file and a start folder, and no system bus.
    explicit Backend(const QString &settingsFile = {}, const QString &startPath = {}, bool useSystemBus = true,
                     QObject *parent = nullptr);
    ~Backend() override;

    FolderModel *model() { return &m_model; }
    FolderModel *secondaryModel() { return &m_secondaryModel; }
    FolderModel *activeModel() { return (m_splitView && m_activePane == 1) ? &m_secondaryModel : &m_model; }
    Drives *drives() { return &m_drives; }
    FileSearcher *searcher() { return &m_searcher; }
    QString path() const { return m_path; }
    QString secondaryPath() const { return m_secondaryPath; }
    QString activePath() const { return (m_splitView && m_activePane == 1) ? m_secondaryPath : m_path; }
    QVariantList pathParts() const;
    int navDirection() const { return m_navDirection; }
    bool canGoBack() const;
    bool canGoForward() const;
    bool canGoUp() const { return activePath() != "/"; }
    bool inTrash() const;
    int viewMode() const { return m_viewMode; }
    void setViewMode(int mode);
    bool sidebarVisible() const { return m_sidebarVisible; }
    void setSidebarVisible(bool visible);
    int sidebarWidth() const { return m_sidebarWidth; }
    void setSidebarWidth(int width);
    bool previewVisible() const { return m_previewVisible; }
    void setPreviewVisible(bool visible);
    bool splitView() const { return m_splitView; }
    void setSplitView(bool split);
    int activePane() const { return m_activePane; }
    void setActivePane(int pane);
    int gridSize() const { return m_gridSize; }
    void setGridSize(int size);
    bool restoreSession() const { return m_restoreSession; }
    void setRestoreSession(bool restore);
    bool clipboardHasFiles() const;
    bool busy() const { return m_busy > 0; }
    QVariantList jobs() const;
    int jobCount() const { return m_jobs.size(); }
    double totalProgress() const;
    qint64 freeBytes() const { return m_free; }
    double diskUsed() const { return m_diskUsed; }
    QString notice() const { return m_notice; }
    bool noticeIsError() const { return m_noticeIsError; }
    bool canUndo() const { return !m_undoStack.isEmpty(); }
    bool canRedo() const { return !m_redoStack.isEmpty(); }
    bool toastCanUndo() const { return m_toastUndo && !m_undoStack.isEmpty() && !m_notice.isEmpty() && !m_noticeIsError; }
    QString undoText() const { return m_undoStack.isEmpty() ? QString() : m_undoStack.last().label; }

    QVariantList tabs() const;
    int activeTab() const { return m_activeTab; }
    int tabCount() const { return m_tabs.size(); }
    QVariantList bookmarks() const;
    QVariantMap look() const { return m_look; }
    SpaceMap *spaceMap() { return &m_map; }
    SpaceMap *secondarySpaceMap() { return &m_secondaryMap; }
    QVariantList shelf() const;
    QStringList recentPaths() const { return m_recentPaths; }
    QString measuredPath() const { return m_measuredPath; }
    qint64 measuredBytes() const { return m_measuredBytes; }
    int measuredItems() const { return m_measuredItems; }
    QVariantList measuredKinds() const { return m_measuredKinds; }
    bool measuringSize() const { return m_measuringSize; }
    QVariantMap previewInfo() const { return m_previewInfo; }

    // A path or file:// address as another program hands it over.
    static QString pathFromArgument(const QString &argument, const QString &workingDirectory);
    // A file dialog or an extra window is not the session to come back to.
    void leaveSessionAlone() { m_ownsSession = false; }

    // Moving around.
    Q_INVOKABLE void goTo(const QString &where);
    Q_INVOKABLE void goToInPane(int pane, const QString &where);
    Q_INVOKABLE void revealPath(const QString &path);
    Q_INVOKABLE void back();
    Q_INVOKABLE void forward();
    Q_INVOKABLE void up();
    Q_INVOKABLE void refresh();
    Q_INVOKABLE QString placePath(const QString &id) const;
    // Reads the names of the folders inside `path` off the GUI thread, then
    // foldersListed says what they are.
    Q_INVOKABLE QVariantList rankEntries(const QString &typed, const QVariantList &entries, const QString &color) const;
    Q_INVOKABLE void listFolders(const QString &path);

    // Tabs.
    Q_INVOKABLE void newTab(const QString &where = {});
    Q_INVOKABLE void closeTab(int index = -1);
    Q_INVOKABLE void switchTab(int index);
    Q_INVOKABLE void nextTab();
    Q_INVOKABLE void prevTab();

    // Bookmarks.
    Q_INVOKABLE bool isBookmarked(const QString &path) const;
    Q_INVOKABLE void toggleBookmark(const QString &path = {});
    Q_INVOKABLE bool addBookmarks(const QStringList &paths);
    Q_INVOKABLE void removeBookmark(const QString &path);

    // The shelf.
    Q_INVOKABLE void shelve(const QStringList &paths);
    // Puts the selection on the shelf, or takes it off when all of it is there.
    Q_INVOKABLE void shelveSelected();
    Q_INVOKABLE void unshelve(const QString &path);
    Q_INVOKABLE void clearShelf();
    // Copies or moves everything on it into the open folder.
    Q_INVOKABLE void takeFromShelf(bool copy);

    // Opening.
    Q_INVOKABLE void activate(int row);
    Q_INVOKABLE void activateInPane(int pane, int row);
    Q_INVOKABLE void openSelected();
    Q_INVOKABLE void openInNewWindow(const QString &path);
    Q_INVOKABLE void openInOtherPane(const QString &path);
    Q_INVOKABLE void openTerminal(const QString &where = {});
    Q_INVOKABLE QVariantList appsForPath(const QString &path) const;
    Q_INVOKABLE void openWith(const QString &desktopPath, const QString &desktopId, const QStringList &paths, bool setDefault = false);

    // Changing things.
    Q_INVOKABLE void copySelected();
    Q_INVOKABLE void cutSelected();
    Q_INVOKABLE QStringList pasteConflicts(const QString &into = {}) const;
    Q_INVOKABLE void paste(const QString &into = {}, int conflictPolicy = 0);
    Q_INVOKABLE void dropPaths(const QStringList &paths, const QString &targetDir, bool copy = false, int conflictPolicy = 0);
    Q_INVOKABLE void copyToOtherPane();
    Q_INVOKABLE void moveToOtherPane();
    Q_INVOKABLE void cancelJob(int id);
    Q_INVOKABLE void duplicateSelected();
    // Marks the selection with a color, or takes the mark off.
    Q_INVOKABLE void markSelected(const QString &color);
    Q_INVOKABLE void copyPath(const QString &path = {});
    Q_INVOKABLE void trashSelected();
    Q_INVOKABLE void restoreSelected();
    Q_INVOKABLE void undoLastAction();
    Q_INVOKABLE void redoLastAction();
    Q_INVOKABLE void deleteSelected();
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE void compressSelected();
    Q_INVOKABLE void extractArchive(const QString &path);
    Q_INVOKABLE QString rename(const QString &path, const QString &newName);
    Q_INVOKABLE QVariantList previewBatchRename(const QStringList &paths, const QString &findText, const QString &replaceText,
                                                const QString &prefix, const QString &suffix, bool number, int startNumber) const;
    Q_INVOKABLE QString applyBatchRename(const QStringList &paths, const QString &findText, const QString &replaceText,
                                         const QString &prefix, const QString &suffix, bool number, int startNumber);
    Q_INVOKABLE QString newFolder(const QString &name);
    Q_INVOKABLE QString newFile(const QString &name);
    Q_INVOKABLE bool setExecutable(const QString &path, bool executable);
    // Why `name` can't be used in this folder, or an empty string when it can.
    Q_INVOKABLE QString nameError(const QString &name, const QString &original) const;

    Q_INVOKABLE void measureFolderSize(const QString &path);
    Q_INVOKABLE void requestPreview(const QString &path);
    // Reads what quick look shows of a file; an empty path lets go of it.
    Q_INVOKABLE void lookAt(const QString &path);
    Q_INVOKABLE QString pageSource(const QString &path, int page, const QString &stamp) const;
    Q_INVOKABLE void tintCode(QQuickTextDocument *document, const QString &suffix, const QColor &comment, const QColor &string,
                              const QColor &number, const QColor &keyword) const;
    Q_INVOKABLE QVariantMap properties(const QString &path) const;
    Q_INVOKABLE QVariantMap previewData(const QString &path) const;
    Q_INVOKABLE QVariantMap trashInfo(const QString &path) const;
    Q_INVOKABLE QString formatSize(qint64 bytes) const;
    // The stamp tells versions of a file apart, so an edited one is drawn anew.
    Q_INVOKABLE QString thumbSource(const QString &path, const QString &stamp = {}) const;
    // What is inside a folder, or on a text file's first page (see PeekProvider).
    Q_INVOKABLE QString peekSource(const QString &path, bool folder, const QColor &paper, const QColor &ink,
                                   const QString &stamp = {}) const;
    Q_INVOKABLE QString dragPreviewSource(const QStringList &paths) const;
    Q_INVOKABLE QString uriListForPaths(const QStringList &paths) const;

signals:
    void foldersListed(const QString &path, const QStringList &names);
    void pathChanged();
    void secondaryPathChanged();
    void activePathChanged();
    void historyChanged();
    void viewModeChanged();
    void sidebarVisibleChanged();
    void sidebarWidthChanged();
    void previewVisibleChanged();
    void splitViewChanged();
    void activePaneChanged();
    void gridSizeChanged();
    void restoreSessionChanged();
    void clipboardChanged();
    void busyChanged();
    void jobsChanged();
    void freeChanged();
    void noticeChanged();
    void undoChanged();
    void tabsChanged();
    void bookmarksChanged();
    void recentPathsChanged();
    void shelfChanged();
    void lookChanged();
    void folderSizeChanged();
    void previewInfoChanged();

private:
    struct Tab {
        QString path;
        QStringList history;
        int index = 0;
        QString filter;
    };
    struct UndoAction {
        enum Kind { Rename, Move, Trash, NewFolder, NewFile };
        Kind kind = Rename;
        QString label;
        QList<QPair<QString, QString>> pairs; // {source/before, destination/after}
    };
    struct ActiveJob {
        int id = 0;
        QString label;
        QString currentFile;
        qint64 doneBytes = 0;
        qint64 totalBytes = 0;
        QElapsedTimer timer;
        std::shared_ptr<std::atomic_bool> cancelled;
    };
    struct JobResult {
        int done = 0;
        bool cancelled = false;
        QString error;
        QStringList created;
        QList<QPair<QString, QString>> movedPairs;
    };

    QString normalized(const QString &input) const;
    void navigate(const QString &path, int direction = 0, bool record = true);
    void navigateSecondary(const QString &path);
    void recordRecent(const QString &path);
    void syncActiveTab();
    void saveSession();
    void saveBookmarks();
    void setShelf(QStringList paths);
    // Forgets what is no longer where it was.
    void tidyShelf();
    void syncClipboardCut();
    void refreshFree();
    void notify(const QString &text, bool isError = false, bool toastUndo = false);
    void pushUndo(UndoAction action);
    void reloadIfShowing(const QString &dir);
    int beginTransferJob(const QString &label, qint64 totalBytes, std::shared_ptr<std::atomic_bool> cancelFlag);
    void updateTransferJob(int id, qint64 doneBytes, const QString &currentFile);
    void setTransferTotal(int id, qint64 totalBytes);
    void finishTransferJob(int id);
    void startTransfer(const QStringList &sources, const QString &target, bool copy, int conflictPolicy, bool pasted);
    void trashPaths(const QStringList &paths);
    void runJob(std::function<JobResult()> work, std::function<void(const JobResult &)> finished);
    void setBusy(int delta);
    void putOnClipboard(bool cut);
    void restoreTrashPaths(const QStringList &trashPaths);
    QString trashFolder() const;
    QString trashInfoFolder() const;

    FolderModel m_model;
    FolderModel m_secondaryModel;
    Drives m_drives;
    SpaceMap m_map, m_secondaryMap;
    QVariantMap m_look;
    quint64 m_lookGen = 0;
    FileSearcher m_searcher;
    std::unique_ptr<QSettings> m_settings;
    QString m_path;
    QStringList m_history;
    int m_index = -1;
    QString m_secondaryPath;
    QStringList m_secondaryHistory;
    int m_secondaryIndex = -1;
    int m_navDirection = 0;
    QList<Tab> m_tabs;
    int m_activeTab = 0;
    QStringList m_bookmarks;
    QStringList m_shelf;
    QStringList m_recentPaths;
    int m_viewMode = 0;
    bool m_sidebarVisible = true;
    int m_sidebarWidth = 240;
    bool m_previewVisible = false;
    bool m_splitView = false;
    int m_activePane = 0;
    int m_gridSize = 112;
    bool m_restoreSession = true;
    bool m_ownsSession = true;
    int m_busy = 0;
    int m_nextJobId = 1;
    QList<ActiveJob> m_jobs;
    qint64 m_free = -1;
    double m_diskUsed = -1;
    QString m_notice;
    bool m_noticeIsError = false;
    bool m_toastUndo = false;
    QList<UndoAction> m_undoStack;
    QList<UndoAction> m_redoStack;
    QTimer m_noticeTimer;
    QString m_measuredPath;
    qint64 m_measuredBytes = -1;
    int m_measuredItems = 0;
    QVariantList m_measuredKinds;
    bool m_measuringSize = false;
    std::shared_ptr<std::atomic_bool> m_measureCancel;
    QFutureWatcher<QPair<QString, FileOps::MeasureResult>> m_measureWatcher;
    QVariantMap m_previewInfo;
    quint64 m_previewGen = 0;
    QFutureWatcher<QPair<quint64, QVariantMap>> m_previewWatcher;
};

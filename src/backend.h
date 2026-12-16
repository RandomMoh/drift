#pragma once

#include <QObject>
#include <QSettings>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <functional>
#include <memory>

#include "drives.h"
#include "foldermodel.h"

// Where the window is, what it can do there, and the work that follows a click.
class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(FolderModel *model READ model CONSTANT)
    Q_PROPERTY(Drives *drives READ drives CONSTANT)
    Q_PROPERTY(QString path READ path NOTIFY pathChanged)
    Q_PROPERTY(QVariantList pathParts READ pathParts NOTIFY pathChanged)
    Q_PROPERTY(bool canGoBack READ canGoBack NOTIFY historyChanged)
    Q_PROPERTY(bool canGoForward READ canGoForward NOTIFY historyChanged)
    Q_PROPERTY(bool canGoUp READ canGoUp NOTIFY pathChanged)
    Q_PROPERTY(bool inTrash READ inTrash NOTIFY pathChanged)
    Q_PROPERTY(int viewMode READ viewMode WRITE setViewMode NOTIFY viewModeChanged)
    Q_PROPERTY(bool clipboardHasFiles READ clipboardHasFiles NOTIFY clipboardChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(qint64 freeBytes READ freeBytes NOTIFY freeChanged)
    Q_PROPERTY(QString notice READ notice NOTIFY noticeChanged)
    Q_PROPERTY(bool noticeIsError READ noticeIsError NOTIFY noticeChanged)

public:
    // Tests pass their own settings file and a start folder, and no system bus.
    explicit Backend(const QString &settingsFile = {}, const QString &startPath = {}, bool useSystemBus = true,
                     QObject *parent = nullptr);

    FolderModel *model() { return &m_model; }
    Drives *drives() { return &m_drives; }
    QString path() const { return m_path; }
    QVariantList pathParts() const;
    bool canGoBack() const { return m_index > 0; }
    bool canGoForward() const { return m_index + 1 < m_history.size(); }
    bool canGoUp() const { return m_path != "/"; }
    bool inTrash() const;
    int viewMode() const { return m_viewMode; }
    void setViewMode(int mode);
    bool clipboardHasFiles() const;
    bool busy() const { return m_busy > 0; }
    qint64 freeBytes() const { return m_free; }
    QString notice() const { return m_notice; }
    bool noticeIsError() const { return m_noticeIsError; }

    // Moving around.
    Q_INVOKABLE void goTo(const QString &where);
    Q_INVOKABLE void back();
    Q_INVOKABLE void forward();
    Q_INVOKABLE void up();
    Q_INVOKABLE void refresh();
    Q_INVOKABLE QString placePath(const QString &id) const;

    // Opening.
    Q_INVOKABLE void activate(int row);
    Q_INVOKABLE void openSelected();
    Q_INVOKABLE void openInNewWindow(const QString &path);
    Q_INVOKABLE void openTerminal();

    // Changing things.
    Q_INVOKABLE void copySelected();
    Q_INVOKABLE void cutSelected();
    Q_INVOKABLE void paste(const QString &into = {});
    Q_INVOKABLE void trashSelected();
    Q_INVOKABLE void deleteSelected();
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE QString rename(const QString &path, const QString &newName);
    Q_INVOKABLE QString newFolder(const QString &name);
    // Why `name` can't be used in this folder, or an empty string when it can.
    Q_INVOKABLE QString nameError(const QString &name, const QString &original) const;

    Q_INVOKABLE QVariantMap properties(const QString &path) const;
    Q_INVOKABLE QString formatSize(qint64 bytes) const;
    Q_INVOKABLE QString thumbSource(const QString &path) const;

signals:
    void pathChanged();
    void historyChanged();
    void viewModeChanged();
    void clipboardChanged();
    void busyChanged();
    void freeChanged();
    void noticeChanged();

private:
    struct JobResult {
        int done = 0;
        QString error;
        QStringList created;
    };

    QString normalized(const QString &input) const;
    void navigate(const QString &path);
    void refreshFree();
    void notify(const QString &text, bool isError = false);
    void runJob(std::function<JobResult()> work, std::function<void(const JobResult &)> finished);
    void setBusy(int delta);
    void putOnClipboard(bool cut);
    QString trashFolder() const;

    FolderModel m_model;
    Drives m_drives;
    std::unique_ptr<QSettings> m_settings;
    QString m_path;
    QStringList m_history;
    int m_index = -1;
    int m_viewMode = 0;
    int m_busy = 0;
    qint64 m_free = -1;
    QString m_notice;
    bool m_noticeIsError = false;
    QTimer m_noticeTimer;
};

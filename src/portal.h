#pragma once

#include <QDBusAbstractAdaptor>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

class Theme;
class Translator;

// Implements org.freedesktop.FileManager1 so "Show in Folder" / "Reveal" calls
// from browsers, editors, and desktop apps route straight into Drift.
class FileManagerService : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.FileManager1")

public:
    explicit FileManagerService(QObject *parent = nullptr);
    bool registerOnBus();

public slots:
    Q_SCRIPTABLE void ShowFolders(const QStringList &uris, const QString &startupId);
    Q_SCRIPTABLE void ShowItems(const QStringList &uris, const QString &startupId);
    Q_SCRIPTABLE void ShowItemProperties(const QStringList &uris, const QString &startupId);

signals:
    void showFoldersRequested(const QStringList &paths);
    void showItemsRequested(const QStringList &paths);
    void showPropertiesRequested(const QString &path);
};

// State & actions exposed to one ChooserWindow.qml instance.
class ChooserSession : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString mode READ mode CONSTANT)
    Q_PROPERTY(QString title READ title CONSTANT)
    Q_PROPERTY(QString acceptLabel READ acceptLabel CONSTANT)
    Q_PROPERTY(bool multiple READ multiple CONSTANT)
    Q_PROPERTY(bool directory READ directory CONSTANT)
    Q_PROPERTY(QString initialName READ initialName CONSTANT)
    Q_PROPERTY(QStringList saveFiles READ saveFiles CONSTANT)
    Q_PROPERTY(QVariantList filters READ filters CONSTANT)
    Q_PROPERTY(int activeFilter READ activeFilter WRITE setActiveFilter NOTIFY activeFilterChanged)

public:
    struct Filter {
        QString label;
        QStringList globs;
        QStringList mimes;
        QVariant raw;
    };

    ChooserSession(QString mode, QString title, QString acceptLabel, bool multiple, bool directory,
                   QString initialName, QStringList saveFiles, QList<Filter> filters, int activeFilter,
                   QObject *parent = nullptr);

    QString mode() const { return m_mode; }
    QString title() const { return m_title; }
    QString acceptLabel() const { return m_acceptLabel; }
    bool multiple() const { return m_multiple; }
    bool directory() const { return m_directory; }
    QString initialName() const { return m_initialName; }
    QStringList saveFiles() const { return m_saveFiles; }
    QVariantList filters() const;
    int activeFilter() const { return m_activeFilter; }
    void setActiveFilter(int index);

    Q_INVOKABLE QStringList currentGlobs() const;
    Q_INVOKABLE QStringList currentMimes() const;
    Q_INVOKABLE bool fileExists(const QString &path) const;
    Q_INVOKABLE void acceptPaths(const QStringList &paths);
    Q_INVOKABLE void cancel();

signals:
    void activeFilterChanged();
    void completed(uint response, const QVariantMap &results);

private:
    void finish(uint response, const QVariantMap &results);

    QString m_mode;
    QString m_title;
    QString m_acceptLabel;
    bool m_multiple = false;
    bool m_directory = false;
    QString m_initialName;
    QStringList m_saveFiles;
    QList<Filter> m_filters;
    int m_activeFilter = 0;
    bool m_finished = false;
};

// Implements org.freedesktop.impl.portal.FileChooser for xdg-desktop-portal.
class FileChooserPortal : public QObject {
    Q_OBJECT

public:
    FileChooserPortal(Theme *theme, Translator *translator, QObject *parent = nullptr);
    bool registerOnBus();

    // Parse portal filter structures (exposed for unit tests).
    static QString decodePortalBytes(const QVariant &v);
    static QList<ChooserSession::Filter> parseFilters(const QVariant &v);

    uint handleOpenFile(const QDBusObjectPath &handle, const QString &appId, const QString &parentWindow,
                        const QString &title, const QVariantMap &options, const QDBusMessage &message,
                        QVariantMap &results);
    uint handleSaveFile(const QDBusObjectPath &handle, const QString &appId, const QString &parentWindow,
                        const QString &title, const QVariantMap &options, const QDBusMessage &message,
                        QVariantMap &results);
    uint handleSaveFiles(const QDBusObjectPath &handle, const QString &appId, const QString &parentWindow,
                         const QString &title, const QVariantMap &options, const QDBusMessage &message,
                         QVariantMap &results);

private:
    void launchChooser(const QDBusObjectPath &handle, const QString &mode, const QString &title,
                       const QVariantMap &options, const QDBusMessage &message);

    Theme *m_theme = nullptr;
    Translator *m_translator = nullptr;
};

class FileChooserAdaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.FileChooser")

public:
    explicit FileChooserAdaptor(FileChooserPortal *parent) : QDBusAbstractAdaptor(parent), m_portal(parent) {}

public slots:
    uint OpenFile(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window,
                  const QString &title, const QVariantMap &options, const QDBusMessage &message, QVariantMap &results) {
        return m_portal->handleOpenFile(handle, app_id, parent_window, title, options, message, results);
    }
    uint SaveFile(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window,
                  const QString &title, const QVariantMap &options, const QDBusMessage &message, QVariantMap &results) {
        return m_portal->handleSaveFile(handle, app_id, parent_window, title, options, message, results);
    }
    uint SaveFiles(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window,
                   const QString &title, const QVariantMap &options, const QDBusMessage &message, QVariantMap &results) {
        return m_portal->handleSaveFiles(handle, app_id, parent_window, title, options, message, results);
    }

private:
    FileChooserPortal *m_portal = nullptr;
};

#include "portal.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDir>
#include <QFileInfo>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QUrl>

#include "backend.h"
#include "dragpreview.h"
#include "theme.h"
#include "look.h"
#include "peek.h"
#include "thumbnails.h"
#include "translator.h"

namespace {

QStringList urisToLocalPaths(const QStringList &uris) {
    QStringList out;
    for (const QString &u : uris) {
        if (u.startsWith(QLatin1String("file://"))) {
            const QString local = QUrl(u).toLocalFile();
            if (!local.isEmpty())
                out << QDir::cleanPath(local);
        } else if (u.startsWith(QLatin1Char('/'))) {
            out << QDir::cleanPath(u);
        }
    }
    return out;
}

class PortalRequest : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Request")

public:
    explicit PortalRequest(QObject *parent = nullptr) : QObject(parent) {}

public slots:
    Q_SCRIPTABLE void Close() { emit closeRequested(); }

signals:
    void closeRequested();
};

} // namespace

// FileManagerService (org.freedesktop.FileManager1)

FileManagerService::FileManagerService(QObject *parent) : QObject(parent) {}

bool FileManagerService::registerOnBus() {
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return false;
    bus.registerObject(QStringLiteral("/org/freedesktop/FileManager1"), this, QDBusConnection::ExportScriptableSlots);
    return bus.registerService(QStringLiteral("org.freedesktop.FileManager1"));
}

void FileManagerService::ShowFolders(const QStringList &uris, const QString &) {
    const QStringList paths = urisToLocalPaths(uris);
    if (!paths.isEmpty())
        emit showFoldersRequested(paths);
}

void FileManagerService::ShowItems(const QStringList &uris, const QString &) {
    const QStringList paths = urisToLocalPaths(uris);
    if (!paths.isEmpty())
        emit showItemsRequested(paths);
}

void FileManagerService::ShowItemProperties(const QStringList &uris, const QString &) {
    const QStringList paths = urisToLocalPaths(uris);
    if (!paths.isEmpty())
        emit showPropertiesRequested(paths.first());
}

// ChooserSession

ChooserSession::ChooserSession(QString mode, QString title, QString acceptLabel, bool multiple, bool directory,
                               QString initialName, QStringList saveFiles, QList<Filter> filters, int activeFilter,
                               QObject *parent)
    : QObject(parent),
      m_mode(std::move(mode)),
      m_title(std::move(title)),
      m_acceptLabel(std::move(acceptLabel)),
      m_multiple(multiple),
      m_directory(directory),
      m_initialName(std::move(initialName)),
      m_saveFiles(std::move(saveFiles)),
      m_filters(std::move(filters)),
      m_activeFilter(std::clamp(activeFilter, 0, std::max(0, int(m_filters.size()) - 1))) {}

QVariantList ChooserSession::filters() const {
    QVariantList out;
    for (const Filter &f : m_filters)
        out << QVariantMap{{QStringLiteral("label"), f.label}, {QStringLiteral("globs"), f.globs}, {QStringLiteral("mimes"), f.mimes}};
    return out;
}

void ChooserSession::setActiveFilter(int index) {
    if (index < 0 || index >= m_filters.size() || index == m_activeFilter)
        return;
    m_activeFilter = index;
    emit activeFilterChanged();
}

QStringList ChooserSession::currentGlobs() const {
    return (m_activeFilter >= 0 && m_activeFilter < m_filters.size()) ? m_filters.at(m_activeFilter).globs : QStringList{};
}

QStringList ChooserSession::currentMimes() const {
    return (m_activeFilter >= 0 && m_activeFilter < m_filters.size()) ? m_filters.at(m_activeFilter).mimes : QStringList{};
}

bool ChooserSession::fileExists(const QString &path) const {
    return QFileInfo::exists(path);
}

void ChooserSession::acceptPaths(const QStringList &paths) {
    QStringList uris;
    uris.reserve(paths.size());
    for (const QString &p : paths) {
        if (!p.isEmpty())
            uris << QUrl::fromLocalFile(QDir::cleanPath(p)).toString(QUrl::FullyEncoded);
    }
    if (uris.isEmpty()) {
        cancel();
        return;
    }
    QVariantMap res;
    res.insert(QStringLiteral("uris"), uris);
    if (m_activeFilter >= 0 && m_activeFilter < m_filters.size() && m_filters.at(m_activeFilter).raw.isValid())
        res.insert(QStringLiteral("current_filter"), m_filters.at(m_activeFilter).raw);
    finish(0, res);
}

void ChooserSession::cancel() {
    finish(1, {});
}

void ChooserSession::finish(uint response, const QVariantMap &results) {
    if (m_finished)
        return;
    m_finished = true;
    emit completed(response, results);
}

// FileChooserPortal (org.freedesktop.impl.portal.FileChooser)

FileChooserPortal::FileChooserPortal(Theme *theme, Translator *translator, QObject *parent)
    : QObject(parent), m_theme(theme), m_translator(translator) {
    new FileChooserAdaptor(this);
}

bool FileChooserPortal::registerOnBus() {
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return false;
    if (!bus.registerObject(QStringLiteral("/org/freedesktop/portal/desktop"), this))
        return false;
    return bus.registerService(QStringLiteral("org.freedesktop.impl.portal.desktop.drift"));
}

QString FileChooserPortal::decodePortalBytes(const QVariant &v) {
    QByteArray raw;
    if (v.metaType().id() == QMetaType::QByteArray) {
        raw = v.toByteArray();
    } else if (v.canConvert<QDBusArgument>()) {
        const QDBusArgument arg = v.value<QDBusArgument>();
        arg >> raw;
    } else if (v.metaType().id() == QMetaType::QString) {
        return v.toString();
    }
    while (!raw.isEmpty() && raw.endsWith('\0'))
        raw.chop(1);
    return QString::fromUtf8(raw);
}

QList<ChooserSession::Filter> FileChooserPortal::parseFilters(const QVariant &v) {
    QList<ChooserSession::Filter> out;
    if (!v.isValid() || !v.canConvert<QDBusArgument>())
        return out;
    const QDBusArgument outer = v.value<QDBusArgument>();
    if (outer.currentType() != QDBusArgument::ArrayType)
        return out;
    outer.beginArray();
    while (!outer.atEnd()) {
        ChooserSession::Filter f;
        outer.beginStructure();
        outer >> f.label;
        outer.beginArray();
        while (!outer.atEnd()) {
            uint type = 0;
            QString pattern;
            outer.beginStructure();
            outer >> type >> pattern;
            outer.endStructure();
            if (type == 0)
                f.globs << pattern;
            else if (type == 1)
                f.mimes << pattern;
        }
        outer.endArray();
        outer.endStructure();
        if (!f.label.isEmpty() || !f.globs.isEmpty() || !f.mimes.isEmpty())
            out << f;
    }
    outer.endArray();
    return out;
}

uint FileChooserPortal::handleOpenFile(const QDBusObjectPath &handle, const QString &, const QString &,
                                       const QString &title, const QVariantMap &options, const QDBusMessage &message,
                                       QVariantMap &) {
    message.setDelayedReply(true);
    launchChooser(handle, QStringLiteral("open"), title, options, message);
    return 0;
}

uint FileChooserPortal::handleSaveFile(const QDBusObjectPath &handle, const QString &, const QString &,
                                       const QString &title, const QVariantMap &options, const QDBusMessage &message,
                                       QVariantMap &) {
    message.setDelayedReply(true);
    launchChooser(handle, QStringLiteral("save"), title, options, message);
    return 0;
}

uint FileChooserPortal::handleSaveFiles(const QDBusObjectPath &handle, const QString &, const QString &,
                                        const QString &title, const QVariantMap &options, const QDBusMessage &message,
                                        QVariantMap &) {
    message.setDelayedReply(true);
    launchChooser(handle, QStringLiteral("saveFiles"), title, options, message);
    return 0;
}

void FileChooserPortal::launchChooser(const QDBusObjectPath &handle, const QString &mode, const QString &title,
                                      const QVariantMap &options, const QDBusMessage &message) {
    const bool multiple = options.value(QStringLiteral("multiple")).toBool();
    const bool directory = options.value(QStringLiteral("directory")).toBool() || mode == QLatin1String("saveFiles");
    const QString acceptLabel = options.value(QStringLiteral("accept_label")).toString();
    QString initialName = options.value(QStringLiteral("current_name")).toString();

    QString startFolder = decodePortalBytes(options.value(QStringLiteral("current_folder")));
    const QString currentFile = decodePortalBytes(options.value(QStringLiteral("current_file")));
    if (!currentFile.isEmpty()) {
        const QFileInfo cfi(currentFile);
        if (startFolder.isEmpty())
            startFolder = cfi.absolutePath();
        if (initialName.isEmpty())
            initialName = cfi.fileName();
    }
    if (startFolder.isEmpty() || !QFileInfo(startFolder).isDir())
        startFolder = QDir::homePath();

    QStringList saveFiles;
    if (options.contains(QStringLiteral("files")) && options.value(QStringLiteral("files")).canConvert<QDBusArgument>()) {
        const QDBusArgument arg = options.value(QStringLiteral("files")).value<QDBusArgument>();
        if (arg.currentType() == QDBusArgument::ArrayType) {
            arg.beginArray();
            while (!arg.atEnd()) {
                QByteArray raw;
                arg >> raw;
                while (!raw.isEmpty() && raw.endsWith('\0'))
                    raw.chop(1);
                if (!raw.isEmpty())
                    saveFiles << QString::fromUtf8(raw);
            }
            arg.endArray();
        }
    }

    QList<ChooserSession::Filter> filters = parseFilters(options.value(QStringLiteral("filters")));
    if (!filters.isEmpty()) {
        bool hasAll = false;
        for (const auto &f : filters) {
            if (f.globs.contains(QStringLiteral("*")) || f.globs.contains(QStringLiteral("*.*")))
                hasAll = true;
        }
        if (!hasAll)
            filters << ChooserSession::Filter{QObject::tr("All files"), {QStringLiteral("*")}, {}, {}};
    }

    QString displayTitle = title;
    if (displayTitle.isEmpty()) {
        if (mode == QLatin1String("save") || mode == QLatin1String("saveFiles"))
            displayTitle = QObject::tr("Save");
        else if (directory)
            displayTitle = QObject::tr("Select folder");
        else
            displayTitle = QObject::tr("Open");
    }
    QString btnLabel = acceptLabel;
    if (btnLabel.isEmpty()) {
        if (mode == QLatin1String("save") || mode == QLatin1String("saveFiles"))
            btnLabel = QObject::tr("Save");
        else if (directory)
            btnLabel = QObject::tr("Select");
        else
            btnLabel = QObject::tr("Open");
    }

    auto *backend = new Backend({}, startFolder, true, this);
    backend->leaveSessionAlone();
    auto *session = new ChooserSession(mode, displayTitle, btnLabel, multiple, directory, initialName, saveFiles, filters, 0, this);
    auto *engine = new QQmlApplicationEngine(this);
    auto *reqObj = new PortalRequest(this);

    auto bus = QDBusConnection::sessionBus();
    const QString handlePath = handle.path();
    if (!handlePath.isEmpty())
        bus.registerObject(handlePath, reqObj, QDBusConnection::ExportScriptableSlots);

    backend->model()->setDirectoriesOnly(directory);
    backend->model()->setGlobFilters(session->currentGlobs());
    backend->model()->setMimeFilters(session->currentMimes());
    connect(session, &ChooserSession::activeFilterChanged, backend, [backend, session] {
        backend->model()->setGlobFilters(session->currentGlobs());
        backend->model()->setMimeFilters(session->currentMimes());
    });

    engine->addImageProvider("thumb", new ThumbnailProvider);
    engine->addImageProvider("peek", new PeekProvider);
    engine->addImageProvider("page", new PageProvider);
    engine->addImageProvider("drag", new DragPreviewProvider(m_theme));
    if (m_translator)
        connect(m_translator, &Translator::changed, engine, &QQmlEngine::retranslate);
    engine->rootContext()->setContextProperty("translator", m_translator);
    engine->rootContext()->setContextProperty("theme", m_theme);
    engine->rootContext()->setContextProperty("backend", backend);
    engine->rootContext()->setContextProperty("chooser", session);
    engine->load(QUrl(QStringLiteral("qrc:/ChooserWindow.qml")));

    auto cleanupAndReply = [this, handlePath, message, engine, backend, session, reqObj](uint code, const QVariantMap &res) {
        auto sessionBus = QDBusConnection::sessionBus();
        if (!handlePath.isEmpty())
            sessionBus.unregisterObject(handlePath);
        sessionBus.send(message.createReply({QVariant::fromValue<uint>(code), QVariant::fromValue<QVariantMap>(res)}));
        for (QObject *root : engine->rootObjects()) {
            if (auto *win = qobject_cast<QQuickWindow *>(root))
                win->close();
        }
        engine->deleteLater();
        backend->deleteLater();
        session->deleteLater();
        reqObj->deleteLater();
    };

    if (engine->rootObjects().isEmpty()) {
        cleanupAndReply(2, {});
        return;
    }

    connect(session, &ChooserSession::completed, this, cleanupAndReply, Qt::SingleShotConnection);
    connect(reqObj, &PortalRequest::closeRequested, session, [session] { session->cancel(); });
    if (auto *win = qobject_cast<QQuickWindow *>(engine->rootObjects().constFirst())) {
        connect(win, &QQuickWindow::closing, session, [session] { session->cancel(); });
        win->raise();
        win->requestActivate();
    }
}

#include "portal.moc"

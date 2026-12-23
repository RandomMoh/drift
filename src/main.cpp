// drift — a point-and-click file manager that follows the Omarchy theme.

#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QIcon>
#include <QKeySequence>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>
#include <QUrl>

#include "backend.h"
#include "dragpreview.h"
#include "look.h"
#include "peek.h"
#include "portal.h"
#include "theme.h"
#include "thumbnails.h"
#include "translator.h"

int main(int argc, char *argv[]) {
    QGuiApplication app(argc, argv);
    app.setApplicationName("drift");
    app.setApplicationVersion("0.2.0");

    app.setDesktopFileName("drift");
    app.setWindowIcon(QIcon::fromTheme("drift", QIcon(":/drift.svg")));

    QQuickStyle::setStyle("Material");

    const QStringList args = app.arguments().mid(1);
    const bool chooserMode = args.contains(QStringLiteral("--chooser")) || args.contains(QStringLiteral("chooser"));
    const bool fmServiceMode = args.contains(QStringLiteral("--file-manager-service"));
    const bool forceNewWindow = args.contains(QStringLiteral("--new-window"));
    // Launchers pass file:// addresses, terminals pass paths, and either can be several.
    QStringList places;
    for (const QString &a : args)
        if (!a.startsWith(QLatin1Char('-')) && a != QLatin1String("chooser"))
            places << Backend::pathFromArgument(a, QDir::currentPath());

    if (chooserMode) {
        app.setQuitOnLastWindowClosed(false);
        Translator translator;
        app.installTranslator(&translator);
        Theme theme;
        FileChooserPortal portal(&theme, &translator);
        if (!portal.registerOnBus())
            return 1;
        return app.exec();
    }

    const bool lookMode = !qEnvironmentVariable("OMARCHY_LOOK_SCREENSHOT").isEmpty();
    const QString serverName = QStringLiteral("drift-instance-") + qEnvironmentVariable("USER", QStringLiteral("default"));

    // Route launches to an existing Drift window as a new tab unless --new-window is given.
    if (!lookMode && !forceNewWindow && !fmServiceMode) {
        QLocalSocket client;
        client.connectToServer(serverName);
        if (client.waitForConnected(150)) {
            // One path a line, percent-encoded so a name may hold a newline.
            for (const QString &place : std::as_const(places))
                client.write(place.toUtf8().toPercentEncoding("/") + '\n');
            client.write("\n");
            client.flush();
            client.waitForBytesWritten(300);
            return 0;
        }
    }

    Translator translator;
    app.installTranslator(&translator);

    Theme theme;
    const QString first = places.value(0);
    Backend backend({}, QFileInfo(first).isFile() ? QString() : first);
    if (forceNewWindow)
        backend.leaveSessionAlone();
    if (QFileInfo(first).isFile())
        backend.revealPath(first);
    for (const QString &place : places.mid(1))
        if (QFileInfo(place).isDir())
            backend.newTab(place);

    QQmlApplicationEngine engine;
    engine.addImageProvider("thumb", new ThumbnailProvider);
    engine.addImageProvider("peek", new PeekProvider);
    engine.addImageProvider("page", new PageProvider);
    engine.addImageProvider("drag", new DragPreviewProvider(&theme));
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;

    auto raiseWindow = [&engine] {
        if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst())) {
            window->show();
            window->raise();
            window->requestActivate();
        }
    };

    FileManagerService fmService;
    if (!lookMode) {
        fmService.registerOnBus();
        QObject::connect(&fmService, &FileManagerService::showFoldersRequested, &app, [&backend, raiseWindow](const QStringList &paths) {
            for (int i = 0; i < paths.size(); ++i) {
                if (i == 0 && backend.tabCount() == 1)
                    backend.goTo(paths.at(i));
                else
                    backend.newTab(paths.at(i));
            }
            raiseWindow();
        });
        QObject::connect(&fmService, &FileManagerService::showItemsRequested, &app, [&backend, raiseWindow](const QStringList &paths) {
            if (!paths.isEmpty())
                backend.revealPath(paths.first());
            raiseWindow();
        });
        QObject::connect(&fmService, &FileManagerService::showPropertiesRequested, &app, [&backend, &engine, raiseWindow](const QString &path) {
            if (!path.isEmpty()) {
                backend.revealPath(path);
                if (QObject *root = engine.rootObjects().constFirst())
                    QMetaObject::invokeMethod(root, "showProperties", Q_ARG(QVariant, path));
            }
            raiseWindow();
        });
    }

    QLocalServer ipcServer;
    if (!lookMode && !forceNewWindow) {
        QLocalServer::removeServer(serverName);
        if (ipcServer.listen(serverName)) {
            QObject::connect(&ipcServer, &QLocalServer::newConnection, &app, [&ipcServer, &backend, raiseWindow] {
                while (auto *sock = ipcServer.nextPendingConnection()) {
                    auto receive = [sock, &backend, raiseWindow] {
                        while (sock->canReadLine()) {
                            const QByteArray line = sock->readLine().chopped(1);
                            if (line.isEmpty()) {
                                raiseWindow();
                                sock->disconnectFromServer();
                                return;
                            }
                            const QString target = QString::fromUtf8(QByteArray::fromPercentEncoding(line));
                            if (QFileInfo(target).isDir())
                                backend.newTab(target);
                            else if (QFileInfo::exists(target))
                                backend.revealPath(target);
                        }
                    };
                    QObject::connect(sock, &QLocalSocket::readyRead, sock, receive);
                    receive();
                    QObject::connect(sock, &QLocalSocket::disconnected, sock, &QObject::deleteLater);
                }
            });
        }
    }

    // `omarchy agent look app` runs the app offscreen with these set.
    if (const QString shot = qEnvironmentVariable("OMARCHY_LOOK_SCREENSHOT"); !shot.isEmpty()) {
        const QStringList size = qEnvironmentVariable("OMARCHY_LOOK_SIZE").split('x');
        if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()); window && size.size() == 2)
            window->resize(size[0].toInt(), size[1].toInt());
        const QStringList keys = qEnvironmentVariable("OMARCHY_LOOK_KEYS").split(' ', Qt::SkipEmptyParts);
        for (int i = 0; i < keys.size(); ++i) {
            QTimer::singleShot(800 + i * 300, &app, [&engine, key = QKeySequence(keys[i])] {
                for (QObject *shortcut : engine.rootObjects().constFirst()->findChildren<QObject *>()) {
                    if (qstrcmp(shortcut->metaObject()->className(), "QQuickShortcut") == 0
                        && shortcut->property("enabled").toBool()
                        && QKeySequence(shortcut->property("sequence").toString()) == key) {
                        QMetaObject::invokeMethod(shortcut, "activated");
                        break;
                    }
                }
            });
        }
        const int delay = qEnvironmentVariableIsSet("OMARCHY_LOOK_DELAY_MS") ? qEnvironmentVariableIntValue("OMARCHY_LOOK_DELAY_MS") : 1500;
        QTimer::singleShot(800 + keys.size() * 300 + delay, &app, [&engine, shot] {
            if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()))
                window->grabWindow().save(shot);
            QCoreApplication::quit();
        });
    }

    return app.exec();
}

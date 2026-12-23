#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QStorageInfo>
#include <QTemporaryDir>
#include <QtTest>
#include <memory>
#include <csignal>
#include <filesystem>
#include <sys/resource.h>

#include "backend.h"
#include "desktopapps.h"
#include "drives.h"
#include "fileops.h"
#include "foldermodel.h"
#include "fuzzy.h"
#include "kinds.h"
#include "dragpreview.h"
#include "look.h"
#include "marks.h"
#include "peek.h"
#include "portal.h"
#include "searcher.h"
#include "spacemap.h"
#include "theme.h"
#include "thumbnails.h"
#include "translator.h"

namespace {

bool write(const QString &path, const QByteArray &contents) {
    QFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size();
}

// A folder with these files (a trailing slash makes a folder) in it.
void populate(const QString &root, const QStringList &names) {
    for (const QString &name : names) {
        if (name.endsWith('/'))
            QDir().mkpath(root + '/' + name);
        else
            write(root + '/' + name, QByteArray(name.size(), 'x'));
    }
}

QStringList namesOf(const FolderModel &model) {
    QStringList names;
    for (int i = 0; i < model.count(); ++i)
        names << model.data(model.index(i, 0), FolderModel::NameRole).toString();
    return names;
}

int lines(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll().count('\n') : 0;
}

// The window's item with this objectName. What a Repeater, ListView or Loader
// makes isn't a QObject child of the window, so findChild never finds it; walk
// the items instead. Popups aren't items: find those with findChild.
QQuickItem *item(QQuickItem *from, const QString &name) {
    for (auto *child : from->childItems()) {
        if (child->objectName() == name)
            return child;
        if (auto *found = item(child, name))
            return found;
    }
    return nullptr;
}

// A hyprctl that answers with response.json beside it and counts its calls.
QString fakeHyprctl(const QString &directory) {
    const QString command = directory + "/hyprctl";
    write(command, "#!/bin/bash\necho >> '" + directory.toUtf8() + "/calls'\ncat '" + directory.toUtf8()
                       + "/response.json'\n");
    QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    return command;
}

QJsonObject readCatalog(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.readAll()).object() : QJsonObject();
}

// The placeholders in a text, sorted: %1 to %99, and the count (%n, %Ln).
QStringList placeholders(const QString &text) {
    static const QRegularExpression placeholder("%L?(?:[1-9][0-9]?|n)");
    QStringList found;
    for (auto it = placeholder.globalMatch(text); it.hasNext();)
        found << it.next().captured();
    found.sort();
    return found;
}

// Every text the sources hand to qsTr() or tr(), and whether a call passes it
// a count. It walks the code a token at a time, so a string never hides a
// comment or the other way round, C++'s adjacent literals join, and QML's
// single quotes count. A text that isn't a literal can't be in a catalog.
QMap<QString, bool> translatables(const QString &folder, QStringList *problems) {
    QMap<QString, bool> found;
    for (const QFileInfo &info : QDir(folder).entryInfoList({"*.qml", "*.js", "*.cpp", "*.h"}, QDir::Files)) {
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QString code = QString::fromUtf8(file.readAll());
        qsizetype i = 0;
        auto literal = [&](QString *text) {
            const QChar quote = code[i++];
            for (; i < code.size() && code[i] != quote; ++i) {
                if (code[i] == '\\' && i + 1 < code.size()) {
                    const QChar escaped = code[++i];
                    const int digits = escaped == 'u' ? 4 : escaped == 'x' ? 2 : 0;
                    bool hex = false;
                    const ushort unit = code.mid(i + 1, digits).toUShort(&hex, 16);
                    if (digits && hex) {
                        *text += QChar(unit);
                        i += digits;
                    } else {
                        *text += escaped == 'n' ? QChar('\n') : escaped == 't' ? QChar('\t') : escaped;
                    }
                } else {
                    *text += code[i];
                }
            }
            ++i;
        };
        auto skipSpace = [&] {
            while (i < code.size() && code[i].isSpace())
                ++i;
        };
        while (i < code.size()) {
            const QChar c = code[i];
            if (code.mid(i, 2) == "//") {
                i = code.indexOf('\n', i);
                if (i < 0)
                    break;
            } else if (code.mid(i, 2) == "/*") {
                i = code.indexOf("*/", i + 2);
                if (i < 0)
                    break;
                i += 2;
            } else if (c == '"' || c == '\'') {
                QString skipped;
                literal(&skipped);
            } else if (c.isLetter() || c == '_') {
                const qsizetype start = i;
                while (i < code.size() && (code[i].isLetterOrNumber() || code[i] == '_'))
                    ++i;
                const QString word = code.mid(start, i - start);
                skipSpace();
                if ((word != "qsTr" && word != "tr") || i >= code.size() || code[i] != '(')
                    continue;
                ++i;
                skipSpace();
                if (i >= code.size() || (code[i] != '"' && code[i] != '\'')) {
                    *problems << info.fileName() + ": not a literal: " + code.mid(start, 40);
                    continue;
                }
                QString text;
                do {
                    literal(&text);
                    skipSpace();
                } while (i < code.size() && code[i] == '"');
                // The arguments after the text, to the call's closing parenthesis.
                int depth = 0, commas = 0;
                while (i < code.size()) {
                    const QChar d = code[i];
                    if (d == '"' || d == '\'') {
                        QString skipped;
                        literal(&skipped);
                        continue;
                    }
                    if (d == '(' || d == '[' || d == '{')
                        ++depth;
                    else if ((d == ')' || d == ']' || d == '}') && depth-- == 0)
                        break;
                    else if (d == ',' && depth == 0)
                        ++commas;
                    ++i;
                }
                found[text] = found.value(text) || commas >= 2;
            } else {
                ++i;
            }
        }
    }
    return found;
}

// The real window over a made-up folder, with a temp language, theme and
// settings, so a case never depends on the desktop's or on another case.
struct Rig {
    QTemporaryDir dir, stateDir;
    Translator translator{stateDir.path() + "/language"};
    Theme theme{stateDir.path()};
    std::unique_ptr<Backend> backend;
    QStringList warnings;
    std::unique_ptr<QQmlApplicationEngine> engine;
    QQuickWindow *window = nullptr;
    FolderModel *model = nullptr;

    ~Rig() {
        engine.reset();
        QCoreApplication::removeTranslator(&translator);
    }

    // Whether the window is up with the folder's rows in it.
    bool open(const QStringList &entries) {
        populate(dir.path(), entries);
        QCoreApplication::installTranslator(&translator);
        backend = std::make_unique<Backend>(stateDir.filePath("settings.ini"), dir.path(), false);
        model = backend->model();
        engine = std::make_unique<QQmlApplicationEngine>();
        engine->addImageProvider("thumb", new ThumbnailProvider(stateDir.filePath("thumbs")));
        engine->addImageProvider("page", new PageProvider);
        engine->addImageProvider("peek", new PeekProvider(stateDir.filePath("thumbs")));
        QObject::connect(engine.get(), &QQmlEngine::warnings, engine.get(), [this](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine->rootContext()->setContextProperty("translator", &translator);
        engine->rootContext()->setContextProperty("theme", &theme);
        engine->rootContext()->setContextProperty("backend", backend.get());
        engine->load(QUrl("qrc:/Main.qml"));
        if (engine->rootObjects().isEmpty())
            return false;
        window = qobject_cast<QQuickWindow *>(engine->rootObjects().first());
        if (!window || !QTest::qWaitForWindowExposed(window))
            return false;
        window->requestActivate();
        return QTest::qWaitForWindowActive(window)
               && QTest::qWaitFor([this, &entries] { return model->count() == entries.size(); });
    }

    QString at(const QString &name) const { return dir.path() + "/" + name; }
    QQuickItem *find(const QString &name) const { return item(window->contentItem(), name); }
    QObject *popup(const QString &name) const { return window->findChild<QObject *>(name); }
    void key(Qt::Key k, Qt::KeyboardModifiers m = {}) { QTest::keyClick(window, k, m); }
    void click(QQuickItem *on, const QPointF &where, Qt::MouseButton button = Qt::LeftButton) {
        QTest::mouseClick(window, button, {}, on->mapToScene(where).toPoint());
    }
    // Saves what the window shows when the variable names a file.
    void shot(const char *variable) {
        if (!qEnvironmentVariableIsSet(variable))
            return;
        QTest::qWait(300);
        window->grabWindow().save(qEnvironmentVariable(variable));
    }
};

const QStringList kFiveEntries{"docs/", "empty/", "alpha.txt", "beta.txt", "gamma.txt"};

} // namespace

class DriftTests : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() { QQuickStyle::setStyle("Material"); }

    void uniqueNameAvoidsWhatIsThere() {
        QTemporaryDir dir;
        populate(dir.path(), {"a.tar.gz", "v1.2/"});
        QCOMPARE(FileOps::uniqueName(dir.path(), "free.txt", false), QString("free.txt"));
        QCOMPARE(FileOps::uniqueName(dir.path(), "a.tar.gz", false), QString("a (copy).tar.gz"));
        populate(dir.path(), {"a (copy).tar.gz"});
        QCOMPARE(FileOps::uniqueName(dir.path(), "a.tar.gz", false), QString("a (copy 2).tar.gz"));
        // A folder's dots belong to its name.
        QCOMPARE(FileOps::uniqueName(dir.path(), "v1.2", true), QString("v1.2 (copy)"));
    }

    void copyingAndMovingKeepWhatTheyShould() {
        QTemporaryDir dir;
        populate(dir.path(), {"src/sub/", "src/one.txt", "src/sub/two.txt"});
        const QString src = dir.path() + "/src";
        QString error;
        QVERIFY2(FileOps::copyEntry(src, dir.path() + "/copy", &error), qPrintable(error));
        QVERIFY(QFileInfo::exists(dir.path() + "/copy/sub/two.txt"));
        QVERIFY(QFileInfo::exists(src + "/sub/two.txt"));

        // A folder never goes into itself.
        QVERIFY(!FileOps::copyEntry(src, src + "/inside", &error));
        QVERIFY(!error.isEmpty());

        QVERIFY2(FileOps::moveEntry(src, dir.path() + "/moved", &error), qPrintable(error));
        QVERIFY(!QFileInfo::exists(src));
        QVERIFY(QFileInfo::exists(dir.path() + "/moved/one.txt"));

        QVERIFY2(FileOps::removeEntry(dir.path() + "/moved", &error), qPrintable(error));
        QVERIFY(!QFileInfo::exists(dir.path() + "/moved"));

        // joinPath avoids double slashes at root, and relative symlinks stay relative.
        QCOMPARE(FileOps::joinPath("/", "etc"), QString("/etc"));
        QCOMPARE(FileOps::joinPath("/tmp", "a"), QString("/tmp/a"));
        write(dir.path() + "/target.txt", "hello");
        QVERIFY(QFile::link("target.txt", dir.path() + "/rel.lnk"));
        QVERIFY2(FileOps::copyEntry(dir.path() + "/rel.lnk", dir.path() + "/rel-copy.lnk", &error), qPrintable(error));
        QCOMPARE(QString::fromStdString(std::filesystem::read_symlink(
                     std::filesystem::path((dir.path() + "/rel-copy.lnk").toStdString())).string()),
                 QString("target.txt"));
    }

    void transfersNeverLoseAFile() {
        QTemporaryDir dir;
        populate(dir.path(), {"src/", "dst/", "src/tree/", "src/tree/one"});
        const auto read = [](const QString &path) {
            QFile f(path);
            return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray("<missing>");
        };
        write(dir.path() + "/src/a", "new");
        write(dir.path() + "/dst/a", "old");
        QString error;

        // Nothing lands on top of what is already there.
        QVERIFY(!FileOps::copyEntry(dir.path() + "/src/a", dir.path() + "/dst/a", &error));
        QVERIFY(!FileOps::moveEntry(dir.path() + "/src/a", dir.path() + "/dst/a", &error));
        QCOMPARE(read(dir.path() + "/dst/a"), QByteArray("old"));
        QCOMPARE(read(dir.path() + "/src/a"), QByteArray("new"));

        // A replace that can't finish puts the old one back.
        QFile::setPermissions(dir.path() + "/src/a", {});
        QVERIFY(!FileOps::replaceEntryWithProgress(dir.path() + "/src/a", dir.path() + "/dst/a", false, {}, &error));
        QCOMPARE(read(dir.path() + "/dst/a"), QByteArray("old"));
        QFile::setPermissions(dir.path() + "/src/a", QFile::ReadOwner | QFile::WriteOwner);

        // So does one that is cancelled partway.
        write(dir.path() + "/src/big", QByteArray(900 * 1024, 'n'));
        write(dir.path() + "/dst/big", "old");
        std::atomic_bool cancel{false};
        FileOps::TransferControl ctrl;
        ctrl.cancelled = &cancel;
        ctrl.onProgress = [&](qint64 delta, const QString &) { if (delta > 0) cancel = true; };
        QVERIFY(!FileOps::replaceEntryWithProgress(dir.path() + "/src/big", dir.path() + "/dst/big", false, ctrl, &error));
        QCOMPARE(read(dir.path() + "/dst/big"), QByteArray("old"));

        QVERIFY2(FileOps::replaceEntryWithProgress(dir.path() + "/src/a", dir.path() + "/dst/a", true, {}, &error), qPrintable(error));
        QCOMPARE(read(dir.path() + "/dst/a"), QByteArray("new"));
        QVERIFY(!QFileInfo::exists(dir.path() + "/src/a"));

        // Replacing a folder with something from inside it would lose both.
        QVERIFY(!FileOps::replaceEntryWithProgress(dir.path() + "/src/tree/one", dir.path() + "/src/tree", true, {}, &error));
        QVERIFY(QFileInfo::exists(dir.path() + "/src/tree/one"));

        // Nothing hidden is left behind.
        QCOMPARE(QDir(dir.path() + "/dst").entryList(QDir::AllEntries | QDir::Hidden | QDir::NoDotAndDotDot),
                 QStringList({"a", "big"}));

        // A copy keeps the day the original was changed.
        const QDateTime then = QDateTime::fromString("2020-02-02T10:00:00", Qt::ISODate);
        {
            QFile f(dir.path() + "/src/big");
            QVERIFY(f.open(QIODevice::ReadWrite));
            QVERIFY(f.setFileTime(then, QFileDevice::FileModificationTime));
        }
        QVERIFY(FileOps::copyEntry(dir.path() + "/src/big", dir.path() + "/dst/dated", &error));
        QCOMPARE(QFileInfo(dir.path() + "/dst/dated").lastModified(), then);
    }

    void movingToAFullDiskKeepsTheOriginal() {
        // /dev/shm is another disk on every Linux; the size limit stands in for a full one.
        QTemporaryDir dir;
        QTemporaryDir other("/dev/shm/drift-test-XXXXXX");
        if (!other.isValid() || QStorageInfo(other.path()).device() == QStorageInfo(dir.path()).device())
            QSKIP("There is no second disk here.");
        write(dir.path() + "/notes.txt", "precious");
        rlimit was{};
        getrlimit(RLIMIT_FSIZE, &was);
        const auto oldHandler = std::signal(SIGXFSZ, SIG_IGN);
        rlimit small{3, was.rlim_max};
        setrlimit(RLIMIT_FSIZE, &small);
        QString error;
        const bool moved = FileOps::moveEntry(dir.path() + "/notes.txt", other.path() + "/notes.txt", &error);
        setrlimit(RLIMIT_FSIZE, &was);
        std::signal(SIGXFSZ, oldHandler);
        QVERIFY(!moved);
        QVERIFY(!error.isEmpty());
        QVERIFY(!QFileInfo::exists(other.path() + "/notes.txt"));
        QCOMPARE(QFileInfo(dir.path() + "/notes.txt").size(), 8);
        QVERIFY2(FileOps::moveEntry(dir.path() + "/notes.txt", other.path() + "/notes.txt", &error), qPrintable(error));
        QCOMPARE(QFileInfo(other.path() + "/notes.txt").size(), 8);
        QVERIFY(!QFileInfo::exists(dir.path() + "/notes.txt"));
    }

    void undoNeverDestroysNewerWork() {
        QTemporaryDir dir;
        const auto read = [](const QString &path) {
            QFile f(path);
            return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray("<missing>");
        };
        QDir().mkpath(dir.path() + "/work");
        const QString work = dir.path() + "/work";
        write(work + "/a.txt", "first");
        Backend backend(dir.filePath("settings.ini"), work, false);
        QTRY_COMPARE(backend.model()->count(), 1);

        // Another a.txt made since the rename is left alone, and undo still works once it's gone.
        QVERIFY(backend.rename(work + "/a.txt", "b.txt").isEmpty());
        write(work + "/a.txt", "second");
        backend.undoLastAction();
        QCOMPARE(read(work + "/a.txt"), QByteArray("second"));
        QCOMPARE(read(work + "/b.txt"), QByteArray("first"));
        QVERIFY(backend.noticeIsError());
        QVERIFY(backend.canUndo());
        QFile::remove(work + "/a.txt");
        backend.undoLastAction();
        QCOMPARE(read(work + "/a.txt"), QByteArray("first"));

        // A new folder that has been used isn't deleted by undoing it.
        QVERIFY(backend.newFolder("used").isEmpty());
        write(work + "/used/thesis.txt", "work");
        backend.undoLastAction();
        QCOMPARE(read(work + "/used/thesis.txt"), QByteArray("work"));

        // Names that trade places come back.
        write(work + "/1", "one");
        write(work + "/2", "two");
        QString error;
        QVERIFY(FileOps::renameAll({{work + "/1", work + "/2"}, {work + "/2", work + "/1"}}, &error));
        QCOMPARE(read(work + "/1"), QByteArray("two"));
        // One that can't be done undoes the others.
        QVERIFY(!FileOps::renameAll({{work + "/1", work + "/3"}, {work + "/2", work + "/a.txt"}}, &error));
        QCOMPARE(read(work + "/1"), QByteArray("two"));
        QCOMPARE(read(work + "/2"), QByteArray("one"));
        QCOMPARE(read(work + "/a.txt"), QByteArray("first"));
        QVERIFY(QDir(work).entryList({".drift-*"}, QDir::AllEntries | QDir::Hidden).isEmpty());
    }

    void folderModelSortsFiltersAndHides() {
        QTemporaryDir dir;
        populate(dir.path(), {"zeta/", "Alpha/", "file2.txt", "file10.txt", "big-file.bin", ".secret"});
        write(dir.path() + "/big-file.bin", QByteArray(5000, 'x'));
        FolderModel model;
        model.load(dir.path());
        QTRY_COMPARE(model.count(), 5);
        // Folders first, then names in the order a person counts them.
        QCOMPARE(namesOf(model), QStringList({"Alpha", "zeta", "big-file.bin", "file2.txt", "file10.txt"}));

        model.sortBy(FolderModel::Size);
        QCOMPARE(namesOf(model).mid(2).first(), QString("big-file.bin"));
        model.sortBy(FolderModel::Size);
        QCOMPARE(namesOf(model).last(), QString("big-file.bin"));

        model.setFilter("FILE1");
        QCOMPARE(namesOf(model), QStringList({"file10.txt"}));
        model.setFilter({});
        model.setShowHidden(true);
        QCOMPARE(model.count(), 6);
    }

    void folderModelSelectsLikeAFileManager() {
        QTemporaryDir dir;
        populate(dir.path(), {"a.txt", "b.txt", "c.txt", "d.txt", "e.txt"});
        FolderModel model;
        model.load(dir.path());
        QTRY_COMPARE(model.count(), 5);

        model.select(1, 0);
        model.select(3, 2);
        QCOMPARE(model.selectedCount(), 3);
        model.select(2, 1);
        QCOMPARE(model.selectedPaths(), QStringList({dir.path() + "/b.txt", dir.path() + "/d.txt"}));
        QCOMPARE(model.selectedBytes(), 10);

        model.select(0, 0);
        model.step(2, false);
        QCOMPARE(model.currentRow(), 2);
        QCOMPARE(model.selectedCount(), 1);
        model.step(1, true);
        QCOMPARE(model.selectedCount(), 2);
        model.step(100, false);
        QCOMPARE(model.currentRow(), 4);

        model.selectAll();
        QCOMPARE(model.selectedCount(), 5);
        model.clearSelection();
        QCOMPARE(model.selectedCount(), 0);
    }

    void folderModelAnimatesChangesInsteadOfResetting() {
        QTemporaryDir dir;
        populate(dir.path(), {"a.txt", "c.txt"});
        FolderModel model;
        model.load(dir.path());
        QTRY_COMPARE(model.count(), 2);

        QSignalSpy inserted(&model, &QAbstractItemModel::rowsInserted);
        QSignalSpy removed(&model, &QAbstractItemModel::rowsRemoved);
        QSignalSpy resets(&model, &QAbstractItemModel::modelReset);
        populate(dir.path(), {"b.txt"});
        QTRY_COMPARE_WITH_TIMEOUT(model.count(), 3, 3000);
        QCOMPARE(namesOf(model), QStringList({"a.txt", "b.txt", "c.txt"}));
        QCOMPARE(inserted.size(), 1);
        QCOMPARE(inserted.first().at(1).toInt(), 1);

        QFile::remove(dir.path() + "/a.txt");
        QTRY_COMPARE_WITH_TIMEOUT(model.count(), 2, 3000);
        QCOMPARE(removed.size(), 1);

        // A filter is the same thing: rows leave and return, nothing restarts.
        model.setFilter("c");
        QCOMPARE(namesOf(model), QStringList({"c.txt"}));
        model.setFilter({});
        QCOMPARE(model.count(), 2);
        QCOMPARE(resets.size(), 0);

        // A new order is the one case that starts over.
        model.sortBy(FolderModel::Name);
        QCOMPARE(namesOf(model), QStringList({"c.txt", "b.txt"}));
        QCOMPARE(resets.size(), 1);
    }

    void folderModelFindsByTypingAndDraggingABox() {
        QTemporaryDir dir;
        populate(dir.path(), {"apple.txt", "apricot.txt", "banana.txt", "cherry.txt"});
        FolderModel model;
        model.load(dir.path());
        QTRY_COMPARE(model.count(), 4);

        model.typeAhead("b");
        QCOMPARE(model.selectedPaths(), QStringList({dir.path() + "/banana.txt"}));
        // Letters typed close together add up.
        model.typeAhead("a");
        QVERIFY(model.selectedPaths().isEmpty() || model.selectedPaths().first() != dir.path() + "/cherry.txt");
        // The typed letters are forgotten after a moment.
        QTest::qWait(1000);
        model.clearSelection();
        model.typeAhead("a");
        model.typeAhead("p");
        model.typeAhead("r");
        QCOMPARE(model.selectedPaths(), QStringList({dir.path() + "/apricot.txt"}));

        model.clearSelection();
        model.select(0, 0);
        model.beginRubberBand(true);
        model.setRubberBand({2, 3});
        QCOMPARE(model.selectedCount(), 3);
        // Shrinking the box lets go of what it no longer touches, but keeps what was already there.
        model.setRubberBand({2});
        QCOMPARE(model.selectedPaths(), QStringList({dir.path() + "/apple.txt", dir.path() + "/banana.txt"}));
        model.beginRubberBand(false);
        model.setRubberBand({3});
        QCOMPARE(model.selectedPaths(), QStringList({dir.path() + "/cherry.txt"}));
    }

    void datesReadTheWayPeopleSayThem() {
        const QDateTime now(QDate(2026, 3, 10), QTime(15, 30));
        const QLocale english(QLocale::English, QLocale::UnitedStates), danish(QLocale::Danish);
        const auto text = [&now](const QDate &day, const QLocale &locale) {
            // Some versions of the locale data put a narrow space before AM.
            return FolderModel::dateText(QDateTime(day, QTime(9, 5)), now, locale).replace(QChar(0x202f), ' ');
        };
        QCOMPARE(text({2026, 3, 10}, english), QString("Today, 9:05 AM"));
        QCOMPARE(text({2026, 3, 9}, english), QString("Yesterday, 9:05 AM"));
        QCOMPARE(text({2026, 1, 4}, english), QString("Jan 4, 9:05 AM"));
        QCOMPARE(text({2024, 6, 18}, english), QString("Jun 18, 2024"));
        QVERIFY(text({2026, 1, 4}, danish).startsWith("4 jan"));
        // A clock that was wrong once shouldn't hide the year.
        QCOMPARE(text({2026, 9, 1}, english), QString("Sep 1, 2026"));
        QCOMPARE(FolderModel::dateText({}, now, english), QString());
    }

    void folderModelCountsWhatFoldersHold() {
        QTemporaryDir dir;
        populate(dir.path(), {"box/", "box/one.txt", "box/two.txt", "box/.hidden", "empty/", "repo/.git/", "small.txt"});
        write(dir.path() + "/big.bin", QByteArray(5000, 'x'));
        FolderModel model;
        model.load(dir.path());
        const auto value = [&](const char *name, int role) {
            return model.data(model.index(model.indexOfPath(dir.path() + "/" + name)), role);
        };
        QTRY_COMPARE(value("box", FolderModel::ItemsRole).toInt(), 2);
        QCOMPARE(value("empty", FolderModel::ItemsRole).toInt(), 0);
        QCOMPARE(value("small.txt", FolderModel::ItemsRole).toInt(), -1);
        QCOMPARE(value("repo", FolderModel::EmblemRole).toString(), QString("branch"));
        QCOMPARE(value("box", FolderModel::EmblemRole).toString(), QString());
        QCOMPARE(model.largestFile(), qint64(5000));
        // A filter that hides the biggest one makes the next one the measure.
        model.setFilter("small");
        QVERIFY(model.largestFile() < 5000);
    }

    void peekShowsWhatIsInside() {
        QTemporaryDir dir, cache;
        populate(dir.path(), {"none/", "docs/", "docs/a.txt", "docs/b.txt", "docs/c.txt", "docs/d.txt"});
        QImage red(64, 48, QImage::Format_RGB32);
        red.fill(Qt::red);
        QVERIFY(red.save(dir.path() + "/docs/z.png"));

        // Pictures come first, and never more than three stick out.
        const QStringList papers = PeekProvider::papersIn(dir.path() + "/docs");
        QCOMPARE(papers.size(), 3);
        QCOMPARE(papers.first(), dir.path() + "/docs/z.png");

        PeekProvider provider(cache.path());
        const auto address = [](const char *mode, const QString &path) {
            return QString("%1/ffffff/000000/%2/0").arg(QLatin1String(mode), QString::fromLatin1(path.toUtf8().toBase64(QByteArray::Base64UrlEncoding)));
        };
        QSize size;
        const QImage fan = provider.requestImage(address("folder", dir.path() + "/docs"), &size, {160, 160});
        QCOMPARE(fan.size(), QSize(160, 160));
        // The red picture stands in front, in the middle.
        QCOMPARE(QColor(fan.pixel(80, 40)).red(), 255);
        QVERIFY(QColor(fan.pixel(80, 40)).green() < 40);

        // Nothing to show is one clear dot, not an error.
        QCOMPARE(provider.requestImage(address("folder", dir.path() + "/none"), &size, {160, 160}).size(), QSize(1, 1));
        write(dir.path() + "/raw.bin", QByteArray("\0\1\2\3", 4));
        QCOMPARE(provider.requestImage(address("page", dir.path() + "/raw.bin"), &size, {160, 160}).size(), QSize(1, 1));
        QCOMPARE(provider.requestImage("nonsense", &size, {}).size(), QSize(1, 1));

        write(dir.path() + "/note.md", "# Title\n\nfirst\tline\n\n\n");
        QCOMPARE(PeekProvider::firstLines(dir.path() + "/note.md", 9), QStringList({"# Title", "", "first  line"}));
        QCOMPARE(PeekProvider::firstLines(dir.path() + "/note.md", 1), QStringList({"# Title"}));
        QCOMPARE(PeekProvider::firstLines(dir.path() + "/docs/z.png", 3), QStringList());
    }

    void paletteFindsByAFewLetters() {
        QCOMPARE(Fuzzy::match("fold", "New folder").letters, QList<int>({4, 5, 6, 7}));
        QCOMPARE(Fuzzy::match("nf", "New folder").letters, QList<int>({0, 4}));
        QCOMPARE(Fuzzy::match("folder new", "New folder").letters.size(), 9);
        QCOMPARE(Fuzzy::match("zz", "New folder").score, 0);
        // A lone run of letters in the middle of words is no match.
        QCOMPARE(Fuzzy::match("ewl", "New folder").score, 0);
        QCOMPARE(Fuzzy::marked("a<b>", {0, 1}, "red"), QString("<font color=\"red\">a&lt;</font>b&gt;"));

        const auto entry = [](const char *title, const char *subtitle = "") {
            return QVariant(QVariantMap{{"title", title}, {"subtitle", subtitle}});
        };
        const QVariantList all{entry("Undo"), entry("Downloads", "/home/ada/Downloads"), entry("old", "/srv/downloads/old"),
                               entry("Show hidden files")};
        const auto titles = [&](const QString &typed) {
            QStringList out;
            for (const QVariant &v : Fuzzy::rank(typed, all, "red"))
                out << v.toMap().value("title").toString();
            return out;
        };
        QCOMPARE(titles(""), QStringList({"Undo", "Downloads", "old", "Show hidden files"}));
        // A name that starts with it beats a path that only holds it.
        QCOMPARE(titles("down"), QStringList({"Downloads", "old"}));
        QCOMPARE(titles("shf"), QStringList({"Show hidden files"}));
        QCOMPARE(titles("nowhere"), QStringList());
    }

    void foldersKnowWhatTheyAreMadeOf() {
        QTemporaryDir dir;
        populate(dir.path(), {"in/"});
        write(dir.path() + "/a.png", QByteArray(6000, 'x'));
        write(dir.path() + "/in/b.PNG", QByteArray(1000, 'x'));
        write(dir.path() + "/in/c.py", QByteArray(2900, 'x'));
        write(dir.path() + "/d.zip", QByteArray(20, 'x'));
        write(dir.path() + "/noname", QByteArray(80, 'x'));
        const FileOps::MeasureResult measured = FileOps::measurePath(dir.path());
        QCOMPARE(measured.kinds.value("image"), qint64(7000));
        QCOMPARE(measured.kinds.value("code"), qint64(2900));
        const QVariantList makeup = Kinds::makeup(measured.kinds);
        QCOMPARE(makeup.size(), 3);
        QCOMPARE(makeup.at(0).toMap().value("kind").toString(), QString("image"));
        // Too little to see in the bar, so it goes with the rest.
        QCOMPARE(makeup.at(2).toMap().value("bytes").toLongLong(), qint64(100));
        double shares = 0;
        for (const QVariant &part : makeup)
            shares += part.toMap().value("share").toDouble();
        QVERIFY(qAbs(shares - 1) < 1e-9);
        QCOMPARE(Kinds::makeup({}), QVariantList());
    }

    void kindsAreToldApartOnEveryTheme() {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        // A theme that names nearly everything with one color.
        write(dir.path() + "/theme/colors.toml",
              "background = \"#0c0b0c\"\nforeground = \"#fafcfb\"\naccent = \"#b59790\"\nblue = \"#b59790\"\n"
              "magenta = \"#b59791\"\ngreen = \"#87a9b0\"\nyellow = \"#6b5e73\"\ncyan = \"#6b5e74\"\nred = \"#c38b7b\"\n");
        const QVariantMap kinds = Theme(dir.path()).kinds();
        QCOMPARE(kinds.value("code").value<QColor>(), QColor("#b59790"));
        const QStringList names{"code", "text", "image", "audio", "video", "archive", "exec", "file"};
        for (int i = 0; i < names.size(); ++i)
            for (int j = 0; j < i; ++j) {
                const QColor a = kinds.value(names.at(i)).value<QColor>(), b = kinds.value(names.at(j)).value<QColor>();
                const int apart = std::abs(a.red() - b.red()) + std::abs(a.green() - b.green()) + std::abs(a.blue() - b.blue());
                QVERIFY2(apart >= 25, qPrintable(names.at(i) + " and " + names.at(j) + ": " + QString::number(apart)));
            }
    }

    void fileDialogsAnswerWithWhatWasPicked() {
        QTemporaryDir dir, state;
        populate(dir.path(), {"docs/", "old.txt", "song.mp3"});
        Translator translator(state.path() + "/language");
        Theme theme(state.path());
        struct Answer { uint response = 99; QVariantMap results; };
        const auto ask = [&](const QString &mode, const QString &name, const std::function<void(QQuickWindow *, Backend &)> &act) {
            Answer answer;
            Backend backend(state.filePath("settings.ini"), dir.path(), false);
            ChooserSession session(mode, "Pick", "Open", false, false, name, {}, {}, 0);
            connect(&session, &ChooserSession::completed, &session, [&](uint response, const QVariantMap &results) {
                answer = {response, results};
            });
            QStringList warnings;
            QQmlApplicationEngine engine;
            engine.addImageProvider("thumb", new ThumbnailProvider(state.filePath("thumbs")));
            engine.addImageProvider("peek", new PeekProvider(state.filePath("thumbs")));
            connect(&engine, &QQmlEngine::warnings, &engine, [&](const QList<QQmlError> &errors) {
                for (const auto &error : errors)
                    warnings << error.toString();
            });
            engine.rootContext()->setContextProperty("translator", &translator);
            engine.rootContext()->setContextProperty("theme", &theme);
            engine.rootContext()->setContextProperty("backend", &backend);
            engine.rootContext()->setContextProperty("chooser", &session);
            engine.load(QUrl("qrc:/ChooserWindow.qml"));
            auto *window = engine.rootObjects().isEmpty() ? nullptr : qobject_cast<QQuickWindow *>(engine.rootObjects().first());
            if (window && QTest::qWaitForWindowExposed(window)) {
                window->requestActivate();
                if (QTest::qWaitForWindowActive(window) && QTest::qWaitFor([&] { return backend.model()->count() == 3; })) {
                    act(window, backend);
                    if (qEnvironmentVariableIsSet("DRIFT_CHOOSER_SHOT")) {
                        QTest::qWait(500);
                        window->grabWindow().save(qEnvironmentVariable("DRIFT_CHOOSER_SHOT") + mode + ".png");
                    }
                }
            }
            if (!warnings.isEmpty())
                answer.response = 98;
            for (const QString &warning : std::as_const(warnings))
                qWarning("%s", qPrintable(warning));
            return answer;
        };

        const Answer opened = ask("open", {}, [&](QQuickWindow *window, Backend &backend) {
            backend.model()->select(backend.model()->indexOfPath(dir.path() + "/old.txt"), 0);
            QTest::keyClick(window, Qt::Key_Return);
        });
        QCOMPARE(opened.response, 0u);
        QCOMPARE(opened.results.value("uris").toStringList(), QStringList{QUrl::fromLocalFile(dir.path() + "/old.txt").toString()});

        const Answer saved = ask("save", "new.txt", [](QQuickWindow *window, Backend &) {
            QTest::qWait(50);
            QTest::keyClick(window, Qt::Key_Return);
        });
        QCOMPARE(saved.response, 0u);
        QCOMPARE(saved.results.value("uris").toStringList(), QStringList{QUrl::fromLocalFile(dir.path() + "/new.txt").toString()});

        // A name that is taken asks first, and Escape there answers nothing.
        const Answer taken = ask("save", "old.txt", [](QQuickWindow *window, Backend &) {
            QTest::qWait(50);
            QTest::keyClick(window, Qt::Key_Return);
        });
        QCOMPARE(taken.response, 99u);

        const Answer cancelled = ask("open", {}, [](QQuickWindow *window, Backend &) { QTest::keyClick(window, Qt::Key_Escape); });
        QCOMPARE(cancelled.response, 1u);
    }

    void colorsStayOnTheFile() {
        QTemporaryDir dir;
        populate(dir.path(), {"box/", "a.txt", "b.txt"});
        QTemporaryDir state;
        Backend backend(state.filePath("s.ini"), dir.path(), false);
        FolderModel *model = backend.model();
        QTRY_COMPARE(model->count(), 3);
        const QString a = dir.path() + "/a.txt", b = dir.path() + "/b.txt";
        const auto markOf = [&](const QString &path) {
            return model->data(model->index(model->indexOfPath(path)), FolderModel::MarkRole).toString();
        };
        model->selectPaths({a, b});
        backend.markSelected("green");
        QCOMPARE(markOf(a), QString("green"));
        QCOMPARE(model->selectedMark(), QString("green"));
        model->selectPaths({b});
        backend.markSelected("red");
        model->selectPaths({a, b});
        QCOMPARE(model->selectedMark(), QString());

        // It follows a rename, and a fresh read finds it again.
        QVERIFY(QFile::rename(a, dir.path() + "/c.txt"));
        QCOMPARE(Marks::of(dir.path() + "/c.txt"), QString("green"));
        QTRY_COMPARE(markOf(dir.path() + "/c.txt"), QString("green"));
        model->selectPaths({b});
        backend.markSelected("");
        QCOMPARE(Marks::of(b), QString());
        QVERIFY(Marks::set(b, ""));
    }

    void shelfCarriesFilesBetweenFolders() {
        QTemporaryDir dir, state;
        populate(dir.path(), {"one/", "one/a.txt", "one/b.txt", "two/", "two/a.txt"});
        QVERIFY(Marks::set(dir.path() + "/one/a.txt", "blue"));
        const QString a = dir.path() + "/one/a.txt", b = dir.path() + "/one/b.txt";
        {
            Backend backend(state.filePath("s.ini"), dir.path() + "/one", false);
            QTRY_COMPARE(backend.model()->count(), 2);
            backend.model()->selectAll();
            backend.shelveSelected();
            QCOMPARE(backend.shelf().size(), 2);
            // All of it is there already, so the same key takes it off again.
            backend.shelveSelected();
            QCOMPARE(backend.shelf().size(), 0);
            backend.shelve({QUrl::fromLocalFile(a).toString(), b, b});
            QCOMPARE(backend.shelf().size(), 2);
        }
        // It is still there the next time.
        Backend backend(state.filePath("s.ini"), dir.path() + "/two", false);
        QCOMPARE(backend.shelf().size(), 2);
        backend.takeFromShelf(true);
        QTRY_VERIFY(QFile::exists(dir.path() + "/two/b.txt") && backend.jobCount() == 0);
        // The one that was there is kept, and so are the originals.
        QCOMPARE(Marks::of(dir.path() + "/two/a (copy).txt"), QString("blue"));
        QCOMPARE(backend.shelf().size(), 2);
        backend.takeFromShelf(false);
        QTRY_COMPARE(backend.shelf().size(), 0);
        QVERIFY(!QFile::exists(a) && !QFile::exists(b));
        QCOMPARE(QDir(dir.path() + "/two").entryList(QDir::Files).size(), 5);
    }

    void quickLookReadsEveryKind() {
        QTemporaryDir dir;
        populate(dir.path(), {"box/", "box/b2.txt", "box/b10.txt", "box/in/"});
        write(dir.path() + "/a.py", "def tide():\n    return 4\n");
        write(dir.path() + "/raw.bin", QByteArray("\0\1\2", 3));
        QImage picture(40, 30, QImage::Format_RGB32);
        picture.fill(Qt::red);
        QVERIFY(picture.save(dir.path() + "/red.png"));

        const QVariantMap folder = Look::read(dir.path() + "/box", "folder");
        QCOMPARE(folder.value("form").toString(), QString("list"));
        QStringList names;
        for (const QVariant &entry : folder.value("entries").toList())
            names << entry.toMap().value("name").toString();
        QCOMPARE(names, QStringList({"in", "b2.txt", "b10.txt"}));
        const QVariantMap code = Look::read(dir.path() + "/a.py", "code");
        QCOMPARE(code.value("form").toString(), QString("text"));
        QVERIFY(code.value("text").toString().startsWith("def tide"));
        QCOMPARE(Look::read(dir.path() + "/raw.bin", "file").value("form").toString(), QString("plain"));
        const QVariantMap red = Look::read(dir.path() + "/red.png", "image");
        QCOMPARE(red.value("form").toString(), QString("picture"));
        QVERIFY(red.value("facts").toString().startsWith("40 × 30"));

        QCOMPARE(QProcess::execute("bsdtar", {"-C", dir.path(), "-czf", dir.path() + "/box.tar.gz", "box", "a.py"}), 0);
        const QVariantMap archive = Look::read(dir.path() + "/box.tar.gz", "archive");
        QCOMPARE(archive.value("entries").toList().size(), 2);
        QCOMPARE(archive.value("entries").toList().at(0).toMap().value("name").toString(), QString("box"));

        QCOMPARE(Look::duration(247), QString("4:07"));
        QCOMPARE(Look::duration(3729), QString("1:02:09"));
    }

    void codeIsTinted() {
        QTextDocument document;
        document.setPlainText("int a = 42; // it's \"new\"\n/* one\ntwo */ return \"x\\\"y\";");
        CodeTint tint(&document, "cpp", {Qt::gray, Qt::green, Qt::blue, Qt::red});
        tint.rehighlight();
        const auto colorAt = [&](int line, int column) {
            QColor found;
            for (const auto &range : document.findBlockByNumber(line).layout()->formats())
                if (column >= range.start && column < range.start + range.length)
                    found = range.format.foreground().color();
            return found;
        };
        QCOMPARE(colorAt(0, 0), QColor(Qt::red));
        QCOMPARE(colorAt(0, 4), QColor());
        QCOMPARE(colorAt(0, 8), QColor(Qt::blue));
        QCOMPARE(colorAt(0, 20), QColor(Qt::gray));
        QCOMPARE(colorAt(2, 0), QColor(Qt::gray));
        QCOMPARE(colorAt(2, 7), QColor(Qt::red));
        QCOMPARE(colorAt(2, 17), QColor(Qt::green));
    }

    void spaceMapFillsTheRoom() {
        const QRectF area(0, 0, 600, 400);
        const QList<qint64> sizes{600, 300, 300, 120, 60, 12, 4, 4};
        const QList<QRectF> blocks = SpaceMap::squarify(sizes, area);
        QCOMPARE(blocks.size(), sizes.size());
        double covered = 0;
        for (int i = 0; i < blocks.size(); ++i) {
            covered += blocks.at(i).width() * blocks.at(i).height();
            QVERIFY(area.adjusted(-.01, -.01, .01, .01).contains(blocks.at(i)));
            QVERIFY(qAbs(blocks.at(i).width() * blocks.at(i).height() - double(sizes.at(i)) / 1400 * 240000) < 1);
            for (int j = 0; j < i; ++j) {
                const QRectF both = blocks.at(i).intersected(blocks.at(j));
                QVERIFY(both.width() * both.height() < .01);
            }
        }
        QVERIFY(qAbs(covered - 240000) < 1);
        QCOMPARE(SpaceMap::squarify({}, area).size(), 0);
        QCOMPARE(SpaceMap::squarify({0, 0}, area).size(), 2);
    }

    void spaceMapWeighsTheTree() {
        QTemporaryDir dir;
        populate(dir.path(), {"big/", "big/deep/", "empty/"});
        write(dir.path() + "/big/film.mp4", QByteArray(5000, 'x'));
        write(dir.path() + "/big/deep/song.mp3", QByteArray(9000, 'x'));
        write(dir.path() + "/.hidden.zip", QByteArray(1000, 'x'));
        write(dir.path() + "/note.txt", QByteArray(500, 'x'));
        QVERIFY(QFile::link(dir.path() + "/big", dir.path() + "/loop"));
        const SpaceMap::Scan scan = SpaceMap::scan(dir.path());
        QCOMPARE(scan.bytes, qint64(15500));
        QCOMPARE(scan.files, 4);
        QCOMPARE(scan.nodes.first().name, QString("big"));
        QCOMPARE(scan.nodes.first().bytes, qint64(14000));
        QCOMPARE(scan.nodes.first().kind, QString("audio"));
        QCOMPARE(scan.nodes.first().children.first().name, QString("deep"));
        QCOMPARE(scan.nodes.at(1).name, QString(".hidden.zip"));

        SpaceMap map;
        map.lay(600, 400);
        map.open(dir.path());
        QTRY_VERIFY(!map.scanning() && !map.blocks().isEmpty());
        QCOMPARE(map.blocks().first().toMap().value("parts").toList().size(), 2);
        // Something new is weighed once things are calm.
        write(dir.path() + "/huge.iso", QByteArray(50000, 'x'));
        map.rescan();
        QTRY_COMPARE(map.blocks().first().toMap().value("name").toString(), QString("huge.iso"));
        map.open({});
        QVERIFY(map.blocks().isEmpty() && !map.scanning());
    }

    void windowLooksAndMaps() {
        Rig rig;
        QVERIFY(rig.open(kFiveEntries));
        QObject *look = rig.popup("quickLook");
        QVERIFY(look);
        rig.model->select(2, 0);
        rig.key(Qt::Key_Space);
        QTRY_VERIFY(look->property("opened").toBool());
        QTRY_COMPARE(rig.backend->look().value("name").toString(), QString("alpha.txt"));
        rig.key(Qt::Key_Right);
        QTRY_COMPARE(rig.backend->look().value("name").toString(), QString("beta.txt"));
        rig.key(Qt::Key_Space);
        QTRY_VERIFY(!look->property("visible").toBool());

        // The space in a name goes to the name.
        rig.key(Qt::Key_A);
        QTRY_VERIFY(rig.model->typingName());
        rig.key(Qt::Key_Space);
        QTest::qWait(100);
        QVERIFY(!look->property("visible").toBool());

        write(rig.at("docs/film.mp4"), QByteArray(900, 'x'));
        rig.key(Qt::Key_3, Qt::ControlModifier);
        QTRY_VERIFY(rig.find("block:docs"));
        QQuickItem *docs = rig.find("block:docs");
        rig.click(docs, {20, 10});
        QTRY_COMPARE(rig.model->firstSelectedPath(), rig.at("docs"));
        rig.key(Qt::Key_Return);
        QTRY_COMPARE(rig.backend->path(), rig.at("docs"));
        QTRY_VERIFY(rig.find("block:film.mp4"));
        QCOMPARE(rig.warnings, QStringList());
    }

    void otherAppsCanShowFiles() {
        FileManagerService service;
        QSignalSpy folders(&service, &FileManagerService::showFoldersRequested);
        QSignalSpy items(&service, &FileManagerService::showItemsRequested);
        QSignalSpy properties(&service, &FileManagerService::showPropertiesRequested);
        service.ShowFolders({"file:///srv/two%20words", "https://example.com/x"}, {});
        QCOMPARE(folders.count(), 1);
        QCOMPARE(folders.first().first().toStringList(), QStringList{"/srv/two words"});
        service.ShowItems({"file:///srv/a%23b.txt", "file:///srv/c.txt"}, {});
        QCOMPARE(items.first().first().toStringList(), QStringList({"/srv/a#b.txt", "/srv/c.txt"}));
        service.ShowItemProperties({"file:///srv/a.txt", "file:///srv/b.txt"}, {});
        QCOMPARE(properties.first().first().toString(), QString("/srv/a.txt"));
        // An address that isn't a file here asks for nothing.
        service.ShowItems({"sftp://host/a.txt"}, {});
        service.ShowFolders({}, {});
        QCOMPARE(items.count(), 1);
        QCOMPARE(folders.count(), 1);
    }

    void draggedFilesHaveACard() {
        QTemporaryDir dir;
        populate(dir.path(), {"box/", "note.txt"});
        Theme theme;
        DragPreviewProvider provider(&theme);
        QCOMPARE(DragPreviewProvider::encodeId({}), QString());
        for (const QStringList &paths : {QStringList{dir.path() + "/note.txt"}, QStringList{dir.path() + "/box", dir.path() + "/note.txt"},
                                         QStringList{dir.path() + "/gone.txt"}}) {
            QSize size;
            const QPixmap card = provider.requestPixmap(DragPreviewProvider::encodeId(paths), &size, {});
            QVERIFY(!card.isNull());
            QVERIFY(size.width() > 0 && size.height() > 0);
        }
    }

    void droppedFoldersArePinned() {
        Rig rig;
        QVERIFY(rig.open({"docs/", "photos/", "alpha.txt"}));
        QVERIFY(rig.backend->addBookmarks({QUrl::fromLocalFile(rig.at("docs")).toString(), QUrl::fromLocalFile(rig.at("alpha.txt")).toString()}));
        QVERIFY(rig.backend->isBookmarked(rig.at("docs")));
        QVERIFY(!rig.backend->isBookmarked(rig.at("alpha.txt")));
        // Pinning it again must not unpin it or list it twice.
        rig.backend->addBookmarks({QUrl::fromLocalFile(rig.at("docs")).toString()});
        QVERIFY(rig.backend->isBookmarked(rig.at("docs")));
        rig.backend->removeBookmark(rig.at("docs"));
        QVERIFY(!rig.backend->isBookmarked(rig.at("docs")));
        QCOMPARE(rig.warnings, QStringList());
    }

    void folderModelKnowsTheBranch() {
        QTemporaryDir dir;
        populate(dir.path(), {"repo/.git/", "repo/src/deep/", "plain/", "worktree/"});
        write(dir.path() + "/repo/.git/HEAD", "ref: refs/heads/fix/tides\n");
        QCOMPARE(FolderModel::branchOf(dir.path() + "/repo"), QString("fix/tides"));
        QCOMPARE(FolderModel::branchOf(dir.path() + "/repo/src/deep"), QString("fix/tides"));
        QCOMPARE(FolderModel::branchOf(dir.path() + "/plain"), QString());
        // A worktree points elsewhere, and a detached head shows its commit.
        write(dir.path() + "/worktree/.git", "gitdir: " + dir.path().toUtf8() + "/repo/.git\n");
        write(dir.path() + "/repo/.git/HEAD", "0123456789abcdef\n");
        QCOMPARE(FolderModel::branchOf(dir.path() + "/worktree"), QString("0123456"));

        FolderModel model;
        model.load(dir.path() + "/repo");
        QTRY_COMPARE(model.branch(), QString("0123456"));
        model.load(dir.path() + "/plain");
        QTRY_COMPARE(model.branch(), QString());
    }

    void backendListsFoldersForThePathBar() {
        QTemporaryDir dir;
        populate(dir.path(), {"b10/", "b2/", ".secret/", "file.txt"});
        Backend backend(dir.filePath("settings.ini"), dir.path(), false);
        QSignalSpy listed(&backend, &Backend::foldersListed);
        backend.listFolders(dir.path());
        QTRY_COMPARE(listed.count(), 1);
        QCOMPARE(listed.first().at(1).toStringList(), QStringList({"b2", "b10"}));
    }

    void folderModelFollowsTheDisk() {
        QTemporaryDir dir;
        populate(dir.path(), {"one.txt"});
        FolderModel model;
        model.load(dir.path());
        QTRY_COMPARE(model.count(), 1);
        populate(dir.path(), {"two.txt"});
        QTRY_COMPARE_WITH_TIMEOUT(model.count(), 2, 3000);

        model.load(dir.path() + "/missing");
        QTRY_VERIFY(!model.error().isEmpty());
        QCOMPARE(model.count(), 0);
    }

    void backendWalksItsHistory() {
        QTemporaryDir dir;
        populate(dir.path(), {"a/b/"});
        Backend backend(dir.filePath("settings.ini"), dir.path() + "/a", false);
        QCOMPARE(backend.path(), dir.path() + "/a");
        QVERIFY(!backend.canGoBack());

        backend.goTo(dir.path() + "/a/b");
        QCOMPARE(backend.path(), dir.path() + "/a/b");
        QVERIFY(backend.canGoBack());
        backend.back();
        QCOMPARE(backend.path(), dir.path() + "/a");
        QVERIFY(backend.canGoForward());
        backend.forward();
        QCOMPARE(backend.path(), dir.path() + "/a/b");
        backend.up();
        QCOMPARE(backend.path(), dir.path() + "/a");
        // Going up leaves you looking at the folder you came out of.
        QTRY_COMPARE(backend.model()->selectedPaths(), QStringList({dir.path() + "/a/b"}));

        backend.goTo(dir.path() + "/nowhere");
        QCOMPARE(backend.path(), dir.path() + "/a");
        QVERIFY(backend.noticeIsError());
        QVERIFY(!backend.notice().isEmpty());

        const QVariantList parts = backend.pathParts();
        QCOMPARE(parts.first().toMap().value("path").toString(), QString("/"));
        QCOMPARE(parts.last().toMap().value("name").toString(), QString("a"));
    }

    void backendRemembersHowYouLikeIt() {
        QTemporaryDir dir;
        const QString settings = dir.filePath("settings.ini");
        {
            Backend backend(settings, dir.path(), false);
            backend.setViewMode(1);
            backend.model()->setShowHidden(true);
            backend.model()->sortBy(FolderModel::Modified);
        }
        Backend again(settings, dir.path(), false);
        QCOMPARE(again.viewMode(), 1);
        QVERIFY(again.model()->showHidden());
        QCOMPARE(again.model()->sortColumn(), int(FolderModel::Modified));
        QVERIFY(again.model()->sortDescending());
    }

    void backendNamesThings() {
        QTemporaryDir dir;
        populate(dir.path(), {"taken.txt", "plain.txt"});
        Backend backend(dir.filePath("settings.ini"), dir.path(), false);
        QVERIFY(!backend.nameError("", {}).isEmpty());
        QVERIFY(!backend.nameError("a/b", {}).isEmpty());
        QVERIFY(!backend.nameError("..", {}).isEmpty());
        QVERIFY(!backend.nameError("taken.txt", {}).isEmpty());
        QVERIFY(backend.nameError("taken.txt", "taken.txt").isEmpty());
        QVERIFY(backend.nameError("fresh.txt", {}).isEmpty());

        QVERIFY(backend.newFolder("Docs").isEmpty());
        QVERIFY(QFileInfo(dir.path() + "/Docs").isDir());
        QVERIFY(!backend.newFolder("Docs").isEmpty());
        // What was just made is what is selected.
        QTRY_COMPARE(backend.model()->selectedPaths(), QStringList({dir.path() + "/Docs"}));

        QVERIFY(backend.rename(dir.path() + "/plain.txt", "renamed.txt").isEmpty());
        QVERIFY(QFileInfo::exists(dir.path() + "/renamed.txt"));
        QVERIFY(!QFileInfo::exists(dir.path() + "/plain.txt"));
        QVERIFY(!backend.rename(dir.path() + "/renamed.txt", "taken.txt").isEmpty());
    }

    void backendCopiesCutsAndPastes() {
        QTemporaryDir dir;
        populate(dir.path(), {"from/", "to/"});
        write(dir.path() + "/from/note.txt", "hello");
        Backend backend(dir.filePath("settings.ini"), dir.path() + "/from", false);
        QTRY_COMPARE(backend.model()->count(), 1);

        backend.model()->select(0, 0);
        backend.copySelected();
        QVERIFY(backend.clipboardHasFiles());
        backend.goTo(dir.path() + "/to");
        backend.paste();
        QTRY_VERIFY(QFileInfo::exists(dir.path() + "/to/note.txt"));
        QVERIFY(QFileInfo::exists(dir.path() + "/from/note.txt"));

        // Nothing is ever overwritten: a second paste makes a copy beside it.
        backend.paste();
        QTRY_VERIFY(QFileInfo::exists(dir.path() + "/to/note (copy).txt"));

        backend.goTo(dir.path() + "/from");
        QTRY_COMPARE(backend.model()->count(), 1);
        backend.model()->select(0, 0);
        backend.cutSelected();
        backend.paste(dir.path() + "/to");
        QTRY_VERIFY(!QFileInfo::exists(dir.path() + "/from/note.txt"));
        QTRY_VERIFY(QFileInfo::exists(dir.path() + "/to/note (copy 2).txt"));
        QTRY_VERIFY(!backend.clipboardHasFiles());
        QTRY_VERIFY(!backend.busy());
    }

    void backendDeletesWhatItIsToldTo() {
        QTemporaryDir dir;
        populate(dir.path(), {"gone/", "gone/inside.txt", "kept.txt"});
        Backend backend(dir.filePath("settings.ini"), dir.path(), false);
        QTRY_COMPARE(backend.model()->count(), 2);
        backend.model()->select(0, 0);
        backend.deleteSelected();
        QTRY_VERIFY(!QFileInfo::exists(dir.path() + "/gone"));
        QVERIFY(QFileInfo::exists(dir.path() + "/kept.txt"));
        QTRY_COMPARE(backend.model()->count(), 1);
    }

    void backendTabsAndBookmarksPersist() {
        QTemporaryDir dir;
        populate(dir.path(), {"one/", "two/", "three/"});
        const QString settings = dir.filePath("settings.ini");
        {
            Backend backend(settings, dir.path() + "/one", false);
            QCOMPARE(backend.tabCount(), 1);
            backend.newTab(dir.path() + "/two");
            QCOMPARE(backend.tabCount(), 2);
            QCOMPARE(backend.activeTab(), 1);
            QCOMPARE(backend.path(), dir.path() + "/two");
            backend.prevTab();
            QCOMPARE(backend.activeTab(), 0);
            QCOMPARE(backend.path(), dir.path() + "/one");
            backend.nextTab();
            QCOMPARE(backend.activeTab(), 1);
            backend.closeTab(1);
            QCOMPARE(backend.tabCount(), 1);
            QCOMPARE(backend.path(), dir.path() + "/one");

            QVERIFY(!backend.isBookmarked(dir.path() + "/three"));
            backend.toggleBookmark(dir.path() + "/three");
            QVERIFY(backend.isBookmarked(dir.path() + "/three"));
            QCOMPARE(backend.bookmarks().size(), 1);

            backend.setSidebarVisible(false);
            backend.setSidebarWidth(260);
            backend.setPreviewVisible(true);
            backend.setGridSize(140);
        }
        Backend again(settings, dir.path() + "/one", false);
        QVERIFY(again.isBookmarked(dir.path() + "/three"));
        QVERIFY(!again.sidebarVisible());
        QCOMPARE(again.sidebarWidth(), 260);
        QVERIFY(again.previewVisible());
        QCOMPARE(again.gridSize(), 140);
        again.removeBookmark(dir.path() + "/three");
        QVERIFY(!again.isBookmarked(dir.path() + "/three"));
    }

    void backendNewFileDuplicateDropArchivesAndPreview() {
        QTemporaryDir dir;
        populate(dir.path(), {"sub/", "notes.txt"});
        write(dir.path() + "/notes.txt", "line one\nline two\n");
        Backend backend(dir.filePath("settings.ini"), dir.path(), false);
        QTRY_COMPARE(backend.model()->count(), 2);

        // Ctrl-deselecting a folder leaves singleSelectedIsDir consistent with the remaining file.
        backend.model()->select(0, 0); // sub/
        backend.model()->select(1, 1); // + notes.txt
        backend.model()->select(0, 1); // - sub/
        QCOMPARE(backend.model()->selectedCount(), 1);
        QVERIFY(!backend.model()->singleSelectedIsDir());
        QCOMPARE(backend.model()->firstSelectedPath(), dir.path() + "/notes.txt");

        // New file, executable toggle, and preview snippet.
        QVERIFY(backend.newFile("script.sh").isEmpty());
        QVERIFY(QFileInfo::exists(dir.path() + "/script.sh"));
        QVERIFY(backend.setExecutable(dir.path() + "/script.sh", true));
        QVERIFY(QFileInfo(dir.path() + "/script.sh").isExecutable());
        const QVariantMap pv = backend.previewData(dir.path() + "/notes.txt");
        QVERIFY(pv.value("textSnippet").toString().contains("line one"));

        // Duplicate and drag-drop move.
        QTRY_COMPARE(backend.model()->count(), 3);
        backend.model()->select(backend.model()->indexOfPath(dir.path() + "/notes.txt"), 0);
        backend.duplicateSelected();
        QTRY_VERIFY(QFileInfo::exists(dir.path() + "/notes (copy).txt"));

        backend.dropPaths({dir.path() + "/notes (copy).txt"}, dir.path() + "/sub", false);
        QTRY_VERIFY(QFileInfo::exists(dir.path() + "/sub/notes (copy).txt"));
        QVERIFY(!QFileInfo::exists(dir.path() + "/notes (copy).txt"));

        // Compress and extract with bsdtar.
        backend.model()->select(backend.model()->indexOfPath(dir.path() + "/notes.txt"), 0);
        backend.compressSelected();
        QTRY_VERIFY(QFileInfo::exists(dir.path() + "/notes.tar.gz"));
        backend.extractArchive(dir.path() + "/notes.tar.gz");
        QTRY_VERIFY(QFileInfo::exists(dir.path() + "/notes/notes.txt"));
        QTRY_VERIFY(!backend.busy());
    }

    void desktopAppsAndTrashMetadataWork() {
        QTemporaryDir dir;
        const QString appsDir = dir.path() + "/apps";
        QDir().mkpath(appsDir);
        write(appsDir + "/editor.desktop",
              "[Desktop Entry]\nType=Application\nName=NotePad\nComment=Edit text\nExec=notepad %F\nMimeType=text/plain;\n");
        write(appsDir + "/hidden.desktop",
              "[Desktop Entry]\nType=Application\nName=Secret\nExec=secret %F\nNoDisplay=true\n");
        write(appsDir + "/viewer.desktop",
              "[Desktop Entry]\nType=Application\nName=Viewer\nExec=viewer %F\nMimeType=image/png;\n");
        write(dir.path() + "/hello.txt", "hi");

        const auto apps = DesktopApps::appsForFile(dir.path() + "/hello.txt", {appsDir});
        QCOMPARE(apps.size(), 2);
        QCOMPARE(apps.first().name, QString("NotePad"));
        QVERIFY(apps.first().recommended);
        QVERIFY(!apps.last().recommended);

        // Trash info parsing and restoration using isolated XDG_DATA_HOME.
        const QByteArray oldXdg = qgetenv("XDG_DATA_HOME");
        qputenv("XDG_DATA_HOME", (dir.path() + "/xdg").toUtf8());
        const QString trashFiles = dir.path() + "/xdg/Trash/files";
        const QString trashInfo = dir.path() + "/xdg/Trash/info";
        QDir().mkpath(trashFiles);
        QDir().mkpath(trashInfo);
        const QString origDir = dir.path() + "/origin";
        QDir().mkpath(origDir);
        write(trashFiles + "/lost.txt", "recovered");
        write(trashInfo + "/lost.txt.trashinfo",
              "[Trash Info]\nPath=" + (origDir + "/lost.txt").toUtf8() + "\nDeletionDate=2026-12-17T10:00:00\n");

        {
            Backend backend(dir.filePath("settings.ini"), trashFiles, false);
            QVERIFY(backend.inTrash());
            QTRY_COMPARE(backend.model()->count(), 1);
            QCOMPARE(backend.trashInfo(trashFiles + "/lost.txt").value("originalPath").toString(), origDir + "/lost.txt");
            backend.model()->select(0, 0);
            backend.restoreSelected();
            QTRY_VERIFY(QFileInfo::exists(origDir + "/lost.txt"));
            QVERIFY(!QFileInfo::exists(trashFiles + "/lost.txt"));
            QVERIFY(!QFileInfo::exists(trashInfo + "/lost.txt.trashinfo"));
        }
        if (oldXdg.isEmpty())
            qunsetenv("XDG_DATA_HOME");
        else
            qputenv("XDG_DATA_HOME", oldXdg);
    }

    void transferProgressCancelConflictsAndMeasure() {
        QTemporaryDir dir;
        populate(dir.path(), {"src/", "dst/"});
        const QByteArray payload(600 * 1024, 'A');
        write(dir.path() + "/src/big.bin", payload);
        write(dir.path() + "/dst/big.bin", "old");

        // Chunked copy reports byte progress and honors cancellation.
        qint64 reported = 0;
        std::atomic_bool cancel{false};
        FileOps::TransferControl ctrl;
        ctrl.cancelled = &cancel;
        ctrl.onProgress = [&](qint64 delta, const QString &) { reported += delta; };
        QString err;
        QVERIFY2(FileOps::copyEntryWithProgress(dir.path() + "/src/big.bin", dir.path() + "/dst/copied.bin", ctrl, &err),
                 qPrintable(err));
        QCOMPARE(reported, payload.size());

        cancel.store(true);
        QVERIFY(!FileOps::copyEntryWithProgress(dir.path() + "/src/big.bin", dir.path() + "/dst/aborted.bin", ctrl, &err));
        QVERIFY(!QFileInfo::exists(dir.path() + "/dst/aborted.bin"));

        // Measure recursive folder size.
        const FileOps::MeasureResult m = FileOps::measurePath(dir.path() + "/src");
        QCOMPARE(m.items, 1);
        QCOMPARE(m.bytes, payload.size());

        // Paste conflict detection + Skip and Replace policies.
        Backend backend(dir.filePath("settings.ini"), dir.path() + "/src", false);
        QTRY_COMPARE(backend.model()->count(), 1);
        backend.model()->select(0, 0);
        backend.copySelected();
        QCOMPARE(backend.pasteConflicts(dir.path() + "/dst"), QStringList({"big.bin"}));
        backend.paste(dir.path() + "/dst", 2); // Skip
        QTRY_VERIFY(!backend.busy());
        QCOMPARE(QFileInfo(dir.path() + "/dst/big.bin").size(), 3);
        backend.paste(dir.path() + "/dst", 1); // Replace
        QTRY_COMPARE(QFileInfo(dir.path() + "/dst/big.bin").size(), payload.size());
    }

    void undoRedoBatchRenameAndSplitView() {
        QTemporaryDir dir;
        populate(dir.path(), {"left/", "right/", "left/a.txt", "left/b.txt"});
        Backend backend(dir.filePath("settings.ini"), dir.path() + "/left", false);
        QTRY_COMPARE(backend.model()->count(), 2);

        // New folder -> Undo -> Redo.
        QVERIFY(backend.newFolder("temp").isEmpty());
        QVERIFY(QFileInfo(dir.path() + "/left/temp").isDir());
        QVERIFY(backend.canUndo());
        backend.undoLastAction();
        QVERIFY(!QFileInfo::exists(dir.path() + "/left/temp"));
        QVERIFY(backend.canRedo());
        backend.redoLastAction();
        QVERIFY(QFileInfo(dir.path() + "/left/temp").isDir());
        QDir(dir.path() + "/left/temp").removeRecursively();

        // Batch rename with prefix + numbering, then undo.
        const QStringList targets{dir.path() + "/left/a.txt", dir.path() + "/left/b.txt"};
        const QVariantList preview = backend.previewBatchRename(targets, "", "", "img_", "", true, 1);
        QCOMPARE(preview.size(), 2);
        QCOMPARE(preview.at(0).toMap().value("after").toString(), QString("img_a 1.txt"));
        QVERIFY(backend.applyBatchRename(targets, "", "", "img_", "", true, 1).isEmpty());
        QVERIFY(QFileInfo::exists(dir.path() + "/left/img_a 1.txt"));
        QVERIFY(QFileInfo::exists(dir.path() + "/left/img_b 2.txt"));
        backend.undoLastAction();
        QTRY_VERIFY(QFileInfo::exists(dir.path() + "/left/a.txt"));
        QTRY_VERIFY(!backend.busy());
        QVERIFY(QFileInfo::exists(dir.path() + "/left/b.txt"));

        // Dual-pane split view + moveToOtherPane.
        backend.setSplitView(true);
        backend.goToInPane(1, dir.path() + "/right");
        QCOMPARE(backend.secondaryPath(), dir.path() + "/right");
        backend.setActivePane(0);
        QTRY_COMPARE(backend.model()->count(), 2);
        backend.model()->select(0, 0);
        backend.moveToOtherPane();
        QTRY_VERIFY(QFileInfo::exists(dir.path() + "/right/a.txt"));
        QTRY_VERIFY(!backend.busy());
        QVERIFY(!QFileInfo::exists(dir.path() + "/left/a.txt"));
        backend.undoLastAction();
        QTRY_VERIFY(QFileInfo::exists(dir.path() + "/left/a.txt"));
        QTRY_VERIFY(!backend.busy());

        // Async folder size measurement.
        backend.measureFolderSize(dir.path() + "/left");
        QTRY_VERIFY(!backend.measuringSize());
        QCOMPARE(backend.measuredPath(), dir.path() + "/left");
        QVERIFY(backend.measuredItems() >= 2);
    }

    void searcherThumbCacheGvfsAndSession() {
        QTemporaryDir dir;
        populate(dir.path(), {"t1/", "t2/", "t1/nested/", "t1/nested/deep_match.txt", "t1/other.md"});

        // Recursive search finds nested files.
        FileSearcher searcher;
        searcher.search(dir.path() + "/t1", "deep");
        QTRY_VERIFY(!searcher.running());
        QCOMPARE(searcher.count(), 1);
        QCOMPARE(searcher.results().first().toMap().value("name").toString(), QString("deep_match.txt"));

        // Disk-cached thumbnails write and reuse PNG cache files.
        QImage img(120, 80, QImage::Format_RGB32);
        img.fill(Qt::red);
        const QString imgPath = dir.path() + "/t1/photo.png";
        QVERIFY(img.save(imgPath, "PNG"));
        const QString cacheDir = dir.path() + "/thumbcache";
        ThumbnailProvider provider(cacheDir);
        const QString id = QString::fromLatin1(imgPath.toUtf8().toBase64(QByteArray::Base64UrlEncoding));
        QSize outSize;
        const QImage thumb = provider.requestImage(id, &outSize, QSize(64, 64));
        QVERIFY(!thumb.isNull());
        QVERIFY(outSize.width() <= 64 && outSize.height() <= 64);
        const QString cachedFile = ThumbnailProvider::cachePathFor(imgPath, cacheDir);
        QVERIFY(QFileInfo::exists(cachedFile));
        const QImage thumb2 = provider.requestImage(id, &outSize, QSize(64, 64));
        QVERIFY(!thumb2.isNull());

        // GVfs network mount label parsing.
        const QString gvfs = dir.path() + "/gvfs";
        QDir().mkpath(gvfs + "/sftp:host=devbox.local,user=moh");
        QDir().mkpath(gvfs + "/smb-share:server=nas,share=media,host=nas.local");
        const QVariantList net = Drives::parseGvfsDir(gvfs);
        QCOMPARE(net.size(), 2);
        QCOMPARE(net.at(0).toMap().value("name").toString(), QString("devbox.local (sftp)"));
        QCOMPARE(net.at(1).toMap().value("name").toString(), QString("nas.local/media (smb-share)"));

        // Session restore brings back open tabs when launched with no startPath.
        const QString settings = dir.filePath("session.ini");
        {
            Backend b(settings, dir.path() + "/t1", false);
            b.newTab(dir.path() + "/t2");
            QCOMPARE(b.tabCount(), 2);
        }
        Backend restored(settings, {}, false);
        QCOMPARE(restored.tabCount(), 2);
        QCOMPARE(restored.path(), dir.path() + "/t2");
    }

    void otherWindowsLeaveTheSessionAlone() {
        QTemporaryDir dir;
        populate(dir.path(), {"one/", "two/"});
        const QString settings = dir.filePath("settings.ini");
        {
            Backend window(settings, dir.path() + "/one", false);
            window.newTab(dir.path() + "/two");
        }
        {
            Backend dialog(settings, dir.path(), false);
            dialog.leaveSessionAlone();
            dialog.goTo(dir.path() + "/one");
        }
        QCOMPARE(Backend(settings, {}, false).tabCount(), 2);

        QCOMPARE(Backend::pathFromArgument("file:///tmp/a%20b", "/home"), QString("/tmp/a b"));
        QCOMPARE(Backend::pathFromArgument("../x", "/home/me"), QString("/home/x"));
        QCOMPARE(Backend::pathFromArgument("/etc/", "/home"), QString("/etc"));
    }

    void drivesKeepOnlyUsableVolumes() {
        auto volume = [](const QString &usage, const QString &label, bool ignore = false, qulonglong size = 500000000000ULL) {
            InterfaceMap interfaces;
            interfaces["org.freedesktop.UDisks2.Block"] = {{"IdUsage", usage}, {"IdLabel", label}, {"IdType", "ntfs"},
                                                           {"HintIgnore", ignore}, {"Size", size}};
            interfaces["org.freedesktop.UDisks2.Filesystem"] = {};
            return interfaces;
        };
        const QString base = "/org/freedesktop/UDisks2/block_devices/";
        // An encrypted disk's unlocked volume: its object path hides the dash in dm-0.
        auto unlocked = volume("filesystem", "Vault");
        unlocked["org.freedesktop.UDisks2.Block"]["Device"] = QByteArray("/dev/dm-0\0", 10);
        ObjectMap objects;
        objects[QDBusObjectPath(base + "dm_2d0")] = unlocked;
        objects[QDBusObjectPath(base + "sda1")] = volume("filesystem", "Games");
        objects[QDBusObjectPath(base + "sda2")] = volume("filesystem", "Hidden", true);
        objects[QDBusObjectPath(base + "sda3")] = volume("filesystem", "Root");
        objects[QDBusObjectPath(base + "sda4")] = volume("other", "Swap");
        objects[QDBusObjectPath(base + "sdb1")] = volume("filesystem", "", false, 2000000000ULL);
        auto loop = volume("filesystem", "Image");
        loop["org.freedesktop.UDisks2.Loop"] = {};
        objects[QDBusObjectPath(base + "loop0")] = loop;
        objects[QDBusObjectPath(base + "nodisk")] = {{"org.freedesktop.UDisks2.Block", {{"IdUsage", "filesystem"}, {"Size", 5}}}};

        const QHash<QString, QStringList> mounts{{"/dev/dm-0", {"/", "/home"}}, {"/dev/sda3", {"/"}}, {"/dev/sdb1", {"/run/media/me/stick", "/mnt/stick/deeper"}}};
        const QList<Drives::Volume> volumes = Drives::parse(objects, mounts);
        QCOMPARE(volumes.size(), 2);
        QCOMPARE(volumes.at(0).device, QString("/dev/sda1"));
        QCOMPARE(volumes.at(0).name, QString("Games"));
        QVERIFY(volumes.at(0).mountPath.isEmpty());
        QCOMPARE(volumes.at(1).device, QString("/dev/sdb1"));
        QVERIFY(!volumes.at(1).name.isEmpty());
        QCOMPARE(volumes.at(1).mountPath, QString("/mnt/stick/deeper").size() < QString("/run/media/me/stick").size()
                                              ? QString("/mnt/stick/deeper") : QString("/run/media/me/stick"));
    }

    void themeDerivesItsShades() {
        QTemporaryDir dir;
        Theme theme(dir.path());
        // Surfaces sit between the background and the text, and never equal either.
        QVERIFY(theme.surface() != theme.background());
        QVERIFY(theme.surface().lightnessF() > theme.background().lightnessF());
        QVERIFY(theme.hover().lightnessF() > theme.surface().lightnessF());
        QVERIFY(theme.dim().lightnessF() < theme.foreground().lightnessF());
    }

    void themeKeepsTextReadable() {
        // A pale accent on paper and a dark one on black both still read as text.
        for (const QByteArray &palette : {QByteArray("mode = \"light\"\naccent = \"#ffe680\"\nbackground = \"#fafafa\"\nforeground = \"#202020\"\n"),
                                          QByteArray("mode = \"dark\"\naccent = \"#30304a\"\nbackground = \"#0c0b0c\"\nforeground = \"#fafcfb\"\n")}) {
            QTemporaryDir dir;
            QVERIFY(QDir(dir.path()).mkpath("theme"));
            QVERIFY(write(dir.path() + "/theme/colors.toml", palette));
            Theme theme(dir.path());
            QVERIFY(Theme::contrast(theme.accentInk(), theme.elevated()) >= 4.5);
            QVERIFY(Theme::contrast(theme.dim(), theme.background()) >= 4.5);
            QVERIFY(Theme::contrast(theme.paperInk(), theme.paper()) >= 3);
            // Every mark is its own color, and stands out from what is behind it.
            QStringList seen;
            const QVariantMap marks = theme.marks();
            for (const QString &name : Theme::markNames()) {
                const QColor mark = marks.value(name).value<QColor>();
                QVERIFY(Theme::contrast(mark, theme.background()) >= 1.8);
                QVERIFY(!seen.contains(mark.name()));
                seen << mark.name();
            }
            QVERIFY(theme.panelRadius() > theme.controlRadius() && theme.controlRadius() > theme.smallRadius());
        }
    }

    void themeFallsBack() {
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#FFD60A"));
        QCOMPARE(theme.accentForeground(), QColor("black"));
        QVERIFY(!theme.light());
        QCOMPARE(theme.radius(), 0);
    }

    void themeReadsThePalette() {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml", "mode = \"light\"\n"
                                                         "theme_type = \"dark\"\n"
                                                         "accent = \"#112233\"\n"
                                                         "bg = #fafafa # paper\n"
                                                         "foreground = '#202020'\n"
                                                         "color1 = \"#aa0000\"\n"));

        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#112233"));
        QCOMPARE(theme.accentForeground(), QColor("white"));
        QCOMPARE(theme.background(), QColor("#fafafa"));
        QCOMPARE(theme.foreground(), QColor("#202020"));
        QCOMPARE(theme.colors().value("red").value<QColor>(), QColor("#aa0000"));
        QVERIFY(theme.light());
    }

    void themeAsksHyprlandAgainOnlyWhenItReloads() {
        // The fake Hyprland lives outside the theme directory, whose changes
        // the Theme also follows.
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));

        // Once on start, and once more when the event socket connects.
        Theme theme(dir.path(), nullptr, command, events.fullServerName());
        QTRY_VERIFY(events.hasPendingConnections());
        QLocalSocket *hyprland = events.nextPendingConnection();
        QTRY_COMPARE(lines(hypr.filePath("calls")), 2);
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":10}"));
        QTest::qWait(300);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        // Events arrive in pieces; only a whole configreloaded line counts.
        hyprland->write("activewindow>>kitty,~\nconfigrel");
        hyprland->flush();
        QTest::qWait(100);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        hyprland->write("oaded>>\n");
        QTRY_COMPARE(theme.radius(), 10);
        QCOMPARE(lines(hypr.filePath("calls")), 3);
    }

    void themeReachesHyprlandOnceItListens() {
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        Theme theme(dir.path(), nullptr, command, hypr.filePath("events.sock"));
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":8}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));
        QTRY_VERIFY_WITH_TIMEOUT(events.hasPendingConnections(), 5000);
        QTRY_COMPARE(theme.radius(), 8);
    }

    void translatorFallsBackToEnglish() {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Save").isNull());
    }

    void translatorFollowsTheLanguageFile() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "pt-BR\n"));
        QVERIFY(write(dir.path() + "/pt.json", R"({"Save": "Guardar", "Open": "Abrir"})"));
        QVERIFY(write(dir.path() + "/pt-BR.json", R"({"Save": "Salvar"})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("pt-BR"));
        QCOMPARE(translator.translate("Main", "Save"), QString("Salvar"));
        QCOMPARE(translator.translate("Main", "Open"), QString("Abrir"));
        QVERIFY(translator.translate("Main", "Quit").isNull());
    }

    void translatorSeesAFirstPick() {
        // Before the first pick there is no ~/.config/omarchy to watch.
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/da.json", R"({"Save": "Gem"})"));
        Translator translator(dir.path() + "/omarchy/language", dir.path());
        QVERIFY(QDir(dir.path()).mkpath("omarchy"));
        QVERIFY(write(dir.path() + "/omarchy/language", "da\n"));
        QTRY_COMPARE(translator.translate("Main", "Save"), QString("Gem"));
    }

    void translatorPicksPluralForms() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "ru\n"));
        QVERIFY(write(dir.path() + "/en.json", R"({"%n clips": {"one": "%n clip", "other": "%n clips"},
                                                   "%n files": {"one": "%n file", "other": "%n files"}})"));
        QVERIFY(write(dir.path() + "/ru.json", R"({"%n clips": {"one": "%n клип", "few": "%n клипа", "many": "%n клипов", "other": "%n клипа"}})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 21), QString("%n клип"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 22), QString("%n клипа"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 25), QString("%n клипов"));
        // An untranslated counted string falls back to English, with English rules.
        QCOMPARE(translator.translate("Main", "%n files", nullptr, 21), QString("%n files"));
    }

    void englishCatalogListsEveryString() {
        // en.json is what translators work from: every text the sources
        // translate is in it, as itself or, when counted, as its English
        // plural forms, and nothing else is.
        const QString sources = QFileInfo(QFINDTESTDATA("../src/Main.qml")).absolutePath();
        QStringList problems;
        const QMap<QString, bool> used = translatables(sources, &problems);
        const QJsonObject english = readCatalog(sources + "/i18n/en.json");
        for (auto it = used.begin(); it != used.end(); ++it) {
            const QJsonValue value = english.value(it.key());
            if (value.isUndefined())
                problems << "missing from en.json: " + it.key();
            else if (it.value() && (value.toObject().keys() != QStringList{"one", "other"}
                                    || value.toObject().value("other").toString() != it.key()))
                problems << "counted, so needs its one and other forms: " + it.key();
            else if (!it.value() && value.toString() != it.key())
                problems << "should be itself: " + it.key();
        }
        for (const QString &key : english.keys())
            if (!used.contains(key))
                problems << "in en.json but no source translates it: " + key;
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void catalogsMatchTheEnglishOne() {
        // A catalog may lack a string (it shows in English meanwhile), but what
        // it has translates something in en.json, with the same placeholders,
        // and a counted string has every form its language uses.
        const QString folder = QFileInfo(QFINDTESTDATA("../src/i18n/en.json")).absolutePath();
        const QJsonObject english = readCatalog(folder + "/en.json");
        QStringList problems;
        for (const QFileInfo &file : QDir(folder).entryInfoList({"*.json"}, QDir::Files)) {
            const QString code = file.completeBaseName();
            const QJsonObject catalog = readCatalog(file.filePath());
            if (catalog.isEmpty())
                problems << code + ": not a JSON object, or empty";
            // Some languages reach a form only at a million ("many" in French).
            QSet<QString> categories{"other", Translator::pluralCategory(code, 1000000)};
            for (long long n = 0; n <= 1000; ++n)
                categories << Translator::pluralCategory(code, n);
            for (auto it = catalog.begin(); it != catalog.end(); ++it) {
                const QString where = code + ": " + it.key() + ": ";
                const QJsonValue source = english.value(it.key());
                if (source.isUndefined()) {
                    problems << where + "not in en.json";
                } else if (source.isString()) {
                    if (!it.value().isString() || it.value().toString().isEmpty())
                        problems << where + "needs a translation";
                    else if (placeholders(it.value().toString()) != placeholders(it.key()))
                        problems << where + "has other placeholders than the English";
                } else {
                    const QJsonObject forms = it.value().toObject();
                    const QStringList wanted = placeholders(source.toObject().value("other").toString());
                    for (const QString &category : categories)
                        if (forms.value(category).toString().isEmpty())
                            problems << where + "needs its " + category + " form";
                    // A form other than "other" may say its number in words.
                    for (auto form = forms.begin(); form != forms.end(); ++form) {
                        const QStringList has = placeholders(form.value().toString());
                        QStringList needed = wanted;
                        if (form.key() != "other")
                            needed.removeIf([&](const QString &p) { return p.endsWith('n') && !has.contains(p); });
                        if (has != needed)
                            problems << where + form.key() + " has other placeholders than the English";
                    }
                }
            }
        }
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void windowWalksRowsWithTheKeyboard() {
        Rig rig;
        QVERIFY(rig.open(kFiveEntries));
        auto *status = rig.find("status");
        QVERIFY(status);
        QCOMPARE(status->property("text").toString(), QString("5 items"));

        // Arrow keys walk the rows, folders first.
        rig.key(Qt::Key_Down);
        QTRY_COMPARE(rig.model->selectedPaths(), QStringList({rig.at("docs")}));
        rig.key(Qt::Key_Down);
        rig.key(Qt::Key_Down);
        QCOMPARE(rig.model->selectedPaths(), QStringList({rig.at("alpha.txt")}));
        QCOMPARE(status->property("text").toString(), QString("1 selected · 9 bytes"));

        rig.key(Qt::Key_A, Qt::ControlModifier);
        QCOMPARE(rig.model->selectedCount(), 5);
        rig.key(Qt::Key_Escape);
        QCOMPARE(rig.model->selectedCount(), 0);

        // Return opens a folder, and Alt+Up comes back out of it.
        rig.key(Qt::Key_Down);
        rig.key(Qt::Key_Return);
        QTRY_COMPARE(rig.backend->path(), rig.at("docs"));
        QTRY_VERIFY(rig.find("message")->property("visible").toBool());
        rig.key(Qt::Key_Up, Qt::AltModifier);
        QTRY_COMPARE(rig.backend->path(), rig.dir.path());
        QVERIFY2(rig.warnings.isEmpty(), qPrintable(rig.warnings.join('\n')));
    }

    void windowSelectsWithTheMouse() {
        Rig rig;
        QVERIFY(rig.open(kFiveEntries));
        auto *list = rig.find("fileList");
        QVERIFY(list);
        // A click selects a row; a click in the empty space lets go. The rows
        // arrive with a short animation, so let it finish first.
        QTest::qWait(500);
        rig.click(list, QPointF(200, 38 * 2 + 19));
        QTRY_COMPARE(rig.model->selectedPaths(), QStringList({rig.at("alpha.txt")}));
        rig.click(list, QPointF(200, list->height() - 12));
        QTRY_COMPARE(rig.model->selectedCount(), 0);

        // Dragging a box over the empty space selects the rows it touches.
        const QPoint from = list->mapToScene(QPointF(300, list->height() - 30)).toPoint();
        QTest::mousePress(rig.window, Qt::LeftButton, {}, from);
        for (int step = 1; step <= 12; ++step)
            QTest::mouseMove(rig.window, from + QPoint(step * 20, -step * (from.y() - list->mapToScene(QPointF(300, 60)).toPoint().y()) / 12));
        QTRY_COMPARE(rig.model->selectedCount(), 4);
        rig.shot("DRIFT_TEST_SHOT");
        QTest::mouseRelease(rig.window, Qt::LeftButton, {}, list->mapToScene(QPointF(540, 60)).toPoint());
        QCOMPARE(rig.model->selectedCount(), 4);
        QVERIFY(!rig.model->selectedPaths().contains(rig.at("docs")));
        rig.key(Qt::Key_Escape);
        QCOMPARE(rig.model->selectedCount(), 0);
        QVERIFY2(rig.warnings.isEmpty(), qPrintable(rig.warnings.join('\n')));
    }

    void windowRenamesInPlace() {
        // F2 starts inline rename, with the extension left out of the selection.
        Rig rig;
        QVERIFY(rig.open(kFiveEntries));
        rig.model->select(rig.model->indexOfPath(rig.at("beta.txt")), 0);
        rig.key(Qt::Key_F2);
        QTRY_VERIFY(rig.find("inlineRenameField"));
        QTRY_VERIFY(rig.find("inlineRenameField")->hasActiveFocus());
        for (const char letter : QByteArray("omega"))
            QTest::keyClick(rig.window, letter);
        rig.key(Qt::Key_Return);
        QTRY_VERIFY(QFileInfo::exists(rig.at("omega.txt")));
        QVERIFY(!QFileInfo::exists(rig.at("beta.txt")));
        QTRY_VERIFY(!rig.find("inlineRenameField"));
        QVERIFY2(rig.warnings.isEmpty(), qPrintable(rig.warnings.join('\n')));
    }

    void windowMenusFollowTheClick() {
        Rig rig;
        QVERIFY(rig.open(kFiveEntries));
        auto *list = rig.find("fileList");
        QVERIFY(list);
        // Right-clicking a folder shows folder actions.
        auto *fileMenu = rig.popup("fileMenu");
        QVERIFY(fileMenu);
        QTest::qWait(300);
        rig.click(list, QPointF(180, 18), Qt::RightButton);
        QTRY_VERIFY(fileMenu->property("opened").toBool());
        QVERIFY(fileMenu->property("singleFolder").toBool());
        QCOMPARE(fileMenu->property("firstPath").toString(), rig.at("docs"));
        rig.shot("DRIFT_MENU_SHOT");
        rig.key(Qt::Key_Escape);
        QTRY_VERIFY(!fileMenu->property("visible").toBool());

        // Right-clicking empty space lets go of the selection and opens the folder's menu.
        auto *folderMenu = rig.popup("folderMenu");
        QVERIFY(folderMenu);
        QVERIFY(rig.model->selectedCount() > 0);
        rig.click(list, QPointF(260, list->height() - 24), Qt::RightButton);
        QTRY_VERIFY(folderMenu->property("opened").toBool());
        QCOMPARE(rig.model->selectedCount(), 0);
        rig.shot("DRIFT_FOLDER_MENU_SHOT");
        rig.key(Qt::Key_Escape);
        QTRY_VERIFY(!folderMenu->property("visible").toBool());

        // On a short tiled window the menu stays inside it.
        rig.window->resize(520, 340);
        QTest::qWait(120);
        rig.click(list, QPointF(160, 18), Qt::RightButton);
        QTRY_VERIFY(fileMenu->property("opened").toBool());
        QVERIFY(fileMenu->property("height").toReal() <= rig.window->height() - 16 + 1);
        QVERIFY(fileMenu->property("y").toReal() + fileMenu->property("height").toReal() <= rig.window->height());
        rig.shot("DRIFT_MENU_SHORT_SHOT");
        QVERIFY2(rig.warnings.isEmpty(), qPrintable(rig.warnings.join('\n')));
    }

    void windowGridTakesClicksToo() {
        Rig rig;
        QVERIFY(rig.open(kFiveEntries));
        rig.key(Qt::Key_2, Qt::ControlModifier);
        QCOMPARE(rig.backend->viewMode(), 1);
        QTRY_VERIFY(rig.find("fileGrid"));
        auto *grid = rig.find("fileGrid");
        auto *folderMenu = rig.popup("folderMenu");
        rig.model->select(0, 0);
        QCOMPARE(rig.model->selectedCount(), 1);
        rig.click(grid, QPointF(260, grid->height() - 24));
        QTRY_COMPARE(rig.model->selectedCount(), 0);
        rig.model->select(0, 0);
        rig.click(grid, QPointF(260, grid->height() - 24), Qt::RightButton);
        QTRY_VERIFY(folderMenu->property("opened").toBool());
        QCOMPARE(rig.model->selectedCount(), 0);
        rig.key(Qt::Key_Escape);
        QTRY_VERIFY(!folderMenu->property("visible").toBool());
        rig.key(Qt::Key_1, Qt::ControlModifier);
        QTRY_VERIFY(rig.find("fileList"));
        QVERIFY2(rig.warnings.isEmpty(), qPrintable(rig.warnings.join('\n')));
    }

    void windowOpensItsPanels() {
        // Tabs, split view, command palette, recursive search, inspector, help, and narrow windows.
        Rig rig;
        QVERIFY(rig.open(kFiveEntries));
        rig.key(Qt::Key_T, Qt::ControlModifier);
        QCOMPARE(rig.backend->tabCount(), 2);
        rig.key(Qt::Key_W, Qt::ControlModifier);
        QCOMPARE(rig.backend->tabCount(), 1);
        rig.key(Qt::Key_F3);
        QVERIFY(rig.backend->splitView());
        rig.key(Qt::Key_F3);
        QVERIFY(!rig.backend->splitView());
        const struct { const char *name; Qt::Key key; Qt::KeyboardModifiers modifiers; } panels[] = {
            {"commandPalette", Qt::Key_K, Qt::ControlModifier},
            {"searchOverlay", Qt::Key_F, Qt::ControlModifier | Qt::ShiftModifier},
            {"help", Qt::Key_F1, {}}};
        for (const auto &panel : panels) {
            auto *popup = rig.popup(panel.name);
            QVERIFY(popup);
            rig.key(panel.key, panel.modifiers);
            QTRY_VERIFY(popup->property("opened").toBool());
            // A popup animates out: `opened` drops at once, `visible` after.
            rig.key(Qt::Key_Escape);
            QTRY_VERIFY(!popup->property("visible").toBool());
        }
        rig.key(Qt::Key_I, Qt::ControlModifier);
        QVERIFY(rig.backend->previewVisible());
        rig.window->resize(480, 380);
        QTest::qWait(150);
        rig.key(Qt::Key_B, Qt::ControlModifier);
        QTest::qWait(100);
        rig.key(Qt::Key_Escape);
        rig.window->resize(1120, 720);
        QTest::qWait(100);
        QVERIFY2(rig.warnings.isEmpty(), qPrintable(rig.warnings.join('\n')));
    }
};

QTEST_MAIN(DriftTests)
#include "drift_tests.moc"

#include "look.h"
#include "kinds.h"
#include "peek.h"

#include <QCollator>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QUrl>
#include <algorithm>

namespace {

constexpr int kMostEntries = 300;
constexpr qint64 kMostText = 200 * 1024;

QString sizeText(qint64 bytes) {
    return QLocale().formattedDataSize(bytes, 1, QLocale::DataSizeSIFormat);
}

// The first of a program's output lines, without waiting for a huge listing.
QStringList firstOutput(const QString &program, const QStringList &arguments, int most, bool *more = nullptr) {
    QProcess process;
    process.setStandardErrorFile(QProcess::nullDevice());
    process.start(program, arguments);
    QStringList lines;
    QElapsedTimer waited;
    waited.start();
    while (waited.elapsed() < 4000) {
        while (process.canReadLine() && lines.size() <= most)
            lines << QString::fromUtf8(process.readLine()).chopped(1);
        if (lines.size() > most || (process.state() == QProcess::NotRunning && !process.canReadLine()))
            break;
        process.waitForReadyRead(200);
    }
    if (const QByteArray rest = process.readAll(); !rest.isEmpty() && lines.size() < most)
        lines << QString::fromUtf8(rest);
    if (process.state() != QProcess::NotRunning) {
        process.kill();
        process.waitForFinished(500);
    }
    if (more)
        *more = lines.size() > most;
    return lines.mid(0, most);
}

QVariantMap listFolder(const QString &path) {
    auto infos = QDir(path).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot);
    QCollator order;
    order.setNumericMode(true);
    order.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(infos.begin(), infos.end(), [&order](const QFileInfo &a, const QFileInfo &b) {
        return a.isDir() != b.isDir() ? a.isDir() : order.compare(a.fileName(), b.fileName()) < 0;
    });
    Kinds::ByName kinds;
    QVariantList entries;
    for (const QFileInfo &info : infos.mid(0, kMostEntries))
        entries << QVariantMap{{"name", info.fileName()}, {"path", info.filePath()},
                               {"kind", info.isDir() ? QStringLiteral("folder") : kinds.of(info)},
                               {"note", info.isDir() ? QString() : sizeText(info.size())}};
    return {{"form", "list"}, {"entries", entries}, {"more", int(infos.size() - entries.size())},
            {"facts", QObject::tr("%Ln items", "", infos.size())}};
}

QVariantMap listArchive(const QString &path) {
    bool more = false;
    const QStringList names = firstOutput("bsdtar", {"-tf", path}, 4000, &more);
    if (names.isEmpty())
        return {};
    Kinds::ByName kinds;
    // Its top level, with how much is under each folder there.
    QStringList order;
    QHash<QString, int> under;
    QSet<QString> folders;
    int files = 0;
    for (QString name : names) {
        if (name.startsWith("./"))
            name.remove(0, 2);
        if (name.isEmpty())
            continue;
        if (!name.endsWith('/'))
            ++files;
        const QString top = name.section('/', 0, 0);
        if (!under.contains(top))
            order << top;
        under[top] += name.endsWith('/') ? 0 : 1;
        if (name.contains('/'))
            folders << top;
    }
    std::stable_sort(order.begin(), order.end(), [&folders](const QString &a, const QString &b) { return folders.contains(a) && !folders.contains(b); });
    QVariantList entries;
    for (const QString &top : order.mid(0, kMostEntries)) {
        const bool folder = folders.contains(top);
        entries << QVariantMap{{"name", top}, {"kind", folder ? QStringLiteral("folder") : kinds.of(top)},
                               {"note", folder ? QObject::tr("%Ln files", "", under.value(top)) : QString()}};
    }
    return {{"form", "list"}, {"entries", entries}, {"more", int(order.size() - entries.size())},
            {"facts", more ? QObject::tr("Over %Ln files", "", files) : QObject::tr("%Ln files", "", files)}};
}

// How long it runs and what it says about itself.
QStringList mediaFacts(const QString &path, bool film) {
    QProcess probe;
    probe.start("ffprobe", {"-v", "error", "-print_format", "json", "-show_format", "-show_streams", path});
    if (!probe.waitForFinished(4000)) {
        probe.kill();
        probe.waitForFinished(500);
        return {};
    }
    const QJsonObject root = QJsonDocument::fromJson(probe.readAllStandardOutput()).object();
    const QJsonObject format = root.value("format").toObject();
    QStringList facts;
    if (film) {
        for (const QJsonValue &stream : root.value("streams").toArray())
            if (const QJsonObject s = stream.toObject(); s.value("codec_type") == "video") {
                facts << QStringLiteral("%1 × %2").arg(s.value("width").toInt()).arg(s.value("height").toInt());
                break;
            }
    } else {
        const QJsonObject tags = format.value("tags").toObject();
        for (const char *wanted : {"artist", "title", "album"})
            for (const QString &key : tags.keys())
                if (key.compare(QLatin1String(wanted), Qt::CaseInsensitive) == 0)
                    facts << tags.value(key).toString();
    }
    if (const double seconds = format.value("duration").toString().toDouble(); seconds > 0)
        facts << Look::duration(seconds);
    return facts;
}

const QSet<QString> &keywords() {
    static const QSet<QString> words = [] {
        const QString all = QStringLiteral(
            "and as async await auto bool break case catch char class const constexpr continue def default defer del delete do "
            "done double echo elif else end enum esac except export extends extern false fi final finally float fn for from func "
            "function global go goto if impl implements import in include inline int interface is lambda let local long loop "
            "match mod module mut namespace new nil none not null nullptr of operator or override package pass private property "
            "protected pub public raise readonly ref require return select self short signal signed sizeof static string struct "
            "super switch template then this throw trait true try type typedef typename union unsigned until use using var "
            "virtual void where while with yield");
        const QStringList list = all.split(' ');
        return QSet<QString>(list.begin(), list.end());
    }();
    return words;
}

} // namespace

QString Look::duration(double seconds) {
    const int total = qRound(seconds);
    const QString tail = QStringLiteral("%1:%2").arg(total / 60 % 60, total >= 3600 ? 2 : 1, 10, QLatin1Char('0')).arg(total % 60, 2, 10, QLatin1Char('0'));
    return total >= 3600 ? QStringLiteral("%1:%2").arg(total / 3600).arg(tail) : tail;
}

QVariantMap Look::read(const QString &path, const QString &kind) {
    const QFileInfo info(path);
    QVariantMap out;
    QStringList facts;
    const QString suffix = info.suffix().toLower();
    if (info.isDir()) {
        out = listFolder(path);
    } else if (kind == "image") {
        QImageReader reader(path);
        reader.setAutoTransform(true);
        if (reader.canRead()) {
            QSize size = reader.size();
            if (reader.transformation() & QImageIOHandler::TransformationRotate90)
                size.transpose();
            if (size.isValid())
                facts << QStringLiteral("%1 × %2").arg(size.width()).arg(size.height());
            const bool moving = (suffix == "gif" || suffix == "webp") && reader.supportsAnimation() && reader.imageCount() != 1;
            out = {{"form", "picture"}, {"moving", moving}, {"source", QUrl::fromLocalFile(path).toString(QUrl::FullyEncoded)}};
        }
    } else if (suffix == "pdf") {
        int pages = 0;
        for (const QString &line : firstOutput("pdfinfo", {path}, 60))
            if (line.startsWith("Pages:"))
                pages = line.mid(6).trimmed().toInt();
        if (pages > 0) {
            out = {{"form", "pages"}, {"pages", pages}};
            facts << QObject::tr("%Ln pages", "", pages);
        }
    } else if (kind == "video" || kind == "audio") {
        out = {{"form", kind == "video" ? "film" : "sound"}};
        facts << mediaFacts(path, kind == "video");
    } else if (kind == "archive") {
        out = listArchive(path);
    } else if (!PeekProvider::firstLines(path, 1).isEmpty() || (kind == "text" && info.size() > 0)) {
        QFile file(path);
        if (file.open(QIODevice::ReadOnly)) {
            const QByteArray start = file.read(kMostText);
            if (!start.contains('\0'))
                out = {{"form", "text"}, {"text", QString::fromUtf8(start)}, {"cut", !file.atEnd()}, {"suffix", suffix}};
        }
    }
    if (out.isEmpty())
        out = {{"form", "plain"}};
    if (const QString said = out.value("facts").toString(); !said.isEmpty())
        facts << said;
    if (!info.isDir())
        facts << sizeText(info.size());
    out["facts"] = facts.join(QStringLiteral(" · "));
    out["path"] = path;
    out["name"] = info.fileName().isEmpty() ? path : info.fileName();
    out["kind"] = info.isDir() ? QStringLiteral("folder") : kind;
    out["stamp"] = QString::number(info.lastModified().toMSecsSinceEpoch(), 36);
    return out;
}

QImage PageProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize) {
    const QString path = QString::fromUtf8(QByteArray::fromBase64(id.section('/', 0, 0).toLatin1(), QByteArray::Base64UrlEncoding));
    const QString number = id.section('/', 1, 1);
    const int side = std::clamp(std::max(requestedSize.width(), requestedSize.height()), 400, 2400);
    QTemporaryDir dir;
    QImage image;
    QProcess process;
    process.start("pdftoppm", {"-png", "-f", number, "-l", number, "-scale-to", QString::number(side), "-singlefile", path, dir.filePath("page")});
    if (process.waitForFinished(8000) && process.exitCode() == 0)
        image.load(dir.filePath("page.png"));
    if (size)
        *size = image.size();
    return image;
}

CodeTint::CodeTint(QTextDocument *document, const QString &suffix, const Colors &colors)
    : QSyntaxHighlighter(document), m_colors(colors) {
    static const QSet<QString> hash{"py", "sh", "bash", "zsh", "fish", "rb", "pl", "toml", "yaml", "yml", "conf", "cfg", "ini", "r",
                                    "cmake", "mk", "nix", "jl", "ex", "exs", "tcl", "awk", "properties", "desktop", "service"};
    static const QSet<QString> dash{"lua", "sql", "hs", "elm", "adb"};
    static const QSet<QString> markup{"html", "xml", "svg", "xhtml", "vue", "qrc", "ui", "plist"};
    if (hash.contains(suffix))
        m_lineComments = QStringList{"#"};
    else if (dash.contains(suffix))
        m_lineComments = QStringList{"--"};
    else if (!markup.contains(suffix))
        m_lineComments = QStringList{"//"};
    if (suffix == "php")
        m_lineComments << "#";
    if (markup.contains(suffix)) {
        m_open = "<!--";
        m_close = "-->";
    } else if (!hash.contains(suffix) && !dash.contains(suffix)) {
        m_open = "/*";
        m_close = "*/";
    }
}

void CodeTint::highlightBlock(const QString &text) {
    // Laying out one line's formats takes time that grows with their square.
    if (text.size() > 2000)
        return;
    int at = 0;
    setCurrentBlockState(0);
    const auto comment = [&](int from) {
        const int close = text.indexOf(m_close, from);
        const int end = close < 0 ? text.size() : close + m_close.size();
        if (close < 0)
            setCurrentBlockState(1);
        return end;
    };
    if (previousBlockState() == 1) {
        at = comment(0);
        setFormat(0, at, m_colors.comment);
    }
    while (at < text.size()) {
        const QChar c = text.at(at);
        const auto starts = [&](const QString &mark) { return !mark.isEmpty() && QStringView(text).mid(at).startsWith(mark); };
        if (starts(m_open)) {
            const int end = comment(at + m_open.size());
            setFormat(at, end - at, m_colors.comment);
            at = end;
        } else if (std::any_of(m_lineComments.begin(), m_lineComments.end(), starts) && (c != '#' || at == 0 || text.at(at - 1).isSpace())) {
            setFormat(at, text.size() - at, m_colors.comment);
            return;
        } else if (c == '"' || c == '\'' || c == '`') {
            int end = at + 1;
            while (end < text.size() && text.at(end) != c)
                end += text.at(end) == '\\' ? 2 : 1;
            // An apostrophe in running text opens nothing.
            if (end >= text.size() && c == '\'') {
                ++at;
                continue;
            }
            end = std::min<int>(end + 1, text.size());
            setFormat(at, end - at, m_colors.string);
            at = end;
        } else if (c.isDigit()) {
            int end = at;
            while (end < text.size() && (text.at(end).isLetterOrNumber() || text.at(end) == '.' || text.at(end) == '_'))
                ++end;
            setFormat(at, end - at, m_colors.number);
            at = end;
        } else if (c.isLetter() || c == '_') {
            int end = at;
            while (end < text.size() && (text.at(end).isLetterOrNumber() || text.at(end) == '_'))
                ++end;
            if (keywords().contains(text.mid(at, end - at)))
                setFormat(at, end - at, m_colors.keyword);
            at = end;
        } else {
            ++at;
        }
    }
}

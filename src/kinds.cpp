#include "kinds.h"

#include <QCoreApplication>
#include <QLocale>
#include <QMimeDatabase>
#include <QRegularExpression>
#include <QSet>
#include <algorithm>

namespace {

bool isCodeExtension(const QString &ext) {
    static const QSet<QString> exts{
        "c", "h", "cc", "cpp", "cxx", "hpp", "hh", "rs", "go", "py", "js", "jsx", "ts", "tsx",
        "qml", "java", "kt", "swift", "rb", "php", "lua", "sh", "bash", "zsh", "fish", "nix",
        "json", "toml", "yaml", "yml", "xml", "html", "css", "scss", "sql", "cmake", "zig", "dart"
    };
    return exts.contains(ext);
}

} // namespace

namespace Kinds {

QString of(const QMimeType &mime, const QFileInfo &info) {
    const QString name = mime.name();
    if (name.startsWith("image/"))
        return "image";
    if (name.startsWith("audio/"))
        return "audio";
    if (name.startsWith("video/"))
        return "video";
    static const QRegularExpression archive("^application/.*(zip|tar|rar|7z|xz|bzip|zstd|gzip|compress)");
    if (archive.match(name).hasMatch())
        return "archive";
    const QString ext = info.suffix().toLower();
    if (isCodeExtension(ext) || name.contains("script") || name == "application/json" || name == "application/xml"
        || name == "application/toml" || name.startsWith("text/x-"))
        return "code";
    if (mime.inherits("text/plain") || name == "application/pdf" || name.startsWith("application/vnd.oasis")
        || name.startsWith("application/vnd.openxmlformats") || name == "application/msword")
        return "text";
    if (info.isExecutable() && !info.isDir())
        return "exec";
    return "file";
}

QString label(const QString &kind) {
    const auto tr = [](const char *text) { return QCoreApplication::translate("Kinds", text); };
    if (kind == "image")
        return tr("Images");
    if (kind == "audio")
        return tr("Sound");
    if (kind == "video")
        return tr("Video");
    if (kind == "archive")
        return tr("Archives");
    if (kind == "code")
        return tr("Code");
    if (kind == "text")
        return tr("Text");
    if (kind == "exec")
        return tr("Programs");
    if (kind == "folder")
        return tr("Folders");
    return tr("Other");
}

QString ByName::of(const QString &fileName) {
    const int dot = fileName.lastIndexOf('.');
    const QString suffix = dot < 0 ? QString() : fileName.mid(dot + 1).toLower();
    if (suffix.isEmpty())
        return QStringLiteral("file");
    const auto known = m_known.constFind(suffix);
    if (known != m_known.constEnd())
        return *known;
    static const QMimeDatabase mimes;
    const QString kind = Kinds::of(mimes.mimeTypeForFile("x." + suffix, QMimeDatabase::MatchExtension), QFileInfo("x." + suffix));
    m_known.insert(suffix, kind);
    return kind;
}

QVariantList makeup(const QHash<QString, qint64> &bytes) {
    qint64 total = 0;
    for (qint64 b : bytes)
        total += b;
    if (total <= 0)
        return {};
    QList<std::pair<qint64, QString>> parts;
    qint64 rest = bytes.value("file");
    for (auto it = bytes.cbegin(); it != bytes.cend(); ++it) {
        if (it.key() == "file")
            continue;
        if (double(it.value()) / double(total) < .01)
            rest += it.value();
        else
            parts << std::pair{it.value(), it.key()};
    }
    std::sort(parts.begin(), parts.end(), [](const auto &a, const auto &b) { return a > b; });
    if (rest > 0)
        parts << std::pair{rest, QStringLiteral("file")};
    QVariantList out;
    for (const auto &[size, kind] : std::as_const(parts))
        out << QVariantMap{{"kind", kind}, {"label", label(kind)}, {"bytes", size},
                           {"text", QLocale().formattedDataSize(size, 1, QLocale::DataSizeSIFormat)},
                           {"share", double(size) / double(total)}};
    return out;
}

} // namespace Kinds

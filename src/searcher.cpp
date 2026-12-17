#include "searcher.h"

#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QRegularExpression>
#include <QtConcurrent>

namespace {

QString quickKind(const QFileInfo &fi, QMimeDatabase &db) {
    if (fi.isDir())
        return QStringLiteral("folder");
    const QMimeType mime = db.mimeTypeForFile(fi, QMimeDatabase::MatchExtension);
    const QString name = mime.name();
    if (name.startsWith("image/")) return QStringLiteral("image");
    if (name.startsWith("audio/")) return QStringLiteral("audio");
    if (name.startsWith("video/")) return QStringLiteral("video");
    static const QRegularExpression archive("^application/.*(zip|tar|rar|7z|xz|bzip|zstd|gzip|compress)");
    if (archive.match(name).hasMatch()) return QStringLiteral("archive");
    if (mime.inherits("text/plain") || name == "application/pdf") return QStringLiteral("text");
    return QStringLiteral("file");
}

} // namespace

FileSearcher::FileSearcher(QObject *parent) : QObject(parent) {
    connect(&m_watcher, &QFutureWatcherBase::finished, this, [this] {
        const Result r = m_watcher.result();
        if (r.generation != m_generation)
            return;
        m_results = r.items;
        m_truncated = r.truncated;
        m_running = false;
        emit changed();
    });
}

FileSearcher::~FileSearcher() {
    if (m_cancel)
        m_cancel->store(true, std::memory_order_relaxed);
    m_watcher.waitForFinished();
}

void FileSearcher::search(const QString &rootDir, const QString &query, bool showHidden) {
    cancel();
    const QString needle = query.trimmed();
    m_rootPath = QDir::cleanPath(rootDir);
    m_query = needle;
    m_results.clear();
    m_truncated = false;
    if (needle.isEmpty() || !QFileInfo(m_rootPath).isDir()) {
        m_running = false;
        emit changed();
        return;
    }

    const int gen = ++m_generation;
    auto flag = std::make_shared<std::atomic_bool>(false);
    m_cancel = flag;
    m_running = true;
    emit changed();

    const QString root = m_rootPath;
    m_watcher.setFuture(QtConcurrent::run([root, needle, showHidden, flag, gen] {
        Result res;
        res.generation = gen;
        constexpr int kLimit = 200;
        QMimeDatabase db;
        const QDir base(root);
        QDir::Filters filters = QDir::AllEntries | QDir::NoDotAndDotDot;
        if (showHidden)
            filters |= QDir::Hidden;

        QDirIterator it(root, filters, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            if (flag->load(std::memory_order_relaxed))
                return res;
            const QString path = it.next();
            const QFileInfo fi = it.fileInfo();
            const QString name = fi.fileName();
            const QString relPath = base.relativeFilePath(path);
            if (!showHidden && (relPath.startsWith(QLatin1Char('.')) || relPath.contains(QStringLiteral("/."))))
                continue;
            if (!name.contains(needle, Qt::CaseInsensitive))
                continue;
            if (res.items.size() >= kLimit) {
                res.truncated = true;
                break;
            }
            const QString parentDir = fi.absolutePath();
            QString relDir = base.relativeFilePath(parentDir);
            if (relDir == QLatin1String("."))
                relDir.clear();
            res.items << QVariantMap{
                {QStringLiteral("name"), name},
                {QStringLiteral("path"), path},
                {QStringLiteral("parentDir"), parentDir},
                {QStringLiteral("relativeDir"), relDir},
                {QStringLiteral("isDir"), fi.isDir()},
                {QStringLiteral("kind"), quickKind(fi, db)},
            };
        }
        return res;
    }));
}

void FileSearcher::cancel() {
    ++m_generation;
    if (m_cancel) {
        m_cancel->store(true, std::memory_order_relaxed);
        m_cancel.reset();
    }
    if (m_running) {
        m_running = false;
        emit changed();
    }
}

void FileSearcher::clear() {
    cancel();
    m_query.clear();
    m_results.clear();
    m_truncated = false;
    emit changed();
}

#include "fileops.h"

#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QObject>
#include <filesystem>

namespace FileOps {

namespace {

bool taken(const QString &path) {
    const QFileInfo info(path);
    return info.exists() || info.isSymLink();
}

bool fail(QString *error, const QString &message) {
    if (error)
        *error = message;
    return false;
}

bool copyRegularFile(const QString &source, const QString &target, const TransferControl &ctrl, QString *error) {
    const QFileInfo srcInfo(source);
    QFile in(source);
    if (!in.open(QIODevice::ReadOnly))
        return fail(error, QObject::tr("Couldn't copy %1.").arg(srcInfo.fileName()));
    QFile out(target);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return fail(error, QObject::tr("Couldn't create %1.").arg(QFileInfo(target).fileName()));

    constexpr qint64 kChunk = 256 * 1024;
    QByteArray buffer;
    buffer.resize(kChunk);
    if (ctrl.onProgress)
        ctrl.onProgress(0, srcInfo.fileName());

    while (!in.atEnd()) {
        if (ctrl.isCancelled()) {
            out.close();
            QFile::remove(target);
            return fail(error, QObject::tr("Cancelled."));
        }
        const qint64 n = in.read(buffer.data(), kChunk);
        if (n < 0) {
            out.close();
            QFile::remove(target);
            return fail(error, QObject::tr("Couldn't copy %1.").arg(srcInfo.fileName()));
        }
        if (n == 0)
            break;
        if (out.write(buffer.constData(), n) != n) {
            out.close();
            QFile::remove(target);
            return fail(error, QObject::tr("Couldn't copy %1.").arg(srcInfo.fileName()));
        }
        if (ctrl.onProgress)
            ctrl.onProgress(n, srcInfo.fileName());
    }
    out.close();
    QFile::setPermissions(target, srcInfo.permissions());
    return true;
}

} // namespace

QString joinPath(const QString &directory, const QString &name) {
    if (directory.isEmpty() || directory == QLatin1String("/"))
        return QLatin1Char('/') + name;
    return directory.endsWith(QLatin1Char('/')) ? directory + name : directory + QLatin1Char('/') + name;
}

QString uniqueName(const QString &directory, const QString &name, bool isDir) {
    if (!taken(joinPath(directory, name)))
        return name;
    // A folder's dots are part of its name; a file keeps everything from the
    // first dot, so "a.tar.gz" becomes "a (copy).tar.gz".
    const qsizetype dot = isDir ? -1 : name.indexOf('.', 1);
    const QString base = dot > 0 ? name.left(dot) : name;
    const QString extension = dot > 0 ? name.mid(dot) : QString();
    for (int n = 1;; ++n) {
        const QString mark = n == 1 ? QStringLiteral(" (copy)") : QStringLiteral(" (copy %1)").arg(n);
        const QString candidate = base + mark + extension;
        if (!taken(joinPath(directory, candidate)))
            return candidate;
    }
}

MeasureResult measurePath(const QString &path, std::atomic_bool *cancelled) {
    MeasureResult r;
    const QFileInfo root(path);
    if (root.isSymLink() || !root.isDir()) {
        r.bytes = root.isSymLink() ? 0 : root.size();
        r.items = 1;
        return r;
    }
    QDirIterator it(path, QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System,
                    QDirIterator::Subdirectories);
    while (it.hasNext()) {
        if (cancelled && cancelled->load(std::memory_order_relaxed)) {
            r.cancelled = true;
            return r;
        }
        it.next();
        const QFileInfo fi = it.fileInfo();
        ++r.items;
        if (!fi.isDir() && !fi.isSymLink())
            r.bytes += fi.size();
    }
    return r;
}

bool copyEntryWithProgress(const QString &source, const QString &target, const TransferControl &ctrl, QString *error) {
    namespace fs = std::filesystem;
    if (ctrl.isCancelled())
        return fail(error, QObject::tr("Cancelled."));
    const QFileInfo info(source);
    std::error_code ec;
    const fs::file_status st = fs::symlink_status(fs::path(source.toStdString()), ec);
    if (!ec && fs::is_symlink(st)) {
        const fs::path rawTarget = fs::read_symlink(fs::path(source.toStdString()), ec);
        if (ec)
            return fail(error, QObject::tr("Couldn't copy %1.").arg(info.fileName()));
        fs::create_symlink(rawTarget, fs::path(target.toStdString()), ec);
        if (ec)
            return fail(error, QObject::tr("Couldn't copy %1.").arg(info.fileName()));
        return true;
    }
    if (!ec && (fs::is_fifo(st) || fs::is_socket(st) || fs::is_block_file(st) || fs::is_character_file(st)))
        return fail(error, QObject::tr("Couldn't copy %1.").arg(info.fileName()));
    if (info.isDir()) {
        if (target == source || target.startsWith(source + '/'))
            return fail(error, QObject::tr("A folder can't be copied into itself."));
        if (!QFileInfo(target).isDir() && !QDir().mkdir(target))
            return fail(error, QObject::tr("Couldn't create %1.").arg(QFileInfo(target).fileName()));
        const auto entries = QDir(source).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
        for (const QFileInfo &entry : entries) {
            if (ctrl.isCancelled())
                return fail(error, QObject::tr("Cancelled."));
            if (!copyEntryWithProgress(entry.filePath(), joinPath(target, entry.fileName()), ctrl, error))
                return false;
        }
        QFile::setPermissions(target, info.permissions());
        return true;
    }
    return copyRegularFile(source, target, ctrl, error);
}

bool copyEntry(const QString &source, const QString &target, QString *error) {
    return copyEntryWithProgress(source, target, TransferControl{}, error);
}

bool moveEntryWithProgress(const QString &source, const QString &target, const TransferControl &ctrl, QString *error) {
    if (ctrl.isCancelled())
        return fail(error, QObject::tr("Cancelled."));
    if (QFile::rename(source, target)) {
        if (ctrl.onProgress) {
            const QFileInfo fi(target);
            ctrl.onProgress(fi.isDir() ? 0 : fi.size(), fi.fileName());
        }
        return true;
    }
    // A different disk can't rename: copy, and only then remove the original.
    if (!copyEntryWithProgress(source, target, ctrl, error))
        return false;
    if (!removeEntry(source, nullptr))
        return fail(error, QObject::tr("Copied %1, but couldn't remove the original.").arg(QFileInfo(source).fileName()));
    return true;
}

bool moveEntry(const QString &source, const QString &target, QString *error) {
    return moveEntryWithProgress(source, target, TransferControl{}, error);
}

bool removeEntry(const QString &path, QString *error) {
    const QFileInfo info(path);
    const bool ok = (info.isDir() && !info.isSymLink()) ? QDir(path).removeRecursively() : QFile::remove(path);
    return ok || fail(error, QObject::tr("Couldn't delete %1.").arg(info.fileName()));
}

} // namespace FileOps

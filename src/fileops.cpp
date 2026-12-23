#include "fileops.h"
#include "kinds.h"
#include "marks.h"

#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QObject>
#include <QUuid>
#include <cerrno>
#include <cstdio>
#include <fcntl.h>
#include <filesystem>
#include <unistd.h>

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
    if (!out.open(QIODevice::WriteOnly | QIODevice::NewOnly))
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
    // The last block may still be in a buffer, and a full disk only shows when
    // it is written out.
    if (!out.flush()) {
        const bool full = out.error() == QFileDevice::ResourceError || errno == ENOSPC || errno == EDQUOT;
        out.close();
        QFile::remove(target);
        return fail(error, full ? QObject::tr("There isn't enough space for %1.").arg(srcInfo.fileName())
                                : QObject::tr("Couldn't copy %1.").arg(srcInfo.fileName()));
    }
    out.setFileTime(srcInfo.lastModified(), QFileDevice::FileModificationTime);
    out.close();
    QFile::setPermissions(target, srcInfo.permissions());
    return true;
}

// A rename that never replaces what is at `target` and never falls back to
// copying. QFile::rename would copy across disks by itself, with no progress,
// no way to cancel, and no check that the copy is whole.
bool renameOnly(const QString &source, const QString &target) {
    const QByteArray from = QFile::encodeName(source), to = QFile::encodeName(target);
    if (::renameat2(AT_FDCWD, from.constData(), AT_FDCWD, to.constData(), RENAME_NOREPLACE) == 0)
        return true;
    // Some filesystems (NTFS, network mounts) don't know that flag.
    if (errno != EINVAL && errno != ENOSYS && errno != EEXIST)
        return false;
    std::error_code ec;
    const bool sameFile = std::filesystem::equivalent(from.constData(), to.constData(), ec) && !ec;
    // The same file under both names is a change of case on a disk that ignores it.
    if (taken(target) && !(sameFile && source.compare(target, Qt::CaseInsensitive) == 0))
        return false;
    return ::rename(from.constData(), to.constData()) == 0;
}

// Waits until the disk really has what was copied to `path`.
bool settled(const QString &path) {
    const int fd = ::open(QFile::encodeName(QFileInfo(path).absolutePath()).constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (fd < 0)
        return false;
    const bool ok = ::syncfs(fd) == 0;
    ::close(fd);
    return ok;
}

// A hidden name beside `path` that nothing uses.
QString asideName(const QString &path) {
    return joinPath(QFileInfo(path).absolutePath(),
                    QStringLiteral(".drift-%1").arg(QUuid::createUuid().toString(QUuid::WithoutBraces)));
}

bool copyTree(const QString &source, const QString &target, const TransferControl &ctrl, QString *error);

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
    Kinds::ByName byName;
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
        if (!fi.isDir() && !fi.isSymLink()) {
            r.bytes += fi.size();
            r.kinds[byName.of(fi)] += fi.size();
        }
    }
    return r;
}

namespace {

// A copy keeps the color, as far as the disk it lands on can.
void carryMark(const QString &source, const QString &target) {
    if (const QString mark = Marks::of(source); !mark.isEmpty())
        Marks::set(target, mark);
}

bool copyTree(const QString &source, const QString &target, const TransferControl &ctrl, QString *error) {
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
        if (!QDir().mkdir(target))
            return fail(error, QObject::tr("Couldn't create %1.").arg(QFileInfo(target).fileName()));
        const auto entries = QDir(source).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
        for (const QFileInfo &entry : entries) {
            if (ctrl.isCancelled())
                return fail(error, QObject::tr("Cancelled."));
            if (!copyTree(entry.filePath(), joinPath(target, entry.fileName()), ctrl, error))
                return false;
        }
        QFile::setPermissions(target, info.permissions());
        carryMark(source, target);
        return true;
    }
    if (!copyRegularFile(source, target, ctrl, error))
        return false;
    carryMark(source, target);
    return true;
}

} // namespace

bool copyEntryWithProgress(const QString &source, const QString &target, const TransferControl &ctrl, QString *error) {
    if (taken(target))
        return fail(error, QObject::tr("%1 already exists in this folder.").arg(QFileInfo(target).fileName()));
    if (copyTree(source, target, ctrl, error))
        return true;
    // Half a folder is worse than none: it looks finished.
    if (taken(target))
        removeEntry(target, nullptr);
    return false;
}

bool copyEntry(const QString &source, const QString &target, QString *error) {
    return copyEntryWithProgress(source, target, TransferControl{}, error);
}

bool moveEntryWithProgress(const QString &source, const QString &target, const TransferControl &ctrl, QString *error) {
    if (ctrl.isCancelled())
        return fail(error, QObject::tr("Cancelled."));
    if (renameOnly(source, target)) {
        if (ctrl.onProgress) {
            const QFileInfo fi(target);
            ctrl.onProgress(fi.isDir() ? 0 : fi.size(), fi.fileName());
        }
        return true;
    }
    if (taken(target))
        return fail(error, QObject::tr("%1 already exists in this folder.").arg(QFileInfo(target).fileName()));
    // A different disk can't rename: copy, and only then remove the original.
    if (!copyEntryWithProgress(source, target, ctrl, error))
        return false;
    if (!settled(target)) {
        removeEntry(target, nullptr);
        return fail(error, QObject::tr("Couldn't copy %1.").arg(QFileInfo(source).fileName()));
    }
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

bool replaceEntryWithProgress(const QString &source, const QString &target, bool move, const TransferControl &ctrl,
                              QString *error) {
    if (source == target)
        return true;
    if (ctrl.isCancelled())
        return fail(error, QObject::tr("Cancelled."));
    // Replacing the folder the source is in would delete the source with it.
    if (source.startsWith(target + '/'))
        return fail(error, QObject::tr("Couldn't replace %1.").arg(QFileInfo(target).fileName()));
    const QString aside = asideName(target);
    if (taken(target) && !renameOnly(target, aside))
        return fail(error, QObject::tr("Couldn't replace %1.").arg(QFileInfo(target).fileName()));
    const bool ok = move ? moveEntryWithProgress(source, target, ctrl, error)
                         : copyEntryWithProgress(source, target, ctrl, error);
    if (!taken(aside))
        return ok;
    if (ok) {
        removeEntry(aside, nullptr);
        return true;
    }
    // Something half done may still be in the way. Never guess which one is
    // wanted: put the old one back beside it under a name that can be seen.
    const QFileInfo info(target);
    const QString back = uniqueName(info.absolutePath(), info.fileName(), QFileInfo(aside).isDir());
    renameOnly(aside, joinPath(info.absolutePath(), back));
    return false;
}

bool renameAll(const QList<QPair<QString, QString>> &pairs, QString *error) {
    struct Step { QString from, aside, to; };
    QList<Step> steps;
    for (const auto &p : pairs)
        if (p.first != p.second)
            steps << Step{p.first, asideName(p.first), p.second};
    qsizetype lifted = 0, landed = 0;
    while (lifted < steps.size() && renameOnly(steps[lifted].from, steps[lifted].aside))
        ++lifted;
    if (lifted == steps.size())
        while (landed < steps.size() && renameOnly(steps[landed].aside, steps[landed].to))
            ++landed;
    if (landed == steps.size())
        return true;
    const Step stuck = steps[lifted < steps.size() ? lifted : landed];
    const bool occupied = lifted == steps.size() && taken(stuck.to);
    for (qsizetype i = landed - 1; i >= 0; --i)
        renameOnly(steps[i].to, steps[i].aside);
    for (qsizetype i = lifted - 1; i >= 0; --i)
        renameOnly(steps[i].aside, steps[i].from);
    return fail(error, occupied ? QObject::tr("%1 already exists in this folder.").arg(QFileInfo(stuck.to).fileName())
                                : QObject::tr("Couldn't rename it. You may not have permission."));
}

} // namespace FileOps

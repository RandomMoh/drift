#include "fileops.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QObject>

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

} // namespace

QString uniqueName(const QString &directory, const QString &name, bool isDir) {
    if (!taken(directory + '/' + name))
        return name;
    // A folder's dots are part of its name; a file keeps everything from the
    // first dot, so "a.tar.gz" becomes "a (copy).tar.gz".
    const qsizetype dot = isDir ? -1 : name.indexOf('.', 1);
    const QString base = dot > 0 ? name.left(dot) : name;
    const QString extension = dot > 0 ? name.mid(dot) : QString();
    for (int n = 1;; ++n) {
        const QString mark = n == 1 ? QStringLiteral(" (copy)") : QStringLiteral(" (copy %1)").arg(n);
        const QString candidate = base + mark + extension;
        if (!taken(directory + '/' + candidate))
            return candidate;
    }
}

bool copyEntry(const QString &source, const QString &target, QString *error) {
    const QFileInfo info(source);
    if (info.isSymLink()) {
        if (!QFile::link(info.symLinkTarget(), target))
            return fail(error, QObject::tr("Couldn't copy %1.").arg(info.fileName()));
        return true;
    }
    if (info.isDir()) {
        if (target == source || target.startsWith(source + '/'))
            return fail(error, QObject::tr("A folder can't be copied into itself."));
        if (!QDir().mkdir(target))
            return fail(error, QObject::tr("Couldn't create %1.").arg(QFileInfo(target).fileName()));
        const auto entries = QDir(source).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
        for (const QFileInfo &entry : entries)
            if (!copyEntry(entry.filePath(), target + '/' + entry.fileName(), error))
                return false;
        QFile::setPermissions(target, info.permissions());
        return true;
    }
    if (!QFile::copy(source, target))
        return fail(error, QObject::tr("Couldn't copy %1.").arg(info.fileName()));
    return true;
}

bool moveEntry(const QString &source, const QString &target, QString *error) {
    if (QFile::rename(source, target))
        return true;
    // A different disk can't rename: copy, and only then remove the original.
    if (!copyEntry(source, target, error))
        return false;
    if (!removeEntry(source, nullptr))
        return fail(error, QObject::tr("Copied %1, but couldn't remove the original.").arg(QFileInfo(source).fileName()));
    return true;
}

bool removeEntry(const QString &path, QString *error) {
    const QFileInfo info(path);
    const bool ok = (info.isDir() && !info.isSymLink()) ? QDir(path).removeRecursively() : QFile::remove(path);
    return ok || fail(error, QObject::tr("Couldn't delete %1.").arg(info.fileName()));
}

} // namespace FileOps

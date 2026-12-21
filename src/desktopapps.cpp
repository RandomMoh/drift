#include "desktopapps.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QMimeDatabase>
#include <QMutex>
#include <QMutexLocker>
#include <QProcess>
#include <QSet>
#include <QStandardPaths>
#include <QUrl>
#include <algorithm>

namespace DesktopApps {

namespace {

QStringList defaultAppDirs() {
    QStringList dirs;
    for (const QString &loc : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation))
        if (QFileInfo(loc).isDir() && !dirs.contains(loc))
            dirs << loc;
    return dirs;
}

bool parseDesktopFile(const QString &filePath, AppEntry *out, QStringList *mimeTypes) {
    QFile f(filePath);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
        return false;
    bool inDesktopEntry = false;
    bool noDisplay = false;
    bool hidden = false;
    QString type;
    QString name, comment, exec, mimes;
    while (!f.atEnd()) {
        const QString line = QString::fromUtf8(f.readLine()).trimmed();
        if (line.isEmpty() || line.startsWith('#'))
            continue;
        if (line.startsWith('[')) {
            if (inDesktopEntry)
                break;
            inDesktopEntry = (line == QLatin1String("[Desktop Entry]"));
            continue;
        }
        if (!inDesktopEntry)
            continue;
        const qsizetype eq = line.indexOf('=');
        if (eq <= 0)
            continue;
        const QString key = line.left(eq).trimmed();
        const QString val = line.mid(eq + 1).trimmed();
        if (key == QLatin1String("Type"))
            type = val;
        else if (key == QLatin1String("Name") && name.isEmpty())
            name = val;
        else if (key == QLatin1String("Comment") && comment.isEmpty())
            comment = val;
        else if (key == QLatin1String("Exec") && exec.isEmpty())
            exec = val;
        else if (key == QLatin1String("MimeType"))
            mimes = val;
        else if (key == QLatin1String("NoDisplay"))
            noDisplay = (val.compare(QLatin1String("true"), Qt::CaseInsensitive) == 0);
        else if (key == QLatin1String("Hidden"))
            hidden = (val.compare(QLatin1String("true"), Qt::CaseInsensitive) == 0);
    }
    if (type != QLatin1String("Application") || noDisplay || hidden || name.isEmpty() || exec.isEmpty())
        return false;
    out->id = QFileInfo(filePath).fileName();
    out->desktopPath = filePath;
    out->name = name;
    out->comment = comment;
    out->exec = exec;
    *mimeTypes = mimes.split(';', Qt::SkipEmptyParts);
    return true;
}

struct ParsedDesktop {
    AppEntry entry;
    QStringList mimeTypes;
};

struct DesktopCache {
    QStringList dirs;
    QList<qint64> dirMtimes;
    QList<ParsedDesktop> parsed;
};

QList<ParsedDesktop> cachedDesktopFiles(const QStringList &dirs) {
    QList<qint64> mtimes;
    mtimes.reserve(dirs.size());
    for (const QString &d : dirs)
        mtimes << QFileInfo(d).lastModified().toMSecsSinceEpoch();

    static QMutex mutex;
    static DesktopCache cache;
    {
        QMutexLocker lock(&mutex);
        if (cache.dirs == dirs && cache.dirMtimes == mtimes && !cache.parsed.isEmpty())
            return cache.parsed;
    }

    QSet<QString> seenIds;
    QList<ParsedDesktop> parsed;
    for (const QString &dirPath : dirs) {
        const auto files = QDir(dirPath).entryInfoList({QStringLiteral("*.desktop")}, QDir::Files);
        for (const QFileInfo &df : files) {
            if (seenIds.contains(df.fileName()))
                continue;
            seenIds.insert(df.fileName());
            AppEntry app;
            QStringList appMimes;
            if (!parseDesktopFile(df.filePath(), &app, &appMimes))
                continue;
            parsed << ParsedDesktop{app, appMimes};
        }
    }

    {
        QMutexLocker lock(&mutex);
        cache.dirs = dirs;
        cache.dirMtimes = mtimes;
        cache.parsed = parsed;
    }
    return parsed;
}

} // namespace

QList<AppEntry> appsForFile(const QString &filePath, const QStringList &searchDirs) {
    static QMimeDatabase db;
    const QFileInfo fi(filePath);
    const QMimeType mime = fi.isDir() ? db.mimeTypeForName(QStringLiteral("inode/directory"))
                                      : db.mimeTypeForFile(fi, QMimeDatabase::MatchDefault);
    QSet<QString> targetMimes;
    if (mime.isValid()) {
        targetMimes.insert(mime.name());
        for (const QString &anc : mime.allAncestors())
            targetMimes.insert(anc);
    }

    const QStringList dirs = searchDirs.isEmpty() ? defaultAppDirs() : searchDirs;
    const QList<ParsedDesktop> parsed = cachedDesktopFiles(dirs);
    QList<AppEntry> entries;
    entries.reserve(parsed.size());
    for (const ParsedDesktop &item : parsed) {
        AppEntry app = item.entry;
        for (const QString &m : item.mimeTypes) {
            if (targetMimes.contains(m)) {
                app.recommended = true;
                break;
            }
        }
        entries << app;
    }
    std::sort(entries.begin(), entries.end(), [](const AppEntry &a, const AppEntry &b) {
        if (a.recommended != b.recommended)
            return a.recommended;
        return a.name.compare(b.name, Qt::CaseInsensitive) < 0;
    });
    return entries;
}

QVariantList appsVariantList(const QString &filePath, const QStringList &searchDirs) {
    QVariantList result;
    for (const AppEntry &app : appsForFile(filePath, searchDirs)) {
        result << QVariantMap{
            {QStringLiteral("id"), app.id},
            {QStringLiteral("desktopPath"), app.desktopPath},
            {QStringLiteral("name"), app.name},
            {QStringLiteral("comment"), app.comment},
            {QStringLiteral("recommended"), app.recommended},
        };
    }
    return result;
}

bool launchApp(const QString &desktopPath, const QStringList &filePaths) {
    if (desktopPath.isEmpty())
        return false;
    QStringList args{QStringLiteral("launch"), desktopPath};
    args << filePaths;
    return QProcess::startDetached(QStringLiteral("gio"), args);
}

bool setDefaultApp(const QString &desktopId, const QString &filePath) {
    if (desktopId.isEmpty() || filePath.isEmpty())
        return false;
    static QMimeDatabase db;
    const QFileInfo fi(filePath);
    const QMimeType mime = fi.isDir() ? db.mimeTypeForName(QStringLiteral("inode/directory"))
                                      : db.mimeTypeForFile(fi, QMimeDatabase::MatchDefault);
    if (!mime.isValid())
        return false;
    return QProcess::startDetached(QStringLiteral("xdg-mime"), {QStringLiteral("default"), desktopId, mime.name()});
}

TrashMeta parseTrashInfo(const QString &trashInfoPath, const QString &trashRoot) {
    TrashMeta meta;
    QFile f(trashInfoPath);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
        return meta;
    bool inSection = false;
    while (!f.atEnd()) {
        const QString line = QString::fromUtf8(f.readLine()).trimmed();
        if (line.startsWith('[')) {
            inSection = (line == QLatin1String("[Trash Info]"));
            continue;
        }
        if (!inSection)
            continue;
        if (line.startsWith(QLatin1String("Path="))) {
            const QString raw = line.mid(5);
            QString decoded = QUrl::fromPercentEncoding(raw.toUtf8());
            if (!decoded.startsWith('/')) {
                const QString base = trashRoot.isEmpty() ? QDir::homePath() : trashRoot;
                decoded = QDir::cleanPath(base + '/' + decoded);
            }
            meta.originalPath = decoded;
        } else if (line.startsWith(QLatin1String("DeletionDate="))) {
            meta.deletionDate = line.mid(13);
        }
    }
    meta.valid = !meta.originalPath.isEmpty();
    return meta;
}

} // namespace DesktopApps

#pragma once

#include <QList>
#include <QString>
#include <QStringList>
#include <QVariantList>

// Discovers desktop applications for "Open with..." and parses FreeDesktop Trash metadata.
namespace DesktopApps {

struct AppEntry {
    QString id;          // e.g. "org.gnome.TextEditor.desktop"
    QString desktopPath; // full path to .desktop file
    QString name;
    QString comment;
    QString exec;
    bool recommended = false;
};

struct TrashMeta {
    QString originalPath;
    QString deletionDate;
    bool valid = false;
};

QList<AppEntry> appsForFile(const QString &filePath, const QStringList &searchDirs = {});
QVariantList appsVariantList(const QString &filePath, const QStringList &searchDirs = {});
bool launchApp(const QString &desktopPath, const QStringList &filePaths);
bool setDefaultApp(const QString &desktopId, const QString &filePath);

TrashMeta parseTrashInfo(const QString &trashInfoPath, const QString &trashRoot = {});

} // namespace DesktopApps

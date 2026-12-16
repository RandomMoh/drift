#pragma once

#include <QString>

// File work that has no window: it runs on a worker thread, never overwrites
// anything, and says what went wrong in words a person can read.
namespace FileOps {

// `name` when it is free in `directory`, else "name (copy).ext", "name (copy 2).ext".
QString uniqueName(const QString &directory, const QString &name, bool isDir);

bool copyEntry(const QString &source, const QString &target, QString *error);
bool moveEntry(const QString &source, const QString &target, QString *error);
bool removeEntry(const QString &path, QString *error);

} // namespace FileOps

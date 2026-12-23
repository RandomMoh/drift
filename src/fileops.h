#pragma once

#include <QHash>
#include <QList>
#include <QPair>
#include <QString>
#include <QStringList>
#include <atomic>
#include <functional>

// File work that has no window: runs on a worker thread, supports chunked
// progress reporting and cancellation, preserves relative symlinks, and
// reports errors in plain words.
namespace FileOps {

enum class ConflictPolicy {
    KeepBoth = 0,
    Replace = 1,
    Skip = 2,
};

struct TransferControl {
    std::atomic_bool *cancelled = nullptr;
    std::function<void(qint64 bytesDelta, const QString &currentFile)> onProgress;
    ConflictPolicy conflict = ConflictPolicy::KeepBoth;

    bool isCancelled() const { return cancelled && cancelled->load(std::memory_order_relaxed); }
};

struct MeasureResult {
    qint64 bytes = 0;
    int items = 0;
    bool cancelled = false;
    // Bytes for every kind of file (see Kinds).
    QHash<QString, qint64> kinds;
};

// Joins directory and entry name without producing "//name" at "/".
QString joinPath(const QString &directory, const QString &name);

// `name` when it is free in `directory`, else "name (copy).ext", "name (copy 2).ext".
QString uniqueName(const QString &directory, const QString &name, bool isDir);

// Recursively sums file sizes and item count under `path`.
MeasureResult measurePath(const QString &path, std::atomic_bool *cancelled = nullptr);

// None of these ever write over something that is already at `target`: they
// fail instead, and clean up what they had started.
bool copyEntry(const QString &source, const QString &target, QString *error);
bool copyEntryWithProgress(const QString &source, const QString &target, const TransferControl &ctrl, QString *error);
bool moveEntry(const QString &source, const QString &target, QString *error);
bool moveEntryWithProgress(const QString &source, const QString &target, const TransferControl &ctrl, QString *error);
bool removeEntry(const QString &path, QString *error);

// Copies or moves `source` over `target`. What was at `target` is set aside
// first and only deleted once the new one is whole; if the transfer fails or
// is cancelled it goes back where it was.
bool replaceEntryWithProgress(const QString &source, const QString &target, bool move, const TransferControl &ctrl,
                              QString *error);

// Renames every {from, to} pair or none of them. Goes through temporary names,
// so names can trade places, and never lands on something already there.
bool renameAll(const QList<QPair<QString, QString>> &pairs, QString *error);

} // namespace FileOps

#include "foldermodel.h"

#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QLocale>
#include <QMimeDatabase>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QtConcurrent>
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

// What a file looks like in the window: the icon and the grouping follow it.
QString kindFor(const QMimeType &mime, const QFileInfo &info) {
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

QString cleanTypeText(const QMimeType &mime, const QFileInfo &info) {
    QString comment = mime.comment();
    if (comment.isEmpty() || comment.compare(QStringLiteral("unknown"), Qt::CaseInsensitive) == 0) {
        if (info.isExecutable())
            return QObject::tr("Executable");
        return QObject::tr("File");
    }
    return comment;
}

// Marks the folders everyone has, and the ones git keeps.
QString emblemFor(const QFileInfo &info) {
    static const QHash<QString, QString> known = [] {
        QHash<QString, QString> map;
        const QList<std::pair<QStandardPaths::StandardLocation, const char *>> places{
            {QStandardPaths::DesktopLocation, "desktop"}, {QStandardPaths::DocumentsLocation, "text"},
            {QStandardPaths::DownloadLocation, "download"}, {QStandardPaths::MusicLocation, "audio"},
            {QStandardPaths::PicturesLocation, "image"}, {QStandardPaths::MoviesLocation, "video"}};
        for (const auto &[location, glyph] : places)
            if (const QString path = QStandardPaths::writableLocation(location); path != QDir::homePath())
                map.insert(path, glyph);
        return map;
    }();
    if (const QString glyph = known.value(info.filePath()); !glyph.isEmpty())
        return glyph;
    return QFileInfo::exists(info.filePath() + "/.git") ? QStringLiteral("branch") : QString();
}

// Asking about every folder in turn is slow over a network.
bool isFarAway(const QString &path) {
    const QByteArray type = QStorageInfo(path).fileSystemType();
    return type.startsWith("nfs") || type.startsWith("cifs") || type.startsWith("smb") || type.startsWith("fuse.")
           || type == "9p";
}

QHash<QString, int> countEntries(const QStringList &folders) {
    QHash<QString, int> counts;
    if (folders.isEmpty() || isFarAway(folders.first()))
        return counts;
    for (const QString &folder : folders) {
        const QDir dir(folder);
        if (!dir.isReadable())
            continue;
        int count = 0;
        // Hidden ones stay out, or an empty-looking folder would claim to hold something.
        for (QDirIterator it(folder, QDir::AllEntries | QDir::NoDotAndDotDot | QDir::System); it.hasNext(); it.next())
            ++count;
        counts.insert(folder, count);
    }
    return counts;
}

ReadResult readDirectory(const QString &path, quint64 generation) {
    ReadResult result;
    result.generation = generation;
    const QFileInfo folder(path);
    if (!folder.isDir()) {
        result.error = QObject::tr("This folder doesn't exist.");
        return result;
    }
    if (!folder.isReadable() || !folder.isExecutable()) {
        result.error = QObject::tr("You don't have permission to open this folder.");
        return result;
    }
    result.branch = FolderModel::branchOf(path);
    QMimeDatabase mimes;
    const QLocale locale;
    const auto infos = QDir(path).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
    result.entries.reserve(infos.size());
    for (const QFileInfo &info : infos) {
        Entry entry;
        entry.name = info.fileName();
        entry.path = info.filePath();
        entry.isDir = info.isDir();
        entry.isLink = info.isSymLink();
        entry.hidden = entry.name.startsWith('.') || info.isHidden();
        entry.modified = info.lastModified();
        if (entry.isDir) {
            entry.kind = "folder";
            entry.emblem = emblemFor(info);
            entry.typeText = QObject::tr("Folder");
        } else {
            entry.size = info.size();
            entry.sizeText = locale.formattedDataSize(entry.size, 1, QLocale::DataSizeSIFormat);
            const QMimeType mime = mimes.mimeTypeForFile(info, QMimeDatabase::MatchExtension);
            entry.kind = kindFor(mime, info);
            entry.typeText = cleanTypeText(mime, info);
        }
        result.entries << entry;
    }
    return result;
}

} // namespace

QString FolderModel::branchOf(const QString &path) {
    for (QDir dir(path);;) {
        QString git = dir.filePath(".git");
        const QFileInfo info(git);
        // A worktree or submodule has a file there that says where the real one is.
        if (info.isFile()) {
            QFile link(git);
            if (link.open(QIODevice::ReadOnly) && link.peek(8) == "gitdir: ")
                git = dir.absoluteFilePath(QString::fromUtf8(link.readLine().mid(8)).trimmed());
        }
        QFile head(git + "/HEAD");
        if (info.exists() && head.open(QIODevice::ReadOnly)) {
            const QString text = QString::fromUtf8(head.readLine()).trimmed();
            static const QString ref = QStringLiteral("ref: refs/heads/");
            return text.startsWith(ref) ? text.mid(ref.size()) : text.left(7);
        }
        if (dir.isRoot() || !dir.cdUp())
            return {};
    }
}

QString FolderModel::dateText(const QDateTime &when, const QDateTime &now, const QLocale &locale) {
    if (!when.isValid())
        return {};
    const QDate day = when.date(), today = now.date();
    const QString time = locale.toString(when.time(), QLocale::ShortFormat);
    if (day == today)
        return tr("Today, %1").arg(time);
    if (day == today.addDays(-1))
        return tr("Yesterday, %1").arg(time);
    // The locale's own short date says whether the month or the day comes first.
    const QString order = locale.dateFormat(QLocale::ShortFormat);
    const bool dayFirst = order.indexOf('d') < order.indexOf('M');
    if (day.year() == today.year() && day < today)
        return locale.toString(when, dayFirst ? "d MMM" : "MMM d") + ", " + time;
    if (order.indexOf('y') < order.indexOf('M'))
        return locale.toString(day, QLocale::ShortFormat);
    return locale.toString(day, dayFirst ? "d MMM yyyy" : "MMM d, yyyy");
}

void FolderModel::waitForMidnight() {
    const QDateTime now = QDateTime::currentDateTime();
    m_midnight.start(int(now.msecsTo(now.date().addDays(1).startOfDay())) + 1000);
}

void FolderModel::countItems() {
    QStringList folders;
    for (const Entry &e : std::as_const(m_all))
        if (e.isDir)
            folders << e.path;
    if (folders.isEmpty())
        return;
    const quint64 gen = m_readGen;
    QtConcurrent::run(countEntries, folders).then(this, [this, gen](const QHash<QString, int> &counts) {
        if (gen != m_readGen || counts.isEmpty())
            return;
        for (Entry &e : m_all)
            e.items = counts.value(e.path, e.items);
        for (int i = 0; i < m_rows.size(); ++i) {
            const int items = counts.value(m_rows.at(i).path, -1);
            if (items >= 0 && items != m_rows.at(i).items) {
                m_rows[i].items = items;
                emit dataChanged(index(i), index(i), {ItemsRole});
            }
        }
    });
}

FolderModel::FolderModel(QObject *parent) : QAbstractListModel(parent) {
    m_collator.setNumericMode(true);
    m_collator.setCaseSensitivity(Qt::CaseInsensitive);

    // A change on disk reads the folder again once it has settled.
    m_refresh.setSingleShot(true);
    m_refresh.setInterval(200);
    connect(&m_refresh, &QTimer::timeout, this, &FolderModel::reload);
    m_typedReset.setSingleShot(true);
    m_typedReset.setInterval(900);
    connect(&m_typedReset, &QTimer::timeout, this, [this] { m_typed.clear(); });
    // Clear stale rows only if a slow folder (e.g. network mount) takes >120ms to read.
    m_clearTimer.setSingleShot(true);
    m_clearTimer.setInterval(120);
    connect(&m_clearTimer, &QTimer::timeout, this, [this] {
        if (!m_loading || m_rows.isEmpty())
            return;
        beginResetModel();
        m_all.clear();
        m_rows.clear();
        endResetModel();
        emit countChanged();
    });
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { m_refresh.start(); });
    connect(&m_reader, &QFutureWatcherBase::finished, this, &FolderModel::finishRead);
    // "Today" stops being true at midnight.
    m_midnight.setSingleShot(true);
    connect(&m_midnight, &QTimer::timeout, this, [this] {
        if (!m_rows.isEmpty())
            emit dataChanged(index(0), index(int(m_rows.size()) - 1), {ModifiedTextRole});
        waitForMidnight();
    });
    waitForMidnight();
}

QHash<int, QByteArray> FolderModel::roleNames() const {
    return {{NameRole, "name"},
            {PathRole, "path"},
            {IsDirRole, "isDir"},
            {IsLinkRole, "isLink"},
            {SizeRole, "size"},
            {SizeTextRole, "sizeText"},
            {ModifiedTextRole, "modifiedText"},
            {TypeTextRole, "typeText"},
            {KindRole, "kind"},
            {SelectedRole, "selected"},
            {HiddenRole, "hidden"},
            {CutRole, "cut"},
            {EmblemRole, "emblem"},
            {ItemsRole, "items"},
            {StampRole, "stamp"}};
}

QVariant FolderModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() >= m_rows.size())
        return {};
    const Entry &e = m_rows.at(index.row());
    switch (role) {
    case NameRole: return e.name;
    case PathRole: return e.path;
    case IsDirRole: return e.isDir;
    case IsLinkRole: return e.isLink;
    case SizeRole: return e.size;
    case SizeTextRole: return e.sizeText;
    case ModifiedTextRole: return dateText(e.modified, QDateTime::currentDateTime(), QLocale());
    case TypeTextRole: return e.typeText;
    case KindRole: return e.kind;
    case SelectedRole: return m_selected.contains(e.path);
    case HiddenRole: return e.hidden;
    case CutRole: return m_cutPaths.contains(e.path);
    case EmblemRole: return e.emblem;
    case ItemsRole: return e.items;
    case StampRole: return QString::number(e.modified.toMSecsSinceEpoch(), 36);
    }
    return {};
}

int FolderModel::totalCount() const {
    if (m_showHidden)
        return m_all.size();
    int visible = 0;
    for (const Entry &e : m_all)
        if (!e.hidden)
            ++visible;
    return visible;
}

qint64 FolderModel::selectedBytes() const {
    qint64 total = 0;
    for (const Entry &e : m_rows)
        if (!e.isDir && m_selected.contains(e.path))
            total += e.size;
    return total;
}

int FolderModel::indexOfPath(const QString &path) const {
    if (path.isEmpty())
        return -1;
    for (int i = 0; i < m_rows.size(); ++i)
        if (m_rows.at(i).path == path)
            return i;
    return -1;
}

QStringList FolderModel::selectedPaths() const {
    QStringList paths;
    for (const Entry &e : m_rows)
        if (m_selected.contains(e.path))
            paths << e.path;
    return paths;
}

QString FolderModel::firstSelectedPath() const {
    for (const Entry &e : m_rows)
        if (m_selected.contains(e.path))
            return e.path;
    return {};
}

bool FolderModel::singleSelectedIsDir() const {
    if (m_selected.size() != 1)
        return false;
    for (const Entry &e : m_rows)
        if (m_selected.contains(e.path))
            return e.isDir;
    return false;
}

bool FolderModel::singleSelectedIsArchive() const {
    if (m_selected.size() != 1)
        return false;
    for (const Entry &e : m_rows)
        if (m_selected.contains(e.path))
            return e.kind == QLatin1String("archive");
    return false;
}

void FolderModel::setCutPaths(const QSet<QString> &paths) {
    if (paths == m_cutPaths)
        return;
    const QSet<QString> before = m_cutPaths;
    m_cutPaths = paths;
    for (int i = 0; i < m_rows.size(); ++i) {
        const QString &p = m_rows.at(i).path;
        if (before.contains(p) != paths.contains(p))
            emit dataChanged(index(i), index(i), {CutRole});
    }
}

void FolderModel::load(const QString &path) {
    const QString clean = QDir::cleanPath(path);
    if (clean != m_path) {
        if (!m_watcher.directories().isEmpty())
            m_watcher.removePaths(m_watcher.directories());
        m_path = clean;
        m_pendingSelect.clear();
        m_folderSwitched = true;
        m_selected.clear();
        m_currentPath.clear();
        m_anchorPath.clear();
        m_error.clear();
        m_clearTimer.start();
        emit pathChanged();
        emit selectionChanged();
        emit currentChanged();
        emit errorChanged();
    }
    startRead();
}

void FolderModel::reload() {
    startRead();
}

void FolderModel::startRead() {
    if (!m_watcher.directories().contains(m_path))
        m_watcher.addPath(m_path);
    if (!m_loading) {
        m_loading = true;
        emit loadingChanged();
    }
    const quint64 gen = ++m_readGen;
    m_reader.setFuture(QtConcurrent::run(readDirectory, m_path, gen));
}

void FolderModel::finishRead() {
    const ReadResult result = m_reader.result();
    if (result.generation != m_readGen)
        return;
    m_clearTimer.stop();
    // Keep the counts already known, so the rows don't blink on a refresh.
    QHash<QString, int> known;
    for (const Entry &e : std::as_const(m_all))
        if (e.items >= 0)
            known.insert(e.path, e.items);
    m_all = result.entries;
    for (Entry &e : m_all)
        e.items = known.value(e.path, -1);
    if (m_error != result.error) {
        m_error = result.error;
        emit errorChanged();
    }
    if (m_branch != result.branch) {
        m_branch = result.branch;
        emit branchChanged();
    }
    rebuild();
    if (!m_pendingSelect.isEmpty()) {
        selectPaths(m_pendingSelect);
        m_pendingSelect.clear();
    }
    m_loading = false;
    emit loadingChanged();
    countItems();
}

void FolderModel::rebuild() {
    const QString needle = m_filter.trimmed();
    QList<QRegularExpression> globRegexes;
    if (!m_globFilters.isEmpty()) {
        globRegexes.reserve(m_globFilters.size());
        for (const QString &g : std::as_const(m_globFilters)) {
            if (g == QLatin1String("*") || g == QLatin1String("*.*")) {
                globRegexes.clear();
                break;
            }
            globRegexes << QRegularExpression(QRegularExpression::wildcardToRegularExpression(g),
                                              QRegularExpression::CaseInsensitiveOption);
        }
    }
    static QMimeDatabase mimes;
    const bool hasFileFilter = !globRegexes.isEmpty() || !m_mimeFilters.isEmpty();

    QList<Entry> rows;
    for (const Entry &e : std::as_const(m_all)) {
        if (e.hidden && !m_showHidden)
            continue;
        if (m_directoriesOnly && !e.isDir)
            continue;
        if (!e.isDir && hasFileFilter) {
            bool matched = false;
            for (const QRegularExpression &re : std::as_const(globRegexes)) {
                if (re.match(e.name).hasMatch()) {
                    matched = true;
                    break;
                }
            }
            if (!matched && !m_mimeFilters.isEmpty()) {
                const QMimeType mt = mimes.mimeTypeForFile(e.name, QMimeDatabase::MatchExtension);
                const QString mname = mt.name();
                for (const QString &mf : std::as_const(m_mimeFilters)) {
                    if (mf == QLatin1String("*/*") || mf == mname
                        || (mf.endsWith(QLatin1String("/*")) && mname.startsWith(mf.left(mf.size() - 1)))
                        || mt.inherits(mf)) {
                        matched = true;
                        break;
                    }
                }
            }
            if (!matched)
                continue;
        }
        if (!needle.isEmpty() && !e.name.contains(needle, Qt::CaseInsensitive))
            continue;
        rows << e;
    }

    // Folders stay first however the rest is ordered; ties fall back to the name.
    std::stable_sort(rows.begin(), rows.end(), [this](const Entry &a, const Entry &b) {
        if (a.isDir != b.isDir)
            return a.isDir;
        int c = 0;
        switch (m_sortColumn) {
        case Modified: c = a.modified < b.modified ? -1 : (a.modified > b.modified ? 1 : 0); break;
        case Size: c = a.size < b.size ? -1 : (a.size > b.size ? 1 : 0); break;
        case Type: c = m_collator.compare(a.typeText, b.typeText); break;
        default: c = m_collator.compare(a.name, b.name); break;
        }
        if (c == 0)
            return m_collator.compare(a.name, b.name) < 0;
        return m_descending ? c > 0 : c < 0;
    });

    qint64 largest = 0;
    for (const Entry &e : std::as_const(rows))
        if (!e.isDir)
            largest = std::max(largest, e.size);
    if (largest != m_largest) {
        m_largest = largest;
        emit largestFileChanged();
    }

    const int before = m_rows.size();
    applyRows(rows);
    if (before != m_rows.size())
        emit countChanged();

    // Only what is still listed stays selected.
    QSet<QString> kept;
    for (const Entry &e : std::as_const(m_rows))
        if (m_selected.contains(e.path))
            kept << e.path;
    if (kept != m_selected) {
        m_selected = kept;
        emit selectionChanged();
    }
    emit currentChanged();
}

// Brings the rows to `rows` the way a person would see it happen: the ones
// that went are removed and the new ones inserted, so a view can animate each
// change. Only when the order itself changed (a new sort) is everything redone.
void FolderModel::applyRows(const QList<Entry> &rows) {
    const bool switched = m_folderSwitched;
    m_folderSwitched = false;
    if (switched || m_rows.isEmpty()) {
        beginResetModel();
        m_rows = rows;
        endResetModel();
        return;
    }

    QHash<QString, int> position;
    position.reserve(rows.size());
    for (int i = 0; i < rows.size(); ++i)
        position.insert(rows.at(i).path, i);

    int last = -1;
    int keptCount = 0;
    bool sameOrder = true;
    for (const Entry &old : std::as_const(m_rows)) {
        const auto it = position.constFind(old.path);
        if (it == position.constEnd())
            continue;
        ++keptCount;
        if (it.value() < last) {
            sameOrder = false;
            break;
        }
        last = it.value();
    }
    const int diffCount = (m_rows.size() - keptCount) + (rows.size() - keptCount);
    if (!sameOrder || diffCount > 32) {
        beginResetModel();
        m_rows = rows;
        endResetModel();
        return;
    }

    for (int i = m_rows.size() - 1; i >= 0; --i) {
        if (position.contains(m_rows.at(i).path))
            continue;
        beginRemoveRows({}, i, i);
        m_rows.removeAt(i);
        endRemoveRows();
    }
    for (int i = 0; i < rows.size(); ++i) {
        if (i < m_rows.size() && m_rows.at(i).path == rows.at(i).path) {
            if (m_rows.at(i) != rows.at(i)) {
                m_rows[i] = rows.at(i);
                emit dataChanged(index(i), index(i));
            }
            continue;
        }
        beginInsertRows({}, i, i);
        m_rows.insert(i, rows.at(i));
        endInsertRows();
    }
}

void FolderModel::sortBy(int column) {
    if (column == m_sortColumn)
        m_descending = !m_descending;
    else {
        m_sortColumn = column;
        // Newest and biggest first is what a person usually wants.
        m_descending = column == Modified || column == Size;
    }
    rebuild();
    emit sortChanged();
}

void FolderModel::setSort(int column, bool descending) {
    if (column < Name || column > Type || (column == m_sortColumn && descending == m_descending))
        return;
    m_sortColumn = column;
    m_descending = descending;
    rebuild();
    emit sortChanged();
}

void FolderModel::setShowHidden(bool show) {
    if (show == m_showHidden)
        return;
    m_showHidden = show;
    rebuild();
    emit showHiddenChanged();
}

void FolderModel::setFilter(const QString &filter) {
    if (filter == m_filter)
        return;
    m_filter = filter;
    rebuild();
    emit filterChanged();
}

void FolderModel::setDirectoriesOnly(bool only) {
    if (only == m_directoriesOnly)
        return;
    m_directoriesOnly = only;
    rebuild();
    emit chooserFilterChanged();
}

void FolderModel::setGlobFilters(const QStringList &globs) {
    if (globs == m_globFilters)
        return;
    m_globFilters = globs;
    rebuild();
    emit chooserFilterChanged();
}

void FolderModel::setMimeFilters(const QStringList &mimes) {
    if (mimes == m_mimeFilters)
        return;
    m_mimeFilters = mimes;
    rebuild();
    emit chooserFilterChanged();
}

void FolderModel::applySelection(const QSet<QString> &next) {
    if (next == m_selected)
        return;
    const QSet<QString> before = m_selected;
    m_selected = next;
    for (int i = 0; i < m_rows.size(); ++i) {
        const QString &p = m_rows.at(i).path;
        if (before.contains(p) != next.contains(p))
            emit dataChanged(index(i), index(i), {SelectedRole});
    }
    emit selectionChanged();
}

void FolderModel::setCurrent(const QString &path) {
    if (path == m_currentPath)
        return;
    m_currentPath = path;
    emit currentChanged();
}

void FolderModel::select(int row, int modifiers) {
    if (row < 0 || row >= m_rows.size())
        return;
    const QString path = m_rows.at(row).path;
    QSet<QString> next = m_selected;
    const int anchor = indexOfPath(m_anchorPath);
    QString nextCurrent = path;
    if (modifiers == 1) {
        if (!next.remove(path)) {
            next.insert(path);
        } else if (next.size() == 1) {
            nextCurrent = *next.constBegin();
        }
        m_anchorPath = path;
    } else if (modifiers == 2 && anchor >= 0) {
        next.clear();
        for (int i = std::min(anchor, row); i <= std::max(anchor, row); ++i)
            next.insert(m_rows.at(i).path);
    } else {
        next = {path};
        m_anchorPath = path;
    }
    applySelection(next);
    setCurrent(nextCurrent);
}

void FolderModel::step(int delta, bool extend) {
    if (m_rows.isEmpty())
        return;
    const int current = currentRow();
    const int target = current < 0 ? (delta > 0 ? 0 : m_rows.size() - 1)
                                   : std::clamp(current + delta, 0, int(m_rows.size()) - 1);
    select(target, extend ? 2 : 0);
}

void FolderModel::selectEdge(bool last, bool extend) {
    if (!m_rows.isEmpty())
        select(last ? m_rows.size() - 1 : 0, extend ? 2 : 0);
}

void FolderModel::selectAll() {
    QSet<QString> all;
    for (const Entry &e : std::as_const(m_rows))
        all.insert(e.path);
    applySelection(all);
}

void FolderModel::clearSelection() {
    applySelection({});
    // Letting go starts the keyboard over from the top.
    m_anchorPath.clear();
    setCurrent({});
}

void FolderModel::selectPaths(const QStringList &paths) {
    QSet<QString> next;
    for (const QString &p : paths)
        if (indexOfPath(p) >= 0)
            next.insert(p);
    applySelection(next);
    if (!paths.isEmpty() && indexOfPath(paths.first()) >= 0) {
        m_anchorPath = paths.first();
        setCurrent(paths.first());
    }
}

void FolderModel::typeAhead(const QString &text) {
    if (m_typed.isEmpty() && text.trimmed().isEmpty())
        return;
    m_typed += text;
    m_typedReset.start();
    for (int i = 0; i < m_rows.size(); ++i) {
        if (m_rows.at(i).name.startsWith(m_typed, Qt::CaseInsensitive)) {
            select(i, 0);
            return;
        }
    }
}

void FolderModel::beginRubberBand(bool additive) {
    m_rubberBase = additive ? m_selected : QSet<QString>();
}

void FolderModel::setRubberBand(const QVariantList &rows) {
    QSet<QString> next = m_rubberBase;
    QString firstPath, lastPath;
    for (const QVariant &v : rows) {
        const int row = v.toInt();
        if (row >= 0 && row < m_rows.size()) {
            const QString &p = m_rows.at(row).path;
            if (firstPath.isEmpty())
                firstPath = p;
            lastPath = p;
            next.insert(p);
        }
    }
    applySelection(next);
    if (!lastPath.isEmpty()) {
        m_anchorPath = firstPath;
        setCurrent(lastPath);
    }
}

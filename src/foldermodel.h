#pragma once

#include <QAbstractListModel>
#include <QCollator>
#include <QDateTime>
#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QSet>
#include <QTimer>

struct Entry {
    QString name, path, kind, typeText, sizeText;
    // What a folder is for ("download", "branch", ...), drawn on its front.
    QString emblem;
    // The color a person gave it (see Marks).
    QString mark;
    bool isDir = false, isLink = false, hidden = false;
    qint64 size = 0;
    // How many entries a folder holds; -1 until counted, or when it isn't worth asking.
    int items = -1;
    QDateTime modified;

    bool operator==(const Entry &o) const {
        return name == o.name && path == o.path && kind == o.kind && typeText == o.typeText
               && emblem == o.emblem && mark == o.mark && items == o.items && isDir == o.isDir && isLink == o.isLink && hidden == o.hidden
               && size == o.size && modified == o.modified;
    }
    bool operator!=(const Entry &o) const { return !(*this == o); }
};

struct ReadResult {
    QList<Entry> entries;
    QString error, branch;
    quint64 generation = 0;
};

// The rows of one folder: read off the GUI thread, kept sorted and filtered,
// with the selection held here so every view and every action agrees on it.
class FolderModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(QString path READ path NOTIFY pathChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(int totalCount READ totalCount NOTIFY countChanged)
    Q_PROPERTY(int selectedCount READ selectedCount NOTIFY selectionChanged)
    Q_PROPERTY(qint64 selectedBytes READ selectedBytes NOTIFY selectionChanged)
    Q_PROPERTY(QString firstSelectedPath READ firstSelectedPath NOTIFY selectionChanged)
    Q_PROPERTY(bool singleSelectedIsDir READ singleSelectedIsDir NOTIFY selectionChanged)
    Q_PROPERTY(bool singleSelectedIsArchive READ singleSelectedIsArchive NOTIFY selectionChanged)
    // The color all of the selected ones share, or nothing.
    Q_PROPERTY(QString selectedMark READ selectedMark NOTIFY selectionChanged)
    // Whether letters being typed are still a name to jump to.
    Q_PROPERTY(bool typingName READ typingName NOTIFY typingNameChanged)
    Q_PROPERTY(int currentRow READ currentRow NOTIFY currentChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
    // The git branch the folder is on, or nothing outside a repository.
    Q_PROPERTY(QString branch READ branch NOTIFY branchChanged)
    // The biggest file in sight, which the size bars measure the others against.
    Q_PROPERTY(qint64 largestFile READ largestFile NOTIFY largestFileChanged)
    Q_PROPERTY(int sortColumn READ sortColumn NOTIFY sortChanged)
    Q_PROPERTY(bool sortDescending READ sortDescending NOTIFY sortChanged)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY showHiddenChanged)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    Q_PROPERTY(bool directoriesOnly READ directoriesOnly WRITE setDirectoriesOnly NOTIFY chooserFilterChanged)
    Q_PROPERTY(QStringList globFilters READ globFilters WRITE setGlobFilters NOTIFY chooserFilterChanged)
    Q_PROPERTY(QStringList mimeFilters READ mimeFilters WRITE setMimeFilters NOTIFY chooserFilterChanged)

public:
    enum Roles {
        NameRole = Qt::UserRole + 1,
        PathRole,
        IsDirRole,
        IsLinkRole,
        SizeRole,
        SizeTextRole,
        ModifiedTextRole,
        TypeTextRole,
        KindRole,
        SelectedRole,
        HiddenRole,
        CutRole,
        EmblemRole,
        ItemsRole,
        StampRole,
        MarkRole,
    };
    enum Column { Name, Modified, Size, Type };
    Q_ENUM(Column)

    explicit FolderModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override { return parent.isValid() ? 0 : m_rows.size(); }
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString path() const { return m_path; }
    int count() const { return m_rows.size(); }
    int totalCount() const;
    int selectedCount() const { return m_selected.size(); }
    qint64 selectedBytes() const;
    QString selectedMark() const;
    // Shows a mark that was just put on these files.
    void setMark(const QStringList &paths, const QString &mark);
    bool typingName() const { return !m_typed.isEmpty(); }
    int currentRow() const { return indexOfPath(m_currentPath); }
    bool loading() const { return m_loading; }
    QString error() const { return m_error; }
    qint64 largestFile() const { return m_largest; }
    // "Today, 14:02" for something recent, down to a plain date for something old.
    static QString dateText(const QDateTime &when, const QDateTime &now, const QLocale &locale);
    QString branch() const { return m_branch; }
    static QString branchOf(const QString &path);
    int sortColumn() const { return m_sortColumn; }
    bool sortDescending() const { return m_descending; }
    bool showHidden() const { return m_showHidden; }
    void setShowHidden(bool show);
    QString filter() const { return m_filter; }
    void setFilter(const QString &filter);
    bool directoriesOnly() const { return m_directoriesOnly; }
    void setDirectoriesOnly(bool only);
    QStringList globFilters() const { return m_globFilters; }
    void setGlobFilters(const QStringList &globs);
    QStringList mimeFilters() const { return m_mimeFilters; }
    void setMimeFilters(const QStringList &mimes);

    Entry entryAt(int row) const { return m_rows.value(row); }
    Q_INVOKABLE int indexOfPath(const QString &path) const;
    Q_INVOKABLE QStringList selectedPaths() const;
    Q_INVOKABLE QString firstSelectedPath() const;
    Q_INVOKABLE bool singleSelectedIsDir() const;
    Q_INVOKABLE bool singleSelectedIsArchive() const;
    Q_INVOKABLE QString entryName(int row) const { return m_rows.value(row).name; }
    Q_INVOKABLE QString entryPath(int row) const { return m_rows.value(row).path; }
    Q_INVOKABLE bool entryIsDir(int row) const { return m_rows.value(row).isDir; }

    Q_INVOKABLE void load(const QString &path);
    Q_INVOKABLE void reload();
    Q_INVOKABLE void sortBy(int column);
    void setSort(int column, bool descending);
    void setCutPaths(const QSet<QString> &paths);

    // modifiers: 0 replaces the selection, 1 toggles the row, 2 extends from the anchor.
    Q_INVOKABLE void select(int row, int modifiers);
    Q_INVOKABLE void step(int delta, bool extend);
    Q_INVOKABLE void selectEdge(bool last, bool extend);
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void clearSelection();
    void selectPaths(const QStringList &paths);

    // Typing a name selects the first row that starts with what was typed;
    // the letters are forgotten after a moment.
    Q_INVOKABLE void typeAhead(const QString &text);
    // Dragging a box over the rows: begin once, then give the rows under it each time it moves.
    Q_INVOKABLE void beginRubberBand(bool additive);
    Q_INVOKABLE void setRubberBand(const QVariantList &rows);
    // Selects these once the next read has put them in the list (a new folder, a paste).
    void selectAfterLoad(const QStringList &paths) { m_pendingSelect = paths; }

signals:
    void pathChanged();
    void countChanged();
    void selectionChanged();
    void currentChanged();
    void typingNameChanged();
    // What the folder holds is not what it was at the last read.
    void contentsChanged();
    void loadingChanged();
    void errorChanged();
    void branchChanged();
    void largestFileChanged();
    void sortChanged();
    void showHiddenChanged();
    void filterChanged();
    void chooserFilterChanged();

private:
    void startRead();
    void finishRead();
    void countItems();
    void waitForMidnight();
    void rebuild();
    void applyRows(const QList<Entry> &rows);
    void applySelection(const QSet<QString> &next);
    void setCurrent(const QString &path);

    QString m_path;
    QList<Entry> m_all, m_rows;
    QSet<QString> m_selected, m_cutPaths;
    QString m_currentPath, m_anchorPath, m_filter, m_error, m_branch;
    QStringList m_pendingSelect;
    int m_sortColumn = Name;
    bool m_descending = false, m_showHidden = false, m_loading = false, m_directoriesOnly = false;
    QStringList m_globFilters, m_mimeFilters;
    QCollator m_collator;
    QFileSystemWatcher m_watcher;
    QTimer m_refresh, m_typedReset, m_clearTimer;
    QString m_typed;
    QSet<QString> m_rubberBase;
    QFutureWatcher<ReadResult> m_reader;
    quint64 m_readGen = 0;
    qint64 m_largest = 0;
    QTimer m_midnight;
    bool m_folderSwitched = false;
};

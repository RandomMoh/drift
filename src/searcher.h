#pragma once

#include <QFutureWatcher>
#include <QObject>
#include <QVariantList>
#include <atomic>
#include <memory>

// Asynchronous recursive filename search across a directory tree.
class FileSearcher : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool running READ running NOTIFY changed)
    Q_PROPERTY(QString query READ query NOTIFY changed)
    Q_PROPERTY(QString rootPath READ rootPath NOTIFY changed)
    Q_PROPERTY(QVariantList results READ results NOTIFY changed)
    Q_PROPERTY(int count READ count NOTIFY changed)
    Q_PROPERTY(bool truncated READ truncated NOTIFY changed)

public:
    explicit FileSearcher(QObject *parent = nullptr);
    ~FileSearcher() override;

    bool running() const { return m_running; }
    QString query() const { return m_query; }
    QString rootPath() const { return m_rootPath; }
    QVariantList results() const { return m_results; }
    int count() const { return m_results.size(); }
    bool truncated() const { return m_truncated; }

    Q_INVOKABLE void search(const QString &rootDir, const QString &query, bool showHidden = false);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void clear();

signals:
    void changed();

private:
    struct Result {
        QVariantList items;
        bool truncated = false;
        int generation = 0;
    };

    QString m_rootPath;
    QString m_query;
    QVariantList m_results;
    bool m_running = false;
    bool m_truncated = false;
    int m_generation = 0;
    std::shared_ptr<std::atomic_bool> m_cancel;
    QFutureWatcher<Result> m_watcher;
};

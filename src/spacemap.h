#pragma once

#include <QHash>
#include <QObject>
#include <QRectF>
#include <QTimer>
#include <QVariantList>
#include <atomic>
#include <memory>

// What takes up the room in a folder: every byte under it, laid out as blocks
// whose area is their size, two levels deep. Walks the tree off the GUI thread
// and stays on one disk.
class SpaceMap : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString path READ path NOTIFY changed)
    // Biggest first: { path, name, kind, isDir, text, share, x, y, w, h, parts },
    // where parts are the same for what is inside a folder. The last one may
    // stand for everything too small to draw; it has `more` and no path.
    Q_PROPERTY(QVariantList blocks READ blocks NOTIFY laidOut)
    Q_PROPERTY(QVariantList makeup READ makeup NOTIFY changed)
    Q_PROPERTY(QString totalText READ totalText NOTIFY changed)
    Q_PROPERTY(int files READ files NOTIFY progress)
    Q_PROPERTY(bool scanning READ scanning NOTIFY progress)

public:
    struct Node {
        QString name, path, kind;
        bool isDir = false;
        qint64 bytes = 0;
        QHash<QString, qint64> kinds;
        QList<Node> children;
    };
    struct Scan {
        QString path;
        QList<Node> nodes;
        QHash<QString, qint64> kinds;
        qint64 bytes = 0;
        int files = 0;
        bool cancelled = false;
    };

    explicit SpaceMap(QObject *parent = nullptr);
    ~SpaceMap() override;

    QString path() const { return m_path; }
    QVariantList blocks() const { return m_blocks; }
    QVariantList makeup() const;
    QString totalText() const;
    int files() const { return m_counted ? m_counted->load(std::memory_order_relaxed) : m_scan.files; }
    bool scanning() const { return m_running; }

    // Starts looking at a folder; an empty path stops and lets go of it all.
    Q_INVOKABLE void open(const QString &path);
    // Cuts the blocks to fit a view of this size.
    Q_INVOKABLE void lay(double width, double height);
    // Starts over if something is being looked at, once things calm down.
    void rescan();

    static Scan scan(const QString &path, const std::atomic_bool *cancelled = nullptr, std::atomic_int *counted = nullptr);
    // Rectangles that fill the area in proportion to the sizes, which come
    // biggest first, each as near a square as can be.
    static QList<QRectF> squarify(const QList<qint64> &sizes, const QRectF &area);

signals:
    void changed();
    void laidOut();
    void progress();

private:
    void start();
    void stop();
    QVariantList cut(const QList<Node> &nodes, const QRectF &area, qint64 whole, int depth) const;

    QString m_path;
    Scan m_scan;
    QVariantList m_blocks;
    double m_width = 0, m_height = 0;
    bool m_running = false;
    quint64 m_generation = 0;
    std::shared_ptr<std::atomic_bool> m_cancel;
    std::shared_ptr<std::atomic_int> m_counted;
    QTimer m_tick, m_again;
};

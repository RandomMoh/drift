#include "spacemap.h"
#include "kinds.h"

#include <QFile>
#include <QLocale>
#include <QStorageInfo>
#include <QtConcurrent>
#include <algorithm>
#include <fts.h>
#include <sys/stat.h>

namespace {

// Blocks below this many square pixels are counted together instead of drawn.
constexpr double kSmallest = 260;

QString sizeText(qint64 bytes) {
    return QLocale().formattedDataSize(bytes, 1, QLocale::DataSizeSIFormat);
}

QString leading(const QHash<QString, qint64> &kinds) {
    QString best = QStringLiteral("file");
    qint64 most = 0;
    for (auto it = kinds.cbegin(); it != kinds.cend(); ++it)
        if (it.value() > most || (it.value() == most && it.key() < best)) {
            most = it.value();
            best = it.key();
        }
    return best;
}

void sortBySize(QList<SpaceMap::Node> &nodes) {
    std::sort(nodes.begin(), nodes.end(), [](const SpaceMap::Node &a, const SpaceMap::Node &b) {
        return a.bytes != b.bytes ? a.bytes > b.bytes : a.name < b.name;
    });
}

} // namespace

SpaceMap::SpaceMap(QObject *parent) : QObject(parent) {
    // The count moves while the walk goes on; nothing ticks when none does.
    m_tick.setInterval(120);
    connect(&m_tick, &QTimer::timeout, this, &SpaceMap::progress);
    m_again.setSingleShot(true);
    m_again.setInterval(600);
    connect(&m_again, &QTimer::timeout, this, &SpaceMap::start);
}

SpaceMap::~SpaceMap() {
    stop();
}

QVariantList SpaceMap::makeup() const {
    return Kinds::makeup(m_scan.kinds);
}

QString SpaceMap::totalText() const {
    return m_scan.path.isEmpty() ? QString() : sizeText(m_scan.bytes);
}

void SpaceMap::open(const QString &path) {
    if (path == m_path)
        return;
    m_path = path;
    m_scan = {};
    m_blocks.clear();
    emit changed();
    emit laidOut();
    start();
}

void SpaceMap::rescan() {
    if (!m_path.isEmpty())
        m_again.start();
}

void SpaceMap::stop() {
    ++m_generation;
    if (m_cancel)
        m_cancel->store(true, std::memory_order_relaxed);
    m_cancel.reset();
    m_counted.reset();
    m_tick.stop();
    m_running = false;
}

void SpaceMap::start() {
    m_again.stop();
    stop();
    if (m_path.isEmpty()) {
        emit progress();
        return;
    }
    m_running = true;
    m_cancel = std::make_shared<std::atomic_bool>(false);
    m_counted = std::make_shared<std::atomic_int>(0);
    m_tick.start();
    emit progress();
    // The walk holds on to its own flags, so it can outlive this object.
    QtConcurrent::run([path = m_path, cancel = m_cancel, counted = m_counted] {
        return scan(path, cancel.get(), counted.get());
    }).then(this, [this, generation = m_generation](const Scan &result) {
        if (generation != m_generation || result.cancelled)
            return;
        m_scan = result;
        stop();
        emit changed();
        emit progress();
        lay(m_width, m_height);
    });
}

SpaceMap::Scan SpaceMap::scan(const QString &path, const std::atomic_bool *cancelled, std::atomic_int *counted) {
    Scan out;
    out.path = path;
    QByteArray root = QFile::encodeName(path);
    char *roots[] = {root.data(), nullptr};
    FTS *walk = fts_open(roots, FTS_PHYSICAL | FTS_NOCHDIR, nullptr);
    if (!walk)
        return out;

    Kinds::ByName kinds;
    const QString disk = QStorageInfo(path).device();
    dev_t rootDevice = 0;
    while (FTSENT *at = fts_read(walk)) {
        if (cancelled && cancelled->load(std::memory_order_relaxed)) {
            out.cancelled = true;
            break;
        }
        if (at->fts_info == FTS_DP || at->fts_info == FTS_DC)
            continue;
        if (at->fts_level == 0) {
            rootDevice = at->fts_statp->st_dev;
            continue;
        }
        const bool folder = at->fts_info == FTS_D || at->fts_info == FTS_DNR;
        const QString name = QFile::decodeName(at->fts_name);
        // Another disk is another map. Parts of one btrfs disk have numbers of
        // their own, so ask by name; snapshots there hold the same bytes again.
        if (at->fts_info == FTS_D && at->fts_statp->st_dev != rootDevice
            && (name == QLatin1String(".snapshots") || QStorageInfo(QFile::decodeName(at->fts_path)).device() != disk)) {
            fts_set(walk, at, FTS_SKIP);
            continue;
        }
        if (at->fts_level == 1)
            out.nodes << Node{name, QFile::decodeName(at->fts_path), {}, folder, 0, {}, {}};
        else if (at->fts_level == 2)
            out.nodes.last().children << Node{name, QFile::decodeName(at->fts_path), {}, folder, 0, {}, {}};
        if (at->fts_info != FTS_F)
            continue;
        const qint64 bytes = at->fts_statp->st_size;
        const QString kind = kinds.of(name);
        ++out.files;
        if (counted)
            counted->store(out.files, std::memory_order_relaxed);
        out.bytes += bytes;
        out.kinds[kind] += bytes;
        Node &top = out.nodes.last();
        top.bytes += bytes;
        top.kinds[kind] += bytes;
        if (at->fts_level >= 2) {
            top.children.last().bytes += bytes;
            top.children.last().kinds[kind] += bytes;
        }
    }
    fts_close(walk);
    for (Node &node : out.nodes) {
        node.kind = leading(node.kinds);
        for (Node &child : node.children)
            child.kind = leading(child.kinds);
        sortBySize(node.children);
    }
    sortBySize(out.nodes);
    return out;
}

QList<QRectF> SpaceMap::squarify(const QList<qint64> &sizes, const QRectF &area) {
    QList<QRectF> out;
    double left = 0;
    for (qint64 size : sizes)
        left += double(size);
    QRectF room = area;
    for (int from = 0; from < sizes.size();) {
        if (left <= 0 || room.width() <= 0 || room.height() <= 0) {
            out << QRectF(room.topLeft(), QSizeF(0, 0));
            ++from;
            continue;
        }
        const double scale = room.width() * room.height() / left;
        const double side = std::min(room.width(), room.height());
        // Add to the strip along the short side for as long as its worst block
        // gets squarer.
        double sum = 0, worst = 1e300;
        int to = from;
        for (; to < sizes.size(); ++to) {
            const double next = sum + double(sizes.at(to)) * scale;
            const double thick = next / side;
            const double big = double(sizes.at(from)) * scale / thick, small = double(sizes.at(to)) * scale / thick;
            const double now = std::max(std::max(big / thick, thick / big), small > 0 ? std::max(small / thick, thick / small) : 1e299);
            if (to > from && now > worst)
                break;
            worst = now;
            sum = next;
        }
        const double thick = sum / side;
        const bool upright = room.width() >= room.height();
        double along = upright ? room.top() : room.left();
        for (int i = from; i < to; ++i) {
            const double length = sum > 0 ? double(sizes.at(i)) * scale / thick : 0;
            out << (upright ? QRectF(room.left(), along, thick, length) : QRectF(along, room.top(), length, thick));
            along += length;
            left -= double(sizes.at(i));
        }
        if (upright)
            room.setLeft(room.left() + thick);
        else
            room.setTop(room.top() + thick);
        from = to;
    }
    return out;
}

QVariantList SpaceMap::cut(const QList<Node> &nodes, const QRectF &area, qint64 whole, int depth) const {
    qint64 total = 0;
    for (const Node &node : nodes)
        total += node.bytes;
    if (total <= 0 || area.width() < 8 || area.height() < 8)
        return {};
    const double scale = area.width() * area.height() / double(total);
    QList<qint64> sizes;
    qint64 rest = total;
    for (const Node &node : nodes) {
        if (double(node.bytes) * scale < kSmallest)
            break;
        sizes << node.bytes;
        rest -= node.bytes;
    }
    const int drawn = sizes.size();
    int others = 0;
    for (int i = drawn; i < nodes.size(); ++i)
        others += nodes.at(i).bytes > 0 ? 1 : 0;
    if (rest > 0)
        sizes << rest;

    // What is left over goes last, however big it adds up to.
    const QList<QRectF> places = squarify(sizes, area);
    QVariantList out;
    for (int i = 0; i < places.size(); ++i) {
        const QRectF &at = places.at(i);
        QVariantMap block{{"x", at.x()}, {"y", at.y()}, {"w", at.width()}, {"h", at.height()},
                          {"text", sizeText(sizes.at(i))}, {"share", double(sizes.at(i)) / double(whole)}};
        if (i >= drawn) {
            block.insert({{"more", others}, {"path", QString()}, {"name", QString()}, {"kind", "file"}, {"isDir", false}, {"parts", QVariantList()}});
            out << block;
            continue;
        }
        const Node &node = nodes.at(i);
        // A folder with the room for it has its name on top and its own blocks under it.
        const bool framed = depth == 0 && node.isDir && at.width() >= 72 && at.height() >= 56;
        const QVariantList parts = framed ? cut(node.children, QRectF(4, 28, at.width() - 10, at.height() - 34), whole, 1) : QVariantList();
        block.insert({{"more", 0}, {"path", node.path}, {"name", node.name}, {"kind", node.kind}, {"isDir", node.isDir}, {"parts", parts}});
        out << block;
    }
    return out;
}

void SpaceMap::lay(double width, double height) {
    m_width = width;
    m_height = height;
    m_blocks = cut(m_scan.nodes, QRectF(0, 0, width, height), std::max<qint64>(1, m_scan.bytes), 0);
    emit laidOut();
}

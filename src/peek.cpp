#include "peek.h"

#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QFontDatabase>
#include <QMimeDatabase>
#include <QPainter>
#include <QPainterPath>
#include <algorithm>

#include "thumbnails.h"

namespace {

// Looking further into a huge folder wouldn't change what sticks out of it.
constexpr int kLookAt = 200;

bool isImage(const QString &suffix) {
    static const QSet<QString> suffixes{"png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif", "heic", "tif", "tiff"};
    return suffixes.contains(suffix);
}

QImage canvas(const QSize &size) {
    QImage image(size, QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    return image;
}

QColor between(const QColor &a, const QColor &b, float t) {
    return QColor::fromRgbF(a.redF() + (b.redF() - a.redF()) * t, a.greenF() + (b.greenF() - a.greenF()) * t,
                            a.blueF() + (b.blueF() - a.blueF()) * t);
}

} // namespace

PeekProvider::PeekProvider(const QString &thumbCacheDir)
    : QQuickImageProvider(QQuickImageProvider::Image, ForceAsynchronousImageLoading), m_thumbCacheDir(thumbCacheDir) {}

QStringList PeekProvider::papersIn(const QString &folder) {
    QStringList images, others;
    QDirIterator it(folder, QDir::Files | QDir::NoDotAndDotDot | QDir::Readable);
    for (int seen = 0; it.hasNext() && seen < kLookAt; ++seen) {
        const QFileInfo info = it.nextFileInfo();
        (isImage(info.suffix().toLower()) ? images : others) << info.filePath();
    }
    // The disk's own order changes from one read to the next.
    images.sort();
    others.sort();
    return (images + others).mid(0, 3);
}

QStringList PeekProvider::firstLines(const QString &path, int most) {
    QFile file(path);
    if (!QFileInfo(path).isFile() || !file.open(QIODevice::ReadOnly))
        return {};
    const QByteArray start = file.read(4096);
    if (start.isEmpty() || start.contains('\0'))
        return {};
    static QMimeDatabase mimes;
    const QMimeType mime = mimes.mimeTypeForFileNameAndData(path, start);
    if (!mime.inherits("text/plain") && !mime.name().startsWith("text/"))
        return {};
    QStringList lines;
    for (const QByteArray &line : start.split('\n')) {
        lines << QString::fromUtf8(line).replace('\t', "  ");
        while (!lines.last().isEmpty() && lines.last().back().isSpace())
            lines.last().chop(1);
        if (lines.size() == most)
            break;
    }
    while (!lines.isEmpty() && lines.last().isEmpty())
        lines.removeLast();
    return lines;
}

QImage PeekProvider::page(const QString &path, const QSize &size, const Colors &colors) {
    QImage image = canvas(size);
    image.fill(colors.paper);
    const qreal type = size.height() / 15.0, margin = size.width() * .1;
    const int room = int((size.height() - 2 * margin) / (type * 1.35));
    const QStringList lines = firstLines(path, room);

    QPainter p(&image);
    p.setRenderHints(QPainter::Antialiasing | QPainter::TextAntialiasing);
    QFont font = QFontDatabase::systemFont(QFontDatabase::FixedFont);
    font.setPixelSize(std::max(2, qRound(type)));
    font.setHintingPreference(QFont::PreferNoHinting);
    p.setClipRect(QRectF(margin, margin, size.width() - 2 * margin, size.height() - 2 * margin));
    qreal y = margin;
    for (const QString &line : lines) {
        // Headings in Markdown and comments in scripts both open with "#".
        const bool heading = line.startsWith('#') && path.endsWith(".md", Qt::CaseInsensitive);
        font.setBold(heading);
        p.setFont(font);
        p.setPen(heading ? colors.ink : between(colors.paper, colors.ink, .72f));
        p.drawText(QPointF(margin, y + type), line.left(60));
        y += type * 1.35;
    }
    return image;
}

QImage PeekProvider::fan(const QString &folder, const QSize &size, const Colors &colors) const {
    const QStringList papers = papersIn(folder);
    if (papers.isEmpty())
        return canvas({1, 1});
    QImage image = canvas(size);
    QPainter p(&image);
    p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);

    // Back to front. One paper stands straight; more lean apart.
    struct Place { qreal x, y, turn; };
    static const QList<QList<Place>> places{{{.5, .06, 0}},
                                            {{.34, .1, -5}, {.64, .05, 4}},
                                            {{.27, .12, -8}, {.73, .1, 7}, {.5, .04, -1.5}}};
    const qreal w = size.width(), h = size.height();
    for (int i = 0; i < papers.size(); ++i) {
        // The first name is the one in front.
        const QString &path = papers.at(papers.size() - 1 - i);
        const Place place = places.at(papers.size() - 1).at(i);
        const bool picture = isImage(QFileInfo(path).suffix().toLower());
        QSizeF sheet(w * .5, h * 1.0);
        QImage content;
        if (picture) {
            content = ThumbnailProvider::thumbnail(path, {256, 256}, m_thumbCacheDir);
            if (!content.isNull())
                sheet = QSizeF(content.size()).scaled(w * .58, h * .86, Qt::KeepAspectRatio);
        }
        if (content.isNull())
            content = page(path, sheet.toSize(), colors);

        p.save();
        p.translate(w * place.x, h * place.y);
        p.rotate(place.turn);
        const QRectF rect(-sheet.width() / 2, 0, sheet.width(), sheet.height());
        // A thin edge keeps two white papers apart.
        p.fillRect(rect.adjusted(-1, -1, 1, 1), between(colors.paper, colors.ink, .35f));
        p.drawImage(rect, content);
        p.restore();
    }
    return image;
}

QImage PeekProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize) {
    const QStringList parts = id.split('/');
    QImage image = canvas({1, 1});
    if (parts.size() >= 4) {
        const Colors colors{QColor('#' + parts.at(1)), QColor('#' + parts.at(2))};
        const QString path = QString::fromUtf8(QByteArray::fromBase64(parts.at(3).toLatin1(), QByteArray::Base64UrlEncoding));
        const QSize wanted = requestedSize.isValid() && !requestedSize.isEmpty() ? requestedSize : QSize(160, 160);
        if (parts.at(0) == QLatin1String("folder"))
            image = fan(path, wanted, colors);
        else if (!firstLines(path, 1).isEmpty()) {
            // The icon draws the sheet itself, and turns down its corner.
            image = page(path, wanted, {Qt::transparent, colors.ink});
            QPainter corner(&image);
            corner.setCompositionMode(QPainter::CompositionMode_Clear);
            corner.fillRect(QRectF(image.width() * .67, 0, image.width() * .33, image.height() * .3), Qt::transparent);
        }
    }
    if (size)
        *size = image.size();
    return image;
}

#include "dragpreview.h"

#include <QFileInfo>
#include <QFontMetrics>
#include <QGuiApplication>
#include <QImageReader>
#include <QMimeDatabase>
#include <QPainter>
#include <QPainterPath>
#include <QRegularExpression>
#include <algorithm>

#include "theme.h"
#include "thumbnails.h"

namespace {

QColor blendAlpha(QColor c, qreal a) {
    c.setAlphaF(a);
    return c;
}

void drawSemanticIcon(QPainter &p, const QRectF &r, const QFileInfo &fi, const Theme *theme) {
    const QColor fg = theme ? theme->foreground() : QColor("#e6e6e9");
    const QColor accent = theme ? theme->accent() : QColor("#FFD60A");
    const QColor dim = theme ? theme->dim() : QColor("#9a9aa6");

    p.save();
    p.setRenderHint(QPainter::Antialiasing, true);

    if (fi.isDir()) {
        QPainterPath path;
        const qreal x = r.x(), y = r.y(), w = r.width(), h = r.height();
        path.moveTo(x + w * 0.10, y + h * 0.22);
        path.lineTo(x + w * 0.38, y + h * 0.22);
        path.lineTo(x + w * 0.48, y + h * 0.34);
        path.lineTo(x + w * 0.90, y + h * 0.34);
        path.lineTo(x + w * 0.90, y + h * 0.82);
        path.lineTo(x + w * 0.10, y + h * 0.82);
        path.closeSubpath();
        p.setPen(QPen(accent, 1.6, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
        p.setBrush(blendAlpha(accent, 0.22));
        p.drawPath(path);
    } else {
        QColor tint = dim;
        if (theme) {
            static QMimeDatabase mimes;
            const QVariantMap pal = theme->colors();
            const QString m = mimes.mimeTypeForFile(fi, QMimeDatabase::MatchExtension).name();
            if (m.startsWith("image/"))
                tint = pal.value("magenta").value<QColor>();
            else if (m.startsWith("video/"))
                tint = pal.value("orange").value<QColor>();
            else if (m.startsWith("audio/"))
                tint = pal.value("green").value<QColor>();
            else if (m.startsWith("text/"))
                tint = pal.value("cyan").value<QColor>();
            else if (m.contains("zip") || m.contains("tar") || m.contains("compress") || m.contains("archive"))
                tint = pal.value("yellow").value<QColor>();
            else
                tint = fg;
        }
        const qreal x = r.x(), y = r.y(), w = r.width(), h = r.height();
        QPainterPath doc;
        doc.moveTo(x + w * 0.22, y + h * 0.12);
        doc.lineTo(x + w * 0.60, y + h * 0.12);
        doc.lineTo(x + w * 0.80, y + h * 0.32);
        doc.lineTo(x + w * 0.80, y + h * 0.88);
        doc.lineTo(x + w * 0.22, y + h * 0.88);
        doc.closeSubpath();
        p.setPen(QPen(tint, 1.5, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
        p.setBrush(blendAlpha(tint, 0.14));
        p.drawPath(doc);
        p.drawLine(QPointF(x + w * 0.60, y + h * 0.12), QPointF(x + w * 0.60, y + h * 0.32));
        p.drawLine(QPointF(x + w * 0.60, y + h * 0.32), QPointF(x + w * 0.80, y + h * 0.32));
    }
    p.restore();
}

QImage quickPreviewThumb(const QFileInfo &fi, int px) {
    if (fi.isDir() || !fi.exists())
        return {};
    const QString cacheFile = ThumbnailProvider::cachePathFor(fi.filePath());
    if (QFileInfo::exists(cacheFile)) {
        QImageReader reader(cacheFile);
        const QSize orig = reader.size();
        if (orig.isValid())
            reader.setScaledSize(orig.scaled(px, px, Qt::KeepAspectRatioByExpanding));
        const QImage img = reader.read();
        if (!img.isNull())
            return img;
    }
    static QMimeDatabase mimes;
    const QString mime = mimes.mimeTypeForFile(fi, QMimeDatabase::MatchExtension).name();
    if (mime.startsWith("image/") && fi.size() > 0 && fi.size() <= 8 * 1024 * 1024) {
        QImageReader reader(fi.filePath());
        reader.setAutoTransform(true);
        const QSize orig = reader.size();
        if (orig.isValid())
            reader.setScaledSize(orig.scaled(px, px, Qt::KeepAspectRatioByExpanding));
        return reader.read();
    }
    return {};
}

} // namespace

DragPreviewProvider::DragPreviewProvider(Theme *theme)
    : QQuickImageProvider(QQuickImageProvider::Pixmap), m_theme(theme) {}

QString DragPreviewProvider::encodeId(const QStringList &paths) {
    if (paths.isEmpty())
        return {};
    const QString payload = QString::number(paths.size()) + QLatin1Char('\n') + paths.first();
    return QString::fromLatin1(payload.toUtf8().toBase64(QByteArray::Base64UrlEncoding));
}

QPixmap DragPreviewProvider::requestPixmap(const QString &id, QSize *size, const QSize &) {
    const QString decoded = QString::fromUtf8(QByteArray::fromBase64(id.toLatin1(), QByteArray::Base64UrlEncoding));
    const qsizetype nl = decoded.indexOf(QLatin1Char('\n'));
    const int count = nl > 0 ? std::max(1, decoded.left(nl).toInt()) : 1;
    const QString firstPath = nl > 0 ? decoded.mid(nl + 1) : decoded;
    const QFileInfo fi(firstPath);
    const QString name = fi.fileName().isEmpty() ? firstPath : fi.fileName();

    const QColor surface = m_theme ? m_theme->elevated() : QColor("#1c1c20");
    const QColor fg = m_theme ? m_theme->foreground() : QColor("#e6e6e9");
    const QColor accent = m_theme ? m_theme->accent() : QColor("#FFD60A");
    const QColor accentFg = m_theme ? m_theme->accentForeground() : QColor("#000000");
    const QColor border = m_theme ? m_theme->line() : QColor("#36363c");
    const qreal radius = m_theme ? std::clamp<qreal>(m_theme->radius(), 4.0, 8.0) : 6.0;

    QFont font = QGuiApplication::font();
    font.setPixelSize(13);
    font.setWeight(QFont::Medium);
    const QFontMetrics fm(font);

    QFont badgeFont = font;
    badgeFont.setPixelSize(11);
    badgeFont.setWeight(QFont::Bold);
    const QFontMetrics bfm(badgeFont);

    const QString countText = count > 1 ? QString::number(count) : QString();
    const int badgeW = count > 1 ? std::max(22, bfm.horizontalAdvance(countText) + 12) : 0;
    const int textAvail = std::clamp(fm.horizontalAdvance(name) + 6, 72, 185);
    const int cardW = 10 + 26 + 9 + textAvail + (badgeW > 0 ? (8 + badgeW) : 0) + 12;
    const int cardH = 42;
    const int stackOffset = count > 1 ? 5 : 0;
    const int pad = 4;
    const int totalW = cardW + stackOffset + pad * 2;
    const int totalH = cardH + stackOffset + pad * 2;

    const qreal dpr = qApp ? std::max<qreal>(1.0, qApp->devicePixelRatio()) : 1.0;
    QPixmap pix(qRound(totalW * dpr), qRound(totalH * dpr));
    pix.setDevicePixelRatio(dpr);
    pix.fill(Qt::transparent);

    QPainter p(&pix);
    p.setRenderHint(QPainter::Antialiasing, true);
    p.setRenderHint(QPainter::SmoothPixmapTransform, true);

    // Subtle stacked back card for multi-item drags
    if (count > 1) {
        const QRectF backRect(pad + stackOffset + 0.5, pad + stackOffset + 0.5, cardW - 1, cardH - 1);
        p.setPen(QPen(blendAlpha(border, 0.85), 1.0));
        p.setBrush(blendAlpha(surface, 0.80));
        p.drawRoundedRect(backRect, radius, radius);
    }

    // Soft outer shadow
    const QRectF shadowRect(pad + 1, pad + 2, cardW, cardH);
    p.setPen(Qt::NoPen);
    p.setBrush(QColor(0, 0, 0, 68));
    p.drawRoundedRect(shadowRect, radius + 1, radius + 1);

    // Main floating drag chip
    const QRectF cardRect(pad + 0.5, pad + 0.5, cardW - 1, cardH - 1);
    p.setPen(QPen(blendAlpha(accent, 0.82), 1.2));
    p.setBrush(blendAlpha(surface, 0.96));
    p.drawRoundedRect(cardRect, radius, radius);

    // Left icon or rounded thumbnail
    const QRectF iconRect(pad + 10, pad + (cardH - 26) / 2.0, 26, 26);
    const QImage thumb = quickPreviewThumb(fi, qRound(26 * dpr));
    if (!thumb.isNull()) {
        p.save();
        QPainterPath clip;
        clip.addRoundedRect(iconRect, 4, 4);
        p.setClipPath(clip);
        const QSizeF scaled = QSizeF(thumb.size()).scaled(iconRect.size(), Qt::KeepAspectRatioByExpanding);
        const QRectF target(iconRect.center().x() - scaled.width() / 2.0,
                            iconRect.center().y() - scaled.height() / 2.0,
                            scaled.width(), scaled.height());
        p.drawImage(target, thumb);
        p.restore();
        p.setPen(QPen(blendAlpha(border, 0.7), 1.0));
        p.setBrush(Qt::NoBrush);
        p.drawRoundedRect(iconRect, 4, 4);
    } else {
        drawSemanticIcon(p, iconRect, fi, m_theme);
    }

    // Filename
    const int textX = pad + 10 + 26 + 9;
    const QString elided = fm.elidedText(name, Qt::ElideMiddle, textAvail);
    p.setFont(font);
    p.setPen(fg);
    p.drawText(QRectF(textX, pad, textAvail, cardH), Qt::AlignVCenter | Qt::AlignLeft, elided);

    // Multi-file count badge
    if (count > 1) {
        const QRectF badgeRect(pad + cardW - 10 - badgeW, pad + (cardH - 20) / 2.0, badgeW, 20);
        p.setPen(Qt::NoPen);
        p.setBrush(accent);
        p.drawRoundedRect(badgeRect, 10, 10);
        p.setFont(badgeFont);
        p.setPen(accentFg);
        p.drawText(badgeRect, Qt::AlignCenter, countText);
    }

    p.end();
    if (size)
        *size = QSize(totalW, totalH);
    return pix;
}

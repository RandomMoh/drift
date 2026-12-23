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

// The same folder and sheet the window draws, small.
void drawFileShape(QPainter &p, const QRectF &r, bool folder, const Theme *theme) {
    const QColor bg = theme ? theme->background() : QColor("#0f0f12");
    const QColor accent = theme ? theme->accent() : QColor("#FFD60A");
    const bool light = theme && theme->light();
    p.save();
    p.setPen(Qt::NoPen);
    p.translate(r.topLeft());
    p.scale(r.width() / 100, r.height() / 100);
    if (folder) {
        QPainterPath back;
        back.addRoundedRect(QRectF(5, 26, 90, 60), 7, 7);
        back.addRoundedRect(QRectF(5, 17, 38, 30), 7, 7);
        back.setFillRule(Qt::WindingFill);
        p.fillPath(back, Theme::mix(bg, accent, light ? .86 : .42));
        QPainterPath front;
        front.addRoundedRect(QRectF(5, 41, 90, 46), 7, 7);
        p.fillPath(front, Theme::mix(bg, accent, light ? .66 : .62));
    } else {
        QPainterPath sheet;
        sheet.moveTo(14, 5);
        sheet.lineTo(62, 5);
        sheet.lineTo(86, 29);
        sheet.lineTo(86, 95);
        sheet.lineTo(14, 95);
        sheet.closeSubpath();
        p.fillPath(sheet, theme ? theme->paper() : QColor("#36363c"));
        QPainterPath corner;
        corner.moveTo(62, 5);
        corner.lineTo(86, 29);
        corner.lineTo(62, 29);
        corner.closeSubpath();
        p.fillPath(corner, theme ? theme->faint() : QColor("#6a6a72"));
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
    const qreal radius = m_theme ? qreal(m_theme->controlRadius()) : 6.0;

    QFont font = QGuiApplication::font();
    font.setPixelSize(13);
    font.setWeight(QFont::Medium);
    const QFontMetrics fm(font);

    QFont badgeFont = font;
    badgeFont.setPixelSize(11);
    badgeFont.setWeight(QFont::Medium);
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
    p.setPen(QPen(border, 1.0));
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
        drawFileShape(p, iconRect, fi.isDir(), m_theme);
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
        p.drawRoundedRect(badgeRect, 4, 4);
        p.setFont(badgeFont);
        p.setPen(accentFg);
        p.drawText(badgeRect, Qt::AlignCenter, countText);
    }

    p.end();
    if (size)
        *size = QSize(totalW, totalH);
    return pix;
}

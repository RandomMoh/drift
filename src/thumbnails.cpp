#include "thumbnails.h"

#include <QImageReader>

QImage ThumbnailProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize) {
    const QString path = QString::fromUtf8(QByteArray::fromBase64(id.toLatin1(), QByteArray::Base64UrlEncoding));
    QImageReader reader(path);
    reader.setAutoTransform(true);
    const QSize target = requestedSize.isValid() ? requestedSize : QSize(160, 160);
    const QSize original = reader.size();
    // Decoding straight to the small size is far cheaper than shrinking a photo afterwards.
    if (original.isValid() && (original.width() > target.width() || original.height() > target.height()))
        reader.setScaledSize(original.scaled(target, Qt::KeepAspectRatio));
    const QImage image = reader.read();
    if (size)
        *size = image.size();
    return image;
}

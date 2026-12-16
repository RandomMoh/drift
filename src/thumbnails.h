#pragma once

#include <QQuickImageProvider>

// Previews of pictures for the icon view, made on a worker thread and scaled
// while they are decoded. The id is the file's path, base64url-encoded, so
// any name survives being part of a URL.
class ThumbnailProvider : public QQuickImageProvider {
public:
    ThumbnailProvider() : QQuickImageProvider(QQuickImageProvider::Image, ForceAsynchronousImageLoading) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;
};

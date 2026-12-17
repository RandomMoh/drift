#pragma once

#include <QQuickImageProvider>

// Previews of images, videos, and PDFs for the icon view and inspector.
// Runs off the GUI thread and caches PNG thumbnails per the FreeDesktop
// Thumbnail Spec (~/.cache/thumbnails/normal/).
class ThumbnailProvider : public QQuickImageProvider {
public:
    explicit ThumbnailProvider(const QString &cacheDir = {});
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

    static QString cachePathFor(const QString &filePath, const QString &cacheDir = {});

private:
    QString m_cacheDir;
};

#include "thumbnails.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryFile>
#include <QThread>
#include <QUrl>

namespace {

bool isVideoSuffix(const QString &ext) {
    static const QSet<QString> exts{"mp4", "mkv", "webm", "mov", "avi", "m4v", "flv", "wmv", "ogv", "mpg", "mpeg"};
    return exts.contains(ext);
}

QImage renderVideoThumb(const QString &path, int dim) {
    const QString tmp = QDir::tempPath() + QStringLiteral("/drift-vthumb-%1-%2.png")
                            .arg(QCoreApplication::applicationPid())
                            .arg(qHash(path) ^ quint64(QDateTime::currentMSecsSinceEpoch()));
    QImage img;
    static const QString thumbTool = QStandardPaths::findExecutable(QStringLiteral("ffmpegthumbnailer"));
    if (!thumbTool.isEmpty()) {
        QProcess p;
        p.start(thumbTool, {QStringLiteral("-i"), path, QStringLiteral("-o"), tmp,
                            QStringLiteral("-s"), QString::number(dim), QStringLiteral("-q"), QStringLiteral("8")});
        if (p.waitForFinished(4000) && p.exitCode() == 0)
            img.load(tmp);
    }
    if (img.isNull()) {
        static const QString ffmpeg = QStandardPaths::findExecutable(QStringLiteral("ffmpeg"));
        if (!ffmpeg.isEmpty()) {
            QProcess p;
            p.start(ffmpeg, {QStringLiteral("-y"), QStringLiteral("-ss"), QStringLiteral("00:00:01"),
                             QStringLiteral("-i"), path, QStringLiteral("-frames:v"), QStringLiteral("1"),
                             QStringLiteral("-vf"), QStringLiteral("scale=%1:-1").arg(dim), tmp});
            if (p.waitForFinished(5000) && p.exitCode() == 0)
                img.load(tmp);
        }
    }
    QFile::remove(tmp);
    return img;
}

QImage renderPdfThumb(const QString &path, int dim) {
    static const QString pdftoppm = QStandardPaths::findExecutable(QStringLiteral("pdftoppm"));
    if (pdftoppm.isEmpty())
        return {};
    const QString prefix = QDir::tempPath() + QStringLiteral("/drift-pthumb-%1-%2")
                               .arg(QCoreApplication::applicationPid())
                               .arg(qHash(path) ^ quint64(QDateTime::currentMSecsSinceEpoch()));
    QProcess p;
    p.start(pdftoppm, {QStringLiteral("-png"), QStringLiteral("-f"), QStringLiteral("1"),
                       QStringLiteral("-l"), QStringLiteral("1"), QStringLiteral("-scale-to"),
                       QString::number(dim), QStringLiteral("-singlefile"), path, prefix});
    QImage img;
    if (p.waitForFinished(5000) && p.exitCode() == 0)
        img.load(prefix + QStringLiteral(".png"));
    QFile::remove(prefix + QStringLiteral(".png"));
    return img;
}

} // namespace

ThumbnailProvider::ThumbnailProvider(const QString &cacheDir)
    : QQuickImageProvider(QQuickImageProvider::Image, ForceAsynchronousImageLoading),
      m_cacheDir(cacheDir) {}

QString ThumbnailProvider::cachePathFor(const QString &filePath, const QString &cacheDir) {
    const QString dir = cacheDir.isEmpty()
                            ? QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/thumbnails/normal")
                            : cacheDir;
    const QByteArray uri = QUrl::fromLocalFile(QFileInfo(filePath).absoluteFilePath()).toEncoded();
    const QString md5 = QString::fromLatin1(QCryptographicHash::hash(uri, QCryptographicHash::Md5).toHex());
    return dir + QLatin1Char('/') + md5 + QStringLiteral(".png");
}

QImage ThumbnailProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize) {
    // What follows the slash only tells one version of the file from the next.
    const QString path = QString::fromUtf8(QByteArray::fromBase64(id.section('/', 0, 0).toLatin1(), QByteArray::Base64UrlEncoding));
    const QImage image = thumbnail(path, requestedSize.isValid() ? requestedSize : QSize(256, 256), m_cacheDir);
    if (size)
        *size = image.size();
    return image;
}

QImage ThumbnailProvider::thumbnail(const QString &path, const QSize &target, const QString &cacheDir) {
    const QFileInfo srcInfo(path);
    if (!srcInfo.exists() || srcInfo.isDir())
        return {};

    const int cacheDim = [&] {
        const int side = std::max(target.width(), target.height());
        return side <= 256 ? 256 : (side <= 512 ? 512 : 1024);
    }();
    QString cacheFile = cachePathFor(path, cacheDir);
    // The freedesktop spec keeps each size in a folder of its own, so a small
    // one made for the grid isn't stretched to fill a large view.
    if (cacheDim > 256) {
        const QFileInfo small(cacheFile);
        cacheFile = QFileInfo(small.absolutePath()).absolutePath() + (cacheDim > 512 ? "/xx-large/" : "/x-large/") + small.fileName();
    }
    const QFileInfo cacheInfo(cacheFile);

    // Avoid recursively caching files inside the thumbnail cache itself.
    const bool useCache = !path.startsWith(cacheInfo.absolutePath() + QLatin1Char('/'));
    if (useCache && cacheInfo.exists() && cacheInfo.lastModified() >= srcInfo.lastModified()) {
        QImageReader cached(cacheFile);
        const QSize orig = cached.size();
        if (orig.isValid() && (orig.width() > target.width() || orig.height() > target.height()))
            cached.setScaledSize(orig.scaled(target, Qt::KeepAspectRatio));
        const QImage img = cached.read();
        if (!img.isNull())
            return img;
    }

    QImage image;
    const QString ext = srcInfo.suffix().toLower();
    if (ext == QLatin1String("pdf")) {
        image = renderPdfThumb(path, cacheDim);
    } else if (isVideoSuffix(ext)) {
        image = renderVideoThumb(path, cacheDim);
    } else {
        QImageReader reader(path);
        reader.setAutoTransform(true);
        const QSize original = reader.size();
        const QSize decodeTarget(cacheDim, cacheDim);
        if (original.isValid() && (original.width() > decodeTarget.width() || original.height() > decodeTarget.height()))
            reader.setScaledSize(original.scaled(decodeTarget, Qt::KeepAspectRatio));
        image = reader.read();
    }

    if (!image.isNull() && useCache) {
        QDir().mkpath(cacheInfo.absolutePath());
        const QString tmpOut = cacheFile + QStringLiteral(".%1-%2.tmp").arg(QCoreApplication::applicationPid()).arg(quintptr(QThread::currentThreadId()));
        if (image.save(tmpOut, "PNG")) {
            QFile::remove(cacheFile);
            QFile::rename(tmpOut, cacheFile);
        } else {
            QFile::remove(tmpOut);
        }
    }

    if (!image.isNull() && (image.width() > target.width() || image.height() > target.height()))
        image = image.scaled(target, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    return image;
}

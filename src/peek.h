#pragma once

#include <QColor>
#include <QQuickImageProvider>

class QPainter;

// Pictures of what is inside, drawn off the GUI thread from the files
// themselves: the papers standing up in a folder, and the first lines of a
// text file on a page.
//
// An address carries the colors, so a theme switch asks for new ones, and a
// stamp that changes with the file:
//   image://peek/<folder|page>/<paper>/<ink>/<base64url path>/<stamp>
class PeekProvider : public QQuickImageProvider {
public:
    explicit PeekProvider(const QString &thumbCacheDir = {});
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

    struct Colors { QColor paper, ink; };

    // The files that would show in a folder: at most three, pictures first.
    static QStringList papersIn(const QString &folder);
    // The first lines of a file that holds text, or nothing for one that doesn't.
    static QStringList firstLines(const QString &path, int most);

    static QImage page(const QString &path, const QSize &size, const Colors &colors);
    QImage fan(const QString &folder, const QSize &size, const Colors &colors) const;

private:
    QString m_thumbCacheDir;
};

#pragma once

#include <QColor>
#include <QQuickImageProvider>
#include <QQuickTextDocument>
#include <QSyntaxHighlighter>
#include <QVariantMap>

// What quick look shows of a file, read off the GUI thread.
namespace Look {

// { path, name, kind, form, facts } and, by form:
//   picture   moving (more than one frame), source
//   pages     pages (how many)
//   text      text, cut (whether there is more), suffix
//   list      entries [{ name, kind, note }], more (how many were left out)
//   film, sound, plain   nothing else
QVariantMap read(const QString &path, const QString &kind);
// "4:07", or "1:02:09" for something over an hour.
QString duration(double seconds);

} // namespace Look

// One page of a PDF: image://page/<base64url path>/<number>/<stamp>
class PageProvider : public QQuickImageProvider {
public:
    PageProvider() : QQuickImageProvider(QQuickImageProvider::Image, QQmlImageProviderBase::ForceAsynchronousImageLoading) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;
};

// Colors comments, strings, numbers and the common keywords. It doesn't know
// languages, only what most of them share, which is enough to read by.
class CodeTint : public QSyntaxHighlighter {
public:
    struct Colors { QColor comment, string, number, keyword; };
    CodeTint(QTextDocument *document, const QString &suffix, const Colors &colors);

protected:
    void highlightBlock(const QString &text) override;

private:
    QStringList m_lineComments;
    QString m_open, m_close;
    Colors m_colors;
};

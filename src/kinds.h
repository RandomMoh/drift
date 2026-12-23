#pragma once

#include <QFileInfo>
#include <QHash>
#include <QMimeType>
#include <QString>
#include <QVariantList>

// What sort of thing a file is: image, audio, video, archive, code, text,
// exec, or plain file. Icons, colors and the space map all follow it.
namespace Kinds {

QString of(const QMimeType &mime, const QFileInfo &info);
// "Images", "Code", ... in the person's language.
QString label(const QString &kind);

// Goes by the name alone and remembers every extension, for walking a tree of
// a hundred thousand files. Each thread keeps its own.
class ByName {
public:
    QString of(const QFileInfo &info) { return of(info.fileName()); }
    QString of(const QString &fileName);

private:
    QHash<QString, QString> m_known;
};

// Bytes for each kind as [{kind, label, bytes, text, share}], the most first.
// What wouldn't show in a bar is counted together with the plain files.
QVariantList makeup(const QHash<QString, qint64> &bytes);

} // namespace Kinds

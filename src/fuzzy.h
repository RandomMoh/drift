#pragma once

#include <QList>
#include <QString>
#include <QVariantList>

// Finding things by a few letters of their name, for the command palette.
namespace Fuzzy {

struct Match {
    int score = 0;       // 0 when it doesn't match; more is better.
    QList<int> letters;  // Which letters of the text were typed, in order.
};

// Every word typed has to be in the text: as it stands, or as letters in order.
Match match(const QString &typed, const QString &text);
// The text as markup with the matched letters in a color.
QString marked(const QString &text, const QList<int> &letters, const QString &color);
// Entries with a "title" and maybe a "subtitle", the best match first. Each
// gets its title as "marked". Nothing typed keeps them all, in order.
QVariantList rank(const QString &typed, const QVariantList &entries, const QString &color);

} // namespace Fuzzy

#include "fuzzy.h"

#include <QVariantMap>
#include <algorithm>

namespace {

bool startsWord(const QString &text, int at) {
    return at == 0 || !text.at(at - 1).isLetterOrNumber() || (text.at(at).isUpper() && text.at(at - 1).isLower());
}

Fuzzy::Match matchWord(const QString &word, const QString &text) {
    Fuzzy::Match best;
    // As it stands, best at the start of the text, then at the start of a word.
    for (int at = text.indexOf(word, 0, Qt::CaseInsensitive); at >= 0; at = text.indexOf(word, at + 1, Qt::CaseInsensitive)) {
        const int score = at == 0 ? 100 : (startsWord(text, at) ? 80 : 50);
        if (score <= best.score)
            continue;
        best.score = score;
        best.letters.clear();
        for (int i = 0; i < word.size(); ++i)
            best.letters << at + i;
    }
    if (best.score > 0 || word.size() < 2)
        return best;
    // As letters in order: "nf" finds "New folder". The first has to start a
    // word, or a few letters would match nearly everything.
    for (int start = 0; start < text.size(); ++start) {
        if (text.at(start).toCaseFolded() != word.at(0).toCaseFolded() || !startsWord(text, start))
            continue;
        QList<int> letters{start};
        int starts = 1, at = start;
        for (int i = 1; i < word.size() && at >= 0; ++i) {
            const int next = text.indexOf(word.at(i), at + 1, Qt::CaseInsensitive);
            int wordStart = next;
            while (wordStart >= 0 && !startsWord(text, wordStart) && wordStart != at + 1)
                wordStart = text.indexOf(word.at(i), wordStart + 1, Qt::CaseInsensitive);
            at = wordStart >= 0 ? wordStart : next;
            if (at >= 0) {
                letters << at;
                starts += startsWord(text, at) ? 1 : 0;
            }
        }
        if (at < 0)
            continue;
        const int spread = letters.last() - letters.first() - int(word.size()) + 1;
        const int score = std::clamp(20 + starts * 8 - spread, 1, 45);
        if (score > best.score)
            best = {score, letters};
    }
    return best;
}

} // namespace

namespace Fuzzy {

Match match(const QString &typed, const QString &text) {
    Match total;
    for (const QString &word : typed.simplified().split(' ', Qt::SkipEmptyParts)) {
        const Match one = matchWord(word, text);
        if (one.score == 0)
            return {};
        total.score += one.score;
        for (int at : one.letters)
            if (!total.letters.contains(at))
                total.letters << at;
    }
    std::sort(total.letters.begin(), total.letters.end());
    return total;
}

QString marked(const QString &text, const QList<int> &letters, const QString &color) {
    QString out;
    bool on = false;
    for (int i = 0; i < text.size(); ++i) {
        const bool hit = letters.contains(i);
        if (hit != on)
            out += hit ? "<font color=\"" + color + "\">" : QStringLiteral("</font>");
        on = hit;
        out += QString(text.at(i)).toHtmlEscaped();
    }
    return on ? out + "</font>" : out;
}

QVariantList rank(const QString &typed, const QVariantList &entries, const QString &color) {
    struct Ranked { int score; QVariantMap entry; };
    QList<Ranked> ranked;
    const bool all = typed.trimmed().isEmpty();
    for (const QVariant &value : entries) {
        QVariantMap entry = value.toMap();
        const QString title = entry.value("title").toString();
        Match found = match(typed, title);
        int score = found.score * 2;
        if (score == 0 && !all) {
            // Not in the name, but maybe in the path; that ranks below any name.
            const QString both = title + ' ' + entry.value("subtitle").toString();
            const Match loose = match(typed, both);
            const bool plain = loose.score >= 50;
            score = plain ? std::min(40, loose.score / 4) : 0;
            found.letters.clear();
        }
        if (score == 0 && !all)
            continue;
        entry.insert("marked", marked(title, found.letters, color));
        ranked << Ranked{score, entry};
    }
    std::stable_sort(ranked.begin(), ranked.end(), [](const Ranked &a, const Ranked &b) { return a.score > b.score; });
    QVariantList out;
    for (const Ranked &r : std::as_const(ranked))
        out << r.entry;
    return out;
}

} // namespace Fuzzy

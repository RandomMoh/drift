#pragma once

#include <QString>

// The color a person gave a file. It is kept on the file itself, so it follows
// a rename or a move, and copies to any disk that can store such a note.
namespace Marks {

// One of Theme::markNames(), or nothing.
QString of(const QString &path);
// An empty color takes the mark away. False when the disk can't keep one.
bool set(const QString &path, const QString &color);

} // namespace Marks

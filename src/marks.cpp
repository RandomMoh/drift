#include "marks.h"
#include "theme.h"

#include <QFile>
#include <cerrno>
#include <sys/xattr.h>

namespace {
constexpr char kAttribute[] = "user.drift.color";
}

namespace Marks {

QString of(const QString &path) {
    char value[16];
    const ssize_t size = getxattr(QFile::encodeName(path).constData(), kAttribute, value, sizeof value);
    if (size <= 0)
        return {};
    const QString color = QString::fromLatin1(value, size);
    static const QStringList names = Theme::markNames();
    return names.contains(color) ? color : QString();
}

bool set(const QString &path, const QString &color) {
    const QByteArray file = QFile::encodeName(path);
    if (color.isEmpty())
        return removexattr(file.constData(), kAttribute) == 0 || errno == ENODATA;
    const QByteArray value = color.toLatin1();
    return setxattr(file.constData(), kAttribute, value.constData(), value.size(), 0) == 0;
}

} // namespace Marks

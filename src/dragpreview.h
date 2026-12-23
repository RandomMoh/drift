#pragma once

#include <QQuickImageProvider>

class Theme;

// Renders a crisp, theme-matched floating drag card (icon/thumbnail, filename,
// and multi-item stack badge) synchronously for Qt/Wayland native drags.
class DragPreviewProvider : public QQuickImageProvider {
public:
    explicit DragPreviewProvider(Theme *theme);
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &requestedSize) override;

    static QString encodeId(const QStringList &paths);

private:
    Theme *m_theme = nullptr;
};

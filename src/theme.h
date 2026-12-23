#pragma once

#include <QColor>
#include <QFileSystemWatcher>
#include <QHash>
#include <QLocalSocket>
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QVariantMap>
#include <algorithm>

// Follows the Omarchy theme live: its whole palette, whether it is light or
// dark, and Hyprland's window rounding as radius.
class Theme : public QObject {
    Q_OBJECT
    Q_PROPERTY(QColor accent READ accent NOTIFY changed)
    Q_PROPERTY(QColor accentForeground READ accentForeground NOTIFY changed)
    Q_PROPERTY(QColor background READ background NOTIFY changed)
    Q_PROPERTY(QColor foreground READ foreground NOTIFY changed)
    Q_PROPERTY(QVariantMap colors READ colors NOTIFY changed)
    // Shades derived from the palette, so every surface follows the theme.
    Q_PROPERTY(QColor surface READ surface NOTIFY changed)
    Q_PROPERTY(QColor elevated READ elevated NOTIFY changed)
    Q_PROPERTY(QColor subtle READ subtle NOTIFY changed)
    Q_PROPERTY(QColor hover READ hover NOTIFY changed)
    Q_PROPERTY(QColor selected READ selected NOTIFY changed)
    Q_PROPERTY(QColor line READ line NOTIFY changed)
    Q_PROPERTY(QColor borderSubtle READ borderSubtle NOTIFY changed)
    Q_PROPERTY(QColor dim READ dim NOTIFY changed)
    Q_PROPERTY(bool light READ light NOTIFY changed)
    Q_PROPERTY(int radius READ radius NOTIFY changed)
    // Corners come in three sizes that nest: a panel, a control inside it, a
    // small part inside that. Windows without rounding keep a hint of one.
    Q_PROPERTY(int panelRadius READ panelRadius NOTIFY changed)
    Q_PROPERTY(int controlRadius READ controlRadius NOTIFY changed)
    Q_PROPERTY(int smallRadius READ smallRadius NOTIFY changed)
    // Text a step below the main one, and marks that only need to be made out.
    Q_PROPERTY(QColor soft READ soft NOTIFY changed)
    Q_PROPERTY(QColor faint READ faint NOTIFY changed)
    // The accent, pushed toward the text color until it reads as text itself.
    Q_PROPERTY(QColor accentInk READ accentInk NOTIFY changed)
    // Paper that files are drawn on, and the ink on it.
    Q_PROPERTY(QColor paper READ paper NOTIFY changed)
    Q_PROPERTY(QColor paperInk READ paperInk NOTIFY changed)
    // A color for every kind of file ("image", "code", ...).
    Q_PROPERTY(QVariantMap kinds READ kinds NOTIFY changed)
    // The colors a person can mark files with, by name.
    Q_PROPERTY(QVariantMap marks READ marks NOTIFY changed)
    // One easing for everything that moves, for Easing.BezierSpline.
    Q_PROPERTY(QList<qreal> ease READ ease CONSTANT)
    Q_PROPERTY(QString monoFont READ monoFont CONSTANT)
    Q_PROPERTY(QString uiFont READ uiFont CONSTANT)

public:
    // Tests pass a temp directory, a fake hyprctl, and their own event socket.
    explicit Theme(const QString &currentDirectory = {}, QObject *parent = nullptr, const QString &hyprctl = {},
                   const QString &hyprlandEvents = {});
    ~Theme() override;

    QColor accent() const { return color("accent"); }
    QColor accentForeground() const;
    QColor background() const { return color("background"); }
    QColor foreground() const { return color("foreground"); }
    QVariantMap colors() const;
    QColor surface() const { return mix(background(), foreground(), .045); }
    QColor elevated() const { return mix(background(), foreground(), m_light ? .02 : .08); }
    QColor subtle() const { return mix(background(), foreground(), .025); }
    QColor hover() const { return mix(background(), foreground(), .095); }
    QColor selected() const { return mix(background(), accent(), m_light ? .18 : .24); }
    QColor line() const { return mix(background(), foreground(), .13); }
    QColor borderSubtle() const { return mix(background(), foreground(), .08); }
    // Dark text on paper fades faster than light text on a dark ground.
    QColor dim() const { return mix(background(), foreground(), m_light ? .7 : .58); }
    bool light() const { return m_light; }
    int radius() const { return m_radius; }
    int panelRadius() const { return m_radius > 0 ? std::min(12, m_radius + 2) : 6; }
    int controlRadius() const { return m_radius > 0 ? std::min(8, m_radius) : 4; }
    int smallRadius() const { return std::max(3, controlRadius() - 2); }
    QColor soft() const { return mix(background(), foreground(), .78); }
    QColor faint() const { return mix(background(), foreground(), .3); }
    QColor accentInk() const;
    QColor paper() const { return m_light ? mix(background(), QColor(Qt::white), .7) : mix(background(), foreground(), .17); }
    QColor paperInk() const { return mix(paper(), foreground(), .62); }
    QVariantMap kinds() const;
    QVariantMap marks() const;
    static QStringList markNames();
    QList<qreal> ease() const { return {.22, 1, .36, 1, 1, 1}; }
    QString monoFont() const;
    QString uiFont() const;
    static double contrast(const QColor &a, const QColor &b);

    struct Palette {
        QHash<QString, QColor> colors;
        bool light = false;
    };
    static Palette readThemeColors(const QString &path);
    static QColor mix(const QColor &from, const QColor &to, qreal amount) {
        return QColor::fromRgbF(from.redF() + (to.redF() - from.redF()) * amount,
                                from.greenF() + (to.greenF() - from.greenF()) * amount,
                                from.blueF() + (to.blueF() - from.blueF()) * amount);
    }

signals:
    void changed();

private:
    QColor color(const QString &key) const;
    void reload();
    void refreshRounding();

    QString m_directory;
    QHash<QString, QColor> m_colors;
    bool m_light = false;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QString m_hyprctl;
    int m_radius = 0;
    bool m_roundingAgain = false;
    QProcess m_roundingProcess;
    QTimer m_roundingTimeout;
    QLocalSocket m_events;
    QTimer m_reconnect;
};

#pragma once

#include <QAbstractListModel>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QFileSystemWatcher>
#include <QHash>
#include <QMap>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

using InterfaceMap = QMap<QString, QVariantMap>;
using ObjectMap = QMap<QDBusObjectPath, InterfaceMap>;

// The disks and partitions that hold files, from UDisks2: listed whether or
// not they are mounted, so a drive can be opened with one click. Also tracks
// GVfs network/device mounts under /run/user/$UID/gvfs.
class Drives : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(QVariantList networkMounts READ networkMounts NOTIFY networkMountsChanged)

public:
    struct Volume {
        QString object, device, name, fsType, mountPath;
        qint64 size = 0;
        qint64 freeBytes = -1;
        qint64 totalBytes = -1;
        bool busy = false;
    };
    enum Roles { NameRole = Qt::UserRole + 1, DeviceRole, SizeTextRole, FreeTextRole, MountedRole, MountPathRole, FsTypeRole, UsedRole, BusyRole };

    // Tests pass false, so they never touch the real system bus.
    explicit Drives(bool useSystemBus = true, QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override { return parent.isValid() ? 0 : m_volumes.size(); }
    int count() const { return m_volumes.size(); }
    QVariantList networkMounts() const { return m_networkMounts; }
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    // The usable volumes among UDisks2's objects, given where each device is mounted.
    static QList<Volume> parse(const ObjectMap &objects, const QHash<QString, QStringList> &mountsByDevice);
    static QVariantList parseGvfsDir(const QString &gvfsDir);
    static bool isSystemMount(const QString &root);

    Q_INVOKABLE void refresh();
    Q_INVOKABLE QVariantList mountedDrives() const;
    // Mounts the volume if it isn't, then reports where it is.
    Q_INVOKABLE void open(int row);
    Q_INVOKABLE void unmount(int row);
    Q_INVOKABLE void unmountNetwork(const QString &mountPath);

signals:
    void countChanged();
    void networkMountsChanged();
    void opened(const QString &mountPath);
    void unmounted(const QString &mountPath);
    void failed(const QString &message);

private slots:
    void onBusSignal(const QDBusMessage &message);

private:
    int rowOf(const QString &object) const;
    void setBusy(const QString &object, bool busy);
    void setVolumes(const QList<Volume> &volumes);
    void refreshNetwork();

    QList<Volume> m_volumes;
    QVariantList m_networkMounts;
    QString m_gvfsDir;
    QFileSystemWatcher m_gvfsWatcher;
    QTimer m_debounce;
    bool m_bus;
};

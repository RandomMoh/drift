#pragma once

#include <QAbstractListModel>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QHash>
#include <QMap>
#include <QTimer>
#include <QVariantMap>

using InterfaceMap = QMap<QString, QVariantMap>;
using ObjectMap = QMap<QDBusObjectPath, InterfaceMap>;

// The disks and partitions that hold files, from UDisks2: listed whether or
// not they are mounted, so a drive can be opened with one click. It listens
// to the system bus rather than polling.
class Drives : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)

public:
    struct Volume {
        QString object, device, name, fsType, mountPath;
        qint64 size = 0;
        bool busy = false;
    };
    enum Roles { NameRole = Qt::UserRole + 1, DeviceRole, SizeTextRole, FreeTextRole, MountedRole, MountPathRole, FsTypeRole, UsedRole, BusyRole };

    // Tests pass false, so they never touch the real system bus.
    explicit Drives(bool useSystemBus = true, QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override { return parent.isValid() ? 0 : m_volumes.size(); }
    int count() const { return m_volumes.size(); }
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    // The usable volumes among UDisks2's objects, given where each device is mounted.
    static QList<Volume> parse(const ObjectMap &objects, const QHash<QString, QStringList> &mountsByDevice);
    static bool isSystemMount(const QString &root);

    Q_INVOKABLE void refresh();
    // Mounts the volume if it isn't, then reports where it is.
    Q_INVOKABLE void open(int row);
    Q_INVOKABLE void unmount(int row);

signals:
    void countChanged();
    void opened(const QString &mountPath);
    void failed(const QString &message);

private slots:
    void onBusSignal(const QDBusMessage &message);

private:
    int rowOf(const QString &object) const;
    void setBusy(const QString &object, bool busy);
    void setVolumes(const QList<Volume> &volumes);

    QList<Volume> m_volumes;
    QTimer m_debounce;
    bool m_bus;
};

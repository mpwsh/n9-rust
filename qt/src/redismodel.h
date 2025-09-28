#ifndef REDISMODEL_H
#define REDISMODEL_H

#include <QAbstractListModel>
#include <QStringList>

struct RedisMessage {
    QString type;
    QString timestamp;
    QString content;
};

class RedisModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(bool connected READ isConnected NOTIFY connectionChanged)
    Q_PROPERTY(int messageCount READ messageCount NOTIFY messageCountChanged)

public:
    enum RedisRoles {
        TypeRole = Qt::UserRole + 1,
        TimestampRole,
        ContentRole
    };

    explicit RedisModel(QObject *parent = 0);

    int rowCount(const QModelIndex &parent = QModelIndex()) const;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const;

    bool isConnected() const { return m_connected; }
    int messageCount() const { return m_messages.count(); }

    Q_INVOKABLE void clear();

public slots:
    void addMessage(const QString &type, const QString &timestamp, const QString &content);
    void setConnected(bool connected);

signals:
    void connectionChanged();
    void messageCountChanged();

private:
    QList<RedisMessage> m_messages;
    bool m_connected;
};

#endif // REDISMODEL_H

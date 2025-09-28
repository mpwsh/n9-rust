#include "redismodel.h"
#include <QDebug>


RedisModel::RedisModel(QObject *parent)
    : QAbstractListModel(parent)
    , m_connected(false)
{
    QHash<int, QByteArray> roles;
    roles[TypeRole] = "type";
    roles[TimestampRole] = "timestamp";
    roles[ContentRole] = "content";
    setRoleNames(roles);
}

int RedisModel::rowCount(const QModelIndex &parent) const
{
    Q_UNUSED(parent);
    return m_messages.count();
}

QVariant RedisModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_messages.count())
        return QVariant();

    const RedisMessage &msg = m_messages.at(index.row());

    switch (role) {
    case TypeRole:
        return msg.type;
    case TimestampRole:
        return msg.timestamp;
    case ContentRole:
        return msg.content;
    default:
        return QVariant();
    }
}

void RedisModel::setConnected(bool connected)
{
    if (m_connected != connected) {
        m_connected = connected;
        emit connectionChanged();
    }
}


void RedisModel::addMessage(const QString &type, const QString &timestamp, const QString &content)
{
    qDebug() << "Model adding message:" << type << timestamp << content;

    beginInsertRows(QModelIndex(), m_messages.count(), m_messages.count());
    m_messages.append(RedisMessage{type, timestamp, content});
    endInsertRows();

    if (m_messages.count() > 500) {
        beginRemoveRows(QModelIndex(), 0, 0);
        m_messages.removeFirst();
        endRemoveRows();
    }

    emit messageCountChanged();  // Make sure this is here
}

void RedisModel::clear()
{
    beginResetModel();
    m_messages.clear();
    endResetModel();
    emit messageCountChanged();  // And here
}

#include "socketclient.h"
#include <QStringList>
#include <QDebug>
#include <QDateTime>

const char* SOCKET_PATH = "/tmp/mq-monitor.sock";

SocketClient::SocketClient(QObject *parent)
    : QObject(parent)
    , m_socket(new QLocalSocket(this))
    , m_reconnectTimer(new QTimer(this))
    , m_connected(false)
{
    connect(m_socket, SIGNAL(connected()), this, SLOT(handleConnected()));
    connect(m_socket, SIGNAL(disconnected()), this, SLOT(handleDisconnected()));
    connect(m_socket, SIGNAL(readyRead()), this, SLOT(handleReadyRead()));

    m_reconnectTimer->setInterval(500);
    connect(m_reconnectTimer, SIGNAL(timeout()), this, SLOT(attemptReconnect()));
}

SocketClient::~SocketClient()
{
    disconnectFromServer();
}

bool SocketClient::isConnected() const
{
    return m_connected;
}

QString SocketClient::getActiveSubscriptions() const
{
    if (m_activeSubscriptions.isEmpty()) {
        return "No active subscriptions";
    }
    return m_activeSubscriptions.join("\n");
}

void SocketClient::connectToServer()
{
    if (m_socket->state() != QLocalSocket::ConnectedState) {
        m_socket->connectToServer(SOCKET_PATH);
    }
}

void SocketClient::disconnectFromServer()
{
    m_reconnectTimer->stop();
    if (m_socket->state() == QLocalSocket::ConnectedState) {
        m_socket->disconnectFromServer();
    }
}

void SocketClient::sendCommand(const QString &command)
{
    if (m_socket->state() == QLocalSocket::ConnectedState) {
        QString cmd = command + "\n";
        m_socket->write(cmd.toUtf8());
        m_socket->flush();
        qDebug() << "Sent command:" << command;
    } else {
        qDebug() << "Cannot send command - not connected";
        // Emit an error message to the model
        emit messageReceived("ERROR", QString::number(QDateTime::currentMSecsSinceEpoch()),
                           "Not connected to backend");
    }
}

void SocketClient::subscribeToNode(const QString &nodeName)
{
    sendCommand(QString("SUBSCRIBE:%1").arg(nodeName));

    // Track subscriptions
    if (!m_activeSubscriptions.contains(nodeName)) {
        m_activeSubscriptions.append(nodeName);
        emit subscriptionsChanged();
    }
}

void SocketClient::setServer(const QString &address)
{
    sendCommand(QString("SET_SERVER:%1").arg(address));
}

void SocketClient::getValue(const QString &key)
{
    sendCommand(QString("GET:%1").arg(key));
}

void SocketClient::setValue(const QString &key, const QString &value)
{
    sendCommand(QString("SET:%1=%2").arg(key).arg(value));
}

void SocketClient::publish(const QString &channel, const QString &message)
{
    sendCommand(QString("PUBLISH:%1=%2").arg(channel).arg(message));
}

void SocketClient::handleConnected()
{
    m_connected = true;
    m_reconnectTimer->stop();
    emit connectionStatusChanged(true);

    // Set default server on connection
    setServer("192.168.0.5:6379");
}

void SocketClient::handleDisconnected()
{
    m_connected = false;
    emit connectionStatusChanged(false);
    m_reconnectTimer->start();

    // Clear subscriptions on disconnect
    m_activeSubscriptions.clear();
    emit subscriptionsChanged();
}

void SocketClient::handleReadyRead()
{
    QByteArray data = m_socket->readAll();
    m_buffer.append(QString::fromUtf8(data));

    qDebug() << "Received data:" << m_buffer;

    while (m_buffer.contains('\n')) {
        int index = m_buffer.indexOf('\n');
        QString line = m_buffer.left(index);
        m_buffer.remove(0, index + 1);

        if (!line.isEmpty()) {
            qDebug() << "Processing line:" << line;
            processLine(line);
        }
    }
}

void SocketClient::processLine(const QString &line)
{
    QStringList parts = line.split('|');
    qDebug() << "Line parts:" << parts.size() << parts;

    if (parts.size() >= 3) {
        QString type = parts[0];
        QString timestamp = parts[1];

        // Reconstruct content if it contains '|' characters
        QString content;
        for (int i = 2; i < parts.size(); ++i) {
            if (i > 2) content.append('|');
            content.append(parts[i]);
        }

        // Update subscription list if we get subscription confirmations
        if (type == "INFO" && content.startsWith("Subscribed to channel:")) {
            QString channel = content.mid(23).trimmed();
            if (!m_activeSubscriptions.contains(channel)) {
                m_activeSubscriptions.append(channel);
                emit subscriptionsChanged();
            }
        }

        qDebug() << "Emitting message:" << type << timestamp << content;
        emit messageReceived(type, timestamp, content);
    }
}

void SocketClient::attemptReconnect()
{
    connectToServer();
}

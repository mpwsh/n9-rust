#ifndef SOCKETCLIENT_H
#define SOCKETCLIENT_H

#include <QObject>
#include <QLocalSocket>
#include <QTimer>
#include <QStringList>

class SocketClient : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool connected READ isConnected NOTIFY connectionStatusChanged)
    Q_PROPERTY(QString activeSubscriptions READ getActiveSubscriptions NOTIFY subscriptionsChanged)

public:
    explicit SocketClient(QObject *parent = 0);
    ~SocketClient();

    bool isConnected() const;
    QString getActiveSubscriptions() const;

    // QML invokable methods
    Q_INVOKABLE void connectToServer();
    Q_INVOKABLE void disconnectFromServer();
    Q_INVOKABLE void subscribeToNode(const QString &nodeName);
    Q_INVOKABLE void setServer(const QString &address);
    Q_INVOKABLE void getValue(const QString &key);
    Q_INVOKABLE void setValue(const QString &key, const QString &value);
    Q_INVOKABLE void publish(const QString &channel, const QString &message);

signals:
    void messageReceived(QString type, QString timestamp, QString content);
    void connectionStatusChanged(bool connected);
    void subscriptionsChanged();

private slots:
    void handleConnected();
    void handleDisconnected();
    void handleReadyRead();
    void attemptReconnect();

private:
    QLocalSocket *m_socket;
    QTimer *m_reconnectTimer;
    QString m_buffer;
    bool m_connected;
    QStringList m_activeSubscriptions;

    void processLine(const QString &line);
    void sendCommand(const QString &command);
};

#endif // SOCKETCLIENT_H

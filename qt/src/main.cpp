#include <QtGui/QApplication>
#include <QtDeclarative/QDeclarativeContext>
#include "qmlapplicationviewer.h"
#include "src/socketclient.h"
#include "src/redismodel.h"
#include <QProcess>

static QProcess *rustBackend = NULL;

Q_DECL_EXPORT int main(int argc, char *argv[])
{
    QScopedPointer<QApplication> app(createApplication(argc, argv));

    // Start the backend process
    rustBackend = new QProcess();
    rustBackend->start("/opt/RustPubSub/bin/pubsub_arm");

    // Create backend objects
    RedisModel model;
    SocketClient client;

    // Connect signals
    QObject::connect(&client, SIGNAL(messageReceived(QString,QString,QString)),
                     &model, SLOT(addMessage(QString,QString,QString)));
    QObject::connect(&client, SIGNAL(connectionStatusChanged(bool)),
                     &model, SLOT(setConnected(bool)));

    // Set up QML viewer
    QmlApplicationViewer viewer;
    viewer.setOrientation(QmlApplicationViewer::ScreenOrientationAuto);

    // Expose C++ objects to QML
    viewer.rootContext()->setContextProperty("redisModel", &model);
    viewer.rootContext()->setContextProperty("socketClient", &client);

    viewer.setMainQmlFile(QLatin1String("qml/RustPubSub/main.qml"));
    viewer.showExpanded();

    // Start trying to connect immediately - SocketClient will auto-retry
    client.connectToServer();

    int result = app->exec();

    // Kill backend on exit
    if (rustBackend) {
        rustBackend->kill();  // Just kill it, no waiting
        delete rustBackend;
    }

    return result;
}

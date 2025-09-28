import QtQuick 1.1
import com.nokia.meego 1.0

PageStackWindow {
    id: appWindow
    initialPage: mainPage
    showStatusBar: false

    MainPage {
        id: mainPage
    }

    ToolBarLayout {
        id: commonTools
        visible: true

        // Clear button
        ToolButton {
            flat: true
            text: "Clear"
            onClicked: redisModel.clear()
        }

        // Key-Value button
        ToolButton {
            flat: true
            text: "KV"
            onClicked: mainPage.kvDialog.open()
        }

        // Subscribe button
        ToolButton {
            flat: true
            text: "Subscribe"
            onClicked: mainPage.subscribeDialog.open()
        }

        // Menu button
        ToolIcon {
            platformIconId: "toolbar-view-menu"
            anchors.right: (parent === undefined) ? undefined : parent.right
            onClicked: (mainMenu.status === DialogStatus.Closed) ? mainMenu.open() : mainMenu.close()
        }
    }

    Menu {
        id: mainMenu
        visualParent: pageStack

        MenuLayout {
            MenuItem {
                text: "Change Server"
                onClicked: mainPage.serverDialog.open()
            }
            MenuItem {
                text: "Active Subscriptions"
                onClicked: subscriptionsDialog.open()
            }
            MenuItem {
                text: "Clear All"
                onClicked: redisModel.clear()
            }
            MenuItem {
                text: "Reconnect"
                onClicked: socketClient.connectToServer()
            }
            MenuItem {
                text: "About"
                onClicked: aboutDialog.open()
            }
        }
    }

    // Active Subscriptions Dialog
    Dialog {
        id: subscriptionsDialog
        title: Item {
            height: 50
            width: parent.width
            Label {
                anchors.centerIn: parent
                text: "Active Subscriptions"
                color: "white"
                font.pixelSize: 20
            }
        }

        content: Item {
            height: 200
            width: parent.width

            Label {
                anchors.centerIn: parent
                text: socketClient.activeSubscriptions
                color: "white"
                font.pixelSize: 16
                wrapMode: Text.WordWrap
            }
        }

        buttons: ButtonRow {
            Button {
                text: "Close"
                onClicked: subscriptionsDialog.close()
            }
        }
    }

    // About Dialog
    Dialog {
        id: aboutDialog
        title: Item {
            height: 50
            width: parent.width
            Label {
                anchors.centerIn: parent
                text: "MQ Monitor"
                color: "white"
                font.pixelSize: 20
            }
        }

        content: Item {
            height: 150
            width: parent.width

            Column {
                anchors.centerIn: parent
                spacing: 10

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Message Queue Monitor"
                    color: "white"
                    font.pixelSize: 18
                }

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Version 1.0"
                    color: "#aaaaaa"
                    font.pixelSize: 14
                }

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Real-time monitoring and control"
                    color: "#aaaaaa"
                    font.pixelSize: 14
                    wrapMode: Text.WordWrap
                }
            }
        }

        buttons: ButtonRow {
            Button {
                text: "OK"
                onClicked: aboutDialog.close()
            }
        }
    }
}

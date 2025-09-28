
import QtQuick 1.1
import com.nokia.meego 1.0

Page {
    id: mainPage
    tools: commonTools

    property string currentServer: "192.168.0.5:6379"
    property string lastChannel: "general"
    property string lastKey: ""

    // Expose dialogs as properties
    property alias serverDialog: serverDialog
    property alias kvDialog: kvDialog
    property alias subscribeDialog: subscribeDialog

    // Function to send message
    function sendMessage() {
        if (channelField.text.length > 0 && messageField.text.length > 0) {
            socketClient.publish(channelField.text, messageField.text)
            // Don't add a manual PUBLISH message here since the backend will send PUBLISH_RESULT
            messageField.text = ""
            messageField.focus = true // Keep focus on message field
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#1a1a1a"

        Column {
            anchors.fill: parent
            spacing: 0

            // Status Bar
            Rectangle {
                id: statusBar
                width: parent.width
                height: 50
                color: "#2a2a2a"

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    spacing: 8

                    // Connection indicator
                    Rectangle {
                        width: 12
                        height: 12
                        radius: 6
                        anchors.verticalCenter: parent.verticalCenter
                        color: socketClient.connected ? "#4CAF50" : "#F44336"
                    }

                    Label {
                        text: socketClient.connected ? "Connected:" : "Disconnected:"
                        color: "#ffffff"
                        font.pixelSize: 16
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Label {
                        text: currentServer
                        color: "#aaaaaa"
                        font.pixelSize: 16
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // Console Log Area
            Rectangle {
                width: parent.width
                height: parent.height - statusBar.height - publishRow.height - 60
                color: "#1a1a1a"

                ListView {
                    id: logView
                    anchors.fill: parent
                    anchors.margins: 8
                    model: redisModel
                    delegate: LogDelegate {}
                    spacing: 2
                    clip: true

                    onCountChanged: {
                        // Auto-scroll to bottom
                        positionViewAtEnd()
                    }
                }
            }

            // Publish Section (at bottom)
            Rectangle {
                id: publishRow
                width: parent.width
                height: 80
                color: "#2a2a2a"
                border.color: "#3a3a3a"
                border.width: 1

                Column {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    Label {
                        text: "Publish Message"
                        color: "#888888"
                        font.pixelSize: 12
                    }

                    Row {
                        width: parent.width
                        height: parent.height - 20
                        spacing: 8

                        // Channel field
                        TextField {
                            id: channelField
                            width: 120
                            height: 40
                            placeholderText: "Channel"
                            text: lastChannel

                            onTextChanged: {
                                lastChannel = text
                            }

                            Keys.onReturnPressed: {
                                if (messageField.text.length > 0) {
                                    sendMessage()
                                }
                            }
                        }

                        // Message field
                        TextField {
                            id: messageField
                            width: parent.width - channelField.width - sendButton.width - 24
                            height: 40
                            placeholderText: "Message"

                            Keys.onReturnPressed: {
                                if (text.length > 0 && channelField.text.length > 0) {
                                    sendMessage()
                                }
                            }
                        }

                        // Send button
                        Button {
                            id: sendButton
                            width: 80
                            height: 40
                            text: "Send"
                            enabled: channelField.text.length > 0 && messageField.text.length > 0

                            onClicked: sendMessage()
                        }
                    }
                }
            }
        }
    }

    // Server Dialog
    Dialog {
        id: serverDialog

        content: Item {
            height: 150
            width: parent.width

            Column {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 20

                Label {
                    text: "Server Configuration"
                    color: "white"
                    font.pixelSize: 20
                }

                TextField {
                    id: serverField
                    width: parent.width
                    text: mainPage.currentServer
                    placeholderText: "host:port"
                }

                ButtonRow {
                    anchors.horizontalCenter: parent.horizontalCenter

                    Button {
                        text: "Cancel"
                        onClicked: serverDialog.close()
                    }
                    Button {
                        text: "Connect"
                        onClicked: {
                            socketClient.setServer(serverField.text)
                            mainPage.currentServer = serverField.text
                            serverDialog.close()
                        }
                    }
                }
            }
        }
    }

    // Key-Value Dialog (combined Get/Set)
    Dialog {
        id: kvDialog

        property bool isGet: true

        content: Item {
            height: 200
            width: parent.width

            Column {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 15

                Label {
                    text: "Key-Value Operations"
                    color: "white"
                    font.pixelSize: 20
                }

                TextField {
                    id: kvKeyField
                    width: parent.width
                    placeholderText: "Enter key"
                }

                TextField {
                    id: kvValueField
                    width: parent.width
                    placeholderText: "Enter value (for SET)"
                    visible: !kvDialog.isGet
                }

                ButtonRow {
                    anchors.horizontalCenter: parent.horizontalCenter
                    exclusive: false

                    Button {
                        text: "GET"
                        checkable: true
                        checked: kvDialog.isGet
                        onClicked: {
                            kvDialog.isGet = true
                            kvValueField.visible = false
                        }
                    }

                    Button {
                        text: "SET"
                        checkable: true
                        checked: !kvDialog.isGet
                        onClicked: {
                            kvDialog.isGet = false
                            kvValueField.visible = true
                        }
                    }
                }

                ButtonRow {
                    anchors.horizontalCenter: parent.horizontalCenter

                    Button {
                        text: "Cancel"
                        onClicked: {
                            kvDialog.close()
                            kvKeyField.text = ""
                            kvValueField.text = ""
                        }
                    }
                    Button {
                        text: "Execute"
                        enabled: kvKeyField.text.length > 0 && (kvDialog.isGet || kvValueField.text.length > 0)
                        onClicked: {
                            if (kvDialog.isGet) {
                                socketClient.getValue(kvKeyField.text)
                            } else {
                                socketClient.setValue(kvKeyField.text, kvValueField.text)
                            }
                            kvDialog.close()
                            kvKeyField.text = ""
                            kvValueField.text = ""
                        }
                    }
                }
            }
        }
    }

    // Subscribe Dialog
    Dialog {
        id: subscribeDialog

        content: Item {
            height: 150
            width: parent.width

            Column {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 20

                Label {
                    text: "Subscribe to Channel"
                    color: "white"
                    font.pixelSize: 20
                }

                TextField {
                    id: subscribeChannelField
                    width: parent.width
                    placeholderText: "Enter channel name"
                }

                ButtonRow {
                    anchors.horizontalCenter: parent.horizontalCenter

                    Button {
                        text: "Cancel"
                        onClicked: subscribeDialog.close()
                    }
                    Button {
                        text: "Subscribe"
                        enabled: subscribeChannelField.text.length > 0
                        onClicked: {
                            socketClient.subscribeToNode(subscribeChannelField.text)
                            subscribeDialog.close()
                            subscribeChannelField.text = ""
                        }
                    }
                }
            }
        }
    }
}

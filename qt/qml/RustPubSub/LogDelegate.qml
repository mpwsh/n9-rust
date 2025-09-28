import QtQuick 1.1
import com.nokia.meego 1.0

Item {
    width: parent.width
    height: contentRow.height + 4

    Row {
        id: contentRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        // Timestamp
        Label {
            id: timestampLabel
            text: {
                var d = new Date(parseInt(timestamp))
                return d.toTimeString().split(' ')[0]
            }
            color: "#666666"
            font.pixelSize: 14
            font.family: "monospace"
            width: 75
        }

        // Type badge with icon
        Rectangle {
            width: typeLabel.width + 16
            height: 24
            radius: 4
            anchors.verticalCenter: parent.verticalCenter

            color: {
                switch(type) {
                    case "INFO": return "#00BCD4"
                    case "ERROR": return "#F44336"
                    case "GET_RESULT": return "#2196F3"
                    case "SET_RESULT": return "#4CAF50"
                    case "PUBLISH_RESULT": return "#9C27B0"
                    case "MSG": return "#FF9800"
                    default: return "#757575"
                }
            }

            Label {
                id: typeLabel
                anchors.centerIn: parent
                text: {
                    switch(type) {
                        case "INFO": return "ℹ INFO"
                        case "ERROR": return "✗ ERROR"
                        case "GET_RESULT": return "→ GET"
                        case "SET_RESULT": return "✓ SET"
                        case "PUBLISH_RESULT": return "↑ PUB"
                        case "MSG": return "↓ MSG"
                        default: return type
                    }
                }
                color: "white"
                font.pixelSize: 12
                font.bold: true
            }
        }

        // Content
        Label {
            id: contentLabel
            width: parent.width - timestampLabel.width - typeLabel.parent.width - 30
            text: {
                // Format content based on type
                if (type === "MSG") {
                    var parts = content.split(':')
                    if (parts.length >= 2) {
                        return "[" + parts[0] + "] " + parts.slice(1).join(':')
                    }
                }
                return content
            }
            color: {
                if (type === "ERROR") return "#ff9999"
                else if (type === "INFO") return "#aaaaaa"
                else return "#ffffff"
            }
            font.pixelSize: 14
            font.family: "monospace"
            wrapMode: Text.WordWrap
        }
    }
}

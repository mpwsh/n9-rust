
import QtQuick 1.1
import com.nokia.meego 1.0

Item {
    width: parent.width
    height: contentColumn.height + 24  // Changed to account for margins

    Rectangle {
        // Remove anchors.fill and set explicit dimensions
        width: parent.width - 8
        height: parent.height - 8
        anchors.centerIn: parent

        color: {
            if (type === "CMD") return "#1e3a5f"
            else if (type === "RSP") return "#2e5f1e"
            else if (type === "ERR") return "#5f1e1e"
            else return "#333"
        }
        radius: 4

        Column {
            id: contentColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 4

            // Rest stays the same...
            Row {
                spacing: 8

                Label {
                    text: {
                        if (type === "CMD") return "→"
                        else if (type === "RSP") return "←"
                        else if (type === "ERR") return "⚠"
                        else return "•"
                    }
                    color: "white"
                    font.pixelSize: 20
                    font.bold: true
                }

                Label {
                    text: type
                    color: {
                        if (type === "CMD") return "#4fc3f7"
                        else if (type === "RSP") return "#81c784"
                        else if (type === "ERR") return "#e57373"
                        else return "#999"
                    }
                    font.pixelSize: 16
                    font.bold: true
                }

                Label {
                    text: {
                        var d = new Date(parseInt(timestamp))
                        return d.toTimeString().split(' ')[0]
                    }
                    color: "#aaa"
                    font.pixelSize: 14
                }
            }

            Label {
                text: content
                color: "white"
                font.pixelSize: 18
                wrapMode: Text.WordWrap
                width: parent.width
            }
        }
    }
}

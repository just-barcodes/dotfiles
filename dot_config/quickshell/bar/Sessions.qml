import QtQuick
import Quickshell
import qs

// Counts of waiting / running / idle agent sessions, polled once for all
// monitors by the AgentSessions singleton.
Rectangle {
    id: root

    color: "transparent"
    implicitWidth: row.implicitWidth + Theme.barChipPadding * 2
    implicitHeight: Theme.barChipHeight
    opacity: mouse.containsMouse ? 0.85 : 1

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 12

        Repeater {
            model: [
                {
                    color: Theme.red,
                    count: AgentSessions.waiting
                },
                {
                    color: Theme.green,
                    count: AgentSessions.running
                },
                {
                    color: Theme.yellow,
                    count: AgentSessions.idle
                }
            ]

            delegate: Row {
                required property var modelData

                spacing: 5

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10
                    height: 10
                    radius: 5
                    color: parent.modelData.color
                }

                Text {
                    text: parent.modelData.count
                    color: parent.modelData.color
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.barFontSize
                    font.weight: Font.DemiBold
                }
            }
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: Quickshell.execDetached(["sm-switch.sh"])
    }
}

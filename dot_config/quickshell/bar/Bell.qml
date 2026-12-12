import QtQuick
import qs

// Notification bell, bound in-process to the Notifications singleton.
BarChip {
    id: root

    // Set by Bar.qml.
    property var controlCenter: null

    readonly property int count: Notifications.count
    readonly property bool dnd: Notifications.dnd

    text: (root.dnd ? "\u{f009b}" : "\u{f009a}") + " " + root.count
    textColor: root.count > 0 ? Theme.peach : Theme.fgFaint

    onLeftClicked: root.controlCenter?.toggle()
    onRightClicked: Notifications.toggleDnd()
}

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Proton VPN names its NetworkManager connection "ProtonVPN <server>" under
// every protocol backend (the interface name varies: OpenVPN lands on
// `tun0`), so an active connection with that prefix is the connection
// state. Cheaper than the panel's `protonvpn status`, which is too slow to
// poll from an always-visible chip. A singleton so the per-monitor bar chips
// share one poll.
Singleton {
    id: root

    property bool connected: false

    Process {
        id: probe
        command: ["sh", "-c", "nmcli -g NAME connection show --active | grep -q '^ProtonVPN '"]
        onExited: code => root.connected = code === 0
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: probe.running = true
    }
}

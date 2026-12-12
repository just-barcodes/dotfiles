pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Counts of waiting / running / idle agent sessions from `sm status --json`.
// A singleton so the per-monitor bar chips share one poll.
Singleton {
    id: root

    property int waiting: 0
    property int running: 0
    property int idle: 0

    Process {
        id: query

        command: ["sm", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                let sessions = [];
                try {
                    sessions = JSON.parse(this.text);
                } catch (e) {
                    return;
                }
                root.waiting = sessions.filter(s => s.Status === "waiting").length;
                root.running = sessions.filter(s => s.Status === "running").length;
                root.idle = sessions.filter(s => s.Status === "idle").length;
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: query.running = true
    }
}

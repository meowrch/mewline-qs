pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Launchable applications, read from the .desktop files by get_apps.py. The
// list outlives the launcher window and is rescanned when desktop entries
// change, so apps installed or removed while the shell runs appear without a
// restart.
Item {
    id: root

    property var apps: []
    // Raw script output of the last scan. An identical rescan must not touch
    // the list, or the open launcher would rebuild under the cursor.
    property string lastOutput: ""
    // Entry ids last seen in Quickshell's own desktop entry model.
    property string knownEntryIds: ""
    property bool rescanQueued: false

    Component.onCompleted: {
        knownEntryIds = desktopEntryIds();
    }

    function desktopEntryIds() {
        let list = DesktopEntries.applications.values;
        let ids = [];
        for (let i = 0; i < list.length; i++)
            ids.push(list[i].id);

        ids.sort();
        return ids.join("\n");
    }

    // Rescans the .desktop files. A request that arrives while a scan is
    // running is answered by one more scan when it finishes.
    function refresh() {
        if (scanProc.running) {
            rescanQueued = true;
            return ;
        }

        scanProc.running = true;
    }

    Connections {
        target: DesktopEntries

        // The signal also fires when nothing changed, so the ids are compared
        // before paying for a scan. The model does not cover the flatpak
        // exports, which is why the launcher rescans on every open as well.
        function onApplicationsChanged() {
            let ids = desktopEntryIds();
            let known = knownEntryIds;
            knownEntryIds = ids;
            // An empty list means the model has not loaded yet.
            if (known === "" || known === ids)
                return ;

            settleTimer.restart();
        }

    }

    // A package can unpack its .desktop file before its icons, and an icon
    // name Quickshell fails to find once stays missing until the shell
    // restarts. Give the transaction time to finish.
    Timer {
        id: settleTimer

        interval: 2000
        onTriggered: root.refresh()
    }

    Process {
        id: scanProc

        command: ["python3", Quickshell.shellDir + "/Modules/Launcher/scripts/get_apps.py"]
        onExited: function(exitCode) {
            if (exitCode === 0 && appsOutput.text !== root.lastOutput) {
                root.lastOutput = appsOutput.text;
                try {
                    root.apps = JSON.parse(appsOutput.text);
                } catch (e) {
                    console.error("Error parsing apps JSON: " + e);
                }
            }

            if (root.rescanQueued) {
                root.rescanQueued = false;
                scanProc.running = true;
            }
        }

        stdout: StdioCollector {
            id: appsOutput
        }

    }

}

import QtQuick
import Quickshell
import Quickshell.Io

// State holder for the Ethernet page, mirroring WifiControl: it owns the
// status polling and connect/disconnect actions, while EthernetList renders
// the adapters. Kept non-visual because Ethernet lives inside the network
// page as a tab next to Wi-Fi.
Item {
    id: root

    property bool isActive: false
    property var devices: []
    property string connectedDevice: ""
    property string connectedName: ""
    property string operation: ""
    property string operationError: ""
    property string retryDevice: ""
    readonly property bool operationBusy: operation !== ""
    readonly property bool canRetry: !operationBusy && retryDevice !== ""
    readonly property var ethernetCommand: ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/ethernet.py"]

    function refresh() {
        if (!ethStatusProc.running)
            ethStatusProc.running = true;

    }

    function runAction(action, device) {
        if (root.operationBusy || !device)
            return;

        root.operationError = "";
        root.retryDevice = action === "connect" ? device : "";
        root.operation = action;
        ethActionProc.command = root.ethernetCommand.concat([action, device]);
        ethActionProc.running = false;
        ethActionProc.running = true;
    }

    function connectDevice(device) {
        if (device && device !== root.connectedDevice)
            root.runAction("connect", device);

    }

    function disconnectDevice(device) {
        if (device)
            root.runAction("disconnect", device);

    }

    function retryConnection() {
        if (root.canRetry)
            root.runAction("connect", root.retryDevice);

    }

    function finishAction(error) {
        root.operationError = error;
        if (!error)
            root.retryDevice = "";

        root.operation = "";
        root.refresh();
    }

    onIsActiveChanged: {
        if (isActive)
            root.refresh();

    }

    Timer {
        interval: 4000
        running: root.isActive
        repeat: true
        onTriggered: root.refresh()
    }

    Process {
        id: ethStatusProc

        command: root.ethernetCommand.concat(["status"])

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const st = JSON.parse(text);
                    root.devices = Array.isArray(st.devices) ? st.devices : [];
                    root.connectedDevice = st.connected_device || "";
                    let name = "";
                    for (let i = 0; i < root.devices.length; i++) {
                        if (root.devices[i].device === root.connectedDevice) {
                            name = root.devices[i].connection || "";
                            break;
                        }
                    }
                    root.connectedName = name;
                } catch (e) {
                }
            }
        }

    }

    Process {
        id: ethActionProc

        stdout: StdioCollector {
            id: actionOutput
        }

        onExited: (code, status) => {
            let error = "Could not complete the Ethernet action.";
            try {
                const result = JSON.parse(actionOutput.text);
                if (code === 0 && status === 0 && result.success === true)
                    error = "";
                else if (typeof result.output === "string" && result.output.trim())
                    error = result.output.trim();
            } catch (e) {
            }
            root.finishAction(error);
        }
        onRunningChanged: {
            if (!running && root.operationBusy)
                root.finishAction("Could not start the Ethernet helper.");

        }
    }

}

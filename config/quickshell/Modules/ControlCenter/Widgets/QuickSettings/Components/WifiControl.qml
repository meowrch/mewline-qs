import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core.Services

QuickSettingsTile {
    id: root

    property bool expanded: false
    readonly property bool isScanning: wifiScanProc.running
    property var wifiList: []
    property string connectedSsid: "Disconnected"
    property string currentSsid: isActive ? connectedSsid : "Off"
    property bool isVisible: true
    property string operation: ""
    property string operationError: ""
    property var retryNetwork: null
    readonly property bool operationBusy: operation !== ""
    readonly property bool canRetry: !operationBusy && isActive && retryNetwork !== null
    readonly property var wifiCommand: ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/wifi.py"]

    signal passwordRequested(var network)

    function scan(forceRescan) {
        if (!root.isActive)
            return;

        const rescan = forceRescan === undefined ? true : forceRescan;
        wifiScanProc.command = root.wifiCommand.concat(["scan", rescan ? "yes" : "no"]);
        wifiScanProc.running = true;
    }

    function connectNetwork(network) {
        if (!network || !root.isActive || root.operationBusy || networkIsActive(network))
            return;

        root.operationError = "";
        root.retryNetwork = null;
        if (network.saved || network.auth === "open") {
            root.runAction("connect", networkArgs(network), network);
        } else if (network.auth === "personal") {
            root.passwordRequested(network);
        } else {
            root.operationError = "This network requires a connection profile configured in network settings.";
        }
    }

    function networkIsActive(network) {
        return network.active || root.wifiList.some(candidate => candidate.active && candidate.ssid === network.ssid);
    }

    function networkArgs(network) {
        return [network.ssid, network.security, network.saved ? "yes" : "no", network.profile_uuid, network.bssid];
    }

    function connectWithPassword(network, password) {
        if (!network || network.saved || network.auth !== "personal" || !root.isActive || networkIsActive(network) || !password.length)
            return;

        root.runAction("connect-password", networkArgs(network), network, password);
    }

    function retryConnection() {
        if (root.canRetry)
            root.connectNetwork(root.retryNetwork);
    }

    function runAction(action, args, network, password) {
        if (root.operationBusy)
            return;

        root.operationError = "";
        root.retryNetwork = network || null;
        root.operation = action;
        wifiActionProc.command = root.wifiCommand.concat([action], args);
        wifiActionProc.stdinEnabled = action === "connect-password";
        wifiActionProc._pendingPassword = password ?? "";
        wifiActionProc.running = true;
    }

    function finishAction(error) {
        wifiActionProc._pendingPassword = "";
        wifiActionProc.stdinEnabled = false;
        const refreshList = root.operation !== "toggle-radio";
        root.operationError = error;
        if (!error)
            root.retryNetwork = null;
        root.operation = "";
        wifiGetProc.running = true;
        if (refreshList)
            root.scan(false);
    }

    hasMenu: true
    menuWhenInactive: true
    // The tile covers both wired and wireless networking, so it shows the
    // active uplink: Ethernet wins when connected, otherwise Wi-Fi state.
    readonly property bool ethernetConnected: ConnectivityService.ethernetConnected
    readonly property string ethernetName: ConnectivityService.ethernetConnection !== "" ? ConnectivityService.ethernetConnection : ConnectivityService.ethernetDevice
    icon: root.ethernetConnected ? "ethernet" : (root.isActive ? "wifi" : "wifi-off")
    label: "Network"
    subtitle: root.ethernetConnected ? root.ethernetName : root.currentSsid
    // Icon click toggles the Wi-Fi radio; with Ethernet up the icon shows the
    // wired link, so it opens the network page instead of toggling Wi-Fi.
    onClicked: {
        if (root.ethernetConnected)
            root.menuClicked();
        else
            root.runAction("toggle-radio", []);
    }
    onExpandedChanged: {
        if (expanded)
            scan(true);
    }
    onIsActiveChanged: {
        if (isActive) {
            scan(expanded);
        } else {
            wifiList = [];
            connectedSsid = "Disconnected";
        }
    }
    onIsVisibleChanged: {
        if (isVisible && isActive && root.wifiList.length === 0)
            scan(false);
    }

    Timer {
        interval: 2000
        running: root.isVisible
        repeat: true
        triggeredOnStart: true
        onTriggered: wifiGetProc.running = true
    }

    Process {
        id: wifiGetProc

        command: root.wifiCommand.concat(["status"])
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const st = JSON.parse(text);
                    root.isActive = st.radio === true;
                    root.connectedSsid = st.connected_ssid || "Disconnected";
                } catch (e) {
                }
            }
        }
    }

    Process {
        id: wifiScanProc

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text);
                    if (root.isActive && Array.isArray(list))
                        root.wifiList = list;
                } catch (e) {
                }
            }
        }
    }

    Process {
        id: wifiActionProc

        property string _pendingPassword: ""

        stdinEnabled: false
        stdout: StdioCollector { id: actionOutput }

        // Quickshell emits started from QProcess::started, with stdin open.
        onStarted: {
            if (!stdinEnabled)
                return;

            write(JSON.stringify(_pendingPassword) + "\n");
            _pendingPassword = "";
            stdinEnabled = false;
        }

        onExited: (code, status) => {
            let error = "Could not complete the Wi-Fi action.";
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
        // FailedToStart emits runningChanged, but not exited.
        onRunningChanged: {
            if (!running && root.operationBusy)
                root.finishAction("Could not start the Wi-Fi helper.");
        }
    }
}

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core
pragma Singleton

Item {
    id: connectivityService

    // Reuses the ControlCenter helper scripts as the single source of truth
    // for NM/Bluez state so the bar and the control center tiles always
    // agree. Polling only (no long-running processes): wifi.py status,
    // ethernet.py status and bluetooth.py status are one-shot commands.
    property bool wifiEnabled: false
    property bool wifiConnected: false
    property string wifiSsid: ""
    property bool ethernetConnected: false
    property string ethernetDevice: ""
    property string ethernetConnection: ""
    property var ethernetDevices: []
    property bool bluetoothPowered: false
    property bool bluetoothConnected: false
    property string bluetoothDeviceName: ""

    readonly property bool ethernetAvailable: ethernetDevices.length > 0
    readonly property bool networkConnected: wifiConnected || ethernetConnected
    readonly property string wifiIcon: wifiConnected ? "wifi" : "wifi-off"
    readonly property string ethernetIcon: ethernetConnected ? "ethernet" : "ethernet-off"
    readonly property string bluetoothIcon: bluetoothPowered ? "bluetooth" : "bluetooth-off"

    function refresh() {
        if (!wifiProc.running)
            wifiProc.running = true;

        if (!ethProc.running)
            ethProc.running = true;

        if (!btProc.running)
            btProc.running = true;

    }

    Timer {
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: connectivityService.refresh()
    }

    Process {
        id: wifiProc

        command: ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/wifi.py", "status"]

        stdout: StdioCollector {
            onStreamFinished: {
                if (!text || text.trim() === "")
                    return ;

                try {
                    let st = JSON.parse(text.trim());
                    connectivityService.wifiEnabled = st.radio === true;
                    let ssid = st.connected_ssid || "";
                    connectivityService.wifiSsid = ssid;
                    connectivityService.wifiConnected = ssid !== "" && ssid !== "Disconnected";
                } catch (e) {
                }
            }
        }

    }

    Process {
        id: ethProc

        command: ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/ethernet.py", "status"]

        stdout: StdioCollector {
            onStreamFinished: {
                if (!text || text.trim() === "")
                    return ;

                try {
                    let st = JSON.parse(text.trim());
                    const devices = Array.isArray(st.devices) ? st.devices : [];
                    connectivityService.ethernetDevices = devices;
                    connectivityService.ethernetConnected = st.connected === true;
                    connectivityService.ethernetDevice = st.connected_device || "";
                    let connection = "";
                    for (let i = 0; i < devices.length; i++) {
                        if (devices[i].device === connectivityService.ethernetDevice) {
                            connection = devices[i].connection || "";
                            break;
                        }
                    }
                    connectivityService.ethernetConnection = connection;
                } catch (e) {
                }
            }
        }

    }

    Process {
        id: btProc

        command: ["python3", Quickshell.shellDir + "/Modules/ControlCenter/scripts/bluetooth.py", "status"]

        stdout: StdioCollector {
            onStreamFinished: {
                if (!text || text.trim() === "")
                    return ;

                try {
                    let st = JSON.parse(text.trim());
                    connectivityService.bluetoothPowered = st.powered === true;
                    let dev = st.connected_device || "";
                    connectivityService.bluetoothDeviceName = dev;
                    connectivityService.bluetoothConnected = dev !== "";
                } catch (e) {
                }
            }
        }

    }

}

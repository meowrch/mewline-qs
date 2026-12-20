import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Core
import qs.Core.Components

Rectangle {
    id: root

    property bool expanded: false
    property var devices: []
    property bool isVisible: true
    property string operation: ""
    property string operationError: ""
    readonly property bool operationBusy: operation !== ""

    signal connectRequested(string device)
    signal disconnectRequested(string device)

    function formatSpeed(speed) {
        const value = parseInt(speed) || 0;
        if (value >= 10000)
            return (value / 1000).toFixed(0) + " Gbps";

        if (value >= 1000)
            return (value / 1000).toFixed(0) + " Gbps";

        if (value > 0)
            return value + " Mbps";

        return "";
    }

    function formatAddress(address) {
        const text = String(address || "");
        const slash = text.indexOf("/");
        return slash === -1 ? text : text.substring(0, slash);
    }

    function deviceSubtitle(device) {
        const parts = [];
        if (device.connected) {
            parts.push("Connected");
            if (device.ip4 && device.ip4.length > 0)
                parts.push(root.formatAddress(device.ip4[0]));

            const speed = root.formatSpeed(device.speed);
            if (speed !== "")
                parts.push(speed);

        } else if (device.state === "unavailable" || device.carrier === false) {
            parts.push("No cable");
        } else if (device.connection !== "") {
            parts.push("Disconnected • " + device.connection);
        } else {
            parts.push("Disconnected");
        }
        return parts.join(" • ");
    }

    Layout.fillWidth: true
    Layout.fillHeight: expanded
    implicitHeight: expanded ? Math.max(deviceListCol.implicitHeight, 80) : 0
    opacity: expanded ? 1 : 0
    visible: opacity > 0
    clip: true
    radius: 0
    color: "transparent"
    border.width: 0

    ColumnLayout {
        anchors.centerIn: parent
        spacing: Constants.sizeSm
        visible: root.expanded && root.devices.length === 0

        SvgIcon {
            Layout.alignment: Qt.AlignHCenter
            icon: "ethernet-off"
            iconColor: Theme.muted
            iconSize: Constants.size2Xl
            flat: true
        }

        ThemedText {
            Layout.alignment: Qt.AlignHCenter
            text: "No Ethernet adapters found"
            color: Theme.muted
            font.bold: true
        }

    }

    ColumnLayout {
        id: deviceListCol

        anchors.fill: parent
        visible: root.devices.length > 0

        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            ScrollBar.vertical.policy: ScrollBar.AsNeeded

            ColumnLayout {
                width: parent.width
                spacing: Constants.sizeMd

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Constants.sizeSm
                    visible: root.devices.length > 0

                    ThemedText {
                        text: "ETHERNET ADAPTERS"
                        customSize: Constants.sizeXs + 2
                        font.weight: Font.Bold
                        font.letterSpacing: 0.8
                        color: Theme.muted
                        Layout.fillWidth: true
                        Layout.leftMargin: Constants.size2Xs
                    }

                    Repeater {
                        model: root.devices

                        ControlCenterListDelegate {
                            Layout.fillWidth: true
                            width: parent.width
                            titleText: modelData.connection !== "" ? modelData.connection : modelData.device
                            subtitleText: root.deviceSubtitle(modelData)
                            iconName: modelData.connected ? "ethernet" : "ethernet-off"
                            isActive: modelData.connected
                            enabled: !root.operationBusy
                            onClicked: root.connectRequested(modelData.device)
                            onDisconnectClicked: root.disconnectRequested(modelData.device)
                        }

                    }

                }

            }

        }

    }

    transform: Translate {
        y: root.expanded ? 0 : -Constants.sizeSm

        Behavior on y {
            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Easing.OutCubic
            }

        }

    }

    Behavior on Layout.preferredHeight {
        NumberAnimation {
            duration: Constants.animNormal
            easing.type: root.expanded ? Easing.OutExpo : Easing.OutCubic
        }

    }

    Behavior on opacity {
        NumberAnimation {
            duration: Constants.animNormal
            easing.type: root.expanded ? Easing.Linear : Easing.OutCubic
        }

    }

}

import "Components"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Core.Windows
import qs.Modules.ControlCenter.Widgets.QuickSettings.Components

Item {
    id: root

    property bool quickSettingsOpen: false
    property bool wifiInputEnabled: true
    property var notificationService
    property int activePageIndex: 0
    // Page shown when the panel opens (0 main tiles, 1 wifi, 2 bluetooth);
    // hosts set it so dedicated wifi/bluetooth menus skip the tile grid.
    property int initialPage: 0
    property real extraExpandedHeight: 0

    property var _passwordNetwork: null
    readonly property var wifiHostWindow: root.QsWindow?.window ?? null
    readonly property var wifiHostScreen: wifiHostWindow?.screen ?? null
    readonly property bool wifiPageVisible: quickSettingsOpen && wifiInputEnabled && visible && enabled && activePageIndex === 1 && wifiControl.isActive && (wifiHostWindow?.backingWindowVisible ?? false) && wifiHostScreen !== null
    readonly property var wifiPasswordWindow: wifiPageVisible && passwordLoader.status === Loader.Ready ? wifiHostWindow : null

    function dismissWifiPassword() {
        passwordLoader?.item?.clear();
        root._passwordNetwork = null;
    }

    function selectWifiNetwork(network) {
        if (!root.wifiPageVisible)
            return;

        root.dismissWifiPassword();
        wifiControl.connectNetwork(network);
    }

    function resetView() {
        root.activePageIndex = 0;
    }

    onWifiPageVisibleChanged: {
        if (!wifiPageVisible)
            root.dismissWifiPassword();
    }
    onWifiHostWindowChanged: root.dismissWifiPassword()
    onWifiHostScreenChanged: root.dismissWifiPassword()
    onWifiPasswordWindowChanged: {
        if (wifiPasswordWindow)
            AppState.wifiPasswordOwner = root;
        else if (AppState.wifiPasswordOwner === root)
            AppState.wifiPasswordOwner = null;
    }
    Component.onDestruction: {
        if (AppState.wifiPasswordOwner === root)
            AppState.wifiPasswordOwner = null;
    }

    Connections {
        target: AppState

        function onWifiPasswordOwnerChanged() {
            if (AppState.wifiPasswordOwner && AppState.wifiPasswordOwner !== root && root._passwordNetwork)
                root.dismissWifiPassword();
        }
    }

    onQuickSettingsOpenChanged: {
        if (!quickSettingsOpen) {
            resetPageTimer.restart();
        } else {
            resetPageTimer.stop();
            root.activePageIndex = root.initialPage;
        }
    }
    implicitWidth: mainPage.implicitWidth
    implicitHeight: mainPage.implicitHeight + (activePageIndex !== 0 ? extraExpandedHeight : 0)

    Timer {
        id: resetPageTimer

        interval: Math.round(300 * Constants.durationFactor)
        repeat: false
        onTriggered: {
            if (!root.quickSettingsOpen)
                root.resetView();

        }
    }

    Item {
        id: stackContainer

        anchors.fill: parent
        clip: true

        ColumnLayout {
            id: mainPage

            width: parent.width
            spacing: Constants.sizeLg
            x: root.activePageIndex === 0 ? 0 : -parent.width

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeLg

                GridLayout {
                    id: topControlsGrid

                    Layout.fillWidth: true
                    columns: 2
                    rowSpacing: Constants.sizeMd
                    columnSpacing: Constants.sizeMd

                    WifiControl {
                        id: wifiControl

                        Layout.fillWidth: true
                        isVisible: root.quickSettingsOpen
                        expanded: root.activePageIndex === 1
                        onMenuClicked: {
                            if (isActive)
                                root.activePageIndex = 1;

                        }
                        onIsActiveChanged: {
                            if (!isActive && root.activePageIndex === 1)
                                root.activePageIndex = 0;

                        }
                        onPasswordRequested: network => {
                            if (root.wifiPageVisible)
                                root._passwordNetwork = network;
                        }
                    }

                    BluetoothControl {
                        id: btControl

                        Layout.fillWidth: true
                        isVisible: root.quickSettingsOpen
                        expanded: root.activePageIndex === 2
                        onMenuClicked: {
                            if (isActive)
                                root.activePageIndex = 2;

                        }
                        onIsActiveChanged: {
                            if (!isActive && root.activePageIndex === 2)
                                root.activePageIndex = 0;

                        }
                    }

                }

                GridLayout {
                    id: middleControlsGrid

                    Layout.fillWidth: true
                    columns: 2
                    rowSpacing: Constants.sizeMd
                    columnSpacing: Constants.sizeMd

                    NightLightControl {
                        id: nightLightBtn

                        Layout.fillWidth: true
                        isVisible: root.quickSettingsOpen
                    }

                    CaffeineControl {
                        id: caffeineBtn

                        Layout.fillWidth: true
                        notificationService: root.notificationService
                    }

                    ScreenRecordControl {
                        id: screenRecordBtn

                        Layout.fillWidth: true
                        isVisible: root.quickSettingsOpen
                    }

                    OcrControl {
                        id: ocrBtn

                        Layout.fillWidth: true
                    }

                }

                Card {
                    Layout.fillWidth: true
                    cardRadius: Constants.sizeSm
                    useBorder: false
                    backgroundColor: Theme.bgSecondary
                    contentPadding: Constants.sizeLg

                    ColumnLayout {
                        id: sliderCol

                        anchors.fill: parent
                        spacing: Constants.sizeMd

                        BrightnessSlider {
                            Layout.fillWidth: true
                            isVisible: root.quickSettingsOpen
                        }

                        VolumeSlider {
                            Layout.fillWidth: true
                        }

                        ThemedSlider {
                            id: micSlider

                            Layout.fillWidth: true
                            isMuted: AudioService.micMuted
                            value: AudioService.micVolume
                            icon: AudioService.micMuted ? "microphone-off" : "microphone"
                            onMoved: (val) => {
                                if (AudioService.micMuted)
                                    AudioService.setMicMuted(false);

                                AudioService.setMicVolume(val);
                            }
                            onIconClicked: AudioService.setMicMuted(!AudioService.micMuted)
                        }

                    }

                }

            }

            Behavior on x {
                enabled: root.quickSettingsOpen

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

        }

        ColumnLayout {
            id: wifiPage

            spacing: Constants.sizeSm
            width: parent.width
            height: parent.height
            x: root.activePageIndex === 1 ? 0 : parent.width

            RowLayout {
                Layout.fillWidth: true

                SvgIconButton {
                    icon: "chevron-left"
                    iconSize: Constants.sizeLg
                    flat: true
                    onClicked: root.activePageIndex = 0
                }

                ThemedText {
                    text: "Wi-Fi Networks"
                    customSize: Constants.sizeMd
                    font.bold: true
                    Layout.fillWidth: true
                }

                SvgIconButton {
                    icon: "reload"
                    iconSize: Constants.sizeMd
                    flat: true
                    onClicked: wifiControl.scan()
                    visible: wifiControl.isActive

                    RotationAnimation on rotation {
                        from: 0
                        to: 360
                        duration: Constants.animExpressive * 2
                        loops: Animation.Infinite
                        running: wifiControl.isScanning && Constants.durationFactor > 0
                    }

                }

            }

            ThemedText {
                Layout.fillWidth: true
                visible: wifiControl.operationBusy || wifiControl.operationError !== ""
                text: wifiControl.operationBusy ? (wifiControl.operation.startsWith("connect") ? "Connecting to Wi-Fi…" : "Updating Wi-Fi…") : wifiControl.operationError
                color: wifiControl.operationBusy ? Theme.muted : Theme.accentComplementary
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
            }

            ThemedButton {
                visible: wifiControl.canRetry && !passwordLoader.active
                text: "Retry"
                onClicked: wifiControl.retryConnection()
            }

            Loader {
                id: passwordLoader

                Layout.fillWidth: true
                active: root._passwordNetwork !== null
                visible: active
                onLoaded: item.focusPassword()

                sourceComponent: ColumnLayout {
                    id: passwordForm

                    spacing: Constants.sizeSm

                    function focusPassword() {
                        passwordInput.textField.forceActiveFocus();
                    }

                    function clear() {
                        passwordInput.textField.clear();
                        passwordInput._savedText = "";
                        passwordInput.revealPassword = false;
                    }

                    function submit() {
                        if (!root.wifiPasswordWindow || AppState.wifiPasswordOwner !== root || wifiControl.operationBusy || !passwordInput.text.length)
                            return;

                        const network = root._passwordNetwork;
                        const password = passwordInput.text;
                        root.dismissWifiPassword();
                        wifiControl.connectWithPassword(network, password);
                    }

                    Keys.onEscapePressed: root.dismissWifiPassword()

                    ThemedText {
                        Layout.fillWidth: true
                        text: root._passwordNetwork ? "Password for " + root._passwordNetwork.ssid : ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.bold: true
                    }

                    ThemedTextField {
                        id: passwordInput

                        isPassword: true
                        showSubmitHint: false
                        placeholderText: "Wi-Fi password"
                        textField.inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText

                        Connections {
                            target: passwordInput.textField

                            function onAccepted() {
                                passwordForm.submit();
                            }
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignRight
                        spacing: Constants.sizeSm

                        ThemedButton {
                            text: "Cancel"
                            onClicked: root.dismissWifiPassword()
                        }

                        ThemedButton {
                            text: "Connect"
                            disabled: wifiControl.operationBusy || passwordInput.text.length === 0
                            onClicked: passwordForm.submit()
                        }
                    }
                }
            }

            WifiList {
                Layout.fillWidth: true
                Layout.fillHeight: true
                isVisible: root.quickSettingsOpen
                expanded: root.activePageIndex === 1
                isActive: wifiControl.isActive
                wifiList: wifiControl.wifiList
                isScanning: wifiControl.isScanning
                enabled: !wifiControl.operationBusy
                onConnectRequested: network => root.selectWifiNetwork(network)
                onDisconnectRequested: ssid => {
                    root.dismissWifiPassword();
                    wifiControl.runAction("disconnect", [ssid]);
                }
                onForgetRequested: (ssid, profileUuid) => {
                    root.dismissWifiPassword();
                    wifiControl.runAction("forget", [ssid, profileUuid]);
                }
            }

            Behavior on x {
                enabled: root.quickSettingsOpen

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

        }

        ColumnLayout {
            id: bluetoothPage

            spacing: Constants.sizeSm
            width: parent.width
            height: parent.height
            x: root.activePageIndex === 2 ? 0 : parent.width

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeSm

                SvgIconButton {
                    icon: "chevron-left"
                    iconSize: Constants.sizeLg
                    flat: true
                    onClicked: root.activePageIndex = 0
                }

                ThemedText {
                    text: "Bluetooth Devices"
                    customSize: Constants.sizeMd
                    font.bold: true
                    Layout.fillWidth: true
                }

                SvgIconButton {
                    icon: "reload"
                    iconSize: Constants.sizeMd
                    flat: true
                    onClicked: btControl.scan()
                    visible: btControl.isActive

                    RotationAnimation on rotation {
                        from: 0
                        to: 360
                        duration: Constants.animExpressive * 2
                        loops: Animation.Infinite
                        running: btControl.isScanning && Constants.durationFactor > 0
                    }

                }

            }

            BluetoothList {
                Layout.fillWidth: true
                Layout.fillHeight: true
                isVisible: root.quickSettingsOpen
                expanded: root.activePageIndex === 2
                isActive: btControl.isActive
                btList: btControl.btList
                isScanning: btControl.isScanning
                onConnect: (mac) => {
                    return btControl.connect(mac);
                }
                onRefreshRequested: {
                    btControl.scan();
                }
            }

            Behavior on x {
                enabled: root.quickSettingsOpen

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

        }

    }

}

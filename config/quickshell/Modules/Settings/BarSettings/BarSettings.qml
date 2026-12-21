import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Core.Utils
import qs.Modules.Settings.Components

AppContainer {
    id: barSettingsRoot

    AppGroup {
        title: "Wireless Device Batteries"
        icon: "device-headset"

        SettingSegmented {
            label: "Position"
            description: "A separate island; hidden when no device reports a battery"
            currentValue: SettingsService.deviceBatteryPosition
            model: [{text: "Left", value: "left"}, {text: "Right", value: "right"}, {text: "Off", value: "off"}]
            onActivated: value => SettingsService.deviceBatteryPosition = value
        }

        SettingSegmented {
            label: "Display"
            description: "Auto shows percentages for one or two devices and bars for three"
            currentValue: SettingsService.deviceBatteryDisplayMode
            model: [{text: "Auto", value: "auto"}, {text: "Percent", value: "percent"}, {text: "Bar", value: "bar"}]
            onActivated: value => SettingsService.deviceBatteryDisplayMode = value
        }

        SettingToggle {
            label: "BatteryHub Backend"
            description: "Optional wireless-battery --json for supported USB receivers (every 60s)"
            bindTarget: SettingsService
            bindProperty: "deviceBatteryUseBatteryHub"
        }

        ThemedText {
            text: !SettingsService.deviceBatteryUseBatteryHub ? "Using Linux / Bluetooth battery readings only." : (DeviceBatteryService.batteryHubError ? "BatteryHub: " + DeviceBatteryService.batteryHubError : (DeviceBatteryService.batteryHubAvailable ? "BatteryHub detected. Linux / Bluetooth readings are also enabled." : "BatteryHub not detected yet. Linux / Bluetooth readings work without it."))
            wrapMode: Text.Wrap
            color: Theme.muted
            customSize: Constants.sizeSm
            Layout.fillWidth: true
        }
    }

    AppGroup {
        title: "Clock Format"
        icon: "clock"

        SettingToggle {
            label: "24-Hour Time"
            description: "Use 24-hour time format instead of 12-hour AM/PM"
            bindTarget: SettingsService
            bindProperty: "clock24h"
        }

        SettingToggle {
            label: "Show Seconds"
            description: "Display seconds on the main clock"
            bindTarget: SettingsService
            bindProperty: "clockSeconds"
        }

        SettingToggle {
            label: "Show Date"
            description: "Display the current date next to the clock"
            bindTarget: SettingsService
            bindProperty: "clockShowDate"
        }

    }

    AppGroup {
        title: "System Tray"
        icon: "apps"

        SettingSegmented {
            label: "Display"
            description: "Always show tray icons, or hide them behind a chevron"
            currentValue: SettingsService.trayDisplayMode
            model: [{text: "Regular", value: "regular"}, {text: "Compact", value: "compact"}]
            onActivated: value => SettingsService.trayDisplayMode = value
        }
    }

    AppGroup {
        title: "Workspaces"
        icon: "slider"

        SettingSegmented {
            label: "Display"
            description: "Minimal dots, or numbered capsules with the workspace number"
            currentValue: SettingsService.workspaceDisplayMode
            model: [{text: "Dots", value: "dots"}, {text: "Numbers", value: "numbers"}]
            onActivated: value => SettingsService.workspaceDisplayMode = value
        }

        SettingSpinBox {
            label: "Number of Workspaces"
            description: "Highest workspace number the bar tracks; empty ones stay hidden"
            value: SettingsService.numberOfWorkspaces
            from: 1
            to: 20
            stepSize: 1
            decimals: 0
            suffix: ""
            onMoved: (val) => {
                SettingsService.numberOfWorkspaces = val;
            }
        }

    }


    AppGroup {
        title: "Monitors"
        icon: "monitor"

        SettingSegmented {
            label: "Shell Screens"
            description: "All monitors, one bar that follows the focused monitor, or a custom list"
            currentValue: SettingsService.barMonitorsMode
            model: [{text: "All", value: "all"}, {text: "Focused", value: "focused"}, {text: "Custom", value: "list"}]
            onActivated: value => SettingsService.barMonitorsMode = value
        }

        MonitorPicker {
            visible: SettingsService.barMonitorsMode === "list"
            hint: "With nothing selected the bar falls back to the first monitor."
            mode: "bar"
        }

        SettingSegmented {
            label: "Notification Screens"
            description: "Where notification popups appear (only shell screens qualify)"
            currentValue: SettingsService.notificationMonitorsMode
            model: [{text: "All", value: "all"}, {text: "Focused", value: "focused"}, {text: "Custom", value: "list"}]
            onActivated: value => SettingsService.notificationMonitorsMode = value
        }

        MonitorPicker {
            visible: SettingsService.notificationMonitorsMode === "list"
            hint: "With nothing selected notifications appear on the first shell monitor."
            mode: "notifications"
        }

        SettingSegmented {
            label: "OSD Screens"
            description: "Where volume, brightness and status popups appear"
            currentValue: SettingsService.osdMonitorsMode
            model: [{text: "All", value: "all"}, {text: "Focused", value: "focused"}, {text: "Custom", value: "list"}]
            onActivated: value => SettingsService.osdMonitorsMode = value
        }

        MonitorPicker {
            visible: SettingsService.osdMonitorsMode === "list"
            hint: "With nothing selected the OSD appears on the first shell monitor."
            mode: "osd"
        }

    }
}

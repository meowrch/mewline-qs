import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services

// Per-monitor checklist used by the Shell / Notification / OSD monitor
// settings. The selected names are written to the matching SettingsService
// list (barMonitorsList / notificationMonitorsList / osdMonitorsList).
ColumnLayout {
    id: root

    property string mode: "bar" // "bar" | "notifications" | "osd"
    property string hint: ""

    readonly property var candidates: mode === "bar" ? MonitorService.screens : MonitorService.barScreens
    readonly property var selectedList: {
        if (mode === "notifications")
            return SettingsService.notificationMonitorsList || [];

        if (mode === "osd")
            return SettingsService.osdMonitorsList || [];

        return SettingsService.barMonitorsList || [];
    }

    function writeList(list) {
        if (mode === "notifications")
            SettingsService.notificationMonitorsList = list;
        else if (mode === "osd")
            SettingsService.osdMonitorsList = list;
        else
            SettingsService.barMonitorsList = list;
    }

    function toggle(name, checked) {
        let list = selectedList.slice();
        const idx = list.indexOf(name);
        if (checked && idx === -1)
            list.push(name);
        else if (!checked && idx !== -1)
            list.splice(idx, 1);

        writeList(list);
    }

    Layout.fillWidth: true
    spacing: Constants.sizeSm

    ThemedText {
        text: root.mode === "bar" ? "Visible bars" : (root.mode === "notifications" ? "Popup screens" : "OSD screens")
        color: Theme.muted
        customSize: Constants.sizeXs + 2
    }

    Repeater {
        model: root.candidates

        delegate: SettingToggle {
            id: toggle

            required property var modelData
            readonly property bool selected: root.selectedList.indexOf(modelData.name) !== -1
            readonly property QtObject selectionProxy: QtObject {
                property bool checked: toggle.selected
            }

            label: modelData.name + " (" + modelData.width + "x" + modelData.height + ")"
            description: ""
            bindTarget: selectionProxy
            bindProperty: "checked"
            onToggled: checked => root.toggle(modelData.name, checked)
        }

    }

    ThemedText {
        visible: root.hint !== ""
        text: root.hint
        wrapMode: Text.Wrap
        color: Theme.muted
        customSize: Constants.sizeSm
        Layout.fillWidth: true
    }

}

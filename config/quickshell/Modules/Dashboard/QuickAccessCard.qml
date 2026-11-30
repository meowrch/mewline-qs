import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services

Card {
    id: root

    contentPadding: Constants.sizeMd
    implicitHeight: content.implicitHeight + 2 * contentPadding

    ColumnLayout {
        id: content

        anchors.fill: parent
        spacing: Constants.sizeSm

        ThemedText {
            text: qsTr("Quick access")
            customSize: Constants.sizeLg
            font.bold: true
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            uniformCellWidths: true
            columnSpacing: Constants.sizeXs
            rowSpacing: Constants.sizeXs

            Repeater {
                model: [
                    { label: qsTr("Applications"), icon: "apps", route: "launcher" },
                    { label: qsTr("Clipboard"), icon: "clipboard", route: "clipboard" },
                    { label: qsTr("Emoji"), icon: "ghost", route: "emoji" },
                    { label: qsTr("Wallpaper"), icon: "picture", route: "wallpaper" },
                    { label: qsTr("Pawlette"), icon: "color-palette", route: "pawlette" }
                ]

                AbstractButton {
                    id: button

                    required property var modelData
                    readonly property bool primary: modelData.route === "launcher"
                    Layout.columnSpan: primary ? 2 : 1
                    Layout.fillWidth: true
                    implicitHeight: Math.max(Constants.size4Xl, contentItem.implicitHeight + 2 * Constants.sizeXs)
                    horizontalPadding: Constants.sizeSm
                    hoverEnabled: true
                    text: modelData.label
                    Accessible.name: text
                    onClicked: {
                        AppState.openWidget(modelData.route);
                        AppState.closeWidget("dashboard");
                    }

                    background: Rectangle {
                        radius: Constants.sizeXs
                        color: button.down ? Theme.accent : (button.primary || button.hovered ? Theme.bgAccent : Theme.bgSecondary)
                        border.width: button.visualFocus ? 2 : 1
                        border.color: button.primary || button.hovered || button.visualFocus ? Theme.accent : Theme.border
                    }

                    contentItem: RowLayout {
                        spacing: Constants.sizeXs

                        SvgIcon {
                            flat: true
                            icon: button.modelData.icon
                            iconSize: Constants.sizeLg
                            iconColor: button.down ? Theme.bg : Theme.accent
                        }

                        ThemedText {
                            Layout.fillWidth: true
                            text: button.text
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            color: button.down ? Theme.bg : Theme.fg
                        }

                        SvgIcon {
                            visible: button.primary
                            flat: true
                            icon: "chevron-right"
                            iconSize: Constants.sizeMd
                            iconColor: button.down ? Theme.bg : Theme.accent
                        }
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
        }
    }
}

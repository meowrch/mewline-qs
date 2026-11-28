import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services

GridLayout {
    id: root

    property var widget
    property bool isVertical: false

    columns: isVertical ? 1 : 2
    rows: isVertical ? 2 : 1
    rowSpacing: isVertical ? Constants.sizeLg : Constants.sizeMd
    columnSpacing: Constants.sizeMd
    implicitWidth: isVertical ? 440 : (leftCol.implicitWidth + rightCol.implicitWidth + columnSpacing)
    implicitHeight: isVertical ? (leftCol.implicitHeight + rightCol.implicitHeight + rowSpacing) : Math.max(leftCol.implicitHeight, rightCol.implicitHeight)

    ColumnLayout {
        id: leftCol

        spacing: root.isVertical ? Constants.sizeLg : Constants.sizeMd
        Layout.fillWidth: true
        Layout.preferredWidth: root.isVertical ? -1 : meowrchInfoCard.implicitWidth
        Layout.fillHeight: !root.isVertical
        implicitWidth: meowrchInfoCard.implicitWidth
        implicitHeight: meowrchInfoCard.implicitHeight + (quickAccess.visible ? quickAccess.implicitHeight + spacing : 0)

        ColumnLayout {
            id: quickAccess

            visible: root.isVertical
            Layout.fillWidth: true
            spacing: Constants.size2Xs

            ThemedText {
                text: qsTr("Quick access")
                font.bold: true
                customSize: Constants.sizeLg
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Constants.sizeXs
                rowSpacing: Constants.size2Xs

                Repeater {
                    model: [
                        { label: qsTr("Applications"), icon: "apps", route: "launcher" },
                        { label: qsTr("Clipboard"), icon: "clipboard", route: "clipboard" },
                        { label: qsTr("Emoji"), icon: "ghost", route: "emoji" },
                        { label: qsTr("Wallpaper"), icon: "picture", route: "wallpaper" },
                        { label: qsTr("Pawlette"), icon: "color-palette", route: "pawlette" }
                    ]

                    SidebarNavRow {
                        required property var modelData

                        iconName: modelData.icon
                        labelText: modelData.label
                        Accessible.role: Accessible.Button
                        Accessible.name: labelText
                        Accessible.onPressAction: rowClicked()
                        onRowClicked: {
                            AppState.openWidget(modelData.route);
                            AppState.closeWidget("dashboard");
                        }
                    }
                }
            }
        }

        MeowrchInfoCard {
            id: meowrchInfoCard

            Layout.fillWidth: true
            Layout.fillHeight: !root.isVertical
        }

    }

    ColumnLayout {
        id: rightCol

        readonly property real contentColWidth: Math.max(versionsCard.implicitWidth, quoteWidget.implicitWidth)

        Layout.alignment: Qt.AlignTop
        spacing: root.isVertical ? Constants.sizeLg : Constants.sizeMd
        Layout.fillWidth: true
        Layout.preferredWidth: root.isVertical ? -1 : contentColWidth
        Layout.fillHeight: !root.isVertical
        implicitWidth: contentColWidth
        implicitHeight: versionsCard.implicitHeight + quoteWidget.implicitHeight + spacing

        PackageVersionsCard {
            id: versionsCard

            widget: root.widget
            Layout.fillWidth: true
            Layout.fillHeight: false
        }

        QuoteWidget {
            id: quoteWidget

            Layout.fillWidth: true
            Layout.fillHeight: !root.isVertical
        }

    }

}

import QtQuick
import QtQuick.Effects
import Quickshell
import qs.Core
import qs.Core.Components
import qs.Core.Services

BarButton {
    id: root

    widgetId: "dashboard"
    hasBackground: true
    implicitWidth: contents.implicitWidth + 2 * Constants.sizeXs
    backgroundColor: AppState.isWidgetOpen(widgetId) ? Theme.bgAccent : Theme.bgSecondary
    Accessible.role: Accessible.Button
    Accessible.name: qsTr("Menu")
    Accessible.description: qsTr("Dashboard and quick access")
    Accessible.onPressAction: AppState.toggleWidget(widgetId)

    Row {
        id: contents

        anchors.centerIn: parent
        spacing: Constants.size2Xs

        Image {
            anchors.verticalCenter: parent.verticalCenter
            width: Constants.sizeXl
            height: width
            source: "file://" + Quickshell.shellDir + "/assets/meowrch/cat-silhouette.png"
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            visible: status === Image.Ready
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1
                colorizationColor: Theme.accent
            }
        }

        ThemedText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.Accessible.name
            font.weight: Font.DemiBold
        }
    }
}

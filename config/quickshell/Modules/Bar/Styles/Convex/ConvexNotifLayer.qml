import QtQuick
import qs.Modules.Bar.Components

BaseNotifLayer {
    id: root

    required property int flareW
    property bool mirror: false
    property string screenName: ""

    flareW: root.flareW
    lockScope: root.screenName !== "" ? "convex-" + root.screenName : "convex"
    isConvex: true
    isMirror: root.mirror
}

import QtQuick
import qs.Core
import qs.Core.Services

Row {
    id: root

    property bool playing: false
    property real phase: 0
    spacing: Constants.size3Xs

    // A decorative wave, independent of audio capture, like Python Mewline's.
    NumberAnimation on phase {
        from: 0
        to: Math.PI
        duration: 800
        loops: Animation.Infinite
        running: root.visible && root.playing && Constants.durationFactor > 0
    }

    Repeater {
        model: 6

        Item {
            id: bar

            required property int index

            width: Constants.size3Xs
            height: Constants.sizeSm

            Rectangle {
                anchors.centerIn: parent
                width: bar.width
                height: {
                    if (bar.index === 0 || bar.index === 5)
                        return bar.height * 0.25;

                    let wave = Math.abs(Math.sin(root.phase + bar.index * 1.2));
                    return bar.height * (0.25 + 0.65 * wave);
                }
                radius: width / 2
                color: Theme.accent
            }

        }

    }

}

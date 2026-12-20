import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.Core
import qs.Core.Components
import qs.Core.Services

Item {
    id: root

    property var widget: null
    property string searchText: ""
    property alias initialFocusItem: searchField
    property int preferredContentWidth: 640
    readonly property int searchBarHeight: Constants.size4Xl
    readonly property int layoutSpacing: Constants.sizeSm
    readonly property int cellSize: 56
    // Real rendered columns — the GridView has no spacing of its own, so its
    // wrap is floor(width / cellWidth). Any other formula drifts one column
    // sideways per vertical move.
    readonly property int gridColumns: Math.max(1, Math.floor(emojiView.width / cellSize))
    readonly property int visibleRows: 4
    readonly property int gridHeight: visibleRows * cellSize + (visibleRows - 1) * 4
    property var allEmojis: []
    readonly property var filtered: {
        let query = root.searchText.trim().toLowerCase();
        if (query === "")
            return root.allEmojis;

        // Every whitespace-separated token must match the name or one of the
        // optional keywords (flag codes / common country aliases). Exact and
        // prefix matches rank first, so "usa" puts the US flag before
        // unrelated substrings such as "Jerusalem".
        const tokens = query.split(/\s+/).filter(t => t !== "");
        let scored = [];
        for (let i = 0; i < root.allEmojis.length; i++) {
            const emoji = root.allEmojis[i];
            const name = (emoji.name || "").toLowerCase();
            const keywords = emoji.keywords ? emoji.keywords.map(k => k.toLowerCase()) : [];
            let matched = true;
            let score = 3;
            for (let t = 0; t < tokens.length; t++) {
                const token = tokens[t];
                let tokenScore = -1;
                if (name === token)
                    tokenScore = 0;
                else if (name.startsWith(token))
                    tokenScore = 1;
                else if (name.indexOf(token) !== -1)
                    tokenScore = 2;

                for (let k = 0; k < keywords.length; k++) {
                    const kw = keywords[k];
                    if (kw === token)
                        tokenScore = 0;
                    else if (kw.startsWith(token) && (tokenScore === -1 || tokenScore > 1))
                        tokenScore = 1;
                    else if (kw.indexOf(token) !== -1 && tokenScore === -1)
                        tokenScore = 3;

                }
                if (tokenScore === -1) {
                    matched = false;
                    break;
                }
                score = Math.min(score, tokenScore);
            }
            if (matched)
                scored.push({
                "emoji": emoji,
                "score": score,
                "order": i
            });
        }
        scored.sort((a, b) => a.score !== b.score ? a.score - b.score : a.order - b.order);
        return scored.map(item => item.emoji);
    }
    property int selectedIndex: -1
    readonly property bool hasSelection: selectedIndex >= 0 && selectedIndex < root.filtered.length

    function closeWidget() {
        if (root.widget && typeof root.widget.close === "function")
            root.widget.close();
        else if (root.widget && root.widget.isOpen !== undefined)
            root.widget.isOpen = false;
        else
            AppState.activeWidget = "";
    }

    function resetEmoji() {
        root.searchText = "";
        root.selectedIndex = -1;
        emojiListProc.running = true;
        searchField.forceActiveFocus();
    }

    function copySelected(char_) {
        // Session-aware clipboard write; the argument pattern keeps the
        // emoji out of shell parsing (same trick as ClipboardService).
        copyProc.command = ["sh", "-c", CompositorService.isX11 ? "printf '%s' \"$1\" | xclip -selection clipboard" : "printf '%s' \"$1\" | wl-copy", "mewline-emoji", char_];
        copyProc.startDetached();
        OsdService.displayMessage("Emoji", "Copied " + char_, "face-smile", true);
        root.closeWidget();
    }

    function moveSelection(delta) {
        let count = root.filtered.length;
        if (count === 0)
            return ;

        // No selection yet: any arrow starts at the first cell instead of
        // the raw (-1 + delta) jump that landed mid-row.
        let current = root.selectedIndex < 0 ? 0 : root.selectedIndex;
        let next = Math.max(0, Math.min(count - 1, current + delta));
        root.selectedIndex = next;
        emojiView.positionViewAtIndex(next, GridView.Contain);
    }

    onSearchTextChanged: {
        root.selectedIndex = -1;
    }

    implicitWidth: preferredContentWidth
    implicitHeight: searchBarHeight + layoutSpacing + gridHeight
    width: parent && parent.width > 0 ? parent.width : implicitWidth
    height: parent && parent.height > 0 ? parent.height : implicitHeight
    Component.onCompleted: root.resetEmoji();

    Process {
        id: emojiListProc

        command: ["python3", Quickshell.shellDir + "/Scripts/system/get_emojis.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let data = JSON.parse(text);
                    if (Array.isArray(data))
                        root.allEmojis = data;

                } catch (e) {
                    console.error("Emoji list parse error:", e);
                }
            }
        }

    }

    Process {
        id: copyProc

    }

    ColumnLayout {
        anchors.fill: parent
        spacing: root.layoutSpacing

        Item {
            id: topSearchContainer

            Layout.fillWidth: true
            Layout.preferredHeight: Constants.size4Xl
            visible: !SettingsService.barConvexMode
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: root.gridHeight
            clip: true

            GhostEmptyState {
                anchors.centerIn: parent
                visible: opacity > 0.001
                opacity: root.filtered.length === 0 ? 1 : 0
                text: root.searchText === "" ? "Emoji list is loading..." : "No results found"
                isAnimating: visible

                Behavior on opacity {
                    NumberAnimation {
                        duration: Constants.animFast
                        easing.type: Easing.OutCubic
                    }

                }

            }

            GridView {
                id: emojiView

                anchors.fill: parent
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.filtered
                cellWidth: root.cellSize
                cellHeight: root.cellSize
                currentIndex: root.selectedIndex
                highlightMoveDuration: Constants.animFast
                visible: root.filtered.length > 0
                // GridView sections are unavailable in this Quickshell build
                // (verified with a minimal case) — the catalogue arrives
                // pre-sorted by category from get_emojis.py instead.
                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Left) {
                        root.moveSelection(-1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Right) {
                        root.moveSelection(1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Down) {
                        root.moveSelection(root.gridColumns);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Up) {
                        root.moveSelection(-root.gridColumns);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        if (root.hasSelection)
                            root.copySelected(root.filtered[root.selectedIndex].char);

                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        root.closeWidget();
                        event.accepted = true;
                    }
                }

                highlight: Rectangle {
                    // bgTertiary so the selection is actually visible against
                    // the capsule background (bgSecondary on bgSecondary was
                    // invisible — navigation "worked" with no feedback).
                    width: root.cellSize
                    height: root.cellSize
                    radius: Constants.sizeMd
                    color: Theme.bgTertiary
                }

                delegate: Item {
                    id: emojiCell
                    width: emojiView.cellWidth
                    height: emojiView.cellHeight

                    required property int index
                    required property var modelData
                    readonly property bool selected: emojiView.currentIndex === index

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: Constants.sizeMd
                        color: hover.hovered || parent.selected ? Theme.bgTertiary : "transparent"
                    }

                    Text {
                        // Color emoji glyphs ignore this color; monochrome
                        // symbols (arrows, stars, trigrams) tint with the
                        // accent so they stay visible on the dark drawer.
                        color: Theme.accent
                        anchors.centerIn: parent
                        text: emojiCell.modelData.char
                        font.pixelSize: 30
                    }

                    HoverHandler {
                        id: hover

                        // Single source of truth: hovering routes through
                        // selectedIndex, never through a direct currentIndex
                        // write (that would break the binding and desync the
                        // keyboard and mouse selections).
                        onHoveredChanged: {
                            if (hovered)
                                root.selectedIndex = index;

                        }
                    }

                    ThemedTooltip {
                        visible: hover.hovered
                        timeout: 0
                        text: emojiCell.modelData.name
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.copySelected(emojiCell.modelData.char)
                    }
                }

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                }

            }

        }

        Item {
            id: bottomSearchContainer

            Layout.fillWidth: true
            Layout.preferredHeight: Constants.size4Xl
            visible: SettingsService.barConvexMode
        }

    }

    RowLayout {
        id: searchRow

        parent: SettingsService.barConvexMode ? bottomSearchContainer : topSearchContainer
        anchors.fill: parent
        spacing: Constants.sizeXs

        ThemedSearchBar {
            id: searchField

            Layout.fillWidth: true
            preferredHeight: Constants.size4Xl
            placeholderText: "Search emoji..."
            // The list reacts to text changes directly; the signal stays
            // unused but keeps the component contract.
            onSearchRequested: (text) => {
                root.searchText = text;
            }
            // Arrows always drive the grid; Return copies the selection.
            textField.Keys.priority: Keys.BeforeItem
            textField.Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Left) {
                    root.moveSelection(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Right) {
                    root.moveSelection(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down) {
                    root.moveSelection(root.gridColumns);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up) {
                    root.moveSelection(-root.gridColumns);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (root.hasSelection)
                        root.copySelected(root.filtered[root.selectedIndex].char);

                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                    root.closeWidget();
                    event.accepted = true;
                }
            }
        }

        SvgIconButton {
            icon: "clipboard"
            iconColor: Theme.accent
            iconSize: Constants.sizeXl
            disabled: root.filtered.length === 0
            onClicked: {
                if (root.hasSelection)
                    root.copySelected(root.filtered[root.selectedIndex].char);

            }
        }

    }

}

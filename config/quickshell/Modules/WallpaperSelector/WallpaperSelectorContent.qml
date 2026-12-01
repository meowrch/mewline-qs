import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.WallpaperSelector.Components

Item {
    id: root

    property var widget: null
    property string searchText: ""
    property alias initialFocusItem: searchField
    property int visibleCards: 4
    readonly property int cardItemWidth: 240
    readonly property int cardItemHeight: 162
    readonly property int searchBarHeight: 38
    readonly property int tabsHeight: 30
    readonly property int cardSpacing: Constants.sizeLg
    readonly property int layoutSpacing: Constants.sizeLg

    // Source tabs. Only kinds that actually hold wallpapers are shown;
    // the manager reports them through `list`/`doctor`.
    readonly property var kindOrder: ["image", "video", "engine", "shader"]
    property var kindLabels: ({
        "image": "Photos",
        "video": "Videos",
        "engine": "Wallpaper Engine",
        "shader": "Shaders"
    })
    property string activeKind: "image"
    property var kindCounts: ({})

    function ensureVisible(index) {
        if (index < 0 || index >= filteredModel.count)
            return ;

        let spacing = root.cardSpacing;
        let step = root.cardItemWidth + spacing;
        let cardsPerView = root.visibleCards;
        let maxScroll = Math.max(0, (filteredModel.count - cardsPerView) * step);
        let currentX = wallView.contentX;
        let firstVisibleIndex = Math.floor((currentX + 5) / step);
        let lastVisibleIndex = firstVisibleIndex + cardsPerView - 1;
        let targetX = currentX;
        if (index < firstVisibleIndex)
            targetX = index * step;
        else if (index > lastVisibleIndex)
            targetX = (index - cardsPerView + 1) * step;
        targetX = Math.max(0, Math.min(targetX, maxScroll));
        if (Math.abs(targetX - currentX) > 1) {
            scrollAnim.stop();
            scrollAnim.from = currentX;
            scrollAnim.to = targetX;
            scrollAnim.start();
        }
    }

    function selectIndex(idx) {
        if (filteredModel.count === 0)
            return ;

        let newIdx = Math.max(0, Math.min(idx, filteredModel.count - 1));
        wallView.currentIndex = newIdx;
        root.ensureVisible(newIdx);
    }

    function handleKey(event) {
        // Digits jump straight to a source: 1 photos, 2 videos, 3 Wallpaper
        // Engine, 4 shaders. Tab and Shift+Tab walk the same list, so the
        // mouse is never required.
        if (event.key >= Qt.Key_1 && event.key <= Qt.Key_4) {
            let target = root.kindOrder[event.key - Qt.Key_1];
            if (target) {
                root.selectKind(target);
                event.accepted = true;
            }
            return;
        }

        if (event.key === Qt.Key_Right) {
            root.selectIndex(wallView.currentIndex + 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Left) {
            root.selectIndex(wallView.currentIndex - 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_PageDown) {
            root.selectIndex(wallView.currentIndex + 4);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_PageUp) {
            root.selectIndex(wallView.currentIndex - 4);
            event.accepted = true;
        } else if (event.key === Qt.Key_Tab) {
            root.cycleKind(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Backtab) {
            root.cycleKind(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Home) {
            root.selectIndex(0);
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            root.selectIndex(filteredModel.count - 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            let idx = wallView.currentIndex >= 0 ? wallView.currentIndex : 0;
            if (filteredModel.count > idx) {
                let wall = filteredModel.get(idx);
                setWallpaper(wall.rawPath, wall.kind);
                event.accepted = true;
            }
        } else if (event.key === Qt.Key_Escape) {
            root.closeWidget();
            event.accepted = true;
        }
    }

    function closeWidget() {
        if (root.widget && root.widget.close !== undefined)
            root.widget.close();
        else if (root.widget && root.widget.isOpen !== undefined)
            root.widget.isOpen = false;
        else
            AppState.activeWidget = "";
    }

    // Every source stays in the tab row, like the rofi menu: hiding an empty
    // one made the grouped selector look like the old image-only widget when
    // the live backends were not installed.
    function visibleKinds() {
        return kindOrder;
    }

    // True when the tab exists but has nothing to show; the empty state text
    // distinguishes "backend missing" from "folder empty".
    function kindBackendMissing(kindName) {
        let list = WallpaperManager.backends || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].name === kindName)
                return !list[i].available;
        }
        return false;
    }

    function emptyStateText() {
        if (!WallpaperManager.managerAvailable)
            return "meowrch-wallpaper is not installed";

        if (searchField.text !== "")
            return "Nothing matches the search";

        let label = (root.kindLabels[root.activeKind] || "wallpapers").toLowerCase();
        if (root.kindBackendMissing(root.activeKind))
            return "No backend for " + label + ". Install one of the optional wallpaper packages.";

        return "No " + label + " found";
    }

    function cycleKind(delta) {
        let kinds = visibleKinds();
        let idx = kinds.indexOf(root.activeKind);
        if (idx < 0)
            idx = 0;
        idx = (idx + delta + kinds.length) % kinds.length;
        root.selectKind(kinds[idx]);
    }

    function selectKind(kindName) {
        if (root.activeKind === kindName)
            return ;

        root.activeKind = kindName;
        root.searchText = "";
        searchField.text = "";
        root.scanKind(kindName);
    }

    function filterWallpapers(query) {
        scrollAnim.stop();
        wallView.contentX = 0;
        filteredModel.clear();
        query = query.toLowerCase();
        for (let i = 0; i < wallModel.count; i++) {
            let wall = wallModel.get(i);
            if (wall.name.toLowerCase().includes(query))
                filteredModel.append(wall);

        }

        // Highlight the active wallpaper when it belongs to this tab.
        let current = WallpaperManager.currentSource;
        if (current !== "") {
            for (let j = 0; j < filteredModel.count; j++) {
                if (filteredModel.get(j).rawPath === current) {
                    wallView.currentIndex = j;
                    let step = root.cardItemWidth + root.cardSpacing;
                    let cardsPerView = root.visibleCards;
                    let maxScroll = Math.max(0, (filteredModel.count - cardsPerView) * step);
                    let initialX = (j >= cardsPerView) ? ((j - cardsPerView + 1) * step) : 0;
                    wallView.contentX = Math.max(0, Math.min(initialX, maxScroll));
                    return ;
                }
            }
        }
        if (filteredModel.count > 0)
            wallView.currentIndex = 0;
        else
            wallView.currentIndex = -1;
    }

    function setWallpaper(targetPath, targetKind) {
        if (!targetPath)
            return ;

        WallpaperManager.applyWallpaperWithSync("", targetPath, targetKind || root.activeKind);
        root.closeWidget();
    }

    // Ask the manager for one kind at a time. Thumbnails are generated by
    // the manager, so a cold cache only costs on the first open. Without the
    // manager the widget degrades to the old image-only folder scan.
    function scanKind(kindName) {
        if (!WallpaperManager.managerAvailable) {
            fallbackScan.running = false;
            fallbackScan.running = true;
            return ;
        }

        loadWallpapersProc.pendingKind = kindName;
        loadWallpapersProc.lines = [];
        loadWallpapersProc.running = false;
        loadWallpapersProc.running = true;
    }

    function refreshCounts() {
        if (!WallpaperManager.managerAvailable) {
            root.kindCounts = ({});
            return ;
        }

        countsProc.running = false;
        countsProc.running = true;
    }

    function resetWallpaperSelector() {
        scrollAnim.stop();
        wallView.contentX = 0;
        searchField.text = "";
        root.refreshCounts();
        root.scanKind(root.activeKind);
        searchField.forceActiveFocus();
    }

    implicitWidth: (visibleCards * cardItemWidth) + Math.max(0, (visibleCards - 1) * cardSpacing)
    implicitHeight: searchBarHeight + layoutSpacing + (kindTabs.visible ? tabsHeight + layoutSpacing : 0) + cardItemHeight
    width: implicitWidth
    height: implicitHeight
    focus: true
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: (event) => {
        return root.handleKey(event);
    }
    Component.onCompleted: {
        resetWallpaperSelector();
    }

    NumberAnimation {
        id: scrollAnim

        target: wallView
        property: "contentX"
        duration: Constants.animSlow
        easing.type: Easing.OutQuint
    }

    ListModel {
        id: wallModel
    }

    ListModel {
        id: filteredModel
    }

    // One run per kind gives both the counts for the tabs and the entries
    // for the active tab; the manager is asked twice, which is cheap because
    // the second call only lists the active folder.
    Process {
        id: countsProc

        command: ["sh", "-c", 'for k in image video engine shader; do n=$("$1" list --kind "$k" --json 2>/dev/null | jq "length" 2>/dev/null); printf "%s %s\\n" "$k" "${n:-0}"; done', "wallpaper-counts", WallpaperManager.managerBin]

        // The four lines are collected and applied once: QML only emits a
        // change notification when the property is reassigned, not when the
        // existing object is mutated.
        property var parsed: ({})

        stdout: SplitParser {
            onRead: function(data) {
                let parts = data.trim().split(/\s+/);
                if (parts.length !== 2)
                    return ;

                countsProc.parsed[parts[0]] = parseInt(parts[1]) || 0;
            }
        }

        onExited: function(exitCode) {
            let result = ({});
            for (let key in countsProc.parsed)
                result[key] = countsProc.parsed[key];
            root.kindCounts = result;
            countsProc.parsed = ({});
            // Tabs are always visible now, so only an active kind that is no
            // longer in the list has to be corrected.
            let kinds = root.visibleKinds();
            if (kinds.indexOf(root.activeKind) < 0)
                root.selectKind(kinds[0]);
        }

    }

    Process {
        id: loadWallpapersProc

        property string pendingKind: "image"
        property var lines: []

        // Ordered by title in the manager, so no client-side sort is needed.
        command: ["sh", "-c", '"$1" list --kind "$2" --json --with-thumbs 2>/dev/null', "wallpaper-scan", WallpaperManager.managerBin, pendingKind]

        onExited: function(exitCode) {
            // The whole document is parsed once it is complete: jq pretty-
            // prints the array, so line-by-line parsing would only ever see
            // fragments.
            loadWallpapersProc.lines = [];
            if (exitCode === 0 && listOutput.text.trim() !== "") {
                try {
                    let entries = JSON.parse(listOutput.text);
                    for (let i = 0; i < entries.length; i++) {
                        let entry = entries[i];
                        loadWallpapersProc.lines.push({
                            "kind": entry.kind,
                            "filePath": entry.thumb ? "file://" + entry.thumb : "file://" + entry.path,
                            "rawPath": entry.path,
                            "name": entry.title
                        });
                    }
                } catch (error) {
                    console.warn("wallpaper list parse failed:", error);
                }
            }

            let changed = (loadWallpapersProc.lines.length !== wallModel.count);
            if (!changed) {
                for (let k = 0; k < loadWallpapersProc.lines.length; k++) {
                    if (loadWallpapersProc.lines[k].rawPath !== wallModel.get(k).rawPath) {
                        changed = true;
                        break;
                    }
                }
            }
            if (changed || wallModel.count === 0) {
                wallModel.clear();
                for (let i = 0; i < loadWallpapersProc.lines.length; i++) {
                    wallModel.append(loadWallpapersProc.lines[i]);
                }
                filterWallpapers(searchField.text);
            }
            loadWallpapersProc.lines = [];
        }

        stdout: StdioCollector {
            id: listOutput

            // waitForEnd is the default: the document is handed over whole.
        }

    }

    // Old image-only path, kept for a checkout without the manager installed:
    // the plain folder scan the widget used before live wallpapers existed.
    Process {
        id: fallbackScan

        property var lines: []

        command: ["sh", "-c", 'find "$1" -maxdepth 2 -type f 2>/dev/null | grep -iE "\\.(jpg|jpeg|png|webp|gif)$"', "wallpaper-fallback", SettingsService.resolveWallpaperFolder()]

        onExited: function(exitCode) {
            let sorted = lines.sort(function(a, b) {
                return a.name.localeCompare(b.name);
            });
            wallModel.clear();
            for (let i = 0; i < sorted.length; i++) {
                wallModel.append(sorted[i]);
            }
            filterWallpapers(searchField.text);
            lines = [];
        }

        stdout: SplitParser {
            onRead: function(data) {
                let linesArr = data.split('\n');
                for (let i = 0; i < linesArr.length; i++) {
                    let rawPath = linesArr[i].trim();
                    if (rawPath === "")
                        continue;

                    let parts = rawPath.split('/');
                    fallbackScan.lines.push({
                        "kind": "image",
                        "filePath": "file://" + rawPath,
                        "rawPath": rawPath,
                        "name": parts[parts.length - 1]
                    });
                }
            }
        }

    }

    ColumnLayout {
        anchors.fill: parent
        spacing: root.layoutSpacing

        Item {
            id: topSearchContainer

            Layout.fillWidth: true
            Layout.preferredHeight: 38
            visible: !SettingsService.barConvexMode
        }

        Item {
            id: kindTabsHolder

            Layout.fillWidth: true
            Layout.preferredHeight: root.tabsHeight
            // A binding chain (holder.visible <- tabs.visible) does not
            // survive the singleton becoming available later, so both the
            // holder and the row read the same source directly.
            visible: WallpaperManager.managerAvailable

            RowLayout {
                id: kindTabs

                anchors.centerIn: parent
                spacing: Constants.sizeXs

                Repeater {
                    model: root.visibleKinds()

                    delegate: Rectangle {
                        id: tabItem

                        required property string modelData
                        readonly property bool isActive: root.activeKind === modelData

                        implicitWidth: tabLabel.implicitWidth + (Constants.sizeMd * 2)
                        implicitHeight: root.tabsHeight
                        radius: height / 2
                        color: isActive ? Theme.bgAccent : (tabHover.hovered ? Theme.bgTertiary : "transparent")
                        border.width: isActive ? 0 : 1
                        border.color: Theme.border

                        ThemedText {
                            id: tabLabel

                            anchors.centerIn: parent
                            // The digit is only the keyboard shortcut (1-4),
                            // not part of the visible label.
                            text: (root.kindLabels[tabItem.modelData] || tabItem.modelData) + " " + (root.kindCounts[tabItem.modelData] || 0)
                            customSize: Constants.sizeXs
                            color: tabItem.isActive ? Theme.fg : Theme.muted
                        }

                        HoverHandler {
                            id: tabHover

                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            onTapped: root.selectKind(tabItem.modelData)
                        }

                    }

                }

            }

        }

        Item {
            id: wallContainer

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: root.cardItemHeight

            GhostEmptyState {
                anchors.centerIn: parent
                visible: filteredModel.count === 0 && !loadWallpapersProc.running
                text: root.emptyStateText()
                isAnimating: visible
            }

            ListView {
                id: wallView

                anchors.fill: parent
                orientation: ListView.Horizontal
                spacing: Constants.sizeLg
                clip: true
                model: filteredModel
                currentIndex: -1
                highlightFollowsCurrentItem: false
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.HorizontalFlick
                visible: filteredModel.count > 0

                add: Transition {
                    NumberAnimation {
                        properties: "opacity"
                        from: 0
                        to: 1
                        duration: Constants.animNormal
                        easing.type: Easing.OutQuint
                    }

                }

                populate: Transition {
                    NumberAnimation {
                        properties: "opacity"
                        from: 0
                        to: 1
                        duration: Constants.animNormal
                        easing.type: Easing.OutQuint
                    }

                }

                delegate: WallpaperCardDelegate {
                    selectorRoot: root
                    targetView: wallView
                }

                ScrollBar.horizontal: ScrollBar {
                    policy: ScrollBar.AlwaysOff
                }

            }

        }

        Item {
            id: bottomSearchContainer

            Layout.fillWidth: true
            Layout.preferredHeight: 38
            visible: SettingsService.barConvexMode
        }

    }

    ThemedSearchBar {
        id: searchField

        parent: SettingsService.barConvexMode ? bottomSearchContainer : topSearchContainer
        anchors.fill: parent
        preferredHeight: 38
        placeholderText: "Search " + (root.kindLabels[root.activeKind] || "wallpapers").toLowerCase() + "..."
        customSize: Constants.sizeMd
        onSearchRequested: (text) => {
            return root.filterWallpapers(text);
        }
        // Run before the TextField's own key handling: Left/Right/Up/Down must
        // move the wallpaper card selection while the caret lives in the
        // search field, otherwise the TextField eats the arrows for caret
        // movement and the selection never moves.
        textField.Keys.priority: Keys.BeforeItem
        textField.Keys.onPressed: (event) => {
            // A digit is a source shortcut only while the query is empty;
            // once the user is typing, it belongs to the search text (a
            // wallpaper called "1080p" must stay reachable).
            if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9 && textField.text !== "")
                return false;

            return root.handleKey(event);
        }
    }

}

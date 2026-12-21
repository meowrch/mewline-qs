import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.Core
import qs.Core.Services
pragma Singleton

Item {
    id: appState

    property string activeWidget: ""
    property var activeWidgetsList: []
    // Screen that renders the shared menu state. Bars exist on every screen
    // (MonitorService.barScreens) but only this one may show popups: a bar
    // click stamps its screen, keybinds follow the focused monitor. While no
    // menu is open the value follows the focused monitor, so the next
    // keybind-opened menu lands on the screen the user is working on.
    property string _menuScreenName: ""
    readonly property string activeScreenName: {
        if (_menuScreenName !== "")
            return MonitorService.menuScreenFor(_menuScreenName);

        return MonitorService.menuScreenFor(MonitorService.focusedScreenName);
    }
    readonly property bool isFocusWidgetOpen: focusWidgets.some(id => isWidgetOpen(id))
    property int pendingSettingsTab: -1
    property bool socketsCleaned: true
    property bool isConvexOpen: false
    property real barConvexWidth: 220
    property real barConvexHeight: Constants.size4Xl
    property var activeTrayItem: null
    property bool activeTrayItemPinned: false
    readonly property var trayItems: SystemTray.items
    property bool hasActiveNotification: false
    property real activeNotificationWidth: 0
    property real activeNotificationHeight: 0
    readonly property var focusWidgets: ["launcher", "clipboard", "wallpaper", "powerMenu", "emoji"]
    readonly property var standaloneWindows: ["mewline_settings"]
    readonly property int activeTrayIndex: {
        if (!activeWidget || !activeWidget.startsWith("systemTray_"))
            return -1;

        const idx = parseInt(activeWidget.split("_")[1]);
        return isNaN(idx) ? -1 : idx;
    }
    readonly property var resolvedTrayItem: {
        if (isTrayItemPresent(activeTrayItem))
            return activeTrayItem;

        // The pinned item was destroyed (its application quit). Do not fall
        // back to the index: it now points at a different tray item.
        if (activeTrayItemPinned)
            return null;

        return trayItemAt(activeTrayIndex);
    }

    signal toggleWidget(string widgetId)
    signal openWidget(string widgetId)

    function isBarWidget(id) {
        if (!id)
            return false;

        return id === "dashboard" || id === "controlCenter" || id === "wifiMenu" || id === "bluetoothMenu" || id === "notificationsCenter" || id === "music" || id === "calendar" || id === "systemUsage" || id.startsWith("systemTray_");
    }

    function isFocusWidget(id) {
        return focusWidgets.indexOf(id) !== -1;
    }

    function isBarOverlayWidget(id) {
        return isFocusWidget(id) || isBarWidget(id);
    }

    // The focus item of the popup currently hosted in the bar window (the
    // theme/wallpaper/launcher search field, ...). The bar's keyboard proxy
    // forwards unhandled keys here so arrow navigation works while the
    // window holds the keyboard grab.
    property var barMenuFocusItem: null

    // Only the window of the visible inline Wi-Fi prompt owns keyboard input.
    // The owner item lets teardown on one screen leave another screen alone.
    property Item wifiPasswordOwner: null
    readonly property var wifiPasswordWindow: wifiPasswordOwner?.wifiPasswordWindow ?? null

    // True while any bar-attached menu (dashboard, calendar, control center,
    // ...) is visible.
    readonly property bool barAttachedMenuOpen: {
        if (activeWidget !== "" && isBarWidget(activeWidget))
            return true;

        for (let i = 0; i < activeWidgetsList.length; i++) {
            if (isBarWidget(activeWidgetsList[i]))
                return true;

        }
        return false;
    }

    // True while ANY bar menu is open (attached menus AND focus popups).
    // The bar window registers a plain Escape bind for its lifetime so every
    // menu can be dismissed with the keyboard without stealing focus.
    readonly property bool barMenuOpen: {
        if (activeWidget !== "" && isBarOverlayWidget(activeWidget))
            return true;

        for (let i = 0; i < activeWidgetsList.length; i++) {
            if (isBarOverlayWidget(activeWidgetsList[i]))
                return true;

        }
        return false;
    }

    function isStandaloneWindow(id) {
        return standaloneWindows.indexOf(id) !== -1;
    }

    function trayItemAt(index) {
        if (index < 0)
            return null;

        const items = SystemTray.items;
        if (!items)
            return null;

        if (items.values && index < items.values.length)
            return items.values[index];

        if (index < items.length)
            return items[index];

        return null;
    }

    function isTrayItemValid(item) {
        if (!item)
            return false;

        try {
            return item.id !== undefined;
        } catch (e) {
            return false;
        }
    }

    function isTrayItemPresent(item) {
        if (!isTrayItemValid(item))
            return false;

        const items = SystemTray.items;
        if (!items)
            return false;

        const list = items.values ? items.values : items;
        for (let i = 0; i < list.length; i++) {
            if (list[i] === item)
                return true;

        }
        return false;
    }

    function validateTrayWidgets() {
        let ids = [];
        for (let i = 0; i < activeWidgetsList.length; i++) {
            const id = activeWidgetsList[i];
            if (id && id.startsWith("systemTray_"))
                ids.push(id);

        }
        if (activeWidget && activeWidget.startsWith("systemTray_") && ids.indexOf(activeWidget) === -1)
            ids.push(activeWidget);

        if (ids.length === 0) {
            // Drop a stale pin left by an item that died while its menu was
            // already closed (e.g. another widget replaced it).
            if (activeTrayItemPinned && !isTrayItemPresent(activeTrayItem))
                activeTrayItemPinned = false;

            return ;
        }
        if (activeTrayItemPinned) {
            if (!isTrayItemPresent(activeTrayItem)) {
                for (let i = 0; i < ids.length; i++) closeWidget(ids[i])
            }
            return ;
        }
        for (let i = 0; i < ids.length; i++) {
            const idx = parseInt(ids[i].split("_")[1]);
            if (isNaN(idx) || !trayItemAt(idx))
                closeWidget(ids[i]);

        }
    }

    function trayTitle(item) {
        if (!item)
            return "Menu";

        const title = item.title ? item.title.toString().trim() : "";
        if (title !== "")
            return title;

        const tooltip = item.tooltipTitle ? item.tooltipTitle.toString().trim() : (item.toolTipTitle ? item.toolTipTitle.toString().trim() : "");
        if (tooltip !== "")
            return tooltip;

        const id = item.id ? item.id.toString().trim() : "";
        if (id !== "" && !id.startsWith("org.kde.StatusNotifier")) {
            const clean = id.replace(/_status_icon_\d+$/i, "").replace(/[-_]/g, " ");
            return clean.charAt(0).toUpperCase() + clean.slice(1);
        }
        return "Menu";
    }

    function isWidgetOpen(id) {
        if (!id || isStandaloneWindow(id))
            return false;

        if (activeWidget === id)
            return true;

        return activeWidgetsList.indexOf(id) !== -1;
    }

    function getSlot(widgetId, barStyle) {
        if (isFocusWidget(widgetId))
            return "focus";

        // convex
        if (widgetId === "dashboard")
            return "left";

        if (widgetId === "music" || widgetId === "calendar" || widgetId === "systemUsage")
            return "center";

        // The dedicated wifi/bluetooth menus open the control center sidebar
        // directly on their device list, so they share its right-hand slot.
        if (widgetId === "controlCenter" || widgetId === "wifiMenu" || widgetId === "bluetoothMenu" || widgetId === "notificationsCenter" || widgetId.startsWith("systemTray_"))
            return "right";

        return widgetId;
    }

    function closeWidget(widgetId) {
        if (!widgetId)
            return ;

        if (widgetId.startsWith("systemTray_") || activeWidget === widgetId) {
            activeTrayItem = null;
            activeTrayItemPinned = false;
        }
        let idx = activeWidgetsList.indexOf(widgetId);
        if (idx !== -1) {
            let next = activeWidgetsList.slice();
            next.splice(idx, 1);
            activeWidgetsList = next;
        }
        if (activeWidget === widgetId)
            activeWidget = "";
        if (activeWidgetsList.length === 0 && activeWidget === "")
            _menuScreenName = "";

    }

    function closeAllWidgets() {
        activeTrayItem = null;
        activeTrayItemPinned = false;
        activeWidgetsList = [];
        activeWidget = "";
        barMenuFocusItem = null;
        _menuScreenName = "";
    }

    function openWidgetInternal(widgetId) {
        if (!widgetId || isStandaloneWindow(widgetId))
            return ;

        // Route the menu to the screen the interaction happened on: a click
        // wins over the keyboard focus, otherwise the focused monitor is
        // used. Reassigning the property re-renders the other screens' bars
        // with the menu closed and this one with it open.
        const pointerScreen = MonitorService.takePointerScreen();
        const target = pointerScreen !== "" ? pointerScreen : MonitorService.focusedScreenName;
        const resolved = MonitorService.menuScreenFor(target);
        if (resolved !== "")
            _menuScreenName = resolved;

        // Opening a tray widget by index (IPC/keybind) has no item reference
        // yet. Pin the current item so closing its application also closes
        // the menu instead of showing whichever item takes over the index.
        if (widgetId.startsWith("systemTray_") && !isTrayItemValid(activeTrayItem)) {
            const index = parseInt(widgetId.split("_")[1]);
            const item = isNaN(index) ? null : trayItemAt(index);
            if (item)
                activeTrayItem = item;

        }
        let slot = getSlot(widgetId);
        // Rule 1: Focus widgets close each other, but do NOT close bar widgets
        if (slot === "focus") {
            let next = [];
            for (let i = 0; i < activeWidgetsList.length; i++) {
                let item = activeWidgetsList[i];
                if (isFocusWidget(item))
                    continue;

                next.push(item);
            }
            next.push(widgetId);
            activeWidgetsList = next;
            activeWidget = widgetId;
            return ;
        }
        // Rule 2: Opening a bar widget closes widgets in the same slot, but keeps focus widgets open
        let next = [];
        for (let i = 0; i < activeWidgetsList.length; i++) {
            let item = activeWidgetsList[i];
            if (getSlot(item) === slot)
                continue;

            next.push(item);
        }
        if (next.indexOf(widgetId) === -1)
            next.push(widgetId);

        activeWidgetsList = next;
        activeWidget = widgetId;
    }

    function toggleWidgetInternal(widgetId) {
        if (!widgetId) {
            closeAllWidgets();
            return ;
        }
        if (isStandaloneWindow(widgetId))
            return ;

        if (isWidgetOpen(widgetId))
            closeWidget(widgetId);
        else
            openWidgetInternal(widgetId);
    }

    onActiveTrayItemChanged: {
        if (isTrayItemValid(activeTrayItem))
            activeTrayItemPinned = true;

    }
    onActiveWidgetChanged: {
        if (activeWidget === "") {
            let next = [];
            for (let i = 0; i < activeWidgetsList.length; i++) {
                let item = activeWidgetsList[i];
                if (isFocusWidget(item))
                    next.push(item);

            }
            if (next.length !== activeWidgetsList.length)
                activeWidgetsList = next;

        } else {
            if (activeWidgetsList.indexOf(activeWidget) === -1)
                openWidgetInternal(activeWidget);

        }
    }
    onToggleWidget: (widgetId) => {
        toggleWidgetInternal(widgetId);
    }
    onOpenWidget: (widgetId) => {
        openWidgetInternal(widgetId);
    }

    Connections {
        function onValuesChanged() {
            appState.validateTrayWidgets();
        }

        target: appState.trayItems
    }

}

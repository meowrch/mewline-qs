pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Singleton {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ""
    readonly property string instance: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
    readonly property bool supported: CompositorService.isHyprland && instance !== "" && Hyprland.usingLua
    readonly property string statePath: supported && runtimeDir !== "" ? `${runtimeDir}/hypr/${instance}/mewline-desktop-state` : ""
    readonly property string parkingWorkspace: "special:mewline-minimized"
    readonly property string controller: 'assert(MewlineDesktop, "Hyprland desktop integration not loaded")'
    readonly property bool available: supported && controllerPresent
    readonly property bool modeActive: available && ledgerEnabled
    readonly property bool busy: action.running
    readonly property string activeStableId: {
        if (activeAddress === "")
            return "";
        const active = clients.find(client => root.normalizeAddress(client.address) === root.activeAddress);
        return active && root.isStableId(active.stableId) ? active.stableId : "";
    }
    readonly property ListModel windows: ListModel {}
    property string lastError: ""
    property string ledgerText: ""
    property bool ledgerEnabled: false
    property var parked: ({})
    property bool controllerPresent: false
    property int controllerRevision: 0
    property var clients: []
    property string activeAddress: ""
    property int focusRevision: 0

    function isStableId(value: var): bool {
        return typeof value === "string" && /^[0-9a-f]+$/.test(value);
    }

    function normalizeAddress(value: var): string {
        const address = String(value || "").trim().toLowerCase().replace(/^0x/, "");
        return /^[0-9a-f]+$/.test(address) && !/^0+$/.test(address) ? address : "";
    }

    function readLedger(text: string): void {
        if (text === ledgerText)
            return;
        ledgerText = text;
        const lines = text.split(/\r?\n/);
        const entries = {};
        for (let i = 1; i < lines.length; i++) {
            const match = /^([0-9a-f]+)\t(.+)$/.exec(lines[i]);
            if (match)
                entries[match[1]] = match[2];
        }
        parked = entries;
        ledgerEnabled = lines[0] === "on";
        if (ledgerEnabled)
            refreshClients.restart();
    }

    function refreshModel(): void {
        const desired = new Map();
        if (modeActive) {
            for (const client of clients) {
                if (!client.mapped || !client.workspace || !isStableId(client.stableId))
                    continue;
                const ws = client.workspace;
                const minimized = ws.type === "special" && (ws.name === parkingWorkspace || ws.address === parkingWorkspace) && parked[client.stableId] !== undefined;
                // Hidden normal clients include inactive group tabs/swallowed
                // windows; 'visible' is not a filter (other workspaces count).
                if (!minimized && (ws.type !== "normal" || client.hidden))
                    continue;
                desired.set(client.stableId, {
                    windowId: client.stableId,
                    title: client.title || client.initialTitle || client.class || client.initialClass || "Untitled window",
                    appClass: client.class || client.initialClass || "",
                    minimized: minimized
                });
            }
        }
        // Retain the order and delegates of surviving windows across client
        // snapshots so title changes don't reset hover or the scroll position.
        for (let i = windows.count - 1; i >= 0; i--) {
            const current = windows.get(i);
            const next = desired.get(current.windowId);
            if (next) {
                if (current.title !== next.title || current.appClass !== next.appClass || current.minimized !== next.minimized)
                    windows.set(i, next);
                desired.delete(current.windowId);
            } else {
                windows.remove(i);
            }
        }
        for (const window of desired.values())
            windows.append(window);
    }

    function toggle(): void {
        runAction("toggle()");
    }

    function setEnabled(enabled: bool): void {
        runAction(enabled ? "set_enabled(true)" : "set_enabled(false)");
    }

    function activate(windowId: string): void {
        if (modeActive && isStableId(windowId))
            runAction(`activate("${windowId}")`);
    }

    function runAction(call: string): void {
        if (!supported) {
            reportError("Desktop mode requires Hyprland with Lua configuration.");
            return;
        }
        if (action.running)
            return;
        lastError = "";
        action.command = ["hyprctl", "eval", `local desktop = ${controller}; desktop.${call}`];
        action.running = true;
    }

    function reportError(message: string): void {
        lastError = message;
        console.warn("Desktop mode: " + message);
        OsdService.displayMessage("Desktop mode", message, "warning", false);
    }

    function verifyController(): void {
        // An old on-ledger can survive a config reload with the integration
        // removed. Confirm the controller before exposing dock input or space.
        controllerPresent = false;
        controllerRevision++;
        startControllerCheck();
    }

    function startControllerCheck(): void {
        if (!supported || controllerCheck.running)
            return;
        controllerCheck.revision = controllerRevision;
        controllerCheck.running = true;
    }

    Component.onCompleted: Qt.callLater(verifyController)
    onModeActiveChanged: {
        refreshModel();
        if (modeActive) {
            refreshClients.restart();
            activeWindow.running = true;
        } else {
            clients = [];
            activeAddress = "";
            focusRevision++;
        }
    }
    onParkedChanged: refreshModel()
    onClientsChanged: refreshModel()
    onSupportedChanged: {
        if (!supported)
            readLedger("");
        Qt.callLater(verifyController);
    }

    FileView {
        id: ledger

        path: root.statePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.readLedger(text())
        onLoadFailed: root.readLedger("")
    }

    // Recover from a missing initial file or a watch lost on atomic rename.
    Timer {
        interval: 1200
        repeat: true
        running: root.available
        onTriggered: ledger.reload()
    }

    Timer {
        id: refreshClients

        interval: 60
        onTriggered: {
            if (!root.modeActive)
                return;
            if (clientQuery.running)
                restart();
            else
                clientQuery.running = true;
        }
    }

    Connections {
        target: CompositorService.isHyprland ? Hyprland : null

        function onRawEvent(event) {
            if (!root.supported)
                return;
            if (event.name === "configreloaded") {
                root.lastError = "";
                root.verifyController();
                ledger.reload();
                return;
            }
            if (!root.modeActive)
                return;
            if (event.name === "activewindowv2") {
                root.focusRevision++;
                root.activeAddress = root.normalizeAddress(event.data);
                // Switching a group tab can change which client is hidden.
                refreshClients.restart();
            } else if (["openwindow", "closewindow", "movewindow", "movewindowv2", "windowtitle", "windowtitlev2", "togglegroup", "moveintogroup", "moveoutofgroup", "changegroupactive"].includes(event.name)) {
                refreshClients.restart();
            }
        }
    }

    Process {
        id: controllerCheck

        property int revision: -1
        // Existing sessions can still have the first controller loaded. Only
        // accept that unversioned API alongside its exact stable-ID plugin.
        command: ["hyprctl", "eval", `
            local d = ${root.controller}
            for _,k in ipairs({"toggle", "set_enabled", "activate", "minimize", "maximize", "close"}) do
                assert(type(d[k]) == "function", "Incomplete desktop controller")
            end
            if d.api_version ~= nil then
                assert(d.api_version == 1 and type(d.ready) == "function" and d.ready(), "Incompatible desktop integration")
            else
                for _,p in ipairs(hl.get_loaded_plugins()) do
                    if p.name == "hyprbars" and p.version == "1.0-meowrch" then return end
                end
                error("No compatible titlebar plugin")
            end`]
        onExited: (code, status) => {
            if (revision !== root.controllerRevision) {
                Qt.callLater(root.startControllerCheck);
                return;
            }
            root.controllerPresent = root.supported && status === 0 && code === 0 && checkOutput.text.trim() === "ok";
        }
        stdout: StdioCollector { id: checkOutput }
    }

    Process {
        id: clientQuery

        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.modeActive)
                    return;
                try {
                    const snapshot = JSON.parse(text);
                    root.clients = Array.isArray(snapshot) ? snapshot : [];
                } catch (e) {
                    root.clients = [];
                }
            }
        }
    }

    Process {
        id: activeWindow

        property int revision: -1
        command: ["hyprctl", "-j", "activewindow"]
        onStarted: revision = root.focusRevision
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.modeActive || activeWindow.revision !== root.focusRevision)
                    return;
                try {
                    root.activeAddress = root.normalizeAddress(JSON.parse(text).address);
                } catch (e) {
                    root.activeAddress = "";
                }
            }
        }
    }

    Process {
        id: action

        stdout: StdioCollector { id: actionOutput }
        stderr: StdioCollector { id: actionError }
        onExited: (code, status) => {
            const out = actionOutput.text.trim();
            const err = actionError.text.trim();
            if (status !== 0 || code !== 0 || err !== "" || (out !== "" && out !== "ok")) {
                // Lua's prefix repeats the command source; keep only its diagnostic.
                const detail = (err || out).replace(/^error:\s*\[string .*?\]:\d+:\s*/, "").split("\n")[0];
                if (detail.includes("Hyprland desktop integration not loaded")) {
                    root.controllerPresent = false;
                    root.reportError("Load the optional Mewline desktop controller in your Hyprland Lua configuration.");
                } else {
                    root.reportError(detail || `hyprctl eval failed (exit ${code})`);
                }
            } else if (root.ledgerEnabled && !root.controllerPresent) {
                root.startControllerCheck();
            }
            ledger.reload();
            if (root.modeActive)
                refreshClients.restart();
        }
    }
}

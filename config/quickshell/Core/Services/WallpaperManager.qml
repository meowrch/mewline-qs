import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Services
pragma Singleton

// Wallpaper front end for the shell. Applying, remembering the choice and
// keeping exactly one renderer alive belong to the meowrch-wallpaper CLI:
// it knows about awww/feh, mpvpaper/xwinwrap, linux-wallpaperengine and
// neowall, while this singleton only mirrors its state for the UI.
QtObject {
    id: root

    // Name shown under the active card; for live wallpapers it is the
    // source name, not the generated still frame.
    property string currentWallpaper: ""
    // Path the dynamic theme should read: the photo itself, or the still
    // frame of a live wallpaper.
    property string currentWallpaperPath: ""
    property string currentKind: ""
    property string currentSource: ""
    // Resolution is re-run on every widget open; the manager is the source
    // of truth, so a stale cache file can never win.
    property bool managerAvailable: false
    property string managerBin: ""

    // Backend report for the settings page.
    property var backends: []
    property var availableKinds: []
    property string sessionType: ""

    // Kept for the settings UI: the manager itself reads the same values
    // from ~/.cache/quickshell/settings_prefs.json, but the widgets still
    // read them through this singleton.
    property string transitionType: HyprlandService.wpTransitionType
    property int transitionStep: HyprlandService.wpTransitionStep
    property string transitionPos: HyprlandService.wpTransitionPos
    property int transitionAngle: HyprlandService.wpTransitionAngle
    property string resizeMode: HyprlandService.wpResizeMode
    property string cropGravity: HyprlandService.wpCropGravity
    property bool enableTransitions: HyprlandService.wpEnableTransitions
    property bool autoShuffle: HyprlandService.wpAutoShuffle
    property int shuffleInterval: HyprlandService.wpShuffleInterval

    // ------------------------------------------------------------------
    // Binary lookup
    // ------------------------------------------------------------------
    // Candidate order: XDG bin dir, ~/.local/bin, ~/bin — the same places
    // the installer and a dev checkout use.
    readonly property string lookupScript: "for c in \"$XDG_BIN_HOME/meowrch-wallpaper\" \"$HOME/.local/bin/meowrch-wallpaper\" \"$HOME/bin/meowrch-wallpaper\"; do if [ -x \"$c\" ]; then printf '%s' \"$c\"; exit 0; fi; done; exit 1"

    function refreshManagerAvailability() {
        resolveProc.running = false;
        resolveProc.running = true;
    }

    // ------------------------------------------------------------------
    // State
    // ------------------------------------------------------------------
    function refreshState() {
        if (!root.managerAvailable)
            return ;

        stateLoader.running = false;
        stateLoader.running = true;
    }

    function absorbState(payload) {
        if (!payload)
            return ;

        try {
            let state = JSON.parse(payload);
            root.currentKind = state.kind || "";
            root.currentSource = state.source || "";
            root.currentWallpaperPath = state.poster || state.source || "";
            // Cards compare by file name; the state keeps full paths.
            let source = root.currentSource;
            if (source) {
                let parts = source.replace(/\/+$/, "").split("/");
                root.currentWallpaper = parts[parts.length - 1];
            } else {
                root.currentWallpaper = "";
            }
        } catch (error) {
            root.currentKind = "";
            root.currentSource = "";
        }
    }

    // ------------------------------------------------------------------
    // Applying
    // ------------------------------------------------------------------
    function applyWallpaperWithSync(wallpaperName, rawPath, kind) {
        if (!rawPath)
            return ;

        // The path is resolved asynchronously at startup; an apply before
        // that would spawn a process with an empty command.
        if (root.managerBin === "") {
            root.refreshManagerAvailability();
            return ;
        }

        // The manager detects the kind from the path when it is omitted, so
        // old call sites that only pass a file name keep working.
        let command = [root.managerBin, "apply", "--json"];
        if (kind)
            command.push("--kind", kind);
        command.push(rawPath);

        applyProc.command = command;
        applyProc.running = false;
        applyProc.running = true;
    }

    function applyWallpaperInstant(rawPath) {
        applyWallpaperWithSync("", rawPath, "");
    }

    function applyWallpaper(rawPath) {
        applyWallpaperWithSync("", rawPath, "");
    }

    function reapplyCurrentWallpaper() {
        if (!root.currentSource)
            return ;

        applyWallpaperWithSync("", root.currentSource, root.currentKind);
    }

    function stopLiveWallpaper() {
        stopProc.running = false;
        stopProc.running = true;
    }

    function shuffle(kind) {
        if (!root.managerAvailable)
            return ;

        let command = [root.managerBin, "random", "--json"];
        let targetKind = kind || root.currentKind;
        if (targetKind)
            command.push("--kind", targetKind);

        randomProc.command = command;
        randomProc.running = false;
        randomProc.running = true;
    }

    // ------------------------------------------------------------------
    // Backend report for the settings page
    // ------------------------------------------------------------------
    function refreshBackends() {
        if (!root.managerAvailable)
            return ;

        doctorProc.running = false;
        doctorProc.running = true;
    }

    Component.onCompleted: {
        refreshManagerAvailability();
    }

    // ------------------------------------------------------------------
    // Processes and timers
    // ------------------------------------------------------------------
    property Process resolveProc: Process {
        command: ["sh", "-c", root.lookupScript]

        stdout: StdioCollector {
            id: resolveOutput

            onStreamFinished: {
                let found = resolveOutput.text.trim();
                if (found === "")
                    return ;

                root.managerBin = found;
                root.managerAvailable = true;
                root.refreshState();
                root.refreshBackends();
            }

        }

        onExited: (code) => {
            if (code !== 0) {
                root.managerAvailable = false;
                // The manager may appear later (install, first run).
                retryTimer.restart();
            }
        }

    }

    property Timer retryTimer: Timer {
        interval: 10000
        repeat: false
        onTriggered: root.refreshManagerAvailability()
    }

    property Process stateLoader: Process {
        command: [root.managerBin, "current", "--json"]

        stdout: StdioCollector {
            id: stateOutput

            onStreamFinished: root.absorbState(stateOutput.text)
        }

    }

    property Process applyProc: Process {
        stderr: StdioCollector {
            id: applyError
        }

        onExited: (code) => {
            if (code === 0)
                root.refreshState();
            else if (applyError.text)
                console.warn("meowrch-wallpaper apply failed:", applyError.text.trim());

        }

    }

    property Process randomProc: Process {
        onExited: (code) => {
            if (code === 0)
                root.refreshState();

        }

    }

    property Process stopProc: Process {
        command: [root.managerBin, "stop", "--json"]

        onExited: (code) => {
            if (code === 0)
                root.refreshState();

        }

    }

    property Process doctorProc: Process {
        command: [root.managerBin, "doctor", "--json"]

        stdout: StdioCollector {
            id: doctorOutput

            onStreamFinished: {
                try {
                    let report = JSON.parse(doctorOutput.text);
                    root.backends = report.backends || [];
                    root.availableKinds = report.kinds || [];
                    root.sessionType = report.session || "";
                } catch (error) {
                }
            }

        }

    }

    // Auto-shuffle follows the active kind: a shader slideshow stays on
    // shaders, a photo folder on photos.
    property Timer shuffleTimer: Timer {
        interval: root.shuffleInterval * 60000
        running: root.autoShuffle && root.managerAvailable
        repeat: true
        onTriggered: root.shuffle()
    }

}

# Desktop Mode on standalone Hyprland

Desktop Mode adds title bars and a window dock to Mewline. It starts off: adding the controller or loading the plugin does **not** switch your windows to floating. Meowrch dotfiles are not required.

## 1. Select a matching shell and plugin

Use a `mewline-qs` package that contains `/usr/share/mewline-qs/hyprland/desktop-mode.lua` and `mewline-hyprbars`. Desktop Mode currently supports the **clean Hyprland 0.57.2 ABI with Lua configuration**. It does not work on legacy `hyprland.conf`, niri or bspwm. Ordinary Mewline does not need the plugin.

For a checkout instead, set `MEWLINE_QS_DIR` to the **absolute path of its `config/quickshell` directory** (not the repository root). For example, from the checkout root in a POSIX shell:

```sh
export MEWLINE_QS_DIR="$PWD/config/quickshell"
```

Use the same value in the environment that starts Hyprland and any separate Mewline launcher. An export in a terminal after login does **not** change the compositor’s environment. Leave the variable unset to use the packaged files. Keep `quickshell/` and `hyprland/` together; copying just the QML is not sufficient.

As your desktop user, **without sudo**, run:

```sh
qs_dir=${MEWLINE_QS_DIR:-/usr/share/mewline-qs/quickshell}
helper="$qs_dir/../hyprland/mewline-hyprbars"
"$helper" build
```

`build` fetches the pinned Hyprbars source, patches it, and stages the compiled plugin and manifest under `${XDG_CACHE_HOME:-$HOME/.cache}/meowrch/hyprbars`. It does not load anything. You need Python, Git, Make, a C++ compiler (`gcc` on Arch), `pkg-config` (`pkgconf`), and the Lua and matching Hyprland development headers. A stock Hyprbars plugin is not a substitute: the patched title-bar actions identify the clicked window by its stable ID. Do not autoload stock Hyprbars alongside it.

## 2. Wire it into your Lua config

Add this to your `hyprland.lua`. If you already start Mewline elsewhere, **omit the `quickshell -p` line** and point your existing launcher at the same directory.

```lua
local qs = os.getenv("MEWLINE_QS_DIR")
if not qs or qs == "" then qs = "/usr/share/mewline-qs/quickshell" end
dofile(qs .. "/../hyprland/desktop-mode.lua")

hl.on("hyprland.start", function()
    hl.exec_cmd([["${MEWLINE_QS_DIR:-/usr/share/mewline-qs/quickshell}/../hyprland/mewline-hyprbars" load --if-present]])
    hl.exec_cmd([[quickshell -p "${MEWLINE_QS_DIR:-/usr/share/mewline-qs/quickshell}"]])
end)
hl.bind("SUPER + F11", hl.dsp.global("mewline:desktop-mode")) -- optional
```

Log in again, or run `hyprctl reload` and `"$helper" load` in the current matching session, starting Mewline yourself if needed. The start hook runs on login, not on reload. Press **Super+F11**, click **Desktop** in the bar, or run `qs -p "$qs_dir" ipc call desktop toggle`. Use the title bar to drag, minimize, maximize or close a window; click its dock icon to focus or restore it.

## Updates and removal

- An existing `1.0-meowrch` build on the matching ABI still supports basic Desktop Mode. For title-bar edge snapping (release at the left/right edge for half width or the top edge to maximize), use `1.1-mewline`. After stable-ID or edge snapping patch changes, run `"$helper" build` again **even if the Hyprland version is unchanged**, then log in again. Rebuilding on disk does not replace a plugin already loaded into the compositor.
- If a Hyprland upgrade changes the ABI, the helper refuses to build/load the old plugin. Leave Desktop Mode off until a compatible helper is available; do not force-load a `.so` or change system packages just to enable it.
- Before removing the controller, switch back to tiling. If Mewline is not running, use `hyprctl eval 'MewlineDesktop.set_enabled(false)'`. This restores minimized windows to their workspaces and retiles windows floated by the mode, not the original split tree. Remove the Lua integration and its plugin start hook, then log in again.

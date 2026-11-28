-- Run: lua tests/desktop-mode/snap-controller-geometry.lua (no compositor required).
local root = assert(arg[0]:match("^(.*)tests/desktop%-mode/"))
local journal = os.tmpname()
local getenv, open, rename = os.getenv, io.open, os.rename
os.getenv = function(k)
    if k == "XDG_RUNTIME_DIR" then return "/mock" end
    if k == "HYPRLAND_INSTANCE_SIGNATURE" then return "instance" end
    return getenv(k)
end
local function filename(path)
    if path == "/mock/hypr/instance/mewline-desktop-state" then return journal end
    if path == "/mock/hypr/instance/mewline-desktop-state.tmp" then return journal .. ".tmp" end
    return path
end
io.open = function(path, mode) return open(filename(path), mode) end
os.rename = function(a, b) return rename(filename(a), filename(b)) end

local primary = { id=0, x=0, y=0, mode={width=800, height=600}, reserved={left=0,top=0,right=0,bottom=0} }
-- A rotated, fractionally scaled destination to the left of the origin, with asymmetric reserves.
local other = { id=1, x=-671, y=-30, width=574, height=839, scale=1.25, transform=1,
    mode={width=671,height=459}, reserved={left=4,top=32,right=6,bottom=7} }
local w = {stable_id="ab", mapped=true, floating=true, workspace={}, monitor=primary, fullscreen=0,
    at={x=70,y=80}, size={x=150,y=100}}
local plugins, fullscreen_sets = {}, 0
local function action(f) return function(args) return function() f(args) end end end
hl = {
    get_loaded_plugins=function() return plugins end, get_monitors=function() return {primary,other} end,
    get_window=function(id) if id=="stableid:ab" then return w end end, get_windows=function() return {w} end,
    config=function() end, get_config=function() return false end, on=function() end,
    plugin={hyprbars={add_button=function() end}}, dispatch=function(f) f() end,
    dsp={window={
        resize=action(function(a) assert(a.window==w); w.size={x=a.x,y=a.y} end),
        move=action(function(a) assert(a.window==w); if a.monitor then w.monitor=a.monitor else w.at={x=a.x,y=a.y} end end),
        fullscreen=action(function(a) assert(a.window==w); w.fullscreen=a.action=="set" and 1 or 0; if w.fullscreen==1 then fullscreen_sets=fullscreen_sets+1 end end),
    }},
}
local function geometry(x,y,width,height)
    assert(w.at.x==x and w.at.y==y and w.size.x==width and w.size.y==height)
end
local function test()
    local m = dofile(root .. "config/hyprland/desktop-mode.lua")
    assert(m.api_version==1 and not m.ready() and not m.snap_ready())
    plugins={{name="hyprbars",version="1.0-meowrch"}}
    assert(m.ready() and not m.snap_ready()); m.set_enabled(true)
    local function release(x,y) m.snap("ab",x,y,3,31,3,3,-390,120,150,100) end
    release(-1,100); geometry(70,80,150,100) -- legacy must not pretend to snap
    plugins[1].version="1.1-mewline"; assert(m.ready() and m.snap_ready())
    release(-300,100); geometry(70,80,150,100) -- interior
    release(-1,100); assert(w.monitor==other); geometry(-334,33,325,386) -- odd half, destination not window monitor
    release(-670,100); geometry(-664,33,324,386)
    release(-300,-29); release(-300,-29); assert(w.fullscreen==1 and fullscreen_sets==1)
    m = dofile(root .. "config/hyprland/desktop-mode.lua") -- new VM reads geometry from journal
    m.set_enabled(false); assert(w.floating and w.fullscreen==0); geometry(-390,120,150,100)
    plugins[2]={name="hyprbars",version="1.0-meowrch"}; assert(not m.ready() and not m.snap_ready())
end
local ok, why = pcall(test)
os.getenv, io.open, os.rename = getenv, open, rename
os.remove(journal); os.remove(journal .. ".tmp"); assert(ok, why)
print("snap-controller-geometry: ok")

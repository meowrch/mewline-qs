local mode = { api_version = 1 }
local parking = "special:mewline-minimized"
local signature = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
local runtime = os.getenv("XDG_RUNTIME_DIR")
local journal = runtime and signature and (runtime .. "/hypr/" .. signature .. "/mewline-desktop-state")
local active, owned, parked, maximized = false, {}, {}, {}
local before_snap = {}
local previous_resize
local configured = false
local changing = false

local function save()
    assert(journal, "Desktop mode requires a Hyprland runtime directory")
    local file, reason = io.open(journal .. ".tmp", "w")
    assert(file, reason)
    local lines = { active and "on\n" or "off\n" }
    if previous_resize ~= nil then
        lines[#lines + 1] = "resize\t" .. (previous_resize and "1" or "0") .. "\n"
    end
    for id in pairs(owned) do
        lines[#lines + 1] = "float\t" .. id .. "\n"
    end
    for id in pairs(maximized) do
        lines[#lines + 1] = "maximized\t" .. id .. "\n"
    end
    for id, box in pairs(before_snap) do
        lines[#lines + 1] = "snap\t" .. id .. "\t" .. table.concat(box, "\t") .. "\n"
    end
    for id, workspace in pairs(parked) do
        lines[#lines + 1] = id .. "\t" .. workspace .. "\n"
    end
    local written, write_error = file:write(table.concat(lines))
    local closed, close_error = file:close()
    assert(written, write_error)
    assert(closed, close_error)
    assert(os.rename(journal .. ".tmp", journal))
end

local function read()
    local file = journal and io.open(journal, "r")
    if not file then
        return
    end
    active = file:read("*l") == "on"
    for line in file:lines() do
        local key, value = line:match("^([^\t]+)\t(.+)$")
        if key == "resize" then
            previous_resize = value == "1"
        elseif key == "float" and value:match("^[0-9a-f]+$") then
            owned[value] = true
        elseif key == "maximized" and value:match("^[0-9a-f]+$") then
            maximized[value] = true
        elseif key == "snap" then
            local id, x, y, w, h = value:match("^([0-9a-f]+)\t(-?%d+)\t(-?%d+)\t(%d+)\t(%d+)$")
            if id then before_snap[id] = { tonumber(x), tonumber(y), tonumber(w), tonumber(h) } end
        elseif key and key:match("^[0-9a-f]+$") and not value:match("^special:") then
            parked[key] = value
        end
    end
    file:close()
end

local function bars_version()
    local version
    for _, plugin in ipairs(hl.get_loaded_plugins()) do
        if plugin.name == "hyprbars" then
            if version then return nil end -- ambiguous collision
            version = plugin.version
        end
    end
    return version
end

local function plugin_ready()
    local version = bars_version()
    return version == "1.1-mewline" or version == "1.0-meowrch"
end

mode.ready = plugin_ready
function mode.snap_ready()
    return bars_version() == "1.1-mewline"
end

local function set_bars(enabled)
    if plugin_ready() then
        hl.config({ plugin = { hyprbars = { enabled = enabled } } })
    end
end

local function configure_bars()
    if configured or not plugin_ready() then
        return
    end
    local function command(action)
        -- The patched plugin substitutes the stable ID of the clicked window.
        return [[hyprctl eval 'MewlineDesktop.]] .. action .. [[("{window_id}")']]
    end
    hl.config({ plugin = { hyprbars = {
        enabled = active,
        bar_height = 28,
        bar_text_size = 11,
        bar_text_align = "left",
        bar_part_of_window = true,
        bar_precedence_over_border = true,
        on_double_click = command("maximize"),
    } } })
    for _, button in ipairs({
        { "close", "×", "rgb(e78284)" },
        { "maximize", "□", "rgb(a6d189)" },
        { "minimize", "−", "rgb(e5c890)" },
    }) do
        hl.plugin.hyprbars.add_button({
            bg_color = button[3], fg_color = "rgb(242437)", size = 16,
            icon = button[2], action = command(button[1]),
        })
    end
    configured = true
end

local function window_for(id)
    if type(id) ~= "string" or not id:match("^[0-9a-f]+$") then
        return nil
    end
    return hl.get_window("stableid:" .. id)
end

local function regular(window)
    return window and window.mapped and not window.hidden and window.workspace
        and not window.workspace.special and not window.pinned
        and not window.group and (window.fullscreen or 0) == 0
end

-- On the pinned ABI monitor.mode is m_size (transformed, scaled logical units).
-- monitor.width/height and monitor.size are the untransformed pixel mode.
local function work_area(monitor)
    local inset, size = monitor.reserved, monitor.mode
    return monitor.x + inset.left, monitor.y + inset.top,
        size.width - inset.left - inset.right, size.height - inset.top - inset.bottom
end

local function set_box(window, x, y, w, h)
    hl.dispatch(hl.dsp.window.resize({ window = window, x = w, y = h }))
    hl.dispatch(hl.dsp.window.move({ window = window, x = x, y = y }))
    -- Floating resize is centered. Rounding opposite ends across coordinate zero
    -- can add one pixel; apply the remaining delta at the final position.
    if window.size.x ~= w or window.size.y ~= h then
        hl.dispatch(hl.dsp.window.resize({ window = window, x = w, y = h }))
        hl.dispatch(hl.dsp.window.move({ window = window, x = x, y = y }))
    end
end

local function fit_window(window)
    local monitor = window.monitor
    if not monitor then
        return
    end
    local inset = monitor.reserved
    local x = monitor.x + inset.left + 12
    local y = monitor.y + inset.top + 40
    local width = monitor.mode.width - inset.left - inset.right - 24
    local height = monitor.mode.height - inset.top - math.max(64, inset.bottom) - 52
    if width <= 0 or height <= 0 then
        return
    end
    local w = math.min(window.size.x, math.floor(width * 0.9))
    local h = math.min(window.size.y, math.floor(height * 0.9))
    if w < window.size.x or h < window.size.y then
        hl.dispatch(hl.dsp.window.resize({ window = window, x = w, y = h }))
    end
    local wx = math.floor(math.max(x, math.min(window.at.x, x + width - w)))
    local wy = math.floor(math.max(y, math.min(window.at.y, y + height - h)))
    hl.dispatch(hl.dsp.window.move({ window = window, x = wx, y = wy }))
end

local function float_window(window)
    if regular(window) and not window.floating then
        local id = window.stable_id
        owned[id] = true
        save()
        hl.dispatch(hl.dsp.window.float({ window = window, action = "enable" }))
        if window.floating then
            fit_window(window)
        else
            owned[id] = nil
            save()
        end
    end
end

local function restore(window, id)
    if not parked[id] then
        return
    end
    if window and window.workspace and window.workspace.addressable_name == parking then
        hl.dispatch(hl.dsp.window.move({ window = window, workspace = parked[id], follow = false }))
        assert(window.workspace and window.workspace.addressable_name ~= parking, "Could not restore window " .. id)
    end
    parked[id] = nil
    save()
end

local function unmaximize(window)
    if window and window.fullscreen == 1 then
        hl.dispatch(hl.dsp.window.fullscreen({ window = window, mode = "maximized", action = "unset" }))
    end
end

local function apply_mode(enabled)
    if enabled then
        assert(plugin_ready(), "Install the compatible Meowrch Hyprbars build to use Desktop Mode")
        configure_bars()
        if previous_resize == nil then
            previous_resize = hl.get_config("general.resize_on_border") == true
        end
        active = true
        save()
        hl.config({ general = { resize_on_border = true } })
        set_bars(true)
        for _, window in ipairs(hl.get_windows()) do
            float_window(window)
        end
    else
        for id in pairs(maximized) do
            unmaximize(window_for(id))
            maximized[id] = nil
        end
        for id in pairs(parked) do
            restore(window_for(id), id)
        end
        for id, box in pairs(before_snap) do
            local window = window_for(id)
            if regular(window) and window.floating and not owned[id] and window.monitor then
                -- Keep the pre-drag size/position when possible; a monitor may have disappeared.
                local x, y, w, h = work_area(window.monitor)
                local width, height = math.min(box[3], w), math.min(box[4], h)
                if width > 0 and height > 0 then
                    set_box(window, math.max(x, math.min(box[1], x + w - width)),
                        math.max(y, math.min(box[2], y + h - height)), width, height)
                end
            end
            before_snap[id] = nil
        end
        for id in pairs(owned) do
            local window = window_for(id)
            if regular(window) and window.floating then
                hl.dispatch(hl.dsp.window.float({ window = window, action = "disable" }))
                assert(not window.floating, "Could not return window " .. id .. " to tiling")
            end
            owned[id] = nil
        end
        set_bars(false)
        if previous_resize ~= nil then
            hl.config({ general = { resize_on_border = previous_resize } })
            previous_resize = nil
        end
        active = false
        save()
    end
end

function mode.set_enabled(enabled)
    if changing or (enabled == active and (enabled or not next(parked))) then
        return
    end
    changing = true
    local ok, reason = pcall(apply_mode, enabled)
    changing = false
    if not ok then
        error(reason, 0)
    end
end

function mode.toggle()
    mode.set_enabled(not active)
end

function mode.activate(id)
    if not active then
        return
    end
    local window = window_for(id)
    if window then
        restore(window, id)
        hl.dispatch(hl.dsp.focus({ window = window }))
        if window.floating then
            hl.dispatch(hl.dsp.window.alter_zorder({ window = window, mode = "top" }))
        end
    end
end

function mode.minimize(id)
    local window = window_for(id)
    if active and window and window.fullscreen == 1 and window.floating then
        unmaximize(window)
        maximized[id] = nil
    end
    if not active or not regular(window) then
        return
    end
    parked[id] = window.workspace.addressable_name
    save()
    hl.dispatch(hl.dsp.window.move({ window = window, workspace = parking, follow = false }))
    if not window.workspace or window.workspace.addressable_name ~= parking then
        parked[id] = nil
        save()
        error("Could not minimize window " .. id, 0)
    end
end

local function maximize(window, id)
    if (window.fullscreen or 0) ~= 0 then return end
    maximized[id] = true
    save()
    hl.dispatch(hl.dsp.window.fullscreen({ window = window, mode = "maximized", action = "set" }))
    if window.fullscreen ~= 1 then
        maximized[id] = nil
        save()
    end
end

function mode.maximize(id)
    local window = window_for(id)
    if active and window and window.floating and window.workspace and not window.workspace.special and not window.pinned then
        if window.fullscreen == 1 then
            unmaximize(window)
            maximized[id] = nil
            save()
        else
            maximize(window, id)
        end
    end
end

-- Called only at the end of a titlebar move. All coordinates are global/logical;
-- frame insets and the pre-drag client box come from the same window, not focus.
function mode.snap(id, px, py, left, top, right, bottom, old_x, old_y, old_w, old_h)
    if not active or not mode.snap_ready() then return end
    local window = window_for(id)
    if not regular(window) or not window.floating then return end
    for _, monitor in ipairs(hl.get_monitors()) do
        local size = monitor.mode
        if px >= monitor.x and px < monitor.x + size.width and py >= monitor.y and py < monitor.y + size.height then
            local x, y, w, h = work_area(monitor)
            local edge = 12
            local at_top = py < y + edge
            local at_left, at_right = px < x + edge, px >= x + w - edge
            if not (at_top or at_left or at_right) then return end
            local half = math.floor(w / 2)
            local width = (at_left and half or w - half) - left - right
            local height = h - top - bottom
            if not at_top and (width < 1 or height < 1) then return end
            if not owned[id] and not before_snap[id] then
                before_snap[id] = { math.floor(old_x), math.floor(old_y), math.floor(old_w), math.floor(old_h) }
                save()
            end
            if window.monitor.id ~= monitor.id then
                hl.dispatch(hl.dsp.window.move({ window = window, monitor = monitor, follow = false }))
                if not window.monitor or window.monitor.id ~= monitor.id then return end
            end
            if at_top then
                maximize(window, id) -- set, never toggle
            else
                set_box(window, x + (at_left and 0 or half) + left, y + top, width, height)
            end
            return
        end
    end
end

function mode.close(id)
    local window = window_for(id)
    if active and window and window.workspace and not window.workspace.special and not window.pinned then
        hl.dispatch(hl.dsp.window.close({ window = window }))
    end
end

read()
MewlineDesktop = mode
configure_bars()

-- Keep the journal independent of Quickshell and of the config Lua VM.
-- If the plugin disappears, return the windows before turning off the dock.
hl.on("config.reloaded", function()
    configure_bars()
    if active then
        if plugin_ready() then
            hl.config({ general = { resize_on_border = true } })
        else
            mode.set_enabled(false)
        end
    end
end)
hl.on("window.open", function(window)
    if active and plugin_ready() then
        float_window(window)
    end
end)
hl.on("window.close", function(window)
    local id = window and window.stable_id
    if id and (owned[id] or parked[id] or maximized[id] or before_snap[id]) then
        owned[id], parked[id], maximized[id], before_snap[id] = nil, nil, nil, nil
        save()
    end
end)
hl.on("window.update_state", function(window, changes)
    local id = window and window.stable_id
    if not changing and id and owned[id] and changes.float == false then
        owned[id] = nil
        save()
    end
end)
hl.on("window.move_to_workspace", function(window)
    local id = window and window.stable_id
    if id and parked[id] and window.workspace and window.workspace.addressable_name ~= parking then
        parked[id] = nil
        save()
    end
end)

return mode

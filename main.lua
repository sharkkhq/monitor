-- Monitor.app (System Monitor) controller (Kahlua Lua 5.5)
-- Combines elementary OS Monitor's clean Pantheon layout with Windows Task Manager-grade
-- live scrolling resource graphs and deep Ruby kernel / hardware telemetry.
-- Strict Honesty Invariant: 100% live kernel/hardware telemetry, ZERO fabricated metrics.
-- Uses strictly Kahlua's freestanding stdlib subset and Milotic host bindings.
-- Compiler-safe architecture: 3 top-level locals (C, S, F) -> <= 3 upvalues per function.

local C = {
    TAB_PAGES = { "view-processes", "view-resources" },
    RES_PAGES = { "res-cpu", "res-mem", "res-storage", "res-net", "res-display" },
    RES_NAV_IDS = { "res-nav-cpu", "res-nav-mem", "res-nav-storage", "res-nav-net", "res-nav-display" },
    PREFERRED_ROOTS = { "/Applications", "/Home", "/Settings", "/System" },

    HIST_LEN = 60,
    MAX_CORES_UI = 8,
    DEFAULT_VOLUME_BLOCKS = 4096, -- 16 MiB default GeodeFS (GFS) volume (4 KiB blocks)
    GFS_HEADER_BLOCKS = 4,        -- Superblock 0, Superblock 1, RootBlock, AllocBlock
    MAX_SCAN_DIRS_INIT = 8,       -- Lightweight startup scan to stay well under KAHLUA_INIT_FUEL
    MAX_SCAN_DIRS_FULL = 64,      -- Full scan when Storage tab is opened or Rescan is triggered
    MOD_CTRL = 4,

    SORT_COLS = {
        { key = "name",    id = "sort-name",    lbl = "sort-lbl-name",    ico = "sort-ico-name"    },
        { key = "pid",     id = "sort-pid",     lbl = "sort-lbl-pid",     ico = "sort-ico-pid"     },
        { key = "cpu",     id = "sort-cpu",     lbl = "sort-lbl-cpu",     ico = "sort-ico-cpu"     },
        { key = "mem",     id = "sort-mem",     lbl = "sort-lbl-mem",     ico = "sort-ico-mem"     },
        { key = "threads", id = "sort-threads", lbl = "sort-lbl-threads", ico = "sort-ico-threads" },
        { key = "state",   id = "sort-state",   lbl = "sort-lbl-state",   ico = "sort-ico-state"   },
    },

    SPEED_OPTIONS = {
        { id = "speed_fast",   ms = 500,  label = "Fast (0.5s)", menu_label = "Update Speed: Fast (0.5s)"   },
        { id = "speed_normal", ms = 1000, label = "Normal (1s)", menu_label = "Update Speed: Normal (1s)"   },
        { id = "speed_slow",   ms = 2000, label = "Slow (2s)",   menu_label = "Update Speed: Slow (2s)"     },
        { id = "speed_low",    ms = 5000, label = "Low (5s)",    menu_label = "Update Speed: Low (5s)"      },
    },

    PREFS_PATH = "/Settings/Monitor/config.toml",
    SPEED_CHOICE_LABELS = { "0.5s", "1s", "2s", "5s" },
    SPEED_CHOICE_MS = { 500, 1000, 2000, 5000 },

    RATE_TIERS = {
        { bps = 65536,      label = "64 KB/s"  },
        { bps = 262144,     label = "256 KB/s" },
        { bps = 1048576,    label = "1 MB/s"   },
        { bps = 4194304,    label = "4 MB/s"   },
        { bps = 16777216,   label = "16 MB/s"  },
        { bps = 67108864,   label = "64 MB/s"  },
        { bps = 268435456,  label = "256 MB/s" },
        { bps = 1073741824, label = "1 GB/s"   },
    },

    BASE_CAPABILITIES = {
        { slot = "Slot 3 · H_APP_WINDOW", tag = "IPC" },
        { slot = "Slot 4 · H_APP_FONTS",  tag = "RO"  },
        { slot = "Slot 5 · H_APP_ICONS",  tag = "RO"  },
        { slot = "Slot 6 · H_APP_BUNDLE", tag = "RO"  },
    },

    PERM_LABELS = {
        ["storage_folder"]   = "Access files",
        ["system_settings"]  = "Change system settings",
        ["system_telemetry"] = "View system activity",
        ["console_stream"]   = "Terminal access",
        ["shell_control"]    = "Desktop control",
    },

    KNOWN_APPS = {
        ["calculator.app"] = {
            bundle_name = "Calculator.app",
            aliases = { "calculator", "calc" },
            display_name = "Calculator",
            runtime_label = "Kahlua",
            icon = "accessories-calculator",
            extra_caps = {},
        },
        ["code.app"] = {
            bundle_name = "Code.app",
            aliases = { "code" },
            display_name = "Code",
            runtime_label = "Native",
            icon = "accessories-text-editor",
            extra_caps = { "storage_folder" },
        },
        ["files.app"] = {
            bundle_name = "Files.app",
            aliases = { "files" },
            display_name = "Files",
            runtime_label = "Kahlua",
            icon = "system-file-manager",
            extra_caps = { "storage_folder", "system_settings" },
        },
        ["imageviewer.app"] = {
            bundle_name = "ImageViewer.app",
            aliases = { "imageviewer", "viewer" },
            display_name = "Image Viewer",
            runtime_label = "Kahlua",
            icon = "multimedia-photo-viewer",
            extra_caps = { "storage_folder" },
        },
        ["monitor.app"] = {
            bundle_name = "Monitor.app",
            aliases = { "monitor", "system monitor" },
            display_name = "System Monitor",
            runtime_label = "Kahlua",
            icon = "utilities-system-monitor",
            extra_caps = { "system_settings", "storage_folder", "system_telemetry" },
        },
        ["onboarding.app"] = {
            bundle_name = "Onboarding.app",
            aliases = { "onboarding", "welcome" },
            display_name = "Welcome",
            runtime_label = "Kahlua",
            icon = "preferences-desktop",
            extra_caps = { "system_settings" },
        },
        ["settings.app"] = {
            bundle_name = "Settings.app",
            aliases = { "settings", "klink" },
            display_name = "Settings",
            runtime_label = "Kahlua",
            icon = "preferences-system",
            extra_caps = { "system_settings", "storage_folder" },
        },
        ["showcase.app"] = {
            bundle_name = "Showcase.app",
            aliases = { "showcase" },
            display_name = "Showcase",
            runtime_label = "Kahlua",
            icon = "applications-development",
            extra_caps = {},
        },
        ["terminal.app"] = {
            bundle_name = "Terminal.app",
            aliases = { "terminal" },
            display_name = "Terminal",
            runtime_label = "Native",
            icon = "utilities-terminal",
            extra_caps = { "console_stream" },
        },
    },
}

-- ============================================================================
-- Mutable Controller State (Single Top-Level Table)
-- ============================================================================

local S = {
    active_tab = 0,         -- 0 = Processes, 1 = Resources
    active_res = 1,         -- 1=CPU, 2=Memory, 3=Storage, 4=Network, 5=Display
    cpu_mode = 0,           -- 0 = Overall, 1 = Logical Cores
    inspector_open = true,
    show_tech = false,
    is_dark = false,
    paused = false,
    sample_ms = 1000,
    tick = 0,
    prefs_loaded = false,
    pref_items = {},
    menu_ready = false,

    sort_col = "cpu",       -- "name" | "pid" | "cpu" | "mem" | "threads" | "state"
    sort_asc = false,
    search_query = "",

    app_by_alias = {},      -- lowercase alias -> app bundle metadata
    procs = {},             -- enriched live kernel processes
    visible_procs = {},     -- filtered + sorted view
    rendered_pids = {},     -- ordered PIDs currently in DOM
    row_id_to_index = {},
    index_to_row_id = {},
    selected_pid = nil,
    context_menu_pid = nil,
    last_insp_caps_pid = nil,
    telemetry_available = true,
    cores_note_added = false,
    gfs_full_scanned = false,

    prev_telem = nil,
    last_telem = nil,
    prev_procs = {},        -- pid -> previous cpu_ns
    proc_hist = {},         -- pid -> 60-element permille array
    proc_last_cpu_pm = {},  -- pid -> last permille

    hw = {
        cores = 1,
        ram_mib = 256,
        arch = "x86_64",
        version = "0.1.0",
        summary = "Ruby OS 0.1.0",
        scale_q16 = 65536,
        theme = 0,
        accent = 0,
        display_w = 0,
        display_h = 0,
        display_hz = 0,
        display_mm_w = 0,
        display_mm_h = 0,
        display_ppi = 0,
        display_has_edid = false,
        display_name = "Primary Display",
    },

    gfs = {
        files = 0,
        dirs = 0,
        used_bytes = 0,
        used_blocks = 0,
        free_blocks = 4096,
        cap_blocks = 4096,
        block_bytes = 4096,
        pct_str = "0.0%",
        scanned_any = false,
    },

    rates = {
        cpu_pm = 0,
        idle_pm = 1000,
        core_pm = {},
        core_sw_s = {},
        core_sys_s = {},
        core_irq_s = {},
        ctx_s = 0,
        sys_s = 0,
        irq_s = 0,
        disk_r_bps = 0,
        disk_w_bps = 0,
        net_rx_bps = 0,
        net_tx_bps = 0,
        mem_used_pm = 0,
        mem_user_pm = 0,
    },

    hist = {
        zero = nil,
        cpu = nil,
        mem_used = nil,
        mem_user = nil,
        disk_r = nil,
        disk_w = nil,
        net_rx = nil,
        net_tx = nil,
        disp = nil,
    },
    core_hist = {},
}

-- ============================================================================
-- Internal Helper Namespace (Single Top-Level Table)
-- ============================================================================

local F = {}

-- ----------------------------------------------------------------------------
-- Pure Kahlua Utility & Formatting Helpers
-- ----------------------------------------------------------------------------

function F.make_zero_hist()
    local arr = {}
    for i = 1, C.HIST_LEN do
        arr[i] = 0
    end
    return arr
end

function F.push_hist(arr, val)
    for i = 1, C.HIST_LEN - 1 do
        arr[i] = arr[i + 1]
    end
    arr[C.HIST_LEN] = val
end

function F.init_histories()
    S.hist.zero = F.make_zero_hist()
    S.hist.cpu = F.make_zero_hist()
    S.hist.mem_used = F.make_zero_hist()
    S.hist.mem_user = F.make_zero_hist()
    S.hist.disk_r = F.make_zero_hist()
    S.hist.disk_w = F.make_zero_hist()
    S.hist.net_rx = F.make_zero_hist()
    S.hist.net_tx = F.make_zero_hist()
    S.hist.disp = F.make_zero_hist()
    S.core_hist = {}
    for c = 1, C.MAX_CORES_UI do
        S.core_hist[c] = F.make_zero_hist()
    end
end

function F.imax(a, b)
    if a > b then return a end
    return b
end

function F.clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function F.has_mod(mods, bit)
    if mods == nil then
        return false
    end
    return (math.floor(mods / bit) % 2) == 1
end

function F.pad2(n)
    local v = math.floor(n or 0)
    if v < 0 then v = 0 end
    if v < 10 then
        return "0" .. tostring(v)
    end
    return tostring(v)
end

function F.trim(s)
    if s == nil then
        return ""
    end
    local n = string.len(s)
    local lo = 1
    while lo <= n do
        local ch = string.sub(s, lo, lo)
        if ch == " " or ch == "\t" or ch == "\n" or ch == "\r" then
            lo = lo + 1
        else
            break
        end
    end
    local hi = n
    while hi >= lo do
        local ch = string.sub(s, hi, hi)
        if ch == " " or ch == "\t" or ch == "\n" or ch == "\r" then
            hi = hi - 1
        else
            break
        end
    end
    if lo > hi then
        return ""
    end
    return string.sub(s, lo, hi)
end

function F.fmt_int_commas(val)
    local n = math.floor(val or 0)
    local neg = false
    if n < 0 then
        neg = true
        n = -n
    end
    local raw = tostring(n)
    local len = string.len(raw)
    if len <= 3 then
        if neg then return "-" .. raw end
        return raw
    end
    local parts = {}
    local first = len % 3
    if first == 0 then
        first = 3
    end
    table.insert(parts, string.sub(raw, 1, first))
    local i = first + 1
    while i <= len do
        table.insert(parts, string.sub(raw, i, i + 2))
        i = i + 3
    end
    local joined = table.concat(parts, ",")
    if neg then
        return "-" .. joined
    end
    return joined
end

function F.fmt_permille_pct(pm)
    local v = F.clamp(math.floor(pm or 0), 0, 1000)
    local whole = math.floor(v / 10)
    local frac = v % 10
    return tostring(whole) .. "." .. tostring(frac) .. "%"
end

function F.fmt_bytes(bytes)
    local b = math.floor(bytes or 0)
    if b < 0 then b = 0 end
    if b >= 1073741824 then
        local whole = math.floor(b / 1073741824)
        local tenths = math.floor(((b % 1073741824) * 10) / 1073741824)
        return tostring(whole) .. "." .. tostring(tenths) .. " GiB"
    elseif b >= 1048576 then
        local whole = math.floor(b / 1048576)
        local tenths = math.floor(((b % 1048576) * 10) / 1048576)
        return tostring(whole) .. "." .. tostring(tenths) .. " MiB"
    elseif b >= 1024 then
        local whole = math.floor(b / 1024)
        local tenths = math.floor(((b % 1024) * 10) / 1024)
        return tostring(whole) .. "." .. tostring(tenths) .. " KiB"
    end
    return tostring(b) .. " B"
end

function F.fmt_mib_compact(bytes)
    local b = math.floor(bytes or 0)
    if b < 0 then b = 0 end
    local mib = math.floor((b + 524288) / 1048576)
    return tostring(mib) .. " MiB"
end

function F.fmt_rate_bps(bps)
    local v = math.floor(bps or 0)
    if v < 0 then v = 0 end
    if v >= 1073741824 then
        local whole = math.floor(v / 1073741824)
        local tenths = math.floor(((v % 1073741824) * 10) / 1073741824)
        return tostring(whole) .. "." .. tostring(tenths) .. " GB/s"
    elseif v >= 1048576 then
        local whole = math.floor(v / 1048576)
        local tenths = math.floor(((v % 1048576) * 10) / 1048576)
        return tostring(whole) .. "." .. tostring(tenths) .. " MB/s"
    elseif v >= 1024 then
        local whole = math.floor(v / 1024)
        local tenths = math.floor(((v % 1024) * 10) / 1024)
        return tostring(whole) .. "." .. tostring(tenths) .. " KB/s"
    end
    return tostring(v) .. " B/s"
end

function F.fmt_rate_short(bps)
    local v = math.floor(bps or 0)
    if v < 0 then v = 0 end
    if v >= 1048576 then
        local whole = math.floor(v / 1048576)
        local tenths = math.floor(((v % 1048576) * 10) / 1048576)
        return tostring(whole) .. "." .. tostring(tenths) .. "M"
    elseif v >= 1024 then
        return tostring(math.floor((v + 512) / 1024)) .. "K"
    end
    return tostring(v)
end

function F.fmt_scale_q16(q16)
    local sc = q16 or 65536
    if sc <= 0 then
        sc = 65536
    end
    local tenths = math.floor((sc * 10 + 32768) / 65536)
    local whole = math.floor(tenths / 10)
    local frac = tenths % 10
    return tostring(whole) .. "." .. tostring(frac) .. "x"
end

function F.fmt_uptime(ns)
    local total_s = math.floor((ns or 0) / 1000000000)
    if total_s < 0 then total_s = 0 end
    local days = math.floor(total_s / 86400)
    local hours = math.floor((total_s % 86400) / 3600)
    local mins = math.floor((total_s % 3600) / 60)
    local secs = total_s % 60
    if days > 0 then
        return tostring(days) .. "d " .. F.pad2(hours) .. ":" .. F.pad2(mins) .. ":" .. F.pad2(secs)
    end
    return F.pad2(hours) .. ":" .. F.pad2(mins) .. ":" .. F.pad2(secs)
end

function F.fmt_cpu_time(ns)
    local tenths_tot = math.floor((ns or 0) / 100000000)
    if tenths_tot < 0 then tenths_tot = 0 end
    local tenths = tenths_tot % 10
    local total_s = math.floor(tenths_tot / 10)
    local mins = math.floor(total_s / 60)
    local secs = total_s % 60
    return F.pad2(mins) .. ":" .. F.pad2(secs) .. "." .. tostring(tenths)
end

function F.rate_per_sec(delta, dt_ns)
    if delta == nil or delta <= 0 or dt_ns == nil or dt_ns <= 0 then
        return 0
    end
    local dt_ms = dt_ns / 1000000
    if dt_ms < 1 then
        dt_ms = 1
    end
    return math.floor((delta * 1000) / dt_ms)
end

function F.busy_to_permille(d_busy_ns, denom_ns)
    if d_busy_ns == nil or d_busy_ns <= 0 or denom_ns == nil or denom_ns <= 0 then
        return 0
    end
    local busy_us = d_busy_ns / 1000
    local denom_us = denom_ns / 1000
    if denom_us < 1 then
        denom_us = 1
    end
    return F.clamp(math.floor((busy_us * 1000) / denom_us), 0, 1000)
end

function F.scale_dual_series(hist1, hist2)
    local peak = 0
    for i = 1, C.HIST_LEN do
        if hist1[i] > peak then peak = hist1[i] end
        if hist2[i] > peak then peak = hist2[i] end
    end
    local tier = C.RATE_TIERS[1]
    for i = 1, #C.RATE_TIERS do
        if peak <= C.RATE_TIERS[i].bps then
            tier = C.RATE_TIERS[i]
            break
        end
        tier = C.RATE_TIERS[i]
    end
    local ceil_bps = tier.bps
    local out1 = {}
    local out2 = {}
    for i = 1, C.HIST_LEN do
        out1[i] = F.clamp(math.floor((hist1[i] * 1000) / ceil_bps), 0, 1000)
        out2[i] = F.clamp(math.floor((hist2[i] * 1000) / ceil_bps), 0, 1000)
    end
    return out1, out2, tier.label
end

function F.gfs_file_blocks(size_bytes, block_bytes)
    local sz = size_bytes or 0
    if sz <= 0 then
        return 0
    end
    local data_blks = math.floor((sz + block_bytes - 1) / block_bytes)
    if sz > block_bytes then
        return data_blks + 1
    end
    return data_blks
end

function F.insertion_sort(list, cmp)
    local n = #list
    for i = 2, n do
        local cur = list[i]
        local j = i - 1
        while j >= 1 and cmp(cur, list[j]) do
            list[j + 1] = list[j]
            j = j - 1
        end
        list[j + 1] = cur
    end
end

function F.strip_suffix_ci(name, suffix)
    local n = string.len(name)
    local sl = string.len(suffix)
    if n > sl and string.lower(string.sub(name, n - sl + 1, n)) == suffix then
        return string.sub(name, 1, n - sl)
    end
    return name
end

function F.top_level_root(dir_path)
    if dir_path == nil or dir_path == "" or dir_path == "/" then
        return "/"
    end
    local n = string.len(dir_path)
    for i = 2, n do
        if string.sub(dir_path, i, i) == "/" then
            return string.sub(dir_path, 1, i - 1)
        end
    end
    return dir_path
end

function F.copy_list(src)
    local dst = {}
    if src ~= nil then
        for i = 1, #src do
            table.insert(dst, src[i])
        end
    end
    return dst
end

function F.safe_set_graph(canvas_id, spec)
    if ui_set_graph ~= nil then
        ui_set_graph(canvas_id, spec)
    end
end

function F.speed_label(ms)
    for i = 1, #C.SPEED_OPTIONS do
        if ms <= C.SPEED_OPTIONS[i].ms then
            return C.SPEED_OPTIONS[i].label
        end
    end
    return C.SPEED_OPTIONS[#C.SPEED_OPTIONS].label
end

function F.speed_item_label(ms, base)
    if not S.paused and S.sample_ms == ms then
        return base .. " (Active)"
    end
    return base
end

function F.speed_item_icon(ms)
    if not S.paused and S.sample_ms == ms then
        return "object-select-symbolic"
    end
    return "view-refresh-symbolic"
end

function F.ensure_root_stat(dir_stats, root)
    if dir_stats[root] == nil then
        dir_stats[root] = { root = root, files = 0, bytes = 0 }
    end
    return dir_stats[root]
end

-- ----------------------------------------------------------------------------
-- Application Bundle Registry & Process Role Classification
-- ----------------------------------------------------------------------------

function F.register_app_bundle(bundle_name)
    local key = string.lower(bundle_name)
    local base = F.strip_suffix_ci(bundle_name, ".app")
    local base_low = string.lower(base)
    local meta = C.KNOWN_APPS[key]
    local rec = {
        bundle_name = bundle_name,
        display_name = base,
        path = "/Applications/" .. bundle_name,
        runtime_label = "Kahlua",
        icon = "application-x-executable",
        extra_caps = {},
    }
    if meta ~= nil then
        rec.display_name = meta.display_name
        rec.runtime_label = meta.runtime_label
        rec.icon = meta.icon
        rec.extra_caps = F.copy_list(meta.extra_caps)
        for i = 1, #meta.aliases do
            S.app_by_alias[meta.aliases[i]] = rec
        end
    end
    S.app_by_alias[base_low] = rec
    S.app_by_alias[key] = rec
    S.app_by_alias[string.lower(rec.display_name)] = rec
end

function F.refresh_app_registry()
    S.app_by_alias = {}
    for _, meta in pairs(C.KNOWN_APPS) do
        F.register_app_bundle(meta.bundle_name)
    end

    local entries = ui_list_dir("/Applications")
    if entries ~= nil then
        for i = 1, #entries do
            local ent = entries[i]
            local nm = ent and ent.name or ""
            local nl = string.len(nm)
            local is_app = (ent ~= nil) and (ent.is_app or (nl > 4 and string.lower(string.sub(nm, nl - 3, nl)) == ".app"))
            if is_app then
                F.register_app_bundle(nm)
            end
        end
    end
end

function F.classify_process(raw_name, pid)
    local nm = F.trim(raw_name or "")
    if nm == "" then
        nm = "process-" .. tostring(pid or 0)
    end
    local clean = F.strip_suffix_ci(F.strip_suffix_ci(nm, ".exe"), ".app")
    local low = string.lower(clean)

    -- Core OS Services & Daemons
    if pid == 1 or low == "overseer" then
        return "System Supervisor", "applications-system-symbolic", nil,
            "Starts system services and manages access to hardware."
    elseif low == "porygon" then
        return "Window Manager", "preferences-desktop-display", nil,
            "Draws windows, handles input, and manages workspaces."
    elseif low == "emerald" then
        return "Desktop Session", "preferences-desktop", nil,
            "Manages the desktop session and launches applications."
    elseif low == "storage" or low == "gfs" then
        return "Storage Service", "drive-harddisk-symbolic", nil,
            "Manages files, folders, and disk storage."
    elseif low == "network" or low == "net" then
        return "Network Service", "network-wired-symbolic", nil,
            "Handles network connections and internet traffic."
    elseif low == "wingull" then
        return "Top Bar", "preferences-desktop", nil,
            "Displays the top bar, applications menu, clock, and quick settings."
    elseif low == "pelipper" then
        return "Dock", "preferences-desktop", nil,
            "Displays pinned and running applications in the dock."
    elseif low == "kernel" or low == "ruby" then
        return "System Kernel", "computer-symbolic", nil,
            "Core operating system kernel managing memory, scheduling, and devices."
    end

    -- Match known or discovered /Applications/*.app bundle
    local matched = S.app_by_alias[low]
    if matched == nil then
        for alias, rec in pairs(S.app_by_alias) do
            if string.len(alias) >= 4 and string.find(low, alias, 1, true) ~= nil then
                matched = rec
                break
            end
        end
    end

    if matched ~= nil then
        return "Application", matched.icon, matched, "Runs in its own isolated memory space."
    end

    if low == "milotic" then
        return "Application", "application-x-executable", nil,
            "Runs in its own isolated memory space."
    end

    return "Background Process", "application-x-executable", nil,
        "Runs in its own isolated memory space."
end

-- ----------------------------------------------------------------------------
-- Light / Dark Semantic Contrast Sync & Live Timer Control
-- ----------------------------------------------------------------------------

function F.apply_theme_classes(dark_mode)
    S.is_dark = dark_mode
    for i = 1, #S.visible_procs do
        local st_id = "prow-st-" .. tostring(i)
        if S.visible_procs[i].running then
            if S.is_dark then
                ui_add_class(st_id, "state-run-dark")
            else
                ui_remove_class(st_id, "state-run-dark")
            end
        end
    end
end

function F.update_sample_status_ui()
    if S.paused then
        ui_set_icon("btn-pause", "media-playback-start-symbolic")
        ui_add_class("btn-pause", "tool-paused")
        ui_set_tooltip("btn-pause", "Resume Live Updates (Ctrl+P)")
        ui_set_text("res-sample-status", "Paused")
    else
        ui_set_icon("btn-pause", "media-playback-pause-symbolic")
        ui_remove_class("btn-pause", "tool-paused")
        ui_set_tooltip("btn-pause", "Pause Live Updates (Ctrl+P)")
        ui_set_text("res-sample-status", "Live · " .. F.speed_label(S.sample_ms))
    end
end

function F.arm_timer()
    if ui_set_interval ~= nil then
        if S.paused then
            ui_set_interval(0, "on_sample_tick")
        else
            ui_set_interval(S.sample_ms, "on_sample_tick")
        end
    end
    F.update_sample_status_ui()
end

function F.set_sample_speed(ms, silent)
    S.sample_ms = F.clamp(ms, 100, 60000)
    S.paused = false
    F.arm_timer()
    F.sync_pref_items()
    F.sync_menu_state()
    F.save_prefs()
    if not silent then
        ui_show_toast("Update speed: " .. F.speed_label(S.sample_ms))
    end
end

function F.set_paused(paused)
    S.paused = paused
    F.arm_timer()
    F.sync_menu_state()
    if S.paused then
        ui_show_toast("Updates paused")
    else
        ui_show_toast("Updates resumed (" .. F.speed_label(S.sample_ms) .. ")")
    end
end

-- ----------------------------------------------------------------------------
-- Persisted Preferences (`/Settings/Monitor/config.toml`) & Global Menu Sync
-- ----------------------------------------------------------------------------

function F.speed_ms_to_choice_idx(ms)
    local best = 1
    local best_diff = 1000000
    for i = 1, #C.SPEED_CHOICE_MS do
        local diff = math.abs((ms or 1000) - C.SPEED_CHOICE_MS[i])
        if diff < best_diff then
            best_diff = diff
            best = i - 1
        end
    end
    return best
end

function F.sync_pref_items()
    local pi = S.pref_items
    if pi.sample_ms ~= nil then
        pi.sample_ms.value = F.speed_ms_to_choice_idx(S.sample_ms)
    end
    if pi.show_tech ~= nil then
        pi.show_tech.value = (S.show_tech == true)
    end
    if pi.inspector_open ~= nil then
        pi.inspector_open.value = (S.inspector_open == true)
    end
    if pi.cpu_per_core ~= nil then
        pi.cpu_per_core.value = (S.cpu_mode == 1)
    end
end

function F.sync_menu_state()
    if not S.menu_ready or app == nil or app.menu_set == nil then
        return
    end
    app:menu_set("monitor.pause", { checked = (S.paused == true) })
    app:menu_set("monitor.tech", { checked = (S.show_tech == true) })
    app:menu_set("view.sidebar", { checked = (S.inspector_open == true) })
end

function F.save_prefs()
    if not S.prefs_loaded or app == nil or app.prefs_save == nil then
        return
    end
    app:prefs_save(C.PREFS_PATH, {
        sample_ms = S.sample_ms,
        show_tech = (S.show_tech == true),
        inspector_open = (S.inspector_open == true),
        cpu_per_core = (S.cpu_mode == 1),
    })
end

function F.load_prefs()
    if app ~= nil and app.prefs_load ~= nil then
        local p = app:prefs_load(C.PREFS_PATH)
        if type(p) == "table" then
            if type(p.sample_ms) == "number" then
                local idx = F.speed_ms_to_choice_idx(p.sample_ms)
                S.sample_ms = C.SPEED_CHOICE_MS[idx + 1]
            end
            if type(p.show_tech) == "boolean" then
                S.show_tech = p.show_tech
            end
            if type(p.inspector_open) == "boolean" then
                S.inspector_open = p.inspector_open
            end
            if type(p.cpu_per_core) == "boolean" then
                S.cpu_mode = p.cpu_per_core and 1 or 0
            end
        end
    end
    S.prefs_loaded = true
end

function F.open_about_dialog()
    ui_show_dialog({
        title = "System Monitor for Ruby OS",
        body = F.build_system_summary_text() .. "\nMonitor running processes and system resource usage.",
        icon = "dialog-information",
        cancel_label = "Close",
        confirm_label = "Copy Summary",
        destructive = false,
        on_confirm = "on_about_copy",
    })
end

-- ----------------------------------------------------------------------------
-- Hardware & Display Info Refresh (`ui_sys_info()`)
-- ----------------------------------------------------------------------------

function F.render_display_view()
    local hw = S.hw
    local w = hw.display_w or 0
    local h = hw.display_h or 0
    local hz = hw.display_hz or 0
    local mm_w = hw.display_mm_w or 0
    local mm_h = hw.display_mm_h or 0
    local ppi = hw.display_ppi or 0
    local has_edid = hw.display_has_edid == true
    local dname = hw.display_name
    if dname == nil or dname == "" then
        dname = "Primary Display"
    end
    local scale_str = F.fmt_scale_q16(hw.scale_q16)

    local res_str = "Not Reported"
    local nav_res = "Display"
    if w > 0 and h > 0 then
        res_str = tostring(w) .. " × " .. tostring(h)
        nav_res = tostring(w) .. "×" .. tostring(h)
    end

    local hz_str = "Not Reported"
    local nav_sub = scale_str .. " Scale"
    if hz > 0 then
        hz_str = tostring(hz) .. " Hz"
        nav_sub = tostring(hz) .. " Hz · " .. scale_str .. " Scale"
    end

    local dim_str = "Not Reported"
    if mm_w > 0 and mm_h > 0 then
        dim_str = tostring(mm_w) .. " × " .. tostring(mm_h) .. " mm"
    end

    local ppi_str = "Not Reported"
    if ppi > 0 then
        ppi_str = tostring(ppi) .. " PPI"
    end

    local hero_parts = {}
    if hz > 0 then table.insert(hero_parts, tostring(hz) .. " Hz") end
    table.insert(hero_parts, scale_str .. " Scale")
    if ppi > 0 then table.insert(hero_parts, tostring(ppi) .. " PPI") end
    if S.show_tech then
        if has_edid then
            table.insert(hero_parts, "EDID Verified")
        else
            table.insert(hero_parts, "Framebuffer Mode")
        end
    end

    ui_set_text("nav-disp-1", nav_res)
    ui_set_text("nav-disp-2", nav_sub)

    ui_set_text("disp-edid-badge", dname)
    ui_set_text("disp-hero-res", res_str)
    ui_set_text("disp-hero-sub", table.concat(hero_parts, " · "))
    ui_set_text("disp-model-val", dname)
    ui_set_text("disp-res-val", res_str)
    ui_set_text("disp-hz-val", hz_str)
    ui_set_text("disp-dim-val", dim_str)
    ui_set_text("disp-ppi-val", ppi_str)
    ui_set_text("disp-scale-val", scale_str)
end

function F.refresh_sys_info()
    local info = ui_sys_info()
    local hw = S.hw
    if info ~= nil then
        if info.cores ~= nil then hw.cores = info.cores end
        if info.ram_mib ~= nil then hw.ram_mib = info.ram_mib end
        if info.arch ~= nil then hw.arch = tostring(info.arch) end
        if info.version ~= nil then hw.version = tostring(info.version) end
        if info.summary ~= nil then hw.summary = tostring(info.summary) end
        if info.scale_q16 ~= nil then hw.scale_q16 = info.scale_q16 end
        if info.theme ~= nil then hw.theme = info.theme end
        if info.accent ~= nil then hw.accent = info.accent end
        if info.display_w ~= nil then hw.display_w = info.display_w end
        if info.display_h ~= nil then hw.display_h = info.display_h end
        if info.display_hz ~= nil then hw.display_hz = info.display_hz end
        if info.display_mm_w ~= nil then hw.display_mm_w = info.display_mm_w end
        if info.display_mm_h ~= nil then hw.display_mm_h = info.display_mm_h end
        if info.display_ppi ~= nil then hw.display_ppi = info.display_ppi end
        if info.display_has_edid ~= nil then hw.display_has_edid = (info.display_has_edid == true) end
        if info.display_name ~= nil and info.display_name ~= "" then
            hw.display_name = tostring(info.display_name)
        end
    end

    F.apply_theme_classes(hw.theme == 1)
    F.render_display_view()
end

-- ----------------------------------------------------------------------------
-- GeodeFS (GFS) Volume Scan & Directory Breakdown
-- ----------------------------------------------------------------------------

function F.compare_dir_root(a, b)
    return a.root < b.root
end

function F.render_dir_breakdown(dir_stats, scanned_any)
    ui_clear("gfs-dir-breakdown")

    if not scanned_any then
        ui_add("gfs-dir-breakdown", {
            tag = "label",
            class = "caption",
            text = "Storage access is required to scan folders.",
        })
        return
    end

    local ordered = {}
    local added = {}
    for i = 1, #C.PREFERRED_ROOTS do
        local root = C.PREFERRED_ROOTS[i]
        if dir_stats[root] ~= nil then
            table.insert(ordered, dir_stats[root])
            added[root] = true
        end
    end

    local extras = {}
    for root, st in pairs(dir_stats) do
        if not added[root] and (st.files > 0 or st.bytes > 0) then
            table.insert(extras, st)
        end
    end
    F.insertion_sort(extras, F.compare_dir_root)
    for i = 1, #extras do
        table.insert(ordered, extras[i])
    end

    if #ordered == 0 then
        ui_add("gfs-dir-breakdown", {
            tag = "label",
            class = "caption",
            text = "No files found on this volume.",
        })
        return
    end

    for i = 1, #ordered do
        local st = ordered[i]
        local row_id = ui_add("gfs-dir-breakdown", {
            tag = "box",
            class = "gfs-dir-row",
        })
        if row_id ~= nil then
            local left_id = ui_add(row_id, {
                tag = "box",
                class = "row tight",
            })
            if left_id ~= nil then
                ui_add(left_id, { tag = "icon", name = "folder-symbolic", size = 14 })
                ui_add(left_id, { tag = "label", class = "cap-pill-name", text = st.root })
            end
            local fnoun = " files · "
            if st.files == 1 then
                fnoun = " file · "
            end
            ui_add(row_id, {
                tag = "label",
                class = "row-num",
                text = tostring(st.files) .. fnoun .. F.fmt_bytes(st.bytes),
            })
        end
    end
end

function F.scan_gfs_tree(max_dirs, block_bytes)
    local queue = { "/" }
    local head = 1
    local visited = { ["/"] = true }
    local top_dirs = { "/" }
    local dir_stats = {}
    local totals = {
        files = 0,
        dirs = 0,
        bytes = 0,
        file_blocks = 0,
        scanned_any = false,
        top_dirs = top_dirs,
        dir_stats = dir_stats,
    }

    while head <= #queue and head <= max_dirs do
        local cur = queue[head]
        head = head + 1
        local entries = ui_list_dir(cur)
        if entries ~= nil then
            if #entries > 0 then
                totals.scanned_any = true
            end
            local cur_root = F.top_level_root(cur)
            for i = 1, #entries do
                local e = entries[i]
                if e.is_dir then
                    totals.dirs = totals.dirs + 1
                    local child_path = "/" .. e.name
                    if cur ~= "/" then
                        child_path = cur .. "/" .. e.name
                    else
                        table.insert(top_dirs, child_path)
                        F.ensure_root_stat(dir_stats, child_path)
                    end
                    if not visited[child_path] and #queue < max_dirs then
                        visited[child_path] = true
                        table.insert(queue, child_path)
                    end
                else
                    totals.files = totals.files + 1
                    local sz = e.size or 0
                    totals.bytes = totals.bytes + sz
                    totals.file_blocks = totals.file_blocks + F.gfs_file_blocks(sz, block_bytes)
                    local st = F.ensure_root_stat(dir_stats, cur_root)
                    st.files = st.files + 1
                    st.bytes = st.bytes + sz
                end
            end
        end
    end

    return totals
end

function F.refresh_storage(max_dirs_override)
    local max_dirs = max_dirs_override or C.MAX_SCAN_DIRS_FULL
    if max_dirs >= C.MAX_SCAN_DIRS_FULL then
        S.gfs_full_scanned = true
    end

    local block_bytes = 4096
    local vol = nil
    if fs_volume_info ~= nil then
        vol = fs_volume_info()
    end
    if vol ~= nil and vol.block_bytes ~= nil and vol.block_bytes > 0 then
        block_bytes = vol.block_bytes
    end

    local scan = F.scan_gfs_tree(max_dirs, block_bytes)
    local total_files = scan.files
    local total_dirs = scan.dirs
    local total_bytes = scan.bytes
    local total_used_blocks = 0

    if scan.scanned_any then
        total_used_blocks = C.GFS_HEADER_BLOCKS + scan.file_blocks
    end
    if vol ~= nil and ((not scan.scanned_any) or (vol.files or 0) > total_files) then
        total_files = vol.files or total_files
        total_dirs = vol.dirs or total_dirs
        total_bytes = vol.used_bytes or total_bytes
        if total_files > 0 or total_dirs > 0 then
            total_used_blocks = C.GFS_HEADER_BLOCKS + (vol.used_blocks or 0)
        end
    end

    local cap_blocks = C.DEFAULT_VOLUME_BLOCKS
    local free_blocks = cap_blocks
    local has_vol_cap = false
    if vol ~= nil and vol.total_bytes ~= nil and vol.total_bytes > 0 then
        cap_blocks = math.floor(vol.total_bytes / block_bytes)
        if cap_blocks < 1 then cap_blocks = 1 end
        if vol.free_bytes ~= nil and vol.free_bytes >= 0 then
            free_blocks = math.floor(vol.free_bytes / block_bytes)
            if free_blocks > cap_blocks then free_blocks = cap_blocks end
            total_used_blocks = cap_blocks - free_blocks
            if total_bytes == 0 then
                total_bytes = vol.total_bytes - vol.free_bytes
            end
        end
        has_vol_cap = true
    elseif vol ~= nil and vol.total_blocks ~= nil and vol.total_blocks > 0 then
        cap_blocks = vol.total_blocks
        has_vol_cap = true
    end
    if total_used_blocks > cap_blocks then
        cap_blocks = total_used_blocks
    end
    if not has_vol_cap then
        free_blocks = cap_blocks - total_used_blocks
    end
    local cap_bytes = cap_blocks * block_bytes

    local permille = 0
    if cap_blocks > 0 and (total_used_blocks > 0 or total_files > 0 or total_dirs > 0) then
        permille = F.clamp(math.floor((total_used_blocks * 1000) / cap_blocks), 0, 1000)
    end
    local pct_str = F.fmt_permille_pct(permille)

    local gfs = S.gfs
    gfs.files = total_files
    gfs.dirs = total_dirs
    gfs.used_bytes = total_bytes
    gfs.used_blocks = total_used_blocks
    gfs.free_blocks = free_blocks
    gfs.cap_blocks = cap_blocks
    gfs.block_bytes = block_bytes
    gfs.pct_str = pct_str
    gfs.scanned_any = scan.scanned_any

    local cap_label = F.fmt_mib_compact(cap_bytes)
    ui_set_text("disk-cap-val", F.fmt_bytes(cap_bytes))
    ui_set_text("disk-used-free-val", F.fmt_int_commas(total_used_blocks) .. " / " .. F.fmt_int_commas(cap_blocks) .. " used")
    ui_set_text("disk-fs-val", "GeodeFS · " .. tostring(math.floor(block_bytes / 1024)) .. " KiB")
    ui_set_text("disk-files-dirs-val", F.fmt_int_commas(total_files) .. " files · " .. F.fmt_int_commas(total_dirs) .. " folders")
    ui_set_text("nav-disk-2", pct_str .. " of " .. cap_label)

    if scan.scanned_any then
        ui_set_text("gfs-subtitle", "Scanned " .. table.concat(scan.top_dirs, " · "))
    else
        ui_set_text("gfs-subtitle", "")
    end

    F.update_storage_summary_text()
    if total_files == 0 and total_dirs == 0 then
        ui_set_text("gfs-pct-text", "0.0% of " .. cap_label)
        ui_set_value("gfs-bar", 0)
    else
        ui_set_text("gfs-pct-text", pct_str .. " of " .. cap_label)
        ui_set_value("gfs-bar", permille)
    end

    F.render_dir_breakdown(scan.dir_stats, scan.scanned_any)
end

function F.update_storage_summary_text()
    local gfs = S.gfs
    local cap_bytes = gfs.cap_blocks * gfs.block_bytes
    if gfs.files == 0 and gfs.dirs == 0 then
        ui_set_text("gfs-usage-text", "Storage volume mounted")
    elseif S.show_tech then
        ui_set_text("gfs-usage-text", F.fmt_bytes(gfs.used_bytes) .. " used of " .. F.fmt_bytes(cap_bytes) .. " (" .. F.fmt_int_commas(gfs.used_blocks) .. " blocks)")
    else
        ui_set_text("gfs-usage-text", F.fmt_bytes(gfs.used_bytes) .. " used of " .. F.fmt_bytes(cap_bytes))
    end
end

-- ----------------------------------------------------------------------------
-- Native `<canvas>` Windows-Style Resource Graph Rendering
-- ----------------------------------------------------------------------------

function F.update_cores_overflow_footer(total_cores)
    if total_cores > C.MAX_CORES_UI then
        local note_text = "Showing first " .. tostring(C.MAX_CORES_UI) .. " of " .. tostring(total_cores) .. " cores"
        if not S.cores_note_added then
            ui_add("cpu-cores-pane", {
                tag = "label",
                id = "cpu-cores-note",
                class = "caption",
                text = note_text,
            })
            S.cores_note_added = true
        else
            ui_set_text("cpu-cores-note", note_text)
            ui_remove_class("cpu-cores-note", "hidden")
        end
        ui_set_text("cpu-subtitle", note_text)
        ui_set_class("cpu-subtitle", "hidden", false)
    else
        if S.cores_note_added then
            ui_add_class("cpu-cores-note", "hidden")
        end
        ui_set_text("cpu-subtitle", "")
        ui_set_class("cpu-subtitle", "hidden", true)
    end
end

function F.render_sidebar_sparklines()
    local dr_scaled, dw_scaled = F.scale_dual_series(S.hist.disk_r, S.hist.disk_w)
    local nr_scaled, nt_scaled = F.scale_dual_series(S.hist.net_rx, S.hist.net_tx)

    F.safe_set_graph("spark-cpu", {
        values = S.hist.cpu,
        color = "blue",
        compact = true,
        grid_phase = S.tick,
    })
    F.safe_set_graph("spark-mem", {
        values = S.hist.mem_used,
        values2 = S.hist.mem_user,
        color = "purple",
        color2 = "blue",
        dashed2 = true,
        compact = true,
        grid_phase = S.tick,
    })
    F.safe_set_graph("spark-storage", {
        values = dr_scaled,
        values2 = dw_scaled,
        color = "green",
        color2 = "green",
        dashed2 = true,
        compact = true,
        grid_phase = S.tick,
    })
    F.safe_set_graph("spark-net", {
        values = nr_scaled,
        values2 = nt_scaled,
        color = "orange",
        color2 = "orange",
        dashed2 = true,
        compact = true,
        grid_phase = S.tick,
    })
    F.safe_set_graph("spark-display", {
        values = S.hist.disp,
        color = "teal",
        compact = true,
        grid_phase = S.tick,
    })
end

function F.render_resource_hero_graphs()
    local mem_total_bytes = (S.hw.ram_mib or 256) * 1048576
    if S.last_telem ~= nil and S.last_telem.mem_total_bytes ~= nil and S.last_telem.mem_total_bytes > 0 then
        mem_total_bytes = S.last_telem.mem_total_bytes
    end

    if S.active_res == 1 then
        local total_cores = S.hw.cores or 1
        if S.last_telem ~= nil and S.last_telem.cpu_count ~= nil and S.last_telem.cpu_count > 0 then
            total_cores = S.last_telem.cpu_count
        end
        F.update_cores_overflow_footer(total_cores)

        if S.cpu_mode == 0 then
            F.safe_set_graph("cpu-hero-graph", {
                values = S.hist.cpu,
                color = "blue",
                compact = false,
                grid_phase = S.tick,
                top_left = "% Utilization",
                top_right = "100%",
                bottom_left = "60 seconds",
                bottom_right = "0",
            })
        else
            local show_cores = total_cores
            if show_cores > C.MAX_CORES_UI then show_cores = C.MAX_CORES_UI end
            for i = 1, C.MAX_CORES_UI do
                local card_id = "cpu-core-card-" .. tostring(i - 1)
                if i <= show_cores then
                    ui_remove_class(card_id, "hidden")
                    F.safe_set_graph("cpu-core-graph-" .. tostring(i - 1), {
                        values = S.core_hist[i],
                        color = "blue",
                        compact = true,
                        grid_phase = S.tick,
                    })
                else
                    ui_add_class(card_id, "hidden")
                end
            end
        end
    elseif S.active_res == 2 then
        local mem_spec = {
            values = S.hist.mem_used,
            color = "purple",
            compact = false,
            grid_phase = S.tick,
            top_left = "Memory Usage",
            top_right = F.fmt_mib_compact(mem_total_bytes),
            bottom_left = "60 seconds",
            bottom_right = "0",
        }
        if S.show_tech then
            mem_spec.values2 = S.hist.mem_user
            mem_spec.color2 = "blue"
            mem_spec.dashed2 = true
        end
        F.safe_set_graph("mem-hero-graph", mem_spec)
    elseif S.active_res == 3 then
        local dr_scaled, dw_scaled, ceil_lbl = F.scale_dual_series(S.hist.disk_r, S.hist.disk_w)
        F.safe_set_graph("disk-hero-graph", {
            values = dr_scaled,
            values2 = dw_scaled,
            color = "green",
            color2 = "green",
            dashed2 = true,
            compact = false,
            grid_phase = S.tick,
            top_left = "Throughput (Read / Write)",
            top_right = ceil_lbl,
            bottom_left = "60 seconds",
            bottom_right = "0",
        })
    elseif S.active_res == 4 then
        local nr_scaled, nt_scaled, ceil_lbl = F.scale_dual_series(S.hist.net_rx, S.hist.net_tx)
        F.safe_set_graph("net-hero-graph", {
            values = nr_scaled,
            values2 = nt_scaled,
            color = "orange",
            color2 = "orange",
            dashed2 = true,
            compact = false,
            grid_phase = S.tick,
            top_left = "Throughput (RX / TX)",
            top_right = ceil_lbl,
            bottom_left = "60 seconds",
            bottom_right = "0",
        })
    end
end

-- ----------------------------------------------------------------------------
-- Process Table, Sorting, Filtering & Collapsible Inspector Drawer
-- ----------------------------------------------------------------------------

function F.get_selected_proc()
    if S.selected_pid == nil then
        return nil, 0
    end
    for i = 1, #S.visible_procs do
        if S.visible_procs[i].pid == S.selected_pid then
            return S.visible_procs[i], i
        end
    end
    return nil, 0
end

function F.render_inspector(proc)
    if proc == nil then
        S.last_insp_caps_pid = nil
        ui_set_icon("insp-icon", "edit-find-symbolic")
        ui_set_text("insp-name", "No Process Selected")
        ui_set_text("insp-sub", "Select a process")
        ui_set_text("insp-graph-pct", "0.0%")
        F.safe_set_graph("insp-cpu-graph", {
            values = S.hist.zero,
            color = "blue",
            compact = true,
            grid_phase = S.tick,
        })
        ui_set_text("insp-cpu-pct", "0.0%")
        ui_set_text("insp-cpu-time", "00:00.0")
        ui_set_text("insp-mem", "0 B")
        ui_set_text("insp-threads", "0")
        ui_set_text("insp-quota", "—")
        ui_set_text("insp-handles", "0 / 128")
        ui_set_text("insp-vmas", "0")
        ui_set_text("insp-status", "—")
        ui_set_text("insp-role-desc", "Select a process from the list to view its CPU activity, memory usage, and details.")
        ui_add_class("insp-app-section", "hidden")
        ui_set_disabled("btn-copy-details", true)
        ui_set_disabled("btn-launch-selected", true)
        return
    end

    local cpu_pct_str = F.fmt_permille_pct(proc.cpu_pm)
    local quota_str = "Unlimited"
    if proc.job_mem_limit ~= nil and proc.job_mem_limit > 0 then
        quota_str = F.fmt_bytes(proc.job_mem_limit)
    end
    local status_str = "Idle"
    if proc.running then
        status_str = "Active"
    end

    ui_set_icon("insp-icon", proc.icon)
    ui_set_text("insp-name", proc.name)
    if S.show_tech then
        ui_set_text("insp-sub", "PID " .. tostring(proc.pid) .. " · Job " .. tostring(proc.job_id))
    else
        ui_set_text("insp-sub", "PID " .. tostring(proc.pid))
    end
    ui_set_text("insp-graph-pct", cpu_pct_str)

    local phist = S.proc_hist[proc.pid]
    if phist == nil then
        phist = S.hist.zero
    end
    F.safe_set_graph("insp-cpu-graph", {
        values = phist,
        color = "blue",
        compact = true,
        grid_phase = S.tick,
    })

    ui_set_text("insp-cpu-pct", cpu_pct_str)
    ui_set_text("insp-cpu-time", F.fmt_cpu_time(proc.cpu_ns))
    ui_set_text("insp-mem", F.fmt_bytes(proc.mem_bytes))
    ui_set_text("insp-threads", tostring(proc.threads))
    ui_set_text("insp-quota", quota_str)
    ui_set_text("insp-handles", tostring(proc.handles) .. " / 128")
    ui_set_text("insp-vmas", tostring(proc.vma_count))
    ui_set_text("insp-status", status_str)
    ui_set_text("insp-role-desc", proc.role_desc)
    ui_set_disabled("btn-copy-details", false)

    if proc.matched_app ~= nil then
        local app = proc.matched_app
        ui_remove_class("insp-app-section", "hidden")
        ui_set_text("insp-bundle-path", app.path)
        ui_set_text("insp-runtime", app.runtime_label)
        ui_set_disabled("btn-launch-selected", false)

        if S.last_insp_caps_pid ~= proc.pid then
            S.last_insp_caps_pid = proc.pid
            ui_clear("insp-caps-list")
            if S.show_tech then
                for i = 1, #C.BASE_CAPABILITIES do
                    local cap = C.BASE_CAPABILITIES[i]
                    local pid_box = ui_add("insp-caps-list", { tag = "box", class = "cap-pill" })
                    if pid_box ~= nil then
                        ui_add(pid_box, { tag = "label", class = "cap-pill-name", text = cap.slot })
                        ui_add(pid_box, { tag = "label", class = "cap-pill-tag", text = cap.tag })
                    end
                end
                for i = 1, #app.extra_caps do
                    local perm = app.extra_caps[i]
                    local eid = ui_add("insp-caps-list", { tag = "box", class = "cap-pill-extra" })
                    if eid ~= nil then
                        ui_add(eid, { tag = "label", class = "cap-pill-name", text = "Slot " .. tostring(6 + i) .. " · " .. perm })
                        ui_add(eid, { tag = "label", class = "cap-pill-tag", text = "GRANTED" })
                    end
                end
            else
                if #app.extra_caps == 0 then
                    ui_add("insp-caps-list", { tag = "label", class = "caption", text = "No special permissions" })
                else
                    for i = 1, #app.extra_caps do
                        local perm = app.extra_caps[i]
                        local label = C.PERM_LABELS[perm] or perm
                        local eid = ui_add("insp-caps-list", { tag = "box", class = "cap-pill" })
                        if eid ~= nil then
                            ui_add(eid, { tag = "label", class = "micro-val", text = label })
                        end
                    end
                end
            end
        end
    else
        S.last_insp_caps_pid = proc.pid
        ui_add_class("insp-app-section", "hidden")
        ui_set_disabled("btn-launch-selected", true)
    end
end

function F.update_sort_headers()
    local ico_name = "pan-up-symbolic"
    if not S.sort_asc then
        ico_name = "pan-down-symbolic"
    end
    for i = 1, #C.SORT_COLS do
        local col = C.SORT_COLS[i]
        if S.sort_col == col.key then
            ui_add_class(col.id, "sort-active")
            ui_add_class(col.lbl, "sort-active")
            ui_set_icon(col.ico, ico_name)
            ui_remove_class(col.ico, "hidden")
        else
            ui_remove_class(col.id, "sort-active")
            ui_remove_class(col.lbl, "sort-active")
            ui_add_class(col.ico, "hidden")
        end
    end
end

function F.compare_procs(a, b)
    local sc = S.sort_col
    local asc = S.sort_asc
    if sc == "pid" then
        if a.pid ~= b.pid then
            if asc then return a.pid < b.pid end
            return a.pid > b.pid
        end
    elseif sc == "cpu" then
        if a.cpu_pm ~= b.cpu_pm then
            if asc then return a.cpu_pm < b.cpu_pm end
            return a.cpu_pm > b.cpu_pm
        end
        if a.cpu_ns ~= b.cpu_ns then
            if asc then return a.cpu_ns < b.cpu_ns end
            return a.cpu_ns > b.cpu_ns
        end
    elseif sc == "mem" then
        if a.mem_bytes ~= b.mem_bytes then
            if asc then return a.mem_bytes < b.mem_bytes end
            return a.mem_bytes > b.mem_bytes
        end
    elseif sc == "threads" then
        if a.threads ~= b.threads then
            if asc then return a.threads < b.threads end
            return a.threads > b.threads
        end
    elseif sc == "state" then
        local sa = a.running and 1 or 0
        local sb = b.running and 1 or 0
        if sa ~= sb then
            if asc then return sa < sb end
            return sa > sb
        end
    end

    if a.name_low ~= b.name_low then
        if asc then return a.name_low < b.name_low end
        return a.name_low > b.name_low
    end
    return a.pid < b.pid
end

function F.pid_order_matches()
    if #S.visible_procs ~= #S.rendered_pids then
        return false
    end
    for i = 1, #S.visible_procs do
        if S.visible_procs[i].pid ~= S.rendered_pids[i] then
            return false
        end
    end
    return true
end

function F.build_process_row(i, p, is_sel)
    local row_id = "proc-row-" .. tostring(i)
    local row_cls = "proc-row row-even"
    if (i % 2) == 0 then
        row_cls = "proc-row row-odd"
    end
    if is_sel then
        row_cls = row_cls .. " row-selected"
    end

    S.row_id_to_index[row_id] = i
    S.index_to_row_id[i] = row_id

    local rnid = ui_add("proc-list", {
        tag = "box",
        id = row_id,
        class = row_cls,
        checked = is_sel,
        tooltip = p.name .. " (PID " .. tostring(p.pid) .. ") · " .. p.role,
        on_click = "on_select_row",
        on_double_click = "on_launch_row",
        on_context_menu = "on_row_context_menu",
    })
    if rnid == nil then
        return
    end

    local name_cell = ui_add(rnid, { tag = "box", class = "row-name-cell" })
    if name_cell ~= nil then
        ui_add(name_cell, { tag = "icon", name = p.icon, size = 22 })
        local text_col = ui_add(name_cell, { tag = "box", class = "clip-col" })
        if text_col ~= nil then
            ui_add(text_col, { tag = "label", class = "row-title", text = p.name })
            ui_add(text_col, { tag = "label", class = "row-sub", text = p.role })
        end
    end

    ui_add(rnid, { tag = "label", class = "row-num col-pid", text = tostring(p.pid) })
    ui_add(rnid, { tag = "label", id = "prow-cpu-" .. tostring(i), class = "row-num col-cpu", text = F.fmt_permille_pct(p.cpu_pm) })
    ui_add(rnid, { tag = "label", id = "prow-mem-" .. tostring(i), class = "row-num col-mem", text = F.fmt_bytes(p.mem_bytes) })
    ui_add(rnid, { tag = "label", id = "prow-thr-" .. tostring(i), class = "row-num col-threads", text = tostring(p.threads) })

    local st_cell = ui_add(rnid, { tag = "box", class = "row-state-cell" })
    if st_cell ~= nil then
        local st_cls = "state-idle"
        local st_txt = "Idle"
        if p.running then
            st_txt = "Running"
            st_cls = "state-run"
            if S.is_dark then
                st_cls = "state-run state-run-dark"
            end
        end
        ui_add(st_cell, { tag = "label", id = "prow-st-" .. tostring(i), class = st_cls, text = st_txt })
    end
end

function F.render_process_list(force_rebuild)
    local q = string.lower(F.trim(S.search_query))
    S.visible_procs = {}
    for i = 1, #S.procs do
        local p = S.procs[i]
        if q == "" or string.find(p.search_blob, q, 1, true) ~= nil then
            table.insert(S.visible_procs, p)
        end
    end

    F.insertion_sort(S.visible_procs, F.compare_procs)
    F.update_sort_headers()

    if #S.visible_procs == 0 then
        S.rendered_pids = {}
        S.row_id_to_index = {}
        S.index_to_row_id = {}
        ui_clear("proc-list")
        ui_add_class("proc-list", "hidden")
        ui_remove_class("proc-empty", "hidden")
        if not S.telemetry_available then
            ui_set_text("proc-empty-title", "Process Telemetry Unavailable")
            ui_set_text("proc-empty-desc", "Grant system_telemetry permission to inspect live kernel processes.")
            ui_add_class("btn-clear-search", "hidden")
        elseif F.trim(S.search_query) ~= "" then
            ui_set_text("proc-empty-title", "No Matching Processes")
            ui_set_text("proc-empty-desc", "No live processes match \"" .. F.trim(S.search_query) .. "\".")
            ui_remove_class("btn-clear-search", "hidden")
        else
            ui_set_text("proc-empty-title", "No Active Processes")
            ui_set_text("proc-empty-desc", "Waiting for kernel process list...")
            ui_add_class("btn-clear-search", "hidden")
        end
        F.render_inspector(nil)
        return
    end

    ui_add_class("proc-empty", "hidden")
    ui_remove_class("proc-list", "hidden")

    local sel_idx = 0
    if S.selected_pid ~= nil then
        for i = 1, #S.visible_procs do
            if S.visible_procs[i].pid == S.selected_pid then
                sel_idx = i
                break
            end
        end
    end
    if sel_idx == 0 then
        sel_idx = 1
        S.selected_pid = S.visible_procs[1].pid
    end

    -- Fast path: update live telemetry columns in-place without tearing down rows
    if not force_rebuild and F.pid_order_matches() then
        for i = 1, #S.visible_procs do
            local p = S.visible_procs[i]
            ui_set_text("prow-cpu-" .. tostring(i), F.fmt_permille_pct(p.cpu_pm))
            ui_set_text("prow-mem-" .. tostring(i), F.fmt_bytes(p.mem_bytes))
            ui_set_text("prow-thr-" .. tostring(i), tostring(p.threads))

            local st_id = "prow-st-" .. tostring(i)
            if p.running then
                ui_set_text(st_id, "Running")
                ui_remove_class(st_id, "state-idle")
                ui_add_class(st_id, "state-run")
                if S.is_dark then
                    ui_add_class(st_id, "state-run-dark")
                else
                    ui_remove_class(st_id, "state-run-dark")
                end
            else
                ui_set_text(st_id, "Idle")
                ui_remove_class(st_id, "state-run")
                ui_remove_class(st_id, "state-run-dark")
                ui_add_class(st_id, "state-idle")
            end
        end
        F.render_inspector(S.visible_procs[sel_idx])
        return
    end

    -- Structural rebuild
    ui_clear("proc-list")
    S.rendered_pids = {}
    S.row_id_to_index = {}
    S.index_to_row_id = {}

    for i = 1, #S.visible_procs do
        local p = S.visible_procs[i]
        S.rendered_pids[i] = p.pid
        F.build_process_row(i, p, i == sel_idx)
    end

    F.render_inspector(S.visible_procs[sel_idx])
end

function F.select_visible_index(new_idx, scroll_into_view)
    if #S.visible_procs == 0 then
        return
    end
    new_idx = F.clamp(new_idx, 1, #S.visible_procs)

    local _, prev_idx = F.get_selected_proc()
    if prev_idx > 0 and prev_idx ~= new_idx then
        local prev_row = S.index_to_row_id[prev_idx]
        if prev_row ~= nil then
            ui_set_checked(prev_row, false)
            ui_remove_class(prev_row, "row-selected")
        end
    end

    local next_row = S.index_to_row_id[new_idx]
    if next_row ~= nil then
        ui_set_checked(next_row, true)
        ui_add_class(next_row, "row-selected")
    end

    S.selected_pid = S.visible_procs[new_idx].pid
    F.render_inspector(S.visible_procs[new_idx])

    if scroll_into_view then
        ui_scroll_to("proc-scroll", (new_idx - 1) * 42)
    end
end

-- ----------------------------------------------------------------------------
-- Live Kernel Telemetry Sampler (`ui_sys_telemetry()` + `ui_proc_list()`)
-- ----------------------------------------------------------------------------

function F.extract_telemetry_snapshot(tel)
    local mem_total = (S.hw.ram_mib or 256) * 1048576
    local snap = {
        cpu_count = S.hw.cores or 1,
        arch = S.hw.arch or "x86_64",
        mem_total = mem_total,
        mem_used = 0,
        mem_free = mem_total,
        mem_admissible = 0,
        mem_user = 0,
        mem_vmo = 0,
        vmo_count = 0,
        proc_count = #S.procs,
        thread_count = 0,
        runnable_threads = 0,
        blocked_threads = 0,
        job_count = 0,
        handle_count = 0,
        iommu_flags = 0,
        uptime_ns = 0,
        ctx_tot = 0,
        sys_tot = 0,
        irq_tot = 0,
        blk_r_tot = 0,
        blk_w_tot = 0,
        blk_ops = 0,
        net_rx_tot = 0,
        net_tx_tot = 0,
        net_rx_pkts = 0,
        net_tx_pkts = 0,
    }
    if tel ~= nil then
        if tel.cpu_count ~= nil and tel.cpu_count > 0 then snap.cpu_count = tel.cpu_count end
        if tel.arch_id == 1 then
            snap.arch = "x86_64"
        elseif tel.arch_id == 2 then
            snap.arch = "aarch64"
        end
        if tel.mem_total_bytes ~= nil and tel.mem_total_bytes > 0 then snap.mem_total = tel.mem_total_bytes end
        snap.mem_used = tel.mem_used_bytes or 0
        snap.mem_free = tel.mem_free_bytes or F.imax(0, snap.mem_total - snap.mem_used)
        snap.mem_admissible = tel.mem_admissible_bytes or 0
        snap.mem_user = tel.mem_user_bytes or 0
        snap.mem_vmo = tel.mem_vmo_bytes or 0
        snap.vmo_count = tel.vmo_count or 0
        snap.proc_count = tel.proc_count or snap.proc_count
        snap.thread_count = tel.thread_count or 0
        snap.runnable_threads = tel.runnable_threads or 0
        snap.blocked_threads = tel.blocked_threads or 0
        snap.job_count = tel.job_count or 0
        snap.handle_count = tel.handle_count or 0
        snap.iommu_flags = tel.iommu_flags or 0
        snap.uptime_ns = tel.uptime_ns or 0
        snap.ctx_tot = tel.ctx_switches or 0
        snap.sys_tot = tel.syscalls_total or 0
        snap.irq_tot = tel.irqs_total or 0
        snap.blk_r_tot = tel.blk_read_bytes or 0
        snap.blk_w_tot = tel.blk_write_bytes or 0
        snap.blk_ops = tel.blk_ops or 0
        snap.net_rx_tot = tel.net_rx_bytes or 0
        snap.net_tx_tot = tel.net_tx_bytes or 0
        snap.net_rx_pkts = tel.net_rx_pkts or 0
        snap.net_tx_pkts = tel.net_tx_pkts or 0
    end
    return snap
end

function F.update_cpu_and_summary_views(t)
    local r = S.rates
    local core_noun = " Cores"
    if t.cpu_count == 1 then core_noun = " Core" end

    local cpu_pct_str = F.fmt_permille_pct(r.cpu_pm)
    local idle_pct_str = F.fmt_permille_pct(r.idle_pm)
    local mem_pct_str = F.fmt_permille_pct(r.mem_used_pm)
    local mem_used_mib = math.floor((t.mem_used + 524288) / 1048576)
    local mem_total_mib = math.floor((t.mem_total + 524288) / 1048576)
    local disk_tot_bps = r.disk_r_bps + r.disk_w_bps
    local net_tot_bps = r.net_rx_bps + r.net_tx_bps

    -- 1. Bottom Statusbar (Processes tab)
    ui_set_text("sb-cpu", "CPU " .. cpu_pct_str .. " · " .. tostring(t.cpu_count) .. core_noun)
    ui_set_text("sb-ram", "RAM " .. tostring(mem_used_mib) .. " / " .. tostring(mem_total_mib) .. " MiB (" .. mem_pct_str .. ")")
    ui_set_text("sb-disk", "Disk " .. F.fmt_rate_bps(disk_tot_bps))
    ui_set_text("sb-net", "Net " .. F.fmt_rate_bps(net_tot_bps))
    ui_set_text("sb-procs", tostring(t.proc_count) .. " Procs · " .. tostring(t.thread_count) .. " Threads")

    -- 2. Resources Sidebar Live Readouts
    ui_set_text("nav-cpu-1", cpu_pct_str)
    ui_set_text("nav-cpu-2", tostring(t.cpu_count) .. core_noun .. " · " .. t.arch)
    ui_set_text("nav-mem-1", tostring(mem_used_mib) .. " / " .. tostring(mem_total_mib) .. " MiB")
    ui_set_text("nav-mem-2", mem_pct_str .. " In Use")
    ui_set_text("nav-disk-1", F.fmt_rate_bps(disk_tot_bps))
    ui_set_text("nav-net-1", F.fmt_rate_bps(net_tot_bps))
    ui_set_text("nav-net-2", "RX " .. F.fmt_rate_short(r.net_rx_bps) .. " · TX " .. F.fmt_rate_short(r.net_tx_bps) .. " B/s")

    -- 3. Detail View 1: CPU
    ui_set_text("cpu-arch-badge", t.arch .. " · " .. tostring(t.cpu_count) .. core_noun)
    ui_set_text("cpu-util-val", cpu_pct_str)
    ui_set_text("cpu-idle-val", idle_pct_str)
    ui_set_text("cpu-uptime-val", F.fmt_uptime(t.uptime_ns))
    ui_set_text("cpu-cores-val", tostring(t.cpu_count) .. core_noun)
    ui_set_text("cpu-procs-val", F.fmt_int_commas(t.proc_count))
    if S.show_tech then
        ui_set_text("cpu-threads-val", tostring(t.thread_count) .. " (" .. tostring(t.runnable_threads) .. " run / " .. tostring(t.blocked_threads) .. " blk)")
    else
        ui_set_text("cpu-threads-val", F.fmt_int_commas(t.thread_count))
    end
    ui_set_text("cpu-jobs-val", F.fmt_int_commas(t.job_count))
    ui_set_text("cpu-handles-val", F.fmt_int_commas(t.handle_count))
    ui_set_text("cpu-ctx-val", F.fmt_int_commas(r.ctx_s) .. "/s")
    ui_set_text("cpu-ctx-tot", "Total " .. F.fmt_int_commas(t.ctx_tot))
    ui_set_text("cpu-sys-val", F.fmt_int_commas(r.sys_s) .. "/s")
    ui_set_text("cpu-sys-tot", "Total " .. F.fmt_int_commas(t.sys_tot))
    ui_set_text("cpu-irq-val", F.fmt_int_commas(r.irq_s) .. "/s")
    ui_set_text("cpu-irq-tot", "Total " .. F.fmt_int_commas(t.irq_tot))

    local iommu_str = "Standard"
    if t.iommu_flags > 0 then
        if t.arch == "aarch64" then
            iommu_str = "Hardware (SMMUv3)"
        else
            iommu_str = "Hardware (VT-d)"
        end
    end
    ui_set_text("cpu-iommu-val", iommu_str)

    local show_cores = t.cpu_count
    if show_cores > C.MAX_CORES_UI then show_cores = C.MAX_CORES_UI end
    for i = 1, show_cores do
        local idx = tostring(i - 1)
        ui_set_text("cpu-core-pct-" .. idx, F.fmt_permille_pct(r.core_pm[i] or 0))
        ui_set_text("cpu-core-sw-" .. idx, F.fmt_int_commas(r.core_sw_s[i] or 0) .. " sw/s")
    end
    F.update_cores_overflow_footer(t.cpu_count)
end

function F.update_mem_disk_net_views(t)
    local r = S.rates
    local mem_pct_str = F.fmt_permille_pct(r.mem_used_pm)
    local mem_kernel = F.imax(0, t.mem_free - t.mem_admissible)
    local used_frames = math.floor(t.mem_used / 4096)
    local total_frames = math.floor(t.mem_total / 4096)

    -- Detail View 2: Memory
    ui_set_text("mem-total-badge", F.fmt_mib_compact(t.mem_total) .. " Physical")
    ui_set_text("mem-graph-readout", F.fmt_bytes(t.mem_used) .. " / " .. F.fmt_mib_compact(t.mem_total) .. " (" .. mem_pct_str .. ")")
    ui_set_text("mem-comp-pct", mem_pct_str .. " In Use")
    ui_set_value("mem-bar", r.mem_used_pm)
    ui_set_text("mem-leg-used", F.fmt_bytes(t.mem_used))
    ui_set_text("mem-leg-user", F.fmt_bytes(t.mem_user))
    ui_set_text("mem-leg-vmo", F.fmt_bytes(t.mem_vmo))
    ui_set_text("mem-leg-kern", F.fmt_bytes(mem_kernel))
    ui_set_text("mem-leg-avail", F.fmt_bytes(t.mem_free))
    ui_set_text("mem-leg-adm", F.fmt_bytes(t.mem_admissible))
    ui_set_text("mem-used-val", F.fmt_bytes(t.mem_used))
    ui_set_text("mem-free-val", F.fmt_bytes(t.mem_free))
    ui_set_text("mem-admissible-val", F.fmt_bytes(t.mem_admissible))
    ui_set_text("mem-kernel-val", F.fmt_bytes(mem_kernel))
    ui_set_text("mem-user-val", F.fmt_bytes(t.mem_user))
    ui_set_text("mem-vmo-val", F.fmt_bytes(t.mem_vmo))
    ui_set_text("mem-vmo-count-val", F.fmt_int_commas(t.vmo_count))
    ui_set_text("mem-frames-val", F.fmt_int_commas(used_frames) .. " / " .. F.fmt_int_commas(total_frames) .. " × 4 KiB")

    -- Detail View 3: Storage
    ui_set_text("disk-graph-readout", "R " .. F.fmt_rate_bps(r.disk_r_bps) .. " · W " .. F.fmt_rate_bps(r.disk_w_bps))
    ui_set_text("disk-read-rate", F.fmt_rate_bps(r.disk_r_bps))
    ui_set_text("disk-write-rate", F.fmt_rate_bps(r.disk_w_bps))
    ui_set_text("disk-read-total", F.fmt_bytes(t.blk_r_tot))
    ui_set_text("disk-write-total", F.fmt_bytes(t.blk_w_tot))
    ui_set_text("disk-ops-val", F.fmt_int_commas(t.blk_ops) .. " ops")

    -- Detail View 4: Network
    ui_set_text("net-graph-readout", "RX " .. F.fmt_rate_bps(r.net_rx_bps) .. " · TX " .. F.fmt_rate_bps(r.net_tx_bps))
    ui_set_text("net-rx-rate", F.fmt_rate_bps(r.net_rx_bps))
    ui_set_text("net-tx-rate", F.fmt_rate_bps(r.net_tx_bps))
    ui_set_text("net-rx-total", F.fmt_bytes(t.net_rx_tot))
    ui_set_text("net-tx-total", F.fmt_bytes(t.net_tx_tot))
    ui_set_text("net-rx-pkts", F.fmt_int_commas(t.net_rx_pkts))
    ui_set_text("net-tx-pkts", F.fmt_int_commas(t.net_tx_pkts))
end

function F.update_resource_views(tel)
    local snap = F.extract_telemetry_snapshot(tel)
    F.update_cpu_and_summary_views(snap)
    F.update_mem_disk_net_views(snap)
    if S.active_tab == 1 then
        F.render_sidebar_sparklines()
        F.render_resource_hero_graphs()
    end
end

function F.sample_system_telemetry()
    local tel = nil
    if ui_sys_telemetry ~= nil then
        tel = ui_sys_telemetry()
    end

    local dt_ns = 0
    local cpu_count = S.hw.cores or 1
    local is_first = (S.prev_telem == nil)
    local r = S.rates

    if tel == nil or tel.ok == false then
        S.telemetry_available = false
        return 0, cpu_count, is_first
    end

    S.telemetry_available = true
    S.last_telem = tel

    if tel.cpu_count ~= nil and tel.cpu_count > 0 then
        cpu_count = tel.cpu_count
        S.hw.cores = cpu_count
    end
    if tel.mem_total_bytes ~= nil and tel.mem_total_bytes > 0 then
        S.hw.ram_mib = math.floor((tel.mem_total_bytes + 524288) / 1048576)
    end
    if tel.arch_id == 1 then
        S.hw.arch = "x86_64"
    elseif tel.arch_id == 2 then
        S.hw.arch = "aarch64"
    end

    if S.prev_telem ~= nil and tel.uptime_ns ~= nil and S.prev_telem.uptime_ns ~= nil then
        dt_ns = tel.uptime_ns - S.prev_telem.uptime_ns
    end

    if dt_ns > 0 then
        -- Per-core and overall CPU utilization from dynamic cpus[i] busy_ns deltas (1..N cores)
        local sum_busy = 0
        local measured_cores = 0
        local cpus_cur = tel.cpus
        local cpus_prev = S.prev_telem.cpus
        for i = 1, cpu_count do
            local cpm = 0
            local csw = 0
            local csys = 0
            local cirq = 0
            if cpus_cur ~= nil and cpus_prev ~= nil and cpus_cur[i] ~= nil and cpus_prev[i] ~= nil then
                measured_cores = measured_cores + 1
                local cur_c = cpus_cur[i]
                local prev_c = cpus_prev[i]
                local db = (cur_c.busy_ns or 0) - (prev_c.busy_ns or 0)
                if db < 0 then db = 0 end
                sum_busy = sum_busy + db
                cpm = F.busy_to_permille(db, dt_ns)

                local ds = (cur_c.switches or 0) - (prev_c.switches or 0)
                if ds < 0 then ds = 0 end
                csw = F.rate_per_sec(ds, dt_ns)

                local dsy = (cur_c.syscalls or 0) - (prev_c.syscalls or 0)
                if dsy < 0 then dsy = 0 end
                csys = F.rate_per_sec(dsy, dt_ns)

                local dirq = (cur_c.irqs or 0) - (prev_c.irqs or 0)
                if dirq < 0 then dirq = 0 end
                cirq = F.rate_per_sec(dirq, dt_ns)
            end
            r.core_pm[i] = cpm
            r.core_sw_s[i] = csw
            r.core_sys_s[i] = csys
            r.core_irq_s[i] = cirq
            if i <= C.MAX_CORES_UI then
                F.push_hist(S.core_hist[i], cpm)
            end
        end

        local denom_cores = measured_cores
        if denom_cores <= 0 then denom_cores = cpu_count end
        local overall_pm = F.busy_to_permille(sum_busy, dt_ns * denom_cores)
        r.cpu_pm = overall_pm
        r.idle_pm = 1000 - overall_pm
        F.push_hist(S.hist.cpu, overall_pm)

        r.ctx_s = F.rate_per_sec((tel.ctx_switches or 0) - (S.prev_telem.ctx_switches or 0), dt_ns)
        r.sys_s = F.rate_per_sec((tel.syscalls_total or 0) - (S.prev_telem.syscalls_total or 0), dt_ns)
        r.irq_s = F.rate_per_sec((tel.irqs_total or 0) - (S.prev_telem.irqs_total or 0), dt_ns)

        r.disk_r_bps = F.rate_per_sec((tel.blk_read_bytes or 0) - (S.prev_telem.blk_read_bytes or 0), dt_ns)
        r.disk_w_bps = F.rate_per_sec((tel.blk_write_bytes or 0) - (S.prev_telem.blk_write_bytes or 0), dt_ns)
        r.net_rx_bps = F.rate_per_sec((tel.net_rx_bytes or 0) - (S.prev_telem.net_rx_bytes or 0), dt_ns)
        r.net_tx_bps = F.rate_per_sec((tel.net_tx_bytes or 0) - (S.prev_telem.net_tx_bytes or 0), dt_ns)

        F.push_hist(S.hist.disk_r, r.disk_r_bps)
        F.push_hist(S.hist.disk_w, r.disk_w_bps)
        F.push_hist(S.hist.net_rx, r.net_rx_bps)
        F.push_hist(S.hist.net_tx, r.net_tx_bps)
    elseif is_first then
        -- Tick 0 baseline: honest 0.0% CPU / 0 B/s rate point immediately alongside live RAM/uptime/procs
        r.cpu_pm = 0
        r.idle_pm = 1000
        r.ctx_s = 0
        r.sys_s = 0
        r.irq_s = 0
        r.disk_r_bps = 0
        r.disk_w_bps = 0
        r.net_rx_bps = 0
        r.net_tx_bps = 0
        for i = 1, cpu_count do
            r.core_pm[i] = 0
            r.core_sw_s[i] = 0
            r.core_sys_s[i] = 0
            r.core_irq_s[i] = 0
            if i <= C.MAX_CORES_UI then
                F.push_hist(S.core_hist[i], 0)
            end
        end
        F.push_hist(S.hist.cpu, 0)
        F.push_hist(S.hist.disk_r, 0)
        F.push_hist(S.hist.disk_w, 0)
        F.push_hist(S.hist.net_rx, 0)
        F.push_hist(S.hist.net_tx, 0)
    end

    local mem_tot = tel.mem_total_bytes or 0
    if mem_tot > 0 then
        r.mem_used_pm = F.clamp(math.floor(((tel.mem_used_bytes or 0) * 1000) / mem_tot), 0, 1000)
        r.mem_user_pm = F.clamp(math.floor(((tel.mem_user_bytes or 0) * 1000) / mem_tot), 0, 1000)
    else
        r.mem_used_pm = 0
        r.mem_user_pm = 0
    end
    F.push_hist(S.hist.mem_used, r.mem_used_pm)
    F.push_hist(S.hist.mem_user, r.mem_user_pm)

    local dhz = S.hw.display_hz or 0
    local disp_pm = 0
    if dhz > 0 then
        local hz_cap = 120
        if dhz > 120 then hz_cap = 240 end
        disp_pm = F.clamp(math.floor((dhz * 1000) / hz_cap), 0, 1000)
    end
    F.push_hist(S.hist.disp, disp_pm)

    S.prev_telem = tel
    return dt_ns, cpu_count, is_first
end

function F.sample_proc_list(dt_ns, cpu_count, is_first)
    local raw_procs = nil
    if ui_proc_list ~= nil then
        raw_procs = ui_proc_list()
    end

    if raw_procs == nil then
        S.procs = {}
        return
    end

    S.telemetry_available = true
    local alive = {}
    local next_list = {}

    for i = 1, #raw_procs do
        local rp = raw_procs[i]
        local pid = rp.pid or 0
        alive[pid] = true

        local cur_cpu_ns = rp.cpu_ns or 0
        local pm = S.proc_last_cpu_pm[pid] or 0
        if S.prev_procs[pid] ~= nil and dt_ns > 0 then
            local d_cpu = cur_cpu_ns - S.prev_procs[pid]
            if d_cpu < 0 then d_cpu = 0 end
            pm = F.busy_to_permille(d_cpu, dt_ns * cpu_count)
            S.proc_last_cpu_pm[pid] = pm
        elseif S.prev_procs[pid] == nil then
            pm = 0
            S.proc_last_cpu_pm[pid] = 0
        end
        S.prev_procs[pid] = cur_cpu_ns

        local phist = S.proc_hist[pid]
        if phist == nil then
            phist = F.make_zero_hist()
            S.proc_hist[pid] = phist
        end
        if dt_ns > 0 or is_first then
            F.push_hist(phist, pm)
        end

        local pname = F.trim(rp.name or "")
        if pname == "" then
            pname = "proc-" .. tostring(pid)
        end
        local role, icon, matched_app, role_desc = F.classify_process(pname, pid)
        local running = (rp.running == true)
        local st_word = running and "running active" or "idle blocked"

        table.insert(next_list, {
            pid = pid,
            job_id = rp.job_id or 0,
            name = pname,
            name_low = string.lower(pname),
            role = role,
            icon = icon,
            matched_app = matched_app,
            role_desc = role_desc,
            cpu_ns = cur_cpu_ns,
            cpu_pm = pm,
            mem_bytes = rp.mem_bytes or 0,
            job_mem_limit = rp.job_mem_limit or 0,
            vma_count = rp.vma_count or 0,
            threads = rp.threads or 0,
            handles = rp.handles or 0,
            running = running,
            state = rp.state or 0,
            search_blob = string.lower(pname .. " " .. tostring(pid) .. " " .. role .. " " .. st_word),
        })
    end

    -- Prune exited PIDs so history tables stay bounded
    local dead = {}
    for pid, _ in pairs(S.prev_procs) do
        if not alive[pid] then
            table.insert(dead, pid)
        end
    end
    for i = 1, #dead do
        local dpid = dead[i]
        S.prev_procs[dpid] = nil
        S.proc_hist[dpid] = nil
        S.proc_last_cpu_pm[dpid] = nil
    end

    S.procs = next_list
end

function F.sample_now(force_list_rebuild)
    S.tick = S.tick + 1
    if S.hw.display_w == 0 then
        F.refresh_sys_info()
    end
    local dt_ns, cpu_count, is_first = F.sample_system_telemetry()
    F.sample_proc_list(dt_ns, cpu_count, is_first)
    F.render_process_list(force_list_rebuild == true)
    F.update_resource_views(S.last_telem)
end

-- ----------------------------------------------------------------------------
-- Navigation, View Switching & Action Helpers
-- ----------------------------------------------------------------------------

function F.set_inspector_open(open, skip_save)
    S.inspector_open = (open == true)
    if S.inspector_open then
        ui_remove_class("inspector-pane", "hidden")
        ui_set_icon("btn-toggle-info", "pane-hide-symbolic")
        ui_add_class("btn-toggle-info", "info-active")
    else
        ui_add_class("inspector-pane", "hidden")
        ui_set_icon("btn-toggle-info", "pane-show-symbolic")
        ui_remove_class("btn-toggle-info", "info-active")
    end
    F.sync_pref_items()
    F.sync_menu_state()
    if not skip_save then
        F.save_prefs()
    end
end

function F.set_cpu_mode(idx, skip_graph_render, skip_save)
    if idx ~= 0 and idx ~= 1 then
        return
    end
    S.cpu_mode = idx
    ui_set_value("cpu-view-mode", idx)
    if idx == 0 then
        ui_set_active("cpu-graph-stack", "cpu-overall-pane")
    else
        ui_set_active("cpu-graph-stack", "cpu-cores-pane")
    end
    if not skip_graph_render and S.active_tab == 1 then
        F.render_resource_hero_graphs()
    end
    F.sync_pref_items()
    if not skip_save then
        F.save_prefs()
    end
end

function F.apply_tech_visibility()
    local hide = not S.show_tech
    ui_set_class("insp-tech-grid", "hidden", hide)
    ui_set_class("insp-app-tech", "hidden", hide)
    ui_set_class("cpu-tech-grid", "hidden", hide)
    for i = 0, C.MAX_CORES_UI - 1 do
        ui_set_class("cpu-core-sw-" .. tostring(i), "hidden", hide)
    end
    ui_set_class("mem-comp-tech", "hidden", hide)
    ui_set_class("mem-tech-grid", "hidden", hide)
    ui_set_class("gfs-mode-badge", "hidden", hide)
    ui_set_class("disk-tech-grid", "hidden", hide)
    ui_set_class("net-stack-badge", "hidden", hide)
    ui_set_class("net-tech-grid", "hidden", hide)
    if S.show_tech then
        ui_set_text("mem-graph-caption", "Solid: In Use · Dashed: User Committed")
    else
        ui_set_text("mem-graph-caption", "Memory usage over the last 60 seconds")
    end
end

function F.set_show_tech(enabled, skip_save)
    S.show_tech = (enabled == true)
    S.last_insp_caps_pid = nil
    F.apply_tech_visibility()
    F.render_inspector(F.get_selected_proc())
    F.render_display_view()
    F.update_storage_summary_text()
    if S.last_telem ~= nil then
        F.update_resource_views(S.last_telem)
    elseif S.active_tab == 1 then
        F.render_resource_hero_graphs()
    end
    F.sync_pref_items()
    F.sync_menu_state()
    if not skip_save then
        F.save_prefs()
    end
end

function F.switch_tab(idx, skip_graph_render)
    if idx ~= 0 and idx ~= 1 then
        return
    end
    S.active_tab = idx
    ui_set_value("mon-tabs", idx)
    ui_set_active("mon-stack", C.TAB_PAGES[idx + 1])

    if idx == 0 then
        ui_remove_class("proc-search", "hidden")
        ui_remove_class("proc-statusbar", "hidden")
    else
        ui_focus(nil)
        ui_add_class("proc-search", "hidden")
        ui_add_class("proc-statusbar", "hidden")
        if not skip_graph_render then
            F.render_sidebar_sparklines()
            F.render_resource_hero_graphs()
        end
    end
end

function F.select_resource(idx, skip_graph_render)
    if idx < 1 or idx > #C.RES_PAGES then
        return
    end
    S.active_res = idx
    ui_set_active("res-stack", C.RES_PAGES[idx])
    if ui_scroll_to ~= nil then
        ui_scroll_to("res-detail-scroll", 0)
    end
    for i = 1, #C.RES_NAV_IDS do
        if i == idx then
            ui_add_class(C.RES_NAV_IDS[i], "res-nav-active")
        else
            ui_remove_class(C.RES_NAV_IDS[i], "res-nav-active")
        end
    end
    if idx == 3 and not S.gfs_full_scanned and not skip_graph_render then
        F.refresh_storage(C.MAX_SCAN_DIRS_FULL)
    end
    if not skip_graph_render and S.active_tab == 1 then
        F.render_resource_hero_graphs()
    end
end

function F.toggle_sort(col)
    if S.sort_col == col then
        S.sort_asc = not S.sort_asc
    else
        S.sort_col = col
        if col == "cpu" or col == "mem" or col == "threads" or col == "state" then
            S.sort_asc = false
        else
            S.sort_asc = true
        end
    end
    F.render_process_list(true)
end

function F.build_proc_details_text(p)
    if p == nil then
        return ""
    end
    local quota_str = "Unlimited"
    if p.job_mem_limit > 0 then
        quota_str = F.fmt_bytes(p.job_mem_limit)
    end
    local line = p.name .. " (PID " .. tostring(p.pid) .. ", Job " .. tostring(p.job_id) .. ")" ..
        " · Role: " .. p.role ..
        " · CPU: " .. F.fmt_permille_pct(p.cpu_pm) .. " (" .. F.fmt_cpu_time(p.cpu_ns) .. ")" ..
        " · Memory: " .. F.fmt_bytes(p.mem_bytes) .. " (Quota " .. quota_str .. ")" ..
        " · Threads: " .. tostring(p.threads) ..
        " · Handles: " .. tostring(p.handles) .. "/128" ..
        " · VMAs: " .. tostring(p.vma_count)
    if p.matched_app ~= nil then
        line = line .. " · Bundle: " .. p.matched_app.path
    end
    return line
end

function F.build_system_summary_text()
    local core_noun = " cores"
    if S.hw.cores == 1 then core_noun = " core" end
    local mem_used_str = "0 MiB"
    if S.last_telem ~= nil and S.last_telem.mem_used_bytes ~= nil then
        mem_used_str = F.fmt_bytes(S.last_telem.mem_used_bytes)
    end
    return "Ruby OS " .. S.hw.version .. " (" .. S.hw.arch .. ") · " ..
        tostring(S.hw.cores) .. core_noun .. " (" .. F.fmt_permille_pct(S.rates.cpu_pm) .. " CPU) · " ..
        "RAM " .. mem_used_str .. " / " .. tostring(S.hw.ram_mib) .. " MiB · " ..
        "Storage " .. F.fmt_bytes(S.gfs.used_bytes) .. " (" .. S.gfs.pct_str .. ") · " ..
        tostring(#S.procs) .. " running processes"
end

function F.launch_proc_app(p)
    if p == nil or p.matched_app == nil then
        return
    end
    ui_launch_app(p.matched_app.path)
    ui_show_toast("Launching " .. p.matched_app.display_name .. " (" .. p.matched_app.path .. ")")
end

function F.refresh_all(storage_scan_limit)
    F.refresh_sys_info()
    F.refresh_app_registry()
    F.refresh_storage(storage_scan_limit or C.MAX_SCAN_DIRS_FULL)
    F.sample_now(true)
end

-- ============================================================================
-- Declarative UIML & Milotic Runtime Event Callbacks (Global Entrypoints)
-- ============================================================================

function on_sample_tick()
    if S.paused then
        return
    end
    F.sample_now(false)
end

function on_tab_change(idx)
    F.switch_tab(idx, false)
end

function on_toggle_pause()
    F.set_paused(not S.paused)
end

function on_refresh()
    F.refresh_all(C.MAX_SCAN_DIRS_FULL)
    ui_show_toast("Updated")
end

function on_rescan_storage()
    F.refresh_storage(C.MAX_SCAN_DIRS_FULL)
    ui_show_toast("Storage scan complete")
end

function on_search_input(val)
    S.search_query = val or ""
    F.render_process_list(true)
end

function on_search_submit(val)
    if val ~= nil then
        S.search_query = val
        F.render_process_list(true)
    end
    ui_focus(nil)
end

function on_clear_search()
    S.search_query = ""
    ui_set_value("proc-search", "")
    ui_focus(nil)
    F.render_process_list(true)
end

function on_sort_name()    F.toggle_sort("name")    end
function on_sort_pid()     F.toggle_sort("pid")     end
function on_sort_cpu()     F.toggle_sort("cpu")     end
function on_sort_mem()     F.toggle_sort("mem")     end
function on_sort_threads() F.toggle_sort("threads") end
function on_sort_state()   F.toggle_sort("state")   end

function on_res_nav_cpu()     F.select_resource(1, false) end
function on_res_nav_mem()     F.select_resource(2, false) end
function on_res_nav_storage() F.select_resource(3, false) end
function on_res_nav_net()     F.select_resource(4, false) end
function on_res_nav_display() F.select_resource(5, false) end

function on_cpu_view_change(idx)
    F.set_cpu_mode(idx, false, false)
end

function on_select_row(a, b)
    local idx = nil
    if type(b) == "string" and S.row_id_to_index[b] ~= nil then
        idx = S.row_id_to_index[b]
    elseif type(a) == "number" then
        idx = a + 1
    elseif type(a) == "string" and S.row_id_to_index[a] ~= nil then
        idx = S.row_id_to_index[a]
    end
    if idx ~= nil then
        F.select_visible_index(idx, false)
    end
end

function on_launch_row(row_id)
    local idx = S.row_id_to_index[row_id]
    if idx ~= nil and S.visible_procs[idx] ~= nil then
        F.select_visible_index(idx, false)
        F.launch_proc_app(S.visible_procs[idx])
    end
end

function on_launch_selected()
    local p = F.get_selected_proc()
    F.launch_proc_app(p)
end

function on_copy_selected_details()
    local p = F.get_selected_proc()
    if p == nil then
        return
    end
    ui_clipboard_copy(F.build_proc_details_text(p))
    ui_show_toast("Copied details for " .. p.name .. " (PID " .. tostring(p.pid) .. ")")
end

function on_toggle_inspector()
    F.set_inspector_open(not S.inspector_open)
end

function on_toggle_tech()
    F.set_show_tech(not S.show_tech)
    if S.show_tech then
        ui_show_toast("Technical details shown")
    else
        ui_show_toast("Technical details hidden")
    end
end

function on_row_context_menu(row_id, x_pt, y_pt)
    local idx = S.row_id_to_index[row_id]
    if idx == nil or S.visible_procs[idx] == nil then
        return
    end
    F.select_visible_index(idx, false)
    local p = S.visible_procs[idx]
    S.context_menu_pid = p.pid

    local insp_label = S.inspector_open and "Hide Inspector" or "Show Inspector"
    local insp_icon = S.inspector_open and "pane-hide-symbolic" or "pane-show-symbolic"

    local items = {}
    if p.matched_app ~= nil then
        table.insert(items, { id = "launch", label = "Launch " .. p.matched_app.display_name, icon = "system-run-symbolic", accel = "Enter" })
    end
    table.insert(items, { id = "inspect", label = insp_label, icon = insp_icon, accel = "Ctrl+I" })
    table.insert(items, "-")
    table.insert(items, { id = "copy_details", label = "Copy Process Details", icon = "edit-copy-symbolic" })

    ui_show_menu(x_pt, y_pt, items, "on_row_menu_action")
end

function on_row_menu_action(item_id)
    local p = nil
    if S.context_menu_pid ~= nil then
        for i = 1, #S.visible_procs do
            if S.visible_procs[i].pid == S.context_menu_pid then
                p = S.visible_procs[i]
                break
            end
        end
    end
    if p == nil then
        p = F.get_selected_proc()
    end
    if item_id == "launch" then
        F.launch_proc_app(p)
    elseif item_id == "inspect" then
        on_toggle_inspector()
    elseif item_id == "copy_details" and p ~= nil then
        ui_clipboard_copy(F.build_proc_details_text(p))
        ui_show_toast("Copied details for " .. p.name)
    end
end

function on_open_menu()
    local pause_label = S.paused and "Resume Live Updates" or "Pause Live Updates"
    local pause_icon = S.paused and "media-playback-start-symbolic" or "media-playback-pause-symbolic"

    local items = {
        { id = "toggle_pause",   label = pause_label,            icon = pause_icon,                   accel = "Ctrl+P" },
        { id = "refresh",        label = "Refresh",              icon = "view-refresh-symbolic",      accel = "Ctrl+R" },
        { id = "rescan_storage", label = "Refresh Storage Scan", icon = "drive-harddisk-symbolic",    accel = "F5"     },
        "-",
        { id = "copy_summary",   label = "Copy System Summary",  icon = "edit-copy-symbolic" },
        "-",
        { id = "preferences",    label = "Preferences…",         icon = "preferences-system-symbolic", accel = "Ctrl+," },
        { id = "about",          label = "About System Monitor", icon = "dialog-information-symbolic" },
    }

    ui_show_menu("btn-menu", items, "on_menu_action", { placement = "bottom-end", offset = { 0, 4 } })
end

function on_menu_action(item_id)
    if item_id == "toggle_pause" then
        on_toggle_pause()
    elseif item_id == "refresh" then
        on_refresh()
    elseif item_id == "rescan_storage" then
        on_rescan_storage()
    elseif item_id == "copy_summary" then
        on_about_copy()
    elseif item_id == "preferences" then
        if app ~= nil and app.open_preferences ~= nil then
            app:open_preferences()
        end
    elseif item_id == "about" then
        F.open_about_dialog()
    end
end

function on_about_copy()
    ui_clipboard_copy(F.build_system_summary_text())
    ui_show_toast("Copied system summary")
end

function on_appearance_changed(theme, accent, scale_q16)
    F.refresh_sys_info()
    if theme ~= nil then
        S.hw.theme = theme
        F.apply_theme_classes(theme == 1)
    end
    if accent ~= nil then
        S.hw.accent = accent
    end
    if scale_q16 ~= nil and scale_q16 > 0 then
        S.hw.scale_q16 = scale_q16
        F.render_display_view()
    end
end

function on_key(key, mods)
    local ctrl = F.has_mod(mods, C.MOD_CTRL)

    if ctrl and key == "q" then
        ui_close()
    elseif ctrl and key == "," then
        if app ~= nil and app.open_preferences ~= nil then
            app:open_preferences()
        end
    elseif key == "f5" or (ctrl and key == "r") then
        on_refresh()
    elseif key == "f10" then
        on_open_menu()
    elseif ctrl and key == "p" then
        on_toggle_pause()
    elseif key == "space" and S.active_tab == 1 then
        on_toggle_pause()
    elseif ctrl and key == "f" then
        if S.active_tab ~= 0 then
            F.switch_tab(0, false)
        end
        ui_focus("proc-search")
    elseif ctrl and key == "i" then
        if S.active_tab == 0 then
            on_toggle_inspector()
        end
    elseif ctrl and key == "d" then
        on_toggle_tech()
    elseif key == "1" then
        F.switch_tab(0, false)
    elseif key == "2" then
        F.switch_tab(1, false)
    elseif key == "escape" then
        if S.search_query ~= "" then
            on_clear_search()
        elseif S.active_tab == 0 and S.inspector_open then
            F.set_inspector_open(false)
        end
    elseif S.active_tab == 0 and #S.visible_procs > 0 then
        local _, cur_idx = F.get_selected_proc()
        if cur_idx == 0 then cur_idx = 1 end
        if key == "up" then
            F.select_visible_index(cur_idx - 1, true)
        elseif key == "down" then
            F.select_visible_index(cur_idx + 1, true)
        elseif key == "home" then
            F.select_visible_index(1, true)
        elseif key == "end" then
            F.select_visible_index(#S.visible_procs, true)
        elseif key == "enter" then
            on_launch_selected()
        end
    end
end

-- ============================================================================
-- Global Menu Bar & Multi-Window Preferences (`app:menu`)
-- ============================================================================

function F.setup_global_menu()
    if app == nil or app.menu == nil then
        return
    end

    local pref_sample = {
        section = "Sampling",
        key = "sample_ms",
        label = "Update Interval",
        description = "How often live CPU, memory, and process metrics refresh",
        type = "choice",
        options = C.SPEED_CHOICE_LABELS,
        value = F.speed_ms_to_choice_idx(S.sample_ms),
        on_change = function(idx)
            local ms = C.SPEED_CHOICE_MS[(idx or 1) + 1] or 1000
            F.set_sample_speed(ms, false)
        end,
    }
    local pref_tech = {
        section = "Display",
        key = "show_tech",
        label = "Show Technical Details",
        description = "Show Job Quota, Handles, VMAs, and Bundle Path in views",
        type = "switch",
        value = (S.show_tech == true),
        on_change = function(v)
            F.set_show_tech(v == true, false)
        end,
    }
    local pref_inspector = {
        key = "inspector_open",
        label = "Process Inspector Drawer",
        description = "Show the side inspector drawer for the selected process",
        type = "switch",
        value = (S.inspector_open == true),
        on_change = function(v)
            F.set_inspector_open(v == true, false)
        end,
    }
    local pref_cores = {
        key = "cpu_per_core",
        label = "Show Per-Core CPU Bars",
        description = "Display per-core logical CPU graphs in the Resources view",
        type = "switch",
        value = (S.cpu_mode == 1),
        on_change = function(v)
            F.set_cpu_mode(v and 1 or 0, false, false)
        end,
    }

    S.pref_items = {
        sample_ms = pref_sample,
        show_tech = pref_tech,
        inspector_open = pref_inspector,
        cpu_per_core = pref_cores,
    }

    app:menu({
        single_window = true,
        about = function()
            F.open_about_dialog()
        end,
        preferences = {
            title = "System Monitor Preferences",
            width = 480,
            height = 380,
            items = {
                pref_sample,
                pref_tech,
                pref_inspector,
                pref_cores,
            },
        },
        help = {
            title = "System Monitor Help",
            sections = {
                {
                    heading = "Processes & Inspector",
                    body = "Search live processes by name, PID, or role with Ctrl+F, click any column header to sort, and press Ctrl+I to toggle the Process Inspector drawer.",
                },
                {
                    heading = "Live Resource Graphs",
                    body = "Switch to the Resources tab (Ctrl+2) for live CPU, Memory, GeodeFS Storage, Network, and Display telemetry. Press Ctrl+P to pause or resume sampling.",
                },
                {
                    heading = "Preferences & Technical Telemetry",
                    body = "Open Preferences (Ctrl+,) to change the sampling interval, toggle per-core CPU graphs, or reveal Job Quota, Handles, VMAs, and Bundle Path details.",
                },
            },
        },
        standard = {
            edit = {
                undo = false,
                redo = false,
                cut = false,
                paste = false,
                select_all = false,
                copy = {
                    label = "Copy Process Details",
                    shortcut = "Ctrl+C",
                    on_action = function()
                        on_copy_selected_details()
                    end,
                },
                find = {
                    label = "Find Process...",
                    shortcut = "Ctrl+F",
                    on_action = function()
                        if S.active_tab ~= 0 then
                            F.switch_tab(0, false)
                        end
                        ui_focus("proc-search")
                    end,
                },
            },
            view = {
                refresh = {
                    label = "Refresh",
                    shortcut = "Ctrl+R",
                    on_action = function()
                        on_refresh()
                    end,
                },
                sidebar = {
                    label = "Process Inspector Drawer",
                    shortcut = "Ctrl+I",
                    checked = (S.inspector_open == true),
                    on_action = function()
                        if S.active_tab ~= 0 then
                            F.switch_tab(0, false)
                            F.set_inspector_open(true, false)
                        else
                            on_toggle_inspector()
                        end
                    end,
                },
            },
        },
        menus = {
            {
                id = "monitor",
                title = "Monitor",
                items = {
                    {
                        id = "processes",
                        label = "Processes",
                        shortcut = "Ctrl+1",
                        on_action = function()
                            F.switch_tab(0, false)
                        end,
                    },
                    {
                        id = "resources",
                        label = "Resources",
                        shortcut = "Ctrl+2",
                        on_action = function()
                            F.switch_tab(1, false)
                        end,
                    },
                    { separator = true },
                    {
                        id = "pause",
                        label = "Pause Live Updates",
                        shortcut = "Ctrl+P",
                        checked = (S.paused == true),
                        on_action = function()
                            on_toggle_pause()
                        end,
                    },
                    {
                        id = "tech",
                        label = "Show Technical Details",
                        shortcut = "Ctrl+D",
                        checked = (S.show_tech == true),
                        on_action = function()
                            on_toggle_tech()
                        end,
                    },
                    {
                        id = "rescan_storage",
                        label = "Refresh Storage Scan",
                        shortcut = "F5",
                        on_action = function()
                            on_rescan_storage()
                        end,
                    },
                    { separator = true },
                    {
                        id = "copy_summary",
                        label = "Copy System Summary",
                        on_action = function()
                            on_about_copy()
                        end,
                    },
                },
            },
        },
    })
    S.menu_ready = true
end

-- ============================================================================
-- Initial Load: Persisted Preferences, Processes View & Live Sampling
-- ============================================================================

F.init_histories()
F.load_prefs()
F.apply_tech_visibility()
F.set_inspector_open(S.inspector_open, true)
F.set_cpu_mode(S.cpu_mode, true, true)
F.select_resource(1, true)
F.switch_tab(0, true)
F.refresh_all(C.MAX_SCAN_DIRS_INIT)
F.arm_timer()
F.setup_global_menu()

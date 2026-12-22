local _, addon = ...
local UI = SwicUI
local db, panel, openSettings, refresh, measure
local countdown, ticker, deadline
local duration = 60
local icon = "Interface\\AddOns\\LeashViolation\\Paw"
local tabs = {"History", "Settings"}

local function logo(parent, x, y, size)
    local badge = parent:CreateTexture(nil, "ARTWORK")
    badge:SetPoint("TOPLEFT", x, -y)
    badge:SetSize(size, size)
    badge:SetTexture(icon)
end

local function timestamp(at, now)
    local age = now - at
    if age < 0 or age >= 30 * 60 then return date("%H:%M:%S", at) end
    if age < 60 then
        return age..(age == 1 and " second ago" or " seconds ago"), 1
    end
    local minutes = math.floor(age / 60)
    return minutes..(minutes == 1 and " minute ago" or " minutes ago"), 60 - age % 60
end

local function stopRefresh()
    if refresh then refresh:Cancel(); refresh = nil end
end

-- Reserve the full time column. Shorten only the mob name, never the
-- pack size, and leave the saved names intact for the tooltip.
local function packName(name, extra)
    local m = panel.theme.metrics
    local room = m.width - m.padding - m.valueWidth - m.rowText - 8
    local suffix = " + "..extra
    local prefix = panel.theme.housing and "<" or ""
    panel.ui.readout(measure, "readout", prefix..name..suffix)
    if measure:GetUnboundedStringWidth() <= room then return name..suffix end
    repeat
        name = name:gsub("[^\128-\191][\128-\191]*$", "")
        panel.ui.readout(measure, "readout", prefix..name.."…"..suffix)
    until name == "" or measure:GetUnboundedStringWidth() <= room
    return name.."…"..suffix
end

local function renderHistory(start)
    stopRefresh()
    local rows, now, delay = {}, time()
    for i, pull in ipairs(db.history) do
        local value, wait = timestamp(pull.at, now)
        if wait and (not delay or wait < delay) then delay = wait end
        local extra = #pull.mobs - 1
        local detail = date("%d %b %Y", pull.at).."  ·  "..pull.pet
        local tip = table.concat(pull.mobs, "\n")
        if pull.owner then
            tip = detail.."  ·  "..pull.owner.."\n"..tip
            detail = pull.owner.."  ·  "..(pull.pet == "Butt pulled" and "Butt pulled" or "Pet pull")
        end
        rows[i] = {
            key = i, label = pull.mobs[1], tip = tip,
            name = extra > 0 and packName(pull.mobs[1], extra) or nil,
            detail = detail, value = value,
            icon = "I", color = panel.theme.colors.gold,
        }
    end
    panel:Render({{key = "pulls", rows = rows}}, {
        start = start, compact = true, flat = true, empty = "No side pulls recorded.",
    })
    -- Only wake when the next visible age changes. Leave the drawer animation alone.
    if delay then
        refresh = C_Timer.NewTimer(delay, function()
            refresh = nil
            if panel:IsShown() and not panel:IsClosing() then renderHistory(start) end
        end)
    end
end

local function draw()
    local drawer = db.enabled.drawer
    local before = drawer and panel:IsShown() and panel:GetHeight()
    local transition = panel:Restore()
    local start = panel:Layout(1, drawer)
    panel:LayoutSearch(start, false)
    panel.foot:Hide()
    renderHistory(start)
    if transition then panel:Reveal(transition)
    elseif before and before~=panel:GetHeight() then panel:Slide(before,panel:GetHeight()) end
end

-- Only a drawer opened by a pull owns a deadline. Keep this independent
-- of the combat scanner, the age labels and SwicUI's slide animation.
local function cancelCountdown()
    if not ticker then return end
    ticker:Cancel()
    ticker, deadline = nil, nil
    countdown:Hide()
end

local function updateCountdown()
    if not deadline or panel:IsClosing() or not panel:IsShown() then
        cancelCountdown()
        return
    end
    local remaining = deadline - GetTime()
    if remaining <= 0 then
        cancelCountdown()
        panel:Slide(panel:GetHeight(), 0)
        return
    end

    -- Use the drawer's progress strip without SwicUI's numeric counter.
    local bar, theme = panel.bar, panel.theme
    local m = theme.metrics
    local inset = theme.artistic and theme.frame.rim or 0
    local fraction = remaining / duration
    countdown:ClearAllPoints()
    if bar.side then
        local left = bar.side == "LEFT"
        countdown:SetPoint(left and "BOTTOMRIGHT" or "BOTTOMLEFT", left and -inset or inset, inset)
        countdown:SetSize(m.progress, math.max(1, m.sideHeight * fraction))
    else
        countdown:SetPoint(bar.growsUp and "TOPLEFT" or "BOTTOMLEFT", inset, bar.growsUp and -inset or inset)
        countdown:SetSize(math.max(1, m.width * fraction), m.progress)
    end
end

local function open(index, peek)
    if index == 2 then
        openSettings()
        return
    end
    if not peek and panel.ClaimDrawer and panel:ClaimDrawer() then return end
    cancelCountdown()
    if panel:IsShown() and not panel:IsClosing() then
        if db.enabled.drawer then panel:Slide(panel:GetHeight(), 0) else panel:Hide() end
    else
        local closed = not panel:IsShown()
        if db.enabled.drawer then panel.bar:PointChevron(true) end
        draw()
        panel:Show()
        if closed and db.enabled.drawer then panel:Slide(0, panel:GetHeight()) end
    end
end

-- SwicUI registers floating panels both at creation and on mode changes.
local function keepOpen()
    for i = #UISpecialFrames, 1, -1 do
        local name = UISpecialFrames[i]
        if name == "LeashViolationPanel" or name == "LeashViolationSettingsPanel" then
            table.remove(UISpecialFrames, i)
        end
    end
end

function addon.setDrawer(enabled)
    cancelCountdown()
    if panel:IsClosing() then panel:Hide() end
    panel:SetDrawer(enabled)
    keepOpen()
    if enabled then panel.bar:PointChevron(panel:IsShown()) end
    if panel:IsShown() then draw() end
end

function addon.login()
    LeashViolationDB = LeashViolationDB or {history = {}, enabled = {}, classTheme = true}
    db = LeashViolationDB
    db.enabled.drawer = db.enabled.drawer ~= false
    if db.enabled.minimap == nil then db.enabled.minimap = false end
    local _, class = UnitClass("player")
    if db.classTheme and UI.hasTheme(class) then
        db.theme = db.theme and db.theme:match(":art$") and UI.variants[class].id or class
    end
    local opts = {
        id = "LeashViolation", title = "Leash Violation", tabs = tabs, standalone = true,
        sideDrawers = true, hoverExpand = true, brand = "Leash Violation",
        drawerBackground = UI.media.."Skies\\citadel",
        hidden = function()
            cancelCountdown()
            stopRefresh()
            panel.bar:PointChevron(false)
        end,
        open = open, select = open, logo = logo, icon = icon,
        redraw = function()
            if not db.enabled.drawer or panel.bar.expanded then draw() else panel:Hide() end
        end,
        minimapTip = "Left-click: history. Right-click: settings.",
    }
    panel = UI.new(opts, db)
    countdown = panel.ui.fill(panel.bar, 0, 0, 1, panel.theme.metrics.progress, panel.theme.colors.mint, "OVERLAY")
    countdown:Hide()
    measure = panel.ui.label(panel, 0, 0, 1, 1, "name", panel.theme.colors.white)
    measure:Hide()
    openSettings = addon.settings(db, panel, opts, class)
    panel.bar:SetShown(db.enabled.drawer)
    keepOpen()
    SLASH_LEASHVIOLATION1 = "/leash"
    SlashCmdList.LEASHVIOLATION = function(text)
        local command = (text or ""):lower():match("^%s*(.-)%s*$")
        if not addon.traceCommand(command) then open(command == "settings" and 2 or nil) end
    end
end

function addon.record(mob, pet, pull, owner)
    local fresh = not pull
    if pull then
        table.insert(pull.mobs, mob)
    else
        pull = {at = time(), pet = pet or "Butt pulled", owner = owner, mobs = {mob}}
        local prefix = owner and owner..": " or ""
        addon.alert(prefix..(pet and "Possible pet pull: "..mob.." on "..pet or "Butt pulled: "..mob))
    end
    -- A fourth source can evict a pack while it is still gaining mobs.
    local history = db.history
    if pull ~= history[1] and pull ~= history[2] and pull ~= history[3] then
        table.insert(history, 1, pull)
        history[4] = nil
    end
    local closed = not panel:IsShown() or panel:IsClosing()
    -- A fresh pull takes over a temporary preview, but never a pinned drawer.
    local automatic = fresh and db.enabled.drawer and
        (closed or deadline or (panel.ClaimDrawer and panel:ClaimDrawer()))
    if automatic and closed then open()
    elseif not closed then draw() end
    if automatic then
        deadline = GetTime() + duration
        ticker = ticker or C_Timer.NewTicker(.1, updateCountdown)
        updateCountdown()
        countdown:Show()
    end
    return pull
end

local _, addon = ...
local UI = SwicUI
local db, panel, openSettings
local icon = "Interface\\AddOns\\LeashViolation\\Paw"
local tabs = {"History", "Settings"}

local function logo(parent, x, y, size)
    local badge = parent:CreateTexture(nil, "ARTWORK")
    badge:SetPoint("TOPLEFT", x, -y)
    badge:SetSize(size, size)
    badge:SetTexture(icon)
end

local function draw()
    local rows = {}
    for i, pull in ipairs(db.history) do
        local extra = #pull.mobs - 1
        local detail = date("%d %b %Y", pull.at).."  ·  "..pull.pet
        if extra > 0 then detail = detail.."  ·  +"..extra.." more" end
        rows[i] = {
            key = i, label = pull.mobs[1], tip = table.concat(pull.mobs, "\n"),
            detail = detail, value = date("%H:%M:%S", pull.at),
            icon = "I", color = panel.theme.colors.gold,
        }
    end
    panel:Restore()
    local start = panel:Layout(1, false, "Last three side pulls")
    panel:LayoutSearch(start, false)
    panel.foot:Hide()
    panel:Render({{key = "pulls", rows = rows}}, {
        start = start, compact = true, flat = true, empty = "No side pulls recorded.",
    })
end

local function open(index)
    if index == 2 then
        openSettings()
    elseif index == nil and panel:IsShown() then
        panel:Hide()
    else
        draw()
        panel:Show()
    end
end

function addon.login()
    LeashViolationDB = LeashViolationDB or {history = {}, enabled = {}, classTheme = true}
    db = LeashViolationDB
    db.enabled.drawer = false
    if db.enabled.minimap == nil then db.enabled.minimap = false end
    local _, class = UnitClass("player")
    if db.classTheme and UI.hasTheme(class) then
        db.theme = db.theme and db.theme:match(":art$") and UI.variants[class].id or class
    end
    local opts = {
        id = "LeashViolation", title = "Leash Violation", tabs = tabs, standalone = true,
        open = open, select = open, redraw = draw, logo = logo, icon = icon,
        minimapTip = "Left-click: history. Right-click: settings.",
    }
    panel = UI.new(opts, db)
    openSettings = addon.settings(db, panel, opts, class)
    -- SwicUI registers both floating windows for Esc when it creates them.
    -- Opt out only these two; don't intercept the key or change other addons.
    for i = #UISpecialFrames, 1, -1 do
        local name = UISpecialFrames[i]
        if name == "LeashViolationPanel" or name == "LeashViolationSettingsPanel" then
            table.remove(UISpecialFrames, i)
        end
    end
    SLASH_LEASHVIOLATION1 = "/leash"
    SlashCmdList.LEASHVIOLATION = function(text)
        local command = (text or ""):lower():match("^%s*(.-)%s*$")
        if not addon.traceCommand(command) then open(command == "settings" and 2 or nil) end
    end
end

function addon.record(mob, pet, samePack)
    if samePack then
        table.insert(db.history[1].mobs, mob)
    else
        table.insert(db.history, 1, {at = time(), pet = pet, mobs = {mob}})
        db.history[4] = nil
        addon.alert("Possible pet pull: "..mob.." on "..pet)
    end
    if panel:IsShown() then draw() end
end

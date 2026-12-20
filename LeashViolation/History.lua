local _, addon = ...
local history, panel

local function draw()
    local rows = {}
    for i, pull in ipairs(history) do
        local extra = #pull.mobs - 1
        local detail = date("%d %b %Y", pull.at).."  ·  "..pull.pet
        if extra > 0 then detail = detail.."  ·  +"..extra.." more" end
        rows[i] = {
            key = i, label = pull.mobs[1], tip = table.concat(pull.mobs, "\n"),
            detail = detail, value = date("%H:%M:%S", pull.at),
            icon = "I", wide = true, color = panel.theme.colors.gold,
        }
    end
    panel:Restore()
    local start = panel:Layout(1, false, "Dungeon side pulls")
    start = panel:LayoutSearch(start, false)
    panel:Render({{key = "pulls", rows = rows}}, {
        start = start, flat = true, empty = "No side pulls recorded.",
    })
end

local function open()
    draw()
    panel:Show()
end

function addon.login()
    LeashViolationDB = LeashViolationDB or {history = {}, enabled = {drawer = false}, theme = "HUNTER"}
    history = LeashViolationDB.history
    panel = SwicUI.new({
        id = "LeashViolation", title = "Leash Violation", tabs = {"Last three pulls"},
        settings = 1, open = open, select = open, redraw = draw,
    }, LeashViolationDB)
    SLASH_LEASHVIOLATION1 = "/leash"
    SlashCmdList.LEASHVIOLATION = function()
        if panel:IsShown() then panel:Hide() else open() end
    end
end

function addon.record(mob, pet, samePack)
    if samePack then
        table.insert(history[1].mobs, mob)
    else
        table.insert(history, 1, {at = time(), pet = pet, mobs = {mob}})
        history[4] = nil
        RaidWarningFrame:AddMessage("Possible pet pull: "..mob.." on "..pet, {r=1, g=.55, b=.16}, 5)
        PlaySound(SOUNDKIT.RAID_WARNING)
    end
    if panel:IsShown() then draw() end
end

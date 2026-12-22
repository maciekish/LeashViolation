local _, addon = ...
local UI = SwicUI
local db
local sounds = {
    {"raid", "Raid warning", SOUNDKIT.RAID_WARNING},
    {"boss", "Boss warning", SOUNDKIT.RAID_BOSS_EMOTE_WARNING},
    {"ready", "Ready check", SOUNDKIT.READY_CHECK},
    {"ping", "Map ping", SOUNDKIT.MAP_PING},
    {"alarm", "Alarm clock", SOUNDKIT.ALARM_CLOCK_WARNING_1},
    {"queue", "PvP queue", SOUNDKIT.PVP_THROUGH_QUEUE},
    {"off", "Off"},
}

local function selectedSound()
    for _, sound in ipairs(sounds) do
        if sound[1] == db.sound then return sound end
    end
    return sounds[1]
end

local previewHandle
local function play(preview)
    if previewHandle then StopSound(previewHandle); previewHandle = nil end
    local kit = selectedSound()[3]
    if not kit then return end
    local played, handle = PlaySound(kit)
    if preview and played then previewHandle = handle end
end

function addon.alert(message, preview)
    if db.enabled.message ~= false then
        RaidWarningFrame:AddMessage(message, {r=1, g=.55, b=.16}, 5)
    end
    play(preview)
end

local pages = {
    {key="General", name="General"},
    {key="Theme", name="Theme"},
    {key="Sound", name="Sound"},
}

local function themeGroups(follow, active, class)
    local byID, groups = {}, {}
    for _, theme in ipairs(UI.themes) do byID[theme.id] = theme end
    local function section(name, ids)
        local rows = {}
        for _, key in ipairs(ids) do
            local auto = key == "auto"
            local theme = byID[auto and class or key]
            if theme then
                local variant = UI.variants[theme.id]
                local match = auto == (follow == true and byID[class] ~= nil)
                local art = match and active == variant.id
                rows[#rows+1] = {
                    key=key, label=auto and "Match my class" or theme.name, search=theme.name,
                    preview=theme, variant=variant, variantOn=art, value="",
                    on=art or (match and active == theme.id),
                }
            end
        end
        groups[#groups+1] = {key="Theme:"..name, name=name, rows=rows}
    end
    section("General", {"default","citadel","ember","parchment"})
    section("Faction", {"alliance","horde"})
    section("Class", {"auto","DRUID","HUNTER","MAGE","PALADIN","PRIEST","ROGUE","SHAMAN","WARLOCK","WARRIOR"})
    section("Festive", {"winter"})
    return groups
end

function addon.settings(saved, host, opts, class)
    db = saved
    local showMinimap = host.ui.minimap(db, opts.open)
    local f, selected, sync
    local pos = db.settingsPosition or {anchor="CENTER", x=0, y=0}
    db.settingsPosition = pos
    pos.enabled, pos.scalePercent, pos.theme = {drawer=false}, db.scalePercent, host.theme.id

    local function draw()
        local sound = selectedSound()
        local choices = {}
        for i, option in ipairs(sounds) do
            local on = option == sound
            choices[i] = {key=option[1], label=option[2], sound=true, on=on,
                value=on and "Selected" or "", icon=on and "C" or "0", muted=not on,
                tip=option[3] and "Click to select and preview." or "Keep logging without sound."}
        end
        local test = db.enabled.message ~= false or sound[3] ~= nil
        local general = {key="General", name="General", rows={
            {key="message", label="On-screen warning", detail="Outdoors and in dungeons", on=db.enabled.message ~= false},
            {key="sound", label="Warning sound", detail="Choose and preview", icon="V", value=sound[2]},
            {key="test", label="Test alert", detail="Does not change history", icon="A",
                value=test and "Preview" or "Muted", muted=not test},
            {key="drawer", label="Drawer mode", detail="Off: open history in a window", on=db.enabled.drawer},
            {key="minimap", label="Minimap button", detail="Right-click for settings", on=db.enabled.minimap},
        }}
        if host.ClaimDrawer then
            table.insert(general.rows, 5, {
                key="expandOnHover", label="Expand on hover", detail="Click the chevron to keep history open",
                on=db.enabled.expandOnHover ~= false,
            })
        end
        local follow = db.classTheme
        if sync then follow=sync.follow end
        local themes = {key="Theme", name="Theme", children=themeGroups(follow, host.theme.id, class)}
        if sync then table.insert(themes.children[1].rows,1,sync:Row()) end
        local audio = {key="Sound", name="Sound", rows=choices}
        local first = f:Layout(2, false, "Settings")
        local start, query = f:LayoutSearch(first, true)
        local search = query ~= ""
        f:Navigation(pages, not search and selected or nil)
        local groups = search and {general, themes, audio} or selected == "Theme" and themes.children
            or {selected == "Sound" and audio or general}
        f:Render(groups, {start=start, flat=not search and selected ~= "Theme", empty="No matching settings"})
    end

    local function selectPage(page)
        f:ResetSearch()
        f:ResetScroll()
        selected = page
        f:Show()
        draw()
    end
    local function click(row, _, artistic)
        if row.key=="themeSync" then
            sync:Toggle()
        elseif row.preview then
            local id = (artistic and row.variant or row.preview).id
            if sync then return sync:Pick(id,row.key=="auto") end
            db.classTheme = row.key == "auto"
            host:SetTheme(id)
            f:SetTheme(id)
        elseif row.key == "drawer" then
            addon.setDrawer(not row.on)
            draw()
        elseif row.key == "sound" then
            selectPage("Sound")
        elseif row.key == "test" then
            local pet = UnitName("pet")
            if (issecretvalue and issecretvalue(pet)) or not pet then pet = "your pet" end
            addon.alert("Test: Possible pet pull on "..pet, true)
        else
            if row.sound then
                db.sound = row.key
                play(true)
            else
                db.enabled[row.key] = not row.on
                if row.key == "minimap" then showMinimap(db.enabled.minimap) end
            end
            draw()
        end
    end
    local function open() selectPage("General") end
    f = UI.new({
        id="LeashViolationSettings", title=opts.title, tabs=opts.tabs, logo=opts.logo,
        open=open, select=open, redraw=draw, sidebar=selectPage, click=click,
        scaleChanged=function(n) db.scalePercent=n; host:Resize() end,
    }, pos)
    if UI.bindThemes then sync=UI.bindThemes(host,f,db,class) end
    return open
end

local sim = dofile("tests/client.lua")
local nextID = 0
local function pull(prepared)
    nextID = nextID+1
    local enemy = prepared or sim.plate(nextID,{id="add"..nextID, name="Scout "..nextID})
    if not prepared then sim.idle() end
    enemy.combat, enemy.victim = true, "pet"
    sim.fire("UNIT_FLAGS","nameplate"..nextID)
end
local function settle(p)
    p:Fire("OnUpdate",1)
end
local function meter(p, fraction)
    local bar, m = p.bar, p.theme.metrics
    local found
    for _,o in ipairs(sim.wow.frames) do
        if o:IsVisible() and o.layer=="OVERLAY" and o.color and o.kind=="Texture"
            and (o:GetWidth()==m.progress or o:GetHeight()==m.progress) then
            assert(not found,"multiple progress bars")
            found = o
        end
        if o:IsVisible() then assert(not (o.text or ""):match("^%d+ / %d+$"), "counter returned") end
    end
    if not fraction then assert(not found and not sim.countdown); return end
    assert(found and sim.countdown, "no countdown")
    local inset = p.theme.artistic and p.theme.frame.rim or 0
    local function same(a,b) assert(math.abs(a-b)<.001,a.." vs "..b) end
    if bar.side then
        same(found:GetHeight(),m.sideHeight*fraction)
        same(found:GetBottom(),bar:GetBottom()+inset)
        if bar.side=="LEFT" then same(found:GetRight(),bar:GetRight()-inset)
        else same(found:GetLeft(),bar:GetLeft()+inset) end
    else
        same(found:GetWidth(),m.width*fraction)
        same(found:GetLeft(),bar:GetLeft()+inset)
        if bar.growsUp then same(found:GetTop(),bar:GetTop()-inset)
        else same(found:GetBottom(),bar:GetBottom()+inset) end
    end
end
local function toggle(p)
    SlashCmdList.LEASHVIOLATION()
    settle(p)
end
local function chevron(p)
    return sim.wow.find(function(f)
        if f:GetParent()~=p.bar or not f:GetScript("OnClick") then return false end
        if p.bar.side then return f:GetBottom()-p.bar:GetBottom()<30 end
        return p.bar:GetRight()-f:GetRight()<30
    end)
end
local function drawerMode()
    sim.wow.find(function(f) return f.data and f.data.key=="drawer" end):Click()
end
local db, p = LeashViolationDB, LeashViolationPanel
sim.start()
sim.tick(2)
pull()
assert(p:IsShown() and p.bar.expanded, "pull did not open the closed drawer")
settle(p)
meter(p,1)
sim.tick(3)
pull()
assert(#db.history[1].mobs==2)
sim.stop()
sim.tick(26)
meter(p,.5)
sim.tick(29.9)
assert(p:IsShown() and not p:IsClosing())
sim.tick(.1)
assert(p:IsClosing())
settle(p)
assert(not p:IsShown() and not sim.refresh and p.bar:IsShown())
meter(p)
print("PASS: auto-open, grouped mobs, countdown after combat and collapse at 60 seconds")

sim.start()
sim.tick(2)
pull()
settle(p)
sim.tick(39)
pull()
settle(p)
meter(p,1)
sim.tick(30)
meter(p,.5)
chevron(p):Click()
p:Fire("OnUpdate",.05)
assert(p:IsClosing())
chevron(p):Click()
settle(p)
sim.tick(70)
assert(p:IsShown() and not p:IsClosing())
meter(p)
pull()
sim.tick(65)
assert(p:IsShown() and not p:IsClosing(),"manual drawer acquired a timeout")
meter(p)
toggle(p)
sim.tick(6)
pull()
settle(p)
toggle(p)
sim.tick(1)
pull()
settle(p)
assert(not p:IsShown(),"same pack overrode manual dismissal")
meter(p)
print("PASS: new pull resets only auto-open, manual reopen interrupts close, dismissal sticks")

sim.tick(6)
pull()
settle(p)
SlashCmdList.LEASHVIOLATION("settings")
sim.tick(1)
meter(p,59/60)
drawerMode()
meter(p)
sim.tick(70)
assert(p:IsShown() and not p.bar:IsShown())
toggle(p)
pull()
assert(not p:IsShown() and not sim.countdown, "auto-opened a window")
drawerMode()
LeashViolationSettingsPanel:Hide()
toggle(p)
sim.tick(8)
pull()
sim.tick(65)
assert(p:IsShown() and not p:IsClosing())
meter(p)
toggle(p)
print("PASS: gear, switch to window, hidden window and manual open before a pull")

pull()
settle(p)
local started=GetTime()
for _,dock in ipairs({"LEFT","RIGHT","TOP","BOTTOM"}) do
    db.drawerDock,db.drawerAnchor,db.drawerX,db.drawerY=dock,dock,0,0
    p:Resize()
    for _,theme in ipairs({"HUNTER:art","HUNTER"}) do
        p:SetTheme(theme)
        sim.tick(.5)
        meter(p,(60-(GetTime()-started))/60)
    end
end
sim.tick(57)
settle(p)
assert(not p:IsShown())
meter(p)
sim.stop()
print("PASS: countdown follows live docking and theme changes")

-- The native chevron begins its own close without invoking the host.
-- Let it close, or reopen manually before that animation finishes.
sim.start()
sim.tick(2)
pull()
settle(p)
chevron(p):Click()
sim.tick(.1)
meter(p)
settle(p)
assert(not p:IsShown())
sim.tick(6)
pull()
settle(p)
sim.tick(59)
local patrol = sim.plate(nextID+1,{id="patrol", name="Scout"})
sim.idle()
assert(p:IsClosing())
p:Fire("OnUpdate",.05)
pull(patrol)
settle(p)
assert(p:IsShown() and p.bar.expanded and not p:IsClosing())
meter(p,1)
LeashViolationMinimapButton:Click("LeftButton")
p:Fire("OnUpdate",.05)
LeashViolationMinimapButton:Click("LeftButton")
settle(p)
sim.tick(61)
assert(p:IsShown() and not p:IsClosing())
meter(p)
sim.stop()
print("PASS: native chevron dismissal, fresh pull during auto-close, minimap reopen")

if p.ClaimDrawer then
    toggle(p)
    local overBar, overList = false, false
    function p.bar:IsMouseOver() return overBar end
    function p:IsMouseOver() return overList end
    local function hover(active)
        overBar = active
        p.bar:Fire(active and "OnEnter" or "OnLeave")
        p.bar.hoverDriver:Fire("OnUpdate", .3)
        settle(p)
    end
    db.enabled.expandOnHover = false
    hover(true)
    assert(not p:IsShown())
    hover(false)
    db.enabled.expandOnHover = nil
    hover(true)
    assert(p:IsShown() and p:IsPeeking() and not sim.countdown)
    overList = true
    hover(false)
    assert(p:IsShown(), "crossing onto the pull list dismissed the preview")
    overList = false
    hover(false)
    assert(not p:IsShown())
    hover(true)
    chevron(p):Click()
    hover(false)
    assert(p:IsShown() and not sim.countdown, "chevron did not pin the preview")
    toggle(p)
    hover(true)
    SlashCmdList.LEASHVIOLATION()
    hover(false)
    assert(p:IsShown() and not p:IsPeeking(), "slash command did not pin the preview")
    toggle(p)
    hover(true)
    LeashViolationMinimapButton:Click("LeftButton")
    hover(false)
    assert(p:IsShown() and not p:IsPeeking(), "minimap did not pin the preview")
    toggle(p)
    sim.start()
    sim.tick(2)
    hover(true)
    local summon = sim.plate(40, {id="minion", owner="Creature-0-0001-123-456-12345-00000001"})
    sim.idle()
    summon.combat, summon.victim = true, "pet"
    sim.fire("UNIT_FLAGS", "nameplate40")
    assert(p:IsPeeking() and not sim.countdown, "summon claimed a hover preview")
    pull()
    hover(false)
    assert(p:IsShown() and sim.countdown, "mouse exit stole a fresh pull")
    meter(p,1)
    sim.stop()
    sim.tick(60)
    settle(p)
    assert(not p:IsShown() and not sim.countdown)
    print("PASS: hover opt-out, temporary history, pinning and a pull during preview")
end

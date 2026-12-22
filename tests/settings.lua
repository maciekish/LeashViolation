-- Start with a character saved by the original local build.
local oldPull = {at=1797794000, pet="Biscuit", mobs={"Defias Watchman", "Defias Evoker"}}
LeashViolationDB = {history={oldPull}, enabled={drawer=false}, scalePercent=85, theme="HUNTER", x=27, y=-42}
local class = "HUNTER"
function UnitClass() return "Hunter", class end
local sim = dofile("tests/client.lua")
local wow, db = sim.wow, LeashViolationDB
local main = LeashViolationPanel
local function find(test)
    for _, f in ipairs(wow.frames) do
        if f:IsVisible() and test(f) then return f end
    end
end
local function label(s) return find(function(f) return f.text == s end) end
local function nav(key) wow.find(function(f) return f.navKey == key end):Click() end
local function row(key) return wow.find(function(f) return f.data and f.data.key == key end) end
local function slider()
    return wow.find(function(f) return f:GetScript("OnMouseDown") and f:GetWidth() > 100 end)
end

local function noMeter()
    assert(not find(function(f)
        return f.kind=="Texture" and f.layer=="OVERLAY" and f.color
            and (f:GetWidth()==main.theme.metrics.progress or f:GetHeight()==main.theme.metrics.progress)
    end), "history is not a progress meter")
end

assert(not main.bar:IsShown() and db.enabled.drawer == false, "saved window mode was overwritten")
SlashCmdList.LEASHVIOLATION()
assert(not label("1 / 3") and main:GetHeight() == 88 + main.theme.metrics.progress + 42)
noMeter()
assert(not label("Scale"), "Scale belongs in Settings, not the history")
assert(not main.foot:IsShown() and label("Defias Watchman + 1"))
assert(main:GetScale()==.85 and db.x==27 and db.y==-42)
wow.find(function(f) return f.tip=="Settings" end):Click()
local settings = LeashViolationSettingsPanel
assert(settings:IsShown() and main:IsShown() and label("Scale"))
assert(main.options.hoverExpand, "history must opt in to SwicUI hover expansion")
if main.ClaimDrawer then
    assert(row("expandOnHover").data.on and not db.enabled.drawer)
    row("expandOnHover"):Click()
    assert(db.enabled.expandOnHover==false and not row("expandOnHover").data.on)
else
    assert(not label("Expand on hover"), "an older library cannot preview drawers")
end
-- Mirror Forever's CloseSpecialWindows without consuming the key.
local other = CreateFrame("Frame", "LeashTestOtherWindow", UIParent)
table.insert(UISpecialFrames, other:GetName())
local function escape()
    for _, name in pairs(UISpecialFrames) do
        local frame = _G[name]
        if frame and frame:IsShown() then frame:Hide() end
    end
end
escape()
assert(not other:IsShown() and main:IsShown() and settings:IsShown(), "Esc should close only unrelated windows")
assert(slider():GetParent():GetParent()==settings.foot)
local s = slider()
wow.mouse(s:GetRight()*s:GetEffectiveScale(),0,true)
s:Fire("OnMouseDown","LeftButton")
s:Fire("OnMouseUp","LeftButton")
assert(db.scalePercent==125 and main:GetScale()==1.25 and settings:GetScale()==1.25)
s:Fire("OnMouseDown","RightButton")
assert(db.scalePercent==75 and main:GetScale()==.75 and settings:GetScale()==.75)
assert(db.x==27 and db.settingsPosition.anchor=="CENTER")
print("PASS: original history and position, gear and settings-only shared scale")

nav("Theme")
if SwicUI.bindThemes then
    assert(not row("themeSync").data.on)
    row("parchment").clean:Click()
    row("themeSync"):Click()
    row("auto").art:Click()
    assert(row("themeSync").data.on and row("auto").data.on)
    assert(db.theme=="parchment" and settings.theme.id=="HUNTER:art" and main.theme.id=="HUNTER:art")
    row("themeSync"):Click()
    assert(not row("themeSync").data.on and settings.theme.id=="parchment" and main.theme.id=="parchment")
end
local count = 0
for _, theme in ipairs(SwicUI.themes) do
    local card = row(theme.id)
    assert(card.clean:IsShown() and card.art:IsShown())
    for _, art in ipairs({false,true}) do
        local chosen = art and SwicUI.variants[theme.id] or theme
        local cell = art and card.art or card.clean
        cell:Click()
        assert(db.theme==chosen.id and main.theme.id==chosen.id and settings.theme.id==chosen.id)
        assert(card.selection:IsShown()==not art and card.art.selection:IsShown()==art)
        assert(label("Defias Watchman + 1") and db.history[1]==oldPull)
        count = count+1
    end
end
assert(count==32)
local search = wow.find(function(f) return f.kind=="EditBox" end)
search:SetText("parchment")
assert(row("parchment").art:IsShown() and not label("Citadel"))
row("parchment").art:Click()
assert(db.theme=="parchment:art")
search:SetText("random nonsense")
assert(label("No matching settings"))
search:SetFocus()
search:Fire("OnEscapePressed")
assert(not search:HasFocus() and search:GetText()=="" and main:IsShown() and settings:IsShown())
escape()
assert(main:IsShown() and settings:IsShown())
print("PASS: Esc preserves both Leash windows after theme and scale changes, and clears search")
row("auto").art:Click()
assert(db.classTheme and db.theme=="HUNTER:art" and not row("HUNTER").data.on)
nav("General")
assert(not row("sound").sample or not row("sound").sample:IsShown())
assert(row("sound").name.font==settings.theme.fonts.body)
print("PASS: all 32 live themes, class matching, search and reused rows")

assert(not LeashViolationMinimapButton:IsShown())
row("minimap"):Click()
assert(LeashViolationMinimapButton:IsShown())
row("sound"):Click()
row("off"):Click()
nav("General")
row("test"):Click()
assert(#sim.warnings==1 and sim.sounds==0 and sim.warnings[1]:find("Test"))
row("message"):Click()
row("test"):Click()
assert(#sim.warnings==1 and sim.sounds==0 and #db.history==1 and db.history[1]==oldPull)
sim.start()
sim.tick(2)
local add = sim.plate(1,{id="extra",name="Defias Cutpurse"})
sim.idle()
add.combat, add.victim = true, "pet"
sim.tick()
assert(#db.history==2 and #sim.warnings==1 and sim.sounds==0 and label("Defias Cutpurse"))
sim.stop()
nav("Sound")
for i, choice in ipairs({{"raid",8959},{"boss",12197},{"ready",8960},{"ping",3175},{"alarm",18871},{"queue",8459}}) do
    row(choice[1]):Click()
    assert(row(choice[1]).data.on and sim.sounds == i and sim.lastKit == choice[2])
    assert(#db.history==2 and #sim.warnings==1)
    if i>1 then assert(sim.stopped==i-1) end
end
row("off"):Click()
assert(sim.stopped==6 and sim.sounds==6)
row("ping"):Click()
nav("General")
row("test"):Click()
assert(#sim.warnings==1 and sim.sounds==8 and sim.lastKit==3175 and #db.history==2)
settings:Hide()
assert(not label("Scale"))
LeashViolationMinimapButton:Click("LeftButton")
main:Fire("OnUpdate",1)
assert(not main:IsShown())
LeashViolationMinimapButton:Click("RightButton")
assert(settings:IsShown() and not main:IsShown())
settings:Hide()
class = "WARLOCK"
sim.load()
assert(LeashViolationPanel.theme.id=="WARLOCK:art" and db.scalePercent==75 and #db.history==2)
assert(LeashViolationMinimapButton:IsShown())
SlashCmdList.LEASHVIOLATION("settings")
escape()
assert(LeashViolationSettingsPanel:IsShown() and not LeashViolationPanel:IsShown())
assert(not row("message").data.on and row("sound").data.value=="Map ping")
if LeashViolationPanel.ClaimDrawer then
    assert(not row("expandOnHover").data.on and db.enabled.expandOnHover==false)
    row("expandOnHover"):Click()
    assert(row("expandOnHover").data.on and db.enabled.expandOnHover==true)
end
sim.start()
sim.tick(2)
local nextMob = sim.plate(2,{id="patrol",name="Defias Pillager"})
sim.idle()
nextMob.combat, nextMob.victim = true, "pet"
sim.tick()
assert(sim.sounds==9 and sim.lastKit==3175 and #sim.warnings==1 and #db.history==3)
sim.stop()
nav("Theme")
row("WARLOCK").clean:Click()
assert(not db.classTheme and db.theme=="WARLOCK")
nav("General")
row("minimap"):Click()
assert(not LeashViolationMinimapButton:IsShown())
print("PASS: independent alert toggles, preview without log pollution, minimap and saved preferences")
main, settings = LeashViolationPanel, LeashViolationSettingsPanel
assert(not main.bar:IsShown() and not row("drawer").data.on, "window mode did not persist")
row("drawer"):Click()
assert(main.bar:IsShown() and not main:IsShown() and row("drawer").data.on)
local function chevron(p)
    return wow.find(function(f)
        if f:GetParent()~=p.bar or not f:GetScript("OnClick") then return false end
        if p.bar.side then return f:GetBottom()-p.bar:GetBottom()<10 end
        return p.bar:GetRight()-f:GetRight()<30
    end)
end
chevron(main):Click()
main:Fire("OnUpdate", 1)
assert(main:IsShown() and main.bar.expanded)
row("drawer"):Click()
assert(not main.bar:IsShown() and main:IsShown() and not label("3 / 3") and not main.foot:IsShown())
escape()
assert(main:IsShown() and settings:IsShown(), "switching modes re-enabled Esc")
main:Fire("OnEvent", "UI_SCALE_CHANGED")
assert(main:IsShown() and label("Defias Pillager"))
assert(not main.progressButton)
SlashCmdList.LEASHVIOLATION()
assert(not main:IsShown())
SlashCmdList.LEASHVIOLATION()
row("drawer"):Click()
assert(main.bar:IsShown() and main.bar.expanded and main:IsShown())
chevron(main):Click()
main:Fire("OnUpdate", .05)
row("drawer"):Click()
main:Fire("OnUpdate", 1)
assert(not main:IsShown() and not main.bar:IsShown(), "mode change reopened a closing drawer")
row("drawer"):Click()
assert(main.bar:IsShown() and not main.bar.expanded and not main:IsShown())
assert(db.x==27 and db.y==-42 and db.history[3]==oldPull)
print("PASS: window persistence, mode switches, no count, resize and Esc")
for _,dock in ipairs({"TOP","BOTTOM","LEFT","RIGHT","CENTER"}) do
    db.drawerAnchor,db.drawerDock,db.drawerX,db.drawerY=dock,dock,0,0
    db.theme,db.classTheme="default",false
    sim.load()
    local p=LeashViolationPanel
    assert(p.bar:IsShown() and not p:IsShown())
    SlashCmdList.LEASHVIOLATION("settings")
    row("drawer"):Click()
    assert(not p.bar:IsShown() and not p:IsShown())
    row("drawer"):Click()
    assert(db.drawerDock==dock and db.x==27 and db.y==-42)
    LeashViolationSettingsPanel:Hide()
    chevron(p):Click()
    p:Fire("OnUpdate",.1)
    assert(p.bar.expanded and p:IsShown())
    noMeter()
    assert(not p.bar.progressButton and (p.bar.ratio or 0)==0)
    assert(not label("3 / 3") and not label("0 / 0") and not label("3") and not label("0"))
    chevron(p):Click()
    p:Fire("OnUpdate",.06)
    assert(p:IsClosing())
    p.options.select(1)
    p:Fire("OnUpdate",1)
    assert(p:GetHeight()==#db.history*42 and p:GetWidth()==384)
    if dock=="LEFT" or dock=="RIGHT" then assert(p.bar.side==dock)
    else assert(p.bar:GetWidth()==384 and p.bar:GetHeight()==42) end
    SlashCmdList.LEASHVIOLATION()
    p:Fire("OnUpdate",1)
    assert(not p:IsShown() and not p.bar.expanded)
end
print("PASS shared drawer height, four docking edges, interrupted toggle, history and collapsed bar")
local drawer=LeashViolationPanel
chevron(drawer):Click()
drawer:Fire("OnUpdate",1)
chevron(drawer):Click()
drawer:Fire("OnUpdate",.1)
drawer:Fire("OnEvent","UI_SCALE_CHANGED")
assert(not drawer:IsShown() and not drawer.bar.expanded,"resizing reopened a closing drawer")

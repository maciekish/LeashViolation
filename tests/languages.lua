-- Switch while both panels are visible, including a saved non-pet pull.
local pull = {at=1797793998, pet="Butt pulled", owner="Ash", mobs={"Hunter"}}
LeashViolationDB = {history={pull}, enabled={}}
local sim = dofile("tests/client.lua")
sim.units.player.id = "Player-01"
sim.load()
local function row(key)
    return sim.wow.find(function(f) return f.data and f.data.key == key end)
end
local function nav(key)
    return sim.wow.find(function(f) return f.navKey == key end)
end
local function settings()
    SlashCmdList.LEASHVIOLATION("settings")
    nav("Language"):Click()
end
local db = LeashViolationDB
SlashCmdList.LEASHVIOLATION()
LeashViolationPanel:Fire("OnUpdate",1)
settings()
assert(row("autoLanguage").data.on)
for code, text in pairs({deDE="Sprache", esES="Idioma", frFR="Langue", plPL="Język",
        ptBR="Idioma", ruRU="Язык", enUS="Language"}) do
    row(code):Click()
    assert(db.language==code and row(code).data.on and not row("autoLanguage").data.on)
    assert(nav("Language").title:GetText()==text, code)
    assert(row(1).data.label=="Hunter" and pull.pet=="Butt pulled" and pull.owner=="Ash")
    assert((row(1).data.value=="2 seconds ago")==(code=="enUS"))
    assert((row(1).data.detail=="Ash  ·  Butt pulled")==(code=="enUS"))
end
row("plPL"):Click()
assert(row(1).data.value=="2 s temu")
nav("General"):Click()
row("test"):Click()
assert(sim.warnings[1]:find("Biscuit") and not sim.warnings[1]:find("Possible"))
assert(#db.history==1 and db.history[1]==pull)
sim.load()
settings()
assert(row("plPL").data.on and nav("Language").title:GetText()=="Język")
function GetLocale() return "esMX" end
row("autoLanguage"):Click()
assert(not db.language and row("autoLanguage").data.on and nav("Language").title:GetText()=="Idioma")
if SwicUI.bindLanguage then
    local selected
    local pick = SwicUI.bindLanguage("TestHost",nil,function(code) selected=code end)
    local search = sim.wow.find(function(f) return f.kind=="EditBox" end)
    search:SetText("deDE")
    pick("frFR")
    assert(search:GetText()=="deDE", "another window cleared a local search")
    search:SetText("")
    assert(row("frFR").data.on and nav("Language").title:GetText()=="Langue")
    search:SetText("deDE")
    row("deDE"):Click()
    assert(selected=="deDE" and search:GetText()=="")
    pick(nil)
    assert(row("autoLanguage").data.on and nav("Language").title:GetText()=="Idioma")
end
assert(not LeashViolationPanel:IsShown() and db.history[1]==pull)
print("PASS: all seven languages, live history, preview, reload, automatic aliases and shared selection")

-- An open warning switches languages without restarting or cancelling its timer.
row("plPL"):Click()
sim.units.pet.name = "Pet"
sim.start()
sim.tick(2)
local add = sim.plate(1,{id="wanderer", name="Hunter"})
sim.idle()
add.combat, add.victim = true, "pet"
sim.fire("UNIT_FLAGS","nameplate1")
local drawer = LeashViolationPanel
drawer:Fire("OnUpdate",1)
sim.stop()
assert(sim.warnings[2]=="Możliwy pull peta: Hunter atakuje Pet", sim.warnings[2])
assert(db.history[1].pet=="Pet" and row(1).data.detail:find("Pet"))
local timer = sim.countdown
assert(timer)
sim.tick(12)
row("deDE"):Click()
assert(sim.countdown==timer and row(1).data.value=="vor 12 Sek.")
assert(row(1).data.detail:find("Pet"), row(1).data.detail)
sim.tick(48)
assert(drawer:IsClosing() and not sim.countdown)
row("enUS"):Click()
assert(drawer:IsClosing(), "language switch reopened a closing drawer")
drawer:Fire("OnUpdate",1)
assert(not drawer:IsShown())
print("PASS: localized alerts preserve real names and keep the original countdown")

local sim = dofile("tests/client.lua")
local units, fire, tick, plate = sim.units, sim.fire, sim.tick, sim.plate
local history, panel = LeashViolationDB.history, LeashViolationPanel
local function alerts(n)
    assert(#sim.warnings == n and sim.sounds == n, ("Expected %d warnings, got %d"):format(n, #sim.warnings))
end
local function visible(text)
    sim.wow.find(function(f) return f.text == text end)
end

assert(SLASH_LEASHVIOLATION1 == "/leash" and not panel:IsShown())
SlashCmdList.LEASHVIOLATION()
visible("No side pulls recorded.")
visible("Leash Violation")
for _, frame in ipairs(sim.wow.frames) do
    assert(frame.kind ~= "EditBox" or not frame:IsVisible(), "Search field overlays the history title")
end
assert(panel.bar:IsShown() and panel.bar.expanded and panel.bar:GetHeight()==42)
panel:Fire("OnUpdate",1)
panel.options.redraw()
SlashCmdList.LEASHVIOLATION()
panel:Fire("OnUpdate",1)
assert(not panel:IsShown() and not panel.bar.expanded and panel.bar:IsShown())

local pet = units.pet
for _, zone in ipairs({"raid", "pvp", "arena", "scenario"}) do
    sim.kind = zone
    sim.start()
    assert(not sim.timer)
    sim.stop()
end
sim.kind = "party"
units.pet = nil
sim.start()
assert(sim.timer, "player detection needs no pet in dungeons")
units.pet = pet
fire("UNIT_PET", "player")
assert(sim.timer)
sim.stop()
alerts(0)
print("PASS: hidden by default, /leash, empty window, zone and pet gates")

local tankMob = plate(1, {id="one", name="Guard", combat=true, victim="party1"})
local opener = plate(2, {id="two", name="Opener"})
sim.start()
tick(.35)
opener.combat, opener.victim = true, "pet"
fire("UNIT_FLAGS", "nameplate2")
tick(2)
tankMob.victim, tankMob.threat = "pet", {pet=3}
fire("UNIT_TARGET", "nameplate1")
plate(1, nil)
plate(3, tankMob)
local fresh = plate(4, {id="four", name="Tank pull"})
sim.idle()
fresh.combat, fresh.victim = true, "party1"
fire("UNIT_TARGET", "nameplate4")
fresh.victim, fresh.threat = "pet", {pet=3}
tick()
plate(5, {id="five", name="Already fighting", combat=true, victim="pet", threat={pet=3,party1=0}})
plate(6, {id="six", name="Uncertain", combat=true, victim="pet", threat={pet=3,party1=sim.secret}})
plate(7, {id="seven", name="Player", combat=true, victim="pet", player=true, threat={pet=3}})
plate(8, {id="eight", name="Friendly", combat=true, victim="pet", friendly=true, threat={pet=3}})
plate(9, {id="nine", name="Corpse", combat=true, victim="pet", dead=true, threat={pet=3}})
tick(1)
alerts(0)
assert(#history == 0)
print("PASS: opener, Growl swap, recycled plates, group pulls, restricted data and non-enemies")

-- The pet is busy attacking the original pack. It never targets either side mob.
units.pettarget = opener
SlashCmdList.LEASHVIOLATION()
local side = plate(10, {id="ten", name="Defias Watchman"})
local friend = plate(11, {id="eleven", name="Defias Evoker"})
sim.idle()
side.combat = true
fire("UNIT_FLAGS", "nameplate10")
tick(.3)
alerts(0)
side.victim = "pet"
fire("UNIT_TARGET", "nameplate10")
alerts(1)
assert(sim.warnings[1]:find("Defias Watchman") and sim.warnings[1]:find("Biscuit"))
local at = time()
assert(history[1].at == at and history[1].mobs[1] == side.name)
visible("Defias Watchman")
visible("0 seconds ago")
friend.combat, friend.victim = true, "pet"
units.target = side
tick(.2)
assert(#history == 1 and #history[1].mobs == 2 and history[1].mobs[2] == friend.name)
visible(date("%d %b %Y", at).."  ·  Biscuit")
visible("Defias Watchman + 1")
local row = sim.wow.find(function(f) return f.data and f.data.label == side.name end)
row:Fire("OnEnter")
assert(GameTooltip.line == "Defias Watchman\nDefias Evoker")
row:Fire("OnLeave")
tick(8)
alerts(1)
print("PASS: mid-fight body pull, late victim, live UI, alias deduplication and one alarm per pack")

local late = plate(12, {id="late", name="No early target"})
sim.idle()
late.combat = true
tick()
late.victim = "pet"
tick(1.1)
alerts(1)
local lurker = plate(13, {id="new", name="Cavern Lurker"})
sim.idle()
lurker.combat, lurker.victim, lurker.threat = true, "pet", {pet=3}
fire("UNIT_FLAGS","nameplate13")
alerts(2)
tick(6)
local obscured = plate(14, {id=sim.secret, name=sim.secret})
sim.idle()
obscured.combat, obscured.victim, obscured.threat = true, sim.secret, {pet=sim.secret}
tick()
alerts(2)
obscured.threat.pet = 3
tick()
alerts(3)
assert(history[1].mobs[1] == "Unknown mob")
plate(14, nil)
tick(6)
units.pettarget = {id="last", name="Stonevault Brawler"}
fire("UNIT_TARGET", "pet")
sim.idle()
units.pettarget.combat, units.pettarget.victim = true, "pet"
tick()
alerts(4)
assert(#history == 3 and history[1].mobs[1] == "Stonevault Brawler" and history[3].mobs[1] == "Cavern Lurker")
visible("Stonevault Brawler")
print("PASS: late swaps ignored, isolated new arrivals, secret-safe fallback and three-entry cap")

sim.stop()
assert(not sim.timer)
-- Model a SavedVariables round-trip, not a reload that keeps table references.
local function literal(v)
    if type(v) == "string" then return string.format("%q", v) end
    if type(v) ~= "table" then
        assert(type(v) == "number" or type(v) == "boolean")
        return tostring(v)
    end
    local parts = {}
    for k, item in pairs(v) do
        parts[#parts+1] = "["..literal(k).."]="..literal(item)
    end
    return "{"..table.concat(parts, ",").."}"
end
LeashViolationDB = assert(loadstring("return "..literal(LeashViolationDB)))()
assert(LeashViolationDB.history ~= history)
history = LeashViolationDB.history
sim.load()
assert(not LeashViolationPanel:IsShown() and #LeashViolationDB.history == 3)
SlashCmdList.LEASHVIOLATION()
visible("Cavern Lurker")
visible("Stonevault Brawler")
units.player.combat = true
fire("PLAYER_ENTERING_WORLD")
tick(3)
alerts(4)
units.pettarget.combat = false
tick()
sim.idle()
units.pettarget.combat = true
tick()
alerts(5)
units.pet = nil
fire("UNIT_PET", "player")
assert(sim.timer, "player detection stopped on pet dismissal")
units.pet = pet
fire("UNIT_PET", "player")
assert(sim.timer)
fire("PLAYER_LEAVING_WORLD")
assert(not sim.timer)
print("PASS: saved history, mid-combat reload, re-engagement, pet dismissal and instance exit")

-- The GUID can become hidden while the nameplate token stays assigned.
sim.start()
tick(2)
local hidden = plate(20, {id="public", name="Wandering Patrol"})
sim.idle()
hidden.id, hidden.combat, hidden.victim, hidden.threat = sim.secret, true, "pet", {pet=sim.secret}
tick()
alerts(6)
assert(sim.warnings[6]:find("Possible pet pull") and sim.warnings[6]:find(hidden.name))
hidden.id = "public"
tick(2)
alerts(6)
plate(20, nil)
local lost = plate(21, {id="lost", name="Lost from view"})
sim.idle()
plate(21, nil)
tick(4)
lost.combat, lost.victim, lost.threat = true, "pet", {pet=3,party1=1}
plate(21, lost)
alerts(6)

-- An early victim other than our pet takes priority over later changes.
local tanked = plate(22, {id="tank", name="Pack leader"})
sim.idle()
tanked.combat, tanked.victim, tanked.threat = true, "party1", {pet=3}
fire("UNIT_TARGET", "nameplate22")
tanked.victim = "pet"
tick()
alerts(6)
local unknown = plate(23, {id="unreadable", name="Unseen", combat=true, victim="pet", threat={pet=sim.secret}})
tick(2)
unknown.threat.pet = 3
tick()
alerts(6)
local slow = plate(24, {id="slow", name="Late Patrol"})
sim.idle()
slow.combat = true
tick()
tick(.7)
slow.victim = "pet"
tick(.25)
alerts(7)

-- An ally's target can expose a body pull with enemy nameplates turned off.
tick(6)
units.party1target = {id="ally", name="Side Patrol"}
tick()
sim.idle()
units.party1target.combat, units.party1target.victim = true, "pet"
tick()
alerts(8)
assert(history[1].mobs[1] == "Side Patrol")
sim.stop()
print("PASS: changing visibility, stale evidence, competing targets, late target and party target")

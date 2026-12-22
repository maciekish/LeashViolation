-- A player pull needs a witnessed idle enemy, not just a new victim.
local sim = dofile("tests/client.lua")
local u, fire, tick, plate = sim.units, sim.fire, sim.tick, sim.plate
local db, pet = LeashViolationDB, u.pet
local function expect(n, reason)
    assert(#sim.warnings==n and sim.sounds==n and #db.history==math.min(n,3), reason)
end
local function mob(i)
    return plate(i, {id="patrol"..i, name="Patrol "..i})
end
local function engage(i, victim, threat)
    local unit = "nameplate"..i
    local m = u[unit]
    m.combat, m.victim, m.threat = true, victim, threat
    fire("UNIT_FLAGS", unit)
end

-- The mob's flags can arrive before or after our combat event.
local first = mob(1)
tick(5)
engage(1, "player")
sim.start()
tick()
expect(1, "missed the idle-to-player opener")
assert(sim.warnings[1]=="Butt pulled: Patrol 1")
assert(LeashViolationPanel:IsShown() and not LeashViolationPanel:IsClosing())
LeashViolationPanel:Fire("OnUpdate",1)
sim.wow.find(function(f) return f.text == date("%d %b %Y", db.history[1].at).."  ·  Butt pulled" end)
assert(db.history[1].mobs[1]=="Patrol 1")
first.victim = "pet"
tick(6)
expect(1, "Growl after a player pull is not a pet pull")

-- One warning per source, even when a pet add arrives between two player adds.
local playerAdd = mob(2)
mob(3)
mob(4)
sim.idle()
u.focus = playerAdd
engage(2, "player")
engage(3, "pet")
engage(4, "player")
tick()
expect(3, "crossed player and pet packs")
assert(db.history[1].pet=="Biscuit" and table.concat(db.history[1].mobs)=="Patrol 3")
assert(db.history[2].pet=="Butt pulled" and table.concat(db.history[2].mobs,",")=="Patrol 2,Patrol 4")
assert(sim.warnings[3]:find("Possible pet pull"))
tick(2)
print("PASS: player opener, exact history label, mixed player and pet packs, alias deduplication")

local swapped = mob(5)
sim.idle()
engage(5, "party1")
swapped.victim = "player"
fire("UNIT_TARGET", "nameplate5")
local pending = mob(6)
sim.idle()
engage(6, nil, {party1=3})
pending.victim, pending.threat = "player", {player=3}
local hidden = mob(7)
sim.idle()
engage(7, sim.secret)
hidden.victim = "player"
plate(8, {id="eight", name="Already fighting", combat=true, victim="player", threat={player=3}})
local recycled = mob(9)
sim.idle()
plate(9, nil)
recycled.combat, recycled.victim = true, "player"
plate(9, recycled)
local late = mob(10)
sim.idle()
engage(10, nil)
tick(1.2)
late.victim = "player"
tick()
expect(3, "swap, unseen, recycled or late victim counted")
local stale = mob(17)
sim.idle()
stale.combat, stale.victim = true, "player"
tick(3)
local gap = {id="gap", name="Lost target"}
u.target = gap
tick()
sim.idle()
u.target = nil
tick()
gap.combat, gap.victim = true, "player"
u.target = gap
tick()
local transient = mob(18)
sim.idle()
transient.combat, transient.threat = true, {party1=3}
fire("UNIT_THREAT_SITUATION_UPDATE", "player")
transient.victim, transient.threat = "player", {player=3}
tick()
expect(3, "stale samples, interrupted targets or transient tank aggro counted")
sim.stop()

-- A target seen before PLAYER_REGEN_DISABLED must veto a later switch too.
local earlier = mob(11)
sim.idle()
engage(11, "party1")
earlier.victim = "player"
sim.start()
tick(2)
expect(3, "ignored a pre-combat tank target")
sim.stop()
print("PASS: tank-first, hidden victim, late first sighting and recycled nameplates stay quiet")

u.pet = nil
mob(12)
sim.idle()
sim.start()
engage(12, "player")
tick(6)
expect(4, "dungeon pull without a pet")
SlashCmdList.LEASHVIOLATION("mark")
local delayed = mob(13)
sim.idle()
engage(13, nil)
-- Acquiring a second alias must not discard the nameplate observation.
u.target = delayed
tick()
delayed.victim = "player"
fire("UNIT_TARGET", "nameplate13")
expect(5, "missing the first victim one tick later")
tick(6)
local restricted = mob(14)
sim.idle()
restricted.id, restricted.name = sim.secret, sim.secret
engage(14, sim.secret, {player=3})
expect(6, "missing unambiguous player tanking on a tracked plate")
assert(db.history[1].mobs[1]=="Patrol 14")
tick(6)
local detail = mob(15)
sim.idle()
detail.playerTanking = true
engage(15, nil)
expect(7, "missing player-only detailed tanking")
tick(6)
u.party1target = {id="side", name="Side mob"}
tick()
sim.idle()
u.party1target.combat, u.party1target.victim = true, "player"
tick()
expect(8, "missed a witnessed idle party target")
-- A newly visible plate cannot rely on a stale idle target from the last scan.
tick(2)
local lost = {id="A", name="Old target"}
u.target = lost
tick()
sim.idle()
u.target = {id="B", name="Current target"}
lost.combat, lost.victim = true, "player"
plate(19, lost)
tick()
expect(8, "an alias reused a stale target from before a switch")
-- Cycling away and back to the same GUID before the next poll also breaks continuity.
for _, token in ipairs({"target","focus","party1target"}) do
    local old = {id=token.."-old", name="Old focus"}
    u[token] = old
    tick()
    sim.idle()
    u[token] = nil
    if token == "party1target" then fire("UNIT_TARGET", "party1")
    else fire(token=="target" and "PLAYER_TARGET_CHANGED" or "PLAYER_FOCUS_CHANGED") end
    old.combat, old.victim, u[token] = true, "player", old
    tick()
    expect(8, "lost "..token.." counted when reacquired")
end
assert(#db.history[1].mobs==1)
fire("PLAYER_ENTERING_WORLD")
tick(2)
expect(8, "repeated a pull on reload")
sim.stop()
print("PASS: no pet, delayed first victim, restricted data, party target, reload and frozen trace")

for _, kind in ipairs({"none","raid","arena","pvp","scenario"}) do
    fire("PLAYER_LEAVING_WORLD")
    u.pet, sim.kind = pet, kind
    mob(16)
    sim.idle()
    sim.start()
    tick(2)
    engage(16, "player", {player=3})
    tick()
    expect(8, "player alert outside a dungeon: "..kind)
    sim.stop()
end
print("PASS: player detection is dungeon-only")

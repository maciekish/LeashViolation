local sim = dofile("tests/client.lua")
local units, fire, tick, plate = sim.units, sim.fire, sim.tick, sim.plate
local cmd = SlashCmdList.LEASHVIOLATION
local db = LeashViolationDB
local function has(...)
    for _, line in ipairs(db.trace.lines) do
        local match = true
        for _, part in ipairs({...}) do
            if not line:find(part, 1, true) then match = false end
        end
        if match then return true end
    end
    error("Missing diagnostic: "..table.concat({...}, ", "))
end

-- Both patrols start chasing the pet. The owner has a zero
-- entry on one threat list; the other list is restricted. No pet attack.
units.pettarget = {id="opener", name="Original pack", combat=true, victim="party1"}
sim.start()
tick(2)
units.pet.speed, units.pet.combat = 7, true
tick()
local scout = plate(1, {id="private-1", name="Scout"})
local sentry = plate(2, {id="private-2", name="Sentry"})
sim.idle()
scout.combat, scout.victim, scout.threat = true, "pet", {pet=3,player=0}
sentry.combat, sentry.victim, sentry.threat = true, "pet", {pet=sim.secret}
fire("UNIT_FLAGS","nameplate1")
fire("UNIT_FLAGS","nameplate2")
units.pet.speed = 0
tick(5.2)
assert(#sim.warnings==1 and #db.history==1 and sim.sounds==1)
assert(table.concat(db.history[1].mobs,",")=="Scout,Sentry")
has("PLAYER_REGEN_DISABLED", "party", "watching", "enemies=true")
has("Original pack", "unwitnessed")
has("moving=true")
has("moving=false")
has("Scout", "first=idle", "victim=pet", "threat=3", "alert")
has("Sentry", "victim=pet", "threat=hidden", "grouped")
print("PASS: owner zero and restricted threat no longer mask the first victim")

-- Threat events can expose a first victim between polls.
local brief = plate(7, {id="brief", name="Lookout"})
sim.idle()
brief.combat, brief.victim, brief.threat = true, "pet", {pet=3}
fire("UNIT_THREAT_LIST_UPDATE", "nameplate7")
has("UNIT_THREAT_LIST_UPDATE", "Lookout", "victim=pet", "threat=3", "alert")
assert(#db.history==2 and db.history[1].mobs[1]=="Lookout")
brief.victim, brief.threat.pet = "player", 0
tick()
has("Lookout", "victim=player", "alert")
assert(#db.history==2 and db.history[1].mobs[1]=="Lookout")
local early = plate(3, {id="private-3",name="Delayed target"})
sim.idle()
early.combat, early.threat = true, {pet=0}
fire("UNIT_FLAGS", "nameplate3")
early.victim, early.threat.pet = "pet", 3
tick()
has("Delayed target", "first=idle", "victim=none", "threat=0", "waiting")
has("Delayed target", "victim=pet", "grouped")
assert(#db.history[1].mobs==2)
tick(5)
local late = plate(4, {id="private-4",name="Flanker"})
sim.idle()
late.combat, late.victim = true, "pet"
fire("UNIT_TARGET", "nameplate4")
has("Flanker", "first=idle", "victim=pet", "alert")
local extra = plate(5, {id="private-5", name="Patrol"})
sim.idle()
extra.combat, extra.victim = true, "pet"
tick()
has("Patrol", "grouped")
plate(5, nil)
has("NAME_PLATE_UNIT_REMOVED", "nameplate5")
assert(#db.history==3 and #db.history[1].mobs==2 and #sim.warnings==3)
units.pet.speed = sim.secret
units.pettarget = {id=sim.secret, name=sim.secret, combat=true, victim=sim.secret}
fire("UNIT_TARGET", "pet")
plate(6, {id=sim.secret, name=sim.secret, combat=true, victim=sim.secret})
tick()
has("pettarget", "no-id")
has("nameplate6", "id=hidden", "victim=hidden", "unwitnessed")
has("moving=hidden")
units.party1target = {id=sim.secret, name="Unknown patrol", combat=true, victim="pet", threat={pet=3}}
tick()
has("party1target", "Unknown patrol", "no-id", "combat=true", "victim=pet", "threat=3")
assert(#db.history==3 and #sim.warnings==3)
plate(9, {id="nine", name="private player", player=true})
plate(10, {id="ten", dead=true})
plate(11, {id="eleven", friendly=true})
has("nameplate9", "player-controlled")
has("nameplate10", "dead")
has("nameplate11", "not-attackable")
fire("PET_ATTACK_START")
fire("PET_ATTACK_STOP")
has("PET_ATTACK_START")
has("PET_ATTACK_STOP")
for _, line in ipairs(db.trace.lines) do
    assert(not line:find("private",1,true) and not line:find("table:",1,true))
end
print("PASS: rejected, late, successful, hidden and grouped observations")

-- Idle and settled mobs should not cause continual threat queries. A
-- change of combat state still needs to bypass the cache immediately.
units.party1target, units.pettarget = nil, nil
for i=20,119 do plate(i, {id="idle"..i, name="Resting"}) end
tick(3)
tick()
local queries, query = 0, UnitThreatSituation
function UnitThreatSituation(...)
    queries = queries + 1
    return query(...)
end
for i=1,5 do tick() end
assert(queries==0, queries.." unnecessary threat queries on stable plates")
units.nameplate20.combat, units.nameplate20.victim = true, "party1"
tick()
has("nameplate20", "other-victim")
assert(queries==1)
units.nameplate20.combat = false
tick()
assert(queries==2)
UnitThreatSituation = query
local lines = db.trace.lines
local before = #lines
for i=1,50 do tick(.02) end
assert(#lines-before < 5, "unchanged samples flooded the log")
cmd("mark")
has("MARK")
local n = #lines
assert(LeashViolationPanel:IsShown(), "recording controls should not dismiss history")
-- Recreate the UI in the *same* fight: the old mobs are still attacking.
sim.stop()
units.player.combat = true
sim.load()
assert(sim.timer and #sim.warnings==3, "reload treated the visible fight as a fresh pack")
tick(2)
assert(#lines==n and not db.trace.enabled and #db.history==3)
local valid = plate(8, {id="eight",name="Still working"})
sim.idle()
valid.combat, valid.victim = true, "pet"
tick()
assert(#lines==n and #db.history==3 and db.history[1].mobs[1]=="Still working" and #sim.warnings==4)
cmd("debug on")
tick()
cmd("debug")
sim.stop()
has("PLAYER_REGEN_ENABLED")
sim.kind = "none"
sim.start()
assert(sim.timer)
has("none", "watching")
sim.stop()
sim.kind = "raid"
sim.start()
assert(not sim.timer)
has("raid", "outside")
sim.stop()
sim.kind = "party"
units.pet = nil
sim.start()
has("no-pet")
sim.stop()
for i=1,550 do sim.start(); sim.stop() end
assert(#lines==1024 and db.trace.next>=1 and db.trace.next<=1024)
assert(not table.concat(lines):find("MARK", 1, true))
cmd("debug off")
local frozen = table.concat(lines)
sim.start()
sim.stop()
assert(frozen==table.concat(lines))
print("PASS: quiet sampling, freeze across reload, resume, gates and bounded ring")

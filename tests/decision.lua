-- At the same moment four previously idle mobs join an existing fight.
-- Three reveal their victims two scans later. The original decision must
-- survive a later swap even when all mob IDs are hidden.
local sim = dofile("tests/client.lua")
local u, db, hidden = sim.units, LeashViolationDB, sim.secret
local function has(mob, ...)
    for _, line in ipairs(db.trace.lines) do
        local found = line:find(" "..mob.." ", 1, true)
        for _, part in ipairs({...}) do
            if not line:find(part, 1, true) then found = false end
        end
        if found then return end
    end
    error("Missing "..mob.." decision: "..table.concat({...}, ", "))
end

u.party3 = {player=true, role="DAMAGER", name="Private member"}
u.partypet3 = {player=true, otherPet=true, name="Private demon", id="Private GUID"}
sim.start()
sim.idle(2)
local function mob(i, name)
    return sim.plate(i, {id=hidden, name=name})
end
local tank, conflict, direct, unknown = mob(1,"Guard"), mob(2,"Sentry"), mob(3,"Scout"), mob(4,"Patrol")
sim.idle(5)
tank.combat, tank.victim = true, "party1"
conflict.combat, direct.combat, unknown.combat = true, true, true
sim.tick()
sim.tick()
conflict.victim, conflict.threat = "partypet3", {partypet3=3, party1=1}
direct.victim, unknown.victim = "partypet3", hidden
sim.tick(.202)
assert(#sim.warnings==1 and sim.sounds==1 and #db.history[1].mobs==1)
assert(db.history[1].owner==u.party3.name and db.history[1].mobs[1]=="Scout")
has("Guard", "other-victim", "candidate=party1 via=direct veto=tank")
has("Sentry", "other-victim", "candidate=partypet3 via=direct veto=competing other=party1:1")
has("Scout", "partypet3-alert", "candidate=partypet3 via=direct")
has("Patrol", "candidate=unknown via=hidden veto=hidden-target")
conflict.victim, conflict.threat = "player", nil
sim.tick()
has("Sentry", "victim=player", "candidate=partypet3 via=direct veto=competing other=party1:1")
assert(#sim.warnings==1 and #db.history[1].mobs==1)

local function pull(name, target, threat)
    local m = mob(5, name)
    sim.idle()
    m.combat, m.victim, m.threat = true, target, threat
    sim.fire("UNIT_FLAGS","nameplate5")
end
u.partypet3.restricted = true
pull("Fallback", "partypet3")
has("Fallback", "candidate=partypet3 via=guid")
u.partypet3.restricted = nil
pull("Tanking", hidden, {partypet3=3})
has("Tanking", "candidate=partypet3 via=threat-hidden")
pull("Rival", nil, {party3=2, partypet3=3})
has("Rival", "candidate=partypet3 via=threat-none veto=competing other=party3:2")
pull("Weak", "partypet3", {partypet3=1})
has("Weak", "candidate=partypet3 via=direct veto=low-threat")
pull("Owner", "party3", {pet=3})
has("Owner", "candidate=party3 via=direct veto=competing other=pet:3")
pull("TankThreat", nil, {party1=3})
has("TankThreat", "candidate=party1 via=threat-none veto=tank")
u.foreign = {player=true, otherPet=true, name="Private outsider"}
pull("Outsider", "foreign")
has("Outsider", "candidate=unknown via=unmatched veto=not-party")
u.party1.role, u.party3.role = "NONE", "NONE"
pull("Unassigned", "party3")
has("Unassigned", "candidate=party3 via=direct veto=unknown-role")
assert(#sim.warnings==1 and #db.history[1].mobs==3)
local trace = table.concat(db.trace.lines,"\n")
assert(not trace:find("Private") and not trace:find("table:",1,true))
print("PASS: hidden IDs, delayed victims, original party and pet decisions, vetoes and privacy")

-- The current victim can become readable after the safe attribution window.
unknown.victim = "partypet3"
sim.fire("UNIT_TARGET", "nameplate4")
has("Patrol", "victim=partypet3", "candidate=unknown via=hidden veto=hidden-target")
u.partypet3target = {id=hidden, name="Offscreen", combat=true, victim="party3"}
sim.tick()
has("Offscreen", "no-id", "victim=party3")
u.partypet3target = nil
local delayed = mob(6, "Delayed")
sim.idle()
delayed.combat = true
sim.tick()
sim.tick(.7)
delayed.victim = "partypet3"
sim.tick()
has("Delayed", "victim=partypet3", "veto=window-expired")
assert(#sim.warnings==1 and #db.history[1].mobs==3)
sim.stop()

-- A pre-combat veto can discard the idle witness before scanning starts.
sim.fire("PLAYER_LEAVING_WORLD")
u.party1.role = "TANK"
local pre = mob(7, "Opening")
sim.idle()
pre.combat, pre.victim = true, "party1"
sim.fire("UNIT_FLAGS", "nameplate7")
has("PREPULL", "nameplate7", "candidate=party1 via=direct veto=tank")
assert(not sim.timer)
pre.victim = "partypet3"
sim.start()
assert(#sim.warnings==1)
local reset = mob(8, "Reset")
sim.idle()
reset.combat, reset.victim = true, "party1"
sim.tick()
has("Reset", "candidate=party1 via=direct veto=tank")
reset.combat, reset.victim = false, nil
sim.idle(2)
reset.combat, reset.victim = true, "partypet3"
sim.tick()
has("Reset", "candidate=partypet3 via=direct", "partypet3-alert")
for _,line in ipairs(db.trace.lines) do
    if line:find(" Reset ",1,true) and line:find("combat=false",1,true) then
        assert(not line:find("candidate=",1,true))
    end
end
assert(#sim.warnings==2 and not table.concat(db.trace.lines):find("Private"))
print("PASS: late party matches, untracked targets, expiry, pre-combat veto and reset")

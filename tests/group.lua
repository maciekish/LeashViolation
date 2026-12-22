-- A fresh add belongs to its first victim, not the next person to tank it.
local sim = dofile("tests/client.lua")
local u, fire, tick, plate = sim.units, sim.fire, sim.tick, sim.plate
local db, hidden = LeashViolationDB, sim.secret
local function expect(n, reason)
    assert(#sim.warnings==n and sim.sounds==n and #db.history==math.min(n,3),
        reason..": "..#sim.warnings.." warnings, expected "..n)
end
local function idle(index)
    return plate(index, {id="id"..index, name="Patrol "..index})
end
local function pull(index, victim, threat)
    local token = "nameplate"..index
    local mob = u[token]
    mob.combat, mob.victim, mob.threat = true, victim, threat
    fire("UNIT_FLAGS", token)
end
u.player.role = "DAMAGER"
u.party1 = {name="Shield", player=true, role="TANK"}
u.party2 = {name="Archer", player=true, role="DAMAGER"}
u.party3 = {name="Medic", player=true, role="HEALER"}
u.party4 = {name="Spare", player=true, role="NONE"}
u.partypet1 = {name="Wolf", player=true, otherPet=true}
u.partypet2 = {name="Wolf", player=true, otherPet=true}
local own = u.pet
u.pet = nil
idle(1)
sim.idle()
u.party2.combat = true
fire("UNIT_FLAGS", "party2")
pull(1, "party2")
tick()
expect(1, "party DPS pulled before I entered combat")
assert(db.history[1].owner=="Archer" and db.history[1].pet=="Butt pulled")
assert(sim.warnings[1]:find("Archer") and sim.warnings[1]:find("Patrol 1"))
sim.start()
tick(2)
expect(1, "joining combat repeated the pull")
u.party2.combat = false
fire("UNIT_FLAGS", "party2")
for i=2,7 do idle(i) end
sim.idle()
pull(2, "party1")
pull(2, "party3")
pull(2, "partypet1")
pull(3, "party3")
pull(4, "partypet1")
pull(5, "partypet2")
pull(6, "partypet1")
pull(7, "party3")
tick()
expect(4, "roles, switches, tank pet and interleaved groups")
assert(db.history[1].owner=="Archer" and db.history[1].pet=="Wolf")
assert(db.history[2].owner=="Shield" and #db.history[2].mobs==2)
assert(db.history[3].owner=="Medic" and #db.history[3].mobs==2)
assert(sim.warnings[3]:find("Shield") and sim.warnings[3]:find("Wolf"))
assert(not table.concat(db.trace.lines):find("Archer"))
assert(LeashViolationPanel:IsShown() and not LeashViolationPanel:IsClosing())
LeashViolationPanel:Fire("OnUpdate",1)
sim.wow.find(function(f) return f.text=="Archer  ·  Pet pull" end)
sim.wow.find(function(f) return f.text=="Medic  ·  Butt pulled" end)
print("PASS: group-first combat, DPS, healer, tank pet, two identical pet names and separate history")

tick(2)
u.player.role, u.party1.role, u.party2.mainTank = "TANK", "DAMAGER", true
for i=8,14 do idle(i) end
sim.idle()
pull(8, "player")
pull(9, "party2")
pull(10, "party4")
expect(5, "unassigned member with identified tank or ignored Main Tank")
assert(db.history[1].owner=="Spare")
u.player.role, u.party2.mainTank = "NONE", nil
u.party1.role, u.party2.role, u.party3.role = "NONE", "NONE", "NONE"
sim.idle(6)
pull(11, "party4")
pull(12, "player")
u.party3.role = hidden
pull(13, "party3")
pull(14, "partypet2")
expect(6, "unknown roles must not block pets or blame an unassigned tank")
assert(db.history[1].pet=="Wolf")
print("PASS: reassigned tank, self tank, Main Tank, missing and restricted roles")

tick(2)
u.party2.role, u.party3.role = "DAMAGER", "HEALER"
u.party1.role = "TANK"
for i=15,22 do idle(i) end
sim.idle()
pull(15, "party2", {party1=3})
pull(16, nil, {party1=3})
pull(16, "party2")
pull(17, "party1")
pull(17, "partypet2")
plate(23, {id="prior",name="Old fight",combat=true,victim="party3"})
u.stranger = {isPlayer=true, player=true}
pull(18, "stranger")
pull(19, nil, {party2=3, party3=3})
pull(20, hidden, {party1=3})
pull(20, "party3")
expect(6, "earlier aggro, conflict, stranger, or swap")
pull(21, hidden, {party2=3})
pull(22, nil, {partypet1=3})
expect(8, "sole tanking evidence for another player and pet")
assert(db.history[1].owner=="Shield" and db.history[2].owner=="Archer")
tick(2)
local late = idle(24)
sim.idle()
pull(24, nil)
tick()
late.victim = "party3"
fire("UNIT_TARGET","nameplate24")
expect(9, "delayed first victim")
tick(2)
u.partypet2target = {id="remote", name="Side mob"}
tick()
sim.idle()
u.partypet2target.combat, u.partypet2target.victim = true, "partypet2"
tick()
expect(10,"party pet target without a plate")
sim.stop()
print("PASS: conflicting evidence, delayed or hidden targets and party-pet target coverage")

for _,zone in ipairs({"none","raid","arena","pvp","scenario"}) do
    fire("PLAYER_LEAVING_WORLD")
    sim.kind, u.pet = zone, own
    idle(25)
    idle(26)
    sim.idle()
    sim.start()
    tick()
    pull(25, "party3")
    pull(26, "partypet1")
    tick()
    expect(10, "group detection outside a dungeon: "..zone)
    sim.stop()
end
print("PASS: no group warnings outside five-player dungeons")

-- Tank is still holding the opening pack when two other pulls happen.
fire("PLAYER_LEAVING_WORLD")
sim.kind = "party"
idle(27)
sim.idle()
sim.start()
pull(27, "party1", {party1=3})
tick(8)
for i=28,31 do idle(i) end
sim.idle()
pull(28, "party2", {party2=3})
pull(29, "party3", {party3=3})
pull(30, "party1", {party1=3})
pull(31, "party1", {party1=3})
tick()
pull(30, "party2", {party2=3})
pull(31, "party3", {party3=3})
pull(27, "partypet1")
tick()
expect(12, "two non-tank adds in the same ongoing fight")
assert(db.history[2].owner=="Archer" and db.history[2].mobs[1]=="Patrol 28" and #db.history[2].mobs==1)
assert(db.history[1].owner=="Medic" and db.history[1].mobs[1]=="Patrol 29" and #db.history[1].mobs==1)
print("PASS: DPS and healer pulled separate fresh adds during tank fight, two swaps ignored")

tick(2)
local detail = idle(32)
sim.idle()
detail.detail = {partypet1={hidden,3}}
pull(32, nil, {partypet1=hidden})
expect(13, "party pet with only detailed status available")
local mine = idle(33)
sim.idle()
mine.detail = {pet={hidden,3}}
pull(33, nil, {pet=hidden})
expect(14, "own pet with only detailed status available")
assert(table.concat(db.trace.lines,"\n"):find("simple=hidden detail=3",1,true))
sim.stop()
fire("PLAYER_LEAVING_WORLD")
u.nameplate34 = {id="before", name="Already engaged", combat=true, victim="party2"}
u.nameplate35 = {id="new", name="Resting"}
fire("PLAYER_ENTERING_WORLD")
sim.start()
sim.idle(2)
expect(14, "already engaged on reload")
pull(35, "party3")
expect(15, "idle nameplate already present on reload")
sim.stop()
print("PASS: separate detailed threat status, nameplates restored without treating reload as a pull")

-- Feign Death or the end of pet-only combat must not stop a party fight.
for _, entry in ipairs({"player", "pet", "reload"}) do
    fire("PLAYER_LEAVING_WORLD")
    u.party1.combat, u.party2.combat = true, true
    u.pet.combat = entry=="pet"
    if entry=="player" then sim.start()
    elseif entry=="pet" then fire("UNIT_FLAGS", "pet")
    else fire("PLAYER_ENTERING_WORLD") end
    tick(2)
    u.party2target = {id=entry, name="Hidden add"}
    tick()
    sim.idle()
    if entry=="player" then
        u.player.combat = false
        fire("PLAYER_REGEN_ENABLED")
    elseif entry=="pet" then
        u.pet.combat = false
        tick()
    end
    assert(sim.timer, "lost party observation on "..entry.." exit/reload")
    local n = #sim.warnings
    u.party2target.combat, u.party2target.victim = true, "party2"
    tick()
    expect(n+1, "missed party target after "..entry.." exit/reload")
    sim.start()
    tick()
    expect(n+1, "duplicate upon rejoining")
    u.player.combat = false
    fire("PLAYER_REGEN_ENABLED")
    u.party1.combat, u.party2.combat = false, false
    tick()
    assert(not sim.timer, "watcher remained after group combat ended")
    u.party2target = nil
end
print("PASS: group coverage through player exit, pet exit, reload and eventual idle")

u.party1.role, u.party2.role = "TANK", hidden
sim.start()
local prior = #sim.warnings
idle(36)
sim.idle()
pull(36, "party2")
expect(prior+1, "restricted role but another player is the assigned tank")
u.party2.mainTank = true
idle(37)
sim.idle()
pull(37, "party2")
expect(prior+1, "explicit Main Tank with a hidden role")
sim.stop()

sim.start()
tick(2)
local start = #sim.warnings
idle(38)
sim.idle()
pull(38, "pet", {party1=1,pet=3})
pull(38, "pet", {pet=3})
tick()
expect(start, "competing tank threat on a newly engaged pet victim")
idle(39)
sim.idle()
pull(39, "pet", {party1=0,pet=3})
expect(start+1, "zero threat should not block a direct pet victim")
sim.stop()
print("PASS: competing tank threat vetoes a pet swap, zero threat does not")

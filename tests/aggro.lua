-- Exercise combat entry in both orders, not only player-first pulls.
local sim = dofile("tests/client.lua")
local u, fire, tick, plate = sim.units, sim.fire, sim.tick, sim.plate
local db, pet, hidden = LeashViolationDB, u.pet, sim.secret
local function expect(n, reason)
    assert(#sim.warnings==n and sim.sounds==n and #db.history==math.min(n,3), reason)
end
local function reset()
    pet.combat, pet.overall, pet.speed = false, nil, hidden
    pet.restricted, u.pettarget = false, nil
    sim.stop()
    plate(1,nil)
    plate(2,nil)
end
local function wolf()
    return {id="one", name="Timber Wolf", combat=true, victim="pet"}
end

-- The pet gets too close and enters combat before the owner. No attack
-- and no readable speed or threat. The owner's combat event must not
-- discard this observation or issue a duplicate.
sim.kind = "none"
local mob = plate(1, {id="one", name="Timber Wolf"})
sim.idle()
mob.combat, mob.victim, pet.combat, pet.speed = true, "pet", true, hidden
fire("UNIT_FLAGS", "pet")
tick()
expect(1, "missed the pet's combat entry before the owner")
assert(db.history[1].mobs[1]=="Timber Wolf")
sim.start()
tick(2)
expect(1, "owner combat duplicated the pet's pull")
reset()

sim.kind = "party"
-- The pet retaliating must not cancel direct first-victim evidence.
pet.combat = true
mob = plate(1, {id="one", name="Timber Wolf"})
sim.idle()
mob.combat, mob.victim = true, "pet"
sim.start()
fire("PET_ATTACK_START")
tick(.25)
expect(2, "pet retaliation suppressed first victim")
reset()

-- A late plate alone isn't a pull. Once a different anonymous plate has
-- been idle, pet ownership may identify its otherwise restricted victim.
pet.combat, pet.restricted, pet.minion, pet.owned = true, true, true, true
sim.start()
tick(.25)
mob = plate(1, {id=hidden, name=hidden, combat=true, victim="pet", threat={pet=hidden}})
tick(.25)
expect(2, "late plate counted as a pull")
mob = plate(1, {id=hidden,name=hidden})
sim.idle()
mob.combat, mob.victim, mob.threat = true, "pet", {pet=hidden}
tick()
expect(3, "restricted plate failed to use pet ownership")
assert(db.history[1].mobs[1]=="Unknown mob")
reset()

-- A player or somebody else's pet is not our pet. A later switch to the
-- pet is not a pull, even if it takes place during the first second.
u.party1.restricted, u.party1.isPlayer = true, true
u.partypet1 = {player=true, minion=true, otherPet=true, restricted=true}
pet.combat, pet.speed = true, 7
local tank = plate(1,{id="tank",name="Tank mob"})
local other = plate(2,{id="other",name="Other pet mob"})
sim.idle()
tank.combat, tank.victim = true,"party1"
other.combat, other.victim = true,"partypet1"
sim.start()
tick(.21)
tank.victim, other.victim = "pet","pet"
tick(.2)
expect(3, "another unit pulled first")
reset()

-- Two new mobs can be completely anonymous mid-fight. Keep a readable
-- earlier name only while the plate lives and count each mob once.
pet.combat, pet.restricted, pet.owned = true, true, hidden
sim.start()
tick(2)
mob = plate(1, {id="patrol",name="Patrol"})
sim.idle()
mob.id, mob.name, mob.victim, mob.combat = hidden, hidden, "pet", true
fire("UNIT_TARGET","nameplate1")
tick()
expect(4, "restricted pet victim mid-fight")
assert(db.history[1].mobs[1]=="Patrol")
local second = plate(2,{id=hidden,name=hidden})
sim.idle()
second.combat, second.victim, second.tanking = true,hidden,true
fire("UNIT_THREAT_SITUATION_UPDATE","pet")
tick()
assert(#db.history[1].mobs==2, "missing independent tanking signal")
tick(2)
expect(4, "repeated alert for one pack")
reset()

-- No plate at all: the pet's own overall tanking signal should suffice
-- on fresh combat entry, but never on a reload or a later Growl.
pet.combat, pet.overall = true, 3
fire("UNIT_THREAT_SITUATION_UPDATE","pet")
tick(.25)
tick(.25)
expect(5,"missed a pet tanking before the player, out of nameplate range")
assert(sim.warnings[5]=="Unseen mob on your pet" and db.history[1].mobs[1]=="Patrol")
pet.combat = false
tick()
assert(not sim.timer, "pet-only watcher leaked")
pet.combat, u.player.combat = true, true
plate(1, wolf())
fire("PLAYER_ENTERING_WORLD")
tick(2)
fire("UNIT_THREAT_SITUATION_UPDATE","pet")
tick()
expect(5, "reload duplicated a pull")
reset()
print("PASS: pet-first combat, retaliation, delayed and restricted mobs, no-plate tanking and swaps")

-- Outdoors from rest: player event first, pet does not attack. Nameplate
-- becomes active after a poll; do not mistake subsequent aggro for a pull.
sim.kind = "none"
pet.speed, pet.combat = 7, true
mob = plate(1, {id="outdoor",name="Forest Spider"})
sim.idle()
sim.start()
tick(.21)
mob.combat, mob.victim = true, "pet"
fire("UNIT_TARGET", "nameplate1")
tick(.2)
expect(6,"outdoor body pull from rest")
assert(db.history[1].mobs[1]=="Forest Spider")
tick(6)
local add = plate(2, {id="outdoor2",name="Wild Boar"})
sim.idle()
add.combat, add.victim = true, "pet"
tick()
expect(7,"outdoor second pull")
reset()

-- The hunter can be far enough away that no nameplate is exposed.
-- A hostile hit on the targetless pet is a fallback; healing is not.
pet.combat = true
fire("UNIT_FLAGS", "pet")
fire("UNIT_COMBAT","pet","HEAL")
tick(.21)
expect(7,"a heal is not a pull")
fire("UNIT_COMBAT","pet","WOUND")
tick(.21)
expect(8,"unseen mob hit the pet on combat entry")
assert(sim.warnings[8]=="Unseen mob on your pet" and db.history[1].mobs[1]=="Wild Boar")
reset()

-- Owner pulled the mob; a quick Growl still is not a pet pull.
pet.combat = true
mob = plate(1, {id="other",name="Lion",combat=true,victim="player"})
sim.start()
pet.overall, mob.victim = 3, "pet"
fire("UNIT_COMBAT","pet","WOUND")
tick(.3)
expect(8,"a quick taunt must not trigger the anonymous fallback")
reset()
print("PASS: outdoor proximity, extra add, first incoming hit offscreen and quick Growl")

-- A guardian or totem is not the player's active pet.
u.guardian = {player=true, minion=true, restricted=true, owned=true}
pet.combat, pet.speed = true, 7
plate(1, {id="totem", name="Spider", combat=true, victim="guardian"})
sim.start()
tick(.3)
expect(8, "owned guardian is not the active pet")
reset()

-- Splash damage after the owner starts combat is not pet-first evidence.
pet.combat = true
sim.start()
fire("UNIT_COMBAT", "pet", "WOUND")
tick(.3)
expect(8, "splash damage alone isn't evidence of a pull")
pet.overall = 3
tick(.21)
expect(8, "tanking after the player pulled is not a pet opener")
reset()

-- An unrelated enemy was already in combat with someone outside the party.
-- It must not veto the pet's new tanking signal just because it is visible.
u.bystander = {isPlayer=true, player=true}
u.target = plate(1, {id="other", name="Old fight", combat=true, victim="bystander"})
tick(2)
pet.combat, pet.overall = true, 3
fire("UNIT_FLAGS", "pet")
tick(.3)
expect(9, "old fight masked a fresh offscreen pull")
reset()
print("PASS: guardians, splash damage and unrelated outdoor combat")

-- Reproduce an out-of-combat body pull on a restricted Forever map.
local sim = dofile("tests/client.lua")
local units, fire, tick, plate = sim.units, sim.fire, sim.tick, sim.plate
local db, hidden = LeashViolationDB, sim.secret
local function chaser()
    return {id=hidden, name=hidden, combat=true, victim=hidden}
end
local function approach()
    local mob = chaser()
    mob.combat, mob.victim = false, nil
    plate(1,mob)
    sim.idle()
    mob.combat, mob.victim = true, hidden
    return mob
end
local function entry()
    sim.start()
    units.pet.speed = hidden
    tick(.208)
end
local function expect(count, why)
    assert(#sim.warnings==count and sim.sounds==count and #db.history==math.min(count,3), why)
end

-- At the player's combat event the pet was already moving in combat,
-- targetless. The only plate had a hidden victim, no readable ID or name,
-- and nil pet threat. Speed became secret on the very next poll.
units.party1target = units.player
units.pet.speed, units.pet.combat = 7, true
plate(1, chaser())
entry()
expect(0, "already engaged plate bypassed the idle rule")
sim.stop()
units.pet.speed = 7
approach()
entry()
expect(1, "expected warning at first poll, before the attack event")
tick(1.504)
fire("PET_ATTACK_START")
tick(2.429)
expect(1, "The targetless pet's proximity opener was swallowed by the baseline")
assert(db.history[1].mobs[1]=="Unknown mob" and sim.warnings[1]:find("Possible pet pull"))
assert(table.concat(db.trace.lines, "\n"):find("body%-pull"))
fire("PET_ATTACK_STOP")
sim.stop()
print("PASS: witnessed targetless opener warns before the later attack despite hidden data")

-- No recording required. Keep a readable pre-combat name for the life
-- of a plate only. A recycled plate must not inherit the former name.
SlashCmdList.LEASHVIOLATION("mark")
local saved = table.concat(db.trace.lines)
local first = plate(1, {id="first",name="Cave Bat"})
plate(2, {id="old", name="Stale mob"})
local second = plate(2, {id=hidden,name=hidden})
sim.idle()
first.id, first.name, first.combat, first.victim = hidden, hidden, true, hidden
second.combat, second.victim = true,hidden
units.pet.speed = 7
entry()
tick(2)
expect(2, "one warning per pack with diagnostics frozen")
local names = db.history[1].mobs
table.sort(names)
assert(#names==2 and names[1]=="Cave Bat" and names[2]=="Unknown mob")
assert(table.concat(db.trace.lines)==saved)
sim.stop()
plate(2, nil)
print("PASS: pack grouping, plate-bound names, frozen trace and no duplicate warnings")

local function quiet(why, setup, beforeTick)
    local mob = approach()
    units.pet.speed, units.pet.combat = 7, true
    units.party1.combat, units.pettarget, units.target = false, nil, nil
    if setup then setup(mob) end
    sim.start()
    if beforeTick then beforeTick(mob) end
    tick(.21)
    tick(2)
    units.party1.combat = false
    sim.stop()
    fire("PET_ATTACK_STOP")
    expect(2, why)
end
quiet("stationary pet", function() units.pet.speed=0 end)
quiet("secret speed", function() units.pet.speed=hidden end)
quiet("owner only", function() units.pet.combat=false end)
quiet("already attacking", function() fire("PET_ATTACK_START") end)
quiet("commanded target", function(mob) units.pettarget=mob end)
quiet("nearly simultaneous pet attack", nil, function() fire("PET_ATTACK_START") end)
quiet("different victim", function(mob) mob.victim="party1" end)
quiet("late tank target", nil, function(mob) mob.victim="party1" end)
quiet("late tank threat", nil, function(mob) mob.threat={party1=3} end)
units.player.role = "TANK"
quiet("player tank threat", function(mob) mob.threat={player=3} end)
units.player.role = "DAMAGER"
quiet("pet not tanking", function(mob) mob.threat={pet=1} end)
quiet("joining existing fight", function()
    units.party1.combat=true
    fire("UNIT_FLAGS", "party1")
    tick(.5)
end)
quiet("no mob target", function(mob) mob.victim=nil end)
quiet("no mob", nil, function() plate(1, nil) end)
quiet("unrelated ongoing fight", function()
    units.pet.combat = false
    fire("UNIT_FLAGS","nameplate1")
    tick(3)
    units.pet.combat = true
end)
quiet("pet acquired target between polls", nil, function(mob)
    units.pettarget=mob
    fire("UNIT_TARGET", "pet")
    units.pettarget=nil
end)
quiet("conflicting pack", function()
    local other = plate(2, {id="tankMob",name="Other pull"})
    sim.idle()
    other.combat, other.victim = true, "party1"
end)
plate(2,nil)
quiet("empty baseline", function() plate(1,nil) end, function() plate(1,chaser()) end)
quiet("different mob on recycled plate", nil, function() plate(1,chaser()) end)
quiet("different readable GUID", function(mob) mob.id="A" end, function(mob)
    mob.id="B"
    fire("UNIT_FLAGS","nameplate1")
end)
quiet("same GUID but interrupted plate", function(mob) mob.id="A" end, function(mob)
    plate(1,mob)
end)
quiet("idle at baseline", function(mob) mob.combat=false end, function(mob)
    mob.combat=true
    fire("UNIT_FLAGS","nameplate1")
end)
quiet("already fighting on reload", function()
    units.player.combat=true
    fire("PLAYER_ENTERING_WORLD")
end)
quiet("replacement pet", nil, function() fire("UNIT_PET", "player") end)
print("PASS: ordinary party pulls, conflicting or missing evidence, commands and reloads stay quiet")

-- A group combat flag in the same update batch doesn't establish a lead.
approach()
units.party1.combat=false
fire("UNIT_FLAGS","party1")
units.party1.combat=true
fire("UNIT_FLAGS","party1")
tick(.05)
units.pet.speed=7
entry()
expect(3, "same-batch combat flag should not veto a proximity pull")
units.party1.combat = false
sim.stop()
print("PASS: same mob required at both samples, simultaneous group flags do not imply prior combat")

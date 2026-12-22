-- No NPC identifiers: only what the client revealed about each enemy.
local sim = dofile("tests/client.lua")
local u, fire, tick, plate = sim.units, sim.fire, sim.tick, sim.plate
local db, secret = LeashViolationDB, sim.secret
local owner = "Creature-0-0001-123-456-12345-00000001"
u.party2 = {player=true, role="HEALER", name="Medic"}
u.partypet1 = {player=true, otherPet=true, name="Wolf"}
u.pet.combat = true
local function engage(i, victim)
    local token = "nameplate"..i
    u[token].combat, u[token].victim = true, victim
    fire("UNIT_FLAGS", token)
end
local function quiet(reason)
    assert(#sim.warnings==0 and sim.sounds==0 and #db.history==0 and not sim.countdown, reason)
end
sim.start()
tick(2)
for i, source in ipairs({"pet", "player", "party2", "partypet1"}) do
    local id = "wave"..i
    plate(1, {id=id.."a", name="Wave", combat=true, victim=source, threat={[source]=3}})
    tick()
    quiet("already engaged on "..source)
    local brief = plate(2, {id=id.."b", name="Wave", owner=secret})
    tick(.05)
    engage(2,source)
    tick(2)
    brief.victim = "pet"
    tick()
    quiet("short idle or later swap on "..source)
    local known = plate(3, {id=id.."c", name="Minion", owner=owner})
    sim.idle()
    known.owner = secret
    engage(3,source)
    quiet("earlier readable owner lost on "..source)
end
local patrol = plate(4, {id="patrol", name="Twin", owner=secret})
local summoned = plate(5, {id="summon", name="Twin"})
sim.idle()
summoned.owner = owner
engage(5, "party2")
plate(6, {id="wave", name="Twin", combat=true, victim="party2"})
quiet("new owner or wave at first aggro")
engage(4,"party2")
assert(#sim.warnings==1 and sim.sounds==1 and db.history[1].owner=="Medic")
plate(7, {id="another", name="Twin", combat=true, victim="party2"})
tick()
assert(#db.history[1].mobs==1 and db.history[1].mobs[1]==patrol.name)
assert(not table.concat(db.trace.lines):find(owner,1,true))
print("PASS: known, obscured and instant summons ignored; identical-name patrol counted during the wave")

-- Don't transfer pre-pull idle time to a flicker in the combat flag.
patrol.combat, patrol.victim = false, nil
tick()
engage(4,"pet")
assert(#sim.warnings==1, "brief combat reset inherited the old idle interval")

-- A gap followed by a brief idle sample does not repair the old witness.
for i,mode in ipairs({"gap","replaced","filtered","retarget","absent"}) do
    local mob = {id=mode,name="Lost"}
    if i<=3 then plate(8,mob) else u.target=mob end
    sim.idle()
    if mode=="gap" then tick(2)
    elseif mode=="replaced" then plate(8,mob)
    elseif mode=="filtered" then mob.friendly=true; tick(); mob.friendly=nil; tick()
    elseif mode=="retarget" then fire("PLAYER_TARGET_CHANGED"); tick()
    else u.target=nil; tick(); u.target=mob; tick() end
    mob.combat, mob.victim = true, "pet"
    tick()
    assert(#sim.warnings==1 and #db.history[1].mobs==1, mode)
    plate(8,nil)
    u.target=nil
end
sim.stop()
print("PASS: gap, recycled plate, non-attackable interval and interrupted aliases invalidate idle time")

for i, zone in ipairs({"party","none"}) do
    fire("PLAYER_LEAVING_WORLD")
    sim.kind = zone
    u.pet.speed = 7
    local minion = plate(1,{id="summon", name="Spirit", owner=owner})
    tick(2)
    minion.owner, minion.combat, minion.victim = secret,true,secret
    sim.start()
    tick()
    sim.stop()
    plate(1,{id="flash", name="Flash"})
    tick(.05)
    engage(1,"pet")
    tick(2)
    sim.start()
    tick()
    assert(#sim.warnings==i and #db.history==i, "opener bypass in "..zone)
    sim.stop()
    UnitOwnerGUID = nil
    local mob = plate(1,{id="real",name="Roamer"})
    tick(1)
    mob.combat, mob.victim = true,"pet"
    sim.start()
    tick()
    sim.stop()
    assert(db.history[1].mobs[1]=="Roamer" and #sim.warnings==i+1)
    UnitOwnerGUID = sim.ownerGUID
end
print("PASS: pre-combat owner and idle evidence cover proximity openers across zones without requiring the API")

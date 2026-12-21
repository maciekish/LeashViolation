local sim = dofile("tests/client.lua")
local history, panel = LeashViolationDB.history, LeashViolationPanel
local function add(i, name, source)
    local mob = sim.plate(i,{id="fresh"..i, name=name})
    mob.combat, mob.victim = true, source or "pet"
    sim.fire("UNIT_FLAGS","nameplate"..i)
end
local function row(name)
    return sim.wow.find(function(f) return f.data and f.name and f.name:GetText()==name end)
end

sim.start()
sim.tick(2)
SlashCmdList.LEASHVIOLATION()
panel:Fire("OnUpdate",1)
add(1,"Twilight Worg")
local first = history[1]
assert(row("Twilight Worg") and #sim.warnings==1 and sim.sounds==1)
sim.tick(1.5)
add(2,"Wolf")
assert(#history==1 and #first.mobs==2,"split a pack after just 1.5 seconds")
row("Twilight Worg + 1")
sim.tick(2.5)
add(3,"Wolf")
sim.tick(1)
add(4,"Bear")
local worg = row("Twilight Worg + 3")
assert(worg.value:GetText()=="5 seconds ago")
assert(#history==1 and #sim.warnings==1 and sim.sounds==1)
worg:Fire("OnEnter")
assert(GameTooltip.line=="Twilight Worg\nWolf\nWolf\nBear")
worg:Fire("OnLeave")
sim.tick(.01)
add(5,"Scout")
assert(row("Scout") and history[2]==first and #first.mobs==4 and sim.sounds==2)
sim.stop()
print("PASS: single, five-second pack, hover, repeated names and first pull after cutoff")

-- Four independent sources can push a still-growing pack out of history.
sim.units.party2 = {player=true,role="HEALER",name="Medic"}
sim.units.partypet1 = {player=true,otherPet=true,name="Wolf"}
sim.start()
sim.tick(2)
add(6,"Prowler","party2")
add(7,"Broodling","player")
add(8,"Sentry","partypet1")
add(9,"Wasp")
assert(#history==3 and history[3].mobs[1]=="Broodling")
sim.tick(2)
add(10,"Skirmisher","party2")
assert(#history==3 and row("Prowler + 1").detail:GetText()=="Medic  ·  Butt pulled")
assert(sim.sounds==6 and #sim.warnings==6,"repeated warning for an evicted pack")
sim.stop()
print("PASS: four interleaved sources and an evicted pack that grew again")

-- Reserve the suffix even for long localized names and two-digit packs.
local long = string.rep("É",40)
local names = {long}
for i=1,12 do names[#names+1]="Wolf" end
LeashViolationDB = {enabled={drawer=false},history={{at=time(),pet="Biscuit",mobs=names}}}
sim.load()
SlashCmdList.LEASHVIOLATION()
local label = sim.wow.find(function(f) return f.data and f.data.label==long end)
local shown = label.name:GetText()
local prefix = assert(shown:match("^(.*)… %+ 12$"))
assert(#prefix>0 and prefix==string.rep("É",#prefix/2) and label.name:GetUnboundedStringWidth()<=label.name:GetWidth())
label:Fire("OnEnter")
assert(GameTooltip.line==table.concat(names,"\n"))
print("PASS: shortens the name, not the pack count or tooltip")

-- A saved instrument theme uses a larger readout and a leading marker.
LeashViolationDB = {theme="fms",enabled={drawer=true},history={
    {at=time(),pet="Wolf",mobs={string.rep("W",18),"X","Y","Z"}},
}}
sim.load()
SlashCmdList.LEASHVIOLATION()
local readout = sim.wow.find(function(f) return f.data and f.data.label==string.rep("W",18) end).name
assert(readout:GetText():match("^<.* %+ 3$") and readout:GetUnboundedStringWidth()<=readout:GetWidth(),
    "instrument prefix or readout font clipped the count")

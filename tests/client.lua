-- Replay unit snapshots using the released SwicUI widget code and frame mock.
local library = os.getenv("SWICUI_DIR") or "../SwicUI"
local wow = dofile(library.."/tests/wow.lua")
local Frame = getmetatable(UIParent).__index
local sim = {wow = wow, clock = 0, kind = "party", warnings = {}, sounds = 0, secret = {}}
local units = {player = {player = true, role = "DAMAGER"}, party1 = {player = true, role = "TANK"}, pet = {name = "Biscuit", player = true}}
sim.units = units
local listeners = {}
function Frame:RegisterEvent(event) listeners[event] = self end
function sim.fire(event, unit, ...)
    assert(listeners[event], "Not registered: "..event):Fire("OnEvent", event, unit, ...)
end
function sim.tick(seconds)
    sim.clock = sim.clock + (seconds or .2)
    if sim.timer then sim.timer() end
    if sim.countdown then sim.countdown() end
    if sim.refresh and sim.refresh.due <= sim.clock then
        local callback = sim.refresh.callback
        sim.refresh = nil
        callback()
    end
end
C_Timer = {}
function C_Timer.NewTimer(delay, callback)
    assert(not sim.refresh and delay > 0)
    sim.refresh = {due = sim.clock + delay, callback = callback}
    function sim.refresh:Cancel()
        assert(self == sim.refresh)
        sim.refresh = nil
    end
    return sim.refresh
end
function C_Timer.NewTicker(delay, callback)
    if delay == .1 then
        assert(not sim.countdown, "duplicate auto-close ticker")
        sim.countdown = callback
        return {Cancel = function() sim.countdown = nil end}
    end
    assert(not sim.timer and delay == .2)
    sim.timer = callback
    return {Cancel = function() sim.timer = nil end}
end
local function get(unit)
    if units[unit] then return units[unit] end
    local base = unit:match("^(.+)target$")
    local victim = units[base] and units[base].victim
    if victim == sim.secret then return sim.secret end
    return units[victim]
end
C_CVar = {GetCVarBool = function(key)
    assert(key == "nameplateShowEnemies")
    return true
end}
function GetUnitSpeed(unit) return get(unit).speed or 0 end
function GetTime() return sim.clock end
function time() return 1797794000 + math.floor(sim.clock) end
date = os.date
function IsInInstance() return sim.kind ~= "none", sim.kind end
function UnitExists(unit) return get(unit) ~= nil end
function UnitName(unit) return get(unit).name end
function UnitGroupRolesAssigned(unit) return get(unit).role or "NONE" end
function GetPartyAssignment(assignment, unit)
    assert(assignment == "MAINTANK")
    return get(unit).mainTank or false
end
function sim.ownerGUID(unit) return get(unit).owner end
UnitOwnerGUID = sim.ownerGUID
function UnitGUID(unit) return get(unit).id end
function UnitAffectingCombat(unit) return get(unit).combat end
function UnitCanAttack(_, unit) return not get(unit).friendly end
function UnitPlayerControlled(unit) return get(unit).player end
function UnitIsDeadOrGhost(unit) return get(unit).dead end
function UnitIsPlayer(unit) return get(unit).isPlayer or false end
function UnitIsOtherPlayersPet(unit) return get(unit).otherPet or false end
function UnitPlayerOrPetInParty(unit)
    local v = get(unit)
    return v == units.player or v == units.pet or v == units.party1 or v == units.partypet1
end
function UnitIsMinion(unit) return get(unit).minion or false end
function UnitIsOwnerOrControllerOfUnit(owner, unit)
    assert(owner=="player")
    return get(unit).owned
end
function UnitIsUnit(a, b)
    if get(a) == sim.secret or (get(a) and get(a).restricted) then return sim.secret end
    return get(a) == get(b)
end
function UnitThreatSituation(ally, unit)
    if not unit then return get(ally).overall end
    local threat = get(unit).threat
    return threat and threat[ally]
end
function UnitDetailedThreatSituation(ally, unit)
    local mob = get(unit)
    if mob.detail and mob.detail[ally] then return unpack(mob.detail[ally]) end
    if ally == "player" then return mob.playerTanking end
    if ally == "pet" then return mob.tanking end
end
function issecretvalue(v) return v == sim.secret end
UnitClass = UnitClass or function() return "Hunter", "HUNTER" end
SOUNDKIT = {RAID_WARNING=8959, RAID_BOSS_EMOTE_WARNING=12197, READY_CHECK=8960,
            MAP_PING=3175, ALARM_CLOCK_WARNING_1=18871, PVP_THROUGH_QUEUE=8459}
function PlaySound(kit)
    assert(type(kit) == "number")
    sim.lastKit = kit
    sim.sounds = sim.sounds + 1
    return true, sim.sounds
end
function StopSound(handle)
    assert(handle and handle <= sim.sounds)
    sim.stopped = handle
end
RaidWarningFrame = {}
function RaidWarningFrame:AddMessage(text, color, seconds)
    assert(color.r and seconds > 0)
    table.insert(sim.warnings, text)
end
function sim.plate(index, data)
    local unit = "nameplate"..index
    if units[unit] then sim.fire("NAME_PLATE_UNIT_REMOVED", unit) end
    units[unit] = data
    if data then sim.fire("NAME_PLATE_UNIT_ADDED", unit) end
    return data
end
-- Keep normal scans running while an enemy stands idle for one second.
function sim.idle(seconds)
    for i=1,(seconds or 1)*4 do sim.tick(.25) end
end
function sim.start()
    units.player.combat = true
    sim.fire("PLAYER_REGEN_DISABLED")
end
function sim.stop()
    units.player.combat = false
    sim.fire("PLAYER_REGEN_ENABLED")
    assert(not sim.timer)
end
function sim.load()
    sim.refresh, sim.countdown = nil, nil
    wow.reset()
    listeners = {}
    SlashCmdList = {}
    wow.loadAddon(library.."/SwicUI", "SwicUI")
    wow.loadAddon(os.getenv("LEASH_DIR") or "LeashViolation", "LeashViolation")
    sim.fire("PLAYER_LOGIN")
    sim.fire("PLAYER_ENTERING_WORLD")
end
sim.load()
return sim

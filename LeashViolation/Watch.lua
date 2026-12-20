local _, addon = ...
local frame = CreateFrame("Frame")
local plates, seen = {}, {}
local ticker, armedAt, packStart
local targets = {"target", "pettarget", "focus", "party1target", "party2target", "party3target", "party4target"}
local allies = {"player", "party1", "party2", "party3", "party4",
                "partypet1", "partypet2", "partypet3", "partypet4"}

local function readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- Local test flight recorder. Keep only changes, never GUIDs or player names.
local trace, samples, serial, heartbeat
local function log(event, details)
    if not trace or not trace.enabled then return end
    trace.lines[trace.next] = ("%s %.3f %s %s"):format(date("%H:%M:%S"), GetTime(), event, details or "")
    trace.next = trace.next % 1024 + 1
end

function addon.traceCommand(command)
    if command == "mark" or command == "debug off" then
        log(command == "mark" and "MARK" or "STOP")
        trace.enabled = false
        print("Leash Violation: trace frozen. /reload after combat to save it. /leash debug on resumes.")
    elseif command == "debug on" then
        trace.enabled = true
        samples, heartbeat = {}, nil
        log("RESUME", ticker and "watching" or "inactive")
        print("Leash Violation: recording. /leash mark freezes the trace.")
    elseif command == "debug" then
        print(("Leash Violation: %s (%d/1024). /leash mark to freeze, /leash debug on to resume.")
            :format(trace.enabled and "recording" or "frozen", #trace.lines))
    else
        return false
    end
    return true
end

local function changed(key, event, value)
    local last = samples[key]
    if not last or last.value ~= value then
        last = {value=value}
        samples[key] = last
        log(event, key.." "..value)
    end
    return last
end

local function petSample(now)
    local speed = readable(GetUnitSpeed("pet"))
    local moving = speed and tostring(speed > 0) or "hidden"
    changed("pet", "SCAN", "moving="..moving.." combat="..tostring(UnitAffectingCombat("pet"))
        .." target="..tostring(UnitExists("pettarget")))
    if not heartbeat or now - heartbeat >= 5 then
        local count = 0
        for _ in pairs(plates) do count = count + 1 end
        log("SCAN", "plates="..count.." enemies="..tostring(C_CVar.GetCVarBool("nameplateShowEnemies")))
        heartbeat = now
    end
end

-- For a mob that only just came into view already fighting, require extra
-- evidence: the pet is tanking it and nobody else in the party is on its list.
local function competingThreat(unit, status)
    if not status or status < 2 then return "low-threat" end
    for _, ally in ipairs(allies) do
        if UnitExists(ally) then
            local other = UnitThreatSituation(ally, unit)
            if issecretvalue and issecretvalue(other) then return "other="..ally..":hidden" end
            if other ~= nil then return "other="..ally..":"..other end
        end
    end
end

local function decide(unit, state, now, guid, onPet, status)
    if not state.first then
        state.first = now
        state.witnessed = state.idleAt and now - state.idleAt <= .6
        if now < armedAt then return "opener" end
        if not state.witnessed and not guid then return "hidden-id" end
    end

    -- Combat and target updates can arrive separately. Once we know the
    -- first victim, a later taunt or Growl must never turn into a pull.
    if now - state.first > 1 then return "timeout" end
    if onPet == nil then
        if not status then return nil end
        if status < 2 then return "low-threat" end
    elseif not onPet then
        return "other-victim"
    end
    if not state.witnessed then
        if not status then return nil end
        local conflict = competingThreat(unit, status)
        if conflict then return conflict end
    end

    local mob = readable(UnitName(unit)) or "Unknown mob"
    -- Collapse a pack into one alert without extending the interval on every add.
    local samePack = packStart and now - packStart < 1
    if not samePack then packStart = now end
    addon.record(mob, readable(UnitName("pet")) or "your pet", samePack)
    return samePack and "grouped" or "alert"
end

local function observe(unit, now, event, passive)
    local debug = trace and trace.enabled
    if not UnitExists(unit) then
        if debug and samples[unit] then changed(unit, event, "absent") end
        return
    end
    local filter = UnitPlayerControlled(unit) and "player-controlled" or UnitIsDeadOrGhost(unit) and "dead"
        or not UnitCanAttack("player", unit) and "not-attackable"
    if filter then
        if debug then changed(unit, event, filter) end
        return
    end
    local guid = readable(UnitGUID(unit))
    -- Keep the same observation if the GUID becomes secret. A plate token
    -- alone is only valid until NAME_PLATE_UNIT_REMOVED.
    local untracked = not guid and not plates[unit]
    if untracked and not debug then return end
    local state = (guid and seen[guid]) or seen[unit] or {}
    local fighting = UnitAffectingCombat(unit)
    -- A threat update can be shorter than the poll interval. Capture it
    -- without priming the idle check or deciding the pull any earlier.
    if not passive and not untracked then
        if guid then seen[guid] = state end
        if plates[unit] then seen[unit] = state end
        if not fighting then
            state.idleAt, state.first, state.closed = now, nil, nil
        end
    end
    if not debug and (not fighting or state.closed) then return end

    -- Keep sampling late targets for two seconds. After that, rely on
    -- events for stable units, but always check identity and combat above.
    local stable = not fighting and "idle" or state.closed and now - state.first > 2 and state.closed
    local last = samples[unit]
    if event == "SCAN" and stable and last and last.state == state
        and last.stable == stable and last.known == (guid ~= nil) then return end

    local target, onPet = unit.."target", nil
    local hasTarget = UnitExists(target)
    if hasTarget then onPet = readable(UnitIsUnit(target, "pet")) end
    local threat = UnitThreatSituation("pet", unit)
    local status = readable(threat)
    if not passive and not untracked and fighting and not state.closed then
        state.closed = decide(unit, state, now, guid, onPet, status)
    end
    if debug then
        if not state.id and not passive and not untracked then serial = serial + 1; state.id = serial end
        local victim = not hasTarget and "none" or onPet == nil and "hidden" or onPet and "pet" or "other"
        if victim == "other" and readable(UnitIsUnit(target, "player")) then victim = "player" end
        local evidence = issecretvalue and issecretvalue(threat) and "hidden" or tostring(status)
        local first = state.first and (state.witnessed and "idle" or "unseen") or "-"
        local result = untracked and "no-id" or not fighting and "idle" or not state.first and "pending"
            or state.closed or "waiting"
        local line = ("#%d %s id=%s combat=%s first=%s victim=%s threat=%s %s"):format(
            state.id or 0, readable(UnitName(unit)) or "?", guid and "known" or "hidden",
            tostring(not not fighting), first, victim, evidence, result)
        local sample = changed(unit, event, line)
        sample.state, sample.stable, sample.known = state, stable, guid ~= nil
    end
end

local function scan()
    local now = GetTime()
    if trace and trace.enabled then petSample(now) end
    for unit in pairs(plates) do observe(unit, now, "SCAN") end
    for _, unit in ipairs(targets) do observe(unit, now, "SCAN") end
end

local function combat(active, event)
    if ticker then ticker:Cancel(); ticker = nil end
    seen, packStart = {}, nil
    samples, serial, heartbeat = {}, 0, nil
    local _, kind = IsInInstance()
    local gate = not active and "inactive" or kind ~= "party" and "outside" or not UnitExists("pet") and "no-pet"
    log(event, kind.." "..(gate or "watching").." enemies="..tostring(C_CVar.GetCVarBool("nameplateShowEnemies")))
    if gate then return end
    -- Establish a baseline for the opener, reloads and replacement pets.
    armedAt = GetTime() + 1
    scan()
    ticker = C_Timer.NewTicker(.2, scan)
end

frame:SetScript("OnEvent", function(_, event, unit)
    if issecretvalue and issecretvalue(unit) then return end
    if event == "PLAYER_LOGIN" then
        addon.login()
        local db = LeashViolationDB
        db.trace = db.trace or {enabled=true, lines={}, next=1}
        trace = db.trace
        log(event, date("%Y-%m-%d"))
    elseif event == "PLAYER_REGEN_DISABLED" then
        combat(true, event)
    elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_LEAVING_WORLD" then
        combat(false, event)
        if event == "PLAYER_LEAVING_WORLD" then plates = {} end
    elseif event == "PLAYER_ENTERING_WORLD" or (event == "UNIT_PET" and unit == "player") then
        combat(UnitAffectingCombat("player"), event)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if ticker then log(event, unit); samples[unit] = nil end
        plates[unit], seen[unit] = nil, nil
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        plates[unit] = true
        if ticker then observe(unit, GetTime(), event) end
    elseif ticker and event == "UNIT_THREAT_LIST_UPDATE" and trace and trace.enabled then
        if plates[unit] or unit == "target" or unit == "pettarget" then observe(unit, GetTime(), event, true) end
    elseif ticker and (event == "PET_ATTACK_START" or event == "PET_ATTACK_STOP") then
        log(event)
    elseif ticker and (event == "UNIT_TARGET" or event == "UNIT_FLAGS") then
        if unit == "pet" then unit = "pettarget" end
        if plates[unit] or unit == "target" or unit == "pettarget" then observe(unit, GetTime(), event) end
    end
end)

for _, event in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "UNIT_PET", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "UNIT_TARGET", "UNIT_FLAGS", "UNIT_THREAT_LIST_UPDATE", "PET_ATTACK_START", "PET_ATTACK_STOP",
}) do frame:RegisterEvent(event) end

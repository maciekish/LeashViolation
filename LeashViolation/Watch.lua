local _, addon = ...
local frame = CreateFrame("Frame")
local plates, seen, tracked = {}, {}, {}
local ticker, startedAt, packs, dungeon
local opening, attacking, freshFight, petOnly
local combat, sawMob, petFirst, petHit
local watched = {party=true, none=true}
local partyCombat = {}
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
    if not UnitExists("pet") then return end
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

-- Direct comparisons may be hidden even when the client can still tell
-- a player, another player's pet and our controlled pet apart.
local function petVictim(target)
    local match = readable(UnitIsUnit(target, "pet"))
    if match ~= nil then return match end
    if UnitIsPlayer(target) or UnitIsOtherPlayersPet(target) then return false end
    -- Party pet membership excludes guardians and totems. Ownership
    -- alone does not identify the permanent pet.
    if UnitIsMinion(target) or UnitPlayerControlled(target) then
        if not UnitPlayerOrPetInParty(target) then return false end
        if readable(UnitIsOwnerOrControllerOfUnit("player", target)) == false then return false end
        if UnitAffectingCombat("pet") then return true end
    end
end

local function competingThreat(unit, direct, exclude)
    for _, ally in ipairs(allies) do
        if ally ~= exclude and UnitExists(ally) then
            local other = UnitThreatSituation(ally, unit)
            if issecretvalue and issecretvalue(other) then
                if not direct then return "other="..ally..":hidden" end
            elseif other and (other > 0 or not direct) then
                return "other="..ally..":"..other
            end
        end
    end
end

-- Only consult this for a mob we saw idle. A missing victim can resolve
-- a tick later; a different or unidentifiable first victim cannot.
local function playerFirst(unit)
    local target = unit.."target"
    local hasTarget = UnitExists(target)
    local direct
    if hasTarget then
        direct = readable(UnitIsUnit(target, "player"))
        if direct == false then return false end
    end
    local status = readable(UnitThreatSituation("player", unit))
    local pet = UnitExists("pet") and readable(UnitThreatSituation("pet", unit))
    if status == 1 or (pet and pet > 0) or competingThreat(unit, true, "player") then return false end
    if direct or (status and status >= 2) then return true end
    if not status and readable(UnitDetailedThreatSituation("player", unit)) then return true end
    if hasTarget then return false end
end

local function record(unit, now, player)
    local mob = unit and (readable(UnitName(unit)) or (plates[unit] and plates[unit].name)) or "Unknown mob"
    -- Each source gets its own one-second pack, even if the adds interleave.
    local source = player and "player" or "pet"
    local pack = packs[source]
    local previous = pack and now - pack.start < 1 and pack.pull
    local pet
    if not player then pet = readable(UnitName("pet")) or "your pet" end
    local pull = addon.record(mob, pet, previous)
    if not previous then packs[source] = {start=now, pull=pull} end
    return previous and "grouped" or "alert"
end

-- Capture motion at the combat boundary: speed can be hidden one frame
-- later. Only fresh combat can arm this one-poll exception.
local function proximityStart()
    if attacking or UnitExists("pettarget") or not UnitAffectingCombat("pet")
        or UnitIsDeadOrGhost("pet") or (readable(GetUnitSpeed("pet")) or 0) <= 0 then return end
    -- Group combat flags in the same update can arrive in either order.
    local now = GetTime()
    for ally, since in pairs(partyCombat) do
        if now - since > .2 and UnitExists(ally) and UnitAffectingCombat(ally) then
            log("OPENER", "already fighting: "..ally)
            return
        end
    end
    log("OPENER", "moving pet in combat without a target")
    return {at=now}
end

-- Use the plate's lifetime as identity when its GUID is hidden. If a
-- readable GUID changes in place, discard both the old name and observation.
local function identifyPlate(unit, guid)
    local plate = plates[unit]
    if plate and guid then
        if plate.guid and plate.guid ~= guid then
            plate = {}
            plates[unit], seen[unit] = plate, nil
        end
        plate.guid = guid
    end
    return plate
end

local function checkOpening(unit, hasTarget, onPet, status, event)
    local plate = plates[unit]
    if plate and plate.fightingSince and opening.at - plate.fightingSince > 1 then return end
    local conflict = onPet == false and "other-victim" or status and status < 2 and "low-threat"
        or competingThreat(unit, true)
    if conflict then
        log("OPENER", unit.." veto: "..conflict)
        opening = nil
    elseif plate and event == "SCAN" and (hasTarget or status) then
        opening.mobs[unit] = plate
    end
end

local function priorFight(plate)
    return plate and plate.fightingSince and startedAt - plate.fightingSince > 1
end

local function decide(unit, state, now, guid, onPet, status)
    if not state.first then
        state.first = now
        state.witnessed = state.idleAt and now - state.idleAt <= .6
    end

    if state.playerSince then
        local first = now - state.playerSince <= .6 and playerFirst(unit)
        if first then return "player-"..record(unit, now, true) end
        if first == false then state.playerSince = nil end
    end
    if state.first - startedAt < 1 and (not freshFight or state.prior) then
        return "opener"
    end
    if not UnitExists("pet") then
        if state.playerSince then return end
        return "no-pet"
    end

    -- Close on the first different victim, not on a missing ID or a
    -- preliminary zero. A later Growl is not a new pull.
    if now - state.first > 1 then return "timeout" end
    if onPet == false then return "other-victim" end
    local direct = onPet == true
    local tanking = status and status >= 2
    if not direct and not tanking then
        if status == 1 then return "low-threat" end
        return
    end

    -- On a fresh pull the combat flag, victim and plate can arrive in
    -- any order. The baseline still applies on reload or pet replacement.
    if state.first - startedAt < 1 or not state.witnessed then
        local active = UnitAffectingCombat("pet")
        if not active and (state.first - startedAt < 1 or not guid or not tanking) then return end
        local conflict = competingThreat(unit, active and direct)
        if conflict then return conflict end
    end
    return record(unit, now)
end

local function observe(unit, now, event)
    local debug = trace and trace.enabled
    if not UnitExists(unit) then
        tracked[unit] = nil
        if debug and samples[unit] then changed(unit, event, "absent") end
        return
    end
    local filter = UnitPlayerControlled(unit) and "player-controlled" or UnitIsDeadOrGhost(unit) and "dead"
        or not UnitCanAttack("player", unit) and "not-attackable"
    if filter then
        tracked[unit] = nil
        if debug then changed(unit, event, filter) end
        return
    end
    local guid = readable(UnitGUID(unit))
    -- Keep the same observation if the GUID becomes secret. A plate token
    -- alone is only valid until NAME_PLATE_UNIT_REMOVED.
    local untracked = not guid and not plates[unit]
    local plate = identifyPlate(unit, guid)
    if plate and not plate.name then plate.name = readable(UnitName(unit)) end
    local state = (guid and seen[guid]) or seen[unit] or {}
    local fighting = UnitAffectingCombat(unit)
    -- A fight seen well before this pull cannot explain a new pet
    -- tanking signal. Don't let it suppress an offscreen warning.
    if fighting then
        -- Plates are scanned first. Keep the baseline on the shared
        -- observation so target/focus aliases cannot turn it into a new mob.
        if priorFight(plate) then state.prior = true end
        if not state.prior then sawMob = true end
    else
        state.prior = nil
        if plate then plate.fightingSince = nil end
    end
    if untracked then
        tracked[unit] = nil
        if not debug then return end
    end
    if not untracked then
        if guid then seen[guid] = state end
        if plates[unit] then seen[unit] = state end
        if not fighting then
            state.idleAt, state.first, state.closed, state.playerSince = now, nil, nil, nil
        end
        if dungeon then
            -- Keep the continuous idle witness (prefer a plate). Acquiring
            -- another alias must neither create nor revoke that evidence.
            local witness = state.witness
            local continuous = tracked[witness] == state
            if continuous and fighting and not state.closed and witness ~= unit then
                -- Target tokens can be reassigned between scans. Confirm the
                -- original token still resolves to this mob, not just its cache.
                continuous = guid and UnitExists(witness) and readable(UnitGUID(witness)) == guid
            end
            if not fighting then
                if plate or not continuous then state.witness = unit end
            elseif not state.first then
                if continuous and state.idleAt and now - state.idleAt <= .6 then
                    state.playerSince = now
                elseif not state.idleAt and freshFight and plate and plate.wasIdle then
                    -- This plate was idle before the combat event started the ticker.
                    state.witness, state.playerSince = unit, plate.fightingSince or now
                end
            elseif not continuous then
                state.playerSince = nil
            end
            tracked[unit] = state
        end
        if plate then plate.wasIdle = dungeon and not fighting end
    end
    if not debug and (not fighting or (state.closed and not opening)) then return end

    -- Keep sampling late targets for two seconds. After that, rely on
    -- events for stable units, but always check identity and combat above.
    local stable = not fighting and "idle" or state.closed and now - state.first > 2 and state.closed
    local last = samples[unit]
    if event == "SCAN" and stable and last and last.state == state
        and last.stable == stable and last.known == (guid ~= nil) then return end

    local target, onPet = unit.."target", nil
    local hasTarget = UnitExists(target)
    if hasTarget then onPet = petVictim(target) end
    local threat
    if UnitExists("pet") then threat = UnitThreatSituation("pet", unit) end
    local status = readable(threat)
    if fighting and not state.closed and onPet == nil and not status and UnitExists("pet")
        and readable(UnitDetailedThreatSituation("pet", unit)) then
        status = 2
    end
    if not untracked and fighting and not state.closed then
        state.closed = decide(unit, state, now, guid, onPet, status)
    end
    if opening and fighting and not untracked and not packs.pet and not packs.player and state.first - startedAt < 1 then
        checkOpening(unit, hasTarget, onPet, status, event)
    end
    if debug then
        if not state.id and not untracked then serial = serial + 1; state.id = serial end
        local victim = not hasTarget and "none" or onPet == nil and "hidden" or onPet and "pet" or "other"
        if victim == "other" and readable(UnitIsUnit(target, "player")) then victim = "player" end
        local evidence = status and tostring(status) or issecretvalue and issecretvalue(threat) and "hidden" or "nil"
        local first = state.first and ((state.witnessed or state.playerSince) and "idle" or "unseen") or "-"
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
    if petOnly and not UnitAffectingCombat("pet") and not UnitAffectingCombat("player") then
        combat(false, "PET_COMBAT_END")
        return
    end
    local now = GetTime()
    local confirm = opening and opening.mobs
    if opening then
        if UnitExists("pettarget") or not UnitAffectingCombat("pet") or now - opening.at >= 1 then
            log("OPENER", "pet changed or sample expired")
            opening = nil
        else
            opening.mobs = {}
        end
    end
    if trace and trace.enabled then petSample(now) end
    for unit in pairs(plates) do observe(unit, now, "SCAN") end
    for _, unit in ipairs(targets) do observe(unit, now, "SCAN") end
    -- Offscreen: the pet must have entered combat first. Splash damage
    -- or a quick threat swap in an owner-led fight is not enough.
    if petFirst and not sawMob and not packs.pet and now - startedAt < 1 and now - startedAt >= .2
        and not attacking and not UnitExists("pettarget") and UnitAffectingCombat("pet")
        and (petHit or (readable(UnitThreatSituation("pet")) or 0) >= 2) then
        log("OPENER", (petHit and "pet hit" or "pet tanking").." without a known mob: "..record(nil, now))
    end
    if packs.pet or packs.player then opening = nil end
    if opening and confirm then
        -- Only the same mob observed at the boundary and one tick later.
        for unit, plate in pairs(opening.mobs) do
            if confirm[unit] == plate then
                local state = seen[unit]
                state.closed = "body-pull-"..record(unit, now)
                log("OPENER", unit.." "..state.closed)
            end
        end
        opening = nil
    end
end

combat = function(active, event)
    if event == "PLAYER_REGEN_DISABLED" and ticker then
        petOnly = false
        return
    end
    freshFight = event == "PLAYER_REGEN_DISABLED" or event == "PET_COMBAT_START"
    petOnly = event == "PET_COMBAT_START"
    petFirst = petOnly and not UnitAffectingCombat("player")
    opening = nil
    if ticker then ticker:Cancel(); ticker = nil end
    seen, tracked, packs = {}, {}, {}
    sawMob, petHit = false, false
    samples, serial, heartbeat = {}, 0, nil
    local _, kind = IsInInstance()
    dungeon = kind == "party"
    local hasPet = UnitExists("pet")
    local gate = not active and "inactive" or not watched[kind] and "outside" or not dungeon and not hasPet and "no-pet"
    local mode = gate or (hasPet and "watching" or "watching no-pet")
    log(event, kind.." "..mode.." enemies="..tostring(C_CVar.GetCVarBool("nameplateShowEnemies")))
    if gate then return end
    -- Establish a baseline for the opener, reloads and replacement pets.
    startedAt = GetTime()
    if freshFight and hasPet then opening = proximityStart() end
    scan()
    ticker = C_Timer.NewTicker(.2, scan)
end

-- Outside combat, keep only public information for the lifetime of a
-- visible plate. No idle polling and no matching by name.
local function rememberPlate(unit)
    local _, kind = IsInInstance()
    if not watched[kind] or UnitPlayerControlled(unit) or not UnitCanAttack("player", unit) then return end
    local plate = identifyPlate(unit, readable(UnitGUID(unit)))
    plate.name = readable(UnitName(unit)) or plate.name
    if not UnitAffectingCombat(unit) then
        plate.fightingSince, plate.wasIdle = nil, kind == "party"
    else
        plate.fightingSince = plate.fightingSince or GetTime()
        -- The mob's combat event can precede our own. Preserve an early veto.
        if plate.wasIdle and playerFirst(unit) == false then plate.wasIdle = nil end
    end
end

frame:SetScript("OnEvent", function(_, event, unit, action)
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
        attacking = nil
        if event == "PLAYER_LEAVING_WORLD" then plates, partyCombat = {}, {} end
    elseif event == "PLAYER_ENTERING_WORLD" or (event == "UNIT_PET" and unit == "player") then
        attacking = nil
        combat(UnitAffectingCombat("player"), event)
    elseif event == "PLAYER_TARGET_CHANGED" then
        tracked.target = nil
    elseif event == "PLAYER_FOCUS_CHANGED" then
        tracked.focus = nil
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if ticker then log(event, unit); samples[unit] = nil end
        plates[unit], seen[unit], tracked[unit] = nil, nil, nil
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        plates[unit] = {}
        if ticker then observe(unit, GetTime(), event) else rememberPlate(unit) end
    elseif event == "UNIT_COMBAT" then
        if unit == "pet" and readable(action) == "WOUND" and not attacking and not UnitExists("pettarget") then
            if not ticker and UnitAffectingCombat("pet") and watched[select(2, IsInInstance())] then
                combat(true, "PET_COMBAT_START")
            end
            if ticker and petFirst and GetTime() - startedAt < 1 then petHit = true end
        end
    elseif not ticker and (event == "UNIT_FLAGS" or event == "UNIT_THREAT_SITUATION_UPDATE"
        or event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_TARGET") and (unit == "pet" or plates[unit]) then
        if plates[unit] then rememberPlate(unit) end
        if UnitExists("pet") and UnitAffectingCombat("pet") and watched[select(2, IsInInstance())] then
            combat(true, "PET_COMBAT_START")
        end
    elseif event == "UNIT_FLAGS" and unit:match("^party[1-4]$") then
        partyCombat[unit] = UnitAffectingCombat(unit) and (partyCombat[unit] or GetTime()) or nil
    elseif event == "PET_ATTACK_START" or event == "PET_ATTACK_STOP" then
        attacking = event == "PET_ATTACK_START"
        if attacking then opening = nil end
        if ticker then log(event) end
    elseif ticker and event == "UNIT_THREAT_SITUATION_UPDATE" and (unit == "pet" or (dungeon and unit == "player")) then
        local now = GetTime()
        for token in pairs(plates) do
            if (not seen[token] or not seen[token].closed) and UnitAffectingCombat(token) then
                observe(token, now, event)
            end
        end
    elseif ticker and (event == "UNIT_TARGET" or event == "UNIT_FLAGS"
        or event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE") then
        if event == "UNIT_TARGET" and (unit == "pet" or unit:match("^party[1-4]$")) then
            tracked[unit.."target"] = nil
        end
        if unit == "pet" then unit = "pettarget" end
        if opening and unit == "pettarget" and UnitExists(unit) then
            log("OPENER", "pet acquired a target")
            opening = nil
        end
        if plates[unit] or unit == "target" or unit == "pettarget" then observe(unit, GetTime(), event) end
    end
end)

for _, event in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "UNIT_PET", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED",
    "UNIT_COMBAT", "UNIT_TARGET", "UNIT_FLAGS", "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "PET_ATTACK_START", "PET_ATTACK_STOP",
}) do frame:RegisterEvent(event) end

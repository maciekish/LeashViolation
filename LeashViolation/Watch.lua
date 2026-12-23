local _, addon = ...
local L = addon.L
local frame = CreateFrame("Frame")
local plates, seen, tracked = {}, {}, {}
local ticker, startedAt, packs, dungeon
local opening, attacking, freshFight, petOnly, partyOnly
local combat, sawMob, petFirst, petHit
local watched = {party=true, none=true}
local packSeconds = 5
local idleSeconds, maxGap = 1, .6
local partyCombat = {}
local targets = {"target", "pettarget", "focus", "party1target", "party2target", "party3target", "party4target"}
local allies = {"player", "party1", "party2", "party3", "party4",
                "partypet1", "partypet2", "partypet3", "partypet4"}

local owners = {partypet1="party1", partypet2="party2", partypet3="party3", partypet4="party4"}

local function readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- Ownership can disappear in combat. A public, distinct owner is a veto;
-- a missing/secret value is not evidence either way.
local function hasOwner(unit, guid)
    local owner = UnitOwnerGUID and readable(UnitOwnerGUID(unit))
    return owner and owner ~= guid and owner:find("-", 1, true) ~= nil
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
        print("Leash Violation: "..L("trace frozen. /reload after combat to save it. /leash debug on resumes."))
    elseif command == "debug on" then
        trace.enabled = true
        samples, heartbeat = {}, nil
        log("RESUME", ticker and "watching" or "inactive")
        print("Leash Violation: "..L("recording. /leash mark freezes the trace."))
    elseif command == "debug" then
        print("Leash Violation: "..L("%s (%d/1024). /leash mark to freeze, /leash debug on to resume.",
            L(trace.enabled and "recording" or "frozen"), #trace.lines))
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
    if not UnitExists("pet") or UnitIsPlayer(target) or UnitIsOtherPlayersPet(target) then return false end
    -- Party pet membership excludes guardians and totems. Ownership
    -- alone does not identify the permanent pet.
    if UnitIsMinion(target) or UnitPlayerControlled(target) then
        if not UnitPlayerOrPetInParty(target) then return false end
        if readable(UnitIsOwnerOrControllerOfUnit("player", target)) == false then return false end
        if UnitAffectingCombat("pet") then return true, "controlled" end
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

-- Never infer the tank from class or current threat. Roles can change
-- during a run, so check them at the pull, not just on entering the zone.
local function role(unit)
    if GetPartyAssignment and readable(GetPartyAssignment("MAINTANK", unit)) then return "TANK" end
    return readable(UnitGroupRolesAssigned(unit))
end

local function roleVeto(source)
    if owners[source] then return end
    local assigned = role(source)
    if assigned == "HEALER" or assigned == "DAMAGER" then return end
    if assigned == "TANK" then return "tank" end
    -- An unknown role isn't proof of a non-tank unless someone else is marked.
    local solo = true
    for _, member in ipairs(allies) do
        if not owners[member] and member ~= source and UnitExists(member) then
            if role(member) == "TANK" then return end
            solo = false
        end
    end
    if not solo or source ~= "player" then return "unknown-role" end
end

local function threatFor(ally, unit)
    local raw = UnitThreatSituation(ally, unit)
    local status = readable(raw)
    if status then return status, raw end
    local tanking, detail = UnitDetailedThreatSituation(ally, unit)
    status = readable(detail)
    if not status and readable(tanking) then status = 2 end
    return status, raw, detail
end

-- Preserve the first decision, not a reconstruction after a target swap.
-- Only public slot tokens, fixed labels and readable threat enter the trace.
local function evidence(ally, via, veto)
    if not trace or not trace.enabled then return end
    return "candidate="..(ally or "unknown").." via="..via..(veto and " veto="..veto or "")
end

local function partyMatch(target)
    local guid = readable(UnitGUID(target))
    local restricted = false
    for _, ally in ipairs(allies) do
        if UnitExists(ally) then
            local same = readable(UnitIsUnit(target, ally))
            if same == nil then
                restricted = true
                if guid and readable(UnitGUID(ally)) == guid then return ally, "guid" end
            elseif same then
                return ally, "direct"
            end
        end
    end
    return nil, restricted and "hidden" or "unmatched"
end

-- Only for witnessed idle-to-combat transitions. A nil result can wait
-- for a delayed victim; false closes the observation against later swaps.
local function firstSource(unit, onPet, petStatus, petVia)
    if onPet then
        local conflict = competingThreat(unit, true)
        if conflict then return false, evidence("pet", petVia or "direct", "competing "..conflict) end
        return "pet", evidence("pet", petVia or "direct")
    end
    local target = unit.."target"
    local hasTarget = UnitExists(target)
    if hasTarget then
        local ally, via = partyMatch(target)
        if ally then
            local veto = roleVeto(ally)
            if not veto then
                if petStatus and petStatus > 0 then
                    veto = "competing other=pet:"..petStatus
                elseif readable(UnitThreatSituation(ally, unit)) == 1 then
                    veto = "low-threat"
                else
                    local conflict = competingThreat(unit, true, ally)
                    if conflict then veto = "competing "..conflict end
                end
            end
            if veto then return false, evidence(ally, via, veto) end
            return ally, evidence(ally, via)
        end
        if via == "unmatched" then return false, evidence(nil, via, "not-party") end
    end

    -- Without a readable target, require one tanking unit and no
    -- competing threat. A tank's first threat is also a veto.
    local via = hasTarget and "threat-hidden" or "threat-none"
    local source, level
    if petStatus and petStatus > 0 then
        if petStatus == 1 then return false, evidence("pet", via, "low-threat") end
        source, level = "pet", petStatus
    end
    for _, ally in ipairs(allies) do
        if UnitExists(ally) then
            local status = threatFor(ally, unit)
            if status and status > 0 then
                if source then return false, evidence(ally, via, "competing other="..source..":"..level) end
                local veto = status == 1 and "low-threat" or roleVeto(ally)
                if veto then return false, evidence(ally, via, veto) end
                if hasTarget and readable(UnitIsUnit(target, ally)) == false then
                    return false, evidence(ally, via, "different-victim")
                end
                source, level = ally, status
            end
        end
    end
    if source then return source, evidence(source, via) end
    if hasTarget then return "hidden", evidence(nil, "hidden", "hidden-target") end
end

local function record(unit, now, source)
    local mob = readable(UnitName(unit)) or (plates[unit] and plates[unit].name) or "Unknown mob"
    source = source or "pet"
    local member = owners[source] or source
    local pet, owner
    if member ~= "player" and member ~= "pet" then
        owner = readable(UnitName(member)) or "Party "..member:sub(-1)
    end
    if source == "pet" or owners[source] then
        pet = readable(UnitName(source)) or (owner and "Party pet" or "your pet")
    end
    -- Identically named pets and interleaved adds belong to separate packs.
    local pack = packs[source]
    local previous = pack and now - pack.start <= packSeconds and pack.owner == owner and pack.pet == pet and pack.pull
    local pull = addon.record(mob, pet, previous, owner)
    if not previous then packs[source] = {start=now, pull=pull, owner=owner, pet=pet} end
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
    elseif plate and not seen[unit].closed and event == "SCAN" and (hasTarget or status) then
        opening.mobs[unit] = plate
    end
end

local function priorFight(plate)
    return plate and plate.fightingSince and startedAt - plate.fightingSince > 1
end

local function decide(unit, state, now, onPet, status, petVia)
    state.first = state.first or now
    if state.summoned then return "summoned" end
    if not state.witnessed then return "unwitnessed" end

    if state.groupSince then
        if now - state.groupSince > .6 then
            state.groupSince = nil
            state.attribution = evidence(nil, "none", "window-expired")
        else
            local source, attribution = firstSource(unit, onPet, status, petVia)
            state.attribution = attribution
            if source == false then return "other-victim" end
            if source == "pet" or source == "hidden" then
                -- Don't blame a party member on a later swap. Keep the original
                -- pet window open for a delayed tanking signal.
                state.groupSince = nil
            elseif source then
                return source.."-"..record(unit, now, source)
            end
        end
    end
    if state.first - startedAt < 1 and (not freshFight or state.prior) then
        return "opener"
    end
    if not UnitExists("pet") then
        if state.groupSince then return end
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
    if state.first - startedAt < 1 then
        if not UnitAffectingCombat("pet") then return end
        local conflict = competingThreat(unit, direct)
        if conflict then return conflict end
    elseif dungeon and competingThreat(unit, true) then
        -- Pet evidence may arrive after the shorter first-victim window.
        return "other-threat"
    end
    return record(unit, now)
end

-- Track idle time per enemy, not per fight. Before the ticker starts the
-- plate's lifetime and combat events are our witness. Once scanning, also
-- require recent samples and an unbroken token for this same enemy.
local function witnessPull(unit, state, plate, guid, fighting, now)
    local witness = state.witness
    local continuous = tracked[witness] == state and (state.first ~= nil or now - state.idleAt <= maxGap)
    if continuous and witness ~= unit then
        continuous = guid and UnitExists(witness) and readable(UnitGUID(witness)) == guid
    end
    local preIdle = plate and not state.idleAt and freshFight and plate.idleSince
    if not fighting then
        if state.first or not continuous then state.idleSince = preIdle or now end
        if plate or not continuous then state.witness = unit end
        state.idleAt, state.first, state.closed, state.groupSince = now, nil, nil, nil
        state.witnessed, state.attribution = nil, nil
        if plate then plate.idleSince = state.idleSince end
    elseif not state.first then
        local since = continuous and state.idleSince or preIdle
        local first = plate and plate.fightingSince or now
        state.witnessed = since and first >= since + idleSeconds and now - first <= maxGap
        if state.witnessed then
            if preIdle then state.witness, state.idleAt = unit, now end
            if dungeon then state.groupSince = first end
        end
    elseif not continuous then
        state.witnessed, state.groupSince = nil, nil
    end
    if fighting and plate then plate.idleSince = nil end
    tracked[unit] = state
end

local function observe(unit, now, event)
    local debug = trace and trace.enabled
    if not UnitExists(unit) then
        if plates[unit] then plates[unit].idleSince = nil end
        tracked[unit] = nil
        if debug and samples[unit] then changed(unit, event, "absent") end
        return
    end
    local filter = UnitPlayerControlled(unit) and "player-controlled" or UnitIsDeadOrGhost(unit) and "dead"
        or not UnitCanAttack("player", unit) and "not-attackable"
    if filter then
        if plates[unit] then plates[unit].idleSince = nil end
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
        if not fighting or not state.closed then
            state.summoned = state.summoned or (plate and plate.summoned) or hasOwner(unit, guid)
            if plate then plate.summoned = state.summoned end
            witnessPull(unit, state, plate, guid, fighting, now)
        end
    end
    if not debug and (not fighting or (state.closed and not opening)) then return end

    -- Keep sampling late targets for two seconds. After that, rely on
    -- events for stable units, but always check identity and combat above.
    local stable = not fighting and "idle" or state.closed and now - state.first > 2 and state.closed
    local last = samples[unit]
    if event == "SCAN" and stable and last and last.state == state
        and last.stable == stable and last.known == (guid ~= nil) then return end

    local target, onPet, petVia = unit.."target"
    local hasTarget = UnitExists(target)
    if hasTarget then onPet, petVia = petVictim(target) end
    local status, threat, detail
    if UnitExists("pet") then
        if fighting and not state.closed and onPet == nil then
            status, threat, detail = threatFor("pet", unit)
        else
            threat = UnitThreatSituation("pet", unit)
            status = readable(threat)
        end
    end
    if not untracked and fighting and not state.closed then
        state.closed = decide(unit, state, now, onPet, status, petVia)
    end
    if opening and fighting and not untracked and state.witnessed and not state.summoned
        and not next(packs) and state.first - startedAt < 1 then
        checkOpening(unit, hasTarget, onPet, status, event)
    end
    if debug then
        if not state.id and not untracked then serial = serial + 1; state.id = serial end
        local victim = not hasTarget and "none" or onPet == nil and "hidden" or onPet and "pet" or "other"
        -- This sample may be later than the decision (or have no usable
        -- mob ID at all). Never feed this lookup back into attribution.
        if dungeon and hasTarget and not onPet and fighting then
            local ally, via = partyMatch(target)
            victim = ally or (via == "hidden" and "hidden" or "other")
        elseif victim == "other" and readable(UnitIsUnit(target, "player")) then
            victim = "player"
        end
        local evidence = status and tostring(status) or issecretvalue and issecretvalue(threat) and "hidden" or "nil"
        local first = state.first and (state.witnessed and "idle" or "unseen") or "-"
        local result = untracked and "no-id" or not fighting and "idle" or not state.first and "pending"
            or state.closed or "waiting"
        local line = ("#%d %s id=%s combat=%s first=%s victim=%s threat=%s %s"):format(
            state.id or 0, readable(UnitName(unit)) or "?", guid and "known" or "hidden",
            tostring(not not fighting), first, victim, evidence, result)
        if issecretvalue and issecretvalue(threat) then
            line = line.." simple=hidden detail="..(issecretvalue(detail) and "hidden" or tostring(detail))
        end
        if state.attribution then line = line.." "..state.attribution end
        local sample = changed(unit, event, line)
        sample.state, sample.stable, sample.known = state, stable, guid ~= nil
    end
end

local function partyFighting()
    for _, ally in ipairs(allies) do
        if ally ~= "player" and UnitExists(ally) and UnitAffectingCombat(ally) then return true end
    end
end

local function scan()
    if partyOnly and not UnitAffectingCombat("player") and not partyFighting() and GetTime() - startedAt >= 1 then
        combat(false, "PARTY_COMBAT_END")
        return
    end
    if petOnly and not UnitAffectingCombat("pet") and not UnitAffectingCombat("player") then
        combat(false, "PET_COMBAT_END")
        if not ticker then return end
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
    if dungeon then
        for token in pairs(owners) do observe(token.."target", now, "SCAN") end
    end
    -- Offscreen: the pet must have entered combat first. Splash damage
    -- or a quick threat swap in an owner-led fight is not enough.
    if petFirst and not sawMob and not packs.pet and now - startedAt < 1 and now - startedAt >= .2
        and not attacking and not UnitExists("pettarget") and UnitAffectingCombat("pet")
        and (petHit or (readable(UnitThreatSituation("pet")) or 0) >= 2) then
        petFirst = false
        log("OPENER", (petHit and "pet hit" or "pet tanking").." without a known mob")
        addon.alert(L("Unseen mob on your pet"))
    end
    if next(packs) then opening = nil end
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
        petOnly, partyOnly = false, false
        return
    end
    local _, kind = IsInInstance()
    dungeon = kind == "party"
    local continuing = dungeon and not active and event ~= "PLAYER_LEAVING_WORLD" and partyFighting()
    -- The player can drop combat (e.g. Feign Death) before the group.
    -- Keep the original idle witnesses and closed decisions until everyone exits.
    if continuing and ticker and event ~= "PLAYER_ENTERING_WORLD" then
        partyOnly, petOnly, petFirst, opening = true, false, false, nil
        log(event, "party still fighting")
        return
    end
    partyOnly = continuing or event == "PARTY_COMBAT_START"
    petOnly = event == "PET_COMBAT_START"
    freshFight = event == "PARTY_COMBAT_START" or petOnly or event == "PLAYER_REGEN_DISABLED"
    petFirst = petOnly and not UnitAffectingCombat("player")
    opening = nil
    if ticker then ticker:Cancel(); ticker = nil end
    seen, tracked, packs = {}, {}, {}
    sawMob, petHit = false, false
    samples, serial, heartbeat = {}, 0, nil
    local hasPet = UnitExists("pet")
    local gate = not (active or continuing) and "inactive" or not watched[kind] and "outside"
        or not dungeon and not hasPet and "no-pet"
    local mode = gate or (hasPet and "watching" or "watching no-pet")
    log(event, kind.." "..mode.." enemies="..tostring(C_CVar.GetCVarBool("nameplateShowEnemies")))
    if gate then return end
    -- Establish a baseline for the opener, reloads and replacement pets.
    startedAt = GetTime()
    if freshFight and hasPet and not partyOnly then opening = proximityStart() end
    scan()
    ticker = C_Timer.NewTicker(.2, scan)
end

-- Outside combat, keep only public information for the lifetime of a
-- visible plate. No idle polling and no matching by name.
local function rememberPlate(unit)
    local _, kind = IsInInstance()
    if not watched[kind] then return end
    local guid = readable(UnitGUID(unit))
    local plate = identifyPlate(unit, guid)
    if UnitPlayerControlled(unit) or UnitIsDeadOrGhost(unit) or not UnitCanAttack("player", unit) then
        plate.idleSince = nil
        return
    end
    plate.name = readable(UnitName(unit)) or plate.name
    plate.summoned = plate.summoned or hasOwner(unit, guid)
    if not UnitAffectingCombat(unit) then
        if plate.fightingSince then plate.idleSince = nil end
        plate.fightingSince, plate.idleSince = nil, plate.idleSince or GetTime()
    else
        plate.fightingSince = plate.fightingSince or GetTime()
        -- The mob's combat event can precede our own. Preserve an early veto.
        if kind == "party" and plate.idleSince and not plate.summoned then
            local target = unit.."target"
            local onPet, petVia
            if UnitExists(target) then onPet, petVia = petVictim(target) end
            local status = UnitExists("pet") and threatFor("pet", unit)
            local source, attribution = firstSource(unit, onPet, status, petVia)
            if source == false or source == "hidden" then
                if attribution then log("PREPULL", unit.." "..attribution) end
                plate.idleSince = nil
                return
            end
            return source and source ~= "pet" and source ~= "player"
        end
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
        if event == "PLAYER_ENTERING_WORLD" then
            -- Some existing plates predate event registration after /reload.
            for index=1,40 do
                local token = "nameplate"..index
                if not plates[token] and UnitExists(token) then
                    plates[token] = {}
                    rememberPlate(token)
                end
            end
        end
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
        local groupPull = plates[unit] and rememberPlate(unit)
        if UnitExists("pet") and UnitAffectingCombat("pet") and watched[select(2, IsInInstance())] then
            combat(true, "PET_COMBAT_START")
        elseif groupPull then
            combat(true, "PARTY_COMBAT_START")
        end
    elseif event == "UNIT_FLAGS" and (owners[unit] or unit:match("^party[1-4]$")) then
        partyCombat[unit] = UnitExists(unit) and UnitAffectingCombat(unit) and (partyCombat[unit] or GetTime()) or nil
        if not ticker and partyCombat[unit] and select(2, IsInInstance()) == "party"
            and not (UnitExists("pet") and UnitAffectingCombat("pet")) then
            combat(true, "PARTY_COMBAT_START")
        end
    elseif event == "PET_ATTACK_START" or event == "PET_ATTACK_STOP" then
        attacking = event == "PET_ATTACK_START"
        if attacking then opening = nil end
        if ticker then log(event) end
    elseif ticker and event == "UNIT_THREAT_SITUATION_UPDATE" and (unit == "pet"
        or (dungeon and (unit == "player" or owners[unit] or unit:match("^party[1-4]$")))) then
        local now = GetTime()
        for token in pairs(plates) do
            if (not seen[token] or not seen[token].closed) and UnitAffectingCombat(token) then
                observe(token, now, event)
            end
        end
    elseif ticker and (event == "UNIT_TARGET" or event == "UNIT_FLAGS"
        or event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE") then
        if event == "UNIT_TARGET" and (unit == "pet" or owners[unit] or unit:match("^party[1-4]$")) then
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

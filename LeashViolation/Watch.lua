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

-- For a mob that only just came into view already fighting, require extra
-- evidence: the pet is tanking it and nobody else in the party is on its list.
local function petAlone(unit, status)
    if not status or status < 2 then return false end
    for _, ally in ipairs(allies) do
        if UnitExists(ally) then
            local other = UnitThreatSituation(ally, unit)
            if (issecretvalue and issecretvalue(other)) or other ~= nil then return false end
        end
    end
    return true
end

local function observe(unit, now)
    if not UnitExists(unit) or UnitPlayerControlled(unit) or UnitIsDeadOrGhost(unit)
        or not UnitCanAttack("player", unit) then return end
    local guid = readable(UnitGUID(unit))
    -- Keep the same observation if the GUID becomes secret. A plate token
    -- alone is only valid until NAME_PLATE_UNIT_REMOVED.
    if not guid and not plates[unit] then return end
    local state = (guid and seen[guid]) or seen[unit] or {}
    if guid then seen[guid] = state end
    if plates[unit] then seen[unit] = state end
    if not UnitAffectingCombat(unit) then
        state.idleAt, state.first, state.engaged = now, nil, false
        return
    end
    if state.engaged then return end
    if not state.first then
        state.first = now
        state.witnessed = state.idleAt and now - state.idleAt <= .6
        if now < armedAt or (not state.witnessed and not guid) then
            state.engaged = true
            return
        end
    end

    -- Combat and target updates can arrive separately. Once we know the
    -- first victim, a later taunt or Growl must never turn into a pull.
    if now - state.first > 1 then
        state.engaged = true
        return
    end
    local target = unit.."target"
    local onPet
    if UnitExists(target) then onPet = readable(UnitIsUnit(target, "pet")) end
    local status
    if onPet == nil or not state.witnessed then
        status = readable(UnitThreatSituation("pet", unit))
    end
    if onPet == nil then
        if not status then return end
        onPet = status >= 2
    end
    if not onPet then
        state.engaged = true
        return
    end
    if not state.witnessed and not status then return end
    state.engaged = true
    if state.witnessed or petAlone(unit, status) then
        local mob = readable(UnitName(unit)) or "Unknown mob"
        -- Collapse a pack into one alert without extending the interval on every add.
        local samePack = packStart and now - packStart < 1
        if not samePack then packStart = now end
        addon.record(mob, readable(UnitName("pet")) or "your pet", samePack)
    end
end

local function scan()
    local now = GetTime()
    for unit in pairs(plates) do observe(unit, now) end
    for _, unit in ipairs(targets) do observe(unit, now) end
end

local function combat(active)
    if ticker then ticker:Cancel(); ticker = nil end
    seen, packStart = {}, nil
    local _, kind = IsInInstance()
    if not active or kind ~= "party" or not UnitExists("pet") then return end
    -- Establish a baseline for the opener, reloads and replacement pets.
    armedAt = GetTime() + 1
    scan()
    ticker = C_Timer.NewTicker(.2, scan)
end

frame:SetScript("OnEvent", function(_, event, unit)
    if issecretvalue and issecretvalue(unit) then return end
    if event == "PLAYER_LOGIN" then
        addon.login()
    elseif event == "PLAYER_REGEN_DISABLED" then
        combat(true)
    elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_LEAVING_WORLD" then
        combat(false)
        if event == "PLAYER_LEAVING_WORLD" then plates = {} end
    elseif event == "PLAYER_ENTERING_WORLD" or (event == "UNIT_PET" and unit == "player") then
        combat(UnitAffectingCombat("player"))
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        plates[unit], seen[unit] = nil, nil
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        plates[unit] = true
        if ticker then observe(unit, GetTime()) end
    elseif ticker and (event == "UNIT_TARGET" or event == "UNIT_FLAGS") then
        if unit == "pet" then unit = "pettarget" end
        if plates[unit] or unit == "target" or unit == "pettarget" then observe(unit, GetTime()) end
    end
end)

for _, event in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "UNIT_PET", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "UNIT_TARGET", "UNIT_FLAGS",
}) do frame:RegisterEvent(event) end

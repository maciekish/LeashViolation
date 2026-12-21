local sim = dofile("tests/client.lua")
local function row(label)
    return sim.wow.find(function(f) return f.data and f.data.label == label end)
end
local function check(label, expected)
    local text = row(label).value:GetText()
    assert(text == expected, label..": expected "..expected..", got "..text)
end
local function toggle()
    SlashCmdList.LEASHVIOLATION()
    LeashViolationPanel:Fire("OnUpdate", 1)
end

for _, drawer in ipairs({true, false}) do
    local start = time()
    local history = {
        {at=start, pet="Biscuit", mobs={"Wolf", "Bear"}},
        {at=start-92, pet="Biscuit", mobs={"Boar"}},
        {at=start-1799, pet="Biscuit", mobs={"Rat"}},
    }
    LeashViolationDB = {enabled={drawer=drawer}, history=history}
    sim.load()
    assert(not sim.refresh)
    toggle()
    check("Wolf", "0 seconds ago")
    check("Boar", "1 minute ago")
    check("Rat", "29 minutes ago")
    local wolf = row("Wolf")
    wolf:Fire("OnEnter")
    sim.tick(1)
    check("Wolf", "1 second ago")
    check("Rat", date("%H:%M:%S", start-1799))
    assert(GameTooltip:GetOwner() == wolf and GameTooltip:IsShown() and GameTooltip.line == "Wolf\nBear")
    wolf:Fire("OnLeave")
    sim.tick(58)
    check("Wolf", "59 seconds ago")
    sim.tick(1)
    check("Wolf", "1 minute ago")
    check("Boar", "2 minutes ago")
    assert(sim.refresh.due == sim.clock + 28)
    sim.tick(28)
    check("Boar", "3 minutes ago")
    toggle()
    assert(not sim.refresh)
    sim.tick(32)
    toggle()
    check("Wolf", "2 minutes ago")
    sim.tick(1679)
    check("Wolf", "29 minutes ago")
    sim.tick(1)
    check("Wolf", date("%H:%M:%S", start))
    assert(not sim.refresh and history[1].at == start)
    sim.load()
    toggle()
    check("Wolf", date("%H:%M:%S", start))
    assert(not sim.refresh)
end
print("PASS: live seconds, minutes, local time, staggered rows, hover, hide and reload in both modes")

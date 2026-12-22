"""Render the actual SwicUI frames with Preflight's offline renderer."""
import os
import sys
from pathlib import Path

sys.path.insert(0, str((Path(os.getenv("PREFLIGHT_DIR", "../Preflight")) / "tools").resolve()))
import preview
from preview import LuaRuntime, measure, render

root = Path(sys.argv[1])
root.mkdir(exist_ok=True, parents=True)
real = preview.asset


def resolve(path):
    if path == r"Interface\AddOns\LeashViolation\Paw":
        return Path("LeashViolation/Paw")
    return real(path)


preview.asset = resolve
lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().measure = measure
lua.execute("""
sim = dofile('tests/client.lua')
local Frame = getmetatable(UIParent).__index
function Frame:SetDrawLayer(layer, order) self.layer, self.order = layer, order end
function Frame:SetJustifyH(align) self.align = align end
function Frame:SetTextInsets(...) self.insets = {...} end
function Frame:SetVertexColor(...) self.vertex = {...} end
function Frame:GetUnboundedStringWidth()
    return measure(self.font, self.fs, self.text, self:GetEffectiveScale()/PixelUtil.GetPixelToUIUnitFactor())
end
local pulls = {
    {at=time()-58,owner="Ashwind",pet="Biscuit",mobs={"Twilight Worg","Twilight Worg","Twilight Keeper","Twilight Scout"}},
    {at=time()-29*60,owner="Moonbrook",pet="Butt pulled",mobs={"Stonesplinter Trogg"}},
    {at=time()-30*60,pet="Biscuit",mobs={"Defias Watchman","Defias Evoker"}},
}
function scene(theme,view,zoom)
    sim.clock = 0
    LeashViolationDB = {theme=theme,enabled={drawer=view~="window"},history=view=="empty" and {} or pulls,scalePercent=75}
    local dock = ({left="LEFT",right="RIGHT",top="TOP",bottom="BOTTOM"})[view]
    if dock then
        LeashViolationDB.drawerAnchor, LeashViolationDB.drawerDock = dock,dock
        LeashViolationDB.drawerX, LeashViolationDB.drawerY = 0,0
    end
    if view=="countdown" then LeashViolationDB.history = {pulls[2],pulls[3]} end
    sim.load()
    UIParent:SetScale(zoom*PixelUtil.GetPixelToUIUnitFactor()/.75)
    Minimap:Hide()
    if view=="countdown" then
        sim.start()
        sim.tick(2)
        local mob = sim.plate(1,{id="scout",name="Twilight Worg"})
        sim.idle()
        mob.combat, mob.victim = true, "pet"
        sim.fire("UNIT_FLAGS","nameplate1")
        sim.plate(1,nil)
        sim.stop()
        LeashViolationPanel:Resize()
        LeashViolationPanel:Fire("OnUpdate",1)
        sim.tick(30)
        assert(LeashViolationPanel:IsShown() and sim.countdown)
    elseif dock or view=="window" or view=="drawer" or view=="empty" or view=="bar" then
        if view~="bar" then SlashCmdList.LEASHVIOLATION() end
        LeashViolationPanel:Resize()
        LeashViolationPanel:Fire("OnUpdate",1)
        if view~="window" then LeashViolationPanel.bar:PointChevron(view~="bar",true) end
    else
        SlashCmdList.LEASHVIOLATION("settings")
        LeashViolationPanel.bar:Hide()
        local f=LeashViolationSettingsPanel
        f:Resize()
        f.body:Fire("OnUpdate",1)
        sim.wow.find(function(b) return b.navKey==view end):Click()
        if view=="Theme" then
            local sel=sim.wow.find(function(b) return b.data and b.data.preview and b.data.on end)
            local gap=f.viewport:GetBottom()-sel:GetBottom()
            if gap>0 then f:Fire("OnMouseWheel",-math.ceil(gap/sel:GetHeight())) end
        end
        f.viewport:Fire("OnUpdate",.25)
    end
    return sim.wow.frames
end
""")


themes = [t.id for t in lua.globals().SwicUI.themes.values()]
themes += [t + ":art" for t in themes]
views = ("drawer", "empty", "window", "bar", "countdown", "top", "bottom", "left", "right", "General", "Theme", "Sound", "Language")
warnings = []
for theme in themes:
    for view in views:
        flags = set()
        image = render(lua.globals().scene(theme, view, 1), 1, flags, view)
        image.save(root / (theme.replace(":", "-") + "-" + view + ".png"))
        if flags:
            warnings.append((theme, view, sorted(flags)))
print("Checked", len(themes) * len(views), "layouts")
if warnings:
    raise SystemExit(f"Text overflow: {warnings}")

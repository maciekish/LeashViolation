# Leash Violation

Did your pet make new friends in the next pack? **Leash Violation** gives
you a private warning about likely pet pulls outdoors and in five-player dungeons in
**World of Warcraft: Forever**. In dungeons it also watches the whole party
for new mobs pulled by non-tanks or pets. It keeps the last three pulls
per character, not a threat meter.

[Download Leash Violation](https://github.com/maciekish/LeashViolation/releases/latest) ·
[Required: SwicUI](https://github.com/maciekish/SwicUI/releases/latest)

![Simulated drawer with three example pulls](docs/drawer.png)

*Offline preview with sample pulls, using the Citadel theme.*

## Install

Install **SwicUI** separately. Use **1.11.0 or newer** for theme sync and
animated settings pages.
In WowUp, use **Install from URL**
with the [SwicUI](https://github.com/maciekish/SwicUI) and
[Leash Violation](https://github.com/maciekish/LeashViolation) repository URLs.
For a manual install, extract the two Forever release ZIPs into
`_forever_/Interface/AddOns` so `SwicUI` and `LeashViolation` sit side by side.
Restart the game after a first install.

## History and settings

Type **/leash** to toggle history. Your rows show the mob, date and either
your pet’s name or **Butt pulled**. Party rows show the member’s name and
**Butt pulled** or **Pet pull**. Hover for the date, pet name and full pack.
The time updates live in seconds for the first minute, then in whole minutes. At 30 minutes
it switches to the local time of the pull.

* **Drawer** (default): hover over the bar to preview recent pulls.
  Move away to close the preview, or click the chevron to keep it open.
  Disable **Settings → General → Expand on hover** for click-only control.
  Hover previews need SwicUI 1.11.0 or newer.
  Drag the header against any edge to dock it, or away to float it.
  A new pull opens a closed drawer for 60 seconds. The bar drains as
  it counts down. Another pull resets the minute, but extra mobs in
  the same pack do not. Open it yourself and it stays open without a timer.
* **Window**: turn off **Settings → General → Drawer mode**. Open with
  **/leash** and close with **×**. Each mode remembers its own placement.
  Escape clears the settings search without closing either window.

Click the gear or type **/leash settings** for a separate settings window.
The scale slider there resizes both windows. Drag their headers independently.
Use **Theme** for the 16 pairs of clean and illustrated styles or choose
**Match my class**. Clicking either preview applies it immediately.
Turn on **Theme → Use global theme** to follow the last theme picked in
any compatible SwicUI addon. Turn it off to restore Leash Violation’s
own theme. This switch applies across characters.

**Sound** lets you select and preview Raid warning (default), Boss warning,
Ready check, Map ping, Alarm clock, PvP queue, or Off. **General** has a
separate on-screen warning switch, a test alert that never changes history,
and an optional minimap button (left-click for history, right-click for settings).
Muting both alert channels does not turn off logging. Alert settings are per character.

## What counts as a pull?

Keep enemy nameplates on for the best coverage. Leash watches visible
enemies and your target, focus, pet target and party targets. In a dungeon
it also checks party pets’ targets and can warn before you enter combat.
Your pet does not need to attack to trigger a warning.
A new mob targeting your pet first can trigger an alert immediately.
A mob already seen targeting someone else doesn't count if your pet
takes over later. Reloads and pet replacements establish a new baseline.

When direct comparisons are unavailable, Leash looks for pet ownership
and tanking signals. A moving pet with no target and the same newly
engaged mob on two scans can also indicate a proximity pull. If no new mob
is visible, Leash can report “Unknown mob” when a targetless pet enters
combat before you and starts tanking or takes a hit. These are
estimates, not proof.

**Dungeon rule: each new enemy counts separately.** Leash must see an
enemy idle before attributing a pull to a player or another member’s pet.
It checks the first victim or sole tanking signal, even when the group
is already fighting a different pack. An earlier victim, conflicting threat
or a mob first seen already fighting prevents that attribution.

* **Tank** or **Main Tank**: no player warning. A later aggro switch does
  not count as a pull.
* **Healer** or **DPS**: **Butt pulled**. An unknown role counts only if
  another tank is marked. With no roles assigned, Leash does not guess
  which party member is tanking. Solo dungeon pulls still count.
* **Party pet**: **Pet pull**, even if its owner is the tank. The party
  pet must be identifiable. An owner’s role never exempts their pet.

The first pull warns immediately. More mobs pulled by the same source
within five seconds of that first pull in the same fight share its entry.
**Twilight Worg + 3** means four mobs. Hover to see every name.
Players and their pets stay separate, even for pets with identical names.
Names are kept in your private three-entry history, not the debug trace.
Nothing is posted to group chat. Raids, battlegrounds and arenas are excluded.

Forever does not report intent or a definitive pull event. Deliberately sending
your pet into a fresh pack can also trigger the warning. Hidden units, unavailable
combat data, or a mob that immediately runs to someone else can cause misses.

## Investigating a missed pull

Recording defaults on. After updating, **/reload** once. A previously
frozen recording stays frozen; use **/leash debug on** for a new capture.
**/leash debug** shows the recorder status without opening a window. After a
miss, **/leash mark** freezes the trace immediately. Use **/reload** when safe
to write it to disk, then leave it frozen until it has been checked.
**/leash debug on** resumes recording and **/leash debug off** pauses it.
None of these commands stops alerts or changes the three pulls.

The last 1,024 changes are in the character's SavedVariables/LeashViolation.lua,
under LeashViolationDB.trace.lines. When full, trace.next points to the oldest
line. Each line has local time and GetTime() in seconds. Outside a watched
fight only lifecycle events and gate reasons are logged. During the fight,
look for pet movement and attack events, visible plate counts, NPC tokens
and names, first sighting (idle vs unseen), victim, pet threat, and the
detector's decision. A closed decision stays on subsequent observations so
late target changes can be compared with it. Threat events can trigger a decision
between regular scans.
NPC numbers are per fight (#0 is not tracked yet). Hidden values aren't
saved, and the trace stores no GUIDs or player names. The file follows the
same sync rules as other SavedVariables. No group messages are sent.

## Local checks

Keep the SwicUI source checkout next to this one, or set SWICUI_DIR. With Lua
5.1 and luac5.1 on PATH, run `lua5.1 tests/check.lua`. These are simulated events.

Check a proximity pull outdoors from rest. In a dungeon, make sure
a normal tank opener and a mid-fight
target swap stay quiet. Also test proximity from out of combat. For a genuine side pull, check the alert, the names and time in
/leash, then reload and check that the history persists.

Rebuild the paw texture with `python3 tools/build_badge.py`. For the offline
layout checks, keep Preflight v1.4.1 next to this checkout or set PREFLIGHT_DIR.
Install its `tools/preview-requirements.txt` and run
`python3 -B tools/preview.py /tmp/leash-previews`. Neither Preflight nor Python
is needed in the game.

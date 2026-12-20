# Leash Violation

Private WoW: Forever test build. Requires **SwicUI** (tested with 1.9.1).
Type **/leash** to show or hide the last three possible side pulls for your character.
Each row shows the mob, pet, date and local time. Hover for the whole pack.

Click the gear or type **/leash settings** for a separate settings window.
The scale slider there resizes both windows. Drag their headers independently.
Use **Theme** for the 16 pairs of clean and illustrated styles or choose
**Match my class**. Clicking either preview applies it immediately.

**Sound** lets you select and preview Raid warning (default), Boss warning,
Ready check, Map ping, Alarm clock, PvP queue, or Off. **General** has a
separate on-screen warning switch, a test alert that never changes history,
and an optional minimap button (left-click for history, right-click for settings).
Muting both alert channels does not turn off logging. Settings are per character.

During a five-player dungeon fight, a local warning and sound flag an extra
mob that appears to go for your pet first. Nothing is posted to chat.
The first second establishes the opening pack, also after a reload or pet
replacement. Enemies already engaged are not reported for changing targets.
Adds arriving within one second of the first warning share a log entry.

Keep enemy nameplates on for the best coverage. The addon watches visible
plates, your target, focus, pet target and party targets. For an observed idle
mob it checks the first victim at combat entry, allowing up to a second for
target updates. A mob first seen in combat needs stronger evidence: a readable
identity and a pet-only tanking signal. There is no threat display.

Forever does not report intent or a definitive pull event. Deliberately sending
your pet into a fresh pack can also trigger the warning. Hidden units, unavailable
combat data, or a mob that immediately runs to someone else can cause misses.

## Investigating a missed pull (0.1.2-local)

This test build records automatically. After updating, **/reload** once.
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
late target changes can be compared with it. Threat-list events between
polls are passive; pending means the detector hasn't processed combat yet.
NPC numbers are per fight (#0 is not tracked yet). Hidden values aren't
saved, and the trace stores no GUIDs or player names. The file follows the
same sync rules as other SavedVariables. No group messages are sent.

## Local checks

Keep the SwicUI source checkout next to this one, or set SWICUI_DIR. With Lua
5.1 and luac5.1 on PATH, run `lua5.1 tests/check.lua`. These are simulated events.

In a live dungeon, check that the opening pack and a mid-fight target swap
stay quiet. For a genuine side pull, check the alert, the names and time in
/leash, then reload and check that the history persists.

Rebuild the original paw texture with `python3 tools/build_badge.py`.

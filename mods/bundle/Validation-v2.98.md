# v2.98 wrecks, construction and visibility

Use room build 2.98-state12 on every peer. Start a fresh game after updating because map generation has changed.

## Changes

- T-64 base price returns from 410 to 390, or 780 at the default double price. The lower-left panel shows current and maximum BMPT grenade stock and sums selected vehicles. The existing shared stock has no separate magazine reload timer.
- Keep custom vehicle meshes on destruction and mount Chinese models at spawn so a late join can receive a wreck immediately. Z-20 retains its existing transport model.
- Trim transparent margins on 14 unit silhouettes and fit a larger area while preserving aspect ratio. The M142 has separate Airburst and Impact HE buttons. A check indicates the current choice. Mixed selections can apply one choice to all selected launchers.
- F10 computer tanks use stationary steering and briefly retain their facing while in contact. The new handling yields to repairs, factory departure and reversing.
- On ordinary maps the original opening and ring works remain. Alternate lateral trench lines and forward extensions, allocate a spare squad when available and preserve excavator travel orders for new bases. More opportunities to add bases and linked outposts remain subject to resources, placement checks and base caps. Small Plots keeps its own construction rules.
- Infantry target selection and firing now use the displayed small-arms range with existing trench and roof modifiers. Reconnaissance can still spot beyond that distance. Suppression inside the range remains possible.
- RTT uses the regular game fog shader with current sight data. The Steel Corridor uses a marked boundary without a solid barrier. Supply trucks may cross, while regular units and construction remain constrained. Empty walled yards and their placement exclusions no longer generate.

## Local checks

Offline isolated copies of Defilade Demo v0.1.212 with Godot 4.7.1.

- Both editions loaded 56 scripts including the probe. Chinese solo skirmish and English sandbox exited with code 0. A single factory quoted 764 for the T-64 and accepted production. Spending one BMPT grenade updated the panel from 60/60 to 59/60. An M142 round inherited Impact HE and the sandbox switched back to Airburst.
- Logged 14 silhouette texture sizes. Native wreck generation retained eight Chinese custom visuals and visible meshes on five more vehicles. Full burn sequences and late joins were not tested individually.
- A rifleman had a current limit of 111.04 m. At 112.04 m no target was selected and ammo did not change. At 110.04 m the target was selected and ammo decreased from 30 to 29. This is a sample for one unit and position.
- A tank stopped an overlapping movement order, set its facing and released it after contact expired. A digger accepted four strokes of 9, 9, 10 and 8 segments. Repeating an order did not charge twice. Long-form AI expansion, completed excavations and subsequent advances were not measured across matches.
- The Chinese solo Steel Corridor test exited with code 0. The regular fog branch was active with live sight and darkness 0.8. The removed yard left no footprint. A truck moved 36 m in one-meter steps across the old boundary without collision or correction, then drove back out under path control. On the regular routes both sides earned 60 supply by 15.22 seconds.

## Scope

All three headless runs finished without script errors. The dummy renderer logged a null texture and there were unreleased resources and texture handles at shutdown. Fog, silhouettes and wrecks were checked through runtime state. GPU visuals, long matches and remote multiplayer remain unverified. The boundary probe used a separate truck from the routine supply deliveries. Four-player FFA routes were not tested.

# v2.89 validation report

This release carries forward the weapon data from the final v2.88 package. The M119, D-30 and PLZ-05 reach 520 metres in a standard skirmish.

## Repeat boarding

A boarding order issued during dismount is queued until the soldier reaches the ground. A newer infantry order supersedes it. Ground transports brake while riders approach or dismount. Completed and cancelled reservations clear temporary door collision exceptions and stale boarding state. Helicopters use the normal landing and rope procedures and retry a pending pickup once a drop has finished.

Three suppressed weapon-team members completed two boarding and dismount cycles each in an IFV and a Black Hawk. The IFV test queued a second order before the initial dismount finished. A separate local UDP session using two game processes completed two landed Black Hawk cycles with 40–70 ms simulated latency and 1.5% loss in each direction. The host refused zero orders.

## PLZ-05 fire discipline

The PLZ-05 fires up to three rounds per order and then waits for a new order, even if enemies remain in range. Standard, airburst and smoke missions share the limit. Aiming, reloading and automatic resupply follow their existing rules.

In a hosted engine test, a six-round standing order fired just three rounds and reduced the magazine count from 24 to 21. The launcher remained idle for the next 24 game seconds. A subsequent smoke order fired three smoke rounds.

## Maps and AI production

- Twin Rivers Large, Extra Large and Super Large are about 1.18, 1.58 and 2.24 km across. The new community maps Desert Plain and Snow Village each come in 0.90 km Large and 1.40 km Extra Large. The multiplayer lobby, skirmish and sandbox provide these sizes. Multiplayer hosts and guests need the same updated package.
- Both new Large maps measured 898.4 m across and generated three capture points. Terrain fairness retries preserve the selected width.
- Central City startup clears the Steel Corridor borders and spawn state. Both Central City sizes built their three or five capture points and ran for 105 game seconds after the test preloaded the corridor's border state. In a separate local two-process match, both players received controllable infantry and the client was still connected when the host reached 110 game seconds. These headless tests did not reproduce the reported hang or exit.
- Original and improved AI share a team cap on live and queued light transports. The cap is two for the first four minutes and one until the eighth minute. New purchases stop after eight minutes. Existing vehicles can continue carrying troops. The engine test checked the opening allowance, a full queue, the late lockout and continued access to armoured carriers.
- Each computer seat can use all units or block combat vehicles, troop transports and aircraft. Supply trucks and excavators remain available.
- Two-sided rooms have independent warm and cool side supply delivery multipliers, both defaulting to 100%. Existing AI income modifiers, PvP comeback bonuses and supply caps still apply.

## Community lookout, summoning and startup recovery

- Infantry can climb the community lookout and occupy the upper deck. The tower uses custom steel, plank and canvas textures. The ladder and fighting positions follow the selected construction direction. Rifle, anti-tank and guided missile teams use the same route.
- The single-player F8 reinforcements tab can spawn the selected squad or vehicle near a friendly or enemy base. Enemy reinforcements are under AI command.
- Diagnostic Tools includes Pause and Resume Mod Loader for startup troubleshooting. Diagnostics check the latest nonempty Godot log and relevant Windows application fault records when available. The reporting player's own startup log has yet to be examined.

## Building orientation and weapon ranges

DF-11 rearm consists of two loads of four crates and 30 seconds apiece. HIMARS aims for 12 game seconds and fires three rockets per salvo.

The hosted engine test checked the pinned factory site, preview geometry in two directions, right-click cancellation, placement on release, the rotated exit and reconstruction from the serialized building event. The forward base preferred the gate on the selected side.

Hold left-click in the construction preview to pin the site. Drag to preview the facing on the ground and release to build. Click without dragging to use the default facing, or right-click during a drag to cancel. Grid-aligned buildings snap to the four cardinal directions. Outposts retain free facing and bunkers retain their stock flip. Bases prefer a usable supply gate in the selected direction, and docks follow the shoreline. The host receives the selected facing with the placement command and includes it in the building event. Factory departures use the rotated exit and heading.

Gepard, PGZ-09 and Pantsir guns have a 260 m aircraft envelope and 220 m automatic acquisition. Pantsir SAMs acquire aircraft automatically out to 255 m and retain a 520 m engagement envelope. In a standard skirmish, the M119, D-30 and PLZ-05 use 260 m multiplied by 2, giving a maximum range of 520 m. HIMARS and DF-11 have a 280 m base range and reach 560 m. DF-11 requires eight crates and 60 seconds for a complete reload. PLZ-05 costs 685.87 before the normal multiplier, for a quote of 1029.

## v2.88 PvP economy and fire support update

- Pantsir missile reach is 520 game metres, up from 325. Automatic aircraft acquisition uses the same reach. The standard price is 1070, down from 1126. Gun bursts against air and ground targets carry twice as many rounds.
- When human players occupy opposing sides, the host applies a supply delivery bonus to each trailing side. It equals the ticket deficit divided by the leader's tickets, capped at 50%. Deliveries use the normal purse rules and the room's per-minute limits.
- The Type 100 105 mm gun deals 200 base damage on a direct hit against a vehicle. The test vehicle lost 300 HP at its armour modifier of 1.5.
- Gunship ATGMs reach 175 m. Range rings and the codex show the distinction between automatic aircraft acquisition and weapon limits.
- HIMARS uses the howitzer airburst effect and continues to use the existing proximity fuse and 16/42 m blast radii.
- The engine test measured deliveries of 60 at a tie, 75 at 150 versus 200, and 90 at 50 versus 200. Leading and co-op cases both paid 60. The fixed-seed Pantsir gun test went from 32 to 64 rounds against aircraft and from 10 to 20 against ground targets.
- The headless run checks the firing and damage paths. Visual appearance has yet to be reviewed in the rendered game.

### Default indirect fire envelopes

| Weapon | Range (game metres) |
| --- | ---: |
| BMPT indirect grenade launchers | 12–130 |
| Mortar | 42–250 |
| TOS-1A | 50.4–187.9 |
| BM-21 Grad | 45–352 |
| BM-13 Katyusha | 38.25–272 |
| Scud | about 110.3–364 |
| DF-11 | about 110.3–560 |
| M119, D-30 and PLZ-05 | 72–520 |
| M142 HIMARS | 45–560 |

A standard skirmish first applies the 2× indirect-fire multiplier. Stock skirmish balancing then applies 0.80 to the Grad and 0.85 to the TOS-1A. Scud retains its stock 0.70 type multiplier and the Katyusha keeps its stock formula. Elevation, map boundaries and launcher deployment can affect shot availability.

Infantry RPG anti-vehicle ranges increase by 10% to 63.8 m against moving vehicles and 99 m against stationary vehicles. Target acquisition, firing checks and range rings use the updated values.

Godot 4.7.1 checked nine vehicle codex entries and the live host's effective ranges. The HIMARS and DF-11 rings showed 560 m, and the mortar accepted 249 m and rejected 251 m. HIMARS completed three-round salvos at 120 and 500 m, with the first rounds at 12.10 and 12.13 game seconds. All six rounds burst about 2.98 m above the surface.

## Earlier v2.88 hotfix validation

HIMARS now carries six rockets in two three-round salvos, aims for 20 s and reaches 546 m against the howitzer reference of 520 m. Airburst proximity requires a real surface. The inner and outer blast radii are 16/42 game metres and the visual burst scale has doubled. Armour and cover still apply.

Both localized headless matches completed two salvos at targets 120 and 430 m away and refilled from zero to six. The English run recorded six bursts about 2.98 m above the terrain, 7.17–7.44 m horizontally from each dispersed aim point. A separate vehicle went from 1000 to 856 HP once. Cosmetic and repeated detonations did no additional damage.

D-30 and M119 both quoted 635 and shared the same launcher, ammunition capacity and range. D-30 uses its supplied model, rendered card and silhouette, with codex and trainer entries. See the readme for the model credit.

Pantsir now costs 1126 at standard settings. Gunship missile reach is 169.79 m and top speed is 70.8. Mi-24 uses direct-flight 9M114 Shturm. Z-10 retains its original guidance and AKD-10 name. At the same distance the tested guidance aim heights differed by 16 m.

AA gun range increased 10% and air dispersion decreased 10%. Twin AA guns also have 10% less tracking error and a 242 m automatic aircraft acquisition limit. Ground fire and SAM range are unchanged. The sandbox placement test spawned all nine Chinese units and four community support vehicles. No manual visual or two-PC network acceptance run. The dummy renderer reports resources in use on forced scene shutdown.

## Initial v2.88 validation
- The factory card and side silhouette for each vehicle are separate 720x420 transparent renders of its supplied GLB. A host match checked factory and selected-unit photo identity, silhouette bindings and codex image sources.
- Both explicit F8 summon entries created the intended variants (12871 and 12872) for the local player. The Pantsir retained both weapons when summoned by a Ukrainian player.
- HIMARS fired three rounds with the first at 20.10 s. Both Pantsir gun barrels and its missile component fired in separate checks. Updated launcher pose, launch origin, airburst effect and turret presentation.
- Added the project source link under the lobby credits. No remote push. Clean installs in both languages, Chinese upgrade from v2.87 and English repair passed.
- Effects were not visually compared across two machines.

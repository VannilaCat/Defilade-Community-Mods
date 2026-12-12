Defilade Demo Community Mod Pack v2.98 — English Edition

All players need room build 2.98-state12. Updated custom wrecks, silhouettes, M142 ammo controls, AI steering and construction. Infantry check the current small-arms range before engaging. Sandbox T-64, range rings and indirect ranges corrected. RTT uses the standard fog shader. Removed empty walled yards and physical Steel Corridor barriers. Supply trucks can cross the boundary. HIMARS needs research. T-64 base cost restored to 390. BMPT shows grenade stock on the lower-left panel. Excavator hotfix restores construction travel on regular maps. Small Plots now has wider marked causeways, central buildings and a fix for excavators dropping construction orders. In solo skirmish, pick a community map on the right and change size on the side selection page. Steel Corridor uses its largest size.
Ukraine can produce the low-cost T-64 without research. Live RTT vision defaults on and may be disabled. Model adapted with material, scale and animation changes.
T-64 MBT [MAIN BATTLE TANK] by Muhamad Mirza Arrafi, Sketchfab 58321766e5b64399aa2679ca6f6da297, CC BY 4.0

F10 → Map → Small Plots - Community. Pick 4/6/8 FFA or 2v2, 3v3, 4v4. One island per seat. Standard plots are 130 m square. Large and XL plots are 150 m square. A 32 m causeway leads to the octagonal center island (256 m across flats) by default. Islands only removes every crossing.
Every 10 seconds, each seat with a home base receives 75 supply and each active home base receives 4 crates. Holding the center doubles both before room multipliers and the per-minute supply cap. The center also controls conquest ticket pressure. Keep access lanes clear. Outposts may link to HQ. Enable vehicles for AI airlifts on isolated islands.




v2.90 adds base elimination, cooperative pause, human income multipliers and map-click spawning in F8. The lobby fragments startup data for small-MTU links and can recover missing starting bases, buildings and infantry.

New vehicles: Ukrainian M142 HIMARS and Russian Pantsir-S1. The user-supplied WARNO mod models belong to their respective creators.

In v2.85, each AI seat sends its starting squad to a flag, detaches two builders and chooses one of three openings. A forward base and barracks unlock vehicle production. A nearby armour threat, sufficient funds or three minutes of play also unlock it.

New F10 rooms default to 2v2 with three empty seats. The battle ping button is in the lower right, and teammates see pings on the battlefield and the minimap. The Chinese faction uses the 83 shorter voice clips.

Both AI modes use the game's tactical commander. Improved mode adds sector assignments and expands production. After motorizing, AI seats can send anti-tank infantry on mounted flanking raids and assign infantry to follow pairs of tanks toward objectives.

v2.81 fixes joining a recreated lobby and excavator delivery from a FOB. Ctrl + middle-click marks the battlefield for teammates. To rebuild a lost forward base, select an excavator and place a forward base card over the ruins.

Hosts can turn off Allow Spectators in the battlefield and mode settings. Clients recover missing startup data over the reliable channel if the initial transfer stalls. The PLZ-05 deploys automatically for a fire mission and releases its movement lock on cease fire or move. The ZBL-08 costs 460 before economy modifiers, fires twice as many rounds per burst, and reloads its autocannon in half the time. Its equipment panel no longer lists a 100 mm gun.

For large battles with severe frame drops, the host can enable Large-battle simulation (experimental) in F10 before starting. This uses 20 Hz physics and at most one step per frame on every participant until leaving the match. It is off by default.

Defences offers a community-built lookout with its own structure and platform.

v2.79 fixes a boarding pathfinding crash and restores R reverse orders and the observer minimap. The Russian BMPT uses new in-game card art and a matching silhouette, with longer cannon and grenade bursts.

Each F10 lobby layout has four additional observer seats. Choose Take an observer seat, then Ready. For an all-CPU match the host can also observe and set remaining open seats to Computer or Closed. Letters above objectives match the map. In Battlefield Sandbox, either side can select China. Enable observer mode and start the battle to let both armies fight under AI control.

In F10, the host can choose Original or Enhanced original for each friendly or enemy CPU seat. Enhanced seats develop their own sectors and spend their own production budgets. All-CPU teams retain the stock team commander. On a team with humans, the co-op controller commands the CPU units. Optional PvE waves have separate settings for strength, income, production and rewards.

Squad cards count mobile infantry. Rescued soldiers rejoin the count. Select a ground vehicle, press R, then left-click its reverse destination.

China uses 83 locally bundled Mandarin recordings. Command radio follows the selected unit, helicopter rotor state and artillery mission. Battlefield shouts use the native distance attenuation. Radio and shouts have separate in-game volume controls.
For Windows Steam Demo v0.1.212, build 27136715 (04 Dec 06:23)
Author: VannilaCat

Installation

1. Close Defilade Demo and extract the entire ZIP. Run Install Mod Pack.bat.
2. If automatic detection picks the wrong library, open Troubleshooting and run Choose Game Folder and Install.bat. In Steam, open Manage > Browse local files to find the correct Defilade.exe.
3. Launch Defilade Demo from Steam. Press F10 at the main menu for the LAN lobby, or F8 for the solo trainer. On a laptop, try Fn+F8 or Fn+F10 if the function keys control hardware.
4. To remove the pack, close the game and run Uninstall Mod Pack.bat.

For manual installation, merge the contents of the package's game folder into the folder containing Defilade.exe and Defilade.pck. This places avrt.dll next to Defilade.exe and the trainer at mods/ai_grace/main.gd. Keep the game's existing icudt_godot.dat. If another loader already uses avrt.dll, follow its removal instructions before installing this pack. The included Chinese localization files are disabled in this edition.

Multiplayer

English and Chinese editions use room build 2.98-state12. All players need v2.98 and the same game build. F10 includes a ticket or base-elimination victory condition and a separate supply delivery multiplier for human seats. Players on a single side against AI can pause and issue orders. The F8 Reinforcements tab can spawn the selected unit at a map location.

Open F10. One player hosts a room and the others join over a LAN or a shared virtual LAN. If discovery fails, enter the host's LAN IPv4 address and UDP port (default 24650). Set your seat, faction and colour, choose Ready, then let the host start the match. Team modes range from 2v2 to 5v5. Free-for-all supports 4, 6 or 8 seats, with vacant seats filled by AI. Eliminated hosts spectate until the remaining sides finish. Mixed-team AI keeps recruiting infantry and replaces missing supply trucks when it can afford them. Stock maps follow the game's own availability rules.

Gameplay and controls

- Choose China in the F10 faction picker. Teams share a faction in team modes, while each free-for-all seat has its own. Press F9 to preview eight vehicles. Selecting one in battle shows its model designation above the battlefield (ZTZ-99A, Type 100, ZBL-08, PGZ-09, Mengshi, PLZ-05, DF-11, Z-10 and Z-20). Each added vehicle has its own entity type. Both editions display team-specific purchase names and use the model identifier supplied by the host. The PGZ-09 carries the stock Gepard twin autocannons. The ZBL-08 carries an external ATGM instead of its inherited 100 mm gun, and the Type 100 has four active protection charges. See the Unit data folder for game stats.
- F8 opens the solo trainer. It can set preparation time, tickets, supply, manpower, faction, unit cap and reinforcement controls. Its in-match tools are available in solo skirmishes and F10 matches with one human. The country picker offers Ukraine, Russia and China; Chinese vehicles use their own model identifiers in solo skirmishes as well.
- F6 toggles weapon range rings for selected units. Press R and click the ground to order reverse movement. F7 retraces the vehicle's route in reverse.
- Ordered infantry reliably complete loading into stationary ground vehicles, landed helicopters, and hovering rope-pickup helicopters without timing out or stalling. Engineers can repair friendly vehicles and replace missing drivers by right-click or by standing near them.
- Right-clicking enemy infantry or vehicles uses 3D raycasts and projected hull bounds so attack orders no longer misfire as ground move orders.
- SAM launchers (KUB, 360 m) and SPAAGs (Gepard / PGZ-09, 240 m) can automatically intercept incoming enemy Scud / DF-11 tactical missiles in both solo and multiplayer matches.
- Bases, FOBs, and outposts enforce an outer no-build clearance ring when placing factories, barracks, helipads, and defensive structures so unit spawns and supply trucks do not jam.
- PLA vehicle models include realistic digital woodland armor camo, panel-line normal/roughness maps, gunmetal, weathered rubber/track textures, tinted optics, and a low-vis charcoal-olive stealth finish for the Z-10.
- Allied AI in mixed teams now reserves supply for armour, builds factories and radars for call-in tanks, fields combined arms (IFVs, tanks, AA, artillery), retreats damaged hulls, maintains standoff firing range, and avoids flag ping-ponging.
- F8 Solo Trainer adds Infinite Firepower (Unlimited Ammo) in the Battle tab, keeping magazines, rockets, shells, missiles, flares, and APS topped up with no jams.
- F10 LAN Lobby features a refreshed dark tactical UI with sectioned cards, color-coded readiness badges, and one-click local IPv4 copy for any LAN or virtual LAN tool (Radmin VPN, ZeroTier, Tailscale, Hamachi, UU, etc.).
- Iron Corridor - Community uses the 1188 x 508 layout with five objectives. Twin Rivers - Community uses a fixed terrain seed.
- Battlefield Sandbox is now accessible from the main menu, Single Player page, and the Skirmish map picker.
- Performance - High is available in the graphics settings. It keeps sunlight and terrain, enables nearby sun shadows and reduces or disables them in large, slow battles, keeps native 3D resolution, disables FXAA and TAA, and reduces cosmetic effects. The HUD remains full resolution.

Troubleshooting

- If F8 is missing, open Troubleshooting and run Repair Mod Pack.bat. Installation Diagnostics.bat in the same folder writes %LOCALAPPDATA%\DefiladeMods\install-diagnostics.txt.
- For a frozen picture, close the game and run Launch Stable.bat from the top level; it uses the stable rendering thread for that launch. For Vulkan device loss or a black screen, open Troubleshooting and run Launch OpenGL.bat. Clear Renderer Fallback.bat clears the game's saved fallback flag and creates a backup. Restore Renderer Fallback.bat restores that backup.
- If Windows Security quarantines avrt.dll, check Protection History and verify the published archive checksum before reinstalling with Install Mod Pack.bat. On NVIDIA systems with Vulkan startup crashes, the NVIDIA App global setting Vulkan/OpenGL present method can be set to Prefer layered on DXGI swapchain.
- If the game still crashes, keep godot.log from %APPDATA%\Godot\app_userdata\Defilade\logs and note when it happened and which launch mode was used.

Free to share under LICENSE.txt. Commercial use requires the author's written permission.
Check the original authors' credit and redistribution terms for each third-party vehicle model before sharing this pack.

F10 match options

The host can enable per-seat limits for howitzers, rocket artillery and tactical missile vehicles. Defaults when enabled are 3, 2 and 1. Zero disables production in that category. Existing hulls, factory queues and radar call-ins count. The starting scout jeep option gives each human a controllable unarmed jeep without troop or crew seats. Each AI seat has an income multiplier. The native commander controls CPU-only sides after the preparation phase. Allied squads can dig linked trench outposts from supplied forward bases. When aircraft appear, the AI checks for existing or incoming friendly air defence before buying another vehicle.

Tank anti-vehicle range is 200 game metres. The Grad reaches 220 m, fires at 0.75-second intervals and has a 28 m minimum barrage radius. Its supply cost increases by 10%. A new TOS-1A mission requires 1.5 seconds to aim before the first shot. Changing aim points retains physical traverse time.

Select a towed howitzer, self-propelled howitzer or Grad and click Fire smoke. Click a ground target or press Esc to cancel. A howitzer smoke mission fires up to three rounds. Each impact lays five concealment clouds across 36 game metres. The PLZ-05 uses the self-propelled heavy artillery launcher. The host provides the authoritative Scud impact.

Open Battlefield Sandbox from the main menu to stage units, set routes, place defences, and repeat trials. It is an offline mode. On the F10 Seats tab, set the income multiplier beside each AI seat.

On hybrid-GPU systems, Installation Diagnostics shows the adapter used by the game. If the log shows an integrated GPU and the game freezes, add the Steam copy of Defilade.exe under Windows Settings > System > Display > Graphics, choose High performance, and restart. For Vulkan device loss on a discrete GPU, try the included OpenGL launcher.

The host can set starting base health to 1×, 2×, 5×, 10× or 20× in F10 match settings. The default is 10×. New forward bases use their ordinary health.
The multiplayer trainer is off by default. Enabling it displays a notice at the top of the room. During play, F8 lets each player add 500 supply or 10 manpower to their seat, repair their vehicles or heal their infantry. Manpower must be enabled to add manpower.
Select infantry and right-click a friendly vehicle to choose Hide, Repair, Board or Take cover. Unavailable actions appear dimmed. Occupied vehicles also offer dismounting. Take cover keeps infantry alongside the vehicle. Board uses its seats. Recon squads use their native concealment order. Alt+right-click still issues a repair order.
Chinese Z-10 gunships retain their existing model and use Apache flight and weapon data. The Z-20 transport uses the Black Hawk body, rotors, cabin and ropes with a Z-20 marking.

The F8 reinforcement picker offers nine individually named Chinese vehicles. China has one ZTZ-99A purchase card. Unit cards show the silhouette of each Chinese model. Select a friendly vehicle to see weapon ranges beside the left roster. F6 toggles the figures and ground rings. Eligible gun vehicles offer Default, Prefer infantry and Prefer vehicles in the same panel. Multiple selected vehicles can share a preference. Explicit orders take precedence and each weapon retains its native targeting limits.

Russian BMPT Terminator model by rran81, originally titled BMPT Terminator – Russian Army (WARNO mod).

In v2.85 the six-soldier opening squad holds fire until it nears its flag. Engineers plan a continuous ring on the friendly side, then extend the line towards the flanks. Linked outposts recruit defenders. Idle transports pick up troops for contested flags. The F10 lobby includes the vehicle codex. RPG range rings distinguish moving and stationary armour. Ammunition trucks cost twice as much. Gunship missile reach is reduced by 15%. The Z-10 uses the AKD-10 label.

Spectators are automatically ready after joining the room. Switching back to a player seat requires readying up again.

v2.88 opens the codex with adjusted recruit prices and filters to recruitable entries with changed costs. PLZ-05 and M119 now share their range. Aim and reload times are 12 and 9 seconds for PLZ-05, and 10 and 12 seconds for M119. M119 costs 15% more. BMPT reloads its cannon magazine in six seconds, traverses and fires faster, fires two ATGMs per volley, and costs 110% of the T-90 under the same conditions. The wider lobby includes author credits and copyright terms.

In a standard v2.90 skirmish, the M119, D-30 and PLZ-05 howitzers have a maximum range of 520 metres.

D-30 howitzer — 42manako, Sketchfab model 0f37641766054d9c9ff0666158b26426, CC BY 4.0. Model supplied unchanged. Card and silhouette rendered from the model.
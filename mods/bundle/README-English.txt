Defilade Demo Community Mod Pack v2.62 — English Edition
For Windows Steam Demo v0.1.212, build 27136715 (04 Dec 06:23)
Author: VannilaCat

Installation

1. Close Defilade Demo and extract the entire ZIP. Run Install Mod Pack.bat.
2. If automatic detection picks the wrong library, open Troubleshooting and run Choose Game Folder and Install.bat. In Steam, open Manage > Browse local files to find the correct Defilade.exe.
3. Launch Defilade Demo from Steam. Press F10 at the main menu for the LAN lobby, or F8 for the solo trainer. On a laptop, try Fn+F8 or Fn+F10 if the function keys control hardware.
4. To remove the pack, close the game and run Uninstall Mod Pack.bat.

For manual installation, merge the contents of the package's game folder into the folder containing Defilade.exe and Defilade.pck. This places avrt.dll next to Defilade.exe and the trainer at mods/ai_grace/main.gd. Keep the game's existing icudt_godot.dat. If another loader already uses avrt.dll, follow its removal instructions before installing this pack. The included Chinese localization files are disabled in this edition.

Multiplayer

English and Chinese editions can play together on v2.62 and the same game build. Everyone in the room should upgrade to this release, which uses lobby protocol 25 (LAN Lobby v0.25). The lobby and trainer use the installed language. Battlefield team names can follow the host's language. Multiplayer smoothing automatically paces snapshots in heavy battles, trims cosmetic event bursts on the reliable channel, cleans up corpses after 1 minute, and speeds up client jitter recovery.

Open F10. One player hosts a room and the others join over a LAN or a shared virtual LAN. If discovery fails, enter the host's LAN IPv4 address and UDP port (default 24650). Set your seat, faction and colour, choose Ready, then let the host start the match. Team modes range from 2v2 to 5v5. Free-for-all supports 4, 6 or 8 seats, with vacant seats filled by AI. Eliminated hosts spectate until the remaining sides finish. Mixed-team AI keeps recruiting infantry and replaces missing supply trucks when it can afford them. Map choices include Eastern Front Village, Central City, Desert Towns, Villages, Countryside and Rivers.

Gameplay and controls

- Choose China in the F10 faction picker. Teams share a faction in team modes, while each free-for-all seat has its own. Press F9 to preview eight vehicles. Selecting one in battle shows its model designation above the battlefield (ZTZ-99A, Type 100, ZBL-08, PGZ-09, PLZ-05, DF-11, Z-10). In the Chinese edition the eight stock production entries are renamed to the Chinese designations on your client while you are on the Chinese side; Russian clients keep the stock names. The roster itself is the Russian one, minus the TOS-1A and the Grad rocket artillery. The PGZ-09 carries the stock Gepard twin autocannons. The ZBL-08 carries an external ATGM instead of its inherited 100 mm gun, and the Type 100 has four active protection charges. See the Unit data folder for game stats.
- F8 opens the solo trainer. It can set preparation time, tickets, supply, manpower, faction, unit cap and reinforcement controls. Its in-match tools are available in solo skirmishes and F10 matches with one human. The country picker offers Ukraine, Russia and China; China keeps the Russian equipment list and swaps in the Chinese models, so a solo skirmish can be played as China.
- F6 toggles weapon range rings for selected units. Press R and click the ground to order reverse movement. F7 retraces the vehicle's route in reverse.
- Ordered infantry reliably complete loading into stationary ground vehicles, landed helicopters, and hovering rope-pickup helicopters without timing out or stalling. Engineers can repair friendly vehicles and replace missing drivers by right-click or by standing near them.
- Right-clicking enemy infantry or vehicles uses 3D raycasts and projected hull bounds so attack orders no longer misfire as ground move orders.
- SAM launchers (KUB, 360 m) and SPAAGs (Gepard / PGZ-09, 240 m) can automatically intercept incoming enemy Scud / DF-11 tactical missiles in both solo and multiplayer matches.
- Bases, FOBs, and outposts enforce an outer no-build clearance ring when placing factories, barracks, helipads, and defensive structures so unit spawns and supply trucks do not jam.
- PLA vehicle models include realistic digital woodland armor camo, panel-line normal/roughness maps, gunmetal, weathered rubber/track textures, tinted optics, and a low-vis charcoal-olive stealth finish for the Z-10.
- Allied AI in mixed teams now reserves supply for armour, builds factories and radars for call-in tanks, fields combined arms (IFVs, tanks, AA, artillery), retreats damaged hulls, maintains standoff firing range, and avoids flag ping-ponging.
- F8 Solo Trainer adds Infinite Firepower (Unlimited Ammo) in the Battle tab, keeping magazines, rockets, shells, missiles, flares, and APS topped up with no jams.
- F10 LAN Lobby features a refreshed dark tactical UI with sectioned cards, color-coded readiness badges, and one-click local IPv4 copy for any LAN or virtual LAN tool (Radmin VPN, ZeroTier, Tailscale, Hamachi, UU, etc.).
- New 21:9 ultra-wide corridor map: Iron Corridor 21:9 (840x360 with 3 linear flags or 1188x508 with 5 linear flags), enclosed by north/south fortification walls and playable in Skirmish, F10 LAN Lobby, and Battlefield Sandbox.
- Battlefield Sandbox is now accessible from the main menu, Single Player page, and the Skirmish map picker.
- Performance - High is available in the graphics settings. It retains terrain and sun shadows while disabling vehicle ruts and small/medium craters, removing corpses after 1 minute, and reducing rocket and blast effect costs.

Troubleshooting

- If F8 is missing, open Troubleshooting and run Repair Mod Pack.bat. Installation Diagnostics.bat in the same folder writes %LOCALAPPDATA%\DefiladeMods\install-diagnostics.txt.
- For a frozen picture, close the game and run Launch Stable.bat from the top level; it uses the stable rendering thread for that launch. For Vulkan device loss or a black screen, open Troubleshooting and run Launch OpenGL.bat. Clear Renderer Fallback.bat clears the game's saved fallback flag and creates a backup. Restore Renderer Fallback.bat restores that backup.
- If the game still crashes, keep godot.log from %APPDATA%\Godot\app_userdata\Defilade\logs and note when it happened and which launch mode was used.

Free to share under LICENSE.txt. Commercial use requires the author's written permission.
Check the original authors' credit and redistribution terms for each third-party vehicle model before sharing this pack.

F10 match options

The host can enable per-seat limits for howitzers, rocket artillery and tactical missile vehicles. Defaults when enabled are 3, 2 and 1. Zero disables production in that category. Existing hulls, factory queues and radar call-ins count. The starting scout jeep option gives each human a controllable unarmed jeep without troop or crew seats. Allied AI aggression has Cautious, Standard and Aggressive settings.

Select a towed howitzer, self-propelled howitzer or Grad and click Fire smoke. Click a ground target or press Esc to cancel. Each smoke mission consumes up to three rounds and places concealment smoke. The PLZ-05 uses the self-propelled heavy artillery launcher. The host provides the authoritative Scud impact.

Open Battlefield Sandbox from the main menu to stage units, set routes, place defences, and repeat trials. It is an offline mode. The F10 Seats tab groups AI supply, allied AI aggression, and AI vehicle production settings. Regular supply trucks and pre-deployed units are retained.

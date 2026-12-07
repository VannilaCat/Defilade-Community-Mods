# Defilade China faction vehicle stats

Mod Pack v2.4.8 · LAN Lobby v0.21 · Windows Steam Demo v0.1.212, build 27136715.

Choose China in F10 to use the Russian production roster with Chinese vehicle models; the Chinese side does not offer the TOS-1A and the Grad rocket artillery. Press F9 to preview all eight models. While you are on the Chinese side, the eight stock production entries are renamed to the Chinese designations on your client only, and the label above the screen when you select one matches. Russian clients keep the stock entry names. The second column below lists the stock entry each model replaces. The PGZ-09 uses the SAM chassis with the Gepard's twin autocannons. The other models inherit their underlying units' weapons.

## Durability, movement and seats

| Model | Stock entry it replaces | Supply cost reference | Max HP | Forward or flight cap (m/s) | Reverse cap (m/s) | Ground crew slots | Cabin seats | Deck seats |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| ZTZ-99A (99A式主战坦克) | T-90 | 1,344 | 300 | 4.86 | 3.40 | 2 | 0 | 6 |
| Type 100 (百式坦克) | T-72 | 1,344 | 300 | 4.86 | 3.40 | 2 | 0 | 6 |
| ZBL-08 (08式步战车) | BMP | 842 | 300 | 5.28 | 3.70 | 2 | 10 | 6 |
| PGZ-09 (09式自行高炮) | KUB SAM | 285 | 240 | 5.28 | 3.70 | 2 | 0 | 0 |
| Mengshi 2017 | Kozak-5 | 410 | 210 | 7.44 | 4.10 | 2 | 8 | 0 |
| PLZ-05 (05式自行榴弹炮) | M119 howitzer | 405 | 426 | 5.04 | 2.50 | 2 | 0 | 0 |
| DF-11 (东风-11战术导弹) | SCUD | 1,500 | 150 | 5.16 | 2.30 | 1 | 0 | 0 |
| Z-10 (直-10武装直升机) | Mi-24 Hind (China production) | 1,552 | 375 | 24.00 | — | 0 | 12 | 0 |
| Z-10 (直-10武装直升机) | AH-64 Apache (alternate underlying unit) | 1,552 | 330 | 23.00 | — | 0 | 0 | 0 |

Supply costs refer to the corresponding stock purchase entries in the tested F10 match. T-90 uses the default tank entry, T-72 uses its separate template entry and Apache uses the shared attack helicopter entry. Road and terrain effects can change actual vehicle speed.

## Weapon range and starting ammunition

| Model | Weapon ranges (game metres) | Ammunition and notes |
| --- | --- | --- |
| ZTZ-99A | Main gun 131.25 vs infantry and 220 vs ground vehicles, coaxial MG 87.5 | 24 main gun shells |
| Type 100 | Main gun 131.25 vs infantry and 220 vs ground vehicles, coaxial MG 87.5 | 24 main gun shells |
| ZBL-08 | 30 mm cannon 120, external ATGM 202.5, coaxial MG 72.5 | Four ATGMs on spawn. The turret-mounted pod uses the stock reload and resupply rules |
| PGZ-09 | Guns 150 vs ground and 287.5 vs air, configured minimum 9 | 640 rounds shared, nominally 550 rpm per barrel. Automatic air and interception acquisition cap of 220 |
| Mengshi 2017 | Mounted MG 105 | Uses the Kozak-5 weapon station's belt and burst logic |
| PLZ-05 | Howitzer 520 | 14 shells on spawn. The stock base range is 260, and this F10 match applied a 520-metre range |
| DF-11 | Surface-to-surface missile 364 | 1 missile on spawn. Range read from the launcher in this F10 match |
| Z-10 (Hind) | Cannon 96, rockets 145 | 16 rockets |
| Z-10 (Apache) | Cannon 125, rockets 160, Hellfire 235 | 38 rockets and 8 Hellfires. Hellfire range comes from the stock weapon parameters |

Values were read from spawned vehicles, corresponding purchase entries, weapon range components and starting inventories in an F10 China match on Eastern Front Village. Direct-fire automatic acquisition is capped at 220 metres. Line of sight, terrain and target type affect firing. Stock game-mode multipliers can change indirect-fire ranges. All values describe the game.

The Type 100 carries four active protection charges per tank. It automatically spends a charge on an incoming enemy RPG or ATGM whose path crosses the hull within 18 game metres. Charges do not replenish.

# Target In Combat - TIC

A WoW Forever addon that shows whether a unit is in combat, on nameplates and on the target portrait. Rogues can turn on a Sap mode that tells at a glance who can be sapped, and how long their Sap has left.

Download on [CurseForge](https://www.curseforge.com/wow/addons/target-in-combat-can-i-sap-it).

Built for world PvP: an enemy out of combat can mount, drink, stealth or resurrect. An enemy in combat cannot.

## Screenshots

| | Nameplate | Target portrait |
|---|---|---|
| In combat | ![](docs/screenshots/combat-plate.png) | ![](docs/screenshots/combat-target.png) |
| Out of combat (optional Zzz) | ![](docs/screenshots/zzz-plate.png) | ![](docs/screenshots/zzz-target.png) |
| Sap ready: humanoid, in range, stealthed | ![](docs/screenshots/sap-ready-plate.png) | ![](docs/screenshots/sap-ready-target.png) |
| Sappable, but out of range | ![](docs/screenshots/sap-far-player-plate.png) | ![](docs/screenshots/sap-far-player-target.png) |
| Not sappable: beast | ![](docs/screenshots/sap-no-beast-plate.png) | ![](docs/screenshots/sap-no-beast-target.png) |
| Not sappable: player in cat form | ![](docs/screenshots/sap-no-druid-form-plate.png) | ![](docs/screenshots/sap-no-druid-form-target.png) |

Sap timer, seconds left on your Sap:

![](docs/screenshots/sap-timer-plate.png)

## Combat mode (every class)

| Icon | Meaning |
|---|---|
| Red crossed swords | In combat |
| Nothing | Out of combat |
| Zzz or grey swords (optional) | Out of combat, when "Out of combat icon" is set to one of them |

- On each nameplate: left of the bar (moved past the raid marker if there is one) or right of the level badge, your choice. Two offsets then move the icon anywhere around the nameplate. On friendly players shown as a name only, next to the name.
- On the ring of the target portrait. A slider moves it anywhere around the portrait.
- The nameplates and the target portrait each have their own icon size.
- Filters: enemy players (on by default), enemy NPCs, friendly units.
- The red swords can be switched off, for instance to keep only the Sap icons.

## Sap mode (rogues)

On hostile units out of combat, the combat icon becomes the Sap icon:

| Icon | Meaning |
|---|---|
| Colored | Sap lands right now: humanoid, in range, you are stealthed |
| Grey | Sappable, but out of range or you are not stealthed |
| Grey with a red X | Cannot be sapped: not humanoid, shapeshifted into a beast (druid cat, bear, travel and aquatic forms, Ghost Wolf) or immune (Divine Shield, Divine Protection, Blessing of Protection, Ice Block, Berserker Rage, Divine Intervention, invulnerability potion...) |
| With a yellow ? | Sappable as far as the game lets an addon see: a humanoid out of combat, in range or not. The game hides the unit's buffs there, so immunities were not checked. See Limits. |

A druid in Moonkin Form stays a humanoid: Sap lands, and the icon says so.

The red X and the icons with a ? can each be switched off, to keep only what you want to see.

The list of buffs that stop Sap comes from the game's own spell data (`tools/sap_blockers.py`), not from memory.

Once you have sapped a unit, its icon shows the time left on your Sap, as a clock sweep and in seconds, whether it is grey or colored. The time comes from the real debuff, so it is exact, and it disappears as soon as Sap breaks.

Range comes from the game's own Sap range check, so any range bonus is taken into account. There is no distance countdown on purpose: the game does not give the exact distance to an enemy, and an approximate number would mislead.

## Options

`/tic` opens the panel in Options > AddOns:

- Target portrait: show or not, show when targeting yourself, icon size, position around the portrait, corner rounding from 0% (square) to 100% (circle)
- Nameplates: show or not, icon size, side, horizontal and vertical offsets, corner rounding
- Unit filters
- Icons: red swords in combat on or off, and the out-of-combat icon: nothing, Zzz or grey swords
- Sap mode (rogues only), with the red X and the yellow ? each on or off
- Simulation: preview any look on your current target only (in or out of combat; not sappable, sappable, sapped with a looping timer, sappable with hidden buffs). Never saved, so it is off again after a /reload.

## Limits

WoW Forever runs on the modern client, which hides some data from addons:

- In a battleground match, and while **you** are in combat, the buffs of other units are hidden from addons. Combat, creature type, range and stealth stay readable, so Sap mode keeps working, but it can no longer check immunities: the Sap icon then carries a yellow ?. A buff the game never hides is still checked, and a beast form still gets its red X, since the creature type says it. With "Yellow ? when buffs are hidden" off, nothing is shown instead, as before 1.1.0. The Sap timer needs your debuff, which is hidden too: it comes back when the match ends.
- In dungeons and raids the creature type of NPCs is a secret value: addons cannot read it, compare it, or build a texture path from it (`SetTexture` refuses a secret string). Sap mode still shows the exact answer: `StatusBar:SetValue` accepts the secret type id, so status bars spanning one unit each paint the icon. The icon wears the grey "not sappable" look with its red X, two bars full from id 7 paint the live Sap look (and the ? when buffs are hidden) over it, and two bars full from id 8 paint the grey look and the X back. Only a humanoid (7) ends up looking sappable. Bars can paint but not erase: with the red X switched off, the types above the humanoid id (mechanical, critter, totem) keep their X there.
- Nameplates the game protects (some friendly plates in instances) cannot be decorated.

## Development

- `luacheck addon dev tests` to lint.
- `luajit tests\run.lua` loads the addon against a mock client, secret values included, and checks the options panel, the texts, the nameplate placement and, case by case, that what an icon shows is what is true.
- `python tools/sap_blockers.py` lists what stops Sap from the game's spell data, to review the list in `Rules.lua` after a game patch.
- API check: open the repo in VS Code with Ketho's [WoW API](https://marketplace.visualstudio.com/items?itemName=ketho.wow-api) extension, which adds the WoW annotations to the Lua language server (`.luarc.json` holds the project settings).
- `scripts\dev.ps1` (or `dev.cmd`) copies the addon into the game, marks its version `-dev` and adds the dev-only files of `dev\` (a trace of what the client hides, saved with the settings). A release never holds them. The AddOns path goes in a gitignored `scripts\dev.local.ps1` setting `$WowAddOnsPaths`.
- Pushing a tag `v<version>` releases: `.github/workflows/publish.yml` builds the zip, creates the GitHub release and uploads to CurseForge and Wago Addons. A plain push does not publish.

## License

GPL-3.0

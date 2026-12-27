# Target In Combat - TIC

**Is your target in combat? Can you Sap it?** One small icon on nameplates and on the target portrait tells you, for WoW Forever.

Built for world PvP: an enemy out of combat can mount, drink, stealth or resurrect. An enemy in combat cannot.

## For every class

- **Red crossed swords**: the unit is in combat.
- **Nothing**: out of combat. Or pick a **Zzz** or **grey swords** to see it explicitly.
- Shown on each nameplate, left of the bar (moved past the raid marker) or right of the level badge, and on the ring of the target portrait.
- Place it where you want: two offsets move the nameplate icon, a slider turns it around the target portrait, and each has its own size.
- Filters: enemy players (on by default), enemy NPCs, friendly units.
- The red swords can be switched off, for instance to keep only the Sap icons.

## For rogues: Sap mode

On hostile units out of combat, the icon becomes the Sap icon:

- **Colored**: Sap lands right now. Humanoid, in range, you are stealthed.
- **Grey**: sappable, but out of range or you are not stealthed.
- **Grey with a red X**: cannot be sapped. Not humanoid, shapeshifted into a beast (druid forms, Ghost Wolf) or immune (Divine Shield, Ice Block, Blessing of Protection, Berserker Rage...). The X can be switched off.
- **With a yellow ?**: in a battleground match, and while you are in combat, the game hides the buffs of other units from addons. TIC still knows the unit is a humanoid out of combat and whether it is in range, but it cannot check immunities, and the ? says so. It can be switched off too.
- **Sap timer**: once sapped, the icon shows the time left as a clock sweep and in seconds. Read from the real debuff, so it is exact, and it disappears the moment Sap breaks.

Range uses the game's own Sap range check, so range bonuses are included. No guessed distance countdown: the game does not give the exact distance to an enemy, and an approximate number would mislead.

Works in battlegrounds, with the yellow ? above. Works in dungeons too: the game hides the creature type of NPCs from addons there, but TIC still shows the red X exactly, without reading the hidden value.

## Screenshots

| | Nameplate | Target portrait |
|---|---|---|
| In combat | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/combat-plate.png) | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/combat-target.png) |
| Out of combat (optional Zzz) | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/zzz-plate.png) | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/zzz-target.png) |
| Sap ready: humanoid, in range, stealthed | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/sap-ready-plate.png) | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/sap-ready-target.png) |
| Sappable, but out of range | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/sap-far-player-plate.png) | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/sap-far-player-target.png) |
| Not sappable: beast | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/sap-no-beast-plate.png) | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/sap-no-beast-target.png) |
| Not sappable: player in cat form | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/sap-no-druid-form-plate.png) | ![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/sap-no-druid-form-target.png) |

Sap timer, seconds left on your Sap:

![](https://raw.githubusercontent.com/Mouchoir/Target-In-Combat/main/docs/screenshots/sap-timer-plate.png)

## Options

Type **/tic** (Options > AddOns):

- Target portrait: on/off, icon size, a slider to place the icon anywhere around the portrait, corner rounding from square to full circle
- Nameplates: on/off, icon size, side, horizontal and vertical offsets, corner rounding
- "Show when targeting yourself"
- Unit filters, red swords on/off, out-of-combat icon (nothing, Zzz or grey swords)
- Sap mode on/off, with the red X and the yellow ? each on/off
- **Simulation**: preview every look on your current target only, the Sap timer included, while you set things up

## Languages

English and French.

## Feedback

Bugs and ideas: [GitHub issues](https://github.com/Mouchoir/Target-In-Combat/issues).

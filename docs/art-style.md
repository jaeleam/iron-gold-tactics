# Iron & Gold Tactics: art style (Nov 27, 2026)

The spec for how the isometric party RPG looks. The look comes from Joe's paladin image and the first art round, which Joe approved on Nov 27. The images are in OpenArt (Personal Project, folder **Iron and Gold Tactics**); the picks are also in `art/concepts/` in this repo.

## The world
- **Everything is underground.** There's no sky, snow, sun or mountainside. Towns, streets, taverns, mines and dungeons are all inside caverns under the mountain. Where a sky would be, draw dark rock, stalactites and smoke.
- **All dwarves for now.** Other races come later.
- **Original setting:** Iron & Gold's own world. Nothing taken from D&D settings or other games beyond the SRD rules.

## Painting style (portraits, concepts, key art)
- **Painterly fantasy oil:** visible brushwork, soft edges in the backgrounds, crisp detail on faces, metal and runes.
- **Lighting:** a warm amber rim light on the figure against a dark, smoky background, with drifting embers.
- **Weight:** dwarves read broad, stocky and heavy. Big beards, big hands, thick armour.
- **No text, frames or logos** in generated art. The game's UI adds those.

## Light and colour
- **Warm light means life:** forges, braziers, hearths, lanterns, lava channels. Places where dwarves live are warm orange and amber.
- **Cold means danger or the deep:** dark blue-grey stone, cold shadow, and deep places lit dimly or not at all.
- **Glows carry meaning:**
  - Amber or orange runes: holy or forge power (the paladin's rune).
  - Blue rune-light: arcane magic (the mage).
  - Blue-green glowing fungus: the natural light of the caves.
  - Sickly green: goblins, corruption, something wrong deep down.
- Runes glow only when they carry magic. Plain carved runes are just stone or metal.
- **Contrast:** every scene has a warm, safe side and a cold, dark side. The party walks between them.

## Materials
- **Stone:** carved and dressed, with dwarven knotwork on arches, pillars and doorframes. Rough natural rock beyond the carving.
- **Timber:** heavy, dark and soot-stained; used for shoring, tables, beams.
- **Metal:** dark iron, battered steel, copper and brass trim. Work-worn, not shiny-new, except for heirloom pieces.
- **Cloth and leather:** wool cloaks, furs, leather aprons and straps.

## The party (colour and silhouette)
Each member has their own colour and shape, so you can tell them apart from above at a glance.

| Character | Silhouette | Colour |
|---|---|---|
| **Paladin** (Joe's) | huge, black fur mantle, warhammer on the shoulder | black and amber |
| **Warrior** | grey braided beard, round shield, axe | red |
| **Ranger** (a dwarf woman) | red braids, hood, crossbow | green |
| **Mage** (a runesmith) | white braided beard, robes, rune-forge staff | blue |

## Player-made character portraits (approved Nov 27)
- **One fixed template:** head-and-shoulders to chest, three-quarter view facing left, neutral expression, warm amber rim light, dark smoky background. Every player portrait uses it, so a custom dwarf matches the party.
- **What changes:** beard, hair, face (scars, tattoos, age, eye colour), armour and cloak colour. The test set (base, beard, hair and face, armour and colour) held the same painted style.
- **How it works in game:** the character creator offers painted options. A portrait is painted to match the player's choices in the same template. Still to settle: whether portraits are generated ahead (a library of combinations) or picked from presets and tinted.

## Enemies: goblins (approved Nov 27)
- **Cave goblins:** small and wiry, slightly shorter than a dwarf and much thinner. Grey-green mottled skin, big pale yellow eyes made for the dark, long notched ears with crude rings.
- **Dressed in scavenged dwarven gear:** scraps of leather, dented helms, stolen rune coins, plus bones and totems.
- **Lit by sickly green glow** and torches, from below.
- **Three types with distinct silhouettes:** spear raider (hunched, spear, broken shield), archer (hooded, crouched, short bow), shaman (old, bone staff with skull, green flame, feathered helm headdress). The shaman leads the band.
- Menacing, not gory.

## The isometric view
- **Camera:** high three-quarter view from above and behind, like a classic party RPG. Rotate and zoom.
- **Character size:** small on screen, around 100 pixels tall. Silhouette and colour matter more than face detail.
- **Readable floor:** clear walkable paths and open floor for turn-based movement. Props sit around the edges, not in the way.
- **Walls and roofs** between the camera and the party fade out.

## UI (Joe's pick, Nov 27: the classic layout, refined as Take A2)
- **Classic PC party RPG feel, not a mobile game:** dense, quiet and mouse-driven. No chunky rounded buttons, no glossy finish, no big glowing end-turn button.
- **One heavy panel across the full width of the bottom:** dark tooled leather and worn dark iron, dull brass rivets, fine engraved knotwork. Matte.
- **Inside the panel:** two rows of small flat square ability icons painted in a muted style; a small rectangular end-turn button; a compact, text-heavy combat log on the right in small serif type showing the rolls.
- **Party portraits in a column down the left edge:** tall, narrow, painted, thin iron frames, thin health bars, tiny status marks. The active character has a soft amber border.
- **Turn order:** a slim row of small round portraits along the top.
- **Restraint:** muted palette, little glow. Only the active character, the move grid (faint amber on the floor) and targets light up. The UI takes a small share of the screen; the scene gets the rest.
- **The pick is Take A2** (`art/concepts/ui/ui_pick_A2.png`): Take A's layout with a slimmer bottom panel, an evenly spaced icon grid with thin gold lines between ability groups, a small round crest showing the active character's face, and a row of spell-slot pips. `ui_A_classic.png` is the earlier version, kept for comparison.

## Reference images
- **Party portraits:** paladin, warrior, ranger, mage. These are the in-game party portraits, or close to it.
- **Player portrait test:** base dwarf, beard variant, hair and face variant, armour and colour variant.
- **Goblins:** raider portrait, shaman portrait, three-type lineup with a dwarf for scale.
- **UI:** Take A2 is the target. The first chunky, mobile-looking mock, the slim-hotbar Take B and the stone-lintel Take A3 are **not** the style.
- **Style frames:** these are targets for the 3D scenes, not game assets.
  - Tavern carved into stone: interiors, hearth light, crowd density.
  - Cavern town: the big underground space, levels, lava channel, fungus light.
  - Mine gate: the town's edge, the warm-to-cold change, goblin marks.
  - Goblin fight in the mine: combat readability, spell colours.
- The first street and mine-entrance frames were drawn outdoors with snow. They are **not** the style and aren't in the repo.

## Still to decide
- UI details: fonts, the icon set, inventory and character sheet screens, dialogue window.
- How player portraits are produced in game (generated library vs presets and tints).

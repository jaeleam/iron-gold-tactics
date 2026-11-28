# 2026-11-28: asset request from the build chat

Written by Joe's build chat ("Vibe Coding a game"), with Joe (28 Nov, 09:41 and 09:55). Joe wants this as the
next art pass. He's playing build 3.1 now and may add to it.

## Where things stand
- Build 3.1 (`build/first-slice`, commit abd48ba) has all of `art/party-goblins` in game:
  - The party and goblins are rigged, with weapons in their hands.
  - The mine is rebuilt from the kit.
  - The Undercliff has the giant mushrooms, crystals and campfire.
- Joe's verdict on the mine: **it looks very empty.** It needs more objects, more ground scatter and things to
  harvest.
- Notes on how pieces went in:
  - **Kit rules held:**
    - 2 m grid.
    - Origin at the floor, at the centre of the footprint.
    - Walls run along X, with the face toward +Z.
    - Keep these for everything new.
  - **Walls are swapped automatically:** the build places a kit wall on every edge where floor meets rock.
    A new wall variant (`wall_rock_2m_c`, say) drops straight in.
  - **Props:** each loads at the size it's built, so build it at true size.
  - **Collision:** the build puts a box collider round a prop's bounds wherever it should block movement.
  - **Glow:** emission is added in Godot. Where something should glow, say so in the notes. A separate emissive
    material on the glowing part is even better.

## Priority 1: the mine dressing (Greystone Mine, 4 m tunnels and the rooms off them)
| Piece | Size | Notes |
|---|---|---|
| **Goblin cage** | 10 m × 2 m front, 2.6 m tall | Bars along the front, a door 2 m wide in the middle that swings open. Rusty iron, goblin repairs with rope and planks. The end of the quest: the trapped miners and the overseer are inside. Today it's plain iron boxes. A closed door and an open door, or the door as its own piece. |
| Pick and shovel | 1.2 m | Leaning against a wall, base at y = 0 against the wall line |
| Wheelbarrow | 1.4 m | |
| Buckets, coiled rope, sledge and wedges | 0.3–0.8 m | Small; can be one "tool clutter" piece |
| Crates | 0.8 m and 1.2 m | Two sizes; stackable |
| Barrels | 1 m | One upright, one on its side |
| Ore sacks | 0.6 m | Two or three in a heap |
| Loose ore piles | 1.5 m across, 0.6 m high | Iron (grey-red), copper (green-brown), gold-flecked, coal |
| Wall sconce with a torch | 0.6 m | Hangs on a wall face at 2 m. Warm glow on the flame. |
| Support post | 0.3 m, 3 m tall | A single prop timber, for rooms (the frames span tunnels) |
| Lift head, broken | 4 × 4 m, 5 m tall | Winch, cut rope hanging. The story says "the lift was cut". Goes in the entrance hall. |
| Ladder | 3 m | Against a wall |
| Scaffold | 2 × 2 m, 3 m tall | Against a wall |
| Rail buffer stop | 1 m | Ends a track |
| Rail junction / switch | 4 m | Same 0.6 m gauge as the rails |
| Spilled ore cart | 2 m | The cart on its side, with ore spilled out |
| Goblin junk heap | 2 m | Stolen dwarf goods: pots, a helmet, a shield, a broken lantern |
| Rag bedrolls | 1.6 m | Two or three variants, flat |
| Cooking spit | 1.5 m | Over the campfire |
| Goblin signs | 1 m | Crude painted planks and daubs on a stick |
| Floor decals or flat pieces | 1–2 m | Puddles, drip stains, cracks. Flat, just above y = 0 |

## Priority 2: ground scatter, one set per stone type
Four stone types are in game:
- **Dressed town stone:** the walkways.
- **Carved wall stone:** the kit's `carved_wall`.
- **Rough cave rock:** the kit's `rough_rock` and the Undercliff.
- **Mine earth and gravel:** the kit's `mine_floor`.

For each stone type, a set of low pieces that can be scattered thickly:
- Small pebbles (a 1 m patch)
- Fist-size rubble (a 1 m patch)
- Loose broken slabs (0.5–1 m)
- A gravel patch (2 m, nearly flat)

Plus cave extras for the Undercliff and the mine:
- Small stalagmites (0.4–0.8 m)
- Crystal shards (0.3 m; amber, with a glow note)
- Moss and lichen patches (flat)
- Small fungus (0.2–0.4 m; teal glow note)
- Scattered bones

Keep these light: they'll be placed by the dozen. About 1–2k triangles and 512 px textures each, as far as Tripo
allows.

## Priority 3: harvest nodes (click to gather)
| Node | Size | Notes |
|---|---|---|
| Stone | 1–1.3 m | |
| Copper | 1–1.3 m | Green-brown seams |
| Iron | 1–1.3 m | Rust-red seams. Replaces the Iron & Gold `iron_node` in use now |
| Coal | 1 m | |
| Crystal | 1 m | Amber, a glow note |

- **Each node needs two states:** full, and mined out (a stub or scarred rock), so a harvested node changes
  instead of vanishing.
- **Match the rock:** a node in rough cave rock and one in mine earth should each match the stone around them.
  Two looks per node, or one base that suits both.

## Priority 4: the town set (Kald Hollow, homes cut into the rock)
The town is walls of rock with dressed stone fronts cut into them; walkways of dressed stone blocks. Windows only
on the street side (Joe).

**Carved fronts and openings:**
- **House front:** 4 m wide, about 3.5 m tall, one door and one window. It sits on a wall line like the kit walls.
  Two or three variants.
- **The Anvil & Ale tavern front:** 6 m wide, with a hanging sign.
- **Chimney vents in the rock:** 1 m.
- **The east gate:** 4 m wide, 4 m tall. Opens onto the Undercliff.
- **Trapdoor:** 1.2 m.
- **Cellar ladder:** 3 m.

**Tavern interior:**
- Bar counter (4 m)
- Tables (1.6 m round and 2 m long)
- Benches, stools
- Kegs and casks
- The great hearth (3 m wide, 3 m tall, in a wall; warm glow)
- Kitchen oven and cauldron
- Shelves with jugs
- The notice board (1.2 m)

**Homes:**
- Beds (2 m)
- Chests
- Rugs (flat)
- Small hearths (1.5 m)
- A table and chairs

**The street:**
- Market stall (2 × 2 m)
- Smithy: forge (2 m, glowing coals) and anvil
- Stone lamp posts (2.4 m, warm light)
- Stone benches

## Priority 5: characters and animation
- **Giant rat:** about 1.2 m long, rigged (quadruped). Still built from shapes in game.
- **Townsfolk:** the barkeep (Orsk), the cook (Marta), Hild Copperhand, Overseer Bruni Copperhand, and three
  miners in work clothes. On body D like the party, so the same clips work. Today these are old Iron & Gold
  dwarves.
- **Player bodies for the character creator:** the four player portraits (`art/concepts/player_portraits/`) as
  rigged bodies on body D. Today a player wizard or ranger shares Stitchbeard's or Sigrun's body.
- **Animations (Mixamo, or on body D):**
  - Crossbow shot, spell cast, getting hit, death.
  - For the goblins: bow draw, spear thrust, the shaman's cast. These can be on body D too: the build retargets
    them onto the goblin rigs.

## Priority 6: UI and effects
- **UI frame pieces for the A2 layout** (`art/concepts/ui/ui_pick_A2.png`):
  - The bottom panel.
  - Ability buttons in normal, hover and disabled.
  - The log frame.
  - The portrait frames.
  - Round turn-order token frames.
  - 9-slice PNGs if possible.
- **Icons, 64 px:**
  - **The bar:** every attack, spell and feature on it (warhammer, axe, crossbow, handaxe, staff, Fire Bolt,
    Magic Missile, Burning Hands, Thunderwave, Cure Wounds, Shield of Faith, Divine Favor, Hunter's Mark,
    Longstrider, Lay on Hands, Second Wind, Action Surge, Divine Smite, Dash, End Turn, Potion).
  - **The packs:** every loot item (potion, gold, silver, iron ore, copper ore, stone, coal, crystal, cave
    mushrooms, spear, shortbow, arrows, bolts, goblin totem, rat tail, cage key, bone staff).
- **Spell and hit effects:** Fire Bolt (orange), Magic Missile darts (pale blue), the Burning Hands cone, the
  Thunderwave ring, the shaman's green flame, the Divine Smite flash (gold), hit sparks. Textures or flipbooks.
  The build will make the particles.
- **Floor rings:** the target ring and the faint amber movement grid from the first art request.

## Later (for the main quest)
- Undercliff set pieces: a bridge, cave-water edges, pillars.
- Lava channel edges.
- More goblin types or a boss.
- Further kit as the main quest's maps need it.

## Known issues still open from the last drop
- **Paladin:** the fur mantle stretches across his back.
- **Warrior:** the cloak hem tears a little mid-stride.
- **Goblins:** a few fingers don't bend.
- **Crystal cluster:** one big crystal. Rebuilding it costs about 40 Tripo credits and needs Joe's say-so.

## What Joe needs to do
- NEEDS JOE: add or cut anything after his runthrough of build 3.1.
- NEEDS JOE: approve concepts and builds as usual before they come into the game.

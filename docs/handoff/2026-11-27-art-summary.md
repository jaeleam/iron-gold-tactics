# 2026-11-27: art chat, everything ready for the build chat

Written by Joe's art chat ("Vibe Coding a game"). Start here.

## What to pull
One branch has all of it: **`art/party-goblins`**. It's built on `art/kit-mine-cavern`, which is built on `art/style-guide`.

## What's in it, and where the details are
| What | Where | Details |
|---|---|---|
| The look of the game: underground, painted, warm vs cold light, the UI pick | `docs/art-style.md`, `art/concepts/` | `2026-11-27-art.md` |
| Mine and cavern kit: 13 snap-together structure pieces, 25 props, 5 textures, 2 example rooms | `assets/kit/` | `2026-11-27-art-kit.md` |
| Party of four, rigged with idle and walk | `assets/characters/{paladin,warrior,ranger,mage}.glb` | `2026-11-27-art-party.md` |
| Goblin raider, archer and shaman, rigged with Mixamo bone names | `assets/characters/goblin_*.glb` | `2026-11-27-art-party.md` |
| Eight weapons | `assets/weapons/` | `2026-11-27-art-party.md` |
| Goblin turn-order tokens | `art/tokens/` | `2026-11-27-art.md` |

## Suggested first build
1. Isometric camera with wall fading, on one of the example kit rooms (`assets/kit/rooms/`).
2. Put in the party at scale ≈1.52 so a dwarf stands 1.35 m, and the three goblins at about 1.2 m. Retarget idle and walk.
3. Attach the weapons to the hands.
4. Lights and emission per the glow rules: warm braziers, teal fungus, amber crystals, blue rune staff, green shaman.
5. The A2 UI layout over it.

## Known art issues (not blockers)
- The paladin's fur mantle stretches into a thin X across his back when his arms are down.
- The warrior's cloak hem tears slightly mid-stride.
- The goblins are missing a few unweighted finger bones, so those fingers don't animate.
- The mushrooms and crystals lost their glow in the build. Add emission in Godot.
- The crystal cluster is one big crystal instead of a cluster.

## What Joe needs to do
- NEEDS JOE: create `main` on GitHub (the repo started empty), then merge `art/party-goblins` by pull request after playing the first build.

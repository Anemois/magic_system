# Look

The owner wants the magic itself to look legendary, with sparks that come off it, and nothing in the way: no weather in the air, no smoke before an explosion, no more data on the screen.

## Principles

1. The spell is the star. Every kind is known by its outline alone: a burning sun, a star of crystal, a knot of lightning, a blue pearl.
2. Power is denser motion, more strands, more sparks and more light on the hall. It is not a bigger ball (`SpellPainter.power_of`: one Gather 0.2, three 0.5, six 0.8).
3. Timing makes an explosion: 0.045 s inwards and dark, a white instant, a shell you can see, then sparks with gravity.
4. Whoever you fight stays in view. The near side of a shell is gone in about 0.1 s, its far side stays behind them. Everything shrinks close to the eye.
5. White only at the hottest spot. Four tones for each kind and no more: `HEART`, `BRIGHT`, `BODY`, `DEEP` in `magic.gdshaderinc`. Change colours there and nowhere else (`Fx.GLOW` has the matching lights).
6. Nothing is simulated by the processor. The shaders work out where a spark is from the time and its luck.

## Where things are

- `game/spell_painter.gd` draws what exists now, one MultiMesh for each layer. A spell is: heart (`core`, for ice `star` with `frost_star.gdshader`), `corona` (flames, cold light, halo), `strand` (what lives round it), `ember` (sparks it flings off), `trail` (its tail). Other shapes: `beam`, `funnel` (`whirl.gdshader`), `wave`, `veil`, `crystal` (walls, teeth), `spirit`, `shell`, `pane` (the shield), `ground`.
- `fx/fx.gd` draws what happens and is over, each a whole mesh from a fixed pool: `flash`, `burst` (fire, water, the bubble round lightning), `nova` (lightning), `shards` (ice), `ring`, `spray` (every shower of sparks; `pull_in` is the same mesh inwards), `fork`, `spikes`, `plume`. `later()` does something a moment from now.
- `fx/floor_memory.gd` and `scars.gdshaderinc`: what stays on the floor.
- `fx/air_glow.gd` and `air_glow.gdshaderinc`: where mana is. Blue light comes out of the floor, up the columns and onto hands and robes, stone is grey and dead where it is used up, and a ring of light runs to whoever gathers. Clearly blue means that a Gather gets its full share. There is nothing about it on the screen.
- `game/light_director.gd`: a fixed number of lights for whatever needs one most.
- In `game/main.gd`: `_show*`, `_paint*`, `_push_air`, `_update_screen`, `_update_edges`, `_edge`.

`corona`, `ember`, `trail` and `beam` do not get a place but numbers in the columns of their transform; the top of each shader says which. They write `POSITION` themselves.

## How each kind is built

| | Held and flying | Going off |
|---|---|---|
| Fire | churning ball, flames in front of its rim, loops like a sun | shell that folds, tears and cools to red. From power `Fx.GREAT` (8) on: half as large again, a fountain of sparks, more light |
| Ice | star of 14 needles with light inside, slivers and thin rays round it | great crystals jump out, stand 0.34 s (`STANDS`), shatter. Those that point at you stay short |
| Charge | small white knot, filaments that snap 13 to 18 times a second | nova that strikes three times, strikes from the ceiling |
| Raw | pearl, slow ribbons | bubble |
| Plasma, storm, water, steam | the same layers with other numbers | fire with arcs, nova, crown of water, a few thin wisps |

The tail follows three points that lag `TAIL_LAG` behind each other, so it bends with the path. It runs on for 0.22 s when its spell is gone, into the explosion.

Numbers that must agree: `PULL` (0.045) in `fx.gd`, `flash`, `burst`, `nova`, `shards` and `shockwave`; `STANDS` in `fx.gd` and `shards`.

The ink picture of a great hit shows for 1/30 s, in the colour of its magic, only within 17 m and only with the option "flashes". `flash` has `soft` for the same option.

## How to look at it

- `tools/lab.sh name 1280x720 10 9 --held=GK,GGGGGGK` puts spells next to each other. Also `--fly=`, `--blast=state:power:radius`, `--show=`, `--cam=`, `--print=1` for draw calls. See the top of `tests/look_lab.gd`. Use it first, it is much faster than a scene.
- `tools/shoot.sh` with `--scene=power`, `duel`, `shields` or `states` for the real view. Judge explosions at 30 frames a second.
- Draw calls in the lab's heaviest mix: 88, before this 81. Times on the processor did not differ beyond noise. Nobody has measured the new look on a GTX 1650 yet: F1 and the "stats" option show it.

## Tried and rejected

- Smoke and mist in blasts, puffs along a tail, snow and embers in the air: they hide the fight.
- Long loose needles round the hands: now sparks in the hands are small and die close by.
- Lightning beams as a tube (blunt), or with strips that turn by their own jags (white smears when seen from behind). Strips of whole strokes turn by the way of the beam.
- Marks of things that circle you, and their lights at full strength: the floor round you was one white scribble.
- An ice blast as a bubble: pale.
- `skip_vertex_transform` with MultiMesh data: not needed, write `POSITION`.

## Open

- The tornado fills the view for a moment when it starts at your hands. That is where the rules put it.
- Steam and storm have had the least care.
- The bright upright streak on the floor under a light is in `floor.gdshader` and is strong under a blast.

## Hands

`mage.gd` sets the whole basis of a glove every frame. Setting only `rotation` on something mirrored turns it back to front, which is how the left hand pointed at its own mage for weeks. Palms face each other round a spell (`PALMS_IN`), and down when the hands are empty. Effects of words start where the spell is seen (`hand_pos()` plus `_hands_in_view()`), not where the rules have it.

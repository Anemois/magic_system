# Magic Duel

A spell is a sentence. You say words with your right hand, walk with your left, and every word changes the spell you are holding. No spell is written into the game: the words follow laws, and the laws decide what happens.

Made with Godot 4.8. To open it: Godot > Import > choose `project.godot` > press F5.

## Controls

| Key | Does |
|---|---|
| W A S D | Walk |
| Shift | Dash (adds some heat) |
| Q / E | Lock on to the next target left or right |
| R | Lock-on off or on. Off, the mouse aims |
| 24 keys on the right | The words. The tiles on screen sit where the keys do |
| Space | Let the spell go. With empty hands, send off what circles you |
| Tab | Spellbook: every word, its law, and your keys. Click a word and press a key to move it |
| 1 to 5 | Play a saved spell |
| Ctrl + 1 to 5 | Save your last cast there, with its timing |
| F1, F2, F3, F4 | Quality, impact flashes, speed numbers, guides |
| F11 / Esc | Full screen / quit |

```
6 Pierce   7 Sense    8 Delay    9 Drink   0 Orbit   - Root
Y Echo     U Split    I Spin     O Widen   P Pull    [ Seek
H Chill    J Gather   K Kindle   L Shell   ; Push    ' Lift
B Brace    N Freeze   M Charge   , Fuse    . Slow    / Haste
```

A dimmed tile means "too soon": pressing it now would burst the spell.

## Some first sentences

| Words | Spell |
|---|---|
| Gather Kindle Shell Push | Fireball |
| Gather Gather Kindle Fuse Spin Push | Fire tornado |
| Gather Gather Charge Shell Push | Ball lightning |
| Gather Gather Freeze Shell Shell Push | Ice ball |
| Gather Gather Kindle Shell Brace Lift Push Split Split | Meteors |
| Gather Gather Kindle Root Spin Shell Shell Push | A tornado in a bottle |
| Gather Freeze Shell Gather Kindle Shell Shell Push | Fire and ice in one ball |

## Holding long spells

Your hands steady a spell, so things age at a quarter of their speed while you hold them. On top of that:

- **Chill** cools you and lets pressure out of shells. A chill about every 0.8 s holds a fireball for as long as you like.
- **Brace** raises the heat limit and thickens the outer shell.
- **Fuse** turns many flames into one, which burns no faster than a small one.
- **Slow** slows everything about the spell. **Haste** undoes it before you let go.
- **Spin** makes loose magic hold itself together. **Pierce** stops pressure from building.
- Standing still cools you faster than walking.

## Where things are

| Folder | What is in it |
|---|---|
| `rules/` | The laws of magic, with no graphics. `words.gd` has names, heat and texts. `spell_sim.gd` has the laws, with the numbers at the top |
| `game/` | Mage, player, dummies, hall, camera, lights, and `main.gd`, which connects everything. `hall_plan.gd` has the measurements of the room |
| `fx/` | `fx.gd` makes every effect |
| `shaders/` | Cartoon light, ink lines, spells, particles |
| `ui/` | Word tiles, heat ribbon, spellbook |
| `audio/` | Sounds, all made by `tools/build_sounds.py` |
| `tools/` | Scripts that build the models and scenes. Running them overwrites edits to `game/art` and the `.tscn` files they create |
| `tests/` | Automatic checks and spell tools |

### Adding a word

1. Add it to the lists in `rules/words.gd`: name, letter, heat, colour, text, key.
2. In `SpellSim._apply()`, let it change a property of the things in the hand.
3. If the property is new, add it to `SpellBody` and give it a law in `spell_sim.gd`.

Words should change properties and never check for certain spells. That is what lets players combine them in ways nobody planned.

## Keeping it fast

- `spell_painter.gd` draws all spells with six draw calls, however many there are.
- `fx.gd` keeps every particle in three shared systems with a fixed size. When much is going on, each blast gets fewer particles.
- At most 32 things fit in the hands and 72 in the air. The thinnest fade first. Pieces under 0.25 mana cannot be split.
- `light_director.gd` allows 7 spell lights at once. Only 0, 1 or 2 of them cast shadows, depending on quality.
- `spring.gd` moves the camera, hands and dummies in small steps, so a slow frame cannot throw them around.
- The hall is cut into four slices, so only the parts in view are drawn.
- Resolution scale (`quality.gd`) is the strongest setting on a weak graphics card.

## Checks and tools

```
godot --headless -s tests/test_rules.gd                     every word and law
godot --headless -s tests/test_game.gd                      the real game, with key presses
godot --headless -s tests/try_spells.gd -- GKSP GGKUOP      what a written spell does
godot --headless -s tests/random_spells.gd -- 3000          casts random spells and lists the oddest
```

Spells are written with one letter per word: G Gather, K Kindle, F Freeze, Z Charge, C Chill, B Brace, U Fuse, W Slow, H Haste, S Shell, J Pierce, N Sense, D Delay, T Drink, P Push, L Lift, O Spin, E Seek, R Root, Q Orbit, V Pull, X Split, Y Echo, I Widen.

## Licences

Fonts: Grenze and Grenze Gotisch, SIL Open Font License (see `fonts/`). Everything else was made for this project.

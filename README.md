# Magic Duel

A spell is a sentence. You say words with your left hand, walk and aim with your right, and every word changes the spell you are holding. No spell is written into the game: the words follow laws, and the laws decide what happens.

Made with Godot 4.8. To open it: Godot > Import > choose `project.godot` > press F5.

## Controls

The right hand walks and aims, the left hand casts.

| Mouse | Does |
|---|---|
| Right click, or hold | Walk there |
| Hold left click | The camera comes down behind you to aim |
| Let go of left click | Shoot, and the camera goes back up |
| Right click while aiming | Call the shot off and keep the spell |
| Hold middle click | Turn the high camera |
| Wheel | Camera higher or lower |

While you aim you keep walking to the last spot you clicked, only slower. With empty hands, aiming and shooting sends off what circles you.

| Key | Does |
|---|---|
| 24 keys on the left | The words. The tiles on screen sit where the keys do |
| Space | Dash to the pointer (adds some heat) |
| Tab | Spellbook: every word and its law, and your notes on the reactions you have seen |
| F5 to F9 | Say a saved spell. The shot is yours |
| Ctrl + F5 to F9 | Save your last cast there, with its timing |
| - and = | Slower or faster aiming |
| Esc | Settings, and the way out |
| F1, F2, F3, F4, F11 | Quality, impact flashes, speed numbers, heat guide, full screen |

```
1 Haste   2 Pull     3 Widen    4 Echo     5 Delay      6 Pierce
Q Lift    W Brace    E Chill    R Spin     T Seek       Y Orbit
A Push    S Shell    D Kindle   F Gather   G Split      H Drink
Z Slow    X Freeze   C Charge   V Fuse     B Root       N Sense
```

The last column is a stretch for the hand, so those four are meant for the lab. A duel will use the other 20.

A dimmed tile means "too soon": pressing it now would burst the spell.

### Settings

Esc opens them. The page stays on one side, so you can see what a camera setting does while you change it.

- **Mouse**: aiming speed, view turning speed, reversed up and down, swapped buttons.
- **Camera**: aim from behind the shoulder, in first person, or stay up high. A quick click can come down first or shoot from up high, and then holding brings the camera down after a delay you choose. Also fields of view, height, speeds, shoulder and shake.
- **Sound**: volume (starts at 50%), spells, and the hall.
- **Picture**: quality, window, monitor sync, frame limit, flashes, guides.
- **Keys**: put any word or action on any key or side mouse button. There are ready layouts for the left and the right hand.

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

## When things meet

Magic comes in eight states: raw mana, fire, ice, lightning, steam, water, plasma and storm. When two kinds touch, in your hands, inside a shell or in the hall, they react. Targets get wet, frozen and set alight, and pools stay on the floor, so one spell can prepare the next. Soaking someone first makes lightning on them more than twice as strong.

The rules for this are in `rules/reactions.gd`. Your spellbook only lists what you have seen yourself.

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
| `rules/` | The laws of magic, with no graphics. `words.gd` has names, heat and texts. `reactions.gd` has what happens when two kinds meet. `spell_sim.gd` has the laws, with the numbers at the top |
| `game/` | Mage, player (mouse, walking, aiming), dummies, hall, camera, lights, and `main.gd`, which connects everything. `settings.gd` is the list of all options: a new option is one line there and one in `main.gd`. `hall_plan.gd` has the measurements of the room |
| `fx/` | `fx.gd` makes every effect |
| `shaders/` | Cartoon light, ink lines, spells, particles |
| `ui/` | Word tiles, heat ribbon, spellbook, settings page |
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
- From up high, the roof, the gallery and the columns in front of you move out of the way in the vertex shader (`toon.gdshader`), which costs almost nothing.
- `spring.gd` moves the camera, hands and dummies in small steps, so a slow frame cannot throw them around.
- The hall is cut into four slices, so only the parts in view are drawn.
- Resolution scale (`quality.gd`) is the strongest setting on a weak graphics card.

## Checks and tools

```
godot --headless -s tests/test_rules.gd                     every word and law
godot --headless -s tests/test_reactions.gd                 every reaction
godot --headless -s tests/test_game.gd                      the real game, with mouse and key events
godot --headless -s tests/try_spells.gd -- GKSP GGKUOP      what a written spell does
godot --headless -s tests/random_spells.gd -- 3000          casts random spells and lists the oddest
```

`-- --set=aim_view:1,volume:0.2` after the usual command starts the game with those settings.

Spells are written with one letter per word: G Gather, K Kindle, F Freeze, Z Charge, C Chill, B Brace, U Fuse, W Slow, H Haste, S Shell, J Pierce, N Sense, D Delay, T Drink, P Push, L Lift, O Spin, E Seek, R Root, Q Orbit, V Pull, X Split, Y Echo, I Widen.

## Licences

Fonts: Grenze and Grenze Gotisch, SIL Open Font License (see `fonts/`). Everything else was made for this project.

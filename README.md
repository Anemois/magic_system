# Magic Duel

A spell is a sentence. You say words with your left hand, walk and aim with your right, and every word changes the spell you are holding. There are twelve words, and each does one small, plain thing. Everything strong is a combination: nobody wrote "spirit" or "tornado" into the game, they follow from the words and the laws.

Made with Godot 4.8. To open it: Godot > Import > choose `project.godot` > press F5.

The first page lets you choose: a duel against an Apprentice, an Adept or a Master, the practice hall, or the practice hall with a trainer who throws spells at you so that you can learn to use a shield.

## Controls

The left hand casts, the right hand does the rest. There are two ways to play. Switch on the first page or under Esc > Camera.

**First person, draw to walk**

| Mouse | Does |
|---|---|
| Move | Look round |
| Left click | Shoot |
| Hold right click | Draw an arrow from the middle of the screen. You walk that way, faster with a longer arrow |
| Let go | The arrow stays and you keep walking, while the mouse looks round again. The way stays the same in the hall, so the arrow turns on the screen as you turn |
| Right click alone | Stop |

**High camera, click to walk**

| Mouse | Does |
|---|---|
| Right click, or hold | Walk there |
| Hold left click | The camera comes down behind you to aim. Letting go shoots |
| Right click while aiming | Call the shot off and keep the spell |
| Hold middle click | Turn the camera |
| Wheel | Camera higher or lower |

| Key | Does |
|---|---|
| 12 keys on the left | The words. The tiles on screen sit where the keys do |
| Space | Dash. You have two, and one comes back every 3.2 seconds, so keep one for the spell that matters. A dash adds heat (more with full hands), ends your beam, and shakes off spells that hunt you |
| Tab | Spellbook: every word, your notebook of reactions, and the laws |
| F10 | Lab view, then slow motion, then off (practice only) |
| ` | Make a word: press it, say some words, press it again (practice only) |
| 1 to 6, F5 to F9 and any other free key | Your own words (practice only) |
| - and = | Slower or faster aiming |
| Esc | Settings. In a duel this also stops the clock |
| F1, F2, F3, F4, F11 | Quality, impact flashes, speed numbers, heat guide, full screen |

```
Q Pierce   W Split    E Chill    R Spin
 A Push     S Shell    D Kindle   F Gather
  Z Root     X Freeze   C Charge   V Pull
```

A dimmed tile means "too soon": pressing it now would burst the spell.

### Settings

Esc opens them. The page stays on one side, so you can see what a camera setting does while you change it.

- **Mouse**: aiming speed, how long an arrow is for full speed, reversed up and down, swapped buttons.
- **Camera**: how you play. For the high camera: aim from behind the shoulder, in first person, or stay up high. A quick click can come down first or shoot from up high, and then holding brings the camera down after a delay you choose. Also fields of view, height, speeds, shoulder and shake.
- **Sound**: volume (starts at 50%), spells, and the hall.
- **Picture**: quality, window, monitor sync, frame limit, flashes, guides.
- **Keys**: put any basic word or action on any key or side mouse button. There are ready layouts for the left and the right hand.

## Duels

- First to two rounds. Health is 25, a plain fireball takes about 5.
- **Mana is in the air.** Each Gather takes it from where you stand, so the air there runs thin and you have to move. It is richest over the star in the floor. The floor glows and sparks drift where there is mana, and the bar at the bottom shows how much is left where you are. What a spell uses goes back into the air where it ends.
- The opponent has the same words, heat, laws and air as you, and its words appear over its head so you can see what is coming. A stronger one is quicker, aims better, and dodges and shields more often. A Master also takes notes: a spell of yours that hurt it can come back at you.
- **Full hands are heavy.** With more than three Gathers in your hands they cool slower and you walk slower, the more the worse. A hit shakes them, and a big spell can burst from it. So a huge spell is a risk that needs cover, and a mage who stands there gathering is the one to hit now.
- You can be burning (slower to cool your hands), frozen (you cannot walk), soaked (lightning hurts more), pushed and thrown.

### The shield

There is one way to stop a spell that is already on its way. With empty hands, Shell raises a shield where you look. It has its own health, and what it cannot hold comes through.

**Every Pull makes it half as big, twice as strong, and gone twice as fast.**

| Say | Size | Holds | Lasts |
|---|---|---|---|
| Shell | 1.00 m | 6 harm | 4.6 s |
| Shell Pull | 0.71 m | 12 | 2.3 s |
| Shell Pull Pull | 0.50 m | 24 | 1.1 s |
| Shell Pull Pull Pull | 0.35 m | 48 | 0.6 s |

- It weakens from the first moment, so a small one has to go up just before the spell arrives, and in the right place.
- Your hands must be empty. If you are holding a spell, shoot it first, or dash.
- A ring closes on a spell that flies at you and shuts when it arrives. Gold: your hands are free. Blue: the shield holds. Red: it will break. The marks above it are the Pulls it would take.
- Shell again mends it, for the heat of another word. Gather takes it down. Your hands cool at half speed behind it.
- It covers one side only. Tornadoes and pools are all round you, hunting spells and spirits come from the side, and a burst beside you goes past the edge.

Two spells that meet in the air clash, and the one with the thicker shell goes on. A tornado carries off spells that are lighter than itself, and pays for each of them.

## Twelve words

| Word | Does |
|---|---|
| Gather | Takes 4 mana from the air where you stand. After a Shell it starts a new layer |
| Kindle, Freeze, Charge | Heat, cold and water, charge: for everything loose |
| Chill | Cools your hand |
| Shell | A wall round everything you hold. Twice is thicker. With empty hands it is a shield |
| Pierce | A hole |
| Split | Two halves |
| Push | Throws it. After Root it grows out of the ground instead |
| Pull | Draws things together, and so to you if you do not throw it |
| Spin | Turns it |
| Root | Holds it to the ground |

What they make together is not listed in the code either. Each line is a plain consequence of the words in it:

| Words | Become | Because |
|---|---|---|
| Push, loose | A wave | Nothing holds it together, so it spreads |
| Pierce, loose | A beam | It streams out of the hole and follows your aim. What fits through the hole each second is always the same, so more mana makes it last longer, not hit harder. It runs through your hands: your next word ends it, and so does a dash or a hard hit |
| Spin, loose | A whirlwind | |
| Root, loose | A pool, and with Push a wall | It cannot fly, so it grows. Ice is solid |
| Pull and Push | A hunter | It bends towards others, and they towards it |
| Pull, not thrown | A companion | It is drawn to whoever holds it: you |
| Pull and Spin, not thrown | Orbs that circle you | Charge zaps whoever comes near, or strikes where you aim when you shoot with empty hands |
| Shell, Pierce, Pull | A spirit | It leaks through its hole, and its pull turns the leak towards whoever comes near. Not thrown, it stays beside you |
| and then Root | A spirit that stays here | It guards the place where you let it go. With a Push after the Root it stands where you look, up to 6 metres away |
| and then Push | A spirit that goes away | It finds somebody, wherever they are, and circles them. Away from you it is slower and lives shorter |
| Shell, Root | A trap | It opens when someone is close |

Every one of them has a price. Pull makes a spell hunt, and also makes it react faster, press harder on its shell and burst smaller: a big hunting fireball cracks after six metres unless it has two walls. A spirit needs three words more than a fireball and does about as much harm, only slowly and without your aim. Several spirits share your one will, so each of them acts less often. They can be shot down.

### Layers

A Gather after a Shell starts something new. What you finished waits beside it, and when you let go it goes inside the new thing, if that turns, pulls or is rooted.

| Words | Spell |
|---|---|
| Gather Kindle Shell Push | Fireball |
| Gather Gather Kindle Pierce Push Push | Fire beam |
| Gather Gather Kindle Shell Pierce Pull | Fire spirit |
| Gather Gather Charge Shell Pierce Pull Push | A lightning spirit that goes after somebody |
| Gather Gather Freeze Shell Pierce Pull Root Push | An ice spirit that guards a place |
| Gather Gather Charge Pull Spin Split | Two spark orbs |
| Gather Gather Freeze Kindle Push | Tidal wave |
| Gather Gather Freeze Root Push | Ice wall |
| Gather Gather Kindle Spin Push | Fire tornado |
| Gather Kindle Shell Split, Gather Gather Kindle Spin Push | A tornado that throws fireballs |
| Gather Gather Charge Pull Spin Split, Gather Gather Freeze Spin Push | A blizzard with sparks round it |
| Gather Kindle Shell Gather Freeze Shell Push | Fire in ice, in one ball |

## Words of your own

In the practice hall you can make words out of words:

1. Press ` , say some words, and press ` again. Give it a name and a key.
2. That key now says all of it, in your rhythm, and waits when your hands are too hot.
3. Use it inside bigger ones. A word can hold words that hold words, six deep.

What you press while a word is still being said waits for its turn, so Gather Gather Kindle and then Wake works as fast as you can press it. You can also build and change words with the mouse: Tab, then My words. The page shows which keys you would press in a duel and how fast it can be said at best.

**In a duel these keys do nothing.** There you say every basic word yourself. So the hall is for finding out what is possible, and the duel for being able to do it.

You start with a few examples: Orbit (Pull Spin), Wake (Shell Pierce Pull), and five spells on F5 to F9.

## The laws

There is no list of reactions, in the game or in the code. Everything loose carries mana, heat, water, steam and charge, and the laws move them about while things touch:

1. Heat flows from hot to cold, slowly through a shell.
2. Hot water swells into steam. Cold steam falls back to water.
3. Hot, dry mana burns, and that makes more heat.
4. Charge jumps when the gap is big enough. Water helps it, ice stops it, and a flame lets it leak away.
5. Heat, steam and charge press on a shell until it breaks.
6. A pull bends time: what it holds runs faster, what is near it slower.
7. A shield is as strong as it is small: half the size is twice the strength, for half the time.

Fire, ice, plasma and the rest are only names for how those amounts look. Targets follow the same laws: wet and cold is frozen, hot and dry is burning. So do your hands: holding something cold cools them, so you can speak faster, and holding fire keeps them hot.

Put one thing in a shell and wrap another round it, and you have a heart and a coat that work on each other:

| Heart | Coat | What happens |
|---|---|---|
| Gather Gather Kindle Shell | Gather Freeze Shell | Bursts after 5.9 s |
| the same | Gather Freeze Freeze Shell | Bursts after 10.4 s |
| the same | Gather Freeze Freeze Freeze Shell | The fire goes out |

Pull sets the pace of the whole thing.

### What it does to the hall

The hall feels strong magic, in your hands or in the air. Ice brings snow through the whole room, frost over the floor and up the columns, and spikes where it strikes. Fire leaves glowing cracks and fills the air with embers. Charge jumps to the columns, crawls through the seams of the floor, and calls lightning from the ceiling. The lanterns sink while somebody holds a great spell, stones leave the ground round their feet, and the rings above the star turn faster. None of this changes the rules, so what you see is always decoration for what is really there.

### The lab

F10 shows the amounts in every layer, how close each shell is to breaking, and what happened when. F10 again runs everything at a quarter of its speed, a third time closes it.

### Your notebook

A reaction the game has not seen from you before goes into the spellbook by itself. You can name it, cast it again, make it a word of your own, or copy the recipe as one line for a friend:

`Cinder Egg [GGKSGFFSP 50 40 36 36 50 36 36 36 90]`

## Holding long spells

Your hands steady a spell, so things age at a quarter of their speed while you hold them. On top of that:

- **Chill** cools you and takes heat out of the outer layer. A chill about every 0.8 s holds a fireball for as long as you like.
- **Shell** twice makes a thicker wall.
- Gathers one after another flow into one big thing, which leaks no faster than a small one. **Pull** does that for things that differ.
- **Spin** makes loose magic hold itself together. **Pierce** stops pressure from building.
- Standing still cools you faster than walking.

## Where things are

| Folder | What is in it |
|---|---|
| `rules/` | The laws of magic, with no graphics. `words.gd` has names, heat and texts. `laws.gd` has what matter does, `forms.gd` what the mixes of words do once they are let go, `shield.gd` the shield, `counter.gd` spells that meet in the air, `air.gd` the mana in the room. `spell_sim.gd` has casting, flying and hitting |
| `game/` | Mage, player (mouse, walking, aiming), `spellbook.gd` (keys, your own words, finds), `word_player.gd` (says and records your own words), the opponent (`rival.gd`), rounds (`duel.gd`), the trainer, dummies, hall, camera, lights, and `main.gd`, which connects everything. `settings.gd` is the list of all options: a new option is one line there and one in `main.gd`. `hall_plan.gd` has the measurements of the room |
| `fx/` | `fx.gd` makes every effect. `storm.gd` is the weather that strong magic makes in the hall, `floor_memory.gd` what it leaves on the floor |
| `shaders/` | Cartoon light, ink lines, spells, particles |
| `ui/` | First page, word tiles, health, heat ribbon, spellbook, lab, settings page |
| `audio/` | Sounds, all made by `tools/build_sounds.py` |
| `tools/` | Scripts that build the models and scenes. Running them overwrites edits to `game/art` and the `.tscn` files they create |
| `tests/` | Automatic checks and spell tools |

### Before adding a word

Ask first whether it follows from the ones there are. Haste, Slow, Seek, Orbit, Wake, Echo, Widen, Lift, Delay, Fuse, Brace, Drink and Sense used to be words, and each turned out to be a combination.

1. Add it to the lists in `rules/words.gd`: name, letter, heat, colour, text, key.
2. In `SpellSim._apply()`, let it change one property of the things in the hand.
3. Let the questions in `SpellBody` ("is it pulled and not thrown?") read it, never a certain spell or kind of magic.
4. Run `tests/worth.gd`. It adds each word at every place in 24 spells and counts how many get better. A word that helps nearly all of them is one you would always say, so it is no choice at all.

## Keeping it fast

- `spell_painter.gd` draws all spells with at most twelve draw calls, however many there are.
- The mana in the air is one draw call of sparks and a picture of 17 by 32 dots that the floor reads too.
- The word tiles are only drawn again when one changes.
- `fx.gd` keeps single particles in three shared systems with a fixed size. When much is going on, each blast gets fewer particles.
- Showers of sparks, ice splinters, spikes, pillars of flame and lightning with its branches are whole meshes that work out their own movement in the vertex shader. Each is one draw call, however many sparks it has, and there is a fixed number of each.
- Snow, embers, sparks and rain are one draw call together. Each flake finds its place from its own luck and the time, in a box round the camera. Quality sets how many there are.
- The floor's memory is one small picture (216 by 392 dots) that is painted on and slowly faded, never drawn anew. A hundred frozen and burnt places cost the same as none.
- At most 32 things fit in the hands and 72 in the air. The thinnest fade first. Pieces under 0.25 mana cannot be split.
- `light_director.gd` allows 7 spell lights at once. Only 0, 1 or 2 of them cast shadows, depending on quality.
- From up high, the roof, the gallery and the columns in front of you move out of the way in the vertex shader (`toon.gdshader`), which costs almost nothing.
- `spring.gd` moves the camera, hands and dummies in small steps, so a slow frame cannot throw them around.
- The hall is cut into four slices, so only the parts in view are drawn.
- Resolution scale (`quality.gd`) is the strongest setting on a weak graphics card.

## Checks and tools

```
godot --headless -s tests/test_rules.gd                     every word and law
godot --headless -s tests/test_laws.gd                      what matter does, and that energy only comes from words
godot --headless -s tests/test_forms.gd                     shields, and what the words make together: beams, walls, companions
godot --headless -s tests/test_duel.gd                      mana in the air, mages that can be hit, the opponent
godot --headless -s tests/test_game.gd                      the real game with the high camera, with mouse and key events
godot --headless -s tests/test_match.gd                     first person, walking with an arrow, the first page and a whole duel
godot --headless -s tests/worth.gd                          is there a word that is always worth saying? (5 minutes)
godot --headless -s tests/worth.gd -- GKSP GGKSJV           harm for the time these spells take
godot --headless -s tests/duels.gd -- 12                    opponents of every strength against each other
godot --headless -s tests/habits.gd -- 12                    ways to win without thinking, played against every opponent
godot --headless -s tests/try_spells.gd -- GKSP GGKJPP      what a written spell does
godot --headless -s tests/layers.gd -- GGK K SGF F S       a table of hearts and coats
godot --headless -s tests/random_spells.gd -- 3000          casts random spells and lists the oddest
```

`-- --set=aim_view:1,volume:0.2` after the usual command starts the game with those settings. `-- --duel=1` goes straight to an Adept.

Spells are written with one letter per word: G Gather, K Kindle, F Freeze, Z Charge, C Chill, S Shell, J Pierce, X Split, P Push, V Pull, O Spin, R Root.

## Safety

The game opens no connection, runs no other program and loads no code from outside. It reads three things that you could change or get from somebody: its settings, its spellbook and a recipe you paste. All three are read as plain text and checked, and a damaged or hostile one is ignored or cut short (see `tests/test_game.gd`). The exe is not signed, so Windows warns about it when it was downloaded.

## Licences

Fonts: Grenze and Grenze Gotisch, SIL Open Font License (see `fonts/`). Everything else was made for this project.

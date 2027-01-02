# How this project is worked on

The game is too big to keep in one head, so it is divided into four parts. Each part has its own files, its own page of notes here, and one agent at a time that works on it. The manager (the main chat) talks to the player who owns the game, divides the work, joins the results, looks at the whole and packs it.

| Part | Files | Notes |
|---|---|---|
| Rules | `rules/`, `tests/test_rules.gd`, `test_laws.gd`, `test_forms.gd`, `test_duel.gd`, `worth.gd`, `duels.gd`, `habits.gd` | [rules.md](rules.md) |
| Look | `fx/`, `shaders/`, `game/spell_painter.gd`, `game/light_director.gd`, and in `game/main.gd` the functions `_show*`, `_paint*`, `_update_screen`, `_update_edges`, `_push_air` | [look.md](look.md) |
| Sound | `audio/`, `tools/build_sounds.py`, `game/sounds.gd`, `game/sound_stage.gd` | [sound.md](sound.md) |
| Play | everything else in `game/`, `ui/`, `tests/test_game.gd`, `tests/test_match.gd` | [play.md](play.md) |

An agent only changes the files of its part. If it needs something from another part, it writes that in its report.

## What the owner wants

Newest first. This list decides when anything else is unclear.

- 2027-01-02: There is not enough real discovery. Waves, tornadoes and the like still feel hard coded, and putting things inside things is only more of the same. To be talked about before anything is built. Kindle crackled too much, Pull felt off.
- 2026-12-31: Constant fire and ice particles in the air are annoying and get in the way. Sparks come from the magic itself, and the magic itself looks legendary. Smoke must not hide the explosion. Sounds must stop with what makes them. Sound, effects and particles should feel legendary and godlike. No more data on the screen: what you need to know, such as where mana is, shows in the hall.
- 2026-12-31: Spells feel world altering: sparks, lightning, ice. Dashing and one big beam must not win by themselves. Spirits can stay in a place or go away.
- 2026-12-30: One counter only, the shield, and it takes skill. Holding right click draws an arrow, letting go keeps you walking.
- 2026-12-29: Few plain words. Everything strong is built from them, nothing is hard coded. A word is never always worth adding.
- Earlier: players do research, so no fixed chart of reactions. A first fireball in ten minutes. Not boring like maths. Mashing blows up in your hands. Mystical. No drawn circles, and nothing copied from an anime. It has to run at 60 fps on a GTX 1650 with 16 GB.

## House rules

- GDScript with types. Comments are short plain sentences that say why. Names are ordinary words.
- `rules/` never looks at anything outside itself, and gives the same result for the same input. Everything seen or heard follows from `sim.events` and `sim.world`.
- Never commit or push. The manager does that after the owner has said yes.
- Every change is checked: the tests of your part, `tools/check.sh` for compile errors, and pictures for anything visible.
- At the end, bring your page of notes up to date: how it works now, what was tried and did not work, and what is still open. Someone who knows nothing should be able to go on from it.

## Tools

| Command | Does |
|---|---|
| `tools/check.sh` | Finds scripts that do not compile |
| `tools/test.sh rules forms ...` | Runs those tests and shows only what fails |
| `tools/shoot.sh name 960x540 10 60 --scene=power --spells=GGKSSP:2` | Records frames without a screen: size, frames a second, how many frames. Needs about half a second a frame. Only one runs at a time, others wait |
| `tools/lab.sh name 1280x720 10 9 --held=GK,GGGK` | Puts held spells, flights or blasts next to each other in an empty hall. Much faster than a scene, see `tests/look_lab.gd` |
| `tools/sheet.sh name 640 4 5 9 12 ...` | Puts those frames on one picture, 640 wide each and four in a row |

Pictures are made by the processor here, so how long they take says nothing about a real graphics card. Compare the times with the version before.

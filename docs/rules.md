# Rules

The README explains the twelve words and the laws. This page is for whoever changes them.

- `spell_sim.gd` runs everything 120 times a second: what the words do, heat of the hands, flight, touching, blasts, harm.
- `spell_body.gd` is one piece of magic and what it can be asked (`bound`, `wills`, `roams`, `is_whirl`, ...). A body has no kind: what it is follows from how it was made.
- `forms.gd` holds what combinations turn into: companions, spirits, beams, waves, walls.
- `laws.gd` heat, water and charge. `counter.gd` magic meets magic. `shield.gd` the one counter. `air.gd` mana in the hall. `target.gd` what can be hit.
- `events` tell the outside what happened. A new event needs a look and a sound.

Numbers that were hard to find are in `tests/worth.gd` (is a word always worth it?), `duels.gd` (do the levels differ?) and `habits.gd` (does something mindless win?).

## Easy to get wrong

- **Every way out of `world`** must do three things: mark the body `dead` (others hold on to it as `holder` or `prey`), give its mana back to the air, and let what it holds fall out. A shell whose last content leaves must set `opened`, or it stays for ever. `tests/fuzz.gd` finds all of these.
- **`caster.drop`** means a spell burst in the hands or a fire took it. `release()` with empty hands sends off companions and lowers the shield, but not while `drop` is set: nobody meant that shot.
- **A beam ends** at any word (Chill too), a dash, a hit harder than `BREAKS`, and when its mage is frozen, in the air or beaten.
- **`stuck()` and `can_dash()`** are different. Somebody in a whirlwind cannot walk, but a dash takes them out. Without that, one tornado held you in the air for its whole life, 10 to 30 seconds.
- **Hands cool by whole numbers**, so very heavy ones were rounded down to not cooling at all, and the spellbook hung while it worked out the quickest time of a long word. They always cool by at least 1.
- **Roaming spirits** go round somebody at 4.6 m. Where a wall cuts that circle they turn back (`turns`). `keep_clear` holds them and companions out of walls and columns.
- **Spirits of a fallen mage** find no prey. Hunters that were thrown go on.
- **Orbs** spark to each other every `LINK_EVERY` steps. On the clock for striking people they did it thirty times a second when nobody was near.

## How long things last

Measured undisturbed, two Gathers each. Fire tornado 13 s, blizzard 20 s, lightning tornado 22 s. Burning ground 11 s, frozen ground 158 s, water 79 s. Pillar of fire 83 s, ice wall 320 s. Orbs 22 to 51 s. Roaming spirits 10 to 21 s. Traps, companions and standing spirits stay until somebody comes near. That is meant, and the limit of 72 things keeps it in bounds.

## Checks

| Run | Looks for |
|---|---|
| `tests/fuzz.gd -- 40 1` | Two mages say random words at each other. Mana kept, nothing outside, empty or lost. 4 s a room |
| `tests/habits.gd -- 12` | No mindless habit beats the Master more than 3 times |
| `tests/duels.gd -- 12` | The levels stay clearly apart |

## Open

- A tornado is still the strongest thing against somebody who has no dash left.
- Ice walls last very long if nobody breaks them.

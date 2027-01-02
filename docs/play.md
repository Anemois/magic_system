# Play

Controls, camera, screen, book, settings, opponent and the running of a duel. The README has the controls.

- `main.gd` joins everything. It steps the rules, hands each event to `ears` (sound) and `_show` (look), and paints.
- `player.gd` walking, dashing and aiming. `camera_rig.gd` the camera. `rival.gd` the opponent, which plays by the same rules and sees only what a player could.
- `ui/hud.gd` is the whole screen in one `_draw`. Keep it empty: what can be shown in the hall is not written on the screen.
- `spellbook.gd` your words, keys and finds; everything read from a file is checked.

## Easy to get wrong

- **A cast has a `CastRecord`** from its first Gather to the last spark. It ends with `_close_record()` whether it was shot, burst or leaked away, and only a real shot calls `sim.release()`. Before, a spell that leaked away counted as a shot one second later: it lowered the shield you had just raised and sent off your spirits.
- **Words that do not count** (a word of your own was written down, the round ended) go with `_drop_record()`.
- **Bursting has three causes**: a word, a hit, a dash. `caster.broken_by` says which, and the report must not blame the last word for a hit.
- **The clock stands still on a page in a duel.** Keys pressed there must do nothing, or they all happen at once afterwards.
- **A duel that is over** has no hall to go back to. `Duel.update()` keeps saying "over", so the last page returns whenever another one closes.
- **When a round is decided**, hands are emptied and the one still standing cannot be beaten any more.
- **The opponent** waits until its beam has run out before it speaks, and aims a beam at where you are, not at where you will be. It dashes out of a whirlwind after a moment, the stronger the sooner.
- **Hands reach 0.55 m to the side.** You cannot walk closer to the shelves than that (`HallPlan.ELBOW`), or every spell would burst in the books.

## The stress player

`godot --headless --fixed-fps 60 -s tests/stress.gd -- 4 5 1` plays 4 games of 5 minutes with random keys, clicks, pages and modes, about twenty times faster than real time, and checks after every frame what must always be true. Now and then it stops and makes sure that it can still gather, dash and raise a shield. Run it after every change in `game/`, `ui/` or `rules/`, with seeds nobody has used. `main.by_frames` makes the game count time in frames for it.

Add a check there when you find a bug that it should have found.

If a run stops with signal 11, take the next seeds. Three times in about 190 games the sound mixer inside Godot crashed (`AudioServer`, in its own thread), not one of our scripts. Frames here are shorter than one step of the mixer, which may be why. It has not been seen at normal speed.

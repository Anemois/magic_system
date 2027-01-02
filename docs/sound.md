# Sound

| File | Does |
|---|---|
| `game/sound_stage.gd` | Decides what is heard: `hear(event)` for the rules, `cue(name)` for the rest, `update(delta)` for whatever sounds as long as it is there |
| `game/sounds.gd` | Plays files and keeps order: how many at once, who gives way, how far a sound carries, loops, ducking |
| `tools/build_sounds.py` | Makes every file in `audio/` (`build_sounds.py fire_` only some). Two minutes for all |
| `tools/look_at_sounds.py` | Measures them, draws them, and measures recordings of the game |
| `tests/test_sound.gd` | Every word, every event type and every law is heard, every file exists and is used, no loop outlives its source |

Nobody who worked on this could hear it. Everything below was decided from measurements, so what the owner says about a sound counts for more than anything here.

## One world

A stone hall at night, and magic older than it. Everything is tuned to **D Dorian** (D E F G A B C, D4 = 293.7 Hz; lowest note D1 = 36.7 Hz). Great impacts land on D, minor third and fifth on top. The only major third is in `round_won`. Wrong notes (E flat, G sharp) mean danger: `tense`, `burst`, `foe_great`.

The words of one spell climb `LADDER` in `sound_stage.gd` (D F G A C D E F G), one step a word, so Gather climbs by itself. Each word is made three times, on D, G and the D above, and the game takes the nearest one and bends it a little. The other mage speaks a fourth lower, quieter, and from where they stand. Letting go starts the phrase again.

## Loops cannot be left behind

Nobody stops a loop. Every frame `SoundStage.update()` asks for each one with `sounds.keep(key, name, ...)`, and what was not asked for fades out in 0.30 s. If nobody calls `update()` at all (a page is open in a duel, `main._process` returns early), each loop notices after 0.1 s and goes out as well. `Sounds` counts real time, so this also works while the engine's time stands still, and in recordings. `hush()` is silence at once. **Never start a loop in any other way.** The only sound that is always there is `hall`, on the Ambience bus.

In the hall at most six loops play, the loudest where you stand. A loop you have heard for two seconds steps back, up to 5 dB. Loops: `hum` (mana in hands), `tense` (heat above 68%, or a shell in your hands about to crack), `howl` (whirls, clouds), `beam`, `spirit`, and a bed for what it is made of: `bed_fire`, `bed_ice`, `bed_bolt` (also plasma, higher, and storm, lower), `bed_water` (also steam, higher).

## How each family is built

Layers: a transient, a body, weight below, a tail in the hall. The hall is a synthetic answer of a room 26 by 48 by 17 m (`stone_hall`), folded into the sound itself. The Effects bus adds a little reverb to everything.

| Family | Built from |
|---|---|
| Gather | A breath in and a singing bowl that scoops up into its note. Thin air: nearly only breath. No mana: a dry jar and a dull knock, no note |
| Kindle | One soft breath of flame, a warm string. It had flint and crackling, which was annoying as often as it is said |
| Freeze | Glass struck twice, a small crack running off |
| Charge | A hopping FM buzz and a rain of sparks |
| Chill | A breath out of exactly 0.17 s, as long as heat would be a shock. Never change its pitch or length. `chill_done` says it is safe |
| Shell | A lid of wood and glass, hollow |
| Pierce | A rising line, then a tiny ping |
| Split | One string, then two |
| Push | A drum and a gust | 
| Pull | Gripped at once, and a note pulled up to its pitch. It used to swell for 0.27 s first and felt late: a word must be loudest within 0.1 s |
| Spin | Three notes in a ring, air going round |
| Root | A stone set down, the lowest string, a creak |
| Fire | Roar (noise through a filter that opens and closes), embers, a falling boom |
| Ice | `lake`: the high part of a crack arrives first. Shattering, splinters that ring on the scale |
| Lightning | Dry crack at once, then thunder made of many slow blows |
| Water, steam | Bubbles that slide up, a sheet of noise; a valve that opens |
| Great ones | A crack, 0.06 s of breath in, then everything, with a choir that swells after it |
| Shield | Bowls and gongs: raised (open fifth), drawn (higher with each Pull), hit (gong, and porcelain if it will not hold another), broken (glass, falling) |
| Being hit | From inside: no highs at all |

Sizes: blast power below 2.6 small, below 11 mid, from 11 great. Lightning 2 and 8. Releases by mana: 5.5 and 11. A plain fireball has power 4.9, two Gathers 9.6, three 14.4.

## The loudness plan

Loudness is in the files, not in the code: `LOUD` in `build_sounds.py`, as the loudest 0.2 s with K weighting. Code only adds for distance, size and who did it.

| dB | What |
|---|---|
| -43 | The hall |
| -37 to -32 | Hum, spirit, beds, tense |
| -28 to -23 | Beam, howl, small changes, fizzle, thin Gather |
| -22 to -19.5 | The words (theirs 5 dB less, and distance) |
| -20 to -17 | Small releases and blasts, shield up, passing spell |
| -15.5 to -12 | Mid blasts, shield hit, their horn, being hit |
| -11.5 to -9 | Great blasts, burst in your hands |

Peaks are at most 15 dB above that. The Master lifts all by 3 dB into a limiter and then lowers it by 6. Mid and great hits push loops and hall down for a moment (`dip`).

A Master duel (`--scene=duel --level=2 --luck=4`, volume at 50%), before and now: loudness -30.5 and -34.0, loud moments -28.0 and -29.7, loudest -26.9 and -27.1, peak -16.3 and -16.3. So the top is where it was and what lies between is calmer.

## How to check

1. `python3 tools/look_at_sounds.py word_` prints the table. Look for: `plan` near 0, `sharp` (2.5 to 5 kHz) below 10%, slope about -4 to -7 for blasts, nothing in the last column. `--sheet=x.png` draws them, a few at a time.
2. `tools/check.sh`, or the game does not see new files. A new sound needs a line in `LOUD`, in `ONCE` or `LOOPS` of `build_sounds.py`, and in `sounds.gd`.
3. `tools/test.sh sound`.
4. `tools/shoot.sh x 320x180 10 300 --scene=duel --level=2 --luck=4`, then `look_at_sounds.py --mix=.../f.wav`.

## Tried and dropped

- A howl tied to the weather, and loops that were switched on and off: they went on after their source was gone.
- A hall with as much bass as the rest: mud, and the loudest moment came 0.4 s late. Now it holds back below 70 Hz.
- The lowest octave at full strength: two thirds of the energy of an explosion, and small speakers play none of it. It is 5 dB lower now.
- Needles on small sounds (20 dB above their body). They were as high as explosions.
- Words 18 dB below great blasts: the duel was 11 dB quieter than before and the words were lost.
- 44.1 kHz for all: 17 MB. Now 32 kHz, loops less.

## Open

- Nobody has heard it. Least sure: the choir in great blasts (holy or cheap?), `tense` (useful or annoying?), `spirit`, and whether the twelve words are told apart with closed eyes.
- Pools and walls are silent on purpose. Your own flying spells are heard only when large.

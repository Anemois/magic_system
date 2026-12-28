# Magic Duel: first cartoon version

Made with Godot 4.8. To open it: Godot > Import > choose `project.godot` > press F5.

## Controls

| Key | Does |
|---|---|
| A S D F J K | Gather, Chill, Kindle, Shell, Push, Split |
| Space | Let the spell go |
| Mouse | Aim left and right |
| 1 to 5 | Play an example: fireball, beginner's big fireball, expert's, swarm, mashing |
| Tab | Training guides on or off |
| F1 | Quality: Low, Medium, High |
| F2 | Impact flashes on or off |
| F3 | Speed numbers |
| F11 / Esc | Full screen / quit |

First spells: `A D F J Space` is a fireball. `A D A F F J K K Space` is the swarm, at about 0.35 s per key.
A dimmed key means "too soon": pressing it now would burst the spell.

## Where things are

| Folder | What is in it |
|---|---|
| `rules/` | The laws of magic. No graphics. Change numbers at the top of `spell_sim.gd` |
| `game/` | Mage, dummies, hall, camera, lights, and `main.gd`, which connects everything |
| `fx/` | Particle effects. Each is a scene you can open and edit |
| `shaders/` | Cartoon light, ink lines, fire, glass shells |
| `ui/` | Word keys, heat ribbon, results |
| `audio/` | Sounds, all made by `tools/build_sounds.py` |
| `tools/` | Scripts that build the models and scenes. Running them overwrites edits to `game/art` and the `.tscn` files they create |
| `tests/` | Automatic checks |

## Keeping it fast

- `light_director.gd` allows 7 spell lights at once. Only 0, 1 or 2 of them cast shadows, depending on quality. Nearby spells share a light.
- `effect_pool.gd` creates every effect at the start, so nothing is created during a fight.
- The whole room is one mesh, and about 2,500 books are one draw call.
- Resolution scale (`quality.gd`) is the strongest setting on a weak graphics card.

## Checks

```
godot --headless -s tests/test_rules.gd
godot --headless -s tests/test_game.gd
```

## Licences

Fonts: Grenze and Grenze Gotisch, SIL Open Font License (see `fonts/`). Everything else was made for this project.

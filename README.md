# Pas d'Armes

A competitive 3D melee duel game with tiny chibi knights and directional, mouse-gesture combat (prototype).

## Running

1. Install [Godot 4](https://godotengine.org/download) (4.7 or newer stable 4.x).
2. Open Godot, choose **Import**, and select `project.godot` in this folder.
3. Press **F5** to run.

Command line extras (after `--`):

| Argument | Effect |
|---|---|
| `--selftest` (with `--headless`) | AI vs AI for 2 minutes of game time, then checks the input replay and a mid-match snapshot reload tick by tick. Prints `SELFTEST OK`. |
| `--demo` | An AI also drives the blue knight (watch AI vs AI). |
| `--training` | Start against the training dummy (the default; T switches to the AI). |
| `--debug` | Start with the debug overlay on. |
| `--shot=PATH:SECONDS` | Save a screenshot after N seconds and quit. |

## Controls

| Action | Input |
|---|---|
| Move | W A S D (camera-relative) |
| Facing | The knight turns toward the floor point under the cursor |
| Attack | Hold LMB, gesture, release: ↑ overhead, ← / → side cut that swings the way you drag (← = cut from the right), ↓ thrust (short gesture = last direction) |
| Block / parry | Hold RMB and gesture toward the guarded side. Starting a block in the right direction up to 9 ticks before the hit is a perfect parry |
| Feint | Press RMB early in your own windup |
| Roll / dash | Shift / Space (dash can cancel attack recovery once per combo) |
| Restart / replay | R / P |
| Training dummy or AI | T (the game starts with the dummy) |
| Debug overlay | F1 |
| AI difficulty / camera (shoulder, top, top ortho) / parry mode | F2 / F3 / F4 |
| Graphics style (albion = hand-painted Albion-like look with geometry grass and procedural trees, overcast = grim realistic, painted day / golden / storybook / moody) | F6 |

A side cut from the attacker's left arrives at the defender's right, so it is blocked with → (and vice versa). With the drag-follows-blade mapping this means: block with the same drag the attacker made. Overheads and thrusts are blocked with ↑ and ↓. Switch this with `BLOCK_MIRRORED` in the config.

## Architecture

- `config/combat_config.gd`: every combat number (autoload `CombatConfig`). Times are in ms and converted to 60 Hz ticks.
- `scripts/combat/`: the deterministic simulation. `CombatSim` steps at 60 Hz in `_physics_process` and owns all state (`save_state()`, `load_state()`, `checksum()`). `KnightLogic` handles per-knight rules. `CombatRules` is the single place where hits, blocks, parries and simultaneous hits are resolved, using plain XZ-plane math rather than engine physics.
- `scripts/input/`: `InputFrame` is the only thing the simulation reads. `PlayerInput` turns the keyboard and mouse gestures into frames.
- `scripts/ai/`: `AIController` produces the same `InputFrame`s, using its own seeded RNG.
- `scripts/net/replay.gd`: input-only recordings (config version, AI seed, initial snapshot, both players' frames, and a per-tick checksum). Saved to `user://last_replay.bin`.
- `scripts/entities/`, `scripts/ui/`: visuals, camera, effects, HUD and debug drawing. These read the state and never write to it.

Hit stop is part of the simulation (a deterministic freeze counter), so it cannot desync peers. Determinism is exact on the same build and platform. Cross-platform lockstep would need fixed-point math later.

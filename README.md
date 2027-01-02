# Laser-a-Mole

A VR whack-a-mole game with frickin' lasers, built with **Godot 4.8** and OpenXR.

You stand on a glowing platform inside a geodesic dome of neon pipes, under a
synthwave sky. Cute screen-faced robots pop out of hatches all around you, in
front, overhead and behind. Point, pull the trigger, and zap them before they
duck back in.

| | |
| --- | --- |
| ![Gameplay](docs/screenshots/gameplay.jpg) | ![Zap!](docs/screenshots/zap.jpg) |
| ![Menu](docs/screenshots/menu.jpg) | ![An armored bot](docs/screenshots/bot.jpg) |
| ![A golden combo](docs/screenshots/combo.jpg) | ![Fireworks for a new best](docs/screenshots/fireworks.jpg) |

*Screenshots are rendered by Godot 4.8 (Mobile renderer) in desktop mode.*

## Playing

| Action | VR (Quest, Index, Vive, WMR, Pico…) | Desktop fallback (no headset) |
| --- | --- | --- |
| Fire | Trigger (both hands hold a blaster) | Left click / Space |
| Aim | Point the controller | Mouse (click once to capture it) |
| Pause / resume | Menu button (left), or B / Y | Esc (also releases the mouse) |
| Menus | Shoot the buttons | Shoot the buttons |
| Recenter | Shoot **RECENTER**, or hold the Oculus/Meta button | — |
| Quit | Shoot **QUIT** on the main menu, then **SURE?** | Same, or close the window |
| Dodge (Experimental Lab only) | Move your head | A / D lean, S ducks |

The main menu offers **CAMPAIGN** and **ARCADE**.

### Campaign

Short stages, each with one goal and up to three stars. One star is for
meeting the goal. The second and third are for doing it better, on one
measure that depends on the kind of stage:

| Kind of stage | Goal | Stars are for |
| --- | --- | --- |
| Clear the board | Destroy a fixed set of bots. One that gets away comes back | Time taken |
| Score rush | Reach a score before time runs out | Score |
| Sharpshooter | Destroy a fixed set of bots with a limited number of shots | Shots left |
| Hold out | Last the clock without running out of lives | Lives left |
| Boss | Beat the boss | Time taken |

A stage opens when the one before it has been completed, so stars are never
needed to get further. Each stage shows its goal before the countdown, and
its results say what the next star takes. Stars and best results are saved.

| | |
| --- | --- |
| ![The campaign's stages](docs/screenshots/campaign.jpg) | ![A stage's results](docs/screenshots/stage_results.jpg) |

Chapter 1, **Power On**, has six stages. They use only the front of the dome
and the bots the game started with:

| Stage | Kind | What it teaches |
| --- | --- | --- |
| 1-1 Boot Up | Clear the board | Aiming. Nothing can be lost |
| 1-2 On a Roll | Score rush | Combos |
| 1-3 Gold Rush | Score rush | Speed: golden bots hide fast |
| 1-4 Hard Hats | Sharpshooter | Accuracy, and armored bots |
| 1-5 Hold the Line | Hold out | All of it, under pressure |
| 1-6 Mega-Mole | Boss | The boss fight from the Experimental Lab, kept in front of you |

Leaving the boss fight (EXIT, the pause button, or taking the headset off)
abandons it: unlike the other stages, it cannot be paused.

### Arcade

Three modes to play for a high score.

* **Blitz**: 60 seconds, highest score wins. The dome starts with just the
  front powered (140°, nothing overhead) and expands to the sides as the
  minute goes on. It stops at 260°: Blitz never puts a bot behind you.
* **Survival**: 5 lives. Every regular or armored bot that escapes costs a
  life, and so does shooting a bomb. Medic bots give one back. It starts like
  Blitz, reaches all the way around you after about two minutes, and keeps
  getting faster until you drop.
* **Zen**: no timer and no lives, at a relaxed pace with the front and sides
  of the dome active (200°). Pause and choose *Finish* to end the run and
  save your score. Zen is never graded: its results show no rank.

How much of the dome is live is the game's main difficulty setting: the
narrower and lower it is, the less you have to look around. Bots also stay up
longer the further you have to turn to see them, up to 1.2 seconds more for
one directly behind you.

Pausing a Blitz or Survival run offers *Quit run* instead, which abandons the
run without saving a score.

Results show your score, rank (S–E, Blitz and Survival only), how many bots
you whacked out of how many appeared, accuracy, and your best combo. Best
scores are saved per mode.

### Options

**OPTIONS** is on both the main menu and the pause menu. Changes apply at once
and are saved.

* **Music** and **Effects** volume, in steps of 10%. Music at 0 turns it off.
* **Slow motion** (comfort): turns off the brief slow motion on big hits.
* **Flashes** (comfort): *Reduced* dims the shockwaves, rings, explosion
  flashes, the dome's red alarm and the pulse of the beacons to 40%.

### Experimental Lab

**EXPERIMENTAL** on the main menu opens a list of five prototypes. They are
not part of the game: each one tries out a single idea from
[docs/ideas.md](docs/ideas.md), and none of them saves a score (best times
and scores last until you close the game). The first has since been promoted:
Mega-Mole is also the last stage of the campaign's first chapter.

| | |
| --- | --- |
| ![The lab's menu](docs/screenshots/lab_menu.jpg) | ![Mega-Mole](docs/screenshots/lab_boss.jpg) |
| ![Serpent](docs/screenshots/lab_serpent.jpg) | ![A black hole](docs/screenshots/lab_black_hole.jpg) |
| ![Dodge!](docs/screenshots/lab_dodge.jpg) | ![Bot Choir](docs/screenshots/lab_choir.jpg) |

1. **Mega-Mole**: a boss fight. A giant crowned bot rises outside the dome
   behind a force field, fed by power cells, which are the bots in the
   hatches around it. Zap every cell and the shield drops for five seconds:
   blast the boss. It takes 30 hits over three stages, and moves to another
   side of the dome after each. While shielded it throws orbs at you; shoot
   them down, or each one that lands adds a cell. Shooting one of its bombs
   adds a cell too. Your time is the score.
2. **Serpent**: a rainbow robo-serpent flies figure-eights around you, the
   first target in the game that is not in a hatch. Shoot its body away
   piece by piece (gold pieces take their neighbours with them, and a miss
   breaks the combo); the head cannot be hurt until the body is gone. Each
   serpent is longer and faster than the last.
3. **Dodge!**: the bots shoot back. A bot charges up, then fires an orb at
   your head. Blue orbs can be shot down. Red spiked ones cannot: move your
   head out of the way. Zapping a bot before it fires scores a bonus, and a
   near miss scores more than a wide one. Three lives.
4. **Arsenal**: three weapons to try on a dome full of bots. Shoot one of the
   pods in front of you to switch. *Chain* lightning jumps from the bot you
   hit to up to five of its neighbours. *Scatter* fires a cone of nine beams.
   *Black hole* opens a hole where you aim that drags every bot nearby out of
   its hatch, spins them in, and bursts.
5. **Bot Choir**: the dome as a loop machine. Shoot an empty hatch and a bot
   pops up to stay; a bar of light sweeps round the dome and each bot sings
   as it passes. Shoot a bot to send it home. The four rows are drums, bass,
   voices and bells, every note is from one five-note scale so anything you
   build is in tune, and the sound comes from where each bot is. **TEMPO**,
   **SHUFFLE** and **CLEAR** are in front of you. There is nothing to win.

To leave a prototype, shoot the red **EXIT** button on the floor in front of
you and then **SURE?**, or press pause (menu button, B / Y, or Esc). Taking
the headset off leaves it too.

### The bots

| Bot | Looks like | Notes |
| --- | --- | --- |
| Bot | White, cyan eyes | 100 pts |
| Golden | Shiny gold, star eyes | 500 pts, hides fast |
| Armored | Purple helmet | 2 hits (the first knocks the helmet off) |
| Medic | Mint, heart eyes | +1 life in Survival |
| Bomb | Black, angry red eyes, ticking | **Don't shoot.** Costs points, or a life in Survival |

### Scoring

* Every 5 hits in a row raises your multiplier (x2, x3 … up to x8).
* A miss or an escaped bot resets it.
* Hitting a bot within 0.8 s of it popping up adds a reaction bonus of up to +50 ("QUICK!").
* Pattern events spice things up: **RING RUSH** (a wave racing around a
  ring), **SURROUNDED!** (four at once, one in each direction) and **GOLD RUSH**.

### Finding bots

* **Beacons:** an empty hatch is dim and indigo. A hatch with a bot in it
  lights up in the bot's color, with a glow behind it that pulses outward,
  and faster when the bot is about to hide. Bombs get no beacon.
* **Arrows** at the edge of your view point at every bot you can't see.
  Bigger arrows mean the bot is further behind you, and faster pulsing means
  it is about to hide. Bombs never get an arrow.
* **Blips** on the floor ring around your feet give a 360° overview.
* Every pop, taunt and explosion is positional 3D audio, so you can hear
  where the bots are.
* Bots look scared when you aim at them, and their eyes follow your laser dot.

### Game feel

The arena reacts to everything you do. In VR the camera is never shaken
(that causes nausea); the world, the blasters and your hands react instead.

* **Kills** burst out of the hatch with a shockwave ring, send a wave of the
  bot's color racing through the dome's pipes, and release energy orbs that
  fly into the blaster that fired, each landing with a tick in your hand and
  a rising chime while the score on the gun rolls up.
* **Combos** play a rising run of notes, one step per hit. Every 5 hits the
  multiplier steps up with a beat of slow motion, confetti and a ring across
  the floor. The whole arena runs hotter as the multiplier climbs: pipes and
  floor shift toward gold, waves roll out across the grid, the core spins
  faster and your blasters glow white-hot. Lose the combo and it all powers
  down.
* **Big moments** bend time: golden bots, bombs, a lost life and the final
  blow of a run all hang for a moment. Bombs also duck the music and flash
  the arena red.
* **Bots have nerves.** They wobble like jelly when they pop up, flinch and
  duck when a shot barely misses, and look shocked when a neighbour explodes.
  Golden bots twinkle, and bombs tick faster as their fuse runs down.
* **Lock-on:** your hand gets a light tick and the aiming dot flares when
  your laser lands on a target.
* **Results** count up, the rank letter slams down, and a new best (or an S
  or A rank) sets off fireworks over the dome.
* Desktop mode adds a small screen kick on shots and hits.

## Running it

1. Install **Godot 4.8** (the standard build, not .NET).
2. Open the project. On first open Godot imports the assets and writes some
   `.uid` / `.import` / `openxr_action_map.tres` files. Commit those.
3. **Quick test without a headset:** press **F5**. If no OpenXR runtime is
   available the game falls back to a mouse-look desktop mode.
4. **Quest 2 over Link:**
   * In the Meta Quest Link PC app go to *Settings → General* and set Meta Quest
     Link as the **active OpenXR runtime**.
   * Connect the Link cable and start Link in the headset.
   * Press **F5** in Godot. The game runs in the headset and mirrors to the
     game window.
5. **Other PC headsets** (Index, Vive, WMR, Pico Link) work through SteamVR or
   their own OpenXR runtime. `openxr_action_map.tres` binds Oculus Touch,
   Pico 4, the KHR generic controller and hand interaction (Godot's defaults),
   plus the KHR simple controller that every runtime supports as a fallback.

### Standalone Quest build (for later)

1. Set up Android export in Godot (*Editor → Manage Export Templates*, plus
   the Android SDK and JDK as described in Godot's
   [Exporting for Android](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html) docs).
2. Install the **Godot OpenXR Vendors** plugin from the Asset Library and enable it.
3. Add an Android export preset with *XR Mode: OpenXR*, enable the Meta vendor
   plugin, use `arm64-v8a`, and deploy over USB.

The project uses the **Mobile** renderer so the same project runs on PC VR and
standalone. On Android it automatically turns off bloom, the force-field
shield and the explosion lights to keep the frame rate up.

## Tuning

| What | Where |
| --- | --- |
| Difficulty curve (spawn rate, bots out at once, how long they stay up and the extra for bots behind you, bot mix, events) | `scripts/game/director.gd` |
| Mode rules (duration, lives, ramp time, rank thresholds) | `scripts/game/game_mode.gd` |
| Campaign stages (goal, length, lives, shots, which bots, difficulty, dome reach, star thresholds, briefing) | `scripts/game/campaign.gd` |
| How much of the dome each mode uses, and when it expands (`reach`: degrees and rows from a given intensity on) | `scripts/game/game_mode.gd` |
| The beacon behind a bot's hatch (size, pulse rate, brightness), and the color of an empty hatch | `HALO_*` in `scripts/world/dome.gd`, `energy` in `shaders/hatch_halo.gdshader`, `HATCH_IDLE` in `scripts/palette.gd` |
| Points, combo step, reaction bonus | `scripts/game/game_manager.gd` |
| Dome size and hatch layout (rows, counts, elevations) | `scripts/world/dome.gd` |
| Colors | `scripts/palette.gd` and the shader uniforms in `shaders/` |
| Lighting, fog, bloom, tonemapping | `scripts/world/world_builder.gd` |
| Slow motion (how long, how slow), how fast the arena heats up and cools down | `scripts/fx/juice.gd`, and the `Juice.instance.hitstop(...)` calls in `scripts/game/game_manager.gd` |
| What each event triggers (rings, confetti, orbs, haptic rhythms, fireworks) | `scripts/game/game_manager.gd` |
| Effect sizes and counts (rings, orbs and their trails, confetti, fireworks) | `scripts/fx/fx.gd` |
| How the world shows heat, ripples and shockwaves | `shaders/strut.gdshader`, `shaders/floor_grid.gdshader`, `shaders/mountains.gdshader` |
| Bot wobble, flinch distance | `SPRING_*` in `scripts/actors/bot.gd`, `NEAR_MISS` in `scripts/game/game_manager.gd` |
| Sounds and music | `tools/generate_audio.py`, then run `python3 tools/generate_audio.py` (needs numpy, and ffmpeg for the music). Without a numpy install, `uv run --no-project --with numpy python3 tools/generate_audio.py shot hit` works too |

Players can turn slow motion off, and dim the big flashes, under **OPTIONS**.
How dim "reduced" is: `REDUCED_FLASH` in `scripts/fx/juice.gd`.

## Automated tests

`tests/smoke_test.tscn` plays through the whole game without a headset. It
shoots the real menu buttons, plays Blitz, Survival and Zen with an
auto-aiming player, and checks pause/resume, every option, the quit
confirmation, and that finishing a Zen run saves its score. It also stages the
moments the aimbot never causes by itself (a near miss, a combo step, shooting
a bomb, the results ceremony) and checks that slow motion always returns to
normal speed. It plays every campaign stage to its results, which proves each
one can be finished, and prints what the aimbot got against the star
thresholds; it also fails a stage on purpose, and checks that stars are saved
and open the next stage. Then it goes through the Experimental Lab: every prototype is
started from its card, played through what makes it tick (the boss is beaten,
a serpent is shot apart, an orb is dodged by leaning, each weapon is fired, a
tune is edited), and left by each of the three ways out.
It exits with code 1 if anything fails or the engine logs an error:

```sh
godot --headless --path . --xr-mode off res://tests/smoke_test.tscn --fixed-fps 30
```

Add `-- --lab-only` to run only the lab's checks, or `-- --quick` for shorter
runs of the three modes.

`tests/screenshots.tscn` renders a set of review screenshots (it needs a real
renderer, so don't use `--headless`):

```sh
godot --path . --xr-mode off res://tests/screenshots.tscn --fixed-fps 30 -- --shots=/absolute/output/dir
```

Add `--minimized` at the end to keep its window out of your way; the shots
come out the same. `--lab-only` renders just the Experimental Lab. If the
script fails it prints why and exits with code 1, and it gives up after four
minutes instead of leaving a window open.

`tests/xr_check.tscn` runs the game through whatever OpenXR runtime is active
and reports whether the XR session, head camera and both controllers came up.
With `-- --shots=/dir` it also saves a mirror of the head view. It was verified
with Monado's simulated headset on Linux:

```sh
XRT_COMPOSITOR_NULL=1 SIMULATED_ENABLE=1 SIMULATED_LEFT=simple SIMULATED_RIGHT=simple monado-service &
godot --path . res://tests/xr_check.tscn
```

The tests use their own save file (`user://laser_a_mole_test.cfg`), so they
never touch your settings or best scores.

When you set up an export preset, add `tests/*` to *Resources → Filters to
exclude files* so the tests stay out of release builds.

## How it's built

Everything is generated in code and shaders, so there are no textures or 3D
models to manage. `scenes/main.tscn` is a single node that runs `scripts/main.gd`,
which assembles the game:

* `world/world_builder.gd`: sky (`sky.gdshader`), lights, neon grid floor,
  wireframe mountains and the hex platform.
* `world/dome.gd` + `hatch.gd`: hatch layout, pipes (one mesh with flowing
  energy pulses), the core, the force-field shield, and the beacons behind
  hatches that have a target out. All 37 hatches are drawn with MultiMeshes,
  so the dome costs only a few draw calls.
* `actors/bot.gd` + `bot_model.gd`: bot behaviour (pop, taunt, retreat,
  die) and the model, whose screen face is an SDF shader (`bot_face.gdshader`)
  with 8 expressions.
* `player/player_rig.gd` + `blaster.gd`: OpenXR rig or desktop camera,
  blasters with aim laser, beams, recoil, haptics and a score screen on the gun.
* `game/`: `game_manager.gd` (state machine, scoring), `director.gd`
  (spawning and difficulty), `game_mode.gd`, and `targeting.gd` / `shootable.gd`
  (analytic ray hit tests, with no physics bodies needed). A campaign stage
  (`stage.gd`) is a game mode with a goal and star thresholds, so the same
  code runs both; `campaign.gd` lists the stages and decides which are open.
* `ui/`: 3D menus (`menu.gd`, `button_3d.gd`, and `star_row.gd` for the
  stars), the arrow HUD, the floor radar, and the announcer.
* `fx/fx.gd`: pooled explosions, sparks, shockwave rings, confetti, fireworks,
  score popups, and the score orbs, whose ribbons are `Trail3D` nodes (new in
  Godot 4.8).
* `fx/juice.gd`: the game-feel conductor. It runs hit-stop (slow motion in
  real time, so tracking and trigger pulls are unaffected) and publishes the
  combo "heat" and floor shockwaves as global shader parameters (declared
  under `[shader_globals]` in `project.godot`), which any shader can read.
* Autoloads: `Sfx` (pooled 3D audio and music) and `Save` (settings and best scores).
* `lab/`: the Experimental Lab. `lab.gd` hosts the prototypes and owns what
  they share (the EXIT button, energy orbs, beams and lightning bolts);
  `experiment.gd` is the base class, and each `lab_*.gd` is one prototype.
  While one runs the game is in its own `LAB` state, where shot bots give
  their effects but no score, so the prototypes use the real dome, bots and
  blasters without touching the game's rules.

Adding a stage means adding a `Stage` to the list in `scripts/game/campaign.gd`.
The smoke test then plays it.

Adding a weapon means writing another `Blaster`-like node that calls
`Targeting.instance.cast()` and `target.on_shot()`.

Adding a prototype to the lab means writing a script that extends
`Experiment` (set its title and blurb, override `begin`, `end` and `tick`) and
adding it to the list in `Lab._create()`. Its card and its way out come for
free.

## What's next

* [docs/campaign-plan.md](docs/campaign-plan.md): the plan for the campaign.
  Chapter 1 is built; chapter 2 is next.
* [docs/ideas.md](docs/ideas.md): a grab-bag of everything we could add
  (modes, bots, replay value, presentation), with rough effort for each.
  Nothing in it is committed to.

## Credits

See [CREDITS.md](CREDITS.md).

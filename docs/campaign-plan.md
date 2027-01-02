# Campaign plan

What to build if the campaign is the spine of the game.

**Status: agreed in outline on 2027-01-01, after the first playtest in a
headset.** It was written on 2026-12-30 from the ideas in
[ideas.md](ideas.md), before anyone had played the game in VR. The playtest
changed it in the ways listed next; where that section and the rest of the
document disagree, that section wins. The numbers (stage counts, effort) are
still starting points to argue with.

## Playtest, 2027-01-01

Blitz and all five lab prototypes were played in a headset, by more than one
player.

What came out of it:

- **Bots were hard to find.** A bot's hatch looked much like an empty one,
  the arrows were hard to follow, and with bots all around and overhead
  there was not enough time to find them. Bombs were easy to see.
- **Mega-Mole** works, but is too easy. It would do as a first boss.
- **Serpent** was the favourite, and too easy. The dome is a distraction in
  it.
- **Arsenal:** weapons belong in the main game, as power-ups or rewards. A
  different weapon in each hand would be interesting, and so would more
  weapons (one idea: switch a hatch off for a while).
- **Dodge!:** orbs fired from behind hit you without warning. The dodge
  itself felt slightly tight.
- **Bot Choir:** nothing to change for now.

What that changes in this plan:

- **How much of the dome is live is the main difficulty setting**, per
  stage: both the arc in front of you and how many rows up it goes. Chapter
  1 uses about 120° with nothing overhead. The whole dome is a late-game
  event. (The first step is built: see `GameMode.reach`.)
- **Bosses come first, not last.** Mega-Mole is the chapter 1 finale, much
  as it is. Later bosses are harder.
- **Serpent is a stage type**, played with the dome powered down. It gets a
  tail-first rule, a less regular path and a much higher length cap.
- **Power-ups are in**, after chapter 1 works without them: a carrier bot
  drops a timed weapon, which goes to the hand that shot it.
- **The Shooter only fires from hatches in front of you**, with a slightly
  wider dodge window than the prototype's.
- **Three chapters first**, not five.

Order of work, replacing the table further down:

1. A readability pass: beacons behind hatches with a bot out, longer
   up-times, no favouring of hatches behind the player, and the dome's reach
   as a setting. (Built, and waiting for a second playtest.)
2. The stage framework and chapter 1, using only today's bots and ending in
   Mega-Mole. (Built, and waiting for a playtest: see below.)
3. Chapter 2 onward, one at a time: the Serpent stage, the first power-up,
   the Shooter.

## What is built

The stage framework and chapter 1, "Power On": six stages, one of each kind
in the table under "Stage types" plus a second score rush, ending in
Mega-Mole. The README lists them.

Decisions made while building it, each easy to change:

- **A stage opens when the one before it is completed.** This answers open
  question 1 for stages. How chapters open is not decided, because there is
  only one.
- **Results show the stars and the one measure they are given for**, not the
  score (open question 3), except in a score rush, where the two are the
  same thing.
- **A bot that gets away in "clear the board" comes back**, so the first
  stage cannot be lost.
- **Every stage has a fixed seed**, so the order of its bots is the same on
  each attempt.
- **The boss fight still runs in the lab's code**, with the boss kept within
  40 degrees of straight ahead. It cannot be paused yet, only left.

Not tuned: every star threshold is a guess, made from what the test's
aimbot scores. The aimbot gets three stars everywhere, which proves only
that each stage can be finished.

## The idea

A campaign of 30 short stages in 5 chapters. Each chapter adds one or two new
bots, a new look for the arena, and ends in a finale. Each stage takes one to
two minutes, has one clear goal, and awards up to three stars. Everything else
in the game either feeds the campaign or replays it differently.

Today's three modes (Blitz, Survival, Zen) stay as they are, under **Arcade**.

## Why the campaign

Sorting the grab-bag by how each idea relates to a campaign:

| Relation | Ideas | What that means |
| --- | --- | --- |
| Feeds it | New bots, bosses, themes, tutorial, unlockables | Each one makes the same game deeper |
| Reuses it | Mutators, difficulty tiers, clear-the-board | Replay a stage differently; little new content needed |
| Stands apart | Rhythm, colour match, endless with upgrades | Each is close to its own game and pulls the identity elsewhere |

So a campaign gives most of the list a place to live, and tells us what to
leave out.

## What the player sees

- **Main menu:** CAMPAIGN, ARCADE, OPTIONS, QUIT.
- **Campaign:** pick a chapter, then a stage. Each stage shows its goal and
  the stars earned so far.
- **A stage:** a short briefing ("Clear all 20 bots. Don't shoot the bombs."),
  the countdown, the stage, then results with stars and a NEXT STAGE button.
- **Arcade:** Blitz, Survival and Zen, available from the start.

## Chapters

Five chapters of six stages: five regular stages and a finale.

| # | Working title | New here | What it teaches | Dome |
| --- | --- | --- | --- | --- |
| 1 | Power On | Normal, golden and armored bots (all exist) | Aiming, combos, using both hands. The first two stages are the tutorial | Front only |
| 2 | Handle With Care | Bombs and medics (exist), **Splitter** (new) | Holding fire, lives, reacting fast | Front and sides |
| 3 | Wait For It | **Shielded** and **Chain** (new) | Timing and shooting in order | Front and sides |
| 4 | Incoming | **Shooter** (new) | Moving your body, watching all around | All around |
| 5 | Blackout | **Jammer** (new), everything mixed | Choosing what to deal with first | All around |

The dome already powers up in three steps (front, sides, all around), so the
"Dome" column uses what exists.

## Stage types

Every stage is one of these. The first two are today's Blitz and Survival
rules with a fixed length.

| Type | Goal | Stars measure |
| --- | --- | --- |
| Score rush | Reach a score before time runs out | Score |
| Hold out | Survive a fixed time with limited lives | Lives left |
| Clear the board | Destroy a fixed layout of bots | Time taken |
| Sharpshooter | Destroy the bots with a limited number of shots | Shots left |
| Finale | A long mixed stage at first; a boss fight later | Depends on the fight |

## Stars

- **One star** for completing the stage's goal. **Two and three** for doing
  it better, on the single measure in the table above.
- **Stars never reward playing longer.** Every stage has a fixed length or a
  fixed set of bots. This is the same reasoning that removed the rank from
  Zen: a grade should not tell someone they did not play long enough.
- **Proposed: progress is gated by completing stages, not by stars.** The
  next chapter opens after finishing four of the six stages in the current
  one. Stars buy cosmetics and mutators, so nobody is stuck replaying a stage
  they find hard. This is an open question (see the end).

## The five new bots

Chosen so that each asks for a different skill. The other three ideas
(decoy, stealth, drones) stay in the grab-bag.

| Bot | Behaviour | Skill | What it needs that does not exist yet |
| --- | --- | --- | --- |
| Splitter | When shot, two small fast bots pop out of neighbouring hatches | Speed | Spawning on death; a small bot variant |
| Shielded | Hides behind a shield and peeks out; only the peek can be shot | Timing | A vulnerable window; a clear "now" signal |
| Chain | Two to four linked bots that must be shot in order | Sequencing | Link visuals between hatches; an order rule and a penalty |
| Shooter | Fires a slow, visible projectile at you. Shoot it down or lean out of the way | Movement | Projectiles, and detecting a hit on the player |
| Jammer | Shuts down a section of hatches or one blaster until destroyed | Priorities | Disabling hatches or a blaster, and showing that clearly |

Why not the others, for now:

- **Drones** fly outside the hatches, which is a new movement system.
- **Stealth** relies on positional audio, which nobody has listened to yet.
- **Decoy** is cheap and could be added late as spice.

## Replay

- **Mutators** unlock as chapters are finished and apply to any stage or
  Arcade mode: double speed, no misses allowed, bombs everywhere, tiny bots,
  one blaster only.
- **Difficulty tiers** are the same stages with tighter star thresholds.
- **Colour match** (each bot must be shot with the matching hand) is the one
  standalone idea worth trying, as a mutator or a stage twist in chapter 3
  rather than as a mode of its own.

## Bosses

Bosses are the most expensive item here, so finales start as long mixed
stages and are replaced by boss fights one at a time. The campaign is
complete and shippable with zero bosses; each one added is a bonus.

## What we would have to build

Grounded in how the code works today.

| Piece | Today | Needed |
| --- | --- | --- |
| Stage rules | `GameMode` holds duration, lives, ramp time and a few switches. Which bots appear, and how often, is written into `Director._pick_kind` | A stage definition as data: goal type, length, lives, shots, which bots and their odds, how much of the dome, star thresholds, briefing text |
| Scripted moments | The spawner is random, plus three random events. It already has a queue of timed spawns, which the events use | Let a stage script that queue ("at 12 seconds, a ring of splitters") |
| Repeatable stages | The spawner is seeded randomly each run | A fixed seed per stage, so every attempt is the same stage and star goals are fair. It also makes tests repeatable |
| Progress | The save file holds settings and one best score per mode | Stars and best result per stage |
| Stage select | The menu has main, results, pause and options | Chapter and stage panels; results that show stars and NEXT STAGE |
| Bot behaviour | One state machine in `bot.gd` with a handful of per-kind branches for five kinds | Room for five more kinds with very different behaviour. Worth splitting behaviour per kind before adding them |
| Checking stages | The smoke test plays Blitz, Survival and Zen with an auto-aiming player | Have it play every stage, to prove each can be finished and to report its score against the star thresholds |

## Order of work

Each step ends with something playable.

| Step | What | Effort |
| --- | --- | --- |
| 0 | Play what exists in a headset. Aiming feel and slow-motion comfort decide a lot of what follows | S |
| 1 | Stage framework, stage select, stars, saving, and chapter 1 using only today's bots | M |
| 2 | Chapters 2–5, one at a time, each with its new bot or bots | M each |
| 3 | Mutators and difficulty tiers | S–M |
| 4 | A theme per chapter | M for the first, less after |
| 5 | Bosses, replacing finales one at a time | L |
| 6 | Unlockables, tutorial polish, party mode | S–M each |

Step 1 is the test of the whole plan: it proves the spine with no new bots.
If chapter 1 is not fun, the rest of this document needs rethinking before
more is built.

Added up, steps 1–4 are very roughly two to three months of focused work, and
that is before tuning. See the first risk below.

Selling it still needs the items under "Needed to sell it at all" in
[ideas.md](ideas.md): builds, in-game credits, a seated mode, performance
work, store art.

## Left out on purpose

| Idea | Why |
| --- | --- |
| Rhythm mode | Its own game. Revisit after launch |
| Endless with upgrades | Its own game, and large |
| Daily challenge, online leaderboards | Depend on which store we pick |
| Defend the core | Could become a stage type later; not needed for the first 30 stages |
| Power-ups, charge shot, overdrive | Change how every stage is balanced. Add after the stages exist, or not at all |
| Decoy, stealth and drone bots | See the bot section |
| Music layers, announcer voice | Polish; no effect on structure |

## Risks

- **Tuning is the real cost.** Thirty stages are mostly data, but each one
  has to be played in a headset, adjusted and played again. The effort
  figures do not include that.
- **None of this has been played in VR.** Step 0 comes first for that reason.
- **The Shooter asks players to move.** That conflicts with a seated mode.
  Shooting the projectile down must always be enough.
- **Performance on a standalone headset is not measured.** More bots,
  projectiles and effects make it tighter.

## Open questions

1. Should chapters open by completing stages (proposed) or by collecting
   stars?
2. Are 5 chapters of 6 stages the right size, or is a smaller first release
   (3 chapters) better?
3. Do campaign results show stars only, or stars and the score?
4. Is colour match worth a prototype during chapter 3?
5. Which store first? It decides leaderboards and the daily challenge.

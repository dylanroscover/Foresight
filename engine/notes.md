# Foresight engine, first real version (started 2026-11-29)

A C++ port of the live run in `sndviz-lab\scripts\demo_live.py`, wrapped in a TouchDesigner operator.
Port, not redesign: the algorithm and its constants stay as frozen in `sndviz-lab\demo\notes.md`.
A bug found in the Python while porting is logged here and fixed on both sides.

Nothing here is committed. `engine/` is listed in `.git/info/exclude`.

## What it publishes (every name is a placeholder; the plan's interface is not approved)
The four things the owner approved, plus tempo, beat phase and the engine's own time. From 2026-12-14 also the
phrase, the warning before a big moment and its verdict, big moments and surprise.

| Channel | What it is |
|---|---|
| `time` | seconds of audio heard since the last reset |
| `bpm` | the tempo the clock holds now |
| `beat` | 1 on the cook in which a beat landed, else 0 |
| `beat_phase` | 0 at a beat, rising to 1 at the next |
| `beat_next` | seconds until the next beat |
| `beat_in_bar` | 1 to 4 |
| `bar` | bars counted since the clock started |
| `bar_moves` | times the automatic finder moved the bar start since the last tap or reset |
| `hit_low`, `hit_mid`, `hit_high` | size of the biggest hit that became known in this cook, else 0 |
| `hit_low_strength`, `hit_mid_strength`, `hit_high_strength` | how hard that hit was, before position and novelty |
| `tension` | 0 to 1 |
| `lost` | seconds of audio the engine was not given (TouchDesigner hands over at most 0.2 s per cook) |
| `phrase_bar` | 1 to 8: the bar in the eight-bar phrase; 0 until a bar is counted |
| `phrase_next` | seconds until the next phrase is expected to start |
| `phrase_moves` | times the automatic finder moved the phrase start since the last tap or reset |
| `warning` | 1 while the listener expects a big moment on the coming phrase start |
| `warning_next` | seconds until that moment; 0 from its beat until the verdict, 0.15 s later |
| `moment` | a big moment landed on a bar start: its size when it first counted as big (0.45 or more), on that cook, else 0 |
| `confirmed` | the size that landed where a warning said, on the cook of the verdict, else 0 |
| `cancelled` | 1 on the cook in which a warning came to nothing |
| `surprise` | how hard, times how new for its place in the bar, summed over the hits known in this cook |

Parameters: `Audio` (CHOP), `Active`, `Reset`, `Tapbar`, `Tapphrase`, `Autobar`.

Not in this version: pan, any model, a way to say "there is no beat".

## The tap (a new rule; there is no Python reference for it)
- `Tapbar` says "this is beat one". It snaps to the nearest beat: a tap in the first half of a beat means that
  beat, a tap in the second half means the next one.
- A tap replaces the automatic answer. The votes gathered so far are dropped and the tapped position is credited
  with 4.0, which is two full votes. The automatic finder then needs more than 6.0 in fresh votes for another
  position to move it (its usual "half as much again" rule).
- With `Autobar` off, votes are still gathered but only a tap moves the bar start or the phrase start.
- `Tapphrase` (2026-12-14) says "a phrase starts here". It does what `Tapbar` does, and the tapped beat also
  becomes the first beat of the first bar of an eight-bar phrase, credited with 4.0 the same way.
  `phrase_moves` counts automatic moves of the phrase start since.
- `bar_moves` counts automatic moves since the last tap or reset, so "how often do I have to tap" is a number.
- Tested on a made-up song with known bars: a tap on the right beat early, and a tap on a wrong beat on purpose.

## Pass marks for the port, written before the first comparison
The C++ core is fed the same file as `demo_live.live_pass` and compared stage by stage, in this order.
A stage that misses its mark is fixed before the next one is looked at.

1. Hit curves (low, mid, high): every frame within 0.001 of Python's, or within 0.1 % where the value is above 1.
2. Hits picked: the same hits (same frame) for at least 99.8 %, strengths within 0.001.
3. Beats: the same number of beats, each within 0.5 ms, tempo within 0.01 bpm, and the same beat number,
   bar and phrase bar on at least 99.5 % of beats.
4. Hit sizes: within 0.001 on at least 99.5 % of matched hits.
5. Tension: every frame within 0.005.

Then:
- Block sizes: the same file fed in 735-sample blocks, in ragged blocks up to 8,820 samples, and all at once
  must give identical output.
- The 29 checks of `demo_live_selftest.py` and its cut-short test, run against the C++ core.
- 48 kHz: the made-up song at 48 kHz must pass the same truth checks (there is no Python reference at 48 kHz).

Floating point: Python does its transforms in 32-bit, the core in 64-bit, so values agree to about six digits,
not bit for bit.

## Results of the port (2026-11-29)

Compared with `sndviz-lab\scripts\engine_parity.py` on Art Now and the five made-up songs, at 44.1 kHz.
All five stages were within their marks on the first run, on all six files:

| Stage | Art Now (493 beats, 3,931 hits) |
|---|---|
| Hit curves | worst difference under 0.00001 |
| Hits picked | the same 3,931 hits |
| Beats | the same 493 beats, each within 0.0005 ms, same beat number, bar and phrase bar on all |
| Hit sizes | within 0.001 on all |
| Tension | within 0.005 on every frame |

Other checks (`sndviz-lab\scripts\engine_checks.py`):
- Block sizes: identical output in 735-sample blocks, ragged blocks up to 8,820 and all at once (Art Now and the tempo-change song).
- The made-up song checks: 28 of 29 pass against the core. The one that does not is arming, which is not ported.
- 48 kHz: the base and fast songs, resampled to 48 kHz, pass the same checks.
- The tap: a right tap at 6.5 s holds to the end; a tap 0.17 s early still lands on the bar start; a wrong tap at
  30.9 s is followed, then taken back by the finder 28 s later (one automatic move counted); with the finder off
  a wrong tap stays wrong, as asked.

One difference from the Python that did not show up in any file: Python sizes a hit with the newest beat whose
time is before the moment the hit was known. The core uses the newest beat it had fired by then. The two differ only
when a refit moves a beat more than one frame into the past, and then Python is the one looking ahead, by up to 12 ms.

### Cost, outside TouchDesigner (rough: two other TouchDesigner instances were running on this PC)
Per block of 735 samples, which is one cook at 60 frames a second, on Art Now:
- first build: median 0.31 ms, 99th percentile 6.9 ms, worst 19.3 ms. The once-per-beat grid fit did 217,000
  lookups through a ring buffer.
- after copying that stretch of the curve out of the ring once per fit:
  mean 0.39 ms, median 0.33 ms, 99th percentile 1.6 ms, worst 3.6 ms.
- after also skipping grids that cannot win, and matching the tempo curve against itself with two transforms
  instead of 817,000 multiplications:
  mean 0.32 ms, median 0.31 ms, 99th percentile 0.98 ms, worst 2.6 ms. That is 2.0 % of real time.

None of the three changes alters a number: all six songs were compared again after the last one and every stage
is within its mark, and the block-size, made-up-song, 48 kHz and tap checks pass.

## In TouchDesigner (2026-11-29, lab project, 60 fps; rough: other TouchDesigner instances were running)
The operator loads, shows its 16 channels and its parameters with help text. Art Now's `mix.wav` was played
through an Audio File In CHOP and the channels recorded for the whole song (`sndviz-lab\demo\art_now\td_run.npy`,
compared by `scripts\engine_td_compare.py`, output in `demo\art_now\td_compare.txt`):
- 493 beat pulses against 492 beats offline. A pulse comes 11 ms after its beat (median), 2 to 19 ms for most.
- Hits: low 1,116 against 1,117 offline, mid 1,396 against 1,396, high 1,371 against 1,413.
- `lost` stayed 0. TouchDesigner dropped a frame 126 times in 4 minutes on this loaded PC; the audio still arrived.
- Cook time of the operator: mean 0.61 ms, median 0.56 ms, 99th percentile 1.7 ms, worst 16.3 ms (6 of 14,314
  cooks over 8 ms). Offline the worst was 2.6 ms, so the long ones are probably the busy PC; not shown.
- NOT matched: beat-in-bar agreed with the offline run on only 79 % of cooks and tension differed in places.
  The player hands over about 36 ms of silence before the file starts and the exact amount is unknown, so
  the two runs did not hear the same samples. That the bar count changes with a few milliseconds of shift is
  itself a finding: the bar finder is fragile. To prove the operator equals the offline core inside
  TouchDesigner, it needs a way to dump the audio it was given.

Two things learned the hard way: a Record CHOP only keeps the timeline's length, and a Trail CHOP records
nothing unless something pulls on it each frame (a Null CHOP with Cook Type `always` does). A paused timeline
stops the Audio File In.

## The test component (2026-12-14, lab project, 60 fps, no other TouchDesigner running)
`td\foresight_test.tox`: audio in (a file or this computer's audio input), the operator, and one test panel
(`td\panel_pixel.glsl`). Built by `sndviz-lab\scripts\td_fs_build1.py`, `td_fs_build2.py`, `td_fs_build3.py`,
the notes around its groups by `td_fs_layout.py`, saved by `td_fs_save.py`. Viewer Smoothness on the Foresight
TOP is `nearest` (owner's note). The component's `Tap Beat One`, `Reset Listener` and `Restart` reach the
operator through `td\panel_callbacks.py`; `Find Beat One` (since renamed `Find Bar and Phrase`) drives the operator's toggle.

Checked in TouchDesigner. For the tap and the stall the expected result was written before the run. The audio
output was muted for all of it, so nothing here was heard through speakers.
- Tap: `Tap Beat One` on the component, pressed early in a beat counted 3. Expected: that beat reads 1, the
  count goes on from it, `bar_moves` returns to 0. Got: 1, then 2 a beat later, `bar_moves` 4 to 0. Same
  result after loading the saved file into a fresh project.
- Stall: the main thread held for 0.5 s. TouchDesigner hands over at most 0.2 s, so about 0.3 s should be
  lost. Got: `lost` rose by 0.342 s and the listener's clock fell 0.33 s behind the wall clock.
- A capture of the panel, a short stall: nothing lost, `lost` unchanged. The first capture after building
  cost 0.119 s once.
- Timeline paused for 1.4 s, the case the `lost` counter was fixed for: no audio arrives, the listener's time
  stands still, `lost` stays 0, and it carries on when the timeline runs again.
- `Play` off for 0.9 s: `lost` unchanged. The paused player keeps handing over silence (peak 0), so the
  listener's time goes on and it keeps counting beats at the last tempo. How long it keeps counting in
  silence was not checked.
- `Play` on after 334 s paused: 12 s later it read 125.0 bpm, bar 7, tension 0.003, `lost` 0.
- Live input: this PC's default input, one channel, at 44,100 Hz and at 48,000 Hz. No warning, the listener's
  clock keeps wall time, `lost` stays 0. A change of rate restarts the listener. Opening the device cost one
  cook of 187 ms. No music was played into the input, so beat tracking on live input is not tested.
- Restart: the file returns to its beginning and the listener's time to 0.
- Fresh load: TouchDesigner quit without saving, the lab project relaunched, the tox loaded. No errors or
  warnings, the operator's `Audio` and `Find Beat One` settings survived, the panel renders, the tap works.
- Cost: two undisturbed runs with the song playing, 40 s and 60 s (Envoy's `run_soak_test`). The tool's
  verdict was FAIL both times, for 11 dropped frames in each run (0.46 % and 0.31 % of frames; its limit is
  0.1 %). 60 fps otherwise, the whole component 1.2 to 1.4 ms per frame. In the second run all 11 fell in the
  first 2 seconds and none in the other 58; in the first run all 11 fell in the first 20 seconds. The same
  count at the start of both runs suggests the start of the run itself, but that is a reading, not shown.
  Unexplained: the mean frame time was 7.2 ms in the first run and 13.8 ms in the second, with nothing changed.

Two layout facts found on the way: a CHOP to TOP lays channels out as rows with the first channel at the
bottom, and a GLSL TOP takes its input's pixel format unless told otherwise (a one-channel input gave a
grey panel).

## A track menu (2026-12-14, late)
The owner watched the panel with sound and wanted to try other tracks.

So that tracks can be changed without a file dialog, the component has `Tracks Folder` and a `Track` menu
that lists it (`folder_tracks`, a Folder DAT). `Track` is bound to `File`: it shows what `File` holds and
writes to it. Any change of `File` now starts the track from its beginning and resets the listener.
Checked in TouchDesigner, muted: the hardstyle track picked through `Track`; `File` followed, the listener's
time went from 48.3 s back to 8.0 s at the first read and it held 150.0 bpm; no errors or warnings. The
panel's readout now starts with the track's file name.
Saved, then checked from a clean start (TouchDesigner quit without saving, relaunched, the file loaded):
the menu lists the 15 tracks, no errors or warnings; the reggae track picked through `Track` restarted the
listener and it held 90.0 bpm 16 s later. The menu was driven by setting the parameter from a script, not
by clicking it, and with the sound off.

Two traps: a custom parameter's menu source resolves `op('name')` from the component's parent network, so
the child is `me.op('name')`; and a Folder DAT whose docked callbacks DAT is deleted warns until its
`Callbacks DAT` parameter is cleared.

`sndviz-lab\tracks_moments.tsv` (`scripts\tracks_moments.py`) lists per track when the core, with no tap, warned
of a big moment and whether one landed. A guide for listening: the same track in TouchDesigner starts a few
hundredths of a second later and its count can come out differently.

## Still open
1. Beat tracking on live input with music coming in, and the sound through speakers: `Picture Delay`'s
   default of 100 ms is a guess until someone watches and listens.
2. How long the listener keeps counting in silence, and whether `Play` off should stop it (owner's call).
   Related, from the genre run: it has no way to say "there is no beat" and warns on beatless music.
3. Proof that the operator equals the offline core inside TouchDesigner needs a dump of the audio it was given.
4. The lab project is never saved; the build scripts rebuild the component.
5. Without a tapped phrase start, 39 of 47 warnings over 16 tracks were cancelled. The phrase finder, not the
   warning rule, is the weak part: with the phrase tapped on Art Now both warnings were right.
6. Drum and bass at 170 bpm was tracked at 113, two thirds. Hip hop and bossa nova agree poorly at the
   right tempo. Not looked into.
7. Nobody has listened to the fifteen test tracks, so every genre number is agreement with another tracker.
8. A cancelled warning was produced in the test program only, not in TouchDesigner.
9. With the new panel a single frame drops every 20 to 30 seconds (5 in 88 s). The cause was not looked for.
To resume: launch `sndviz-lab\sndviz-lab.1.toe`, `python scripts\td_up.py` prints its Envoy port, then
`scripts\td_fs_load.py` loads the saved component (muted; `td_fs_handover.py` leaves it paused with sound on).

## Key moments (2026-12-14): pass marks, written before the first run
Added to the core: the phrase position as an output, the warning (`arm_live` in `demo_live.py`: tension over
0.6 within four beats of the expected phrase start), its verdict 0.15 s after that beat (a moment of size 0.45
or more landed there: confirmed, else cancelled), big moments on a bar start, surprise, and a tap for the
phrase start. The warning is a port and has a Python reference. The phrase tap is new and has none.

1. Warnings: on all six files the core gives the same warnings as Python: same number, start and expected
   time within 1 ms, landed size within 0.001, same verdict. Python gives none on Art Now, so the made-up
   songs carry this check.
2. All 29 made-up-song checks pass against the core (the 29th is the warning before the return at bar 33).
3. Block sizes: warnings and big moments identical in 735-sample blocks, ragged blocks and all at once.
4. Phrase tap on the made-up song: after a tap on a true phrase start, every later bar carries the right
   bar-in-phrase number; a tap on a wrong bar with the finder off stays wrong; with the finder on, the count
   follows the wrong tap first.
5. Nothing that passed before changes: the five stages on all six files, 48 kHz, the bar tap.

Expected on Art Now, heard live with the phrase start tapped on bar 1 (not a pass mark): warnings before
bars 17 and 81, both confirmed. Live tension crossed 0.6 only about 0.3 s before bar 17 in the Python run,
so that warning should come well under one beat ahead.

## Other genres (2026-12-14): what I expect, written before the run
Fifteen openly licensed tracks in `sndviz-lab\tracks\` (listing with licences in `sndviz-lab\tracks.tsv`), each
run through the core by `sndviz-lab\scripts\tracks_run.py` and compared with Beat This!, an offline tracker
that hears the whole file. Agreement, not accuracy: that tracker is not ground truth and nobody has listened.
The listener was tuned on made-up songs and has heard one real song, Art Now.
- Hardstyle 150 and psytrance 135 (four on the floor): beats agree on over 90 % at the right tempo.
- Drum and bass 170, dubstep 140: the tempo may come out at half; the grid is then the same one, with every
  second beat. Hip hop 90 and bossa nova 90: right tempo.
- Reggae: the beat may sit on the offbeat (agreement near zero with the tempo right).
- Rock, funk and jazz with players: lower agreement than the electronic tracks; how much lower I do not know.
- 6/8 at 73 and 3/4 at 80: the listener counts four beats to the bar, so bar starts are wrong by design.
- Ambient and solo piano: there is no steady beat to agree on. The listener has no way to say "no beat" in
  its outputs yet and will report a tempo anyway.
- Bar start (the offline tracker's bar starts that the listener also calls beat one, chance 25 %): Art Now
  heard live got 46 %; I expect nothing better on average.
- Warnings without a tap: few or none, as on Art Now.

## Key moments: results (2026-12-14)
All five pass marks met, on the first run (`engine_parity.py` on the six files, `engine_checks.py`):
- Warnings match Python on all six files. The four made-up songs that have a warning before their return give
  the same one (start, expected time, landed size 0.89 to 1.0, confirmed); the tempo-change song and Art Now
  give none in either.
- 29 of 29 made-up-song checks pass against the core. The 48 kHz songs pass too.
- Block sizes: warnings and big moments identical.
- Phrase tap on the made-up song: after a tap on a true phrase start at 16.4 s, 111 of 111 later beats carry
  the right bar in the phrase and the right beat number, with no automatic move. A tap on a wrong bar with the
  finder off stays on all 103 later beats. With the finder on, the wrong tap was followed and was still in
  force when the song ended 55 s later: the finder did not take it back.
- Nothing that passed before changed.

Art Now through the core, heard live:
- No tap: no warning; 4 bar moves, 4 phrase moves. From 0:33 to 2:17 its big moments sit 1.46 s after the
  whole-song bar lines, because it counts the bar from another beat there.
- One phrase tap on the bar that starts 16.35 s in: warnings before whole-song bars 17 and 81, both
  confirmed (landed 0.64 and 0.88), as expected. They came 1.25 s and 0.59 s ahead; I had expected the first
  to come well under one beat ahead, and it came 2.6 beats ahead. No bar or phrase move for the rest of the
  song. The four phrase starts the whole-song run rated biggest (bars 17, 33, 65, 81) are all among its 15
  big moments.
- A phrase tap one beat early on purpose (15.90 s): one warning, for the last beat of the bar before the big
  moment, cancelled (nothing landed there). This is the only cancelled warning any test has produced.

In TouchDesigner (lab project, 60 fps, audio output muted, the component's own `Tap Phrase Start` pulsed
16.45 s after `Restart`): warning up from 30.05 s to 31.93 s of listener time, first shown 1.73 s ahead; the
phrase start beat at 31.78 s; `moment` 0.617 at 31.82 s; `confirmed` 0.638 at 31.93 s; no `cancelled`; no bar
or phrase move; `lost` 0. Two pictures of the panel were taken, one during the warning and one on the
landing. The cancelled case was not run in TouchDesigner.

Fresh load: TouchDesigner quit without saving, the lab project relaunched, the saved `tdoresight_test.tox`
loaded. No errors or warnings, 25 channels, the operator's `Audio` and finder settings survived, the panel
renders. The same tap run again there: warning from 30.50 s to 31.90 s (first shown 1.24 s ahead), `moment`
0.583 at 31.78 s, `confirmed` 0.605 at 31.90 s, no move, `lost` 0. The operator and component files from
before this change are kept in `build\` as `*.before_moments.*`.

The test panel was redrawn for this (`td\panel_pixel.glsl`): a dial for the phrase, a ring that lands on
the disc at the warned moment, rings outward on a big moment, and a strip with the last eight seconds and,
right of the now line, the coming beats, the next phrase start and the warned moment. A Trail CHOP keeps the
history and a Trigger CHOP turns the one-cook pulses into fades. One trap: the Info CHOP has a channel of
its own called `warnings`, so a scope of `warning*` shifts every row after it.

Cost with the new panel (two undisturbed runs with Art Now playing, 30 s and 60 s, Envoy's `run_soak_test`):
verdict FAIL both times, for 15 dropped frames of 1,799 and 14 of 3,600. Twelve fell in the first second of
each run, as in the earlier runs. After that first second, 3 single frames dropped in 29 s and 2 in 59 s;
the old panel dropped none in 58 s, in one run. Not looked into. 60 fps otherwise. The whole project cooked
in 1.5 to 1.6 ms of CPU and 0.26 to 0.28 ms of GPU time per frame.

## Other genres: results (2026-12-14, one run, nothing changed after; full table in `sndviz-lab\tracks_run.tsv`)
Per track, counted from 20 s in: the tempo the offline tracker and the listener hold, the share of the
listener's beats within 35 ms of an offline beat (chance is 13 to 19 %), the share of the offline tracker's
bar starts the listener also calls beat one (chance 25 %), and warnings confirmed / cancelled with no tap.

| Track (genre as tagged, stated tempo) | Offline bpm | Listener bpm | Beats agree | Bar starts agree | Warnings |
|---|---|---|---|---|---|
| Art Now (techno, 125) | 125.0 | 125.0 | 98.9 % | 5 % | 0 / 0 |
| Keep The Party Rocking (hardstyle, 150) | 150.0 | 150.0 | 99.5 % | 75 % | 1 / 1 |
| The Beach (psytrance, 135) | 136.4 | 135.0 | 88.8 % | 76 % | 1 / 5 |
| The Game Has Changed (electronic, 135) | 136.4 | 135.0 | 97.4 % | 76 % | 0 / 3 |
| Straight Outta Gal'ton (drum and bass, 170) | 166.7 | 113.3 | 51.7 % | 4 % | 1 / 0 |
| Chaos and Raindrops (dubstep, 140) | 71.4 | 140.0 | 57.1 % | 80 % | 0 / 3 |
| eighteen pieces (hip hop, 90) | 90.9 | 90.0 | 61.1 % | 0 % | 0 / 0 |
| Change My Mind (rock, none stated) | 136.4 | 136.0 | 96.8 % | 62 % | 0 / 1 |
| We the People (reggae, 90) | 90.9 | 90.0 | 100.0 % | 36 % | 0 / 0 |
| Afrunk (funk, none stated) | 115.4 | 115.9 | 83.7 % | 34 % | 3 / 2 |
| Coin of the Realm (jazz, swing, 110) | 111.1 | 110.0 | 75.8 % | 71 % | 0 / 0 |
| 1973 (6/8 at 73) | 142.9 | 146.0 | 96.9 % | 23 % | 0 / 1 |
| Focus on Love (3/4 at 80) | 157.9 | 159.9 | 66.0 % | 5 % | 2 / 3 |
| Exurb (ambient) | 71.4 | 137.2 | 1.5 % | 0 % | 0 / 4 |
| Goldberg Aria (solo piano) | 41.7 | 180.3 | 7.7 % | 5 % | 0 / 15 |
| Tanto Ruido (bossa nova, 90) | 130.4 | 130.0 | 24.2 % | 6 % | 0 / 1 |

Against what I expected:
- Right: hardstyle over 90 %. The 6/8 and 3/4 tracks have wrong bar starts, by design. The ambient and
  piano tracks get a tempo anyway (137 and 180 bpm) with no agreement.
- Close: psytrance at 88.8 %, just under my 90.
- Wrong, worse: drum and bass came out at 113 bpm, two thirds of 170, not half. That is a different grid.
- Wrong, worse: hip hop holds the right tempo but only 61 % of beats agree. Bossa nova: both trackers say
  130 bpm against the 90 stated, and only 24 % of beats agree, so the two sit on different pulses.
- Wrong, better: reggae did not slip to the offbeat (100 %). Rock agreed on 97 %.
- Wrong: I expected bar starts no better than 46 %. The four-on-the-floor tracks and the dubstep got 75 to
  80 %, jazz 71 %, rock 62 %. Art Now got 5 % by this measure: the offline tracker's raw bar starts there are
  the ones it split 77 to 50 on, so the reference is itself unsure.
- Wrong: I expected few or no warnings without a tap. There were 8 confirmed and 39 cancelled over the 16
  tracks, 15 of the cancelled on the piano piece alone. Without a tapped phrase start a warning came to
  nothing five times in six, and on music with no beat the listener still warns.
- Dubstep: the listener holds 140 where the offline tracker holds 70; half its beats sit on offline beats
  and 89 % of the offline beats have a listener beat.

Not known: whether any confirmed warning or big moment falls where a person would hear one. Nobody has
listened to these tracks, and the licences of two carry open questions (see `tracks.tsv`, notes column).

## Outputs and attributes (2026-12-15): what is being built, and the pass marks, written before any run
The owner asked for the outputs of the original design and a sharper panel.
I read that as a go on the plan's section 4 (data texture and shader include, channels, event list, points,
Python) and on the first attribute set of section 2, both of which he had not approved before. Left out:
attack time per sound, melody, form, mood, models, the forecaster, `Meter`, `Phrasebars` and the tempo
range (they cut into the frozen four-beat clock).

Baseline before the change (Art Now, muted, 30 s, Envoy's soak): FAIL, 12 frames dropped of 1,801, all in
the first second (the run's own restart); none in the other 29 s. The whole old panel is kept in `build/` as
`*.before_outputs.*`.

New in the core, none of it a port of the Python, so each has a made-up signal with a known answer
(`sndviz-lab/scripts/engine_attr.py`). Pass marks:
1. Nothing old moves: `engine_parity.py` on the six files and `engine_checks.py` (29 of 29, block sizes, 48 kHz,
   taps) give what they gave before.
2. Level: steady noise reads 0.9 to 1.1 after 3 s; the same noise at half the amplitude then reads 0.4 to 0.6;
   silence reads 0, `sound` 0, and `silence` counts the seconds.
3. Spectrum (64 bands, eight to the octave from 40 Hz): a sine at 55, 440 and 5,000 Hz peaks in band 3 or 4,
   27 or 28, and 55 or 56.
4. Colour: `noisy` over 0.8 for white noise, under 0.05 for a sine. `bright` for a sine at 200, 1,000 and
   5,000 Hz within 0.05 of where that frequency sits on the 40 Hz to 10.24 kHz axis (0.29, 0.58, 0.87).
   `edge` for noise cut off above 1 kHz within 0.06 of 0.58.
5. Notes: a sine at 440 Hz gives `note` 9 (A); the chord C4 E4 G4 gives classes 0, 4 and 7 as the three
   strongest; `bass_note` 9 for 55 Hz under a quieter 880 Hz, 0 for 65.4 Hz, and -1 with no low sound.
6. Space: the same signal on both sides gives `pan` 0 and `width` 0 (within 0.02); left only gives -1, right
   only +1 (within 0.02); left = minus right gives `width` over 0.95; unrelated noise on the two sides gives
   `width` 0.4 to 0.6 and `pan` within 0.15 of 0; clicks alternating left and right give hits whose `pan`
   alternates under -0.8 and over 0.8.
7. Length: tone bursts of 60 ms read 40 to 110 ms, bursts of 400 ms read 350 to 450 ms (median per kind).
8. Pump: a held chord ducked to a fifth on every beat (with clicks on the beats for the clock) reads over
   0.4; the same chord not ducked reads under 0.2.
9. Density: four mid-band clicks to the beat read 3.5 to 4.5 hits per beat.
10. Confidence: over 0.7 on the made-up song once the clock has settled; under 0.3 on slow noise swells with
    no beat. The mapping is set on made-up signals only; the fifteen tracks are then run once.
11. Publishing (`foresight_publish.h`, what the operator shows): with no delay and no lead the old 25 channels
    carry what they carried; every event is published exactly once with a running number; with a delay of
    0.1 s a hit's pulse falls within one block of its own time plus 0.1 s; with a lead of 0.05 s the beat
    pulse falls 0.05 s (within one block) before the beat, and the count of pulses is the count of beats
    give or take one.
In TouchDesigner: no errors or warnings, the include compiles in a fresh GLSL TOP, the event list and the
points carry the events, Python callbacks fire once per beat, and a soak no worse than the baseline.

Confidence and the rule that rides on it, set on made-up signals only (2026-12-15, `sndviz-lab/scripts/engine_conf_probe.py`):
how well the last eight seconds repeat at the clock's tempo (the figure the clock already computes twice a
second and calls salience) reads 0.8 to 2.0 on the three made-up songs and 0.02 to 0.28 on noise swells, steady
noise and decaying notes at random moments. `confidence` is that figure taken from 0.3 (the clock's own floor,
`SALIENCE_MIN`) to 0.8 as 0 to 1, eased over about two seconds. New rule, not in the Python version: no warning
while `confidence` is under 0.3 (`Warn When Sure`).
What I expect on the sixteen real tracks, written before the run (`scripts/tracks_attr.py`, one run):
- Art Now, hardstyle, psytrance and The Game Has Changed: median confidence over 0.7.
- Ambient and solo piano: median under 0.3, and their warnings (4 and 15 cancelled before) fall to 2 or fewer each.
- The rest: somewhere between; I do not know where.
- Over all tracks: the 8 confirmed warnings stay 6 or more; the 39 cancelled fall under 25.

## Outputs and attributes: what was built (2026-12-15)
Three headers now. `foresight_core.h` is still the port of the Python and decides beats, hits, sizes, tension
and warnings. `foresight_extras.h` is new code beside it (what the sound is, and the history).
`foresight_publish.h` is what the operator shows. `fs_channels.inc` lists the channels once; the operator's
channels, row 0 of the texture and the shader include's constants all come from it (`make_glsl.py`).

What the operator publishes:
- 64 Info CHOP channels: the old 25 in their old order, then `confidence sound silence`, `level level_low
  level_lowmid level_mid level_high`, `bright noisy edge change`, `note note_strength bass_note`, `pan width
  pan_low pan_lowmid pan_mid pan_high`, `hit_low_pan hit_mid_pan hit_high_pan`, `density pump events`, and the
  twelve note classes `note_c` to `note_b`.
- One texture, 512 x 136, one float a pixel (`foresight_publish.h` has the rows): the channels; the spectrum
  (64 bands, eight to the octave from 40 Hz, 0 to 1 over 40 dB under the loudest band the music has been
  reaching); the last 64 beats; the last 32 key moments; the last 128 events (seconds since, lane, strength,
  size, novelty, place in the bar, pan, length, still sounding, number); 44 values over the last 11.9 s, one
  column per 23 ms; the spectrum over the same 11.9 s.
- An Info DAT table of the last 128 events.

What the values mean, briefly (the code has the rest):
- `level*`: amplitude against how loud that band has been getting (98th percentile of the last minute), 0 to 1.
- `bright`: where the centre of the spectrum sits on the pitch axis (40 Hz is 0, 10.24 kHz is 1). `edge`:
  the same for the frequency under which 85 % of the power lies. `noisy`: 0 a tone, near 1 noise.
  `change`: how much of the spectrum rose since the frame before.
- `note`: the strongest of the twelve note classes (0 is C), -1 with no sound. `bass_note`: the class of the
  strongest peak from 35 to 260 Hz, -1 if there is none.
- `pan`: -1 left to +1 right, overall and per band. `width`: 0 the same on both sides, 0.5 unrelated sides,
  1 opposite sides. Each event carries the pan of its own rise.
- `density`: hits a beat over the last bar, the three bands counted separately. `pump`: how far the level
  between the hits climbs through the beat.
- `sound`: 1 while there is anything over -50 dB. `silence`: seconds without.
- `confidence`: how well the last eight seconds repeat at the clock's tempo, 0 to 1 (see above).
- An event's `length`: from its hit until its band's energy has fallen half way back; it grows while `open`.

Display time. Everything is published as of display time, `Delay` behind what was heard, and the clock alone
`Clock Lead` ahead of that. This replaces the Delay CHOP of the old test component. With a delay, a hit shows
when display time reaches the hit's own time, not when it was found, so from about 70 ms of delay on the
finding time (22 to 69 ms) is hidden. At the component's default of 100 ms the beat shows exactly where the
old component showed it, and hits show 22 to 69 ms earlier than they did. The owner accepted the old timing by
eye; he has not seen this one.

New parameters on the operator and the component: `Delay`, `Lead`, `Armtension`, `Armbeats`, `Armsure`;
on the component also `Active`, `Callbacks`, `Minsize`, read-only `Bpm`, `Confidence`, `Version` (0.6.0).
Pages: Input, Clock, Moments, About.

The component (`td/foresight_test.tox`, built by `td_fs_build1.py` to `3.py`): outputs `out1` (panel),
`out_data`, `out_chans`, `out_events`, `out_points`; the shader include `foresight_glsl`; the extension
`foresight_ext` (`Bpm`, `Tension`, `Confidence`, `Warning`, `Value()`, `ToNext()`, `Events()`); callbacks
through `chopexec_callbacks`, which watches nothing while `Callbacks` is empty.
The panel is one shader (`td/panel_pixel.glsl`) reading the texture through the include, with three text
layers that cook once. No Trail, Trigger, Lag or Delay CHOP and no text cooking per frame any more.

## Outputs and attributes: results (2026-12-15)
Pass marks 1 to 11, all met:
1. `engine_parity.py` on the six files: every stage within its marks, same warnings. `engine_checks.py`: 29 of
   29, block sizes, 48 kHz, taps. One check failed on the first run because I had added three fields to the
   test program's event rows (the cut-short proof compares them, and a length is only known later); they went
   into a list of their own (`event_more`) and it passes. Re-run after the confidence rule was added: same.
2. Level: 0.954 on steady noise, 0.477 at half the amplitude, 0 in silence with `silence` counted to 2.90 of 3 s.
3. Spectrum: peaks in bands 4, 28 and 56.
4. Colour: `noisy` 0.894 for white noise and 0.0000 for a sine; `bright` 0.290, 0.580, 0.871; `edge` 0.550.
5. Notes: 440 Hz gives 9; C E G gives 0, 4, 7; bass note 9, 0 and -1.
6. Space: pan 0 / -1 / +1 and width 0 exactly; opposite sides give width 1.000 (the first run gave 0: the
   listener hears the middle, where opposite sides cancel, so place no longer waits for `sound`); unrelated
   sides 0.498; 60 of 60 hits on the alternating clicks carry their side.
7. Length: 63 ms for the 60 ms bursts, 389 ms for the 400 ms bursts.
8. Pump: 0.477 ducked, 0.053 held.
9. Density: 4.00.
10. Confidence: 1.00 on the made-up song, 0.00 on the swells.
11. Publishing: beat pulses 138 of 138; the three hit channels equal to what the engine knew in every block;
    beat, bar and phrase numbers on 100 % of blocks; every event shown once (724 of 724, numbered without a
    gap); with a delay of 0.1 s every hit pulse within one block (16.7 ms) of its own time plus 0.1 s; with a
    lead of 0.05 s, 138 pulses for 138 beats, all within a block of 0.05 s before the beat.

The sixteen real tracks, one run (`sndviz-lab/tracks_attr.tsv`), against what I expected:
- Right: Art Now, hardstyle and psytrance read a median confidence of 1.0, The Game Has Changed 0.76.
  Ambient reads 0.03 and solo piano 0.01, and their warnings fell from 4 and 15 to 1 each.
- Right: over all tracks 6 confirmed and 17 cancelled (before: 8 and 39). The two confirmed ones lost are both
  on the 3/4 track.
- The rest, where I had no expectation: dubstep, hip hop, rock and bossa nova 1.0, reggae 0.93, drum and bass
  0.90, funk 0.87, the 6/8 track 0.71, the 3/4 track 0.36, swing jazz 0.03.
- So confidence says how regularly the sound repeats at the tempo the clock holds, not whether that tempo is
  right: it reads 0.90 on the drum and bass track, which is tracked at two thirds of its tempo, and 1.0 on the
  bossa nova, where only 24 % of beats agreed with the offline tracker. And it reads 0.03 on the swing jazz
  track, where 76 % agreed.
- Where the new values sit on these tracks (medians per track): level 0.32 to 0.75; bright 0.28 to 0.62;
  noisy 0.00 to 0.16 (real music sits near the bottom of this scale); edge 0.21 to 0.77; change 0.02 to 0.07;
  width 0.02 to 0.38; pump 0.00 to 0.21; density 1.75 to 11.25; an event's length 22 to 57 ms, 90 % under
  75 to 139 ms. None of these is checked against a reference on real music, and nobody has listened.

In TouchDesigner (lab project, audio output muted throughout):
- 64 channels with the right names, texture 512 x 136, no errors or warnings. `#include <foresight_glsl>`
  compiles in a fresh GLSL TOP and reads 124.8 bpm and the beat phase.
- Events: the table, `out_events` (10 channels, 128 samples) and `out_points` (128 points at pan, lane, age,
  every column an attribute) agree.
- Callbacks, 24.8 s of Art Now with `Minsize` 0: `onBeat` 42 times for 42 beat pulses counted by a Count CHOP,
  `onEvent` 282 times for an `events` channel of 282, `onBar` 11, `onPhrase` 2, `onMoment` 2, no errors.
  `onWarning`, `onConfirmed` and `onCancelled` were not exercised.
- The warning before 0:32 (phrase tap 16.45 s after `Restart`) was looked at frame by frame in saved
  pictures: the field goes orange, the black ring closes onto the disc, the field cuts to white on the
  landing and a ring leaves the disc.
- Cost. Inside the operator, eased, at 30 fps (two blocks a cook): listening 1.26 to 1.33 ms, working out what
  to show 0.06 ms, handing the texture over 0.16 ms. Read every frame, the events table costs 0.15 ms, the
  event channels 0.11 ms, the points 0.18 ms (medians of 40 cooks). The shader: 0.42 ms of GPU time.
  Offline the listener takes a median 0.46 ms per 60 fps block (before: 0.31), 0.47 with publishing; those
  two were timed while TouchDesigner was running a soak beside them.
- Soak: see below.

Not done, on purpose or for lack of a way to check:
- Attack time per sound, melody, form, mood, models, the forecaster, `Meter`, `Phrasebars`, tempo range.
- `tension` is not changed, and it climbs in the silence after a sound stops (the low band reads as held
  back). The panel darkens its field when there is no sound; the channel still carries the value.
- `Play` off still feeds the listener silence, and it keeps counting.

Soak of the new panel: not judged. Two runs (60 s, and 30 s after a fresh load of the saved file) gave FAIL
with a flat 30 fps and 34 ms frames from the first second to the last. The PC had then had no input for 54
minutes and turns its display off after 15; with the display off TouchDesigner on this PC runs at 30 fps
whatever is loaded, and it stayed at 30 with the panel's shader bypassed. In those runs the whole project
cooked in 2.4 to 3.3 ms of CPU time (two blocks of audio a cook) and 0.2 to 0.4 ms of GPU time per frame,
against 1.5 to 1.6 ms and 0.27 ms for the old panel at 60 fps. A 60 fps soak with the display awake is owed.

Fresh load (TouchDesigner quit without saving, relaunched, the saved `td/foresight_test.tox` loaded): no
errors or warnings, 32 operators, 5 notes, 64 channels, the texture, the listener's settings still following
the component's, Python values, 128 events and 128 points all there; the phrase-tap run gave the warning and
the landing again, checked in saved pictures. Handed over paused at the start of Art Now with the sound on.

## Still open after this round
1. A 60 fps soak of the new panel with the display awake.
2. Nobody has looked at the panel or listened with it: the timing of hits against the sound changed (above).
3. Every new value on real music: nothing is checked against a reference, and `noisy`, `pump`, `bass_note`
   and an event's `length` least of all.
4. `onWarning`, `onConfirmed`, `onCancelled` were never called in a test; `Clock Lead` was checked in the test
   program, not in TouchDesigner; live input was not tried with the new outputs.
5. Confidence does not know a wrong tempo from a right one (drum and bass), and reads low on swing.
6. The older open items stand: sound through speakers, counting in silence, the phrase finder, the tempo on
   the drum and bass track, the operator against the offline core inside TouchDesigner.

## After a review of the round (2026-12-15, same night)
- The rule "no warning under a confidence of 0.3" against the one result that depends on a tap: Art Now with the
  phrase tap at 16.35 s (`sndviz-lab/scripts/artnow_tap.py`) still gives the two warnings on record, before
  bars 17 and 81, both confirmed (landed 0.64 and 0.88, 1.25 s and 0.59 s ahead), no bar or phrase move.
  Confidence was 1.00 when the first began and 0.54 when the second began, after the breakdown: above the
  line, not by much. Its lowest point after 20 s is 0.18, at 240.7 s.
- The listening guide (`sndviz-lab/tracks_moments.tsv`) was re-run with the rule; the one from before is kept
  as `tracks_moments.before_sure.tsv`. Gone: psytrance 0:17, 0:30, 6:39 (came to nothing); the 3/4 track
  1:59 and 4:13 (landed) and 1:03, 3:23; ambient 0:16, 2:39, 2:43; piano all but 4:12. The rest stands.
- The clock at the default delay (new check in `engine_attr.py`): 137 pulses for 138 beats (the last falls
  after the file ends), each within 16.6 ms of the beat plus 0.1 s; the numbers are the shown beat's on 100 %.
- Where the panel is looked at. The component's viewer was open on the display that runs at 125 %, and was
  drawn there at 1600 x 900: the 1280 x 720 panel stretched by a quarter, so not pixel for pixel
  (`scripts/td_windows.ps1` lists the windows' real sizes). New: `Open Panel` on the component opens it through
  a Window COMP set to native pixels. Checked after a fresh load: the window measures 1280 x 720 inside, on
  the display at 100 %. Not checked: that same window dragged onto the 125 % display.
- States looked at in saved pictures: reggae (a two-digit tempo sits on the margin), the piano piece
  (`NO BEAT`, no warning), live input (`LIVE INPUT` in the header). On the piano piece `tension` reads 1.0
  all the way, so the stage is orange throughout: with no low end the engine reads the bass as held back.
- What makes the channels cook every frame: the component's read-only `Tempo` and `Confidence` parameters,
  which read them. With those two not reading, `info1` and `null_chans` stop. The README no longer says
  nothing cooks unread.
- The include from a GLSL TOP outside the component, fed from `out_data`: `#include <foresight/foresight_glsl>`
  (the path from the shader's DAT) and the full path both compile and read the right tempo.
- `onWarning` and `onConfirmed` were called once each in the phrase-tap run (2.56 beats to go; size 0.643).
  `onCancelled` has still never been called in a test.
- Changed: a change of `Source` now restarts the listener, as a change of `File` does. The component's
  outputs are in a set order (`out1`, `out_data`, `out_chans`, `out_events`, `out_points`).
- Also not built from the plan's parameter table: `Sensitivity`, `Maxevents` (fixed at 128), `Normtime`
  (fixed at a minute), `History` (fixed at 11.9 s), the switches per attribute group, trend and confidence
  on every value, and a pitch per event.

## Hit bars, hard hits, the tracks, and a TDXN (2026-12-15, day; version 0.6.1)

The owner on first seeing the 0.6.0 panel had four things. The drum hits visualization was gone: only the
high, mid and low plot was left, which says little beside the levels. The low, mid and high lamps were noisy and
should hit on bass, kicks and snares. The channels read as noisy data and should say more about instruments and
moments in the song. The tracks belong in the repo. And the component should be an Embody TDXN in the repo.

What had been lost: the panel of 2026-12-14 had three tall bars that jumped with every hit, as tall as the hit
was hard. The redraw replaced them with lamps that went fully on for any hit, however small, and a score in
which every hit was drawn alike.

Measured before changing anything (`sndviz-lab/scripts/engine_hits_probe.py`, `engine_drum_truth.py`,
`engine_kick_check.py`):
- Every lane reports 1 to 4 hits a beat on every track. `size` has a 90th percentile of 0.11 to 0.26, so the
  0.3 line behind `Smallest Hit Called` and the score's white hits was almost never reached; `size` also grows
  with novelty, so a steady kick scores smallest.
- Art Now has its drums and its bass as separate recordings, aligned with the mix. Taking the listener's hits
  on the drums alone as the drum hits (the same hit within two history columns, 46 ms): of all low hits in the
  mix 54 % are kicks and 90 % of the kicks are among them; mid 79 % and 98 %; high 80 % and 98 %.
- A line through strength alone, at 0.25: low 73 % are kicks, 75 % of the kicks kept; mid 85 % and 90 %;
  high 93 % and 84 %. This line was chosen on this track: none of it is a test.
- A kick rule tried: a low hit is a kick when its strength plus half the strength of the hardest mid hit
  within 46 ms reaches 0.6 (a kick has a click, a bass note mostly has not). Art Now: 88 % right, 74 % of the
  kicks. Then the made-up songs, where kicks and bass notes are known, pass mark 90 % both ways: it failed two
  of five (`fast`: 66 % of the kicks called; `sparse`: 52 % right, and 65 % of the bass notes between the kicks
  called kicks). Not in the panel. The three lanes and a hit's strength, size and length do not tell a kick
  from a bass note, nor a snare or clap from the click of a kick: that needs the hit's own sound.

Changed, in the panel only (`td/panel_pixel.glsl`; the operator and the 64 channels are as they were):
- Three bars at the left of the stage, one a band, as tall as the hit was hard, falling to nothing in a third
  of a second.
- The `LOW`, `MID` and `HIGH` lamps light only for a hit of 0.25 or more (`HARD` in the shader).
- In the score a hit is as tall as it was hard, bright at 0.25 or more and dim under it. White for `size`
  over 0.3 is gone.
- `Smallest Hit Called`'s help named `onHit`; the callback is `onEvent`.

The tracks: copied to `engine/tracks` (15 files, 99.5 MB, checksums equal) with the credits in its README;
`Tracks Folder` defaults to it and the lab's scripts read it (`TRACKS` in `engine_parity.py`). The lab's copy
is still there. They were not in the repo because they were fetched into the lab folder, which is no git
repository, and because nothing under `engine/` is in git: it is in `.git/info/exclude` until the owner says
commit. Three licences carry a doubt recorded in `sndviz-lab/tracks.tsv`: The Game Has Changed (a label
release; the artist's CC BY grant, the label's position unchecked), Straight Outta Gal'ton (the artist adds a
request outside CC BY), Change My Mind (public domain as a US Air Force recording; whether the composer wrote
it as a service member is not stated).

The component as a TDXN: `scripts/td_fs_save.py` now writes `td/foresight.tdxn` beside the tox, with every
DAT's text in it (Embody 6.3.8, `op.Embody.ext.TDXN.ExportNetwork`). The lab project is never saved and the
repo is not its project folder, so this is an export beside the tox, not an Embody-tracked component; the build
scripts still make the component. Checked by building a second component from the file alone
(`td_tdxn_import.py`) and comparing every operator, parameter, wire, flag, place and DAT text
(`td_tdxn_compare.py`). What that found:
- The listener's own eight parameters (`Audio` and the seven that follow the component's) are written to the
  TDXN but not set by the import: a C++ operator's parameters exist only once its plugin has loaded, after the
  import is over. The copy came up deaf, with "Set Audio to the CHOP that carries the sound".
- Setting them from the extension's start did not hold: the copy wired itself in one import of four. New
  instead: `wire_listener`, an Execute DAT that runs at the start of a frame while there are no channels or
  the listener has no `Audio`, loads the plugin, sets the eight, and is then inactive by its own `Active`
  expression. That expression reads the channels first on purpose: one that only asked for the `Audio`
  parameter stayed true after a late load, because nothing told it to look again.
- The same on a build whose `Plugin` points nowhere from its first frame, as on another computer (the
  defaults of `File`, `Tracks Folder` and `Plugin` are paths on this PC): "Failed to load the plugin", no
  channels, 60 fps; once `Plugin` points at the DLL it loads, wires itself and listens, and `wire_listener`
  rests. A tox loaded that way was not tried.
- `Tempo` and `Confidence` raised an error at import, read before the channels existed: their expressions
  now end in `or 0`.
- With that: five imports of five (three before the change to that expression, two after) came up listening from the first frame, 64 channels, the same tempo, a
  full panel, no error or warning. Five differences are left, none of them in what it does: the two DATs
  TouchDesigner makes by default and the build removes come back (`folder_tracks_callbacks`,
  `glsl_panel_compute`), `folder_tracks` points at the first again, the two DATs docked to `glsl_panel` sit
  in another order, and `enableexternaltox` differs on the component.
- The export logs "Failed to track TDXN export ... is not in the subpath" because the file is outside the lab
  project. It is written all the same.

Soak (five minutes, the display awake, Art Now, muted, panel window open, `run_soak_test`): 18,000 frames, 60
or 61 fps in every one of 300 one-second samples, the project cooking in 1.7 ms CPU and 0.12 ms GPU a frame,
memory flat, no perturbing call logged. Verdict WARN: 13 dropped frames. 12 fall in the first second, as in
every run so far (the run's own start); 1 falls at 232 s, within a few seconds of the end of a script of mine
that had no business running then (`tracks_moments.py`, a minute of one CPU core). The song is 241 s long and
loops about 5 s after that point. One run cannot say which it was, or whether it was neither. Not rerun.
The listening guide that script rewrote reads as it did before.

## Moments (2026-12-15): what is being built, and the pass marks, written before the first run

The owner asked for channels that describe instruments and moments in the song, and said go on three steps:
instruments (`kick`, `snare`, `hat`, `bass`), moments, and a short main output. This is the moments step. It
does not use the bar or the phrase, which is where the listener is weakest.

- `low_end`: 1 while the low end (kick, bass) is in, 0 while it is out. In: a strong low frame came within the
  last 2.5 s. A strong low frame: the band under 150 Hz at 0.4 or more of its usual loudest, and holding a
  tenth of the power. Out is known 2.5 s after the fact; the history is corrected back to the fact.
- `low_end_age`: seconds since it last changed, counted from the fact.
- `energy`: how loud the music is, 0 to 1 against its usual loudest, eased over about a second.
- `drop`: one cook long, when the low end comes back after the music went on without it for 2.5 s or more.
  Its value is how long it was out, 0 to 1 over 8 s. Shown also as a mark of kind 3.

Pass marks on the made-up songs (`sndviz-lab/scripts/engine_moments.py`):
- `base` (a kick on every beat, bars 29 to 32 without kick or bass): the low end in on every block from 10 to
  55 s and out on every block from 59 to 64 s; exactly one drop, within 0.1 s of bar 33 (64.37 s), size 1; at
  60 s the low end out for 4.1 s give or take 0.3; energy in the breakdown at least 0.1 under before it.
- `sparse` (kicks on beats 1 and 3 only, 1.15 s apart; 8 s of pad alone first; bars 21 to 24 empty): the low
  end stays in from 12 s to bar 21; exactly two drops, within 0.1 s of the first kick (8.0 s) and of bar 25.
On the real tracks there is nothing to score against: the run lists the drops and the stretches without low
end, for listening against. Expected, not known: Art Now has its biggest moment at bar 81 after four bars
without bass, so one drop near 2:34 if the kick is out there too.

First run of the moments (before any change): `base` passed all but one mark, and `sparse` one of three. Both
misses were mine, not the listener's: `sparse` has the bars 29 to 32 breakdown as well, so three drops is right
(found at 7.97, 63.40 and 81.87 s; bars 25 and 33 start at 63.385 and 81.846); and a made-up kick rings for
0.4 s, so the low end goes out 0.4 s after the last kick starts, not when it starts. The two marks were
corrected. The parity gate (six files, nine stages each), the made-up-song checks and the attribute checks
still pass: the core is untouched.

Then the sixteen real tracks, and three things were wrong:
- Kicks more than 2.5 s apart made the low end flicker out and in, each time with a drop: the dubstep track
  (a kick a bar at 70 bpm, every 3.4 s) had four in a row, The Game Has Changed five, the psytrance intro five.
- The piano piece had more than twenty drops: every low note after a pause.
- Art Now had none, though its low end is out from 2:28.0 to 2:30.8: there is a short silence in that gap, and
  only seconds with sound counted.
Changed after seeing that, so the real tracks are no test of it: the hold is 4 s, not 2.5; a drop is full at
16 s out, not 8, so short ones are small; and what counts is the time since the last strong low frame, as long
as the music has been going for 4 s since it last stopped (a silence of 2 s or more is a stop). New marks for
the made-up songs: `base` out on every block from 61 to 64 s, the drop's size 0.53 give or take 0.03, out for
5.3 to 6.1 s at 62 s; `sparse` three drops as before.

After that change: the made-up songs pass (`base` one drop at 64.366 s, size 0.50; `sparse` three, at 7.966,
63.400 and 81.866 s), and so do the parity gate, the made-up-song checks and the attribute checks. On the real
tracks: hardstyle one drop at 0:51.2 (size 1.0, after 24 s without low end; the listening guide has a warning
landing at 0:52), funk one at 4:40.0 (1.0, after its 18 s percussion break), rock 0:06.5 (0.3, the band comes
in), dubstep 1:42.9 (0.3), ambient 2:14.9 (0.3), psytrance four small ones in its intro (0:16 to 0:43, 0.3 to
0.4), none on Art Now, The Game Has Changed, drum and bass, hip hop, reggae, both jazz tracks, the waltz (which
has no low end at all: in 0 % of the time) and bossa nova. Lost with the longer hold: psytrance 4:16 (3.6 s
out, where a warning landed) and Art Now's 2.8 s gap before bar 81.
Wrong and not fixed: the solo piano piece gets ten drops, four of them of size 1.0. A low piano note after a
pause is, by this rule, the low end coming back. I tried asking for a beat in the last minute as well; it
took away two of the ten and added three constants, so it is out again. Nobody has listened to any of this.

## The project in the repo, instruments tried, moments and a main output (2026-12-15, later; version 0.7.0)

The owner's answers to the 0.6.1 hand-over. He meant the three hit rows of the score, which should resemble the
instruments rather than ranges and did not feel like hits; not the stage bars: those are out again. The TDXN is an
externalization, not an export. The project is renamed Foresight and moves to the repo, committed. Go on all
three steps, with more tracks.

The project. `Foresight.toe` in the repo's root is the lab project file copied and renamed, with Embody's
settings (`.embody/config.json`, externalization folder `embody`). The component is `/project1/foresight`,
externalized by Embody: `embody/project1/foresight.tdxn`, and its six code DATs as files in
`embody/project1/foresight/`. Its `File`, `Tracks Folder` and `Plugin` are now paths from the project's
folder. My copies of those sources in `engine/td` are moved aside to `engine/build/retired_td_sources`, and
`make_glsl.py` writes into Embody's file. `engine/td/foresight_test.tox` is written by Embody's portable
export: loaded beside the component it has no tags and no file links, and listens. Committed as 225838f on a
new branch `foresight`; `engine/` is off the local exclude list. The build scripts `td_fs_build1.py` to
`3.py` in the lab made the component up to here and are not how it is changed any more.

Embody. On 6.3.8 a rebuild from the TDXN lost the listener's own parameters and brought back two deleted
default DATs (above). The owner updated to 6.3.16; one rebuild there, with the wiring DAT switched off, came
up with `Audio` and the seven expressions set, 34 operators and no extra DATs. A tox loaded while `Plugin`
pointed nowhere kept the listener's parameters too, and they were there once the path was right. So
`wire_listener` is deleted again. `Tempo` and `Confidence` keep their `or 0`.

Instruments (step 1): tried offline, not in the engine. Separate parts fetched from ccMixter for four set
tracks (`sndviz-lab/scripts/stems_fetch.py`, into `sndviz-lab/demo/stems`): hardstyle (the kick and the
snares each on a channel of their own), drum and bass (two drum parts, bass), The Game Has Changed (drums,
bass), 1973 (drums, bass, piano and a MIDI file; not used yet, kept unseen). Parts are lined up with the mix
by their waveforms; the hardstyle parts run 1.58 s behind it.
- Lane hits that share an onset are one sound (1,776 sounds from Art Now's 3,931 lane hits).
- No single measure of a sound's own spectrum parts a kick from a bass note on Art Now by more than 73 %
  (how far the low end rose, whether it held, where its peak slid, the mid and high rise with it).
- A track's kick is one recurring sound: what rose from 43 to 300 Hz over a sound's first 58 ms, taken from
  where the low end rises fastest. With the answer given (likeness to the average true kick, 0.8 or more):
  hardstyle 100 % right, 81 % of the kicks.
- Learned as the music plays (`proto_inst.py`: up to six kinds of low sound kept by likeness, the kick is
  the recurring kind in which the most rises, and where the last bars had a sure kick on a sixteenth less
  likeness is asked for). On the hardstyle track, the only one whose kick is a recording of its own: 85 %
  right, 77 % of the 648 kicks called. Every low hit scores 88 % and 88 % there (that track's low band is its
  kick), so 88 % is about where this ruler tops out and the learned kick is near it, not short of it. On Art
  Now: 81 % right against 53 % for every low hit, 59 % of the 678 low hits of the drums recording, which is a
  loose answer sheet (1.38 a beat: more than its kicks).
- Not measured, though I ran them: drum and bass (77 % and 50 %) and The Game Has Changed (49 % and 54 %).
  Their answer sheets are suspect: every low hit recalls only 68 to 71 % of them against 88 % on the two
  tracks above, the second track's parts line up 1.87 s off near the edge of the search and run shorter than
  the mix, and the first is tracked at the wrong tempo, so its sixteenths mean nothing.
- "Bars whose kick row equals the bar before" says nothing as it stands: the answer sheets themselves score
  56 % (hardstyle) and 22 % (Art Now) on it, and the learned kick 58 % and 18 %.
- Going by how much of the learned kick is in a sound (likeness times how much rose) instead of by likeness
  alone changed little: hardstyle 84 % and 79 % at 0.6, Art Now 78 % and 62 % at 0.7.
- A snare rule (the mid and the upper mid both rise, and the upper mid stays up): at best 66 % right, 55 %
  called against the hard hits of the hardstyle snares channel, which also holds rolls and fills.
- Then the check I should have run first: the learned kick on the made-up songs, where kicks and bass notes
  are known (pass mark as for the first rule, 90 % both ways). It fails four of five: `base` and `slow` 56 %
  right (227 called for 128 kicks: the bass notes between the kicks take the kick's name), `sparse` 37 %,
  `step` 49 %, `fast` 94 % right and 61 % called. There the kick sounds together with a bass note on every
  beat, so what is learned as the kick is kick and bass, and a bass note alone is like enough to it. Reading
  less of the sound (to +41 or +29 ms, which the engine would need to show a kick on time) changes nothing.
- Where that leaves it: nothing tried tells a kick from a bass note on the songs where the answer is known,
  the snare and the hat have no working rule, and I have one trustworthy answer sheet on real music. Not in
  the engine. Still owed.

Moments (step 2) are in: see the two sections above for the rule and its results. In TouchDesigner, on the
hardstyle track, muted: the low end out with its age counting, `onDrop` called once, at 51.40 s heard (the
drop is at 0:51.2, shown 0.1 s later), size 1.0, on beat 1; `LOW END` and `DROP` lit in the saved frame.

The main output (step 3): `out_main`, fourteen of the channels by name (`beat beat_phase beat_in_bar bar
phrase_bar bpm confidence energy level tension warning moment low_end drop`). No instrument is in it, since
none is published.

The panel: nine lamps (`LOW`, `MID`, `HIGH` gone; `LOW END` and `DROP` new), the stage bars gone, a magenta
line under the hit rows while the low end is in, a magenta mark for a drop. The three hit rows are still
bands.

Soak of 0.7.0 (the display awake, Art Now, muted, the panel window open): 180 s, 10,800 frames at 60 to 61 fps,
13 dropped, 12 of them in the first second and 1 at 96 s, again at a moment when I ran a shell command. Then
240 s with nothing else running: 14,401 frames at 60 to 61 fps, 11 dropped, all in the first second; the
project cooking in 1.85 ms CPU and 0.12 ms GPU a frame, memory flat. The single stray frames of the earlier
runs were my own commands. The engine gates were run again on the final build: parity six files nine stages
each, the made-up-song checks, the attribute checks and the moments check all pass.
Reopened from the saved project twice: 35 operators, no extra DATs, the listener's `Audio` and seven
expressions in place, 68 channels, 125.0 bpm, no error. `foresight_test.tox` exported again at 0.7.0 and
loaded beside the component: 68 channels, no file links.

## A trained model for the instruments: pass marks, written before the first run (2026-12-15, evening)

The owner's go on a small trained drum model in the operator. What it is to do: name each hit the engine
already finds, one answer per hit for each of kick, snare, hat and bass (a hit can be several at once), from a
short patch of the engine's own spectrum around the hit. No hit of its own is added, so a sound the engine
does not find stays unnamed. That ceiling is measured first.

The answer sheets are for testing only. Nothing is trained on them and no line is chosen on them: lines are
chosen on training-side music held back for that. What is scored is the path the operator will run: the
engine's hits and spectrum from `fs_cli`, read in the order they arrive, with a fixed look-ahead.
A called hit is right when a true one of that instrument is within 40 ms; calls of one instrument closer
than 50 ms are one call.

Pass marks. An instrument is published only if it meets every mark that names it.
- The five made-up songs (`base slow fast sparse step`; kick, snare, hat and bass are all known exactly):
  each instrument 90 % right and 90 % of the true ones called, on each song; and of the bass notes that sound
  without a kick, no more than 10 % called a kick. Before: the learned kick 56 % right on `base`, four of
  five songs failed.
- Art Now, kick, against the low hits of its drums recorded alone (a loose sheet, 678 hits): 85 % right and
  70 % called. Before: every low hit 53 % right; the learned kick 81 % right, 59 % called.
- Hardstyle, kick, against its kick channel (648): 86 % right and 85 % called. Before: every low hit 88 % and
  88 %, which is about where this sheet tops out; the learned kick 85 % and 77 %.
- Hardstyle, snare, against the hard hits of its snares channel: 75 % right, 65 % called. Before: 66 %, 55 %.
- Art Now, snare (mid hits of the drums alone with no low hit there), hat (their high hits) and bass (low
  hits of the bass alone): reported with marks of 70 % and 60 %, 85 % and 75 %, 75 % and 60 %. These sheets
  are loose and have no earlier number, so missing one of them holds an instrument back only together with a
  miss elsewhere.
- Music held back from the training sources (never trained on): kick 85 % both ways, snare 75 %, hat 70 %,
  bass 70 %.
- Reported, not marks: drum and bass and The Game Has Changed (their sheets are suspect, above), and 1973
  against its MIDI file if the file can be lined up with the mix; it has not been scored by anything yet.
- Cost: naming must add no more than 0.1 ms to an average cook and 0.5 ms to the worst.
- Look-ahead: tried at 35, 46, 58 and 70 ms after the hit; the shortest that meets the marks is taken, and
  70 ms is the most, since that is the delay at which hits already show on time.

Training data, all CC BY 4.0 by their own records or made here: mixes made by a generator of my own (drum
machines, pitched and distorted kicks, sub bass, kick and bass together and apart, with every onset known),
and a slice of Slakh2100 (Zenodo 4599666: rendered songs with drums and bass and their MIDI). E-GMD (Zenodo
4300943) is drums alone, so it cannot teach kick against bass by itself; not fetched unless needed.
(Corrected the same evening: Slakh was not used. Its archive is one 104 GB file with the tracks' files shuffled
through it, at 2 MB a second, so a slice of it holds no whole track. E-GMD was fetched instead: see below.)

## The instruments, first build: results against the marks (2026-12-15, night; version 0.8.0, a candidate)

Bad news first. No instrument meets its marks reliably. On the run that is loaded only the bass meets every
mark that names it; kick, snare and hat do not. Two more runs of the same recipe from other random starts miss
the bass on `fast` and pass the made-up snare instead, so which instrument passes is partly chance. And on Art
Now the snare and the bass are wrong in ways the marks did not catch. All four are published in this build all
the same, against the rule above, so that the owner can look; whether any of them stays is his call. It is not
a finished feature. Nobody has listened to it.
Steady across the three runs: lone bass notes called a kick on the made-up songs 0 to 2 %; the hardstyle kick
88 to 89 % right and 81 to 84 % called; Art Now's kick 76 to 85 % right and 86 to 93 % called. The loaded run
is the top of that last range.

The kept model against the marks (share of calls right / share of true ones called):
- Made-up songs. Kick: every call right on all five, but called 76, 85, 71, 100 and 72 % (mark 90): MISS on
  four. Snare: every call right, called 85, 71, 82, 100 and 97 %: MISS on three. Hat: met on all five. Bass:
  met on all five (97 to 99 % right, all called). Bass notes that sound without a kick, called a kick: 0 % on
  all five (before: the learned kick called them all).
- Art Now, kick: 84.9 % right, 88.6 % called (mark 85 and 70): MISS by a tenth of a point; the other two runs
  76 and 93 %, 80 and 86 %. Before: 53 % right for every low hit, 81 % and 59 % for the learned kick.
- Hardstyle, kick: 89 % right, 81 % called (mark 86 and 85): MISS on called. With an earlier model, 105 of
  the 140 kicks it did not call were faint events a sixteenth before the beat on that channel (strength 0.16
  against 0.44 for the called ones), so that sheet holds things that are not full kicks; I did not move the mark.
- Hardstyle, snare: 89 % and 86 % (mark 75 and 65): met.
- Art Now, loose sheets: snare 33 % and 77 %, hat 78 % and 87 %, bass 65 % and 75 %.
- Held-back mixes (240, never trained on): kick 91 % and 79 % (mark 85 both: MISS), snare 92 % and 72 % (mark
  75: MISS), hat 72 % and 64 % (mark 70: MISS), bass 88 % and 81 % (met). The engine finds a hit within 40 ms
  for only 76 % of the hats and 98 % of the snares in the drum-machine mixes, and 91 % of the kicks, 81 % of
  the snares and 73 % of the hats in the real-drumming ones: a sound it does not find cannot be named.
- 1973, the sheet kept unseen, scored once on this model: kick 61 % right, 85 % called (every low hit: 31 %
  and 91 %); snare 45 % and 53 % (62 % of its snares have a hit at all); bass 36 % and 31 % (68 % have a
  hit). Acoustic jazz: the model is weak there. Of its 123 kick calls that the sheet calls wrong, 89 are on a
  snare (MIDI note 38); the MIDI's unnamed note 60 does not explain them (31 are near one).
- Reported only: drum and bass kick 87 % and 60 %, The Game Has Changed 55 % and 28 % (suspect sheets).
- Cost: the whole engine on Art Now per block of 735 samples, four runs of each on a quiet PC: 0.420 ms at
  0.7.0 and 0.442 ms now (with publishing 0.438 and 0.465 ms); the 99th percentile 0.990 and 1.002 ms (1.024
  and 1.049). So 0.02 to 0.03 ms more a cook on average (mark 0.1: met). One naming takes 0.15 ms; a track has
  10 to 15 a second (hits of several bands in one frame are named once) and at most three fell in one cook,
  0.45 ms (mark 0.5: met by that sum, not measured as a worst cook). In TouchDesigner the project cooked in 2.1
  to 2.6 ms of CPU a frame in the soak against 1.85 ms at 0.7.0; the engine explains 0.03 ms of that and I have
  not found the rest.
- Look-ahead: 70 ms kept. At 35 ms it is clearly worse (held-back kick 93 % and 81 % against 96 % and 87 %;
  hardstyle kick called 56 %). Between 46 and 70 ms the differences were inside the swing from run to run.

Known wrong, beyond the marks (the kept model, Art Now):
- On the drums recorded alone it calls 1.64 snares a beat, 328 on the beat spread over all four beats (75,
  93, 68, 92) and 482 elsewhere. A real backbeat would sit on 2 and 4. The snare row there mostly shadows
  the hat row.
- On the same recording, which has no bass in it, it calls 1.15 bass notes a beat.
- The kick there is right: 448 calls on the beat, even over beats 1 to 4, and 188 elsewhere. In the mix 447
  on the beat and 261 elsewhere, most of the extra ones where the bass alone has a low hit.
- Acoustic kicks: on the held-back mixes with real drumming the kick is 74 % right and 49 % called.

What it is. `foresight_inst.h`: the engine pools the 1024 window it already takes into 40 bands every 5.8 ms
(12 bands of 21.5 Hz from 30 Hz, 28 evenly in pitch up to 10 kHz; set in Hz, so 22,050 and 24,000 Hz agree).
A hit waits until the bands reach 8 frames past its own, then a small net reads the 17 x 40 patch around it
(two views: the level against the patch's loudest value, and what rose since just before the hit) and gives
four answers from 0 to 1. Two convolutions and two full layers, 47,564 weights, plain C++, no library; the
weights are `fs_namer.inc`, written by `sndviz-lab/scripts/inst_export.py`. Each hit carries the answers and
when they were given (median 69 ms after it sounded). Published as of display time: channels `kick snare
hat bass` (72 channels now), a pulse as hard as the hit when an answer reaches its line (0.45, 0.5, 0.45,
0.75; chosen on the held-back mixes), once per instrument within 50 ms; four history rows for the score; four
more fields per event. The texture is 512 x 140 now.

Checks on the final build. The engine names exactly as the PyTorch model does (worst difference 0.00001, at
44,100 and 48,000 Hz, every hit with room for a patch named) and each call pulses its channel once, 0 to 17 ms
after the hit with a 100 ms delay (`inst_parity.py`). Parity six files nine stages each, the made-up-song
checks, the attribute and publishing checks and the moments check all pass. In TouchDesigner: 72 channels,
eighteen in `out_main`, fourteen columns in the events table, the shader compiled, no error; with the first
weights the callbacks fired 63 times for the beat, 87 kick, 147 snare, 145 hat and 79 bass in 30.6 s of Art
Now. Soak, Art Now, muted, nothing else running: the first run failed on frame rate, 31 fps for the first
115 s and 60 after, with the project cooking in 2.1 to 3.0 ms a frame throughout, so not the component (my
reading, not confirmed: the display was asleep); the second, 240 s: 14,401 frames at 60 to 61 fps, 11 dropped,
all in the first second, memory flat, the project at 2.1 to 2.6 ms CPU and 0.2 to 0.3 ms GPU a frame.
Reopened from the saved project (`Foresight.9.toe`): 35 operators, no extra DATs, the listener's `Audio` and
seven expressions in place, 72 channels, the shader compiled, no error. `foresight_test.tox` exported at 0.8.0
and loaded beside the component: 35 operators, 72 channels, fourteen event columns, no tags, no file links.
Fourteen generator processes left over from a batch I had stopped sat idle (hung, no CPU) from 15:52 to 17:05,
through both soaks.

The data, and what did not work.
- Made here (`inst_gen.py`): mixes of a drum machine, a bass and other parts, all synthesized with random
  settings, so every start is known. 600 with the first version of the generator, then 3,000 more, every
  second one with real drumming in place of the drum machine, three in ten heard at 48,000 Hz.
- The real drumming: the Expanded Groove MIDI Dataset (Callender, Hawthorne and Engel, Google; CC BY 4.0 by
  its own record, zenodo 4300943). The archive is read by ranges, so only what is wanted comes down: 662
  clips for training (7.4 hours, 14 from each of 43 kits) and 146 held back (1.6 hours). 556 and 134 of them
  are used: the others' MIDI does not line up with their sound. My MIDI reader had a tempo bug for the first
  hour (files over 120 bpm ran stretched); found and fixed before any training used them.
- Not used: Slakh2100 (above); STAR Drums (zenodo 15690078: its audio is CC BY-NC-SA or per-track Jamendo
  licences, 181 GB).
- What the runs showed. One model on the first 600 mixes: Art Now kick 92 % right, 65 % called, and the
  made-up songs failed wherever several things start at once. Laying two patches over each other in
  training fixed most of that. A net four times the size was no better on the held-back mixes. The second
  view did not change the held-back scores; it is kept, and I cannot show that it helps.
- Two models trained the same way from two random starts differed more than any change I was testing: on the
  made-up songs one called 3 to 10 % of the lone bass notes a kick, the other 42 to 65 %, with the same
  held-back score. The held-back mixes do not hold that mistake at all (1 to 5 % for every model), so they
  could not choose between them.
- The cause, found by training on halves: on the real-drumming mixes alone, Art Now's kick fell to 55 %
  right, the hardstyle kick to 33 % called, and up to 61 % of lone bass notes were called a kick; on the
  drum-machine mixes alone 83 % and 88 %, 83 % and 81 %, 0 %. In those mixes the kick is acoustic and the bass
  is the generator's, and the model goes by that difference. So the real-drumming mixes now teach only snare
  and hat. Three random starts of that: lone bass notes called a kick 0 to 2 %; Art Now kick 85 and 89,
  76 and 93, 80 and 86 %; hardstyle kick 89 and 81, 88 and 82, 89 and 84 %. On the held-back mixes the three
  are within a point or two of each other (kick 90 to 92 % right, 78 to 79 % called; the named mistakes 2 to
  6 % for all), which cannot choose between them; the first is kept.
- The answer sheets are a tuning set now, 1973 excepted: I chose the overlay and the split by them, and the
  generator's plain band-noise snare was added after the made-up songs' snare failed.
- What is missing is real produced music with separate answers. The training has never heard a real bass
  line or a mixed, layered dance kit. Routes: Slakh (CC BY 4.0; its 104 GB archive would have to be unpacked
  as it streams, since archive and contents together do not fit the 143 GB free on C:), stems from ccMixter
  beyond the test tracks, or data under non-commercial licences if the owner allows it for this.
- `inst_gen.py` is back at the version that made these mixes. A later change to it (kicks that always fall
  clearly in pitch, no bass that falls) made 1,500 mixes that were never trained on (`train4a` to `c`).
- A next step that needs no decision: BabySlakh (zenodo 4603870, CC BY 4.0 by its own record, 0.9 GB: the
  first 20 Slakh tracks at 16 kHz) for bass parts played on sampled instruments, in place of the generator's
  bass in some mixes.
## Art Now moved, TouchDesigner 2025.33550 (2026-12-15, 17:00 to 17:20)

Seen in a look at TouchDesigner's main thread: it was inside the operator formatting the events table
(`getInfoDATEntries`: 129 rows of 14 numbers as text). That is probably the cook time I could not account for at
0.8.0 (2.1 to 2.6 ms against 1.85 ms, four more columns); not measured yet.

Art Now moved from `td\art-now.mp3` to `tracks\techno-alex_beroza-art_now.mp3`, so the folder the `Track` menu
lists holds all sixteen tracks; the component's `File` default follows, and its credit is in the tracks' README.

The owner asked for TouchDesigner 2025.33550 from here on. The project opens in it, the operator loads (512 x
140, 72 channels), Art Now is followed at 125.0 bpm with the instruments named, no error. Saved there as
`Foresight.10.toe`; `foresight_test.tox` exported again. No soak and no reopen check in this build yet.

The owner's ear against the bossa nova track: a repetitive drum tap that the hat row does not show. He is right.
The engine finds that tap, a hit in the high band on every eighth note (1.0 a beat on the
beat and 1.0 on the off-beat, almost nothing between). The model calls only 47 % of those hits a hat (1.37 hat
calls a beat where 2 are played), and it spreads kick (1.09 a beat), snare (0.84) and bass (1.02) over the same
eighths. On this acoustic track the four rows are not accurate, and the old high-band row would have shown the
tap whole.

## Expected hits: what is to be built and its marks, written before the first run (2026-12-15, version 0.9.0)

The owner asked whether the empty EXPECTED part of the score could show more. Measured first, on eight test tracks, with the rule "expect a hit on a sixteenth when two
of the four bars before had one there": over all eight, of the kicks expected 67 % came and of the kicks that
came 76 % were expected (hat 71 % and 80 %); Art Now 71 to 77 % and 84 to 90 % over its rows; the hardstyle
kick 85 % and 88 %; low hits on the jazz, rock and bossa nova tracks 40 to 53 % and 41 to 65 %.

To build: the engine remembers, per instrument, which sixteenths of the last bars had a hit named so, counted
from the beat (so a bar start that moves does not shift it). The publisher gives, as of display time, the next
sixteen sixteenths with how sure a hit of each instrument is on each (0, or the share of the last four bars:
0.5, 0.75, 1), channels `kick_next snare_next hat_next bass_next` (seconds to the next expected one, -1 when
none is expected within those sixteen), and the panel draws them right of the white line.
It repeats what the rows showed; it cannot be better than the names it is fed.

Marks:
- The forecast agrees with the same rule worked out afterwards from the engine's own hits: on Art Now and on
  the made-up song `base`, for kick and for hat, "of those expected, how many came" and "of those that came,
  how many were expected" are each within 5 points of the figure worked out afterwards.
- While one expected hit is pending its `_next` channel falls by one cook's time per cook (within 2 ms) on 95 %
  of cooks.
- The whole engine with publishing costs no more than 0.02 ms a cook over the build before (0.465 ms a block
  on Art Now).
- Every earlier gate still passes.

Results (0.9.0). Built as described; a hit's sixteenth is `Hit::g16`, the memory holds the last 128 sixteenths
per instrument, and the texture's rows 22 and 23 carry the forecast (no change of size). `inst_expect.py`:
- Art Now, worked out afterwards and as it went: kick 72 % and 84 % against 70 % and 83 %; hat 79 % and 90 %
  against 78 % and 89 % (snare 77 and 86 against 76 and 86; bass 82 and 88 against 81 and 87). `base`: kick
  63 % and 82 % against 64 % and 80 %; hat 100 and 100 against 98 and 97. Within 5 points: met.
- The countdown is steady on 99.8 to 100 % of cooks: met.
- Cost, five runs of each on Art Now with publishing: 0.443 ms a block at 0.7.0 and 0.467 ms now; 0.8.0 stood
  0.027 ms over 0.7.0 when it was measured, this build 0.024 ms. No measurable cost: met.
- Parity six files nine stages each, the made-up-song checks, the attribute and publishing checks, the moments
  check and `inst_parity.py`: all pass.
In TouchDesigner 2025.33550, on the bossa nova track, muted: 76 channels, sixteen sixteenths given 0.03 to
1.76 s ahead, the four `_next` channels counting, `ToNext('kick')` answering in beats, the shader compiled, no
error; the expected hits draw right of the white line in all four rows. Saved as `Foresight.11.toe`,
`foresight_test.tox` exported again. No soak of this build.
The forecast is only as good as the names: on that bossa nova track it expects kicks, snares, hats and bass on
the same eighths, because that is what the rows showed there.

## 0.9.0 reopened (2026-12-15, 19:00 to 19:15)

Reopened from the saved project in a fresh process (`Foresight.12.toe`, 2025.33550). Before and after are the
same: 35 operators, eleven DATs, 76 channels, eighteen on `out_main`, fourteen event columns, 76 labels, the
shader compiled, no error, 60 fps, Art Now playing with the sound on. Still owed for 0.9.0: a soak.

## Example visuals (2026-12-15, evening)

Asked for: a handful of renders that take the data and show it, in the spirit of a music player's visualizer
turned all the way up, for the readme. Built as `/project1/visuals`, a component beside the listener that reads
only `out_data`: one fragment shader per look, a shared bloom and finish after them. The listener is untouched.

Each look hangs on something the usual audio-reactive patch does not have:
- Horizon: a warning's countdown (a ring that reaches the disc when the moment is due), the moment itself, hits
  placed by lane and stereo place, tension as colour, the phrase as a dial.
- Incoming: the times of the coming beats, bar starts, phrase start and warned moment, and the expected hits, each
  drawn at its distance in seconds; behind "now", the texture's spectrum history and the last beats and hits.
- Strata: the spectrum history as ridges on the half beats, the tension history as their colour, key moments as
  rules.
- Bloom: a feedback current that the beat, the bar count, the warning and the moment steer; the strongest note
  picks the ink.
None of them uses the kick, snare, hat and bass names except the expected-hit marks in Incoming.

Over the sixteen test tracks at 0.9.0 the same offline run counts six warnings that landed and seventeen that
came to nothing.

Recorded on the hardstyle test track from 44 to 58 s, where the engine (run offline first, `viz_moments.py`)
gives a drop at 51.2 s, a warning from 51.2 s and its landing at 52.9 s. Recorded frame by frame with real time
off (`viz_render.py`, 1920 x 1080, 60 frames a second, 840 frames each).

Checks (`viz_check.py`, on the four recordings):
- No frame written twice in a row: 0 of 840 in each.
- Picture against sound, with the sound held back by the component's `Delay` of 100 ms: the frame-to-frame rise
  in brightness follows the rise of the sound above 2 kHz best at a shift of 0 frames (Horizon and Incoming; one
  frame either side scores about nothing). Against the low end alone the best shift reads 2 frames early, because a
  kick's low end swells after its attack; that measure is the wrong ruler.
- Cost at 1920 x 1080 on an RTX 2080 Ti, the look running in real time: the look's shader 0.6 to 1.8 ms of GPU
  time a frame, the bloom 0.9 to 1.7 ms, the finish 0.06 ms. The frame rate read 60 for three looks and 32 for
  Horizon, read once, four seconds after switching to it; not read again.
Not done: a soak of the looks, and they were judged from recordings and contact sheets, not by eye in real time
with sound.

One trap: nothing asks a look to cook unless a viewer, a recorder or a script does, so its feedback loop stands
still between captures. Judged that way, Bloom looked broken for four attempts.

## From Prism to Golden Kubricks, a particle look (2026-12-15 to 12-16)

Asked for: a geometric look made of primitives, colourful, in large particle systems that show the music directly
and obviously, with scale and rotation that react, moving as a good particle system does, with clear hierarchy,
contrast and detail, square. Built as `/project1/visuals/prism`, the fifth entry in `Look`, under the name Prism.

The first version was neon on black: a glass crystal, glowing bevelled solids, a mirror floor with a polar grid.
The owner's verdict: "it's good but the graphics are feeling generic, like they are stock imagery. movement is good
but the edm vibe is cheesy." A first repaint, the same scene in matte pigments on a grey sweep, still read as
stock: catalogue solids on a studio backdrop.

The second version kept the sim and changed what is seen: flat painted card on a sheet of white paper seen from
about 20 degrees above, one low lamp, and the cast shadows doing the drawing (a second pass drew every solid's
shadow into a picture of the floor); the figure was sixteen hoops on one axle. Measured on that version:
the owner's session held 60 frames a second with it, and the picture followed the rise of the low end 4 frames
(67 ms) after it in the file, where the neon version also sat. The owner rejected it: "it looks worse, durty, bad
composition, flat, boring ... missing our high end 3d". That version no longer exists.

Then back to the first version, its styling taken away one family at a time to find what read as stock. It was
the glowing outlines on every face. Under them the solids are smooth, glossy and bevelled, and that stays.

The focal point. The crystal did not fit a swarm of small solids. A formation of 96 small jewels in its place had
no focal point (the owner: "it's just too busy now"). One cube of 27 jewels did.

The palette went to gold, white and black, with stones, and the look was renamed Golden Kubricks (`kubricks`).

What is seen now:
- About 17,000 bevelled solids over a black mirror floor, in gold, white and black.
- The centre: one cube of 27 jewels. On every beat one slice turns a quarter and settles, and
  the turns add up, so the cube scrambles as the music plays. Each side of the whole cube is a different stone set
  in gold frames: white marble, black marble veined with gold, polished gold, brushed brass, mother of pearl, onyx.
  Each jewel belongs to a part of the spectrum: it stands out from the cube as far as that part is loud and carries
  a gold inlay square that grows with it. The cube lands on the beat and rolls a quarter through the air on each
  one, moving up and down with the music.
- The camera works in shots (orbit, wide, close up, telephoto, top down, drone, low, dolly, zoom), cut on the
  song's key moments.
- A low hit throws gold cubes from the middle, a mid hit white solids from the side it sounded on, a high hit small
  gold pieces from above. Every beat sends out a ring of pearls. Each of the 64 bands is a black column capped in
  gold and a sparse fountain of cut stones.
- A warning draws a line closing on the ring and pulls the cube's joints tight; the moment throws the jewels apart
  before they come back together.

How: 16,896 particles, one texel each, in four state pictures stepped by a shader (`glsl_sim`). A GLSL material
draws each as one square facing the eye and ray-casts the bevelled solid inside it, with depth written per pixel.
A second pass draws the scene's image in the floor. The cube's state, each jewel's place and a quaternion, lives in
one row of the same state pictures, and a quarter turn is committed on every beat. No TouchDesigner camera or
lights. Its GPU time has not been measured for this version.

### Seven looks in one component (2026-12-16)
The seven looks are now in one component, `/project1/visuals`, each in a base COMP of its own: `horizon`,
`incoming`, `strata`, `bloom`, `kubricks`, `choir`, `polyphony`. `Look` picks one and only the picked look cooks.
`Resolution` on `visuals` sets the output size of every look. Horizon,
Incoming, Strata, Bloom and Golden Kubricks share the bloom and finishing pass, which Prism went round; Medusa Choir and
Polyphony finish their own picture and carry their own parameters. Those two were built by another author:
Medusa Choir is scene V of a five-scene piece (the others Medusa, Nacre, Vigil and Vespers, picked with its
`Scene`), 30 jellyfish of which the four big ones follow kick, snare, bass and hat, fourteen split the spectrum and
twelve follow the notes C to B; its Choir scene draws about 1.44 million points and needs a strong GPU. Polyphony
is two groups of individually folded leaves, blue and vermilion, in cyanotype, vermilion and metal leaf on paper;
low and mid hits open the leaves, and hits throw ink, paper and brass flecks that carry the momentum of each hit.

### Strata and Bloom reworked (2026-12-16)
Strata: besides the ridge on every half beat there are three finer ridges between each pair, the ridges bend
smoothly between bands, their edges are antialiased, each band draws a fold down the slope, and the sun sets behind
the land. Bloom: the ink is petal colours (rose, hot pink, magenta, orchid, violet) round a cream-yellow heart,
deepening to plum and indigo as it travels. The GPU times under Example visuals were measured before this.

### A global shortcut, version 0.9.1 (2026-12-16)
The listener component has the global shortcut `Foresight`, so a parameter in any network can read
`op.Foresight.Value('beat_phase')` (any of the 76 channels by name), `op.Foresight.Tension`, `.Bpm`, `.Confidence`
and `.Warning`; `op.Foresight.ToNext('phrase')` and `.Events()` work as before. `Value()` raises an error that names
the channel when there is none of that name. The CHOP outputs (`out_main`, `out_chans`) are still there to wire.
Engine version 0.9.1.

### Golden Kubricks, the explosion, live input (2026-12-16, evening)
The look is renamed Golden Kubricks (`kubricks`). A really big moment (a build that lands, the low end coming back,
the largest of the rest) blows the cube apart: every jewel is thrown out along its own line, some further than
others, hangs, and is drawn back in about 1.3 seconds, with a small squeeze as the cube closes. `Resolution` on
`visuals` now sets the output size of all seven looks; the three that were built square render at any shape.
The listener component gained a fuller live input from another author (a device menu, a monitor to `Destination`,
buffers, gain); `Refresh Inputs` and `Refresh Outputs` now also update their menus. Tried by the owner with music
through a virtual audio cable. In the panel's score the hit marks changed width as they scrolled (one column of
history is 2.65 pixels wide and each pixel took one reading); each pixel now takes four readings across its width.

Not done: a soak; only two tracks were looked at in recordings; the README's montage clip shows the cube look
before the explosion was added.

## Big moments from an energy jump (2026-12-16, version 0.9.2)

The owner: Foresight does not find the big moments in most songs; it should fire on the bangers, where there is a
lot of energy for that moment in the song, live and on any music. Step one of two (step two, learning the song as
it plays, is not in this). Built in the worktree `Foresight-wt-moments`, measured in `sndviz-lab/moments_study`.
No TouchDesigner was run.

**The reference, made before the rule and not changed after.** Nobody listened: it is a rule's answer that hears
the whole file (`scripts/moments_reference.py`, `moments_study/reference.json`). Energy per 23 ms frame: the mean
of loudness (the frame's power in dB) and fullness (the mean of the four bands' levels in dB, under 150 Hz, to
800, to 4000, above), as a power mean over a quarter second. A big moment where the median energy of the next 4 s
stands at least 3 dB over the median of the 8 s before, at least 2.5 times the track's usual such jump (its 75th
percentile over the whole track), with the 4 s after at least 0.6 of the way up the track's range (10th to 98th
percentile); not in the first 8 s of sound; at least 8 s apart. Its time is where the new level is reached and
held (the quarter-second energy stays within 6 dB of it for 2 s), then the sharpest onset within 0.1 s. Two
earlier versions were thrown out after looking at the zooms (`pictures/reference_zooms.png`): a mean let a gap
after the owner's held-out song's return pull its time 4 s late, and a shorter jump put Art Now's return on a pickup hit a second
before bar 81. 14 moments on 14 tracks, 12 of them strong (4 dB or more); none on the ambient, solo piano, bossa
nova and Coin of the Realm tracks. Held out of all tuning, chosen before the rule existed: the owner's held-out song and the hip hop
track (reggae was the first choice and was swapped because its only moment is at 10 s, before a live rule can
judge anything).

**The score** (`scripts/moments_score.py`): a moment is found when an arrival mark (kind 0, 1 or 3) says it
sounded within one beat of it (the listener's median beat, 0.3 to 0.75 s), or 0.5 s with no beat. Off: the
mark's time less the reference; seen: when the mark was known less the reference; age: how old the mark already
is when known. An extra mark has no reference moment within reach.

**The rule** (`jumpFrame` in `foresight_core.h`, once per slow frame, causal). The energy as above, its power mean
over the last beat against the median of the sixteen beats before that (with no beat, confidence under 0.3: half
a second against eight seconds). Constants, in one place at the top of the file:
- `JUMP_DB` 3: the last beat at least 3 dB over the bars before;
- `JUMP_USUAL` 2.25: and at least 2.25 times the song's usual jump (75th percentile of its size so far);
- `JUMP_HIGH` 0.5: and at least half way up the song's range so far (10th to 98th percentile of beat energies,
  counted from where there are bars before, so a quiet start does not stretch it);
- `JUMP_FROM` 0.5: from bars no higher than half way: an arrival, not a swell in a part that was already full;
- `JUMP_HOLD` 0.75: beats it must hold, unless a big moment on a bar start (the onset rule) lands between where it
  began and half a beat after it first passed; then at once, and that bar start's size times `JUMP_BONUS` 0.25 is
  added;
- `JUMP_REST` 8 s: the frames passing must begin 8 s after the last mark; `JUMP_SONG` 16 s: none in a song's
  first 16 s; a silence of 2 s or more (`RESTART`) starts a new song's range;
- size: its rank among the song's big moments so far (1 for the biggest yet), times 0.75 plus a quarter for how
  far over what counts (full at `JUMP_FULL`, 3 times), plus the bonus, at most 1.
- its time: where it began (back from the first passing frame while the last beat stood more than a quarter of
  that jump over the bars before), then the hardest hit from there to the first passing frame; a bar start within
  a quarter beat of that hit gives the time instead. The mark carries that time, not the time it was known: the
  publisher allows it (`Moment::time` and `known` are separate) and shows it as already that old.
- `sensitivity` on the engine, `Big Moment Sensitivity` on the operator (0 to 1, default 0.5): `JUMP_DB` and
  `JUMP_USUAL` times 2^(1 - 2 x sensitivity).
The bar-start rule no longer marks on its own (it made most of 0.9.1's extra marks); the warnings, their verdicts
and the tension still read it as before.

**The drop.** The low end is out after two bars without a strong low frame (`LOW_BARS` 2), or 2 s with no beat
(`LOW_HOLD`), for the `low_end` channel and the drop alike. A drop now also needs the music to jump with it within
a beat: the rule's tests without `JUMP_FROM` and the hold. Without that the looser hold gave the solo piano 21
drops (from 10) and the ambient track 6 (from 1); with it, none on either. When a drop is marked, no big moment is
marked beside it for that arrival. Its time is still when the low end came back; the pulse waits for the jump.

**Tuned** on the twelve other tracks together, never per track, first in Python on what the 0.9.1 listener hears
(`scripts/moments_proto.py`, sweeps over the constants), then in the core. Held out checked once, at the end.

| Track | Reference (strong) | 0.9.1 found / extra | 0.9.2 found / extra | 0.9.2 seen, s |
|---|---|---|---|---|
| ambient (no big moment) | 0 | 0 / 8 | 0 / 2 | |
| bossa nova | 0 | 0 / 13 | 0 / 2 | |
| solo piano (no big moment) | 0 | 0 / 17 | 0 / 1 | |
| dubstep | 1 (1) | 0 / 56 | 0 / 1 | |
| funk | 4 (4) | 0 / 45 | 2 / 6 | 0.73 |
| hardstyle | 1 (1) | 1 / 34 | 1 / 1 | 0.15 |
| jazz 1973 | 1 (0) | 0 / 40 | 0 / 2 | |
| jazz Coin of the Realm | 0 | 0 / 8 | 0 / 0 | |
| psytrance | 1 (1) | 0 / 30 | 1 / 2 | 0.49 |
| reggae | 1 (0) | 0 / 27 | 0 / 1 | |
| techno Art Now | 2 (2) | 1 / 19 | 1 / 0 | 0.40 |
| waltz | 1 (1) | 0 / 40 | 0 / 1 | |
| hip hop (held out) | 1 (1) | 0 / 17 | 0 / 0 | |
| the owner's held-out song | 1 (1) | 1 / 54 | 1 / 1 | 0.67 |
| all | 14 (12) | 3 / 408, 413 marks | 6 / 20, 26 marks | 0.58 |

0.9.1's three are about chance with 413 marks. In 0.9.2: median off 0.13 s, median seen 0.58 s after the
reference moment, median age when known 0.41 s (the Golden Kubricks blast fades from 0.45 s of age, so it shows
most of it; `Delay` takes off what it holds back). Marks on the two tracks with no big moment: 3 (0.9.1: 25).
Drops: 2 (0.9.1: 19). Of the six found, hardstyle's is the warning that landed (unchanged); the new rule's own
mark there fires 1.6 s early on the riser before the drop. Held out: the owner's held-out song found (the drop at 3:28.5, 0.28 s
after the reference, known 0.67 s after), plus its landed warning 2 s later counted extra; hip hop missed (its
arrival is 2.0 times its usual jump, 2.25 is asked).

Checks (`scripts/moments_checks.py`, `checks_0.9.2.txt`): the marks are identical in 735-sample blocks, ragged
blocks and all at once (Art Now, psytrance, funk). A track, 3 s of silence, then Art Now: nothing in its first
16 s and as many marks as alone, but the one mark takes the pickup hit at 153.63 s instead of the downbeat at
154.59 s, because the rest of the listener (tempo, hit levels) does not start again after a silence.
Sensitivity, through the command line's `--sensitivity` (the operator's parameter was not tried in
TouchDesigner): 2 big moments and drops on the twelve tuning tracks at 0, 19 at 0.5, 72 at 1.
The engine's gates against this build (`scripts/moments_gates.py`, `gates_0.9.2.txt`): parity with the Python
version on Art Now and the base, sparse and step songs, every stage within its marks (beats, hits, sizes, tension
and warnings are untouched); the block-size, made-up-song, 48 kHz and tap checks pass; the attribute checks pass.
`engine_moments.py songs` fails two marks written for 0.9.1's drop: on `base` the drop is stamped at bar 33
(64.37 s) but its pulse comes 0.23 s later, when the jump is seen; on `sparse` only the bar 25 drop is left. Its
first, at 8 s, is the song starting (nothing in a song's first 16 s now), and its return at bar 33 is 7.4 dB over a
usual jump of 6.3 dB, short of 2.25 times it: that song's beats swing hard between kick and no kick.

**What is still wrong.**
- A live rule with about a beat to decide cannot tell a riser or a pickup before the arrival from the arrival:
  hardstyle fires 1.6 s early on its riser, the waltz 1.1 s early, and the joined-songs run takes Art Now's pickup.
- A gradual arrival (funk 3:06, dubstep 2:22) passes late, so its time can land outside a beat.
- Re-entries after one or two bars out inside a full part (psytrance 1:10, 2:37, 5:12) do not fire: the bars before
  are not low enough (`JUMP_FROM`). The reference leaves them out too, so the score does not see it.
- Music whose energy swings beat to beat (sparse kicks, strummed acoustic music, the made-up songs) has a large
  usual jump, and its arrivals do not clear 2.25 times it.
- On music with no big moment it still fires now and then: ambient 2, bossa nova 2, solo piano 1.
- The reference is a rule. The owner's ears are the judge.

## Big moments, round 2 (2026-12-16, evening, version 0.9.3)

What a look at 0.9.2 found: far fewer false marks, but 6 of 14 is not enough, and two things are wrong in
kind: it fired on the riser before a drop and was then held off the real arrival by the rest time, and it never
marks the music slamming back after a short break (the owner's held-out song does it from 1:10 to 1:35). Also asked: a
better normaliser than one multiple of the usual jump, the two made-up-song checks back, and no more marks on the
tracks with no big moment. 0.9.2's sources are kept as `moments_study/foresight_*_0.9.2.h`, its operator as
`ForesightTOP_0.9.2.dll`.

**The reference, a second class.** The first class is unchanged. Re-entries (`moments_reference.py`, `class` 2 in
`reference.json`, zooms in `pictures/reference_zooms_reentries.png`): the quarter-second energy falls under the
median of the 4 s before by 8 dB or twice the track's usual dip (how far it falls under that median at its 5th
percentile), whichever is more, from a level at least 0.6 up the track's range; it comes back within 3 dB of that
level at most 0.4 s after it was last half that deep, 0.2 to 6 s after the break began, and its median over the
next 2 s stays within 3 dB. Not within 2 s of a first-class moment, 2 s apart. The usual-dip term was added after
the first try gave the waltz 20 (the gaps between its strums); the 0.4 s is measured from half depth because
the owner's held-out song's breaks swell back over a riser. 15 re-entries: the owner's held-out song 7 (1:12.8, 1:16.3, 1:24.4, 1:32.3, 3:32.0, 3:39.9,
3:47.9), Art Now 3, reggae 2, bossa nova, hardstyle and the waltz 1 each; none on the ambient and solo piano tracks.
The held-out pair stays the owner's held-out song and hip hop, so 7 of the 15 are held out.

**What changed in the rule** (`jumpFrame`, constants at the top of `foresight_core.h`):
- The jump is measured over the last half bar (`JUMP_NOW` 2 beats; 1 s with no beat), not one beat. This is the
  better normaliser: a half bar evens out the swing from kick to no kick before the jump is set against the
  song's usual jump, which falls with it. On the 0.9.1 features, at the same 12 references, events that are not
  moments but score above the 8th reference fell from 6 to 3. Other normalisers were tried and lost to it: the
  fullness jump against its own usual, the 90th, 98th and 99th percentile of the signed jump, its spread, and the
  spread of the bars before.
- Body (`JUMP_BODY` 0.5): the fullness must rise at least half as fast as the loudness. Hardstyle's riser raises
  the band under 150 Hz by 35 dB while the rest falls; the drop fills all four bands.
- A clearly bigger arrival (`JUMP_BIGGER` 1.5 times the last one) may mark inside the 8 s rest; a run of passing
  frames that began before the last mark never marks.
- Where it began: walked back on the fullness, not the energy, so a loud pickup does not pull the time early.
- `JUMP_FROM` 0.6 (was 0.5), and the bars before are judged against the song's range or the span up to the new
  level when that tops it: early in a song the range is only the intro, and psytrance's first drop sat at 0.53.
- Re-entries (`BREAK_*`): the last quarter second falls under the median of the bars before by `BREAK_DB` 8 dB or
  `BREAK_USUAL` 7 times the song's usual jump, from high in the range; from half that depth to all of it within
  `BREAK_RISE` 0.4 s (a cut, not a fade: this took the piano's phrase ends out), back within `BREAK_BACK` 3 dB
  within 0.4 s of being half deep (a slam), held `BREAK_HOLD` 0.75 beat (not one strum), `BREAK_MIN` 0.2 to
  `BREAK_MAX` 6 s long, at least `BREAK_REST` 4 s after any mark, not where a drop marks the same arrival. Size
  0.4 to 1, from length (full at `BREAK_FULL` 4 s) and depth (full at 24 dB). The usual-jump term is what keeps
  the strummed and plucked tracks out: their gaps are as deep as a dance track's breaks, but they move far more.
- The drop: the low end back after two bars, and the bands above it not more than `DROP_DUCK` 6 dB under their
  last second as it comes (a riser or a boom ducks them; hardstyle's does by 12 dB). The jump gate stays only where
  there is no beat to follow. Was the gate worth it? Only there: without it the solo piano gets 21 drops, the
  ambient track 6, Coin of the Realm 5 and the psytrance intro 8 (27 marks on the two tracks with no big moment);
  with it everywhere, as in 0.9.2, the made-up songs fail (the base drop's pulse 0.23 s late, sparse keeps 1 of 3).

**Tuned** on the twelve other tracks, together, by building the core and scoring (`r1` to `r9` and sweeps in
`moments_study`); held out checked once, at the end.

| Track | Big moments (ref) | 0.9.1 | 0.9.2 | 0.9.3 | Re-entries (ref) | 0.9.1 | 0.9.2 | 0.9.3 | 0.9.3 extra |
|---|---|---|---|---|---|---|---|---|---|
| ambient (no big moment) | 0 | | | | 0 | | | | 0 |
| bossa nova | 0 | | | | 1 | 0 | 0 | 0 | 2 |
| solo piano (no big moment) | 0 | | | | 0 | | | | 0 |
| dubstep | 1 | 0 | 0 | 0 | 0 | | | | 2 |
| funk | 4 | 0 | 2 | 2 | 0 | | | | 8 |
| hardstyle | 1 | 1 | 1 | 1 | 1 | 1 | 0 | 1 | 0 |
| jazz 1973 | 1 | 0 | 0 | 0 | 0 | | | | 0 |
| jazz Coin of the Realm | 0 | | | | 0 | | | | 1 |
| psytrance | 1 | 0 | 1 | 1 | 0 | | | | 3 |
| reggae | 1 | 0 | 0 | 0 | 2 | 1 | 0 | 2 | 2 |
| techno Art Now | 2 | 1 | 1 | 1 | 3 | 0 | 0 | 1 | 3 |
| waltz | 1 | 0 | 0 | 0 | 1 | 0 | 0 | 1 | 2 |
| hip hop (held out) | 1 | 0 | 0 | 0 | 0 | | | | 2 |
| the owner's held-out song | 1 | 1 | 1 | 1 | 7 | 0 | 0 | 5 | 1 |
| all | 14 | 3 | 6 | 6 | 15 | 2 | 0 | 10 | 26 |

All marks: 413 (0.9.1), 26 (0.9.2), 43 (0.9.3); extra, no reference near: 406, 20, 26. On the ambient and solo
piano tracks: 25, 3, 0. Median seen after the reference: big moments 0.15, 0.58, 0.63 s; re-entries 0.49 s in
0.9.3. Median age when known 0.46 s. Hardstyle's big moment is now the rule's own mark at the drop (52.82 s),
nothing on the riser. Held out: the owner's held-out song's drop and 5 of its 7 re-entries (1:16.3 falls 3.5 s after the 1:12.8
one, inside the 4 s rest; 3:32.0 falls inside the rest after the drop at 3:28.5); hip hop's arrival missed again (its intro
swells nearly as loud: 3.8 dB over the bars before, against a usual jump of 4.4 dB) and 2 re-entries marked that
the reference does not have.
Checks (`checks_0.9.3.txt`): marks identical in 735-sample blocks, ragged blocks and all at once (Art Now,
psytrance, funk); sensitivity 0, 0.5 and 1 give 5, 29 and 170 big moments and drops on the twelve tuning tracks.
The new song after 3 s of silence: nothing in its first 16 s, but 4 marks where Art Now alone has 5 (the break at
3:17.8 is missing and two times move by half a second): the rest of the listener, its tempo and hit levels, does
not start again after a silence, and the half-bar windows follow its tempo. That check now fails. (Round 3: the
same marks move when Art Now alone only starts a few samples late, so this cause is not proven.)
Gates (`gates_0.9.3.txt`): parity with the Python version on Art Now and the base, sparse and step songs within
every mark; block-size, made-up-song, 48 kHz and tap checks pass; attribute checks pass; and `engine_moments.py
songs` passes all its marks again: the base drop on bar 33 to the frame, sparse's three drops. The gates ran on the
build before one fix (the sensitivity made breaks easier instead of harder below 0.5; at 0.5 it changes nothing).

**What still fails.**
- Big moments stay at 6 of 14. Art Now's first (0:26.9) is marked a second late at the top of its ramp; the
  waltz's a second early on a strum; dubstep's and funk 3:06 rise slowly (funk's drop takes that arrival 0.53 s late,
  just outside the reach); funk 0:16, reggae 0:10 and 1973 come too early in the song or are too small.
- Funk marks 8 re-entries the reference lacks, at its stop-time hits; Art Now and hardstyle mark a few more breaks
  than the reference keeps. By the pictures most look like real cuts; the reference's rule is stricter than the
  live one.
- The re-entry's 4 s rest costs a break that follows another mark inside it (the owner's held-out song, 1:16.3 and 3:32.0).
- Bossa nova's one re-entry is lost to the usual-jump term that keeps its strum gaps out.
- The reference is still a rule. The owner's ears are the judge.

## Big moments, round 3: songs with no silence between them (2026-12-16, night, version 0.9.4)

Asked: make 0.9.3 hold up on live input, where songs follow each other with no silence; show a mark from the later
of when it sounded and the display time it is first shown at; say what the delay to an arrival is made of and
measure a quicker hold; take the debug hooks out of the core. No new attempt at the 14 reference arrivals.
Pass marks, from the request: in each pair the second track keeps all its marks but at most one, with at most one
more after its first 16 s; on single tracks nothing worse than 0.9.3 (found, extra marks, none on the ambient and
solo piano tracks).

**What carries over from one song to the next.** Without 2 s of silence the jump rule never starts again. In 0.9.3
it held, of the song so far: the range's top and floor (98th and 10th percentile of the half-bar energy) and the
usual jump (75th percentile of its size), each over up to the last 16384 frames (about six minutes at 43 frames a
second), and the ranks that size a mark (every arrival since the song began). The rest of the listener already
forgets: the tempo fit weighs each older beat 0.9 times the next, and the levels hits are measured against
(`Level`) are the 98th percentile of the last minute. Neither explains a lost mark below.

`moments_mix.py` joins two tracks with a 4 s crossfade and matches the second track's marks (kinds 0 and 3) alone
against in the mix within 1 s. On 0.9.3 (`mix_0.9.3.txt`) two of the five pairs pass: the owner's held-out song
after hardstyle keeps 1 of its 6 marks (hardstyle's loud top holds its re-entries under half the range); Art Now
after psytrance keeps 2 of 5; hardstyle after the owner's held-out song adds a drop on its riser at 51.2 s and a
mark at 232.0 s.

**Tried**, on the twelve tuning tracks (`score_<label>.tsv`, the mix in `try_<label>.txt`; no mix run of mem* was kept).
The ranks set only a mark's size, not whether it marks, so they move none of these columns; 0.9.4 gives them the
top's memory.

| Label | Top | Floor and usual jump | Not gathered | First mark | Big | Re-entries | Extra | Quiet | Mix pairs passing |
|---|---|---|---|---|---|---|---|---|---|
| 0.9.3 | song | song | - | 16 s | 5/12 | 5/8 | 23 | 0 | 2 of 5 |
| mem30 | 30 s | 30 s | - | 16 s | 2/12 | 3/8 | 25 | 0 | |
| mem60 | 60 s | 60 s | - | 16 s | 3/12 | 4/8 | 25 | 2 | |
| mem120 | 120 s | 120 s | - | 16 s | 4/12 | 5/8 | 23 | 0 | |
| v1 | 60 s | floor 60 s, usual song | - | 16 s | 3/12 | 4/8 | 25 | 0 | 3 of 5 |
| v3 | 60 s | floor 60 s and at least 6 dB under the top, usual song | 8 s | 16 s | 3/12 | 5/8 | 25 | 0 | 3 of 5 |
| v4 | song | song | 8 s | 16 s | 5/12 | 5/8 | 23 | 0 | 3 of 5 |
| v6 | 60 s | song, the floor at least 6 dB under the top | 8 s | 16 s | 5/12 | 5/8 | 23 | 0 | 4 of 5 |
| v8 | 60 s | as v6 | 12 s | 16 s | 5/12 | 5/8 | 24 | 0 | 5 of 5 |
| v9 | 60 s | as v6 | 16 s | 20 s | 5/12 | 5/8 | 26 | 2 | 3 of 5 |
| **v10 = 0.9.4** | 60 s | as v6 | 12 s | 20 s | 5/12 | 5/8 | 23 | 0 | 5 of 5 |
| v11 | 60 s | as v6, over the last 180 s | 12 s | 20 s | 5/12 | 5/8 | 25 | 0 | 5 of 5 |
| v12 | 60 s | as v6, over the last 120 s | 12 s | 20 s | 4/12 | 5/8 | 22 | 0 | 5 of 5 |
| v13 | 30 s | as v6 | 12 s | 20 s | 4/12 | 5/8 | 26 | 0 | 5 of 5 |
| v14 | 120 s | as v6 | 12 s | 20 s | 5/12 | 5/8 | 23 | 0 | 4 of 5 |

(v2, v1 with the median for the usual jump: 36 extra. v5, v3 gathering from the start: as v3. v7, v6 with a 4 dB
floor: as v6. v15, 0.9.4 with no floor under the top, on all fourteen tracks (`score_v15all.tsv`, `try_v15.txt`):
re-entries 10 to 8 of 15 and reggae after hardstyle fails.) What each piece does, by these runs: a minute of memory
for the top lets a song's range come down from a louder song before (with 120 s or none, v14 and v4, the held-out
song after hardstyle keeps 4 and 1 of its 6 marks); a floor and usual jump of a minute or two lose big moments (v1,
v3, v12); the range kept at least 6 dB (`RANGE_MIN`) holds the re-entries when the last minute's top comes down;
not gathering the song's first 12 s (`JUMP_SETTLE`) keeps the crossfade out (Art Now after psytrance keeps 3 of 5 at
8 s, 4 at 12 s) but gives bossa nova a mark at 0:21.4; the first mark waiting 20 s (`JUMP_SONG`, was 16) so 8 s are
gathered takes Coin of the Realm's at 0:18.3, so the extra marks stay at 23. 0.9.4 is v10: the range's top and the
ranks remember 60 s (`JUMP_MEMORY`), the floor and the usual jump keep the song so far. v11, which makes those forget
after 180 s, passes the mix too and keeps psytrance's 4:31.6 after ambient, but adds two marks on funk (3:16.8,
3:29.1): not adopted, by the pass mark.

**0.9.4 in the mix** (`mix_0.9.4.txt`, `checks_0.9.4.txt`, all five PASS):

| Second track after first | Alone | Kept | Added, first 16 s | Added after |
|---|---|---|---|---|
| the owner's held-out song after hardstyle | 6 | 6 | 3.6 s drop, 7.6 s drop | none |
| reggae after hardstyle | 4 | 4 | 4.5 s | none |
| Art Now after psytrance | 5 | 4 (3:17.8 lost) | none | none |
| hardstyle after the owner's held-out song | 2 | 2 | 1.6, 3.6, 14.4 s | 232.0 s |
| psytrance after ambient | 3 | 2 (4:31.6 lost) | 13.2 s | none |

Seven marks come in the second tracks' first 16 s, at most three in one pair. Inside the crossfade (its first 4 s):
1.6 and 3.6 s in hardstyle after the held-out song, and a drop at 3.6 s in the held-out song after hardstyle. From 4
to 16 s: 4.5, 7.6 (a drop), 13.2 and 14.4 s. With no silence the 20 s wait never starts again, so the new song's
start is judged against the end of the old one. Only 1.6 s is new since 0.9.3 (`mix_0.9.3.txt`). The two lost
marks: psytrance's 4:31.6 has no reference (an extra mark alone). After ambient the floor and usual jump still hold
the ambient track (`trace_ambient_psytrance_0.9.4.txt`), and it fails two tests it passes alone: the floor is 26.7 dB
against 29.9, which puts the bars before at 0.67 of the range, over `JUMP_FROM` 0.6 (0.58 alone), and the usual jump
is 1.78 against 1.20, so the 3.2 to 3.3 dB jump is under the 4.0 dB it then needs (2.7 alone). Art Now after psytrance is not a no-silence case: psytrance's tail has 2 s of
silence, so the range starts again at the join. Its 3:17.8 hangs on where the frames fall: Art Now alone, only
started 300, 700, 1500 or 2900 samples late, loses it every time, and 0:32.2 too at 300 and 1500
(`shift_0.9.4.txt`, `moments_shift.py`). Three other tracks tried the same way: reggae loses 2:23.4 at 2900
samples, hardstyle gains 3:52.0 at 700, 1500 and 2900 (the mark it adds after the held-out song), psytrance does not
move.

The old two-song check (Art Now after psytrance and 3 s of silence) still fails: 4 marks where alone has 5 (3:17.8
missing, 0:32.2 at 0:31.7, 2:34.6 at 2:35.1); nothing in the second song's first 16 s passes. Round 2 put the
failure on the tempo and hit levels not starting again; `shift_0.9.4.txt` shows the same marks moving with no first
song at all, so that cause is not proven.

**When a mark shows** (`foresight_publish.h`). Each mark (big moment, warning landed or not, drop) enters the marks
rows at the later of when it sounded and the display time it is first shown at. With `Delay` at 0 it shows new the
moment it is known; with `Delay` at least as long as it took to know, it shows at the moment it sounded. 0.9.3 put
in its own time, so with `Delay` at 0 it showed already old: a median 0.46 s (`score_0.9.3.tsv`). `fs_cli` now writes,
per published block, the age each new mark first shows at (`"shown"`). Checked with `--publish` (`checks_0.9.4.txt`,
all PASS): at `Delay` 0 every mark on Art Now (5, kind 0), funk (12, kinds 0 to 3), hardstyle (4, kinds 0 to 2) and
psytrance (6, kinds 0 to 2) first shows 0.0000 s old (one block is 0.0167 s); at `Delay` 0.7 s each mark known
within 0.7 s of sounding (5, 10, 4, 5, the same kinds) shows within one block of its own time.

**What the delay is made of** (`delay_0.9.4.txt`; `delay_parts_0.9.4.txt` from a copy of the 0.9.4 sources that
prints each arrival, not kept). Six of the 14 reference big moments are found, seen a median 0.63 s after them: the
hardstyle warning that landed 0.15 s, the held-out song's drop 0.37 s, and four of the rule's own arrivals:

| Reference | Mark put at | Window filling (mark to first passing frame) | Then waited | Fired by | Seen |
|---|---|---|---|---|---|
| funk 2:00.8 | -0.52 s | 1.14 s | 0.39 s | the hold (0.75 beat) | 1.02 s |
| funk 5:10.4 | -0.41 s | 1.13 s | 0 | a big moment on a bar start | 0.72 s |
| psytrance 0:56.9 | +0.23 s | 0.30 s | 0.19 s | a bar start, once known | 0.72 s |
| Art Now 2:34.6 | 0.00 s | 0.54 s | 0 | a bar start | 0.53 s |

Most of it is the half-bar window filling until the jump passes 3 dB and 2.25 times the usual jump (0.30 to 1.14 s).
The 0.75-beat hold binds on one of the four; three fire at once on a bar start. The rest is where the mark is put:
back at the hardest hit where the jump began. A quicker hold, 0.5 beat (`score_vholdall.tsv`, `delay_vholdall.txt`,
`mix_vhold.txt`): the same 6 of 14 and 10 of 15, median seen 0.63 s unchanged (only funk 2:00.8 comes sooner, 1.02 to
0.91 s), all five mix pairs pass, extra marks 26 to 30. Not adopted.

**Also changed.**
- The drop now waits `DROP_LOOK` 0.04 s (two frames) for the bands above the low end to duck before it counts: in the
  mix hardstyle's riser marked a drop (51.2 s) on the frame the low end came back, before the bands fell. On the
  single tracks it takes psytrance's drop at 4:16.1 (no reference) away, and the held-out song's drop is known
  0.04 s later (seen 0.33 to 0.37 s).
- `JUMP_DEBUG` and `JUMP_MARKS` are out of `foresight_core.h`; `moments_debug.py` moved to `moments_study/retired`.

**0.9.4 on every track** (`score_0.9.4.tsv` against `score_0.9.3.tsv`): 6 of 14 big moments, 10 of 15 re-entries,
26 extra, 43 marks, none on the ambient and solo piano tracks, median seen 0.63 and 0.49 s, median age 0.46 s: the
same totals. By track: bossa nova one extra more (0:21.4), Coin of the Realm one fewer, psytrance's 4:16.1 drop gone
and an arrival at 4:31.6 instead, drops 5 to 4. Gates (`gates_0.9.4.txt`): all pass (block sizes, made-up songs 29
of 29, 48 kHz, taps, attributes, `engine_moments.py songs` with the base drop on bar 33 at 64.366 s and sparse's three
drops, parity on Art Now and the base, sparse and step songs). Sensitivity 0, 0.5 and 1: 4, 29 and 174 marks on the
tuning tracks. Builds: `moments_study/fs_cli_0.9.4.exe`, `ForesightTOP_0.9.4.dll` (and `engine/td`).

**What still fails.**
- Marks hang on where the frames fall: started a few samples late, Art Now loses one or two of its five, reggae
  one of four, and hardstyle gains one (`shift_0.9.4.txt`). Live input starts anywhere.
- Only the range's top and the ranks forget. The floor and the usual jump keep up to six minutes, so a quiet song
  before holds the next one's floor down and its usual jump up (psytrance after ambient loses one mark).
- Right after a join, with no silence, up to three marks in the new song's first 16 s (seven over the five pairs).
- The old two-song check fails, on marks that move with where the frames fall.
- Big moments stay at 6 of 14.

## A landing restarted the looks (2026-12-17, version 0.9.5)

Found in TouchDesigner recordings: on the hardstyle drop 0.9.4 showed the big moment and then, a few frames later,
the warning's landing with a time of its own. The looks react to the newest mark that is not a fizzle
(`viz_release()`), so its age went back to 0 and the reaction started again. Round 3 gave every mark, landings too,
the later of when it sounded and the display time it is first shown at; for a landing that confirms a mark already
shown that was wrong. In 0.9.1 the landing carried the moment's time.

**Change** (`foresight_publish.h`): a landing (kind 1) whose beat falls within `SAME_EVENT` 0.5 s of a big moment or
drop already shown, counted from when that one sounded to when it was sure, takes that mark's time: one event, one
age. A landing shown first or alone keeps the round 3 rule; a warning that came to nothing (kind 2) is unchanged.
Drops are now taken before the warnings' verdicts in each block, so a drop shown in the same block counts.

**Where it happened** (`together_0.9.4.txt`: every track through `--publish` at no delay and at 0.7 s, marks of
kinds 0, 1 and 3 first shown within 0.5 s of each other with different times): twice, both at no delay. Hardstyle:
the big moment shown at 52.88 s, its landing at 52.98 s. Funk: 5:11.15 and 5:11.23; that big moment carries 5:10.02,
where its jump began, but a bar start fired it at the beat the landing confirms, so matching on when it sounded alone
would miss it. No drop is followed by a landing on any track (the held-out song's are 2 s apart). At 0.7 s the two
show in the same block already. On 0.9.5: none on any track (`together_0.9.5.txt`).

**Checks.** `moments_checks.py together` (hardstyle and psytrance, the tracks with a warned landing): on 0.9.4
hardstyle at no delay FAILS (`checks_0.9.4_together.txt`); on 0.9.5 all four PASS (`checks_0.9.5.txt`). The no-delay
`shown` check now leaves out a landing that joins a mark shown before it, which shows that mark's age (funk 0.08 s,
hardstyle 0.10 s); every other mark still first shows 0.0000 s old, and the 0.7 s check is unchanged. The marks the
listener finds, the score and the mix are those of 0.9.4 (`marks_0.9.5.json`, `score_0.9.5.tsv`, `mix_0.9.5.txt`),
and so are the gates but for their timings (`gates_0.9.5.txt`, all pass); the old two-song check fails as before.
Builds: `moments_study/fs_cli_0.9.5.exe`, `ForesightTOP_0.9.5.dll` (and `engine/td`). Not looked at in TouchDesigner.

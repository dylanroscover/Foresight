# Foresight engine

Foresight listens to live audio in TouchDesigner and publishes what it hears for visuals to follow: the beat,
bar and phrase, every hit with its size, tension, a warning before a big moment, whether the low end is in
and the drop when it comes back, and what the sound is (levels, spectrum, colour, notes, stereo place). A first
trial names each hit as a kick, a snare, a hat or a bass note; it is not reliable yet (see Instruments). It is
one C++ operator inside one component.

Not released. Every channel, parameter and function name is a placeholder. What each value
means, the rules behind it, the pass marks and the test results are in `notes.md`.

## Try it

1. Open `Foresight.toe` from the repo's root in TouchDesigner 2025.33550 or later. The component is
   `/project1/foresight`; turn on `Play` and the song `tracks\techno-alex_beroza-art_now.mp3` plays on the default audio output.
   Or drag `td\foresight_test.tox` into a project of your own: it writes its operator file to
   `foresight/ForesightTOP.dll` beside that project, makes `foresight/tracks`, and starts with no audio file.
   `Plugin`, `File` and `Tracks Folder` are paths from the project's folder.
2. Press `Open Panel` on the component. The panel is 1280 x 720 and drawn pixel for pixel; that button opens
   it in a window of its own at exactly that size. The component's ordinary viewer stretches it on a display
   with scaling.
   - **Stage, centre.** The disc jumps on every beat, further on beat one. The dial fills over the eight bars
     of the phrase. The field's colour is the tension: cobalt, through magenta, to orange. A warning draws a
     black ring that closes onto the disc and lands on it when the big moment is due. A big moment cuts the
     field to white, then to orange if a warning said it would come, and a ring leaves the disc.
     `NO BEAT` shows while the clock is not sure there is a beat to follow.
   - **Clock, left.** Tempo, confidence, bar, beat in the bar, bar in the phrase, how often the listener
     changed its mind about the bar and phrase start, and the seconds to a warned moment.
   - **Sound, right.** Level (all, then four bands), stereo place per band and width, the twelve note classes
     (strongest in orange, bass note underlined), and six small scales: bright, noisy, edge, change, density, pump.
   - **Lamps.** On or off: beat, bar, phrase, then kick, snare, hat and bass (each lit for a fifth of a second
     after a hit was named so), low end (lit while the kick and bass are in), drop, warning, big moment, landed,
     missed.
   - **Spectrum.** 64 bands, eight to the octave from 40 Hz, coloured by level band.
   - **Score, bottom.** The last eight seconds scroll left: the spectrum over time, tension, then four rows
     of hits by what they were named: hat, snare, kick, bass (the hard ones bright; a name shows 70 ms or so
     after its hit, and the names are a trial: see Instruments), a magenta
     line under them for as long as the low end was in, beat and bar lines, phrase starts in orange. Marks
     over the tension: white a big moment, orange one that was warned, violet a warning that came to nothing,
     magenta a drop. Right of the white line is what the
     listener expects next: the coming beats, the next phrase start, the moment a warning points at, and in the
     four hit rows the hits it expects over the next bar (dim blocks, brighter the more of the last four bars had
     a hit on that sixteenth).
3. Pick another track from the `Track` menu. It lists `Tracks Folder`, which starts out as the thirteen test
   tracks in `tracks\` (credits in its README). `File` takes any other file. Either way the track starts
   from its beginning and the listener starts fresh. `Source` set to `Live Input` listens to an audio
   input instead: `Input Device` picks it (a virtual audio cable carries whatever this computer is playing;
   `Refresh Inputs` after plugging one in), and `Monitor Live Input` plays it on through `Destination`. If the
   picture and the monitored sound do not line up, `Output Buffer` moves the sound and `Delay` the picture.
4. `Tap Beat One` on the first beat of a bar if the count is off. `Tap Phrase Start` where a phrase starts,
   for example where a drop lands: it sets beat one and the phrase together, and warnings need it to be right.
5. `Delay` holds everything back so the picture lines up with the sound from your speakers. `Clock Lead`
   shows the clock early.

The component is externalized by Embody. `..\embody\project1\foresight.tdxn` is its network as text, and its
shader and Python DATs are files beside it in `..\embody\project1\foresight\`: edit them there or in
TouchDesigner, they stay in step. Saving the project rewrites the TDXN.

## Use it

The component has six outputs, in this order. The panel, the events and the points cook only while something
reads them. The channels also cook whenever the read-only `Tempo` and `Confidence` parameters are read, which
costs about 0.25 ms a frame.

| Output | What it is | Use it for |
|---|---|---|
| `out1` | The panel | Looking |
| `out_data` | One 512 x 140 texture of floats: every value, the spectrum, the last beats, events and key moments, and the last 11.9 seconds of everything | Shaders and materials, through the include below |
| `out_chans` | 76 channels, one sample each | Driving any parameter by reference or export |
| `out_events` | The last 128 events, one sample each, newest first: `number age lane strength size novelty step pan length open kick snare hat bass` | Instancing, scripts |
| `out_points` | The same events as points, each column an attribute, placed at (pan, lane, age) | POPs |
| `out_main` | Eighteen of the channels: `beat beat_phase beat_in_bar bar phrase_bar bpm confidence energy level tension warning moment low_end drop kick snare hat bass` | Starting out |

**Moments (version 0.9.5).** These do not need the bar or the phrase, only what is heard. `moment` is one frame
long, on a big moment, of two kinds:
- An arrival: the energy (loudness and fullness together) of the last half bar jumps over the four bars before
  it, by at least 3 dB and 2.25 times the song's usual jump, high into the song's range (its top from the last
  minute, its floor from the song so far), from bars in its lower part, with body (the fullness rising at least
  half as fast as the loudness: a riser or a boom is loud in one band and does not count), held for three
  quarters of a beat. A big moment on a bar start (the older onset rule) where the jump begins lets it fire at
  once and makes it larger; alone it no longer marks anything. One every eight seconds, unless a later one is
  half as big again. Size: its rank among the arrivals of the last minute (the biggest is near 1), a quarter of
  it from how large the jump is.
- A re-entry: the music cuts out or thins right down (8 dB under the bars before, or 7 times the song's usual
  jump, so strummed or plucked music's gaps do not count) and slams back within 0.4 s, for three quarters of a
  beat. Size: 0.4 to 1, from how long (up to 4 s) and how deep the break was. At most one every 4 s.
- With no beat to follow (confidence under 0.3) a beat counts as half a second. None in a song's first twenty
  seconds, and its first twelve (a fade-in, or the crossfade from the song before) do not count toward its range
  or usual jump; a silence of two seconds or more starts a new song's range. Live, songs often follow each other
  with no silence: then the range's top and the ranks forget after a minute, so a louder song before does not
  hold the next one down. The floor and the usual jump still keep the song so far, up to about six minutes.
- The mark carries the time the moment began (its hardest hit), and shows from the later of that time and the
  display time it is first known at. A mark shows at the moment it sounded when `Delay` is at least as long as
  the listener took to be sure of it (a median 0.46 s on the test tracks; up to 1.5 s for the arrivals found);
  with less it shows as soon as it is known, that much late, and new. A warning that lands on a big moment or
  drop already shown (its beat within half a second of the time from when that one sounded to when it was sure)
  is the same event: its mark takes that one's time, so a look reacting to the newest mark does not start again.
  `Big Moment Sensitivity` (0 to 1, default 0.5) moves what both kinds ask for: each 0.5 down doubles it, each
  0.5 up halves it.
- On the test tracks it finds 6 of 14 arrivals and 10 of 15 re-entries that a whole-file rule picks, with 26
  marks no reference explains and none on the ambient and solo piano tracks; 0.9.1 found 3 and 2 with 406. Five
  pairs of the test tracks joined by a 4 s crossfade, as in a DJ mix: the second track keeps every mark it has
  alone but one in two pairs, with at most one more after its first 16 s. `notes.md` has the tables and what it
  misses.
- `low_end` is 1 while the low end (kick, bass) is in and 0 while it is out; `low_end_age` is the seconds since
  that changed. Out is only known two bars after the fact (two seconds with no beat), and the age counts from
  the fact.
- `drop` is one frame long, when the low end comes back after two bars or more without it (two seconds with no
  beat) and the rest of the music does not fall away as it comes or in the 40 ms after (a riser or a boom ducks
  it). With no beat to follow the music must also jump with it within half a second, so a low piano note after a
  pause is no drop. Its value is how long it was out, 0 to 1 over sixteen seconds. It then stands for that
  arrival: no big moment is marked beside it.
- `energy` is how loud the music is, 0 to 1 against its usual loudest, eased over about a second.

**Instruments (a trial, version 0.8.0).** A small trained model names each hit the listener finds: `kick`,
`snare`, `hat` and `bass` pulse for one frame, as hard as the hit was, when a hit is named so (one sound can
be several of them). Each event carries the four answers, 0 to 1. A name comes about 70 ms after its hit, so
with `Delay` at 70 ms or more it shows on time, and with less it shows late. A sound the listener does not
find as a hit is not named.
- What it does today: on dance music the kick is mostly right (Art Now: 85 % of the calls are kicks and 89 % of
  the kicks are called; over three training runs 76 to 85 % and 86 to 93 %, and this is the best of them; the
  hardstyle test track 89 % and 81 %), and it no longer takes a lone bass note for a kick on the made-up test
  songs.
- What it gets wrong: no instrument meets its pass marks reliably (in this build only the bass does). On Art
  Now the snare fires on most drum sounds (1.6 a beat on the drums alone) and the bass fires on kicks. Acoustic
  drums are weak: on the jazz test track 61 % of the kick calls are right, most of the wrong ones on snares, and
  of acoustic kicks in held-back test mixes it calls half.
- Why, the marks and every number: `notes.md`. The model has only heard mixes made by a generator and real
  drumming recorded alone, never a real produced track with its parts known.

**Expected hits (version 0.9.0).** A hit of an instrument is expected on a sixteenth when two of the last four
bars had one named so there. `kick_next`, `snare_next`, `hat_next` and `bass_next` are the seconds until the
next expected one, -1 when none is expected within the next sixteen sixteenths; the texture carries all sixteen
with how sure each is (0.5, 0.75 or 1: the share of those four bars). On Art Now, of the kicks expected 70 %
came and of the kicks that came 83 % were expected; over eight test tracks the same rule gives 67 % and 76 %,
and on music played by hand about half. It repeats what the names showed, their mistakes included, and it is
wrong wherever the music changes.

**In a shader.** Wire `out_data` into a GLSL TOP, say which input it is, and include `foresight_glsl` (a DAT
inside the component; its file is `..\embody\project1\foresight\foresight_glsl.glsl`):

```glsl
#define FS_TEX sTD2DInputs[1]
#include <foresight/foresight_glsl>      // the path from your shader's DAT to the include, or its full path

float b  = fs_beat();               // 0 to 1 through the current beat
float t  = fs(FS_TENSION);          // any channel by its constant
float lo = fs(FS_LEVEL_LOW);        // 0 to 1, where 1 is as loud as this music has been getting
float s  = fs_spectrum(vUV.s);      // the spectrum, low to high
FsEvent e = fs_event(0);            // the newest hit: e.age, e.lane, e.size, e.pan, e.length, e.kick ...
float was = fs_history(FS_H_LEVEL, 2.0);     // the level two seconds ago
float k = fs_expect(0, 2);          // how sure a kick is on the third sixteenth from now (0 kick, 1 snare, 2 hat, 3 bass)
float in = fs_expect_in(2);         // and the seconds until that sixteenth
```

The panel is drawn this way (`..\embody\project1\foresight\glsl_panel_pixel.glsl`). The texture wants no filtering: the include reads it with `texelFetch`.

**In Python (global shortcut, version 0.9.1).** Python decides; per-frame motion belongs in the channels and the
texture. The component's global shortcut is `Foresight`, so a parameter or script in any network reaches it as
`op.Foresight`. The CHOP outputs above are still there to wire.

```python
fs = op.Foresight
fs.Bpm, fs.Tension, fs.Confidence, fs.Warning
fs.ToNext('phrase')                  # beats until the next phrase start; also 'beat' and 'bar', and 'kick', 'snare', 'hat', 'bass' for the next expected one'
fs.Value('beat_phase')               # any of the 76 channels by name; a name that does not exist raises an error that says so
for e in fs.Events(since=last):      # every event after number 'last', oldest first
    last = e['number']
```

Set `Callbacks DAT` to a DAT with any of `onBeat`, `onBar`, `onPhrase`, `onEvent`, `onWarning`,
`onConfirmed`, `onCancelled`, `onMoment`, `onDrop`, `onKick`, `onSnare`, `onHat`, `onBass`; `callbacks_example`
inside the component lists them with what each is given.

**Time.** Everything is published as of display time: `Delay` behind what was heard, with the clock
`Clock Lead` ahead of that. With a delay of about 70 ms or more a hit shows exactly at its own time plus the
delay, because the wait hides the time it took to find it.

## Example visuals

`/project1/visuals` in `Foresight.toe` holds seven looks, each in a base COMP of its own inside it: `horizon`,
`incoming`, `strata`, `bloom`, `kubricks`, `choir` and `polyphony`. Its `Look` menu picks one, and only the picked
look cooks. `Resolution` on `visuals` sets the output size of every look.
Horizon, Incoming, Strata, Bloom and Golden Kubricks share a bloom and finishing pass (a bloom, a filmic curve, a vignette
and grain); Medusa Choir and Polyphony finish their own picture and carry their own parameters.

Horizon, Incoming, Strata and Bloom are each one fragment shader that reads only `out_data` (wired to its input)
through `foresight_glsl` and a few shared helpers (`viz_common`). They are examples of what only this data allows:
a wind-up that starts on a warning and ends on the moment it points at, gates that reach "now" on the beat they
stand for, a landscape drawn from the texture's own memory. The shaders are files under
`..\embody\project1\visuals\`. At 1920 x 1080 on an RTX 2080 Ti a look costs 0.6 to 1.8 ms of GPU time a frame
and the shared bloom 0.9 to 1.7 ms, measured at 0.9.0, before Strata and Bloom were reworked.

Golden Kubricks (`kubricks`) is a particle system: 16,896 particles, one texel each, in four state pictures that a shader
steps every frame (`glsl_sim`). Hits, beats and the bands of the spectrum make the particles. A GLSL material
draws each as one square facing the eye and ray-casts the bevelled solid inside it, with depth written per pixel,
so solids hide each other correctly. A second pass draws the scene's image in the floor. At the centre is a cube of 27 jewels: the
cube's state, each jewel's place and a quaternion, lives in one row of the same state pictures, and a quarter turn
of one slice is committed on every beat. The cube lands on the beat and rolls a quarter through the air on each
one, moving up and down with the music. The camera works in shots (orbit, wide, close up, telephoto, top down,
drone, low, dolly, zoom), cut on the song's key moments. Nothing in it uses TouchDesigner's camera or lights. Its GPU time has not
been measured.

Medusa Choir (`choir`) is an ensemble of 30 jellyfish: the four big ones follow kick, snare, bass and
hat, fourteen split the spectrum, and twelve follow the notes C to B. A school of 48 more, which play the bands and
notes again, swims round them where the composed view never looks. It is scene V
of a five-scene piece; the other scenes are Medusa, Nacre, Vigil and Vespers. Its parameters: `Scene`;
`Response`, how strongly the music drives it (0 leaves only the natural motion); `Camera`, parallax;
`Camera Shots`, the camera working in shots as in Golden Kubricks, floating, a third of the changes travelling
to the new shot instead of cutting, with the water's light, haze and motes seen through the same camera (off
keeps the composed view); `Exposure`;
`Halation`, glow from the brightest parts; `Grain`; `Resolution` and `Choirsize`, which follow `Resolution` on
`visuals`. The Choir scene draws about 1.84 million points and needs a strong GPU.

Polyphony (`polyphony`) is two groups of individually folded leaves, blue and vermilion, in cyanotype,
vermilion and metal leaf on paper. Low and mid hits open the leaves; hits throw ink, paper and brass flecks that
carry the momentum of each hit. Its parameters: `Impact`, the strength of the unfolding and the throws; `Scale`,
the size of the sculpture; `Bursts`, the size of the shapes each hit launches; `Orbit`, the width of the orbiting
marks; `Exposure`; `Glow`; `Pixels`, not used here: the size follows `Resolution` on `visuals`.

## What is here

| File | What it is |
|---|---|
| `foresight_core.h` | The listener: beat, bar, phrase, hits, tension, warnings, big moments. Plain C++, no TouchDesigner code |
| `foresight_extras.h` | What the sound is: levels, spectrum, colour, notes, place, pump, and the history of all of it |
| `foresight_inst.h` | Naming hits by instrument: the 40 bands the namer reads and its forward pass. Plain C++, no library |
| `fs_namer.inc` | The namer's weights, written by `inst_export.py` in the lab folder. Trained on mixes made by a generator and on drum recordings from the Expanded Groove MIDI Dataset (Callender, Hawthorne and Engel, Google; CC BY 4.0; https://zenodo.org/record/4300943) |
| `foresight_publish.h` | What gets shown: the channels and the texture, as of display time |
| `fs_channels.inc` | The list of channels, in order. Add at the end only |
| `ForesightTOP.cpp` | The TouchDesigner operator around those |
| `fs_cli.cpp` | A command-line program that feeds a raw audio file through them, for the tests |
| `make_glsl.py` | Writes the constants in the shader include from the C++ sources |
| `td_api\` | Derivative's plugin headers, under their Shared Use License |
| `td\` | The built operator and the component as a file for other projects (`foresight_test.tox`) |
| `..\embody\project1\visuals.tdxn`, `visuals\` | The example visuals: their network as text, a base COMP per look, and under `visuals\` their DATs as files, among them the shaders, the shared helpers (`viz_common.glsl`) and the finish (`glsl_finish_pixel.glsl`) |
| `..\embody\project1\` | The component as Embody keeps it: `foresight.tdxn`, and in `foresight\` the shader include (`foresight_glsl.glsl`), the panel (`glsl_panel_pixel.glsl`), the Python (`foresight_ext.py`, `callbacks_example.py`), the button handler (`parexec_pulses.py`) and the callbacks' caller (`chopexec_callbacks.py`) |
| `tracks\` | Thirteen test tracks of different genres, CC BY, CC0 or public domain, with their credits. The component starts on "Art Now" |
| `build\` | Build output, and the versions kept from before each larger change |

## Build

Needs Visual Studio 2022 Build Tools at `C:\BuildTools\VS2022`.

- `build_cli.bat` builds `build\fs_cli.exe`.
- `build_top.bat` builds `build\ForesightTOP.dll`. TouchDesigner locks a loaded DLL: turn on `Unload Plugin`
  on the CPlusPlus TOP, build, copy the DLL to `td\`, turn it off again.
- After changing the channels, the history rows or the texture's layout, run `python make_glsl.py`.
- The component is edited in `Foresight.toe`, live or through its files, and saved with the project.
  `scripts\td_fs_save.py` (in `sndviz-lab`, run through `scripts\envoy.py <port> py <script>`) writes
  `td\foresight_test.tox` from it with Embody's portable export, which leaves the file links out and runs the
  component's `pre_release` hook on the copy it saves: that puts `ForesightTOP.dll` inside the file, points
  `Plugin` and `Tracks Folder` at a `foresight` folder beside whatever project it lands in, empties `File`, puts
  every other setting at its default, switches the sound in and out on, and clears the device and track menus,
  so the file is the same whatever session it is exported from. `install` in `parexec_pulses` writes the
  operator file out when the component starts in a project that does not have it (version 0.9.5; 0.9.6
  for the defaults: the 0.9.5 file had its sound output switched off).
- `Foresight.toe` also holds `/file_dialog_crash_guard`, a start hook beside the component and not part of
  it. It keeps Windows' file-dialog library loaded: a guard against a crash seen on one PC shortly after a
  file dialog closed. Delete it to turn the guard off.

## Test

The test scripts are not in this repo yet: they live in the lab folder beside it, `sndviz-lab`, with its Python
environment. From there:

- `torch-env\Scripts\python.exe scripts\engine_parity.py artnow` compares the core with the Python version stage by
  stage. Also `base`, `slow`, `fast`, `sparse`, `step` for the made-up songs.
- `torch-env\Scripts\python.exe scripts\engine_checks.py` runs the block-size, made-up-song, 48 kHz and tap checks.
- `torch-env\Scripts\python.exe scripts\engine_attr.py` checks what the sound is and what gets shown, on made-up
  signals with known answers: level, spectrum, colour, notes, space, length, pump, density, confidence, and
  publishing with a delay and a lead.
- `torch-env\Scripts\python.exe scripts\tracks_run.py` runs fifteen tracks of other genres (`engine\tracks`, listed with
  their licences in `tracks.tsv`) and Art Now through the core and compares each with an offline tracker. Results: `tracks_run.tsv`.
- `torch-env\Scripts\python.exe scripts\tracks_attr.py` runs the same tracks for confidence, warnings and where the
  new values sit on real music (`tracks_attr.tsv`).
- `torch-env\Scripts\python.exe scripts\tracks_moments.py` lists, per test track, when the listener warned of a big
  moment and whether one landed (`tracks_moments.tsv`): where to look when you listen.
- `torch-env\Scripts\python.exe scripts\engine_moments.py` checks the low end, the drop and the energy on the
  made-up songs, and lists the drops it reports on the real tracks.
- The big moments (versions 0.9.2 to 0.9.5), with TouchDesigner's Python (numpy and ffmpeg, nothing else):
  `scripts\moments_reference.py` makes the reference moments from the whole files (`moments_study\reference.json`),
  `scripts\moments_score.py <fs_cli.exe> <label>` scores a build against them (`moments_study\score_<label>.tsv`),
  `scripts\moments_pictures.py marks_<label>.json ...` draws a picture per track (`moments_study\pictures`),
  `scripts\moments_checks.py <fs_cli.exe>` checks block sizes, a new song after a silence, songs joined with no
  silence, when a mark first shows (with and without `Delay`), that a landing and the moment it confirms show as
  one, and the sensitivity,
  `scripts\moments_mix.py <fs_cli.exe>` lists a second track's marks alone and after another with no silence,
  `scripts\moments_delay.py <label>` takes apart how late the found big moments were known,
  `scripts\moments_shift.py <fs_cli.exe> <track> <samples> ...` starts a track a few samples late,
  `scripts\moments_gates.py <fs_cli.exe> <script> ...` runs the gates above against another build than this
  checkout's, and `scripts\moments_list.py <label>` lists a run's marks beside the reference.
  `scripts\moments_proto.py` is the Python trial the first rule was shaped in.
- `torch-env\Scripts\python.exe scripts\proto_inst.py show` is the prototype for naming hits by instrument (a kick
  learned per track), scored against tracks whose parts exist separately (`scripts\stems_fetch.py` fetches
  them). Not in the engine: see `notes.md`.
- `torch-env\Scripts\python.exe scripts\engine_kick_check.py` measures which hits the panel shows as hard against
  Art Now's drums recorded alone, and a kick rule that was tried and failed on the made-up songs.
- `torch-env\Scripts\python.exe scripts\engine_time.py artnow` times the core per 60 fps cook.
- The instruments: `scripts\inst_parity.py <model.pt>` checks that the engine names as the trained model does and
  shows each call once; `scripts\inst_expect.py <model.pt>` checks what it expects against what came; `scripts\inst_score.py <model.pt>` scores a model against the answer sheets and their
  pass marks (`inst_score.py sheets` builds them, `inst_1973.py write` adds the jazz one); `scripts\inst_val.py`
  scores models on held-back mixes. Training: `inst_egmd.py` fetches the drum recordings, `inst_gen.py` makes
  the mixes, `inst_train.py` trains, `inst_export.py` writes `fs_namer.inc`. The models and data are in the lab
  folder's `data\inst` and `data\egmd` (4.4 GB), not in this repo.

<p align="center">
  <img src="img/foresight-hero.webp" width="100%" alt="A black disc ringed with light. A ring closes in from the dark, lands on the disc as the big moment hits, and a wave leaves it.">
</p>

<h1 align="center">Foresight</h1>

<p align="center">
  <b>Live audio analysis for TouchDesigner that knows what is about to happen.</b><br>
  <sub>0.9.4, not released yet &nbsp;·&nbsp; Windows &nbsp;·&nbsp; TouchDesigner 2025.33550 or later &nbsp;·&nbsp; GPL-3.0</sub>
</p>

Most audio-reactive patches flinch *after* the sound. Foresight listens the way a VJ does. It keeps a musical clock, so
a picture lands **on** the beat. It finds every hit and tells you how hard it was and where it sat in the stereo field.
And when a build is about to break, it **warns you, with the seconds to go**, so the picture can wind up and let go
exactly on the drop.

It is one C++ operator inside one component. Feed it a file or a live input and it publishes 76 channels, an event
list and a single texture that any shader can read by name.

> **The clip above is not keyframed.** It is one fragment shader reading Foresight's texture while a test track plays.
> The low end drops out, a warning arrives about 1.6 seconds before the big moment, the ring closes in and lands with it.

All seven looks, with sound:

https://github.com/user-attachments/assets/6ba8ed43-84dc-46d9-865d-342f4df434da

## Why it is different

| The usual audio-reactive patch | Foresight |
|---|---|
| Follows level and FFT bins | Keeps a clock: tempo, beat phase, beat in the bar, bar in the eight-bar phrase |
| Reacts when the sound arrives | Knows the seconds to the next beat, bar start and phrase start, before they sound |
| Cannot tell a fill from a drop | Warns before a big moment, says whether it landed or came to nothing, and marks the drop when the low end returns |
| A kick is "the low band went up" | Every hit is an event: when, how hard, how much it matters in the bar, where in the stereo field, how long it rang |
| No memory | The last 11.9 seconds of everything, in the same texture, free to read |
| A pile of CHOPs per project | One texture and one GLSL include: `fs_beat()`, `fs(FS_TENSION)`, `fs_event(0)` |

## What it knows

<p align="center">
  <img src="img/foresight-panel.webp" width="100%" alt="The Foresight panel: tempo, bar and phrase, tension, levels, stereo place, notes, lamps, spectrum, and a scrolling score with the expected part to the right of now.">
</p>

The component's own panel, drawn from the same texture your shaders get. With sound:

https://github.com/user-attachments/assets/f13178de-28c0-4a6f-bb8f-f118d6001c2d

- **The clock.** Tempo, confidence, beat phase, beat in the bar, bar in the phrase, and the time to the next of each.
- **Hits.** Low, mid and high, each with strength, size, novelty, place in the bar, stereo place and length.
- **What is coming.** A warning before a big moment with the time until it, then *landed* or *came to nothing*. The
  hits expected over the next bar, with how sure each is.
- **Moments.** Big moments, each with a size: the music arriving with a jump in energy, or slamming back after a
  short cut. `Big Moment Sensitivity` sets how readily they are marked. A big moment is known about half a second
  after it sounds, and shows that much late unless `Delay` holds the picture back as long. Also tension from 0 to
  1, energy, whether the low end is in, and the drop when it comes back.
- **The sound.** Level in four bands, a 64-band spectrum from 40 Hz to 10 kHz, brightness, noisiness, edge, change,
  density, pump, the twelve note classes with the bass note, and stereo place and width per band.
- **Memory.** All of it for the last 11.9 seconds, one column every 23 ms.
- **A trial: instruments.** A small trained model names each hit kick, snare, hat or bass. It is not reliable yet;
  see [How well it holds up](#how-well-it-holds-up).

## Seven looks, one texture

All seven live in one component, `/project1/visuals`. Its `Look` menu picks one, and only that one cooks. The first
four are a single fragment shader each in [`embody/project1/visuals/`](embody/project1/visuals/); they and Golden Kubricks share
one bloom and tone curve, and Medusa Choir and Polyphony finish their own picture. None of them knows the track. The
first four were recorded over the same seconds of the same song, so you can see one drop four ways.

<table>
  <tr>
    <td width="50%"><img src="img/look-horizon.webp" width="100%" alt="Horizon"><br><b>Horizon.</b> The disc breathes on the beat and tension heats it from cobalt to orange. Every hit throws a flare from where it sat left to right. A warning draws a ring in from the dark that lands on the disc when the moment is due.</td>
    <td width="50%"><img src="img/look-incoming.webp" width="100%" alt="Incoming"><br><b>Incoming.</b> A tunnel through time; the bright ring is now. Outside it the last seconds fly past, the walls painted with the spectrum that was heard. Inside it the future closes in: every beat a gate, every bar start a bright one, a warned moment a wall of light.</td>
  </tr>
  <tr>
    <td width="50%"><img src="img/look-strata.webp" width="100%" alt="Strata"><br><b>Strata.</b> The last twelve seconds as a landscape. Every half beat the spectrum lays down a ridge, so the clock shows as even rules running to the horizon. Three finer ridges lie between each pair, the ridges bend smoothly from band to band, and each band draws a fold down the slope. The sun sets behind the land. A key moment stays as one bright rule across the land.</td>
    <td width="50%"><img src="img/look-bloom.webp" width="100%" alt="Bloom"><br><b>Bloom.</b> Ink in a current, in petal colours (rose, hot pink, magenta, orchid, violet) round a cream-yellow heart, deepening to plum and indigo as it travels. It breathes out on every beat, turns the other way each bar and changes its petals every eight. A warning turns the current round and draws everything in; the moment blows it out.</td>
  </tr>
</table>

`Resolution` on `visuals` sets the output size of every look; the other three were recorded square.

<table>
  <tr>
    <td width="33%"><img src="img/look-kubricks.webp" width="100%" alt="Golden Kubricks"><br><b>Golden Kubricks.</b> A cube of 27 jewels that scrambles on the beat and blows apart on the drop, in a swarm of about 17,000 bevelled solids.</td>
    <td width="33%"><img src="img/look-choir.webp" width="100%" alt="Medusa Choir"><br><b>Medusa Choir.</b> Thirty jellyfish, in a school of 48 more. The four big ones follow kick, snare, bass and hat, fourteen split the spectrum, and twelve follow the notes C to B; the school plays the bands and notes again.</td>
    <td width="33%"><img src="img/look-polyphony.webp" width="100%" alt="Polyphony"><br><b>Polyphony.</b> Two groups of folded leaves, blue and vermilion, in cyanotype, vermilion and metal leaf on paper. Low and mid hits open the leaves; hits throw ink, paper and brass flecks that carry each hit's momentum.</td>
  </tr>
</table>

**Golden Kubricks** is a particle system: about 17,000 bevelled solids simulated in a texture and drawn in 3D over a
black mirror floor, in gold, white and black. Its centre is one cube made of 27 jewels. On every
beat one slice of the cube turns a quarter and settles, and the turns add up, so the cube scrambles as the music
plays. The cube lands on the beat and rolls a quarter through the air on each one, moving up and down with the music.
Each side of the whole cube is a different stone set in gold frames: white marble, black marble veined with gold,
polished gold, brushed brass, mother of pearl, onyx. Each jewel belongs to a part of the spectrum: it stands out from
the cube as far as that part is loud and carries a gold inlay square that grows with it. Around it, every low hit
throws gold cubes from the middle, every mid hit white solids from the side it sounded on, every high hit small gold
pieces from above; every beat sends out a ring of pearls; and each of the 64 bands is a black column capped in gold
and a sparse fountain of cut stones. A warning draws a line closing on the ring and pulls the cube's joints tight. A
really big moment, a build that lands or the low end coming back, blows the cube apart: every jewel is thrown out,
hangs there and is drawn back in. The camera works in shots (orbit, wide, close up,
telephoto, top down, drone, low, dolly, zoom), cut on the song's key moments.

**Medusa Choir** is scene V of a five-scene piece; its `Scene` parameter picks the others, Medusa, Nacre, Vigil and
Vespers. Its Choir scene draws about 1.84 million points and needs a strong GPU. In the Choir scene the camera works
in shots as in Golden Kubricks and floats all the while, as if suspended in water; a third of the shot changes travel
to the new shot, speeding up and slowing down gradually, instead of cutting. The shots come from every side: round the
group, from behind it back toward the lead, between the animals, and wide, where the school round the thirty keeps the
picture open. The school sits where the composed view never looks, so `Camera Shots` off keeps that view as it was.
The water is seen through the same camera: its shafts of light come from one direction, and its haze and drifting
motes stay where they are as the camera moves.

<sub>Music: "Keep The Party Rocking" by Platinum Butterfly (F_Fact), built on "Power Music" by Donnie Ozone,
<a href="http://creativecommons.org/licenses/by/3.0/">CC BY 3.0</a>, from <a href="https://ccmixter.org/files/F_Fact/46526">ccMixter</a>.</sub>

## Use it

**Channels.** Read any of the 76 by name from any parameter, in any network: the component's global shortcut is
`Foresight`. A name it does not have raises an error that says so.

```python
op.Foresight.Value('beat_phase')     # 0 to 1 through the current beat
op.Foresight.Tension                 # 0 to 1; also .Bpm, .Confidence, .Warning
op.Foresight.Value('warning_next')   # seconds until the moment a warning points at
```

The CHOP outputs are still there to wire: `out_main` has the eighteen you reach for first, `out_chans` all 76.

**Python, for decisions.** Cues and scene changes go here; per-frame motion belongs in the channels and the texture.

```python
# 'strobe' and 'scene' stand for operators of your own
def onWarning(info):      # a big moment is expected: info['seconds'] and info['beats'] to go
    op('strobe').par.Arm.pulse()

def onConfirmed(info):    # it arrived
    op('scene').par.Next.pulse()

def onCancelled(info):    # it did not: stand down
    op('strobe').par.Disarm.pulse()
```

Also `onBeat`, `onBar`, `onPhrase`, `onEvent`, `onMoment`, `onDrop`, and `onKick`, `onSnare`, `onHat`, `onBass` from
the instrument trial. `op.Foresight.ToNext('phrase')` gives the beats until the next phrase start.

**GLSL, for everything that moves.** Wire `out_data` into a GLSL TOP and include one file.

```glsl
#include <foresight/foresight_glsl>

float b    = fs_beat();                  // 0 to 1 through the current beat
float t    = fs(FS_TENSION);             // any of the 76 channels by name
float s    = fs_spectrum(vUV.s);         // the spectrum, low to high
FsEvent e  = fs_event(0);                // the newest hit: e.age, e.size, e.pan, e.lane ...
float was  = fs_history(FS_H_LEVEL, 2.0);    // the level two seconds ago
float togo = fs(FS_WARNING_NEXT);        // seconds until a warned moment
```

There are POPs too: `out_points` carries every event as a point at (pan, lane, age), ready to instance.
The full reference is [`engine/README.md`](engine/README.md).

## Try it

1. Clone the repo and open `Foresight.toe` in TouchDesigner 2025.33550 or later, on Windows.
2. On `/project1/foresight`, turn on `Play` and press `Open Panel`. Pick another song from the `Track` menu, or set
   `Source` to `Live Input` and pick an `Input Device`: a virtual audio cable carries whatever this computer is
   playing. `Monitor Live Input` plays it on through `Destination`.
3. Open `/project1/visuals` and choose a `Look`.

To use it in a project of your own, drag in `engine/td/foresight_test.tox` and point its `Plugin`, `File` and
`Tracks Folder` parameters at `engine/td/ForesightTOP.dll` and the tracks. There is no installer or updater yet.

`Foresight.toe` also carries [Embody](https://github.com/dylanroscover/Embody), which keeps the networks in this repo
as text, with its Envoy server switched on. Neither is needed to use Foresight.

## How well it holds up

Every number here is measured and written down with its pass mark in [`engine/notes.md`](engine/notes.md).

- **On the beat.** Against an offline beat tracker, on fourteen test tracks from techno to jazz (three of them are not
  in this repo): 97 to 100 % of beats
  agree on six of them (techno, hardstyle, electronic, rock, reggae, a 6/8 jazz piece), 76 to 89 % on three, and 52 to
  66 % on four (drum and bass, which it hears at two thirds of the tempo, dubstep, hip hop, a waltz). On an ambient
  track with no beat its confidence sits near zero, and the panel says `NO BEAT`.
- **On time.** With `Delay` at 70 ms or more a hit shows exactly at its own time plus the delay. In the recordings
  above the picture and the sound's attacks line up to the frame.
- **Cheap.** The listener costs 0.47 ms per frame, measured offline with publishing on.
- **A warning is a maybe.** Over sixteen test tracks, six warnings landed and seventeen came to nothing. That is why
  `cancelled` is published too: wind up on the warning, stand down if it does not land.
- **Instruments are a trial.** On dance music the kick is mostly right (85 % of kick calls are kicks and 89 % of kicks
  are called on the techno test track). Snare, hat and bass do not meet their pass marks, and acoustic drums are weak.
- **Expected hits repeat what was heard.** On the techno test track 70 % of expected kicks came and 83 % of the kicks
  that came were expected. They are wrong wherever the music changes.
- **Rough edges.** Windows only. Every channel, parameter and function name may still change. Live input has only been
  tried with music through one virtual cable. On music with no kick or bass line, a low note after a pause can read as a drop.

## What is in the repo

| Where | What |
|---|---|
| [`engine/`](engine/) | The listener in plain C++, the TouchDesigner operator around it, the build scripts, the notes, and the full reference |
| [`engine/td/`](engine/td/) | The built operator (`ForesightTOP.dll`) and the component as a file (`foresight_test.tox`) |
| [`embody/project1/`](embody/project1/) | The component and the visuals as text: the networks (`.tdxn`), the shaders and the Python |
| [`engine/tracks/`](engine/tracks/) | Test tracks of different genres with their credits |
| [`release/`](release/), [`dev/`](dev/) | Sndviz 0.5.5, the toolkit Foresight replaces, with [its readme](release/README.md) |

## Credits

- Test tracks by their artists under CC BY, CC0 or public domain: [`engine/tracks/README.md`](engine/tracks/README.md).
- The instrument trial was trained in part on the Expanded Groove MIDI Dataset (Callender, Hawthorne and Engel,
  Google, CC BY 4.0).
- Derivative's plugin headers in `engine/td_api/` are under their Shared Use License.
- Shoutout to scheb for [sound-to-light-osc](https://github.com/scheb/sound-to-light-osc), [Derivative](https://derivative.ca),
  [Elburz](https://interactiveimmersive.io), [Tim Franklin](http://timsfranklin.com/), [Alpha MoonBase](https://alphamoonbase.de/),
  [elekktronaut](https://elekktronaut.com/) and everyone else who helped along the way.

Foresight is licensed under the [GNU GPL v3.0](LICENSE).

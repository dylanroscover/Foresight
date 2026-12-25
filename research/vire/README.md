# VIRE instrument forecasts

Research source for the Visual Instrument Reconstruction Engine. This folder can be removed from a checkout without changing the Foresight operator. There are no recordings, event files, training arrays, weights, compiled operators or generated projects here.

## Start here

Work in this directory with a dedicated Python environment. The reference environment used Python 3.11, PyTorch 2.11.0, NumPy 2.4.6, SciPy 1.17.1 and threadpoolctl 3.8.0. Training uses CUDA and nvidia-smi. Run with assertions enabled.

```sh
python -B check.py
```

This CPU check needs no recordings or checkpoints. It verifies training imports, gradients, prefix consistency, the online memory against a batch calculation, shader construction and matching. The full experiment also needs the original feature exports and upstream checkpoints. A fresh checkout alone cannot reproduce the trained system.

## Rebuild the detector

`train_palette.py` preserves the six training runs, their paired seeds, segment sampling, masks and objective. Each run writes one file under the current working directory and refuses to replace an existing model. Run in a clean output directory. Supply the path to the training cache and a run index from 0 through 5.

```sh
python /path/to/research/vire/train_palette.py /path/to/cache 2 --gpu 0
python /path/to/research/vire/train_palette.py /path/to/cache 5 --gpu 0
```

Runs 2 and 5 produce the two models used by the live detector. Runs 0 and 3 train local controls. Runs 1 and 4 add memory without paired dry supervision. Memory reads only the previous six complete blocks of 64 rows. Each row spans 20 ms. A patch ending at row t estimates an event at t minus 14. The estimate joins the detector history at t minus 11, with the existing 24-row release delay.

| Required local archive | Contents |
| --- | --- |
| `recovery/main.npz` | x with 132 kits, five synchronized views, 2,475 rows and 192 features |
| `recovery/broad.npz` | x with 1,643,828 rows and the 555 segment lengths n |
| `ordinal/target.npz` | first and second label arrays, segment lengths n |
| `stitch/same.npz` | h, corrected prior detector values for the 468 dry segments |

`inputs.py SOURCE CACHE` can rebuild the four files from aligned feature exports. Each numbered NPZ in SOURCE/main and SOURCE/broad starts at index 0. Provide x as uint8 feature rows from `verse_scorelab_listener._features` with a leading view axis. Provide y0, y1, y2 and, for programmed examples, y3 as reference sample positions in kick, snare, hat, bass order. Optional stamp gives the sample clock for each row. Keep the five main views aligned and the 468 dry examples first in the broad set. The remaining 87 examples are programmed. The packer needs a restored upstream listener. Missing human bass labels never become positive training targets.

The other `train_*.py` files preserve the earlier fitted stages. They consume their own external input archives, initial states and, in some cases, checksum files. The historical relative paths in those recipes identify training stages. Preserve that layout when restoring them. The repository does not include a music acquisition pipeline. Network transfers and fleet configuration are outside this source snapshot.

## Replay and score

Set VIRE_DATA to the absolute path of a restored local data root before starting Python. Checkpoints are relative to that root.

| Directory | Files |
| --- | --- |
| `verse/{restrike,hatshift,payoff,chapter}/guided` | net1.npz per directory |
| `verse/keyecho/guided` | net2.npz |
| `verse/chime/willow/guided` | net1.npz |
| `verse/chime/prismrebuild/palette/{control,guided}` | net2.npz per directory |

Call `Predictor().replay(mono)` from predict.py with a one-dimensional float32 array sampled at 44.1 kHz. Use only material you are authorized to analyze. It returns row timestamps in samples, the Adjusted B and Palette calls, and the first online beat lock. Outputs have five leads of 100 ms, 500 ms, 1 s, 2 s and 4 s, then four instrument lanes. Zero lock means use the full recording. Reset state between independent performances.

`scoring.py` requires one-to-one matching within 50 ms and the full requested lead to both the target and the actual hit. Keep calls past the end in the precision denominator. Pool counts across performances before computing rates. A cell passes only if precision and recall separately exceed 80% in every mix.

For the optional production comparison, build `published.cpp` with the engine headers from Git revision `530bcb5`. Use an x64 Visual Studio developer prompt and a separate output directory. The command below assumes the working directory is this folder. Keep compiler outputs local.

```bat
cl /O2 /MD /EHsc /std:c++17 /LD /I../../engine published.cpp /Fe:expect.dll
```

`evaluate.evaluate(model, mono, refs, library)` accepts a Predictor, contiguous mono input, three or four sorted arrays of hit positions in samples and the path to your compiled library. It returns matches, calls and labels for four start windows, six methods, five leads and each instrument. The four production methods adapt the updating 16-slot display to irreversible cues. The default accepts a positive slot with up to 85 ms beyond the requested lead. Also test 55 ms, 160 ms and first eligible appearance. The last two methods are Adjusted B and Palette.

## Isolated TouchDesigner replay

Use a disposable empty project with TouchDesigner 2025.33550 on Windows. Each test expects one uninterrupted segment of at least 64 feature rows. Save just the dictionary yielded alongside timestamps by `Predictor.features` to a local NPZ. Prepare a new directory with `python prepare_td.py FEATURES.npz PALETTE_FOLDER EMPTY_TARGET`. PALETTE_FOLDER contains the control and guided subdirectories. The command creates EMPTY_TARGET, copies the scripts and shaders, and packs the local model arrays. Use only your own trusted generated directories.

Save a new blank project named `isolated.toe` in that directory. Leave project1 empty. Run the following in its textport only. The test exits the disposable project automatically. Never run the builder in a show file.

```python
from pathlib import Path
root = Path(project.folder).resolve()
exec((root / "build.py").read_text(encoding="utf8"), dict(globals(), root=root))
```

CHOP features feed the GLSL TOPs. The separate CPU worker completes each forecast and returns decisions in order. Use `python check.py --replay EMPTY_TARGET` to compare the CHOP decisions with the independent reference path. Publication on a later frame is charged to each cue. This test excludes capture, initial feature extraction, show rendering and display latency.

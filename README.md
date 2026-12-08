<p align="center">
  <img src="kurodment/Kurodment.png" alt="Kurodment" width="160">
</p>

<h1 align="center">Kurodment</h1>

<p align="center">
  An Xbox Series to Windows Direct3D 12 compatibility runtime, built for one thing:<br>
  <b>frame rate, optimization and the stability that supports them.</b>
</p>

---

Kurodment runs Xbox Series (GDK) titles on a Windows PC through a Direct3D 12 translation layer, from files you
supply yourself. It is a performance-focused build: every change in it exists to make the title faster, smoother or
steadier on a desktop PC, and nothing else is added.

> **This repository contains no game files, code or assets.** You need your own copy of the title. Kurodment is not
> affiliated with or endorsed by any game developer or publisher, Microsoft, NVIDIA, AMD or Intel.

## What sets it apart

| | |
|---|---|
| **A narrow scope, on purpose** | Frame rate, optimization and stability only. No camera, field-of-view, first-person, input, HUD or ultrawide features: those belong to other builds. Less surface means fewer regressions. |
| **CPU-path work for desktop processors** | The title is CPU-bound on a PC. Kurodment adds whole-buffer zlib inflation with libdeflate, Opus decoding with libopus, an arena that keeps freed pages committed, a cap on the view table's growth in long sessions, mesh pipeline warm-up on worker threads, textures made ahead of the submission, High quality-of-service for the process, and the host runtime's background shader work switched off. |
| **Every default has an off switch** | The in-game menu (F10, page "Kurodment Test") has one row per risky default, each saying what it does and how to turn it off. No config files to edit; restart-only rows say so. Related changes are grouped in packs (B, C, D) so a misbehaving group can be switched off as a whole. |
| **A launcher that knows your PC** | Reads your processor, graphics card, memory and threads and offers a *Recommended* set of settings (console profile, frame-rate target, memory budgets, frame-generation unlock by card generation) with the reasons, applied only when you say yes. It shows a live *Game log* while the title starts (precompile output, pipelines, shaders, the window's frame rate) and keeps the window responsive on a 6 GB cache. |
| **Pipeline cache you can see** | One button precompiles every shader and pipeline once, so play does not stutter on first draws. The cache is yours: it is never repaired or rewritten behind your back, and the launcher shows its size. |
| **Built-in benchmark** | `bench.ps1` starts the title, presses through the menus, measures a fixed scene for 90 seconds and appends average fps, 5% low and the longest present gap to a history file. Every claim below can be reproduced. A light traffic sampler (`traffic.ps1`, an option in the launcher's Tools page) records the card, PCIe, disk and processor use once a second while you play, so a bottleneck can be seen rather than guessed. |
| **NVIDIA-focused** | DLSS upscaling, DLSS frame generation through NVIDIA Streamline, Reflex. AMD, Intel and Linux are not targets of this build. |
| **Plain licensing** | GPL-3.0-or-later. `NOTICE` names the copyright holders of the incorporated code; `kurodment/licenses/` holds every third-party license. |

## Measured

On a Ryzen 5 7500F (6 cores, 12 threads), GeForce RTX 5060 Ti 16 GB, 32 GB RAM, 1080p, DLSS Quality, frame-rate
target 40, console profile Series S, fixed camera for 90 seconds:

| Build | Average fps | 5% low |
|---|---|---|
| First clean build, original defaults | 30.5 | 29.8 |
| Second build (indirect-draw wait, even frame pacing, neutral frame-generation camera, child-entity guard) | 34.2 | 33.3 |

The CPU prepares a frame in about 3.5 to 4 ms and the card is busy roughly 90% of the time: at 1080p with DLSS the
title is bound by the card and by the processor together, which is why Kurodment's work is on the processor side.

Series X as the console profile at 4K output ran at about 14 fps on the same PC (the card is the limit there), so
the launcher recommends the Series S profile and 1080p with DLSS.

Single runs carry about 0.5 to 2 fps of noise, and the scene itself drifts between sessions, so compare runs made
on the same day. Changes taken over from other projects are not re-measured one by one: their defaults are the
values those projects publish, and each has an off switch.

## Quick start

Requirements: Windows 10 or 11 (x64), an NVIDIA RTX graphics card, hardware-accelerated GPU scheduling on (needed for
frame generation), and your own copy of the title.

1. Download the Windows zip from the Releases page and unzip it to a folder of your own (not the title's folder).
2. Run `Kurodment.cmd`. On the **Launch** page set the title's folder.
3. **NVIDIA and display** > *Set shader heap (admin)*: once; Windows asks for administrator rights. Without it ray
   tracing can crash the title.
4. **Cache** > *Precompile pipelines*: the first run takes a long time (minutes, using every thread); close the
   window when it ends.
5. Optional: **Launch** > *Apply recommended settings* to see what suits your PC.
6. **Launch** > *Launch game*.

Later starts need only step 6. Precompile again after a new `Kurodment.exe` or after changing *Tiled shadow form*.

In game: **F9** shows the frame rate and performance panel, **F10** opens the settings menu (upscaler, DLSS, frame
generation, Reflex and the frame cap are on its Picture page; the emergency switches on its *Kurodment Test* page).
The full list of switches is in [`docs/switches.md`](docs/switches.md).

## Building from source

Requirements: Windows 10/11 x64, Rust (pinned in `rust-toolchain.toml`), a C++17 compiler, `dxc` (the one the
`DXC` variable names, else the newest of the Windows Kits, else `dxc` on the path) and a C compiler for libdeflate
and libopus (the Visual C++ build tools).

The replacement shaders' sources are not in this tree (`docs/asset-policy.md`): the build compiles the ones in the
`replace` folder of `LARP_SHADERS_DIR`, which `.cargo/config.toml` sets to a folder beside the checkout unless the
environment names another place.

```powershell
cargo build --release -p larp
cargo test --release -p larp-gpu -p larp-hle -p larp-game -p larp-loader -p larp-shader
target\release\Kurodment.exe run <title dir>\<the title's exe> --execute
```

## Repository layout

| Path | What is in it |
|---|---|
| `apps/larp` | the program (`Kurodment.exe`), start-up defaults |
| `crates/larp-gpu` | the Direct3D 12 layer: recording, heaps, pipelines, frame pacing, frame generation |
| `crates/larp-hle` | the console's system services: storage, audio, settings, thread placement |
| `crates/larp-shader` | the shader translator |
| `crates/larp-deflate`, `crates/larp-opus` | libdeflate and libopus, built from `third-party/` |
| `kurodment/` | launcher, benchmark and report scripts, icon, licenses |
| `docs/` | switches, asset policy, vendor support |

## Reporting a problem

Open an issue with the `play.log` from the `logs` folder (the launcher's *Tools* page zips it and removes your Windows
user name and PC name) and what you did. If a change misbehaves, turn off its row on F10 > *Kurodment Test* first: it
tells us which one it was.

## License

GPL-3.0-or-later (`LICENSE`). `NOTICE` lists the copyright holders of the incorporated code. Third-party licenses are
in `kurodment/licenses/`.

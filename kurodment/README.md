# Kurodment

An Xbox Series to Windows Direct3D 12 compatibility runtime built for **frame rate, optimization and the stability
that supports them**. It runs Xbox Series (GDK) titles from files you supply yourself; no game files are included.
GPL-3.0-or-later: `LICENSE`, `NOTICE` (copyright holders), `licenses\` (third-party licenses).

Requirements: Windows 10 or 11 (x64), an NVIDIA RTX graphics card, hardware-accelerated GPU scheduling on (needed for
frame generation), and your own copy of the title.

## First start

1. Unzip this folder somewhere of your own (not the title's folder) and run **`Kurodment.cmd`**.
2. **Launch** page: set the title's folder.
3. **NVIDIA and display** > *Set shader heap (admin)*: once; Windows asks for administrator rights. (`Kurodment.exe` is
   entered in NVIDIA's driver profile; without it ray tracing can crash the title.)
4. **Cache** > *Precompile pipelines*: `cache\` starts empty, so the shaders and pipelines are made from scratch.
   **The first run takes a long time** (minutes, using every thread). Close the window when it ends.
5. Optional: **Launch** > *Apply recommended settings*: shows what suits your PC and why, and applies it only on Yes.
6. **Launch** > *Launch game*.

Later starts need only step 6 (*Precompile before each play: Auto* runs it again only when something changed). Do
step 4 again after a new `Kurodment.exe` or after changing *Tiled shadow form*.

## In the game

- **F9**: frame rate and performance panel. **F10**: settings menu (Page Up/Down or Tab to change page; LB/RB on a pad).
- **F10 > Kurodment Test**: the emergency switches. Each row says what it does and how to turn it off. If something
  misbehaves, turn a row off and restart. The full list is in the repository's `docs/switches.md`.
- Upscaler, DLSS, frame generation, Reflex and the frame cap are on F10 > Picture; the launcher does not touch them.

## Folders

| | |
|---|---|
| `Kurodment.cmd`, `bin\Kurodment.ps1` | the launcher |
| `bin\` | `Kurodment.exe`, the DLLs (`D3D12\`, `dlss\`, `streamline\`, `fsr\`), `shader-replace\`, benchmark and report scripts |
| `data\` | your saves, storage and `settings.ini` (created by the first start; never delete it) |
| `cache\` | translated shaders and pipelines (Precompile makes them; deleting the folder only means making them again) |
| `logs\` | `play.log` (renewed at each start), reports, `fps-history.csv` |
| `bindings.ini`, `Kurodment.ini` | key bindings, launcher settings |
| `licenses\` | third-party licenses |

## Benchmark

**Tools** > *Run bench* (about 4 minutes, takes over the screen): starts the title, presses through the menus,
measures a fixed scene for 90 seconds and writes the average fps, the 5% low and the longest present gap to
`logs\fps-history.csv`. Use it to compare two settings on the same day.

## If something goes wrong

Attach `logs\play.log` (**Tools** > *Zip logs for a report* removes your Windows user name and PC name) to an issue.
For a crash dump set `LARP_CRASH_DUMP=small` in *Tools* > *Extra switches*.

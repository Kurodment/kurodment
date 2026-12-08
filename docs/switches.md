# Switches

Every behavior change in Kurodment has a switch. This page lists them, their defaults and how to turn them off.

**Order of precedence** (first match wins): a choice made in the in-game menu (F10 > *Kurodment Test*), then the
launcher's *Switches* page or *Extra switches* box (`NAME=value`), then the build's default.

Rows marked *live* take effect at once; rows marked *restart* are read once, at the start of the run.
`LARP_*` names can be given as environment variables as well (the launcher's *Extra switches* box on the *Tools* page
takes `LARP_NAME=value,...`).

## Rows of F10 > Kurodment Test

| Row | Variable | Default | When | What it does |
|---|---|---|---|---|
| Indirect wait | `LARP_INDIRECT_WAIT` | on | live | Indirect draws wait for their pipelines, so the device is not removed. |
| Skip empty lists | `LARP_SKIP_EMPTY_LISTS` | off | live | Command lists that hold nothing are not sent to the card. |
| Async pipeline compile | `LARP_COMPILE_ASYNC` | on | live | A draw whose pipeline is not made yet is skipped while worker threads compile it; the main thread does not stall (a pop-in is possible). |
| Pipeline wait budget | `LARP_PIPELINE_WAIT_MS` | off | live | Per-frame wait for pipelines, in milliseconds; off means unlimited. |
| Even frame pacing | `LARP_EVEN_PACING` | on | live | Frames begin at least one interval apart. |
| Frame generation camera | `LARP_SL_NEUTRAL_CAMERA` | on | live | DLSS frame generation leaves the camera's motion to the motion vectors (less edge ghosting). |
| Placed view padding | `LARP_PLACED_PADDING` | on | restart | Padding of placed view descriptions is cleared before they are keyed; keeps memory flat in long sessions. |
| Tiled shadow form | `LARP_TILED_SHADOWS` | pairs | restart | No blocks in local-light shadows. Changes the translated shaders: precompile again after a change. |
| NVIDIA float forms | `LARP_HOST_FLOAT` | off | restart | Optimized float forms of the translated shaders. Changes the translated shaders: precompile again. |
| Child entity guard | `LARP_CHILD_GUARD` | on | restart | A child entity that is gone from memory is skipped instead of called (supported build only, checked byte by byte). |
| Pack B | `LARP_PACK_B` | on | restart | Copies, heaps, memory: see below. |
| Pack C | `LARP_PACK_C` | on | restart | Thread priority: see below. |
| Pack D | `LARP_PACK_D` | on | restart | Small changes in pipelines, audio and storage: see below. |

## Packs

A pack groups related changes. Turning the pack off (`LARP_PACK_B=0`, or its F10 row) turns off every change in it
that you have not set yourself; a change you set explicitly (for example `LARP_ARENA_KEEP=128`) keeps your value.

### Pack B: copies, heaps, memory

| Variable | Default | What it does |
|---|---|---|
| `LARP_ARENA_KEEP` | 256 (MB) | Up to that many MB of the arena's given-back pages stay committed, instead of being decommitted and committed again at the next hand-out. `0` is the old behavior. |
| `LARP_OWNERLESS_VIEWS` | 1048576 | At most that many table entries of views without a resource are kept; the oldest are freed. In a reported 70-minute session the table took 16.7 GB without a cap and the frame time doubled. `0` keeps all. |
| `LARP_TEX_AHEAD` | 1 | A mip handle's texture is made where its read lands, ahead of the submission, instead of at the submission that drains it. `0` is the old behavior. |

### Pack C: thread priority

| Variable | Default | What it does |
|---|---|---|
| `LARP_QOS` | high | The process opts out of the system's execution-speed throttling (High quality of service), whatever its window's state. `0` leaves it to the system. |

### Pack D: pipelines, audio, storage

| Variable | Default | What it does |
|---|---|---|
| `LARP_D3D12_BACKGROUND` | 0 | The Direct3D 12 runtime's background shader work is switched off, so its worker bursts do not take the processor from the frame. `1` leaves it on. |
| `LARP_INFLATE` | libdeflate | A request's zlib stream is inflated whole with libdeflate 1.27 instead of a streaming inflate. `zlib` is the old behavior. |
| `LARP_OPUS` | lib | Opus packets are decoded with libopus 1.5.2 instead of the Rust decoder. `pure` is the old behavior. |
| `LARP_MESH_WARM` | 1 | A mesh pipeline made during play is drawn with once on the worker that made it, so the driver's compile does not land in a frame. `0` is the old behavior. |

## Other defaults set at start-up

These are on unless you set the variable to `0` (see `apps/larp/src/defaults.rs`).

| Variable | Default | What it does |
|---|---|---|
| `LARP_VIEW_FINISH_GUARD` | 1 | Bounds the work of the title's view-finish job so it cannot run away. |
| `LARP_RECSET_GUARD`, `LARP_CARD_WAIT`, `LARP_HOOK_CATCH`, `LARP_FEED_ON_STALL` | 1 | Hang and crash guards. |
| `LARP_COPY_SLABS` | verify | Small card copies are made ahead and cut from standing heaps (checked against the plain path). |
| `LARP_HEAP_AHEAD`, `LARP_BUFFER_AHEAD`, `LARP_ONE_MAKER` | 1 | Heaps and buffers are prepared ahead of the draws that need them. |
| `LARP_SEND_AS_PREPARED` | 1 | A submission's lists go to the card in groups as each is prepared. |
| `LARP_RECORD_SIDE` | 1 | The recording side gets its own fast cores (a core reserve, job pools widened). Binds nothing on a processor whose cores are all alike. |
| `LARP_LIST_KEEP_KB` | 64 | Capacity a command list's containers keep; bounds memory growth in long sessions. |

`LARP_DEFAULTS=off` sets none of these.

## Launcher settings

The launcher's *Switches* page lists the F10 rows above; "F10 / default" leaves a row to the in-game menu and the
build's default. Other settings (console profile, frame-rate target, precompile scope, memory budgets) are described
on the *Launch*, *NVIDIA and display* and *Cache* pages.

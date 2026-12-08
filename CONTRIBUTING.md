# Contributing

Kurodment is about **frame rate, optimization and the stability that supports them**. A change fits if it makes the
title faster, smoother or steadier on a desktop PC (or keeps it from crashing while doing so). Camera, field of view,
first person, input, HUD and ultrawide features, and AMD, Intel or Linux specific work are out of scope.

- **One change, one pull request**, with the measurement or the log that shows the effect. Say how to turn it off.
- **Every behavior change gets a switch** that can be turned off from the in-game menu (F10 > *Kurodment Test*), with
  the default the change was published with. See `docs/switches.md`.
- **Run the tests**: `cargo test --release -p larp-gpu -p larp-hle -p larp-game -p larp-loader -p larp-shader`.
- **Changes that touch the shader translator** (`crates/larp-shader/src`, `shader_cache.rs`) change the cache key and
  force every user to precompile again: say so in the pull request.
- **Code taken from another project** keeps its copyright and license header, and its author is named in `NOTICE`.
  All code here is GPL-3.0-or-later.
- **No game files, assets, keys or anything derived from the title** in the repository, and no names of games,
  publishers or studios in code, comments, logs or documents.

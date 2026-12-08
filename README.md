# Kurodment

A compatibility layer and runtime that runs Xbox Series (GDK) titles on Windows through a Direct3D 12
translation layer, from files the user supplies.

**This repository contains no game files, code or assets.** You need your own copy of the title. It is not
affiliated with or endorsed by any developer or publisher.

Licensed under GPL-3.0-or-later (`LICENSE`); `NOTICE` lists the copyright holders of the incorporated code and
`licenses/` holds the third-party licences.

## Building

Requirements: Windows 10/11 x64, Rust (pinned in `rust-toolchain.toml`), a C++17 compiler, and `dxc`
(the one the `DXC` variable names, else the newest of the Windows Kits, else `dxc` on the path).

The replacement shaders' sources are not in this tree (`docs/asset-policy.md`): the build compiles the ones in
the `replace` folder of `LARP_SHADERS_DIR`, which `.cargo/config.toml` sets to a folder beside the checkout
unless the environment names another place.

```powershell
cargo build --release -p larp
target\release\Kurodment.exe run <title dir>\<the title's exe> --execute
```

`Kurodment.cmd` (in `kurodment/`) starts a launcher that sets the options, precompiles the pipelines and starts
the title. Options are also readable in the in-game menu (F10); `LARP_*` environment variables name each one.

# Builds the release program with no path of this machine inside it: the checkout, the cargo home and the toolchain
# sources are remapped (--remap-path-prefix), into a target folder of its own (target-release) so the everyday
# build cache is left alone. Run from anywhere:  powershell -File kurodment\Build-Release.ps1
param([switch]$Check)
$ErrorActionPreference = 'Stop'
$Repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path.TrimEnd('\')
$CargoHome = if ($env:CARGO_HOME) { $env:CARGO_HOME } else { Join-Path $env:USERPROFILE '.cargo' }
$Sysroot = (& rustc --print sysroot).Trim()
$maps = @("--remap-path-prefix=$Repo=src", "--remap-path-prefix=$CargoHome=cargo", "--remap-path-prefix=$Sysroot=rust")
if ($env:USERPROFILE) { $maps += "--remap-path-prefix=$($env:USERPROFILE)=home" }
$env:RUSTFLAGS = ($maps -join ' ')
# C sources (opus, deflate) print their own path through __FILE__: MSVC trims it with /d1trimfile; the policy check
# in larp-core names the source tree at compile time: a placeholder here (the marker-file check still holds).
$env:CFLAGS = "/d1trimfile:$Repo\"
$env:KURODMENT_SOURCE_ROOT = '<release-build>'
Push-Location $Repo
try {
    & cargo build --release -p larp --target-dir (Join-Path $Repo 'target-release')
    if ($LASTEXITCODE) { throw "cargo build failed ($LASTEXITCODE)" }
} finally { Pop-Location }
$exe = Get-ChildItem (Join-Path $Repo 'target-release\release') -Filter '*.exe' | Select-Object -First 1
Write-Output "built: $($exe.FullName)"
# Look for what must not be there.
$s = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($exe.FullName))
$bad = @(@($env:USERPROFILE, $Repo, $CargoHome) | Where-Object { $_ } | ForEach-Object { [pscustomobject]@{ Needle = $_; Count = ([regex]::Matches($s, [regex]::Escape($_), 'IgnoreCase')).Count } })
$bad | ForEach-Object { Write-Output ("{0,5} x {1}" -f $_.Count, $_.Needle) }
if (($bad | Measure-Object Count -Sum).Sum -gt 0) { Write-Output 'WARNING: a path of this machine is still inside the program'; exit 2 }
Write-Output 'clean: no path of this machine inside the program'
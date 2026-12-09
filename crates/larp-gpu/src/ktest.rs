//! Kurodment Test: switches the F10 menu changes while the game runs (page "Kurodment Test").
//!
//! Each was a `OnceLock` read of an environment variable. Here they are atomics read at the
//! place of use, so a change in F10 is seen by the next call, in the same frame. Model:
//! upstream `zeref/feat-live-cpu-perf-toggles` 2efae09 (`LiveFlag`), GPL-3.0.
//!
//! Where a value comes from, first match wins:
//! 1. the F10 choice, when it is not `default` (the file's `[test]` section, given by
//!    `larp_hle::settings` at the start and at every change);
//! 2. the environment variable (the launcher's extra variables), read at the first use;
//! 3. the build's default.
//!
//! Only switches that are safe to flip mid-run are live (`INDIRECT_WAIT`, `SKIP_EMPTY_LISTS`,
//! `COMPILE_ASYNC`, `PIPELINE_WAIT_MS`, `EVEN_PACING`: each is looked at again for the next
//! draw, list, wait or frame). `PLACED_PADDING` and (in `larp-shader`) `TILED_SHADOWS` change
//! what is keyed or translated from the start on: F10 keeps the choice for the next start.

use std::sync::atomic::{AtomicBool, AtomicU8, AtomicU32, AtomicU64, Ordering::Relaxed};
use std::time::Duration;

const UNSET: u8 = 0;
const OFF: u8 = 1;
const ON: u8 = 2;

/// A switch: unset until first read, then from the environment or the default, or as F10 says.
pub(crate) struct Flag {
    state: AtomicU8,
    var: &'static str,
    /// What the variable's text means (`None`: the variable is not set).
    parse: fn(Option<&str>) -> bool,
    name: &'static str,
}

impl Flag {
    const fn new(name: &'static str, var: &'static str, parse: fn(Option<&str>) -> bool) -> Self {
        Self { state: AtomicU8::new(UNSET), var, parse, name }
    }

    #[inline]
    pub(crate) fn get(&self) -> bool {
        match self.state.load(Relaxed) {
            UNSET => self.init(),
            v => v == ON,
        }
    }

    #[cold]
    fn init(&self) -> bool {
        let on = self.from_env();
        // A choice made in F10 before the first read stays.
        let _ = self.state.compare_exchange(UNSET, if on { ON } else { OFF }, Relaxed, Relaxed);
        let on = self.state.load(Relaxed) == ON;
        tracing::info!(on, "kurodment test: {} ({})", self.name, self.var);
        on
    }

    fn from_env(&self) -> bool {
        (self.parse)(std::env::var(self.var).ok().as_deref())
    }

    /// F10's choice: `Some` is given, `None` (`default`) goes back to the variable or the default.
    fn set(&self, to: Option<bool>) -> bool {
        let on = to.unwrap_or_else(|| self.from_env());
        self.state.store(if on { ON } else { OFF }, Relaxed);
        on
    }
}

#[cfg(test)]
fn on_when_one(v: Option<&str>) -> bool {
    v.is_some_and(|v| matches!(v.trim(), "1" | "on" | "true"))
}

/// On unless `0` (the build's default is on).
fn on_unless_zero(v: Option<&str>) -> bool {
    v.is_none_or(|v| v.trim() != "0")
}

/// On as the fork published it (Thanos v5.5.3 `FOOLERY_INDIRECT_WAIT`); `=0` is the way back.
pub(crate) static INDIRECT_WAIT: Flag = Flag::new("indirect executions wait for their pipelines", "LARP_INDIRECT_WAIT", on_unless_zero);
pub(crate) static SKIP_EMPTY_LISTS: Flag = Flag::new("lists that hold nothing are left out", "LARP_SKIP_EMPTY_LISTS", |v| {
    v.is_some_and(|v| v.trim() == "1")
});
pub(crate) static COMPILE_ASYNC: Flag = Flag::new("draws skipped while their pipeline is made", "LARP_COMPILE_ASYNC", on_unless_zero);
/// On as the fork published it (Thanos `OPT_EVEN_PACING`); `=0` turns it off.
pub(crate) static EVEN_PACING: Flag = Flag::new("even frame pacing", "LARP_EVEN_PACING", on_unless_zero);
/// Streamline frame generation without the title's camera transforms (larpcity #590, which has it always on); `=0` is the way back.
pub(crate) static SL_NEUTRAL_CAMERA: Flag = Flag::new("Streamline: camera motion left to the motion vectors", "LARP_SL_NEUTRAL_CAMERA", on_unless_zero);
pub(crate) static PLACED_PADDING: Flag = Flag::new("padding of placed view descriptions cleared", "LARP_PLACED_PADDING", on_unless_zero);

/// Port packs (bandaid, dsvk, GPL-3.0): each is a bundle of that fork's switches, on by default as the fork
/// ships them. One F10 row per pack is the emergency switch (restart-only: the bundle's parts read their
/// value once, at their first use). `LARP_PACK_<X>=0` does the same from the environment.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Pack {
    /// Copies, heaps, pieces, memory.
    B,
    /// Thread placement and priorities.
    C,
    /// Small items: pipelines, audio, storage, code patches.
    D,
}

pub(crate) static PACK_B: Flag = Flag::new("bandaid pack B: copies, heaps, pieces, memory", "LARP_PACK_B", on_unless_zero);
pub(crate) static PACK_C: Flag = Flag::new("bandaid pack C: thread placement and priority", "LARP_PACK_C", on_unless_zero);
pub(crate) static PACK_D: Flag = Flag::new("bandaid pack D: pipelines, audio, storage", "LARP_PACK_D", on_unless_zero);

fn pack_flag(pack: Pack) -> &'static Flag {
    match pack {
        Pack::B => &PACK_B,
        Pack::C => &PACK_C,
        Pack::D => &PACK_D,
    }
}

/// Whether the pack is on (F10's choice, else `LARP_PACK_<X>`, else on).
pub fn pack_on(pack: Pack) -> bool {
    pack_flag(pack).get()
}

/// F10 gives a value to a pack (`None`: `default`), at the start.
pub fn set_pack(pack: Pack, value: Option<f64>) {
    pack_flag(pack).set(value.map(|v| v >= 0.5));
}

/// What a switch of a pack is: the variable as the user set it (any value, `0` included); else, with the
/// pack on, the fork's own default; else nothing (the switch is off).
pub fn pack_switch(pack: Pack, var: &str, fork_default: &str) -> Option<String> {
    match std::env::var(var) {
        Ok(v) => Some(v),
        Err(_) => pack_on(pack).then(|| fork_default.to_owned()),
    }
}

/// `LARP_PIPELINE_WAIT_MS`: the per-frame wait budget in ms, 0 for none. `u32::MAX`: not read yet.
static WAIT_MS: AtomicU32 = AtomicU32::new(u32::MAX);

fn wait_from_env() -> u32 {
    let raw = std::env::var("LARP_PIPELINE_WAIT_MS").ok();
    crate::pipeline::make::parse_wait_budget(raw.as_deref()).map_or(0, |d| d.as_millis().min(1000) as u32)
}

/// The per-frame budget a pipeline's wait may take, if any.
#[inline]
pub(crate) fn pipeline_wait() -> Option<Duration> {
    let mut ms = WAIT_MS.load(Relaxed);
    if ms == u32::MAX {
        let _ = WAIT_MS.compare_exchange(u32::MAX, wait_from_env(), Relaxed, Relaxed);
        ms = WAIT_MS.load(Relaxed);
        tracing::info!(ms, "kurodment test: per-frame pipeline wait budget (LARP_PIPELINE_WAIT_MS)");
    }
    (ms > 0).then(|| Duration::from_millis(u64::from(ms)))
}

/// F10's changes are logged once the settings file has been read (not the values it starts with).
static ARMED: AtomicBool = AtomicBool::new(false);

/// Called when `larp_hle::settings` has given the file's values: from now on a change is a live one.
pub fn arm() {
    ARMED.store(true, Relaxed);
    // One line with every switch as it stands now (the bench reads it for its history).
    let on = |f: &Flag| if f.get() { "on" } else { "off" };
    let wait = pipeline_wait().map_or(0, |d| d.as_millis());
    let line = format!(
        "INDIRECT_WAIT={} SKIP_EMPTY_LISTS={} COMPILE_ASYNC={} EVEN_PACING={} SL_NEUTRAL_CAMERA={} PLACED_PADDING={} PIPELINE_WAIT_MS={wait} PACK_B={} PACK_C={} PACK_D={}",
        on(&INDIRECT_WAIT),
        on(&SKIP_EMPTY_LISTS),
        on(&COMPILE_ASYNC),
        on(&EVEN_PACING),
        on(&SL_NEUTRAL_CAMERA),
        on(&PLACED_PADDING),
        on(&PACK_B),
        on(&PACK_C),
        on(&PACK_D),
    );
    tracing::info!("kurodment test: switches {line}");
}

/// The frame rate the title runs at, smoothed over about a second (for the log line of a change).
static FRAME_US: AtomicU64 = AtomicU64::new(0);
static LAST_US: AtomicU64 = AtomicU64::new(0);

/// At the begin of each of the title's frames (`crate::frame::wait`).
pub(crate) fn frame_tick() {
    use std::sync::OnceLock;
    static START: OnceLock<std::time::Instant> = OnceLock::new();
    let now = START.get_or_init(std::time::Instant::now).elapsed().as_micros() as u64;
    let last = LAST_US.swap(now, Relaxed);
    if last == 0 {
        return;
    }
    let dt = now.saturating_sub(last).min(1_000_000);
    let ema = FRAME_US.load(Relaxed);
    // About 30 frames' average.
    FRAME_US.store(if ema == 0 { dt } else { (ema * 29 + dt) / 30 }, Relaxed);
}

fn fps() -> f64 {
    match FRAME_US.load(Relaxed) {
        0 => 0.0,
        us => 1e6 / us as f64,
    }
}

/// An option of the page, as `larp_game::settings::TestOpt` names it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Opt {
    IndirectWait,
    SkipEmptyLists,
    PlacedPadding,
    CompileAsync,
    PipelineWait,
    EvenPacing,
    SlNeutralCamera,
}

/// F10 gives a value (`None`: `default`) to a live option. Returns what is now in force, as text.
/// A change after [`arm`] writes one line: the key, the new value and the frame rate at that moment.
pub fn set(opt: Opt, value: Option<f64>) -> String {
    let flag = |f: &Flag| f.set(value.map(|v| v >= 0.5));
    let (key, now) = match opt {
        Opt::IndirectWait => ("indirect_wait", text(flag(&INDIRECT_WAIT))),
        Opt::SkipEmptyLists => ("skip_empty_lists", text(flag(&SKIP_EMPTY_LISTS))),
        Opt::CompileAsync => ("compile_async", text(flag(&COMPILE_ASYNC))),
        Opt::EvenPacing => ("even_pacing", text(flag(&EVEN_PACING))),
        Opt::SlNeutralCamera => ("sl_neutral_camera", text(flag(&SL_NEUTRAL_CAMERA))),
        Opt::PlacedPadding => {
            // Read when the descriptor shapes are made: the file's choice is given at the start,
            // before the first view; a choice made later waits for the next start.
            if !ARMED.load(Relaxed) {
                PLACED_PADDING.set(value.map(|v| v >= 0.5));
            }
            ("placed_padding", format!("{} (running; a choice made now applies at the next start)", text(PLACED_PADDING.get())))
        }
        Opt::PipelineWait => {
            let ms = value.map_or_else(wait_from_env, |v| v as u32);
            WAIT_MS.store(ms, Relaxed);
            ("pipeline_wait_ms", if ms == 0 { "off".to_owned() } else { format!("{ms} ms") })
        }
    };
    if ARMED.load(Relaxed) {
        tracing::info!("kurodment test: {key} = {now} (fps {:.1})", fps());
        println!("kurodment test: {key} = {now} (fps {:.1})", fps());
    }
    now
}

/// F10's choice of `LARP_NV_USER_ZERO` (NVIDIA user-data rows), given at the start (`larp_shader`).
pub fn set_nv_user_zero(value: Option<f64>) {
    larp_shader::emit::set_nv_user_zero(value);
}

/// F10's choice of `LARP_MEMORY_SAVER`, given at the start.
pub fn set_memory_saver(value: Option<f64>) {
    crate::host::set_saver_choice(value);
}

/// F10's choice of `LARP_HOST_FLOAT` (NVIDIA float forms), given at the start (`larp_shader`).
pub fn set_host_float(value: Option<f64>) {
    larp_shader::emit::set_host_float(value.map(|v| if v >= 0.5 { 0b111 } else { 0 }));
}

/// F10's choice of the tiled shadows' lane pairs, given at the start (`larp_shader`).
pub fn set_tiled_shadows(value: Option<f64>) {
    larp_shader::emit::set_tiled_shadow_pairs(value.map(|v| v >= 0.5));
}

fn text(on: bool) -> String {
    if on { "on" } else { "off" }.to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_choice_wins_and_default_goes_back_to_the_variable() {
        let f = Flag::new("t", "LARP_KTEST_NO_SUCH_VARIABLE", on_unless_zero);
        assert!(f.get());
        assert!(!f.set(Some(false)));
        assert!(!f.get());
        assert!(f.set(None));
        assert!(f.get());
        let g = Flag::new("t", "LARP_KTEST_NO_SUCH_VARIABLE", on_when_one);
        assert!(!g.get());
        assert!(g.set(Some(true)));
        assert!(g.get());
        assert!(!g.set(None));
    }

    #[test]
    fn a_choice_before_the_first_read_stays() {
        let f = Flag::new("t", "LARP_KTEST_NO_SUCH_VARIABLE", on_when_one);
        f.set(Some(true));
        assert!(f.get());
    }

    #[test]
    fn the_variables_texts() {
        assert!(on_when_one(Some(" 1 ")) && on_when_one(Some("on")) && !on_when_one(Some("0")) && !on_when_one(None));
        assert!(on_unless_zero(None) && on_unless_zero(Some("1")) && !on_unless_zero(Some("0 ")));
    }
}

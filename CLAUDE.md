# almondbread

A super-fast deep-zoom fractal explorer (Mandelbrot first) for macOS on
Apple Silicon, with an iPhone/iPad port; Windows/Linux UIs later. Everything
but the UI is Rust (kb: decisions/rust-core): renderer, Metal kernels
(float32), scheduler, navigation, maths. Swift + SwiftUI is the UI on Apple
platforms only.

## Layout

- Rust workspace (`Cargo.toml`, `crates/`; kb: decisions/rust-core,
  platform/render-architecture). math and core stay free of platform code and
  must build for Linux and Windows too.
  - `almondbread-math`: BigFloat, floatexp, reference orbit, reference selection;
    oracle fixtures in `tests/fixtures` (generator: `tests/oracle/generate_fixtures.py`).
  - `almondbread-core`: viewport, render settings, palettes, f64 reference,
    auto-iteration learning, CPU oracle and verify metrics, benchmark locations, PNG,
    and the `Navigator` input/motion model every UI forwards events to (all motion
    policy lives here).
  - `almondbread-render`: `GpuBackend` trait, the chunked scheduler `Renderer<B>`,
    `Host<B>` (a renderer hosted in a view: size, input, one frame per refresh,
    interaction measurements), MSL kernels in `src/shaders/` (the only copy), Metal
    backend + `CAMetalLayer` surface in `src/metal/` behind `cfg(target_vendor = "apple")`.
  - `almondbread-cli`: binary `almondbread`: headless render / verify / bench / regress.
  - `almondbread-ffi`: UniFFI exports; `Explorer` (explorer.rs) is the app's renderer:
    Swift hands over its `CAMetalLayer` once and calls `frame(timestamp)` once per
    display refresh (kb: platform/rust-swift-ffi). `uniffi-bindgen`: the generator.
- `Sources/AlmondbreadCore/`: Swift face of the Rust crates (`Generated/` is written by
  `make rust`, never edit it).
- `Sources/AlmondbreadKit/`: UI only: SwiftUI views, `ExplorerModel` (settings mirror
  forwarded to Rust, ~10 Hz stats), platform views (`FractalView.swift`: macOS NSView /
  UIKit view with the CAMetalLayer, display link, event decoding into `InputEvent`),
  self-test and interaction test.
- `Sources/AlmondbreadMac/`: `swift run` entry point. `Sources/almondbread-core-check/`:
  bridge check through the real bindings.
- `Apps/macOS`, `Apps/iOS`: thin app entry points for the Xcode project.
- `project.yml`: XcodeGen spec; `Almondbread.xcodeproj` is generated, never
  edit or commit it.

## Build

Cargo profiles (decided 2026-10-26): `release` is the working profile (tests, CLI, `--release`
everywhere below): optimised, no LTO, incremental, so a one-line core change rebuilds in seconds.
`dist` (fat LTO) is what ships and what benchmarks measure: `make rust`, `make bench`,
`flight-bench` (`target/dist/almondbread`). Never put LTO back on `release`. Agents run their
final set with `PROFILE=release` (e.g. `PROFILE=release make build app selftest ios-sim`): a cold
fat-LTO `make rust` of the three targets takes ~20 min; the driver's merge check and releases build dist.
Performance numbers that are recorded or compared with earlier records come from dist (`make bench`,
`flight-bench`, and `make rust` without PROFILE before `interaction-test` / `flight-bench-live`): GPU
times match across profiles, but CPU reference orbits run up to 25 % slower in release, and the app's
static libs are whatever the last `make rust` built. An A/B may use either profile if both sides use
the same one and the report says which (kb: synthesis/benchmarks "Throughput model: level tails").
`make rust` builds the dist static libs (macOS arm64, iOS arm64, iOS simulator), the
UniFFI Swift bindings and `build/rust/AlmondbreadCoreFFI.xcframework` (incremental; `run`,
`build`, `app`, `ios-sim` and `core-check` depend on it). `make run` (swift run),
`make build`, `make app` (macOS .app via Xcode), `make ios-sim`.
`make swift-test`: Swift unit tests (`Tests/AlmondbreadKitTests`): pure UI logic (the touch
layout for screens no simulator has) and `RestartTests`, the save and restore path through the
real model on a windowless layer (needs a GPU the kernels run on; skips otherwise).
`make rust-check` = `cargo test --workspace --release`, clippy with `-D warnings`,
`cargo fmt --check`. Headless tools are the Rust CLI: `make render ARGS="--center re,im
--scale s"`, `make bench` / `make rust-bench [ARGS=...]`, `make regress` / `make
rust-regress`, `target/release/almondbread render out.png|verify|bench|regress ...`.
`make core-check`: the Swift-Rust bridge (round trips, Explorer on a windowless layer,
offscreen PNG in `build/core-check.png`) and FFI call costs. Orbit benchmark:
`cargo run --release -p almondbread-math --example math_check -- bench [bits...]`;
`cargo bench -p almondbread-math` for criterion. `xcode-select` points at Xcode; the
Makefile's `DEVELOPER_DIR` default is the same Xcode (harmless, override if needed).
The iOS 26.5 simulator runtime is installed. Simulators (kb: platform/ios-simulator, "Low-load rules"): `make ios-selftest`, `make ios-uitest`
[`TESTS="TouchControlsUITests/testThrottle,FirstUseUITests"`] [`DEVICE=iphone|ipad|both`].
One simulator job at a time on the whole machine, enforced by a lock
(`~/Library/Caches/almondbread/sim.lock`; a second job waits and names the holder); one shared
pair `AB iPhone 17e` / `AB iPad mini` for every worktree, booted headless one at a time and shut
down afterwards. Never `simctl create` your own simulators, never `simctl shutdown all`. Agents
run targeted tests (`TESTS=`, one `DEVICE=`); the full suite on both devices is the driver's, once.
Test builds run under `nice` with 6 jobs. `make ios-sim-run [DEVICE=iphone]`: the app in the
shared iPad simulator for the user to try (opens Simulator.app, holds the lock, Ctrl-C stops);
not for agents.
Devices (kb: platform/ios-device): `make ios-device` (signed Release, automatic signing for
team 9KNMHVRSTW, install + launch via devicectl; Xcode must be signed in once),
`make ios-device-selftest` (PNG to `build/ios-device-selftest.png`), `make ios-device-check`
(unsigned device compile, no device needed), `make ios-device-doctor`.

Checks (prefer headless; window tests run in the background, never take focus,
and quit by themselves):
- `make selftest`: swift-run app and Xcode .app each render their first view through
  the real view and the Rust renderer, compare the shown frame with a fresh render,
  write `build/selftest-*.png` (look at them) and print `renderer OK (Rust)` (a running
  process proves nothing). Path flag form: `--selftest-png=path` (a separate path
  argument makes AppKit open it as a file and SwiftUI opens no window).
- `make bench [ARGS="--sizes 1600x1000 --out dir"]`: fixed benchmark set with
  GPU-vs-CPU verify metrics; record results in `kb/wiki/synthesis/benchmarks.md`.
- `almondbread verify --center re,im --scale s --size WxH --iterations N
  [--heatmap d.png]`, `verify --fields a.iter --against b.iter` (before/after).
- `make interaction-test` (`AlmondbreadMac --interaction-test`): frame pacing, latency,
  draw CPU and per-frame FFI overhead of pans, zooms and keys in a background window
  (`ALMONDBREAD_SCENARIOS=` to pick some); fails if a shown frame differs from a fresh
  render.
- `make hang-test` (`AlmondbreadMac --hang-test`): the main-thread hang watchdog blocks its main
  thread for 3 s in a background window and prints the report (kb: techniques/hang-prevention;
  real reports go to `~/Library/Logs/Almondbread/hang-*.txt`). `cargo test extreme_`: the
  extreme-value tests (inf/NaN/1e-3010 inputs return quickly).
- `almondbread verify --history zoom|out|pan|jump --center re,im --scale s [--then f]`:
  a scripted session through the real per-refresh scheduler, headless, diffed against
  the CPU oracle and a fresh render; `make regress` runs the -3/4 neck regressions.
- `almondbread precision --location L|--place P [--ff 1] [--out dir/x]`: float32 vs the
  oracle next to the oracle with its grid shifted 0.001–0.5 px (is a difference an artefact
  or chaos?), same-colouring PNGs; `--ff 1` the float-float field, `--kat 1` the float-float
  known-answer test and number-type speeds (kb: techniques/double-float). `verify --ff 1` too.
- `almondbread autopilot --center re,im --scale s [--speed 4] [--seconds 90]`:
  Z with no input, headless on the CPU (synchronous target lock, CPU survey), prints the
  timeline and the uniform-heading share; `fly ...` measures the real pipeline
  (`autopilot-metrics:` line). `fly --log x.csv` has per-refresh zoom, frame CPU and late ms
  (`fly_to` and `jump` take `{"place": id}`).
- Journeys: `almondbread journey --seed n --path 1|2` prints each leg's dull stretches and the
  per-dive depths.
- `cargo run --release -p almondbread-core --example la_check -- [name...]`: CPU model step
  counts of exact / BLA / LA per location (kb: techniques/linear-approximation-imagina).
- Ground truth for slow-escape views: `cargo run --release -p almondbread-core --example neck_truth
  -- --center re,im --scale s --size 160x100 --limit 1e7 [--dd k]` (direct f64, escape histogram,
  interior proof; `--paint a.iter [--cycle p]` paints any `verify --dump`; kb:
  synthesis/neck-escape-statistics). Any formula, any depth, by direct BigFloat per pixel:
  `cargo run --release -p almondbread-core --example fold_truth -- --formula burningship --center
  re,im --scale s --size 64x40 --limit 1000000 [--out x]` (precision and 0.001 px shift agreement:
  rounding vs chaos; `x.iter` for `verify --fields`). `verify --history ... --cap n --timeout s` with
  `ALMONDBREAD_SNAPSHOT=x.png` saves the frame shown at the timeout (a render in progress).
- Stills of features: `almondbread render out.png --inside flat|bubbles|period|angle|distance`
  (interior colourings; prints the period histogram), `--orbit x,y --map 1` (orbit overlay and
  mini-map), `scripts/render-interior-stills.sh`, `scripts/render-dense-looks.sh`.
- `scripts/ui-screenshots.sh`: control center and overlays from background `--ui-demo`
  windows; the app captures its own window (no screen-recording permission, no focus) into
  `build/screens/window-*.png` (`SIZE=1440x900` / `--ui-demo-size=WxH`: the window in points,
  2880x1800 pixels for the App Store; `scripts/appstore-shots.sh` captions them).
- App icon: `uv run scripts/app-icon.py` writes the Icon Composer document `Apps/AppIcon.icon`
  (seahorse valley as flat escape-time bands, the ractive.ch card's look; layers set / bands /
  dots, dark variant) and ictool previews in `build/icon/`; Xcode compiles it for both apps.

## Environment variables

Behaviour is not switched by environment variables: a decided choice is the only code. The
variables below measure, trace or drive tests.

| Variable | Purpose |
|---|---|
| `ALMONDBREAD_TRACE=1` | Print every iterate chunk (live counts, K, GPU ms) and seed round. |
| `ALMONDBREAD_LOCK_TRACE=1` | Print each autopilot target-lock search. |
| `ALMONDBREAD_JOURNEY_TRACE` | Print the journey planner's decisions. |
| `ALMONDBREAD_FRAME_LOG=1` | Interaction test: longest presentation gaps and slowest draws, with times. |
| `ALMONDBREAD_SNAPSHOT=x.png` | `verify --history`: save the frame shown at the timeout. |
| `ALMONDBREAD_KERNEL_SALT=x` | Cold Metal shader cache (a new x), as after an update. |
| `ALMONDBREAD_COLORIZE_BENCH=n` | Run the colour pass n times more; GPU ms min / median. |
| `ALMONDBREAD_UNRESOLVED_AT=1,5,20` | Unresolved texels of the shown frame at those seconds (compute further). |
| `ALMONDBREAD_SCENARIOS="a,b"` | Interaction test: run only these scenarios. |
| `ALMONDBREAD_SELFTEST=1` | Same as `--selftest` (launch check; iOS simulator). |
| `ALMONDBREAD_TEST_FOREGROUND=1`, `_SCREEN=main`, `_LINK=cv` | Interaction test window: front/key, main display, own CVDisplayLink. |
| `ALMONDBREAD_UITEST=1` | iOS UI tests: settings not persisted; cockpit cells and lever ticks in accessibility values. |
| `ALMONDBREAD_UITEST_SHOTS=dir` | iOS UI test: save screenshots there. |

## Working mode

While another agent is working in the tree, commit only with explicit
pathspecs (`git commit -- <paths>`): a plain `git commit` also takes what
that agent has staged.

The main session steers and reviews. An edit the main session can make and
verify in a few tool calls it makes itself, because every agent starts by
re-reading this file and the code; another coding task that can be briefed as
a self-contained piece goes to a fresh-context agent with a self-contained
brief.
An agent that was given a brief does the work itself.
Verify every change with the final set for its kind (table below, run once
at the end; a kind the table does not list takes the Rust-core row's final
set) and headless renders that are actually looked at. "The
process is running" is not a launch check: prove the renderer initialised
and drew a frame, in both the `swift run` and the Xcode-built app.
Interactive smoothness (frame rate and latency while panning and zooming)
is an acceptance criterion and must be measured, not assumed from GPU time.

Do not interrupt the user's screen. Verify headlessly (`almondbread render`,
`verify`, `bench`) wherever possible. Tests that need a window run in
the background: test flags switch to the `.accessory` activation policy,
never activate the app or make its window key, keep it behind other
windows, and quit when done (`open -g -j` for the .app). Kill leftover
test instances. Only the driver session launches the app for the user.
Simulator jobs are serialized by the simulator lock: never work around it (no own
simulators, no `xcodebuild test` outside the scripts); keep simulator runs targeted.

Which checks when (decided 2026-10-25). Iterate with targeted commands; run the final
set once at the end, not after every edit. `make ios-sim` and `make ios-device-check` only
compile (no simulator boots); `make rust` builds all three Rust targets with fat LTO, so during core work
use `cargo test` and the CLI and leave the iOS builds for the end. The simulator runs the
Rust code and shaders on the Mac's GPU: it adds nothing for core correctness, and only a
device run sees iPhone/iPad GPU differences.

| Change | While working | Final, once | Simulator runs | Device |
|---|---|---|---|---|
| Rust core, maths, scheduler | targeted `cargo test`, CLI `render`/`verify` | rust-check, build, app, selftest, ios-sim, ios-device-check | none | none |
| Metal shaders | same | same | none | `ios-device-selftest` before a release, or when using new GPU features |
| FFI API visible to Swift | same | same | `ios-selftest`, one device | none |
| Swift UI, touch, layout, iPhone/iPad differences | swift-test, `--ui-demo` screens | all of the above | targeted `ios-uitest TESTS=…`, one device | none |
| Release (driver only) | | all of the above | full suite, both devices | `ios-device-selftest` |

`make interaction-test` while working: `ALMONDBREAD_SCENARIOS=` with the relevant scenarios;
the full run once at the end when motion or rendering changed.

## Knowledge base

`kb/` is an LLM-maintained wiki of the maths and engineering behind the
app. Its rules are in `kb/CLAUDE.md`; read them before touching `kb/`.
Use `hyalo` for wiki operations (`.hyalo.toml` sets `dir = "kb/wiki"`).
The wiki is an Open Knowledge Format (OKF) bundle: pages link to each other
with relative Markdown links (`[Title](../techniques/bla.md)`), not
`[[wikilinks]]`, every page ends with a `# Citations` list, and
`hyalo lint` (OKF profile) must be clean.
Before implementing a technique, read its page (`hyalo read
techniques/<name>.md`), its rank in the "Ranked implementation roadmap"
section of `synthesis/deep-zoom-rendering-techniques.md`, and the milestone
table in `roadmap.md` (milestone status; "the roadmap" in instructions and
requests means this page, while older wiki pages use it for the synthesis
page's ranked roadmap); cite
pages in code comments as `kb: techniques/bla`. When work produces new knowledge (benchmarks,
pitfalls, decisions), file it in the wiki and log it.

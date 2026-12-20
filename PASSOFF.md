# Cyberpunk 2077 VR Mod — Community Contributor Passoff Guide

> **Upstream:** [`dariulone/cyberpunk-vr-port`](https://github.com/dariulone/cyberpunk-vr-port) (MIT License)  
> **Working Fork:** [`zacquidel/cyberpunk-vr-port`](https://github.com/zacquidel/cyberpunk-vr-port)  
> **Baseline Version:** `v0.3.1.5` (Game 2.5 / pinned `RED4ext.SDK`)  
> **Last Updated:** 2026-12-20

---

## 1. Purpose & Current State

This project is set up to build, test, and contribute improvements and bug fixes to Dariulone's **Cyberpunk 2077 VR mod** with minimal friction for upstream review and merge.

### What Is Already Complete
- **Fork & Git workflow:** Forked to `zacquidel/cyberpunk-vr-port` with `upstream` pointing to `dariulone/cyberpunk-vr-port`.
- **Verified local Windows build pipeline:** End-to-end compilation of `cyberpunkvrport.dll`, `XINPUT9_1_0.dll`, and `nvngx.dll_dlssnr.dll` verified on Windows 11 with Visual Studio Build Tools 2026, CMake 4.4, and pinned Rust `1.93.0` (`< 2 min` cold build on 9800X3D; seconds for incremental `--fast --plugin-only` rebuilds).
- **Native Windows Dev GUI (`CPVR Dev Console`):** Zero-dependency PowerShell 5.1 WPF dark-mode launcher for building, taking golden known-good snapshots, deploying test builds, launching VR (`PSVR2 App -> SteamVR -> Cyberpunk 2077`), isolating **Test** vs. **Known-Good** user settings profiles, archiving test logs, and one-click reverting.
- **No gameplay or engine code changes committed yet:** `main` is completely clean and synced with upstream `v0.3.1.5`.

---

## 2. Git & Upstream PR Hygiene

Keep `main` clean and identical to `dariulone/cyberpunk-vr-port:main` so Dariulone can review and merge individual PRs cleanly:

```powershell
# Sync main with upstream
git fetch upstream
git checkout main
git merge --ff-only upstream/main
git push origin main

# Start a focused feature/fix branch
git checkout -b fix/short-descriptive-name
```

- **One feature or fix per branch/PR.** Avoid bundling unrelated tweaks or personal dev scripts into PR branches.
- **Keep personal tooling outside the repo** (e.g., `C:\CP2077_VR_Tools\`).
- **Packaging rule:** `mods/archive/` must ship **one** unified `cyberpunkvrport.archive` (never add separate `.archive` files alongside it).

---

## 3. Codebase Architecture Quick Map

Active runtime development lives in the **`rust/`** Cargo workspace (`rust/crates/*`):

| Crate / Folder | Responsibility |
|---|---|
| `rust/crates/cvr-ffi` | Plugin entry point, native script hooks, RTTI class definitions, HUD panel natives, and owned gameplay mechanics (`mechanics/`: melee/pierce, blade protocol, reload, VR perks, holsters, door panels, shoulder healing, menus, shard reader). |
| `rust/crates/cvr-rig` | VRIK skeleton/arm/leg/body solver, camera hooks (`locate_camera`, `patch_camera`, `pose_hook`, `roomscale_move`), input translation, weapon handling, and physical hand collision (`physhands/`). |
| `rust/crates/cvr-render` | D3D12 stereo pipeline, VRS (`rate_foveation`, `fixed_vrs`), foveated DLSS/FSR/DLSS 5 NR, eye-gaze tracking, overlay panels, framegen, and runtime diagnostics. |
| `rust/crates/cvr-gpu` | D3D12 HUD panel render pipeline, world markers, reflex sight shaders, and GPU stage profiling. |
| `rust/crates/cvr-settings` | `vrport.ini` parsing/persistence, live controls UI state, auto-updater templates. |
| `rust/crates/cvr-body`, `cvr-camera`, `cvr-input`, `cvr-physhands`, `cvr-xr`, `cvr-engine`, `cvr-host`, `red4ext-abi` | Pure-Rust domain libraries, OpenXR session management, and pinned RED4ext ABI primitives. |
| `rust/crates/cvr-loader` | Standalone `bin\x64\XINPUT9_1_0.dll` proxy loader (RED4ext is not required). |
| `rust/crates/cvr-nr-forwarder` | DLSS 5 Neural Rendering helper (`nvngx.dll_dlssnr.dll`). |
| `rust/crates/xtask` | Build, SDK patching, shader compilation, and release packaging automation (`cargo xtask`). |
| `rust/shaders/` | Rust-GPU -> Naga -> DXC shader pipeline (nightly pinned in `rust/shaders/rust-toolchain.toml`; only needed when editing shaders). |
| `src/`, `include/` | Remaining C++ boundary layer (D3D12/OpenXR glue, FBT C++ solver, ImGui, FrameGen SDKs). Check `CMakeLists.txt` and `cmake/RustBuildEmptySources.txt` before editing C++ files to confirm they are still compiled under `CVR_RUST_VRIK=ON`. |
| `mods/` | Game assets (`mods/archive/cyberpunkvrport.archive`), configs, grip poses, TweakDB records. |

---

## 4. Windows Local Build Setup

### Prerequisites (Run in Administrator PowerShell)
```powershell
# 1. Git
winget install --id Git.Git -e --source winget

# 2. CMake
winget install --id Kitware.CMake -e --source winget

# 3. Rustup (auto-installs pinned Rust 1.93.0 when entering rust\)
winget install --id Rustlang.Rustup -e --source winget

# 4. Visual Studio 2026 Build Tools (C++ workload + Windows 11 SDK 10.0.26100.0)
winget install --id Microsoft.VisualStudio.BuildTools -e --source winget --override "--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --add Microsoft.VisualStudio.Component.Windows11SDK.26100 --includeRecommended"
```

> [!IMPORTANT]
> **Two common build gotchas (already verified):**
> 1. **Submodules are required:** Clone with `--recursive` or run `git submodule update --init --recursive` before building (`externals/wrpuppets-fbt-ik`, `minhook`, etc. will fail CMake configure if missing).
> 2. **Visual Studio 2026 generator:** `rust/crates/xtask/src/release.rs` currently hardcodes `"Visual Studio 18 2026"`. Installing **Visual Studio Build Tools 2026** (above) makes `cargo xtask build` work out of the box without touching `xtask`.

### Clone & Build
```powershell
mkdir C:\Dev -Force | Out-Null
cd C:\Dev
git clone --recursive https://github.com/zacquidel/cyberpunk-vr-port.git
cd cyberpunk-vr-port
git remote add upstream https://github.com/dariulone/cyberpunk-vr-port.git

cd rust
cargo xtask build --fast                # Fast dev build (opt-level=2, 32 CGUs)
cargo xtask build --fast --plugin-only  # Fastest incremental DLL rebuild
cargo xtask build --config Release      # Full shipping-grade Release build
```

Built outputs land in:
`build\patchday\sdk25-build\bin\red4ext\plugins\cyberpunkvrport\Release\`
- `cyberpunkvrport.dll`
- `XINPUT9_1_0.dll`
- `nvngx.dll_dlssnr.dll`

---

## 5. Install Footprint, Settings Isolation & One-Click Revert

### Exact v0.3.1.5+ File Footprint
- **Mod directory:** `<GameRoot>\cyberpunkvrport\` (`cyberpunkvrport.dll`, `nvngx.dll_dlssnr.dll`, `anr\`, `archive\`, `config\`, `dxc\`, `grips\`, `lua\`, `shaders\`, `log\`)
- **Loose game files:**
  - `<GameRoot>\bin\x64\XINPUT9_1_0.dll` (loader)
  - `<GameRoot>\bin\x64\openvr_api.dll` (OpenVR shim)
  - `<GameRoot>\bin\x64\nvngx_dlssnr.dll` (DLSS 5 NR runtime)
  - `<GameRoot>\engine\config\platform\pc\vrcam_cpu_tweaks.ini` (if present)
- **User settings (preserved & isolated between Known-Good and Test builds):**
  - `<GameRoot>\cyberpunkvrport\config\*` (user-written files like `vrport.ini`, `vrport-launcher.ini`, `vrik_calibration.ini`; excludes shipped `UserSettings*.json` and `archive.yaml`)
  - `%LOCALAPPDATA%\CD Projekt Red\Cyberpunk 2077\UserSettings.json`

### CPVR Dev Console GUI (`C:\CP2077_VR_Tools\`)
We built a standalone native Windows WPF GUI (`CPVR_DevTool.ps1` + windowless `CPVR_DevTool.vbs` launcher) so testers never need to manually copy DLLs or risk breaking their working install:
- **Snapshot Known-Good:** Mirrors `cyberpunkvrport\`, loose DLLs, and `UserSettings.json` into `C:\CP2077_VR_Backups\known-good\` with SHA256 metadata.
- **Build / Deploy / Build + Deploy:** Compiles via `cargo xtask`, verifies `Cyberpunk2077.exe` is closed, copies binaries with SHA256 verification, and auto-loads the separate `test-settings\` profile (seeded from Known-Good on first deploy).
- **Launch VR Test:** Checks/launches PlayStation VR2 App (`steam://rungameid/2580190`) -> SteamVR (`steam://rungameid/250820`) -> `Cyberpunk2077.exe --launcher-skip` *(easily adaptable for Quest/Pico/Virtual Desktop users)*.
- **One-Click Revert to Known-Good:** Archives the test run's `cyberpunkvrport.log` into `test-logs\`, saves active test settings back to `test-settings\`, and restores the exact golden binaries + Known-Good settings.

*(Included in this repo: [`CPVR_DevTool.ps1`](CPVR_DevTool.ps1) and [`CPVR_DevTool.vbs`](CPVR_DevTool.vbs).)*

---

## 6. Testing, Benchmarking & Upstream Validation Standards

1. **Pure-Rust Unit Tests:**
   ```powershell
   cd rust
   cargo test --workspace --exclude xtask
   ```
   *(Pure-Rust crates like `cvr-input` also run cleanly on Linux CI/devboxes.)*
2. **Static RTTI / Script-Hook Audits:**
   - Run `tools/audit/check_reads.py` when modifying RTTI reads or script hooks.
3. **Live Automated Validation (Optional):**
   - `tools/quickboot_tests/launch_to_save.py` + OpenXR Simulator (`simxr.py`) with stereo captures (`Sim.shot(..., eyes='both')`) per `AGENTS.md`.
4. **Performance Measurement Discipline:**
   - High-end test rigs (e.g., reference rig: **9800X3D + RTX 5090 + 32 GB RAM + PSVR2 + [PSVR2Toolkit](https://github.com/BnuuySolutions/PSVR2Toolkit/releases) experimental eye tracking**) can mask regressions that hurt mid-range GPUs.
   - Always profile with **Frame Generation OFF** (`xr_framegen=0` and in-game FG off) and report **GPU/CPU pass timings (ms)**, **VRAM deltas (MiB)**, and **1% / 0.1% low frame-time hitches** (see `tools/vr_bench/README.md`).
   - When testing eye-tracked foveation on PSVR2, note whether behavior is reproducible with/without PSVR2Toolkit experimental eye tracking.

---

## 7. Upstream Radar (Snapshot as of v0.3.1.5)

Check upstream PRs before starting work to avoid duplicating effort:

### Active Open Upstream PRs
- `#555` Eye-gaze frame-start latch & saccade filter
- `#552` Foveated DLSS/RR VRAM leak fix (~0.7 GB per settings apply)
- `#546` Fix blocky mirror reflections with foveated VRS + DLSS/FSR
- `#527` Monowire overhaul
- `#521` VR save loading screen
- `#502` Tech weapons charge when raised to eye
- `#501` Engine rumbling default migration
- `#489` Hand-contact API for other mods (`CyberpunkVR_HandContacts` / `CyberpunkVR_PartName`)
- `#388` Eye-facing world markers (`xr_world_marker_face`)

### High-Value Open Issues & Feature Requests
- **v0.3.1.5 Regressions / Bugs:**
  - `#572` Character appearance missing in VR menu
  - `#571` Unable to equip quickhacks in VR menu
  - `#560` NVIDIA view-instanced single-pass twins D3D12 device removal (`0x887A002B`)
  - `#553` Mantis claws regression in 3.1.5
  - `#558` Japanese text overflow/clipping in VR menus
  - `#557` Cannot untrack quest/waypoint in VR Journal/Map
  - `#567` Electric baton continuous buzzing sound
  - `#561` Camera drift after Alt-Tab / headset wake
  - `#536` PSVR2 (SteamVR OpenXR) mono capture / side-by-side output issue
- **Community Feature Requests:**
  - `#569` Decoupled dual-wield equipping/holstering
  - `#563` / `#550` Gamepad + head-look / hybrid controller support
  - `#562` Stereoscopic 3D cinema / virtual big screen mode
  - `#551` Toggle for original phone menu (mod compatibility)
  - `#540` Vehicle driving haptics
  - `#528` Realistic walking speed option

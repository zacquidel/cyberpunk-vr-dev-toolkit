# Cyberpunk 2077 VR — Community Dev Toolkit

[![Latest Release](https://img.shields.io/github/v/release/zacquidel/cyberpunk-vr-dev-toolkit)](https://github.com/zacquidel/cyberpunk-vr-dev-toolkit/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A zero-dependency Windows dev & testing companion toolkit for modding [**dariulone/cyberpunk-vr-port**](https://github.com/dariulone/cyberpunk-vr-port) (`v0.3.1.5+` Rust layout).

Get from zero to building, switching between multiple mod branches, deploying, launching VR, and **one-click reverting** back to your known-good install—with **per-branch isolated Test vs. Known-Good user settings**—in minutes.

---

## What's Included

- **`CPVR_DevTool.ps1` + `CPVR_DevTool.vbs`** — Native Windows WPF dark-mode Dev Console (built on Windows PowerShell 5.1 + .NET Framework; nothing extra to install):
  - **Live Status Bar:** Shows `KNOWN-GOOD` vs **`TEST: <branch> @ <commit>`**, auto-watches `Cyberpunk2077.exe` (blocks Deploy/Revert while the game is open), and displays your current Git branch, commit, and uncommitted-file count.
  - **Active Mod / Branch Switcher:** Pick any local feature branch in the dropdown and click **Switch** (with automatic dirty-tree protection & optional auto-stash) or **+ New** to spin up a new mod branch off `main`.
  - **Per-Branch Build Cache & Instant Swap:** Every build is cached under `BackupRoot\builds\<branch>\` with its commit SHA. Switching back to an already-built mod lets you click **Deploy Active Branch** to swap DLLs in ~1 second without recompiling—and prevents accidentally deploying a stale DLL from a different branch.
  - **One-Click Build & Deploy:** Supports `cargo xtask build --fast`, `--fast --plugin-only`, and `--config Release` with live streaming output, `--no-fail-fast` Rust unit tests, and a **Cancel** button.
  - **Per-Branch Isolated Test Settings:** Each branch gets its own `test-settings\branches\<branch>\` profile (seeded from Known-Good on first deploy) for `vrport.ini`, `vrik_calibration.ini`, and `UserSettings.json`, completely isolated from your daily-driver Known-Good settings and from your other mods.
  - **One-Click Snapshot & Revert:** Mirrors your working `cyberpunkvrport\` install, loose DLLs (`XINPUT9_1_0.dll`, `openvr_api.dll`, `nvngx_dlssnr.dll`), and `%LOCALAPPDATA%\CD Projekt Red\Cyberpunk 2077\UserSettings.json` with SHA256 verification, saves the outgoing branch's settings, and archives each test run's log as `test-logs\<branch>-<timestamp>.log` before reverting.
  - **One-Click VR Launch:** Optionally starts **PlayStation VR2 App** (auto-detected if installed) -> **SteamVR** -> **Cyberpunk 2077 (`--launcher-skip`)**. Works with PSVR2, Quest/Virtual Desktop, Pico, and Index.
- **`PASSOFF.md`** — Full contributor guide covering fork/PR hygiene, codebase architecture (`rust/crates/*`), build gotchas, benchmarking discipline, and active v0.3.1.5 upstream issues/PRs.
- **`CHANGELOG.md`** — Release history and upgrade notes.

---

## Quick Start (Windows 10 / 11)

### 1. Install Build Prerequisites
Open **PowerShell as Administrator**:

```powershell
winget install --id Git.Git -e --source winget
winget install --id Kitware.CMake -e --source winget
winget install --id Rustlang.Rustup -e --source winget
winget install --id Microsoft.VisualStudio.BuildTools -e --source winget --override "--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --add Microsoft.VisualStudio.Component.Windows11SDK.26100 --includeRecommended"
```

> **Note:** Close and reopen PowerShell after installing so `PATH` refreshes. `rust/rust-toolchain.toml` automatically installs pinned **Rust `1.93.0`** on your first build.

### 2. Fork & Clone `dariulone/cyberpunk-vr-port`
1. Click **Fork** on [dariulone/cyberpunk-vr-port](https://github.com/dariulone/cyberpunk-vr-port).
2. Clone your fork **with submodules** (`--recursive` is required for `externals/wrpuppets-fbt-ik`):

```powershell
mkdir C:\Dev -Force | Out-Null
cd C:\Dev
git clone --recursive https://github.com/<YOUR-GITHUB-USER>/cyberpunk-vr-port.git
cd cyberpunk-vr-port
git remote add upstream https://github.com/dariulone/cyberpunk-vr-port.git
```

### 3. Install & Launch CPVR Dev Console
1. Put this toolkit in a folder **outside** the game and mod repo (e.g., `C:\CP2077_VR_Tools\`):
   - **Easiest (Release ZIP):** Download **Source code (zip)** from the [**Releases page**](https://github.com/zacquidel/cyberpunk-vr-dev-toolkit/releases/latest) and extract its contents to `C:\CP2077_VR_Tools\`.
   - **Or via Git (easy updates with `git pull`):**
     ```powershell
     git clone https://github.com/zacquidel/cyberpunk-vr-dev-toolkit.git C:\CP2077_VR_Tools
     ```
2. Double-click **`CPVR_DevTool.vbs`** *(or right-click → Send to → Desktop for a shortcut)*.
3. Confirm your **Game Root**, **Repo Root**, and **Backup Root** paths (auto-saved to `cpvr_dev_settings.json`).
4. While your working release install of the VR mod is active, click **`Snapshot Known-Good`** once.
5. Pick your mod branch in the dropdown (or click **`+ New`** to create one off `main`), then click **`Build + Deploy`** → **`Launch VR Test`**.
6. Close the game and click **`ONE-CLICK REVERT TO KNOWN-GOOD`** anytime to roll back cleanly—or switch to another branch and click **`Deploy Active Branch`** to swap cached builds in ~1 second.

---

## Contributing Upstream

See [`PASSOFF.md`](PASSOFF.md) for the full codebase map, pure-Rust unit test commands, OpenXR Simulator validation workflow, performance measurement guidelines, and PR etiquette so Dariulone can easily review and merge your changes.

## License

MIT — see [`LICENSE`](LICENSE).

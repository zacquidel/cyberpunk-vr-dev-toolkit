# Changelog

## v0.1.0 (2026-12-21)

Initial public release of **CPVR Dev Console**, the zero-dependency Windows WPF companion toolkit for modding [`dariulone/cyberpunk-vr-port`](https://github.com/dariulone/cyberpunk-vr-port) (`v0.3.1.5+` Rust layout).

### Highlights
- **Native WPF dark-mode GUI (`CPVR_DevTool.ps1` + `CPVR_DevTool.vbs`)**: Zero external dependencies beyond Windows PowerShell 5.1 and .NET Framework; pure ASCII + XML entities to prevent encoding glitches.
- **Multi-mod / branch switcher**: Pick any local Git branch and click **Switch** (with dirty-tree detection and optional auto-stash), or click **+ New** to branch cleanly off `main`.
- **Per-branch DLL build cache & instant swap**: Caches built `cyberpunkvrport.dll`, `XINPUT9_1_0.dll`, and `nvngx.dll_dlssnr.dll` under `BackupRoot\builds\<branch>\` so switching back to an already-built mod deploys in ~1 second without recompiling.
- **Live deployed-branch status pill**: Displays `KNOWN-GOOD` vs `TEST: <branch> @ <commit>` (via `deployed.json`) and auto-polls `Cyberpunk2077.exe` every 2 seconds to block Deploy/Revert while the game is running.
- **Per-branch isolated settings profiles**: Keeps `vrport.ini`, `vrik_calibration.ini`, and `%LOCALAPPDATA%\CD Projekt Red\Cyberpunk 2077\UserSettings.json` isolated under `test-settings\branches\<branch>\`, separate from your daily-driver Known-Good install and from other mod branches.
- **One-click Snapshot & Revert**: Mirrors `cyberpunkvrport\`, loose DLLs, and `UserSettings.json` with SHA256 verification, saves outgoing branch settings, and archives test logs as `test-logs\<branch>-<timestamp>.log`.
- **One-click VR launch**: Optional auto-detected **PlayStation VR2 App** (`steam://rungameid/2580190`) and **SteamVR** (`steam://rungameid/250820`) launch before `Cyberpunk2077.exe --launcher-skip`.
- **Build & test integration**: Supports `--fast`, `--fast --plugin-only`, and `--config Release` builds with live log streaming, **Cancel**, **Fetch All**, **Pull Branch**, and `--no-fail-fast` Rust unit tests.
- **Contributor docs**: Includes [`README.md`](README.md) quick-start and [`PASSOFF.md`](PASSOFF.md) handoff guide.

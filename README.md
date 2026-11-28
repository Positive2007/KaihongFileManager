# Kaihong File Manager

[![Version](https://img.shields.io/badge/version-v0.5.0-blue.svg)](https://github.com/Positive2007/KaihongFileManager/releases)
[![Platform](https://img.shields.io/badge/platform-KaihongOS%20x86%206.1-orange.svg)](#)
[![API](https://img.shields.io/badge/API-23%2B-green.svg)](#)
[![License](https://img.shields.io/badge/license-MIT-lightgrey.svg)](LICENSE)

A Windows-Explorer-style file manager built with **ArkTS + ArkUI** for **KaihongOS x86 6.1** (OpenHarmony-compatible). Fully local, no network required.

> 中文文档见 [README.zh-CN.md](./README.zh-CN.md) · 路线图见 [ROADMAP.md](./ROADMAP.md)

## Features

All 6 development stages are complete and verified with real `hvigor` builds.

| Stage | Highlights |
|---|---|
| 1 · Navigation | Forward/back, parent dir, refresh, editable address bar, sidebar quick locations, double-click / Enter to open |
| 2 · File ops | List & grid views, sort by name/size/time/type, **Ctrl+A select all**, multi-select, create/rename/delete/copy/cut/paste |
| 3 · Desktop UX | Right-click context menu, double-click open, mouse drag box-select, file properties dialog |
| 4 · Search | Instant in-directory filter, recursive search (capped at 5000), type filters, hidden-file toggle |
| 5 · Productivity | Built-in image/text preview, favorites with persistence, multi-tab (Ctrl+T / Ctrl+W), copy full path |
| 6 · Performance | `LazyForEach` for large directories, dark theme toggle, recycle bin with restore/empty |

## Download & Install

1. Grab the signed HAP from the [latest Release](https://github.com/Positive2007/KaihongFileManager/releases/latest) (`KaihongFileManager_v0.5.0_signed.hap`).
2. Transfer it to your KaihongOS x86 device (USB / shared folder).
3. Open the `.hap` file with the system package installer and confirm installation.
4. Launch **Kaihong File Manager** from the home screen.

> A copy of the signed HAP is also included under [`prebuilt/`](./prebuilt/) in this repository.

## Build from Source

Requirements: **DevEco Studio 6.x** (tested with hvigor 6.26.4) and the OpenHarmony SDK (API 23+, compileSdk 26).

1. Clone the repo and open the folder in DevEco Studio.
2. Update `local.properties` → `sdk.dir` to your local HarmonyOS SDK path.
3. Update `build-profile.json5` → `signingConfigs` with your own certificate / profile / keystore paths.
4. Build: `Build > Build Hap(s) / APP(s) > Build Hap(s)`.

The project uses the Stage model and requires no special permissions beyond the standard file-access capabilities declared in `entry/src/main/module.json5`.

## Project Structure

```
AppScope/                  App-level config & resources
entry/src/main/ets/
  entryability/            UIAbility entry
  model/                   FileEntry, TabState
  pages/Index.ets          Main UI (all panels & dialogs)
  utils/                   FAF engine, file ops, search, preview, favorites, recycle bin, data source
prebuilt/                  Signed HAP for direct installation
README.zh-CN.md            Full Chinese documentation
```

## Known Limitations

- The recycle bin only works for files inside the app sandbox; FAF-privileged views delete permanently.
- Recursive search is limited to the sandbox path and capped at 5000 entries.
- Privileged system-directory access requires special signing — see [PRIVILEGED_GUIDE.md](./PRIVILEGED_GUIDE.md).

## License

MIT — see [LICENSE](LICENSE).

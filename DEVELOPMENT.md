# Exhale — development guide

*Give your Mac room to breathe.* Exhale is a native macOS storage intelligence app: it shows where space went, explains items in plain words, and removes only what is verified safe. The product and design specs are the **SpaceSweep feature report** and **SpaceSweep design report**. SpaceSweep was the working name; the product is now Exhale.

## Requirements

- macOS 14 Sonoma or later (deployment target), Swift 6 toolchain.
- Works with **Command Line Tools only**. Full Xcode is not required to build, test or run.

## Build, test, run

```bash
scripts/test.sh                 # all Swift Testing suites (adds the CLT Testing.framework paths)
scripts/build-app.sh            # release build → dist/Exhale.app (ad-hoc signed)
open dist/Exhale.app
```

Development options (passed as launch arguments, read through `UserDefaults`):

```bash
# Scan a folder other than Home (avoids macOS privacy prompts while developing)
open dist/Exhale.app --args -ExhaleScanRoot /Library/Developer/CommandLineTools
# Show the first-launch welcome screen again
open dist/Exhale.app --args -hasCompletedWelcome NO
```

Benchmark the scanner (read-only):

```bash
swift build -c release --product exhale-bench
.build/release/exhale-bench /System/Library --runs 3
```

`swift run Exhale` also works, but macOS then attributes privacy prompts to Terminal rather than Exhale.

## Architecture

One SwiftPM package. The feature report's five packages are compiler-enforced modules, with three small additions:

| Module | Responsibility | Depends on |
|---|---|---|
| `ExhaleCore` | Shared vocabulary: `SafetyTier` + `TierPattern`, `StorageCategory` palette, Finder-style byte formatting, `Measurement` (allocated / logical / reclaimable "up to" / measured), brand strings | Foundation |
| `CScanShim` | Small C shim that calls and parses `getattrlistbulk(2)`. Private to ScanKit | libc |
| **ScanKit** | Parallel, read-only traversal → `AsyncThrowingStream<ScanEvent>`; volume capacity; Full Disk Access probe | ExhaleCore, CScanShim |
| **TreeStore** | Struct-of-arrays `ScanTree`, incremental `TreeBuilder`, `TreeSummary` for the UI | ExhaleCore, ScanKit |
| **RulesKit** | `Rule` data model (the report's JSON format) and tier/action validation | ExhaleCore, TreeStore |
| **SweepKit** | `PathSafetyPolicy` denylist. **The only module that may ever remove files**; it contains no removal code yet | ExhaleCore, RulesKit |
| **AppUI** | SwiftUI views, design system, `AppModel`, `ScanSession` | all of the above |
| `ExhaleApp` | `@main`, app delegate, window scene | AppUI |
| `ExhaleBench` | CLI benchmark | ScanKit, TreeStore |

Rules:
- Only SweepKit may call `removeItem` / `trashItem`. Nothing else may delete, move or rename user files.
- ScanKit never writes to disk.
- AppUI imports ScanKit only to start and stop scans and to read volume capacity. The report's diagram shows AppUI talking to three packages, but something has to start a scan.

### Scanner (SC-1, SC-2)
- `FileScanner.scan(_:)` runs N workers (default: active core count) that pull from a `DirectoryQueue`. Idle workers suspend; the scan ends when nothing is pending or in flight. Each directory yields one `.listing` event, always parents before children.
- Uses **allocated size** (`ATTR_FILE_ALLOCSIZE`, `ATTR_DIR_ALLOCSIZE`) and keeps logical size (`ATTR_FILE_TOTALSIZE`) separately. Neither is ever estimated.
- Directories open with `O_NOFOLLOW_ANY`. Symlinks are leaf items and are never followed. The root path is resolved once with `realpath`.
- Mount points (`ATTR_DIR_MOUNTSTATUS`) and directories whose `st_dev` differs from the root's are not entered.
- Hard links: files with a link count above 1 are deduplicated by file ID, so each is counted once.
- Clones: `ATTR_CMNEXT_EXT_FLAGS` & `EF_MAY_SHARE_BLOCKS` marks a file `possibleClone`. `ATTR_CMNEXT_PRIVATESIZE` is recorded. TreeStore keeps possibly-shared bytes separate, and the UI shows "up to".
- Unreadable folders become `.unreadable` events with a `ScanIssue` and are counted, listed, flagged `locked`, and mentioned in the UI. Nothing is skipped silently.
- Cancellation: cancelling the consuming task cancels the workers between batches.

### Tree (TreeStore)
Parallel arrays: parent, first child, next sibling, allocated, logical, possibly-shared, modification time, flags and name. Totals propagate up the ancestor chain as each listing arrives, so the tree can be summarised mid-scan. `ScanSession` owns the builder in one detached task and sends a `TreeSummary` to the main actor every 150 ms.

### Design system (AppUI/DesignSystem)
Tokens: 4 pt grid, 16 pt content padding, 6/4/12 pt radii, 200/280 pt sidebar and inspector, 900×600 minimum window. Type sizes 26/20/13/11 plus the design report's 48 pt rounded display size, with tabular figures throughout. The category palette is used for data only. `TierPatternFill` draws stripes (white 32%, 7 pt), dots (white 42%, 7 pt) or solid fill; opacity rises under Increase Contrast. `BrandMark` is the three-cell logo and is also rendered as the Dock icon at launch. The tint is ultramarine only when the user hasn't chosen a system accent colour.

## Status (milestone 1)

**Works**
- Welcome screen (ON-1): three statements, "Start scan", the privacy line, no permission request.
- Window shell: `NavigationSplitView` sidebar (Overview, Map, Developer, Sweep, History, Settings), unified toolbar, inspector toggled with ⌥⌘I, scan commands ⌘R / ⌘., light and dark mode.
- Overview: live headline sentence ("So far: … in …"), real volume capacity strip (used / purgeable / available, plus available including purgeable), "Why might this differ from Finder?", the three largest items from the scan with measured sizes, locked-folder banner and Full Disk Access sheet (rechecks every 2 s, ON-2), tier legend.
- Inspector shell (IN-1/IN-2 subset): measured sizes, kind, modified date, path, clone and hard-link notes, Reveal in Finder, Copy Path. It says "Not classified" rather than guessing.
- Settings (partial): Full Disk Access status and "Show the welcome screen again".
- Scanner, tree, rule model, path denylist: 41 tests, all passing.

**Clearly marked as not built** (placeholder screens or pills): Map/treemap, Developer view, Sweep, History, rule-based findings and tiers, System Data breakdown, the rest of Settings.

**Not implemented yet**: scan snapshot cache (SC-3), whole-disk Data-volume scan with firmlink handling, `fts` fallback, the 20-rule library and signature verification, rule matching, any removal code, inspector popover below 1,000 pt width, UI tests, localization catalog.

### Measurements so far (this machine: Apple M1, 8 cores, macOS 26.5, warm cache, release build)
| Tree | Items | Time | Check |
|---|---|---|---|
| `/System/Library` | 458,402 | 3.75–4.29 s (~120k items/s) | allocated bytes equal `du -sk` exactly; item count equals `find` |
| `/Library/Developer/CommandLineTools` | 148,102 | 1.12–1.68 s | — |

The 1-million-file / 25 s target has **not** been benchmarked to the report's protocol (1M-file tree, M1 MacBook Air). The figures above only suggest it is within reach. Clone attributes were confirmed on macOS 26.5, but not yet on macOS 14 or 15.

## Known risks / open questions
- **Privacy prompts:** scanning Home triggers macOS's own prompts for Desktop, Documents, Downloads and other apps' data. That conflicts with ON-1's "no permission prompt" acceptance criterion and needs a product decision.
- **No Xcode:** no asset catalog (the icon and accent are applied at runtime), no XCUITest, no universal binary, no notarization. All of these need full Xcode before beta.
- The CLT copy of `_Testing_Foundation.framework` has no module files. `scripts/test.sh` works around this by disabling cross-import overlays.
- Spec contradiction to resolve: ON-1 says scan **Home** first, while SC-1 and MP-2 describe the whole Data volume. Milestone 1 scans Home only.

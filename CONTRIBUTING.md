# Contributing to ShinyNoMore

Contributions that fix bugs, improve compatibility with WoW Forever (`Interface: 16001`), refine translations, or sharpen the distraction guards are welcome.

## Repository layout

| Path | Responsibility |
| --- | --- |
| `ShinyNoMore/Core/` | Constants, SavedVariables database schema, event bus, and initialization |
| `ShinyNoMore/Data/` | Silent `/played` character tracking and profession scanning |
| `ShinyNoMore/Engine/` | Focus contract, bank-alt guard, opportunity cost, profession/idle guards, and Focus RPG logic |
| `ShinyNoMore/UI/` | Theme helpers, HUD, dashboard tabs, welcome screen, setup wizard, transit banner, lockdown overlay, and minimap button |
| `ShinyNoMore/Locales/` | Locale loader and translations for `enUS`, `deDE`, `frFR`, and `esES` |
| `ShinyNoMore/Media/` | Procedural 32-bit uncompressed power-of-two `.tga` textures |
| `tests/` | Zero-dependency Lua 5.1 unit tests |
| `scripts/` | Cross-platform repo validator (`validate_repo.js`), TGA generator (`generate_media.js`), test runner (`run_tests.ps1`), and local deploy script (`deploy_addon.ps1`) |

## Project rules

Every pull request must follow these technical and design constraints:

- Zero external libraries; the addon ships standalone Lua and TGA assets only.
- Code must compile and run under Lua 5.1, matching the WoW client environment.
- All `.lua` and `.toc` files must be encoded as UTF-8 without BOM.
- Every `.lua` file under `ShinyNoMore/` must be listed in `ShinyNoMore/ShinyNoMore.toc` with exact case-sensitive matching.
- Any added, removed, or edited localization key must stay in sync across `enUS.lua`, `deDE.lua`, `frFR.lua`, and `esES.lua`, with matching `string.format` specifiers (checked by `tests/test_locales.lua`).
- Media assets in `ShinyNoMore/Media/` must remain uncompressed 32-bit true-color TGA files with power-of-two dimensions. Regenerate them with `node scripts/generate_media.js`.
- Pull requests must not add any in-game button, slash command, dialog, or hidden toggle to unlock, cancel, or bypass an active Focus Oath.

## Running validation and tests

On any platform with Node.js and Lua 5.1 installed:

```bash
node scripts/validate_repo.js
find ShinyNoMore tests -name '*.lua' -print0 | xargs -0 -n1 luac5.1 -p
lua5.1 tests/test_runner.lua
```

On Windows PowerShell (with Lua 5.1 installed at `C:\Program Files (x86)\Lua\5.1\`):

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\run_tests.ps1
```

To copy the addon into a local WoW Forever installation for in-game testing:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\deploy_addon.ps1 -Clean
```

Pass `-WowForeverPath "D:\Games\World of Warcraft\_forever_"` if your client lives outside `C:\Program Files (x86)\World of Warcraft\_forever_`.

## Commit messages and releases

This repository uses Release Please to bump the version in `.release-please-manifest.json`, `ShinyNoMore/ShinyNoMore.toc`, and `CHANGELOG.md`. Write commit messages and pull request titles using Conventional Commits:

| Prefix | Effect on version | Example |
| --- | --- | --- |
| `feat:` | Minor bump | `feat: add zone warning icon for bank-alt transit` |
| `fix:` | Patch bump | `fix: preserve return grace timer across UI reload` |
| `perf:` | Patch bump | `perf: throttle profession scan during crafting` |
| `refactor:` | No bump by default | `refactor: share bar frame helpers in Theme.lua` |
| `docs:` | No bump by default | `docs: clarify manual break steps in README` |
| `chore:` | No bump by default | `chore: update CI Node.js version` |

Use `!` after the prefix (for example `feat!:`) only for breaking SavedVariables or contract schema changes.

## Pull request workflow

1. Fork the repository and branch off `main`.
2. Make focused changes and add or update tests in `tests/`.
3. Run `node scripts/validate_repo.js` and the Lua 5.1 test suite locally.
4. Open a pull request against `main` using the PR template checklist and a Conventional Commit title.

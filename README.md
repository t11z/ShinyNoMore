<p align="center">
  <img src="assets/logo-banner.jpg" alt="ShinyNoMore Logo" width="760" />
</p>

# ShinyNoMore (`/sno`)

[![WoW Forever 16001](https://img.shields.io/badge/WoW_Forever-Interface_16001-b8893a)](https://github.com/t11z/ShinyNoMore)
[![CI](https://github.com/t11z/ShinyNoMore/actions/workflows/ci.yml/badge.svg)](https://github.com/t11z/ShinyNoMore/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-4f8c5b.svg)](LICENSE)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-tsprock-ff5e5b?logo=kofi&logoColor=white)](https://ko-fi.com/tsprock)

Zero-dependency World of Warcraft addon for **WoW Forever** (`Interface: 16001`) that counters Shiny New Object Syndrome (SNOS): abandoning a main around level 20–30 for fresh alts, neglecting professions, and drifting without a clear session target.

## What ShinyNoMore does

| Feature | Behavior |
| --- | --- |
| Focus Oath | Locks you into one main character until Level 60 and 2 primary professions at skill 300. There is no in-game button or command to unlock, cancel, or swap mains. |
| Bank-Alt Guard | Allows up to 2 bank alts capped at Level 10. Newly registered bank alts travel under `IN_TRANSIT` until entering a resting city (`CITY_LOCKED`). Leaving a resting city triggers a 15-second return grace countdown and a Hearthstone button. |
| Lockdown Overlay | Blocks unauthorized alts with a fullscreen overlay displaying wasted `/played` time, main progress, and a secure `/logout` button. |
| Opportunity Cost & Ghost Bars | Calculates what your main could have achieved with the `/played` time spent on alts and renders ghost progress bars in the Dashboard and Twink Graveyard. |
| Profession & Idle Guards | Tracks primary professions against `Level * 5` with backtracking time estimates and 5-point sync stages. Idle Guard nudges you when drifting and pauses automatically while AFK. |
| Focus RPG | Tracks 10 focus ranks, session micro-goals, streaks, 12 badges, toast alerts, and contract history inside Dashboard tabs 3 and 4. |
| Localization | Ships with `enUS`/`enGB`, `deDE`, `frFR`, and `esES`/`esMX` with verified key and `string.format` specifier parity. |

## Screenshots

<p align="center">
  <img src="assets/screenshots/dashboard-what-if.jpg" alt="ShinyNoMore Cost Dashboard — Reality vs. Ghost-Self" width="760" />
</p>

| Unauthorized Alt Lockdown | Compact Main Focus HUD |
| :---: | :---: |
| <img src="assets/screenshots/lockdown-overlay.jpg" alt="Fullscreen Alt Lockdown Overlay" width="460" /> | <img src="assets/screenshots/main-hud.png" alt="Compact Main Focus HUD" width="280" /> |

| Alt Graveyard & Bank-Alts | Focus-RPG & Anti-SNOS Badges |
| :---: | :---: |
| <img src="assets/screenshots/alt-graveyard.jpg" alt="Alt Graveyard and City-Locked Bank-Alts" width="375" /> | <img src="assets/screenshots/focus-rpg-badges.jpg" alt="Focus-RPG Ranks, Session Goals, and Badges" width="375" /> |

## Installation

Install through CurseForge once published, or download the release `.zip` from GitHub Releases and extract the `ShinyNoMore` folder into:

```text
<WoW Forever Install>/_forever_/Interface/AddOns/ShinyNoMore
```

For local Windows development, deploy directly from this repository:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\deploy_addon.ps1 -Clean
```

The script defaults to `C:\Program Files (x86)\World of Warcraft\_forever_`. Pass `-WowForeverPath "D:\Games\World of Warcraft\_forever_"` to target another directory.

## Slash commands

| Command | Action |
| --- | --- |
| `/sno` or `/sno dashboard` | Toggle the Cost Dashboard and Ghost Bars |
| `/sno graveyard` | Open the Twink Graveyard tab |
| `/sno rpg` or `/sno badges` | Open Focus RPG ranks and badges |
| `/sno options` or `/sno config` | Open settings and contract history |
| `/sno hud` | Toggle the compact Main HUD (`/sno hud reset` resets position) |
| `/sno status` | Print current oath and alt summary to chat |
| `/sno setup` | Open the Focus Oath wizard (only with no active oath and outside lockdown) |
| `/sno welcome` | Show the character welcome screen again |
| `/sno lang <auto\|en\|de\|fr\|es>` | Switch addon language |
| `/sno help` | Print command help |

## Out-of-game emergency break

By design, no slash command or UI button cancels an active Focus Oath. If you must break an oath manually:

1. Close World of Warcraft completely.
2. Open `WTF/Account/<ACCOUNT>/SavedVariables/ShinyNoMore.lua` in a text editor.
3. Under `ShinyNoMoreDB.contract`, set `manualBreakOverride = true` and save.
4. Restart the game. The oath is archived as broken in contract history, the streak resets to `0`, and the flag clears automatically.

## Development and testing

Validate UTF-8 encoding (no BOM), exact case-sensitive `ShinyNoMore.toc` coverage, and TGA media headers on any OS with Node.js:

```bash
node scripts/validate_repo.js
```

Run Lua 5.1 syntax checks and unit tests on Linux/macOS:

```bash
find ShinyNoMore tests -name '*.lua' -print0 | xargs -0 -n1 luac5.1 -p
lua5.1 tests/test_runner.lua
```

Run the combined suite on Windows PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\run_tests.ps1
```

Regenerate the 9 procedural `.tga` UI textures with:

```bash
node scripts/generate_media.js
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for architecture details and commit conventions.

## Maintainer setup: Release Please and CurseForge

The workflows in `.github/workflows/ci.yml` and `.github/workflows/release.yml` automate testing, versioning, GitHub Releases, and CurseForge packaging via `BigWigsMods/packager@v2` and `.pkgmeta`. Enable publishing once on GitHub and CurseForge:

1. Open GitHub repository **Settings → Actions → General → Workflow permissions**, select **Read and write permissions**, and check **Allow GitHub Actions to create and approve pull requests** so Release Please can open and update release PRs.
2. Create the project on CurseForge (`authors.curseforge.com`), generate a CurseForge API token, and save that token as repository secret `CF_API_KEY` under **Settings → Secrets and variables → Actions → Secrets**.
3. Save the numeric CurseForge Project ID either as repository variable `CF_PROJECT_ID` under **Settings → Secrets and variables → Actions → Variables**, or uncomment `## X-Curse-Project-ID:` in `ShinyNoMore/ShinyNoMore.toc` and replace `000000`.

While `CF_API_KEY` or the Project ID is unset, `release.yml` still packages and attaches the clean `ShinyNoMore-<version>.zip` to the GitHub Release and prints a notice explaining why the CurseForge upload was skipped. To trigger the first `v1.1.0` publish manually after configuring credentials, push tag `v1.1.0` or run **Release & Publish** via `workflow_dispatch`.

## Support and license

Development can be supported on [Ko-fi (tsprock)](https://ko-fi.com/tsprock). Released under the [MIT License](LICENSE).

---

## Deutsch — Kurzübersicht

**ShinyNoMore** (`/sno`) ist ein Zero-Dependency-Addon für **WoW Forever** (`Interface: 16001`) gegen das Shiny-New-Object-Syndrom: ständiges Twinken um Level 20–30, vernachlässigte Berufe und zielloses Abdriften.

- Der Fokus-Eid bindet dich an genau einen Main-Charakter bis Level 60 und zwei Hauptberufe auf 300. Im Spiel gibt es keinen Button und keinen Befehl zum Entsperren oder Abbrechen.
- Bis zu 2 Bank-Alts (maximal Level 10) dürfen vom Startgebiet in eine Hauptstadt laufen (`IN_TRANSIT` → `CITY_LOCKED`). Beim Verlassen einer Ruhe-Stadt greift eine 15-sekündige Rückkehr-Gnadenfrist samt Ruhestein-Button.
- Alle übrigen Alts werden durch ein Fullscreen-Overlay mit `/played`-Kostenanzeige, Main-Fortschritt und sicherem `/logout`-Button blockiert.
- Geister-Fortschrittsleisten, Twink-Friedhof, Main-HUD, Berufs-Wächter (`Level * 5`), Leerlauf-Stupser und ein 10-stufiges Fokus-RPG mit 12 Abzeichen bündeln das Feedback im Spiel.
- Sprachen: Englisch (`enUS`/`enGB`), Deutsch (`deDE`), Französisch (`frFR`) und Spanisch (`esES`/`esMX`).
- Manueller Notfall-Abbruch (außerhalb des Spiels): WoW schließen, in `WTF/Account/<ACCOUNT>/SavedVariables/ShinyNoMore.lua` unter `ShinyNoMoreDB.contract` den Wert `manualBreakOverride = true` setzen, speichern und neu starten.
- Tests und Deployment: `node scripts/validate_repo.js`, `scripts/run_tests.ps1` und `scripts/deploy_addon.ps1 -Clean`.
- Lizenz und Support: [MIT](LICENSE) | [Ko-fi (tsprock)](https://ko-fi.com/tsprock).

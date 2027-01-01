# Security Policy

## Supported versions

Only the latest published release receives bug and security fixes.

| Version | Supported |
| --- | --- |
| `1.1.x` | Yes |
| `< 1.1.0` | No |

## Scope

ShinyNoMore runs exclusively inside the World of Warcraft Forever client Lua sandbox. It makes no network requests, ships no external executables, and stores its state locally in `WTF/Account/<ACCOUNT>/SavedVariables/ShinyNoMore.lua` as plain Lua data managed by the game client.

Reports that fall in scope include unintended Lua code execution paths inside SavedVariables parsing, addon taint/combat lockdown regressions on secure frames, or vulnerabilities in the GitHub Actions workflows and helper scripts under `scripts/`.

## Reporting a vulnerability

Do not open a public GitHub issue for security problems. Report them through GitHub Private Vulnerability Reporting on this repository so the maintainer (`@tsprock`) can reproduce and fix the issue before publishing details.

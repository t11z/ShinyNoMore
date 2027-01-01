## Summary

Describe what changed and why. Link any related issue.

## Verification checklist

- [ ] PR title follows Conventional Commits (`feat:`, `fix:`, `docs:`, `refactor:`, `perf:`, `chore:`)
- [ ] All modified `.lua` and `.toc` files are UTF-8 without BOM
- [ ] Code is compatible with Lua 5.1 and uses no external libraries
- [ ] `node scripts/validate_repo.js` passes
- [ ] `scripts/run_tests.ps1` (or `luac5.1 -p` and `lua5.1 tests/test_runner.lua`) passes
- [ ] Any new or changed localization key is updated across `enUS`, `deDE`, `frFR`, and `esES` with matching format specifiers
- [ ] `ShinyNoMore/ShinyNoMore.toc` is updated with exact casing if `.lua` files were added or renamed
- [ ] No in-game button, command, or bypass was added to cancel or override an active Focus Oath

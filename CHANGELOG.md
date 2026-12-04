# Changelog

## 1.1.2
- A5/D3: an availability probe is its own guard: `isFooLoaded = Game.GetFormFromFile(...)` and `If Game.GetFormFromFile(...)` are no longer reported as unguarded dependencies (measured on Wild Instincts, where the "is X installed" blocks produced DEFINITE findings).

## 1.1.1
- `MOD_ISSUE_FINDER_CACHE` moves the decompile/BSA cache, so a host tool that vendors this file does not write beside it.
- `--no-stale-check`: keep a `.psc` that is older than its `.pex` (for a host that compares the two by content).

## 1.1.0
- Scripts inside **BSA** archives are read (v104 zlib and v105 LZ4); a loose file wins over the archive.
- A shipped `.psc` older than the `.pex` beside it is treated as stale: the `.pex` is decompiled instead and the
  count is reported.
- **A5** reads the active load order from `--profile-dir`; an unguarded `GetFormFromFile` on a plugin that is not
  loaded is DEFINITE (LIKELY when the script is attached to nothing).
- New check **D3**: the engine's `File "X.esp" does not exist or is not currently loaded` log line, joined to the
  scripts that name the plugin.
- **D2** is graded by the engine's reason: broken reference / type mismatch DEFINITE, stale binding REVIEW.
- **B7** whose timeout branch `return`s is REVIEW.
- `--write-suppress`, `--suppress`, `--baseline`, `--only-new`; every finding has a stable `fingerprint`.
- Fixed: each script is decompiled on its own with a 30 s limit (Champollion can hang and leave a 0-byte `.psc`,
  which used to count as read); a failed decompile is named, never silently clean.
- Self-test: 12 checks (synthetic D2/D3/A5/B7/B8, suppression, baseline, plus Last Seed, Last Seed 2026, Campfire 2026).
- New `LESSONS.md` (how to triage, pitfalls, how to extend) and `FIELD-NOTES.md` (worked verdicts) for agents.

## 1.0.0
- First version: A1, A2, A3, A5, B7, B8, B10, C13 and D2, with the Papyrus log join.

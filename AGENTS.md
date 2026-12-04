# mod-issue-finder — agent brief

You are helping someone write a **Skyrim SE/AE mod**. This folder is a read-only tool that finds the quiet bugs in
it before a player does: a script property the plugin never bound and the code uses without a `None` check, a wait
loop that times out and carries on, a binding the source never declares, a soft `GetFormFromFile` dependency, a
save-bloating storage key.

`mod-issue-finder.py` (this folder) is the whole tool: Python 3.10+, no install, no dependencies.

**Read `LESSONS.md` next.** It is the part that makes you good at this: the loop to follow, how to triage every check,
the pitfalls that already cost hours, and how to keep a field log so the next session starts smarter than this one.

## When to run it

- After adding or renaming a script property, or editing a plugin's VMAD — the highest-value check (`A1/A2`).
- Before a release, and before asking the user to test in game.
- When a Papyrus log has been handed to you: `--log` turns a count into an answer, including `D2`, where the engine
  itself named the unbound property.

## How to run it

```bash
python "<this folder>/mod-issue-finder.py" --mod "C:/Modlists/MyList/mods/My Mod" --quiet
python "<this folder>/mod-issue-finder.py" --mod "C:/.../My Mod" --log "C:/.../Papyrus.0.log" --json
python "<this folder>/mod-issue-finder.py" --self-test        # is the calibration still holding?
```

`--mod` takes a folder path or a name under MO2's `mods/`; a name needs `--mods-dir`, `$SKYRIM_MO2_MODS`, or a
`skyrim-paths.env` beside the script. `--plugin FILE` reads a plugin on its own. `--profile --profile-dir DIR`
surveys a whole MO2 profile (`--limit N` samples it). `--only A1,A2,B7` narrows the checks.

Always pass `--profile-dir` (the MO2 profile holding `plugins.txt`): A5 then knows which plugins are really loaded and
can call an unguarded `GetFormFromFile` on a missing plugin DEFINITE. Pass `--out` to a scratch folder.

Between releases: `--baseline <previous findings.json> --only-new` lists only what is new; `--write-suppress FILE
--reason "..."` records findings you decided to keep and `--suppress FILE` leaves them out of later runs.

**Exit codes are part of the answer:** `0` nothing found · `1` findings · `2` could not check (the reason is named).
A `2` is not a pass. If the report says scripts were not found, were not decompiled, or were only partly read, say
so before quoting any finding count.

## How to read the output

`./mod-issue-finder-reports/<stamp>/report.md` (read this) and `findings.json` (same data). Read the denominator
block first: scripts parsed, VMAD records, properties checked. Then the tiers:

- **DEFINITE** — provable from the files; it misfires in game. Fix these.
- **LIKELY** — the shape is right and the usual escape clause is absent. Read the named line; one look decides.
- **REVIEW** — may be deliberate. Ignore unless it is also `CONFIRMED FIRING` in the log.

Each finding names a file and line, and says how it was earned: `MEASURED` (file bytes), `READ` (source text),
`INFERRED` (a pattern).

## Rules

1. **It is read-only.** Do not "fix" a finding by editing the report, and do not let it write into the game folder,
   `Data/`, or MO2's `mods/`. Fix the mod's own source or plugin.
2. **Never claim in-game behaviour from a static hit.** Report what the tool says, then let the user confirm in game.
3. **A third-party mod's report quotes that mod's source.** Read it; do not paste it into a public bug report or
   redistributable output.
4. **Do not re-derive the rules.** The three de-duplications (group by declaring script; blank-on-some-records is an
   *optional* property; a guard at the call site counts) are what keep the output from being noise — see `SKILL.md`
   before changing a check or dismissing a finding.
5. **Say which check did not run.** The tool prints what it deliberately does not cover (alias fill paths,
   whole-script dataflow, load-restore, init order, alias scripts; a BA2 is not read, a BSA is). Repeat that limit rather
   than implying a clean bill of health.
6. **Verify before you call something a bug, and write the verdict down** (`REAL`, `INHERITED`, `DELIBERATE`,
   `FALSE POSITIVE`) in `FIELD-NOTES.md`, as `LESSONS.md` section 6 describes. Compare a fork with its original: a
   finding the original already had is *inherited*, not a regression you made.
7. **A shipped `.psc` older than its `.pex` is stale**; the tool reads the `.pex` and says so. Do not trust a finding
   that cites the old text.

`SKILL.md`, beside this file, is the long form: every check, its tier, and the measured reasons behind the rules.
`LESSONS.md` is how to think with it and how to add what you learn. `README.md` is for the human.

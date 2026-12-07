> **Retired. This tool now lives only in [CodeHair](https://github.com/CageTV/codehair).**
> `codehair verify` runs this review on a package (rules CH-PAP-001..010) and `codehair papyrus` runs it on its own:
> a mod, a plugin or a whole MO2 profile, with `--log`, `--suppress` and `--baseline --only-new`. This repo is
> archived at 1.1.2 and gets no further changes; its releases stay available.

# mod-issue-finder 1.1.0

A read-only bug finder for **Skyrim SE / AE mods you are writing**. It cross-reads three things nobody reads
together, and reports the bug class that is quiet enough to survive for years:

1. the **Papyrus source** — what the code does,
2. the **plugin's VMAD** — which property is actually filled in, per record,
3. a real **`Papyrus.N.log`** — which suspect is firing in a player's game.

It is one Python file. No install, no dependencies, no game launch, and it never writes a plugin, a script or a
load order — its only output is one report folder.

## Why it exists

Both bugs below are invisible in a long log and were found by hand, by reading all three layers together:

- **Last Seed 5.3** — `ArnleifChest` is a `Form` property that is blank on every record it is attached to, and is
  used with no `None` check. Three errors every 24 game hours, for years. This tool reports it as **DEFINITE** at
  `_Seed_VendorStock:121`.
- **Campfire** — a `while flag && timeout` loop that, when the event is lost, logs and carries on as if it had the
  lock: the placement lock stays set for the rest of the save. Reported as **LIKELY** (B7).

## Requirements

- **Python 3.10+** (tested on 3.11 and 3.14). Nothing else.
- Optional: **Champollion** (`Champollion.exe`) only for a mod that ships `.pex` without `.psc`. Put it in a
  `Champollion/` folder beside `mod-issue-finder.py`, or set `CHAMPOLLION` to its full path. Without it those
  scripts are counted as *failed decompiles* and named in the report's gaps — never silently skipped.
  Champollion 1.3.2 can hang on a particular script and leave a 0-byte `.psc`; each script is decompiled on its own
  with a 30 s limit, and an empty or header-less result is a *failed decompile* (a mod where nothing could be read
  ends as `NOTHING CHECKED`, exit 2), never a clean run.
- Scripts inside a **BSA** are read (v104 and v105 archives, extracted to a cache next to the script; a loose file
  wins over the archive, as in the game). A BA2 is a Fallout 4 format and is not read.
- A shipped `.psc` that is **older than the `.pex` beside it** is stale: the game runs the `.pex`, so the tool
  decompiles it instead and names the count in the report's gaps.

## Run it

```bash
# a folder: needs no configuration at all
python mod-issue-finder.py --mod "C:/Modlists/MyList/mods/My Mod"

# a mod by name, from Mod Organizer 2's mods folder
python mod-issue-finder.py --mods-dir "C:/Modlists/MyList/mods" --mod "My Mod"

# a plugin on its own (bindings + the scripts beside it)
python mod-issue-finder.py --plugin "MyMod.esp"

# every mod enabled in an MO2 profile, and rank what a real log is actually firing
python mod-issue-finder.py --profile-dir "C:/Modlists/MyList/profiles/My Profile" --profile \
       --log "C:/Users/you/Documents/My Games/Skyrim Special Edition/Logs/Script/Papyrus.0.log"
```

`--mods-dir` / `--profile-dir` are the whole configuration. Instead of the flags you can set `SKYRIM_MO2_MODS`
and `SKYRIM_LOADORDER_DIR`, or drop a `skyrim-paths.env` beside the script with one `KEY=value` per line (the
format a Skyrim toolkit's own paths file already uses).

Reports go to `./mod-issue-finder-reports/<stamp>/` — beside whatever folder you ran it from — as `report.md`
(what to read) and `findings.json` (the same, for a script or another agent).

Other flags: `--only A1,A2,B7` (one check family), `--out DIR`, `--log FILE`, `--json`, `--quiet`.

`--profile-dir DIR` (the MO2 profile) also lets **A5** read the active load order: an unguarded `GetFormFromFile` on a
plugin that is not active becomes DEFINITE (unless the script is attached to nothing, which stays LIKELY).

**Accepted findings and "what is new":** every finding has a stable `fingerprint` (it survives a re-run and a line
shift). `--write-suppress accepted.json --reason "..."` records this run's findings as accepted; `--suppress accepted.json`
leaves them out of later runs (counted in the report, never silent; delete an entry to see it again).
`--baseline <previous findings.json> [--only-new]` marks each finding new or known and, with `--only-new`, lists
only the new ones: the diff to read between two releases.

**Exit codes:** `0` nothing found · `1` findings · `2` could not check (named — never a silent "clean").

## What it reports

| id | what | tier |
|---|---|---|
| **A1/A2** | property declared, never bound on every record it is attached to, used with no `None` guard | DEFINITE (A1 when a caller does guard it) |
| **A3** | the plugin fills a property nothing in the `extends` chain declares — stale `.pex`, or a parent not shipped | REVIEW |
| **A5** | `GetFormFromFile(..., "Other.esp")` on a third-party plugin — returns `None` with no error when that mod is off | LIKELY |
| **B7** | wait loop on a flag with a timeout counter, and nothing after the loop tests either | LIKELY; REVIEW when the timeout branch `return`s |
| **B8** | loop with no `Utility.Wait` and no write to its own condition — Papyrus does not preempt inside a function | LIKELY/REVIEW |
| **B10** | one-shot timer never re-armed, repeating timer stacked, or never unregistered | REVIEW |
| **C13** | StorageUtil / JContainers keys only ever added (save bloat) | REVIEW |
| **D2** | the engine itself logged `Property X on script Y ... cannot be initialized` | DEFINITE (broken reference, type mismatch); REVIEW when the plugin fills a property the script no longer declares |
| **D3** | the engine logged `File "X.esp" does not exist or is not currently loaded`, joined to the scripts that name it | DEFINITE with an unguarded call, REVIEW when every call is guarded |

Every finding says how it was earned: `MEASURED` (file bytes — a null VMAD object, a line number), `READ` (the
source text), or `INFERRED` (a pattern). The report prints its denominators first and its excused counts **even at
zero**: a survey that shows only what it found cannot be told apart from one that never looked.

**Not checked, and the report says so every run:** quest alias fill paths (CK-side and condition driven — a static
verdict is not provable), whole-script stuck-state dataflow, load-restore of script state (folded into B7's
evidence), init ordering, and alias scripts.

## Install it for an AI agent

- **Claude Code / Codex / any agent with a skills folder** — copy this folder to
  `.claude/skills/mod-issue-finder/` (Claude Code) or `.agents/skills/mod-issue-finder/` (Codex). Or run
  `bash install.sh --project <your-mod-folder>` and it does both.
- **An agent that reads `AGENTS.md`** — `AGENTS.md` in this folder is the whole brief; paste it into your project's
  instruction file or hand the agent that file.
- **Any chat AI** — give it `SKILL.md` and tell it where the script is. `SKILL.md` is written as a skill: what to
  run, how to read the tiers, and which de-duplication rules make the output trustworthy.
- **An AI or developer integrating it into their own system** — `INTEGRATION.md` is the complete reference: binary
  layouts, every check's algorithm and thresholds, the `findings.json` schema, the CLI contract, the traps, and how
  to embed or reimplement it.

## Self-test (does the calibration still hold?)

```bash
python mod-issue-finder.py --self-test --mods-dir "C:/Modlists/MyList/mods"
```

See also `AGENTS.md` (for an AI agent) and `LESSONS.md` (how to triage, the pitfalls, and how to keep a field log).

It builds a fixture in temp (so D2, D3, A5, B7, B8, the counting-loop negative case, suppression and the baseline diff always run), then checks the three
mods above. `PASS` lines only; a mod that is not installed prints `SKIP` and the run exits **2** — a skip is never
folded into a green result.

Calibration the tool is expected to reproduce: **Last Seed → 51 findings, 4 DEFINITE including `ArnleifChest` at
`_Seed_VendorStock:121`** · **Last Seed 2026 → 20 findings, 0 DEFINITE** · **Campfire 2026 → 56 findings, 0
DEFINITE** (its ~460 blank property slots are optional assets, blank by design).

## Judging a finding

A static hit is a lead, not a fact. Open the file and line it names. A `DEFINITE` A2 means the property is blank on
every record the plugin lists it on and the code reaches it unguarded — believe that. A `LIKELY` B7 means the shape
is right and the usual escape clause is absent; one look decides. Nothing here proves in-game behaviour.

**Reports quote the mod's own source, so a third-party mod's report is for you to read, not to republish.**

MIT licensed (see `LICENSE`). © 2026 CageTV.

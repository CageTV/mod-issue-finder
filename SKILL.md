---
name: mod-issue-finder
description: Read-only static review of a Skyrim SE/AE mod for the quiet bugs a player would report instead of you — an unbound script property used without a None check (the Last Seed `ArnleifChest` bug), a wait loop that times out and carries on (the Campfire placement-lock bug), a property the plugin binds that the source never declares, a soft `GetFormFromFile` dependency, a save-bloating storage key. Cross-reads the Papyrus source, the plugin's VMAD and, when given one, a real Papyrus log. Use when writing or releasing a mod, when auditing an abandoned one, or when a user's log needs a mod answer rather than a count.
---

# mod-issue-finder — the bugs nobody reports for years

The tool is `mod-issue-finder.py`, **in this skill's own folder** (same folder as this file). Run it with the
Python 3 on the machine; nothing to install.

```bash
python "<this folder>/mod-issue-finder.py" --mod "C:/Modlists/MyList/mods/My Mod"   # a folder: no setup
python "<this folder>/mod-issue-finder.py" --mods-dir "C:/Modlists/MyList/mods" --mod "My Mod"
python "<this folder>/mod-issue-finder.py" --plugin "MyMod.esp"                    # bindings + scripts beside it
python "<this folder>/mod-issue-finder.py" --mod "My Mod" --log Papyrus.0.log      # rank by what is firing
python "<this folder>/mod-issue-finder.py" --self-test --mods-dir "C:/Modlists/MyList/mods"
```

Read-only: it writes `report.md` + `findings.json` into `./mod-issue-finder-reports/<stamp>/` and touches nothing
else. Exit `0` nothing found, `1` findings, `2` could not check (named — never a silent "clean").

`--mods-dir` / `--profile-dir`, or `SKYRIM_MO2_MODS` / `SKYRIM_LOADORDER_DIR`, or a `skyrim-paths.env` beside the
script, is the whole configuration. `--limit N` samples a big profile; `--only A1,A2,B7` runs one check family;
`--quiet` prints the RESULT line and the report paths only.

## The three layers, and why all three

1. **Papyrus source** (`Scripts/Source/*.psc`; `.pex` decompiled by Champollion into a cache when no source ships)
   — what the code does.
2. **The plugin's VMAD** — which property is *actually* filled in, per record. This is the layer nobody checks by
   hand, and the one the Last Seed bug lived in.
3. **A real `Papyrus.N.log`** — which suspect is firing in a player's game. Findings whose script or function
   appears in the log are marked `CONFIRMED FIRING` and sort first.

Measured on the two mods the idea came from: **Last Seed 5.3 → the unbound `ArnleifChest` (DEFINITE at
`_Seed_VendorStock:121`)**, **Last Seed 2026 (the fixed fork) → 0 DEFINITE**, **Campfire 2026 → 0 DEFINITE** (its
~460 blank property slots are optional assets, blank by design). That calibration is the tool's acceptance test, and
`--self-test` runs it: the same three claims plus a fixture it builds in temp (D2, B7, B8, and a counting loop that
must stay unflagged). Exit 0 all passed, 1 a claim moved, 2 a fixture was not installed here — for which it prints
which one did not run. Run it after any change to the checks.

## Tiers, and what a finding means

| tier | meaning |
|---|---|
| **DEFINITE** | provable from the files — this misfires in game |
| **LIKELY** | the shape is right and the usual escape clause is absent; one look decides |
| **REVIEW** | a pattern worth a look; it may be deliberate |

Each finding also says how it was earned: `MEASURED` (file bytes: a null VMAD object, a line number), `READ` (the
source text: a call, a loop condition), `INFERRED` (a pattern — a missing post-loop check). The report prints its
denominators first and the excused counts **even at zero**: a survey that shows only what it found cannot be told
apart from one that never looked.

## The checks

| id | what | tier when it fires |
|---|---|---|
| **A1/A2** | property declared, never bound on EVERY record it is attached to, used with no None guard | DEFINITE (A1 when a caller does guard it) |
| **A3** | the plugin fills a property nothing in the `extends` chain declares — stale `.pex`, or a parent script not shipped | REVIEW |
| **A5** | `GetFormFromFile(..., "Other.esp")` on a third-party plugin | LIKELY (guarded optional integrations are excused) |
| **B7** | wait loop on a flag with a timeout counter, and nothing after the loop tests either | LIKELY (INFERRED); REVIEW when the timeout branch `return`s |
| **D3** | the ENGINE logged `File "X.esp" does not exist or is not currently loaded` | DEFINITE with an unguarded call (A5 becomes DEFINITE too); REVIEW when guarded |
| **B8** | loop with no `Utility.Wait` and no write to its own condition | LIKELY (REVIEW when the body only calls out) |
| **B10** | one-shot timer never re-armed, repeating timer stacked or never unregistered | REVIEW |
| **C13** | StorageUtil / JContainers state only ever added (save bloat) | REVIEW |
| **D2** | the ENGINE logged `Property X on script Y ... cannot be initialized` | DEFINITE — needs no inference |

Not implemented, and the report says so every run: **A4** alias-with-no-fill-path (CK-side and condition driven, a
static verdict is not provable), **B6** whole-script stuck-state dataflow (it ships as B7 evidence instead),
**C11** load-restore (folded into B7's evidence), **C12** init order, quest **alias scripts** (the alias block is
followed by per-record-type fragment data — a wrong guess would report BOUND properties as unbound), and scripts
inside a **BA2** (not a Skyrim SE format). Scripts inside a BSA ARE read since 1.1.0.

For how to triage each check, the measured pitfalls and the field-log habit, read `LESSONS.md` beside this file.

## Three de-duplications you must not undo

Each was measured as the difference between a report and noise:

1. **Group by the DECLARING script.** The VMAD lists inherited properties on the child's record, so a property is
   looked up through the `extends` chain and reported once — not once per attached child (`_Seed_HungerSystem` and
   its `_Follower1/2/3` printed the same defect three times).
2. **Blank on some records, filled on others = OPTIONAL property, not a defect.** Campfire 2026 has 324 of them;
   treating them as defects produced 459 false findings.
3. **A guard at the CALL SITE counts.** Campfire's asset functions are called from `if FireAsset_SitFurniture1 && ...`,
   so the use inside `PlaceObject_SitFurniture1()` is guarded even though the use line has no check. Same for
   optional integrations: `getBathingInSkyrimMessage()` fetches four globals unguarded and is only called from
   `if ... isBathingInSkyrimLoaded`.

Also: a property assigned anywhere in scope is **filled at run time** (the Campfire pattern) and only REVIEW —
including assignments from another script or a descendant (`_Seed_FatigueSystem` fills `attributeSpells`, declared in
its parent). A chain-local check called those DEFINITE; it was wrong.

## How to use the output

- **Before a release:** fix DEFINITE, read LIKELY, ignore REVIEW unless a REVIEW is also `CONFIRMED FIRING`.
- **A user's log:** `--log` turns a count into an answer: open a finding's source path and line, then read that
  function. A D2 finding means the engine named the property itself — believe it over any static analysis.
- **Findings are evidence, not proof.** Report what the tool says; never claim in-game behaviour from a static hit.
- **Reports stay local.** They quote the mod's own source, so they are not for pasting into a Nexus comment; and a
  third-party mod's report is for the reader, not to redistribute.

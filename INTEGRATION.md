# mod-issue-finder — complete integration reference

Everything needed to **use, embed, or reimplement** this tool. Written for an AI agent or a developer who has this
folder and nothing else: no prior conversation, no toolkit, no build system.

Tool version **1.0.1**. MIT licensed, © 2026 CageTV. Single file: `mod-issue-finder.py` (Python 3.10+,
standard library only).

> The folder is named "SKSE Verification addon". Nothing in it needs SKSE, and nothing verifies SKSE itself: it
> reads Skyrim plugins (`.esp/.esm/.esl`), Papyrus source or compiled scripts (`.psc/.pex`), and Papyrus logs. The
> name is the folder's, not a description of a dependency.

---

## 1. What it is, in one paragraph

A **read-only static bug finder for Skyrim SE/AE mods**, built for the person *writing* a mod. It reads three layers
that are normally read separately — the Papyrus source, the plugin's VMAD (the per-record property bindings), and a
real `Papyrus.N.log` — and reports the defects that are silent in game: a `Form` property the plugin never filled and
the code uses with no `None` check (`A1/A2`), a `while flag && i < timeout` loop that times out and carries on as if
it succeeded (`B7`), a binding the source never declares (`A3`), a `GetFormFromFile` on another mod (`A5`),
persisted StorageUtil/JContainers state that only grows (`C13`), and properties the engine itself logged as
uninitialized (`D2`).

Two real bugs define the target class, and both were found by hand before the tool existed:

| mod | bug | how it presents |
|---|---|---|
| Last Seed 5.3 | `ArnleifChest`, a `Form` property blank on every record it is attached to, used with no `None` check | three errors every 24 game hours, invisible in a long log → `A2` DEFINITE at `_Seed_VendorStock:121` |
| Campfire | `while flag && i < 50` with `Utility.Wait`, nothing after the loop tests either | a lost event leaves the placement lock set for the rest of the save → `B7` LIKELY |

**Read-only by construction:** it opens files for reading and writes exactly one report folder. It never writes a
plugin, a script, a BSA or a load order.

---

## 2. Package contents

| file | for | contents |
|---|---|---|
| `mod-issue-finder.py` | the machine | the whole tool: reader, parser, checks, log join, report, self-test |
| `SKILL.md` | an agent with a skills folder | the operating instructions, in skill format (frontmatter + markdown) |
| `AGENTS.md` | any agent that reads `AGENTS.md` | the same brief, tool-agnostic, plus the rules of use |
| `README.md` | the human | why it exists, install, usage, tiers, limits |
| `install.sh` | the human | copies the script + `SKILL.md` + `LICENSE` into `.claude/skills/` and `.agents/skills/` |
| `INTEGRATION.md` | an AI integrating it | this document |
| `LICENSE` | — | MIT |

---

## 3. Requirements and configuration

**Runtime:** Python 3.10 or newer. No third-party packages. Tested on CPython 3.11 and 3.14, Windows.

**Optional:** `Champollion.exe` (a Papyrus decompiler) — needed *only* for a mod that ships `.pex` without `.psc`.
Looked for, in order: `$CHAMPOLLION`, `<this folder>/Champollion/Champollion.exe`,
`<this folder>/../tools/Champollion/Champollion.exe`, then `PATH`. Missing it is not fatal: each `.pex` becomes a
counted *failed decompile* and is named in the report's gaps. **A published `--self-test` therefore reads fewer
scripts on a machine without it** (see §12).

**Configuration: where the mods are.** Three sources, in precedence order:

1. `--mods-dir PATH` / `--profile-dir PATH` on the command line;
2. environment: `SKYRIM_MO2_MODS`, `SKYRIM_LOADORDER_DIR`;
3. a `skyrim-paths.env` beside the script, or one/two folders above it, containing plain `KEY=value` lines.
   `export KEY=value` is accepted; quotes are stripped; values are taken literally (no shell expansion).

`--profile-dir` is the MO2 **profile** folder, i.e. the one holding `modlist.txt`. A folder argument to `--mod`
needs none of this.

Resolution for `--mod NAME`: an existing directory path wins; otherwise the exact folder name under the mods folder,
case-insensitively; otherwise a **unique** partial match ("Last Seed" → "Last Seed 2026" only if it is the single
candidate). An ambiguous or missing name is a named refusal, never a guess.

---

## 4. Command-line contract

```
python mod-issue-finder.py [scope] [options]
```

| flag | meaning |
|---|---|
| `--mod NAME_OR_PATH` | a mod by name under the mods folder, or any folder (repeatable) |
| `--plugin FILE` | one plugin to read bindings from; with no `--mod`, the scripts beside it are in scope |
| `--profile` | every mod `+`-enabled in the profile's `modlist.txt`, highest priority first |
| `--limit N` | with `--profile`, stop after N mods **that have scripts or a plugin** (filler-only folders are skipped and counted) |
| `--mods-dir PATH` | MO2 `mods/` folder |
| `--profile-dir PATH` | MO2 profile folder (holds `modlist.txt`) |
| `--log FILE` | a `Papyrus.N.log` to join findings against (adds `D2` and `CONFIRMED FIRING`) |
| `--out DIR` | report folder (default `./mod-issue-finder-reports/<YYYYmmdd-HHMMSS>/`) |
| `--only A1,B7` | run only these checks |
| `--json` | also print `findings.json` to stdout |
| `--quiet` | only the RESULT line and the two output paths |
| `--self-test` | run the calibration (§12); writes no report |
| `--help` | usage |

**Exit codes** (they are part of the answer, not decoration):

| code | meaning |
|---|---|
| `0` | ran, no findings |
| `1` | ran, findings present |
| `2` | could not check: nothing in scope, a missing/ambiguous mod, a missing plugin or log, or no scripts found. The reason is printed to stderr and/or in the report's gaps |

`2` must never be read as "clean". The tool's void case — a mod whose scripts are inside a BSA, or a folder with no
`Scripts/` — produces `2` with `RESULT: NOTHING CHECKED`, deliberately.

**Output files, every run:** `report.md` (human), `findings.json` (machine). Cache: `<this folder>/.cache/`, one
decompiled `.psc` per `.pex`, keyed `sha256(pex)[:16]`.

---

## 5. Pipeline

```
 1 discover    resolve --mod/--plugin/--profile → [(label, folder)], plugin files
 2 inventory   scripts_in_folder(): every .psc (stem→path), every .pex             counts: scripts_source/binary
 3 decompile   .pex with no .psc beside it → Champollion (one script per call, 30 s limit), into .cache  counts: decompiled/failed
 4 parse       parse_psc() → ScriptSource per script                              counts: scripts_parsed
 5 plugins     iter_records()+read_vmad() → attachments[script] = [Attachment]    counts: plugins/records/vmad_*
 6 checks      A1/A2/A3, A5, B7/B8, B10, C13 (each skippable with --only)
 7 log join    index_log() → per-script/function counts; D2; mark CONFIRMED FIRING
 8 report      findings.sort(sort_key) → report.md + findings.json
```

Nothing is cached except decompiled source, so every run reflects the files as they are now.

---

## 6. File formats — exactly what is read

### 6.1 Plugin container (TES4/GRUP/records)

All little-endian.

```
record:  type[4] | dataSize u32 | flags u32 | formID u32 | (versionControl u32, formVersion u16 if flag 0x40000) | data[dataSize]
GRUP:    "GRUP"[4] | groupSize u32 | label[4] | groupType i32 | stamp u16 | unknown u16
```

Two facts that break naive readers, both in the code:

- **A record's `dataSize` excludes its 24-byte header; a GRUP's `groupSize` INCLUDES its 24-byte header.** Starting a
  group's records at `offset + 24` and ending at `offset + groupSize` is the correct pair. Getting it wrong does not
  raise: it drifts one record at a time and reports a confident, wrong inventory.
- **Compressed records**: if `flags & 0x00040000`, the first 4 bytes of the data are the *uncompressed* size, the
  rest is zlib.

The implementation walks depth-first into GRUPs and yields `(type[4 bytes], formID, body)`.

### 6.2 Subrecords

```
subrecord: type[4] | size u16 | data[size]
XXXX:      optional 4-byte extended size, spliced onto the subrecord that FOLLOWS it
```

Only `EDID` (editor id, NUL-terminated) and `VMAD` are consumed. `MAST` in `TES4` gives the master list (used only
for provenance).

### 6.3 VMAD (the layer nobody checks by hand)

```
header:      version u16 | objectFormat u16 | scriptCount u16
per script:  name bstring | editingStatus u8 | propertyCount u16
per prop:    name bstring | type u8 | status u8 | value
```

`bstring` = `length u16` + that many **UTF-8 bytes, with NO NUL terminator**. Measured, not assumed: in a real record
the byte after a 16-character property name is the property's type (`0x01`), not `0x00`.

Property types: `1` Object, `2` String, `3` Int (i32), `4` Float (f32), `5` Bool (u8), `11–15` Object/String/Int/
Float/Bool **arrays** (u32 count, then elements), `16` **Struct**.

**The Object slot's field order is the one thing that is easy to get wrong, and it is measured.** On a real SE plugin
(VMAD version 5, objectFormat 2) the union is:

```
Object (objectFormat >= 2):  unused u16 | alias i16 | formID u32       → 8 bytes
Object (objectFormat <  2):  unused u16 | formID u32                   → 6 bytes
```

Reading `formID` before `alias` decoded **148 of 4,951** slots to a master index inside the plugin's master list; the
order above decoded **4,951 of 4,951** and was the only one that did.

Object semantics: `(formID 0, alias -1)` = **unset** → an unbound property. `(formID 0, alias ≥ 0)` = **bound by
alias** (a quest alias fills it) → counted as bound, never a finding.

**A `type 16` (Struct) stops the property reader.** The record is then marked `complete = False`, and the caller must
count it as *partly read* and suppress unbound verdicts for it. This is the safety property of the whole check: a
parse that gives up quietly would report **bound** properties as missing. A run prints how many VMADs were partly
read.

**A VMAD script entry lists inherited properties.** `_Seed_AlcoholSystem extends _Seed_AlcoholBaseSystem` binds 543
properties its own source never declares. Deduplicate by the *declaring* script (§9, rule 1) or `A3` fires 543 times
on a good mod.

---

## 7. Papyrus source model

`parse_psc(path, text, decompiled=False)` produces a `ScriptSource`:

```python
ScriptSource(path, name, extends, properties[], stmts[], loops[], functions[], script_vars[], lines[], decompiled)
Property(name, type, array, auto, flags, default, line)      # auto=False → has a getter/setter: the CK cannot fill it
Stmt(line, text, func, state, ifs)                           # ifs = enclosing `if` conditions, innermost last
Loop(start, end, cond, func, state, body[])
```

Recognition, in order per line (comments stripped first, honouring `;` inside string literals):

| pattern | effect |
|---|---|
| `scriptname X extends Y` | script identity and parent |
| `<Type>[ ] property Name [= default] auto [flags]` | `auto` property (a CK-bindable slot) |
| `<Type>[ ] property Name` without `auto` | property with getter/setter → **not** a binding, never an A1/A2 subject |
| `State name` / `endState` | tracked, so a finding can name its state |
| `Function name(...)` / `Event name(...)` | pushes a frame; `functions` records `(name, kind, depth, state)` |
| `endFunction` / `endEvent` | pops |
| `if cond` / `elseIf` / `else` / `endIf` | pushes/replaces/pops the `if_stack` used for guard detection; `else` prepends `"(else) "` |
| `while cond` / `endWhile` | opens/closes a `Loop`, nested loops each record their body statements |
| anything else | a `Stmt` carrying the current function, state and the enclosing `if` conditions |
| top-level `<type> name [= value]` in `FORM_TYPES ∪ PRIMITIVES` | a script-level variable (`script_vars`) — used to say "this flag is saved with the game" |

Deliberately **not** parsed: expressions, type checking, states' effect on dispatch, `;`-style doc-block edge cases
beyond `{ }`, inheritance resolution beyond name lookup, and decompiled-source fidelity. The parser is a shape
recogniser: it is allowed to say "I did not see a guard", never "there is no guard".

`FORM_TYPES` is a closed list of Papyrus type words used only to tell a *declaration* from an *assignment*; an
unknown form type means the line is simply not treated as a declaration.

---

## 8. Checks, one by one

Common inputs: `scripts` (the parsed scripts of one mod, keyed by lower-case stem), `attachments` (VMAD attachments
across **all** plugins in scope, keyed by lower-case script name), `counts` (a `Counter`, exported as-is).

### A1 / A2 — unbound property, used without a `None` check (`check_bindings`)

The product of the tool. Algorithm:

1. For each script with at least one *auto* property, build the `extends` chain (nearest ancestor first; a cycle or a
   parent missing from scope sets `chain_complete = False`).
2. **Group by (declaring script, property name).** Each group holds every `(child script, attachment)` pair that
   lists the property.
3. Skip groups attached to no record (nothing to judge). Count `properties_checked`; skip non-object types
   (`property_non_object`).
4. For every attachment of the property: `absent` (if the VMAD was fully read) or `null` (`0, -1`) counts as unbound;
   `alias-bound` counts as bound.
5. No unbound → `properties_bound`.
6. **Unbound on SOME of its records → OPTIONAL property** (`properties_optional`) → a single REVIEW aggregate, never a
   defect. (Campfire 2026: 324 of 651 slots. Treating them as defects produced 459 false findings.)
7. Unbound on EVERY record:
   - assigned anywhere in the declaring script or its ancestors (`X = …`, `Obj.X = …`) → **run-time filled** → REVIEW
     aggregate (`properties_excused_runtime_filled`). This includes assignment from another script or a descendant,
     via a whole-scope assignment index.
   - mentioned nowhere → **unused** → REVIEW aggregate (`properties_unused`) — dead weight, not a crash.
   - mentioned, but every mention sits inside an `if` that names it → **guarded** → REVIEW aggregate.
   - mentioned unguarded, but the function containing each use is only called from guarded call sites
     (`caller_verdict` = `guarded-at-callers`) → REVIEW aggregate. (Campfire: the guard is
     `if FireAsset_SitFurniture1 && PositionRef_SitFurniture1` at the call site, not around the use; reading the use
     alone called 80 of those DEFINITE.)
   - unguarded and the enclosing function is never called inside the script → `external` → REVIEW aggregate.
   - otherwise → **DEFINITE A2**, one finding per property, naming the first unguarded use line and whether the code
     calls a method on it (`GetItemCount()` → "the log will say `Cannot call GetItemCount() on a None object`") or
     passes it as an argument.

Tiers: `A2` DEFINITE (MEASURED — the file bytes say the slot is empty), `A1` REVIEW for the four aggregates
(MEASURED). `properties_bound_by_alias` must be counted and printed, so "bound" is never silent.

### A3 — the plugin fills a property the source never declares (`check_bindings`)

For a fully-read attachment of a script whose `extends` chain was fully available: every **Object** property in the
VMAD that no script in the chain declares → REVIEW. `chain_complete = False` → excused and counted
(`a3_excused_parent_not_shipped`), because "parent not shipped" and "stale .pex" are different answers.

### A5 — `GetFormFromFile` on another plugin (`check_soft_dependencies`)

Per call site with a literal plugin name: own plugins and `BASE_MASTERS`
(`skyrim.esm`, `update.esm`, `dawnguard.esm`, `hearthfires.esm`, `dragonborn.esm`, `skyrimvr.esm`) are fine. Then
four guard tests, any of which excuses the call:

1. `Game.GetModByName("Same.esp")` appears anywhere in the script;
2. an enclosing `if` mentions a distinctive token of the plugin's stem (tokens > 4 chars, minus
   `patch/main/update/core/json/plugin`);
3. an earlier `if` in the same function mentions one;
4. the enclosing function is only called from guarded call sites (`caller_verdict` with the token matcher).

Unguarded → **LIKELY** (READ). Measured on Last Seed: 67 of 73 calls were guarded as an optional integration; without
those clauses the six real findings were buried.

### B7 — a wait loop that times out and carries on (`check_loops`)

For each `Loop`:

- `has_wait` = `Utility.Wait(` or `RegisterForSingle*(` in the body;
- `idents` = identifiers in the condition, minus `utility/self/true/false/none/new` and minus the counter;
- `counter` = the identifier compared with `< <= > >=` in the condition.

Needs `has_wait` **and** at least one waited identifier. Then look at the next **8** statements in the same function
after the loop: an `if` mentioning any waited identifier (or the counter) = verified; stop looking at the first
`while`/`return`. Unverified → **LIKELY** (INFERRED), because whether the missing post-check was deliberate cannot be
read from the file. The finding also states whether a waited flag is a script-level variable (saved with the game) and
whether `OnLoad`/`OnInit` resets it (the "stuck for the rest of the save" evidence).

### B8 — a loop that never yields (`check_loops`)

No wait, no write to anything in the condition, no `return` in the body → Papyrus does not preempt inside a function,
so this spins until the thread is killed. **LIKELY** when the body makes no calls; **REVIEW** when the body only
calls out (the call might wait, or mutate through a function this parser cannot follow). A body containing
`counter += 1` is progress and is **not** flagged — this is asserted by the self-test.

### B10 — timers (`check_timers`)

Collect `RegisterForUpdate*` / `RegisterForSingleUpdate*` per script. A script with any registration counts in
`scripts_with_timers`. Skip the registration when it happens inside an `OnUpdate`/`OnUpdateGameTime` handler (that
is correct re-arming). Then:

- repeating (`RegisterForUpdate` variants) with no `UnregisterForUpdate` anywhere in the script → REVIEW;
- one-shot, with no `OnUpdate`/`OnUpdateGameTime` in the script **or any ancestor** → REVIEW
  (`one_shot_timers_unarmed`) — deliberate for a delayed one-off, so review.

### C13 — storage that only grows (`check_storage_growth`)

For scripts mentioning `StorageUtil|JArray|JMap|JFormDB|JDB.`: count add-side calls
(`.X?ListAdd|SetFormValue|SetIntValue|SetStringValue|SetFltValue|SetObj|Add|Insert`) and remove-side calls
(`.X?ListRemove|ListClear|Clear|Erase|Delete|Remove|RemoveFormValue|RemoveIntValue`). No adds → skip; any removes →
balanced; adds with no removes → REVIEW, naming up to three `StorageUtil.<fn>(<id>, "key")` keys.

### D2 — the engine named it (`log_unbound_findings`)

`Property <name> on script <name>` in the log (case-insensitive) → **DEFINITE** (MEASURED) for scripts in scope,
unless `A1/A2` already reported that exact (script, property). This is the one finding that needs no inference: the
engine said the property had no value when the record loaded. It exists to catch what the static pass *could not*
see — a parent outside the mod, a `.pex` inside a BSA, a record whose plugin was not read.

---

## 9. The three de-duplication invariants (do not "simplify" these away)

| # | rule | measured consequence when broken |
|---|---|---|
| 1 | **Group by the DECLARING script**, walking `extends` | the VMAD lists inherited properties on the child's record: `_Seed_HungerSystem` + `_Follower1/2/3` printed the same defect three times; `_Seed_AlcoholSystem` alone lists 543 inherited properties |
| 2 | **Blank on some records, filled on others = OPTIONAL property**, not a defect | Campfire 2026: 324 of 651 slots are optional assets → 459 false findings without this rule |
| 3 | **A guard at the CALL SITE counts** | Campfire's asset layer: reading the use line alone called 80 properties DEFINITE, all wrong; Last Seed's optional integrations are the same shape (67 of 73 `GetFormFromFile` calls) |

Plus: a property assigned anywhere in scope is **filled at run time** (REVIEW, not DEFINITE) — including from another
script or a descendant. A chain-local version of that rule produced DEFINITE findings for `_Seed_FatigueSystem`'s
`attributeSpells`, which its parent fills.

---

## 10. Log join

The grammar is vendored from the toolkit's `papyrus-triage.py` (MIT, same author); it is deliberately not a second
implementation.

- **Entry**: `^\[\d{2}/\d{2}/\d{4} - [^\]]+\]\s*(.*)$` — then `^(error|warning)\s*:\s*(.*)$`, case-insensitive.
  Anything else is `info`. **Severity is spelled both ways in the same file** (`error:` and `ERROR:`); a
  case-sensitive match loses most warnings.
- **An entry is MULTI-LINE.** Lines that are not entries are continuations (`stack:` frames) belonging to the entry
  above. Measured on a real log: 8,426 lines, 5,292 entries — a line-based count is ~37% wrong.
- **Attribution** (first match wins): `File "X" does not exist` → `"X.psc"` in quotes → `on script X` →
  `on unlinked object X` → `used in X.` → `bind script X` → `Script X cannot be bound` → `variable X on script`;
  then the quoted `.psc` in any `stack:` line; else `-`.
- **Normalisation** (for grouping only): 8-hex FormIDs → `FORMID`, `::tempN`, `::NoneVarN`, `Line N`, ≥3-digit
  numbers → `N`.
- **Function-level join**: `stack:` frames carry `...script.Function() - ...`, so a finding whose function matches
  gets `log_function_hits`. That is what turns "this script is noisy" into "line 133 of RemoveAllModItems()".
- `per_script`, `per_script_func`, `shapes` (top 3 shapes per script) feed `log_entries`, `log_function_hits`,
  `log_shapes`.

---

## 11. Output contract

### 11.1 Ordering

`Finding.sort_key = (tier_index, -log_function_hits, -log_entries, mod, script, line)` — DEFINITE first, then most
log-confirmed, then by name. Tiers: `DEFINITE` (provable from the files; misfires in game), `LIKELY` (right shape, no
escape clause; one look decides), `REVIEW` (may be deliberate).

Evidence kinds: `MEASURED` (file bytes: a null VMAD slot, a line number), `READ` (source text: a call, a condition),
`INFERRED` (a pattern: a missing post-loop check).

### 11.2 `report.md`

Sections, in this order:

1. title + scope + tool version + timestamp + the read-only statement;
2. `## What was read (the denominator comes first)` — scripts source/binary/parsed, decompiled + failed, plugins,
   VMAD records and **partly read**, properties checked/bound/unbound/excused/optional, log entries;
3. findings, grouped by tier, each with `what`, `evidence`, `detail` (quoting file:line), `fix`, and a
   `CONFIRMED FIRING` marker when the log has the script or function;
4. `### Gaps in this run` — everything that could not be read, decompiled or judged (a `.pex` failure, a partly read
   VMAD, no plugin, no scripts);
5. `## Checks: what ran, what did not` — including, always, the unimplemented checks and their reasons;
6. `## Result` — one sentence, the same one that prints to stdout.

The excused/optional/unused counts print **even at zero**. A survey that shows only what it found cannot be told
apart from one that never looked.

### 11.3 `findings.json`

```jsonc
{
  "tool": "mod-issue-finder",
  "version": "1.0.0",
  "generated": "YYYY-MM-DDTHH:MM:SS",
  "scope": { "what": "labels", "mods": ["folder", ...], "plugins": ["X.esp", ...], "log": "path or null" },
  "counts": { /* Counter, exported as-is — every key below, only if it was incremented */ },
  "log": { "entries": 0, "lines": 0, "undated": 0 } | null,
  "findings": [ {
      "check": "A1|A2|A3|A5|B7|B8|B10|C13|D2",
      "tier": "DEFINITE|LIKELY|REVIEW",
      "mod": "mod label",
      "script": "ScriptName",
      "line": 121,            // or null
      "function": "FnName",    // or null
      "what":  "one line, backticked identifiers",
      "evidence": "MEASURED|READ|INFERRED",
      "detail": "the evidence, quoting file:line",
      "fix": "the actionable sentence",
      "source": "absolute path to the .psc used",
      "log_entries": 0,        // log entries attributed to this script
      "log_function_hits": 0,  // log stack frames in this function
      "log_shapes": ["..."]    // up to 3 normalised shapes
  } ],
  "gaps": ["..."],
  "checks_not_run": [ { "check": "A4", "why": "alias with no fill path: ..." } ]
}
```

`counts` keys (Counter, so only non-zero keys appear):

`mods`, `mods_skipped_no_content`, `scripts_source`, `scripts_binary`, `scripts_binary_needing_source`,
`scripts_decompiled`, `scripts_decompile_failed`, `scripts_found`, `scripts_parsed`, `properties_declared`,
`scripts_with_attachment`, `scripts_without_attachment`, `scripts_declaring_properties`, `bindings_partly_read`,
`plugins`, `records`, `vmad_records`, `vmad_partial`, `attached_scripts`, `properties_checked`,
`properties_bound`, `properties_bound_by_alias`, `properties_unbound`, `properties_optional`,
`properties_excused_runtime_filled`, `properties_unused`, `properties_guarded`, `properties_guarded_at_callers`,
`properties_external`, `property_non_object`, `definite`, `a3_excused_parent_not_shipped`,
`vmad_props_undeclared_in_source`, `getformfromfile_calls`, `getformfromfile_own`, `loops`, `wait_loops_unverified`,
`wait_loops_counter_only`, `loops_without_wait`, `scripts_with_timers`, `one_shot_timers_unarmed`,
`scripts_with_storage`, `storage_add_only`, `storage_balanced`, `log_unbound_lines`, `log_unbound_in_scope`,
`log_confirmed`.

---

## 12. Self-test (the calibration, as assertions)

```
python mod-issue-finder.py --self-test --mods-dir "C:/Modlists/MyList/mods"
```

Two parts:

**Built in temp, always runs:** three `.psc` files and a two-line `Papyrus.0.log`, run through the real CLI. Asserts
`D2` DEFINITE for the engine's uninitialized-property line, `B7` LIKELY in a timed-out wait loop, `B8` LIKELY in a
loop with no wait and no write, **and that a counting loop (`counter += 1`) is NOT flagged**, plus exit code `1` and
all three fixture scripts parsed.

**Real mods, when installed:** `Last Seed` must produce `ArnleifChest` DEFINITE at `_Seed_VendorStock`; `Last Seed
2026` and `Campfire 2026` must produce **0 DEFINITE**. A fixture whose folder is not found prints `SKIP` naming the
reason and the run exits **2** — a skip is never folded into a green result.

Exit: `0` all passed · `1` a claim moved (the fixture output is kept and its path printed) · `2` a fixture could not
run.

Calibration the tool must reproduce on the reference install:

| fixture | findings | DEFINITE | what it proves |
|---|---|---|---|
| Last Seed (5.3) | 51 | 4, incl. `ArnleifChest` at `_Seed_VendorStock:121` | the bug this exists for |
| Last Seed 2026 | 20 | 0 | the fixed fork: rules do not invent defects |
| Campfire 2026 | 56 | 0 | 324 optional properties + call-site guards |
| Milandriel (a normal mod) | 5 | 0 | no false DEFINITE on ordinary content |

Scripts-parsed differs with decompiler availability (`Last Seed`: 130 with Champonnellion, 123 without) — the
DEFINITE counts do not.

---

## 13. Limits — what it does not do, and why

| not implemented | reason |
|---|---|
| `A4` alias with no fill path | quest alias filling is CK-side, condition- and location-driven; a static "nothing can fill this" verdict is not provable |
| `B6` whole-script stuck-state dataflow | alone it fires on most well-written mods; the observable half ships as `B7` evidence |
| `C11` state not restored on load | folded into `B7`: the finding says whether `OnLoad`/`OnInit` re-initialises the flag |
| `C12` init ordering | game-start order between plugins is not visible in the files |
| quest **alias scripts** | the alias block is followed by per-record-type fragment data; a wrong guess would report BOUND properties as unbound |
| scripts inside **BSA/BA2** | not extracted; ship a loose `Scripts/` or extract first (the run says `NOTHING CHECKED` rather than "clean") |
| a property BOUND to a record another plugin can delete | nothing in the format says what another mod deletes; the honest answer is "review", which is noise |
| in-game proof | none. A static hit is a lead; DevBench or a real session confirms it |

Structural limits: the Papyrus "parser" is a shape recogniser (no expressions, no type inference, no state dispatch);
`extends` resolution only covers scripts in scope; a struct in a VMAD stops that record's property list (counted, and
suppressed from verdicts).

---

## 14. Performance (measured on the reference install)

| run | time |
|---|---|
| one mod (~40 scripts) | ~1 s warm |
| one mod, first time (decompiling every `.pex`) | seconds to a minute, depending on script count |
| `--profile --limit 15` on a 2,651-folder profile | 15.9 s |

Decompilation runs one script per Champollion call (30 s limit; a hang is a failed decompile) and is cached by content hash, so a re-run after an update
recompiles only what changed. The plugin reader is a single pass over the file bytes; a 199-VMAD plugin reads in
milliseconds.

---

## 15. How to integrate

### 15.1 As a subprocess (recommended; language-agnostic)

```bash
python mod-issue-finder.py --mod "C:/path/mod" --quiet --json
```

Parse stdout's last JSON object, or read `findings.json` from the printed path. Treat **exit code 2 as "no answer"**,
never as pass. Good enough for: a release checklist step, a CI gate on your own mod (fail on any DEFINITE), a
`pre-commit`-style check.

### 15.2 As a Python module

The file is importable by path (hyphenated name, so use `importlib`):

```python
import importlib.util, sys
spec = importlib.util.spec_from_file_location("mif", "mod-issue-finder.py")
mif = importlib.util.module_from_spec(spec)
sys.modules["mif"] = mif                     # required: the module uses @dataclass
spec.loader.exec_module(mif)

mif.MODS_DIR = "C:/Modlists/MyList/mods"      # optional; or pass --mods-dir through main()
mif.PROFILE_DIR = "C:/Modlists/MyList/profiles/My Profile"
rc = mif.main(["--mod", "Last Seed", "--out", "C:/tmp/report", "--quiet"])
```

Useful entry points if you want the pieces rather than the CLI:

| call | gives |
|---|---|
| `mif.resolve_mod(name)` | `(folder, how)` |
| `mif.scripts_in_folder(folder)` | `({stem: .psc path}, [.pex paths])` |
| `mif.parse_psc(path, text)` | a `ScriptSource` |
| `mif.read_plugin(path, want_scripts)` | `(masters, [Attachment], Counter)` |
| `mif.check_bindings/A5/loops/timers/storage_growth(mod, scripts, findings, counts, ...)` | appends `Finding`s |
| `mif.index_log(path, mif.load_triage())` | the indexed log |
| `mif.render_report(scope, counts, findings, gaps, log, out_dir)` | `(report path, json path)` |

`main()` is the only thing that prints and writes; every check function is pure-ish and appends to a list.

### 15.3 Reimplementing it elsewhere — the traps, in order of how much they cost

1. **GRUP size includes the 24-byte header; record size does not.** No error, just a wrong inventory.
2. **VMAD object slot order is `unused u16, alias i16, formID u32`** (objectFormat ≥ 2). The other order looks
   plausible and decodes 3% of slots.
3. **VMAD strings are length-prefixed with no NUL.**
4. **A struct property stops the property list** — mark the record partly read, and never report its properties as
   unbound.
5. **VMAD entries list inherited properties** — group by declaring script, resolve `extends`.
6. **Blank on some records = optional**, not a defect.
7. **Guards live at call sites**, not only around the use.
8. **Assigned anywhere in scope = run-time filled** (REVIEW, not DEFINITE).
9. **A log entry is multi-line**; severity is spelled two ways; attribution must fall back to `stack:` frames.
10. **A property blank on every record but never used is dead weight, not a crash** — keep the tier honest or the
    report trains its reader to ignore it.

---

## 16. Extending it

Add a check as a function `check_x(mod, scripts, findings, counts, ...)` appending `Finding(...)` objects, wire it
into `main()` behind a `want_check("X1")` guard, add the id to `known` in the `--only` validator, add its "what and
why" to `CHECKS_NOT_RUN`'s neighbours in the report, and add a fixture assertion to `--self-test`. Every new rule
must come with the number that justifies it — a false-positive count on a real mod, or the self-test case it must
stay silent on.

## 17. Versioning, licence, attribution

Version is `TOOL_VERSION` in the file and appears in the report and JSON. `1.0.0` was the first standalone release; `1.0.1` fixes the decompile step (a Champollion hang left a 0-byte `.psc` that was counted as read);
the checks and their calibration are frozen by `--self-test`. MIT — see `LICENSE`; the log grammar is vendored from
the same author's `papyrus-triage.py`.

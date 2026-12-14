# Comparative Evaluation Report & Design-Space Verdict for `lib/relation` (`M13`)

This report synthesizes the empirical findings of the exploratory `lib/relation`
design-space study defined in [relation-design.md](relation-design.md),
evaluating seven Phase 1 core archetypes (`V1`--`V7`, covering five pure SML '97
library architectures and two opt-in compiler extensions) and two Phase 2
synthesized hybrids (`V8`, `V9`) across an identical 12-workload corpus
(`UC1`--`UC12b`), 44 QuickCheck algebraic property suites, 225 Python
`sqlite3`/`numpy`/`scipy` differential oracle checks, 16 MiB bounded-heap
stress tests, and 24 `B1`--`B11` `-O2` + `--count` benchmark configurations
plus `B12` compile/`-O0`/`-O2` checks.

All measurements, diagnostics, counts, and verdicts below are grounded directly
in the committed artifacts under `experiments/relation/`:
- Discovery ledger: [FINDINGS.md](../../../experiments/relation/FINDINGS.md)
- Benchmark & ergonomics data:
  [bench_summary.md](../../../experiments/relation/bench/results/bench_summary.md),
  [b1_b12_timings.csv](../../../experiments/relation/bench/results/b1_b12_timings.csv),
  [b1_b12_counts.csv](../../../experiments/relation/bench/results/b1_b12_counts.csv),
  [b3_index_ablation.csv](../../../experiments/relation/bench/results/b3_index_ablation.csv),
  [ergonomics_loc.csv](../../../experiments/relation/bench/results/ergonomics_loc.csv)
- Use-case parity, safety, REPL & SQLite pushdown telemetry:
  [parity_summary.md](../../../experiments/relation/usecases/out/parity_summary.md),
  [uc09_matrix.md](../../../experiments/relation/usecases/out/uc09_matrix.md),
  [uc11_transcripts.md](../../../experiments/relation/usecases/out/uc11_transcripts.md),
  [uc11_metrics.json](../../../experiments/relation/usecases/out/uc11_metrics.json),
  [uc12b_summary.md](../../../experiments/relation/usecases/out/uc12b_summary.md)
- Differential oracles, QuickCheck logs & 16 MiB heap stress:
  [diff_oracle_report.md](../../../experiments/relation/verify/out/diff_oracle_report.md),
  [heap16_report.md](../../../experiments/relation/verify/out/heap16_report.md),
  `experiments/relation/verify/out/qc_laws*.log`

---

## 1. Executive Summary & Final Rankings (`V1`--`V9`)

**Primary Verdict:** Adopt **`V8`** (100% pure SML '97 extensible typed-column
witnesses + specialized unboxed kernels + lazy SQLite pushdown optimizer +
integrated `Oltp`/`Wcoj`/`Ivm` sub-engines) as the architectural seed for the
production `lib/relation` roadmap (`docs/plans/lib/relation.md`). **Defer**
both compiler extensions (`--experimental-relations` and
`--experimental-records`) from promotion into default Rune for `lib/relation`.

### Overall Ranking Table (`1`--`5` per Dimension, Unweighted Total `/ 30`)

Rubric scale per dimension: `1` = structural blocker/fail, `2` = high friction or
heavy tax, `3` = capable with clear trade-offs, `4` = strong across most tests,
`5` = best-in-class with zero blocking caveats.

| Rank | Variant | Track | D1 Ergo | D2 Safety | D3 Perf | D4 Maint | D5 Compat | D6 Pushdown | Total (/30) | Summary Profile |
|---:|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| **1** | **`V8`** | Pure SML '97 Hybrid | 4 | 3 | 5 | 3 | 5 | 5 | **25** | `24/24` bench (`4.38x`), `10/100k` SQLite pushdown, `927` REPL keys, `0` compiler delta |
| **2** | **`V3`** | Pure SML '97 Columnar | 5 | 1 | 3 | 4 | 4 | 4 | **21** | `602` REPL keys, `5.38x` analytics, SQL pushdown pioneer; `1/10` safety, skips `UC8` |
| **3** | **`V2`** | Pure SML '97 `'a Col.t` | 4 | 3 | 3 | 4 | 5 | 1 | **20** | `1,050` UC LOC, `832` REPL keys, `FdSet` + `UC8`; `9x` `equijoin` dispatch lag, no pushdown |
| **3** | **`V9`** | `--experimental-records` Hybrid | 2 | 4 | 5 | 2 | 2 | 5 | **20** | `24/24` bench (`9.28x`), `9/10` CT safety, `10/100k` pushdown; `2,977` REPL keys, `30`-file compiler/ICE tax |
| **5** | **`V1`** | Pure SML '97 Parametric | 2 | 4 | 2 | 5 | 5 | 1 | **19** | `9/10` CT safety, `B11` OLTP `67 ms`; `1,983` UC LOC, slow analytical scans, no pushdown |
| **5** | **`V4`** | Pure SML '97 Semiring `K`-Rel | 1 | 4 | 3 | 5 | 5 | 1 | **19** | `9/10` CT safety, DBSP IVM (`570 ms`) & `B4` (`17 ms`); functor ceremony (`2,719` REPL keys) |
| **7** | **`V5`** | Pure SML '97 WCOJ / Trie | 3 | 2 | 3 | 4 | 5 | 1 | **18** | Sole Phase 1 `B7` cyclic join winner (`198 ms`), Datalog; rebuilds on OLTP updates |
| **8** | **`V6`** | `--experimental-relations` | 4 | 5 | 3 | 1 | 2 | 1 | **16** | `10/10` CT safety & static FDs; `34`-file/`750`-LOC compiler tax, no pushdown/WCOJ/IVM/OLTP |
| **9** | **`V7`** | `--experimental-records` (Phase 1) | 2 | 4 | 1 | 2 | 2 | 1 | **12** | `9/10` CT safety, but `2/24` bench (`0.01x` from `O(N^2)` `fromList`) + `30`-file compiler tax |

### Headline Takeaways

1. **Hybridization beat every Phase 1 specialist (`V8` and `V9` are the only `24/24` finishers):** Every Phase 1 archetype hit hard timeouts (`>35s`) on at least four benchmarks (`B3`, `B4`, `B7`, `B8`, `B9`, `B10`, or `B11`). Both `V8` (`4.38x` geomean) and `V9` (`9.28x` geomean) completed all `24/24` benchmarks cleanly.
2. **Typed column witnesses + unboxed specialization (`V8`) matched or beat closed columnar DataFrames (`V3`) with full `UC8` extensibility:** Fixing `V2`'s polymorphic `equijoin` dispatch (`1,989.49 ms` -> `43.37 ms` at 100k rows, a `45.9x` improvement) made `V8` faster than `V3` on `B2` (`5.6x`), `B5_2way` (`5.1x`), `B5_q5` (`6.5x`), `B6_low` (`6.9x`), `B6_high` (`13.1x`), and `B8` (`16.4x`), while preserving `Col.custom` for `Rational.t`, `RealInf.t`, and `Term.t`.
3. **Database query pushdown requires reified ASTs (`V3`/`V8`/`V9`), not host closures:** Only the three plan-reifying variants pushed queries into `lib/sqlite` (`10 / 100,000` rows on `uc12b_pushdown`) and passed 100k-row SQLite queries under `--heap-limit 16777216`. All closure-based variants (`V1`, `V4`, `V6`, `V7`) and eager stores (`V2`, `V5`) pulled all `100,500` rows and failed the 16 MiB SQLite stress run.
4. **Compiler extensions did not pay for their complexity in `lib/relation`:** `V6` (`10/10` static safety) lacks SQL pushdown, WCOJ, IVM, and OLTP indexing while adding `34` compiler files (`750` LOC). `V9` proves `--experimental-records` can achieve `9/10` static safety and `9.28x` throughput, yet still imposes `2,977` REPL keystrokes (`3.21x` `V8`), `1,641` UC LOC, signature-quantification gaps, and a `COpGetSet` ICE on `lib/opentype`.

---

## 2. Six-Dimension Evaluation Matrix (`V1`--`V9`)

### Dimension 1: Ergonomics & Readability

Sources: [ergonomics_loc.csv](../../../experiments/relation/bench/results/ergonomics_loc.csv),
[uc11_metrics.json](../../../experiments/relation/usecases/out/uc11_metrics.json),
[uc11_transcripts.md](../../../experiments/relation/usecases/out/uc11_transcripts.md).

| Variant | UC Total Lines | UC Code LOC | UC SML Tokens | UC Non-WS Chars | Boilerplate Hits | UC11 Lines / Decls | UC11 Total Keys (Setup + Query) | Score (/5) |
|---|---:|---:|---:|---:|---:|---|---:|---:|
| `V1` | 2181 | 1983 | 18847 | 59484 | 369 | 58 / 20 | **2957** (2032 + 963) | **2** |
| `V2` | 1243 | 1050 | 10723 | 35515 | 503 | 15 / 11 | **832** (303 + 533) | **4** |
| `V3` | 1197 | 1074 | 10089 | 33228 | 0 | 13 / 8 | **602** (142 + 465) | **5** |
| `V4` | 1843 | 1661 | 15340 | 48761 | 422 | 47 / 14 | **2719** (1718 + 1034) | **1** |
| `V5` | 1292 | 1162 | 13578 | 40727 | 60 | 25 / 9 | **1386** (973 + 429) | **3** |
| `V6` | 1271 | 1099 | 10020 | 33837 | 45 | 39 / 10 | **2241** (0 + 2270) | **4** |
| `V7` | 2006 | 1809 | 18027 | 58033 | 387 | 63 / 18 | **2977** (2043 + 810) | **2** |
| `V8` | 1298 | 1098 | 10943 | 36507 | 523 | 19 / 14 | **927** (191 + 741) | **4** |
| `V9` | 1835 | 1641 | 16708 | 54078 | 356 | 63 / 18 | **2977** (2043 + 810) | **2** |

*Note on boilerplate hits:* The token scanner counts witness/descriptor
constructions (`Col.*`, `OrdHash.*`, `spec`, `makeSpec`). `V2` (`503`) and `V8`
(`523`) have high hit counts solely from upfront `val cSalary = Col.real "salary"`
declarations, yet their overall `UC` code size (`1,050` / `1,098` LOC) and REPL
keystrokes (`832` / `927`) are half of `V1`/`V4`/`V7`/`V9` because column handles
are defined once and reused across pipelines without per-operator `combine` or
output `spec` records.

Key ergonomic findings (`FINDINGS.md` F2, F-M3-2, F-V3-2, F-M11-3, F-M12-3):
- **Exploratory REPL gap (`UC11`):** `V3` (`602` keystrokes), `V2` (`832`), and
  `V8` (`927`) let analysts load dirty CSVs and run `describe`, `select`,
  `groupBy`, and `orderBy` in `13`--`19` lines with Unicode `TableFmt`
  auto-display. By contrast, `V1` (`2,957`), `V4` (`2,719`), `V7` (`2,977`),
  and `V9` (`2,977`) require explicit record `type` declarations, `Col.*`
  extractors, `parseRow` converters, per-step `aggSpec`/`cleanSpec` definitions,
  and 0-arg `datatype` wrappers around parameterized `'r rel` values so
  `Compiler.addPrettyPrinter` can match a ground `TCon` (`F-V4-3`, `uc11_metrics.json`).
- **Dynamic `pivot` and unknown CSVs (`UC4`):** `V2`, `V3`, `V5`, and `V8`
  materialize runtime-named pivot columns directly. Static-record variants
  (`V1`, `V4`, `V6`, `V7`, `V9`) cannot invent record fields at runtime and must
  either fix the pivoted column set statically or emit nested map/list values.
- **`V6` REPL ceremony (`2,241` keystrokes):** Although `V6` has `0` upfront
  setup declarations for inline relation literals and only `1,099` UC code LOC
  (`10,020` tokens), importing external CSV strings into `TRelation` requires
  explicit typed record-list construction, and contextual binary set keywords
  (`union`/`difference`/`intersect`) require `op` when used as curried values
  (`F-V6-2`).
- **SML '97 lexical/fixity cliffs (`V2`, `V3`, `V8`):** In SML '97, `div` and
  `op` are reserved words (`aggOp` / `divReal` used instead), `and~` does not lex
  as a single symbol (`&&~` / `andb` used instead), and `infix` fixity cannot be
  exported across signatures or `.build` `exports` (`F-M3-2`, `F-V3-2`).

---

### Dimension 2: Static Safety, Expressiveness & Algebraic Cleanliness

Sources: [uc09_matrix.md](../../../experiments/relation/usecases/out/uc09_matrix.md),
[parity_summary.md](../../../experiments/relation/usecases/out/parity_summary.md),
`experiments/relation/verify/out/qc_laws*.log`.

#### `UC9` 10-Case Negative Safety Matrix (`CT (1)` = compile-time, `RE (0)` = runtime exception, `SILENT (0)` = silent wrong result)

| Case | Deliberate Bug | `V1` | `V2` | `V3` | `V4` | `V5` | `V6` | `V7` | `V8` | `V9` |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `C1` | Misspelled column in `select` | CT (1) | RE (0) | RE (0) | CT (1) | CT (1) | CT (1) | CT (1) | RE (0) | CT (1) |
| `C2` | Misspelled column in `project` | CT (1) | RE (0) | RE (0) | CT (1) | RE (0) | CT (1) | CT (1) | RE (0) | CT (1) |
| `C3` | Type mismatch `int` vs `real` in predicate | CT (1) | CT (1) | SILENT (0) | CT (1) | CT (1) | CT (1) | CT (1) | CT (1) | CT (1) |
| `C4` | Incompatible `equijoin` column types | CT (1) | RE (0) | SILENT (0) | CT (1) | SILENT (0) | CT (1) | CT (1) | RE (0) | CT (1) |
| `C5` | Duplicate column in `extend` | CT (1) | RE (0) | SILENT (0) | CT (1) | RE (0) | CT (1) | CT (1) | SILENT (0) | CT (1) |
| `C6` | Duplicate label in `product` | CT (1) | RE (0) | SILENT (0) | CT (1) | RE (0) | CT (1) | CT (1) | SILENT (0) | CT (1) |
| `C7` | Incompatible schemas in `union` | CT (1) | RE (0) | SILENT (0) | CT (1) | CT (1) | CT (1) | CT (1) | RE (0) | CT (1) |
| `C8` | Non-comparable payload used as key | CT (1) | CT (1) | CT (1) | CT (1) | RE (0) | CT (1) | CT (1) | CT (1) | CT (1) |
| `C9` | `project` dropping key without implied FD | SILENT (0) | SILENT (0) | SILENT (0) | SILENT (0) | SILENT (0) | CT (1) | RE (0) | SILENT (0) | RE (0) |
| `C10` | Accessing projected-away column downstream | CT (1) | RE (0) | RE (0) | CT (1) | RE (0) | CT (1) | CT (1) | RE (0) | CT (1) |
| **Score** | **Compile-time catches (/10)** | **9/10** | **2/10** | **1/10** | **9/10** | **3/10** | **10/10** | **9/10** | **2/10** | **9/10** |

#### Expressiveness, Darwen `FdSet` & Algebraic Cleanliness Summary

| Variant | `UC9` Breakdown (`CT / RE / SILENT`) | Darwen `FdSet` Propagation | `UC8` Custom ADTs (`Rational`, `RealInf`, `Term`) | Missing-Data Model | Semantics & Cleanliness | Score (/5) |
|---|---|---|---|---|---|---:|
| `V1` | `9 / 0 / 1` | Explicit keysets + `FdSet` metadata | Yes (parametric `'r`) | 2-valued `'a option` | Strict 2-tier set + `ordered` | **4** |
| `V2` | `2 / 7 / 1` | Full Darwen `FdSet` on every op | Yes (`Col.custom` `VecExn`) | Bitmaps: 2v + 3v (`eq3`/`and3`) | Strict 2-tier set + `ordered` | **3** |
| `V3` | `1 / 3 / 6` | None | **No (skipped `uc08_domains`)** | Bitmaps: 2v + 3v (`eq3`/`and3`) | Ordered-bag DataFrame (weakened set laws) | **1** |
| `V4` | `9 / 0 / 1` | Explicit keysets + `FdSet` metadata | Yes (parametric `'r`) | 2-valued `'a option` | Semiring `K`-relations (`Bool`/`Nat`/`Z`/`Why`/`Tropical`) | **4** |
| `V5` | `3 / 5 / 2` | None | Yes (via `V5.cell` `CCustom`) | 2-valued `CNull` | Unordered set tries + Datalog | **2** |
| `V6` | `10 / 0 / 0` | **Compile-time** Darwen `FdSet` in `TRelation` | Yes (`order type` + synthesized dicts) | 2-valued `'a option` | Strict 2-tier + signature FD entailment | **5** |
| `V7` | `9 / 1 / 0` | Runtime `FdSet` + `InvalidKeySpec` on `C9` | Yes (`order type` + `_ordHash`) | 2-valued `'a option` | Strict 2-tier over `KPolyRec` | **4** |
| `V8` | `2 / 5 / 3` | Full Darwen `FdSet` on every op | Yes (`Col.custom` `VecExn`) | Bitmaps: 2v + 3v (`eq3`/`and3`) | 2-tier + `Oltp` + `Wcoj` + `Ivm` + `Record` | **3** |
| `V9` | `9 / 1 / 0` | Runtime `FdSet` + `InvalidKeySpec` on `C9` | Yes (`order type` + `_ordHash`) | 2-valued `'a option` | 2-tier + `Oltp` + `Wcoj` + `Ivm` + `Plan` | **4** |

Critical safety observations from [uc09_matrix.md](../../../experiments/relation/usecases/out/uc09_matrix.md):
- **`V6` (`10/10`) vs `V7`/`V9` (`9/10` + `C9` RE) vs `V1`/`V4` (`9/10` + `C9` SILENT):**
  Only `V6` embeds `FdSet` inside the type system (`project drops all candidate keys of relation`), catching `C9` statically. `V7` and `V9` keep `FdSet` at runtime, catching `C9` via `InvalidKeySpec`.
- **`V8` vs `V2` on `C5`/`C6`/`C9`:** `V2` catches `7/10` dynamically (`SchemaError`
  on duplicate `extend` `C5` and overlapping `product` `C6`, `TypeMismatch` on
  `C4`), leaving only `C9` silent. In `V8`, `extend` behaved like `withCol`
  (silent overwrite on `C5`), `crossJoin` auto-suffixed `"id"` to `"id_r"`
  (silent on `C6`), and `project` did not guard candidate-key loss (`C9`),
  turning `2` runtime-caught checks into `3` silent behaviors. Fixing `C5`,
  `C6`, and `C9` in production `lib/relation` is a straightforward pure-SML
  check.
- **`V3` silent bug rate (`6/10` SILENT):** Dynamic string names and unverified
  binary expressions let `C3` (`int` vs `real` literal coercion/mismatch),
  `C4`, `C5`, `C6`, `C7`, and `C9` execute silently (`rows=0` or `cols=4` with
  duplicated names), confirming why closed untyped DataFrames are unsafe
  without typed `'a Col.t` witnesses.

---

### Dimension 3: Runtime Performance & Memory Footprint

Sources: [bench_summary.md](../../../experiments/relation/bench/results/bench_summary.md),
[b1_b12_timings.csv](../../../experiments/relation/bench/results/b1_b12_timings.csv),
[b1_b12_counts.csv](../../../experiments/relation/bench/results/b1_b12_counts.csv),
[b3_index_ablation.csv](../../../experiments/relation/bench/results/b3_index_ablation.csv),
[heap16_report.md](../../../experiments/relation/verify/out/heap16_report.md).

All timings are medians of 5 runs after 1 warmup under `bin/rune -O2` on
`bin/runevm` (tier-2 JIT), paired with deterministic `bin/runevm --count`.

#### Aggregate Ratios vs `V1` & Headline `B1`--`B11` Numbers (Allocations in `MiB` = `bytes / 1048576`)

| Metric / Benchmark | `V1` | `V2` | `V3` | `V4` | `V5` | `V6` | `V7` | `V8` | `V9` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Completed / 24** | 18/24 | 18/24 | 17/24 | 19/24 | 20/24 | 17/24 | 2/24 | **24/24** | **24/24** |
| **Geomean Speedup vs `V1`** | 1.00x | 1.67x | 5.38x | 2.64x | 1.10x | 2.92x | 0.01x | **4.38x** | **9.28x** |
| **Geomean Instr Ratio** | 1.00x | 1.36x | 4.42x | 1.39x | 0.91x | 2.25x | 0.00x | **3.28x** | **8.20x** |
| **Geomean Alloc Ratio** | 1.00x | 2.52x | 4.39x | 0.64x | 0.80x | 1.03x | 0.00x | **4.34x** | **7.15x** |
| `B1_list` 500k (ms / MiB) | 5402.45 / 948.4 | 4462.54 / 275.9 | 521.87 / 91.7 | 3657.61 / 9618.4 | 2588.68 / 766.1 | 2090.68 / 1305.1 | TIMEOUT | 1691.83 / 249.4 | **151.93 / 43.1** |
| `B1_csv` 500k (ms / MiB) | TIMEOUT | TIMEOUT | 7548.85 / 2660.6 | TIMEOUT | TIMEOUT | 5438.56 / 2863.6 | TIMEOUT | 5734.36 / 1765.0 | **5402.48 / 1601.6** |
| `B2` 500k (ms / MiB) | 3490.90 / 943.7 | 251.06 / 129.4 | 409.22 / 157.1 | 212.19 / 382.2 | 2937.11 / 503.1 | 204.58 / 226.9 | TIMEOUT | 72.69 / 17.6 | **58.93 / 14.5** |
| `B3` 100k lookup (ms) | 75.87 | 371.13 | TIMEOUT | 84.70 | 731.23 | TIMEOUT | TIMEOUT | 420.54 | **62.93** |
| `B4` 100k range (ms) | 32.64 | 248.59 | TIMEOUT | **17.01** | 630.80 | 4196.24 | TIMEOUT | 153.72 | 19.06 |
| `B5_2way` 100k (ms / MiB) | 1074.86 / 199.1 | 1989.49 / 88.4 | 219.73 / 33.9 | 371.60 / 418.2 | 1146.47 / 394.4 | 965.90 / 482.9 | TIMEOUT | **43.37 / 22.5** | 200.50 / 47.2 |
| `B5_q5` sc=20 (ms / MiB) | 431.93 / 72.2 | 210.20 / 8.4 | 129.35 / 11.3 | 73.01 / 68.7 | 107.58 / 41.2 | 76.89 / 10.0 | TIMEOUT | 19.89 / 6.1 | **17.67 / 7.0** |
| `B6_low` 100k (ms / MiB) | 1924.15 / 460.5 | 110.61 / 25.7 | 118.97 / 18.8 | 561.12 / 182.0 | 1076.19 / 338.5 | 697.57 / 252.4 | TIMEOUT | **17.15 / 1.8** | 74.67 / 25.7 |
| `B6_high` 100k (ms / MiB) | 1968.58 / 444.8 | 242.43 / 30.0 | 296.21 / 24.0 | 343.27 / 199.0 | 585.78 / 140.4 | 479.03 / 232.7 | TIMEOUT | **22.61 / 4.8** | 64.76 / 29.7 |
| `B7` 50k cyclic (ms / MiB) | TIMEOUT | TIMEOUT | TIMEOUT | TIMEOUT | **197.88** / 122.5 | TIMEOUT | TIMEOUT | 302.81 / **50.8** | 206.72 / 122.5 |
| `B8` 100k window (ms / MiB) | TIMEOUT | 617.84 / 555.2 | 2100.18 / 255.8 | 1160.46 / 483.4 | TIMEOUT | 3628.71 / 1167.1 | TIMEOUT | **127.89 / 39.5** | 416.33 / 156.1 |
| `B9` 100k asof (ms / MiB) | 1380.50 / 205.4 | 2090.45 / 251.6 | 4074.52 / 387.5 | 673.49 / 182.6 | 1391.56 / 414.3 | TIMEOUT | TIMEOUT | 1946.01 / 168.9 | **321.93 / 52.9** |
| `B10` 50k IVM (ms / MiB) | TIMEOUT | TIMEOUT | TIMEOUT | 569.74 / 463.5 | TIMEOUT | TIMEOUT | TIMEOUT | 1750.33 / 241.7 | **380.18 / 222.0** |
| `B11` 50k OLTP (ms / MiB) | 67.25 / 9.5 | TIMEOUT | TIMEOUT | TIMEOUT | TIMEOUT | TIMEOUT | TIMEOUT | 53.98 / 11.1 | **51.28 / 11.2** |
| **Dim 3 Score (/5)** | **2** | **3** | **3** | **3** | **3** | **3** | **1** | **5** | **5** |

#### `B3` Index Policy Crossover Ablation (`N = 100k`, `b3_index_ablation.csv`)

| Variant / Policy | `K=1` Total (ms) | `K=100` Total (ms) | `K=10k` Build + Lookup = Total (ms) | `K=10k` Net Instrs / MiB |
|---|---:|---:|---:|---:|
| `V1 / EagerAvl` | 1544.35 | 1274.32 | 1412.03 + 50.71 = 1455.18 | 555.4M / 794.8 MiB |
| `V1 / EagerHash` | 1640.98 | 1617.10 | 1619.13 + 42.72 = 1661.85 | 344.6M / 338.3 MiB |
| `V1 / LazyMemo` | 789.81 | 1088.47 | 868.37 + 41.83 = 905.62 | 204.4M / 174.1 MiB |
| `V2 / LazyMemoCol` | 1154.02 | 802.90 | 533.04 + 174.21 = 689.05 | 129.3M / 53.2 MiB |
| `V5 / TrieRel` | 482.28 | 347.21 | 438.02 + 66.88 = 504.90 | 120.4M / 130.6 MiB |
| `V6 / selectIndexed` | 484.14 | 468.97 | 285.47 + 108.39 = 397.08 | 78.7M / 238.3 MiB |
| `V7 / EagerAvl,Hash,Lazy` | TIMEOUT | TIMEOUT | TIMEOUT | -- |
| `V8 / EagerAvl` | 231.66 | 186.39 | 194.74 + 74.94 = 283.46 | 78.5M / 63.0 MiB |
| `V8 / EagerHash` | 176.03 | 185.69 | 213.98 + 239.45 = 479.03 | 126.0M / 181.4 MiB |
| `V8 / LazyMemo` | 181.48 | 172.03 | 192.59 + 238.70 = 428.09 | 126.0M / 181.4 MiB |
| `V9 / EagerAvl` | 95.71 | 98.34 | 113.52 + 44.42 = 165.93 | 38.3M / 35.0 MiB |
| `V9 / EagerHash` | 48.72 | 29.16 | 40.31 + 15.71 = 56.93 | 11.0M / 14.9 MiB |
| `V9 / LazyMemo` | **34.22** | **24.66** | **47.10 + 9.78 = 56.01** | **11.0M / 14.9 MiB** |

#### `B12` Compiler Extension Compile Time & `-O0` vs `-O2` Inlining (`N = 1,000`)

| Variant | Compile Bench `-O0` (ms) | Compile Bench `-O2` (ms) | Compile UC `-O2` (ms) | Run `-O0` (ms) | Run `-O2` (ms) | `-O0`/`-O2` Time | `-O0`/`-O2` Instrs |
|---|---:|---:|---:|---:|---:|---:|---:|
| `V1` | 8011.6 | 10636.9 | 18724.2 | 16.17 | 9.48 | 1.70x | 1.38x |
| `V2` | 12380.1 | 9732.4 | 17166.4 | 20.71 | 8.38 | 2.47x | 2.07x |
| `V6` | 11117.2 | 8589.9 | 16318.2 | 2.58 | 1.44 | 1.79x | 1.55x |
| `V7` | 8870.1 | 8368.4 | 15130.0 | 2043.91 | 1048.95 | 1.95x | 1.33x |
| `V8` | 16608.1 | 22377.8 | 24319.8 | 10.23 | 2.86 | **3.58x** | **2.18x** |
| `V9` | 13743.9 | 13058.8 | 24176.5 | 1.11 | 1.06 | 1.05x | 1.50x |

Key performance takeaways (`FINDINGS.md` F-M11-1, F-M11-2, F-M12-1, F-M12-2):
- **Why Phase 1 variants failed specific classes:** `V7` timed out for `N >= 10k` due to `O(N^2)` `fromList` folding `insert`; `V4` hit a `B11` `removeRaw` bug calling `differenceSupport` (`O(N log N)` per delete); `V6` and `V7` used linear bucket scans for `rangeLookup`/`asofJoin`; binary-join variants (`V1`--`V4`, `V6`, `V7`) materialized `2.78M`--`277.8M` intermediate 2-paths on `B7`; recomputing variants timed out on `B10`.
- **`V8` vs `V9` complementary sweet spots:** `V8` dominates bulk in-memory analytics (`B5_2way` `43.37 ms`, `B6_low` `17.15 ms`, `B6_high` `22.61 ms`, single-pass `B8` `127.89 ms`, `scale100k_inmem` `0.614s` / `26.73 MiB` alloc vs `V3` `0.816s` / `50.52 MiB` and `V2` `9.601s`), while `V9` dominates point/range probes (`B3` `62.93 ms`, `B4` `19.06 ms`), `B1_list` (`151.93 ms`), `B9` (`321.93 ms`), `B10` (`380.18 ms`), and `B11` (`51.28 ms`). `V8`'s `B3`/`B4` probe gap (`420.54 ms` / `153.72 ms`) is caused by allocating a 1-row `Col.fromList` + `takeFrame` slice per probe -- directly fixable in pure SML (`lookupInt`-style fast paths).
- **16 MiB Bounded-Heap Stress (`heap16_report.md`):** All `qc_laws*` (`27/27`, `6/6`, `6/6`, `5/5`) and `v1_tests`--`v9_tests` (`v1` `21/21`, `v2` `12/12`, `v3` `15/15`, `v4` `42/42`, `v5` `14/14`, `v6` `48/48`, `v7` `53/53`, `v8` `10/10` in `39.796s`, `v9` `52/52` in `58.640s` at `11.66 MiB` live / `16.00 MiB` semispace) passed under `--heap-limit 16777216`. Under `scale100k_sqlite`, **only `V3` (`7.512s`, `6.99 MiB` live / `5.60 MiB` max live), `V8` (`9.677s`, `3.87 MiB` live / `3.00 MiB` max live), and `V9` (`8.781s`, `2.76 MiB` live / `3.01 MiB` max live)** passed; all 6 eager variants (`V1`, `V2`, `V4`, `V5`, `V6`, `V7`) exhausted the 16 MiB heap (`rc=2` in `Sqlite.withDb` or `rc=1` for `V4` at `16.00 MiB` live / `16,779,808` bytes vs `16,777,216`-byte semispace limit).

---

### Dimension 4: Implementation Complexity & Compiler Maintenance Surface

Sources: [ergonomics_loc.csv](../../../experiments/relation/bench/results/ergonomics_loc.csv),
[FINDINGS.md](../../../experiments/relation/FINDINGS.md),
[v6_relext/FINDINGS_DRAFT.md](../../../experiments/relation/v6_relext/FINDINGS_DRAFT.md),
[v7_recext/FINDINGS_DRAFT.md](../../../experiments/relation/v7_recext/FINDINGS_DRAFT.md),
`lib/compiler/driver/unitbasis.sml`, `lib/compiler/core/translate.sml`.

| Variant | Engine Files | Engine Code LOC | Engine Tokens | Compiler Files Touched | Compiler LOC Delta | Codec Version Impact | Known ICEs / Lint / Host Portability Notes | Score (/5) |
|---|---:|---:|---:|---:|---:|---|---|---:|
| `V1` | 4 | 2877 | 24406 | 0 | 0 | None | Clean SML '97; `real` requires explicit `OrdHash` | **5** |
| `V2` | 4 | 5430 | 48731 | 0 | 0 | None | Clean SML '97; `AllNull` sentinel for empty `SCustom` | **4** |
| `V3` | 7 | 6069 | 54591 | 0 | 0 | None | Clean SML '97; closed universe excludes `UC8` ADTs | **4** |
| `V4` | 4 | 3110 | 25235 | 0 | 0 | None | Clean SML '97; functor/REPL printer constraint | **5** |
| `V5` | 5 | 4589 | 37570 | 0 | 0 | None | Clean SML '97; `V5.cell` blocks polymorphic `=` | **4** |
| `V6` | 2 | 1178 | 9974 | **34** | **750** | `UnitBasis` v26 (now v28) | `fdset.sml` (468 LOC) in elab; `LowLint` `ConTag` & `LambdaLint` single-binder rules for `LetRec` dicts; contextual keyword parsing | **1** |
| `V7` | 2 | 1676 | 16786 | **30** | **358** | `UnitBasis` v28 | `COpGetSet` ICE on `lib/opentype/opentype.sml:4:11`; `LetRec`/`LambdaLint` constraints on recursive evidence closures; no `.sig` quantification | **2** |
| `V8` | 11 | **12442** | 114967 | 0 | 0 | None | Zero compiler cost; 11-file prototype drives `B12` `-O2` compile (`22.4s`), needs modular split for `lib/relation` | **3** |
| `V9` | 8 | 7623 | 70394 | **30** | **358** | `UnitBasis` v28 | Same compiler/ICE/signature surface as `V7` | **2** |

Details on compiler edge cases discovered during `M7`/`M8`/`M11`:
1. **`V6` (`--experimental-relations`):** Synthesizing `{compare, hash}`
   dictionaries inside `Translate` required switching on both operands'
   `ConTag`s inside recursive `LetRec` arms to satisfy `LowLint`'s
   tag-before-`Decon` safety invariant, and `Let`-sharing tuple component
   dictionaries to satisfy `LambdaLint`'s single-binder rule (`F-V6-1`,
   `v6_relext/FINDINGS_DRAFT.md`). In `parseInfExp`, binary set keywords
   (`union`, `difference`, `intersect`) broke `lib/unicode/security.sml` until
   constrained to require an immediately preceding `Atom _`.
2. **`V7`/`V9` (`--experimental-records`):** Loading `lib/opentype` under
   `--experimental-records` triggers an internal compiler error (`bug (sp, "non-record in COpGetSet evidence")` at `lib/compiler/core/translate.sml:812`, surfaced at `lib/opentype/opentype.sml:4:11`, recorded in `uc11_metrics.json`), forcing `UC11` `V7`/`V9` sessions to omit `lib/plot`/`lib/font`/`lib/opentype`. Furthermore, recursive `LetRec` bindings carrying `KPolyRec` / `_ordHash` evidence wrappers (`Fn (evP, ...)` in `translate.sml:1454, 1501`) interact tightly with `LambdaLint`'s `isFn` and `fixedAt` polymorphism rules (`lambdalint.sml:66-139`), and `KPolyRec` / `_ordHash` constraints cannot be written in standard SML `.sig` files (`F-V7-2`).

---

### Dimension 5: Compatibility & Portability

Sources: [relation-design.md](relation-design.md) (`D2`), [docs/language.md](../../language.md),
[cacheflags.sml](../../../tests/runner/cacheflags.sml),
[uc11_transcripts.md](../../../experiments/relation/usecases/out/uc11_transcripts.md).

| Variant | Pure SML '97 Conformance | Zero `_prim` | Default-Off Flag Invariance | REPL / `serve` / Unit-Compile | 7-Host Portability Note | Score (/5) |
|---|---|---|---|---|---|---:|
| `V1`--`V5`, `V8` | **100% pure SML '97** | **Yes** | N/A (0 compiler flags) | Seamless (1-line wrapper for `V1`/`V3` `ReplShow`; native `addPrettyPrinter` on `V2`/`V4`/`V5`/`V8`) | Standard Basis only (`PackRealBig`, `RealVector`, `Word8Vector`, `lib/*`) | **5** (`V3`: **4** due to `UC8` skip & `ReplShow`) |
| `V6` | Non-standard syntax (`TRelation`, contextual keywords) | Yes | Verified (`make boot`, `cacheflags.sml`, `err.rel_disabled.sml`) | Requires `--experimental-relations` + explicit `rel_rt.sml` in batch compiles | Ties callers to Rune-only extension | **2** |
| `V7`, `V9` | Non-standard ops (`KPolyRec`, `#lab` poly, `with`/`where`/`\`/`++`, `_ordHash`) | Yes | Verified (`make boot`, `cacheflags.sml`, `err.rec_disabled.sml`) | Requires `--experimental-records`; `lib/opentype` hits `COpGetSet` ICE | Ties callers to Rune-only extension; `.sig` opacity | **2** |

---

### Dimension 6: Database-Backed / Query-Pushdown Portability (`UC12b`)

Sources: [uc12b_summary.md](../../../experiments/relation/usecases/out/uc12b_summary.md),
[heap16_report.md](../../../experiments/relation/verify/out/heap16_report.md).

`UC12b` wraps an on-disk 100,000-row `facts` + 500-row `dims` `lib/sqlite`
database behind each variant's **unmodified API** and counts actual rows read
across the SQLite cursor boundary (`SqliteBridge.step_counter`) for:
1. `uc12b_pushdown`: pure SQL-expressible `SELECT`/`WHERE`/`INNER JOIN`/`GROUP BY`/`ORDER BY`/`LIMIT 10`.
2. `uc12b_hybrid`: same pipeline with an additional local SML UDF (`tag = "A" orelse round(amount) mod 3 = 0`).

| Variant | `uc12b_pushdown` Fetched / Total | `uc12b_hybrid` Fetched / Total | SQL Operators Pushed Down | `scale100k_sqlite` (`--heap-limit 16777216`) | Score (/5) |
|---|---:|---:|---|---|---:|
| `V1`, `V2`, `V4`, `V5`, `V6`, `V7` | `100,500 / 100,500` (**100.00%**) | `100,500 / 100,500` (**100.00%**) | None (eager full-table materialization) | **FAIL** (`rc=2` SQLite heap limit or `rc=1` for `V4` at `16.00 MiB` live) | **1** |
| `V3` (`V3Opt` + `SqliteScan`) | **`10 / 100,000` (0.01%)** | `79,107 / 100,000` (79.11%) | Pushdown: `WHERE`, `JOIN`, `GROUP BY`, `ORDER BY`, `LIMIT`. Hybrid: `WHERE` only (local hash join) | **PASS** (`7.512s`, `6.99 MiB` live / `5.60 MiB` max live) | **4** |
| **`V8` (`V8Opt` + `SqliteScan`)** | **`10 / 100,000` (0.01%)** | **`19,874 / 100,000` (19.87%)** | Pushdown: full SQL. Hybrid: **`INNER JOIN` + `WHERE` pushed** (~4x fewer rows than `V3`!) | **PASS** (`9.677s`, **`3.87 MiB` live** / `3.00 MiB` max live) | **5** |
| **`V9` (`V9Plan`)** | **`10 / 100,500` (0.01%)** | **`19,874 / 100,500` (19.78%)** | Pushdown: full SQL. Hybrid: **`INNER JOIN` + `WHERE` pushed** | **PASS** (`8.781s`, `fetched=20`, **`2.76 MiB` live** / `3.01 MiB` max live) | **5** |

This experiment settles the closure-vs-AST question decisively: opaque host
closures (`fn r => ...` in `V1`, `V4`, `V6`, `V7`) cannot be inspected for SQL
pushdown, forcing `10,000x` more rows across the database boundary (`100,500` vs
`10`) and causing immediate OOM on 100k tables under a 16 MiB heap. Reified
typed expressions (`V8.Expr` + `V8.Plan`) allow `V8` to push pure SQL subtrees
(including `INNER JOIN` + `WHERE` ahead of local SML `Expr.map` UDF residuals)
while keeping `V8.t` completely backend-agnostic.

---

## 3. Cross-Variant Correctness & Parity Synthesis

Across all nine variants (`V1`--`V9`), correctness was verified from four
independent angles:

1. **Canonical Table Parity (`32 / 32` tables, `0` failures -- [parity_summary.md](../../../experiments/relation/usecases/out/parity_summary.md)):**
   - `31` canonical tables achieved **100% exact parity** across all participating
     variants (`9/9` on `30` tables; `8/9` on `uc08_domains` where `V3`'s closed
     column universe intentionally skips custom SML ADTs).
   - `1` table (`uc10_fd`) achieved **100% `(checkName, passed)` parity** (`6/6`
     checks `passed = true` across `V1`--`V9`), differing only in variant-specific
     free-form `detail` diagnostic strings.
   - Live in-process execution (`UcV1`--`UcV5`, `UcV8`) matched saved JSON
     snapshots `100%` (`0` mismatches).
2. **QuickCheck Algebraic Laws (`44 / 44` property suites passed -- `qc_laws*.log`):**
   - `qc_laws.log` (`27/27`): `V1`--`V5` and `V8` set/RA laws (union commutativity/associativity/idempotence/identity, difference/intersection identities, selection pushdown, projection composition, division bound `(R / S) x S <= R`), `V3` bag multiplicity & optimizer equivalence (`collect (optimize p) == collectUnoptimized p`) + dead-column `scanTracked` pruning, `V4` DBSP Z-set delta homomorphisms & semiring laws, `V5` `Lftj.wcoj == binary equijoin` & semi-naive == naive Datalog, `V8` `Wcoj`/`Ivm`/`Oltp`/SQLite pushdown equivalence.
   - `qc_laws_v6.log` (`6/6`): `V6` RA laws, compile-time Darwen FD propagation across `project`, and `RelRt.realDict` IEEE `totalOrder`.
   - `qc_laws_v7.log` (`6/6`): `V7` `_ordHash` IEEE `totalOrder`, extensible record laws (`#lab`, `with`, `where`, `\`, `++`), and `V7Rel` RA laws.
   - `qc_laws_v9.log` (`5/5`): `V9Rel` bulk equivalence with `V7Rel`, `EagerHash`/`EagerAvl` OLTP snapshot isolation, `V9Wcoj`, `V9Ivm`, and `V9Plan` optimizer/SQLite equivalence.
3. **Differential Oracle Verification (`225 / 225` passed, `0` failed -- [diff_oracle_report.md](../../../experiments/relation/verify/out/diff_oracle_report.md)):**
   - Verified `25` canonical workloads per variant (`25 x 9 = 225`) against
     host **Python 3.12.3** (`sqlite3` `3.45.1`, `numpy` `1.26.4`, `scipy` `1.11.4`)
     with `relTol = 1e-09`, `absTol = 1e-12`.
   - `maxRelErr` = **`4.399e-12`** for `V1`--`V7` and `V9`, and **`1.041e-10`**
     for `V8` (all well within tolerance). Only schema metadata note: `V5/uc04_explode`
     reports `"cell"` for exploded `"tag"` column while row data matches `100%`.
4. **16 MiB Bounded-Heap Resilience (`--heap-limit 16777216`, [heap16_report.md](../../../experiments/relation/verify/out/heap16_report.md)):**
   - All QuickCheck (`27/27`, `6/6`, `6/6`, `5/5`) and variant unit/property
     suites (`v1_tests`--`v9_tests`, including `v8_tests` `10/10` in `39.796s`
     and `v9_tests` `52/52` in `58.640s` at `11.66 MiB` live / `16.00 MiB`
     semispace) passed under `16 MiB`.
   - On `scale100k_sqlite`, only the SQL-pushdown variants (`V3`, `V8`, `V9`)
     passed (`3.87 MiB` live on `V8`, `2.76 MiB` live on `V9`, `6.99 MiB` live on
     `V3`), proving pushdown is essential for bounded-memory database interop.

---

## 4. Compiler Extension Verdicts (`--experimental-relations` & `--experimental-records`)

### 4.1 Verdict on `--experimental-relations` (`V6`): **Defer (Do Not Promote; Candidate to Drop)**

- **What it won:** `V6` achieved **`10/10`** on `UC9` (the only variant catching
  `C9` key-dropping projections at compile time), strong static Darwen `FdSet`
  propagation across module signatures (`SigMatch` entailment), concise domain
  syntax (`1,099` UC LOC, `10,020` tokens, `45` boilerplate hits), and solid
  flat-record throughput (`2.92x` geomean on `17/24` completed benchmarks).
- **Why not promote:**
  1. **Highest compiler maintenance cost (`34` files, `750` LOC delta):**
     Embeds `fdset.sml` (`468` LOC), `TRelation`, contextual parser keywords
     (requiring careful `Atom` guard in `parseInfExp` to avoid breaking
     standard SML code like `x :: intersect (...)`), `UnitBasis` codec support,
     and `LowLint`/`LambdaLint`-sensitive recursive `{compare, hash}` synthesis.
  2. **Zero SQL pushdown (`0/100k`) & poor specialized scalability:** Because
     `select`/`extend`/`groupby` compile host SML expressions directly, `V6`
     pulled all `100,500` rows on `UC12b`, failed 16 MiB `scale100k_sqlite`,
     timed out on `B3`, `B7`, `B9`, `B10`, and `B11`, and took `4,196.24 ms` on
     `B4` linear `rangeLookup`.
  3. **Language ergonomics friction:** Contextual relational keywords are not
     first-class values, batch compiles require preloading `rel_rt.sml`, and
     dynamic `pivot` / unknown-schema CSVs do not fit static `TRelation` types.
- **Recommendation:** **Defer** from SML '97 promotion; keep strictly behind
  `--experimental-relations` during exploratory cleanup or **Drop** if no
  separate typed-SQL DSL roadmap adopts `TRelation`.

### 4.2 Verdict on `--experimental-records` (`V7` & `V9`): **Defer (Keep Flag-Gated / Do Not Promote for `lib/relation`)**

- **What it won:** General-purpose Ohori `KPolyRec` + `_ordHash` + evidence
  passing (`30` compiler files, `358` LOC delta) keeps relations a first-class
  library, achieves **`9/10`** `UC9` static safety (`C1`--`C8`, `C10` at compile
  time + `C9` at runtime), eliminates manual `OrdHash.*` composition (`#id _ordHash`),
  inlines evidence cleanly under `-O2` (`1.75x`--`2.21x` instrs, `3.25x`--`4.82x`
  bytes in `V7`), and when backed by `V9`'s flat-vector/HAMT/WCOJ/DBSP/Plan
  runtime achieves **`24/24`** benchmark completion and the highest overall
  geomean (**`9.28x`** vs `V1`, `10/100,500` SQL pushdown, `2.76 MiB` live heap).
- **Why not promote for `lib/relation`:**
  1. **Interactive & schema-ceremony regression vs `V8`:** Even with `#lab`,
     `++`, `\`, and `_ordHash`, `V9` required **`2,977` REPL keystrokes**
     (`3.21x` `V8`'s `927`) and **`1,641` UC code LOC / `16,708` tokens / `356`
     boilerplate hits** (`V8`: `1,098` LOC / `10,943` tokens), because every
     schema-changing query still needs `V9Rel.makeSpec`, `Col.*` extractors,
     `parseRow` wrappers, and explicit `order type` declarations for ADTs.
  2. **Unresolved compiler edge cases:** `lib/opentype` hits a **`COpGetSet` ICE**
     (`"non-record in COpGetSet evidence"`, `translate.sml:812` at
     `opentype.sml:4:11`) under `--experimental-records`, and `LetRec` evidence
     wrapping (`translate.sml:1454, 1501`) plus recursive `_ordHash` `LetRec`
     synthesis (`translate.sml:757`) sit on fragile `LambdaLint` `isFn`/`fixedAt`
     invariants (`lambdalint.sml:66-139`).
  3. **SML signature boundary limitation:** `KPolyRec` and `_ordHash`
     constraints cannot be quantified in standard `.sig` signatures or functors,
     forcing concrete/monomorphic wrappers across sealed library interfaces
     (`F-V7-2`, `F-M12-3`).
- **Recommendation:** **Defer** (keep flag-gated behind `--experimental-records`;
  do **not** make `--experimental-records` a prerequisite for production
  `lib/relation`). Its general record features remain valuable to revisit in a
  dedicated language-ergonomics track after fixing `COpGetSet` and designing
  signature syntax for qualified constraints.

---

## 5. Production Recommendation & Architectural Seed for `docs/plans/lib/relation.md`

The Phase 2 synthesis proves that **100% pure Standard ML '97 (`V8`)** delivers
`24/24` benchmark completeness, `4.38x` geomean speedup, top-tier analytical
throughput (`B5_2way` `43.37 ms`, `B6_low` `17.15 ms`, `B8` `127.89 ms`),
`10/100k` + `19,874/100k` SQLite query pushdown, `3.87 MiB` 100k SQLite live heap,
`927`-keystroke REPL usability, `32/32` parity including `UC8` custom ADTs, and
**zero compiler risk**.

### 5.1 Recommended Modular Architecture (`lib/relation/`, seeded from `V8`)

Grounded directly in `experiments/relation/v8_hybrid/` (`v8_rel_sig.sml`,
`v8_sources.txt`):

| Sub-Structure / File Seed | Responsibility & Representation | Empirical Evidence from `V8` |
|---|---|---|
| **`Rel.Col`** (`v8_col.sml`) | Open generative `'a col` witnesses; negative canonical `prismId` (`~1..~6`) for unboxed `int vector`, `Int64.int vector`, `RealVector.vector`, packed `Word8Vector` bools/bitmaps, dict-encoded `string`, Rata Die `CivilDate`; positive generative `VecExn` + `AllNull` sentinel for `Col.custom` ADTs | Eliminates `V2`'s `9x` `equijoin` penalty via specialized `KInt`/`KReal`/`KString`/`KDate` inner kernels (`B5_2way` `45.9x` faster than `V2`), while keeping full `UC8` ADT support |
| **`Rel.Expr` & `Rel.Agg`** (`v8_expr.sml`) | Typed reified `'a expr` AST + `Expr.Ops` (`+~`, `>~`, `&&~`, `||~`, `!~`), both 2-valued (`eq`, `eqMissing`) and 3-valued Kleene (`eq3`, `and3`, `or3`), `Expr.map` / `map2` SML UDF escapes, and compiled single-lookup column evaluators | Catches `C3` & `C8` at compile time (`UC9`); feeds `ConstEq`/`AttrEq` hints to `FdSet` and splits SQL-pushable predicates from `Expr.map` residuals |
| **`Rel.Plan` & `Rel.Opt`** (`v8_plan.sml`, `v8_opt.sml`, `v8_exec.sml`) | Lazy logical/physical planner (`Scan`, `SqliteScan`, `Filter`, `Project`, `WithCols`, `Join`, `GroupBy`, `Sort`, `Limit`, `Distinct`) with projection pruning, predicate/join SQLite pushdown, filter fusion, and `explain` | `10 / 100,000` (`0.01%`) fetched on `uc12b_pushdown`; `19,874 / 100,000` (`19.87%`) on `uc12b_hybrid` via SQL `INNER JOIN` + `WHERE` pushdown; `scale100k_sqlite` passes in `9.677s` / `3.87 MiB` live |
| **`Rel` + `Rel.Order` + `Rel.Win` + `FdSet`** (`v8_rel.sml`, `fd_set.sml`) | Two-tier unordered set (`t`, `D6` `KeyConflict` / `NaNKey` / `realTotal` / `upsert`) + explicit `ordered` tier (`orderBy`, fused single-pass `window`, binary-search `asofJoin`) + Darwen `FdSet` propagation + lazy memoized hash/AVL indexes | Single-pass `V8.window` beats `V3` by `16.4x` on `B8` (`127.89 ms` vs `2,100.18 ms`); `FdSet` passes all `UC10` BCNF/key-synthesis checks |
| **`Rel.Oltp`** (`v8_oltp.sml`) | Persistent 16-way HAMT + AVL overlay for snapshot-isolated point `lookup`/`insert`/`upsert`/`delete` and $O(\log n + k)$ `rangeLookup` | `B11` 50k OLTP burst in **`53.98 ms`** (`1.25x` vs `V1`, `9.2M` instrs / `11.1 MiB`) |
| **`Rel.Wcoj`** (`v8_wcoj.sml`) | CSR-flat sorted `IntTrie` / `Trie` with Veldhuizen Leapfrog Triejoin (`wcoj`, `wcojRel`) and semi-naive Datalog fixpoint | `B7` 50k cyclic triangle join in `302.81 ms` with **`50.8 MiB`** allocated (`2.4x` less memory than `V5`/`V9`) |
| **`Rel.Ivm`** (`v8_ivm.sml`) | `ZSemiring` DBSP incremental maintenance (`initJoin`/`stepJoin`, `groupSumDelta`, `groupSumRealDelta`) | `B10` 50k IVM stream in `1,750.33 ms` (vs `TIMEOUT >35s` for all recomputing engines) |
| **`Rel.Record`** (`V8.Record`) | Static record field descriptors (`fromRecords`, `toRecords`) for typed ingestion/export at SML module boundaries | Bridges pure SML record code into unboxed columnar execution without compiler extensions |

### 5.2 Open Gaps & Concrete Targets for Productionization (`docs/plans/lib/relation.md`)

1. **Tighten `V8`'s three `UC9` silent gaps (`C5`, `C6`, `C9`):**
   - Make `extend` raise `SchemaError` on duplicate column names (`C5`, matching
     `V2`), keeping overwrite explicit as `withCol` / `replaceCol`.
   - Make `product` raise `SchemaError` on overlapping column names (`C6`,
     matching `V2`), keeping suffix disambiguation explicit as `crossJoinWithSuffix`.
   - Enforce key-preservation on `project` (`C9`): when a relation carries
     declared candidate keys/FDs, raise `SchemaError` / `InvalidKeySpec` (like
     `V7Rel`/`V9Rel`) if a projection drops all candidate keys without an implied
     FD, providing an explicit `projectDroppingKeys` escape hatch for
     lossy/analytical projections.
2. **Eliminate per-probe allocation in `B3`, `B4`, and `B9`:**
   - Replace `V8`'s per-probe 1-row `Col.fromList` + `takeFrame` slice
     allocation in `lookup`/`rangeLookup` with zero-box scalar probe fast paths
     (target: bring `B3` from `420.54 ms` down to `<80 ms` and `B4` from
     `153.72 ms` down to `<35 ms`, matching `V9`).
   - Specialize `asofJoin` binary search and tolerance checks on unboxed
     `RealVector`/`int vector` keys without `compareCross` / `extend` boxing
     (target: bring `B9` from `1,946.01 ms` down to `<450 ms`).
3. **Decompose `12,442` LOC into demand-loaded `library.build` blocks:**
   - Split `Col`/`Expr`/`Plan`/`Opt`/`Exec`/`Rel` core from optional `Oltp`,
     `Wcoj`, `Ivm`, `Csv`/`Json`/`Sqlite`, and `Repl` printer modules following
     Rune's `library.build` on-demand rules (`docs/build.md`), cutting `B12`
     compile times (`22.4s` `-O2` for the monolithic prototype) for scripts that
     only import core DataFrame operations, and auto-registering `TableFmt`
     printers via `lib/relation/repl.sml`.
4. **Keep `Ivm` (`ZRel`) columnar or fast-indexed:**
   - Evaluate whether `Rel.Ivm` stays record/row-polymorphic (`'a OrdHash.t`
     Z-sets, `1,750 ms` on `B10`) or adds specialized integer/columnar key
     buckets (`~380 ms` on `V9`) during `lib/relation` milestone planning.

# Roadmap: Pure-SML '97 Relational Algebra, Columnar DataFrames, Relational-OLAP, Plug-In SQL Pushdown & Specialized Execution Engines (`lib/csv`, `lib/relation`)

The exploratory design-space study ([relation-design.md](relation-design.md),
[relation-evaluation.md](relation-evaluation.md)) implemented, parity-tested,
QuickCheck-verified, oracle-checked, and benchmarked nine competing relational
and DataFrame architectures across pure SML '97 (`V1`–`V5`, Phase 2 hybrid
`V8`) and two opt-in compiler extensions (`V6` `--experimental-relations`,
`V7`/`V9` `--experimental-records`). That study established a decisive empirical
result: **`V8` — a 100% pure Standard ML '97 hybrid architecture — ranked #1
(`25/30` across all six evaluation dimensions)**, finishing all `24/24`
benchmarks (`4.38x` geomean vs. `V1`), beating closed columnar DataFrames on
analytical joins/groups/windows (`B2`, `B5_2way`, `B5_q5`, `B6`, `B8`),
preserving full open SML '97 ADT extensibility (`Rational.t`, `RealInf.t`,
`CivilDate.t`, `Term.t`, user `datatype`s), pushing SQL queries down to
`10 / 100,000` rows inside a 16 MiB bounded heap, delivering `927`-keystroke
interactive REPL ergonomics, and incurring **zero compiler or codec cost**.

Building cleanly on Rune's sealed pure-SML foundations (`lib/collections`,
`lib/pretty`, `lib/random`, `lib/digest`, `lib/json`, `lib/calendar`,
`lib/math`, `lib/rational`, `lib/sqlite`) — while keeping `lib/compiler/`,
`lib/basis`, `lib/plot`, `experiments/relation/`, the deferred
`--experimental-*` compiler flags, the compiler build plans (`rune.plan`,
`runedoc.plan`, `runeopt.plan`, `runeisa.plan`), and
[libhosts.sml](../../../tests/runner/libhosts.sml) **completely untouched** —
this roadmap specifies **two strictly acyclic, zero-graphics, zero-`_prim`,
Rune-only pure-SML '97 production libraries**:

1. **`lib/csv` (`Area: Text`):** A standalone, reusable strict RFC 4180 CSV/TSV
   parser, writer, streaming row fold, single-pass zero-copy `Substring` column
   scanner (`>= 2x` faster 500k-row ingest than `V8`'s `5.7s`), explicit DoS
   limits (`maxRows`, `maxFields`, `maxCellBytes`), and automatic multi-pass
   schema inference.
2. **`lib/relation` (`Area: Databases`):** A demand-loaded, cleanly factored
   production realization of the winning `V8` architecture across **14 sealed
   peer structures and 2 functors**:
   - **Canonical Ordering, Functional Dependencies & Extensible Unboxed Columns (`OrdHash`, `FdSet`, `RelCol`):**
     IEEE-754 `totalOrder` (`-0.0 = +0.0`, canonical `NaN > +inf`, plus opt-in
     strict `NaNKey`), full Armstrong/Beeri–Bernstein/Lucchesi–Osborn/Darwen
     (1998) `FdSet` algebraic propagation, and generative `'a RelCol.col`
     witnesses combining zero-box fast paths (`int vector`, `Int64.int vector`,
     Rune's native VM unboxed `RealVector.vector`, packed `Word8Vector` bools
     and validity bitmaps, dictionary-encoded strings, Rata Die `CivilDate`
     `int vector`) with open `Col.custom` whole-vector `VecExn` storage (`AllNull`
     sentinel) and **zero raw `exn` leakage** in any public API.
   - **Reified Typed Expressions & Relational-OLAP Primitives (`RelExpr`):**
     Inspectable `'a RelExpr.t` AST supporting 2-valued and explicit 3-valued
     Kleene missing logic, host SML `map`/`map2` UDF escapes, `Ops` symbolic
     combinators, aggregates including SQL **`FILTER (WHERE ...)`** and
     **`GROUPING(...)` subtotal bitmasks**, sort/as-of directions, and fused
     single-pass windows (`rowNumber`, `rank`, `denseRank`, `ntile`,
     `percentRank`, `cumeDist`, `lag`, `lead`, `cumsum`, `rolling`,
     `rollingRange`).
   - **Pluggable External Backend Protocol & Optimizer (`RelPlan`, `RelSqlite`):**
     Decouples `RelPlan`/`RelOpt` from `lib/sqlite` via an abstract
     `RelPlan.backend_source` pushdown protocol (capability negotiation,
     same-backend join pushdown, hybrid SQL+UDF predicate splitting, streaming
     telemetry), adds **Agarwal-style single-pass lattice rollup** for
     `GROUPING SETS`/`ROLLUP`/`CUBE`, adds **Umbra-style automatic cyclic
     multi-way equi-join detection -> `WcojNode` rewrite** onto CSR Leapfrog
     Triejoin, and ships demand-loaded **`RelSqlite`** as the first built-in
     backend (`10 / 100,000` pushdown and `< 4 MiB` live heap under 16 MiB cap).
   - **Tightened Two-Tier Relational Engine & Hardened Kernels (`Rel`, `RelRecord`, `RelTableFn`):**
     Eliminates all three prototype `V8` silent safety gaps (`C5` duplicate
     `extend`, `C6` overlapping `product`, `C9` key-dropping `project` ->
     **`0/10` silent bugs**), replaces stringly-typed `pivot` with typed
     `pivot_agg`, adds closed relational-OLAP operators (`groupingSets`,
     `rollup`, `cube`) as the ROLAP substrate for a future `lib/cube`, adds
     zero-copy `Rel.row` and zero-box scalar probe fast paths (`B3 <80 ms`,
     `B4 <35 ms`), specializes unboxed `asofJoin` (`B9 <450 ms`), and ships
     `RelRecord` + optional functorized `RelTableFn` for compile-time row-type
     safety backed by columnar execution.
   - **Demand-Loaded Specialized Sub-Engines & Ecosystem Bridges (`RelOltp`, `RelWcoj`, `RelIvm`, `KRelFn`, `RelIo`, `RelFmt`, `RelRepl`):**
     Persistent 16-way HAMT+AVL `RelOltp` with opaque typed `RelOltp.row`
     (`B11 <60 ms`), CSR `RelWcoj` Leapfrog Triejoin + stratified semi-naive
     Datalog, `SEMIRING` (`Bool`/`Nat`/`Z`/`Tropical`/`Why`) + `KRelFn` +
     specialized integer-keyed `IntJoinSum` DBSP views (`B10 <500 ms`), CSV/JSON
     bridges (`RelIo`), `Pretty.doc` Unicode/ASCII tables (`RelFmt`), and
     automatic `Compiler.addPrettyPrinter` REPL hooks (`RelRepl` in `REPL_LIBS`).
   - **Explicit Non-Goals (with Clean Future-Roadmap Handoffs):**
     Full multidimensional OLAP and MDX (ragged/parent-child hierarchies, MDX
     parser/evaluator, `SOLVE_ORDER`/`SCOPE` cell formulas, semi-additive
     measures, multi-axis `CellSet`, Harinarayan–Rajaraman–Ullman MOLAP/HOLAP
     cuboids, drill-through, writeback) belong cleanly to a separate follow-up
     **`docs/plans/lib/cube.md` (`lib/cube`) roadmap** layered directly on
     `lib/relation` + `lib/calendar` + `lib/pretty` (`D1`). Archiving/removing
     `experiments/relation/` and deciding the fate of the deferred
     `--experimental-relations` / `--experimental-records` compiler flags belong
     to a separate cleanup PR (`D2`). Non-Rune SML host compilation (`MLton`,
     `SML/NJ`, `Poly/ML`, `MLKit`) is outside scope for both `lib/csv` and
     `lib/relation` (`D12`).

Written on 2026-12-14 in the `relation_design_roadmap` worktree on top of the
completed exploratory evaluation ([relation-evaluation.md](relation-evaluation.md)).
All twelve architectural decisions (`D1`–`D12`) were reviewed and approved
during the 2026-12-14 `/grill-me` design review, and **all 19 verbatim SML '97
signatures below (`CSV` plus 18 `lib/relation` signatures) were materialized
and verified cleanly against `RUNE_LINT=2 bin/rune --basis-check` (`OK`, 484
files) and `bin/runedoc --out` (`0` errors, `0` warnings, 70 generated pages)**.

What it rests on:

- **Empirical study artifacts.** [relation-design.md](relation-design.md),
  [relation-evaluation.md](relation-evaluation.md),
  [FINDINGS.md](../../../experiments/relation/FINDINGS.md),
  [v8_rel_sig.sml](../../../experiments/relation/v8_hybrid/v8_rel_sig.sml),
  [bench_summary.md](../../../experiments/relation/bench/results/bench_summary.md),
  [uc09_matrix.md](../../../experiments/relation/usecases/out/uc09_matrix.md),
  [uc12b_summary.md](../../../experiments/relation/usecases/out/uc12b_summary.md),
  and [heap16_report.md](../../../experiments/relation/verify/out/heap16_report.md).
- **The codebase.** Sealed interfaces and wiring across
  [mono_real.sml](../../../lib/basis/mono_real.sml),
  [collections/library.build](../../../lib/collections/library.build),
  [sqlite/library.build](../../../lib/sqlite/library.build),
  [plot/library.build](../../../lib/plot/library.build),
  [calendar_series_sig.sml](../../../lib/calendar/calendar_series_sig.sml),
  [real_inf_repl.sml](../../../lib/realinf/real_inf_repl.sml),
  [Makefile](../../../Makefile), [AGENTS.md](../../../AGENTS.md),
  [tools.sml](../../../tests/runner/tools.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), and
  [external-main.sml](../../../tests/runner/external-main.sml).
- **Literature & standards.** Codd (1970, 1972); Armstrong (1974); Lucchesi &
  Osborn (1978); Beeri & Bernstein (1979); Maier (1983); Darwen (1998, FD
  propagation); Gray et al. (ICDE 1996 / DMKD 1997, *Data Cube*); Agarwal et al.
  (VLDB 1996, *On the Computation of Multidimensional Aggregates*); Harinarayan,
  Rajaraman & Ullman (SIGMOD 1996, greedy cuboid selection); Pedersen & Jensen
  (IEEE Computer 2001, OLAP); Microsoft MDX / XMLA specifications; Green,
  Karvounarakis & Tannen (PODS 2007, $K$-relations); Budiu et al. (VLDB 2023,
  DBSP Z-sets); Ngo, Porat, Ré & Rudra (PODS 2012, WCOJ); Veldhuizen (ICDT 2014,
  Leapfrog Triejoin); Freitag et al. (VLDB 2020, Umbra automatic cyclic WCOJ);
  Boncz, Zukowski & Nes (CIDR 2005); Raasveldt & Mühleisen (SIGMOD 2019,
  DuckDB); IETF RFC 4180 (CSV); IEEE 754-2019 (`totalOrder`).
- **Live host reference oracles.** Rune's sealed `lib/sqlite` PLUS host
  **Python 3.12.3** (`csv`, `sqlite3` `3.45.1`, `numpy` `1.26.4`, `scipy` `1.11.4`).

---

## OLAP / MDX Architectural Analysis: `lib/relation` vs. Future `lib/cube`

A key open design question is whether full **OLAP and MDX (MultiDimensional
Expressions)** can be built directly on top of `lib/relation` or requires a
separate `lib/cube` library and roadmap.

### Verdict: **Both — Relational-OLAP Substrate in `lib/relation`, Full Multidimensional OLAP & MDX in a Separate `lib/cube` Roadmap**

Full OLAP/MDX **can** execute cleanly *on top of* `lib/relation` (using
`lib/relation` as its ROLAP/HOLAP query, pushdown, and incremental-refresh
engine), **and** full multidimensional OLAP/MDX **should** live in a dedicated
follow-up **`docs/plans/lib/cube.md` (`lib/cube`) roadmap** rather than inside
`lib/relation`.

| Concern | Flat Relational Algebra / DataFrames (`lib/relation`) | Multidimensional OLAP & MDX (`lib/cube`, layered on `lib/relation` + `lib/calendar`) |
|---|---|---|
| **Core Data Model** | Flat 2D relations `Rel.t` (unordered set of named typed columns) + explicit Tier-2 `Rel.ordered` | Star/snowflake **Cubes** with Dimensions, ragged/parent-child Hierarchies, Levels, Members, and $N$-dimensional `CellSet` tensors |
| **Aggregation Primitives** | `groupBy`, `groupingSets`, `rollup`, `cube` (Gray et al. 1996) with `GROUPING()` bitmask, aggregate `FILTER (WHERE ...)`, typed `pivot`/`melt` | Contextual multidimensional **Measures**: additive, **non-additive** (ratios, margins, distinct counts), and **semi-additive** (account balances: last-non-empty over Time, sum over Geography) |
| **Query Semantics** | Closed algebraic operators `Rel.t -> Rel.t` with Darwen `FdSet` propagation and SQL pushdown | **MDX query language** (`SELECT ... ON COLUMNS, ... ON ROWS FROM [Cube] WHERE (...)`): axis tuple sets (`CrossJoin`, `NonEmpty`, `Hierarchize`, `DrilldownLevel`, `TopCount`), hierarchical navigation (`.Parent`, `.Children`, `.Descendants`, `ParallelPeriod`, `YTD`/`QTD`) |
| **Formula Evaluation** | Row-wise pure column expressions `'a RelExpr.t` | Contextual tuple-coordinate cell formulas (`WITH MEMBER`, `SCOPE`, **`SOLVE_ORDER`** precedence, `VisualTotals`, dynamic recursion over neighboring cube cells) |
| **Storage & Pre-Aggregation** | Unboxed columnar vectors + lazy memoized indexes + `RelPlan.backend_source` pushdown + `RelIvm` DBSP deltas | **ROLAP** (compiles cell batches directly to `RelPlan` / `RelSqlite`), **MOLAP** (compressed sparse/dense cell blocks + **Harinarayan–Rajaraman–Ullman 1996** greedy cuboid lattice selection), **HOLAP** (intercepts `RelPlan.backend_source` with materialized cuboids + `RelIvm` incremental refresh), drill-through, and what-if writeback |

### Exact Clean Handoff Contracts Prepared Here for `lib/cube`

`lib/relation` intentionally ships **four zero-waste hooks** that make `lib/relation`
immediately stronger for DataFrame/SQL users AND give `lib/cube` a zero-duplication
execution foundation:

1. **Closed Relational-OLAP Operators (`Rel.groupingSets`, `Rel.rollup`, `Rel.cube` + `RelExpr.Agg.grouping` + `RelExpr.Agg.filter`):**
   Every ROLAP batch query in `lib/cube` compiles down to `Rel.equijoin` (star
   join) followed by `Rel.groupingSets` / `Rel.rollup` / `Rel.cube` with
   Agarwal single-pass lattice-rollup scan sharing and SQL `GROUPING()`
   bitmasks distinguishing subtotal NULLs from missing dimension keys.
2. **Pluggable Backend Interception (`RelPlan.backend_source`):**
   `lib/cube`'s HOLAP/MOLAP cuboid cache can implement `RelPlan.backend_source`
   directly, allowing `RelPlan.optimize` to push `Filter`/`Project`/`GroupBy`
   onto pre-aggregated cuboids OR fall through to `RelSqlite` seamlessly.
3. **Incremental Cube Refresh (`RelIvm`):**
   `lib/cube`'s materialized cuboids subscribe directly to `RelIvm`'s DBSP
   Z-set / `IntJoinSum` delta operators for $O(|\Delta|)$ incremental refreshes
   instead of full-cube rebuilds.
4. **Calendar & Pretty Interop (`RelCol.date` + `lib/calendar`, `RelFmt` + `lib/pretty`):**
   Unboxed Rata Die `CivilDate.t` columns connect directly to `lib/calendar`'s
   corporate `4-4-5` fiscal, ISO-week, and Gregorian `CalendarSystem.bucket`
   hierarchies (`YTD`/`QTD`/`ParallelPeriod`).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([relation.md](relation.md): `D1`–`D12`, OLAP/MDX boundary analysis, algorithmic & perf hardening specs, all 19 compiler- and `runedoc`-verified SML '97 signatures) | [relation-evaluation.md](relation-evaluation.md) | done 2026-12-14 |
| M1 | Standalone **`lib/csv`** (`Area: Text`, Rune-only): `library.build`, `README.md`, `csv_sig.sml`, `csv.sml` (strict RFC 4180, DoS limits, streaming `foldString`/`foldFile`, single-pass zero-copy `Substring` `scanSlices` for `>= 2x` `B1_csv` speedup, `inferSchema`) + `tests/lib/csv/` unit & property suite | M0 | pending |
| M2 | **`lib/relation` Foundations & All Sealed Headers**: `lib/relation/{library.build,README.md}`, all 18 verbatim `*_sig.sml` headers, **`OrdHash`** (IEEE `totalOrder`, `realStrict`), and **`FdSet`** (Armstrong closure, Beeri–Bernstein canonical cover, Lucchesi–Osborn keys, BCNF/3NF, Darwen propagation) | M1 | pending |
| M3 | **`RelCol` & `RelExpr`**: open generative `'a col` witnesses (unboxed `int`/`Int64`/`RealVector`/packed `Word8Vector`/dict-`string`/Rata Die `CivilDate` + `Col.custom` whole-vector `VecExn` + `AllNull` sentinel, zero public `exn`), reified `'a expr` AST (2v & 3v Kleene, `Ops`, `Agg` incl. `FILTER` & `GROUPING`, `Order`, `Win` incl. `ntile`/`percentRank`/`cumeDist`) | M2 | pending |
| M4 | **`RelPlan` & Optimizer (`RelOpt` + `RelExec` Core)**: pluggable `backend_source` protocol (capability negotiation, same-backend join pushdown, hybrid SQL/UDF splitting, telemetry), projection pruning, predicate pushdown, filter fusion, **Agarwal single-pass lattice rollup**, **Umbra-style automatic cyclic multi-way equi-join -> `WcojNode` rewrite**, and `explain`/`toDoc` | M3 | pending |
| M5 | **`Rel` Core, Relational-OLAP & Zero-Box Probes**: two-tier `Rel.t` + `Rel.ordered` + zero-copy `Rel.row`, closing `C5`/`C6`/`C9` to `0` silent bugs, `groupingSets`/`rollup`/`cube` + typed `pivot`/`melt`/`explode`/`describe`/`sample`, zero-box `lookupRow`/`lookupInt`/`rangeRows`/`rangeInt` (`B3 <80 ms`, `B4 <35 ms`), fused single-pass `window`, and unboxed specialized `asofJoin` (`B9 <450 ms`) | M4 | pending |
| M6 | **`RelRecord` & `RelTableFn`**: typed SML record ingest/export (`RelRecord`) + optional functorized static-schema typed-table facade (`REL_SCHEMA`, `REL_TABLE`, `RelTableFn`) backed by `Rel.t`'s columnar engine | M5 | pending |
| M7 | **`RelOltp`**: persistent 16-way HAMT + AVL snapshot-isolated OLTP engine with opaque zero-`exn` `RelOltp.row` (`get`/`getOpt`), $O(\log n)$ `lookup`/`insert`/`upsert`/`insertWith`/`delete`, $O(\log n + k)$ `rangeLookup`, `B11 <60 ms` at 50k rows | M5 | pending |
| M8 | **`RelWcoj`**: CSR-flat sorted `Trie` (`IntTrie` + generic `'v trie`), Veldhuizen Leapfrog Triejoin (`wcoj`, `wcojCount`, `wcojRel`), stratified semi-naive Datalog fixpoint + `transitiveClosure`, and automatic `RelPlan` `WcojNode` execution integration | M5 | pending |
| M9 | **`RelIvm` & `KRelFn`**: `SEMIRING` (`Bool`/`Nat`/`Z`/`Tropical`/`Why`), `KRelFn`, generic DBSP stateful operators (`initJoin`/`stepJoin`, `initGroupSum*`/`stepGroupSum*`, `initDistinct`/`stepDistinct`), plus specialized unboxed integer-keyed `IntJoinSum` views (`B10 <500 ms` at 50k rows) | M5 | pending |
| M10 | **`RelSqlite`**: demand-loaded `lib/sqlite` backend implementing `RelPlan.backend_source` with full SQL pushdown (`WHERE`/`INNER`/`LEFT JOIN`/`GROUP BY`/`HAVING`/`ORDER BY`/`LIMIT`/`DISTINCT`), hybrid SQL+UDF splitting (`10/100k` pushdown & `<20k/100k` hybrid), `scanTable`/`scanQuery`/`fromTable`/`toTable`/`lastSql`, passing 100k SQLite queries inside 16 MiB heap | M5 | pending |
| M11 | **`RelIo`, `RelFmt` & `RelRepl`**: `RelIo` (single-pass `lib/csv` slice ingest + `fromCsvInfer` + `lib/json`/NDJSON), `RelFmt` (`Pretty.doc` Unicode/ASCII tables with types & FD banners), and `RelRepl` (`Compiler.addPrettyPrinter` hooks for `Rel.t`/`Rel.ordered`/`RelOltp.t`, `REPL_LIBS` wiring, live `tests/repl/` transcript test) | M5, M7 | pending |
| M12 | **Unit, Property, Safety & Optimizer-Equivalence Suites**: `tests/lib/relation/{core,olap,oltp,wcoj,ivm,sqlite,props,safety}.sml` covering `0/10` silent bugs on `C1`–`C10`, Darwen `FdSet` QuickCheck laws, `collect (optimize p) == collectUnoptimized p` (incl. `WcojNode` & lattice `Cube`/`Rollup`), `RelOltp` snapshot isolation, and DBSP homomorphisms | M6, M7, M8, M9, M10, M11 | pending |
| M13 | **External Differential Oracle Runner (`bin/rune-external relconf`)**: `tests/runner/relconf.sml` wired into `external-main.sml` & `Makefile`, verifying `lib/csv` and `lib/relation` (joins, `GROUPING SETS`/`ROLLUP`/`CUBE`, windows, `asofJoin`, `RelSqlite` pushdown, stats, `RelIvm`) against live Python `csv`/`sqlite3` 3.45.1/`numpy` 1.26.4/`scipy` 1.11.4 and `lib/sqlite` | M12 | pending |
| M14 | **Performance Hardening Benchmarks & 16 MiB Bomb-Bound Proof**: `-O2 --count` suite (`tests/lib/relation/bench.sml`) verifying all production targets (`B3 <80 ms`, `B4 <35 ms`, `B9 <450 ms`, `B10 <500 ms`, `B1_csv >=2x` faster than `V8`, automatic cyclic `WcojNode` parity with `RelWcoj`, core compile time `<50%` of monolithic `V8`), plus `tests/runner/relation-bomb-bound.sml` (`relation/@bomb-bound` under `--heap-size 16777216 --heap-limit 16777216`) | M12 | pending |
| M15 | **Three Standalone `RuneOnly` Examples (`examples/relation/`)**: (1) `tpch_olap_and_sqlite_pushdown`, (2) `financial_asof_and_plot` (`lib/calendar` + `lib/math` + `lib/plot` SVG/PNG), (3) `streaming_ivm_and_graph_wcoj` (`RelIvm` + automatic cyclic `WcojNode` + Datalog), wired into `tests/runner/exampleprojects.sml` | M10, M11 | pending |
| M16 | **Full `runedoc` Docs, Repo Wiring & Final Sign-Off**: `docs/lib/csv/`, `docs/lib/relation/`, refreshed `docs/lib/README.md`, `Makefile`/`tools.sml`/`AGENTS.md` wiring (keeping `libhosts.sml`, `rune.plan`, `lib/compiler/` untouched), `make check-docs`, `--tier test-lib`, `test-repl`, `cross/@examples`, `scenarios/install/rbc`, and `## Outcome` | M13, M14, M15 | pending |

```mermaid
flowchart TD
  M0["M0: Verified Roadmap & 19 Sigs"]
  M1["M1: lib/csv (RFC 4180 + slice scan)"]
  M2["M2: lib/relation headers + OrdHash + FdSet"]
  M3["M3: RelCol + RelExpr (FILTER/GROUPING)"]
  M4["M4: RelPlan (Backend proto + Lattice + Cyclic WCOJ)"]
  M5["M5: Rel core + OLAP + zero-box probes + asofJoin"]
  M6["M6: RelRecord + RelTableFn"]
  M7["M7: RelOltp (HAMT+AVL, typed row)"]
  M8["M8: RelWcoj (CSR Trie + LFTJ + Datalog)"]
  M9["M9: RelIvm (Semirings + KRelFn + IntJoinSum)"]
  M10["M10: RelSqlite (SQL pushdown backend)"]
  M11["M11: RelIo + RelFmt + RelRepl"]
  M12["M12: Unit, QuickCheck, Safety & Opt-Eq Suites"]
  M13["M13: bin/rune-external relconf"]
  M14["M14: Bench Hardening & 16 MiB Bomb-Bound"]
  M15["M15: 3 RuneOnly Examples"]
  M16["M16: runedoc Docs, Wiring & Sign-Off"]

  M0 --> M1 --> M2 --> M3 --> M4 --> M5
  M5 --> M6
  M5 --> M7
  M5 --> M8
  M5 --> M9
  M5 --> M10
  M5 --> M11
  M7 --> M11
  M6 --> M12
  M7 --> M12
  M8 --> M12
  M9 --> M12
  M10 --> M12
  M11 --> M12
  M12 --> M13
  M12 --> M14
  M10 --> M15
  M11 --> M15
  M13 --> M16
  M14 --> M16
  M15 --> M16
```

Parallelism in the DAG:

- Once `M5` seals core `Rel`, five sub-engine and bridge milestones (**`M6` `RelRecord`/`RelTableFn`**, **`M7` `RelOltp`**, **`M8` `RelWcoj`**, **`M9` `RelIvm`**, and **`M10` `RelSqlite`**) are 100% mutually independent and execute in parallel (`M11` joins after `M5`/`M7`).
- Once `M12` verifies correctness and optimizer equivalence, **`M13` (`relconf`)**, **`M14` (`bench` + 16 MiB `relation/@bomb-bound`)**, and **`M15` (`examples/relation/*`)** run in parallel prior to `M16`.

---

## Architectural Decisions (`D1`–`D12`)

```mermaid
flowchart BT
  base["lib/collections, lib/pretty, lib/random, lib/digest, lib/calendar, lib/math, lib/rational (untouched)"]
  io_deps["lib/csv (new), lib/json, lib/sqlite (untouched)"]
  ord["OrdHash (ORD_HASH)"]
  fd["FdSet (FD_SET)"]
  col["RelCol (REL_COL)"]
  expr["RelExpr (REL_EXPR)"]
  plan["RelPlan (REL_PLAN)"]
  rel["Rel (REL)"]
  rec["RelRecord + RelTableFn"]
  oltp["RelOltp (REL_OLTP)"]
  wcoj["RelWcoj (REL_WCOJ)"]
  ivm["RelIvm + KRelFn"]
  sql["RelSqlite (REL_SQLITE)"]
  io["RelIo (REL_IO)"]
  fmt["RelFmt (REL_FMT)"]
  repl["RelRepl (REL_REPL)"]
  ex["examples/relation (3 RuneOnly apps + lib/plot)"]

  base --> ord
  base --> fd
  ord --> col
  col --> expr
  fd --> expr
  expr --> plan
  plan --> rel
  fd --> rel
  rel --> rec
  rel --> oltp
  rel --> wcoj
  wcoj -.-> plan
  rel --> ivm
  rel --> sql
  io_deps --> sql
  rel --> io
  io_deps --> io
  rel --> fmt
  oltp --> fmt
  fmt --> repl
  sql --> ex
  ivm --> ex
  wcoj --> ex
  io --> ex
```

### `D1` — Two-Layer OLAP/MDX Split (`lib/relation` ROLAP Substrate + Future `lib/cube` Roadmap)
`lib/relation` provides the closed relational-OLAP primitives (`groupingSets`,
`rollup`, `cube` with Agarwal lattice-rollup scan sharing, `RelExpr.Agg.grouping`
bitmasks, `RelExpr.Agg.filter`, typed `pivot`/`melt`) plus pluggable
`RelPlan.backend_source` and `RelIvm` hooks. Full multidimensional OLAP & MDX
(dimension/ragged hierarchies, member navigation, MDX parser/evaluator,
`SOLVE_ORDER`/`SCOPE`, semi-additive balances, multi-axis `CellSet`, and HRU
MOLAP/HOLAP cuboid lattices) belong to a dedicated follow-up `docs/plans/lib/cube.md`
roadmap layered cleanly atop `lib/relation` + `lib/calendar` + `lib/pretty`.

### `D2` — Strictly Additive Pure-Library Delivery (`0` Compiler Edits)
`docs/plans/lib/relation.md` adds ONLY `lib/csv`, `lib/relation`, their tests,
`relconf`, `relation/@bomb-bound`, `examples/relation/`, and `docs/lib/{csv,relation}/`.
It makes **zero edits** to `lib/compiler/`, `lib/basis/`, `lib/plot/`,
`rune.plan`, or `tests/runner/libhosts.sml`. Archiving/removing
`experiments/relation/` and deciding whether to retire the deferred
`--experimental-relations` and `--experimental-records` compiler flags are
handled cleanly in a separate follow-up PR.

### `D3` — Standalone `lib/csv` + Demand-Loaded Peer Structures in `lib/relation`
To eliminate prototype `V8`'s `22.4s` monolithic `-O2` compile time while giving
Rune a reusable CSV codec:
- **`lib/csv` (`Area: Text`)** is a standalone library with minimal dependencies
  (`requires collections end`) exporting `CSV` / `Csv`.
- **`lib/relation` (`Area: Databases`, strictly zero-graphics)** places all 14
  peer structures and 2 functors in `annotate "demand"` blocks. Because
  `RelPlan` uses the abstract `backend_source` protocol (`D5`), core scripts
  using `RelCol`/`RelExpr`/`RelPlan`/`Rel` never load `lib/sqlite`, `lib/csv`,
  `lib/json`, `RelOltp`, `RelWcoj`, or `RelIvm`.

### `D4` — Zero Silent Safety Gaps (`C5`/`C6`/`C9`), Zero Public `exn`, Typed `pivot` & Optional `RelTableFn`
Closing every safety and API hygiene finding from [relation-evaluation.md](relation-evaluation.md):
- `Rel.extend` raises `SchemaError` on duplicate column names (`C5`), keeping
  overwrite explicit via `Rel.withCol`.
- `Rel.product` raises `SchemaError` on overlapping column names (`C6`), keeping
  suffix disambiguation explicit via `Rel.crossJoinWithSuffix`.
- `Rel.project` / `projectNames` / `dropCols` raise `SchemaError` if a relation
  carried declared candidate keys/FDs and the projection drops all candidate
  keys without an implied surviving key (`C9`), keeping analytical lossy
  projections explicit via `Rel.projectDroppingKeys` (keyless CSV/SQLite scans
  project freely).
- `Rel.pivot` uses typed `datatype pivot_agg` instead of raw strings.
- `RelCol` and `RelOltp` never expose raw `exn` in public signatures (`RelOltp.row`
  + `RelOltp.get`/`getOpt`; `Rel.row` + `Rel.rowGet`/`rowGetOpt`).
- `RelRecord` + optional functor `RelTableFn (S : REL_SCHEMA) :> REL_TABLE`
  provide compile-time row safety backed directly by `Rel.t` for schemas where
  static record typing is desired.

### `D5` — Pluggable External Database & Storage Backend Protocol (`RelPlan.backend_source` + `RelSqlite`)
Replaces prototype `V8`'s hardcoded `SqliteScan` with an abstract
`RelPlan.backend_source` protocol supporting capability negotiation,
same-backend join pushdown (`backendId` match), hybrid predicate splitting
(`sqlPred &&~ Expr.map smlUdf`), and `exec_telemetry`. `RelSqlite` is shipped as
the first demand-loaded backend implementation, keeping `RelPlan`/`RelOpt`
completely decoupled from `lib/sqlite` and opening the door to future
PostgreSQL, Parquet, streaming CSV, or `lib/cube` MOLAP cuboid backends with
zero optimizer edits.

### `D6` — Unboxed VM Representation, Open Extensible `Col.custom`, Two-Tier Semantics & `realTotal`
Preserves `V8`'s empirically validated representation:
- Canonical negative `prismId` (`~1 .. ~8`) for unboxed `int vector`,
  `Int64.int vector`, native VM `RealVector.vector`, bit-packed `Word8Vector`
  booleans and validity bitmaps, dictionary-encoded `string` (`StringIntern`),
  Rata Die `int vector` `CivilDate.t`, `DateTime.instant`, and `Rational.t`;
- Generative positive `prismId` whole-vector `VecExn` + `AllNull` sentinel for
  `RelCol.custom` (arbitrary user SML '97 ADTs, including non-`eqtype` types
  like `RealInf.t` and `Term.t`, with zero per-element `exn` boxing);
- Strict two-tier unordered `Rel.t` (set semantics, `KeyConflict`, `OrdHash.realTotal`
  `-0.0 = +0.0` / canonical `NaN > +inf`, plus opt-in `rejectNaN`) and explicit
  Tier-2 `Rel.ordered`;
- Both 2-valued (`eq`, `eqMissing`) and explicit 3-valued Kleene (`eq3`, `and3`,
  `or3`) expression ops.

### `D7` — Hard Performance Targets Closing `V8`'s `B3`, `B4`, `B9`, `B10`, and `B1_csv` Gaps
Mandatory pure-SML optimizations verified in `M14` (`tests/lib/relation/bench.sml`):
1. **Zero-box scalar probe fast paths (`B3 <80 ms`, `B4 <35 ms` at 100k rows):**
   Replace per-probe 1-row `Col.fromList` + `takeFrame` slicing with specialized
   unboxed hash/sorted-index lookups (`lookupInt`, `lookupReal`, `lookupString`,
   `lookupDate`, `lookupRow`, `rangeRows`, `rangeInt`) returning lightweight
   zero-copy `Rel.row` handles.
2. **Unboxed `asofJoin` (`B9 <450 ms` at 100k x 200k rows):** Specialize
   binary search and numeric/date tolerance checks directly over `int vector`,
   `Int64.int vector`, `RealVector.vector`, and Rata Die `CivilDate` vectors
   without `compareCross` or per-row boxing.
3. **Unboxed integer-keyed DBSP fast views (`B10 <500 ms` at 50k rows):** Ship
   hash-bucketed `RelIvm.initIntJoinSum` / `stepIntJoinSum` alongside generic
   `SEMIRING` / `KRelFn` / polymorphic `zrel`.
4. **Single-pass `Substring` `lib/csv` scanning (`B1_csv >= 2x` faster than `V8`'s `5.7s` at 500k rows):**
   Scan unquoted cells directly from `Substring.substring` byte slices straight
   into unboxed `int`/`RealArray`/`Word8Array` builders without allocating
   intermediate per-cell strings.

### `D8` — Automatic Cyclic Multi-Way Join -> `WcojNode` Physical Plan Rewrite
In addition to explicit `RelWcoj.wcojRel` and stratified semi-naive `Datalog`,
`RelPlan.optimize` implements an Umbra-inspired (Freitag et al. VLDB 2020)
**cyclic equi-join hypergraph detector** (`autoCyclicWcoj = true` by default):
when a tree of consecutive inner `EquiJoin` nodes forms a cyclic hypergraph over
$\ge 3$ relations sharing join variables (e.g., $E(x,y) \bowtie E(y,z) \bowtie E(z,x)$),
`RelOpt` collapses the cycle into a single physical `WcojNode` executed via
CSR-flat `IntTrie` / generic `Trie` Leapfrog Triejoin — delivering AGM-optimal
sub-quadratic execution automatically for ordinary `Rel.equijoin` pipelines!

### `D9` — Agarwal Single-Pass Lattice Rollup for `GROUPING SETS`, `ROLLUP`, and `CUBE`
Rather than running $2^d$ independent base-table scans for `Rel.cube` or $k+1$
scans for `Rel.rollup`, `RelPlan` plans an acyclic **cuboid rollup DAG** (Agarwal
et al. VLDB 1996): algebraic/decomposable aggregates (`count`, `sum`, `mean` via
`(sum, count)`, `min`, `max`) compute the finest cuboid once and roll up coarser
parent cuboids directly from finer aggregate results, falling back to base-table
grouping only for holistic aggregates (`median`, `quantile`, `countDistinct`,
custom `fold`), with `maxCubeDims = 12` (4,096 cuboids max) preventing DoS blowup.

### `D10` — Strict DoS Resource Budgets & 16 MiB Bounded-Heap Resilience
Every external-input parser, optimizer pass, and specialized engine enforces
explicit configurable bounds proved inside `--heap-size 16777216 --heap-limit 16777216`
by `tests/runner/relation-bomb-bound.sml` (`relation/@bomb-bound`):
- `Csv.options`: `maxRows`, `maxFields`, `maxCellBytes` (rejects quoted-field
  bombs, million-column headers, and runaway CSVs cleanly with `CsvError`),
- `FdSet.maxExactProjectAttrs = 24` (sound single/pair-closure fallback above 24
  columns, preventing exponential FD-projection blowup),
- `Rel.cube`: `maxCubeDims = 12`, `RelPlan`: `maxPlanDepth = 512`, `maxExprDepth = 512`,
- `RelWcoj.evalSemiNaive`: explicit `maxIters` cap,
- `RelSqlite` 100k-row pushed-down query verified passing at `< 5 MiB` live heap
  inside the 16 MiB hard limit.

### `D11` — Automatic `rune-repl` Table Pretty-Printing (`RelRepl`) & Zero-Graphics Examples
Following `D5` of [realinf.md](realinf.md), `lib/relation/rel_repl.sml`
(`annotate "demand"`) registers `Compiler.addPrettyPrinter` hooks for `Rel.t`,
`Rel.ordered`, and `RelOltp.t` reading display-only refs (`RelRepl.maxRows`,
`maxCols`, `maxCellWidth`, `ascii`, `showTypes`, `showFds`). Both `csv` and
`relation` are added to `REPL_LIBS` in [Makefile](../../../Makefile) and
[tools.sml](../../../tests/runner/tools.sml), so `rune-repl --library relation`
and `:load relation` render Unicode box-drawing tables automatically with zero
manual printer setup. Visual plotting belongs strictly in `examples/relation/`
(via `lib/plot` + `lib/calendar` + `lib/math`).

### `D12` — Rune-Only Policy (`lib/csv` & `lib/relation`), `relconf` Oracle & Three Examples
Both `lib/csv` and `lib/relation` (and `examples/relation/*`) are Rune-only:
built, documented, and tested exclusively on Rune (`make test-lib`), with
`tests/runner/libhosts.sml` and `make check-cross` completely untouched.
Differential accuracy is verified via `bin/rune-external relconf` against live
host **Python 3.12.3** (`csv`, `sqlite3` `3.45.1`, `numpy` `1.26.4`,
`scipy` `1.11.4`) and Rune's `lib/sqlite`.

---

## Algorithmic & Performance Hardening Specifications

### 1. Single-Pass Zero-Copy CSV Scanner (`lib/csv`)
`Csv.scanSlices` walks the input `string` once using `Substring.substring`
cursor bounds `(start, len)`. Unquoted cells incur **zero string allocation**:
`RelIo.fromCsvString` parses integer, `Int64`, `real`, `bool`, and ISO
`YYYY-MM-DD` cells directly from the byte slice into growable unboxed
`Array`/`RealArray`/`Word8Array` buffers (falling back to unescaped string copy
only when a cell contains escaped `""` quotes). Multi-pass `inferSchema` widens
`TInt -> TInt64 -> TReal -> TString` and `TDate`/`TBool -> TString` across up
to `sampleRows` rows while flagging `nullable = true` on any `#missingTokens` hit.

### 2. Zero-Box Scalar Probe & Ordered Range Indexes (`B3 <80 ms`, `B4 <35 ms`)
Each materialized `Rel.t` carries an immutable-semantics `index_cache ref`
storing lazily built, type-specialized index entries:
- `HashInt of int list IntTable.table` (or flat open-addressing CSR `(keys, head, next)` array for zero-list allocation!),
- `HashReal of int list` keyed by canonical `PackRealBig` IEEE `totalOrder` bits,
- `HashStr of int list StringTable.table` (or dictionary-code direct array `int list array` when column is `DictStr` — $O(1)$ array lookup!),
- `OrdInt of {keys : int vector, rowIds : int vector}` / `OrdReal` / `OrdDate`:
  sorted flat parallel vectors queried via binary search (`lowerBound` /
  `upperBound`) in $O(\log n + k)$ with zero tree-node pointer chasing!
`Rel.lookupRow`, `lookupRows`, `lookupInt`, `rangeRows`, and `rangeInt` wrap
matched row indices directly into lightweight `Rel.row = (RelCol.col_data vector * int)`
handles — zero column slicing and zero `Col.fromList` per probe!

### 3. Unboxed Binary-Search `asofJoin` (`B9 <450 ms`)
When `on` has `KInt`, `KInt64`, `KReal`, or `KDate`, `Rel.asofJoin` partitions
indices by `by` keys using specialized hash buckets, then runs tight unboxed
binary search directly on `int vector` / `RealVector.vector` (comparing raw
values without `compareCross` or option boxing) with inline tolerance check,
collecting matched `(leftIdx, rightIdxOpt)` index pairs in one array and
gathering output columns in a single vectorized pass.

### 4. Agarwal Single-Pass Lattice Rollup (`groupingSets`, `rollup`, `cube`)
Given grouping sets $\mathcal{G} = \{G_1, \dots, G_m\}$:
1. Validate $|\bigcup G_i| \le \text{maxCubeDims}$ for `cube` (default `12`).
2. Classify all aggregates in `aggs`: if every aggregate is algebraically
   decomposable (`count` -> sum of counts, `sum` -> sum of sums, `mean` ->
   `(sum, count)` pair, `min` -> min of mins, `max` -> max of maxes, plus
   `FILTER` applied at base level), build a covering Hasse DAG over $\mathcal{G}$
   where each $G_i$ selects the smallest already-computed superset $G_j \supset G_i$
   (preferring prefix-order matches so sorted/hash buckets roll up cleanly!).
3. Compute base cuboids (maximal sets in $\mathcal{G}$) from the input relation
   and derive every non-maximal cuboid by rolling up its parent cuboid; attach
   exact `GROUPING(c_1, \dots, c_k)` integer bitmasks (`bit j = 1` iff $c_j \notin G_i$)
   and `NULL` validity bits for rolled-up columns before vertical `concat`.

### 5. Umbra-Style Automatic Cyclic Multi-Way Join -> `WcojNode` Rewrite
During `RelPlan.optimize` (when `#autoCyclicWcoj cfg = true`):
1. Flatten maximal connected trees of inner `EquiJoin` nodes into a hypergraph
   $H = (V, E)$ where vertices $V$ are equivalence classes of equated columns
   and hyperedges $E$ are input subplans.
2. Test acyclicity via **GYO (Graham–Yu–Özsoyoğlu) ear removal** in
   $O(|V| \cdot |E|)$ time.
3. If the reduced core $H'$ is non-empty (cyclic, e.g., triangles, 4-cliques,
   diamonds) and $|E'| \ge 3$ with totally ordered join keys, rewrite the cyclic
   core into a single physical `WcojNode {vars, atoms, residual}` choosing a
   min-degree variable ordering `vars`, executed directly by CSR-flat
   `IntTrie` / generic `Trie` Leapfrog Triejoin (`RelWcoj`), while retaining
   ordinary hash joins for acyclic star/snowflake subtrees!

### 6. Unboxed Integer-Keyed DBSP Views (`RelIvm.IntJoinSum`, `B10 <500 ms`)
Alongside the general `SEMIRING` / `KRelFn` / polymorphic `'a zrel` DBSP engine,
`RelIvm` provides `int_join_sum_view` maintaining mutable-internal/snapshot-safe
hash-bucketed integer maps (`IntTable` or compact open-addressing arrays for
left/right join buckets + per-group `(count, sum)` accumulators) implementing
$\Delta(R \bowtie S) = \Delta R \bowtie S + R \bowtie \Delta S + \Delta R \bowtie \Delta S$
directly on unboxed `int` keys and `real` values, updating only touched groups
and pruning a group bucket iff both `count = 0` and `|sum| = 0.0`.

---

## Verbatim Public Signatures (Compiler- and `runedoc`-Verified)

Every signature below was materialized verbatim and verified cleanly with
`RUNE_LINT=2 bin/rune --basis-check` (`OK`) and `bin/runedoc --out` (`0` errors,
`0` warnings).

### `lib/csv` — `csv_sig.sml` (`CSV`)

```sml
(* Strict RFC 4180 CSV and TSV parser, serializer, streaming row fold,
   zero-copy byte-slice column scanner, and automatic column-type inference.

   Area: Text *)
signature CSV =
sig
  (* ---- Types & Exceptions ---- *)

  (* Inferred primitive column type for schema-free CSV ingestion. *)
  datatype inferred_type =
      TInt       (* 63-bit immediate integer (`int`). *)
    | TInt64     (* 64-bit signed integer (`Int64.int`). *)
    | TReal      (* IEEE-754 binary64 floating-point (`real`). *)
    | TBool      (* Boolean (`true`/`false`, `1`/`0`). *)
    | TDate      (* ISO-8601 civil date (`YYYY-MM-DD`). *)
    | TString    (* UTF-8 or raw byte string fallback. *)

  (* Inferred column descriptor produced by `inferSchema`. *)
  type inferred_col = {
    name : string,        (* Column header name or synthetic `col_N`. *)
    colType : inferred_type, (* Widest non-null type seen across sampled rows. *)
    nullable : bool       (* `true` if any sampled cell matched a missing sentinel. *)
  }

  (* Configurable RFC 4180 parser and DoS-limit options. *)
  type options = {
    delim : char,               (* Field separator, e.g. `#","` or `#"\t"`. *)
    quote : char,               (* Field quote character, typically `#"\""`. *)
    hasHeader : bool,           (* `true` when the first non-empty record is a header. *)
    trimWhitespace : bool,      (* Trim leading/trailing ASCII whitespace outside quotes. *)
    missingTokens : string list, (* Tokens recognized as missing during inference/typed scan. *)
    maxRows : int,              (* Maximum data rows allowed before raising `CsvError`. *)
    maxFields : int,            (* Maximum fields per row allowed before raising `CsvError`. *)
    maxCellBytes : int          (* Maximum byte length of a single cell. *)
  }

  (* Parsed table consisting of optional header names and data rows. *)
  type table = {
    headers : string vector,    (* Column headers (empty vector when `hasHeader = false`). *)
    rows : string vector vector (* Rectangular or ragged row payload. *)
  }

  (* Raised on malformed quoting, truncated escape, or DoS limit violations. *)
  exception CsvError of string

  (* ---- Default Options ---- *)

  (* Standard RFC 4180 comma-separated options with headers enabled and bounded limits. *)
  val defaultOptions : options

  (* Tab-separated (`#"\t"`) options with headers enabled and bounded limits. *)
  val tsvOptions : options

  (* ---- Parsing & Streaming ---- *)

  (* `parseString opts text` parses all CSV records in `text` under `opts`.

     Raises: `CsvError` on malformed input or if row, field, or cell limits are exceeded. *)
  val parseString : options -> string -> table

  (* `parseFile opts path` reads and parses the CSV file at `path` under `opts`.

     Raises: `CsvError` on malformed input or limit violations; `IO.Io` if `path` cannot be read. *)
  val parseFile : options -> string -> table

  (* `foldString opts f init text` streams records from `text` without materializing all rows, passing `(headers, rowIdx, fields, acc)` to `f`.

     Raises: `CsvError` on malformed input or limit violations. *)
  val foldString : options -> (string vector * int * string vector * 'a -> 'a) -> 'a -> string -> 'a

  (* `foldFile opts f init path` streams records directly from the file at `path`, passing `(headers, rowIdx, fields, acc)` to `f`.

     Raises: `CsvError` on malformed input or limit violations; `IO.Io` on file errors. *)
  val foldFile : options -> (string vector * int * string vector * 'a -> 'a) -> 'a -> string -> 'a

  (* `scanSlices opts f init text` performs single-pass zero-copy `Substring.substring` scanning over `text` for high-throughput typed column ingest.

     Raises: `CsvError` on malformed input or limit violations. *)
  val scanSlices : options -> (int * Substring.substring vector * 'a -> 'a) -> 'a -> string -> 'a

  (* ---- Schema Inference & Serialization ---- *)

  (* `inferSchema {options, sampleRows} text` inspects up to `sampleRows` rows of `text` and infers column names, widest primitive types, and nullability.

     Raises: `CsvError` on malformed input or if `sampleRows < 0`. *)
  val inferSchema : {options : options, sampleRows : int} -> string -> inferred_col list

  (* `isMissing opts s` is `true` iff `s` matches one of `#missingTokens opts`. *)
  val isMissing : options -> string -> bool

  (* `toString opts tbl` serializes `tbl` as RFC 4180 CSV text using `#delim opts`, `#quote opts`, and `#hasHeader opts`. *)
  val toString : options -> table -> string

  (* `toFile opts path tbl` writes `tbl` as RFC 4180 CSV text to `path`.

     Raises: `IO.Io` if `path` cannot be written. *)
  val toFile : options -> string -> table -> unit
end
```

### `lib/relation` — `ord_hash_sig.sml` (`ORD_HASH`)

```sml
(* Canonical total ordering, deterministic 64-bit mixing hashes, and
   string formatting witnesses for relational keys, indexes, and sorts.

   Area: Databases *)
signature ORD_HASH =
sig
  (* ---- Witness Type & Exceptions ---- *)

  (* Total ordering, congruent hash, and display witness for values of type `'a`. *)
  type 'a t = {
    compare : 'a * 'a -> order, (* Total strict weak order congruent with `hash`. *)
    hash : 'a -> word,          (* Deterministic hash satisfying `compare (x, y) = EQUAL => hash x = hash y`. *)
    show : 'a -> string         (* Human-readable formatting used in diagnostics and tables. *)
  }

  (* Raised by `realStrict` when comparing or hashing an IEEE-754 `NaN` key. *)
  exception NaNKey

  (* ---- Equality & Built-In Witnesses ---- *)

  (* `equal w (x, y)` is `true` iff `#compare w (x, y) = EQUAL`. *)
  val equal : 'a t -> 'a * 'a -> bool

  (* Witness for `unit`. *)
  val unit : unit t

  (* Witness for `bool` (`false < true`). *)
  val bool : bool t

  (* Witness for 63-bit immediate `int`. *)
  val int : int t

  (* Witness for 64-bit signed `Int64.int`. *)
  val int64 : Int64.int t

  (* Witness for 63-bit `word`. *)
  val word : word t

  (* Witness for `char`. *)
  val char : char t

  (* Witness for `string`. *)
  val string : string t

  (* Canonical IEEE-754 `totalOrder` witness for `real` (`-0.0 = +0.0`, `~inf < finite < +inf < NaN`, all `NaN` payloads equal). *)
  val realTotal : real t

  (* Strict witness for `real` that raises `NaNKey` on any `NaN` operand while unifying `-0.0 = +0.0`. *)
  val realStrict : real t

  (* Witness for `CivilDate.t` ordered chronologically by Rata Die. *)
  val civilDate : CivilDate.t t

  (* Witness for `DateTime.instant` ordered chronologically in UTC. *)
  val instant : DateTime.instant t

  (* Witness for exact `Rational.t`. *)
  val rational : Rational.t t

  (* ---- Witness Combinators ---- *)

  (* `option w` lifts `w` to `'a option` with `NONE < SOME x` and `NONE = NONE`. *)
  val option : 'a t -> 'a option t

  (* `list w` lifts `w` lexicographically to `'a list`. *)
  val list : 'a t -> 'a list t

  (* `vector w` lifts `w` lexicographically to `'a vector`. *)
  val vector : 'a t -> 'a vector t

  (* `pair (wa, wb)` builds a lexicographic witness over `'a * 'b`. *)
  val pair : 'a t * 'b t -> ('a * 'b) t

  (* `triple (wa, wb, wc)` builds a lexicographic witness over `'a * 'b * 'c`. *)
  val triple : 'a t * 'b t * 'c t -> ('a * 'b * 'c) t

  (* `contramap (f, show) w` pulls `w` back along projection `f`. *)
  val contramap : ('b -> 'a) * ('b -> string) -> 'a t -> 'b t

  (* `desc w` reverses the ordering of `w` while preserving its hash and printer. *)
  val desc : 'a t -> 'a t

  (* `chain cmps (x, y)` evaluates comparators `cmps` in order, returning the first non-`EQUAL` result. *)
  val chain : ('a * 'a -> order) list -> 'a * 'a -> order
end
```

### `lib/relation` — `fd_set_sig.sml` (`FD_SET`)

```sml
(* Functional dependency algebra: Armstrong axioms, O(|F| + |U|) Beeri-Bernstein
   attribute closure, canonical cover, Lucchesi-Osborn candidate-key synthesis,
   BCNF/3NF verification, and Darwen (1998) algebraic FD propagation.

   Area: Databases *)
signature FD_SET =
sig
  (* ---- Types ---- *)

  (* Attribute (column) name. *)
  type attr = string

  (* Canonical sorted, deduplicated set of attribute names. *)
  type attr_set

  (* Single functional dependency `lhs -> rhs`. *)
  type fd = {
    lhs : attr_set, (* Determinant attribute set. *)
    rhs : attr_set  (* Dependent attribute set. *)
  }

  (* Canonical set of functional dependencies. *)
  type t

  (* Selection equality hint feeding Darwen FD strengthening during `select`. *)
  datatype select_hint =
      ConstEq of attr         (* `A = c` strengthens FDs with `{} -> {A}`. *)
    | AttrEq of attr * attr   (* `A = B` strengthens FDs with `{A} -> {B}` and `{B} -> {A}`. *)

  (* Upper bound on schema width (`24`) for exact exponential projection cover before sound bounded fallback. *)
  val maxExactProjectAttrs : int

  (* ---- Attribute Sets ---- *)

  (* `setEmpty` is the empty attribute set. *)
  val setEmpty : attr_set

  (* `setFromList xs` builds a canonical `attr_set` from attribute names `xs`. *)
  val setFromList : attr list -> attr_set

  (* `setToList s` returns the attributes of `s` in sorted ascending order. *)
  val setToList : attr_set -> attr list

  (* `setMember (s, a)` is `true` iff `a` belongs to `s`. *)
  val setMember : attr_set * attr -> bool

  (* `setUnion (a, b)` is the union of `a` and `b`. *)
  val setUnion : attr_set * attr_set -> attr_set

  (* `setInter (a, b)` is the intersection of `a` and `b`. *)
  val setInter : attr_set * attr_set -> attr_set

  (* `setDiff (a, b)` is the set difference `a \ b`. *)
  val setDiff : attr_set * attr_set -> attr_set

  (* `setSubset (a, b)` is `true` iff every attribute in `a` is in `b`. *)
  val setSubset : attr_set * attr_set -> bool

  (* `setEqual (a, b)` is `true` iff `a` and `b` contain the exact same attributes. *)
  val setEqual : attr_set * attr_set -> bool

  (* ---- FD Construction & Armstrong Inference ---- *)

  (* The empty FD set (only trivial reflexive dependencies hold). *)
  val empty : t

  (* `isEmpty fds` is `true` iff `fds` holds no non-trivial functional dependencies. *)
  val isEmpty : t -> bool

  (* `fromList fds` canonicalizes `fds` by splitting trivial elements and merging duplicates. *)
  val fromList : fd list -> t

  (* `toList fds` lists the dependencies in `fds` in deterministic canonical order. *)
  val toList : t -> fd list

  (* `fromKeys {universe, keys}` builds the FD set stating each key `k` in `keys` determines `universe`. *)
  val fromKeys : {universe : attr_set, keys : attr_set list} -> t

  (* `closure (fds, xs)` computes the Armstrong attribute closure `xs^+` under `fds` in `O(|F| + |U|)` time. *)
  val closure : t * attr_set -> attr_set

  (* `implies (fds, fd)` is `true` iff `fds |= fd` (`#rhs fd` is a subset of `closure (fds, #lhs fd)`). *)
  val implies : t * fd -> bool

  (* `impliesAll (f1, f2)` is `true` iff `f1` entails every dependency in `f2`. *)
  val impliesAll : t * t -> bool

  (* `equivalent (f1, f2)` is `true` iff `f1` and `f2` have identical closures. *)
  val equivalent : t * t -> bool

  (* `canonicalCover fds` computes a minimal equivalent cover free of extraneous attributes and redundant rules. *)
  val canonicalCover : t -> t

  (* ---- Candidate Keys & Normal Forms ---- *)

  (* `isSuperkey ({universe, fds}, xs)` is `true` iff `universe` is a subset of `closure (fds, xs)`. *)
  val isSuperkey : {universe : attr_set, fds : t} * attr_set -> bool

  (* `candidateKeys {universe, fds, maxKeys}` synthesizes up to `maxKeys` minimal candidate keys via Lucchesi-Osborn search. *)
  val candidateKeys : {universe : attr_set, fds : t, maxKeys : int} -> attr_set list

  (* `isBcnf {universe, fds}` is `true` iff every non-trivial FD in `fds` has a superkey determinant. *)
  val isBcnf : {universe : attr_set, fds : t} -> bool

  (* `is3nf {universe, fds}` is `true` iff every non-trivial FD has either a superkey determinant or prime dependents. *)
  val is3nf : {universe : attr_set, fds : t} -> bool

  (* ---- Darwen (1998) Algebraic Propagation ---- *)

  (* `propagateSelect (fds, hints)` strengthens `fds` with constant and attribute equality hints from a filter predicate. *)
  val propagateSelect : t * select_hint list -> t

  (* `propagateProject {universe, keep, fds}` computes the sound projected FD cover `fds^+[keep]`. *)
  val propagateProject : {universe : attr_set, keep : attr_set, fds : t} -> t

  (* `propagateExtend {fds, deps, newAttr}` extends `fds` with `deps -> {newAttr}`. *)
  val propagateExtend : {fds : t, deps : attr_set, newAttr : attr} -> t

  (* `propagateRename {fds, mapping}` applies bijective attribute renamings `mapping` across `fds`. *)
  val propagateRename : {fds : t, mapping : (attr * attr) list} -> t

  (* `propagateJoin {left, right, eqPairs}` combines `left` and `right` FDs plus equijoin equivalences `eqPairs`. *)
  val propagateJoin : {left : t, right : t, eqPairs : (attr * attr) list} -> t

  (* `propagateUnion {universe, left, right}` returns the unconditionally sound FD set surviving set union (`empty`). *)
  val propagateUnion : {universe : attr_set, left : t, right : t} -> t

  (* `propagateGroup {universe, by, aggs, fds}` projects `fds` onto `by` and adds `by -> aggs`. *)
  val propagateGroup : {universe : attr_set, by : attr_set, aggs : attr_set, fds : t} -> t

  (* `propagateLeftJoin {left, leftAttrs}` returns the sound FDs preserved on the left side of a left outer join. *)
  val propagateLeftJoin : {left : t, leftAttrs : attr_set} -> t

  (* ---- Empirical Row Verification ---- *)

  (* `verifyOnRows {fds, get} rows` checks every FD in `fds` against `rows`, returning `SOME (fd, r1, r2)` for the first violating pair or `NONE`. *)
  val verifyOnRows : {fds : t, get : 'r * attr -> string} -> 'r list -> (fd * 'r * 'r) option
end
```

### `lib/relation` — `rel_col_sig.sml` (`REL_COL`)

```sml
(* Open extensible generative typed-column witnesses and unboxed columnar
   vector stores with packed validity bitmaps.

   Area: Databases *)
signature REL_COL =
sig
  (* ---- Types & Exceptions ---- *)

  (* Runtime storage tag identifying built-in unboxed representations vs. open custom ADTs. *)
  datatype col_kind =
      KInt                      (* Unboxed 63-bit immediate `int vector`. *)
    | KInt64                    (* 64-bit `Int64.int vector`. *)
    | KReal                     (* Native VM unboxed `RealVector.vector`. *)
    | KBool                     (* Packed 1-bit-per-row `Word8Vector.vector`. *)
    | KString                   (* Dictionary-encoded or flat `string vector`. *)
    | KDate                     (* Unboxed Rata Die `int vector` (`CivilDate.t`). *)
    | KInstant                  (* UTC instant column (`DateTime.instant`). *)
    | KRational                 (* Exact rational column (`Rational.t`). *)
    | KList of col_kind         (* Nested list column for `explode`/`collect`. *)
    | KCustom of string         (* Arbitrary user SML '97 type via generative whole-vector store. *)

  (* Typed column witness binding a column name, storage kind, and `OrdHash` dictionary to SML type `'a`. *)
  type 'a col

  (* Existentially erased column witness for heterogeneous schema lists. *)
  type any_col

  (* Immutable columnar vector with optional packed `Word8Vector` validity bitmap. *)
  type col_data

  (* Raised when extracting a column with an incompatible typed `'a col` handle. *)
  exception TypeMismatch of string

  (* Raised when reading a null cell via a non-optional accessor (`get`, `toVector`, `toList`). *)
  exception NullValue of string

  (* ---- Built-In & Custom Column Witnesses ---- *)

  (* `int name` creates an unboxed `int` column witness named `name`. *)
  val int : string -> int col

  (* `int64 name` creates an `Int64.int` column witness named `name`. *)
  val int64 : string -> Int64.int col

  (* `real name` creates a native unboxed `RealVector` `real` column witness named `name`. *)
  val real : string -> real col

  (* `bool name` creates a bit-packed `bool` column witness named `name`. *)
  val bool : string -> bool col

  (* `string name` creates a dictionary-capable `string` column witness named `name`. *)
  val string : string -> string col

  (* `date name` creates a Rata Die unboxed `CivilDate.t` column witness named `name`. *)
  val date : string -> CivilDate.t col

  (* `instant name` creates a `DateTime.instant` column witness named `name`. *)
  val instant : string -> DateTime.instant col

  (* `rational name` creates an exact `Rational.t` column witness named `name`. *)
  val rational : string -> Rational.t col

  (* `listOf (name, elemCol)` creates a nested `'a list` column witness named `name`. *)
  val listOf : string * 'a col -> 'a list col

  (* `custom {name, ordHash}` creates an open generative witness for any SML '97 type `'a` (including non-`eqtype` ADTs). *)
  val custom : {name : string, ordHash : 'a OrdHash.t} -> 'a col

  (* `customTyped {name, typeName, ordHash}` creates a custom witness displaying `typeName` in schemas and `Pretty` tables. *)
  val customTyped : {name : string, typeName : string, ordHash : 'a OrdHash.t} -> 'a col

  (* ---- Witness Metadata & Renaming ---- *)

  (* `rename (c, newName)` returns a witness with the same type prism and `newName`. *)
  val rename : 'a col * string -> 'a col

  (* `renameAny (c, newName)` renames an erased witness `c` to `newName`. *)
  val renameAny : any_col * string -> any_col

  (* `any c` erases `'a col` to `any_col`. *)
  val any : 'a col -> any_col

  (* `name c` returns the column name of `c`. *)
  val name : 'a col -> string

  (* `anyName c` returns the column name of `c`. *)
  val anyName : any_col -> string

  (* `kind c` returns the runtime storage kind of `c`. *)
  val kind : 'a col -> col_kind

  (* `anyKind c` returns the runtime storage kind of `c`. *)
  val anyKind : any_col -> col_kind

  (* `kindToString k` formats `k` for table headers and diagnostics. *)
  val kindToString : col_kind -> string

  (* `ordHash c` returns the `'a OrdHash.t` dictionary carried by `c`. *)
  val ordHash : 'a col -> 'a OrdHash.t

  (* `prismId c` returns the canonical (built-in) or generative (custom) type-prism identifier of `c`. *)
  val prismId : 'a col -> int

  (* `anyPrismId c` returns the type-prism identifier of erased witness `c`. *)
  val anyPrismId : any_col -> int

  (* ---- Building & Reading Column Data ---- *)

  (* `tabulate c n f` builds a non-null `col_data` of length `n` with row `i` equal to `f i`. *)
  val tabulate : 'a col -> int -> (int -> 'a) -> col_data

  (* `tabulateOpt c n f` builds a nullable `col_data` of length `n` from `f i`. *)
  val tabulateOpt : 'a col -> int -> (int -> 'a option) -> col_data

  (* `fromVector c v` builds a non-null `col_data` from vector `v`. *)
  val fromVector : 'a col -> 'a vector -> col_data

  (* `fromOptVector c v` builds a nullable `col_data` from option vector `v`. *)
  val fromOptVector : 'a col -> 'a option vector -> col_data

  (* `fromList c xs` builds a non-null `col_data` from list `xs`. *)
  val fromList : 'a col -> 'a list -> col_data

  (* `fromOptList c xs` builds a nullable `col_data` from option list `xs`. *)
  val fromOptList : 'a col -> 'a option list -> col_data

  (* `fromRealVector c v` builds a zero-copy unboxed `real` column directly from `RealVector.vector`. *)
  val fromRealVector : real col -> RealVector.vector -> col_data

  (* `dataName d` returns the column name of `d`. *)
  val dataName : col_data -> string

  (* `dataKind d` returns the storage kind of `d`. *)
  val dataKind : col_data -> col_kind

  (* `dataLen d` returns the row count of `d`. *)
  val dataLen : col_data -> int

  (* `isNullAt (d, i)` is `true` iff row `i` of `d` is missing. *)
  val isNullAt : col_data * int -> bool

  (* `hasNulls d` is `true` iff `d` contains at least one missing cell. *)
  val hasNulls : col_data -> bool

  (* `nullCount d` returns the number of missing cells in `d`. *)
  val nullCount : col_data -> int

  (* `get c (d, i)` extracts the non-null value at row `i` of `d`.

     Raises: `TypeMismatch` if `c` does not match `d`; `NullValue` if row `i` is null; `Subscript` if out of bounds. *)
  val get : 'a col -> col_data * int -> 'a

  (* `getOpt c (d, i)` extracts `SOME v` or `NONE` at row `i` of `d`.

     Raises: `TypeMismatch` if `c` does not match `d`; `Subscript` if out of bounds. *)
  val getOpt : 'a col -> col_data * int -> 'a option

  (* `toVector c d` materializes all non-null cells of `d` as an `'a vector`.

     Raises: `TypeMismatch` or `NullValue`. *)
  val toVector : 'a col -> col_data -> 'a vector

  (* `toRealVector c d` returns the unboxed `RealVector.vector` backing non-null `real` column `d`.

     Raises: `TypeMismatch` or `NullValue`. *)
  val toRealVector : real col -> col_data -> RealVector.vector

  (* `toOptVector c d` materializes all cells of `d` as an `'a option vector`.

     Raises: `TypeMismatch`. *)
  val toOptVector : 'a col -> col_data -> 'a option vector

  (* `toList c d` materializes all non-null cells of `d` as an `'a list`.

     Raises: `TypeMismatch` or `NullValue`. *)
  val toList : 'a col -> col_data -> 'a list

  (* `toOptList c d` materializes all cells of `d` as an `'a option list`.

     Raises: `TypeMismatch`. *)
  val toOptList : 'a col -> col_data -> 'a option list

  (* `showAt (d, i)` formats cell `i` of `d` (returning `"NULL"` when missing). *)
  val showAt : col_data * int -> string

  (* `showOptAt (d, i)` returns `SOME s` for non-null cell `i` or `NONE` when missing. *)
  val showOptAt : col_data * int -> string option
end
```

### `lib/relation` — `rel_expr_sig.sml` (`REL_EXPR`)

```sml
(* Typed reified expression ASTs, 2-valued and 3-valued missing-value logic,
   aggregates (including FILTER and GROUPING bitmasks), sort orders, as-of join
   directions, and single-pass window specifications.

   Area: Databases *)
signature REL_EXPR =
sig
  (* ---- Types ---- *)

  (* Typed reified row expression evaluating to `'a option` per row and inspectable by `RelPlan` for SQL pushdown and Darwen FD hints. *)
  type 'a t

  (* Alias for `'a t`. *)
  type 'a expr = 'a t

  (* Aggregate specification for `groupBy`, `groupingSets`, `rollup`, `cube`, and `aggAll`. *)
  type agg

  (* Sort specification for `orderBy` and `window`. *)
  type sort_spec

  (* As-of join alignment direction over ordered key type `'k`. *)
  type 'k asof_dir

  (* Rolling window aggregation operator. *)
  datatype rolling_op =
      RollSum     (* Window sum. *)
    | RollMean    (* Window arithmetic mean. *)
    | RollMin     (* Window minimum. *)
    | RollMax     (* Window maximum. *)
    | RollStd     (* Window sample standard deviation. *)

  (* Partitioned window computation specification for `window` and `windowOrdered`. *)
  type win_spec

  (* ---- Column References, Literals & Host UDF Escapes ---- *)

  (* `col c` references column `c` in a relation. *)
  val col : 'a RelCol.col -> 'a t

  (* `lit x` lifts an arbitrary constant `x` into an expression. *)
  val lit : 'a -> 'a t

  (* `litTyped (w, x)` lifts constant `x` together with its `OrdHash` witness `w` for polymorphic comparisons. *)
  val litTyped : 'a OrdHash.t * 'a -> 'a t

  (* `litForCol (c, x)` lifts constant `x` carrying `c`'s `OrdHash` witness. *)
  val litForCol : 'a RelCol.col * 'a -> 'a t

  (* `litInt n` is a SQL-pushable `int` literal. *)
  val litInt : int -> int t

  (* `litInt64 n` is a SQL-pushable `Int64.int` literal. *)
  val litInt64 : Int64.int -> Int64.int t

  (* `litReal x` is a SQL-pushable `real` literal. *)
  val litReal : real -> real t

  (* `litBool b` is a SQL-pushable `bool` literal. *)
  val litBool : bool -> bool t

  (* `litStr s` is a SQL-pushable `string` literal. *)
  val litStr : string -> string t

  (* `litDate d` is a SQL-pushable `CivilDate.t` literal. *)
  val litDate : CivilDate.t -> CivilDate.t t

  (* `litNull ()` is a typed null literal. *)
  val litNull : unit -> 'a t

  (* `map f e` lifts an arbitrary non-null SML function `f` over `e` (evaluated locally as a hybrid residual when backed by SQL). *)
  val map : ('a -> 'b) -> 'a t -> 'b t

  (* `map2 f (e1, e2)` lifts a binary non-null SML function `f` over `(e1, e2)`. *)
  val map2 : ('a * 'b -> 'c) -> 'a t * 'b t -> 'c t

  (* `mapOpt f e` lifts an option-aware SML function `f` over `e`. *)
  val mapOpt : ('a option -> 'b option) -> 'a t -> 'b t

  (* `map2Opt f (e1, e2)` lifts a binary option-aware SML function `f` over `(e1, e2)`. *)
  val map2Opt : ('a option * 'b option -> 'c option) -> 'a t * 'b t -> 'c t

  (* `ifThenElse (cond, tExp, fExp)` evaluates `tExp` when `cond` is `SOME true`, else `fExp`. *)
  val ifThenElse : bool t * 'a t * 'a t -> 'a t

  (* ---- Numeric, Cast & String Expressions ---- *)

  (* `add (a, b)` computes `a + b` on `real` expressions. *)
  val add : real t * real t -> real t

  (* `sub (a, b)` computes `a - b` on `real` expressions. *)
  val sub : real t * real t -> real t

  (* `mul (a, b)` computes `a * b` on `real` expressions. *)
  val mul : real t * real t -> real t

  (* `divReal (a, b)` computes `a / b` on `real` expressions. *)
  val divReal : real t * real t -> real t

  (* `neg a` negates `real` expression `a`. *)
  val neg : real t -> real t

  (* `abs a` computes `|a|` on `real` expression `a`. *)
  val abs : real t -> real t

  (* `addInt (a, b)` computes `a + b` on `int` expressions. *)
  val addInt : int t * int t -> int t

  (* `subInt (a, b)` computes `a - b` on `int` expressions. *)
  val subInt : int t * int t -> int t

  (* `mulInt (a, b)` computes `a * b` on `int` expressions. *)
  val mulInt : int t * int t -> int t

  (* `divInt (a, b)` computes integer division on `int` expressions. *)
  val divInt : int t * int t -> int t

  (* `modInt (a, b)` computes integer remainder on `int` expressions. *)
  val modInt : int t * int t -> int t

  (* `negInt a` negates `int` expression `a`. *)
  val negInt : int t -> int t

  (* `absInt a` computes `|a|` on `int` expression `a`. *)
  val absInt : int t -> int t

  (* `addInt64 (a, b)` computes `a + b` on `Int64.int` expressions. *)
  val addInt64 : Int64.int t * Int64.int t -> Int64.int t

  (* `subInt64 (a, b)` computes `a - b` on `Int64.int` expressions. *)
  val subInt64 : Int64.int t * Int64.int t -> Int64.int t

  (* `mulInt64 (a, b)` computes `a * b` on `Int64.int` expressions. *)
  val mulInt64 : Int64.int t * Int64.int t -> Int64.int t

  (* `divInt64 (a, b)` computes integer division on `Int64.int` expressions. *)
  val divInt64 : Int64.int t * Int64.int t -> Int64.int t

  (* `toReal e` widens an `int` expression to `real`. *)
  val toReal : int t -> real t

  (* `int64ToReal e` converts an `Int64.int` expression to `real`. *)
  val int64ToReal : Int64.int t -> real t

  (* `realToInt e` truncates a `real` expression to `int`. *)
  val realToInt : real t -> int t

  (* `strConcat (a, b)` concatenates two `string` expressions. *)
  val strConcat : string t * string t -> string t

  (* `strLen e` computes the byte length of `string` expression `e`. *)
  val strLen : string t -> int t

  (* `strUpper e` converts ASCII letters in `e` to uppercase. *)
  val strUpper : string t -> string t

  (* `strLower e` converts ASCII letters in `e` to lowercase. *)
  val strLower : string t -> string t

  (* `strContains (e, sub)` is `true` iff `sub` occurs as a substring of `e`. *)
  val strContains : string t * string -> bool t

  (* ---- 2-Valued & 3-Valued Kleene Comparisons ---- *)

  (* `eq (a, b)` compares `a` and `b` using 2-valued equality (nulls return `false`; use `eqMissing` for `NULL = NULL`). *)
  val eq : 'a t * 'a t -> bool t

  (* `ne (a, b)` is the 2-valued inequality `a <> b`. *)
  val ne : 'a t * 'a t -> bool t

  (* `lt (a, b)` is the 2-valued ordering test `a < b`. *)
  val lt : 'a t * 'a t -> bool t

  (* `le (a, b)` is the 2-valued ordering test `a <= b`. *)
  val le : 'a t * 'a t -> bool t

  (* `gt (a, b)` is the 2-valued ordering test `a > b`. *)
  val gt : 'a t * 'a t -> bool t

  (* `ge (a, b)` is the 2-valued ordering test `a >= b`. *)
  val ge : 'a t * 'a t -> bool t

  (* `eqMissing (a, b)` is SQL `IS` / SML `option` equality where `NULL = NULL` is `true`. *)
  val eqMissing : 'a t * 'a t -> bool t

  (* `andb (a, b)` is 2-valued conjunction (null treated as `false`). *)
  val andb : bool t * bool t -> bool t

  (* `orb (a, b)` is 2-valued disjunction (null treated as `false`). *)
  val orb : bool t * bool t -> bool t

  (* `notb a` is 2-valued negation. *)
  val notb : bool t -> bool t

  (* `isNull e` is `true` iff `e` evaluates to missing. *)
  val isNull : 'a t -> bool t

  (* `isNotNull e` is `true` iff `e` evaluates to a non-null value. *)
  val isNotNull : 'a t -> bool t

  (* `coalesce (a, b)` returns `a` when non-null, otherwise `b`. *)
  val coalesce : 'a t * 'a t -> 'a t

  (* `coalesceList es` returns the first non-null expression in `es`. *)
  val coalesceList : 'a t list -> 'a t

  (* `isIn (e, xs)` tests whether `e` equals any element of `xs`. *)
  val isIn : 'a t * 'a list -> bool t

  (* `between (e, lo, hi)` tests `lo <= e <= hi`. *)
  val between : 'a t * 'a t * 'a t -> bool t

  (* `eq3 (a, b)` is 3-valued Kleene equality (null operand yields null). *)
  val eq3 : 'a t * 'a t -> bool t

  (* `ne3 (a, b)` is 3-valued Kleene inequality. *)
  val ne3 : 'a t * 'a t -> bool t

  (* `lt3 (a, b)` is 3-valued Kleene less-than. *)
  val lt3 : 'a t * 'a t -> bool t

  (* `le3 (a, b)` is 3-valued Kleene less-or-equal. *)
  val le3 : 'a t * 'a t -> bool t

  (* `gt3 (a, b)` is 3-valued Kleene greater-than. *)
  val gt3 : 'a t * 'a t -> bool t

  (* `ge3 (a, b)` is 3-valued Kleene greater-or-equal. *)
  val ge3 : 'a t * 'a t -> bool t

  (* `and3 (a, b)` is 3-valued Kleene conjunction (`false AND NULL = false`). *)
  val and3 : bool t * bool t -> bool t

  (* `or3 (a, b)` is 3-valued Kleene disjunction (`true OR NULL = true`). *)
  val or3 : bool t * bool t -> bool t

  (* `not3 a` is 3-valued Kleene negation (`NOT NULL = NULL`). *)
  val not3 : bool t -> bool t

  (* `isTrue e` coerces a 3-valued boolean expression to strict 2-valued `bool` (`NONE -> false`). *)
  val isTrue : bool t -> bool t

  (* ---- Expression Inspection & Symbolic Operators ---- *)

  (* `deps e` returns the set of column names referenced by `e` (used for projection pruning and Darwen FD propagation). *)
  val deps : 'a t -> FdSet.attr_set

  (* `selectHints e` extracts `ConstEq` and `AttrEq` Darwen FD hints from predicate `e`. *)
  val selectHints : bool t -> FdSet.select_hint list

  (* `isPushable e` is `true` iff `e` contains only pure SQL-translatable AST nodes (no host `map`/`mapOpt` closures). *)
  val isPushable : 'a t -> bool

  (* `showExpr e` formats `e` as a human-readable string for `explain` plans. *)
  val showExpr : 'a t -> string

  (* Symbolic expression operators for callers defining local infix fixities. *)
  structure Ops : sig
    (* `+~ (a, b)` is `add (a, b)`. *)
    val +~ : real t * real t -> real t
    (* `-~ (a, b)` is `sub (a, b)`. *)
    val -~ : real t * real t -> real t
    (* `*~ (a, b)` is `mul (a, b)`. *)
    val *~ : real t * real t -> real t
    (* `/~ (a, b)` is `divReal (a, b)`. *)
    val /~ : real t * real t -> real t
    (* `>~ (a, b)` is `gt (a, b)`. *)
    val >~ : real t * real t -> bool t
    (* `<~ (a, b)` is `lt (a, b)`. *)
    val <~ : real t * real t -> bool t
    (* `>=~ (a, b)` is `ge (a, b)`. *)
    val >=~ : real t * real t -> bool t
    (* `<=~ (a, b)` is `le (a, b)`. *)
    val <=~ : real t * real t -> bool t
    (* `=~ (a, b)` is `eq (a, b)`. *)
    val =~ : real t * real t -> bool t
    (* `<>~ (a, b)` is `ne (a, b)`. *)
    val <>~ : real t * real t -> bool t
    (* `&&~ (a, b)` is `andb (a, b)`. *)
    val &&~ : bool t * bool t -> bool t
    (* `||~ (a, b)` is `orb (a, b)`. *)
    val ||~ : bool t * bool t -> bool t
    (* `!~ a` is `notb a`. *)
    val !~ : bool t -> bool t
  end

  (* ---- Aggregates (Including Relational-OLAP `FILTER` & `GROUPING`) ---- *)

  (* Aggregate combinators for `groupBy`, `groupingSets`, `rollup`, `cube`, and `aggAll`. *)
  structure Agg : sig
    (* Aggregate specification type (shared with `RelExpr.agg`). *)
    type spec = agg

    (* `outCol a` returns the output column witness produced by aggregate `a`. *)
    val outCol : spec -> RelCol.any_col

    (* `count out` counts all rows in each group into `int` column `out`. *)
    val count : int RelCol.col -> spec

    (* `countNonNull (out, src)` counts non-null values of `src` into `out`. *)
    val countNonNull : int RelCol.col * RelCol.any_col -> spec

    (* `countDistinct (out, src)` counts distinct non-null values of `src` into `out`. *)
    val countDistinct : int RelCol.col * RelCol.any_col -> spec

    (* `sum (out, src)` sums `real` column `src` into `out`. *)
    val sum : real RelCol.col * real RelCol.col -> spec

    (* `sumInt (out, src)` sums `int` column `src` into `out`. *)
    val sumInt : int RelCol.col * int RelCol.col -> spec

    (* `sumInt64 (out, src)` sums `Int64.int` column `src` into `out`. *)
    val sumInt64 : Int64.int RelCol.col * Int64.int RelCol.col -> spec

    (* `sumExpr out e` sums `real` expression `e` into `out`. *)
    val sumExpr : real RelCol.col -> real expr -> spec

    (* `sumIntExpr out e` sums `int` expression `e` into `out`. *)
    val sumIntExpr : int RelCol.col -> int expr -> spec

    (* `mean (out, src)` computes the arithmetic mean of `real` column `src` into `out`. *)
    val mean : real RelCol.col * real RelCol.col -> spec

    (* `meanExpr out e` computes the arithmetic mean of `real` expression `e` into `out`. *)
    val meanExpr : real RelCol.col -> real expr -> spec

    (* `min (out, src)` computes the minimum value of `src` into `out`. *)
    val min : 'a RelCol.col * 'a RelCol.col -> spec

    (* `max (out, src)` computes the maximum value of `src` into `out`. *)
    val max : 'a RelCol.col * 'a RelCol.col -> spec

    (* `std (out, src)` computes the sample standard deviation of `src` into `out`. *)
    val std : real RelCol.col * real RelCol.col -> spec

    (* `var (out, src)` computes the sample variance of `src` into `out`. *)
    val var : real RelCol.col * real RelCol.col -> spec

    (* `median (out, src)` computes the median of `src` into `out`. *)
    val median : real RelCol.col * real RelCol.col -> spec

    (* `quantile (out, src, q)` computes the `q`-quantile (`0.0 <= q <= 1.0`) of `src` into `out`. *)
    val quantile : real RelCol.col * real RelCol.col * real -> spec

    (* `first (out, src)` picks the first non-null value of `src` in the group. *)
    val first : 'a RelCol.col * 'a RelCol.col -> spec

    (* `last (out, src)` picks the last non-null value of `src` in the group. *)
    val last : 'a RelCol.col * 'a RelCol.col -> spec

    (* `collect (out, src)` collects non-null values of `src` into a list column `out`. *)
    val collect : 'a list RelCol.col * 'a RelCol.col -> spec

    (* `the (out, src)` asserts every non-null value in the group is identical and returns it, raising `Domain` otherwise. *)
    val the : 'a RelCol.col * 'a RelCol.col -> spec

    (* `fold {out, src, init, step}` reduces non-null values of `src` using custom SML accumulator `step`. *)
    val fold : {out : 'b RelCol.col, src : 'a RelCol.col, init : 'b, step : 'a * 'b -> 'b} -> spec

    (* `foldExpr {out, expr, init, step}` reduces non-null values of expression `expr` using `step`. *)
    val foldExpr : {out : 'b RelCol.col, expr : 'a expr, init : 'b, step : 'a * 'b -> 'b} -> spec

    (* `filter (pred, a)` evaluates aggregate `a` only over rows in each group satisfying `pred` (SQL `FILTER (WHERE ...)`). *)
    val filter : bool expr * spec -> spec

    (* `grouping (out, cols)` emits the SQL `GROUPING` subtotal bitmask into `out` (`1` where rolled up, `0` where active). *)
    val grouping : int RelCol.col * RelCol.any_col list -> spec
  end

  (* ---- Sort Orders & As-Of Directions ---- *)

  (* Sort and as-of join direction combinators. *)
  structure Order : sig
    (* Sort order specification (shared with `RelExpr.sort_spec`). *)
    type sort_spec = sort_spec

    (* As-of join direction (shared with `RelExpr.asof_dir`). *)
    type 'k asof_dir = 'k asof_dir

    (* `asc c` sorts column `c` ascending with nulls first. *)
    val asc : 'a RelCol.col -> sort_spec

    (* `desc c` sorts column `c` descending with nulls last. *)
    val desc : 'a RelCol.col -> sort_spec

    (* `ascNullsLast c` sorts column `c` ascending with nulls last. *)
    val ascNullsLast : 'a RelCol.col -> sort_spec

    (* `descNullsFirst c` sorts column `c` descending with nulls first. *)
    val descNullsFirst : 'a RelCol.col -> sort_spec

    (* Matches the greatest right key `<=` left key. *)
    val backward : 'k asof_dir

    (* Matches the least right key `>=` left key. *)
    val forward : 'k asof_dir

    (* `nearest dist` matches the closest right key under distance metric `dist`. *)
    val nearest : ('k * 'k -> real) -> 'k asof_dir

    (* `withTolerance (dir, ok)` restricts as-of matches to key pairs satisfying `ok (leftKey, rightKey)`. *)
    val withTolerance : 'k asof_dir * ('k * 'k -> bool) -> 'k asof_dir
  end

  (* ---- Single-Pass Window Specifications ---- *)

  (* Partitioned window function combinators evaluated in a single pass per partition. *)
  structure Win : sig
    (* Rolling operator tag (shared with `RelExpr.rolling_op`). *)
    datatype rolling_op = datatype rolling_op

    (* Window specification (shared with `RelExpr.win_spec`). *)
    type spec = win_spec

    (* `rowNumber out` assigns 1-based row numbers within each partition. *)
    val rowNumber : int RelCol.col -> spec

    (* `rank out` assigns standard competition ranks with gaps on ties. *)
    val rank : int RelCol.col -> spec

    (* `denseRank out` assigns dense ranks without gaps on ties. *)
    val denseRank : int RelCol.col -> spec

    (* `ntile (out, buckets)` divides each partition into `buckets` nearly equal 1-based tiles. *)
    val ntile : int RelCol.col * int -> spec

    (* `percentRank out` computes `(rank - 1) / (n - 1)` in `[0.0, 1.0]`. *)
    val percentRank : real RelCol.col -> spec

    (* `cumeDist out` computes cumulative distribution `peers_up_to_row / n`. *)
    val cumeDist : real RelCol.col -> spec

    (* `lag {out, src, offset, default}` reads `src` from `offset` rows earlier in the partition. *)
    val lag : {out : 'a RelCol.col, src : 'a RelCol.col, offset : int, default : 'a option} -> spec

    (* `lead {out, src, offset, default}` reads `src` from `offset` rows later in the partition. *)
    val lead : {out : 'a RelCol.col, src : 'a RelCol.col, offset : int, default : 'a option} -> spec

    (* `cumsum (out, src)` computes the cumulative sum of `real` column `src`. *)
    val cumsum : real RelCol.col * real RelCol.col -> spec

    (* `cumsumInt (out, src)` computes the cumulative sum of `int` column `src`. *)
    val cumsumInt : int RelCol.col * int RelCol.col -> spec

    (* `cumprod (out, src)` computes the cumulative product of `real` column `src`. *)
    val cumprod : real RelCol.col * real RelCol.col -> spec

    (* `cummin (out, src)` computes the running minimum of `src`. *)
    val cummin : 'a RelCol.col * 'a RelCol.col -> spec

    (* `cummax (out, src)` computes the running maximum of `src`. *)
    val cummax : 'a RelCol.col * 'a RelCol.col -> spec

    (* `rolling {out, src, windowSize, minPeriods, aggOp}` computes a trailing count-based rolling aggregate. *)
    val rolling : {out : real RelCol.col, src : real RelCol.col, windowSize : int,
                   minPeriods : int, aggOp : rolling_op} -> spec

    (* `rollingRange {out, src, by, inWindow, aggOp}` computes a trailing range-based rolling aggregate over monotonic key `by`. *)
    val rollingRange : {out : real RelCol.col, src : real RelCol.col, by : 'k RelCol.col,
                        inWindow : 'k * 'k -> bool, aggOp : rolling_op} -> spec
  end
end
```

### `lib/relation` — `rel_plan_sig.sml` (`REL_PLAN`)

```sml
(* Pluggable external database/storage backend protocol, lazy relational-algebra
   query plans, algebraic and physical query optimizer (projection pruning,
   predicate/join pushdown, hybrid SQL/UDF splitting, lattice rollup, and
   automatic cyclic multi-way WCOJ dispatch), and plan explainers.

   Area: Databases *)
signature REL_PLAN =
sig
  (* ---- Types ---- *)

  (* Pushdown capabilities advertised by an external backend (such as `RelSqlite` or a future Postgres/Parquet/`lib/cube` backend). *)
  type backend_caps = {
    pushFilter : bool,       (* Backend can execute pushable `RelExpr` filter predicates. *)
    pushProject : bool,      (* Backend can prune/project columns at scan time. *)
    pushJoin : bool,         (* Backend can push inner/left joins between two sources sharing the same `backendId`. *)
    pushGroupBy : bool,      (* Backend can push `GROUP BY` + SQL aggregates. *)
    pushGroupingSets : bool, (* Backend natively supports `GROUPING SETS`/`ROLLUP`/`CUBE`. *)
    pushSort : bool,         (* Backend can push `ORDER BY`. *)
    pushLimit : bool,        (* Backend can push `LIMIT`/`OFFSET`. *)
    pushDistinct : bool      (* Backend can push `DISTINCT`. *)
  }

  (* Execution telemetry returned by an external backend scan or pushdown query. *)
  type exec_telemetry = {
    rowsFetched : int,        (* Actual rows pulled across the backend cursor boundary. *)
    pushedFilter : bool,      (* `true` if a filter predicate was pushed to the backend. *)
    pushedJoin : bool,        (* `true` if a join was pushed to the backend. *)
    pushedGroupBy : bool,     (* `true` if aggregation was pushed to the backend. *)
    pushedCols : string list, (* Exact column names requested from the backend after pruning. *)
    pushedLimit : int option, (* Row limit pushed to the backend, if any. *)
    backendDetail : string    (* Backend-specific query text (e.g., generated SQL) or scan summary. *)
  }

  (* Join kind for logical plans and backend pushdown negotiation. *)
  datatype join_kind =
      JoinInner     (* Inner equijoin. *)
    | JoinLeft      (* Left outer equijoin. *)
    | JoinRight     (* Right outer equijoin. *)
    | JoinFull      (* Full outer equijoin. *)
    | JoinSemi      (* Left semijoin. *)
    | JoinAnti      (* Left antijoin. *)

  (* Logical pushdown operation offered by `RelPlan.optimize` to an external `backend_source`. *)
  datatype push_op =
      PushFilter of bool RelExpr.t
    | PushProject of string list
    | PushJoin of {kind : join_kind, right : backend_source, on : (string * string) list}
    | PushGroupBy of {by : RelCol.any_col list, aggs : RelExpr.agg list}
    | PushSort of RelExpr.sort_spec list
    | PushLimit of int
    | PushDistinct

  (* Abstract pluggable external data source (`lib/sqlite`, streaming CSV, remote SQL, or future `lib/cube` cuboid). *)
  and backend_source = BackendSource of {
    backendId : string,      (* Connection/instance identity for safe same-backend join pushdown. *)
    schema : (string * RelCol.col_kind) list, (* Output column names and kinds. *)
    caps : backend_caps,     (* Supported pushdown capabilities. *)
    tryPush : push_op -> backend_source option, (* Attempts to fold `push_op` into the backend query. *)
    execute : unit -> RelCol.col_data list * int * exec_telemetry, (* Executes the pushed query and yields columns, row count, and telemetry. *)
    describe : unit -> string (* Human-readable summary for `explain`. *)
  }

  (* Optimizer configuration flags. *)
  type opt_config = {
    pruneProjections : bool,   (* Eliminate dead columns down to scans. *)
    pushPredicates : bool,     (* Push filters below joins/projections and split hybrid SQL/UDF predicates. *)
    fuseFilters : bool,        (* Fuse adjacent filters and projections. *)
    pushToBackends : bool,     (* Negotiate `tryPush` with `ExternalScan` backends. *)
    latticeRollup : bool,      (* Share bottom-up scans across `GroupingSets`/`Rollup`/`Cube` cuboids. *)
    autoCyclicWcoj : bool      (* Rewrite cyclic multi-way equi-join subtrees onto CSR Leapfrog Triejoin (`WcojNode`). *)
  }

  (* Single column assignment item for `withCols`. *)
  type proj_item

  (* Lazy logical or optimized physical query plan. *)
  type plan

  (* ---- Defaults & Plan Construction / Optimization ---- *)

  (* Default optimizer configuration with all passes enabled, including automatic cyclic WCOJ dispatch. *)
  val defaultConfig : opt_config

  (* Empty execution telemetry record (`rowsFetched = 0`). *)
  val emptyTelemetry : exec_telemetry

  (* `colAssign c e` pairs output column witness `c` with typed expression `e` for `withCols`. *)
  val colAssign : 'a RelCol.col -> 'a RelExpr.t -> proj_item

  (* `externalScan src` wraps a pluggable `backend_source` as a lazy plan leaf. *)
  val externalScan : backend_source -> plan

  (* `optimize p` runs `optimizeWith defaultConfig p`. *)
  val optimize : plan -> plan

  (* `optimizeWith cfg p` rewrites logical plan `p` according to `cfg` while preserving exact relational semantics. *)
  val optimizeWith : opt_config -> plan -> plan

  (* `inferSchema p` derives the output `(columnName, colKind option)` list of `p` without executing it. *)
  val inferSchema : plan -> (string * RelCol.col_kind option) list

  (* `usesCyclicWcoj p` is `true` iff `p` contains an automatically dispatched `WcojNode` for a cyclic multi-way join. *)
  val usesCyclicWcoj : plan -> bool

  (* `toString p` renders `p` as a compact indented plan tree string. *)
  val toString : plan -> string

  (* `toDoc p` renders `p` as a `Pretty.doc` tree for logs and REPL inspection. *)
  val toDoc : plan -> unit Pretty.doc
end
```

### `lib/relation` — `rel_sig.sml` (`REL`)

```sml
(* Two-tier pure-SML '97 relational algebra and columnar DataFrame engine
   (`Rel.t` unordered sets with Darwen FDs + `Rel.ordered` explicit sequence
   tier), relational-OLAP operators (`groupingSets`, `rollup`, `cube`, typed
   `pivot`), zero-box scalar lookups, single-pass windowing, and unboxed
   `asofJoin`.

   Area: Databases *)
signature REL =
sig
  (* ---- Types & Exceptions ---- *)

  (* Tier-1 unordered set-valued relation backed by lazy `RelPlan.plan` or unboxed columnar storage with Darwen FDs and memoized indexes. *)
  type t

  (* Tier-2 explicitly ordered relation produced by `orderBy`, `window`, or `asofJoin`. *)
  type ordered

  (* Zero-copy lightweight row handle into a materialized relation for zero-box `lookupRow` / `rangeRows` probes. *)
  type row

  (* Typed aggregation choice for `pivot`. *)
  datatype pivot_agg =
      PivotSum     (* Sum numeric values per `(index, pivotCol)` bucket. *)
    | PivotMean    (* Arithmetic mean per bucket. *)
    | PivotCount   (* Row count per bucket. *)
    | PivotMin     (* Minimum value per bucket. *)
    | PivotMax     (* Maximum value per bucket. *)
    | PivotFirst   (* First non-null value per bucket. *)
    | PivotLast    (* Last non-null value per bucket. *)

  (* Summary statistics row produced by `describe`. *)
  type describe_row = {
    col : string,          (* Column name. *)
    count : int,           (* Non-null row count. *)
    nullCount : int,       (* Missing row count. *)
    mean : real option,    (* Sample mean (numeric columns only). *)
    std : real option,     (* Sample standard deviation (numeric columns only). *)
    minStr : string option, (* Formatted minimum value. *)
    maxStr : string option  (* Formatted maximum value. *)
  }

  (* Raised when referencing a column name absent from the relation's schema. *)
  exception ColumnNotFound of string

  (* Raised when column vectors have mismatched row counts during construction. *)
  exception LengthMismatch of string

  (* Raised when inserting or unioning conflicting payloads under an identical candidate key. *)
  exception KeyConflict of string

  (* Raised when inserting or probing a `NaN` key while `rejectNaN = true`. *)
  exception NaNKey of string

  (* Raised on duplicate `extend` columns, overlapping `product` schemas, key-dropping `project`, or invalid schemas. *)
  exception SchemaError of string

  (* Raised on runtime execution or DoS-budget violations. *)
  exception ExecError of string

  (* ---- Construction & Materialization ---- *)

  (* `empty cols` builds an empty relation with schema `cols`. *)
  val empty : RelCol.any_col list -> t

  (* `emptyFromSpec {cols, keyCols, fds, rejectNaN}` builds an empty relation with explicit candidate keys, FDs, and NaN policy. *)
  val emptyFromSpec : {cols : RelCol.any_col list, keyCols : RelCol.any_col list,
                       fds : FdSet.t, rejectNaN : bool} -> t

  (* `fromColumns cols` builds a relation from equal-length column vectors `cols`.

     Raises: `LengthMismatch` if column lengths differ; `SchemaError` on duplicate column names. *)
  val fromColumns : RelCol.col_data list -> t

  (* `fromColumnsWithKey keys cols` builds a relation declaring `keys` as a candidate key and enforcing key uniqueness.

     Raises: `KeyConflict`, `NaNKey`, `LengthMismatch`, or `SchemaError`. *)
  val fromColumnsWithKey : RelCol.any_col list -> RelCol.col_data list -> t

  (* `fromColumnsRaw {columns, fds, rejectNaN}` constructs a relation with explicit `FdSet` metadata and NaN policy. *)
  val fromColumnsRaw : {columns : RelCol.col_data list, fds : FdSet.t, rejectNaN : bool} -> t

  (* `fromBackend src` creates a lazy database- or storage-backed relation over pluggable `RelPlan.backend_source` `src`. *)
  val fromBackend : RelPlan.backend_source -> t

  (* `materialize r` forces any lazy plan in `r` into materialized columnar storage. *)
  val materialize : t -> t

  (* `materializeWith cfg r` optimizes and executes `r` under explicit optimizer config `cfg`. *)
  val materializeWith : RelPlan.opt_config -> t -> t

  (* ---- Inspection, Row Access & Plan Diagnostics ---- *)

  (* `nrows r` returns the row count of `r`. *)
  val nrows : t -> int

  (* `ncols r` returns the column count of `r`. *)
  val ncols : t -> int

  (* `isEmpty r` is `true` iff `nrows r = 0`. *)
  val isEmpty : t -> bool

  (* `schema r` returns `(columnName, colKind)` pairs in column order. *)
  val schema : t -> (string * RelCol.col_kind) list

  (* `colNames r` returns column names in schema order. *)
  val colNames : t -> string list

  (* `hasCol (r, name)` is `true` iff `name` is in `r`'s schema. *)
  val hasCol : t * string -> bool

  (* `colKind (r, name)` returns the `RelCol.col_kind` of `name` in `r`. *)
  val colKind : t * string -> RelCol.col_kind

  (* `colData (r, name)` returns the materialized `RelCol.col_data` for `name`. *)
  val colData : t * string -> RelCol.col_data

  (* `columns r` returns all materialized column vectors of `r`. *)
  val columns : t -> RelCol.col_data list

  (* `getCol c r` extracts non-null column `c` as an `'a vector`. *)
  val getCol : 'a RelCol.col -> t -> 'a vector

  (* `getColOpt c r` extracts nullable column `c` as an `'a option vector`. *)
  val getColOpt : 'a RelCol.col -> t -> 'a option vector

  (* `rowAt (r, i)` returns a zero-copy `row` handle for row `i` of `r`. *)
  val rowAt : t * int -> row

  (* `rowGet c r` extracts non-null column `c` from zero-copy `row` handle `r`. *)
  val rowGet : 'a RelCol.col -> row -> 'a

  (* `rowGetOpt c r` extracts nullable column `c` from zero-copy `row` handle `r`. *)
  val rowGetOpt : 'a RelCol.col -> row -> 'a option

  (* `limit n r` returns at most `n` rows of `r` (pushable to external backends). *)
  val limit : int -> t -> t

  (* `planOf r` returns the unoptimized logical plan of `r`. *)
  val planOf : t -> RelPlan.plan

  (* `optimizePlan r` returns the optimized physical plan of `r`. *)
  val optimizePlan : t -> RelPlan.plan

  (* `explain r` renders the optimized physical plan of `r` as text. *)
  val explain : t -> string

  (* `lastTelemetry r` returns backend execution telemetry from the last materialization of `r`. *)
  val lastTelemetry : t -> RelPlan.exec_telemetry

  (* ---- Functional Dependencies, Candidate Keys & Normalization ---- *)

  (* `fds r` returns the Darwen-propagated `FdSet.t` of `r`. *)
  val fds : t -> FdSet.t

  (* `keyCols r` returns synthesized minimal candidate keys of `r`. *)
  val keyCols : t -> string list list

  (* `addKey ks r` verifies uniqueness of `ks` and adds `ks -> *` to `r`'s FDs. *)
  val addKey : RelCol.any_col list -> t -> t

  (* `withFds f r` verifies `f` holds on `r` and attaches `f`. *)
  val withFds : FdSet.t -> t -> t

  (* `isSuperkey ks r` is `true` iff `ks` is a superkey under `fds r`. *)
  val isSuperkey : RelCol.any_col list -> t -> bool

  (* `bcnfNormalize r` decomposes `r` into lossless BCNF projections guided by `fds r`. *)
  val bcnfNormalize : t -> t list

  (* `rejectNaN r` reports whether `r` rejects `NaN` in key columns. *)
  val rejectNaN : t -> bool

  (* `withRejectNaN flag r` toggles strict `NaN` key rejection on `r`. *)
  val withRejectNaN : bool -> t -> t

  (* ---- Tier-1 Unordered Relational Algebra (0 Silent Safety Gaps) ---- *)

  (* `select pred r` filters rows of `r` satisfying `pred` and strengthens `fds` via Darwen hints. *)
  val select : bool RelExpr.t -> t -> t

  (* `filter pred r` is an alias for `select pred r`. *)
  val filter : bool RelExpr.t -> t -> t

  (* `project cols r` projects `r` onto `cols`, propagating `FdSet`.

     Raises: `ColumnNotFound` if a column is absent; `SchemaError` if `r` carried declared candidate keys/FDs and `cols` drops all candidate keys without an implied surviving key (use `projectDroppingKeys` for intentional lossy projections). *)
  val project : RelCol.any_col list -> t -> t

  (* `projectDroppingKeys cols r` projects `r` onto `cols` and deduplicates rows, explicitly permitting loss of declared candidate keys. *)
  val projectDroppingKeys : RelCol.any_col list -> t -> t

  (* `projectNames names r` projects `r` by column name list (enforcing key preservation like `project`). *)
  val projectNames : string list -> t -> t

  (* `dropCols names r` removes columns `names` from `r` (enforcing key preservation). *)
  val dropCols : string list -> t -> t

  (* `renameCols mapping r` bijectively renames columns according to `(oldName, newName)` pairs. *)
  val renameCols : (string * string) list -> t -> t

  (* `extend (c, e) r` appends a new derived column `c = e` to `r` and extends `fds`.

     Raises: `SchemaError` if a column named `RelCol.name c` already exists in `r` (use `withCol` to overwrite). *)
  val extend : 'a RelCol.col * 'a RelExpr.t -> t -> t

  (* `withCol (c, e) r` adds or replaces column `c = e` in `r`. *)
  val withCol : 'a RelCol.col * 'a RelExpr.t -> t -> t

  (* `withCols items r` adds or replaces multiple derived columns in one fused pass. *)
  val withCols : RelPlan.proj_item list -> t -> t

  (* `equijoin keys (l, r)` performs an inner equijoin on shared `keys` (unboxed fast paths; auto-dispatches cyclic chains to WCOJ). *)
  val equijoin : RelCol.any_col list -> t * t -> t

  (* `equijoinOn pairs (l, r)` performs an inner equijoin matching `(leftCol, rightCol)` pairs. *)
  val equijoinOn : (string * string) list -> t * t -> t

  (* `naturalJoin (l, r)` joins `l` and `r` on all identically named columns. *)
  val naturalJoin : t * t -> t

  (* `thetaJoin pred (l, r)` joins `l` and `r` on an arbitrary join predicate `pred`. *)
  val thetaJoin : bool RelExpr.t -> t * t -> t

  (* `leftJoin keys (l, r)` performs a left outer equijoin on `keys`. *)
  val leftJoin : RelCol.any_col list -> t * t -> t

  (* `rightJoin keys (l, r)` performs a right outer equijoin on `keys`. *)
  val rightJoin : RelCol.any_col list -> t * t -> t

  (* `fullJoin keys (l, r)` performs a full outer equijoin on `keys`. *)
  val fullJoin : RelCol.any_col list -> t * t -> t

  (* `semijoin keys (l, r)` returns rows of `l` matching at least one row of `r` on `keys`. *)
  val semijoin : RelCol.any_col list -> t * t -> t

  (* `antijoin keys (l, r)` returns rows of `l` matching no row of `r` on `keys`. *)
  val antijoin : RelCol.any_col list -> t * t -> t

  (* `product (l, r)` computes the Cartesian product of `l` and `r`.

     Raises: `SchemaError` if `l` and `r` share any column name (use `crossJoinWithSuffix` for automatic suffixing). *)
  val product : t * t -> t

  (* `crossJoinWithSuffix {leftSuffix, rightSuffix} (l, r)` computes the Cartesian product, disambiguating colliding column names with `leftSuffix` and `rightSuffix`. *)
  val crossJoinWithSuffix : {leftSuffix : string, rightSuffix : string} -> t * t -> t

  (* `divide (r, s)` computes exact relational division `r / s` (tuples in `cols(r) \ cols(s)` paired with every tuple of `s`). *)
  val divide : t * t -> t

  (* `union (l, r)` computes deduplicated set union of schema-compatible relations `l` and `r`. *)
  val union : t * t -> t

  (* `unionAll (l, r)` concatenates rows of `l` and `r` without deduplication. *)
  val unionAll : t * t -> t

  (* `intersect (l, r)` computes set intersection of `l` and `r`. *)
  val intersect : t * t -> t

  (* `difference (l, r)` computes set difference `l \ r`. *)
  val difference : t * t -> t

  (* `distinct r` removes duplicate rows from `r`. *)
  val distinct : t -> t

  (* `distinctOn cols r` keeps one representative row per unique combination of `cols`. *)
  val distinctOn : RelCol.any_col list -> t -> t

  (* ---- Grouping & Relational-OLAP Substrate (`GROUPING SETS`, `ROLLUP`, `CUBE`) ---- *)

  (* `groupBy keys aggs r` groups `r` by `keys` and computes `aggs` (propagating `keys -> aggs`). *)
  val groupBy : RelCol.any_col list -> RelExpr.agg list -> t -> t

  (* `aggAll aggs r` aggregates all rows of `r` into a single summary row. *)
  val aggAll : RelExpr.agg list -> t -> t

  (* `groupingSets sets aggs r` computes SQL `GROUPING SETS` over `sets` with Agarwal lattice-rollup scan sharing and `RelExpr.Agg.grouping` bitmasks. *)
  val groupingSets : RelCol.any_col list list -> RelExpr.agg list -> t -> t

  (* `rollup cols aggs r` computes hierarchical subtotals `(c1..ck), (c1..c{k-1}), ..., ()` (ROLAP hierarchy rollup substrate for `lib/cube`). *)
  val rollup : RelCol.any_col list -> RelExpr.agg list -> t -> t

  (* `cube cols aggs r` computes all `2^|cols|` multidimensional aggregate cuboids in one bottom-up lattice pass (bounded by `maxCubeDims = 12`). *)
  val cube : RelCol.any_col list -> RelExpr.agg list -> t -> t

  (* ---- Zero-Box Scalar Lookups & Adaptive Memoized Indexes ---- *)

  (* `lookup (c, v) r` returns the sub-relation of rows where `c = v` using a lazy memoized hash index. *)
  val lookup : 'k RelCol.col * 'k -> t -> t

  (* `lookupRow (c, v) r` returns `SOME row` for the first match without allocating an intermediate 1-row relation. *)
  val lookupRow : 'k RelCol.col * 'k -> t -> row option

  (* `lookupRows (c, v) r` returns all matching zero-copy `row` handles without materializing a sliced relation. *)
  val lookupRows : 'k RelCol.col * 'k -> t -> row list

  (* `lookupInt (c, k) r` is the unboxed zero-allocation fast path for `int` key probes (`B3`). *)
  val lookupInt : int RelCol.col * int -> t -> row list

  (* `lookupReal (c, k) r` is the unboxed fast path for `real` key probes under `OrdHash.realTotal`. *)
  val lookupReal : real RelCol.col * real -> t -> row list

  (* `lookupString (c, k) r` is the zero-box fast path for `string` key probes. *)
  val lookupString : string RelCol.col * string -> t -> row list

  (* `lookupDate (c, k) r` is the unboxed Rata Die fast path for `CivilDate.t` key probes. *)
  val lookupDate : CivilDate.t RelCol.col * CivilDate.t -> t -> row list

  (* `rangeLookup (c, lo, hi, bounds) r` returns the sub-relation with `c` in `[lo, hi]` using a lazy memoized ordered index. *)
  val rangeLookup : 'k RelCol.col * 'k option * 'k option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> t

  (* `rangeRows (c, lo, hi, bounds) r` returns matching zero-copy `row` handles in sorted key order without slicing intermediate frames (`B4`). *)
  val rangeRows : 'k RelCol.col * 'k option * 'k option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> row list

  (* `rangeInt (c, lo, hi, bounds) r` is the unboxed binary-search fast path for `int` range queries (`B4`). *)
  val rangeInt : int RelCol.col * int option * int option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> row list

  (* `buildHashIndex cols r` eagerly populates the memoized hash index on `cols`. *)
  val buildHashIndex : RelCol.any_col list -> t -> t

  (* `buildOrderedIndex c r` eagerly populates the memoized sorted/ordered index on `c`. *)
  val buildOrderedIndex : 'k RelCol.col -> t -> t

  (* `hasHashIndex (r, colNames)` reports whether a hash index on `colNames` is currently cached on `r`. *)
  val hasHashIndex : t * string list -> bool

  (* `hasOrderedIndex (r, colName)` reports whether an ordered index on `colName` is currently cached on `r`. *)
  val hasOrderedIndex : t * string -> bool

  (* ---- Tier-2 Ordered Relation, Fused Single-Pass Windowing & Unboxed `asofJoin` ---- *)

  (* `orderBy specs r` sorts `r` deterministically into an explicit Tier-2 `ordered` sequence. *)
  val orderBy : RelExpr.sort_spec list -> t -> ordered

  (* `toRel ord` forgets row order and converts `ord` back to a Tier-1 unordered relation. *)
  val toRel : ordered -> t

  (* `orderedNrows ord` returns the row count of `ord`. *)
  val orderedNrows : ordered -> int

  (* `orderedNcols ord` returns the column count of `ord`. *)
  val orderedNcols : ordered -> int

  (* `orderedColNames ord` returns column names of `ord`. *)
  val orderedColNames : ordered -> string list

  (* `orderedGetCol c ord` extracts non-null column `c` from `ord` in sequence order. *)
  val orderedGetCol : 'a RelCol.col -> ordered -> 'a vector

  (* `orderedGetColOpt c ord` extracts nullable column `c` from `ord` in sequence order. *)
  val orderedGetColOpt : 'a RelCol.col -> ordered -> 'a option vector

  (* `orderedHead n ord` returns the first `n` rows of `ord`. *)
  val orderedHead : int -> ordered -> ordered

  (* `orderedTail n ord` returns the last `n` rows of `ord`. *)
  val orderedTail : int -> ordered -> ordered

  (* `orderedSlice (start, len) ord` returns rows `[start .. start + len - 1]` of `ord`. *)
  val orderedSlice : int * int -> ordered -> ordered

  (* `window partBy orderSpecs specs r` evaluates all window specifications `specs` in a single fused pass per partition. *)
  val window : RelCol.any_col list -> RelExpr.sort_spec list -> RelExpr.win_spec list -> t -> ordered

  (* `windowOrdered partBy specs ord` evaluates `specs` over an already-ordered sequence `ord`. *)
  val windowOrdered : RelCol.any_col list -> RelExpr.win_spec list -> ordered -> ordered

  (* `asofJoin {by, on, direction} (leftOrd, rightOrd)` aligns each left row to the matching right key via unboxed binary search (`B9`). *)
  val asofJoin : {by : RelCol.any_col list, on : 'k RelCol.col,
                  direction : 'k RelExpr.asof_dir} -> ordered * ordered -> ordered

  (* ---- DataFrame Wrangling ---- *)

  (* `fillMissing (c, v) r` replaces missing cells in column `c` with constant `v`. *)
  val fillMissing : 'a RelCol.col * 'a -> t -> t

  (* `dropMissing r` removes every row containing any missing cell. *)
  val dropMissing : t -> t

  (* `dropMissingIn cols r` removes rows with any missing cell in `cols`. *)
  val dropMissingIn : RelCol.any_col list -> t -> t

  (* `pivot {index, columns, values, agg} r` reshapes long data into wide runtime-named columns using typed `pivot_agg`. *)
  val pivot : {index : RelCol.any_col list, columns : RelCol.any_col,
               values : RelCol.any_col, agg : pivot_agg} -> t -> t

  (* `melt {idVars, valueVars, varName, valName} r` unpivots wide columns `valueVars` into long `(varName, valName)` rows. *)
  val melt : {idVars : RelCol.any_col list, valueVars : RelCol.any_col list,
              varName : string, valName : string} -> t -> t

  (* `explode (listCol, outCol) r` unnests each non-empty list element of `listCol` into a row in `outCol`. *)
  val explode : 'a list RelCol.col * 'a RelCol.col -> t -> t

  (* `explodeOuter (listCol, outCol) r` unnests `listCol`, preserving empty/null lists as a single null row. *)
  val explodeOuter : 'a list RelCol.col * 'a RelCol.col -> t -> t

  (* `describe r` computes summary statistics for every column of `r`. *)
  val describe : t -> describe_row list

  (* `sample {n, seed} r` draws a deterministic seeded random sample of up to `n` rows via `lib/random`. *)
  val sample : {n : int, seed : int} -> t -> t

  (* `concat rs` vertically stacks schema-compatible relations `rs`. *)
  val concat : t list -> t

  (* `hstack rs` horizontally concatenates equal-length relations `rs` with disjoint column names. *)
  val hstack : t list -> t

  (* `pipe (x, f)` applies `f x` for left-to-right data pipelines. *)
  val pipe : 'a * ('a -> 'b) -> 'b
end
```

### `lib/relation` — `rel_record_sig.sml` (`REL_RECORD`)

```sml
(* Typed Standard ML record ingestion and export bridges (`RelRecord`)
   connecting static SML records to unboxed columnar `Rel.t` storage.

   Area: Databases *)
signature REL_RECORD =
sig
  (* Typed field descriptor mapping record type `'r` into a columnar `RelCol.col`. *)
  type 'r field

  (* `field c get` binds non-null record accessor `get : 'r -> 'a` to column witness `c`. *)
  val field : 'a RelCol.col -> ('r -> 'a) -> 'r field

  (* `fieldOpt c get` binds nullable record accessor `get : 'r -> 'a option` to column witness `c`. *)
  val fieldOpt : 'a RelCol.col -> ('r -> 'a option) -> 'r field

  (* `fromRecords fields rows` ingests an SML record list `rows` into an unboxed columnar `Rel.t`. *)
  val fromRecords : 'r field list -> 'r list -> Rel.t

  (* `fromRecordsWithKey keys fields rows` ingests `rows` into `Rel.t` while declaring and enforcing candidate key `keys`. *)
  val fromRecordsWithKey : RelCol.any_col list -> 'r field list -> 'r list -> Rel.t

  (* `toRecords decode r` materializes every row of `r` via zero-copy `Rel.row -> 'r` decoder `decode`. *)
  val toRecords : (Rel.row -> 'r) -> Rel.t -> 'r list

  (* `toRecordsOrdered decode ord` materializes every row of ordered sequence `ord` in order. *)
  val toRecordsOrdered : (Rel.row -> 'r) -> Rel.ordered -> 'r list
end
```

### `lib/relation` — `rel_table_sig.sml` (`REL_SCHEMA`, `REL_TABLE`)

```sml
(* Static row-schema parameter for `RelTableFn`, providing compile-time
   row-type safety backed by `Rel.t`'s columnar execution engine.

   Area: Databases *)
signature REL_SCHEMA =
sig
  (* Static SML record or ADT row type. *)
  type row

  (* Primary key type. *)
  type key

  (* Column field bindings mapping `row` to `Rel.t`. *)
  val fields : row RelRecord.field list

  (* Primary key column handle used for uniqueness and fast `lookup`. *)
  val keyCol : key RelCol.col

  (* Optional extra functional dependencies on `row`. *)
  val fds : FdSet.t

  (* `decode r` converts zero-copy `Rel.row` handle `r` back to `row`. *)
  val decode : Rel.row -> row
end

(* Sealed static-row table built over `Rel.t` by `RelTableFn`.

   Area: Databases *)
signature REL_TABLE =
sig
  (* Static SML row type. *)
  type row

  (* Static primary key type. *)
  type key

  (* Abstract typed table backed by `Rel.t`. *)
  type t

  (* Empty typed table. *)
  val empty : t

  (* `fromList rows` builds a key-checked typed table from `rows`. *)
  val fromList : row list -> t

  (* `toList tbl` materializes all rows of `tbl`. *)
  val toList : t -> row list

  (* `size tbl` returns the row count of `tbl`. *)
  val size : t -> int

  (* `lookup (k, tbl)` probes primary key `k` in `O(1)` amortized time via `Rel.lookupRow`. *)
  val lookup : key * t -> row option

  (* `select pred tbl` filters `tbl` by a pushable `RelExpr` predicate. *)
  val select : bool RelExpr.t -> t -> t

  (* `selectRow pred tbl` filters `tbl` by a typed SML predicate `pred : row -> bool`. *)
  val selectRow : (row -> bool) -> t -> t

  (* `union (a, b)` computes deduplicated set union of `a` and `b`. *)
  val union : t * t -> t

  (* `difference (a, b)` computes set difference `a \ b`. *)
  val difference : t * t -> t

  (* `toRel tbl` exposes the underlying `Rel.t` for arbitrary schema-changing joins, `groupBy`, `rollup`, and `RelSqlite` pushdown. *)
  val toRel : t -> Rel.t

  (* `fromRel r` validates schema and primary key compatibility and wraps `r` as a typed table. *)
  val fromRel : Rel.t -> t
end
```

### `lib/relation` — `rel_oltp_sig.sml` (`REL_OLTP`)

```sml
(* Persistent 16-way HAMT and AVL snapshot-isolated OLTP table engine with
   typed zero-exn row views, O(log n) single-row mutations, and O(log n + k)
   ordered range scans (`B11`).

   Area: Databases *)
signature REL_OLTP =
sig
  (* ---- Types ---- *)

  (* Persistent snapshot-isolated OLTP table indexed by a primary key. *)
  type t

  (* Opaque typed row handle (no raw `exn` exposed). *)
  type row

  (* Single cell assignment for constructing an OLTP row. *)
  type cell

  (* ---- Row & Cell Construction / Extraction ---- *)

  (* `cell (c, v)` binds non-null value `v` to column witness `c`. *)
  val cell : 'a RelCol.col * 'a -> cell

  (* `cellOpt (c, v)` binds optional value `v` to column witness `c`. *)
  val cellOpt : 'a RelCol.col * 'a option -> cell

  (* `get c r` extracts non-null column `c` from row `r`. *)
  val get : 'a RelCol.col -> row -> 'a

  (* `getOpt c r` extracts nullable column `c` from row `r`. *)
  val getOpt : 'a RelCol.col -> row -> 'a option

  (* ---- Table Construction & Conversion ---- *)

  (* `empty {cols, keyCols, fds, rejectNaN}` builds an empty persistent OLTP table. *)
  val empty : {cols : RelCol.any_col list, keyCols : RelCol.any_col list,
               fds : FdSet.t, rejectNaN : bool} -> t

  (* `fromRel keyCols r` indexes materialized relation `r` into a persistent OLTP table keyed by `keyCols`. *)
  val fromRel : RelCol.any_col list -> Rel.t -> t

  (* `toRel tbl` converts `tbl` back to an unboxed columnar `Rel.t`. *)
  val toRel : t -> Rel.t

  (* `size tbl` returns the row count of `tbl` in `O(1)` time. *)
  val size : t -> int

  (* `isEmpty tbl` is `true` iff `size tbl = 0`. *)
  val isEmpty : t -> bool

  (* `schema tbl` returns `(columnName, colKind)` pairs of `tbl`. *)
  val schema : t -> (string * RelCol.col_kind) list

  (* ---- Persistent O(log n) Point & Range Operations ---- *)

  (* `lookup (c, k) tbl` probes single-column primary key `c = k` in `O(log n)` time. *)
  val lookup : 'k RelCol.col * 'k -> t -> row option

  (* `lookupInt k tbl` is the unboxed fast path for single-column `int` primary keys. *)
  val lookupInt : int -> t -> row option

  (* `lookupKey cells tbl` probes a composite primary key given by `cells`. *)
  val lookupKey : cell list -> t -> row option

  (* `insert cells tbl` inserts a new row persistently, raising `Rel.KeyConflict` if the key already exists with a different payload. *)
  val insert : cell list -> t -> t

  (* `upsert cells tbl` inserts or replaces the row matching the primary key in `O(log n)` time. *)
  val upsert : cell list -> t -> t

  (* `insertWith merge cells tbl` inserts `cells`, or replaces an existing row with `merge (oldRow, newRow)` on key collision. *)
  val insertWith : (row * row -> cell list) -> cell list -> t -> t

  (* `delete (c, k) tbl` removes the row with single-column primary key `c = k` persistently. *)
  val delete : 'k RelCol.col * 'k -> t -> t

  (* `deleteInt k tbl` is the unboxed fast path for deleting an `int` primary key. *)
  val deleteInt : int -> t -> t

  (* `deleteKey cells tbl` removes the row matching composite primary key `cells`. *)
  val deleteKey : cell list -> t -> t

  (* `rangeLookup {col, lo, hi, inclusiveLo, inclusiveHi} tbl` scans rows in ascending primary-key order within `[lo, hi]` in `O(log n + k)` time. *)
  val rangeLookup : {col : 'k RelCol.col, lo : 'k option, hi : 'k option,
                     inclusiveLo : bool, inclusiveHi : bool} -> t -> row list
end
```

### `lib/relation` — `rel_wcoj_sig.sml` (`REL_WCOJ`)

```sml
(* CSR-flat sorted multi-column tries, Veldhuizen Leapfrog Triejoin (WCOJ) for
   AGM-optimal cyclic multi-way joins, and stratified semi-naive Datalog
   fixpoint evaluation.

   Area: Databases *)
signature REL_WCOJ =
sig
  (* ---- CSR-Flat Multi-Column Tries ---- *)

  (* Compact sorted multi-column trie over totally ordered values `'v`. *)
  type 'v trie

  (* Join atom pairing a trie with variable names for each trie level. *)
  type 'v atom

  (* `fromTuples {arity, ord, tuples}` builds a deduplicated CSR-flat trie of `arity`-tuples ordered by `ord`. *)
  val fromTuples : {arity : int, ord : 'v OrdHash.t, tuples : 'v vector list} -> 'v trie

  (* `toTuples tr` extracts all tuples of `tr` in lexicographic order. *)
  val toTuples : 'v trie -> 'v vector list

  (* `trieSize tr` returns the number of tuples in `tr`. *)
  val trieSize : 'v trie -> int

  (* `trieArity tr` returns the column count of `tr`. *)
  val trieArity : 'v trie -> int

  (* `permute (perm, tr)` reorders trie levels according to permutation `perm` (lazily cached per `tr`). *)
  val permute : int list * 'v trie -> 'v trie

  (* ---- Leapfrog Triejoin (WCOJ) ---- *)

  (* `atom (tr, vars)` binds trie `tr` to join variable names `vars`. *)
  val atom : 'v trie * string list -> 'v atom

  (* `wcoj {vars, atoms}` computes the AGM-optimal multi-way join over `atoms` in variable order `vars`. *)
  val wcoj : {vars : string list, atoms : 'v atom list} -> 'v trie

  (* `wcojCount {vars, atoms}` counts matching join tuples without materializing the output trie. *)
  val wcojCount : {vars : string list, atoms : 'v atom list} -> int

  (* `wcojRel {atoms, varOrder}` executes Leapfrog Triejoin directly across `Rel.t` relations, binding each relation's columns to `varOrder`. *)
  val wcojRel : {atoms : (string list * Rel.t) list, varOrder : string list} -> Rel.t

  (* ---- Stratified Semi-Naive Datalog ---- *)

  (* Datalog rule term: either a join variable or a constant `'v`. *)
  datatype 'v term =
      Var of string     (* Logic variable bound across body atoms. *)
    | Const of 'v       (* Ground constant value. *)

  (* Body literal (positive or stratified negated atom). *)
  datatype 'v literal =
      Pos of string * 'v term list   (* Positive relation atom `p(t1, ..., tk)`. *)
    | Neg of string * 'v term list   (* Stratified negated atom `not p(t1, ..., tk)`. *)

  (* Horn rule `head :- body`. *)
  type 'v rule = {
    headPred : string,        (* Derived IDB predicate name. *)
    headArgs : 'v term list,  (* Head arguments (range-restricted). *)
    body : 'v literal list    (* Conjunction of positive and stratified negative literals. *)
  }

  (* Evaluation statistics for a Datalog fixpoint run. *)
  type datalog_stats = {
    strata : int,     (* Number of stratification layers evaluated. *)
    iterations : int, (* Total semi-naive fixpoint iterations executed. *)
    ruleEvals : int   (* Total rule firings executed. *)
  }

  (* Raised on unstratifiable negative recursion or non-range-restricted rules. *)
  exception DatalogError of string

  (* `evalSemiNaive {ord, edb, rules, maxIters}` computes the minimal stratified model of `rules` over base relations `edb` using semi-naive delta evaluation.

     Raises: `DatalogError` on unstratifiable cycles, safety violations, or if `maxIters` is exceeded. *)
  val evalSemiNaive : {ord : 'v OrdHash.t, edb : (string * 'v trie) list,
                       rules : 'v rule list, maxIters : int}
                      -> (string * 'v trie) list * datalog_stats

  (* `transitiveClosure {edges, srcCol, dstCol, maxIters}` computes the transitive closure of directed edge relation `edges` directly over `Rel.t`. *)
  val transitiveClosure : {edges : Rel.t, srcCol : 'v RelCol.col,
                           dstCol : 'v RelCol.col, maxIters : int} -> Rel.t
end
```

### `lib/relation` — `rel_ivm_sig.sml` (`SEMIRING`, `K_REL`, `REL_IVM`)

```sml
(* Commutative semirings, K-relations (Bool sets, Nat bags, Z DBSP Z-sets,
   Tropical min-plus, Why provenance), and specialized unboxed integer-keyed
   DBSP incremental view maintenance views (`B10`, plus incremental cube
   refresh substrate for future `lib/cube`).

   Area: Databases *)
signature SEMIRING =
sig
  (* Semiring carrier / tuple weight type. *)
  type w

  (* Additive identity `0` (absent tuple). *)
  val zero : w

  (* Multiplicative identity `1` (unit tuple). *)
  val one : w

  (* `isZero x` is `true` iff `x = zero`. *)
  val isZero : w -> bool

  (* `add (x, y)` computes semiring union/projection sum `x + y`. *)
  val add : w * w -> w

  (* `mul (x, y)` computes semiring join product `x * y`. *)
  val mul : w * w -> w

  (* `equal (x, y)` tests semiring element equality. *)
  val equal : w * w -> bool

  (* `show x` formats `x` for diagnostics and provenance inspection. *)
  val show : w -> string
end

(* Functorized K-relation signature instantiated by `KRelFn`.

   Area: Databases *)
signature K_REL =
sig
  (* Tuple weight type from the parameter `SEMIRING`. *)
  type w

  (* Persistent weighted relation mapping tuples `'a` to non-zero weights `w`. *)
  type 'a rel

  (* `empty ord` creates an empty K-relation ordered by `ord`. *)
  val empty : 'a OrdHash.t -> 'a rel

  (* `fromList ord xs` builds a K-relation assigning weight `one` per occurrence in `xs`. *)
  val fromList : 'a OrdHash.t -> 'a list -> 'a rel

  (* `fromWeightedList ord kws` builds a K-relation from `(tuple, weight)` pairs, summing duplicates and pruning zeros. *)
  val fromWeightedList : 'a OrdHash.t -> ('a * w) list -> 'a rel

  (* `toWeightedList r` lists all non-zero `(tuple, weight)` entries in ascending order. *)
  val toWeightedList : 'a rel -> ('a * w) list

  (* `support r` lists all tuples with non-zero weight in `r`. *)
  val support : 'a rel -> 'a list

  (* `weight r x` returns the weight of `x` in `r` (or `zero` if absent). *)
  val weight : 'a rel -> 'a -> w

  (* `size r` returns the cardinality of `support r`. *)
  val size : 'a rel -> int

  (* `add (a, b)` computes pointwise K-relation sum `a + b`. *)
  val add : 'a rel * 'a rel -> 'a rel

  (* `select pred r` keeps tuples satisfying `pred` with unchanged weights. *)
  val select : ('a -> bool) -> 'a rel -> 'a rel

  (* `project outOrd f r` maps each tuple via `f` and sums weights of colliding projections. *)
  val project : 'b OrdHash.t -> ('a -> 'b) -> 'a rel -> 'b rel

  (* `equijoin spec (a, b)` joins `a` and `b` on `leftKey = rightKey`, multiplying matched tuple weights. *)
  val equijoin : {leftKey : 'a -> 'k, rightKey : 'b -> 'k, keyOrd : 'k OrdHash.t,
                  combine : 'a * 'b -> 'c, outOrd : 'c OrdHash.t} -> 'a rel * 'b rel -> 'c rel
end

(* Top-level IVM and semiring bundle exporting built-in semirings, generic DBSP
   Z-sets, and specialized unboxed integer-keyed incremental views (`B10`).

   Area: Databases *)
signature REL_IVM =
sig
  (* ---- Built-In Semirings ---- *)

  (* Boolean semiring `(bool, false, true, orelse, andalso)` recovering strict relational sets. *)
  structure BoolSemiring : SEMIRING where type w = bool

  (* Natural-number semiring over `int` with `+` and `op *` recovering SQL/DataFrame bags. *)
  structure NatSemiring : SEMIRING where type w = int

  (* Signed integer ring over `int` with `+` and `op *` powering DBSP Z-sets and incremental deltas. *)
  structure ZSemiring : SEMIRING where type w = int

  (* Min-plus tropical semiring for shortest-path and minimum-cost provenance. *)
  structure TropicalSemiring : SEMIRING

  (* Why-provenance witness-set semiring tracking lineage sets of source tuple tags. *)
  structure WhySemiring : SEMIRING

  (* ---- Generic DBSP Z-Set Incremental Operators ---- *)

  (* Signed Z-set relation (`int` weights). *)
  type 'a zrel

  (* Stateful indexed incremental join state maintaining `R` and `S` across delta streams. *)
  type ('a, 'b, 'k, 'c) join_state

  (* Stateful incremental integer group-sum state. *)
  type ('a, 'k, 'c) group_sum_state

  (* Stateful incremental real group-sum state. *)
  type ('a, 'k, 'c) group_sum_real_state

  (* Stateful incremental distinct threshold state. *)
  type 'a distinct_state

  (* `empty ord` creates an empty Z-set. *)
  val empty : 'a OrdHash.t -> 'a zrel

  (* `fromList ord xs` builds a Z-set with weight `+1` per element of `xs`. *)
  val fromList : 'a OrdHash.t -> 'a list -> 'a zrel

  (* `fromWeightedList ord kws` builds a Z-set from signed `(tuple, weight)` pairs. *)
  val fromWeightedList : 'a OrdHash.t -> ('a * int) list -> 'a zrel

  (* `toWeightedList r` returns all non-zero `(tuple, weight)` pairs in ascending order. *)
  val toWeightedList : 'a zrel -> ('a * int) list

  (* `support r` returns tuples with weight `> 0`. *)
  val support : 'a zrel -> 'a list

  (* `weight r x` returns the signed integer weight of `x` in `r`. *)
  val weight : 'a zrel -> 'a -> int

  (* `add (a, b)` computes `a + b`. *)
  val add : 'a zrel * 'a zrel -> 'a zrel

  (* `sub (a, b)` computes `a - b`. *)
  val sub : 'a zrel * 'a zrel -> 'a zrel

  (* `neg r` negates every weight in `r`. *)
  val neg : 'a zrel -> 'a zrel

  (* `select pred r` filters `r` linearly (`select (a + b) = select a + select b`). *)
  val select : ('a -> bool) -> 'a zrel -> 'a zrel

  (* `project outOrd f r` maps and sums colliding weights linearly. *)
  val project : 'b OrdHash.t -> ('a -> 'b) -> 'a zrel -> 'b zrel

  (* `distinct r` applies the threshold operator `w > 0 -> 1 | _ -> 0`. *)
  val distinct : 'a zrel -> 'a zrel

  (* `initJoin spec (r0, s0)` initializes stateful DBSP join maintenance and returns `(state, r0 |><| s0)`. *)
  val initJoin : {leftKey : 'a -> 'k, rightKey : 'b -> 'k, keyOrd : 'k OrdHash.t,
                  combine : 'a * 'b -> 'c, outOrd : 'c OrdHash.t}
                 -> 'a zrel * 'b zrel -> ('a, 'b, 'k, 'c) join_state * 'c zrel

  (* `stepJoin (st, dR, dS)` advances the join state by deltas `(dR, dS)` in `O(|dR| + |dS|)` probes, returning `(st', dOut)`. *)
  val stepJoin : ('a, 'b, 'k, 'c) join_state * 'a zrel * 'b zrel -> ('a, 'b, 'k, 'c) join_state * 'c zrel

  (* `initGroupSum spec r0` initializes incremental integer group-sum maintenance. *)
  val initGroupSum : {key : 'a -> 'k, keyOrd : 'k OrdHash.t, value : 'a -> int,
                      combine : 'k * int -> 'c, outOrd : 'c OrdHash.t}
                     -> 'a zrel -> ('a, 'k, 'c) group_sum_state * 'c zrel

  (* `stepGroupSum (st, dR)` updates the group-sum state with delta `dR` and emits output delta `dOut`. *)
  val stepGroupSum : ('a, 'k, 'c) group_sum_state * 'a zrel -> ('a, 'k, 'c) group_sum_state * 'c zrel

  (* `initGroupSumReal spec r0` initializes incremental `real` group-sum maintenance. *)
  val initGroupSumReal : {key : 'a -> 'k, keyOrd : 'k OrdHash.t, value : 'a -> real,
                          combine : 'k * real -> 'c, outOrd : 'c OrdHash.t}
                         -> 'a zrel -> ('a, 'k, 'c) group_sum_real_state * 'c zrel

  (* `stepGroupSumReal (st, dR)` updates the `real` group-sum state with delta `dR`. *)
  val stepGroupSumReal : ('a, 'k, 'c) group_sum_real_state * 'a zrel -> ('a, 'k, 'c) group_sum_real_state * 'c zrel

  (* `initDistinct ord r0` initializes incremental distinct threshold maintenance. *)
  val initDistinct : 'a OrdHash.t -> 'a zrel -> 'a distinct_state * 'a zrel

  (* `stepDistinct (st, dR)` computes the exact output delta of `distinct` under input delta `dR`. *)
  val stepDistinct : 'a distinct_state * 'a zrel -> 'a distinct_state * 'a zrel

  (* ---- Unboxed Integer-Keyed Columnar DBSP Fast Views (`B10` & `lib/cube` Refresh) ---- *)

  (* Specialized hash-bucketed integer-keyed incremental join + real-sum view (`B10 <500 ms` at 50k rows). *)
  type int_join_sum_view

  (* `initIntJoinSum spec (leftRel, rightRel)` initializes an unboxed integer-keyed incremental join-and-sum view directly from `Rel.t`. *)
  val initIntJoinSum : {leftKey : int RelCol.col, leftVal : real RelCol.col,
                        rightKey : int RelCol.col, rightGroup : int RelCol.col}
                       -> Rel.t * Rel.t -> int_join_sum_view * (int * real) list

  (* `stepIntJoinSum (view, leftIns, leftDel, rightIns, rightDel)` applies signed delta batches and returns updated `(groupKey, deltaSum)` pairs. *)
  val stepIntJoinSum : int_join_sum_view * Rel.t * Rel.t * Rel.t * Rel.t
                       -> int_join_sum_view * (int * real) list

  (* `snapshotIntJoinSum view` returns the current materialized `(groupKey, totalSum)` relation of `view`. *)
  val snapshotIntJoinSum : {groupCol : int RelCol.col, sumCol : real RelCol.col} -> int_join_sum_view -> Rel.t
end
```

### `lib/relation` — `rel_sqlite_sig.sml` (`REL_SQLITE`)

```sml
(* Demand-loaded `lib/sqlite` backend implementing `RelPlan.backend_source`
   with full SQL query pushdown (`WHERE`, `INNER`/`LEFT JOIN`, `GROUP BY`,
   `HAVING`, `ORDER BY`, `LIMIT`, `DISTINCT`), hybrid SQL+UDF predicate
   splitting, and bidirectional table export/import.

   Area: Databases *)
signature REL_SQLITE =
sig
  (* `backendSource (db, tableName, cols)` builds a pushdown-capable `RelPlan.backend_source` over SQLite table `tableName`. *)
  val backendSource : Sqlite.db * string * RelCol.any_col list -> RelPlan.backend_source

  (* `scanTable (db, tableName, cols)` wraps SQLite table `tableName` as a lazy database-backed `Rel.t` supporting full and hybrid SQL pushdown. *)
  val scanTable : Sqlite.db * string * RelCol.any_col list -> Rel.t

  (* `scanQuery (db, sql, cols)` wraps an arbitrary read-only SQL `SELECT` query as a lazy `Rel.t` (subquery pushdown). *)
  val scanQuery : Sqlite.db * string * RelCol.any_col list -> Rel.t

  (* `fromTable (db, tableName, cols)` eagerly reads all rows of SQLite table `tableName` into an in-memory `Rel.t`. *)
  val fromTable : Sqlite.db * string * RelCol.any_col list -> Rel.t

  (* `fromQuery (db, sql, cols)` eagerly executes `sql` on `db` and materializes the result into `Rel.t`. *)
  val fromQuery : Sqlite.db * string * RelCol.any_col list -> Rel.t

  (* `toTable (db, tableName, r)` creates or replaces SQLite table `tableName` with the schema and rows of `r`. *)
  val toTable : Sqlite.db * string * Rel.t -> unit

  (* `lastSql r` returns the generated SQL text from the last `RelSqlite` materialization of `r` (or `""` if in-memory). *)
  val lastSql : Rel.t -> string
end
```

### `lib/relation` — `rel_io_sig.sml` (`REL_IO`)

```sml
(* Demand-loaded CSV/TSV (`lib/csv`) and JSON/NDJSON (`lib/json`) ingestion
   and serialization bridges for `Rel.t`.

   Area: Databases *)
signature REL_IO =
sig
  (* ---- CSV / TSV (`lib/csv`) ---- *)

  (* `fromCsvString {schema, options} text` ingests RFC 4180 CSV `text` directly into unboxed columnar `Rel.t` via single-pass slice scanning. *)
  val fromCsvString : {schema : RelCol.any_col list, options : Csv.options} -> string -> Rel.t

  (* `fromCsvFile {schema, options} path` streams and ingests the CSV file at `path` into `Rel.t`. *)
  val fromCsvFile : {schema : RelCol.any_col list, options : Csv.options} -> string -> Rel.t

  (* `fromCsvInfer {options, sampleRows} text` infers column types automatically from up to `sampleRows` rows and ingests `text` into `Rel.t`. *)
  val fromCsvInfer : {options : Csv.options, sampleRows : int} -> string -> Rel.t

  (* `fromCsvFileInfer {options, sampleRows} path` infers column types and ingests the CSV file at `path` into `Rel.t`. *)
  val fromCsvFileInfer : {options : Csv.options, sampleRows : int} -> string -> Rel.t

  (* `toCsvString opts r` serializes `r` to RFC 4180 CSV text. *)
  val toCsvString : Csv.options -> Rel.t -> string

  (* `toCsvFile opts path r` writes `r` as RFC 4180 CSV text to `path`. *)
  val toCsvFile : Csv.options -> string -> Rel.t -> unit

  (* ---- JSON & NDJSON (`lib/json`) ---- *)

  (* `fromJson schema v` decodes a JSON array of objects `v` into `Rel.t` under `schema`. *)
  val fromJson : RelCol.any_col list -> Json.value -> Rel.t

  (* `fromJsonString schema text` parses JSON array text `text` into `Rel.t`. *)
  val fromJsonString : RelCol.any_col list -> string -> Rel.t

  (* `fromNdjson schema text` parses newline-delimited JSON objects into `Rel.t`. *)
  val fromNdjson : RelCol.any_col list -> string -> Rel.t

  (* `toJson r` encodes `r` as a JSON array of row objects. *)
  val toJson : Rel.t -> Json.value

  (* `toJsonString r` serializes `r` as compact JSON text. *)
  val toJsonString : Rel.t -> string

  (* `toNdjson r` serializes `r` as newline-delimited JSON objects. *)
  val toNdjson : Rel.t -> string
end
```

### `lib/relation` — `rel_fmt_sig.sml` (`REL_FMT`)

```sml
(* Demand-loaded `Pretty.doc` Unicode and ASCII tabular rendering for `Rel.t`,
   `Rel.ordered`, and `RelOltp.t`.

   Area: Databases *)
signature REL_FMT =
sig
  (* Semantic style role attached to `Pretty.doc` annotations. *)
  datatype role =
      RoleBorder   (* Box-drawing borders and separators. *)
    | RoleHeader   (* Column names. *)
    | RoleType     (* Column type tags and key/FD banner. *)
    | RoleNumber   (* Right-aligned numeric values. *)
    | RoleNull     (* Faint missing/null markers. *)
    | RoleText     (* Ordinary cell text. *)

  (* Table rendering budget and style options. *)
  type options = {
    maxRows : int,      (* Maximum rows displayed before eliding the middle with `...`. *)
    maxCols : int,      (* Maximum columns displayed before eliding trailing columns. *)
    maxCellWidth : int, (* Maximum display columns per cell before truncation. *)
    ascii : bool,       (* `true` for 7-bit ASCII borders (`+---+`), `false` for UTF-8 box drawing. *)
    showTypes : bool,   (* Show column kind row under headers. *)
    showFds : bool      (* Show candidate key / FD summary banner. *)
  }

  (* Default formatting options (`maxRows = 20`, `maxCols = 12`, `maxCellWidth = 32`, Unicode borders). *)
  val defaultOptions : options

  (* `toDoc opts r` lays out `r` as an annotated `role Pretty.doc`. *)
  val toDoc : options -> Rel.t -> role Pretty.doc

  (* `toString r` renders `r` to a plain string using `defaultOptions`. *)
  val toString : Rel.t -> string

  (* `toStringWith opts r` renders `r` to a plain string under `opts`. *)
  val toStringWith : options -> Rel.t -> string

  (* `orderedToDoc opts ord` lays out Tier-2 ordered sequence `ord` as a `role Pretty.doc`. *)
  val orderedToDoc : options -> Rel.ordered -> role Pretty.doc

  (* `orderedToString ord` renders `ord` using `defaultOptions`. *)
  val orderedToString : Rel.ordered -> string

  (* `oltpToDoc opts tbl` lays out persistent OLTP table `tbl` as a `role Pretty.doc`. *)
  val oltpToDoc : options -> RelOltp.t -> role Pretty.doc
end
```

### `lib/relation` — `rel_repl_sig.sml` (`REL_REPL`)

```sml
(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Rel.t`, `Rel.ordered`, and `RelOltp.t` activated upon
   `rune-repl --library relation` or `:load relation`.

   Area: Databases *)
signature REL_REPL =
sig
  (* Maximum rows printed by REPL table printers (default `20`). Display only. *)
  val maxRows : int ref

  (* Maximum columns printed by REPL table printers (default `12`). Display only. *)
  val maxCols : int ref

  (* Maximum cell width in terminal columns (default `32`). Display only. *)
  val maxCellWidth : int ref

  (* When `true`, render 7-bit ASCII borders instead of UTF-8 box drawing (default `false`). *)
  val ascii : bool ref

  (* When `true`, display column storage types under headers (default `true`). *)
  val showTypes : bool ref

  (* When `true`, display synthesized candidate keys and FDs in the table banner (default `true`). *)
  val showFds : bool ref

  (* `prettyRel depth r` formats `r` as a styled `Compiler.pretty` document reading the display refs above. *)
  val prettyRel : int -> Rel.t -> Compiler.pretty

  (* `prettyOrdered depth ord` formats `ord` as a styled `Compiler.pretty` document. *)
  val prettyOrdered : int -> Rel.ordered -> Compiler.pretty

  (* `prettyOltp depth tbl` formats `tbl` as a styled `Compiler.pretty` document. *)
  val prettyOltp : int -> RelOltp.t -> Compiler.pretty
end
```

---

## Detailed Milestones (`M0`–`M16`) & Repository Wiring

### `lib/csv/library.build` & `lib/relation/library.build` Layout

- **`lib/csv/library.build`:**
  ```sml
  (* Strict RFC 4180 CSV and TSV parser, writer, streaming fold, slice scanner,
     and schema inference (docs/plans/lib/relation.md, M1). *)
  requires collections end
  exports (signature CSV, structure Csv)
  annotate "demand" in
    csv_sig.sml
    csv.sml
  end
  ```
- **`lib/relation/library.build`:**
  ```sml
  (* Pure-SML '97 relational algebra, unboxed columnar DataFrames, relational-OLAP,
     pluggable SQL pushdown, OLTP HAMT/AVL, WCOJ/Datalog, and DBSP IVM
     (docs/plans/lib/relation.md, M2-M11). *)
  requires collections pretty random digest json calendar math rational sqlite csv end
  exports (signature ORD_HASH, structure OrdHash,
           signature FD_SET, structure FdSet,
           signature REL_COL, structure RelCol,
           signature REL_EXPR, structure RelExpr,
           signature REL_PLAN, structure RelPlan,
           signature REL, structure Rel,
           signature REL_RECORD, structure RelRecord,
           signature REL_SCHEMA, signature REL_TABLE, functor RelTableFn,
           signature REL_OLTP, structure RelOltp,
           signature REL_WCOJ, structure RelWcoj,
           signature SEMIRING, signature K_REL, signature REL_IVM,
           functor KRelFn, structure RelIvm,
           signature REL_SQLITE, structure RelSqlite,
           signature REL_IO, structure RelIo,
           signature REL_FMT, structure RelFmt,
           signature REL_REPL, structure RelRepl)
  annotate "demand" in
    ord_hash_sig.sml
    ord_hash.sml
    fd_set_sig.sml
    fd_set.sml
    rel_col_sig.sml
    rel_col.sml
    rel_expr_sig.sml
    rel_expr.sml
    rel_wcoj_core.sml
    rel_plan_sig.sml
    rel_plan.sml
    rel_opt.sml
    rel_exec.sml
    rel_sig.sml
    rel.sml
    rel_record_sig.sml
    rel_record.sml
    rel_table_sig.sml
    rel_table_fn.sml
    rel_oltp_sig.sml
    rel_oltp.sml
    rel_wcoj_sig.sml
    rel_wcoj.sml
    rel_ivm_sig.sml
    rel_ivm.sml
    rel_sqlite_sig.sml
    rel_sqlite.sml
    rel_io_sig.sml
    rel_io.sml
    rel_fmt_sig.sml
    rel_fmt.sml
    rel_repl_sig.sml
    rel_repl.sml
  end
  ```
  *(Notice `rel_wcoj_core.sml` is a small internal CSR `IntTrie` + Leapfrog kernel
  used by `rel_exec.sml` for automatic cyclic `WcojNode` execution without
  pulling in full stratified Datalog from `rel_wcoj.sml`!)*

### Milestone Execution Details

- **`M1` (`lib/csv`):** Implement `lib/csv/{library.build,README.md,csv_sig.sml,csv.sml}` with single-pass `Substring` `scanSlices`, DoS limits, and `tests/lib/csv/{csv.sml,props.sml}`. Verify `RUNE_LINT=2 bin/rune --basis-check --library csv`, `bin/runedoc --library csv`, and `>= 2x` throughput improvement over `experiments/relation/shared/csv.sml` on 500k rows.
- **`M2` (`lib/relation` headers + `OrdHash` + `FdSet`):** Land `lib/relation/{library.build,README.md}` and all 18 verbatim `*_sig.sml` files; port and harden `OrdHash` and `FdSet` with QuickCheck Armstrong/Darwen laws.
- **`M3` (`RelCol` + `RelExpr`):** Port `V8Col` and `V8Expr`, stripping all public `exn` boxing, adding `fromRealVector`/`toRealVector`, adding `Agg.filter`, `Agg.grouping`, `Order.withTolerance`, and `Win.{ntile,percentRank,cumeDist}`.
- **`M4` (`RelPlan` + `RelOpt` + `RelExec`):** Replace hardcoded `SqliteScan` with pluggable `backend_source`, add Agarwal single-pass lattice rollup for `GroupingSets`/`Rollup`/`Cube`, add GYO cyclic hypergraph detection -> `WcojNode` physical rewrite, and preserve `collect (optimize p) == collectUnoptimized p`.
- **`M5` (`Rel` Core + OLAP + Zero-Box Probes + Unboxed `asofJoin`):** Port `V8Rel`, enforce `C5`/`C6`/`C9` (`0` silent bugs), implement `groupingSets`/`rollup`/`cube` and typed `pivot_agg`, add zero-copy `Rel.row` and unboxed `lookupInt`/`lookupReal`/`lookupString`/`lookupDate`/`rangeRows`/`rangeInt` (`B3 <80 ms`, `B4 <35 ms`), and specialize unboxed `asofJoin` (`B9 <450 ms`).
- **`M6` (`RelRecord` + `RelTableFn`):** Implement `RelRecord` over zero-copy `Rel.row` and functor `RelTableFn` with static-schema lookup, pushable `select`, `selectRow`, and `toRel`/`fromRel`.
- **`M7` (`RelOltp`):** Port `V8Oltp` behind opaque `RelOltp.row` (`get`/`getOpt`, zero raw `exn`), verifying snapshot isolation and `B11 <60 ms` at 50k rows.
- **`M8` (`RelWcoj`):** Expose CSR `Trie`, `wcoj`, `wcojCount`, `wcojRel`, stratified semi-naive `Datalog` (`evalSemiNaive`), and `transitiveClosure`, sharing `rel_wcoj_core.sml` with `RelPlan`'s automatic `WcojNode`.
- **`M9` (`RelIvm` + `KRelFn`):** Ship `Bool`/`Nat`/`Z`/`Tropical`/`Why` semirings, `KRelFn`, generic stateful DBSP operators, and specialized unboxed `IntJoinSum` views hitting `B10 <500 ms` at 50k rows.
- **`M10` (`RelSqlite`):** Implement `RelSqlite.backendSource` over `lib/sqlite` with full SQL pushdown (`WHERE`/`INNER`/`LEFT JOIN`/`GROUP BY`/`HAVING`/`ORDER BY`/`LIMIT`/`DISTINCT`) + hybrid SQL/UDF splitting (`10/100k` pushdown, `<20k/100k` hybrid) passing 100k-row SQLite queries at `< 5 MiB` live heap under `--heap-limit 16777216`.
- **`M11` (`RelIo` + `RelFmt` + `RelRepl`):** Implement `RelIo` over `lib/csv` (`scanSlices` zero-copy typed ingest + `fromCsvInfer`) and `lib/json`/NDJSON; `RelFmt` over `lib/pretty`; `RelRepl` auto-registering `Compiler.addPrettyPrinter` hooks (`Rel.t`, `Rel.ordered`, `RelOltp.t`) with live `tests/repl/relation.in` transcript check.
- **`M12` (Unit, QuickCheck, Safety & Optimizer Suites):** Comprehensive `tests/lib/relation/` suite proving `0/10` silent bugs on `C1`–`C10`, Darwen `FdSet` soundness, relational/OLAP/lattice/WCOJ/DBSP QuickCheck laws, and `RelSqlite` pushdown telemetry.
- **`M13` (`bin/rune-external relconf`):** Wire `tests/runner/relconf.sml` into `tests/runner/external-main.sml` and `Makefile`, verifying `lib/csv` and `lib/relation` against live Python `csv`, `sqlite3` `3.45.1`, `numpy` `1.26.4`, `scipy` `1.11.4`, and `lib/sqlite`.
- **`M14` (Benchmarks & 16 MiB Bomb-Bound):** `tests/lib/relation/bench.sml` verifying every performance target (`B3 <80 ms`, `B4 <35 ms`, `B9 <450 ms`, `B10 <500 ms`, `B1_csv >=2x` faster than `V8`, automatic cyclic `WcojNode` vs. manual `RelWcoj`, core `-O2` compile time `<50%` of monolithic `V8`), plus `tests/runner/relation-bomb-bound.sml` (`relation/@bomb-bound` inside 16 MiB heap).
- **`M15` (Three `RuneOnly` Examples):** `examples/relation/{tpch_olap_and_sqlite_pushdown,financial_asof_and_plot,streaming_ivm_and_graph_wcoj}.{build,sml}` registered in `tests/runner/exampleprojects.sml` (`gate = RuneOnly`).
- **`M16` (Docs, Wiring & Sign-Off):**
  - Update [Makefile](../../../Makefile): add `csv` and `relation` to `REPL_LIBS`, `--library-docs` rules, `--library-page csv` and `--library-page relation`, and `EXTERNAL_SRCS` (`relconf.sml` + `--library csv --library relation`),
  - Update [tests/runner/tools.sml](../../../tests/runner/tools.sml): add `csv` and `relation` to `replLibs`, `libRelationBombBound` (`relation/@bomb-bound`), and library test dependencies,
  - Update [AGENTS.md](../../../AGENTS.md): list `lib/csv`, `lib/relation`, and `examples/relation/` under the Rune-only policy paragraph (leaving `tests/runner/libhosts.sml`, `rune.plan`, and `lib/compiler/` completely untouched!),
  - Run `make docs`, `make check-docs`, `bin/rune-test --tier test-lib`, `test-repl`, `cross/@examples`, `scenarios/install/rbc`, and `bin/rune-external relconf`, and append `## Outcome` to this roadmap.

---

## Outcome

Milestones `M1`–`M16` were completed on `2026-12-14` without modifying `lib/compiler/`, `lib/basis/`, `lib/plot/`, `rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`, or `tests/runner/libhosts.sml`.

### Delivered Artifacts

- **`lib/csv` (`M1`):** `lib/csv/{library.build,README.md,csv_sig.sml,csv.sml}` (strict RFC 4180 CSV/TSV parser/writer, streaming `foldString`/`foldFile`, zero-copy `Substring` `scanSlices`, DoS limits, `inferSchema`) and unit/property suites `tests/lib/csv/{csv,props}.sml`.
- **`lib/relation` (`M2`–`M12`):** `lib/relation/{library.build,README.md}`, all 15 `*_sig.sml` signature headers (18 signatures total), and 14 sealed structures + 2 functors across 33 demand-loaded `.sml` files (`OrdHash`, `FdSet`, `RelCol`, `RelExpr`, `RelWcojCore`, `RelPlan`, `RelOpt`, `RelExec`, `Rel`, `RelRecord`, `RelTableFn`, `RelOltp`, `RelWcoj`, `KRelFn`, `RelIvm`, `RelSqlite`, `RelIo`, `RelFmt`, `RelRepl`), plus suites `tests/lib/relation/{core,olap,oltp,wcoj,ivm,sqlite,props,safety,bench}.sml`.
- **Differential Oracle, Bounded-Heap Proof & Examples (`M13`–`M15`):** `tests/runner/relconf.sml` wired into `tests/runner/external-main.sml` and `Makefile`; `tests/runner/relation-bomb-bound.sml` wired into `tests/runner/tools.sml` (`lib/relation/@bomb-bound` in `libNightly`); and three `RuneOnly` examples under `examples/relation/{tpch_olap_and_sqlite_pushdown,financial_asof_and_plot,streaming_ivm_and_graph_wcoj}.{build,sml}` registered in `tests/runner/exampleprojects.sml`.
- **Repository Wiring, REPL Transcripts & Docs (`M16`):** `REPL_LIBS`, `docs_lib`, and `DOCS_OVERVIEW` in `Makefile`; `replLibs`, `exampleLibraries`, and `libNightly` in `tests/runner/tools.sml`; `tests/runner/components.tsv`; `AGENTS.md`; `tests/repl/library_csv.{in,expected}` and `tests/repl/library_relation.{in,expected}`; and generated documentation under `docs/lib/csv/` (18 files), `docs/lib/relation/` (76 files), and `docs/lib/README.md`.

### Verification Summary

- **Basis & Documentation Checks:** `bin/rune --library csv --basis-check` (`OK (311 files)`), `bin/rune --library relation --basis-check` (`OK (511 files)`), and `make DOCTOR=no BOOTHOST=mlton MLTON=/usr/bin/mlton check-docs` (`PASS 12 of 12 tests`).
- **Library, Example, REPL & Install Suites:** `lib/csv/*` (`csv`, `props`, `@check`, `@examples`), `lib/relation/*` (`core`, `olap`, `oltp`, `wcoj`, `ivm`, `sqlite`, `props`, `safety`, `bench`, `@check`, `@examples`, `@bomb-bound`), all 3 `lib/examples/relation/*` projects, `repl/{default,off,all,tier2}` (all 4 JIT modes), and `scenarios/install/rbc` (`6 of 6 tests`) all passed.
- **Component Registry Check:** `Components.check` on `tests/runner/components.tsv` across all 35,138 worktree paths reported `unmapped=0`, `ambiguous=0` (the `bin/rune-test run runner/components` wrapper itself failed only because `git ls-files` cannot read the worktree parent `.git` directory outside the sandbox).
- **Differential Oracle (`bin/rune-external relconf`):** `PASS relconf: 7 pass, 0 fail, 0 skipped (7 total)` across `csv/rfc4180-and-infer`, `rel/algebra-and-joins`, `rel/rolap-cube-rollup-grouping-sets`, `rel/windows-and-stats`, `rel/asof-join`, `rel/sqlite-pushdown`, and `rel/ivm-and-wcoj` against Python 3 (`csv`, `sqlite3`, `numpy`, `scipy`) and `lib/sqlite`.
- **16 MiB Bomb-Bound (`bin/runevm --heap-size 16777216 --heap-limit 16777216`):** `PASS relation-bomb-bound: 6/6 bombs bounded and 100k RelSqlite pushdown/hybrid maxLive=0.48 MiB (< 5.00 MiB) under 16 MiB heap limit` (`89.8 s` wall / `82.6 s` CPU under `bin/rune-test`).
- **Measured `-O2` Benchmarks (`tests/lib/relation/bench.sml --bench`, `bin/runevm --count`, compiled in `5.93 s` real / `5.23 s` user):**
  - `B1_csv RelIo.fromCsvString (fast, 500000x5)`: `1389.12 ms` (`< 2850.0 ms`, `4.10x` vs `5.7 s` baseline; `913,005,666` instrs, `354.33 MiB` alloc)
  - `B1_csv Csv.scanSlices (500000x5)`: `657.35 ms` (`8.67x` vs `5.7 s` baseline; `407,878,627` instrs, `228.88 MiB` alloc)
  - `B3 buildHashIndex (100000)` + `lookupInt probe-only (10000)`: `17.75 ms` + `6.16 ms` (`< 80.0 ms`; `23.91 ms` combined)
  - `B4 buildOrderedIndex (100000)` + `rangeInt query-only (1000x20)`: `3.03 ms` + `2.74 ms` (`< 35.0 ms`; `5.77 ms` combined)
  - `B9 asofJoin (100000x200000)`: `35.67 ms` (`< 450.0 ms`; `28,789,322` instrs, `2.30 MiB` alloc)
  - `B10 IntJoinSum (50000x10000+100d)`: `41.03 ms` (`< 500.0 ms`; `9,473,438` instrs, `9.31 MiB` alloc)
  - `B11 RelOltp (50000, 5000 ops)`: `33.01 ms` (`< 60.0 ms`; `7,450,308` instrs, `14.80 MiB` alloc)
  - `B7_auto_wcoj Rel.equijoin (tris=13800)`: `31.38 ms` (`17,896,163` instrs) vs `B7_manual RelWcoj.wcojRel (tris=13800)`: `35.69 ms` (`17,892,772` instrs)
  - Total `--bench` run: `7248.55 ms`, `3,016,289,332` VM instructions, `2,241,032,696` bytes (`81,074,672` objects).

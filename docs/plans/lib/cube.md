# Roadmap: Pure-SML '97 Multidimensional OLAP, Tri-Mode ROLAP/MOLAP/HOLAP Storage, SSAS/Mondrian MDX, What-If Writeback & XMLA 1.1 (`lib/cube`)

The relational library roadmap ([relation.md](relation.md), `D1`) established a
clean two-layer boundary between flat relational algebra / DataFrames / ROLAP
primitives (`lib/relation`) and full multidimensional OLAP & MDX (`lib/cube`).
`lib/relation` shipped four deliberate handoff hooks — closed relational-OLAP
operators (`Rel.groupingSets`, `Rel.rollup`, `Rel.cube` with Agarwal lattice
rollup, `RelExpr.Agg.grouping`, `RelExpr.Agg.filter`), the pluggable
`RelPlan.backend_source` pushdown protocol (with `RelSqlite` pushing 100k-row
SQLite queries inside `< 0.5 MiB` live heap), `RelIvm` DBSP incremental delta
views, and unboxed Rata Die `CivilDate.t` columns aligned with `lib/calendar`.

Building **strictly additively** on Rune's sealed pure-SML libraries
(`lib/relation`, `lib/calendar`, `lib/math`, `lib/rational`, `lib/sqlite`,
`lib/csv`, `lib/xml`, `lib/json`, `lib/pretty`, `lib/unicode`, `lib/digest`,
`lib/collections`) — while keeping `lib/relation/`, `lib/calendar/`,
`lib/sqlite/`, `lib/xml/`, `lib/json/`, `lib/compiler/`, `lib/basis/`,
`lib/plot/`, all compiler build plans (`rune.plan`, `runedoc.plan`,
`runeopt.plan`, `runeisa.plan`), and [libhosts.sml](../../../tests/runner/libhosts.sml)
**completely untouched** — this roadmap specifies **`lib/cube` (`Area: Databases`,
Rune-only, zero graphics, zero `_prim`, zero network daemons)**: a full
production multidimensional OLAP and MDX engine factored across **16 demand-loaded
sealed peer structures (`16` public signatures)**:

1. **Dual-Precision Values & Excel/SSAS Formatting (`CubeVal`):**
   Tagged `cell_val` unifying an unboxed `RealVector` fast path (`VReal`) for
   high-throughput analytics with first-class exact arbitrary-precision
   `Rational.t` (`VRational`) for zero-penny-drift financial P&L rollups and
   exact writeback allocation conservation, alongside `VInt64`, `VBool`,
   `VString`, `VDate`, explicit `Empty` with standard MDX empty-propagating
   arithmetic, structured `CellError` (`#DIV/0!`, `#CYCLE!`, `#VALUE!`, `#NUM!`,
   `#N/A`, `#LIMIT!`, `#ERR!`), Excel/SSAS 4-section `FORMAT_STRING` rendering,
   and explicit DoS resource limits (`CubeVal.limits`).
2. **Full Kimball / SSAS / Mondrian Dimensional Model & Calendar Time Intelligence (`CubeDim`, `CubeSchema`):**
   Multi-hierarchy dimensions supporting **balanced**, **ragged/skip-level**,
   and cycle-checked **parent-child** hierarchies with unary rollup operators
   (`+`, `-`, `*`, `/`, `~`, exact rational weights), role-playing clones
   (`OrderDate`/`ShipDate`), degenerate dimensions, snowflake join chains,
   **virtual/composite multi-cubes** over conformed dimensions, **all measure
   classes** (additive `Sum`/`Count`/`Min`/`Max`, non-additive `DistinctCount`/
   `Avg`/computed ratios, and **semi-additive** over Time: `FirstChild`,
   `LastChild`, `FirstNonEmpty`, `LastNonEmpty`, `AverageOfChildren`,
   `ByAccount`), SSAS intra-dimension **auto-exists** indexing, and a first-class
   **`lib/calendar` Time-Dimension generator** (`Gregorian`, `IsoWeek`, corporate
   `FiscalMonthly`, and retail `FiscalRetail445` calendars).
3. **Unified Tri-Mode ROLAP + MOLAP + HOLAP Storage, HRU Lattice Advisor & DBSP Refresh (`CubeStore`, `CubePlan`, `Cube`):**
   - **ROLAP (`ModeRolap`):** Batches multidimensional subcube coordinate
     requests onto `Rel.equijoin` + `Rel.groupingSets`/`rollup`/`cube` +
     `RelSqlite` SQL pushdown (avoiding N+1 single-cell probes).
   - **MOLAP (`ModeMolap`):** Surrogate-encoded compressed cuboids automatically
     choosing flat `DenseTile` (`RealVector` / `Rational.t vector`) vs.
     `SparseCsr` blocks, with **Harinarayan–Rajaraman–Ullman (1996) greedy
     benefit-per-byte cuboid lattice selection** under an explicit byte budget.
   - **HOLAP (`ModeHolap`):** Routes subcube batches to the cheapest covering
     materialized cuboid, falls through to ROLAP/`RelSqlite` for uncovered
     grains, **exports materialized cuboids back to `lib/relation` as a
     `RelPlan.backend_source`**, and supports **$O(|\Delta|)$ incremental cuboid
     refresh via `RelIvm`**.
4. **Dual Full-MDX & Typed SML Query Surface (`MdxAst`, `MdxParse`, `CubeQuery`, `CellSet`):**
   Complete SSAS 2005+ / Mondrian 4 MDX text parser, canonical round-trip
   printer, and pass-based evaluator — `SELECT` axes `0..N`, `NON EMPTY`,
   `HAVING`, subselects `FROM (SELECT ...)`, `WHERE` slicer, `WITH MEMBER` /
   `WITH SET` / `WITH CELL CALCULATION`, pass-based `CALCULATE`/`SCOPE`/
   `FREEZE`/`THIS` MDX scripts with `SOLVE_ORDER` precedence and `#CYCLE!`
   detection, `VisualTotals`, toggleable `DialectSsas` vs. `DialectMondrian3`
   compatibility mode, and ~100 standard MDX functions (including `lib/calendar`
   time intelligence and `lib/math` `Stats` regression/percentile functions) —
   paired with an idiomatic typed SML **`CubeQuery`** combinator DSL compiling
   to the exact same `MdxAst` / `CubePlan` IR and producing $N$-dimensional
   `CellSet.t` tensors with `CellSet.toRel` and `CellSet.toJson` bridges.
5. **Interactive Planning, Governance & Pure-Value Ecosystem Bridges (`CubeWriteback`, `CubeSecurity`, `CubeSchemaCodec`, `CubeXmla`, `CubeFmt`, `CubeRepl`):**
   `DRILLTHROUGH` returning `Rel.t` (pushable to `RelSqlite`), immutable
   persistent **what-if writeback/splashing** (`UPDATE CUBE` supporting all four
   SSAS allocation modes + custom weights, scenario fork/diff/merge/rollback,
   and exact `Rational.t` sum conservation), pure-value **role-based dimension
   and cell security** (`VisualTotals` vs. non-visual totals) + named
   **Perspectives**, demand-loaded **Mondrian 3/4 XML & JSON schema codecs**
   (`lib/xml`, `lib/json`), pure-value **XMLA 1.1 `Discover`/`Execute`/
   `MDDataSet`/`RowSet` dispatcher** (zero sockets), stacked multi-level
   Unicode/ASCII pivot cross-tabs (`CubeFmt` over `lib/pretty` + `lib/csv`),
   and automatic `Compiler.addPrettyPrinter` REPL hooks (`CubeRepl` in
   `REPL_LIBS`).

Written on 2026-12-15 on the `relation` branch directly atop the completed
`lib/csv` and `lib/relation` implementation ([relation.md](relation.md)). All
twelve architectural decisions (`D1`–`D12`) were resolved through a nine-branch
`/grill-me` design review, and **all 16 verbatim SML '97 signatures below were
materialized and verified live against `RUNE_LINT=2 bin/rune --library cube
--basis-check` (`OK`, `576` files) and `bin/runedoc --library cube --out`
(`0` errors, `0` warnings, `65` generated files)**.

What it rests on:

- **Completed relational & calendar foundations.** [relation.md](relation.md),
  [relation-evaluation.md](relation-evaluation.md),
  [lib/relation/library.build](../../../lib/relation/library.build),
  [rel_plan_sig.sml](../../../lib/relation/rel_plan_sig.sml),
  [rel_sig.sml](../../../lib/relation/rel_sig.sml),
  [rel_ivm_sig.sml](../../../lib/relation/rel_ivm_sig.sml),
  [rel_sqlite_sig.sml](../../../lib/relation/rel_sqlite_sig.sml),
  [calendar_system_sig.sml](../../../lib/calendar/calendar_system_sig.sml),
  [calendar_series_sig.sml](../../../lib/calendar/calendar_series_sig.sml),
  [xml_sig.sml](../../../lib/xml/xml_sig.sml),
  [json_sig.sml](../../../lib/json/json_sig.sml),
  [rational_sig.sml](../../../lib/rational/rational_sig.sml), and
  [math/library.build](../../../lib/math/library.build).
- **Repository integration infrastructure.** [Makefile](../../../Makefile),
  [AGENTS.md](../../../AGENTS.md),
  [tools.sml](../../../tests/runner/tools.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [external-main.sml](../../../tests/runner/external-main.sml),
  [components.tsv](../../../tests/runner/components.tsv), and
  [relconf.sml](../../../tests/runner/relconf.sml).
- **Literature & specifications.** Codd, Codd & Salley (1993, *Providing OLAP to
  User-Analysts*); Gray et al. (ICDE 1996 / DMKD 1997, *Data Cube*);
  Harinarayan, Rajaraman & Ullman (SIGMOD 1996, *Implementing Data Cubes
  Efficiently*); Agarwal et al. (VLDB 1996, *On the Computation of
  Multidimensional Aggregates*); Kimball & Ross (*The Data Warehouse Toolkit*,
  3rd ed.); Pedersen & Jensen (IEEE Computer 2001, *Multidimensional Database
  Technology*); Pedersen, Jensen & Dyreson (IS 2001, ragged & non-onto
  hierarchies); Spofford et al. (*MDX Solutions*, 2nd ed.); Microsoft OLE DB for
  OLAP / MDX 2005+ Specification (auto-exists, pass-based `SCOPE`/`FREEZE`,
  `SOLVE_ORDER`, `UPDATE CUBE` allocation modes); XML for Analysis (XMLA) 1.1
  Specification (`Discover` `MDSCHEMA_*`, `Execute`, `MDDataSet`, `RowSet`);
  Pentaho Mondrian 3/4 Schema & MDX Specification; Budiu et al. (VLDB 2023,
  DBSP Z-sets).
- **Live host reference oracles.** Always-available Python 3.12.3
  (`sqlite3` 3.45.1, `numpy` 1.26.4, `scipy` 1.11.4, plus an independent Python
  naive MDX reference evaluator) and Rune's sealed `lib/sqlite` + `lib/relation`,
  augmented by a bundled on-demand Java `MondrianBridge.java` compiled via host
  OpenJDK 21 (`javac`/`java`) against a user-provisioned Mondrian + `olap4j` +
  `sqlite-jdbc` classpath (`RUNE_MONDRIAN_DIR` / `--mondrian-dir` /
  `--mondrian-check`).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([cube.md](cube.md): `D1`–`D12`, tri-mode ROLAP/MOLAP/HOLAP & HRU specs, MDX pass evaluator & ~100-fn catalog, XMLA/Mondrian & `cubeconf` design, all 16 compiler- and `runedoc`-verified SML '97 signatures) | [relation.md](relation.md) | done 2026-12-15 |
| M1 | **`lib/cube` Skeleton, Sealed Headers & `CubeVal`**: `lib/cube/{library.build,README.md}`, all 16 verbatim `*_sig.sml` headers, and **`CubeVal`** (dual-precision `VReal`/`VRational`/`VInt64`/etc., `Empty` arithmetic, `CellError`, 4-section Excel/SSAS `FORMAT_STRING`, `defaultLimits`) | M0 | done 2026-12-15 |
| M2 | **`CubeDim` & `CubeSchema`**: surrogate-ID balanced, ragged, and cycle-checked parent-child hierarchies (DFS `(tin, tout)` intervals, unary `+`/`-`/`*`/`/`/`~`/rational weights), role-playing clones, intra-dimension auto-exists index, `lib/calendar` Time-Dimension generator (`Gregorian`, `IsoWeek`, `FiscalMonthly`, `FiscalRetail445`), and `CubeSchema` star/snowflake/virtual multi-cube + semi-additive + perspective validation | M1 | done 2026-12-15 |
| M3 | **`MdxAst`, `MdxParse` & `CubeQuery`**: complete recursive-descent/Pratt MDX parser (`SELECT`, subselects, `NON EMPTY`, `HAVING`, `WHERE`, `WITH MEMBER`/`SET`/`CELL CALCULATION`, `CALCULATE`/`SCOPE`/`FREEZE`/`THIS` scripts, `DRILLTHROUGH`, `UPDATE CUBE`, `&[key]` MUNs), canonical round-trip AST formatter, and typed SML `CubeQuery` combinator DSL | M1 | done 2026-12-15 |
| M4 | **`CellSet` & `CubeSecurity`**: $N$-dimensional `CellSet.t` tensor (`axis_pos`, `cell`, `exec_stats`, `toRel`, `toJson`) and pure-value `CubeSecurity` (role-based cube/measure/hierarchy grants, `VisualTotals` vs. non-visual totals, cell read/write predicates, Perspective projection) | M2, M3 | done 2026-12-15 |
| M5 | **`CubeStore` (MOLAP/HOLAP Cuboids, HRU Advisor & `RelIvm` Refresh)**: surrogate-encoded `DenseTile` (`RealVector`/`Rational.t`) & `SparseCsr` cuboids under `budgetBytes`, Harinarayan–Rajaraman–Ullman (1996) greedy benefit-per-byte lattice advisor, `covers`/`findBestCovering`, bidirectional `RelPlan.backend_source` export, and $O(|\Delta|)$ `RelIvm` DBSP delta refresh | M2 | done 2026-12-15 |
| M6 | **`CubeWriteback`**: immutable persistent what-if scenario overlays (`empty`, `fork`, `merge`, `diff`, `toRel`, `commitToSqlite`), all four SSAS `UPDATE CUBE` allocation modes (`UseEqualAllocation`, `UseEqualIncrement`, `UseWeightedAllocation`, `UseWeightedIncrement` + custom weights), exact `Rational.t` sum conservation, and `maxWritebackLeaves` DoS guard | M2, M3 | done 2026-12-15 |
| M7 | **`CubePlan` & ROLAP/HOLAP Execution Core**: subcube batch extraction (eliminating N+1 probes), ROLAP lowering to `Rel.equijoin` + `Rel.groupingSets`/`rollup`/`cube` + `RelSqlite` SQL pushdown, semi-additive time-boundary execution (`FirstChild`/`LastChild`/`FirstNonEmpty`/`LastNonEmpty`/`AverageOfChildren`/`ByAccount`), parent-child unary-operator rollup, HOLAP covering-cuboid routing, and `CubePlan.explain`/`toDoc` | M4, M5 | done 2026-12-15 |
| M8 | **Full MDX Evaluator, Pass-Based `SCOPE`/`SOLVE_ORDER` & Standard Function Library (`Cube`)**: complete `Cube` facade + internal `cube_eval.sml` & `cube_mdx_fns.sml` (~100 MDX functions: set ops, hierarchy navigation, `lib/calendar` time intelligence, `lib/math` `Stats` regression/percentiles, `VisualTotals`, subselects, `DialectSsas` auto-exists vs. `DialectMondrian3` mode, `SCOPE`/`FREEZE`/`THIS` + `SOLVE_ORDER` passes + `#CYCLE!` detection, `DRILLTHROUGH` -> `Rel.t`, `UPDATE CUBE`, `slice`/`drillDown`/`rollUp`, `catalog`) | M6, M7 | done 2026-12-15 |
| M9 | **`CubeSchemaCodec` (Mondrian 3/4 XML & JSON)**: demand-loaded `<Schema>` parser/emitter over `lib/xml` (star cubes, virtual cubes, dimensions, hierarchies, closures, measures, calculated members, roles) + RFC 8259 JSON schema codec over `lib/json`, enforcing `maxSchemaBytes` and `maxXmlDepth` | M2 | done 2026-12-15 |
| M10 | **`CubeXmla` (Pure-Value XMLA 1.1 Protocol)**: demand-loaded SOAP 1.1 XMLA `Discover` (all 11 `MDSCHEMA_*`/`DBSCHEMA_*`/`DISCOVER_*` rowsets) & `Execute` (`MDDataSet` multi-axis XML, `RowSet` drillthrough XML, SOAP Faults) over `lib/xml` with zero network daemon | M8, M9 | done 2026-12-15 |
| M11 | **`CubeFmt` & `CubeRepl`**: demand-loaded stacked multi-level Unicode/ASCII pivot cross-tab layout (`role Pretty.doc`), `FORMAT_STRING` cell styling, `toCsvString` (`lib/csv`), and `CubeRepl` auto-registering `Compiler.addPrettyPrinter` hooks (`Cube.t`, `CellSet.t`, `MdxAst.statement`, `CubePlan.t`) with live `tests/repl/library_cube.{in,expected}` transcript check | M8 | done 2026-12-15 |
| M12 | **Unit, Property & Tri-Mode Equivalence Suites (`tests/lib/cube/`)**: `core`, `dim_time`, `mdx`, `script_scope`, `storage_hru`, `writeback_sec`, `xmla_codec`, `fmt_repl`, and `props` QuickCheck suites proving `ROLAP = MOLAP = HOLAP`, HRU budget & covering soundness, `RelIvm` refresh = rebuild, exact `Rational.t` writeback conservation, `SOLVE_ORDER` determinism, security `VisualTotals`, and MDX/XML/XMLA roundtrips | M8, M9, M10, M11 | done 2026-12-15 |
| M13 | **External Differential Oracle Runner (`bin/rune-external cubeconf` + `MondrianBridge.java`)**: `tests/runner/cubeconf.sml` wired into `external-main.sml` & `Makefile` verifying `lib/cube` across 8 groups against Python 3 reference evaluator + SQLite 3.45.1 star SQL + `numpy`/`scipy` MDX stats + `--no-oracle` offline mode, plus bundled `tests/runner/mondrian_bridge/MondrianBridge.java` auto-detecting `RUNE_MONDRIAN_DIR`/`--mondrian-dir` (graceful `SKIP` unless `--mondrian-check`) | M12 | done 2026-12-15 |
| M14 | **Performance Benchmarks & 16 MiB Bomb-Bound (`tests/lib/cube/bench.sml`, `cube/@bomb-bound`)**: `-O2 --count` benchmark suite verifying HOLAP vs. ROLAP speedup (`>= 5x`), dense/sparse MOLAP latency, parent-child P&L rollup, `RelIvm` incremental refresh (`>= 10x` vs. rebuild on 1% delta), writeback splashing, and core compile-time isolation, plus `tests/runner/cube-bomb-bound.sml` (6 bomb classes + 100k SQLite HOLAP `< 5 MiB` live heap under 16 MiB cap) | M12 | done 2026-12-15 |
| M15 | **Three Standalone `RuneOnly` Examples (`examples/cube/`)**: (1) `retail_445_fiscal_holap`, (2) `corporate_pnl_writeback`, (3) `multicube_hru_ivm_and_plot` (piping `CellSet.toRel` into `lib/plot` SVG/PNG), wired into `tests/runner/exampleprojects.sml` | M10, M11 | done 2026-12-15 |
| M16 | **Full `runedoc` Docs, Repo Wiring & Final Sign-Off**: `docs/lib/cube/`, refreshed `docs/lib/README.md`, `Makefile` / `tests/runner/{tools.sml,components.tsv,external-main.sml}` / `AGENTS.md` wiring (keeping `lib/relation/`, `lib/compiler/`, `libhosts.sml`, and `*.plan` untouched), `make check-docs`, `--tier test-lib`, `test-repl`, `bin/rune-test components`, `bin/rune-external cubeconf`, `lib/cube/@bomb-bound`, and `## Outcome` | M13, M14, M15 | done 2026-12-15 |

```mermaid
flowchart TD
  M0["M0: Verified Roadmap & 16 Sigs"]
  M1["M1: Headers + CubeVal"]
  M2["M2: CubeDim + CubeSchema"]
  M3["M3: MdxAst + MdxParse + CubeQuery"]
  M4["M4: CellSet + CubeSecurity"]
  M5["M5: CubeStore (MOLAP/HRU/RelIvm)"]
  M6["M6: CubeWriteback (UPDATE CUBE)"]
  M7["M7: CubePlan + ROLAP/HOLAP Core"]
  M8["M8: Cube + Full MDX/SCOPE Eval"]
  M9["M9: CubeSchemaCodec (Mondrian/JSON)"]
  M10["M10: CubeXmla (XMLA 1.1)"]
  M11["M11: CubeFmt + CubeRepl"]
  M12["M12: Unit, QuickCheck & Tri-Mode Suites"]
  M13["M13: bin/rune-external cubeconf + MondrianBridge"]
  M14["M14: Bench Suite & 16 MiB Bomb-Bound"]
  M15["M15: 3 RuneOnly Examples"]
  M16["M16: runedoc Docs, Wiring & Sign-Off"]

  M0 --> M1
  M1 --> M2
  M1 --> M3
  M2 --> M4
  M3 --> M4
  M2 --> M5
  M2 --> M6
  M3 --> M6
  M2 --> M9
  M4 --> M7
  M5 --> M7
  M6 --> M8
  M7 --> M8
  M8 --> M10
  M9 --> M10
  M8 --> M11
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

- Right after `M1`, **`M2` (`CubeDim`/`CubeSchema`)** and **`M3` (`MdxAst`/`MdxParse`/`CubeQuery`)** proceed fully in parallel.
- Once `M2` and `M3` land, four independent workstreams fan out simultaneously: **`M4` (`CellSet`/`CubeSecurity`)**, **`M5` (`CubeStore` MOLAP/HRU/`RelIvm`)**, **`M6` (`CubeWriteback`)**, and **`M9` (`CubeSchemaCodec` Mondrian XML/JSON)**.
- Once `M8` seals core `Cube` + MDX evaluation, **`M10` (`CubeXmla`)** and **`M11` (`CubeFmt`/`CubeRepl`)** run in parallel.
- Once `M12` verifies correctness and tri-mode equivalence, **`M13` (`cubeconf`)**, **`M14` (`bench` + 16 MiB `cube/@bomb-bound`)**, and **`M15` (`examples/cube/*`)** execute in parallel before `M16`.

---

## Architectural Decisions (`D1`–`D12`)

```mermaid
flowchart BT
  deps["lib/relation, lib/calendar, lib/math, lib/rational, lib/sqlite, lib/csv, lib/pretty, lib/unicode, lib/digest, lib/collections (untouched)"]
  xml_json["lib/xml, lib/json (untouched)"]
  val["CubeVal (CUBE_VAL)"]
  dim["CubeDim (CUBE_DIM)"]
  sch["CubeSchema (CUBE_SCHEMA)"]
  ast["MdxAst (MDX_AST)"]
  prs["MdxParse (MDX_PARSE)"]
  qry["CubeQuery (CUBE_QUERY)"]
  cs["CellSet (CELL_SET)"]
  sec["CubeSecurity (CUBE_SECURITY)"]
  sto["CubeStore (CUBE_STORE)"]
  wb["CubeWriteback (CUBE_WRITEBACK)"]
  pln["CubePlan (CUBE_PLAN)"]
  cub["Cube (CUBE)"]
  cod["CubeSchemaCodec (CUBE_SCHEMA_CODEC)"]
  xmla["CubeXmla (CUBE_XMLA)"]
  fmt["CubeFmt (CUBE_FMT)"]
  repl["CubeRepl (CUBE_REPL)"]
  ex["examples/cube (3 RuneOnly apps + lib/plot)"]

  deps --> val
  val --> dim
  dim --> sch
  val --> ast
  ast --> prs
  ast --> qry
  dim --> cs
  ast --> cs
  sch --> sec
  ast --> sec
  sch --> sto
  sch --> wb
  ast --> wb
  sto --> pln
  sch --> pln
  cs --> cub
  sec --> cub
  sto --> cub
  wb --> cub
  pln --> cub
  prs --> cub
  qry --> cub
  sch --> cod
  xml_json --> cod
  cub --> xmla
  cod --> xmla
  xml_json --> xmla
  cub --> fmt
  fmt --> repl
  xmla --> ex
  fmt --> ex
```

### `D1` — Strictly Additive Layered Architecture Over `lib/relation` (`0` Upstream Edits)
`lib/cube` adds ONLY `lib/cube/`, `tests/lib/cube/`, `tests/runner/cubeconf.sml`,
`tests/runner/mondrian_bridge/MondrianBridge.java`,
`tests/runner/cube-bomb-bound.sml`, `tests/repl/library_cube.{in,expected}`,
`examples/cube/`, `docs/lib/cube/`, and the minimal wiring lines in `Makefile`,
`tests/runner/{tools.sml,exampleprojects.sml,external-main.sml,components.tsv}`,
`docs/lib/README.md`, and `AGENTS.md`. It makes **zero edits** to
`lib/relation/`, `lib/calendar/`, `lib/sqlite/`, `lib/xml/`, `lib/json/`,
`lib/compiler/`, `lib/basis/`, `lib/plot/`, any `*.plan` file, or
`tests/runner/libhosts.sml`. All four hooks prepared in `lib/relation`
(`Rel.groupingSets`/`rollup`/`cube`, `RelPlan.backend_source`, `RelIvm`,
`RelSqlite`) are consumed as-is.

### `D2` — Demand-Loaded 16-Signature Peer Architecture (`annotate "demand"`)
Following `lib/relation`'s proven compile-time isolation pattern, `lib/cube`
places every signature and implementation module in an `annotate "demand"`
block. In particular:
- Programs querying cubes via SML (`Cube`, `CubeQuery`, `CellSet`) never pull in
  `lib/xml`, `CubeSchemaCodec`, `CubeXmla`, `CubeFmt`, or `CubeRepl`.
- Unexported internal engine files (`cube_rolap.sml`, `cube_molap.sml`,
  `cube_mdx_fns.sml`, `cube_eval.sml`) sit inside the demand block right before
  the sealed structures that use them (`CubeStore`, `CubePlan`, `Cube`),
  keeping the public API surface focused at exactly 16 sealed structures.
- All public signatures are opaque (`:>`) and expose zero raw `exn` boxing.

### `D3` — Full Kimball / SSAS / Mondrian Dimensional Model
`lib/cube` supports the complete enterprise dimensional taxonomy rather than
single-fact balanced star cubes only:
- **Hierarchies:** multiple hierarchies per dimension; **balanced**, **ragged /
  skip-level** (`hideEmpty`), and cycle-checked **parent-child** hierarchies
  with unary operators (`+`, `-`, `*`, `/`, `~`, and exact `Rational.t` custom
  rollup weights).
- **Dimensions:** conformed shared dimensions, zero-copy **role-playing** clones
  (`CubeDim.asRole`), **degenerate** dimensions sourced directly from fact
  columns, and normalized **snowflake** join chains.
- **Multi-Cube / Virtual Cubes:** a single `CubeSchema.cube_def` hosts one or
  more `measure_group`s joined over conformed dimensions (e.g., Sales +
  Inventory + Budget), honoring `ignoreUnrelatedDims`.
- **Measure Classes:** additive (`Sum`, `Count`, `Min`, `Max`), non-additive
  (`DistinctCount`, `Avg` via tracked `(sum, count)` pairs, calculated ratios),
  and **semi-additive** over Time (`FirstChild`, `LastChild`, `FirstNonEmpty`,
  `LastNonEmpty`, `AverageOfChildren`, `ByAccount`).
- **Native `lib/calendar` Time-Dimension Generator:** `CubeDim.buildTimeDimension`
  generates full dimension hierarchies and backing `Rel.t` tables directly from
  `CalendarSystem.system` (`Gregorian`, `IsoWeek`, `FiscalMonthly`,
  `FiscalRetail445` 4-4-5/4-5-4/5-4-4) with `time_level_role` tags powering MDX
  `YTD`, `QTD`, `MTD`, `WTD`, `PeriodsToDate`, `ParallelPeriod`,
  `OpeningPeriod`, and `ClosingPeriod`.

### `D4` — Dual-Precision Cell Values & SSAS/Excel `FORMAT_STRING`
`CubeVal.cell_val` provides two coexisting numeric tiers:
- **`PrecReal` (`VReal`):** Stored in unboxed `RealVector.vector` tiles inside
  MOLAP cuboids and `RelCol.real` columns inside ROLAP for maximum analytical
  throughput.
- **`PrecRational` (`VRational` over `lib/rational`):** Stored as canonical
  exact `Rational.t` for financial/accounting measures, P&L unary-operator
  rollups, and exact `UPDATE CUBE` writeback splashing with **zero penny drift**.
- **`PrecInt64` (`VInt64`):** Exact 64-bit integer counts and quantities.
- Missing cells are represented explicitly as `Empty` (distinct from `0` and
  `0.0`), and formula failures stay localized per cell as `VError of cell_error`
  (`#DIV/0!`, `#CYCLE!`, `#VALUE!`, `#NUM!`, `#N/A`, `#LIMIT!`, `#ERR!`) rather
  than aborting an entire `CellSet`.

### `D5` — Unified Tri-Mode ROLAP / MOLAP / HOLAP Engine + HRU Advisor + `RelIvm`
Every `Cube.t` can be switched transparently among `ModeRolap`, `ModeMolap`,
and `ModeHolap` via `Cube.withMode` while preserving exact semantic equivalence
(`executeMdx (withMode ModeHolap c) q == executeMdx (withMode ModeRolap c) q ==
executeMdx (withMode ModeMolap c) q`):
- **ROLAP** compiles batched subcube queries onto `Rel.equijoin` +
  `Rel.groupingSets`/`rollup`/`cube` + `RelSqlite` SQL pushdown.
- **MOLAP** builds surrogate-encoded cuboids automatically switching between
  stride-indexed `DenseTile` and compressed `SparseCsr` based on fill density,
  guided by **Harinarayan–Rajaraman–Ullman (1996)** greedy benefit-per-byte
  selection under an explicit byte budget (`budgetBytes`).
- **HOLAP** routes subcube requests to the smallest covering materialized cuboid
  in `CubeStore`, falls back to ROLAP/`RelSqlite` when uncovered, exposes
  cuboids back to `lib/relation` via `CubeStore.toBackendSource : ... ->
  RelPlan.backend_source`, and updates additive cuboids in $O(|\Delta|)$ via
  `Cube.applyDelta` backed by `RelIvm`.

### `D6` — Dual First-Class Query Surface: Full MDX Text Language + Typed SML `CubeQuery` DSL
Users can author queries either as standard MDX strings (`MdxParse` +
`Cube.executeMdx`) or via type-checked SML combinators (`CubeQuery` +
`Cube.query`). Both lower to the exact same `MdxAst.select_query` IR and flow
through the same `CubePlan` subcube batcher and pass evaluator, guaranteeing
100% behavioral parity and zero duplicated evaluation logic.

### `D7` — SSAS 2005+ / Mondrian 4 Semantics with Toggleable Mondrian 3 Compatibility
Default execution (`DialectSsas`) implements modern SSAS 2005+ / Mondrian 4
semantics:
- Case-insensitive bracketed MUN resolution (`[Dim].[Hier].[Level].[Member]`),
  shorthand resolution (`[Dim].[Member]`), and `&[key]` natural-key lookup
  (including composite keys `&[k1]&[k2]`).
- **Intra-dimension auto-exists:** pairs of members from distinct hierarchies
  of the same dimension (e.g., `([Geo].[Country].[France], [Geo].[City].[Tokyo])`)
  are pruned via `CubeDim.autoExistsValid` before cell evaluation.
- Pass-based `CALCULATE;` / `SCOPE(...); THIS = ...; FREEZE(...); END SCOPE;`
  cube scripts layered with `WITH MEMBER` / `WITH CELL CALCULATION` ordered by
  `SOLVE_ORDER` and guarded by active-coordinate cycle detection (`#CYCLE!`).
- Standard MDX `Empty` arithmetic (`Empty + x = x`, `Empty * x = Empty`,
  `Empty / Empty = Empty`, non-empty `x / 0 = VError DivByZero`).
- Switching to `DialectMondrian3` (`Cube.withDialect`) disables SSAS
  auto-exists (restoring classic Mondrian 3 Cartesian intra-dimension behavior)
  so live differential checks against Mondrian 3 match without artificial
  workarounds.

### `D8` — Batched Subcube Evaluation (No N+1 Cell Probes)
Evaluating cells naively one coordinate at a time would trigger thousands of
redundant `RelSqlite` queries or columnar scans. Before evaluating axis cells,
`CubePlan` extracts the minimal set of **batched `subcube_req`s** covering the
axis cross-product, slicer tuple, `NON EMPTY` measure behaviors, and
calculated-member leaf dependencies. Each batch executes as **one** MOLAP
cuboid scan, **one** `Rel.groupingSets`/`rollup`/`cube` pass, or **one** pushed
SQLite `SELECT ... JOIN ... WHERE ... GROUP BY ...` query, populating a
query-local coordinate hash cache before pass-based calculated-member and
`SCOPE` evaluation runs in memory.

### `D9` — Immutable Persistent What-If Writeback & Splashing (`UPDATE CUBE`)
`CubeWriteback.scenario` represents what-if edits as an immutable persistent
map from leaf surrogate coordinates to signed deltas (`CubeVal.cell_val`).
`UPDATE CUBE` supports all four standard SSAS allocation policies
(`USE_EQUAL_ALLOCATION`, `USE_EQUAL_INCREMENT`, `USE_WEIGHTED_ALLOCATION`,
`USE_WEIGHTED_INCREMENT`, plus custom `BY weightExpr`). Base facts are never
mutated; branching (`fork`), comparing (`diff : scenario * scenario -> Rel.t`),
and rolling back are $O(1)$ persistent operations. Under `PrecRational`,
allocated leaf deltas satisfy exact mathematical conservation
($\sum_{i=1}^k \delta_i = \Delta_{\text{target}}$) with zero rounding residual.

### `D10` — Pure-Value Role Security (`VisualTotals`) & Named Perspectives
`CubeSecurity.role` and `CubeSchema.perspective_def` are pure immutable values
attached via `Cube.withRole` / `Cube.withPerspective` (or passed per request to
`CubeXmla.dispatch`). When `visualTotals = true` on a `hierarchy_grant`, parent
members dynamically re-aggregate over authorized descendant leaves only; when
`visualTotals = false`, parent members display unrestricted database totals
while unauthorized children stay hidden. Cell read/write MDX predicates emit
`VError SecurityDenied` (`#N/A`) on unauthorized reads and raise
`CubeWriteback.WritebackError` on unauthorized writes.

### `D11` — Pure-Value Mondrian XML, JSON & XMLA 1.1 Codecs (Zero Sockets) + Pivot Formatting & REPL
Following Rune's pure-protocol libraries (`lib/lsp`, `lib/dap`, `lib/jsonrpc`),
`CubeSchemaCodec` (Mondrian 3/4 XML + JSON) and `CubeXmla` (SOAP 1.1 XMLA 1.1
`Discover` + `Execute` + `MDDataSet` + `RowSet`) operate purely on strings and
`Xml.document`/`Json.value` values with zero TCP/HTTP sockets, making them
100% deterministic and unit-testable inside the sandbox. `CubeFmt` renders
stacked multi-level Unicode/ASCII pivot grids over `lib/pretty` (plus RFC 4180
CSV via `lib/csv`), and `CubeRepl` registers automatic `Compiler.addPrettyPrinter`
hooks in `REPL_LIBS`.

### `D12` — Rune-Only Policy, 16 MiB Bounded-Heap Discipline & Four-Tier Verification
Like `lib/relation`, `lib/sqlite`, `lib/calendar`, `lib/finance`, and
`lib/realinf`, `lib/cube` is Rune-only (`tests/runner/libhosts.sml` untouched).
Every parser, cuboid builder, MDX evaluator, and writeback allocator enforces
`CubeVal.limits` and is gated by a 16 MiB bounded-heap suite
(`lib/cube/@bomb-bound`). Conformance is checked across four tiers:
1. Unit + QuickCheck algebraic laws (`tests/lib/cube/`),
2. `bin/rune-external cubeconf` live differential oracle (Python 3 reference
   evaluator + SQLite 3.45.1 star SQL + `numpy`/`scipy` MDX stats + `--no-oracle`
   + bundled on-demand `MondrianBridge.java` auto-detecting `RUNE_MONDRIAN_DIR`
   / `--mondrian-dir` and strictly gating under `--mondrian-check`),
3. `-O2 --count` performance benchmarks (`tests/lib/cube/bench.sml`),
4. Three standalone `RuneOnly` examples under `examples/cube/`.

---

## Technical Specifications & Algorithmic Core

### 1. Surrogate Dimensional Representation, Parent-Child Closure & Auto-Exists

Every compiled `CubeDim.hierarchy` assigns dense integer surrogate IDs
$0, 1, \dots, M-1$ in DFS pre-order (with `0` reserved for `[All]` when
`hasAll = true`) and stores compact parallel arrays/vectors:
- `parent : int vector` (`~1` for root),
- `depth : int vector`,
- `tin : int vector` and `tout : int vector` (Euler DFS entry/exit timestamps,
  giving $O(1)$ ancestor testing: $u$ is an ancestor of $v$ iff
  $\text{tin}[u] \le \text{tin}[v] \le \text{tout}[u]$),
- `childOffsets : int vector` and `childIds : int vector` (CSR adjacency for
  zero-allocation `children` iteration),
- `levelOffsets : int vector` and `levelMembers : int vector` (CSR per-level
  member order for $O(1)$ `levelMembers` and `Lag`/`Lead`),
- `unaryOp : unary_op vector` and precomputed **effective leaf closure** for
  parent-child hierarchies: for any ancestor $u$ and leaf $v$ with path
  $u = p_0 \to p_1 \to \dots \to p_k = v$ carrying additive/weighted operators
  $w_i \in \{+1, -1, 0, q_i\}$ (`OpPlus` $\mapsto +1$, `OpMinus` $\mapsto -1$,
  `OpIgnore` $\mapsto 0$, `OpWeight q` $\mapsto q$), the signed leaf weight is:
  $$W(u, v) = \prod_{i=1}^{k} w_i \in \mathbb{Q}$$
  Non-linear unary operators (`OpMul`, `OpDiv`) evaluate bottom-up in exact
  post-order over direct children so parent-child custom rollups match SSAS
  order-of-operations semantics.
- **Cycle rejection:** `buildParentChild` runs Kahn/DFS 3-color cycle detection
  and enforces `maxDepth`, raising `CubeDim.DimError` on any cycle or depth
  overflow before a `hierarchy` value can be constructed.
- **Ragged hierarchies (`buildRagged`):** When `hideEmpty = true`, null or
  empty-string intermediate level keys are skipped cleanly so a leaf links
  directly to its nearest non-empty ancestor while retaining accurate depth and
  ancestor navigation.
- **Intra-dimension auto-exists (`autoExistsValid`):** For a dimension with
  hierarchies $H_1, \dots, H_k$ built over a shared dimension table of $N$ rows,
  `makeDimension` records for each hierarchy $H_j$ and member $m \in H_j$ the
  sorted row-ID bitset (or compact sorted `int vector`) of dimension rows
  mapping to $m$. Testing whether $(m_1, \dots, m_r)$ co-exists intersects those
  sorted row sets in $O(\min_i |S_i|)$ (and caches leaf-pair validity for
  fast repeated `CrossJoin` pruning under `DialectSsas`).
- **Native `lib/calendar` Time-Dimension generator (`buildTimeDimension`):**
  Iterates every civil day $d \in \text{range}$ (bounded by `DateRange`),
  computes `CalendarSystem.bucketOf (system, g) d` for every requested grain
  $g \in \text{grains}$ (supporting `Gregorian`, `IsoWeek`, `FiscalMonthly`,
  and `FiscalRetail445` 52/53-week retail calendars), preserves chronological
  order via `CalendarSystem.compareBucket`, labels each level with its exact
  `time_level_role` (`TimeYears`, `TimeHalfYears`, `TimeQuarters`, `TimeMonths`,
  `TimeWeeks`, `TimeDays`), and emits both the compiled `CubeDim.dimension` and
  a join-ready `Rel.t` dimension table keyed by unboxed Rata Die `RelCol.date`.

### 2. Dual-Precision `CellVal`, MDX Empty Arithmetic & `FORMAT_STRING`

Arithmetic promotion in `CubeVal` follows two strict invariants:
1. **Exactness preservation:** Combining `VRational` with `VRational` or
   `VInt64` stays exact `VRational`; combining `VInt64` with `VInt64` uses exact
   `Int64` (promoting to `VRational` on division); combining with `VReal`
   promotes to `VReal`. Any `VError e` propagates immediately (left-to-right).
2. **Standard MDX `Empty` semantics:**

| Operation | `(Empty, Empty)` | `(Empty, x)` | `(x, Empty)` | `(x, 0)` (non-empty `x`) |
|---|---|---|---|---|
| `add` (`+`) | `Empty` | `x` | `x` | `x` |
| `sub` (`-`) | `Empty` | `-x` | `x` | `x` |
| `mul` (`*`) | `Empty` | `Empty` | `Empty` | `0` |
| `divide` (`/`) | `Empty` | `Empty` | `Empty` | `VError DivByZero` (`#DIV/0!`) |
| `neg` (unary `-`) | `Empty` | `-x` | — | — |
| `coalesceEmpty` | `Empty` | `x` | `x` | `x` |
| Comparisons (`=`, `<`, `>`) | `Empty = Empty` is `true`; `Empty = 0` is `true` in MDX numeric comparison, while `IsEmpty(0)` is `false` | coerce `Empty` as `0` in numeric compare | coerce `Empty` as `0` | ordinary numeric order |

**SSAS / Excel `FORMAT_STRING` engine (`CubeVal.parseFormat` / `formatVal`):**
Supports named presets (`"Standard"`, `"Currency"`, `"Fixed"`, `"Percent"`,
`"Scientific"`, `"Yes/No"`, `"True/False"`, `"Short Date"`, `"ISO Date"`) and
custom semicolon-delimited 1-to-4-section patterns
`positive;negative;zero;empty`:
- Numeric tokens: `0` (mandatory digit), `#` (optional digit), `.` (decimal),
  `,` (thousands grouping and trailing `/1000` scaling), `%` (`*100` + `%`),
  `E+00`/`E-00` scientific notation, quoted literals `"..."`, escaped chars
  `\c`, and currency/sign symbols (`$`, `(`, `)`, `-`, `+`, ` `).
- Rational formatting converts exact `Rational.t` directly to exact decimal
  digits using scaled `IntInf` half-away-from-zero rounding (never passing
  through binary64 `real`), preventing `$0.01` rounding discrepancies on
  financial totals.

### 3. Unified ROLAP / MOLAP / HOLAP Execution, HRU Greedy Lattice & `RelIvm`

#### A. ROLAP Subcube Batch Compiler (`cube_rolap.sml`)
Given a batched `CubePlan.subcube_req` for measure group $G$:
1. Start from `factRel` (`Rel.t` for `FactRel`, or `RelSqlite.scanTable` for
   `FactSqlite`).
2. Attach only the dimension/snowflake tables referenced by `cuboidId` or
   `dimFilters` (`Rel.equijoinOn`), pushing dimension key `IN (...)` filters
   down **before** the star join so `RelSqlite` translates the entire filtered
   star join + `GROUP BY` into a single pushed SQLite query whenever `FactSqlite`
   is active (keeping 100k-fact queries well under `5 MiB` live heap).
3. Emit aggregation specs per measure:
   - Additive `PrecReal`: `RelExpr.Agg.{sum,count,min,max}`,
   - Additive `PrecRational`: `RelExpr.Agg.fold` accumulating exact `Rational.t`
     sums/min/max without `real` conversion,
   - Non-additive `AggDistinctCount`: `RelExpr.Agg.countDistinct`,
   - `AggAvg`: fused `(sum, countNonNull)` pair so parent rollups stay exact,
   - **Semi-additive over Time** (`AggFirstChild`, `AggLastChild`,
     `AggFirstNonEmpty`, `AggLastNonEmpty`, `AggAvgOfChildren`, `AggByAccount`):
     evaluate at the finest grain along the Time dimension (grouping by
     `nonTimeDims ++ [timeLeafKey]` via additive `Sum` across non-time
     dimensions), then reduce chronologically over each requested Time member's
     descendant range in `CubeDim` order (`FirstChild`/`LastChild` pick the
     boundary slot even if empty; `FirstNonEmpty`/`LastNonEmpty` scan to the
     first/last non-empty time slice; `AverageOfChildren` averages non-empty
     child slices; `AggByAccount` dispatches per member's `account_type`
     property).
4. When multiple granularities of the same dimension set appear in one query
   (e.g., `[Region]` + `[All]` subtotals on axes), batch them into a single
   `Rel.groupingSets` / `Rel.rollup` / `Rel.cube` call with `RelExpr.Agg.grouping`
   so `lib/relation`'s Agarwal lattice rollup shares one scan!

#### B. MOLAP Surrogate Cuboid Layouts (`cube_molap.sml`)
Each materialized cuboid `c` in `CubeStore` corresponds to one node
$v = [(d_1, \ell_1), \dots, (d_k, \ell_k)]$ of the multidimensional aggregation
lattice (sorted by dimension role name; `[]` is the 0D apex `[All]` cuboid).
Let $C_i$ be the cardinality of dimension $d_i$ at level $\ell_i$, $P = \prod_i C_i$
the Cartesian cell capacity, and $R$ the actual non-empty cell count:
- **`DenseTile` (chosen when $P \le \text{maxDenseCells}$ and $R / P \ge \text{denseThreshold}$):**
  Stores a stride table `[s_1, ..., s_k]`, a packed `Word8Vector` presence
  bitmap, and per-measure contiguous unboxed `RealVector.vector` (`PrecReal`),
  `Int64.int vector` (`PrecInt64`), or `Rational.t vector` (`PrecRational`).
  Point probes run in $O(k)$ integer arithmetic with **zero allocation** and
  **zero hashing**.
- **`SparseCsr` (chosen otherwise):**
  Stores surrogate coordinate tuples sorted lexicographically in flat parallel
  `int vector` columns plus a compact open-addressed hash directory mapping
  packed tuple hashes to row indices, paired with unboxed measure vectors.
  Point probes run in $O(1)$ expected time and parent rollups scan only the
  matching contiguous prefix range.
- **Covering partial order (`CubeStore.covers`):** Cuboid $u$ covers requested
  cuboid $q$ ($u \succeq q$) iff for every $(d, \ell_q) \in q$, there exists
  $(d, \ell_u) \in u$ with $\ell_u \ge \ell_q$ (at least as fine-grained on
  every required dimension, so every member of $u$ maps uniquely up to its
  ancestor at $\ell_q$ via `CubeDim.ancestors`). Note: `covers` is enabled ONLY
  for **additive** measures (`Sum`/`Count`/`Min`/`Max`) and `Avg` (via stored
  `(sum, count)` pairs); `DistinctCount` and semi-additive measures require an
  exact-grain cuboid or fall back to ROLAP.

#### C. Harinarayan–Rajaraman–Ullman (1996) Greedy Cuboid Lattice Selection (`CubeStore.adviseHru`)
Given dimensions $d_1, \dots, d_m$ with level cardinalities (top-down from
`[All]` depth $0$ to leaf depth $L_i$), the product lattice $\mathcal{L}$ has
candidate cuboids $v \in \mathcal{L}$ ordered by $u \succeq v$ ("$u$ can answer
$v$"), with estimated cardinality bounded by the standard birthday-problem /
product estimator:
$$\widehat{\text{rows}}(v) = \min\!\left(N_{\text{base}},\; \left\lceil N_{\text{base}} \cdot \left(1 - \left(1 - \frac{1}{\prod_i C_{i, v_i}}\right)^{N_{\text{base}}}\right) \right\rceil\right)$$
and estimated byte cost $\text{cost}(v) = \widehat{\text{rows}}(v) \cdot \text{bytesPerCell}$
(capped when $|\mathcal{L}|$ is large by pruning to the top-ranked frontier).
Starting from the selected set $S = \{v_{\text{top}}\}$ (the base fact grain of
cost $N_{\text{base}}$), each greedy iteration chooses the unselected cuboid
$v \notin S$ fitting within the remaining byte budget
($\text{bytes}(S) + \text{cost}(v) \le \text{budgetBytes}$) maximizing
**benefit per byte**:
$$B(v, S) = \sum_{\substack{w \in W \\ v \succeq w}} \text{weight}(w) \cdot \max\!\left(0,\; C_S(w) - \widehat{\text{rows}}(v)\right), \qquad v^* = \arg\max_{v \notin S} \frac{B(v, S)}{\max(1, \text{cost}(v))}$$
where $C_S(w) = \min_{u \in S,\, u \succeq w} \widehat{\text{rows}}(u)$ is the
cheapest currently selected cuboid answering workload node $w \in W$. Iteration
stops when $|S| = \text{maxCuboids}$, the byte budget is full, or
$B(v^*, S) \le 0$.

#### D. Bidirectional `RelPlan.backend_source` Export & `RelIvm` Incremental Refresh
- **`CubeStore.toBackendSource`:** Wraps any materialized cuboid `c` as a
  `RelPlan.BackendSource` supporting `pushFilter`, `pushProject`, `pushLimit`,
  and `pushGroupBy` (using `c`'s internal surrogate columns and measure
  vectors). A `lib/relation` query (`Rel.fromBackend`) can therefore join or
  filter a pre-aggregated `lib/cube` cuboid directly inside `RelPlan.optimize`.
- **`CubeStore.applyDelta` / `Cube.applyDelta`:** Given signed fact batches
  `(insertions, deletions)` for a measure group:
  - Additive `AggSum` / `AggCount` / `AggAvg` cuboids update in
    $O(|\text{insertions}| + |\text{deletions}|)$ by projecting each delta row's
    dimension keys up to the cuboid's level coordinates via `CubeDim.ancestors`
    and applying signed DBSP Z-set accumulation (`+v` for insertions, `-v` for
    deletions, dropping cells whose count reaches `0`), backed by `RelIvm`'s
    Z-set / `IntJoinSum` delta semantics.
  - Non-invertible measures (`AggMin`, `AggMax`, `AggDistinctCount`) or
    semi-additive cuboids mark affected cells/cuboids dirty and re-derive cleanly
    from the updated base fact source when deletions touch an extremum, ensuring
    `applyDelta` ALWAYS equals full `refresh`.

### 4. MDX Language Specification, Pass-Based `SCOPE`/`SOLVE_ORDER` Evaluator & ~100-Function Library

#### A. Grammar & Lexical Rules (`MdxParse`)
- Case-insensitive keywords (`SELECT`, `FROM`, `WHERE`, `WITH`, `MEMBER`, `SET`,
  `CELL`, `CALCULATION`, `FOR`, `AS`, `ON`, `NON`, `EMPTY`, `HAVING`,
  `DIMENSION`, `PROPERTIES`, `CELL`, `SOLVE_ORDER`, `FORMAT_STRING`,
  `NON_EMPTY_BEHAVIOR`, `CALCULATION_PASS_NUMBER`, `CALCULATION_PASS_DEPTH`,
  `CONDITION`, `DRILLTHROUGH`, `MAXROWS`, `FIRSTROWSET`, `RETURN`, `UPDATE`,
  `CUBE`, `USE_EQUAL_ALLOCATION`, `USE_EQUAL_INCREMENT`,
  `USE_WEIGHTED_ALLOCATION`, `USE_WEIGHTED_INCREMENT`, `BY`, `CALCULATE`,
  `SCOPE`, `END`, `FREEZE`, `THIS`, `CREATE`, `CASE`, `WHEN`, `THEN`, `ELSE`,
  `AND`, `OR`, `XOR`, `NOT`, `IS`, `NULL`, `TRUE`, `FALSE`).
- Bracketed identifiers `[Name With ]] Escaped]`, key references `&[key]` and
  composite `&[k1]&[k2]`, single/double-quoted strings with `''` escaping,
  `--` / `//` line comments and `/* ... */` block comments.
- Full operator precedence (highest to lowest): `.` property/method -> `:` range
  -> unary `+`/`-` -> `^` -> `*` / `/` (overloaded `*` as `CrossJoin` on set
  operands!) -> `+` / `-` -> `=`, `<>`, `<`, `<=`, `>`, `>=`, `IS` -> `NOT` ->
  `AND` -> `OR` / `XOR`.
- Strict recursion depth guard (`maxXmlDepth`) on parenthesized expressions,
  nested `SCOPE` blocks, and subselects `FROM (SELECT ...)`.

#### B. Pass-Based Evaluation Semantics (`SCOPE`, `FREEZE`, `SOLVE_ORDER`, Cycle Detection)
Each cell evaluation runs in a deterministic coordinate context `ctx` mapping
every hierarchy of the cube to its current `CubeDim.member_id` (initialized from
axis tuple + slicer tuple + cube/role default members):
1. **Pass 0 (Base Storage + Writeback Overlay):** Look up base coordinate in the
   pre-fetched subcube batch (ROLAP/MOLAP/HOLAP), apply any active
   `CubeWriteback.scenario` leaf/rollup delta, and apply `CubeSecurity`
   `VisualTotals` / cell read predicates.
2. **Cube Script Passes (`CALCULATE; SCOPE(...); THIS = ...; FREEZE(...);`):**
   Compiled sequentially into ordered pass layers. A `SCOPE(subcube)` restricts
   enclosed assignments (`THIS = expr` or `(tuple) = expr`) to coordinates
   matching the subcube predicate; `FREEZE(subcube)` snapshots the current pass
   values for matching coordinates so later passes read the frozen value without
   re-triggering subsequent overrides.
3. **Calculated Members & `WITH CELL CALCULATION` (`SOLVE_ORDER`):**
   When a coordinate contains multiple calculated members (e.g., a calculated
   measure `[Measures].[MarginPct]` at `SOLVE_ORDER = 10` intersecting a
   calculated time member `[Date].[YoYGrowth]` at `SOLVE_ORDER = 5`), the
   evaluator selects the **highest `SOLVE_ORDER`** rule (tie-breaking: query
   `WITH CELL CALCULATION` > query `WITH MEMBER` > schema `calcMembers` > script
   `SCOPE`, then axis order `COLUMNS` before `ROWS`).
4. **Cycle & Depth Protection:** An immutable active-evaluation coordinate stack
   records `(coordKey, activeRuleId)` pairs. Re-entering an identical
   `(coordKey, activeRuleId)` immediately returns `VError (Cycle ruleName)`
   (`#CYCLE!`); exceeding `limits.maxRecursionDepth` returns
   `VError (LimitExceeded "maxRecursionDepth")` (`#LIMIT!`).

#### C. Complete Standard MDX Function Library (~100 Functions in `cube_mdx_fns.sml`)

| Category | Standard MDX Functions & Postfix Properties |
|---|---|
| **Set Construction & Algebra (24)** | `{...}`, `:`, `CrossJoin` (`*`), `NonEmpty`, `NonEmptyCrossJoin`, `Filter`, `Order` (`ASC`/`DESC`/`BASC`/`BDESC`), `Hierarchize` (`POST`), `Union` (`ALL`), `Intersect` (`ALL`), `Except` (`ALL`), `Distinct`, `Generate`, `Extract`, `Exists`, `Head`, `Tail`, `Subset`, `TopCount`, `BottomCount`, `TopPercent`, `BottomPercent`, `TopSum`, `BottomSum`, `VisualTotals`, `StripCalculatedMembers`, `AddCalculatedMembers`, `DrilldownLevel`, `DrilldownMember`, `DrillupLevel`, `DrillupMember`, `ToggleDrillState` |
| **Hierarchy & Member Navigation (24)** | `.Members`, `.AllMembers`, `.Children`, `.Parent`, `.FirstChild`, `.LastChild`, `.FirstSibling`, `.LastSibling`, `.Siblings`, `.NextMember`, `.PrevMember`, `.Lag(n)`, `.Lead(n)`, `.DataMember`, `.DefaultMember`, `.CurrentMember`, `.Level`, `.Hierarchy`, `.Dimension`, `Ancestor`, `Ancestors`, `Ascendants`, `Descendants` (all 8 flags: `SELF`, `AFTER`, `BEFORE`, `BEFORE_AND_AFTER`, `SELF_AND_AFTER`, `SELF_AND_BEFORE`, `SELF_BEFORE_AFTER`, `LEAVES`), `Cousin`, `LinkMember`, `Members`, `Leaves` |
| **Calendar & Time Intelligence (10)** | `YTD`, `QTD`, `MTD`, `WTD`, `PeriodsToDate`, `ParallelPeriod`, `OpeningPeriod`, `ClosingPeriod`, `LastPeriods`, `PeriodsBetween` (all powered by `CubeDim` `time_level_role` & `lib/calendar`) |
| **Aggregation & Statistical / `lib/math` (18)** | `Aggregate` (honors measure's `agg_kind` + `VisualTotals`), `Sum`, `Avg`, `Min`, `Max`, `Count` (`INCLUDEEMPTY`/`EXCLUDEEMPTY`), `DistinctCount`, `Median`, `Stddev` / `Stdev` / `StddevP`, `Var` / `Variance` / `VarP`, `Percentile`, `Rank`, `LinRegSlope`, `LinRegIntercept`, `LinRegR2`, `LinRegPoint`, `LinRegVariance`, `Correlation`, `Covariance` / `CovarianceN` (backed by `lib/math` `Stats`) |
| **Logical, Numeric, String & Metadata (22)** | `IIf`, `Case ... When ... Then ... Else ... End`, `CoalesceEmpty`, `IsEmpty`, `IsAncestor`, `IsLeaf`, `IsSibling`, `IsGeneration`, `IsError`, `Abs`, `Round`, `Int`, `Floor`, `Ceiling`, `Sqrt`, `Ln`, `Log10`, `Exp`, `Power`, `Properties`, `.Name`, `.UniqueName`, `.Caption`, `.Ordinal`, `.Key`, `StrToMember`, `StrToSet`, `StrToTuple`, `SetToStr`, `TupleToStr`, `MemberToStr`, `Axis`, `Item`, `Value` |

### 5. `DRILLTHROUGH`, What-If `UPDATE CUBE` Splashing & Role Security

- **`DRILLTHROUGH [MAXROWS n] [FIRSTROWSET k] SELECT ... [RETURN ...]`:**
  Validates that the `SELECT` resolves to a single cell coordinate (per SSAS
  rules) and that `role.drillthroughAllowed = true`. Translates the cell's
  surrogate member filters across every active hierarchy down to leaf dimension
  keys, executes the filtered star join via `Rel.equijoin` + `Rel.select` +
  `Rel.limit` (pushing straight to `RelSqlite` when SQLite-backed), and returns
  the detail rows directly as a `Rel.t`.
- **`UPDATE CUBE` Allocation Mathematics (`CubeWriteback.allocate`):**
  Let the target cell currently aggregate to $V_{\text{cur}}$ over $k \ge 1$
  writable leaves with current leaf values $v_1, \dots, v_k$ and optional
  weights $w_1, \dots, w_k$ (defaulting to $v_i$ when `BY weightExpr` is
  omitted), and let the requested new cell value be $V_{\text{new}}$ with
  $\Delta = V_{\text{new}} - V_{\text{cur}}$:
  1. `UseEqualAllocation`: each leaf receives new value $V_{\text{new}} / k$,
     so $\delta_i = V_{\text{new}} / k - v_i$.
  2. `UseEqualIncrement`: each leaf receives $\delta_i = \Delta / k$.
  3. `UseWeightedAllocation`: requires $W = \sum_j w_j \ne 0$; each leaf
     receives new value $V_{\text{new}} \cdot (w_i / W)$, so
     $\delta_i = V_{\text{new}} \cdot (w_i / W) - v_i$.
  4. `UseWeightedIncrement`: requires $W = \sum_j w_j \ne 0$; each leaf
     receives $\delta_i = \Delta \cdot (w_i / W)$.
  In all four modes under `PrecRational`, arithmetic runs in exact `Rational.t`
  so $\sum_{i=1}^k \delta_i = \Delta$ holds **identically** with zero rounding
  error. When parent-child unary operators apply ($W(u, v_i) \in \{+1, -1\}$),
  each leaf's signed delta is multiplied by $W(u, v_i)^{-1}$ so rolling back up
  to parent $u$ reproduces $V_{\text{new}}$ exactly.

### 6. Pure-Value Mondrian XML, JSON, XMLA 1.1 & Stacked Pivot Formatting

- **Mondrian 3/4 XML Schema (`CubeSchemaCodec` over `lib/xml`):**
  Parses and emits `<Schema name="...">`, shared `<Dimension>`, `<Cube>`,
  `<VirtualCube>`, `<Table name="...">`, `<DimensionUsage>`, `<Hierarchy>`,
  `<Level>` (including `parentColumn`, `nullParentValue`, `hideMemberIf`),
  `<Closure>`, `<Measure>` (`aggregator="sum|count|min|max|distinct-count|avg"`,
  `formatString`), `<CalculatedMember>`, `<NamedSet>`, and `<Role>` (plus Rune
  extension attributes for `precision="rational"` and semi-additive
  `aggregator="last-non-empty|..."` cleanly preserved across round-trips).
- **XMLA 1.1 Protocol (`CubeXmla` over `lib/xml`):**
  - Parses SOAP 1.1 `<soap:Envelope><soap:Body><Discover>` and `<Execute>`
    envelopes with strict namespace awareness (`urn:schemas-microsoft-com:xml-analysis`)
    and enforces `maxSchemaBytes` and `maxXmlDepth` via `XmlConfig`.
  - `Discover` implements all 11 standard schema rowsets (`MDSCHEMA_CUBES`,
    `MDSCHEMA_DIMENSIONS`, `MDSCHEMA_HIERARCHIES`, `MDSCHEMA_LEVELS`,
    `MDSCHEMA_MEMBERS`, `MDSCHEMA_MEASURES`, `MDSCHEMA_PROPERTIES`,
    `DBSCHEMA_CATALOGS`, `DISCOVER_DATASOURCES`, `DISCOVER_LITERALS`,
    `DISCOVER_KEYWORDS`) filtered by `<Restrictions><RestrictionList>` and
    respecting `CubeSecurity.role`, returning a `Rel.t` serialized as XMLA
    `RowSet` XML (`urn:schemas-microsoft-com:xml-analysis:rowset`).
  - `Execute` dispatches `SELECT` -> `MdDataSetResp` (XMLA `MDDataSet`
    `<OlapInfo>`, `<Axes>`, `<CellData>`), `DRILLTHROUGH` -> `RowSetResp`, and
    `UPDATE CUBE` -> `EmptyResp` (or structured SOAP `<soap:Fault>` on syntax,
    security, or limit errors).
- **Stacked Multi-Level Pivot Grid (`CubeFmt` over `lib/pretty`):**
  Renders 0D scalars, 1D vectors, 2D stacked cross-tabs (merging repeated outer
  column-axis hierarchy headers across spanning cells, right-aligning formatted
  numbers, bolding `[All]`/subtotal rows via `RoleSubtotal`, indenting
  hierarchical `ROWS` via `indentHierarchy`, respecting UTF-8 display width via
  `lib/unicode`), and $N$-D (`PAGES`/`CHAPTERS`) results as labeled 2D page
  slices.

### 7. Security, DoS Budgets & 16 MiB Bounded-Heap Contracts (`lib/cube/@bomb-bound`)

`tests/runner/cube-bomb-bound.sml` runs inside `bin/runevm --heap-size 16777216
--heap-limit 16777216` (`16 MiB` hard cap) and must pass all **6 adversarial
bomb classes plus a 100k-fact SQLite HOLAP live-heap proof**:
1. **Cyclic & runaway MDX recursion bomb:** mutually recursive `WITH MEMBER`
   (`A = B + 1`, `B = A + 1`) and 500-deep `Lag` chain -> must terminate
   immediately with `VError (Cycle ...)` and `VError (LimitExceeded ...)`
   without stack overflow.
2. **Cartesian `CrossJoin` explosion bomb:** 6-way cross-join producing $>10^8$
   virtual tuples -> must abort cleanly under `maxAxisTuples` / `maxSetSize` /
   `maxCells` before materializing.
3. **Parent-child cycle & deep-tree bomb:** self-loop, 3-node cycle, and
   2,000-deep chain in `buildParentChild` -> rejected deterministically with
   `CubeDim.DimError` in $O(N)$ memory.
4. **Mondrian XML & XMLA SOAP nesting/size bomb:** 500-deep nested XML elements
   and oversized SOAP payload -> rejected cleanly with `CodecError`/`XmlaError`
   before DOM blowup.
5. **HRU cuboid memory-budget & writeback leaf-count bomb:** `materializeCuboid`
   exceeding `budgetBytes` raises `CubeStore.StoreError`; `UPDATE CUBE` touching
   $> \text{maxWritebackLeaves}$ raises `CubeWriteback.WritebackError`.
6. **100k-fact SQLite ROLAP/HOLAP pushdown bound:** 100,000-row SQLite star
   schema queried with filtered multi-level MDX `SELECT` and `DRILLTHROUGH
   MAXROWS 20` must succeed inside the 16 MiB heap with **`maxLive < 5.00 MiB`**
   and `< 100` SQLite rows pulled for selective rollups.

### 8. Verification Plan, `bin/rune-external cubeconf` & `-O2` Benchmark Targets

#### A. Unit & QuickCheck Algebraic Law Suites (`tests/lib/cube/`)
- `core.sml`: `CubeVal` Empty arithmetic, exact `Rational.t` `FORMAT_STRING`,
  star/snowflake/virtual multi-cube construction, `CellSet.toRel`/`toJson`.
- `dim_time.sml`: balanced, ragged (`hideEmpty`), parent-child unary
  (`+`/`-`/`*`/`/`/`~`/weights) & cycle rejection, role-playing, SSAS
  auto-exists, and `lib/calendar` Gregorian / ISO-week / `FiscalMonthly` /
  `FiscalRetail445` (52- and 53-week!) time hierarchies.
- `mdx.sml`: full MDX grammar, `&[key]`, `NON EMPTY`, `HAVING`, subselects,
  all ~100 standard MDX functions, `DialectSsas` vs. `DialectMondrian3`, and
  `CubeQuery` DSL parity.
- `script_scope.sml`: `CALCULATE`, nested `SCOPE`, `THIS`, `FREEZE`,
  `SOLVE_ORDER` precedence, `WITH CELL CALCULATION`, `VisualTotals`, `#CYCLE!`.
- `storage_hru.sml`: **exact tri-mode equivalence (`ModeRolap == ModeMolap ==
  ModeHolap`)**, `DenseTile` vs. `SparseCsr` parity, HRU greedy selection &
  strict `budgetBytes` cap, `CubeStore.toBackendSource` queried via
  `Rel.fromBackend`, and `applyDelta` (`RelIvm`) == full `refresh`.
- `writeback_sec.sml`: `DRILLTHROUGH` -> `Rel.t`, all 4 SSAS `UPDATE CUBE`
  allocation modes + custom weights, exact `Rational.t` conservation, parent-child
  signed splashing, scenario `fork`/`diff`/`merge`/`rollback`/`commitToSqlite`,
  and `CubeSecurity` `VisualTotals` vs. non-visual totals + cell read/write
  masks + Perspectives.
- `xmla_codec.sml`: Mondrian 3/4 XML & JSON schema round-trips, all 11 XMLA 1.1
  `Discover` rowsets, SOAP `Execute` `MDDataSet` & `RowSet` round-trips, and
  SOAP Fault handling.
- `fmt_repl.sml`: stacked multi-level Unicode/ASCII pivot grids, UTF-8 column
  alignment, `toCsvString`, and live `tests/repl/library_cube.{in,expected}`
  transcript check across all 4 JIT modes.
- `props.sml`: QuickCheck randomized property generators verifying tri-mode
  equivalence, HRU covering soundness, `RelIvm` refresh equivalence, exact
  `Rational.t` allocation sum conservation, `MdxParse (MdxAst.queryToString q)`
  round-trip, and `Empty` arithmetic laws.

#### B. External Differential Oracle (`bin/rune-external cubeconf` + `MondrianBridge.java`)
`tests/runner/cubeconf.sml` is wired into `tests/runner/external-main.sml` and
`Makefile` with CLI flags `[--oracle-check|--no-oracle] [--mondrian-dir DIR]
[--mondrian-check] [--list] [--only NAME] [--filter SUBSTR] [-v]`:

| Group | What it Cross-Checks | Oracle |
|---|---|---|
| `cube/star-rolap-holap-sqlite` | Filtered star & snowflake rollups, `NON EMPTY`, `DRILLTHROUGH`, SQLite pushdown | Live Python `sqlite3` 3.45.1 star SQL + Rune `lib/sqlite` |
| `cube/time-intelligence-445` | Gregorian, ISO-week, corporate fiscal & 4-4-5 `YTD`/`QTD`/`MTD`/`ParallelPeriod`/`LastPeriods` | Independent Python reference calendar evaluator |
| `cube/parent-child-semi-additive` | Ragged P&L unary `+`/`-`/`~` rollups, `FirstNonEmpty`/`LastNonEmpty`/`AverageOfChildren`/`ByAccount`, exact `Rational.t` | Python `fractions.Fraction` exact reference evaluator |
| `cube/mdx-scope-solve-order` | `WITH MEMBER`/`SET`/`CELL CALCULATION`, `SCOPE`/`FREEZE`/`THIS`, `SOLVE_ORDER`, `VisualTotals`, `#CYCLE!` | Independent Python pass-based MDX reference evaluator |
| `cube/mdx-stats-regression` | `Median`, `Stddev`/`StddevP`, `Var`/`VarP`, `Percentile`, `LinRegSlope`/`Intercept`/`R2`/`Point`, `Correlation`, `Covariance` | Live Python `numpy` 1.26.4 & `scipy` 1.11.4 |
| `cube/writeback-and-security` | All 4 SSAS `UPDATE CUBE` allocation modes (`Fraction` conservation), role `VisualTotals` vs. non-visual totals | Python `fractions.Fraction` & SQLite reference |
| `cube/xmla-and-mondrian-codec` | Mondrian XML schema round-trip & XMLA 1.1 `Discover`/`Execute`/`MDDataSet`/`RowSet` XML structure | Python `xml.etree.ElementTree` + `lib/xml` |
| `cube/mondrian-live-mdx` | **Live Java Mondrian / `olap4j` FoodMart-style star-schema MDX differential suite** executing identical Mondrian XML schemas + SQLite star DB + MDX queries (in `DialectMondrian3`) on live Mondrian and diffing axes, MUNs, and cell values against `lib/cube` | Bundled `tests/runner/mondrian_bridge/MondrianBridge.java` compiled on demand via host `javac` against `RUNE_MONDRIAN_DIR` / `--mondrian-dir` (graceful `SKIP` when JARs absent unless `--mondrian-check` is passed) |

**Mondrian/olap4j Provisioning Recipe (Zero JARs Committed to Git):**
To run the live Java Mondrian differential shard locally outside the sandbox,
populate `~/.local/rune-oracles/mondrian/` with `mondrian` (3.14+ / 9.x),
`olap4j` (`1.2.0`), `sqlite-jdbc`, and their transitive runtime JARs (e.g., via
`mvn dependency:copy-dependencies` or direct Maven Central download), then run:
```sh
bin/rune-external cubeconf --mondrian-dir ~/.local/rune-oracles/mondrian --mondrian-check
```
When `RUNE_MONDRIAN_DIR` / `--mondrian-dir` is unset and `~/.local/rune-oracles/mondrian`
does not exist, `cubeconf` passes all 7 always-available Python/SQLite/`numpy`/
`scipy` differential groups (`7 pass, 0 fail, 1 skipped`) and passes `100%`
under `--no-oracle` deterministic golden checks.

#### C. `-O2 --count` Performance Targets (`tests/lib/cube/bench.sml`)

| Benchmark | Workload | Production Target (`-O2`, `runevm`) |
|---|---|---|
| `B1_holap_vs_rolap` | 100k-fact 4-dim star schema, 20 rollups across Year/Quarter/Region/Category | HOLAP covered cuboid **`>= 5x` faster** than uncached ROLAP (`< 25 ms` per batch) |
| `B2_molap_dense_vs_sparse` | 50k-cell dense tile (`RealVector`) vs. 50k-entry sparse CSR cuboid (10k probes) | Dense tile `< 15 ms`; sparse CSR `< 40 ms` |
| `B3_parent_child_pnl` | 500-account ragged P&L hierarchy with unary `+`/`-`/`~`, 50k ledger facts (`PrecRational`) | `< 120 ms` full exact-rational P&L cross-tab |
| `B4_calc_solve_order` | 1,000-cell cross-tab with 6 calculated members + 3 nested `SCOPE` passes | `< 60 ms` total evaluation |
| `B5_ivm_refresh_vs_rebuild` | 100k-fact base cube + 1,000-row (1%) delta applied to 4 materialized cuboids | `applyDelta` **`>= 10x` faster** than full `refresh` (`< 45 ms`) |
| `B6_writeback_splash` | `UPDATE CUBE USE_WEIGHTED_ALLOCATION` splashing across 10,000 `PrecRational` leaves | `< 80 ms` with exact zero-residual conservation |
| `B7_sqlite_100k_holap` | 100k-fact SQLite star schema: selective MDX `SELECT` + `DRILLTHROUGH MAXROWS 20` | `< 150 ms`, `< 5 MiB` live heap, pushed SQLite rows `< 100` |
| `B8_core_compile_isolation` | Minimal program importing only `Cube` + `CubeQuery` + `CellSet` (no `CubeXmla`/`lib/xml`) | Demand-loaded `-O2` compile skips `lib/xml`, `CubeSchemaCodec`, `CubeXmla`, `CubeFmt`, `CubeRepl` |

#### D. Three Standalone `RuneOnly` Examples (`examples/cube/`)
1. **`examples/cube/retail_445_fiscal_holap.{build,sml}`:** Generates a retail
   `FiscalRetail445` 52/53-week Time dimension via `lib/calendar`, populates a
   SQLite star schema (`lib/sqlite` + `lib/relation`), runs HRU cuboid selection
   in `ModeHolap`, executes MDX time intelligence (`YTD`, `ParallelPeriod`,
   `LastPeriods` 3-period moving average, `NON EMPTY`), runs `DRILLTHROUGH
   MAXROWS 10`, and prints stacked pivot tables via `CubeFmt`.
2. **`examples/cube/corporate_pnl_writeback.{build,sml}`:** Builds a ragged
   parent-child Chart-of-Accounts P&L + Balance Sheet cube with unary operators
   (`+`, `-`, `~`), exact `PrecRational` monetary measures, `AggByAccount`
   semi-additive balances (`LastNonEmpty` for Assets/Liabilities, `Sum` for
   Income/Expense), pass-based `SCOPE`/`FREEZE`/`SOLVE_ORDER` margin formulas,
   role-based `VisualTotals` department security, and an immutable `UPDATE CUBE
   USE_WEIGHTED_ALLOCATION` what-if budget scenario with scenario `diff`.
3. **`examples/cube/multicube_hru_ivm_and_plot.{build,sml}`:** Constructs a
   virtual multi-cube combining Sales + Inventory over conformed Product, Store,
   and Time dimensions, runs `Cube.materializeHru`, streams a delta batch via
   `Cube.applyDelta` (`RelIvm`), exports a SOAP XMLA 1.1 `MDDataSet` via
   `CubeXmla`, and pipes `CellSet.toRel` into `lib/plot` to emit a publication
   SVG/PNG chart.

---

## Verified Public Signatures (`16` Signatures in `lib/cube`)

Every signature below was materialized verbatim and verified against
`RUNE_LINT=2 bin/rune --library cube --basis-check` (`OK`, `576` files) and
`bin/runedoc --library cube --out` (`0` errors, `0` warnings, `65` generated
files).

### `lib/cube` — `cube_val_sig.sml` (`CUBE_VAL`)

```sml
(* Dual-precision OLAP cell values (`real` fast-path + exact `Rational.t` +
   `Int64.int`/`string`/`bool`/`CivilDate.t`), explicit `Empty` and structured
   `CellError` semantics, MDX Empty arithmetic, Excel/SSAS `FORMAT_STRING`
   rendering, and explicit DoS resource limits.

   Area: Databases *)
signature CUBE_VAL =
sig
  (* ---- Types & Exceptions ---- *)

  (* Structured OLAP/MDX formula evaluation error attached to individual cells. *)
  datatype cell_error =
      DivByZero                (* Division by zero (`#DIV/0!`). *)
    | Cycle of string          (* Cyclic calculated member or cell formula (`#CYCLE!`). *)
    | TypeError of string      (* Incompatible operand type in an MDX expression (`#VALUE!`). *)
    | Overflow                 (* Numeric overflow (`#NUM!`). *)
    | SecurityDenied           (* Cell read blocked by role-based cell security (`#N/A`). *)
    | LimitExceeded of string  (* Explicit resource/DoS budget exceeded (`#LIMIT!`). *)
    | EvalError of string      (* Other MDX evaluation error (`#ERR!`). *)

  (* Dual-precision tagged cell value supporting unboxed `real` analytics and exact `Rational.t` accounting. *)
  datatype cell_val =
      Empty                    (* Missing/empty multidimensional cell. *)
    | VReal of real            (* IEEE-754 binary64 floating-point measure value. *)
    | VRational of Rational.t  (* Exact arbitrary-precision rational value (zero-drift accounting/writeback). *)
    | VInt64 of Int64.int      (* Exact 64-bit signed integer count or key value. *)
    | VBool of bool            (* Boolean value. *)
    | VString of string        (* Text value. *)
    | VDate of CivilDate.t     (* Civil date value (`lib/calendar`). *)
    | VError of cell_error     (* Structured cell-level formula or security error. *)

  (* Compiled Excel/SSAS `FORMAT_STRING` descriptor (positive;negative;zero;empty sections). *)
  type format_spec

  (* Explicit DoS and bounded-memory limits enforced across MDX, MOLAP, XMLA, and writeback. *)
  type limits = {
    maxCells : int,            (* Maximum cells in one `CellSet` (default `1_000_000`). *)
    maxAxisTuples : int,       (* Maximum tuples on a single query axis (default `100_000`). *)
    maxRecursionDepth : int,   (* Maximum MDX formula / `SCOPE` / parent-child recursion depth (default `64`). *)
    maxSetSize : int,          (* Maximum intermediate set cardinality during evaluation (default `250_000`). *)
    maxCuboidBytes : int,      (* Default byte budget for materialized MOLAP/HOLAP cuboids (default `8 * 1024 * 1024`). *)
    maxWritebackLeaves : int,  (* Maximum leaf cells touched by one `UPDATE CUBE` allocation (default `100_000`). *)
    maxSchemaBytes : int,      (* Maximum input size for Mondrian XML / JSON / XMLA payloads (default `16 * 1024 * 1024`). *)
    maxXmlDepth : int          (* Maximum XML/MDX AST nesting depth (default `128`). *)
  }

  (* Raised on invalid `FORMAT_STRING` syntax. *)
  exception FormatError of string

  (* ---- Defaults & Predicates ---- *)

  (* Default resource limits tuned to remain safe within a 16 MiB bounded heap. *)
  val defaultLimits : limits

  (* `isEmpty v` is `true` iff `v` is `Empty`. *)
  val isEmpty : cell_val -> bool

  (* `isError v` is `true` iff `v` is `VError _`. *)
  val isError : cell_val -> bool

  (* `isNumeric v` is `true` for `VReal`, `VRational`, and `VInt64`. *)
  val isNumeric : cell_val -> bool

  (* ---- Conversions & Comparisons ---- *)

  (* `toRealOpt v` converts numeric `v` (`VReal`, `VRational`, `VInt64`) to `SOME r`, or `NONE` for `Empty`/non-numeric/error. *)
  val toRealOpt : cell_val -> real option

  (* `toRationalOpt v` converts `VRational` or `VInt64` (and finite `VReal`) to `SOME q`, or `NONE`. *)
  val toRationalOpt : cell_val -> Rational.t option

  (* `toIntOpt v` extracts an exact `int` from `VInt64` or integral `VRational`, or `NONE`. *)
  val toIntOpt : cell_val -> int option

  (* `toBoolOpt v` coerces `VBool` or non-zero numeric `v` to `SOME b`, or `NONE`. *)
  val toBoolOpt : cell_val -> bool option

  (* `toString v` formats `v` cleanly for plain diagnostics and unformatted display. *)
  val toString : cell_val -> string

  (* `errorTag err` returns the Excel/SSAS error code string (e.g., `"#DIV/0!"`, `"#CYCLE!"`). *)
  val errorTag : cell_error -> string

  (* `compare (a, b)` defines a deterministic total order over `cell_val` (`Empty` first, `VError` last). *)
  val compare : cell_val * cell_val -> order

  (* `equal (a, b)` tests semantic MDX equality (treating numerically equal `VReal`/`VRational`/`VInt64` consistently). *)
  val equal : cell_val * cell_val -> bool

  (* ---- MDX Empty-Propagating Arithmetic ---- *)

  (* `add (a, b)` computes MDX `a + b` (`Empty + x = x`, `Empty + Empty = Empty`; preserves exact `VRational`). *)
  val add : cell_val * cell_val -> cell_val

  (* `sub (a, b)` computes MDX `a - b` (`Empty - x = -x`, `x - Empty = x`, `Empty - Empty = Empty`). *)
  val sub : cell_val * cell_val -> cell_val

  (* `mul (a, b)` computes MDX `a * b` (`Empty * x = Empty`, `x * Empty = Empty`). *)
  val mul : cell_val * cell_val -> cell_val

  (* `divide (a, b)` computes MDX `a / b` (`Empty / x = Empty`, `x / Empty = Empty`, non-empty `x / 0 = VError DivByZero`). *)
  val divide : cell_val * cell_val -> cell_val

  (* `neg a` computes MDX unary negation `-a` (`-Empty = Empty`). *)
  val neg : cell_val -> cell_val

  (* `coalesceEmpty (a, b)` returns `b` if `a = Empty`, otherwise `a`. *)
  val coalesceEmpty : cell_val * cell_val -> cell_val

  (* ---- SSAS / Excel `FORMAT_STRING` ---- *)

  (* `parseFormat pattern` compiles an Excel/SSAS `FORMAT_STRING` (`"#,##0.00;(#,##0.00);\"-\""`, `"Percent"`, `"Currency"`, etc.).

     Raises: `FormatError` if `pattern` is malformed. *)
  val parseFormat : string -> format_spec

  (* `formatVal spec v` formats `v` using compiled `format_spec` `spec`. *)
  val formatVal : format_spec -> cell_val -> string

  (* `formatWithString pattern v` parses `pattern` and formats `v` in one call. *)
  val formatWithString : string -> cell_val -> string
end
```

### `lib/cube` — `cube_dim_sig.sml` (`CUBE_DIM`)

```sml
(* Multidimensional dimensions, balanced/ragged/parent-child hierarchies with
   unary rollup operators, surrogate member indexing, intra-dimension
   auto-exists pruning, role-playing clones, and `lib/calendar` temporal
   dimension builders (Gregorian, ISO-week, corporate fiscal, and retail 4-4-5).

   Area: Databases *)
signature CUBE_DIM =
sig
  (* ---- Types & Exceptions ---- *)

  (* Dense surrogate integer identifier for a member within one hierarchy. *)
  type member_id = int

  (* Typed natural business key attached to a dimension member (`&[key]` lookup). *)
  datatype member_key =
      KInt of int             (* Integer key. *)
    | KInt64 of Int64.int     (* 64-bit integer key. *)
    | KReal of real           (* Floating-point key (ordered via `OrdHash.realTotal`). *)
    | KString of string       (* Text key. *)
    | KDate of CivilDate.t    (* Civil date key. *)
    | KBool of bool           (* Boolean key. *)

  (* Unary rollup operator for parent-child financial/accounting hierarchies (Chart of Accounts P&L). *)
  datatype unary_op =
      OpPlus                  (* `+`: add child value into parent total. *)
    | OpMinus                 (* `-`: subtract child value from parent total. *)
    | OpMul                   (* `*`: multiply into parent rollup (custom rollup). *)
    | OpDiv                   (* `/`: divide into parent rollup (custom rollup). *)
    | OpIgnore                (* `~`: exclude child from parent rollup. *)
    | OpWeight of Rational.t  (* Exact custom rational rollup weight. *)

  (* Structural shape of a hierarchy. *)
  datatype hierarchy_kind =
      Balanced                (* Every leaf sits at the bottom level with identical depth. *)
    | Ragged                  (* Skip-level or variable-depth leaves (`hideMemberIf` empty/parent-name). *)
    | ParentChild             (* Self-referencing `(memberKey, parentKey, unaryOp)` closure. *)

  (* Semantic temporal role attached to levels generated by `buildTimeDimension`. *)
  datatype time_level_role =
      TimeNone                (* Non-temporal level. *)
    | TimeYears               (* Calendar or fiscal year level (powers `YTD`). *)
    | TimeHalfYears           (* Half-year level. *)
    | TimeQuarters            (* Quarter level (powers `QTD`). *)
    | TimeMonths              (* Month / accounting period level (powers `MTD`). *)
    | TimeWeeks               (* ISO or retail week level (powers `WTD`). *)
    | TimeDays                (* Leaf civil day level. *)

  (* Metadata for a single member inside a compiled hierarchy. *)
  type member_info = {
    id : member_id,                           (* Dense surrogate id (`0` is `[All]` when `hasAll = true`). *)
    dimName : string,                         (* Owning dimension (or role-playing) name. *)
    hierName : string,                        (* Owning hierarchy name. *)
    levelName : string,                       (* Owning level name. *)
    levelDepth : int,                         (* Depth from root (`0` for `[All]` or top level). *)
    name : string,                            (* Member caption/name. *)
    uniqueName : string,                      (* Canonical bracketed MDX unique name `[Dim].[Hier].[Member]`. *)
    key : member_key,                         (* Natural key value for `&[key]` resolution. *)
    parent : member_id option,                (* Direct parent surrogate id (`NONE` at root). *)
    unaryOp : unary_op,                       (* Rollup operator toward `parent`. *)
    isAll : bool,                             (* `true` for the synthetic `[All]` root member. *)
    isLeaf : bool,                            (* `true` iff this member has no child members. *)
    properties : (string * CubeVal.cell_val) list (* Custom member properties (`Properties("...")`). *)
  }

  (* Metadata for one hierarchy level. *)
  type level_info = {
    name : string,                            (* Level name. *)
    uniqueName : string,                      (* Canonical `[Dim].[Hier].[Level]`. *)
    depth : int,                              (* 0-based level depth. *)
    timeRole : time_level_role,               (* Temporal role for MDX time intelligence. *)
    keyCol : string,                          (* Source dimension table key column name. *)
    nameCol : string,                         (* Source dimension table caption column name. *)
    memberCount : int                         (* Cardinality of members at this level. *)
  }

  (* Compiled immutable hierarchy with O(1) surrogate parent/child/descendant navigation. *)
  type hierarchy

  (* Compiled immutable dimension holding one or more hierarchies plus intra-dimension auto-exists index. *)
  type dimension

  (* Specification for a single level in a balanced or ragged hierarchy built from a `Rel.t`. *)
  type level_spec = {
    name : string,                            (* Level name. *)
    keyCol : RelCol.any_col,                  (* Key column in dimension relation. *)
    nameCol : RelCol.any_col option,          (* Optional caption column (defaults to `keyCol`). *)
    orderByCol : RelCol.any_col option,       (* Optional chronological/custom sort column. *)
    propCols : RelCol.any_col list,           (* Additional member property columns. *)
    timeRole : time_level_role,               (* Temporal role tag. *)
    hideEmpty : bool                          (* For ragged hierarchies: skip null/empty intermediate levels. *)
  }

  (* Raised on cyclic parent-child definitions, missing keys, or malformed hierarchy metadata. *)
  exception DimError of string

  (* ---- Hierarchy & Dimension Construction ---- *)

  (* `buildBalanced {dimName, hierName, hasAll, allCaption, levels, table}` compiles a balanced hierarchy from `table`.

     Raises: `DimError` if `levels` is empty or columns are missing. *)
  val buildBalanced : {
    dimName : string,
    hierName : string,
    hasAll : bool,
    allCaption : string,
    levels : level_spec list,
    table : Rel.t
  } -> hierarchy

  (* `buildRagged {dimName, hierName, hasAll, allCaption, levels, table}` compiles a ragged/skip-level hierarchy from `table`. *)
  val buildRagged : {
    dimName : string,
    hierName : string,
    hasAll : bool,
    allCaption : string,
    levels : level_spec list,
    table : Rel.t
  } -> hierarchy

  (* `buildParentChild spec` compiles a parent-child hierarchy with cycle detection and optional unary operators/weights.

     Raises: `DimError` if the parent graph contains a cycle or exceeds `maxDepth`. *)
  val buildParentChild : {
    dimName : string,
    hierName : string,
    hasAll : bool,
    allCaption : string,
    keyCol : RelCol.any_col,
    parentCol : RelCol.any_col,
    nameCol : RelCol.any_col option,
    unaryOpCol : string RelCol.col option,
    weightCol : Rational.t RelCol.col option,
    propCols : RelCol.any_col list,
    maxDepth : int,
    table : Rel.t
  } -> hierarchy

  (* `buildTimeDimension spec` generates a complete `lib/calendar`-backed Time dimension (Gregorian, ISO-week, corporate fiscal, or retail 4-4-5) covering `range`. *)
  val buildTimeDimension : {
    dimName : string,
    hierName : string,
    system : CalendarSystem.system,
    grains : CalendarSystem.grain list,
    range : DateRange.t,
    locale : CalendarFormat.locale option,
    hasAll : bool
  } -> dimension * Rel.t

  (* `makeDimension spec` bundles hierarchies over a shared dimension table and builds the intra-dimension auto-exists index. *)
  val makeDimension : {
    name : string,
    keyCol : RelCol.any_col,
    hierarchies : hierarchy list,
    sourceTable : Rel.t option
  } -> dimension

  (* `asRole (newName, dim)` creates a zero-copy role-playing clone of `dim` under role name `newName` (e.g., `OrderDate`, `ShipDate`). *)
  val asRole : string * dimension -> dimension

  (* ---- Hierarchy & Member Navigation ---- *)

  (* `dimName d` returns the name of dimension `d`. *)
  val dimName : dimension -> string

  (* `hierarchies d` returns all hierarchies belonging to dimension `d`. *)
  val hierarchies : dimension -> hierarchy list

  (* `defaultHierarchy d` returns the primary hierarchy of dimension `d`. *)
  val defaultHierarchy : dimension -> hierarchy

  (* `findHierarchy (d, name)` looks up hierarchy `name` in `d` (case-insensitively). *)
  val findHierarchy : dimension * string -> hierarchy option

  (* `hierName h` returns the name of hierarchy `h`. *)
  val hierName : hierarchy -> string

  (* `hierKind h` returns `Balanced`, `Ragged`, or `ParentChild`. *)
  val hierKind : hierarchy -> hierarchy_kind

  (* `levels h` returns all `level_info` records of `h` in top-down order. *)
  val levels : hierarchy -> level_info list

  (* `memberCount h` returns the total number of members in `h`. *)
  val memberCount : hierarchy -> int

  (* `defaultMember h` returns the default member of `h` (`[All]` if present, else first top-level member). *)
  val defaultMember : hierarchy -> member_info

  (* `allMember h` returns `SOME all` iff `h` has a synthetic `[All]` root. *)
  val allMember : hierarchy -> member_info option

  (* `memberById (h, id)` returns metadata for surrogate `id` in O(1). *)
  val memberById : hierarchy * member_id -> member_info

  (* `memberByUniqueName (h, mun)` resolves bracketed unique name `mun` (case-insensitively). *)
  val memberByUniqueName : hierarchy * string -> member_info option

  (* `memberByKey (h, levelDepthOpt, k)` resolves `&[key]` lookup on natural key `k`. *)
  val memberByKey : hierarchy * int option * member_key -> member_info option

  (* `levelMembers (h, depth)` returns all members at `depth` in hierarchy order. *)
  val levelMembers : hierarchy * int -> member_info vector

  (* `allMembers h` returns all members of `h` in hierarchical pre-order. *)
  val allMembers : hierarchy -> member_info vector

  (* `children (h, id)` returns direct child member ids of `id`. *)
  val children : hierarchy * member_id -> member_id vector

  (* `parent (h, id)` returns the direct parent id of `id`, if any. *)
  val parent : hierarchy * member_id -> member_id option

  (* `ancestors (h, id)` returns `[id, parent, ..., root]` bottom-up. *)
  val ancestors : hierarchy * member_id -> member_id list

  (* `descendants (h, id, targetDepthOpt)` returns all descendants of `id` (or those at `targetDepthOpt`). *)
  val descendants : hierarchy * member_id * int option -> member_id vector

  (* `leaves (h, id)` returns all leaf descendant member ids under `id` together with their effective signed rollup multiplier (respecting parent-child unary operators). *)
  val leaves : hierarchy * member_id -> (member_id * Rational.t) vector

  (* `siblings (h, id)` returns sibling member ids sharing `id`'s parent. *)
  val siblings : hierarchy * member_id -> member_id vector

  (* `lag (h, id, offset)` moves `offset` steps backward (`< 0` forward) among same-level members. *)
  val lag : hierarchy * member_id * int -> member_id option

  (* `parallelPeriod (h, ancestorDepth, lagOffset, id)` implements MDX `ParallelPeriod` across sibling subtrees. *)
  val parallelPeriod : hierarchy * int * int * member_id -> member_id option

  (* `periodsToDate (h, ancestorDepth, id)` implements MDX `PeriodsToDate` / `YTD` / `QTD` / `MTD` / `WTD`. *)
  val periodsToDate : hierarchy * int * member_id -> member_id vector

  (* `autoExistsValid (d, hierMemberPairs)` tests whether member ids across hierarchies of `d` co-occur in at least one dimension row. *)
  val autoExistsValid : dimension * (string * member_id) list -> bool

  (* `memberKeyToString k` formats `k` for `&[key]` display. *)
  val memberKeyToString : member_key -> string
end
```

### `lib/cube` — `cube_schema_sig.sml` (`CUBE_SCHEMA`)

```sml
(* Declarative multidimensional catalog, cube, virtual multi-cube, measure
   group, additive/non-additive/semi-additive measure, snowflake dimension
   usage, perspective, and dialect schema definitions.

   Area: Databases *)
signature CUBE_SCHEMA =
sig
  (* ---- Types & Exceptions ---- *)

  (* Semantic account classification for `AggByAccount` semi-additive financial measures. *)
  datatype account_type =
      AcctAsset        (* Balance sheet asset (`LastNonEmpty` over Time). *)
    | AcctLiability    (* Balance sheet liability (`LastNonEmpty` over Time). *)
    | AcctEquity       (* Balance sheet equity (`LastNonEmpty` over Time). *)
    | AcctIncome       (* P&L revenue (`Sum` over Time). *)
    | AcctExpense      (* P&L expense (`Sum` over Time). *)
    | AcctFlow         (* Generic flow measure (`Sum` over Time). *)
    | AcctBalance      (* Generic point-in-time balance (`LastNonEmpty` over Time). *)
    | AcctStatistical  (* Statistical / headcount measure (`AverageOfChildren` over Time). *)

  (* Aggregation semantics of a base cube measure. *)
  datatype agg_kind =
      AggSum                                (* Additive sum. *)
    | AggCount                              (* Row / non-null count. *)
    | AggMin                                (* Minimum across cells. *)
    | AggMax                                (* Maximum across cells. *)
    | AggDistinctCount                      (* Non-additive exact distinct count. *)
    | AggAvg                                (* Mean (tracked via sum/count pair for exact rollups). *)
    | AggFirstChild                         (* Semi-additive: first child over Time, sum over non-Time. *)
    | AggLastChild                          (* Semi-additive: last child over Time, sum over non-Time. *)
    | AggFirstNonEmpty                      (* Semi-additive: first non-empty leaf over Time, sum over non-Time. *)
    | AggLastNonEmpty                       (* Semi-additive: last non-empty leaf over Time, sum over non-Time. *)
    | AggAvgOfChildren                      (* Semi-additive: average of non-empty children over Time, sum over non-Time. *)
    | AggByAccount of account_type -> agg_kind (* Account-driven semi-additive aggregation (Chart of Accounts). *)

  (* Storage and rollup numeric precision for a base measure. *)
  datatype precision_mode =
      PrecReal                              (* Unboxed `RealVector` IEEE-754 fast-path. *)
    | PrecRational                          (* Exact `Rational.t` arithmetic (zero floating-point drift). *)
    | PrecInt64                             (* Exact 64-bit integer counts/quantities. *)

  (* MDX semantic compatibility dialect. *)
  datatype dialect_mode =
      DialectSsas                           (* SSAS 2005+ / Mondrian 4: auto-exists enabled, `&[key]`, pass-based `SCOPE`/`FREEZE`. *)
    | DialectMondrian3                      (* Mondrian 3 compatibility: Cartesian intra-dimension tuples (no auto-exists). *)

  (* Base measure specification inside a measure group. *)
  type measure_def = {
    name : string,                          (* Measure name (accessed as `[Measures].[name]`). *)
    sourceCol : string,                     (* Fact table column name (empty for row-count measures). *)
    aggKind : agg_kind,                     (* Additive, non-additive, or semi-additive rule. *)
    precision : precision_mode,             (* `PrecReal`, `PrecRational`, or `PrecInt64`. *)
    formatString : string option,           (* Default Excel/SSAS `FORMAT_STRING`. *)
    visible : bool,                         (* Whether shown in `MDSCHEMA_MEASURES` and `[Measures].Members`. *)
    timeDim : string option,                (* Time dimension role name for semi-additive measures. *)
    accountDim : string option,             (* Account dimension name for `AggByAccount`. *)
    nonEmptyBehavior : string list,         (* Base measure names governing fast `NON EMPTY` pruning. *)
    description : string                    (* Documentation string surfaced in XMLA `Discover`. *)
  }

  (* Snowflake join hop connecting an outer dimension table to a parent lookup table. *)
  type snowflake_join = {
    tableName : string,                     (* Joined dimension table name. *)
    leftKey : string,                       (* Foreign key column on the child table. *)
    rightKey : string                       (* Primary key column on `tableName`. *)
  }

  (* Binding of a conformed or role-playing dimension onto one measure group's fact table. *)
  type dim_usage = {
    roleName : string,                      (* Dimension name as visible in this cube (e.g., `"OrderDate"`). *)
    dimName : string,                       (* Conformed dimension definition name (e.g., `"Date"`). *)
    factKeyCol : string,                    (* Foreign key column in the fact table. *)
    dimKeyCol : string,                     (* Primary key column in the dimension table. *)
    snowflake : snowflake_join list,        (* Optional normalized snowflake join chain. *)
    degenerate : bool                       (* `true` when dimension attributes live directly on the fact table. *)
  }

  (* Fact measure group (one per star/snowflake fact table; multi-cubes combine several). *)
  type measure_group = {
    name : string,                          (* Measure group identifier. *)
    factTable : string,                     (* Logical or SQLite fact table name. *)
    dimUsages : dim_usage list,             (* Dimensions linked to this fact table. *)
    measures : measure_def list,            (* Measures sourced from this fact table. *)
    ignoreUnrelatedDims : bool              (* SSAS `IgnoreUnrelatedDimensions` (`true`: repeat total; `false`: `Empty`). *)
  }

  (* Schema-level calculated member definition (parsed into `MdxAst` on cube load). *)
  type calc_member_def = {
    uniqueName : string,                    (* e.g. `"[Measures].[GrossMarginPct]"`. *)
    formulaMdx : string,                    (* MDX expression text. *)
    solveOrder : int,                       (* Evaluation precedence (`0` default). *)
    formatString : string option,           (* Optional `FORMAT_STRING`. *)
    visible : bool                          (* Visibility flag. *)
  }

  (* Schema-level named set definition. *)
  type named_set_def = {
    name : string,                          (* Named set identifier. *)
    formulaMdx : string                     (* MDX set expression text. *)
  }

  (* Named Perspective exposing a focused subset of a cube's schema. *)
  type perspective_def = {
    name : string,                          (* Perspective name. *)
    measures : string list,                 (* Visible base & calculated measure names. *)
    dimensions : string list,               (* Visible dimension role names. *)
    namedSets : string list                 (* Visible named set names. *)
  }

  (* Complete schema of a single cube or virtual multi-cube. *)
  type cube_def = {
    name : string,                          (* Cube name (`FROM [name]`). *)
    description : string,                   (* Cube description. *)
    measureGroups : measure_group list,     (* One (star/snowflake) or multiple (virtual multi-cube) measure groups. *)
    calcMembers : calc_member_def list,     (* Schema-attached calculated members. *)
    namedSets : named_set_def list,         (* Schema-attached named sets. *)
    mdxScript : string option,              (* Optional pass-based `CALCULATE; SCOPE(...); ...` MDX script. *)
    perspectives : perspective_def list,    (* Named perspectives over this cube. *)
    defaultMeasure : string option,         (* Default measure when `[Measures]` is omitted from slicer. *)
    defaultDialect : dialect_mode           (* Default dialect (`DialectSsas` or `DialectMondrian3`). *)
  }

  (* Catalog grouping one or more cubes and shared conformed dimension metadata. *)
  type catalog_def = {
    name : string,                          (* Catalog name (XMLA `Catalog`). *)
    cubes : cube_def list                   (* Cubes defined in this catalog. *)
  }

  (* Raised on invalid cube/catalog schema definitions. *)
  exception SchemaError of string

  (* ---- Ergonomic Builders & Validation ---- *)

  (* `measure {name, sourceCol, aggKind}` constructs a visible `PrecReal` base `measure_def` with sensible defaults. *)
  val measure : {name : string, sourceCol : string, aggKind : agg_kind} -> measure_def

  (* `rationalMeasure {name, sourceCol, aggKind}` constructs an exact `PrecRational` base `measure_def`. *)
  val rationalMeasure : {name : string, sourceCol : string, aggKind : agg_kind} -> measure_def

  (* `withFormat (fmt, m)` attaches `FORMAT_STRING` `fmt` to `m`. *)
  val withFormat : string * measure_def -> measure_def

  (* `withTimeDim (dimRole, m)` binds semi-additive measure `m` to time dimension role `dimRole`. *)
  val withTimeDim : string * measure_def -> measure_def

  (* `dimUsage {roleName, dimName, factKeyCol, dimKeyCol}` constructs a standard star-schema `dim_usage`. *)
  val dimUsage : {roleName : string, dimName : string, factKeyCol : string, dimKeyCol : string} -> dim_usage

  (* `starCube {name, factTable, dims, measures}` constructs a single-measure-group star-schema `cube_def`. *)
  val starCube : {name : string, factTable : string, dims : dim_usage list, measures : measure_def list} -> cube_def

  (* `virtualCube {name, measureGroups, calcMembers, namedSets}` constructs a multi-cube schema over conformed dimensions. *)
  val virtualCube : {
    name : string,
    measureGroups : measure_group list,
    calcMembers : calc_member_def list,
    namedSets : named_set_def list
  } -> cube_def

  (* `validate cube` returns a list of schema diagnostics (empty list means valid). *)
  val validate : cube_def -> string list

  (* `validateOrRaise cube` raises `SchemaError` if `validate cube` is non-empty. *)
  val validateOrRaise : cube_def -> unit

  (* `allMeasures cube` lists every base `measure_def` across all measure groups of `cube`. *)
  val allMeasures : cube_def -> measure_def list

  (* `allDimRoles cube` returns the deduplicated list of dimension role names across all measure groups of `cube`. *)
  val allDimRoles : cube_def -> string list

  (* `isAdditive k` is `true` for `AggSum`, `AggCount`, `AggMin`, and `AggMax`. *)
  val isAdditive : agg_kind -> bool

  (* `isSemiAdditive k` is `true` for `AggFirstChild`, `AggLastChild`, `AggFirstNonEmpty`, `AggLastNonEmpty`, `AggAvgOfChildren`, and `AggByAccount`. *)
  val isSemiAdditive : agg_kind -> bool
end
```

### `lib/cube` — `mdx_ast_sig.sml` (`MDX_AST`)

```sml
(* Reified SSAS 2005+ / Mondrian 3/4 MDX abstract syntax tree covering
   multi-axis `SELECT` (with subselects, `NON EMPTY`, `HAVING`, `WHERE`),
   `WITH MEMBER` / `WITH SET` / `WITH CELL CALCULATION`, pass-based
   `SCOPE`/`FREEZE`/`THIS` scripts, `DRILLTHROUGH`, and `UPDATE CUBE`
   writeback statements, plus lossless canonical formatting.

   Area: Databases *)
signature MDX_AST =
sig
  (* ---- Identifiers, Axes & Operators ---- *)

  (* One segment of a bracketed or unbracketed MDX unique name (including `&[key]` key references). *)
  datatype mun_segment =
      SegName of string           (* Named segment such as `[Geography]` or `[USA]`. *)
    | SegKey of string list       (* Key-based lookup segment such as `&[2026]` or composite `&[2026]&[1]`. *)

  (* Query axis identifier (`COLUMNS` = 0, `ROWS` = 1, `PAGES` = 2, `CHAPTERS` = 3, `SECTIONS` = 4, or `AXIS(n)`). *)
  datatype axis_id =
      AxisColumns                 (* Axis 0 (`ON COLUMNS`). *)
    | AxisRows                    (* Axis 1 (`ON ROWS`). *)
    | AxisPages                   (* Axis 2 (`ON PAGES`). *)
    | AxisChapters                (* Axis 3 (`ON CHAPTERS`). *)
    | AxisSections                (* Axis 4 (`ON SECTIONS`). *)
    | AxisNum of int              (* General axis `AXIS(n)` (`n >= 0`). *)

  (* Unary MDX expression operator. *)
  datatype un_op =
      UnNeg                       (* Unary `-`. *)
    | UnPos                       (* Unary `+`. *)
    | UnNot                       (* Logical `NOT`. *)

  (* Binary MDX expression operator. *)
  datatype bin_op =
      BinAdd | BinSub | BinMul | BinDiv | BinPow
    | BinConcat                   (* String concatenation `+` / `||`. *)
    | BinEq | BinNe | BinLt | BinLe | BinGt | BinGe | BinIs
    | BinAnd | BinOr | BinXor
    | BinCrossJoin                (* `*` set crossjoin operator. *)
    | BinRange                    (* `:` member range operator. *)

  (* Writeback allocation policy for `UPDATE CUBE`. *)
  datatype alloc_mode =
      UseEqualAllocation          (* `USE_EQUAL_ALLOCATION`: divide target evenly across leaves. *)
    | UseEqualIncrement           (* `USE_EQUAL_INCREMENT`: add delta evenly across leaves. *)
    | UseWeightedAllocation       (* `USE_WEIGHTED_ALLOCATION [BY expr]`: allocate target proportionally. *)
    | UseWeightedIncrement        (* `USE_WEIGHTED_INCREMENT [BY expr]`: distribute delta proportionally. *)

  (* ---- Expressions, Clauses & Statements ---- *)

  (* MDX value, member, tuple, or set expression. *)
  datatype expr =
      LitVal of CubeVal.cell_val                      (* Literal numeric, string, bool, date, or `Empty`. *)
    | MunRef of mun_segment list                      (* Qualified or unqualified identifier / MUN path. *)
    | TupleExpr of expr list                          (* Explicit tuple `(e1, e2, ...)`. *)
    | SetExpr of expr list                            (* Explicit set `{e1, e2, ...}`. *)
    | UnOp of un_op * expr                            (* Unary operator application. *)
    | BinOp of bin_op * expr * expr                   (* Binary operator application. *)
    | DotProp of expr * string                        (* Postfix property access `e.Children`, `e.Parent`, `e.Members`. *)
    | MethodCall of expr * string * expr list         (* Postfix method call `e.Lag(1)`, `e.Properties("Key")`. *)
    | FuncCall of string * expr list                  (* Standard or user function call `TopCount(...)`, `YTD(...)`. *)
    | IIfExpr of expr * expr * expr                   (* `IIf(cond, thenExpr, elseExpr)`. *)
    | CaseSimple of expr * (expr * expr) list * expr option    (* `CASE e WHEN v THEN r ... ELSE d END`. *)
    | CaseSearched of (expr * expr) list * expr option         (* `CASE WHEN p THEN r ... ELSE d END`. *)
    | ThisRef                                         (* `THIS` subcube cell reference inside `SCOPE` scripts. *)

  (* `WITH` clause item (calculated member, named set, or cell calculation). *)
  datatype with_item =
      WithMember of {
        mun : mun_segment list,
        expr : expr,
        solveOrder : int option,
        formatString : string option,
        nonEmptyBehavior : string list,
        props : (string * expr) list
      }
    | WithSet of {
        name : mun_segment list,
        expr : expr
      }
    | WithCellCalc of {
        name : string,
        subcube : expr list,
        expr : expr,
        solveOrder : int option,
        calcPassNumber : int option,
        calcPassDepth : int option,
        condition : expr option,
        formatString : string option
      }

  (* Single query axis clause (`[NON EMPTY] <setExpr> [HAVING <pred>] [DIMENSION PROPERTIES ...] ON <axis>`). *)
  type axis_spec = {
    axis : axis_id,
    nonEmpty : bool,
    expr : expr,
    having : expr option,
    dimProps : mun_segment list list
  }

  (* `FROM` target: named cube or nested MDX subselect `FROM (SELECT ...)`. *)
  datatype cube_source =
      FromCube of string
    | FromSubselect of select_query

  (* Complete MDX `SELECT` query. *)
  and select_query = SelectQuery of {
    withItems : with_item list,
    axes : axis_spec list,
    from : cube_source,
    whereSlicer : expr option,
    cellProps : string list
  }

  (* Single cell assignment inside `UPDATE CUBE`. *)
  type writeback_assign = {
    tuple : expr,
    value : expr,
    alloc : alloc_mode,
    weightExpr : expr option
  }

  (* Top-level executable MDX statement (`SELECT`, `DRILLTHROUGH`, or `UPDATE CUBE`). *)
  datatype statement =
      SelectStmt of select_query
    | DrillthroughStmt of {
        maxRows : int option,
        firstRowset : int option,
        query : select_query,
        returnCols : mun_segment list list
      }
    | UpdateCubeStmt of {
        cubeName : string,
        assignments : writeback_assign list
      }

  (* Statement inside a pass-based MDX cube script (`CALCULATE`, `SCOPE`, `FREEZE`, `CREATE MEMBER`/`SET`). *)
  datatype script_stmt =
      CalculateStmt
    | ScopeStmt of {subcube : expr list, body : script_stmt list}
    | AssignStmt of {target : expr option, expr : expr}
    | FreezeStmt of expr list
    | CreateMemberStmt of {
        mun : mun_segment list,
        expr : expr,
        solveOrder : int option,
        formatString : string option
      }
    | CreateSetStmt of {
        name : mun_segment list,
        expr : expr
      }

  (* ---- Helpers & Canonical Formatting ---- *)

  (* `axisOrdinal a` returns the 0-based integer ordinal of axis `a`. *)
  val axisOrdinal : axis_id -> int

  (* `axisFromOrdinal n` maps `0..4` to named axes and `n >= 5` to `AxisNum n`. *)
  val axisFromOrdinal : int -> axis_id

  (* `munToString segs` formats `segs` as canonical bracketed MDX `[a].[b].&[k]`. *)
  val munToString : mun_segment list -> string

  (* `exprToString e` formats MDX expression `e` canonically. *)
  val exprToString : expr -> string

  (* `queryToString q` formats `select_query` `q` as valid round-trippable MDX text. *)
  val queryToString : select_query -> string

  (* `stmtToString s` formats any `statement` (`SELECT`, `DRILLTHROUGH`, `UPDATE CUBE`) as MDX text. *)
  val stmtToString : statement -> string

  (* `scriptToString stmts` formats a pass-based MDX cube script as MDX text. *)
  val scriptToString : script_stmt list -> string

  (* `stmtToDoc s` lays out statement `s` as an indented `unit Pretty.doc`. *)
  val stmtToDoc : statement -> unit Pretty.doc
end
```

### `lib/cube` — `mdx_parse_sig.sml` (`MDX_PARSE`)

```sml
(* Recursive-descent and Pratt-precedence parser for SSAS 2005+ / Mondrian MDX
   statements (`SELECT`, `DRILLTHROUGH`, `UPDATE CUBE`), standalone MDX
   expressions, MUN identifiers, and pass-based `SCOPE`/`FREEZE` MDX scripts.

   Area: Databases *)
signature MDX_PARSE =
sig
  (* Source span pointing into parsed MDX input. *)
  type span = {line : int, col : int, offset : int}

  (* Raised on lexical, syntax, or nesting-depth errors in MDX input. *)
  exception SyntaxError of {span : span, message : string}

  (* `parse s` parses a single MDX statement (`SELECT`, `DRILLTHROUGH`, or `UPDATE CUBE`) under `CubeVal.defaultLimits`.

     Raises: `SyntaxError` on invalid syntax or exceeded depth/size limits. *)
  val parse : string -> MdxAst.statement

  (* `parseWith limits s` parses a single MDX statement enforcing `limits`. *)
  val parseWith : CubeVal.limits -> string -> MdxAst.statement

  (* `parseSelect s` parses an MDX `SELECT` query directly.

     Raises: `SyntaxError` if `s` is not a `SELECT` statement. *)
  val parseSelect : string -> MdxAst.select_query

  (* `parseExpr s` parses a standalone MDX expression (such as a `WITH MEMBER` formula). *)
  val parseExpr : string -> MdxAst.expr

  (* `parseMun s` parses a bracketed or dotted MDX unique name (`[Date].[Fiscal].&[2026]`). *)
  val parseMun : string -> MdxAst.mun_segment list

  (* `parseScript s` parses a semicolon-delimited pass-based MDX cube script (`CALCULATE; SCOPE(...); ...`). *)
  val parseScript : string -> MdxAst.script_stmt list

  (* `parseScriptWith limits s` parses an MDX cube script enforcing `limits`. *)
  val parseScriptWith : CubeVal.limits -> string -> MdxAst.script_stmt list
end
```

### `lib/cube` — `cube_query_sig.sml` (`CUBE_QUERY`)

```sml
(* Idiomatic pure-SML typed OLAP/MDX query builder DSL compiling directly to
   `MdxAst.statement` / `MdxAst.select_query` without string interpolation.

   Area: Databases *)
signature CUBE_QUERY =
sig
  (* Typed MDX set expression wrapper. *)
  type set_expr

  (* Typed MDX member or tuple coordinate expression wrapper. *)
  type member_expr

  (* Typed MDX scalar numeric/value expression wrapper. *)
  type val_expr

  (* Typed MDX boolean predicate expression wrapper. *)
  type bool_expr

  (* Incremental query builder state. *)
  type query

  (* Sort direction for `order` / `orderBreak`. *)
  datatype sort_dir =
      Asc         (* Hierarchical ascending (`ASC`). *)
    | Desc        (* Hierarchical descending (`DESC`). *)
    | BAsc        (* Hierarchy-breaking ascending (`BASC`). *)
    | BDesc       (* Hierarchy-breaking descending (`BDESC`). *)

  (* Descendants flag for `descendants`. *)
  datatype desc_flag =
      Self
    | After
    | Before
    | BeforeAndAfter
    | SelfAndAfter
    | SelfAndBefore
    | SelfBeforeAfter
    | Leaves

  (* ---- References & Literals ---- *)

  (* `member path` references a member by segment list (e.g., `["Measures", "Sales"]`). *)
  val member : string list -> member_expr

  (* `memberKey (prefix, key)` references a member by natural key (`[prefix].&[key]`). *)
  val memberKey : string list * string -> member_expr

  (* `measure name` is shorthand for `member ["Measures", name]`. *)
  val measure : string -> member_expr

  (* `currentMember hierPath` produces `[hierPath].CurrentMember`. *)
  val currentMember : string list -> member_expr

  (* `tuple ms` builds a tuple coordinate `(m1, m2, ...)`. *)
  val tuple : member_expr list -> member_expr

  (* `litReal x` lifts a `real` constant into `val_expr`. *)
  val litReal : real -> val_expr

  (* `litRational q` lifts an exact `Rational.t` constant into `val_expr`. *)
  val litRational : Rational.t -> val_expr

  (* `litInt n` lifts an integer constant into `val_expr`. *)
  val litInt : int -> val_expr

  (* `litString s` lifts a string constant into `val_expr`. *)
  val litString : string -> val_expr

  (* `cellOf m` evaluates the cell value at member/tuple `m`. *)
  val cellOf : member_expr -> val_expr

  (* ---- Hierarchy Navigation & Time Intelligence ---- *)

  (* `members path` produces `[path].Members`. *)
  val members : string list -> set_expr

  (* `allMembers path` produces `[path].AllMembers` (including calculated members). *)
  val allMembers : string list -> set_expr

  (* `children m` produces the MDX `.Children` set of `m`. *)
  val children : member_expr -> set_expr

  (* `parent m` produces the MDX `.Parent` member of `m`. *)
  val parent : member_expr -> member_expr

  (* `siblings m` produces the MDX `.Siblings` set of `m`. *)
  val siblings : member_expr -> set_expr

  (* `lag (m, n)` produces `m.Lag(n)`. *)
  val lag : member_expr * int -> member_expr

  (* `lead (m, n)` produces `m.Lead(n)`. *)
  val lead : member_expr * int -> member_expr

  (* `descendants (m, levelOpt, flag)` produces `Descendants(m, level, flag)`. *)
  val descendants : member_expr * string list option * desc_flag -> set_expr

  (* `ytd mOpt` produces `YTD([m])`. *)
  val ytd : member_expr option -> set_expr

  (* `qtd mOpt` produces `QTD([m])`. *)
  val qtd : member_expr option -> set_expr

  (* `mtd mOpt` produces `MTD([m])`. *)
  val mtd : member_expr option -> set_expr

  (* `wtd mOpt` produces `WTD([m])`. *)
  val wtd : member_expr option -> set_expr

  (* `periodsToDate (levelPath, mOpt)` produces `PeriodsToDate([levelPath], [m])`. *)
  val periodsToDate : string list * member_expr option -> set_expr

  (* `parallelPeriod (levelPath, n, mOpt)` produces `ParallelPeriod([levelPath], n, [m])`. *)
  val parallelPeriod : string list * int * member_expr option -> member_expr

  (* `lastPeriods (n, mOpt)` produces `LastPeriods(n, [m])`. *)
  val lastPeriods : int * member_expr option -> set_expr

  (* ---- Set Combinators ---- *)

  (* `setOf ms` builds `{m1, m2, ...}`. *)
  val setOf : member_expr list -> set_expr

  (* `range (m1, m2)` builds `m1 : m2`. *)
  val range : member_expr * member_expr -> set_expr

  (* `crossJoin (s1, s2)` builds `CrossJoin(s1, s2)`. *)
  val crossJoin : set_expr * set_expr -> set_expr

  (* `nonEmpty (s, measureSetOpt)` builds `NonEmpty(s [, measureSet])`. *)
  val nonEmpty : set_expr * set_expr option -> set_expr

  (* `filter (s, pred)` builds `Filter(s, pred)`. *)
  val filter : set_expr * bool_expr -> set_expr

  (* `order (s, byExpr, dir)` builds `Order(s, byExpr, dir)`. *)
  val order : set_expr * val_expr * sort_dir -> set_expr

  (* `hierarchize s` builds `Hierarchize(s)`. *)
  val hierarchize : set_expr -> set_expr

  (* `union (s1, s2)` builds `Union(s1, s2)`. *)
  val union : set_expr * set_expr -> set_expr

  (* `intersect (s1, s2)` builds `Intersect(s1, s2)`. *)
  val intersect : set_expr * set_expr -> set_expr

  (* `except (s1, s2)` builds `Except(s1, s2)`. *)
  val except : set_expr * set_expr -> set_expr

  (* `topCount (s, n, byExpr)` builds `TopCount(s, n, byExpr)`. *)
  val topCount : set_expr * int * val_expr -> set_expr

  (* `bottomCount (s, n, byExpr)` builds `BottomCount(s, n, byExpr)`. *)
  val bottomCount : set_expr * int * val_expr -> set_expr

  (* `topPercent (s, pct, byExpr)` builds `TopPercent(s, pct, byExpr)`. *)
  val topPercent : set_expr * real * val_expr -> set_expr

  (* `head (s, n)` builds `Head(s, n)`. *)
  val head : set_expr * int -> set_expr

  (* `tail (s, n)` builds `Tail(s, n)`. *)
  val tail : set_expr * int -> set_expr

  (* `visualTotals s` builds `VisualTotals(s)`. *)
  val visualTotals : set_expr -> set_expr

  (* ---- Numeric, Aggregate & Logical Expressions ---- *)

  (* `add (a, b)` builds `a + b`. *)
  val add : val_expr * val_expr -> val_expr

  (* `sub (a, b)` builds `a - b`. *)
  val sub : val_expr * val_expr -> val_expr

  (* `mul (a, b)` builds `a * b`. *)
  val mul : val_expr * val_expr -> val_expr

  (* `divide (a, b)` builds `a / b`. *)
  val divide : val_expr * val_expr -> val_expr

  (* `sum (s, vOpt)` builds `Sum(s [, v])`. *)
  val sum : set_expr * val_expr option -> val_expr

  (* `avg (s, vOpt)` builds `Avg(s [, v])`. *)
  val avg : set_expr * val_expr option -> val_expr

  (* `min (s, vOpt)` builds `Min(s [, v])`. *)
  val min : set_expr * val_expr option -> val_expr

  (* `max (s, vOpt)` builds `Max(s [, v])`. *)
  val max : set_expr * val_expr option -> val_expr

  (* `count (s, excludeEmpty)` builds `Count(s, EXCLUDEEMPTY | INCLUDEEMPTY)`. *)
  val count : set_expr * bool -> val_expr

  (* `median (s, vOpt)` builds `Median(s [, v])`. *)
  val median : set_expr * val_expr option -> val_expr

  (* `stddev (s, vOpt)` builds `Stddev(s [, v])`. *)
  val stddev : set_expr * val_expr option -> val_expr

  (* `percentile (s, v, pct)` builds `Percentile(s, v, pct)`. *)
  val percentile : set_expr * val_expr * real -> val_expr

  (* `rank (m, s, byOpt)` builds `Rank(m, s [, by])`. *)
  val rank : member_expr * set_expr * val_expr option -> val_expr

  (* `iif (cond, tExpr, fExpr)` builds `IIf(cond, tExpr, fExpr)`. *)
  val iif : bool_expr * val_expr * val_expr -> val_expr

  (* `isEmpty v` builds `IsEmpty(v)`. *)
  val isEmpty : val_expr -> bool_expr

  (* `eq (a, b)` builds `a = b`. *)
  val eq : val_expr * val_expr -> bool_expr

  (* `gt (a, b)` builds `a > b`. *)
  val gt : val_expr * val_expr -> bool_expr

  (* `ge (a, b)` builds `a >= b`. *)
  val ge : val_expr * val_expr -> bool_expr

  (* `lt (a, b)` builds `a < b`. *)
  val lt : val_expr * val_expr -> bool_expr

  (* `le (a, b)` builds `a <= b`. *)
  val le : val_expr * val_expr -> bool_expr

  (* `andb (a, b)` builds `a AND b`. *)
  val andb : bool_expr * bool_expr -> bool_expr

  (* `orb (a, b)` builds `a OR b`. *)
  val orb : bool_expr * bool_expr -> bool_expr

  (* `notb a` builds `NOT a`. *)
  val notb : bool_expr -> bool_expr

  (* ---- Query Assembly & Lowering to `MdxAst` ---- *)

  (* `fromCube name` starts a query targeting cube `name`. *)
  val fromCube : string -> query

  (* `fromSubselect sub` starts a query over nested subselect `sub`. *)
  val fromSubselect : query -> query

  (* `withMember {mun, expr, solveOrder, formatString} q` adds a calculated member to `q`. *)
  val withMember : {
    mun : string list,
    expr : val_expr,
    solveOrder : int option,
    formatString : string option
  } -> query -> query

  (* `withSet {name, expr} q` adds a named set to `q`. *)
  val withSet : {name : string, expr : set_expr} -> query -> query

  (* `onAxis {axis, nonEmpty, expr, having} q` attaches axis `axis` to `q`. *)
  val onAxis : {
    axis : MdxAst.axis_id,
    nonEmpty : bool,
    expr : set_expr,
    having : bool_expr option
  } -> query -> query

  (* `onColumns (nonEmpty, s) q` attaches `s` on `AxisColumns`. *)
  val onColumns : bool * set_expr -> query -> query

  (* `onRows (nonEmpty, s) q` attaches `s` on `AxisRows`. *)
  val onRows : bool * set_expr -> query -> query

  (* `onPages (nonEmpty, s) q` attaches `s` on `AxisPages`. *)
  val onPages : bool * set_expr -> query -> query

  (* `whereSlicer m q` sets the `WHERE` slicer tuple/member `m` on `q`. *)
  val whereSlicer : member_expr -> query -> query

  (* `toSelectQuery q` lowers `q` to an exact `MdxAst.select_query`. *)
  val toSelectQuery : query -> MdxAst.select_query

  (* `toMdxString q` renders `q` as canonical MDX text. *)
  val toMdxString : query -> string
end
```

### `lib/cube` — `cell_set_sig.sml` (`CELL_SET`)

```sml
(* Multi-axis N-dimensional OLAP query result tensor (`CellSet.t`), execution
   telemetry (`exec_stats`), and zero-glue export bridges to `Rel.t` and
   `Json.value`.

   Area: Databases *)
signature CELL_SET =
sig
  (* ---- Types ---- *)

  (* Single position (member tuple) along one query axis. *)
  type axis_pos = {
    ordinal : int,                         (* 0-based position index along this axis. *)
    members : CubeDim.member_info list     (* One member per hierarchy projected onto this axis. *)
  }

  (* Evaluated query axis (`COLUMNS`, `ROWS`, `PAGES`, ..., `AXIS(n)`). *)
  type axis = {
    axisId : MdxAst.axis_id,               (* Axis identity. *)
    hierarchies : string list,             (* Qualified `[Dim].[Hier]` names on this axis. *)
    positions : axis_pos vector            (* Ordered tuple positions on this axis. *)
  }

  (* Evaluated cell value together with coordinate metadata and formatting. *)
  type cell = {
    ordinal : int,                         (* Linear cell ordinal (`axis0 + len0 * (axis1 + ...)`). *)
    coords : int list,                     (* Coordinate index on each axis `[i0, i1, ...]`. *)
    value : CubeVal.cell_val,              (* Exact or floating-point value, `Empty`, or `VError`. *)
    formatted : string,                    (* String produced by `FORMAT_STRING` or default formatting. *)
    formatString : string option,          (* Active `FORMAT_STRING`, if any. *)
    solveOrder : int                       (* Winning `SOLVE_ORDER` pass that produced this cell. *)
  }

  (* Execution telemetry recorded when evaluating a `CellSet`. *)
  type exec_stats = {
    molapHits : int,                       (* Subcube batches served from materialized MOLAP/HOLAP cuboids. *)
    rolapRelBatches : int,                 (* Subcube batches evaluated by in-memory `lib/relation`. *)
    rolapSqliteBatches : int,              (* Subcube batches pushed down to `RelSqlite`. *)
    sqliteRowsFetched : int,               (* Total rows pulled across `RelSqlite` cursors. *)
    calcPasses : int,                      (* Number of `SCOPE` / `SOLVE_ORDER` / `CELL CALCULATION` passes run. *)
    cellsEvaluated : int,                  (* Total cells evaluated in the result tensor. *)
    cellsNonEmpty : int,                   (* Non-empty cells in the result tensor. *)
    pushedSqls : string list               (* Generated SQL statements from `RelSqlite` pushdown, if any. *)
  }

  (* Immutable multi-axis OLAP query result tensor. *)
  type t

  (* Raised on out-of-range axis or cell coordinate lookups. *)
  exception CellBounds of string

  (* ---- Construction & Accessors ---- *)

  (* `make spec` constructs an immutable `CellSet.t` from evaluated axes, slicer, cells, and stats. *)
  val make : {
    cubeName : string,
    slicer : CubeDim.member_info list,
    axes : axis vector,
    cells : cell vector,
    stats : exec_stats
  } -> t

  (* `cubeName cs` returns the queried cube name. *)
  val cubeName : t -> string

  (* `slicer cs` returns the effective slicer member tuple. *)
  val slicer : t -> CubeDim.member_info list

  (* `axisCount cs` returns the number of axes in `cs`. *)
  val axisCount : t -> int

  (* `axes cs` returns all evaluated axes in ordinal order. *)
  val axes : t -> axis vector

  (* `axisAt (cs, i)` returns axis `i`.

     Raises: `CellBounds` if `i` is out of bounds. *)
  val axisAt : t * int -> axis

  (* `cellCount cs` returns the total number of cells in `cs`. *)
  val cellCount : t -> int

  (* `nonEmptyCount cs` returns the number of non-empty cells in `cs`. *)
  val nonEmptyCount : t -> int

  (* `cellAt (cs, coords)` returns the cell at multi-axis indices `coords`.

     Raises: `CellBounds` if `coords` has wrong arity or out-of-range indices. *)
  val cellAt : t * int list -> cell

  (* `cellByOrdinal (cs, ord)` returns the cell at linear ordinal `ord`.

     Raises: `CellBounds` if `ord` is out of range. *)
  val cellByOrdinal : t * int -> cell

  (* `valueAt (cs, coords)` returns `#value (cellAt (cs, coords))`. *)
  val valueAt : t * int list -> CubeVal.cell_val

  (* `stats cs` returns execution telemetry `exec_stats` for `cs`. *)
  val stats : t -> exec_stats

  (* ---- Ecosystem Export Bridges ---- *)

  (* `toRel cs` flattens multi-axis `cs` into a columnar `Rel.t` (one column per axis hierarchy + `value` / `formatted`) for piping into `lib/relation`, `lib/csv`, or `lib/plot`. *)
  val toRel : t -> Rel.t

  (* `toJson cs` encodes `cs` as a structured `Json.value` object (`axes`, `slicer`, `cells`, `stats`). *)
  val toJson : t -> Json.value
end
```

### `lib/cube` — `cube_security_sig.sml` (`CUBE_SECURITY`)

```sml
(* Pure-value role-based dimension security (allowed/denied member sets with
   VisualTotals vs. non-visual totals), cell read/write masks, and Perspective
   filtering.

   Area: Databases *)
signature CUBE_SECURITY =
sig
  (* ---- Types ---- *)

  (* Access control rule for one dimension hierarchy. *)
  type hierarchy_grant = {
    dimName : string,                   (* Dimension role name. *)
    hierName : string,                  (* Hierarchy name (empty matches default hierarchy). *)
    allowedMembers : string list option, (* `SOME muns` restricts visibility to `muns` and ancestors/descendants; `NONE` allows all. *)
    deniedMembers : string list,        (* Explicitly denied member unique names. *)
    visualTotals : bool,                (* `true`: parent rollups sum only allowed children; `false`: show unrestricted database totals. *)
    defaultMember : string option       (* Optional override for the hierarchy's default member under this role. *)
  }

  (* Cell-level MDX predicate guard for reading or writing specific coordinates. *)
  type cell_grant = {
    readExpr : MdxAst.expr option,      (* MDX boolean predicate authorizing cell reads (`NONE` = allow all). *)
    writeExpr : MdxAst.expr option      (* MDX boolean predicate authorizing `UPDATE CUBE` writes (`NONE` = deny all unless `writebackAllowed`). *)
  }

  (* Immutable role specification passed to `Cube.withRole` or `CubeXmla.handle`. *)
  type role = {
    name : string,                      (* Role name. *)
    allowedCubes : string list option,  (* `NONE` allows all cubes; `SOME names` restricts visible cubes. *)
    allowedMeasures : string list option, (* `NONE` allows all visible measures; `SOME names` restricts measures. *)
    deniedMeasures : string list,       (* Explicitly denied measure names. *)
    hierarchyGrants : hierarchy_grant list, (* Per-hierarchy member grants and `VisualTotals` settings. *)
    cellGrant : cell_grant,             (* Cell-level read/write predicates. *)
    drillthroughAllowed : bool,         (* Whether `DRILLTHROUGH` is permitted for this role. *)
    writebackAllowed : bool             (* Whether `UPDATE CUBE` writeback is permitted for this role. *)
  }

  (* ---- Constructors & Enforcement Helpers ---- *)

  (* Unrestricted administrative role allowing all cubes, measures, members, drill-through, and writeback. *)
  val allowAll : role

  (* Read-only unrestricted role permitting queries and drill-through but denying `UPDATE CUBE` writeback. *)
  val readOnlyAll : role

  (* `canAccessCube (r, cubeName)` is `true` iff `r` permits reading `cubeName`. *)
  val canAccessCube : role * string -> bool

  (* `canAccessMeasure (r, measureName)` is `true` iff `r` permits accessing `measureName`. *)
  val canAccessMeasure : role * string -> bool

  (* `grantForHierarchy (r, dimName, hierName)` returns the matching `hierarchy_grant`, if any. *)
  val grantForHierarchy : role * string * string -> hierarchy_grant option

  (* `isMemberAllowed (r, h, id)` checks whether surrogate member `id` in `h` is visible under role `r`. *)
  val isMemberAllowed : role * CubeDim.hierarchy * CubeDim.member_id -> bool

  (* `visibleMembers (r, h, ids)` filters surrogate member ids `ids` to those authorized by role `r`. *)
  val visibleMembers : role * CubeDim.hierarchy * CubeDim.member_id vector -> CubeDim.member_id vector

  (* `applyPerspective (persp, schema)` projects `schema` onto named perspective `persp`. *)
  val applyPerspective : CubeSchema.perspective_def * CubeSchema.cube_def -> CubeSchema.cube_def
end
```

### `lib/cube` — `cube_store_sig.sml` (`CUBE_STORE`)

```sml
(* Unified MOLAP/HOLAP surrogate-encoded cuboid storage (dense `RealVector` /
   `Rational.t` tiles and compressed sparse CSR blocks), Harinarayan-Rajaraman-
   Ullman (1996) greedy cuboid lattice advisor, bidirectional `RelPlan.backend_source`
   cuboid export, and O(|delta|) `RelIvm` incremental refresh.

   Area: Databases *)
signature CUBE_STORE =
sig
  (* ---- Types & Exceptions ---- *)

  (* Cube query execution and storage routing mode. *)
  datatype storage_mode =
      ModeRolap     (* Always compile subcube batches directly to `Rel` / `RelSqlite` without cuboid lookup. *)
    | ModeMolap     (* Serve queries from materialized surrogate-encoded MOLAP cuboids (materializing base cuboid on build). *)
    | ModeHolap     (* Route queries to cheapest covering materialized cuboid and fall back to ROLAP / `RelSqlite` when uncovered. *)

  (* Physical storage layout selected automatically per cuboid based on fill density. *)
  datatype cuboid_layout =
      DenseTile     (* Flat dense unboxed `RealVector` (or `Rational.t vector`) tile indexed by dense stride. *)
    | SparseCsr     (* Compressed sparse surrogate-tuple CSR/hash block for high-cardinality sparse cuboids. *)

  (* Canonical identifier of one aggregation cuboid in the multidimensional product lattice: sorted `(dimRoleName, levelDepth)` pairs (`[]` is the apex `[All]` cuboid). *)
  type cuboid_id = (string * int) list

  (* Runtime statistics for a single materialized cuboid. *)
  type cuboid_stats = {
    id : cuboid_id,          (* Lattice coordinate of this cuboid. *)
    measureGroup : string,   (* Owning measure group name. *)
    rowCount : int,          (* Number of stored non-empty cells / entries. *)
    memoryBytes : int,       (* Estimated resident heap bytes. *)
    layout : cuboid_layout,  (* `DenseTile` or `SparseCsr`. *)
    hits : int,              (* Number of subcube queries routed to this cuboid. *)
    refreshes : int          (* Number of incremental `RelIvm` delta refreshes applied. *)
  }

  (* Output of the Harinarayan-Rajaraman-Ullman (1996) greedy cuboid lattice advisor. *)
  type hru_plan = {
    selected : cuboid_id list, (* Ordered list of recommended cuboids selected under budget. *)
    estimatedBytes : int,      (* Total estimated memory footprint of `selected`. *)
    estimatedSpeedup : real,   (* Estimated workload scan-cost reduction factor (`>= 1.0`). *)
    latticeNodes : int         (* Total candidate nodes evaluated in the dimension-level lattice. *)
  }

  (* Single materialized MOLAP/HOLAP cuboid. *)
  type cuboid

  (* Immutable collection of materialized cuboids for a cube, with budget enforcement. *)
  type store

  (* Raised on cuboid memory-budget exceedance or schema/coordinate mismatch. *)
  exception StoreError of string

  (* ---- Store Lifecycle & HRU Greedy Lattice Advisor ---- *)

  (* `empty budgetBytes` creates an empty cuboid store bounded by `budgetBytes`. *)
  val empty : int -> store

  (* `budgetBytes st` returns the maximum resident byte budget configured on `st`. *)
  val budgetBytes : store -> int

  (* `totalBytes st` returns the sum of estimated resident bytes across all materialized cuboids in `st`. *)
  val totalBytes : store -> int

  (* `cuboidCount st` returns the number of materialized cuboids in `st`. *)
  val cuboidCount : store -> int

  (* `listStats st` returns `cuboid_stats` for every materialized cuboid in `st`. *)
  val listStats : store -> cuboid_stats list

  (* `adviseHru spec` runs Harinarayan-Rajaraman-Ullman greedy benefit-per-byte selection over the dimension-level lattice under `budgetBytes` and `maxCuboids`. *)
  val adviseHru : {
    dims : (string * int list) list,     (* `(dimRoleName, levelCardinalitiesTopDown)` per dimension. *)
    baseFactRows : int,                  (* Cardinality of the base fact table. *)
    bytesPerCell : int,                  (* Estimated bytes per stored cuboid cell. *)
    budgetBytes : int,                   (* Strict memory cap for selected cuboids. *)
    maxCuboids : int,                    (* Maximum number of cuboids to select. *)
    workload : cuboid_id list option     (* Optional weighted query workload; `NONE` weights all lattice nodes uniformly. *)
  } -> hru_plan

  (* `covers (cuboidId, requestedId)` is `true` iff `cuboidId` is at least as fine-grained as `requestedId` on every dimension and can roll up to answer `requestedId`. *)
  val covers : cuboid_id * cuboid_id -> bool

  (* `findBestCovering (st, mgName, requestedId)` finds the smallest materialized cuboid in `st` covering `(mgName, requestedId)`. *)
  val findBestCovering : store * string * cuboid_id -> cuboid option

  (* `findExact (st, mgName, id)` looks up the exact cuboid `(mgName, id)` in `st`. *)
  val findExact : store * string * cuboid_id -> cuboid option

  (* `materializeCuboid spec st` builds and inserts cuboid `id` from fact/joined `Rel.t` `source`, automatically choosing `DenseTile` vs. `SparseCsr` and enforcing `budgetBytes`.

     Raises: `StoreError` if adding the cuboid would exceed `budgetBytes`. *)
  val materializeCuboid : {
    measureGroup : string,
    id : cuboid_id,
    dimKeyCols : (string * int RelCol.col) list,
    measures : CubeSchema.measure_def list,
    source : Rel.t,
    denseThreshold : real
  } -> store -> store

  (* `dropCuboid (mgName, id) st` removes cuboid `(mgName, id)` from `st`. *)
  val dropCuboid : string * cuboid_id -> store -> store

  (* ---- Probing, `RelIvm` Incremental Refresh & `RelPlan.backend_source` Bridge ---- *)

  (* `probe (c, coords, measureName)` looks up the cell at surrogate `coords` for `measureName` in cuboid `c`. *)
  val probe : cuboid * int list * string -> CubeVal.cell_val

  (* `rollupFrom (c, targetCoords, measureName)` aggregates matching entries of covering cuboid `c` into `targetCoords`. *)
  val rollupFrom : cuboid * (int * int list) list * string -> CubeVal.cell_val

  (* `applyDelta spec st` updates additive cuboids of a measure group with signed fact deltas in O(|delta|) via `RelIvm`. *)
  val applyDelta : {
    measureGroup : string,
    dimKeyCols : (string * int RelCol.col) list,
    measures : CubeSchema.measure_def list,
    insertions : Rel.t,
    deletions : Rel.t
  } -> store -> store

  (* `toBackendSource (c, dimCols, measureCols)` exports cuboid `c` as a pushdown `RelPlan.backend_source` for `Rel.fromBackend`. *)
  val toBackendSource : cuboid * (string * RelCol.any_col) list * (string * RelCol.any_col) list -> RelPlan.backend_source

  (* `cuboidIdToString id` formats `id` canonically for `explain` plans and stats. *)
  val cuboidIdToString : cuboid_id -> string
end
```

### `lib/cube` — `cube_writeback_sig.sml` (`CUBE_WRITEBACK`)

```sml
(* Immutable persistent what-if scenario overlays and SSAS/XMLA `UPDATE CUBE`
   splashing/allocation engine supporting all four allocation modes plus custom
   weight expressions, exact `Rational.t` sum conservation, scenario
   fork/diff/merge/rollback, and commit back to `Rel.t` or `Sqlite.db`.

   Area: Databases *)
signature CUBE_WRITEBACK =
sig
  (* ---- Types & Exceptions ---- *)

  (* Leaf coordinate key identifying a single base-grain cube cell: `(measureName, [(dimRole, leafMemberId), ...])`. *)
  type leaf_coord = string * (string * CubeDim.member_id) list

  (* Immutable persistent what-if scenario holding signed delta overlays over a base cube. *)
  type scenario

  (* Diagnostic summary of one writeback/splashing allocation step. *)
  type alloc_result = {
    scenario : scenario,              (* Updated immutable scenario (parent scenario remains unchanged for instant rollback). *)
    leavesUpdated : int,              (* Number of leaf cells modified. *)
    targetDelta : CubeVal.cell_val,   (* Requested aggregate delta at the target cell. *)
    allocatedSum : CubeVal.cell_val   (* Exact sum of deltas applied across all updated leaves (equals `targetDelta` under exact `Rational.t`). *)
  }

  (* Raised on allocation violations (zero total weight, exceeded `maxWritebackLeaves`, non-writable measure, or security denial). *)
  exception WritebackError of string

  (* ---- Scenario Lifecycle ---- *)

  (* `empty name` creates an empty named scenario with zero deltas. *)
  val empty : string -> scenario

  (* `name sc` returns the scenario name. *)
  val name : scenario -> string

  (* `fork (newName, sc)` creates an O(1) persistent branch of scenario `sc` named `newName`. *)
  val fork : string * scenario -> scenario

  (* `deltaCount sc` returns the number of non-zero leaf deltas stored in `sc`. *)
  val deltaCount : scenario -> int

  (* `lookupDelta (sc, coord)` returns the signed delta stored at leaf `coord` (or `CubeVal.Empty` if untouched). *)
  val lookupDelta : scenario * leaf_coord -> CubeVal.cell_val

  (* `allDeltas sc` lists all non-zero `(leaf_coord, delta)` entries in deterministic order. *)
  val allDeltas : scenario -> (leaf_coord * CubeVal.cell_val) list

  (* ---- Allocation & Scenario Operations ---- *)

  (* `allocate spec sc` applies a single `UPDATE CUBE`-style allocation over `leaves` (`(leaf_coord, baseValue, weightOpt)`), respecting `allocMode`, `precision`, and `maxLeaves`.

     Raises: `WritebackError` if `leaves` is empty, exceeds `maxLeaves`, or has zero total weight under weighted allocation. *)
  val allocate : {
    allocMode : MdxAst.alloc_mode,
    precision : CubeSchema.precision_mode,
    currentTotal : CubeVal.cell_val,
    targetValue : CubeVal.cell_val,
    leaves : (leaf_coord * CubeVal.cell_val * CubeVal.cell_val option) list,
    maxLeaves : int
  } -> scenario -> alloc_result

  (* `merge {name, base, overlay}` combines two scenarios by summing leaf deltas (`overlay` applied atop `base`). *)
  val merge : {name : string, base : scenario, overlay : scenario} -> scenario

  (* `diff (scA, scB)` computes a columnar `Rel.t` showing every leaf coordinate whose delta differs between `scA` and `scB`. *)
  val diff : scenario * scenario -> Rel.t

  (* `toRel sc` materializes all non-zero deltas of `sc` as an audit `Rel.t`. *)
  val toRel : scenario -> Rel.t

  (* `commitToSqlite {db, tableName, scenario}` writes all scenario delta rows into SQLite writeback table `tableName`. *)
  val commitToSqlite : {db : Sqlite.db, tableName : string, scenario : scenario} -> unit
end
```

### `lib/cube` — `cube_plan_sig.sml` (`CUBE_PLAN`)

```sml
(* Logical and physical OLAP/MDX query plans, subcube batch extraction,
   ROLAP/MOLAP/HOLAP storage routing decisions, pushed SQL previews, and
   plan explainers.

   Area: Databases *)
signature CUBE_PLAN =
sig
  (* ---- Types ---- *)

  (* Batched subcube coordinate request extracted from query axes and slicer before touching storage. *)
  type subcube_req = {
    measureGroup : string,                  (* Target measure group. *)
    measures : string list,                 (* Base measures required in this batch. *)
    cuboidId : CubeStore.cuboid_id,         (* Grain needed to answer this batch. *)
    dimFilters : (string * CubeDim.member_id list) list (* Member filters per dimension role. *)
  }

  (* Physical execution operator tree node for an MDX or OLAP query. *)
  datatype plan_node =
      MolapCuboidScan of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        layout : CubeStore.cuboid_layout,
        exact : bool
      }
    | RolapRelScan of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        relPlanDesc : string
      }
    | RolapSqlitePushdown of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        sqlPreview : string
      }
    | SemiAdditiveScan of {
        measure : string,
        aggKind : CubeSchema.agg_kind,
        timeDim : string,
        child : plan_node
      }
    | ParentChildRollup of {
        dimRole : string,
        hierName : string,
        child : plan_node
      }
    | WritebackOverlay of {
        scenarioName : string,
        deltaCount : int,
        child : plan_node
      }
    | SecurityFilter of {
        roleName : string,
        visualTotals : bool,
        child : plan_node
      }
    | CalcPassEval of {
        calcMembers : string list,
        scopeCount : int,
        maxSolveOrder : int,
        children : plan_node list
      }
    | AxisAssemble of {
        axisCount : int,
        nonEmptyAxes : int list,
        dialect : CubeSchema.dialect_mode,
        child : plan_node
      }
    | DrillthroughScan of {
        measureGroup : string,
        maxRows : int option,
        pushedSql : string option
      }

  (* Compiled OLAP/MDX physical execution plan. *)
  type t

  (* ---- Construction & Diagnostics ---- *)

  (* `make spec` constructs a `CubePlan.t` from root node, subcube requests, storage mode, and cost estimate. *)
  val make : {
    cubeName : string,
    mode : CubeStore.storage_mode,
    root : plan_node,
    subcubes : subcube_req list,
    estimatedCost : real
  } -> t

  (* `cubeName p` returns the target cube name of `p`. *)
  val cubeName : t -> string

  (* `storageMode p` returns the storage mode (`ModeRolap`/`ModeMolap`/`ModeHolap`) used when planning `p`. *)
  val storageMode : t -> CubeStore.storage_mode

  (* `root p` returns the root `plan_node` of `p`. *)
  val root : t -> plan_node

  (* `subcubeRequests p` lists the batched `subcube_req`s extracted for `p`. *)
  val subcubeRequests : t -> subcube_req list

  (* `estimatedCost p` returns the planner's estimated scan/compute cost for `p`. *)
  val estimatedCost : t -> real

  (* `usesMolapCuboid p` is `true` iff any node in `p` routes to a materialized `MolapCuboidScan`. *)
  val usesMolapCuboid : t -> bool

  (* `usesSqlitePushdown p` is `true` iff any node in `p` pushes a subcube batch to `RolapSqlitePushdown`. *)
  val usesSqlitePushdown : t -> bool

  (* `explain p` renders `p` as a compact multi-line indented text plan tree. *)
  val explain : t -> string

  (* `toDoc p` renders `p` as a `unit Pretty.doc` for logs and REPL inspection. *)
  val toDoc : t -> unit Pretty.doc
end
```

### `lib/cube` — `cube_sig.sml` (`CUBE`)

```sml
(* Top-level pure-SML '97 multidimensional OLAP & MDX cube engine unifying
   ROLAP (`Rel`/`RelSqlite` pushdown), MOLAP (compressed surrogate cuboids +
   HRU greedy advisor), HOLAP (covering-cuboid routing + `RelIvm` incremental
   refresh), pass-based `SCOPE`/`SOLVE_ORDER` MDX evaluation, `DRILLTHROUGH`,
   immutable `UPDATE CUBE` writeback scenarios, and role-based security.

   Area: Databases *)
signature CUBE =
sig
  (* ---- Types & Exceptions ---- *)

  (* Fact-table data source backing one measure group (in-memory `Rel.t` or live SQLite pushdown). *)
  datatype fact_source =
      FactRel of Rel.t
    | FactSqlite of {
        db : Sqlite.db,
        table : string,
        cols : RelCol.any_col list
      }

  (* Build-time options controlling initial storage mode, dialect, cuboid budget, and security/DoS limits. *)
  type build_options = {
    mode : CubeStore.storage_mode,          (* Initial execution mode (`ModeHolap` default). *)
    dialect : CubeSchema.dialect_mode,      (* `DialectSsas` default or `DialectMondrian3`. *)
    limits : CubeVal.limits,                (* Explicit DoS / bounded-memory resource caps. *)
    autoAdviseCuboids : bool,               (* When `true` in `ModeHolap`/`ModeMolap`, auto-select cuboids via HRU on build. *)
    maxAutoCuboids : int,                   (* Maximum cuboids selected if `autoAdviseCuboids = true`. *)
    denseThreshold : real                   (* Density threshold `[0.0, 1.0]` for `DenseTile` vs. `SparseCsr` (default `0.25`). *)
  }

  (* Immutable live OLAP cube instance. *)
  type t

  (* Immutable named catalog of live cubes for multi-cube `FROM [Cube]` and XMLA `Discover`/`Execute`. *)
  type catalog

  (* Raised on invalid cube construction, unknown cube/member/measure, or execution failures. *)
  exception CubeError of string

  (* ---- Defaults, Construction & Configuration ---- *)

  (* Default build options (`ModeHolap`, `DialectSsas`, `CubeVal.defaultLimits`, `autoAdviseCuboids = false`, `denseThreshold = 0.25`). *)
  val defaultOptions : build_options

  (* `build spec` constructs a live `Cube.t` under `defaultOptions`.

     Raises: `CubeError` or `CubeSchema.SchemaError` on schema/dimension mismatch. *)
  val build : {
    schema : CubeSchema.cube_def,
    dimensions : CubeDim.dimension list,
    facts : (string * fact_source) list
  } -> t

  (* `buildWithOptions opts spec` constructs a live `Cube.t` under explicit `opts`. *)
  val buildWithOptions : build_options -> {
    schema : CubeSchema.cube_def,
    dimensions : CubeDim.dimension list,
    facts : (string * fact_source) list
  } -> t

  (* `withMode mode c` returns a view of `c` executing under storage mode `mode` (`ModeRolap`, `ModeMolap`, `ModeHolap`). *)
  val withMode : CubeStore.storage_mode -> t -> t

  (* `withDialect d c` switches MDX semantic compatibility (`DialectSsas` vs. `DialectMondrian3`). *)
  val withDialect : CubeSchema.dialect_mode -> t -> t

  (* `withLimits lim c` attaches explicit DoS/memory limits `lim` to `c`. *)
  val withLimits : CubeVal.limits -> t -> t

  (* `withRole roleOpt c` attaches or clears a `CubeSecurity.role` for all subsequent queries, drill-throughs, and writebacks. *)
  val withRole : CubeSecurity.role option -> t -> t

  (* `withPerspective nameOpt c` activates or clears a named perspective defined in `schema c`. *)
  val withPerspective : string option -> t -> t

  (* `withScenario scOpt c` attaches or clears an immutable `CubeWriteback.scenario` overlay on `c`. *)
  val withScenario : CubeWriteback.scenario option -> t -> t

  (* `withScript mdxScript c` attaches a pass-based `CALCULATE; SCOPE(...); ...` MDX cube script to `c`. *)
  val withScript : string -> t -> t

  (* ---- Inspection ---- *)

  (* `name c` returns the cube name. *)
  val name : t -> string

  (* `schema c` returns the effective `CubeSchema.cube_def` (after any active perspective). *)
  val schema : t -> CubeSchema.cube_def

  (* `dimensions c` returns all compiled `CubeDim.dimension`s of `c`. *)
  val dimensions : t -> CubeDim.dimension list

  (* `findDimension (c, roleName)` looks up dimension role `roleName` in `c`. *)
  val findDimension : t * string -> CubeDim.dimension option

  (* `storageMode c` returns the active `CubeStore.storage_mode` of `c`. *)
  val storageMode : t -> CubeStore.storage_mode

  (* `dialect c` returns the active `CubeSchema.dialect_mode` of `c`. *)
  val dialect : t -> CubeSchema.dialect_mode

  (* `limits c` returns the active `CubeVal.limits` of `c`. *)
  val limits : t -> CubeVal.limits

  (* `activeScenario c` returns the currently attached writeback scenario, if any. *)
  val activeScenario : t -> CubeWriteback.scenario option

  (* `activeRole c` returns the currently attached security role, if any. *)
  val activeRole : t -> CubeSecurity.role option

  (* ---- Cuboid Lattice Optimization, Materialization & Incremental Refresh ---- *)

  (* `adviseCuboids {measureGroup, budgetBytes, maxCuboids, workload} c` runs the HRU greedy cuboid advisor on `c`. *)
  val adviseCuboids : {
    measureGroup : string,
    budgetBytes : int,
    maxCuboids : int,
    workload : CubeStore.cuboid_id list option
  } -> t -> CubeStore.hru_plan

  (* `materializeCuboids (mgName, ids) c` materializes cuboids `ids` for `mgName` into `c`'s `CubeStore`. *)
  val materializeCuboids : string * CubeStore.cuboid_id list -> t -> t

  (* `materializeHru {measureGroup, budgetBytes, maxCuboids, workload} c` runs `adviseCuboids` and materializes every selected cuboid in one step. *)
  val materializeHru : {
    measureGroup : string,
    budgetBytes : int,
    maxCuboids : int,
    workload : CubeStore.cuboid_id list option
  } -> t -> t * CubeStore.hru_plan

  (* `cuboidStats c` returns `CubeStore.cuboid_stats` for every materialized cuboid in `c`. *)
  val cuboidStats : t -> CubeStore.cuboid_stats list

  (* `cuboidAsBackend (mgName, id) c` exports materialized cuboid `(mgName, id)` as a pushdown `RelPlan.backend_source` for `lib/relation`. *)
  val cuboidAsBackend : string * CubeStore.cuboid_id -> t -> RelPlan.backend_source option

  (* `applyDelta spec c` incrementally refreshes facts and additive cuboids of a measure group in O(|delta|) using `RelIvm`. *)
  val applyDelta : {
    measureGroup : string,
    insertions : Rel.t,
    deletions : Rel.t
  } -> t -> t

  (* `refresh c` rebuilds all materialized cuboids from the underlying fact sources. *)
  val refresh : t -> t

  (* ---- MDX & Typed SML Query Execution, Planning, Drill-Through & Writeback ---- *)

  (* `planMdx c mdx` parses and compiles MDX statement `mdx` into a `CubePlan.t` without executing storage scans. *)
  val planMdx : t -> string -> CubePlan.t

  (* `planSelect c q` compiles `MdxAst.select_query` `q` into a `CubePlan.t`. *)
  val planSelect : t -> MdxAst.select_query -> CubePlan.t

  (* `explainMdx c mdx` returns a readable text physical execution plan for `mdx`. *)
  val explainMdx : t -> string -> string

  (* `executeMdx c mdx` parses, plans, and executes MDX `SELECT` string `mdx` against `c`. *)
  val executeMdx : t -> string -> CellSet.t

  (* `executeSelect c q` plans and executes `MdxAst.select_query` `q` against `c`. *)
  val executeSelect : t -> MdxAst.select_query -> CellSet.t

  (* `query c q` executes typed SML `CubeQuery.query` `q` against `c`. *)
  val query : t -> CubeQuery.query -> CellSet.t

  (* `drillthroughMdx c mdx` executes an MDX `DRILLTHROUGH` statement and returns the underlying detail rows as `Rel.t`. *)
  val drillthroughMdx : t -> string -> Rel.t

  (* `drillthroughCell {cellSet, coords, maxRows} c` drills through cell `coords` of `cellSet` to underlying fact/dimension rows as `Rel.t`. *)
  val drillthroughCell : {
    cellSet : CellSet.t,
    coords : int list,
    maxRows : int option
  } -> t -> Rel.t

  (* `updateCubeMdx c mdx` executes an MDX `UPDATE CUBE` writeback statement into `c`'s immutable scenario overlay, returning `(updatedCube, allocResult)`. *)
  val updateCubeMdx : t -> string -> t * CubeWriteback.alloc_result

  (* ---- Ergonomic High-Level OLAP Navigation ---- *)

  (* `slice {cols, rows, whereMuns} c` executes a concise 2-axis slice query from bracketed MUN lists. *)
  val slice : {cols : string list, rows : string list, whereMuns : string list} -> t -> CellSet.t

  (* `drillDown {cellSet, axis, memberMun} c` expands `memberMun` to its children on `axis` and re-evaluates. *)
  val drillDown : {cellSet : CellSet.t, axis : MdxAst.axis_id, memberMun : string} -> t -> CellSet.t

  (* `rollUp {cellSet, axis, memberMun} c` collapses `memberMun` and its siblings to its parent on `axis` and re-evaluates. *)
  val rollUp : {cellSet : CellSet.t, axis : MdxAst.axis_id, memberMun : string} -> t -> CellSet.t

  (* ---- Multi-Cube Catalog ---- *)

  (* `makeCatalog {name, cubes}` creates a named catalog of live cubes. *)
  val makeCatalog : {name : string, cubes : t list} -> catalog

  (* `catalogName cat` returns the catalog name. *)
  val catalogName : catalog -> string

  (* `catalogCubes cat` lists all live cubes in `cat`. *)
  val catalogCubes : catalog -> t list

  (* `findCube (cat, cubeName)` looks up cube `cubeName` in `cat` (case-insensitively). *)
  val findCube : catalog * string -> t option

  (* `executeInCatalog cat mdx` parses `mdx`, resolves `FROM [CubeName]` in `cat`, and executes it. *)
  val executeInCatalog : catalog -> string -> CellSet.t
end
```

### `lib/cube` — `cube_schema_codec_sig.sml` (`CUBE_SCHEMA_CODEC`)

```sml
(* Demand-loaded Mondrian 3/4 XML (`lib/xml`) and JSON (`lib/json`) schema
   parsers and emitters for `CubeSchema.catalog_def` and `CubeSchema.cube_def`.

   Area: Databases *)
signature CUBE_SCHEMA_CODEC =
sig
  (* Raised on invalid Mondrian XML or JSON schema structure or exceeded limits. *)
  exception CodecError of string

  (* ---- Mondrian XML Schema (`lib/xml`) ---- *)

  (* `fromMondrianXml xml` parses a Mondrian 3/4 XML `<Schema>` string into a `CubeSchema.catalog_def` under `CubeVal.defaultLimits`.

     Raises: `CodecError` on malformed XML or invalid schema attributes. *)
  val fromMondrianXml : string -> CubeSchema.catalog_def

  (* `fromMondrianXmlWith limits xml` parses a Mondrian XML `<Schema>` string enforcing `limits`. *)
  val fromMondrianXmlWith : CubeVal.limits -> string -> CubeSchema.catalog_def

  (* `fromMondrianDoc doc` converts a parsed `Xml.document` into a `CubeSchema.catalog_def`. *)
  val fromMondrianDoc : Xml.document -> CubeSchema.catalog_def

  (* `toMondrianDoc cat` emits `cat` as a standards-compatible Mondrian XML `Xml.document`. *)
  val toMondrianDoc : CubeSchema.catalog_def -> Xml.document

  (* `toMondrianXml cat` serializes `cat` as a UTF-8 Mondrian XML `<Schema>` string. *)
  val toMondrianXml : CubeSchema.catalog_def -> string

  (* ---- JSON Schema (`lib/json`) ---- *)

  (* `fromJson v` decodes `CubeSchema.catalog_def` from `Json.value` `v`.

     Raises: `CodecError` on missing or mistyped JSON fields. *)
  val fromJson : Json.value -> CubeSchema.catalog_def

  (* `fromJsonString s` parses JSON text `s` into `CubeSchema.catalog_def` under `CubeVal.defaultLimits`. *)
  val fromJsonString : string -> CubeSchema.catalog_def

  (* `fromJsonStringWith limits s` parses JSON text `s` enforcing `limits`. *)
  val fromJsonStringWith : CubeVal.limits -> string -> CubeSchema.catalog_def

  (* `toJson cat` encodes `cat` as a structured `Json.value`. *)
  val toJson : CubeSchema.catalog_def -> Json.value

  (* `toJsonString cat` serializes `cat` as indented RFC 8259 JSON text. *)
  val toJsonString : CubeSchema.catalog_def -> string
end
```

### `lib/cube` — `cube_xmla_sig.sml` (`CUBE_XMLA`)

```sml
(* Demand-loaded pure-value XMLA 1.1 (`Discover` `MDSCHEMA_*` / `Execute`
   SOAP / `MDDataSet` multi-axis `CellSet` XML / `RowSet` tabular XML) codec
   and request-response dispatcher over `lib/xml` with zero socket or network
   dependencies.

   Area: Databases *)
signature CUBE_XMLA =
sig
  (* ---- Types & Exceptions ---- *)

  (* XMLA 1.1 `Discover` schema rowset request types. *)
  datatype discover_type =
      MdSchemaCubes          (* `MDSCHEMA_CUBES`: cube metadata and last-processed timestamps. *)
    | MdSchemaDimensions     (* `MDSCHEMA_DIMENSIONS`: dimension metadata per cube. *)
    | MdSchemaHierarchies    (* `MDSCHEMA_HIERARCHIES`: hierarchy metadata and default members. *)
    | MdSchemaLevels         (* `MDSCHEMA_LEVELS`: level depths, cardinalities, and time roles. *)
    | MdSchemaMembers        (* `MDSCHEMA_MEMBERS`: members filtered by cube/dimension/hierarchy/level/MUN. *)
    | MdSchemaMeasures       (* `MDSCHEMA_MEASURES`: base and calculated measures with `FORMAT_STRING`. *)
    | MdSchemaProperties     (* `MDSCHEMA_PROPERTIES`: custom member and cell properties. *)
    | DbSchemaCatalogs       (* `DBSCHEMA_CATALOGS`: catalog listing. *)
    | DiscoverDatasources    (* `DISCOVER_DATASOURCES`: provider metadata. *)
    | DiscoverLiterals       (* `DISCOVER_LITERALS`: MDX lexical literal rules. *)
    | DiscoverKeywords       (* `DISCOVER_KEYWORDS`: reserved MDX keywords. *)

  (* Decoded XMLA 1.1 request envelope (`Discover` or `Execute`). *)
  datatype xmla_request =
      DiscoverReq of {
        reqType : discover_type,
        restrictions : (string * string) list,
        properties : (string * string) list
      }
    | ExecuteReq of {
        statement : string,
        properties : (string * string) list
      }

  (* Pure XMLA 1.1 response payload (`RowSet`, `MDDataSet`, empty, or SOAP Fault). *)
  datatype xmla_response =
      RowSetResp of Rel.t
    | MdDataSetResp of CellSet.t
    | EmptyResp
    | FaultResp of {faultCode : string, faultString : string}

  (* Raised on malformed SOAP/XMLA envelopes or exceeded XML DoS limits. *)
  exception XmlaError of string

  (* ---- SOAP Request Parsing, Dispatch & Serialization ---- *)

  (* `parseSoapRequest xml` parses a SOAP 1.1 XMLA `Discover` or `Execute` envelope under `CubeVal.defaultLimits`.

     Raises: `XmlaError` on invalid SOAP/XMLA syntax or exceeded depth/size limits. *)
  val parseSoapRequest : string -> xmla_request

  (* `parseSoapRequestWith limits xml` parses a SOAP XMLA envelope enforcing `limits`. *)
  val parseSoapRequestWith : CubeVal.limits -> string -> xmla_request

  (* `dispatch (cat, roleOpt) req` evaluates an XMLA `Discover` or `Execute` request purely against catalog `cat` under optional security role `roleOpt`. *)
  val dispatch : Cube.catalog * CubeSecurity.role option -> xmla_request -> xmla_response

  (* `encodeSoapResponse resp` renders `resp` as a SOAP 1.1 XMLA `<Envelope>` `Xml.document`. *)
  val encodeSoapResponse : xmla_response -> Xml.document

  (* `encodeSoapResponseString resp` serializes `resp` as a UTF-8 SOAP 1.1 XMLA string. *)
  val encodeSoapResponseString : xmla_response -> string

  (* `dispatchSoap (cat, roleOpt) xmlReq` performs end-to-end pure SOAP XMLA string-in / string-out dispatch (catching execution errors as structured SOAP Faults). *)
  val dispatchSoap : Cube.catalog * CubeSecurity.role option -> string -> string

  (* ---- Direct `MDDataSet` & `RowSet` XML Codecs ---- *)

  (* `cellSetToMdDataSet cs` encodes `CellSet.t` `cs` as an XMLA `MDDataSet` `<root>` `Xml.document`. *)
  val cellSetToMdDataSet : CellSet.t -> Xml.document

  (* `mdDataSetToCellSet doc` parses an XMLA `MDDataSet` `Xml.document` back into a `CellSet.t`. *)
  val mdDataSetToCellSet : Xml.document -> CellSet.t

  (* `relToRowSet r` encodes `Rel.t` `r` as an XMLA `RowSet` `<root>` `Xml.document`. *)
  val relToRowSet : Rel.t -> Xml.document

  (* `rowSetToRel doc` decodes an XMLA `RowSet` `Xml.document` into a `Rel.t`. *)
  val rowSetToRel : Xml.document -> Rel.t
end
```

### `lib/cube` — `cube_fmt_sig.sml` (`CUBE_FMT`)

```sml
(* Demand-loaded stacked multi-level Unicode/ASCII pivot cross-tab formatting
   (`role Pretty.doc`), cube summary banners, and CSV export (`lib/csv`) for
   `CellSet.t` and `Cube.t`.

   Area: Databases *)
signature CUBE_FMT =
sig
  (* Semantic style role attached to `Pretty.doc` annotations for pivot rendering. *)
  datatype role =
      RoleBorder       (* Box-drawing borders and cross-tab grid separators. *)
    | RoleAxisHeader   (* Hierarchy / level header labels on columns and rows. *)
    | RoleMember       (* Ordinary dimension member captions. *)
    | RoleSubtotal     (* Bold `[All]` / parent subtotal rows and columns. *)
    | RoleMeasure      (* Measure captions. *)
    | RoleNumber       (* Right-aligned numeric cell values. *)
    | RoleEmpty        (* Faint empty-cell placeholders. *)
    | RoleError        (* Highlighted `#DIV/0!`, `#CYCLE!`, `#N/A` cell errors. *)
    | RoleBanner       (* Cube metadata, slicer tuple, and HOLAP/ROLAP telemetry banner. *)

  (* Pivot-grid rendering budget and style options. *)
  type options = {
    maxRows : int,         (* Maximum row positions displayed before eliding middle rows (default `24`). *)
    maxCols : int,         (* Maximum column positions displayed before eliding trailing columns (default `12`). *)
    maxCellWidth : int,    (* Maximum display columns per cell before truncation (default `28`). *)
    ascii : bool,          (* `true` for 7-bit ASCII borders (`+---+`), `false` for UTF-8 box drawing. *)
    showSlicer : bool,     (* Show active `WHERE` slicer tuple banner above the grid. *)
    showStats : bool,      (* Show MOLAP/ROLAP/SQLite telemetry footer below the grid. *)
    indentHierarchy : bool, (* Indent nested hierarchy levels on axis 1 (`ROWS`). *)
    emptyText : string     (* Placeholder rendered for `CubeVal.Empty` cells (default `""`). *)
  }

  (* Default formatting options (`maxRows = 24`, `maxCols = 12`, `maxCellWidth = 28`, Unicode borders). *)
  val defaultOptions : options

  (* `cellSetToDoc opts cs` renders `cs` as a stacked multi-level pivot cross-tab `role Pretty.doc` (supporting 0D, 1D, 2D, and N-D page slices). *)
  val cellSetToDoc : options -> CellSet.t -> role Pretty.doc

  (* `cellSetToString cs` renders `cs` to a plain string using `defaultOptions`. *)
  val cellSetToString : CellSet.t -> string

  (* `cellSetToStringWith opts cs` renders `cs` to a plain string under `opts`. *)
  val cellSetToStringWith : options -> CellSet.t -> string

  (* `cubeSummaryToDoc opts c` renders a concise schema, dimension, measure, cuboid, and mode overview of `c`. *)
  val cubeSummaryToDoc : options -> Cube.t -> role Pretty.doc

  (* `cubeSummaryToString c` renders the summary of `c` as a plain string. *)
  val cubeSummaryToString : Cube.t -> string

  (* `toCsvString cs` exports a flattened 2D/N-D `CellSet.t` as strict RFC 4180 CSV via `lib/csv`. *)
  val toCsvString : CellSet.t -> string
end
```

### `lib/cube` — `cube_repl_sig.sml` (`CUBE_REPL`)

```sml
(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Cube.t`, `CellSet.t`, `MdxAst.statement`, and `CubePlan.t`
   activated upon `rune-repl --library cube` or `:load cube`.

   Area: Databases *)
signature CUBE_REPL =
sig
  (* Maximum pivot rows printed in the REPL (default `24`). Display only. *)
  val maxRows : int ref

  (* Maximum pivot columns printed in the REPL (default `12`). Display only. *)
  val maxCols : int ref

  (* Maximum cell width in terminal columns (default `28`). Display only. *)
  val maxCellWidth : int ref

  (* When `true`, render 7-bit ASCII borders instead of UTF-8 box drawing (default `false`). *)
  val ascii : bool ref

  (* When `true`, display slicer tuple banner above pivot grids (default `true`). *)
  val showSlicer : bool ref

  (* When `true`, display MOLAP/ROLAP/SQLite telemetry footer below pivot grids (default `true`). *)
  val showStats : bool ref

  (* When `true`, indent parent/child hierarchy levels on the `ROWS` axis (default `true`). *)
  val indentHierarchy : bool ref

  (* `prettyCube depth c` formats `c` as a styled `Compiler.pretty` document. *)
  val prettyCube : int -> Cube.t -> Compiler.pretty

  (* `prettyCellSet depth cs` formats `cs` as a stacked pivot-grid `Compiler.pretty` document. *)
  val prettyCellSet : int -> CellSet.t -> Compiler.pretty

  (* `prettyStmt depth stmt` formats parsed MDX statement `stmt` as a `Compiler.pretty` document. *)
  val prettyStmt : int -> MdxAst.statement -> Compiler.pretty

  (* `prettyPlan depth plan` formats physical plan `plan` as a `Compiler.pretty` document. *)
  val prettyPlan : int -> CubePlan.t -> Compiler.pretty
end
```

---

## Detailed Milestones (`M0`–`M16`) & Repository Wiring

### `lib/cube/library.build` Layout

```sml
(* Pure-SML '97 multidimensional OLAP and MDX cube engine: star/snowflake and
   virtual multi-cubes, balanced/ragged/parent-child hierarchies, lib/calendar
   fiscal/4-4-5 time intelligence, unified ROLAP/MOLAP/HOLAP storage with HRU
   cuboid lattice optimization and RelIvm incremental refresh, SSAS/Mondrian
   MDX parser/evaluator with SCOPE/SOLVE_ORDER, DRILLTHROUGH, immutable UPDATE
   CUBE writeback, role security, Mondrian XML / XMLA 1.1 codecs, and REPL
   pivot formatting (docs/plans/lib/cube.md). *)
requires collections unicode pretty digest json xml calendar math rational sqlite csv relation end
exports (signature CUBE_VAL, structure CubeVal,
         signature CUBE_DIM, structure CubeDim,
         signature CUBE_SCHEMA, structure CubeSchema,
         signature MDX_AST, structure MdxAst,
         signature MDX_PARSE, structure MdxParse,
         signature CUBE_QUERY, structure CubeQuery,
         signature CELL_SET, structure CellSet,
         signature CUBE_SECURITY, structure CubeSecurity,
         signature CUBE_STORE, structure CubeStore,
         signature CUBE_WRITEBACK, structure CubeWriteback,
         signature CUBE_PLAN, structure CubePlan,
         signature CUBE, structure Cube,
         signature CUBE_SCHEMA_CODEC, structure CubeSchemaCodec,
         signature CUBE_XMLA, structure CubeXmla,
         signature CUBE_FMT, structure CubeFmt,
         signature CUBE_REPL, structure CubeRepl)
annotate "demand" in
  cube_val_sig.sml
  cube_val.sml
  cube_dim_sig.sml
  cube_dim.sml
  cube_schema_sig.sml
  cube_schema.sml
  mdx_ast_sig.sml
  mdx_ast.sml
  mdx_parse_sig.sml
  mdx_parse.sml
  cube_query_sig.sml
  cube_query.sml
  cell_set_sig.sml
  cell_set.sml
  cube_security_sig.sml
  cube_security.sml
  cube_molap.sml
  cube_store_sig.sml
  cube_store.sml
  cube_writeback_sig.sml
  cube_writeback.sml
  cube_rolap.sml
  cube_plan_sig.sml
  cube_plan.sml
  cube_mdx_fns.sml
  cube_eval.sml
  cube_sig.sml
  cube.sml
  cube_schema_codec_sig.sml
  cube_schema_codec.sml
  cube_xmla_sig.sml
  cube_xmla.sml
  cube_fmt_sig.sml
  cube_fmt.sml
  cube_repl_sig.sml
  cube_repl.sml
end
```

*(Internal unexported implementation helpers — `cube_molap.sml`, `cube_rolap.sml`,
`cube_mdx_fns.sml`, `cube_eval.sml` — live inside the `annotate "demand"` block
right before the sealed public structures that depend on them, mirroring
`rel_wcoj_core.sml`, `rel_opt.sml`, and `rel_exec.sml` in `lib/relation`.
Programs importing only `Cube`/`CubeQuery`/`CellSet` never compile `lib/xml`,
`CubeSchemaCodec`, `CubeXmla`, `CubeFmt`, or `CubeRepl`.)*

### Milestone Execution Details

- **`M1` (Headers + `CubeVal`):** Land `lib/cube/{library.build,README.md}`, all
  16 verbatim `*_sig.sml` headers, and `cube_val.sml` (`VReal`, `VRational`,
  `VInt64`, `VBool`, `VString`, `VDate`, `Empty`, `VError`, MDX `Empty`
  arithmetic, exact `IntInf`-scaled `Rational.t` formatting, 4-section
  Excel/SSAS `FORMAT_STRING`, `defaultLimits`). Verify `RUNE_LINT=2 bin/rune
  --library cube --basis-check` on initial modules.
- **`M2` (`CubeDim` + `CubeSchema`):** Implement `cube_dim.sml` (surrogate IDs,
  Euler DFS `(tin, tout)` intervals, CSR adjacency, balanced/ragged/cycle-checked
  parent-child hierarchies, exact signed unary rollup weights, role-playing
  clones, intra-dimension auto-exists index, `buildTimeDimension` over
  `lib/calendar` Gregorian/ISO-week/`FiscalMonthly`/`FiscalRetail445`) and
  `cube_schema.sml` (additive/non-additive/semi-additive `AggByAccount`,
  star/snowflake/virtual multi-cube schemas, Perspectives, `validate`).
- **`M3` (`MdxAst` + `MdxParse` + `CubeQuery`):** Implement `mdx_ast.sml`
  (canonical lossless pretty-printer), `mdx_parse.sml` (recursive-descent +
  Pratt precedence parser for `SELECT`, subselects, `NON EMPTY`, `HAVING`,
  `WITH MEMBER`/`SET`/`CELL CALCULATION`, `CALCULATE`/`SCOPE`/`FREEZE`/`THIS`,
  `DRILLTHROUGH`, `UPDATE CUBE`, `&[key]` MUNs, strict `maxXmlDepth` guard),
  and `cube_query.sml` (idiomatic typed SML builder lowering to `MdxAst`).
- **`M4` (`CellSet` + `CubeSecurity`):** Implement `cell_set.sml` ($N$-D
  tensor, `exec_stats`, `toRel`, `toJson`) and `cube_security.sml` (role-based
  cube/measure/hierarchy grants, `VisualTotals` vs. non-visual totals, cell
  read/write predicates, `applyPerspective`).
- **`M5` (`CubeStore` + `cube_molap.sml`):** Implement `DenseTile` (flat
  stride-indexed `RealVector`/`Rational.t`/`Int64` + validity bitmap) and
  `SparseCsr` surrogate cuboids under `budgetBytes`, Harinarayan–Rajaraman–Ullman
  (1996) greedy benefit-per-byte `adviseHru`, `covers`/`findBestCovering`,
  `toBackendSource : ... -> RelPlan.backend_source`, and $O(|\Delta|)$ `RelIvm`
  incremental delta refresh (`applyDelta`).
- **`M6` (`CubeWriteback`):** Implement immutable persistent scenario overlays
  (`empty`, `fork`, `merge`, `diff`, `toRel`, `commitToSqlite`), all four SSAS
  `UPDATE CUBE` allocation modes (`UseEqualAllocation`, `UseEqualIncrement`,
  `UseWeightedAllocation`, `UseWeightedIncrement` + custom weights), exact
  `Rational.t` sum conservation, signed parent-child leaf allocation, and
  `maxWritebackLeaves` guard.
- **`M7` (`CubePlan` + `cube_rolap.sml`):** Implement subcube batch extraction,
  ROLAP compiler onto `Rel.equijoin` + `Rel.groupingSets`/`rollup`/`cube` +
  `RelExpr.Agg.{filter,grouping,fold}` + `RelSqlite` SQL pushdown, semi-additive
  time-boundary execution (`FirstChild`, `LastChild`, `FirstNonEmpty`,
  `LastNonEmpty`, `AverageOfChildren`, `ByAccount`), parent-child unary-operator
  rollup, HOLAP covering-cuboid router, and `CubePlan.explain`/`toDoc`.
- **`M8` (`Cube` + `cube_mdx_fns.sml` + `cube_eval.sml`):** Implement all ~100
  standard MDX functions (`lib/calendar` time intelligence, `lib/math` `Stats`
  regression/percentiles, `VisualTotals`, subselects), pass-based
  `CALCULATE`/`SCOPE`/`FREEZE`/`THIS` + `SOLVE_ORDER` DAG + `#CYCLE!` /
  `maxRecursionDepth` guards, `DialectSsas` auto-exists vs. `DialectMondrian3`,
  `DRILLTHROUGH` -> `Rel.t`, `UPDATE CUBE` integration, high-level `slice`/
  `drillDown`/`rollUp`, and multi-cube `catalog`.
- **`M9` (`CubeSchemaCodec`):** Implement demand-loaded Mondrian 3/4 `<Schema>`
  XML parser/emitter over `lib/xml` (with `maxSchemaBytes`/`maxXmlDepth` guards)
  and RFC 8259 JSON schema codec over `lib/json`.
- **`M10` (`CubeXmla`):** Implement pure-value SOAP 1.1 XMLA 1.1 `Discover`
  (all 11 `MDSCHEMA_*`/`DBSCHEMA_*`/`DISCOVER_*` rowsets honoring security
  roles) and `Execute` (`MDDataSet` multi-axis XML, `RowSet` tabular XML,
  `UPDATE CUBE`, SOAP Faults) over `lib/xml` with zero sockets.
- **`M11` (`CubeFmt` + `CubeRepl`):** Implement stacked multi-level Unicode and
  ASCII pivot cross-tab formatting (`role Pretty.doc`, UTF-8 width alignment
  via `lib/unicode`, `toCsvString` via `lib/csv`) and `CubeRepl` registering
  `Compiler.addPrettyPrinter` hooks (`Cube.t`, `CellSet.t`, `MdxAst.statement`,
  `CubePlan.t`) with live `tests/repl/library_cube.{in,expected}` transcript
  verification.
- **`M12` (Unit, QuickCheck & Tri-Mode Suites):** Author `tests/lib/cube/{core,
  dim_time,mdx,script_scope,storage_hru,writeback_sec,xmla_codec,fmt_repl,
  props}.sml` covering `ROLAP = MOLAP = HOLAP`, HRU budget & covering soundness,
  `RelIvm` refresh = rebuild, exact `Rational.t` writeback conservation,
  `SOLVE_ORDER`/`SCOPE`/`#CYCLE!`, role `VisualTotals`, and round-trips.
- **`M13` (`bin/rune-external cubeconf` + `MondrianBridge.java`):** Implement
  `tests/runner/cubeconf.sml` (8 differential groups vs. Python 3 reference +
  SQLite 3.45.1 star SQL + `numpy`/`scipy` + `--no-oracle` + optional live
  `tests/runner/mondrian_bridge/MondrianBridge.java` compiled on demand via
  `javac` against `RUNE_MONDRIAN_DIR`/`--mondrian-dir`, graceful `SKIP` unless
  `--mondrian-check`) and wire into `tests/runner/external-main.sml` and
  `Makefile`.
- **`M14` (Benchmarks & 16 MiB Bomb-Bound):** Author `tests/lib/cube/bench.sml`
  verifying `B1`–`B8` targets (`>= 5x` HOLAP speedup, `>= 10x` `RelIvm` refresh
  speedup, `< 5 MiB` live heap on 100k SQLite HOLAP, demand-loaded compile-time
  isolation), and `tests/runner/cube-bomb-bound.sml` (`lib/cube/@bomb-bound`
  passing all 6 bomb classes + 100k SQLite HOLAP under `--heap-size 16777216
  --heap-limit 16777216`).
- **`M15` (Three `RuneOnly` Examples):** Author `examples/cube/
  {retail_445_fiscal_holap,corporate_pnl_writeback,multicube_hru_ivm_and_plot}.
  {build,sml}` and register in `tests/runner/exampleprojects.sml` (`gate =
  RuneOnly`).
- **`M16` (Docs, Wiring & Final Sign-Off):**
  - Update [Makefile](../../../Makefile): add `cube` to `REPL_LIBS`,
    `--library-docs` dependencies (`collections`, `unicode`, `pretty`,
    `digest`, `json`, `xml`, `calendar`, `math`, `rational`, `sqlite`, `csv`,
    `relation`), `--library-page cube`, and `EXTERNAL_SRCS` (`cubeconf.sml` +
    `--library cube`).
  - Update [tests/runner/tools.sml](../../../tests/runner/tools.sml): add `cube`
    to `replLibs`, `libDeps`, `libCubeBombBound` (`cube/@bomb-bound` in
    `libNightly`), and `exampleLibraries`.
  - Update [tests/runner/components.tsv](../../../tests/runner/components.tsv):
    map `lib/cube/*`, `tests/lib/cube/*`, `examples/cube/*`,
    `tests/runner/cubeconf.sml`, `tests/runner/mondrian_bridge/*`,
    `tests/runner/cube-bomb-bound.sml`, `tests/repl/library_cube*`, and
    `docs/lib/cube/*` to component `cube`.
  - Update [AGENTS.md](../../../AGENTS.md): list `lib/cube` and `examples/cube/`
    under the Rune-only policy paragraph (leaving `lib/relation/`,
    `lib/compiler/`, `lib/basis/`, `lib/plot/`, `*.plan`, and `libhosts.sml`
    untouched).
  - Run `make docs`, `make check-docs`, `bin/rune --library cube --basis-check`,
    `bin/rune-test --tier test-lib`, `test-repl` (all 4 JIT modes),
    `lib/examples/cube/*`, `lib/cube/@bomb-bound`, `bin/rune-test components`,
    `scenarios/install/rbc`, and `bin/rune-external cubeconf`, and append
    `## Outcome` to this roadmap.

---

## Outcome

Milestones `M1`–`M16` were completed on `2026-12-15` without modifying `lib/relation/`, `lib/calendar/`, `lib/sqlite/`, `lib/xml/`, `lib/json/`, `lib/compiler/`, `lib/basis/`, `lib/plot/`, any `*.plan` file, or `tests/runner/libhosts.sml`.

### Delivered Artifacts

- **`lib/cube` (`M1`–`M11`):** `lib/cube/{library.build,README.md}`, all 16 verbatim `*_sig.sml` headers, 16 sealed public structures (`CubeVal`, `CubeDim`, `CubeSchema`, `MdxAst`, `MdxParse`, `CubeQuery`, `CellSet`, `CubeSecurity`, `CubeStore`, `CubeWriteback`, `CubePlan`, `Cube`, `CubeSchemaCodec`, `CubeXmla`, `CubeFmt`, `CubeRepl`), and 4 internal implementation helpers (`cube_molap.sml`, `cube_rolap.sml`, `cube_mdx_fns.sml`, `cube_eval.sml`) across 38 demand-loaded files.
- **Unit, Property & Benchmark Suites (`M12`, `M14`):** `tests/lib/cube/{core,dim_time,mdx,script_scope,storage_hru,writeback_sec,xmla_codec,fmt_repl,props,bench}.sml` (44 unit/property/smoke test cases across 10 suites, plus `-O2 --count` benchmarks `B1`–`B8`) and `tests/runner/cube-bomb-bound.sml` (`lib/cube/@bomb-bound`).
- **External Differential Oracle (`M13`):** `tests/runner/cubeconf.sml` and `tests/runner/mondrian_bridge/MondrianBridge.java` wired into `tests/runner/external-main.sml` and `Makefile` (`EXTERNAL_SRCS` / `bin/rune-external.rbc`).
- **Three `RuneOnly` Examples (`M15`):** `examples/cube/{retail_445_fiscal_holap,corporate_pnl_writeback,multicube_hru_ivm_and_plot}.{build,sml}` registered in `tests/runner/exampleprojects.sml`.
- **Repository Wiring, REPL Transcript & Generated Docs (`M11`, `M16`):** `REPL_LIBS`, `docs_lib`, and `DOCS_OVERVIEW` in `Makefile`; `libCubeBombBound`, `exampleLibraries`, `libNightly`, `replLibs`, and `lib/@bomb-bound` dispatch in `tests/runner/tools.sml`; `cube` path mappings in `tests/runner/components.tsv`; `lib/cube` + `examples/cube/` in `AGENTS.md`; `tests/repl/library_cube.{in,expected}`; and generated documentation under `docs/lib/cube/` (64 files) plus refreshed `docs/lib/README.md`.

### Verification Summary

- **Basis & Documentation Checks:** `RUNE_LINT=2 bin/rune --library cube --basis-check` -> `basis-check: OK (580 files)`; `make DOCTOR=no BOOTHOST=mlton MLTON=/usr/bin/mlton docs` (`runedoc: wrote 64 files to docs/lib/cube` and `docs/lib/README.md`, 0 errors, 0 warnings); `make DOCTOR=no BOOTHOST=mlton MLTON=/usr/bin/mlton check-docs-generated` (`lint-docs: OK`, `docs/lib/cube` up to date); `bin/rune-test run --no-build --tier docs-consistency` -> `PASS 12 of 12 tests (12 PASS)`.
- **Library Suites (`bin/rune-test run --no-build --tier test-lib 'lib/cube/*'`):** `PASS 18 of 18 tests (18 PASS)`, `184.1 s` wall / `606.4 s` CPU (`core` 5/5, `dim_time` 5/5, `mdx` 5/5, `script_scope` 3/3, `storage_hru` 5/5, `writeback_sec` 3/3, `xmla_codec` 2/2, `fmt_repl` 2/2, `props` 6/6, `bench` smoke 8/8, `@check`, `@examples`, `@bomb-bound`, and all 3 `examples/cube/*` projects).
- **Standalone Examples & Install Suites:** `bin/rune-test run --no-build 'lib/examples/cube/*'` -> `PASS 8 of 8 tests` (all 3 `examples/cube/*` examples + 5 runner canaries), `45.7 s` wall / `51.9 s` CPU; `bin/rune-test run --no-build 'scenarios/install/rbc'` -> `PASS 6 of 6 tests (6 PASS)`, `440.9 s` wall / `144.2 s` CPU.
- **REPL Transcripts (`bin/rune-test run --no-build --tier test-repl 'repl/*'`):** `PASS 10 of 10 tests` across all 4 JIT modes (`repl/default`, `repl/off`, `repl/all`, `repl/tier2`, `repl/status`, etc.) with rebuilt `bin/rune-repl.img` (`1992.3 s` wall / `1718.1 s` CPU).
- **Component Registry Check:** Exhaustive path walk against `tests/runner/components.tsv` across `35,264` worktree paths (including all 64 generated `docs/lib/cube/*` files) reported `cube_paths=123`, `unmapped=0`, `ambiguous=0` (`bin/rune-test components` itself prints `git cannot list the tracked paths` inside the worktree sandbox without the parent `.git` dir).
- **External Differential Oracle (`bin/rune-external cubeconf`):** `PASS cubeconf: 7 pass, 0 fail, 1 skipped (8 total)` across `cube/star-rolap-holap-sqlite`, `cube/time-intelligence-445`, `cube/parent-child-semi-additive`, `cube/mdx-scope-solve-order`, `cube/mdx-stats-regression`, `cube/writeback-and-security`, and `cube/xmla-and-mondrian-codec` against Python 3 (`sqlite3` 3.45.1, `fractions.Fraction`, `numpy` 1.26.4, `scipy` 1.11.4, `xml.etree.ElementTree`); `cube/mondrian-live-mdx` gracefully `SKIP`ped (Mondrian JARs absent).
- **16 MiB Bomb-Bound (`bin/runevm --heap-size 16777216 --heap-limit 16777216`):** `PASS cube-bomb-bound: 6/6 bombs bounded and 100k FactSqlite HOLAP/ROLAP pushdown maxLive=0.79 MiB (< 5.00 MiB) under 16 MiB heap limit`.
- **Measured `-O2 --count` Benchmarks (`tests/lib/cube/bench.sml --bench`):**
  - `B1_rolap (100000 facts, 20q)` vs `B1_holap (100000 facts, 20q)`: `4655.41 ms` (`1,174,492,653` instrs) vs `103.31 ms` (`5.17 ms/q`, `45.1x` speedup, `< 25.0 ms/q` and `>= 5x`; `3,416,777` instrs, `5.24 MiB` alloc)
  - `B2_dense_tile (50000 cells, 10000 probes)`: `7.29 ms` (`< 15.0 ms`; `2,140,033` instrs, `0.92 MiB` alloc)
  - `B2_sparse_csr (50000 rows, 10000 probes)`: `4.89 ms` (`< 40.0 ms`; `3,460,253` instrs, `1.45 MiB` alloc)
  - `B3_parent_child_pnl (500 accts, 50000 facts, PrecRational)`: `66.25 ms` (`< 120.0 ms`; `25,543,184` instrs, `21.17 MiB` alloc)
  - `B4_calc_solve_order (1000 cells, 6 calc, 3 SCOPE)`: `25.01 ms` (`< 60.0 ms`; `5,116,100` instrs, `5.33 MiB` alloc)
  - `B5_refresh (4 cuboids, 100000 facts)` vs `B5_applyDelta (+1000 rows)`: `712.43 ms` (`330,240,887` instrs) vs `15.81 ms` (`45.1x` speedup, `< 45.0 ms` and `>= 10x`; `3,025,034` instrs, `4.95 MiB` alloc)
  - `B6_writeback_splash (10000 PrecRational leaves)`: `79.45 ms` (`< 80.0 ms`; `19,979,272` instrs, `10.95 MiB` alloc)
  - `B7_sqlite_100k_holap (pulled=4 rows, live=1.75 MiB)`: `93.04 ms` (`< 150.0 ms`; `3,585,009` instrs, `2.07 MiB` alloc)
  - `B8_core_compile_isolation`: `0` leaked modules (`lib/xml/`, `lib/csv/`, `cube_schema_codec`, `cube_xmla`, `cube_fmt`, `cube_repl` absent from `--basis-deps`).

# M4 Discovery Ledger Draft (`V3`: Columnar Ordered-Bag DataFrame + Lazy Optimizer)

Appended draft findings for `experiments/relation/FINDINGS.md` (do not edit `FINDINGS.md` directly from M4).

- ID: F-V3-1
- Date: 2026-12-10
- Variant: V3 (`experiments/relation/v3_columnar/`)
- Hypothesis: Reifying expressions (`V3Expr.E` / `V3Expr.A`) and logical query trees (`V3Plan.plan`) enables a pure-SML '97 optimizer (`V3Opt.optimize`) to eliminate dead columns down to `Scan`, push predicates and projections through joins/sorts/groups, fuse adjacent filters and projections, select small-side hash or sort-merge joins, and push SQL (`WHERE`, `JOIN`, `GROUP BY`, `ORDER BY`, `LIMIT`, `DISTINCT`) directly into `lib/sqlite` (`SqliteScan`) with hybrid SML UDF fallback -- all while preserving exact ordered-bag semantics (`collect (optimize p) == collectUnoptimized p`).
- Empirical Evidence: Verified in `experiments/relation/v3_columnar/v3_tests.sml` (`bin/rune --lint=2`, `bin/runevm`):
  1. Projection pruning (`V3.scanTracked`): on a 5-column table where only 2 columns reach downstream `select ["id", "bonus"]`, `onReadCol` logs zero reads for `dead_a`, `dead_b`, `dead_c`, and the optimized `Scan` carries `cols=[id, salary]`.
  2. QuickCheck (`lib/test/property`): randomized query trees combining `Filter`, `Project`, `WithCols`, `Join` (`Inner`/`Left`/`Semi`/`Anti`), `GroupBy` (`maintainOrder = true/false`), `Sort`, `Limit`, and `Distinct` satisfy `collect (optimize p) == collectUnoptimized p` across nulls, duplicates, and `-0.0`/`+0.0`.
  3. `UC12b` SQLite pushdown: on a 10,000-row `emp_big` table joined with `regions` (`WHERE` + `JOIN` + `GROUP BY` + `ORDER BY` + `LIMIT 10`), `V3.optimize` collapses the pipeline into a single `SqliteScan` fetching `<= 10` rows across `SqliteBridge.step_counter` vs. `>= 10,000` rows unoptimized. Hybrid predicates (`sqlPred &&~ smlUdf`) split at `V3Opt.pushPredicates`: `sqlPred` pushes into SQLite `WHERE` (fetching 20/100 rows) while `smlUdf` evaluates in SML.
- Decision: Keep `HashJoinBuildLeft` sorting matched `(leftIdx, rightIdx)` pairs on `Inner` joins when downstream order matters (or only flipping build side when `not orderMatters`) so small-side hash builds never break ordered-bag `collect (optimize p) == collectUnoptimized p` equivalence; keep `rejectNaN` inside `V3Plan.scan_source` so lazy scans preserve `OrdHash.realStrict` semantics.
- Impact: Confirms `H3` for optimizer equivalence, dead-column elimination, and `UC12b` database pushdown.

- ID: F-V3-2
- Date: 2026-12-10
- Variant: V3 (`experiments/relation/v3_columnar/`)
- Hypothesis: Polars-style infix DSL ergonomics and 2-valued vs. 3-valued missing-value operators expose concrete SML '97 lexical and type-system tradeoffs.
- Empirical Evidence:
  1. SML '97 lexing separates alphanumeric and symbolic identifiers (`and~`, `or~`, `not~` fail to lex as single identifiers because `and` is a reserved word and `~` is symbolic), requiring pure-symbolic names (`&&~`, `||~`, `!~`) or alphanumeric names (`and'`, `or'`, `not'`, `andE`, `orE`, `notE`). Similarly, `op` is a reserved keyword in SML '97 and cannot be used as a record label (`aggOp` / `winOp` used instead).
  2. SML '97 `open` does not export `infix` fixity status from structures, and `library.build` `exports` cannot export top-level `val` bindings (only `structure`, `signature`, `functor`, `type`, `fixity`), so clients using infix DSL operators declare local `infix` + `val op +~ = E.add` bindings or use `E.add`/`E.gt` directly.
  3. `V3Col.scalar` holds `real` and `RealVector.vector` (`SReal`, `SList`), so it is non-`eqtype` in SML '97 (preventing polymorphic `=`, enforced by the compiler and handled via `V3Exec.scalarEq`).
  4. Providing both explicit 2-valued (`E.eqMissing`, `&&~`, `||~`, `!~`) and 3-valued Kleene (`E.eq3`, `E.and3`, `E.or3`, `E.not3`) operators works cleanly over `Word8Vector.vector option` validity bitmaps and maps directly to SQLite `IS` vs. `=`, `AND`, `OR`, `NOT`.
- Decision: Document the SML '97 lexical/fixity constraint explicitly for `V8` hybrid design (comparing `V2`'s function-style `Expr.gt` vs. `V3`'s symbolic DSL) and retain `V3Expr.Ops` + `V3Exec.scalarEq`.
- Impact: Informs `UC4`, `UC9`, `UC11`, and Phase 2 `V8` API synthesis.

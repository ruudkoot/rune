# Exploratory Design-Space Study for `lib/relation` -- Discovery Ledger

Append-only log of baseline hypotheses, empirical observations, SML '97 cliffs, performance measurements, mid-flight design amendments, and Phase 2 synthesis (`docs/plans/lib/relation-design.md`, D12).

## Entry Template

```text
- ID: <H# | F#>
- Date: YYYY-MM-DD
- Variant: <Shared | V1..V9 | Cross-Variant>
- Hypothesis: <claim or question being tested>
- Empirical Evidence: <measurements, compiler/VM diagnostics, QuickCheck/oracle results>
- Decision: <design choice, amendment, or rule established>
- Impact: <affected variants, modules, or final evaluation rubric dimensions>
```

---

## Baseline Hypotheses (M1 Initialization)

- ID: H1
- Date: 2026-12-10
- Variant: V1 (`experiments/relation/v1_param/`)
- Hypothesis: Parametric SML '97 record relations (`'r rel` with explicit key descriptors and pluggable `EagerAvl` / `EagerHash` / `LazyMemo` index policies) support arbitrary SML '97 types and clean persistent snapshots (`UC3`), but suffer ergonomic `combine` / `outKey` boilerplate on schema-changing pipelines (`UC1`, `UC2`) and higher GC/boxing overhead than columnar layouts on wide scans.
- Empirical Evidence: Baseline hypothesis initialized at M1; pending M2 implementation and M9/M11 measurement.
- Decision: Implement all three index policies (`EagerAvl`, `EagerHash`, `LazyMemo`) under a uniform `V1` API for direct ablation.
- Impact: Sets pure-SML baseline for ergonomics (LOC/tokens), static safety (`UC9`), and row-oriented performance (`B1`-`B12`).

- ID: H2
- Date: 2026-12-10
- Variant: V2 (`experiments/relation/v2_colwitness/`)
- Hypothesis: Generative `'a col` handles backed by an `exn`-based universal column store with unboxed fast paths (`int vector`, `RealVector.vector`, packed `Word8Vector.vector`, dictionary-encoded strings) plus `Col.custom` for arbitrary SML '97 ADTs can match closed columnar throughput on numeric workloads while preserving open type extensibility and full `FdSet` propagation -- trading compile-time column presence checks for runtime checks.
- Empirical Evidence: Baseline hypothesis initialized at M1; pending M3 implementation and M9/M11 measurement.
- Decision: Build `V2` with unboxed primitive fast paths, validity bitmaps, 2-valued and 3-valued missing ops, and full Darwen `FdSet` propagation.
- Impact: Tests whether open extensible columns beat closed-universe DataFrames without compiler changes.

- ID: H3
- Date: 2026-12-10
- Variant: V3 (`experiments/relation/v3_columnar/`)
- Hypothesis: A closed-universe ordered-bag columnar DataFrame (`col_data` + `Word8Vector` validity bitmaps) paired with a lazy logical/physical optimizer (projection pruning, predicate pushdown, filter fusion, join ordering, and `SqliteScan` SQL pushdown) will achieve the highest analytical throughput (`UC2`, `UC5`), lowest heap allocation (`--count`), shortest DataFrame code (`UC4`), and genuine `UC12b` database pushdown -- at the cost of excluding custom user ADTs (`UC8`) and deferring column/type errors to runtime (`UC9`).
- Empirical Evidence: Baseline hypothesis initialized at M1; pending M4 implementation and M9/M11 measurement.
- Decision: Implement lazy `V3.plan` optimizer with `explain` and `SqliteScan` SQL pushdown probe for `UC12b`.
- Impact: Establishes the analytical throughput, memory-footprint, and DB-pushdown ceiling among pure SML '97 variants.

- ID: H4
- Date: 2026-12-10
- Variant: V4 (`experiments/relation/v4_krel/`)
- Hypothesis: Parameterizing tuple weights over commutative semirings (`Bool`, `Nat`, `Z`, `Why`, `Tropical`) cleanly unifies sets, bags, lineage provenance, and $O(|\Delta|)$ DBSP incremental view maintenance (`UC7`), dominating batch recomputation on small delta streams while imposing higher functor/wrapper ceremony on exploratory ad-hoc scripts (`UC4`, `UC11`).
- Empirical Evidence: Baseline hypothesis initialized at M1; pending M5 implementation and M9/M11 measurement.
- Decision: Implement `KRelFn (K : SEMIRING)`, DBSP `ZSemiring` delta operators, and functorized `SchemaTableFn`.
- Impact: Quantifies the IVM speedup vs. ad-hoc ergonomics tradeoff for `lib/relation`.

- ID: H5
- Date: 2026-12-10
- Variant: V5 (`experiments/relation/v5_wcoj/`)
- Hypothesis: CSR-flat sorted multi-column tries (`TrieRel`) with Veldhuizen Leapfrog Triejoin (`Lftj`) achieve AGM-optimal sub-quadratic scaling on cyclic multi-way graph queries (`UC6` triangles, 4-cliques) and clean semi-naive Datalog fixpoints, while paying trie-construction/permutation costs on single-pass unsorted ETL (`UC4`) and OLTP point mutations (`UC3`).
- Empirical Evidence: Baseline hypothesis initialized at M1; pending M6 implementation and M9/M11 measurement.
- Decision: Implement CSR `TrieRel` with on-demand attribute-order caching, `Lftj.wcoj`, and semi-naive Datalog alongside the parity adapter.
- Impact: Measures when WCOJ earns its complexity over binary hash/merge joins.

- ID: H6
- Date: 2026-12-10
- Variant: V6 (`--experimental-relations`, `experiments/relation/v6_relext/`)
- Hypothesis: Baking `TRelation` (with optional static `FdSet` `key`/`fd` clauses), contextual relational syntax, compile-time Darwen FD propagation, and compiler-synthesized `compare`/`hash` dictionaries into `lib/compiler/` maximizes static schema/FD safety (`10/10` on `UC9`) and eliminates comparator boilerplate, at the cost of non-first-class special forms, compiler/codec maintenance burden, and friction on dynamic `pivot` / unknown CSVs (`UC4`, `UC11`).
- Empirical Evidence: Baseline hypothesis initialized at M1; pending M7 implementation and M9/M11 measurement.
- Decision: Keep strictly opt-in behind `--experimental-relations` with zero new VM opcodes and zero impact on default SML '97.
- Impact: Determines whether relation-specific type/syntax extensions justify their compiler maintenance cost.

- ID: H7
- Date: 2026-12-10
- Variant: V7 (`--experimental-records`, `experiments/relation/v7_recext/`)
- Hypothesis: General-purpose SML#-style kinded polymorphic/extensible records (`KPolyRec`, `#lab`, `{r where l = e}`, `{r with l = e}`, `r \ {ls}`, `r1 ++ r2`) plus compiler-derived `_ordHash` witnesses compiled via Ohori-inspired evidence passing over `Tuple`/`Select` can match `V6`'s static column ergonomics while keeping relations a first-class pure library and benefiting all Rune code -- trading compile-time `FdSet` tracking for runtime FD metadata and evidence-passing complexity.
- Empirical Evidence: Baseline hypothesis initialized at M1; pending M8 implementation and M9/M11 measurement.
- Decision: Keep strictly opt-in behind `--experimental-records` (serialized after `M7`) with zero new VM opcodes and zero impact on default SML '97.
- Impact: Tests whether general row polymorphism renders `V6`'s dedicated relational syntax unnecessary.

---

## M1 Empirical Findings

- ID: F1
- Date: 2026-12-10
- Variant: Shared (`OrdHash`, `FdSet`, `Csv`, `SqliteBridge`, `TableFmt`)
- Hypothesis: Pure 7-bit ASCII Basis `PackRealBig.toBytes` provides exact IEEE-754 `totalOrder` (`-0.0 = +0.0`, `~inf < finite < +inf < NaN`, canonical NaN equivalence) without `_prim`, and `FdSet` Darwen propagation remains sound under `verifyOnRows` across all relational operators including `propagateUnion` and `propagateLeftJoin`.
- Empirical Evidence: Verified in `experiments/relation/shared/shared_tests.sml`: `OrdHash.realTotal` passes QuickCheck reflexivity/antisymmetry/transitivity/hash-congruence across negative/positive zeros, subnormals, infinities, and multiple distinct NaN bit-patterns constructed via `PackRealBig.fromBytes`. Note on `FdSet.propagateUnion`: two distinct tables `R1` and `R2` can each satisfy `A -> B` while `R1 U R2` violates `A -> B` on conflicting keys, so `propagateUnion` conservatively returns `empty` (trivial FDs only) to preserve unconditional soundness under `verifyOnRows`.
- Decision: Canonicalize `-0.0` to `+0.0` and all NaNs to a single canonical NaN digest in `OrdHash.realTotal`; keep `FdSet.propagateUnion` unconditionally sound (`empty`) and `FdSet.propagateProject` exact up to `maxExactProjectAttrs = 24` with a sound single/pair-closure fallback above 24 attributes.
- Impact: Guarantees zero NaN/signed-zero hash or tree corruption across `V1`-`V8`, and prevents false FD guarantees across unions or exponential blowup on wide schemas.

---

## M2 Empirical Findings (`V1` Parametric Record Relations)

- ID: F2
- Date: 2026-12-10
- Variant: V1 (`experiments/relation/v1_param/`)
- Hypothesis: Pure SML '97 parametric record relations (`'r rel`) can support heterogeneous primary/secondary keys, `EagerAvl`/`EagerHash`/`LazyMemo` index policies, arbitrary non-`eqtype` payloads (`real`, `RealInf.t`, ADTs, functions), and `D6` conflict semantics without compiler support, but schema-changing operators (`project`, `rename`, `extend`, `equijoin`, `pivot`) impose high descriptor boilerplate and `real` `eqtype` friction.
- Empirical Evidence: Implemented `V1Index`, `V1Rel` (`V1_REL`), and `V1Window` across 4 source files (`v1_index.sml`, `v1_rel_sig.sml`, `v1_rel.sml`, `v1_window.sml`). In `v1_tests.sml` (`21/21` unit + QuickCheck tests passing under `bin/rune --lint=2` and `bin/runevm --heap-limit 16777216 --count`: 40,112,980 instructions, 62,434,352 bytes, 2,430,676 objects):
  1. **SML '97 `eqtype` & `real` friction:** Because `real` lost `eqtype` in SML '97, any record containing `real` or `real option` cannot use polymorphic `=` in `rowEqual` or assertions (`= NONE` fails with `type real does not admit equality`), requiring explicit `OrdHash.equal (OrdHash.option OrdHash.realTotal)` combinators.
  2. **Schema-changing boilerplate:** Every `project`, `rename`, `extend`, `equijoin`, `groupBy`, and `pivot` call requires constructing a fresh `'r2 V1Rel.spec` (with `primary` key witness, optional `rowEqual`, and `Col.*` descriptors for CSV/JSON/SQLite/TableFmt/describe), plus explicit `map`/`combine` lambdas.
  3. **Runtime metadata gap:** Because `'r` is an opaque SML type parameter at runtime, `toCsv`, `toJson`, `toSqliteAuto`, `toCanonical`, `format`, and `describe` depend on user-supplied `'r col_desc list` in `'r spec` (raising `MissingColumn` if omitted).
- Decision: Keep `Col.*` descriptors and `OrdHash` key witnesses explicit in `V1Rel.spec` (with `simpleSpec` for lightweight internal/query tables), and treat `V1` as the pure-SML parametric baseline against `V2` (`'a col` witnesses), `V6` (`--experimental-relations`), and `V7` (`--experimental-records`).
- Impact: Quantifies the exact pure-SML '97 boilerplate cost of parametric `'r rel` on `UC1`-`UC12` and sets the baseline for `V6`/`V7` usability comparisons.

- ID: F3
- Date: 2026-12-10
- Variant: V1 (`experiments/relation/v1_param/v1_index.sml`)
- Hypothesis: Wrapping polymorphic key types `'k` via generative per-key `exception Box of 'k` inside `('r, 'k) V1Index.key` allows `lib/collections`' `OrdMapFn` (monomorphic `ORD_KEY`) and a persistent 16-way HAMT to coexist behind one uniform `'r any_key list` interface while preserving `LazyMemo` snapshot isolation and `OrdHash.NaNKey` enforcement.
- Empirical Evidence: Verified in `V1Tests/IndexPolicies` and `V1Tests/QuickCheckLaws`:
  1. `OrdMapFn` instantiated once over `{id : int, cmp : exn * exn -> order, value : exn}` supports arbitrary heterogeneous key types in `EagerAvl` including `AvlMap.foldRange` for $O(\log n + k)$ `rangeLookup` (noting `OrdMap.foldRange` is half-open `[lo, hi)`, so inclusive `[lo, hi]` probes `find hi` explicitly).
  2. In `LazyMemo`, maintaining primary keys in HAMT and deferring secondary hash/AVL indexes to an immutable snapshot-local `memo_cache ref` results in `memoBuilds = 1` across 25 repeated `lookupAll` probes, `memoBuilds = 2` after adding a primary `rangeLookup` AVL cache across 10 range probes, and `memoBuilds = 0` on derived `insert` snapshots without mutating the parent snapshot's cache.
  3. On `OrdHash.realStrict` (`rejectNaN = true`), empty-map insertion/lookup does not naturally invoke `compare`, so explicit `validateExn` (`hash` + self-`compare`) on key extraction is required to catch `NaNKey` on the very first `singleton`/`lookup` row.
  4. QuickCheck randomized mutation sequences (`upsert`, `insertWith`, `delete`, `rangeLookup`) confirmed 100% behavioral equivalence across `EagerAvl`, `EagerHash`, and `LazyMemo`.
- Decision: Keep `validateExn` active on all key extractions/probes and assign deterministic per-relation monotonic `rowId`s so secondary index removal during `upsert`/`delete` never requires `rowEqual`.
- Impact: Guarantees clean persistent snapshot semantics (`UC3`) and fair `EagerAvl` vs. `EagerHash` vs. `LazyMemo` index ablations (`B3`, `B4`, `B11`).

- ID: F4
- Date: 2026-12-10
- Variant: V1 (`experiments/relation/v1_param/v1_window.sml`)
- Hypothesis: Separating Tier 1 unordered set relations (`'r V1Rel.rel`) from Tier 2 explicit sequences (`'r V1Window.ordered` via `orderBy`) eliminates order-dependent ambiguity in `head`/`tail`/`slice`/`lag`/`lead`/`rolling`/`asofJoin` while remaining deterministic across `EagerAvl` and `EagerHash`.
- Empirical Evidence: Implemented `V1Window` with `orderBy` sorting `V1Rel.toSortedList` (so even ties in the user comparator break deterministically by primary key rather than hash bucket order), `partitionBy`/`windowOver`, count-based and two-pointer range-based `rolling*` stats via `lib/math` `Stats`, and `BinarySearch`-backed `Backward`/`Forward`/`Nearest` `asofJoin` with tolerance. Verified in `V1Tests/Tier2WindowAndAsof`.
- Decision: Standardize Tier 2 deterministic tie-breaking on `V1Rel.toSortedList` before `ListSort.sort cmp` and keep `V1Window.toCanonical` marking `ordered = true`.
- Impact: Ensures Tier 2 window and `asofJoin` outputs are 100% policy-independent across `EagerAvl`, `EagerHash`, and `LazyMemo` for `UC5` and `M10` parity/oracle checks.

---

## M3 Empirical Findings (`V2` Extensible Typed-Column Witnesses)

- ID: F-M3-1
- Date: 2026-12-10
- Variant: V2 (`experiments/relation/v2_colwitness/`)
- Hypothesis: Pure SML '97 generative `exn` witnesses (`Col.custom`) can support open arbitrary SML '97 ADTs (including non-`eqtype` types such as `RealInf.t` and custom `datatype`s) without per-element `exn` boxing during internal sorts, joins, gathers, and projections, while coexisting with unboxed primitive fast paths (`int vector`, `Int64Vector.vector`, `RealVector.vector`, packed `Word8Vector.vector` bitsets, `StringIntern` dict-encoded strings, Rata Die `int vector` dates) and `Word8Vector` validity bitmaps.
- Empirical Evidence: Implemented in `v2_col.sml` (`SCustom` stores a single generative `VecExn of 'a vector` per column and closes over `cmpAt`/`hashAt`/`showAt`/`takeStore`/`concatStores` inside `Col.custom`). Encountered an edge case when an empty custom column (`nrows = 0`) is right-side padded with nulls by `leftJoin`: `takeOpt` has no `'a` dummy element to populate `'a vector`. Solved cleanly with an `isAllNull` / `AllNull` sentinel state in `SCustom`, which short-circuits `isNullAt` and recovers a dummy element on `concat` if any chunk is non-empty. Also observed that `lib/math` `Stats.quantile` takes `real vector` (`Vector.fromList`) rather than unboxed `RealVector.vector`. Verified via `bin/rune --lint=2` and `bin/runevm --heap-limit 16777216 --count` across all 12 test suites in `v2_tests.sml` (`12,682,023` instructions, `19,352,056` bytes, `685,011` objects, `12 passed, 0 failed`).
- Decision: Keep whole-vector `VecExn` + `AllNull` sentinel in `SCustom`, canonical negative `prismId` tags (`~1 .. ~6`) for built-in unboxed types so independent `Col.int "id"` / CSV / SQLite witnesses interoperate seamlessly, and distinct positive generative `prismId`s for `Col.custom` (preserved across `Col.rename`) to enforce type safety at runtime.
- Impact: `V2` achieves zero per-element `exn` allocation on internal relational operations for custom ADTs and zero element boxing on numeric/date/bool/dict-string columns, with zero `_prim`.

- ID: F-M3-2
- Date: 2026-12-10
- Variant: V2 (`experiments/relation/v2_colwitness/`)
- Hypothesis: Carrying an optional `'a OrdHash.t option` witness and `hint_node` AST inside `'a V2Expr.expr` enables a single polymorphic comparison API (`Expr.eq`, `Expr.lt`, `Expr.gt`, `Expr.eqMissing`, `Expr.eq3`) across `int`, `real` (`OrdHash.realTotal`), `string`, `CivilDate.t`, `Rational.t`, and non-`eqtype` custom ADTs while also feeding Darwen `ConstEq`/`AttrEq` hints to `FdSet.propagateSelect` and dependency sets to `FdSet.propagateExtend`.
- Empirical Evidence: Verified in `v2_expr.sml` and `v2_tests.sml`: `Expr.eq` / `Expr.gt` / `Expr.eqMissing` / `Expr.eq3` work uniformly on `Col.real`, `Col.custom`, and `RealInf.t` without requiring `eqtype` (`''a`) or per-type comparison functions, while `Expr.deps` and `Expr.selectHints` pass `FdSet.verifyOnRows` under QuickCheck across random sequences of `select`, `extend`, `project`, `groupBy`, `equijoin`, and `leftJoin`. Two SML '97 syntax cliffs surfaced during implementation: (1) `div` and `op` are reserved/infix identifiers in SML '97, requiring `op div` / `divReal` in `V2Expr` and renaming rolling record field `op` to `aggOp`; (2) `|>` is not in the SML '97 Basis and cannot be exported as `infix` through an SML signature, so callers either use nested application or define `infix 0 |>` locally.
- Decision: Expose both `V2Expr.op div` and `V2Expr.divReal`, name the rolling window field `aggOp`, and evaluate compiled column expressions (`(string -> col_data) -> (int -> 'a option)`) so column lookups happen once per operator rather than per row.
- Impact: Preserves `V2`'s concise DataFrame expression ergonomics and full Darwen `FdSet` soundness while staying strictly within pure 7-bit ASCII SML '97.

---

## M4 Empirical Findings (`V3` Closed-Universe Columnar Ordered-Bag + Lazy Optimizer)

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

---

## M5 Empirical Findings (`V4` Functorized Static-Schema + Semiring K-Relations)

- ID: F-V4-1
- Date: 2026-12-10
- Variant: V4 (`experiments/relation/v4_krel/`)
- Hypothesis: Parameterizing `KRelFn` over `SEMIRING` (`Bool`, `Nat`, `Z`, `Tropical`, `Why`) and pairing `BoolSemiring` with functorized `SchemaTableFn` yields exact semiring laws, unconditional DBSP incremental homomorphisms, and full `D6`/`D7` parity in pure SML '97, at the cost of explicit `OrdHash.t` dictionary threading at schema-changing operators.
- Empirical Evidence: Implemented `v4_semiring_sig.sml`, `v4_semirings.sml`, `v4_krel_sig.sml`, `v4_krel.sml`, and `v4_tests.sml`. Compiled with `bin/rune --lint=2` (at both default and `-O2`) and executed via `bin/runevm`: 42/42 unit and QuickCheck property tests passed (127.2M VM instructions, 277.2 MB allocated across the full property + unit suite).
- Decision: Keep `V4PMap` (persistent height-balanced AVL with $O(1)$ size and $O(\log n + k)$ `foldRangePred`) as the core representation for both `KRelFn` and `SchemaTableFn`'s multi-keyset indexes, indexing the smaller side in `equijoin` while preserving left-to-right `K.mul` operand order.
- Impact: Validates H4's algebraic unification across sets, bags, Z-sets, min-plus shortest paths, and Why-provenance polynomials; quantifies `OrdHash.t` / `SCHEMA` boilerplate for `UC1`-`UC12` and `UC9`.

- ID: F-V4-2
- Date: 2026-12-10
- Variant: V4 (`ZRel` DBSP IVM)
- Hypothesis: Purely stateless `joinDelta (R, dR, S, dS)` captures the bilinear DBSP identity $\Delta(R \bowtie S) = \Delta R \bowtie S + R \bowtie \Delta S + \Delta R \bowtie \Delta S$, but still incurs $O(|R| + |S|)$ work if it rebuilds join indexes on every delta batch; persistent key-indexed `join_state` (`initJoin`/`stepJoin`), `group_sum_state` (`groupSumDelta`), and `distinct_state` (`distinctDelta`) are needed for genuine $O(|\Delta| \log N)$ incremental maintenance.
- Empirical Evidence: QuickCheck streams of random positive/negative Z-set delta batches verified `ZRel.joinDelta`, `ZRel.stepJoin`, `ZRel.groupSumDelta`, `ZRel.distinctDelta`, `ZRel.selectDelta`, and `ZRel.projectDelta` match full batch recomputation at every step (plus a 2000-row + 20-batch `UC7`-scale incremental join check). During design, we also identified a subtle state-pruning edge case in `groupSumDelta`: a group key reaching `count = 0` with `sum <> 0` (possible under intermediate non-positive Z-set deltas) must keep its `(0, sum)` entry until both `count = 0` and `sum = 0`, otherwise subsequent deltas drift from batch `groupSum`.
- Decision: Expose both the stateless algebraic `joinDelta` and stateful persistent `initJoin`/`stepJoin`, `initGroupSum`/`groupSumDelta`, `initGroupSumReal`/`groupSumRealDelta`, and `initDistinct`/`distinctDelta` in `DBSP_REL`; prune `groupSum` state only when both `count = 0` and `sum = 0`.
- Impact: Guarantees unconditional DBSP homomorphism soundness across arbitrary Z-set delta sequences and true $O(|\Delta| \log N)$ per-batch scaling for `UC7` and `B8`.

- ID: F-V4-3
- Date: 2026-12-10
- Variant: V4 (`SchemaTableFn` & Rune REPL / Build constraints)
- Hypothesis: Rune's `Compiler.addPrettyPrinter` and `.build` `requires` semantics impose specific constraints on functorized libraries under `experiments/relation/`.
- Empirical Evidence: Inspection of `lib/compiler/core/translate.sml` (`printedTycon`) and `lib/basis/compiler_sig.sml` confirms `Compiler.addPrettyPrinter` only registers a printer at top-level applications where the 3rd argument has a statically known `TCon` not declared inside a function wrapper; inside `SchemaTableFn`, `replPretty : t -> Compiler.pretty` works cleanly when passed to `Compiler.addPrettyPrinter` in the REPL after functor application. Additionally, `bin/rune --build-list` revealed that `.build` `requires` only resolves libraries under `lib/`, so `v4_krel` composes with `shared` via `v4_sources.txt` + `shared_sources.txt` while `library.build` declares its `lib/` requirements and `v4_krel` exports.
- Decision: Expose `replPretty`, `replOrderedPretty`, and `toTableFmtInput` directly on `SCHEMA_TABLE` alongside `installPrinters`, and maintain both `library.build` and `v4_sources.txt`.
- Impact: Smooth `UC11` REPL integration and clean multi-file compilation across `UC1`-`UC12` harnesses.

---

## M6 Empirical Findings (`V5` WCOJ / Leapfrog Triejoin & Datalog)

- ID: F-V5-1
- Date: 2026-12-10
- Variant: V5 (`experiments/relation/v5_wcoj/`)
- Hypothesis: CSR-flat sorted multi-column tries (`TrieRel`) with $O(1)$ `openLevel`/`up`, $O(\log n)$ galloping/binary `seek`, and on-demand cached attribute-permutation tries enable Veldhuizen Leapfrog Triejoin (`Lftj.wcoj`) to avoid quadratic intermediate blowup on cyclic graph queries while sharing one pure SML '97 core across homogeneous unboxed tries (`int TrieRel.t`), heterogeneous polymorphic adapters (`Lftj.mkVarTy`), stratified semi-naive Datalog (`Datalog`), and the full `D6`/`D7` parity adapter (`V5`).
- Empirical Evidence:
  1. **Sub-quadratic scaling on skewed star+triangle graphs (`bin/rune -O2`, `bin/runevm --count`):**
     On a skewed hub graph ($0 \leftrightarrow 1..K$ plus chain $1..K$, where any binary 2-path equijoin `E(x,y) |> join E(y,z)` materializes $K^2 + 3K - 4$ intermediate pairs before closing the triangle):
     - $K = 200$ ($|E| = 599$, $597$ triangles, binary 2-paths $= 40{,}596$): `1,353,405` VM instructions, `1,472,624` bytes allocated, `54,699` objects.
     - $K = 400$ ($|E| = 1{,}199$, $1{,}197$ triangles, binary 2-paths $= 161{,}196$): `2,651,609` VM instructions (`1.96x`), `2,964,256` bytes (`2.01x`), `110,273` objects.
     - $K = 800$ ($|E| = 2{,}399$, $2{,}397$ triangles, binary 2-paths $= 642{,}396$): `5,264,973` VM instructions (`3.89x` over $K=200$), `6,043,088` bytes (`4.10x`), `225,399` objects.
     Total work scales linearly ($O(|E|)$, far below the worst-case AGM bound $O(|E|^{3/2})$ and avoiding the $O(K^2)$ intermediate blowup entirely).
  2. **QuickCheck & Differential Correctness (`v5_tests.sml`, `--lint=2`, `-O2`, `--heap-limit 16777216`):**
     All 13 test suites pass (13 passed, 0 failed), including `lib/test/property` QuickCheck checks proving `Lftj.wcoj` equals nested binary equijoins on arbitrary random graphs across triangles, 4-cliques, diamonds, self-loops, and empty relations; `Datalog.evalSemiNaive` matches `Datalog.evalNaive` on random transitive closure + stratified negation (reducing `ruleEvals` from 60 to 31 on a 30-node chain); and `V5` passes `D6` (`KeyConflict`, `NaNKey`, `TotalOrder`, `upsert`, `insertWith`), `UC8` (`Rational.t`, non-`eqtype` `RealInf.t`, custom ADTs), `divide`, `window`/`rolling`, `asofJoin`, `pivot`/`melt`, `explode`, `describe`, `sample`, and `Csv`/`JsonBridge`/`SqliteBridge`/`TableFmt`/`ParityHarness` round-trips inside a 16 MiB bounded heap.
  3. **SML '97 Typing & Representation Observations:**
     - Separating `TrieRel` (`'v t`) from `V5.cell` keeps graph/WCOJ kernels unboxed (`int TrieRel.t`) when all columns share a type, while `Lftj.mkVarTy` (generative `exn` prism) provides type-safe heterogeneous multi-way joins over arbitrary SML types (`int`, `string`, `Rational.t`) without compiler changes.
     - Requiring `V5.cell` for heterogeneous parity tables (`V5.rel`) disables SML polymorphic equality (`=`) on `V5.cell` because `CCustom` holds comparison closures; comparisons must route through `V5.cellOrdHash` or `ParityHarness.cellToParity` / `showCell`.
     - Sorting and deduplicating into flat CSR `levels`/`offsets` yields $O(\log n + k)$ `rangeLookup` and $O(|R| + |S|)$ `divide`, at the cost of full trie rebuild on persistent point mutations (`insert`/`upsert`/`delete`) and non-zero permutation-cache memory when multiple join orders are touched.
- Decision: Keep `TrieRel` polymorphic over `'v` (so `Lftj` and `Datalog` run directly on unboxed `int` tries when homogeneous, and via `cell` / `var_ty` when heterogeneous); expose `Lftj.wcoj` both directly on `TrieRel.t` and through `V5.wcoj` on `V5.rel`; cache permuted tries lazily per `TrieRel.t` on first access.
- Impact: Establishes `V5` as the asymptotic reference for cyclic multi-way joins (`UC6`, `B7`) and recursive Datalog, while quantifying the permutation-cache and mutation rebuild tradeoffs for `UC3`/`UC4` and Phase 2 hybrid synthesis (`V8`).

---

## M7 Empirical Findings (`V6` `--experimental-relations`)

- ID: F-V6-1
- Date: 2026-12-10
- Variant: V6 (`--experimental-relations`, `experiments/relation/v6_relext/`)
- Hypothesis: Baking `Types.TRelation {fields, fds}` with contextual relational syntax, compile-time Darwen `FdSet` propagation, `SigMatch` FD-entailment checking, and compiler-synthesized `{compare, hash}` dictionaries into `lib/compiler/` can achieve strong static schema/FD safety with zero new VM opcodes and 100% unchanged default SML '97 behavior when `--experimental-relations` is off.
- Empirical Evidence: Implemented gated frontend/syntax/elaborator/core/codec/driver/REPL support (`lib/compiler/elab/fdset.sml`, 468 lines; `UnitBasis` `version = 26`; `experiments/relation/v6_relext/rel_rt.sml`, 1,243 lines):
  1. **Compile-time checks & payload flexibility:** Rejects non-record row types (`int relation`), duplicate/unknown attributes, unaggregated non-key columns in `groupby`, unsound key-dropping projections unless surviving FDs imply a candidate key or an explicit valid `key (...)` is supplied, and non-comparable candidate-key attributes. Non-comparable payloads (e.g. `int -> int` closures) are preserved across `select`, `project`, `extend`, `rename`, `equijoin`, and `leftJoin` because `checkRelKeyAttrs` validates `FdSet.candidateKeys` rather than all FD LHS sets.
  2. **Dictionary synthesis & lowering:** `Translate` synthesizes `{compare, hash}` without new VM opcodes using IEEE `totalOrder` (`RelRt.realDict`), structural recursion (`LetRec` switching on both `ConTag`s for `LowLint`, `Let`-shared tuple dicts for `LambdaLint`), `RelRt.relDict` for nested relations, and `order type T = cmp [and hash]` overrides for abstract types. `select` extracts `ConstEq`/`AttrEq` hints for lazy `RelRt.selectIndexed` buckets.
  3. **Verification:** `v6_tests.sml` passes `44/44` checks under `--experimental-relations --lint=2` at `-O0` and `-O2` including `V6Parity <-> ParityHarness.assertParity`; `rune-repl --experimental-relations` verified interactive literals and FD narrowing; `make check-docs`, `make test-compiler-state` (400 roots), `make check-codecs`, `fp-oracle`, `flag-all`, `test-repl`, `test-serve`, and `test-compiler-api` all pass.
- Decision: Require an immediately preceding `Atom` on `parseInfExp` stack for contextual binary set keywords (`union`/`difference`/`intersect`) so existing SML code like `x :: intersect (xs, ys)` never misparses, and maintain full `UnitBasis`/`UnitCache`/`LibraryIndex` isolation for `--experimental-relations`.
- Impact: Validates `H6` on static safety, implicit column scope ergonomics, and zero-opcode lowering while keeping default SML '97 byte-identical.

- ID: F-V6-2
- Date: 2026-12-10
- Variant: V6 (`--experimental-relations`)
- Hypothesis: Relation-specific syntax and type-embedded FDs introduce concrete parser, module-boundary, and tooling tradeoffs compared to pure-library or general-purpose record designs.
- Empirical Evidence: Three structural friction points emerged during `M7`:
  1. **Contextual set keywords:** Binary `union`/`difference`/`intersect` still require `op union` if passed as curried arguments after an expression atom, whereas distinct symbols would avoid overloading.
  2. **Runtime dependency (`RelRt`):** Batch compiles under `--experimental-relations` must include `experiments/relation/v6_relext/rel_rt.sml` explicitly (whereas `rune-repl --experimental-relations` auto-preloads it).
  3. **Canonical FD normalization in diagnostics:** Storing normalized `fds` inside `Types.TRelation` causes `Types.toString` and `SigMatch` errors to display canonical `fd (id -> ...)` rather than the user's original `key (id)` sugar unless provenance hints are tracked separately.
- Decision: Keep `RelRt` explicit in `.cargs`/build inputs during the exploratory phase and document the contextual keyword rules in `docs/language.md`.
- Impact: Informs `UC9`, `UC11`, and the `M13` keep/drop/promote verdict for `--experimental-relations`.

---

## M8 Empirical Findings (`V7` `--experimental-records`)

- ID: F-V7-1
- Date: 2026-12-10
- Variant: V7 (`--experimental-records`, `experiments/relation/v7_recext/`)
- Hypothesis: General-purpose Ohori kinded polymorphic/extensible records (`KPolyRec` with `#lab`, `{r where ...}`, `{r with ...}`, `r \ {...}`, `r1 ++ r2`, `order type`) plus compiler-derived `_ordHash` witnesses compiled via evidence-passing tuples over `Tuple`/`Select` (`Arrow (evTupleTy, baseTy)`) can eliminate `V1` witness/record boilerplate while allowing Rune's middle end (`-O1`/`-O2`) to inline away evidence indirection.
- Empirical Evidence: Implemented gated compiler support (`--experimental-records`) across lexer/parser/syntax/elaborator/unify/sigmatch/core/codecs/REPL/LSP with zero `TRelation` nodes and zero new VM opcodes, plus pure-library `V7Rel` (`v7_rel_sig.sml` 321 LOC, `v7_rel.sml` 1,555 LOC). `bin/rune --experimental-records --lint=2` + `bin/runevm --count` measured `-O0` vs. `-O2` evidence inlining:
  - `v7_smoke`: `2,867` -> `1,638` instrs (`1.75x`), `12,080 B / 597 obj` -> `2,504 B / 125 obj` (`4.82x` bytes).
  - 2,000-row microbench (`{r with totalPay = ...}`, `List.map #salary`, `ListSort.sort` via `_ordHash` `#totalPay`): `707,434` -> `319,478` instrs (`2.21x`), `3,273,496 B / 141,389 obj` -> `842,904 B / 31,797 obj` (`3.88x` bytes).
  - Full `V7Tests` (53 assertions across RA, D6, FDs, Tier-2 windows/`asofJoin`, CSV/JSON/SQLite, `ParityHarness`): `1,852,729` -> `1,031,943` instrs (`1.80x`), `4,480,240 B / 159,194 obj` -> `1,377,880 B / 40,652 obj` (`3.25x` bytes).
- Decision: Emit direct `Lambda.Select`, tuple rebuilds, and inline `_ordHash` dictionaries at concrete call sites while passing bundled evidence tuples at polymorphic abstractions, letting `-O1`/`-O2` eliminate evidence closures automatically.
- Impact: Confirms `H7` on evidence-inlining efficiency and zero-relation-syntax compiler architecture (`B12`).

- ID: F-V7-2
- Date: 2026-12-10
- Variant: V7 (`--experimental-records` vs. `V1` and `V6`)
- Hypothesis: General row polymorphism + `_ordHash` shifts the safety/ergonomics boundary relative to both pure SML `V1` and relation-specific `V6`.
- Empirical Evidence:
  1. **Wins over `V1` & `V6`:** Eliminates manual `OrdHash.*` composition (`V7Rel.key "id" ["id"] #id _ordHash`), keeps `#lab` polymorphic at top level, and provides concise row-polymorphic `{r with ...}`, `{r where ...}`, `r \ {k}`, `r1 ++ r2` applicable across all SML code (not just relations).
  2. **Friction vs. `V6`:** Functional dependencies, key-dropping `project` checks, and column name lists remain runtime (`FdSet` + string lists in `V7Rel.spec`) rather than type-level invariants; standard SML signatures (`sig ... end`) cannot spell `KPolyRec` or `_ordHash` constraints directly (sealed functors/structures wrap concrete specs or explicit `'k dict`/`'r -> 'k` params); and SML's value restriction applies normally to expansive `V7Rel.key ... #id _ordHash` bindings (requiring separate `val` or `fun mkKey ()` thunks).
- Decision: Record these signature-spelling and runtime-FD boundaries explicitly for `UC9` evaluation and the `M13` comparative verdict between `--experimental-records` and `--experimental-relations`.
- Impact: Completes Phase 1 variant implementation findings (`M1`-`M8`), setting up `M9` parity evaluation.


---

## Phase 1 Synthesis (M11)

- ID: F-M11-1
- Date: 2026-12-11
- Variant: Cross-Variant (`V1`–`V7`, `B1`–`B6`, `B8`, `B12`)
- Hypothesis: Columnar unboxed layouts (`V3`, `V2`) and compiler-synthesized flat record code (`V6`) outperform row-oriented parametric/boxed structures (`V1`, `V4`, `V5`) on bulk analytical pipelines, while `V2`'s open `exn`-backed column store can match closed-universe `V3` without sacrificing SML '97 type extensibility.
- Empirical Evidence: Measured sequentially across `bin/rune -O2` (`bin/runevm` tier-2 JIT, median of 5 timed runs after warmup) and `bin/runevm --count --stats` in `experiments/relation/bench/results/`:
  1. **Analytical Throughput & Memory Winner (`V3`):** `V3` achieves **`5.38x`** geometric mean wall-clock speedup over `V1`, **`4.42x`** fewer VM instructions, and **`4.39x`** fewer allocated bytes across completed benchmarks (`B1_list 500k`: `521.87 ms` / `91.7 MB` vs `V1` `5402.45 ms` / `948.4 MB` = `10.35x`; `B1_csv 500k`: `7548.85 ms` vs `V1/V2/V4/V5` `TIMEOUT >55s`; `B5_2way 100k`: `219.73 ms` / `33.9 MB` vs `V1` `1074.86 ms` / `199.1 MB` = `4.89x`; `B6_low 100k`: `118.97 ms` / `18.8 MB` vs `V1` `1924.15 ms` / `460.5 MB` = `16.17x`).
  2. **Open Columnar Parity & Surprises (`V2`):** `V2` achieves `1.67x` geomean speedup and `2.52x` fewer allocated bytes vs `V1`, beating or tying `V3` on `B2 500k` (`251.06 ms` / `129.4 MB` vs `V3` `409.22 ms` / `157.1 MB`), `B6_low 100k` (`110.61 ms` vs `V3` `118.97 ms`), `B6_high 100k` (`242.43 ms` vs `V3` `296.21 ms`), and `B8 100k` partitioned window (`617.84 ms` vs `V3` `2100.18 ms` = `3.40x` faster because `V2.window` executes `lag` + `rollingMean` + `rollingStd` + `rank` in one pass rather than two `V3.window` stages). **Surprise bottleneck:** on `B5_2way 100k`, `V2` (`1989.49 ms`, `551.6M` instrs) is `9.05x` slower than `V3` (`219.73 ms`, `55.7M` instrs) because `V2.equijoin` hashes/compares per-row via polymorphic `Col.hashAt`/`Col.compareCross` dispatch rather than specializing on unboxed `int`/`RealVector`/`string` keys (matching the `8.385s` vs `0.687s` gap seen in `heap16_stress` `scale100k_inmem`).
  3. **Compiler-Synthesized Records (`V6` vs `V1`):** `V6` achieves **`2.92x`** geomean speedup and `2.25x` fewer instructions vs `V1`, winning `B2` (`1.51 ms` at 10k, `24.93 ms` at 100k, `204.58 ms` at 500k), `B1_csv 500k` (`5438.56 ms`), and `B5_q5` (`76.89 ms` vs `V3` `129.35 ms`) by compiling filters, projections, and `{compare, hash}` dicts directly onto native records without `V1`'s generative `exn` key-boxing.
  4. **Compiler Optimization & Compile Time (`B12` at `N=1,000`):** Neither extension slows compilation (`bench -O2`: `V6 8589.9 ms`, `V7 8368.4 ms` vs `V1 10636.9 ms`, `V2 9732.4 ms`; `UC -O2` median: `V6 16318.2 ms`, `V7 15130.0 ms` vs `V1 18724.2 ms`). `-O2` delivers `1.70x`–`2.47x` runtime speedup and `1.33x`–`2.07x` instruction reduction (`V7` `-O0` `2043.91 ms` / `1343.5 MB` -> `-O2` `1048.95 ms` / `495.7 MB` = `1.95x` time, `2.71x` fewer bytes).
- Decision: Treat unboxed columnar storage with type-specialized inner hash/sort loops (`V3` + `V2`'s open `Col.custom` escape hatch) and single-pass windowing (`V2`) as the Phase 2 analytical baseline.
- Impact: Establishes exact throughput/allocation rankings (`V3` > `V6` > `V4` > `V2` > `V5` > `V1` >> `V7`) and isolates `V2`'s `equijoin` dispatch bottleneck for `M12`.

- ID: F-M11-2
- Date: 2026-12-11
- Variant: Cross-Variant (`B3`, `B4`, `B7`, `B9`, `B10`, `B11`, and `V7`)
- Hypothesis: Single-paradigm representations exhibit sharp asymptotic cliffs on point/range indexing, cyclic joins, streaming IVM, and persistent OLTP updates that no single Phase 1 variant avoids simultaneously.
- Empirical Evidence: Every non-trivial workload class crowned a distinct specialist while exposing structural walls in the others:
  1. **Point Lookup & `B3` Index Ablation (`N = 100k`):** `V1` (`75.87 ms`) and `V4` (`84.69 ms`) dominate combined primary+secondary probes (`B3`), while `V3` (`TIMEOUT >35s`, lacks persistent indexes) and `V6`'s linear `RelRt.lookup` (`TIMEOUT >35s`) collapse. In `b3_index_ablation.csv`, `V1/LazyMemo` halves build cost (`868.4 ms` / `170.1 MB` vs `EagerAvl` `1412.0 ms` / `779.7 MB` and `EagerHash` `1619.1 ms` / `334.3 MB`) and leads at `K=1` (`789.8 ms` vs `1544.3 ms`), `V5/TrieRel` achieves the fastest combined `build + 10k` lookup (`504.9 ms`, `120.4M` instrs), and `V6/selectIndexed` builds lazy column hash buckets in `~119 ms` on first probe (`397.1 ms` total at `K=10k`).
  2. **Ordered Range Scans (`B4` `1k` queries on `100k`):** Persistent AVL trees (`V4` `17.01 ms`, `2.6M` instrs; `V1/EagerAvl` `32.64 ms`, `10.8M` instrs) outperform sorted vectors/tries (`V2` `248.59 ms` due to repeated `takeRows` gather; `V5` `630.80 ms`), linear `RelRt.rangeLookup` (`V6` `4196.24 ms`, `2656.7M` instrs / `3.45 GB`!), and `V3`/`V7` (`TIMEOUT`).
  3. **Cyclic Multi-Way Graph Joins (`B7` skewed hub+cycle `5k`–`50k` edges):** **`V5` (`Lftj.wcoj`) scales strictly linearly (`16.06 ms` at `5k` -> `72.19 ms` at `20k` -> `197.88 ms` at `50k`, `111.2M` instrs / `122.5 MB`)**, whereas **all 6 binary-join variants (`V1, V2, V3, V4, V6, V7`) hit `TIMEOUT >35s` already at `5,000` edges** (materializing `2.78M` intermediate 2-paths at `5k`, `277.8M` at `50k`).
  4. **Streaming IVM (`B10` `50k` orders, `100` x `20`-row deltas):** **`V4` (`ZRel` DBSP `stepJoin` + `groupSumDelta`) finishes in `569.74 ms` (`190.9M` instrs)**, while **all 6 recomputing variants (`V1, V2, V3, V5, V6, V7`) time out (`>35s`; `V3` warmup `25.11s`)**.
  5. **Persistent OLTP Update Burst (`B11` `50k` rows x `5,000` single-row ops):** **Only `V1` (`EagerHash` persistent HAMT) succeeds (`67.25 ms`, `10.7M` instrs, `9.5 MB`)**. All other variants time out (`V2`, `V3`, `V5`, `V6`, `V7` perform `O(N)` row/column copies per op; **surprise bug in `V4`:** `SchemaTableFn.removeRaw` calls `BoolRel.differenceSupport` which folds over the entire `V4PMap` instead of `V4PMap.remove`, turning `O(log N)` upsert/delete into `O(N log N)` — verified at `1k` rows taking `10.49 s`!).
  6. **Financial `asofJoin` (`B9` `100k` x `200k`):** Binary-search variants (`V4` `673.49 ms`, `V1` `1380.50 ms`, `V5` `1391.56 ms`, `V2` `2090.45 ms`, `V3` `4074.52 ms`) scale cleanly, while `V6` (`RelRt.asofJoin` linear bucket scan) and `V7` (`V7Rel.asofJoin` `cur @ [r]` + linear bucket scan) time out (`>35s`).
  7. **Critical `V7` `fromList` Regression:** `V7Rel.fromList` folds `insert` (`List.exists` + `rows @ [r]` + full `buildIndex`) element-by-element (`O(N^2)`), taking `813.33 ms` (`468.8 MB` alloc!) for `1,000` rows and timing out for `N >= 10,000` across `B1`–`B11`.
- Decision: Phase 2 must decouple logical relation semantics from physical access strategies so a single library exposes lazy memoized hash/AVL indexes, persistent HAMT/AVL overlay for OLTP, `Lftj.wcoj` for cyclic multi-way joins, and `ZRel` delta maintenance for IVM.
- Impact: Explains every `TIMEOUT` across `B1`–`B11` without silent omissions and pinpoints exact algorithmic fixes (`V7Rel.fromList`, `V4` `removeRaw`, `V6`/`V7` `asofJoin`/`rangeLookup`).

- ID: F-M11-3
- Date: 2026-12-11
- Variant: Cross-Variant (`UC9`, `UC11`, `UC12b`, `heap16_stress`, `ergonomics_loc.csv`)
- Hypothesis: Combining ergonomics (`UC` LOC/tokens), static safety (`UC9`), SQL pushdown (`UC12b`), bounded-heap resilience (`heap16_stress`), and compiler maintenance cost reveals whether opt-in language extensions (`V6`, `V7`) justify their compiler surface.
- Empirical Evidence:
  1. **Ergonomics & Boilerplate (`ergonomics_loc.csv`, `UC11`):** `V2` (`1,050` UC LOC, `10,723` tokens), `V3` (`1,074` UC LOC, `10,089` tokens, `0` boilerplate hits, `602` REPL keystrokes, skips `UC8`), and `V6` (`1,099` UC LOC, `10,020` tokens, `45` boilerplate hits) cut user code by **~45%** relative to `V1` (`1,983` LOC, `18,847` tokens), `V7` (`1,809` LOC, `18,027` tokens, `387` boilerplate hits), and `V4` (`1,661` LOC). Despite `--experimental-records`, `V7` still suffers relational `makeSpec`/`Col.*`/`key`/string-list ceremony and cannot spell `KPolyRec`/`_ordHash` constraints in SML signatures.
  2. **Static Safety (`UC9`):** `V6` (`10/10`) > `V1` = `V4` = `V7` (`9/10`; `V7` catches `C9` at runtime, others silent) > `V5` (`3/10`) > `V2` (`2/10`) > `V3` (`1/10`, `6` silent bugs).
  3. **Database Pushdown & 16 MiB Heap (`UC12b`, `heap16_stress`):** `V3` is the **only** Phase 1 variant with a reified lazy AST (`SqliteScan`) and SQL pushdown: **`10 / 100,000 (0.01%)`** rows fetched on `uc12b_pushdown` vs **`100,500 / 100,500 (100%)`** for `V1, V2, V4, V5, V6, V7` (`10,000x` boundary reduction), plus partial pushdown on `uc12b_hybrid` (`79,107 / 100,000`). Under `--heap-limit 16777216`, **`scale100k_sqlite_v3` is the ONLY 100k SQLite run that passes (`7.435s`, `7.3 MB` live)** while all 6 eager variants fail (`rc=2` / `rc=1` at `16.8 MB` live).
  4. **Compiler Maintenance Surface:** `V6` touches `34` compiler/driver/tooling files (`750` LOC delta including `fdset.sml`), and `V7` touches `30` files (`358` LOC delta across `KPolyRec`, Ohori evidence lowering, `StrAscribe`, `UnitBasis`, plus `UC11` surfaced a `COpGetSet` ICE loading `lib/opentype` under `--experimental-records`).
- Decision: Pure SML '97 cannot match `V6`'s `10/10` compile-time FD/key-drop checking without a `TRelation` type extension, nor `V1`/`V4`'s `9/10` without record/functor types — yet `V2`'s typed `'a Col.t` witnesses already catch type mismatches at compile time (`C3`, `C8`) in `1,050` LOC with zero compiler changes, and `V3` proves SQL pushdown + bounded memory require a reified expression/plan AST rather than opaque SML closures.
- Impact: Grounds the Phase 2 hybrid architecture (`M12`) and the `M13` keep/drop/promote verdict for `--experimental-relations` and `--experimental-records`.

- ID: F-M11-4
- Date: 2026-12-11
- Variant: Phase 2 Blueprint (`M12`: `V8` Pure-SML Hybrid + Optional `V9`)
- Hypothesis: A single **100% pure SML '97** hybrid architecture (`V8`, `experiments/relation/v8_hybrid/`) unifying `V2`'s open extensible `'a Col.t` + `FdSet`, `V3`'s lazy plan optimizer + `SqliteScan` SQL pushdown + unboxed columnar kernels, `V1`'s persistent HAMT/AVL OLTP + lazy memoized index cache, `V5`'s `Lftj.wcoj` cyclic join engine, and `V4`'s `ZRel` DBSP incremental maintenance — plus an optional lightweight typed-record bridge (`V8.Schema`) — can dominate every Phase 1 variant across `B1`–`B11`, `UC1`–`UC12b`, and `heap16_stress` with **zero compiler changes**.
- Empirical Evidence: Derived directly from Phase 1 `B1`–`B12`, `UC9`, `UC11`, `UC12b`, and `heap16_stress` synthesis:
  - **Blueprint for `V8` (`experiments/relation/v8_hybrid/`):**
    1. **Core Representation (`V2` + `V3`):** Open extensible `'a Col.t` witnesses (`Col.int`, `Col.int64`, `Col.real` via `RealVector`, `Col.bool` via `Word8Vector` bitset, dict-encoded `Col.string`, `Col.date`, `Col.custom` `VecExn` for `UC8`) + `Word8Vector` validity bitmaps + Darwen `FdSet` propagation (`UC10`) + two-tier unordered `rel` (`D6` keys/conflicts) and explicit `ordered` tier (`orderBy`, fused single-pass `window`, binary-search `asofJoin`).
    2. **Type-Specialized Unboxed Kernels (fixing `V2`'s `9x` `equijoin` penalty):** Specialize `equijoin`, `groupBy`, and `sort` inner loops directly on `KInt`/`KReal`/`KString`/`KDate` backing vectors while falling back to `Col` dispatch only for `KCustom` / multi-column heterogeneous keys.
    3. **Reified Expression DSL + Lazy Optimizer + `SqliteScan` (`V3`):** Reified typed `'a Expr.t` + `Plan.t` AST supporting projection pruning, predicate pushdown (splitting SQL predicates from `Expr.map` / UDF residuals), filter/map fusion, join build-side selection, `explain`, and genuine `lib/sqlite` pushdown (`UC12b` `<= 10` rows fetched, `heap16_stress` 100k SQLite pass!).
    4. **Adaptive Indexing & Specialized Operators (`V1` + `V5` + `V4`):**
       - Lazy memoized hash (`lookup`) & sorted/AVL (`rangeLookup`, `asofJoin`) indexes (`B3` crossover win, `B4` `<50 ms`, `B9` `<1.5s`),
       - Persistent HAMT/AVL delta overlay or `Oltp` table mode for $O(\log N)$ `insert`/`upsert`/`delete` (`B11` `<100 ms` at 50k rows),
       - Integrated `Lftj.wcoj` multi-way cyclic join (`joinAll` / `wcoj`, achieving `B7` `<200 ms` at 50k edges),
       - Integrated `ZRel` DBSP incremental view maintenance (`V8.Ivm`, achieving `B10` `<600 ms` at 50k rows).
    5. **Static Record Interop (`V8.Record`):** Lightweight typed record projection/ingest helpers (`fromRecords`/`toRecords`) for users needing static record-field safety without `V7`'s `O(N^2)` `fromList` bug.
  - **Optional `V9` (`V9_Hybrid` scope check for `M12`):** Evaluate whether pairing `--experimental-records` (`V7`, with `O(N log N)` bulk `fromList` and binary-search `asofJoin`) with a reified columnar/SQL-pushdown backend offers enough ergonomic/safety gain (`9/10` on `UC9` vs `V8` `'a Col.t`'s `2/10`) to outweigh its `30`-file compiler footprint, or confirm `V8` as the clear `lib/relation` production candidate.
- Decision: Proceed to `M12` with `V8` (`experiments/relation/v8_hybrid/`) as the primary pure-SML hybrid synthesis and evaluate `V9` against the full `UC1`–`UC12b` + `B1`–`B12` + `heap16_stress` bar.
- Impact: Direct blueprint and empirical acceptance targets for `M12` (`V8`/`V9`) and `M13` (`docs/plans/lib/relation-evaluation.md`).


---

## Phase 2 Hybrid Synthesis (M12)

- ID: F-M12-1
- Date: 2026-12-11
- Variant: `V8` (Pure SML '97 Two-Tier Columnar + Lazy Optimizer + Integrated WCOJ/IVM/OLTP)
- Hypothesis: Combining `V2`'s open extensible `'a Col.t` + `FdSet` + single-pass `window`, `V3`'s unboxed columnar vectors + lazy optimizer + `SqliteScan` pushdown, type-specialized `equijoin`/`groupBy`/`sort` kernels, `V5`'s `IntTrie` `wcojRel`, `V4`'s DBSP `Ivm`, and persistent HAMT/AVL `Oltp` in pure SML '97 eliminates `V2`'s `equijoin` bottleneck and achieves `100%` (`24/24`) benchmark completion with zero compiler changes.
- Empirical Evidence: Measured sequentially in `experiments/relation/bench/results/` (`bin/rune -O2` + `bin/runevm`, median of 5 runs after warmup, plus `bin/runevm --count --stats`), `parity_summary.md`, `uc12b_summary.md`, `heap16_report.md`, and `diff_oracle_report.md`:
  1. **Universal Completion & Overall Geomean:** `V8` is the **only pure-SML variant to complete all `24 / 24` benchmarks** (`0` timeouts, `0` errors), achieving **`4.38x`** geometric mean wall-clock speedup vs `V1`, **`3.28x`** fewer VM instructions, and **`4.34x`** fewer allocated bytes.
  2. **Type-Specialized Analytical Dominance (`B2`, `B5`, `B6`, `B8`):**
     - `B5_2way (100k)`: **`43.37 ms`** (`24.783x` vs `V1`, `18.7M` instrs / `22.5 MB`) — **`45.9x` faster than `V2`** (`1989.49 ms`, `551.6M` instrs) and **`5.07x` faster than `V3`** (`219.73 ms`, `55.7M` instrs), completely resolving `V2`'s polymorphic dispatch cliff.
     - `B5_q5 (scale 20)`: **`19.89 ms`** (`21.717x` vs `V1`, `7.9M` instrs / `6.1 MB`) — `6.50x` faster than `V3` (`129.35 ms`) and `3.87x` faster than `V6` (`76.89 ms`).
     - `B2 (500k, 12-col narrow scan)`: **`72.69 ms`** (`48.027x` vs `V1`, `18.6M` instrs / `17.6 MB`) — fastest pure-SML variant (`V3` `409.22 ms`, `V2` `251.06 ms`, `V6` `204.58 ms`).
     - `B6_low / B6_high (100k)`: **`17.15 ms`** (`112.208x`, `1.8 MB`) and **`22.61 ms`** (`87.055x`, `4.8 MB`) — fastest overall across all 9 variants (`V3` `118.97 ms` / `296.21 ms`, `V9` `74.67 ms` / `64.76 ms`).
     - `B8 (100k partitioned window)`: **`127.89 ms`** (`57.3M` instrs / `39.5 MB`) — `4.83x` faster than `V2` (`617.84 ms`), `16.4x` faster than `V3` (`2100.18 ms`), and `3.26x` faster than `V9` (`416.33 ms`) via single-pass `V8.window`.
  3. **Integrated Specialized Engines (`B7`, `B10`, `B11`):**
     - `B7 (cyclic triangle join)`: `V8.wcojRel` (`IntTrie`) scales linearly (`15.54 ms` @ 5k, `66.01 ms` @ 20k, `302.81 ms` @ 50k, **`50.8 MB`** allocated vs `V5`/`V9` `122.5 MB`).
     - `B10 (50k IVM)`: `V8.Ivm` finishes in `1750.33 ms` (`346.0M` instrs / `241.7 MB`), avoiding recomputation timeouts (`V4` `569.74 ms`, `V9` `380.18 ms`).
     - `B11 (50k OLTP burst)`: `V8.Oltp` finishes in **`53.98 ms`** (`1.246x` vs `V1`'s `67.25 ms`, `9.2M` instrs / `11.1 MB`).
  4. **Parity, SQL Pushdown & Bounded Heap (`UC1`–`UC12b`, `heap16_stress`):** `32/32` canonical tables pass (`0` skipped, including `UC8` custom ADTs) and `25/25` Python differential oracle checks pass; `UC12b` achieves **`10 / 100,000 (0.01%)`** fetched rows on `uc12b_pushdown` and **`19,874 / 100,000 (19.87%)`** on `uc12b_hybrid` (`~4x` fewer DB boundary rows than `V3`'s `79,107` via SQL `INNER JOIN` + `WHERE` pushdown); `scale100k_sqlite_v8` passes under 16 MiB heap (`7.826s`, `4.0 MB` live) and `scale100k_inmem_v8` leads (`0.488s`, `28.0 MB` alloc vs `V3` `0.859s`).
  5. **Remaining `V8` Bottlenecks:** Point/range probes (`B3` `420.54 ms`, `B4` `153.72 ms`) allocate a 1-element `Col.fromList` probe + `takeFrame` slice per probe (`V9` `62.93 ms` / `19.06 ms`), `B9` (`1946.01 ms`) pays per-comparison `compareCross` + tolerance `extend` boxing (`V9` `321.93 ms`, `V4` `673.49 ms`), and `V8`'s `12,442`-LOC 11-file engine compiles slower (`bench -O2` `22.4s`, `UC -O2` `24.3s`) while `-O2` yields a **`3.58x`** runtime speedup (`10.23 -> 2.86 ms`).
- Decision: `V8` validates the Phase 2 pure-SML hybrid architecture end to end across all workloads, scale stress, and parity checks without any compiler extension.
- Impact: Establishes `V8` as the zero-compiler-footprint `lib/relation` production candidate while pinpointing `B3`/`B4`/`B9` per-probe allocation as easy pure-SML micro-optimizations.

- ID: F-M12-2
- Date: 2026-12-11
- Variant: `V9` (`--experimental-records` Hybrid: `V9Rel` + `V9Plan` + `V9Wcoj` + `V9Ivm` + `V9Oltp`)
- Hypothesis: Replacing `V7`'s `O(N^2)` row-list-per-insert architecture with $O(N)$ flat-vector + open-addressing hash construction, persistent HAMT/AVL overlay, binary-search `rangeLookup`/`asofJoin`, $O(N)$ sliding windows, `V9Wcoj`, `V9Ivm`, and `V9Plan` SQL pushdown eliminates `V7`'s asymptotic cliffs while keeping static record-type checking.
- Empirical Evidence: Measured sequentially in `experiments/relation/bench/results/`, `parity_summary.md`, `uc12b_summary.md`, and `heap16_report.md`:
  1. **Complete Recovery & Highest Overall Geomean (`24/24`, `9.28x` vs `V1`):** Jumping from `V7`'s **`2/24` (`0.01x`)** to **`24/24` (`9.28x` wall-clock speedup, `8.20x` fewer instructions, `7.15x` fewer allocated bytes)**, `V9` finishes every benchmark without timeout.
  2. **Row-Record & Index Leaders (`B1`, `B3`, `B4`, `B5_q5`, `B7`, `B9`, `B10`, `B11`):**
     - `B1_list (500k)`: **`151.93 ms`** (`35.559x` vs `V1`, `46.5M` instrs / `43.1 MB`) — fastest of all 9 variants (`3.43x` faster than `V3` `521.87 ms`), storing records directly in a flat `'r vector` without per-column unpacking.
     - `B1_csv (500k)`: **`5402.48 ms`** (`1510.8M` instrs), tied with `V6` (`5438.56 ms`).
     - `B2 (500k)`: **`58.93 ms`** (`59.239x` vs `V1`, `15.5M` instrs / `14.5 MB`).
     - `B3 (100k)`: **`62.93 ms`** (`1.206x` vs `V1`, `8.7M` instrs / `11.0 MB`) — fastest overall; in `B3_ablation`, `V9 / LazyMemo` takes **`34.22 ms`** at `K=1` (`9.30M` instrs) and **`56.01 ms`** at `K=10k` (`10.98M` instrs).
     - `B4 (100k)`: **`19.06 ms`** (`5.9M` instrs / `11.1 MB`, matching `V4` `17.01 ms`).
     - `B5_q5 (scale 20)`: **`17.67 ms`** (`24.449x` vs `V1`, `5.0M` instrs).
     - `B7 (50k)` / `B8 (100k)`: `206.72 ms` (`V9Wcoj`) / `416.33 ms` ($O(N)$ sliding `rollingMean`/`rollingStd`).
     - `B9 (100k asofJoin)`: **`321.93 ms`** (`4.288x` vs `V1`, `68.0M` instrs / `52.9 MB`) — fastest overall.
     - `B10 (50k IVM)`: **`380.18 ms`** (`132.3M` instrs / `222.0 MB`) — fastest overall (`V4` `569.74 ms`, `V8` `1750.33 ms`).
     - `B11 (50k OLTP)`: **`51.28 ms`** (`1.311x` vs `V1`, `9.8M` instrs / `11.2 MB`) — fastest overall.
     - `UC12b` & `heap16_stress`: `10 / 100,500` (`uc12b_pushdown`), `19,874 / 100,500` (`uc12b_hybrid`), and `scale100k_sqlite_v9` passes (`9.499s`, `fetched=20`, `2.9 MB` live); `32/32` canonical tables and `25/25` oracle checks pass.
  3. **In-Memory Analytical Trade-off vs `V8`:** On bulk in-memory analytical scans (`B5_2way 100k`: `200.50 ms` vs `V8` `43.37 ms`; `B6_low`: `74.67 ms` vs `V8` `17.15 ms`; `B8`: `416.33 ms` vs `V8` `127.89 ms`), row-oriented boxed records still trail `V8`'s unboxed columnar vectors (`3x`–`4.6x`), while `V9`'s `V9Rel.equijoinOn`/`groupBy`/`fromList` still require explicit output `spec` values.
- Decision: `V9` proves `--experimental-records` can achieve `24/24` completeness and `9.28x` throughput when backed by a hybrid flat-vector/HAMT/WCOJ/DBSP runtime, isolating the remaining decision to ergonomics, signature expressiveness, and compiler maintenance cost.
- Impact: Enables an evidence-backed `V8` vs `V9` vs `V6` comparison for `M13`.

- ID: F-M12-3
- Date: 2026-12-11
- Variant: Cross-Variant Trade-Off Synthesis (`V8` vs `V9` vs `V6`)
- Hypothesis: Comparing static safety (`UC9`), interactive/script ergonomics (`UC11`, `ergonomics_loc.csv`), throughput (`B1`–`B12`), and compiler maintenance surface determines whether `--experimental-records` (`V9`) or `--experimental-relations` (`V6`) justifies compiler complexity over pure SML '97 (`V8`).
- Empirical Evidence:
  1. **Ergonomics & REPL Keystrokes (`ergonomics_loc.csv`, `uc11_metrics.json`):** `V8` requires **`1,098` UC code LOC / `10,943` tokens** and **`927` compact REPL keystrokes** (`UC11`), versus **`V9`'s `1,641` UC code LOC / `16,708` tokens / `356` boilerplate hits** and **`2,977` compact REPL keystrokes** (`3.21x` more keystrokes than `V8`, nearly identical to `V1`'s `2,957` and `V7`'s `2,977`). Even with `#lab`, `++`, `\`, and `_ordHash`, `V9` requires per-operator `V9Rel.makeSpec` / `V9Rel.Col.*` / explicit output `spec` wiring and top-level `order type` declarations for ADTs (`CivilDate.t`, `Rational.t`, `Term.t`), whereas `V8` infers CSV/SQLite schemas and outputs directly from typed `'a Col.t` witnesses.
  2. **Static Safety vs Type-System Expressiveness (`uc09_matrix.md`):** `V9` catches **`9/10`** `UC9` errors statically (`C1`–`C8`, `C10`, plus `C9` at runtime), `V6` catches **`10/10`**, and `V8` catches **`2/10`** at compile time (`C3`, `C8`) + **`5/10`** as runtime exceptions + **`3/10`** silently (`C5` duplicate col in `extend`, `C6` duplicate col in `crossJoin`, `C9` FD key-drop). However, `--experimental-records` still cannot express `KPolyRec` (`_ordHash`) constraints cleanly inside SML signatures/functors, and loading `lib/opentype` under `--experimental-records` hits a `COpGetSet` ICE (`uc11_metrics.json`, `opentype.sml:4:11`).
  3. **Compiler Maintenance Footprint (`ergonomics_loc.csv`):** `V8` touches **`0` compiler files (`0` LOC delta)**, whereas `V9` relies on **`30` compiler files (`358` LOC delta)** and `V6` relies on **`34` compiler files (`750` LOC delta)** without SQL pushdown, WCOJ, IVM, or HAMT OLTP (`17/24` completed, `2.92x` geomean).
- Decision: Recommend **`V8`** (pure SML '97 hybrid) as the primary `lib/relation` foundation for `M13` — achieving `24/24` completion, `4.38x` geomean speedup, fastest columnar analytics (`B5_2way`, `B6`, `B8`), `10/100k` SQL pushdown, `0` compiler risk, and `927`-keystroke REPL ergonomics — with optional follow-up micro-optimizations on `V8.lookup`/`rangeLookup`/`asofJoin` and a typed record wrapper (`V8.Record`) for users wanting static row safety; `V9` stands as a viable opt-in typed wrapper only if `--experimental-records` stabilizes its `COpGetSet` ICE and signature polymorphism.
- Impact: Directly feeds the `M13` final evaluation and decision document (`docs/plans/lib/relation-evaluation.md`).

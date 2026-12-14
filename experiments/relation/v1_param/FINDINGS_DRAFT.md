# V1 (M2) Draft Discovery Ledger Entries

Draft entries for `experiments/relation/FINDINGS.md` (held separately here per M2 ownership boundaries).

---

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

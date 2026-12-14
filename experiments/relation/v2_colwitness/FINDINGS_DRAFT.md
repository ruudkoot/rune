# M3 (`V2`) Discovery Ledger Draft

Append-ready entries for `experiments/relation/FINDINGS.md` following the uniform template (`ID`, `Date`, `Variant`, `Hypothesis`, `Empirical Evidence`, `Decision`, `Impact`).

---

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

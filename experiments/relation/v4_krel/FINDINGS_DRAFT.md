# M5 Discovery Ledger Draft (`V4` -- `experiments/relation/v4_krel/`)

Entries prepared for append-only integration into `experiments/relation/FINDINGS.md`:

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

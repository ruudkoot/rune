# Pillar 2 Roadmap: CP-SAT Core -- Lazy Clause Generation, Integer Trails, Presolve, LP Cuts & Symmetries (`lib/math/cpsat`, `lib/math/cpsat/io` & `lib/compat/ortools/sat`)

Sub-roadmap of [../or-tools.md](../or-tools.md) (`P2`). Creates Rune's pure-SML
Lazy-Clause-Generation (LCG) hybrid CP-SAT solver library **`lib/math/cpsat`**
and its I/O + Protobuf wire sub-library **`lib/math/cpsat/io`**, delivering
the complete core architecture of Google OR-Tools v10.0 **`ortools/sat`**
(model builder, validator, exact `IntInf` integer trail & bound-literal
explanations, CDCL SAT integration over `lib/logic/sat`, presolve &
`solution_crush` postsolve, probing/shaving, LP relaxation & cutting-plane
separation over `OptLp`, graph-automorphism symmetry breaking via
`GraphIso.canonicalNauty`, and `CpModelProto` / `CpSolverResponse` wire
codecs), paired with the core slice of **`lib/compat/ortools/sat`**.

Depends on: **Pillar 0** (`lib/logic/sat`, `FdDomain`, `AffineRelation`,
`GraphIso`) and **Pillar 1** (`OptLp.solveWarmStart` for incremental LP
relaxation cuts).

---

## OR-Tools v10.0 Module Coverage Ledger (`ortools/sat` Part 1)

| OR-Tools Module (`ortools/sat/`) | v10.0 Algorithmic Scope | Layer 1 Modules (`lib/math/cpsat` + `cpsat/io`) | `lib/compat/ortools/sat` | Primary Oracles |
|---|---|---|---|---|
| `cp_model.proto`, `cp_model.h`, `cp_model_utils.h`, `cp_model_checker.h` | Immutable CP model (`IntegerVariable`, `LinearExpression`, `Constraint` w/ `enforcement_literal`, `CpObjective`, `FloatObjective`, `DecisionStrategy`, `SolutionHint`, `Assumptions`), model validator, exact independent solution checker | `CpSatError`, `CpSatLimits`, `CpModel`, `CpModelChecker` | `OrToolsCpModel` | Python `ortools` `CpModel`, `CpModelChecker` |
| `integer.h`, `integer_base.h`, `integer_expr.h`, `integer_resolution.h`, `enforcement.h`, `linear_propagation.h`, `exact_bound_propagator.h`, `diophantine.h` | Lazy Clause Generation (LCG): integer trail with lazy order-encoding literals `[x >= v]` / `[x <= v]` / `[x = v]`, exact conflict explanations fed into CDCL 1-UIP learning, half-reification enforcement, exact `IntInf` linear propagation, `int_prod`, `int_div`, `int_mod`, `lin_max`, `bool_or`/`bool_and`/`at_most_one`/`exactly_one`/`bool_xor`, Diophantine GCD/HNF checks | `CpTrail`, `CpLinear`, `CpArith`, `CpEngine` | `OrToolsCpSolver` | Python `ortools` CP-SAT, `Z3` QF_LIA/QF_NIA, `CpModelChecker` |
| `presolve/*` (`cp_model_presolve`, `cp_model_expand`, `cp_model_postsolve`, `solution_crush`, `var_domination`, `cp_model_symmetries`, `probing`, `shaving_search`) | Domain tightening, affine substitution via `AffineRelation`, fixed/unused/dominated variable elimination, constraint expansion, probing & bound shaving, `solution_crush` postsolve reconstruction, model symmetry detection via `GraphIso.canonicalNauty` & orbitope lex-leader breaking | `CpPresolve`, `CpSymmetry` | `OrToolsCpSolver` | Python `ortools` CP-SAT (presolve on vs off parity), `Z3` |
| `linear_relaxation.h`, `linear_programming_constraint.h`, `linear_constraint_manager.h`, `cuts.h`, `flow_path_cuts.h`, `zero_half_cuts.h` | Tight LP relaxation over `OptLp` (dual simplex warm-start), reduced-cost variable fixing with exact dual-ray clause explanations, **GMI**, **MIR**, **Chvatal-Gomory**, **Zero-Half**, **Knapsack Cover**, and **Flow-Path** cutting planes | `CpLpRelax`, `CpCuts` | `OrToolsCpSolver` | Python `ortools` CP-SAT, `SciPy` HiGHS MILP, LP dual-bound self-check |
| `cp_model.proto` / `sat_parameters.proto` wire codecs | Binary Protobuf serialization/deserialization of `CpModelProto`, `CpSolverResponse`, `SatParameters` | `CpSatProto`, `CpSatIo` (`lib/math/cpsat/io`) | `OrToolsCpProto` | Python `ortools` binary `.pb` round-trip & cross-solve |

---

## Acyclic `library.build` Blueprint

```text
lib/math/cpsat/library.build (NEW, ZERO lib/io, ZERO lib/compress, ZERO compat/*):
  requires collections random rational logic/sat fd graph math/opt pretty pretty/repl end
  exports (signature CPSAT_ERROR, structure CpSatError,
           signature CPSAT_LIMITS, structure CpSatLimits,
           signature CP_MODEL, structure CpModel,
           signature CP_MODEL_CHECKER, structure CpModelChecker,
           signature CP_PRESOLVE, structure CpPresolve,
           signature CP_SOLVER, structure CpSolver,
           (* Pillar 3 adds: BOP, FLATZINC *)
           signature CPSAT_PRETTY, structure CpSatPretty,
           signature CPSAT_REPL, structure CpSatRepl)

lib/math/cpsat/io/library.build (NEW, I/O & Protobuf boundary):
  requires collections io compress protobuf math/cpsat end
  exports (signature CPSAT_PROTO, structure CpSatProto,
           signature CPSAT_IO, structure CpSatIo)

lib/compat/ortools/sat/library.build (NEW, strictly vendor-isolated):
  requires collections random fd math/cpsat math/cpsat/io end
  exports (signature ORTOOLS_CP_MODEL, structure OrToolsCpModel,
           signature ORTOOLS_CP_SOLVER, structure OrToolsCpSolver,
           signature ORTOOLS_CP_PROTO, structure OrToolsCpProto)
```

---

## SML '97 Design Principles & Conventions

1. **Canonical `<Lib>Error` & `<Lib>Limits` (`D5`):**
   - `CpSatError.Error` (`InvalidConfig`, `InvalidModel`, `InvalidVar`,
     `InvalidDomain`, `InvalidConstraint`, `CodecError`, `LimitExceeded`),
     `Area: Numerical computing and statistics`.
   - `CpSatLimits.t` (`maxVars`, `maxConstraints`, `maxBoolLiterals`,
     `maxDomainIntervals`, `maxConflicts`, `maxBranches`, `maxLpSolves`,
     `maxPresolvePasses`, `maxBytes : IntInf.int`) with `default`, `strict`,
     `unlimited`, and `validate`.
   - Solver termination statuses (`Optimal`, `Feasible`, `Infeasible`,
     `ModelInvalid`, `Unknown`) are algebraic constructors in `CpSolver.response`,
     never exceptions.
2. **100% Immutable `CpModel.t` over Arbitrary-Precision `IntInf.int`:**
   - Every variable, Boolean literal (supporting negated literals seamlessly),
     `LinearExpr`, interval handle, and constraint constructor returns a new
     immutable `CpModel.t` with zero mutable `ref` state.
   - All integer bounds, coefficients, offsets, and domains (`FdDomain.t`) use
     exact `IntInf.int`, eliminating OR-Tools' `kint64max / 4` overflow crashes
     in native Rune models; `OrToolsCpModel` and `CpSatProto` validate signed
     64-bit bounds explicitly at the OR-Tools compat/wire boundary.
3. **True Lazy Clause Generation (Not Classic Backtracking):**
   - Rather than re-implementing `FdSolver`, `CpEngine` runs a genuine LCG
     architecture: integer lower/upper bounds `[x >= v]` and `[x <= v]` are
     created lazily as SAT literals inside `SatCore`'s trail, every integer
     propagator supplies an **exact clausal explanation** for every bound
     tightening or conflict, and 1-UIP conflict analysis learns hybrid
     Boolean+integer nogoods automatically!
4. **Pure LP-Cut Explanation & Reduced-Cost Fixing:**
   - When `CpLpRelax` solves a node's LP relaxation via `OptLp.solveWarmStart`,
     infeasible dual Farkas rays and reduced-cost objective bounds are converted
     into **exact integer-safe** (rounding-proof, `IntInf`-verified) conflict
     and bound-tightening clauses so floating-point LP noise can NEVER cause an
     unsound prune!

---

## Algorithmic Specifications by Subsystem

### 1. Immutable `CpModel` & Independent `CpModelChecker`
- **Model Vocabulary (Core in P2; Globals added in P3):**
  - Variables: integer variables with arbitrary `FdDomain.t` (including multi-
    interval holes), Boolean variables (`0..1`), constant expressions, affine
    linear expressions `sum c_i x_i + offset`, negative literal references.
  - Core constraints: `BoolOr`, `BoolAnd`, `AtMostOne`, `ExactlyOne`,
    `BoolXor`, `Linear` (`sum a_i x_i in D`), `IntProd` (`t = prod exprs`),
    `IntDiv` (`t = trunc(a / b)`), `IntMod` (`t = rem(a, b)`), `LinMax`
    (`t = max_i expr_i`), all supporting optional `enforcementLiterals`
    (half-reification: `and_j l_j => constraint`).
  - Objectives: exact `IntInf.int` `CpObjective` (with `offset`, `scalingFactor`,
    optional target domain) and `FloatObjective` (automatically scaled to exact
    integer coefficients with exact gap reporting).
  - Search metadata: `DecisionStrategy` (all 5 variable selection rules + all 6
    domain reduction rules), `SolutionHint`, and `Assumptions` (for UNSAT core
    extraction).
- **`CpModelChecker`:** Standalone 100% independent verifier checking model
  structural validity and validating every candidate solution against the
  **original unpresolved** `CpModel.t` (catching any presolve/postsolve or
  propagator soundness bug immediately!).

### 2. Lazy Clause Generation Engine (`CpTrail`, `CpLinear`, `CpArith`, `CpEngine`)
- **Lazy Integer Bound Literals:** Maps `(var, lb)` / `(var, ub)` / `(var, eq)`
  to SAT literals on demand, maintaining monotone chain implications
  `[x >= v] => [x >= v']` for $v > v'$ and `[x = v] <=> [x >= v] /\ [x <= v]`.
- **Linear Propagator (`CpLinear`):**
  - Tracks incremental `minActivity`/`maxActivity` of `sum a_i x_i`, performs
    exact `IntInf` bounds propagation and hole propagation for small domains,
    explains every bound tightening with relaxed minimal reasons (minimizing
    clause width by raising bounds only as tightly as needed!), and applies
    GCD divisibility checks (`diophantine`).
- **Arithmetic Propagators (`CpArith`):**
  - Exact bounds/domain propagators with clausal explanations for `IntProd`
    (4-quadrant sign splitting), truncated `IntDiv` & `IntMod` (matching
    OR-Tools C++/SML `IntInf.quotRem` semantics!), and `LinMax` (plus
    linearization cuts).
- **Search & Conflict Learning:**
  - Integrates `SatCore`'s 2-watched literals, 1-UIP conflict resolution over
    lazy propagator reasons, EVSIDS/VSIDS activity, Luby/Glucose restarts,
    phase saving, solution hinting, and fixed/automatic search branching
    (`DecisionStrategy`, pseudo-cost / impact-based branching).

### 3. Presolve, Probing, Symmetry Breaking & `SolutionCrush` (`CpPresolve`, `CpSymmetry`)
- **Presolve Pipeline:**
  - Fixed-variable propagation & substitution; singleton/doubleton linear
    constraint reduction; exact affine variable substitution via
    `AffineRelation`; Boolean equivalence & implication graph (2-SAT SCC
    collapsing); variable domination (`var_domination`); duplicate/redundant
    constraint removal; objective domain tightening; and constraint expansion
    for non-native combinations.
  - **Exact Postsolve (`solution_crush`):** Records an explicit reversible stack
    of postsolve rules (affine recovery, eliminated variable reconstruction,
    fixed values) so every presolved feasible solution lifts cleanly to a
    verified original-model assignment.
- **Probing & Shaving:** Speculatively propagates Boolean literals and extreme
  integer bounds at root to learn unit clauses, binary implications, and
  tighter domains.
- **Symmetry Detection (`CpSymmetry`):** Builds the colored constraint-variable
  incidence graph, invokes `GraphIso.canonicalNauty` (zero duplicate symmetry
  finder!) to extract automorphism generators, detects orbitope matrices
  (column-interchangeable 0-1 matrices), and posts symmetry-breaking
  lex-leader constraints & dynamic symmetry handling.

### 4. LP Relaxation & Cutting-Plane Manager (`CpLpRelax`, `CpCuts`)
- Constructs a tight sparse linear relaxation of the integer model (including
  booleanization of small-domain variables and McCormick envelopes for bounded
  `IntProd`) and solves incrementally via `OptLp.solveWarmStart`.
- **Exact Sound Bound Lifting:** Converts dual optimal multipliers and Farkas
  rays into exact rational/integer scaled inequalities (`IntInf`-verified via
  `Rational` / exact interval arithmetic) before asserting objective lower
  bounds or reduced-cost variable fixings into `CpTrail`!
- **Cutting-Plane Separators (`CpCuts`):**
  - Gomory Mixed-Integer (GMI) cuts from simplex tableau rows,
  - Mixed-Integer Rounding (MIR) & Chvatal-Gomory (CG) cuts,
  - Knapsack cover cuts (lifted minimal covers),
  - Zero-half (`{0, 1/2}`) cuts, and
  - Flow-path cuts (`flow_path_cuts`) with cut-pool aging and efficacy scoring.

### 5. Official `CpModelProto` / `CpSolverResponse` Wire Codecs (`lib/math/cpsat/io`)
- Exact bounded `ProtoWire` encoder/decoder matching
  `/home/ruud/or-tools/ortools/sat/cp_model.proto` field numbers and wire types
  (including negative literal indices `-i - 1`, flattened `domain` arrays,
  all `ConstraintProto` `oneof` variants, `CpObjectiveProto`,
  `FloatObjectiveProto`, `DecisionStrategyProto`, `PartialVariableAssignment`,
  `assumptions`, and `CpSolverResponse` status/solution/bounds/cores), plus
  `.pb` / `.pb.gz` atomic file readers/writers enforcing `CpSatLimits.t`.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`ortoolsconf --only p2 --oracle-check`):**
  - **Tier 1 (Python `ortools` CP-SAT):** Lossless `CpModelProto` binary wire
    round-trip (`CpSatProto.encodeModel` -> Python `ortools` `CpSolver.Solve`
    and Python `model.Proto().SerializeToString()` -> `CpSatProto.decodeModel`
    -> Rune `CpSolver.solve`) across 200+ linear, arithmetic (`int_prod`,
    `int_div`, `int_mod`, `lin_max`), half-reified, multi-interval domain,
    symmetrical graph-coloring/n-queens/pigeonhole, and MIP-style integer
    programs — proving exact equality of `OPTIMAL` objective values and
    `INFEASIBLE` verdicts!
  - **Tier 2 (`Z3` & `SciPy` HiGHS):** Independent cross-check on integer
    linear/nonlinear arithmetic and pure IP optima.
  - **Tier 3 (`CpModelChecker` & Presolve Differential):** Every solved model
    passes `CpModelChecker` on the original unpresolved model, and differential
    tests assert `solve (presolve = true) == solve (presolve = false)`!
- **16 MiB Fixed-Heap Bombs:** Pigeonhole $PHP_{15}^{16}$ capped cleanly by
  `CpSatLimits.strict.maxConflicts`, huge-domain `IntProd` without overflow,
  oversized `CpModelProto` byte/variable payloads rejected pre-allocation by
  `CpSatLimits.strict`, and malformed negative/out-of-range proto indices
  raising `CpSatError.Error` cleanly without OOM.

---

## Milestone DAG (`P2.M0`-`P2.M7`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P2.M0** | Draft and verify verbatim `*_sig.sml` headers for `lib/math/cpsat` (core), `lib/math/cpsat/io`, and `lib/compat/ortools/sat` (core) with `rune --typecheck-only` & `runedoc --lint` | `P0.M7` |
| **P2.M1** | Implement `CpSatError`, `CpSatLimits`, immutable `CpModel`, model validator, and independent `CpModelChecker` | `P2.M0` |
| **P2.M2** | Implement LCG engine (`CpTrail` lazy order-encoding literals + explanations over `SatCore`, `CpLinear`, `CpArith` `int_prod`/`int_div`/`int_mod`/`lin_max`, Boolean constraints, half-reification, `DecisionStrategy`, `SolutionHint`) | `P2.M1` |
| **P2.M3** | Implement `CpPresolve` (domain tightening, `AffineRelation`, 2-SAT collapsing, `var_domination`, probing/shaving, `solution_crush` postsolve) and `CpSymmetry` (`GraphIso.canonicalNauty` automorphisms + orbitopes) | `P2.M2` |
| **P2.M4** | Implement `CpLpRelax` (warm-start `OptLp`, exact-safe reduced-cost fixing & Farkas explanations) and `CpCuts` (GMI, MIR, CG, cover, zero-half, flow-path cuts) | `P1.M1`, `P2.M3` |
| **P2.M5** | Implement `CpSatProto` / `CpSatIo` (`CpModelProto`, `CpSolverResponse`, `SatParameters` over `ProtoWire` + `.pb`/`.gz` I/O), `CpSatPretty`, `CpSatRepl`, and core `lib/compat/ortools/sat` | `P2.M4` |
| **P2.M6** | Add Pillar 2 `CpModelProto` cross-solve & presolve-differential suites to `ortoolsconf --only p2`, QuickCheck `props.sml`, and 16 MiB bomb proofs | `P2.M5` |
| **P2.M7** | Pillar 2 sign-off: `make docs`, `make check-docs`, `bin/rune-test run --level milestone --changed` (under `systemd-run` `-j 4`), and `ortoolsconf --only p2 --oracle-check` | `P2.M6` |

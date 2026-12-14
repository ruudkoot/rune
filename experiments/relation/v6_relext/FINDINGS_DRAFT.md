# V6 Findings Draft: Opt-In Compiler Extension A (`--experimental-relations`)

> Draft findings for Milestone `M7` (`V6`). Do not merge directly into `experiments/relation/FINDINGS.md` without integrating with `V1`–`V5` and `V7` (`M8`).

## 1. Scope & Architecture

`V6` implements an opt-in relational extension gated behind `--experimental-relations`, compiling directly to a pure-Basis runtime backend (`RelRt` in `experiments/relation/v6_relext/rel_rt.sml`, 1,243 lines) with **zero new VM opcodes** (`src/isa/`, `runtime/`, `src/opt/` untouched) and **100% invariant default SML '97 behaviour** when `--experimental-relations` is off.

### Key Compiler Components
- **Lexical/Syntactic Gating:** Contextual keywords (`relation`, `select`, `project`, `extend`, `rename`, `product`, `naturalJoin`, `equijoin`, `thetaJoin`, `leftJoin`, `rightJoin`, `fullJoin`, `semijoin`, `antijoin`, `divide`, `groupby`, `union`, `difference`, `intersect`, `order type`) gated under `!Parser.experimentalRelations` (`CompilerState.cellRoot`) in `lib/compiler/frontend/` and explicit `experimentalRelations : bool` in `lib/compiler/syntax/` (incremental LSP parsing).
  - **Parser subtlety fixed during testing:** Binary set keywords (`union`/`difference`/`intersect`) inside `parseInfExp` must require an `Atom _` directly preceding them on the operator-precedence accumulator (`case acc of Atom _ :: _ => ...`), otherwise SML expressions like `x :: intersect (xs, ys)` inside existing libraries (`lib/unicode/security.sml`) get misparsed as an adjacent infix operator after `::`.
- **Static Functional Dependencies (`FdSet`):** Self-contained pure-SML `FdSet` module (`lib/compiler/elab/fdset.sml`, 468 lines) wired in `lib/compiler/util.build` right after `util/ident.sml`, implementing Darwen's relational FD propagation (`normalize`, `closure`, `impliesAll`, `equivalent`, `candidateKeys`, `minimalCover`, `project`, `extend`, `rename`, `join`, `equijoin`, `outerJoin`, `union`, `intersect`, `difference`).
- **Types, Unification, SigMatch & AstLint:**
  - Added `Types.TRelation {fields, fds}` and `SourceTy.Relation {fields, fds}`.
  - Compile-time checks reject non-record row types (`int relation`), duplicate or unknown attributes, unaggregated non-key columns in `groupby`, projections that drop all candidate keys unless a surviving FD implies a candidate key or an explicit valid `key (...)` is supplied, and non-comparable candidate-key attributes (functions, `ref`/`array`/`exn`, unresolved rigid/poly tyvars, abstract types without `order type`).
  - Non-comparable payloads (e.g., `int -> int` closures in non-key attributes) are permitted and preserved across `select`, `project`, `extend`, `rename`, `equijoin`, and `leftJoin`. `checkRelKeyAttrs` validates candidate-key membership (`FdSet.candidateKeys`) rather than all FD LHS sets so `extend r {res = f 5}` (which derives `f -> res` while retaining `key (id)`) preserves non-comparable `f` as a payload column while still rejecting `project r {f, res}`.
  - `SigMatch` and `AstLint.asGeneral` enforce one-way FD entailment (`FdSet.impliesAll (actual, spec)`) across functor arguments and structure signature ascriptions.
- **Dictionary Synthesis & Lowering (`Translate`):**
  - `Translate` synthesizes `{compare, hash}` dictionaries for candidate keys and row equality without any VM primitives, using IEEE `totalOrder` for `real` (`RelRt.realDict`: `-0.0 = +0.0`, canonical `NaN`), structural constructors/records/tuples/lists/vectors/options/nested relations (`RelRt.relDict`), recursive `LetRec` dictionaries for recursive datatypes (switching on both operands' `ConTag`s to satisfy `LowLint`'s tag-before-`Decon` safety rule, and `Let`-sharing tuple component dictionaries to preserve `LambdaLint`'s single-binder invariant), and `order type T = cmp [and hash]` overrides for abstract types.
  - `select` extracts `ConstEq` (binder-free constant expressions) and `AttrEq` (`col1 = col2`) hints for `RelRt.selectIndexed`, caching per-column hash buckets lazily.
- **Persistence & Tooling:**
  - `UnitBasis` (`version = 26`) serializes, fingerprints, realizes, interns, and compares `TRelation` types and `Elaborate.orderTypes`; verified via `make check-codecs` and `bin/rune-test run fp-oracle`.
  - `UnitCache` (`settings`), `LibraryIndex` (`factsKey`), `Options`, `Main`, `Serve`, `Repl` (`--experimental-relations` preloading `rel_rt.sml`), `Deps`, `Doc*`, and `tests/runner/cacheflags.sml` updated cleanly; all new persistent cells/tables registered with `CompilerState.*Root`.

## 2. Strengths Observed (`V6`)

1. **Zero-Boilerplate Relation Syntax & Implicit Column Scope:** Operators like `select emps (dept = 10 andalso bonus = dept)`, `extend`, `thetaJoin`, and `groupby` bring column bindings directly into SML expression scope with full type inference, exhaustiveness, and `AstLint` binder verification (`--lint=2` across `-O0` and `-O2`).
2. **Static Darwen FD & Key Safety:** Dropping primary keys succeeds automatically when another FD guarantees a candidate key (e.g., `fd (name -> id)` preserves `{name}` on `project emps {name, dept}`), while unsound key-dropping projections fail at compile time rather than failing dynamically or producing bag semantics.
3. **Composable Dictionary Synthesis + `order type` Escape Hatch:** Records, recursive algebraic datatypes, nested relations, `real` (IEEE `totalOrder`), and sealed abstract types (`order type AbsTag.t = AbsTag.cmp and AbsTag.hash`) work directly as relation keys without user-written dictionary wiring.
4. **Module-System Compatibility:** Relation schemas (`TRelation`) cross functor boundaries and signature ascriptions transparently with FD-entailment subtyping (`structure Checked : EMP_SIG = EmpImpl`).

## 3. Friction Points & Limitations

1. **Contextual Set Keywords in Standard SML Code:** Making `union`/`difference`/`intersect` contextual infix operators creates subtle interactions if user code places one after an expression atom as a curried argument (e.g., `foldl union empty`). Prefixing with `op` avoids ambiguity, and requiring an immediately preceding `Atom` protects `:: union ...` patterns, though full disambiguation against ordinary identifiers would require type-directed overloading or distinct symbols (`\union` / `union`).
2. **Preloaded Runtime Dependency (`RelRt`):** `Translate` lowers relation syntax to calls into `structure RelRt`, so batch compiles under `--experimental-relations` must include `experiments/relation/v6_relext/rel_rt.sml` (whereas `rune-repl --experimental-relations` auto-preloads it). Promoting `RelRt` into `lib/` or a dedicated basis module would remove the explicit `.sml` input argument if `V6` leaves experimental status.
3. **Compile-Time Error Coverage & Type Abbreviations:** Because `TRelation` stores normalized FD lists inside the type itself, `Types.toString` and `SigMatch` messages print canonical `fd (...)` forms (e.g. `key (id)` normalizes to `fd (id -> ...)`). Matching exact source `key (...)` sugar in diagnostics requires storing optional provenance hints alongside canonical `fds`.

## 4. Verification Summary

- `experiments/relation/v6_relext/v6_tests.sml`: **48/48 checks passed** under `--experimental-relations --lint=2` at both `-O0` and `-O2`, including `V6Parity` <-> `ParityHarness.assertParity`, empty-attribute (`{}`) projections/division, and `select` short-circuit evaluation.
- `bin/rune-repl --experimental-relations`: verified interactive relation literals, `select` FD narrowing (`-> id; id -> name`), and pretty-printed relation types.
- `tests/lang/exp.relations_{core,types}.sml` & `tests/errors/err.rel_*.sml`: verified against `docs/language.md` (`make check-docs`), compiler state audit (`make test-compiler-state`: 400 roots), codecs (`make check-codecs`, `fp-oracle`), cache flags (`flag-all`), `test-repl`, `test-serve`, and `test-compiler-api`.

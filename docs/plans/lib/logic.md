# Roadmap: Logic, Universal Algebra, Term Rewriting, Unification Theory & Buchberger Groebner Bases (`lib/logic`)

XML Part 1 ([xml.md](xml.md), `c721e789cb`), XML Part 2
([xml-part2.md](xml-part2.md), `0b21e11455`), SVG / CSS / 2D Geometry / Color /
Compression ([svg.md](svg.md), `68a43e2e9b`), Raster Images / ICC / Exif /
PNG-3 / JPEG ([image.md](image.md), `975bd07569`), TIFF 6.0 / OpenType /
PDF 1.7 & 2.0 ([pdf.md](pdf.md), `5b57373796`), 3D Geometry / Numerical
Math & Statistics / Font Shaping & LaTeX Math / 2D & 3D Vector Graphics /
Mathematical & Statistical Plotting ([plot.md](plot.md), `3bbec81121`),
Human, Astronomical & Financial Calendars, Time Zones, Recurrences & Economic
Time Series ([calendar.md](calendar.md), `8ece67a7bc`), and Quantitative
Finance, Derivatives Pricing, Risk & XVA ([finance.md](finance.md),
`c7874403e8`) established Rune's standards-compliant data-format, numerical,
graphics, plotting, calendar, and financial engineering foundations. Building
cleanly on Rune's sealed text, pretty-printing, randomness, and hashing
foundations -- and keeping `lib/unicode`, `lib/pretty`, `lib/random`,
`lib/digest`, `lib/math`, `lib/calendar`, `lib/plot`, `lib/finance`, the
compiler build plans (`rune.plan`, `runedoc.plan`, `runeopt.plan`,
`runeisa.plan`), and [libhosts.sml](../../../tests/runner/libhosts.sml)
completely untouched -- this roadmap specifies **a strictly acyclic,
zero-graphics, Rune-only pure-SML '97 computational logic, universal algebra,
term rewriting, unification theory, automated theorem proving, and Groebner
basis library (`lib/logic`, `Area: Logic`)**, with zero C FFI (`no _prim`),
compiled, tested, and executed exclusively by Rune (`bin/rune` on `bin/runevm`,
following `D9` of [plot.md](plot.md) and [calendar.md](calendar.md), `D11` of
[finance.md](finance.md), and `D42` of [haskell98.md](../language/haskell98.md)):

- **Layered Many-Sorted First-Order & Simply-Typed Higher-Order Terms (`Signature`, `Term`, `HoTerm`):**
  Statically separates binder-free many-sorted first-order signatures and terms
  (`Signature.t`, `Term.t`, carrying optional algebraic theory properties
  `Commutative`, `Associative`, `Identity`, `Idempotent` and general mixfix
  syntax specs) from simply-typed locally nameless higher-order signatures and
  terms (`HoTerm.ho_sig`, `HoTerm.t`, Church simple types `Base sort | Arrow`,
  de Bruijn bound indices, named free/metavariables, beta-eta normalization),
  connected by lossless `fromFoTerm` embedding and binder-free `toFoTerm`
  projection.
- **General Mixfix Parsing & Parenthesis-Minimal `Pretty.doc` Printing (`Mixfix`):**
  Full Danielsson-Norell / Agda-style mixfix operator patterns (`if _ then _
  else _`, `_ [ _ ]`, `| _ |`, `[a] _`, prefix, postfix, infix-left/right/non-assoc,
  functional call, higher-order curried juxtaposition, and typed binders)
  compiled into precedence/associativity layers with Earley chart
  disambiguation, explicit ambiguity diagnostics, ASCII + Unicode token aliases
  (`lib/unicode`), and parenthesis-minimal `Pretty.doc` layout (`lib/pretty`).
- **Universal Algebra & Checkable Equational Foundations (`UniversalAlgebra`):**
  Finite many-sorted $\Sigma$-algebras, homomorphic evaluation, universal
  equation checking and bounded finite countermodel search, explainable ground
  congruence closure (`ccExplain` + `verifyCcProof`), and explicit Birkhoff
  (1935) equational deduction proof trees (`verifyBirkhoffProof`).
- **Reduction Orders & General E-Unification + Higher-Order Pattern Unification (`TermOrder`, `Unify`):**
  `LPO`, weight-admissibility-checked `KBO`, and `MPO`; syntactic unification
  (Martelli-Montanari with strict occurs & sort checks), syntactic matching,
  Plotkin anti-unification (`lgg`); finitary **C**, **AC**, and **AC1**
  unification (Contejean-Devie minimal homogeneous linear Diophantine basis +
  Stickel/Fages); unitary **Boolean Ring** unification (Buettner-Simonis /
  Martin-Nipkow SVE & Loewenheim MGU on Zhegalkin ANF); **Baader-Schulz (1996)
  combination** mixing theory symbols with arbitrary uninterpreted symbols
  under strict DoS budgets; **E-matching**; and **Miller $L_\lambda$ / Nipkow
  (1993) higher-order pattern unification** with explicit residual flex-flex
  constraints outside $L_\lambda$.
- **Term Rewriting & Four Equational Completion Engines (`Rewrite`, `Completion`):**
  Innermost/outermost TRS normalization emitting verifiable rewrite chains
  $s \to^* t$, critical pairs, Newman local-confluence checking, AC-rewriting,
  and four completion procedures: (1) **Classic Knuth-Bendix** (exposing
  individual abstract KB steps `Deduce/Orient/Delete/Simplify/Compose/Collapse`),
  (2) **Huet's (1981) fair inter-reducing completion**, (3) **Ordered /
  Unfailing Completion** (Bachmair-Dershowitz-Plaisted, handling unorientable
  equations like commutativity $x \cdot y = y \cdot x$), and (4)
  **Peterson-Stickel AC-Completion** built atop our AC unifier.
- **Efficient Logic Representations, Solvers & Bidirectional Signature Bridges (`Sat`, `Fol`, `Modal`, `Groebner`):**
  - **Propositional (`Sat`):** Tseitin & standard CNF (`Term <-> Cnf`), DIMACS
    codec, **classic DPLL** (with explicit refutation tree), **production
    CDCL** (2-watched literals, 1-UIP conflict learning, VSIDS, Luby restarts,
    checkable **RUP** UNSAT proofs), and canonical hash-consed **ROBDDs**.
  - **First-Order (`Fol`):** Prenex/Skolemization (`HoTerm <-> Fol.formula <->
    ClauseSet`), TPTP CNF/FOF subset codec, **pure binary resolution**
    (equality-free FOL), and Given-Clause **Ordered Resolution +
    Superposition** (KBO/LPO literal ordering, subsumption, demodulation,
    equality resolution/factoring, checkable refutation DAG).
  - **Modal (`Modal`):** `K`, `T`, `D`, `B`, `K4`, `S4`, `S5`, and multi-modal
    `K_n` with **Kripke semantic tableaux** (subset/ancestor blocking returning
    either a closed tableau proof or an explicit verified finite Kripke
    countermodel) AND **Standard Translation to FOL**.
  - **Polynomial Algebra & Buchberger's Algorithm (`COEFF_FIELD`, `GROEBNER`, `GroebnerFn`):**
    Functorized over exact fields (`RatField` over exact `IntInf` rationals
    $\mathbb{Q}$, `Gf2Field` over $\mathbb{F}_2$, and arbitrary prime
    `PrimeFieldFn` over $\mathbb{F}_p$); `Lex`, `GrLex`, `GrevLex`, `Block`
    (elimination), and `Weighted` monomial orders; Gebauer-Moeller criteria &
    Sugar selection; canonical reduced Groebner bases; cofactor-certified ideal
    membership ($f = \sum q_i g_i + r$), ideal equality, elimination,
    intersection, Rabinowitsch saturation, and bidirectional `Term <-> Poly`
    bridge (including $\mathbb{F}_2$ Boolean-ring SAT/equivalence).
- **Standard Signatures Catalog & Pure-Text Proof Exporters (`Theories`, `ProofExport`):**
  Ready-to-use signatures, mixfix grammars, axioms, and finite benchmark
  algebras for Propositional (minimal & full), FOL (with & without equality),
  Modal (`K/T/D/B/K4/S4/S5/K_n`), HOL, untyped & simply-typed Lambda Calculus
  + SKI combinators, Semigroups, Monoids, Groups, Abelian Groups, Rings,
  Commutative Rings, Boolean Rings, Lattices, Heyting Algebras, Boolean
  Algebras, and Fields (modeled accurately as FOL-with-equality rather than a
  pure equational variety); plus **Rocq / Coq 9.3.0 `.v` proof-script export**
  and **Graphviz DOT** export (pure text, zero graphics).
- **Explicit Non-Goals (with clean future-roadmap handoffs):**
  DPLL(T) / SMT linear-integer/real/bitvector theory solvers belong to a future
  SMT roadmap (prepared here via `Sat` CDCL, `UniversalAlgebra` explainable
  congruence closure, and `Groebner`). Interactive tactic proof assistants and
  dependent type theory (CIC / MLTT) belong to a future proof-assistant roadmap
  (prepared here via locally nameless `HoTerm`, Miller $L_\lambda$ pattern
  unification, and `ProofExport` Rocq `.v` certificates). Full Huet higher-order
  pre-unification search beyond the decidable Miller $L_\lambda$ fragment is
  left out of scope (non-pattern flex-flex pairs are returned explicitly as
  residual constraints). Compilation on non-Rune SML '97 compilers (`MLton`,
  `SML/NJ`, `Poly/ML`, `MLKit`) is outside scope (`D11`).

Written on 2026-12-08 in the `xml_roadmap_documentation` worktree on top of
Finance (`c7874403e8`), Calendar (`8ece67a7bc`), Plot (`3bbec81121`), PDF
(`5b57373796`), Image (`975bd07569`), SVG (`68a43e2e9b`), XML Part 2
(`0b21e11455`), and XML Part 1 (`c721e789cb`). All eleven architectural
decisions (`D1`-`D11`) were refined and approved during the 2026-12-08
`/grill-me` design review.

What it rests on:

- **The codebase.** Inspection of sealed public interfaces across
  [utf8_sig.sml](../../../lib/unicode/utf8_sig.sml),
  [pretty_sig.sml](../../../lib/pretty/pretty_sig.sml),
  [random_sig.sml](../../../lib/random/random_sig.sml),
  [digest_sig.sml](../../../lib/digest/digest_sig.sml),
  [hmac_fn.sml](../../../lib/digest/hmac_fn.sml) (functor doc-comment pattern),
  [plot_sig.sml](../../../lib/plot/plot_sig.sml), and
  [draw_sig.sml](../../../lib/draw/draw_sig.sml), plus repository wiring in
  [Makefile](../../../Makefile), [AGENTS.md](../../../AGENTS.md),
  [tools.sml](../../../tests/runner/tools.sml),
  [libhosts.sml](../../../tests/runner/libhosts.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), and
  [external-main.sml](../../../tests/runner/external-main.sml).
- **The literature & specifications.** Baader & Nipkow (1998), *Term Rewriting
  and All That*; Birkhoff (1935); Robinson (1965); Martelli & Montanari (1982);
  Plotkin (1970); Stickel (1981); Fages (1987); Contejean & Devie (1994);
  Buettner & Simonis (1987); Martin & Nipkow (1989); Baader & Schulz (1996);
  Miller (1991); Nipkow (1993); Knuth & Bendix (1970); Huet (1981); Bachmair,
  Dershowitz & Plaisted (1989); Peterson & Stickel (1981); Bachmair & Ganzinger
  (1994, 2001); Davis, Logemann & Loveland (1962); Marques-Silva & Sakallah
  (1999); Moskewicz et al. (2001); Van Gelder (2008 RUP); Bryant (1986 ROBDD);
  Fitting (1983) / Blackburn, de Rijke & Venema (2001) modal tableaux;
  Danielsson & Norell (2011) mixfix parsing; Nieuwenhuis & Oliveras (2005)
  proof-producing congruence closure; Buchberger (1965); Gebauer & Moeller
  (1988); Giovini et al. (1991 Sugar); Cox, Little & O'Shea (2015); DIMACS CNF
  and TPTP FOF/CNF standards.
- **Host differential reference oracles.** Live host-installed **SWI-Prolog
  9.0.4** (`/usr/bin/swipl`, `unify_with_occurs_check/2`, `library(clpb)`, SLD
  resolution), **GNU Prolog 1.4.5** (`/usr/bin/gprolog`), **Python 3.12.3**
  with **SymPy 1.12** (`sympy.polys.polytools.groebner` over $\mathbb{Q}$
  and $\mathbb{F}_p$, `sympy.logic.inference.satisfiable`, `sympy.unify`),
  and **The Rocq Prover 9.3.0** (`/home/ruud/.local/bin/coqc`, directly
  typechecking `.v` proof scripts emitted by `ProofExport`).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/logic.md`, `D1`-`D11`, all 16 compiler- and `runedoc`-verified SML '97 signatures + 2 functors) | Finance (`c7874403e8`) | done 2026-12-08 |
| M1 | `Signature` & `Term`: many-sorted first-order signatures (theory properties + mixfix specs), binder-free terms, positions, substitutions, SHA-256 fingerprints, `lib/logic/{library.build,README.md}`, and all verbatim `*_sig.sml` headers | M0 | done 2026-12-08 |
| M2 | `HoTerm`: simply-typed Church higher-order signatures & locally nameless lambda terms, `open`/`close`, capture-avoiding substitution, beta-eta normalization, and lossless FO/HO embeddings | M1 | done 2026-12-08 |
| M3 | `Mixfix`: general mixfix hole-pattern precedence parser with Earley disambiguation, explicit ambiguity diagnostics, ASCII/Unicode token aliases, and parenthesis-minimal `Pretty.doc` printing for both `Term` and `HoTerm` | M2 | done 2026-12-08 |
| M4 | `UniversalAlgebra`: finite many-sorted $\Sigma$-algebras, homomorphic evaluation, universal equation checker & bounded finite countermodel finder, explainable congruence closure, and Birkhoff proof-tree verifier | M1 | done 2026-12-08 |
| M5 | `TermOrder` (`LPO`, admissibility-checked `KBO`, `MPO`) & `Unify` Part 1 (syntactic Martelli-Montanari unification, matching, Plotkin anti-unification, and Miller $L_\lambda$ / Nipkow higher-order pattern unification) | M1, M2 | done 2026-12-08 |
| M6 | `Unify` Part 2: finitary `C`, `AC`, and `AC1` unification (Contejean-Devie Diophantine minimal basis + Stickel/Fages), unitary `BooleanRing` unification (SVE/Loewenheim on Zhegalkin ANF), Baader-Schulz combination, and E-matching | M5 | done 2026-12-08 |
| M7 | `Rewrite`: TRS validation, innermost/outermost normalization emitting verifiable rewrite chains, critical pairs, Newman local-confluence check, and AC-rewriting | M5, M6 | done 2026-12-08 |
| M8 | `Completion`: Classic Knuth-Bendix (with step-level abstract KB inference rules), Huet's (1981) fair inter-reducing completion, Bachmair-Dershowitz-Plaisted Ordered/Unfailing Completion, Peterson-Stickel AC-Completion, and equational proof verification | M7 | done 2026-12-08 |
| M9 | `Sat`: Tseitin & standard CNF (`Term <-> Cnf`), DIMACS codec, classic DPLL (with proof tree), production CDCL (2WL, 1-UIP, VSIDS, Luby restarts, checkable RUP proof), and canonical hash-consed ROBDDs | M1 | done 2026-12-08 |
| M10 | `Fol`: Prenex/Skolem clausification (`HoTerm <-> Fol.formula <-> ClauseSet`), TPTP CNF/FOF subset codec, pure binary resolution, and Given-Clause Ordered Resolution + Superposition with checkable refutation DAG | M2, M5 | done 2026-12-08 |
| M11 | `Modal`: propositional & multi-modal logics (`K/T/D/B/K4/S4/S5/K_n`) with Kripke semantic tableaux (subset/ancestor blocking, closed proofs & verified finite Kripke countermodels) plus Standard Translation to `Fol` | M10 | done 2026-12-08 |
| M12 | `Groebner`: `COEFF_FIELD`, exact `IntInf` `RatField`, `Gf2Field`, `PrimeFieldFn`, `GroebnerFn`, `Lex`/`GrLex`/`GrevLex`/`Block`/`Weighted` orders, Gebauer-Moeller + Sugar, reduced bases, cofactor-certified ideal membership/equality/elimination/intersection/radical, and `Term <-> Poly` + $\mathbb{F}_2$ SAT bridge | M1 | done 2026-12-08 |
| M13 | `Theories` catalog (all standard logic & algebra signatures, mixfix grammars, axioms, finite models) & `ProofExport` (Rocq 9.3.0 `.v` proof scripts + Graphviz DOT diagrams) | M3, M4, M8, M9, M10, M11, M12 | done 2026-12-08 |
| M14 | External differential conformance runner `bin/rune-external logicconf` (`tests/runner/logicconf.sml` vs live Z3 4.8.12, MiniSat, SWI-Prolog 9.0.4, Python SymPy 1.12, Rocq Prover 9.3.0 `coqc`, and independent $O(n)$ proof checkers), plus `props.sml` and `security.sml` | M13 | done 2026-12-08 |
| M15 | Three standalone Rune-only examples (`examples/logic/*`, `gate = RuneOnly`), `-O2 --count` `tests/lib/logic/bench.sml`, and 16 MiB fixed-heap bomb-resistance proof (`tests/runner/logic-bomb-bound.sml` -> `logic/@bomb-bound`) | M13 | done 2026-12-08 |
| M16 | Full `runedoc` pages (`docs/lib/logic/`, refreshed `docs/lib/README.md`), `Makefile`/`tools.sml`/`AGENTS.md` wiring, `make check-docs-generated`, `--tier test-lib`, `cross/@examples`, `scenarios/install/rbc`, `docs-consistency`, and `## Outcome` | M14, M15 | done 2026-12-08 |

Parallelism in the DAG:

- Once `M1` seals `Signature`, `Term`, and all 16 `*_sig.sml` headers, **`M2 -> M3`** (`HoTerm` + `Mixfix`), **`M4`** (`UniversalAlgebra`), **`M9`** (`Sat` + `ROBDD`), and **`M12`** (`Groebner`) are completely mutually independent and execute in parallel.
- Once `M2` finishes, **`M5 -> M6 -> M7 -> M8`** (`TermOrder`, `Unify`, `Rewrite`, `Completion`) and **`M10 -> M11`** (`Fol` + `Modal`) run in parallel.
- Once `M13` completes `Theories` and `ProofExport`, **`M14`** (`logicconf` + `props` + `security`) and **`M15`** (`examples/logic/*` + `bench` + 16 MiB `logic-bomb-bound`) execute in parallel prior to `M16` final integration.

---

## Architectural Decisions (D1-D11)

```mermaid
flowchart BT
  deps["lib/unicode, lib/pretty, lib/random, lib/digest (existing, untouched)"]
  sig["Signature (SIGNATURE)"]
  term["Term (TERM)"]
  hoterm["HoTerm (HO_TERM)"]
  mixfix["Mixfix (MIXFIX)"]
  ualg["UniversalAlgebra (UNIVERSAL_ALGEBRA)"]
  tord["TermOrder (TERM_ORDER)"]
  unify["Unify (UNIFY)"]
  rew["Rewrite (REWRITE)"]
  comp["Completion (COMPLETION)"]
  sat["Sat (SAT)"]
  fol["Fol (FOL)"]
  modal["Modal (MODAL)"]
  grob["Groebner (COEFF_FIELD, GROEBNER, GroebnerFn, PrimeFieldFn)"]
  theories["Theories (THEORIES)"]
  export["ProofExport (PROOF_EXPORT)"]
  examples["examples/logic (3 RuneOnly apps)"]

  deps --> sig
  sig --> term
  term --> hoterm
  hoterm --> mixfix
  deps --> mixfix
  term --> ualg
  hoterm --> ualg
  term --> tord
  term --> unify
  hoterm --> unify
  term --> rew
  unify --> rew
  tord --> comp
  rew --> comp
  unify --> comp
  term --> sat
  hoterm --> fol
  tord --> fol
  unify --> fol
  term --> modal
  fol --> modal
  term --> grob
  sig --> theories
  hoterm --> theories
  mixfix --> theories
  ualg --> theories
  ualg --> export
  rew --> export
  comp --> export
  sat --> export
  fol --> export
  modal --> export
  grob --> export
  theories --> examples
  export --> examples
```

### `D1` -- Two Statically Distinct Layers for First-Order and Higher-Order Terms

Conflating first-order terms with lambda-calculus / higher-order binding terms
in a single datatype forces every first-order algorithm (AC/AC1/Boolean-ring
E-unification, term rewriting, critical pairs, Knuth-Bendix / Huet completion,
superposition) to carry alpha-equivalence overhead and dynamic binder-rejection
checks. `lib/logic` instead separates:

1. **First-Order Many-Sorted (`Signature` + `Term`):** strictly binder-free,
   carrying declared algebraic theory properties (`Commutative`, `Associative`,
   `Identity`, `Idempotent`) directly on function symbols, with fast structural
   comparison, positions, and simultaneous substitutions.
2. **Higher-Order Simply-Typed (`HoTerm`):** Church simple types (`Base sort |
   Arrow (ty, ty)`) over locally nameless terms (`Bound int`, `Free ho_var`,
   `Meta meta_var`, `Const ho_sym_id`, `Lam`, `App`), providing clean
   alpha-equivalence, capture-avoiding substitution, beta-eta normalization,
   and Miller $L_\lambda$ pattern unification. Quantified FOL (`forall`/`exists`)
   and HOL both live naturally in `HoTerm`.

Lossless `HoTerm.fromFoSig` / `HoTerm.fromFoTerm` lift any first-order
signature/term into `HoTerm`, and `HoTerm.toFoTerm` projects binder-free
first-order terms back to `Term.t`.

### `D2` -- Full General Mixfix Syntax & Parenthesis-Minimal `Pretty.doc` Printing

Each symbol in `Signature` or `HoTerm` may attach a general mixfix pattern
`Signature.mixfix_part list` (`Hole` for `_`, `Token s` for fixed operator
tokens), precedence integer, associativity (`AssocLeft`, `AssocRight`,
`AssocNone`), and optional Unicode token aliases (`lib/unicode` UTF-8 strings
constructed from ASCII escapes in library code). This unifies:

- Nullary constants (`0`, `1`, `true`, `bot`),
- Prefix (`~ _`, `- _`, `[] _`), postfix (`_ '`, `_ ^-1`), and infix (`_ + _`,
  `_ /\ _`, `_ -> _`, `_ = _`) operators,
- Closed outfix brackets (`| _ |`), ternary/multi-hole operators (`if _ then _
  else _`, `_ [ _ ]`), and labelled multi-modal operators (`[a] _`, `<a> _`),
- Standard functional call syntax `f(t1, ..., tn)` (always accepted as a
  fallback for any declared FO symbol), curried juxtaposition `f x y` in `HoTerm`,
  and typed/untyped binder notation (`forall x : i. phi`, `\x : a. t`).

`Mixfix` compiles the signature's mixfix declarations into precedence-layered
grammar rules parsed by a bounded **Earley chart parser** (Danielsson & Norell
2011) so arbitrary mixfix patterns are supported without backtracking blowup,
ambiguous parses are explicitly diagnosed (`AmbiguousParse` listing conflicting
readings rather than silently picking one), and `docTerm`/`docHoTerm` render
parenthesis-minimal `unit Pretty.doc` layouts via `lib/pretty`.

### `D3` -- Inspectable Proof Objects & Independent $O(n)$ Verifiers Everywhere

Every decision procedure and prover emits a concrete, inspectable proof witness
or countermodel paired with a small, trusted, independent checker:

- `Sat`: satisfying `model` (`verifyModel`), DPLL refutation tree
  (`verifyDpllProof`), CDCL **RUP** clause-addition refutation (`verifyRupProof`),
  and canonical ROBDD equivalence.
- `UniversalAlgebra`: explainable congruence-closure proof tree
  (`verifyCcProof`), Birkhoff equational deduction proof tree
  (`verifyBirkhoffProof`), and finite algebra counterexamples.
- `Unify`: independent syntactic, E-modulo, and beta-eta HO unifier verifiers
  (`verifySyntacticUnifier`, `verifyEUnifier`, `verifyHoUnifier`).
- `Rewrite` & `Completion`: step-by-step rewrite chains (`verifyRewriteProof`)
  and equational valley / ordered chains (`verifyEqProof`).
- `Fol`: linearized refutation derivation DAG (`verifyRefutation`).
- `Modal`: closed semantic tableau proof (`verifyTableauProof`) or explicit
  finite Kripke countermodel (`verifyFrame`, `verifyCountermodel`).
- `Groebner`: multivariate division and ideal-membership cofactor certificate
  $f = \sum q_i g_i + r$ (`verifyCofactorCert`).

### `D4` -- Both Textbook and Production SAT & FOL Theorem Provers

The draft calls for DPLL and resolution (with and without equality). Because
naive equality resolution explodes even on elementary group-theory lemmas and
textbook DPLL stalls on medium CNF instances, `lib/logic` ships **both** clean
textbook algorithms and production engines over shared compact representations:

- **`Sat`:** compact integer-literal `cnf` with Tseitin linear-size CNF
  conversion, **classic DPLL** (unit propagation + pure literal rule + explicit
  refutation tree) AND **production CDCL** (2-watched literals, 1-UIP conflict
  clause learning, VSIDS variable ordering, Luby restarts, and checkable RUP
  UNSAT proofs), alongside canonical hash-consed **ROBDDs**.
- **`Fol`:** Prenex + Skolemization clausification, **pure binary resolution**
  (textbook equality-free mode) AND Given-Clause **Ordered Resolution +
  Superposition** (Otter/Discount loop, KBO/LPO literal ordering, forward &
  backward subsumption, tautology deletion, demodulation, superposition,
  equality resolution, equality factoring).

### `D5` -- Dedicated Modal Tableaux + FOL Translation & Polynomial Ring Bridge

`Modal` provides a complete decision procedure for `K`, `T`, `D`, `B`, `K4`,
`S4`, `S5`, and multi-modal `K_n` via **Kripke semantic tableaux** with
ancestor/subset blocking (guaranteeing termination for transitive/Euclidean
logics and constructing explicit finite Kripke countermodels on invalid
formulas), paired with the **Standard Translation to FOL** (`Modal.standardTranslation`)
for independent cross-verification against `Fol`. Similarly, `Groebner` bridges
multivariate polynomials bidirectionally to ring `Term.t` (including
$\mathbb{F}_2$ Boolean-ring SAT/equivalence).

### `D6` -- General Baader-Schulz E-Unification & Miller $L_\lambda$ Pattern Unification

Real equational problems mix theory symbols with uninterpreted function symbols
(e.g., $f(x + y, z) =_{\text{AC}} f(a + b, x)$). `Unify` therefore implements:

- **Syntactic unification** (Martelli-Montanari with occurs & sort checks),
  syntactic matching, and Plotkin least general generalization (`antiUnify`).
- **Elementary + constants C, AC, and AC1 unification** using the
  **Contejean-Devie (1994)** minimal basis algorithm for homogeneous linear
  Diophantine equations over $\mathbb{N}$ and Stickel/Fages subset combination.
- **Unitary Boolean Ring unification** via **Buettner-Simonis (1987) /
  Martin-Nipkow (1989) Successive Variable Elimination (SVE)** and
  Loewenheim's reproductive MGU over canonical Zhegalkin algebraic normal form.
- **Baader-Schulz (1996) combination** (`unifyModulo`) composing disjoint
  equational theories (`C`, `AC`, `AC1`, `BooleanRing`) with arbitrary free
  uninterpreted function symbols via variable abstraction, variable
  identification, constant restriction, and linear constant ordering checks,
  bounded by `Unify.budget`.
- **E-matching** (`matchModulo`) for AC-rewriting and Peterson-Stickel
  completion.
- **Miller $L_\lambda$ / Nipkow (1993) higher-order pattern unification** over
  `HoTerm` (returning the unique beta-eta normal MGU inside $L_\lambda$, and
  explicitly deferring non-pattern flex-flex pairs in `residualFlexFlex`).

### `D7` -- Three Simplification Orders & Four Equational Completion Engines

Both classic Knuth-Bendix (1970) and Huet's (1981) completion fail immediately
on unorientable equations such as commutativity ($x \cdot y = y \cdot x$),
which occurs directly in Abelian groups, commutative rings, and Boolean
algebras. `TermOrder` + `Rewrite` + `Completion` therefore provide:

- **`TermOrder`:** `LPO`, admissibility-verified `KBO`, and `MPO`.
- **`Rewrite`:** innermost/outermost normalization with rewrite chains,
  critical pairs, Newman local-confluence check, and AC-rewriting.
- **`Completion`:**
  1. **Classic Knuth-Bendix** (plus step-level `kbStep` exposing abstract
     `Deduce/Orient/Delete/Simplify/Compose/Collapse` transitions),
  2. **Huet's (1981) fair inter-reducing completion** (`(E, R_unmarked,
     R_marked)` with eager `Simplify/Compose/Collapse` and minimal-size rule
     selection),
  3. **Ordered / Unfailing Completion** (Bachmair, Dershowitz & Plaisted 1989,
     orienting instances of unorientable equations dynamically under `ord`),
  4. **Peterson-Stickel (1981) AC-Completion** (using `Unify.unifyAc` and
     `Rewrite.normalizeAc` + extended rules so Abelian groups and commutative
     rings complete into finite AC-convergent systems).

### `D8` -- Functorized Buchberger's Algorithm Over Exact Coefficient Fields

`Groebner` is functorized via `functor GroebnerFn (structure F : COEFF_FIELD)`
and shipped with exact built-in fields (`RatField` over arbitrary-precision
`IntInf` rationals $\mathbb{Q}$, `Gf2Field` over $\mathbb{F}_2$, and
`functor PrimeFieldFn (val modulus : IntInf.int)` for any prime $p$, plus
pre-instantiated `RatGroebner` and `Gf2Groebner`). Monomial orders cover `Lex`,
`GrLex`, `GrevLex`, `Block` (elimination), and `Weighted`. Buchberger's loop
applies both **Gebauer-Moeller criteria** (product & chain criteria) and the
**Sugar selection strategy**, computes canonical monic **reduced Groebner
bases**, certifies every division and ideal-membership query with an
independently checkable cofactor certificate $f = \sum q_i g_i + r$, and
supports ideal equality, elimination ideals, ideal intersection, and
Rabinowitsch radical membership.

### `D9` -- Universal Algebra & Exact Modeling of Non-Equational Theories (`Field`)

`UniversalAlgebra` makes universal algebra a first-class pillar: finite
many-sorted $\Sigma$-algebras, homomorphic evaluation, universal validity
checking, bounded finite countermodel search, explainable congruence closure,
and Birkhoff proof trees. In `Theories`, equational varieties (semigroups,
monoids, groups, Abelian groups, rings, commutative rings, Boolean rings,
lattices, Heyting algebras, Boolean algebras) carry equational axioms, whereas
**Fields** are explicitly modeled with **FOL-with-equality axioms**
($\forall x.\; x \ne 0 \to x \cdot x^{-1} = 1$, plus $0 \ne 1$) because
the class of fields is not closed under direct products and therefore is not a
Birkhoff equational variety.

### `D10` -- Strictly Zero-Graphics `lib/logic` with Standard Pure-Text Codecs & Exporters

`lib/logic` requires ONLY `unicode`, `pretty`, `random`, and `digest` (zero
graphics, zero plotting, zero C FFI). Standard text interchange codecs and
proof exporters live directly in `lib/logic`:

- **DIMACS CNF** (`Sat.parseDimacs`, `Sat.toDimacs`),
- **TPTP CNF/FOF** subset (`Fol.parseTptp`, `Fol.toTptp`),
- **Rocq / Coq 9.3.0 `.v` proof scripts** (`ProofExport.birkhoffToRocq`,
  `rewriteToRocq`, `eqProofToRocq`, `satRupToRocq`, `hoBetaEtaToRocq`),
- **Graphviz DOT** diagrams (`ProofExport.folProofToDot`, `kripkeModelToDot`,
  `bddToDot`, `rewriteProofToDot`).

Visual rendering belongs exclusively to optional `--out DIR` modes in
`examples/logic/`.

### `D11` -- Rune-Only Policy, Multi-Oracle `logicconf` & Three `examples/logic/` Apps

Following `D9` of [plot.md](plot.md) and [calendar.md](calendar.md) and `D11`
of [finance.md](finance.md), `lib/logic` and `examples/logic/*` are built and
tested exclusively on Rune (`make test-lib`), with `tests/runner/libhosts.sml`
and `make check-cross` leaving them out. Differential verification runs via
`bin/rune-external logicconf` against live **SWI-Prolog 9.0.4**, **Python 3.12
+ SymPy 1.12**, and **The Rocq Prover 9.3.0** (`/home/ruud/.local/bin/coqc`),
alongside independent $O(n)$ proof checkers.

---

## Mathematical, Logical & Algorithmic Specifications

### 1. Many-Sorted First-Order & Locally Nameless Higher-Order Foundations

A many-sorted first-order signature is $\Sigma = (S, F, \text{ar}, \text{props})$
where $S$ is a finite set of sorts, each symbol $f \in F$ has rank
$\text{ar}(f) = (s_1, \dots, s_n) \to s$, and
$\text{props}(f) \subseteq \{\text{C}, \text{A}, \text{I}(e), \text{Idem}\}$ requires
homogeneous binary rank $(s, s) \to s$ (and nullary rank $() \to s$ for any
declared identity $e$). First-order terms $T(\Sigma, X)$ are sorted trees
subject to `maxTermDepth = 512` and `maxTermNodes = 200000`.

Higher-order signatures lift each base sort $s \in S$ into Church simple types
$\tau ::= s \mid \tau_1 \to \tau_2$ and represent lambda terms in locally
nameless form (`Bound k` for de Bruijn index $k \ge 0$, `Free x` for named
free variables, `Meta ?M` for unification metavariables). Opening replaces
`Bound 0` cleanly (`openTerm`), closing abstracts a free variable into
`Bound 0` (`closeTerm`), alpha-equivalence reduces to structural comparison
ignoring `Lam` display hints, and `betaEtaNormalize` computes canonical
beta-eta normal forms within `maxBetaSteps = 200000` (beta-contracting
left-outermost redexes and eta-contracting $\lambda x.\, t\, x \to_\eta t$
when `Bound 0` does not occur in $t$, or eta-long normal forms inside Miller
$L_\lambda$ unification).

### 2. General Mixfix Grammar, Earley Parsing & `Pretty.doc` Layout

Each `syntax_spec` defines a list of `Hole` and `Token` parts at precedence
$p \in \mathbb{Z}$ and associativity $a \in \{\text{L}, \text{R}, \text{N}\}$.
Classify every pattern by its endpoints:

- **Closed** (`Token ... Token`, e.g., `| _ |`): parsed at atomic precedence
  regardless of surrounding precedence; inner holes accept full expressions.
- **Prefix** (`Token ... Hole`, e.g., `~ _`, `if _ then _ else _`, `[a] _`):
  trailing hole requires precedence $\ge p$; internal holes accept full
  expressions.
- **Postfix** (`Hole ... Token`, e.g., `_ '`, `_ [ _ ]`): leading hole requires
  precedence $\ge p$.
- **Infix** (`Hole ... Hole`, e.g., `_ + _`, `_ -> _`): for `AssocLeft`, left
  hole $\ge p$ and right hole $> p$; for `AssocRight`, left $> p$ and right
  $\ge p$; for `AssocNone`, both $> p$.

The Earley chart parser (bounded by `maxTokens`, `maxChartItems`) tracks all
valid derivations in $O(n^3)$ worst-case / $O(n)$ typical time, checks whether
the start item has $> 1$ distinct AST derivations (reporting `AmbiguousParse`
with rendered conflicting readings), and supports both ASCII and Unicode token
aliases simultaneously during lexing. Pretty-printing computes minimal
parentheses directly from parent/child `(precedence, assoc, side)` and renders
via `lib/pretty` (`Pretty.group`, `Pretty.nest`, `Pretty.line`).

### 3. Universal Algebra, Explainable Congruence Closure & Birkhoff Proofs

- **Finite $\Sigma$-Algebras:** Carrier sets $A_s = \{0, \dots, |A_s|-1\}$
  with explicit display names and total operation functions. `checkEquationFinite`
  enumerates all assignments up to `maxFiniteAssignments = 500000`; `findCountermodel`
  performs bounded backtracking over finite Cayley tables (with symmetry
  breaking on constant/identity elements) to refute non-theorems.
- **Explainable Congruence Closure:** Maintains equivalence classes via
  union-find with an explicit proof forest (Nieuwenhuis & Oliveras 2005) and
  signature-table congruence propagation; `ccExplain (st, a, b)` reconstructs a
  minimal `cc_proof` tree independently verified by `verifyCcProof`.
- **Birkhoff Equational Proof Trees:** Explicit `BRefl`, `BSym`, `BTrans`,
  `BCong`, `BSubst`, and `BAxiom` nodes verified in $O(|\pi|)$ time by
  `verifyBirkhoffProof` (and exportable directly to Rocq 9.3.0 via
  `ProofExport.birkhoffToRocq`).

### 4. Simplification Orders (`LPO`, `KBO`, `MPO`)

- **LPO ($>_{\text{lpo}}$):** $s = f(s_1,\dots,s_m) >_{\text{lpo}} t$ iff:
  (1) some $s_i \ge_{\text{lpo}} t$, or
  (2) $t = g(t_1,\dots,t_n)$, $s >_{\text{lpo}} t_j$ for all $j$, and either
  $f \succ g$ or ($f = g$ and $(s_1,\dots,s_m) >_{\text{lpo}}^{\text{lex}} (t_1,\dots,t_n)$).
- **KBO ($>_{\text{kbo}}$):** Admissibility requires $w_0 > 0$, $w(c) \ge w_0$
  for every constant $c$, $w(f) \ge 0$ for all $f$, and if unary $f$ has
  $w(f) = 0$ then $f$ is maximal in precedence $\succ$. Then $s >_{\text{kbo}} t$
  iff $|s|_x \ge |t|_x$ for every variable $x$, and either $w(s) > w(t)$ or
  ($w(s) = w(t)$ and either $s = f^k(t)$ with $w(f) = 0, k \ge 1$, or
  $s = f(\bar{s}), t = g(\bar{t})$ with $f \succ g$ or $f = g$ and
  lexicographic comparison).
- **MPO ($>_{\text{mpo}}$):** Replaces lexicographic argument comparison in
  LPO with the Dershowitz-Manna multiset extension $>_{\text{mpo}}^{\text{mul}}$.

### 5. Unification Theory (Syntactic, C, AC, AC1, Boolean Rings, Baader-Schulz, Miller $L_\lambda$)

- **Syntactic Unification & Plotkin Anti-Unification:** Martelli-Montanari
  decomposition/elimination with sort compatibility and occurs check; `antiUnify`
  computes the unique least general generalization `(lgg, subS, subT)` with
  memoized disagreement-pair table so shared disagreements map to the same fresh
  variable.
- **C-Unification:** Binary branching over direct and swapped decompositions for
  each `Commutative` symbol, deduplicated and pruned by occurs/sort checks.
- **AC & AC1 Unification (Stickel 1981; Contejean & Devie 1994):**
  Flattens nested applications of an AC symbol $\oplus$ into multisets, cancels
  common summands, translates $\sum_{i=1}^m a_i x_i = \sum_{j=1}^n b_j y_j$
  into a homogeneous linear Diophantine equation over $\mathbb{N}$, computes
  the minimal basis of positive solutions via the **Contejean-Devie (1994)**
  increment-and-prune algorithm (bounded by `maxDiophantineBasis`), and selects
  basis subsets covering every original variable at least once (for AC) or at
  least zero times with identity constant `e` substituting empty sums (for AC1),
  instantiating constant columns to at most multiplicity 1.
- **Boolean Ring Unification (Buettner & Simonis 1987; Martin & Nipkow 1989):**
  Converts $s = t$ into $p(x_1,\dots,x_n) = 0$ in canonical Zhegalkin
  algebraic normal form over $(B, \oplus, \land, 0, 1)$ (multilinear
  polynomials over $\mathbb{F}_2$ modulo $x^2 = x$, with free constants
  treated as parameters). Eliminates $x_1$ via
  $p(x_1, \bar{x}) = x_1 \cdot p_1(\bar{x}) \oplus p_0(\bar{x}) = 0$,
  which is solvable iff $p_0(\bar{x}) \cdot (1 \oplus p_1(\bar{x})) = 0$;
  recursively computes the unitary MGU $\theta$ of the reduced equation, and
  binds $x_1 \mapsto \theta(p_0) \oplus (1 \oplus \theta(p_1)) \cdot x_1'$
  (Loewenheim's reproductive MGU). Always returns either `NONE` or a single
  unitary MGU.
- **Baader-Schulz (1996) Combination (`unifyModulo`):**
  Purifies mixed equations by introducing fresh abstraction variables until each
  equation belongs to a single theory $T_i$ (or free syntactic theory $T_0$),
  enumerates variable partitions and linear constant orderings, runs each theory
  solver with constants treated as free constants, merges acyclic solved forms
  into combined substitutions, and prunes redundant/non-minimal unifiers within
  `Unify.budget`.
- **Miller $L_\lambda$ Higher-Order Pattern Unification (Nipkow 1993):**
  Reduces terms to beta-eta normal form; on a flex-rigid pair
  $?F\, x_1 \dots x_k = t$ where $x_1,\dots,x_k$ are distinct bound variables
  (pattern condition), performs occurs check, prunes any nested metavariable
  $?G\, y_1 \dots y_m$ to its intersection with $\{x_1,\dots,x_k\}$, and
  constructs $?F \mapsto \lambda x_1 \dots x_k.\, t'$. On flex-flex pattern
  pairs $?F\, \bar{x} = ?G\, \bar{y}$, introduces a fresh metavariable
  $?H$ over $\bar{x} \cap \bar{y}$ (same-head $?F\, \bar{x} = ?F\, \bar{y}$
  projects to matching positions $x_i = y_i$). Non-pattern pairs outside
  $L_\lambda$ are cleanly returned in `residualFlexFlex`.

### 6. Term Rewriting & Four Completion Procedures

- **TRS & AC-Rewriting:** `normalize` applies `Innermost` or `Outermost`
  rewriting, recording each `(ruleName, pos, subst, moduloAc, result)` step in
  `rewrite_proof`. `criticalPairs` computes all nontrivial overlaps at
  non-variable positions; `acCriticalPairs` adds Peterson-Stickel extended rules
  $f(l, z) \to f(r, z)$ for rules whose top symbol $f$ is AC.
- **Classic Knuth-Bendix:** Direct implementation of the abstract KB inference
  rules (`Deduce`, `Orient`, `Delete`, `Simplify`, `Compose`, `Collapse`), both
  step-by-step (`kbStep`) and as a loop (`classicKnuthBendix`).
- **Huet's (1981) Completion (`huetCompletion`):** Maintains equations $E$,
  unmarked rules $R_u$, and marked rules $R_m$; repeatedly normalizes/deletes/orients
  $E$, eagerly inter-reduces RHSs (`Compose`) and collapses reducible LHSs
  (`Collapse`), then picks a minimal-size unmarked rule $r \in R_u$, marks it,
  and computes critical pairs against $R_m \cup \{r\}$.
- **Ordered / Unfailing Completion (`orderedCompletion`):** Retains unorientable
  equations in $U$ rather than aborting, simplifies with $R$ and ordered
  instances of $U$ ($\sigma(u) > \sigma(v)$), and computes ordered critical
  pairs among $R \cup U$ so commutative theories (Abelian groups, commutative
  rings) saturate or refute goals cleanly without failing.
- **Peterson-Stickel AC-Completion (`petersonStickelAcCompletion`):** Runs fair
  completion modulo declared AC symbols using `Rewrite.normalizeAc`,
  `Unify.unifyAc`, extended rules, and AC-compatible `MPO`/`KBO` precedence.

### 7. Propositional SAT (`DPLL`, `CDCL` + `RUP`, `ROBDD`)

- **Tseitin CNF:** Assigns a fresh Boolean gate variable to each compound
  subformula, producing a linear-size equisatisfiable `cnf` with variable map
  back to `Term.var`.
- **Classic DPLL (`solveDpll`):** Unit propagation + pure literal elimination +
  recursive case split, constructing an explicit `dpll_proof` tree on UNSAT.
- **Production CDCL (`solveCdcl`):** Two-watched-literal propagation, decision
  level & implication-graph trail, 1-UIP conflict clause learning with recursive
  clause minimization, VSIDS decaying literal activity heap, Luby geometric
  restarts, and chronological **RUP** lemma logging (every learned clause is a
  Reverse Unit Propagation step, independently checkable by `verifyRupProof` in
  linear propagation time).
- **ROBDD (`bdd_mgr`):** Unique table `(var, lo, hi) -> node_id` with
  redundancy reduction (`lo = hi => lo`), computed cache for `bddApply`, Shannon
  cofactor `bddRestrict`, existential/universal projection, exact `IntInf` model
  counting `bddSatCount`, and strict `maxNodes` allocation cap.

### 8. First-Order Logic (`PureBinaryResolution`, `OrderedResolution`, `Superposition`)

- **Clausification (`clausify`):** Eliminates `<->` and `->`, pushes negations
  to NNF, standardizes variables apart, pulls quantifiers to Prenex normal form
  (with miniscoping to minimize Skolem arity), replaces existential variables
  with fresh Skolem functions depending on enclosing universal variables, and
  distributes disjunctions to `clause_set`.
- **Given-Clause Prover (`prove`):** Maintains `Active` and `Passive` clause
  queues with age/weight selection (Otter/Discount loop), forward & backward
  subsumption, tautology deletion, and unit demodulation:
  - `PureBinaryResolution`: unrestricted binary resolution + positive/negative
    factoring (equality-free FOL).
  - `OrderedResolution`: restricts resolution and factoring to maximal literals
    under `order` (or selected negative literals).
  - `Superposition`: full Bachmair-Ganzinger superposition calculus for FOL with
    equality (`Superposition` from maximal sides of positive equations into
    maximal non-variable subterms, `EqResolution` on $s \ne t$, `EqFactor` on
    positive equations, plus ordered demodulation). Every derived clause stores
    its parent IDs, literal indices, position, and MGU so `verifyRefutation`
    checks the complete proof DAG from inputs to the empty clause `[]`.

### 9. Modal Logic (`K`, `T`, `D`, `B`, `K4`, `S4`, `S5`, `K_n`)

- **Kripke Semantic Tableaux (`decide`):** Negates input $\phi$ at root world
  $w_0$ and applies prefixed tableau rules: propositional $\alpha$/$\beta$ rules,
  $\Diamond$-witness world creation $w \, R_a \, w'$, $\Box$-propagation across
  accessible worlds, and frame-specific rules (`T`: reflexivity; `D`: serial
  witness when no successor exists; `B`: backward $\Box$-propagation across
  symmetric edges; `K4`/`S4`: transitive $\Box$-propagation; `S5`: equivalence
  cluster closure). To guarantee termination for `K4`/`S4`/`S5`, **subset
  ancestor blocking** halts expansion of a world $w'$ whenever an ancestor world
  $w$ already contains a superset of $w'$'s formulas (`TBlocked`). Every open
  saturated branch directly yields a finite `kripke_model` checked by
  `verifyFrame` and `verifyCountermodel`; every closed tree yields a
  `tableau_proof`.
- **Standard Translation (`standardTranslation`):** Translates `MVar p` to
  $P(w)$, `MBox (a, phi)` to $\forall v.\, R_a(w, v) \to ST_v(\phi)$, and
  appends the first-order frame axioms for `sys` (`T`, `D`, `B`, `K4`, `S4`,
  `S5`) so `Modal.decide` and `Fol.proveEntailment` cross-check each other.

### 10. Polynomial Algebra & Buchberger's Algorithm (`COEFF_FIELD`, `GroebnerFn`)

- **Exact Arithmetic:** `RatField` stores reduced fractions
  $(n, d) \in \mathbb{Z} \times \mathbb{Z}_{>0}$ with $\gcd(|n|, d) = 1$ using
  arbitrary-precision `IntInf`; `Gf2Field` uses `bool`; `PrimeFieldFn` verifies
  primality of `modulus >= 2` and computes inverses via the extended Euclidean
  algorithm.
- **Certified Multivariate Division:** `divmodWithCofactors (f, [g_1,\dots,g_s])`
  maintains exact quotients $q_1,\dots,q_s$ and remainder $r$ such that
  $f = \sum_{i=1}^s q_i g_i + r$ holds identically, checked in $O(n)$ by
  `verifyCofactorCert`.
- **Gebauer-Moeller + Sugar Buchberger:** Discards critical pairs $(i, j)$ via
  **Product Criterion** ($\gcd(\text{LM}(g_i), \text{LM}(g_j)) = 1$) and
  **Chain Criterion** ($\exists k$ with $\text{LM}(g_k) \mid \text{lcm}(\text{LM}(g_i), \text{LM}(g_j))$
  and pairs $(i, k), (j, k)$ already processed/queued), prioritizes pairs by
  minimal **Sugar degree**, and inter-reduces + normalizes to the unique monic
  **reduced Groebner basis** (bit-for-bit identical to `SymPy.groebner`).
- **Ideal Operations & $\mathbb{F}_2$ SAT Bridge:** `idealMembership` tracks
  generator cofactors through Buchberger reductions to certify
  $f = \sum q_i g_i$; `eliminationIdeal` uses `Block (k, GrevLex, GrevLex)`;
  `idealIntersection` computes $\langle t \cdot I, (1 - t) \cdot J \rangle \cap k[\bar{x}]$;
  `radicalMembership` checks $1 \in \langle I, 1 - t \cdot f \rangle$
  (Rabinowitsch); and over `Gf2Groebner` with field polynomials $x_i^2 + x_i$,
  a propositional formula is unsatisfiable iff $1$ is in its ideal.

---

## Library Layout & Verbatim Public Signatures

### `lib/logic/library.build`

```sml
(* Computational logic, universal algebra, term rewriting, unification theory,
   automated theorem proving, and Buchberger Groebner bases
   (docs/plans/lib/logic.md). *)
requires unicode pretty random digest end
exports (structure Signature, signature SIGNATURE,
         structure Term, signature TERM,
         structure HoTerm, signature HO_TERM,
         structure Mixfix, signature MIXFIX,
         structure UniversalAlgebra, signature UNIVERSAL_ALGEBRA,
         structure TermOrder, signature TERM_ORDER,
         structure Unify, signature UNIFY,
         structure Rewrite, signature REWRITE,
         structure Completion, signature COMPLETION,
         structure Sat, signature SAT,
         structure Fol, signature FOL,
         structure Modal, signature MODAL,
         signature COEFF_FIELD, signature GROEBNER,
         structure RatField, structure Gf2Field,
         functor PrimeFieldFn, functor GroebnerFn,
         structure RatGroebner, structure Gf2Groebner,
         structure Theories, signature THEORIES,
         structure ProofExport, signature PROOF_EXPORT)
annotate "demand" in
  signature_sig.sml
  signature.sml
  term_sig.sml
  term.sml
  ho_term_sig.sml
  ho_term.sml
  mixfix_sig.sml
  mixfix.sml
  universal_algebra_sig.sml
  universal_algebra.sml
  term_order_sig.sml
  term_order.sml
  unify_sig.sml
  unify.sml
  rewrite_sig.sml
  rewrite.sml
  completion_sig.sml
  completion.sml
  sat_sig.sml
  sat.sml
  fol_sig.sml
  fol.sml
  modal_sig.sml
  modal.sml
  groebner_sig.sml
  groebner.sml
  theories_sig.sml
  theories.sml
  proof_export_sig.sml
  proof_export.sml
end
```

### `lib/logic/README.md`

```markdown
# Logic, universal algebra, term rewriting, unification, and Groebner bases

Pure native Standard ML computational logic, universal algebra, general mixfix
parsing, unification modulo theories, term rewriting, completion, SAT/ROBDD,
first-order superposition, modal tableaux, and Buchberger Groebner basis
library built over `lib/unicode`, `lib/pretty`, `lib/random`, and `lib/digest`,
with zero graphics dependencies and zero C FFI.

Area: Logic
```

### 1. `lib/logic/signature_sig.sml` (`SIGNATURE`)

```sml
(* Many-sorted first-order signatures with algebraic theory properties and
   general mixfix operator syntax declarations.

   Area: Logic *)
signature SIGNATURE =
sig
  (* Unified domain, sort-check, parse, ambiguity, proof-check, and DoS-guard exception. *)
  exception LogicError of string

  (* Opaque sort identifier within a many-sorted first-order signature. *)
  eqtype sort_id

  (* Opaque function or predicate symbol identifier within a signature. *)
  eqtype symbol_id

  (* Algebraic equational properties attached to a binary symbol for E-unification and rewriting. *)
  datatype theory_prop =
      Commutative              (* Binary symbol satisfies `f(x, y) = f(y, x)`. *)
    | Associative              (* Binary symbol satisfies `f(f(x, y), z) = f(x, f(y, z))`. *)
    | Identity of symbol_id    (* Nullary constant `e` satisfying `f(e, x) = x` and `f(x, e) = x`. *)
    | Idempotent               (* Binary symbol satisfies `f(x, x) = x`. *)

  (* Associativity discipline for infix mixfix operators at equal precedence. *)
  datatype assoc =
      AssocLeft  (* Left-associative: `a + b + c` parses as `(a + b) + c`. *)
    | AssocRight (* Right-associative: `a -> b -> c` parses as `a -> (b -> c)`. *)
    | AssocNone  (* Non-associative: chained `a = b = c` requires explicit parentheses. *)

  (* One token or argument slot in a general mixfix pattern (e.g. `if _ then _ else _`). *)
  datatype mixfix_part =
      Hole                (* Argument position written `_` in the mixfix notation. *)
    | Token of string     (* Fixed operator keyword or punctuation token (primary ASCII). *)

  (* Concrete syntax specification for a symbol (mixfix pattern, precedence, associativity, aliases). *)
  type syntax_spec = {
    parts : mixfix_part list,
    precedence : int,
    assoc : assoc,
    unicodeTokens : string list option
  }

  (* Immutable declaration metadata for one first-order symbol. *)
  type symbol_info = {
    id : symbol_id,
    name : string,
    argSorts : sort_id list,
    resultSort : sort_id,
    props : theory_prop list,
    syntax : syntax_spec option
  }

  (* Immutable many-sorted first-order signature. *)
  type t

  (* Maximum distinct sorts allowed in one signature (`4096`). *)
  val maxSorts : int

  (* Maximum distinct symbols allowed in one signature (`16384`). *)
  val maxSymbols : int

  (* The empty many-sorted signature containing no sorts or symbols. *)
  val empty : t

  (* `addSort (s, name)` adds a new sort `name` to `s` and returns `(s', id)`.

     Raises: `LogicError` if `name` is empty, already declared, or exceeds `maxSorts`.

     Example: `let val (s, id) = addSort (empty, "i") in sortName (s, id) = "i" end` *)
  val addSort : t * string -> t * sort_id

  (* `findSort (s, name)` returns `SOME id` if sort `name` is declared in `s`. *)
  val findSort : t * string -> sort_id option

  (* `requireSort (s, name)` returns the `sort_id` for `name` or raises `LogicError`. *)
  val requireSort : t * string -> sort_id

  (* `sortName (s, id)` returns the declared name of `id`.

     Raises: `LogicError` if `id` does not belong to `s`. *)
  val sortName : t * sort_id -> string

  (* `sorts s` returns all declared sort identifiers in deterministic declaration order. *)
  val sorts : t -> sort_id list

  (* `compareSort (a, b)` defines a deterministic total order on `sort_id`. *)
  val compareSort : sort_id * sort_id -> order

  (* `addSymbol (s, spec)` declares a typed symbol with optional theory properties and mixfix syntax.

     Raises: `LogicError` on duplicate name, unknown sort, arity/property mismatch, or invalid mixfix. *)
  val addSymbol : t * {
    name : string,
    argSorts : sort_id list,
    resultSort : sort_id,
    props : theory_prop list,
    syntax : syntax_spec option
  } -> t * symbol_id

  (* `setSyntax (s, id, syn)` attaches or replaces the mixfix syntax specification of `id`.

     Raises: `LogicError` if the hole count of `syn` does not match the arity of `id`. *)
  val setSyntax : t * symbol_id * syntax_spec -> t

  (* `findSymbol (s, name)` returns `SOME id` if symbol `name` is declared in `s`. *)
  val findSymbol : t * string -> symbol_id option

  (* `requireSymbol (s, name)` returns the `symbol_id` for `name` or raises `LogicError`. *)
  val requireSymbol : t * string -> symbol_id

  (* `symbolInfo (s, id)` returns the full declaration record of `id`.

     Raises: `LogicError` if `id` does not belong to `s`. *)
  val symbolInfo : t * symbol_id -> symbol_info

  (* `symbols s` returns all declared symbol identifiers in deterministic declaration order. *)
  val symbols : t -> symbol_id list

  (* `arity (s, id)` returns the number of arguments of `id`. *)
  val arity : t * symbol_id -> int

  (* `isCommutative (s, id)` reports whether `id` carries `Commutative`. *)
  val isCommutative : t * symbol_id -> bool

  (* `isAssociative (s, id)` reports whether `id` carries `Associative`. *)
  val isAssociative : t * symbol_id -> bool

  (* `isAc (s, id)` reports whether `id` carries both `Associative` and `Commutative`. *)
  val isAc : t * symbol_id -> bool

  (* `identityOf (s, id)` returns `SOME e` if `id` carries `Identity e`. *)
  val identityOf : t * symbol_id -> symbol_id option

  (* `isIdempotent (s, id)` reports whether `id` carries `Idempotent`. *)
  val isIdempotent : t * symbol_id -> bool

  (* `compareSymbol (a, b)` defines a deterministic total order on `symbol_id`. *)
  val compareSymbol : symbol_id * symbol_id -> order

  (* `infixSpec (tok, prec, assoc)` builds a binary infix mixfix spec `_ tok _`.

     Example: `length (#parts (infixSpec ("+", 50, AssocLeft))) = 3` *)
  val infixSpec : string * int * assoc -> syntax_spec

  (* `prefixSpec (tok, prec)` builds a unary prefix mixfix spec `tok _`. *)
  val prefixSpec : string * int -> syntax_spec

  (* `postfixSpec (tok, prec)` builds a unary postfix mixfix spec `_ tok`. *)
  val postfixSpec : string * int -> syntax_spec

  (* `outfixSpec (openTok, closeTok)` builds a unary closed outfix spec `openTok _ closeTok`. *)
  val outfixSpec : string * string -> syntax_spec

  (* `withUnicode (spec, toks)` attaches Unicode token aliases matching each `Token` in `spec`.

     Raises: `LogicError` if `length toks` does not match the number of `Token` parts in `spec`. *)
  val withUnicode : syntax_spec * string list -> syntax_spec

  (* `fingerprint s` returns a deterministic SHA-256 hex digest of signature `s`. *)
  val fingerprint : t -> string
end
```

### 2. `lib/logic/term_sig.sml` (`TERM`)

```sml
(* Binder-free many-sorted first-order terms, positions, equations, and
   substitutions for unification, rewriting, completion, and clausal ATP.

   Area: Logic *)
signature TERM =
sig
  (* First-order sorted variable identified by name, integer index, and sort. *)
  type var = {name : string, index : int, sort : Signature.sort_id}

  (* Binder-free many-sorted first-order term AST. *)
  datatype t =
      Var of var                           (* Sorted variable. *)
    | App of Signature.symbol_id * t list  (* Function or constant application `f(t1, ..., tn)`. *)

  (* Oriented or unoriented equational pair `lhs = rhs` of matching sorts. *)
  type equation = t * t

  (* Tree position as a 0-based child index path from the root (`[]` is root). *)
  type pos = int list

  (* Finite deterministic mapping from `var` to `t`. *)
  type subst

  (* Maximum nesting depth permitted in validated terms (`512`). *)
  val maxTermDepth : int

  (* Maximum total node count permitted in validated terms (`200000`). *)
  val maxTermNodes : int

  (* `mkVar (name, sort)` builds a variable with index `0` and sort `sort`.

     Example: `let val (_, i) = Signature.addSort (Signature.empty, "i") val v = mkVar ("x", i) in #index v = 0 end` *)
  val mkVar : string * Signature.sort_id -> var

  (* `mkConst sym` builds a nullary constant application `App (sym, [])`. *)
  val mkConst : Signature.symbol_id -> t

  (* `compareVar (a, b)` defines a deterministic total order on `var`. *)
  val compareVar : var * var -> order

  (* `compare (a, b)` defines a deterministic total order on `t`. *)
  val compare : t * t -> order

  (* `equal (a, b)` tests structural equality of two first-order terms. *)
  val equal : t * t -> bool

  (* `sortOf (sig0, tm)` checks well-sortedness of `tm` under `sig0` and returns its result sort.

     Raises: `Signature.LogicError` on arity/sort mismatch or depth/node-cap violation. *)
  val sortOf : Signature.t * t -> Signature.sort_id

  (* `validate (sig0, tm)` verifies well-sortedness and DoS depth/node bounds for `tm`.

     Raises: `Signature.LogicError` if `tm` is ill-sorted or exceeds resource limits. *)
  val validate : Signature.t * t -> unit

  (* `size tm` returns the total number of variable and application nodes in `tm`.

     Example: `let val (_, i) = Signature.addSort (Signature.empty, "i") in size (Var (mkVar ("x", i))) = 1 end` *)
  val size : t -> int

  (* `depth tm` returns the maximum root-to-leaf nesting depth of `tm`. *)
  val depth : t -> int

  (* `vars tm` returns all distinct variables occurring in `tm` in sorted order. *)
  val vars : t -> var list

  (* `isGround tm` returns `true` iff `tm` contains no variables. *)
  val isGround : t -> bool

  (* `occurs (v, tm)` returns `true` iff variable `v` occurs anywhere inside `tm`. *)
  val occurs : var * t -> bool

  (* `positions tm` returns all valid tree positions of `tm` in preorder. *)
  val positions : t -> pos list

  (* `nonVarPositions tm` returns all non-variable tree positions of `tm` in preorder. *)
  val nonVarPositions : t -> pos list

  (* `subtermAt (tm, p)` retrieves the subterm at position `p`.

     Raises: `Signature.LogicError` if `p` is out of bounds. *)
  val subtermAt : t * pos -> t

  (* `replaceAt (tm, p, replacement)` replaces the subterm at `p` with `replacement`.

     Raises: `Signature.LogicError` if `p` is out of bounds. *)
  val replaceAt : t * pos * t -> t

  (* The empty identity substitution. *)
  val emptySubst : subst

  (* `singletonSubst (v, tm)` builds a substitution mapping `v` to `tm`. *)
  val singletonSubst : var * t -> subst

  (* `substFromList bindings` builds a substitution from `(var * t)` pairs.

     Raises: `Signature.LogicError` on duplicate distinct bindings for the same variable. *)
  val substFromList : (var * t) list -> subst

  (* `substToList sub` returns the canonical sorted binding list of `sub`. *)
  val substToList : subst -> (var * t) list

  (* `substDomain sub` returns the sorted list of variables bound by `sub`. *)
  val substDomain : subst -> var list

  (* `lookupSubst (sub, v)` returns `SOME tm` if `v` is bound in `sub`. *)
  val lookupSubst : subst * var -> t option

  (* `extendSubst (sub, v, tm)` inserts or updates `v |-> tm` in `sub`. *)
  val extendSubst : subst * var * t -> subst

  (* `applySubst (sub, tm)` applies `sub` simultaneously to all variables in `tm`.

     Raises: `Signature.LogicError` if the result exceeds `maxTermNodes` or `maxTermDepth`. *)
  val applySubst : subst * t -> t

  (* `composeSubst (s2, s1)` computes `s2 o s1` such that `apply (s2 o s1, t) = apply (s2, apply (s1, t))`. *)
  val composeSubst : subst * subst -> subst

  (* `restrictSubst (sub, vs)` restricts `sub` to bindings whose variable is in `vs`. *)
  val restrictSubst : subst * var list -> subst

  (* `renameApart (avoidVars, tm)` renames all variables in `tm` disjoint from `avoidVars`. *)
  val renameApart : var list * t -> t * subst

  (* `isRenaming sub` returns `true` iff `sub` is a bijective variable-to-variable map. *)
  val isRenaming : subst -> bool

  (* `variant (a, b)` returns `true` iff `a` and `b` are equal up to bijective variable renaming. *)
  val variant : t * t -> bool
end
```

### 3. `lib/logic/ho_term_sig.sml` (`HO_TERM`)

```sml
(* Simply-typed higher-order signatures and locally nameless lambda terms
   supporting HOL, quantified FOL, lambda calculus, beta-eta normalization,
   and lossless embeddings from binder-free first-order terms.

   Area: Logic *)
signature HO_TERM =
sig
  (* Church simple type built over first-order base sorts and function arrows. *)
  datatype ty =
      Base of Signature.sort_id (* Base sort type (e.g. individuals `i` or booleans `o`). *)
    | Arrow of ty * ty          (* Right-associative function type `a -> b`. *)

  (* Opaque higher-order constant symbol identifier. *)
  eqtype ho_sym_id

  (* Free variable carrying display name, index, and simple type. *)
  type ho_var = {name : string, index : int, ty : ty}

  (* Metavariable (logic unification variable) for higher-order pattern unification. *)
  type meta_var = {name : string, index : int, ty : ty}

  (* Concrete binder notation specification (e.g. `forall x : i. P x`, `\x. t`). *)
  type binder_spec = {
    keyword : string,
    unicodeKeyword : string option,
    separator : string,
    precedence : int
  }

  (* Immutable declaration metadata for one higher-order constant. *)
  type ho_sym_info = {
    id : ho_sym_id,
    name : string,
    ty : ty,
    syntax : Signature.syntax_spec option,
    binder : binder_spec option
  }

  (* Immutable simply-typed higher-order signature extending a base `Signature.t`. *)
  type ho_sig

  (* Locally nameless higher-order term (de Bruijn indices for bound vars, named free/meta vars). *)
  datatype t =
      Bound of int                 (* Locally bound de Bruijn index (`0` = innermost lambda). *)
    | Free of ho_var               (* Named free variable. *)
    | Meta of meta_var             (* Logic metavariable solved by higher-order unification. *)
    | Const of ho_sym_id           (* Declared higher-order constant. *)
    | Lam of string * ty * t       (* Lambda abstraction carrying hint name, domain type, body. *)
    | App of t * t                 (* Curried higher-order application `f x`. *)

  (* Finite substitution over metavariables (`meta_var |-> t`). *)
  type meta_subst

  (* Maximum beta-reduction steps allowed in a single normalization call (`200000`). *)
  val maxBetaSteps : int

  (* `mkArrow (args, res)` folds `args` right-associatively into `a1 -> ... -> an -> res`.

     Example: `let val (_, i) = Signature.addSort (Signature.empty, "i") in mkArrow ([Base i], Base i) = Arrow (Base i, Base i) end` *)
  val mkArrow : ty list * ty -> ty

  (* `splitArrow ty` splits a curried arrow type into `(argTypes, finalResultType)`. *)
  val splitArrow : ty -> ty list * ty

  (* `compareTy (a, b)` defines a deterministic total order on `ty`. *)
  val compareTy : ty * ty -> order

  (* `fromFoSig foSig` lifts every sort and first-order symbol of `foSig` into a `ho_sig`. *)
  val fromFoSig : Signature.t -> ho_sig

  (* `foSig hs` returns the underlying first-order base signature of `hs`. *)
  val foSig : ho_sig -> Signature.t

  (* `addSort (hs, name)` adds a new base sort to `hs`. *)
  val addSort : ho_sig * string -> ho_sig * Signature.sort_id

  (* `addConst (hs, spec)` declares a higher-order constant with optional mixfix or binder syntax.

     Raises: `Signature.LogicError` on duplicate name, unknown sort, or invalid binder type. *)
  val addConst : ho_sig * {
    name : string,
    ty : ty,
    syntax : Signature.syntax_spec option,
    binder : binder_spec option
  } -> ho_sig * ho_sym_id

  (* `findConst (hs, name)` looks up a higher-order constant by name. *)
  val findConst : ho_sig * string -> ho_sym_id option

  (* `requireConst (hs, name)` returns the `ho_sym_id` for `name` or raises `Signature.LogicError`. *)
  val requireConst : ho_sig * string -> ho_sym_id

  (* `constInfo (hs, id)` returns the declaration metadata of `id`. *)
  val constInfo : ho_sig * ho_sym_id -> ho_sym_info

  (* `consts hs` returns all declared higher-order constants in declaration order. *)
  val consts : ho_sig -> ho_sym_id list

  (* `compareSym (a, b)` defines a deterministic total order on `ho_sym_id`. *)
  val compareSym : ho_sym_id * ho_sym_id -> order

  (* `compareVar (a, b)` defines a deterministic total order on `ho_var`. *)
  val compareVar : ho_var * ho_var -> order

  (* `compareMeta (a, b)` defines a deterministic total order on `meta_var`. *)
  val compareMeta : meta_var * meta_var -> order

  (* `mkApp (head, args)` builds left-associated curried application `((head a1) ... an)`. *)
  val mkApp : t * t list -> t

  (* `stripApp tm` decomposes left-associated applications into `(head, args)`. *)
  val stripApp : t -> t * t list

  (* `mkLam (binders, body)` abstracts free variables `binders` into nested `Lam` nodes. *)
  val mkLam : ho_var list * t -> t

  (* `openTerm (body, replacement)` replaces dangling `Bound 0` in `body` with `replacement`. *)
  val openTerm : t * t -> t

  (* `closeTerm (v, body)` abstracts free variable `v` in `body` into `Bound 0`. *)
  val closeTerm : ho_var * t -> t

  (* `alphaEqual (a, b)` tests alpha-equivalence ignoring lambda binder display hints.

     Example: `let val (_, i) = Signature.addSort (Signature.empty, "i") in alphaEqual (Lam ("x", Base i, Bound 0), Lam ("y", Base i, Bound 0)) end` *)
  val alphaEqual : t * t -> bool

  (* `typeOf (hs, tm)` checks simple well-typedness and local closure of `tm` under `hs`.

     Raises: `Signature.LogicError` on type mismatch, dangling `Bound`, or depth/size overflow. *)
  val typeOf : ho_sig * t -> ty

  (* `freeVars tm` returns sorted distinct free variables of `tm`. *)
  val freeVars : t -> ho_var list

  (* `metaVars tm` returns sorted distinct metavariables of `tm`. *)
  val metaVars : t -> meta_var list

  (* `substFree (v, replacement, tm)` performs capture-avoiding substitution `[v := replacement] tm`. *)
  val substFree : ho_var * t * t -> t

  (* The empty metavariable substitution. *)
  val emptyMetaSubst : meta_subst

  (* `extendMetaSubst (sub, mv, tm)` adds `mv |-> tm` to `sub`. *)
  val extendMetaSubst : meta_subst * meta_var * t -> meta_subst

  (* `lookupMetaSubst (sub, mv)` looks up `mv` in `sub`. *)
  val lookupMetaSubst : meta_subst * meta_var -> t option

  (* `metaSubstToList sub` returns the canonical sorted binding list of `sub`. *)
  val metaSubstToList : meta_subst -> (meta_var * t) list

  (* `applyMetaSubst (sub, tm)` applies `sub` to all metavariables in `tm`. *)
  val applyMetaSubst : meta_subst * t -> t

  (* `composeMetaSubst (s2, s1)` computes `s2 o s1` over metavariables. *)
  val composeMetaSubst : meta_subst * meta_subst -> meta_subst

  (* `betaNormalize {maxSteps} tm` reduces beta-redexes to normal form within `maxSteps`.

     Raises: `Signature.LogicError` if `maxSteps` or node limits are exceeded. *)
  val betaNormalize : {maxSteps : int} -> t -> t

  (* `betaEtaNormalize {maxSteps} (hs, tm)` computes the long/short beta-eta normal form of `tm`.

     Raises: `Signature.LogicError` if `tm` is ill-typed or exceeds `maxSteps`. *)
  val betaEtaNormalize : {maxSteps : int} -> ho_sig * t -> t

  (* `fromFoTerm (hs, tm)` losslessly embeds a first-order `Term.t` into `HoTerm.t`. *)
  val fromFoTerm : ho_sig * Term.t -> t

  (* `toFoTerm (hs, tm)` projects a binder-free first-order `HoTerm.t` back to `Term.t option`. *)
  val toFoTerm : ho_sig * t -> Term.t option
end
```

### 4. `lib/logic/mixfix_sig.sml` (`MIXFIX`)

```sml
(* General mixfix parser with precedence/associativity layers, ambiguity
   detection, ASCII/Unicode aliases, and parenthesis-minimal Pretty.doc
   printing for both first-order Term.t and higher-order HoTerm.t.

   Area: Logic *)
signature MIXFIX =
sig
  (* Output character mode for pretty-printing operators and binders. *)
  datatype print_mode =
      AsciiMode   (* Emit primary 7-bit ASCII operator tokens. *)
    | UnicodeMode (* Emit configured Unicode aliases where available. *)

  (* Printing layout options controlling line width and symbol notation. *)
  type print_options = {
    mode : print_mode,
    width : int,
    showTypes : bool
  }

  (* Source location span in 1-based line and column coordinates. *)
  type span = {line : int, col : int, endLine : int, endCol : int}

  (* Structured syntax or ambiguity diagnostic from mixfix parsing. *)
  datatype parse_error =
      SyntaxError of {span : span, message : string}         (* Lexical, unexpected token, or sort error. *)
    | AmbiguousParse of {span : span, readings : string list} (* Multiple distinct valid parses at equal precedence. *)
    | LimitExceeded of string                                 (* Token, chart, or AST DoS cap hit. *)

  (* Result of mixfix parsing: either a typed AST value or a structured diagnostic. *)
  datatype 'a parse_result =
      Parsed of 'a              (* Successful unambiguous parse. *)
    | ParseFailed of parse_error (* Lexical, syntax, ambiguity, sort, or DoS-cap error. *)

  (* Parser resource limits and variable-typing policy. *)
  type parse_options = {
    maxInputBytes : int,
    maxTokens : int,
    maxChartItems : int,
    defaultSort : Signature.sort_id option,
    varEnv : (string * Signature.sort_id) list
  }

  (* Higher-order parser options with typed free/metavariable environments. *)
  type ho_parse_options = {
    maxInputBytes : int,
    maxTokens : int,
    maxChartItems : int,
    defaultTy : HoTerm.ty option,
    freeEnv : (string * HoTerm.ty) list,
    metaEnv : (string * HoTerm.ty) list
  }

  (* Default printing options (`AsciiMode`, width `80`, `showTypes = false`). *)
  val defaultPrintOptions : print_options

  (* Default first-order parser options (`65536` bytes, `8192` tokens, `200000` chart items). *)
  val defaultParseOptions : parse_options

  (* Default higher-order parser options (`65536` bytes, `8192` tokens, `200000` chart items). *)
  val defaultHoParseOptions : ho_parse_options

  (* `formatError err` renders a human-readable diagnostic string for `err`. *)
  val formatError : parse_error -> string

  (* `parseTerm opts (sig0, input)` parses a first-order term under the mixfix grammar of `sig0`. *)
  val parseTerm : parse_options -> Signature.t * string -> Term.t parse_result

  (* `parseTermExn opts (sig0, input)` parses a first-order term or raises `Signature.LogicError`. *)
  val parseTermExn : parse_options -> Signature.t * string -> Term.t

  (* `parseEquation opts (sig0, input)` parses `lhs = rhs` into a sorted `Term.equation`. *)
  val parseEquation : parse_options -> Signature.t * string -> Term.equation parse_result

  (* `parseHoTerm opts (hs, input)` parses a higher-order term with mixfix, juxtaposition, and binders. *)
  val parseHoTerm : ho_parse_options -> HoTerm.ho_sig * string -> HoTerm.t parse_result

  (* `parseHoTermExn opts (hs, input)` parses a higher-order term or raises `Signature.LogicError`. *)
  val parseHoTermExn : ho_parse_options -> HoTerm.ho_sig * string -> HoTerm.t

  (* `docTerm opts (sig0, tm)` formats `tm` as a parenthesis-minimal `unit Pretty.doc`. *)
  val docTerm : print_options -> Signature.t * Term.t -> unit Pretty.doc

  (* `printTerm opts (sig0, tm)` renders `docTerm opts (sig0, tm)` at `#width opts`.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val v = Term.Var (Term.mkVar ("x", i)) in printTerm defaultPrintOptions (s, v) = "x" end` *)
  val printTerm : print_options -> Signature.t * Term.t -> string

  (* `printEquation opts (sig0, eq)` renders `lhs = rhs` using `opts`. *)
  val printEquation : print_options -> Signature.t * Term.equation -> string

  (* `docHoTerm opts (hs, tm)` formats a higher-order term as a `unit Pretty.doc`. *)
  val docHoTerm : print_options -> HoTerm.ho_sig * HoTerm.t -> unit Pretty.doc

  (* `printHoTerm opts (hs, tm)` renders `docHoTerm opts (hs, tm)` at `#width opts`. *)
  val printHoTerm : print_options -> HoTerm.ho_sig * HoTerm.t -> string
end
```

### 5. `lib/logic/universal_algebra_sig.sml` (`UNIVERSAL_ALGEBRA`)

```sml
(* Many-sorted Sigma-algebras, homomorphic term evaluation, finite countermodel
   checking and search, explainable congruence closure, and verifiable Birkhoff
   equational proof trees.

   Area: Logic *)
signature UNIVERSAL_ALGEBRA =
sig
  (* A finite many-sorted Sigma-algebra with carrier elements `0 .. size(s)-1` per sort. *)
  type finite_algebra

  (* Valuation mapping first-order variables to carrier indices of their sort. *)
  type env = (Term.var * int) list

  (* Counterexample valuation refuting an equation on a `finite_algebra`. *)
  type counterexample = {
    algebra : finite_algebra,
    assignment : env,
    lhsValue : int,
    rhsValue : int
  }

  (* Immutable ground congruence-closure state supporting explainable equality proofs. *)
  type cc_state

  (* Proof tree for ground equality derived by congruence closure. *)
  datatype cc_proof =
      CcRefl of Term.t                         (* Reflexivity `t = t`. *)
    | CcInput of int * Term.t * Term.t         (* Asserted ground equation `#idx: a = b`. *)
    | CcSym of cc_proof                        (* Symmetry `b = a` from `a = b`. *)
    | CcTrans of cc_proof * cc_proof           (* Transitivity `a = c` from `a = b` and `b = c`. *)
    | CcCong of Signature.symbol_id * cc_proof list (* Congruence `f(a1..an) = f(b1..bn)`. *)

  (* Explicit Birkhoff (1935) equational deduction proof tree over named axioms. *)
  datatype birkhoff_proof =
      BRefl of Term.t                                   (* Reflexivity `t = t`. *)
    | BSym of birkhoff_proof                            (* Symmetry `t = s` from `s = t`. *)
    | BTrans of birkhoff_proof * birkhoff_proof         (* Transitivity `s = u` from `s = t`, `t = u`. *)
    | BCong of Signature.symbol_id * birkhoff_proof list (* Congruence `f(s1..sn) = f(t1..tn)`. *)
    | BSubst of Term.subst * birkhoff_proof             (* Substitution instance `sigma(s) = sigma(t)`. *)
    | BAxiom of string * Term.equation                  (* Named equational axiom from the axiom set. *)

  (* Maximum total variable-assignment tuples checked in one finite evaluation (`500000`). *)
  val maxFiniteAssignments : int

  (* `makeFiniteAlgebra spec` builds a validated finite many-sorted Sigma-algebra.

     Raises: `Signature.LogicError` if any sort carrier is empty or any operation table has wrong shape. *)
  val makeFiniteAlgebra : {
    name : string,
    sign : Signature.t,
    carriers : (Signature.sort_id * string vector) list,
    operations : (Signature.symbol_id * (int list -> int)) list
  } -> finite_algebra

  (* `algebraName alg` returns the display name of `alg`. *)
  val algebraName : finite_algebra -> string

  (* `carrierSize (alg, sort)` returns the finite carrier cardinality of `sort` in `alg`. *)
  val carrierSize : finite_algebra * Signature.sort_id -> int

  (* `elementName (alg, sort, elem)` returns the printable name of carrier element `elem`. *)
  val elementName : finite_algebra * Signature.sort_id * int -> string

  (* `evalTerm (alg, env, tm)` evaluates `tm` homomorphically in `alg` under `env`.

     Raises: `Signature.LogicError` on unbound variable, out-of-range element, or ill-sorted term. *)
  val evalTerm : finite_algebra * env * Term.t -> int

  (* `checkEquationFinite (alg, eq)` checks whether `eq` holds universally in `alg`.

     Returns `NONE` if valid in `alg`, or `SOME counterexample` otherwise. *)
  val checkEquationFinite : finite_algebra * Term.equation -> counterexample option

  (* `findCountermodel spec` searches finite algebras up to `#maxDomainSize spec` refuting `#goal spec`.

     Finds a finite model satisfying all `#axioms spec` while falsifying `#goal spec`, within `#maxStates spec`. *)
  val findCountermodel : {
    sign : Signature.t,
    axioms : Term.equation list,
    goal : Term.equation,
    maxDomainSize : int,
    maxStates : int
  } -> counterexample option

  (* `ccEmpty sig0` creates an empty congruence-closure state over `sig0`. *)
  val ccEmpty : Signature.t -> cc_state

  (* `ccAssert (st, a, b)` asserts ground equation `a = b` and propagates congruences.

     Raises: `Signature.LogicError` if `a` and `b` are non-ground or have mismatched sorts. *)
  val ccAssert : cc_state * Term.t * Term.t -> cc_state

  (* `ccAreEqual (st, a, b)` tests whether `a = b` follows from asserted ground equations.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val (s, a) = Signature.addSymbol (s, {name = "a", argSorts = [], resultSort = i, props = [], syntax = NONE}) val (s, b) = Signature.addSymbol (s, {name = "b", argSorts = [], resultSort = i, props = [], syntax = NONE}) val st = ccAssert (ccEmpty s, Term.mkConst a, Term.mkConst b) in ccAreEqual (st, Term.mkConst b, Term.mkConst a) end` *)
  val ccAreEqual : cc_state * Term.t * Term.t -> bool

  (* `ccExplain (st, a, b)` returns `SOME proof` justifying `a = b` in `st`, or `NONE`. *)
  val ccExplain : cc_state * Term.t * Term.t -> cc_proof option

  (* `verifyCcProof (sig0, inputs, pf)` independently checks `pf` and returns its proved `(lhs, rhs)`.

     Raises: `Signature.LogicError` if any inference step in `pf` is invalid. *)
  val verifyCcProof : Signature.t * Term.equation vector * cc_proof -> Term.equation

  (* `verifyBirkhoffProof (sig0, axioms, pf)` checks `pf` against named `axioms` and returns `(lhs, rhs)`.

     Raises: `Signature.LogicError` if any Birkhoff rule application is ill-sorted or invalid. *)
  val verifyBirkhoffProof : Signature.t * (string * Term.equation) list * birkhoff_proof -> Term.equation
end
```

### 6. `lib/logic/term_order_sig.sml` (`TERM_ORDER`)

```sml
(* Reduction and simplification orders over first-order terms: Lexicographic
   Path Order (LPO), Knuth-Bendix Order (KBO) with weight-admissibility
   checking, and Multiset Path Order (MPO).

   Area: Logic *)
signature TERM_ORDER =
sig
  (* Strict partial precedence ordering on function symbols (earlier symbol has higher precedence). *)
  type precedence = Signature.symbol_id list

  (* Knuth-Bendix Order weights: positive variable weight `w0` and non-negative symbol weights. *)
  type kbo_weights = {
    varWeight : int,
    symbolWeights : (Signature.symbol_id * int) list,
    defaultWeight : int
  }

  (* Simplification order selection. *)
  datatype order_spec =
      Lpo of precedence                          (* Lexicographic Path Order over `precedence`. *)
    | Kbo of {precedence : precedence, weights : kbo_weights} (* Knuth-Bendix Order with admissible weights. *)
    | Mpo of precedence                          (* Multiset Path Order over `precedence`. *)

  (* Result of comparing two terms under a partial reduction order. *)
  datatype order_rel =
      Greater      (* `s > t` strictly in the reduction order. *)
    | Less         (* `s < t` strictly in the reduction order. *)
    | Equal        (* `s` and `t` are structurally equal (`s = t`). *)
    | Incomparable (* Neither `s >= t` nor `t >= s` holds for all ground instances. *)

  (* Orientation outcome for an equational pair `(lhs, rhs)`. *)
  datatype orient_result =
      OrientLR    (* Strictly orientable as `lhs -> rhs` (`lhs > rhs`). *)
    | OrientRL    (* Strictly orientable as `rhs -> lhs` (`rhs > lhs`). *)
    | Unorientable (* Equal or incomparable under the chosen order. *)

  (* `defaultKbo sig0` builds an admissible unit-weight KBO using declaration order as precedence. *)
  val defaultKbo : Signature.t -> order_spec

  (* `defaultLpo sig0` builds an LPO using declaration order as precedence. *)
  val defaultLpo : Signature.t -> order_spec

  (* `validateOrder (sig0, ord)` verifies well-formedness and KBO weight admissibility.

     Raises: `Signature.LogicError` if `w0 <= 0`, any weight is negative, or a unary weight-0 symbol is not maximal. *)
  val validateOrder : Signature.t * order_spec -> unit

  (* `compare (sig0, ord, s, t)` compares `s` and `t` under `ord`.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val (s, f) = Signature.addSymbol (s, {name = "f", argSorts = [i], resultSort = i, props = [], syntax = NONE}) val x = Term.Var (Term.mkVar ("x", i)) in compare (s, defaultKbo s, Term.App (f, [x]), x) = Greater end` *)
  val compare : Signature.t * order_spec * Term.t * Term.t -> order_rel

  (* `greater (sig0, ord, s, t)` returns `true` iff `s > t` strictly under `ord`. *)
  val greater : Signature.t * order_spec * Term.t * Term.t -> bool

  (* `orient (sig0, ord, (s, t))` checks whether `(s, t)` can be strictly oriented by `ord`. *)
  val orient : Signature.t * order_spec * Term.equation -> orient_result
end
```

### 7. `lib/logic/unify_sig.sml` (`UNIFY`)

```sml
(* Syntactic unification, matching, Plotkin anti-unification, E-unification
   modulo C, AC, AC1, and Boolean rings (Baader-Schulz combination), E-matching,
   and Miller L_lambda higher-order pattern unification.

   Area: Logic *)
signature UNIFY =
sig
  (* Resource budget preventing combinatorial explosion in finitary E-unification. *)
  type budget = {
    maxUnifiers : int,
    maxSteps : int,
    maxDiophantineBasis : int,
    maxTermNodes : int
  }

  (* Equational theory selection for E-unification and E-matching. *)
  datatype eq_theory =
      EmptyTheory (* Pure syntactic Robinson / Martelli-Montanari unification. *)
    | TheoryC     (* Commutative symbols declared in the signature. *)
    | TheoryAc    (* Associative-Commutative symbols declared in the signature. *)
    | TheoryAc1   (* AC symbols plus declared `Identity` constants. *)
    | TheoryBooleanRing of {
        xorSym : Signature.symbol_id,
        andSym : Signature.symbol_id,
        zeroSym : Signature.symbol_id,
        oneSym : Signature.symbol_id
      } (* Unitary Boolean ring unification (SVE / Lowenheim on Zhegalkin ANF). *)
    | CombinedTheory of eq_theory list (* Baader-Schulz combination of disjoint theories + free symbols. *)

  (* Outcome of finitary E-unification returning a complete (or budget-truncated) set of unifiers. *)
  datatype e_result =
      Unifiers of {unifiers : Term.subst list, truncated : bool} (* Minimal complete set of E-unifiers. *)
    | NotUnifiable                                               (* No E-unifier exists. *)

  (* Outcome of Miller L_lambda higher-order pattern unification. *)
  datatype ho_result =
      HoUnifiable of {
        subst : HoTerm.meta_subst,
        residualFlexFlex : (HoTerm.t * HoTerm.t) list
      } (* Single pattern MGU plus any deferred non-pattern flex-flex pairs. *)
    | HoNotUnifiable (* Rigid-rigid clash or occurs-check failure. *)

  (* Default E-unification budget (`1024` unifiers, `200000` steps, `4096` Diophantine basis vectors). *)
  val defaultBudget : budget

  (* `unify (sig0, s, t)` computes the syntactic MGU of `s` and `t` with occurs and sort checks.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val x = Term.Var (Term.mkVar ("x", i)) in Option.isSome (unify (s, x, x)) end` *)
  val unify : Signature.t * Term.t * Term.t -> Term.subst option

  (* `unifyList (sig0, eqs)` computes the simultaneous syntactic MGU of all pairs in `eqs`. *)
  val unifyList : Signature.t * Term.equation list -> Term.subst option

  (* `matchTerm (sig0, pattern, target)` finds `sigma` such that `applySubst (sigma, pattern) = target`. *)
  val matchTerm : Signature.t * Term.t * Term.t -> Term.subst option

  (* `antiUnify (sig0, s, t)` computes Plotkin's least general generalization `(lgg, subS, subT)`. *)
  val antiUnify : Signature.t * Term.t * Term.t -> Term.t * Term.subst * Term.subst

  (* `unifyModulo bdg (sig0, theory, eqs)` solves `eqs` modulo `theory` via Baader-Schulz combination. *)
  val unifyModulo : budget -> Signature.t * eq_theory * Term.equation list -> e_result

  (* `unifyC bdg (sig0, s, t)` computes a minimal complete set of C-unifiers of `s` and `t`. *)
  val unifyC : budget -> Signature.t * Term.t * Term.t -> e_result

  (* `unifyAc bdg (sig0, s, t)` computes a minimal complete set of AC-unifiers of `s` and `t`. *)
  val unifyAc : budget -> Signature.t * Term.t * Term.t -> e_result

  (* `unifyAc1 bdg (sig0, s, t)` computes a minimal complete set of AC1-unifiers of `s` and `t`. *)
  val unifyAc1 : budget -> Signature.t * Term.t * Term.t -> e_result

  (* `unifyBooleanRing spec (sig0, s, t)` computes the unitary MGU modulo Boolean ring axioms via SVE. *)
  val unifyBooleanRing : {
    xorSym : Signature.symbol_id,
    andSym : Signature.symbol_id,
    zeroSym : Signature.symbol_id,
    oneSym : Signature.symbol_id
  } -> Signature.t * Term.t * Term.t -> Term.subst option

  (* `matchModulo bdg (sig0, theory, pattern, target)` enumerates E-matchers of `pattern` to `target`. *)
  val matchModulo : budget -> Signature.t * eq_theory * Term.t * Term.t -> e_result

  (* `unifyHoPattern (hs, eqs)` solves higher-order equations via Miller L_lambda pattern unification. *)
  val unifyHoPattern : HoTerm.ho_sig * (HoTerm.t * HoTerm.t) list -> ho_result

  (* `verifySyntacticUnifier (sig0, eqs, sub)` checks that `sub` syntactically unifies every pair in `eqs`. *)
  val verifySyntacticUnifier : Signature.t * Term.equation list * Term.subst -> bool

  (* `verifyEUnifier (sig0, theory, eqs, sub)` checks that `sub` equates every pair in `eqs` modulo `theory`. *)
  val verifyEUnifier : Signature.t * eq_theory * Term.equation list * Term.subst -> bool

  (* `verifyHoUnifier (hs, eqs, sub)` checks beta-eta equality of every pair in `eqs` under `sub`. *)
  val verifyHoUnifier : HoTerm.ho_sig * (HoTerm.t * HoTerm.t) list * HoTerm.meta_subst -> bool
end
```

### 8. `lib/logic/rewrite_sig.sml` (`REWRITE`)

```sml
(* First-order and AC-modulo term rewriting systems (TRS), verifiable rewrite
   proof chains, critical pairs, and Newman local-confluence checks.

   Area: Logic *)
signature REWRITE =
sig
  (* Oriented rewrite rule `lhs -> rhs` with display identifier. *)
  type rule = {name : string, lhs : Term.t, rhs : Term.t}

  (* Term rewriting system consisting of a signature and oriented rules. *)
  type trs = {sign : Signature.t, rules : rule list}

  (* Single reduction step at position `pos` applying `ruleName` under `subst`. *)
  type rewrite_step = {
    ruleName : string,
    pos : Term.pos,
    subst : Term.subst,
    moduloAc : bool,
    result : Term.t
  }

  (* Independently checkable rewrite derivation `start ->* finish`. *)
  type rewrite_proof = {
    start : Term.t,
    steps : rewrite_step list,
    finish : Term.t
  }

  (* Redex selection strategy for deterministic normalization. *)
  datatype strategy =
      Innermost (* Leftmost-innermost (call-by-value) reduction. *)
    | Outermost (* Leftmost-outermost (call-by-name) reduction. *)

  (* Critical pair `(left, right)` arising from overlapping two rules at `pos`. *)
  type critical_pair = {
    outerRule : string,
    innerRule : string,
    pos : Term.pos,
    peak : Term.t,
    left : Term.t,
    right : Term.t
  }

  (* Step and term-size budget guarding potentially non-terminating rewrite systems. *)
  type rewrite_budget = {maxSteps : int, maxTermNodes : int}

  (* Default rewrite budget (`10000` steps, `50000` term nodes). *)
  val defaultBudget : rewrite_budget

  (* `validateTrs trs` checks sort consistency and that every RHS variable occurs in its LHS.

     Raises: `Signature.LogicError` if any rule is ill-sorted, has variable LHS, or introduces extra RHS vars. *)
  val validateTrs : trs -> unit

  (* `step strat (trs, tm)` performs one reduction step on `tm` using `strat`. *)
  val step : strategy -> trs * Term.t -> rewrite_step option

  (* `normalize bdg strat (trs, tm)` reduces `tm` to normal form and returns a verifiable proof chain.

     Raises: `Signature.LogicError` if `maxSteps` or `maxTermNodes` is exceeded.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val x = Term.Var (Term.mkVar ("x", i)) val pf = normalize defaultBudget Innermost ({sign = s, rules = []}, x) in Term.equal (#finish pf, x) end` *)
  val normalize : rewrite_budget -> strategy -> trs * Term.t -> rewrite_proof

  (* `normalizeAc bdg (trs, tm)` reduces `tm` to normal form modulo declared C/AC symbols.

     Raises: `Signature.LogicError` if `maxSteps` or `maxTermNodes` is exceeded. *)
  val normalizeAc : rewrite_budget -> trs * Term.t -> rewrite_proof

  (* `verifyRewriteProof (trs, pf)` independently verifies every reduction step in `pf`. *)
  val verifyRewriteProof : trs * rewrite_proof -> bool

  (* `criticalPairs trs` computes all nontrivial critical pairs between rules of `trs`. *)
  val criticalPairs : trs -> critical_pair list

  (* `acCriticalPairs bdg trs` computes AC-critical pairs (with extended rules) modulo declared AC symbols. *)
  val acCriticalPairs : Unify.budget -> trs -> critical_pair list

  (* `isLocallyConfluent bdg trs` tests joinability of all critical pairs of `trs`. *)
  val isLocallyConfluent : rewrite_budget -> trs -> {
    joinable : bool,
    unjoined : critical_pair list
  }

  (* `checkConfluenceByNewman bdg (trs, ord)` verifies termination under `ord` and local confluence. *)
  val checkConfluenceByNewman : rewrite_budget -> trs * TermOrder.order_spec -> {
    terminatingUnderOrder : bool,
    locallyConfluent : bool,
    confluent : bool
  }
end
```

### 9. `lib/logic/completion_sig.sml` (`COMPLETION`)

```sml
(* Equational completion procedures: Classic Knuth-Bendix (with step-level
   abstract KB rules), Huet's (1981) fair inter-reducing completion, Ordered /
   Unfailing Completion (Bachmair-Dershowitz-Plaisted), and Peterson-Stickel
   AC-Completion, with verifiable equational proof chains.

   Area: Logic *)
signature COMPLETION =
sig
  (* Resource bounds preventing runaway completion on non-convergent theories. *)
  type budget = {
    maxIterations : int,
    maxRules : int,
    maxEquations : int,
    maxTermNodes : int,
    rewriteSteps : int
  }

  (* Abstract Knuth-Bendix (1970) / Bachmair-Dershowitz inference step tag. *)
  datatype kb_step_kind =
      Deduce   (* Add critical pair `s = t` from existing rules to equations `E`. *)
    | Orient   (* Orient equation `s = t` into a rule `s -> t` or `t -> s` using `ord`. *)
    | Delete   (* Remove trivial identity `s = s` from `E`. *)
    | Simplify (* Normalize an equation in `E` using current rules `R`. *)
    | Compose  (* Normalize a rule's right-hand side using `R`. *)
    | Collapse (* Reduce a rule's left-hand side by another rule and move to `E`. *)

  (* Explicit intermediate state `(equations, rules)` for step-by-step abstract KB tracing. *)
  type kb_state = {
    sign : Signature.t,
    order : TermOrder.order_spec,
    equations : Term.equation list,
    rules : Rewrite.rule list
  }

  (* Checkable proof of `lhs =_E rhs` via joinable rewrite chains or ordered equational steps. *)
  datatype eq_proof =
      JoinProof of {
        lhs : Term.t,
        rhs : Term.t,
        joinTerm : Term.t,
        leftProof : Rewrite.rewrite_proof,
        rightProof : Rewrite.rewrite_proof
      } (* Direct valley proof `lhs ->* joinTerm <-* rhs` under convergent `R`. *)
    | OrderedChain of {
        lhs : Term.t,
        rhs : Term.t,
        steps : (Term.t * string * bool * Term.pos * Term.subst * Term.t) list
      } (* Symmetric chain of rule/equation steps `(from, label, forward, pos, subst, to)`. *)

  (* Outcome of Knuth-Bendix, Huet, Ordered, or Peterson-Stickel AC completion. *)
  datatype completion_result =
      Convergent of {
        rules : Rewrite.rule list,
        unorientable : Term.equation list,
        iterations : int
      } (* Saturated convergent (or ground-convergent ordered/AC) system. *)
    | FailedUnorientable of {
        equation : Term.equation,
        rules : Rewrite.rule list,
        iterations : int
      } (* Classic KB or Huet encountered an equation unorientable under `ord`. *)
    | BudgetExhausted of {
        rules : Rewrite.rule list,
        pendingEquations : Term.equation list,
        iterations : int,
        reason : string
      } (* Stopped cleanly upon reaching a configured resource limit. *)

  (* Default completion budget (`2000` iterations, `256` rules, `1024` equations, `50000` nodes). *)
  val defaultBudget : budget

  (* `kbStep st` executes one abstract Knuth-Bendix inference step, returning `SOME (kind, st')` or `NONE`. *)
  val kbStep : kb_state -> (kb_step_kind * kb_state) option

  (* `classicKnuthBendix bdg (sig0, ord, eqs)` runs classic Knuth-Bendix completion on `eqs`.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") in case classicKnuthBendix defaultBudget (s, TermOrder.defaultKbo s, []) of Convergent {rules, ...} => null rules | _ => false end` *)
  val classicKnuthBendix : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result

  (* `huetCompletion bdg (sig0, ord, eqs)` runs Huet's (1981) fair marked/unmarked completion algorithm. *)
  val huetCompletion : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result

  (* `orderedCompletion bdg (sig0, ord, eqs)` runs Bachmair-Dershowitz-Plaisted unfailing completion. *)
  val orderedCompletion : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result

  (* `petersonStickelAcCompletion bdg (sig0, ord, eqs)` runs AC-completion modulo declared AC symbols. *)
  val petersonStickelAcCompletion : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result

  (* `proveEquational bdg spec` attempts to prove `#goal spec` and returns a checkable `eq_proof`. *)
  val proveEquational : budget -> {
    sign : Signature.t,
    order : TermOrder.order_spec,
    axioms : Term.equation list,
    goal : Term.equation,
    useOrdered : bool,
    moduloAc : bool
  } -> eq_proof option

  (* `verifyEqProof (sig0, rules, unorientable, pf)` independently checks `pf` against the system. *)
  val verifyEqProof : Signature.t * Rewrite.rule list * Term.equation list * eq_proof -> bool
end
```

### 10. `lib/logic/sat_sig.sml` (`SAT`)

```sml
(* Efficient propositional logic representations and solvers: Tseitin and
   standard CNF, DIMACS codec, classic DPLL, production CDCL (2-watched
   literals, 1-UIP, VSIDS, RUP proofs), and canonical hash-consed ROBDDs.

   Area: Logic *)
signature SAT =
sig
  (* Signed integer literal (`+k` for variable `k >= 1`, `~k` for negation of `k`). *)
  type lit = int

  (* Disjunctive clause of signed literals. *)
  type clause = lit vector

  (* Compact propositional CNF formula with `numVars` and `clauses`. *)
  type cnf = {numVars : int, clauses : clause vector}

  (* Satisfying Boolean assignment mapping variable index `1..numVars` to `bool`. *)
  type model = (int * bool) list

  (* Checkable Reverse Unit Propagation (RUP) clause-addition refutation proof for UNSAT. *)
  type rup_proof = {lemmas : clause list}

  (* Explicit binary-splitting & unit-propagation refutation tree emitted by classic DPLL. *)
  datatype dpll_proof =
      DpllConflict of int                                   (* Input clause index falsified under assignment. *)
    | DpllUnit of lit * int * dpll_proof                    (* Forced unit literal from clause index. *)
    | DpllSplit of int * dpll_proof * dpll_proof            (* Case split on variable: true branch, false branch. *)

  (* Solver resource caps preventing exponential blowup on hard instances. *)
  type solver_budget = {maxConflicts : int, maxDecisions : int}

  (* CDCL solver verdict with verifiable model or RUP refutation proof. *)
  datatype cdcl_result =
      CdclSat of model
    | CdclUnsat of rup_proof
    | CdclUnknown of string

  (* DPLL solver verdict with verifiable model or explicit DPLL refutation tree. *)
  datatype dpll_result =
      DpllSat of model
    | DpllUnsat of dpll_proof
    | DpllUnknown of string

  (* Mutable hash-consed Reduced Ordered Binary Decision Diagram manager with node cap. *)
  type bdd_mgr

  (* Opaque canonical ROBDD node handle belonging to a `bdd_mgr`. *)
  eqtype bdd_node

  (* Binary Boolean operator for `bddApply`. *)
  datatype bdd_op =
      BddAnd  (* Conjunction `a /\ b`. *)
    | BddOr   (* Disjunction `a \/ b`. *)
    | BddXor  (* Exclusive-or `a (+) b`. *)
    | BddImpl (* Implication `a -> b`. *)
    | BddIff  (* Biconditional `a <-> b`. *)

  (* Propositional signature-symbol mapping for lossless `Term.t <-> Cnf/Bdd` conversion. *)
  type prop_encoding = {
    sign : Signature.t,
    propSort : Signature.sort_id,
    topSym : Signature.symbol_id option,
    botSym : Signature.symbol_id option,
    notSym : Signature.symbol_id,
    andSym : Signature.symbol_id,
    orSym : Signature.symbol_id,
    xorSym : Signature.symbol_id option,
    implSym : Signature.symbol_id option,
    iffSym : Signature.symbol_id option
  }

  (* Default SAT solver budget (`100000` conflicts, `500000` decisions). *)
  val defaultBudget : solver_budget

  (* Maximum clauses permitted by `parseDimacs` (`1000000`). *)
  val maxDimacsClauses : int

  (* `validateCnf cnf` verifies variable bounds `1 <= |lit| <= numVars`.

     Raises: `Signature.LogicError` on zero literal or out-of-range variable index. *)
  val validateCnf : cnf -> unit

  (* `parseDimacs text` parses a standard DIMACS CNF string into `cnf`.

     Raises: `Signature.LogicError` on malformed header, out-of-range variable, or size cap exceeded. *)
  val parseDimacs : string -> cnf

  (* `toDimacs cnf` formats `cnf` in canonical DIMACS CNF text format. *)
  val toDimacs : cnf -> string

  (* `tseitinFromTerm (enc, tm)` converts a propositional `Term.t` to equisatisfiable CNF + var table. *)
  val tseitinFromTerm : prop_encoding * Term.t -> cnf * (Term.var * int) list

  (* `cnfToTerm (enc, varNames, cnf)` converts `cnf` back into a propositional `Term.t`. *)
  val cnfToTerm : prop_encoding * (int * Term.var) list * cnf -> Term.t

  (* `solveDpll bdg cnf` runs classic DPLL (unit propagation + pure literal) returning model or proof.

     Example: `case solveDpll defaultBudget {numVars = 1, clauses = Vector.fromList [Vector.fromList [1], Vector.fromList [~1]]} of DpllUnsat _ => true | _ => false` *)
  val solveDpll : solver_budget -> cnf -> dpll_result

  (* `solveCdcl bdg cnf` runs CDCL (2-watched literals, 1-UIP, VSIDS, Luby restarts, RUP proof). *)
  val solveCdcl : solver_budget -> cnf -> cdcl_result

  (* `verifyModel (cnf, m)` independently checks that `m` satisfies every clause of `cnf`. *)
  val verifyModel : cnf * model -> bool

  (* `verifyRupProof (cnf, pf)` independently verifies every RUP lemma in `pf` down to empty clause. *)
  val verifyRupProof : cnf * rup_proof -> bool

  (* `verifyDpllProof (cnf, pf)` independently verifies a `dpll_proof` refutation tree against `cnf`. *)
  val verifyDpllProof : cnf * dpll_proof -> bool

  (* `newBddMgr {maxNodes}` allocates a hash-consed ROBDD manager capped at `maxNodes`. *)
  val newBddMgr : {maxNodes : int} -> bdd_mgr

  (* `bddFalse mgr` returns the canonical false ROBDD terminal node. *)
  val bddFalse : bdd_mgr -> bdd_node

  (* `bddTrue mgr` returns the canonical true ROBDD terminal node. *)
  val bddTrue : bdd_mgr -> bdd_node

  (* `bddVar (mgr, varIdx)` returns the canonical ROBDD node for positive variable `varIdx >= 1`. *)
  val bddVar : bdd_mgr * int -> bdd_node

  (* `bddNot (mgr, n)` returns the ROBDD negation of `n`. *)
  val bddNot : bdd_mgr * bdd_node -> bdd_node

  (* `bddApply (mgr, oper, a, b)` computes the canonical ROBDD for `oper(a, b)`. *)
  val bddApply : bdd_mgr * bdd_op * bdd_node * bdd_node -> bdd_node

  (* `bddRestrict (mgr, n, varIdx, value)` computes Shannon cofactor `n[varIdx := value]`. *)
  val bddRestrict : bdd_mgr * bdd_node * int * bool -> bdd_node

  (* `bddExists (mgr, n, varIdx)` existentially quantifies `varIdx` out of `n`. *)
  val bddExists : bdd_mgr * bdd_node * int -> bdd_node

  (* `bddForall (mgr, n, varIdx)` universally quantifies `varIdx` out of `n`. *)
  val bddForall : bdd_mgr * bdd_node * int -> bdd_node

  (* `bddEquiv (a, b)` tests exact semantic equivalence in O(1) via canonical ROBDD identity. *)
  val bddEquiv : bdd_node * bdd_node -> bool

  (* `bddSatCount (mgr, n, numVars)` counts all satisfying assignments over `1..numVars` using `IntInf`. *)
  val bddSatCount : bdd_mgr * bdd_node * int -> IntInf.int

  (* `bddAnySat (mgr, n)` returns `SOME assignment` satisfying `n`, or `NONE` if `n` is false. *)
  val bddAnySat : bdd_mgr * bdd_node -> model option

  (* `bddFromTerm (mgr, enc, tm)` compiles a propositional `Term.t` into a canonical ROBDD + var map. *)
  val bddFromTerm : bdd_mgr * prop_encoding * Term.t -> bdd_node * (Term.var * int) list

  (* `bddToTerm (mgr, enc, varMap, n)` reads an ROBDD back into a propositional `Term.t`. *)
  val bddToTerm : bdd_mgr * prop_encoding * (int * Term.var) list * bdd_node -> Term.t

  (* `bddNodeCount mgr` returns the total number of unique nodes currently allocated in `mgr`. *)
  val bddNodeCount : bdd_mgr -> int
end
```

### 11. `lib/logic/fol_sig.sml` (`FOL`)

```sml
(* First-order logic with and without equality: Prenex/Skolem clausification,
   TPTP CNF/FOF subset codec, pure binary resolution, and Given-Clause Ordered
   Resolution & Superposition with independently checkable refutation DAGs.

   Area: Logic *)
signature FOL =
sig
  (* First-order atomic formula: predicate application or built-in equality. *)
  datatype atom =
      Pred of Signature.symbol_id * Term.t list (* Predicate symbol applied to sorted first-order terms. *)
    | Eq of Term.t * Term.t                     (* Built-in equality `s = t` of matching sorts. *)

  (* Signed first-order literal (`positive = true` for `A`, `false` for `~A`). *)
  type literal = {positive : bool, atom : atom}

  (* First-order formula with universal and existential quantifiers. *)
  datatype formula =
      FTrue                                 (* Logical truth `top`. *)
    | FFalse                                (* Logical falsehood `bot`. *)
    | FAtom of atom                         (* Atomic predicate or equality formula. *)
    | FNot of formula                       (* Negation `~phi`. *)
    | FAnd of formula * formula             (* Conjunction `phi /\ psi`. *)
    | FOr of formula * formula              (* Disjunction `phi \/ psi`. *)
    | FImpl of formula * formula            (* Implication `phi -> psi`. *)
    | FIff of formula * formula             (* Biconditional `phi <-> psi`. *)
    | FForall of Term.var * formula         (* Universal quantification `forall x : s. phi`. *)
    | FExists of Term.var * formula         (* Existential quantification `exists x : s. phi`. *)

  (* Clausal disjunction of universally quantified first-order literals. *)
  type clause = {id : int, literals : literal list}

  (* Set of clauses together with their (possibly Skolem-extended) signature. *)
  type clause_set = {sign : Signature.t, clauses : clause list}

  (* Inference justification for one step inside a checkable FOL refutation DAG. *)
  datatype justification =
      JInput of string                             (* Named input or clausified problem axiom/goal. *)
    | JResolution of int * int * int * int * Term.subst (* Binary resolution on parent IDs, lit indices, MGU. *)
    | JFactor of int * int * int * Term.subst      (* Positive/negative factoring of two literals in one clause. *)
    | JSuperposition of {
        fromId : int,
        fromLit : int,
        fromLtr : bool,
        intoId : int,
        intoLit : int,
        pos : Term.pos,
        subst : Term.subst
      } (* Ordered paramodulation / superposition of equality into a target literal. *)
    | JEqResolution of int * int * Term.subst      (* Equality resolution eliminating `s != t` via MGU. *)
    | JEqFactor of int * int * int * Term.subst    (* Equality factoring on two positive equations. *)
    | JDemodulate of int * int * Term.pos * Term.subst (* Equational simplification by a unit equation. *)

  (* One node in a linearised refutation proof DAG deriving `clause`. *)
  type proof_step = {clause : clause, why : justification}

  (* Complete refutation proof whose final step derives the empty clause `[]`. *)
  type refutation_proof = {
    sign : Signature.t,
    steps : proof_step vector
  }

  (* First-order theorem-proving calculus selection. *)
  datatype prover_mode =
      PureBinaryResolution (* Textbook equality-free binary resolution + factoring. *)
    | OrderedResolution    (* Ordered resolution with KBO/LPO literal selection and subsumption. *)
    | Superposition        (* Full Given-Clause Ordered Resolution + Superposition for equality. *)

  (* Resource limits guarding the semi-decidable saturation loop. *)
  type prover_budget = {
    maxGivenClauses : int,
    maxClauses : int,
    maxClauseLiterals : int,
    maxTermNodes : int
  }

  (* Saturation or refutation verdict returned by `prove`. *)
  datatype prove_result =
      Refuted of refutation_proof         (* Derived empty clause with checkable proof DAG. *)
    | Saturated of clause_set             (* Saturated without deriving empty clause (satisfiable). *)
    | BudgetExhausted of {
        processedCount : int,
        reason : string
      } (* Stopped cleanly upon hitting a resource limit. *)

  (* Higher-order symbol encoding connecting `HoTerm.t` to `FOL.formula`. *)
  type ho_fol_encoding = {
    hoSig : HoTerm.ho_sig,
    propSort : Signature.sort_id,
    topSym : HoTerm.ho_sym_id,
    botSym : HoTerm.ho_sym_id,
    notSym : HoTerm.ho_sym_id,
    andSym : HoTerm.ho_sym_id,
    orSym : HoTerm.ho_sym_id,
    implSym : HoTerm.ho_sym_id,
    iffSym : HoTerm.ho_sym_id,
    forallSyms : (Signature.sort_id * HoTerm.ho_sym_id) list,
    existsSyms : (Signature.sort_id * HoTerm.ho_sym_id) list,
    eqSyms : (Signature.sort_id * HoTerm.ho_sym_id) list
  }

  (* Default FOL prover budget (`2000` given clauses, `20000` kept clauses, `64` literals/clause). *)
  val defaultBudget : prover_budget

  (* `clausify (sig0, formulas)` converts `formulas` via Prenex + Skolemization to a `clause_set`.

     Example: `let val (s, b) = Signature.addSort (Signature.empty, "o") val (s, p) = Signature.addSymbol (s, {name = "p", argSorts = [], resultSort = b, props = [], syntax = NONE}) val cs = clausify (s, [FAtom (Pred (p, [])), FNot (FAtom (Pred (p, [])))]) in length (#clauses cs) = 2 end` *)
  val clausify : Signature.t * formula list -> clause_set

  (* `fromHoTerm (enc, tm)` converts a quantified `HoTerm.t` sentence into a `FOL.formula`. *)
  val fromHoTerm : ho_fol_encoding * HoTerm.t -> formula

  (* `toHoTerm (enc, phi)` converts a `FOL.formula` back into a `HoTerm.t`. *)
  val toHoTerm : ho_fol_encoding * formula -> HoTerm.t

  (* `parseTptp text` parses a TPTP CNF/FOF problem string into signature, axioms, and negated conjecture.

     Raises: `Signature.LogicError` on syntax error or size limit violation. *)
  val parseTptp : string -> {
    sign : Signature.t,
    axioms : (string * formula) list,
    conjecture : (string * formula) option
  }

  (* `toTptp spec` formats formulas in standard TPTP FOF syntax. *)
  val toTptp : {
    sign : Signature.t,
    axioms : (string * formula) list,
    conjecture : (string * formula) option
  } -> string

  (* `prove bdg spec` runs the selected FOL prover on `#clauses spec` and returns a `prove_result`. *)
  val prove : prover_budget -> {
    mode : prover_mode,
    order : TermOrder.order_spec,
    clauses : clause_set
  } -> prove_result

  (* `proveEntailment bdg spec` clausifies `axioms @ [FNot goal]` and searches for a refutation. *)
  val proveEntailment : prover_budget -> {
    sign : Signature.t,
    mode : prover_mode,
    order : TermOrder.order_spec,
    axioms : formula list,
    goal : formula
  } -> prove_result

  (* `verifyRefutation (inputClauses, pf)` independently checks every inference in `pf` to `[]`. *)
  val verifyRefutation : clause_set * refutation_proof -> bool
end
```

### 12. `lib/logic/modal_sig.sml` (`MODAL`)

```sml
(* Propositional and multi-modal logics (K, T, D, B, K4, S4, S5, K_n):
   Kripke semantic tableaux with subset/ancestor blocking returning closed
   proofs or finite Kripke countermodels, plus Standard Translation to FOL.

   Area: Logic *)
signature MODAL =
sig
  (* Modal frame condition / axiom system. *)
  datatype logic_system =
      SysK      (* Minimal normal modal logic (arbitrary Kripke frames). *)
    | SysT      (* Reflexive frames (`[]p -> p`). *)
    | SysD      (* Serial frames (`[]p -> <>p`, deontic logic). *)
    | SysB      (* Reflexive + symmetric frames (`p -> []<>p`). *)
    | SysK4     (* Transitive frames (`[]p -> [][]p`). *)
    | SysS4     (* Reflexive + transitive frames (preorder). *)
    | SysS5     (* Reflexive + symmetric + transitive frames (equivalence). *)
    | SysMultiK (* Multi-agent normal modal logic `K_n` with labelled relations `R_a`. *)

  (* Propositional / multi-modal formula AST (agent label `""` for mono-modal). *)
  datatype formula =
      MTop                         (* Truth `top`. *)
    | MBot                         (* Falsehood `bot`. *)
    | MVar of string               (* Atomic propositional variable. *)
    | MNot of formula              (* Negation `~phi`. *)
    | MAnd of formula * formula    (* Conjunction `phi /\ psi`. *)
    | MOr of formula * formula     (* Disjunction `phi \/ psi`. *)
    | MImpl of formula * formula   (* Implication `phi -> psi`. *)
    | MIff of formula * formula    (* Biconditional `phi <-> psi`. *)
    | MBox of string * formula     (* Necessity `[agent] phi` (`[] phi` when agent is `""`). *)
    | MDiamond of string * formula (* Possibility `<agent> phi` (`<> phi` when agent is `""`). *)

  (* Explicit finite Kripke countermodel `(worlds, edges, valuation, rootWorld)`. *)
  type kripke_model = {
    worlds : int list,
    relations : (string * int * int) list,
    valuation : (int * string list) list,
    rootWorld : int
  }

  (* Explicit closed semantic tableau proof tree justifying modal validity. *)
  datatype tableau_proof =
      TClosed of {world : int, atom : string}         (* Contradiction `w : p` and `w : ~p` (or `bot`). *)
    | TAlpha of string * tableau_proof                (* Single-branch alpha/box/frame rule step. *)
    | TBeta of string * tableau_proof * tableau_proof (* Two-branch beta split step. *)
    | TBlocked of {world : int, ancestor : int}       (* Ancestor-blocked loop branch in K4/S4/S5. *)

  (* Resource limits guarding modal tableau branch/world expansion. *)
  type tableau_budget = {maxWorlds : int, maxNodes : int, maxDepth : int}

  (* Decision verdict for modal validity `|= phi`. *)
  datatype decide_result =
      Valid of tableau_proof         (* Formula is valid in all frames of `logic_system`. *)
    | Countermodel of kripke_model   (* Explicit finite Kripke model falsifying `phi` at `rootWorld`. *)
    | BudgetExhausted of string      (* Stopped cleanly upon reaching a tableau budget cap. *)

  (* Signature-symbol mapping for lossless `Term.t <-> Modal.formula` conversion. *)
  type modal_encoding = {
    sign : Signature.t,
    propSort : Signature.sort_id,
    topSym : Signature.symbol_id option,
    botSym : Signature.symbol_id option,
    notSym : Signature.symbol_id,
    andSym : Signature.symbol_id,
    orSym : Signature.symbol_id,
    implSym : Signature.symbol_id option,
    iffSym : Signature.symbol_id option,
    boxSyms : (string * Signature.symbol_id) list,
    diamondSyms : (string * Signature.symbol_id) list
  }

  (* Default modal tableau budget (`256` worlds, `50000` nodes, depth `256`). *)
  val defaultBudget : tableau_budget

  (* `fromTerm (enc, tm)` converts a modal `Term.t` into a `Modal.formula`. *)
  val fromTerm : modal_encoding * Term.t -> formula

  (* `toTerm (enc, phi)` converts a `Modal.formula` back into a `Term.t`. *)
  val toTerm : modal_encoding * formula -> Term.t

  (* `evalKripke (model, world, phi)` evaluates `phi` at `world` in `model`. *)
  val evalKripke : kripke_model * int * formula -> bool

  (* `verifyFrame (sys, model)` checks that `model`'s accessibility relation satisfies `sys`. *)
  val verifyFrame : logic_system * kripke_model -> bool

  (* `verifyCountermodel (sys, phi, model)` verifies `model` satisfies `sys` and falsifies `phi`. *)
  val verifyCountermodel : logic_system * formula * kripke_model -> bool

  (* `decide bdg (sys, phi)` decides validity of `phi` in `sys`, returning proof or countermodel.

     Example: `case decide defaultBudget (SysT, MImpl (MBox ("", MVar "p"), MVar "p")) of Valid _ => true | _ => false` *)
  val decide : tableau_budget -> logic_system * formula -> decide_result

  (* `decideSatisfiable bdg (sys, phi)` tests satisfiability of `phi` in `sys` via `decide` on `MNot phi`. *)
  val decideSatisfiable : tableau_budget -> logic_system * formula -> kripke_model option

  (* `verifyTableauProof (sys, phi, pf)` checks structural validity of closed tableau `pf`. *)
  val verifyTableauProof : logic_system * formula * tableau_proof -> bool

  (* `standardTranslation (sys, phi)` translates `(sys, phi)` into a FOL entailment problem. *)
  val standardTranslation : logic_system * formula -> {
    sign : Signature.t,
    frameAxioms : Fol.formula list,
    translatedGoal : Fol.formula
  }
end
```

### 13. `lib/logic/groebner_sig.sml` (`COEFF_FIELD`, `GROEBNER`, `PrimeFieldFn`, `GroebnerFn`)

```sml
(* Exact coefficient field abstraction, multivariate polynomial rings, and
   Buchberger's Groebner basis algorithm with Gebauer-Moller criteria, Sugar
   selection, reduced bases, cofactor certificates, and ideal operations.

   Area: Logic *)
signature COEFF_FIELD =
sig
  (* Exact field element type. *)
  eqtype t

  (* Additive identity `0`. *)
  val zero : t

  (* Multiplicative identity `1`. *)
  val one : t

  (* `fromInt n` embeds integer `n` into the field.

     Example: `isZero (fromInt 0)` *)
  val fromInt : IntInf.int -> t

  (* `isZero x` returns `true` iff `x = zero`. *)
  val isZero : t -> bool

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `inv a` returns the multiplicative inverse `a^-1`.

     Raises: `Signature.LogicError` if `a = zero`. *)
  val inv : t -> t

  (* `divF (a, b)` returns `a * inv b`.

     Raises: `Signature.LogicError` if `b = zero`. *)
  val divF : t * t -> t

  (* `toString a` renders `a` in canonical ASCII form. *)
  val toString : t -> string

  (* `compare (a, b)` defines a deterministic total order on field elements. *)
  val compare : t * t -> order
end

(* Multivariate polynomial arithmetic and Buchberger's Groebner basis engine
   parameterized over an exact `COEFF_FIELD`.

   Area: Logic *)
signature GROEBNER =
sig
  (* Coefficient field element type. *)
  eqtype coeff

  (* Dense non-negative exponent tuple `[e_0, ..., e_{n-1}]` representing `x_0^e_0 ... x_{n-1}^e_{n-1}`. *)
  type mono = int vector

  (* Monomial ordering over `n` indeterminates. *)
  datatype mono_order =
      Lex                                          (* Pure lexicographic order (`x_0 > x_1 > ...`). *)
    | GrLex                                        (* Graded lexicographic order (total degree, then Lex). *)
    | GrevLex                                      (* Graded reverse lexicographic order (best for Buchberger). *)
    | Block of int * mono_order * mono_order       (* Elimination block order separating first `k` vars. *)
    | Weighted of int vector * mono_order          (* Positive weight vector with tie-breaking `mono_order`. *)

  (* Sparse canonical multivariate polynomial sorted descending by its `mono_order`. *)
  type poly

  (* Polynomial ring environment naming its ordered indeterminates and monomial order. *)
  type ring = {vars : string vector, order : mono_order}

  (* Resource caps preventing doubly-exponential Buchberger blowup. *)
  type budget = {
    maxSPolys : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  (* Checkable division/ideal-membership cofactor certificate `dividend = sum_i q_i * g_i + remainder`. *)
  type cofactor_cert = {
    dividend : poly,
    divisors : poly list,
    quotients : poly list,
    remainder : poly
  }

  (* Outcome of Buchberger's algorithm. *)
  datatype basis_result =
      ReducedBasis of {
        basis : poly list,
        sPolysReduced : int,
        criteriaSkipped : int
      } (* Unique canonical monic reduced Groebner basis. *)
    | BasisBudgetExhausted of {
        partialBasis : poly list,
        sPolysReduced : int,
        reason : string
      } (* Stopped cleanly upon hitting a resource bound. *)

  (* Ring signature mapping for bidirectional `Term.t <-> poly` conversion. *)
  type ring_encoding = {
    sign : Signature.t,
    ringSort : Signature.sort_id,
    zeroSym : Signature.symbol_id,
    oneSym : Signature.symbol_id,
    addSym : Signature.symbol_id,
    negSym : Signature.symbol_id option,
    subSym : Signature.symbol_id option,
    mulSym : Signature.symbol_id
  }

  (* Default Buchberger budget (`5000` S-polynomials, `256` basis polys, max degree `64`, `20000` terms). *)
  val defaultBudget : budget

  (* `zeroPoly r` returns the zero polynomial in `r`. *)
  val zeroPoly : ring -> poly

  (* `constPoly (r, c)` returns the constant polynomial `c` in `r`. *)
  val constPoly : ring * coeff -> poly

  (* `varPoly (r, idx)` returns the single indeterminate `x_idx` in `r`. *)
  val varPoly : ring * int -> poly

  (* `fromTerms (r, terms)` builds a canonical normalized polynomial from `(coeff * mono)` pairs. *)
  val fromTerms : ring * (coeff * mono) list -> poly

  (* `toTerms p` returns the canonical descending `(coeff * mono)` list of `p`. *)
  val toTerms : poly -> (coeff * mono) list

  (* `isZeroPoly p` returns `true` iff `p` is the zero polynomial.

     Example: `isZeroPoly (zeroPoly {vars = Vector.fromList ["x"], order = GrevLex})` *)
  val isZeroPoly : poly -> bool

  (* `equalPoly (p, q)` tests exact polynomial equality in the same ring. *)
  val equalPoly : poly * poly -> bool

  (* `totalDegree p` returns the maximum total degree of `p` (`~1` for the zero polynomial). *)
  val totalDegree : poly -> int

  (* `leadingTerm p` returns `SOME (lc, lm)` for nonzero `p`, or `NONE` for zero. *)
  val leadingTerm : poly -> (coeff * mono) option

  (* `addPoly (p, q)` returns `p + q`. *)
  val addPoly : poly * poly -> poly

  (* `subPoly (p, q)` returns `p - q`. *)
  val subPoly : poly * poly -> poly

  (* `negPoly p` returns `-p`. *)
  val negPoly : poly -> poly

  (* `mulPoly (p, q)` returns `p * q`. *)
  val mulPoly : poly * poly -> poly

  (* `scalePoly (c, p)` returns `c * p`. *)
  val scalePoly : coeff * poly -> poly

  (* `makeMonic p` divides nonzero `p` by its leading coefficient so `lc = 1`. *)
  val makeMonic : poly -> poly

  (* `sPolynomial (p, q)` computes the S-polynomial `S(p, q)` of two nonzero polynomials. *)
  val sPolynomial : poly * poly -> poly

  (* `divmodWithCofactors (f, gs)` divides `f` by `gs`, returning a checkable `cofactor_cert`. *)
  val divmodWithCofactors : poly * poly list -> cofactor_cert

  (* `verifyCofactorCert cert` independently checks `dividend = sum_i q_i * g_i + remainder`. *)
  val verifyCofactorCert : cofactor_cert -> bool

  (* `groebnerBasis bdg (r, gens)` computes the reduced Groebner basis via Gebauer-Moller + Sugar. *)
  val groebnerBasis : budget -> ring * poly list -> basis_result

  (* `idealMembership bdg (r, gens, f)` tests `f in <gens>` and returns `(isMember, cert)`. *)
  val idealMembership : budget -> ring * poly list * poly -> bool * cofactor_cert option

  (* `idealEqual bdg (r, gens1, gens2)` checks `<gens1> = <gens2>` via canonical reduced bases. *)
  val idealEqual : budget -> ring * poly list * poly list -> bool option

  (* `eliminationIdeal bdg (r, k, gens)` eliminates the first `k` variables via a `Block` order. *)
  val eliminationIdeal : budget -> ring * int * poly list -> basis_result

  (* `idealIntersection bdg (r, gens1, gens2)` computes `<gens1> cap <gens2>` via auxiliary variable `t`. *)
  val idealIntersection : budget -> ring * poly list * poly list -> basis_result

  (* `radicalMembership bdg (r, gens, f)` tests `f in sqrt(<gens>)` via Rabinowitsch's trick. *)
  val radicalMembership : budget -> ring * poly list * poly -> bool option

  (* `fromTerm (r, enc, tm)` converts a ring `Term.t` into a canonical `poly`. *)
  val fromTerm : ring * ring_encoding * Term.t -> poly

  (* `toTerm (enc, p)` converts a canonical `poly` back into a ring `Term.t`. *)
  val toTerm : ring_encoding * poly -> Term.t

  (* `formatPoly p` renders `p` in readable algebraic notation (e.g. `x^2*y - 3*z + 1`). *)
  val formatPoly : poly -> string
end
```

Functor headers exported by `lib/logic/groebner.sml`:

```sml
(* PrimeFieldFn: finite prime field GF(p).

   Implements: COEFF_FIELD *)
functor PrimeFieldFn (val modulus : IntInf.int) :> COEFF_FIELD

(* GroebnerFn: Buchberger Groebner bases over an exact coefficient field.

   Implements: GROEBNER *)
functor GroebnerFn (structure F : COEFF_FIELD) :> GROEBNER where type coeff = F.t
```

### 14. `lib/logic/theories_sig.sml` (`THEORIES`)

```sml
(* Built-in catalog of standard logic and universal algebra signatures (with
   rich mixfix syntax and Unicode aliases), canonical axiom suites, and classic
   finite benchmark algebras.

   Area: Logic *)
signature THEORIES =
sig
  (* Propositional logic minimal signature (`not`, `and`, `or`) with `Sat.prop_encoding`. *)
  val propMinimal : {
    sign : Signature.t,
    encoding : Sat.prop_encoding
  }

  (* Propositional logic full signature (`top`, `bot`, `not`, `and`, `or`, `xor`, `implies`, `iff`, `if _ then _ else _`). *)
  val propFull : {
    sign : Signature.t,
    encoding : Sat.prop_encoding
  }

  (* First-order logic without built-in equality symbol (quantified `HoTerm.ho_sig` + `Fol` encoding). *)
  val folNoEq : {
    hoSig : HoTerm.ho_sig,
    encoding : Fol.ho_fol_encoding
  }

  (* First-order logic with built-in equality symbol (`=`) and quantifiers. *)
  val folEq : {
    hoSig : HoTerm.ho_sig,
    encoding : Fol.ho_fol_encoding
  }

  (* Mono-modal logic signature (`[] _`, `<> _`, Boolean connectives) for `K/T/D/B/K4/S4/S5`. *)
  val modalMono : {
    sign : Signature.t,
    encoding : Modal.modal_encoding
  }

  (* `modalMulti agents` builds a multi-modal mixfix signature (`[a] _`, `<a> _`) for `agents`. *)
  val modalMulti : string list -> {
    sign : Signature.t,
    encoding : Modal.modal_encoding
  }

  (* Higher-Order Logic (Church simple type theory with `o`, `i`, `=`, connectives, quantifiers). *)
  val hol : {
    hoSig : HoTerm.ho_sig,
    propSort : Signature.sort_id,
    indSort : Signature.sort_id
  }

  (* Untyped lambda calculus signature (`lam`, curried application, single universal sort `u`). *)
  val untypedLambda : {
    hoSig : HoTerm.ho_sig,
    univSort : Signature.sort_id
  }

  (* Simply-typed lambda calculus base signature with base sorts `a`, `b`, `c`. *)
  val simplyTypedLambda : {
    hoSig : HoTerm.ho_sig,
    sortA : Signature.sort_id,
    sortB : Signature.sort_id,
    sortC : Signature.sort_id
  }

  (* SKI combinatory logic first-order signature and reduction equations (`S`, `K`, `I`, `app`). *)
  val skiCombinators : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Semigroup signature (`*`, associative) and associativity axiom. *)
  val semigroup : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Monoid signature (`*`, `1`) and monoid equational axioms. *)
  val monoid : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Group signature (`*`, `inv`, `1`) and classic left-identity/left-inverse equational axioms.

     Example: `length (#axioms group) = 3` *)
  val group : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Abelian group signature (`+` marked AC1 with `0`, unary `-`) and axioms. *)
  val abelianGroup : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Unital ring signature (`+`, `-`, `*`, `0`, `1`) and ring equational axioms. *)
  val ring : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Commutative unital ring signature (`+` and `*` AC1) and axioms. *)
  val commutativeRing : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Boolean ring signature (`+` XOR, `*` AND, `0`, `1`) and Boolean-ring equational axioms. *)
  val booleanRing : {
    sign : Signature.t,
    xorSym : Signature.symbol_id,
    andSym : Signature.symbol_id,
    zeroSym : Signature.symbol_id,
    oneSym : Signature.symbol_id,
    axioms : (string * Term.equation) list
  }

  (* Bounded lattice signature (`/\`, `\/`, `0`, `1`) and lattice equational axioms. *)
  val lattice : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Heyting algebra signature (intuitionistic logic algebra) and axioms. *)
  val heytingAlgebra : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Boolean algebra signature (`/\`, `\/`, `~`, `0`, `1`) and Huntington/Robbins axioms. *)
  val booleanAlgebra : {
    sign : Signature.t,
    axioms : (string * Term.equation) list
  }

  (* Field signature and FOL-with-equality axioms (`x <> 0 -> x * inv(x) = 1`, non-equational variety). *)
  val field : {
    sign : Signature.t,
    folAxioms : (string * Fol.formula) list
  }

  (* Finite benchmark algebra: Klein four-group `V4` over `group`. *)
  val kleinFourGroup : UniversalAlgebra.finite_algebra

  (* Finite benchmark algebra: non-Abelian symmetric group `S3` (order 6) over `group`. *)
  val symmetricGroupS3 : UniversalAlgebra.finite_algebra

  (* Finite benchmark algebra: 2-element Boolean algebra `B2` over `booleanAlgebra`. *)
  val boolAlg2 : UniversalAlgebra.finite_algebra

  (* Finite benchmark algebra: 3-element Heyting chain `H3` (refutes Peirce's law / LEM). *)
  val heytingChain3 : UniversalAlgebra.finite_algebra

  (* `zModN n` builds the finite commutative ring `Z / nZ` for `n >= 2` over `ring`.

     Raises: `Signature.LogicError` if `n < 2`. *)
  val zModN : int -> UniversalAlgebra.finite_algebra
end
```

### 15. `lib/logic/proof_export_sig.sml` (`PROOF_EXPORT`)

```sml
(* Pure-text proof and graph exporters: Rocq / Coq 9.3.0 `.v` proof scripts
   for equational, rewrite, propositional, and lambda proofs, plus Graphviz DOT
   diagrams for FOL refutations, Kripke models, ROBDDs, and congruence graphs.

   Area: Logic *)
signature PROOF_EXPORT =
sig
  (* `birkhoffToRocq spec` emits a self-contained Rocq/Coq 9.3.0 `.v` file checking `#proof spec`.

     The emitted `.v` script compiles directly with `coqc` without external Coq libraries.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val x = Term.Var (Term.mkVar ("x", i)) val v = birkhoffToRocq {theoremName = "id_refl", sign = s, axioms = [], proof = UniversalAlgebra.BRefl x} in String.isSubstring "Theorem id_refl" v end` *)
  val birkhoffToRocq : {
    theoremName : string,
    sign : Signature.t,
    axioms : (string * Term.equation) list,
    proof : UniversalAlgebra.birkhoff_proof
  } -> string

  (* `rewriteToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof checking a `Rewrite.rewrite_proof`. *)
  val rewriteToRocq : {
    theoremName : string,
    trs : Rewrite.trs,
    proof : Rewrite.rewrite_proof
  } -> string

  (* `eqProofToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof checking a `Completion.eq_proof`. *)
  val eqProofToRocq : {
    theoremName : string,
    sign : Signature.t,
    rules : Rewrite.rule list,
    unorientable : Term.equation list,
    proof : Completion.eq_proof
  } -> string

  (* `satRupToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof checking a propositional RUP refutation. *)
  val satRupToRocq : {
    theoremName : string,
    cnf : Sat.cnf,
    proof : Sat.rup_proof
  } -> string

  (* `hoBetaEtaToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof verifying beta-eta equality of `lhs` and `rhs`. *)
  val hoBetaEtaToRocq : {
    theoremName : string,
    hoSig : HoTerm.ho_sig,
    lhs : HoTerm.t,
    rhs : HoTerm.t
  } -> string

  (* `folProofToDot (sig0, pf)` renders a `Fol.refutation_proof` derivation DAG in Graphviz DOT format. *)
  val folProofToDot : Signature.t * Fol.refutation_proof -> string

  (* `kripkeModelToDot model` renders a finite `Modal.kripke_model` as a labelled Graphviz DOT graph. *)
  val kripkeModelToDot : Modal.kripke_model -> string

  (* `bddToDot (mgr, varNames, root)` renders a canonical ROBDD subgraph rooted at `root` in DOT format. *)
  val bddToDot : Sat.bdd_mgr * (int * string) list * Sat.bdd_node -> string

  (* `rewriteProofToDot (sig0, pf)` renders a rewrite reduction chain in Graphviz DOT format. *)
  val rewriteProofToDot : Signature.t * Rewrite.rewrite_proof -> string
end
```

---

## Security, DoS Hardening & 16 MiB Capped-Heap Invariants

Every potentially exponential or semi-decidable algorithm in `lib/logic` is
guarded by explicit resource budgets and pre-allocation checks, verified in
`tests/lib/logic/security.sml` and proven inside a hard 16 MiB fixed VM heap
(`--heap-size 16777216 --heap-limit 16777216`) by
`tests/runner/logic-bomb-bound.sml` (wired into [tools.sml](../../../tests/runner/tools.sml)
as `logic/@bomb-bound`):

1. **Mixfix & Deep-Term AST Bombs:**
   - Reject inputs exceeding `maxInputBytes`, `maxTokens`, or `maxChartItems`
     before runaway chart expansion; detect exponential ambiguous mixfix
     grammars (`AmbiguousParse`) and deep/exponential shared-DAG terms
     (`maxTermDepth = 512`, `maxTermNodes = 200000`, e.g., $f(t, t)$ iterated
     30 times $= 2^{30}$ logical nodes rejected cleanly in microseconds).
2. **Non-Terminating Higher-Order Beta-Reduction Bombs:**
   - Untyped lambda divergence $(\lambda x.\, x\, x)(\lambda x.\, x\, x)$ and
     exponential Church-numeral towers stop cleanly at `maxBetaSteps` or
     `maxTermNodes` without exhausting stack or heap.
3. **AC / Diophantine & Syntactic Exponential Unifier Bombs:**
   - Exponential syntactic substitution DAGs ($x_1 = f(x_0, x_0), \dots, x_{30} = f(x_{29}, x_{29})$)
     rejected cleanly via `maxTermNodes` before exponential expansion; massive
     AC Diophantine problems (`x1+x2+x3+x4 = y1+y2+y3+y4+y5`) bounded strictly by
     `maxDiophantineBasis`, `maxUnifiers`, and `maxSteps` (`truncated = true` or
     clean budget error).
4. **Diverging TRS, Completion & FOL Saturation Bombs:**
   - Non-terminating rewrite rules ($f(x) \to f(f(x))$), diverging Knuth-Bendix /
     Huet completion theories, and infinite FOL Herbrand-universe saturation
     loops terminate cleanly with `BudgetExhausted` under `maxSteps`,
     `maxIterations`, `maxRules`, `maxGivenClauses`, and `maxClauses`.
5. **Buchberger Doubly-Exponential Ideal & ROBDD Node Bombs:**
   - High-degree / many-variable polynomial ideals bounded strictly by
     `maxSPolys`, `maxBasisSize`, `maxDegree`, and `maxTerms`; adversarial
     ROBDD variable orderings (e.g., hidden-weighted-bit / multiplier slices)
     capped strictly by `maxNodes` in `newBddMgr`.
6. **Malformed DIMACS / TPTP & Modal World-Explosion Bombs:**
   - Oversized DIMACS headers (`p cnf 100000000 100000000`), malformed TPTP
     inputs, out-of-range literals, huge finite-algebra carrier products
     (`maxFiniteAssignments = 500000`), and deep modal branching formulas
     (`maxWorlds`, `maxNodes`, `maxDepth`) are rejected before large allocation.

---

## Verification Strategy, Live Host Oracles (`logicconf`) & Examples

### Unit, Property, Security & Benchmark Suites (`tests/lib/logic/`)

1. `tests/lib/logic/signature_term_ho.sml`: many-sorted `Signature` & `Term`
   sort-checking/substitutions/positions + `HoTerm` locally nameless beta-eta
   reduction & FO/HO embeddings.
2. `tests/lib/logic/mixfix_ualg.sml`: general mixfix parsing (`if _ then _ else _`,
   `_ [ _ ]`, `| _ |`, `[a] _`, ASCII/Unicode aliases, ambiguity detection,
   `Pretty.doc` round-trip) + `UniversalAlgebra` finite algebras, countermodel
   search, explainable congruence closure, and Birkhoff proof checking.
3. `tests/lib/logic/unify_order.sml`: `LPO`/`KBO`/`MPO` admissibility & properties,
   syntactic unification/matching/Plotkin anti-unification, `C`, `AC`, `AC1`,
   unitary `BooleanRing` SVE/Loewenheim, Baader-Schulz combination, E-matching,
   and Miller $L_\lambda$ higher-order pattern unification.
4. `tests/lib/logic/rewrite_completion.sml`: TRS normalization proofs, critical
   pairs, Newman check, AC-rewriting, Classic Knuth-Bendix (including step
   trace), Huet's (1981) group completion (deriving all 10 classic group rules),
   Ordered/Unfailing Completion on Abelian groups & commutative monoids, and
   Peterson-Stickel AC-Completion on Abelian groups & rings.
5. `tests/lib/logic/sat_fol_modal.sml`: Tseitin CNF, DIMACS, DPLL vs CDCL vs
   ROBDD equivalence + `verifyModel`/`verifyRupProof`/`verifyDpllProof`, FOL
   clausification + TPTP + Pure Binary Resolution + Ordered Resolution &
   Superposition (group theory + Pelletier problems + `verifyRefutation`), and
   Modal `K/T/D/B/K4/S4/S5/K_n` tableaux proofs, finite Kripke countermodels,
   and FOL Standard Translation parity.
6. `tests/lib/logic/groebner_theories_export.sml`: `RatField`, `Gf2Field`,
   `PrimeFieldFn`, `GroebnerFn` across all 5 monomial orders, Gebauer-Moeller +
   Sugar, reduced bases, cofactor certificates, elimination/intersection/radical
   membership, $\mathbb{F}_2$ Boolean-ring SAT, all `Theories` signatures &
   finite models, and `ProofExport` Rocq `.v` + DOT generation.
7. `tests/lib/logic/props.sml`: `Random.gen`-seeded QuickCheck laws (mixfix
   print-parse round-trip, unifier soundness & idempotence, Plotkin lgg
   subsumption, LPO/KBO/MPO irreflexivity/transitivity/stability, DPLL == CDCL ==
   ROBDD == $\mathbb{F}_2$-Groebner SAT equivalence, Modal tableau == FOL
   Standard Translation, Groebner cofactor identity $f = \sum q_i g_i + r$).
8. `tests/lib/logic/security.sml`: all 6 DoS / bomb-resistance negative test
   classes.
9. `tests/lib/logic/bench.sml`: dual-mode smoke test (fast in `test-lib`) +
   `-O2 --count --bench` suite measuring mixfix parsing, AC/Boolean-ring/Miller
   unification, Huet group completion, CDCL + RUP vs DPLL vs ROBDD on
   pigeonhole/random-3SAT, FOL superposition, Modal S4/S5 tableaux, and
   Buchberger Groebner bases (twisted cubic, cyclic-4, graph 3-coloring).

### Live External Differential Conformance Runner (`bin/rune-external logicconf`)

`tests/runner/logicconf.sml` wired into [external-main.sml](../../../tests/runner/external-main.sml)
and [Makefile](../../../Makefile), supporting `--oracle-check` (0 fail, 0 skip),
`--no-oracle` (offline independent proof-checker self-checks, 0 fail), `--list`,
and `--only NAME`. Runs **12 live differential cases** against host-installed
tools:

1. `unify-syntactic-swipl`: Compare `Unify.unify` (50+ positive, occurs-check,
   and nested cases) against live **SWI-Prolog 9.0.4** `unify_with_occurs_check/2`
   and **SymPy 1.12** `sympy.unify`.
2. `unify-e-and-ho-verifiers`: Verify C, AC, AC1 (Diophantine basis counts &
   minimal CSU checks against known Stickel/Fages counts), unitary Boolean ring
   SVE/Loewenheim, Baader-Schulz combination, and Miller $L_\lambda$ pattern
   unifiers via independent verifiers + SWI-Prolog `clpb` equivalence on Boolean
   ring unifiers.
3. `sat-cdcl-dpll-bdd-vs-sympy-clpb`: Cross-check `Sat.solveCdcl` (+ `verifyRupProof`),
   `Sat.solveDpll` (+ `verifyDpllProof`), and `Sat.bddEquiv` / `bddSatCount`
   against live **Python SymPy 1.12** `satisfiable` and **SWI-Prolog 9.0.4**
   `library(clpb)` across random 3-SAT, pigeonhole, and Tseitin-encoded
   propositional formulas.
4. `groebner-rat-vs-sympy`: Compare `RatGroebner.groebnerBasis` (canonical
   monic reduced bases over $\mathbb{Q}$ across `Lex`, `GrLex`, `GrevLex` on
   twisted cubic, circle-hyperbola, cyclic-4, Katsura-3, and geometry theorems)
   bit-for-bit against live **SymPy 1.12** `groebner(..., domain=QQ)` +
   `verifyCofactorCert`.
5. `groebner-gfp-and-gf2-vs-sympy`: Compare `PrimeFieldFn` ($p = 5, 17, 101$)
   and `Gf2Groebner` reduced bases & elimination ideals against live **SymPy
   1.12** `groebner(..., modulus=p)` + $\mathbb{F}_2$ SAT equivalence vs `Sat.solveCdcl`.
6. `completion-group-and-abelian-check`: Verify Classic KB and Huet's (1981)
   completion derive the exact canonical 10-rule convergent group TRS, Ordered
   Completion proves commutativity consequences, and Peterson-Stickel
   AC-Completion completes Abelian groups into a finite AC-convergent system,
   all checked via `verifyEqProof` and `checkConfluenceByNewman`.
7. `fol-resolution-superposition-check`: Run `PureBinaryResolution`,
   `OrderedResolution`, and `Superposition` on Pelletier benchmarks, group-theory
   equality lemmas, and TPTP CNF/FOF round-trips, checking every refutation DAG
   with `Fol.verifyRefutation` and cross-checking Horn fragments in **SWI-Prolog 9.0.4**.
8. `modal-tableaux-vs-fol-translation`: Verify all 8 modal systems (`K`, `T`,
   `D`, `B`, `K4`, `S4`, `S5`, `K_n`) on characteristic axioms (`K`, `T`, `D`,
   `B`, `4`, `5`, `GL`-like non-theorems) checking closed proofs, finite Kripke
   countermodels (`verifyFrame` + `verifyCountermodel`), and exact agreement
   with `Modal.standardTranslation` + `Fol.proveEntailment`.
9. `rocq-birkhoff-and-completion-proofs`: Export Birkhoff, rewrite, and
   Huet-completion group-theory equational proofs via `ProofExport` to `.v`
   files and compile them live with **The Rocq Prover 9.3.0** (`/home/ruud/.local/bin/coqc`)
   requiring exit code `0`.
10. `rocq-sat-rup-proofs`: Export UNSAT CDCL RUP refutation proofs via
    `ProofExport.satRupToRocq` and typecheck them live with **The Rocq Prover
    9.3.0** (`coqc`).
11. `rocq-ho-beta-eta-proofs`: Export Church-numeral / simply-typed lambda
    beta-eta equalities via `ProofExport.hoBetaEtaToRocq` and verify them live
    with **The Rocq Prover 9.3.0** (`coqc`).
12. `mixfix-and-ualg-self-checks`: Offline differential verification of general
    mixfix ambiguity detection, ASCII/Unicode print-parse round-trips across all
    `Theories` signatures, finite countermodel search refuting commutativity in
    `group` (finding non-Abelian countermodel $S_3$ / $D_3$) and LEM in
    `heytingAlgebra` (`heytingChain3`), and explainable congruence closure.

### Three Standalone Rune-Only Examples (`examples/logic/`, `gate = RuneOnly`)

All three support default self-cleaning execution, `-h`/`--help`, and
`--out DIR` / `--out=DIR`, and are registered under `gate = RuneOnly` in
[exampleprojects.sml](../../../tests/runner/exampleprojects.sml):

1. **`examples/logic/signatures_mixfix_and_unification.{build,sml}`** (pure CLI,
   zero graphics): declares custom mixfix signatures (`if _ then _ else _`,
   `_ [ _ ]`, `| _ |`, multi-modal `[a] _`), demonstrates ambiguity diagnostics
   and ASCII/Unicode `Pretty.doc` printing, and runs syntactic, Plotkin
   anti-unification, `C`, `AC`, `AC1`, unitary `BooleanRing` SVE, Baader-Schulz
   combined, and Miller $L_\lambda$ higher-order pattern unification with
   verified unifiers.
2. **`examples/logic/completion_rewriting_and_groebner.{build,sml}`** (CLI +
   optional `--out DIR` exporting validated PNG / SVG 2 / `%PDF-2.0` via
   `lib/plot` plus `.v` Rocq proof & `.dot` rewrite graph): completes Group
   theory via Classic KB and Huet's (1981) algorithm, completes Abelian Group
   via Ordered Completion and Peterson-Stickel AC-Completion, computes reduced
   Groebner bases over $\mathbb{Q}$ (twisted cubic & circle-hyperbola) and
   $\mathbb{F}_2$ (graph 3-coloring / Boolean SAT) with verified cofactor
   certificates, and plots completion rule/equation convergence & S-polynomial
   Gebauer-Moeller savings.
3. **`examples/logic/sat_modal_and_fol_prover.{build,sml}`** (CLI + optional
   `--out DIR` exporting validated PNG / SVG 2 / `%PDF-2.0` Kripke countermodel
   & ROBDD / CDCL scaling plots via `lib/draw` & `lib/plot` plus `.v` Rocq proof
   & `.dot` refutation DAG): solves propositional benchmarks via DPLL, CDCL
   (with verified RUP proof), and ROBDD; decides Modal `K`/`T`/`S4`/`S5`
   theorems and renders a finite Kripke countermodel; and proves FOL group-theory
   and Pelletier theorems via Given-Clause Superposition with verified
   refutation DAGs.

---

## Milestone Specifications (M0-M16)

### M0: This roadmap (`docs/plans/lib/logic.md`) -- `done 2026-12-08`

- **Deliverables:** Complete architectural specification (`D1`-`D11`),
  mathematical and algorithmic formulations, all 16 compiler- and
  `runedoc`-verified verbatim 7-bit ASCII SML '97 public signatures + 2 functor
  headers, security/DoS invariants, `logicconf` (SWI-Prolog 9.0.4, SymPy 1.12,
  Rocq Prover 9.3.0) and `examples/logic/` specifications, and 17-milestone DAG
  (`M0`-`M16`) in [logic.md](logic.md).
- **Acceptance:** All 16 extracted signatures + stubs pass
  `RUNE_LINT=2 bin/rune --basis-check`, `bin/runedoc --lint`, full `runedoc`
  doc generation (0 summary-length errors), and `runedoc --examples`
  typechecking; relative links, ASCII/KaTeX audit, and
  `bin/rune-test run --tier docs-consistency` pass `11/11`.

### M1: `Signature`, `Term` & `lib/logic` Foundation -- `done 2026-12-08`

- **Deliverables:** `lib/logic/library.build`, `lib/logic/README.md`
  (`Area: Logic`), all 16 verbatim `lib/logic/*_sig.sml` headers,
  `lib/logic/signature.sml`, `lib/logic/term.sml`, and
  `tests/lib/logic/signature_term_ho.sml` (Part 1).
- **Acceptance:** Many-sorted sort/arity validation, theory-property validation
  (`Commutative`/`Associative`/`Identity`/`Idempotent`), deterministic SHA-256
  `fingerprint`, positions, substitutions, variant/renaming checks, depth/node
  DoS guards, `basis-check`, `runedoc --lint`, and doc examples pass.

### M2: Simply-Typed Locally Nameless `HoTerm` -- `done 2026-12-08`

- **Deliverables:** `lib/logic/ho_term.sml`, completing
  `tests/lib/logic/signature_term_ho.sml`.
- **Acceptance:** Church simple type checking, `openTerm`/`closeTerm` round-trip,
  capture-avoiding `substFree`/`applyMetaSubst`, `alphaEqual`, `betaNormalize`
  & `betaEtaNormalize` (with `maxBetaSteps` guard against $(\lambda x.\, x\, x)(\lambda x.\, x\, x)$),
  and lossless `fromFoTerm`/`toFoTerm` round-trips pass.

### M3: General Mixfix Parser & `Pretty.doc` Printer (`Mixfix`) -- `done 2026-12-08`

- **Deliverables:** `lib/logic/mixfix.sml` and `tests/lib/logic/mixfix_ualg.sml`
  (Part 1).
- **Acceptance:** Full general mixfix patterns (`if _ then _ else _`, `_ [ _ ]`,
  `| _ |`, `[a] _`, prefix/postfix/infix, HO juxtaposition & typed binders),
  explicit `AmbiguousParse` detection, ASCII & Unicode token aliases,
  parenthesis-minimal `Pretty.doc` print-parse round-trip, and `maxChartItems` /
  `maxTokens` DoS guards pass.

### M4: `UniversalAlgebra` ($\Sigma$-Algebras, Congruence Closure & Birkhoff Proofs) -- `done 2026-12-08`

- **Deliverables:** `lib/logic/universal_algebra.sml`, completing
  `tests/lib/logic/mixfix_ualg.sml`.
- **Acceptance:** Finite $\Sigma$-algebra evaluation & universal validity check,
  bounded `findCountermodel` refuting commutativity on groups (finding a
  non-Abelian countermodel), explainable congruence closure (`ccExplain` +
  `verifyCcProof`), and `verifyBirkhoffProof` pass.

### M5: `TermOrder` & `Unify` Part 1 (Syntactic + Miller $L_\lambda$ Pattern Unification) -- `done 2026-12-08`

- **Deliverables:** `lib/logic/term_order.sml`, `lib/logic/unify.sml` (Part 1),
  and `tests/lib/logic/unify_order.sml` (Part 1).
- **Acceptance:** `LPO`, weight-admissibility-checked `KBO`, and `MPO` pass
  stability/monotonicity/subterm checks; Martelli-Montanari `unify`/`unifyList`
  with occurs & sort checks, `matchTerm`, Plotkin `antiUnify`, and Miller
  $L_\lambda$ / Nipkow `unifyHoPattern` (including beta-eta verification and
  explicit `residualFlexFlex` outside $L_\lambda$) pass.

### M6: `Unify` Part 2 (`C`, `AC`, `AC1`, `BooleanRing` & Baader-Schulz Combination) -- `done 2026-12-08`

- **Deliverables:** Complete `lib/logic/unify.sml` and
  `tests/lib/logic/unify_order.sml`.
- **Acceptance:** `unifyC`, `unifyAc`, `unifyAc1` (Contejean-Devie Diophantine
  minimal basis + Stickel/Fages matching known minimal CSU cardinalities, e.g.
  `x + y =_{AC} u + v` yields 7 minimal unifiers), unitary `unifyBooleanRing`
  (SVE/Loewenheim), Baader-Schulz `unifyModulo` mixing theory & free symbols,
  `matchModulo`, `verifyEUnifier`, and `Unify.budget` truncation guards pass.

### M7: First-Order & AC-Modulo Term Rewriting (`Rewrite`) -- `done 2026-12-08`

- **Deliverables:** `lib/logic/rewrite.sml` and
  `tests/lib/logic/rewrite_completion.sml` (Part 1).
- **Acceptance:** TRS validation, `Innermost`/`Outermost` normalization with
  independently verified `rewrite_proof` chains, `criticalPairs`,
  `acCriticalPairs`, `isLocallyConfluent`, `checkConfluenceByNewman`, and
  `normalizeAc` pass.

### M8: Four Equational Completion Engines (`Completion`) -- `done 2026-12-08`

- **Deliverables:** `lib/logic/completion.sml`, completing
  `tests/lib/logic/rewrite_completion.sml`.
- **Acceptance:** Step-level `kbStep` & `classicKnuthBendix`, `huetCompletion`
  (deriving the classic 10-rule convergent Group TRS from 3 axioms),
  `orderedCompletion` (handling commutativity $x \cdot y = y \cdot x$ without
  failing), `petersonStickelAcCompletion` (completing Abelian groups modulo AC),
  and `proveEquational` + `verifyEqProof` pass.

### M9: Efficient Propositional Logic (`Sat`: DPLL, CDCL + RUP, DIMACS & ROBDD) -- `done 2026-12-08`

- **Deliverables:** `lib/logic/sat.sml` and `tests/lib/logic/sat_fol_modal.sml`
  (Part 1).
- **Acceptance:** Tseitin `Term <-> Cnf`, `parseDimacs`/`toDimacs`, `solveDpll`
  + `verifyDpllProof`, `solveCdcl` (2WL, 1-UIP, VSIDS, Luby restarts) +
  `verifyModel` + `verifyRupProof`, and hash-consed ROBDDs (`bddApply`,
  `bddRestrict`, `bddExists`, `bddForall`, `bddEquiv`, `bddSatCount`,
  `bddFromTerm`/`bddToTerm`) all agree identically and respect budgets.

### M10: First-Order Automated Theorem Proving (`Fol`: Resolution & Superposition) -- `done 2026-12-08`

- **Deliverables:** `lib/logic/fol.sml`, extending
  `tests/lib/logic/sat_fol_modal.sml`.
- **Acceptance:** Prenex/Skolem `clausify`, `fromHoTerm`/`toHoTerm`,
  `parseTptp`/`toTptp`, `PureBinaryResolution`, `OrderedResolution`, and
  `Superposition` solve Pelletier and group-theory equality theorems with
  100% `verifyRefutation`-checked derivation DAGs.

### M11: Modal Logic (`Modal`: Kripke Tableaux & Standard Translation to FOL) -- `done 2026-12-08`

- **Deliverables:** `lib/logic/modal.sml`, completing
  `tests/lib/logic/sat_fol_modal.sml`.
- **Acceptance:** Kripke semantic tableaux across all 8 systems (`K`, `T`, `D`,
  `B`, `K4`, `S4`, `S5`, `K_n`) distinguish every characteristic modal axiom
  (valid with verified `tableau_proof` where expected, invalid with verified
  finite `kripke_model` countermodel where expected) and agree 100% with
  `standardTranslation` + `Fol.proveEntailment`.

### M12: Functorized Buchberger's Algorithm & Polynomial Algebra (`Groebner`) -- `done 2026-12-08`

- **Deliverables:** `lib/logic/groebner.sml` (`RatField`, `Gf2Field`,
  `PrimeFieldFn`, `GroebnerFn`, `RatGroebner`, `Gf2Groebner`) and
  `tests/lib/logic/groebner_theories_export.sml` (Part 1).
- **Acceptance:** Exact `IntInf` $\mathbb{Q}$, $\mathbb{F}_2$, and prime
  $\mathbb{F}_p$ arithmetic, all 5 monomial orders, Gebauer-Moeller + Sugar
  reduced Groebner bases, `verifyCofactorCert`-verified `divmodWithCofactors`
  and `idealMembership`, `idealEqual`, `eliminationIdeal`, `idealIntersection`,
  `radicalMembership`, and `Term <-> Poly` + $\mathbb{F}_2$ SAT bridge pass.

### M13: Standard Signatures/Models (`Theories`) & Proof Exporters (`ProofExport`) -- `done 2026-12-08`

- **Deliverables:** `lib/logic/theories.sml`, `lib/logic/proof_export.sml`,
  completing `tests/lib/logic/groebner_theories_export.sml`.
- **Acceptance:** Every signature in `Theories` parses/prints cleanly via
  `Mixfix`, finite benchmark algebras (`V4`, `S3`, `B2`, `H3`, `Z/nZ`) check
  identities/counterexamples accurately, and `ProofExport` emits valid Rocq
  9.3.0 `.v` proofs and Graphviz DOT graphs.

### M14: External Differential Conformance (`bin/rune-external logicconf`), Properties & Security -- `done 2026-12-08`

- **Deliverables:** `tests/runner/logicconf.sml`, wired into
  [external-main.sml](../../../tests/runner/external-main.sml) and
  [Makefile](../../../Makefile), plus `tests/lib/logic/props.sml` and
  `tests/lib/logic/security.sml`.
- **Acceptance:** `bin/rune-external logicconf --oracle-check` exits 0 with
  `12/12 PASS, 0 fail, 0 skipped` against live SWI-Prolog 9.0.4, Python
  SymPy 1.12, and Rocq Prover 9.3.0 (`coqc`), `--no-oracle` exits 0 with 0 fail,
  and `props.sml` + `security.sml` pass cleanly.

### M15: Standalone Examples (`examples/logic/`), Benchmarks & 16 MiB Bomb Proof -- `done 2026-12-08`

- **Deliverables:** `examples/logic/signatures_mixfix_and_unification.{build,sml}`,
  `examples/logic/completion_rewriting_and_groebner.{build,sml}`, and
  `examples/logic/sat_modal_and_fol_prover.{build,sml}` registered as
  `gate = RuneOnly` in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  `tests/lib/logic/bench.sml`, and `tests/runner/logic-bomb-bound.sml` wired as
  `logic/@bomb-bound` in [tools.sml](../../../tests/runner/tools.sml).
- **Acceptance:** All 3 examples compile cleanly (`RUNE_LINT=2`), pass default,
  `--help`, and `--out DIR` modes (with visually verified PNG / validated SVG 2
  / `%PDF-2.0` outputs on the 2 plotting examples), `ExampleProjects.audit ()`
  passes, `-O2 --count --bench` table captured, and `logic-bomb-bound.sml`
  rejects all 6 bomb classes cleanly under `--heap-size 16777216 --heap-limit 16777216`.

### M16: Full `runedoc` Pages, Install Verification & Final Sign-Off -- `done 2026-12-08`

- **Deliverables:** Generated `docs/lib/logic/`, refreshed `docs/lib/README.md`
  (`## Logic`), `lib/logic` wired into `REPL_LIBS` / `docs_lib` /
  `DOCS_OVERVIEW` in [Makefile](../../../Makefile) and `replLibs` /
  `exampleLibraries` in [tools.sml](../../../tests/runner/tools.sml), Rune-only
  note updated in [AGENTS.md](../../../AGENTS.md), and `## Outcome` recorded in
  [logic.md](logic.md).
- **Acceptance:** `make docs`, `make check-docs-generated`,
  `bin/rune-test run --tier docs-consistency` (`11/11`),
  `bin/rune-test run --tier test-lib` (100% PASS incl. `logic/@bomb-bound`,
  `logic/@check`, `logic/@examples`, and all 3 `RuneOnly` examples),
  `bin/rune-external logicconf --oracle-check` (`12/12 PASS`),
  `bin/rune-test run 'cross/@examples'`,
  `bin/rune-test run 'scenarios/install/rbc'`, and `0` non-ASCII bytes / `0`
  `_prim` across all created `.sml`/`.build`/`lib/logic/README.md` files.

---

## Outcome

Implemented and verified milestones `M0`-`M16` on 2026-12-08 as a strictly
acyclic, zero-graphics, Rune-only pure-SML '97 library (`lib/logic`,
`Area: Logic`, `requires unicode pretty random digest end`), with zero C FFI
(`0` `_prim`), `0` non-ASCII bytes across all 55 created/modified files, `0`
top-level `open` declarations, and `0` `RUNE_LINT=2` warnings. All pre-existing
libraries (`lib/unicode`, `lib/pretty`, `lib/random`, `lib/digest`, `lib/math`,
`lib/calendar`, `lib/plot`, `lib/finance`), compiler build plans (`*.plan`),
and [libhosts.sml](../../../tests/runner/libhosts.sml) remain completely
untouched.

### Delivered Inventory

| Component | Files | Lines | Key Scope |
|---|---:|---:|---|
| `lib/logic/*_sig.sml` | 15 | 1,857 | All 16 public signatures + 2 functors (`PrimeFieldFn`, `GroebnerFn`), 100% `runedoc`-clean |
| `lib/logic/*.sml` (impls) | 15 | 30,114 | `Signature`, `Term`, `HoTerm`, `Mixfix`, `UniversalAlgebra`, `TermOrder`, `Unify`, `Rewrite`, `Completion`, `Sat`, `Fol`, `Modal`, `Groebner`, `Theories`, `ProofExport` |
| `lib/logic/{library.build,README.md}` | 2 | 76 | `requires unicode pretty random digest end`, `Area: Logic`, demand-loaded |
| `tests/lib/logic/*.sml` | 12 | 13,965 | 9 module unit suites (`signature_term_test`, `ho_mixfix_test`, `universal_algebra_test`, `unify_order_test`, `rewrite_completion_test`, `sat_test`, `fol_modal_test`, `groebner_test`, `theories_export_test`) + `props.sml` + `security.sml` + `bench.sml` |
| `examples/logic/*.{build,sml}` | 6 | 3,021 | 3 `RuneOnly` examples: `signatures_mixfix_and_unification` (pure CLI), `completion_rewriting_and_groebner` (PNG/SVG2/PDF2.0 + Rocq `.v` + DOT), `sat_modal_and_fol_prover` (Kripke draw + plot PNG/SVG2/PDF2.0 + Rocq `.v` + DOT) |
| `tests/runner/logicconf.sml` | 1 | 2,745 | 12-case external conformance runner wired into `bin/rune-external logicconf` |
| `tests/runner/logic-bomb-bound.sml` | 1 | 723 | Standalone 16 MiB capped-heap bomb proof (`logic/@bomb-bound`, 6/6 classes) |
| `docs/lib/logic/` + `docs/lib/README.md` | 67 | -- | Generated `runedoc` reference pages + `## Logic` overview entry |

### Verification Gates

| Gate / Command | Result | Details |
|---|---|---|
| `bin/rune-test run 'lib/logic/*' 'lib/examples/logic/*'` | `23/23 PASS` | 99.6 s wall; all 12 test suites, `logic/@bomb-bound`, `logic/@check`, `logic/@examples` (16/16 doc examples), and all 3 `RuneOnly` examples |
| `bin/rune-test run --tier test-lib` | `444/444 PASS` | 1115.8 s wall; full repository library suite with zero regressions |
| `bin/rune-external logicconf --oracle-check` | `12/12 PASS` | `0 fail, 0 skipped`; live cross-checks against **Z3 4.8.12**, **MiniSat**, **SWI-Prolog 9.0.4**, **Python 3.12.3 + SymPy 1.12**, and **The Rocq Prover 9.3.0** (`12/12` `.v` proofs compiled cleanly via `coqc` exit `0`) |
| `bin/rune-external logicconf --no-oracle` | `12/12 PASS` | `0 fail, 0 skipped`; offline independent proof-checker verification |
| `bin/rune-external financeconf --oracle-check` | `12/12 PASS` | Zero regressions in external conformance runner |
| `logic/@bomb-bound` (`--heap-size 16777216 --heap-limit 16777216`) | `6/6 PASS` | Mixfix/DAG, HO beta, syntactic/AC Diophantine, diverging TRS/Completion/FOL, Buchberger/ROBDD, DIMACS/TPTP/algebra/modal bombs cleanly rejected |
| `make docs && make check-docs-generated` | `PASS (0)` | `docs/lib/logic` up to date (`67` files), `docs/lib/README.md` up to date |
| `bin/rune-test run 'cross/@examples'` | `6/6 PASS` | `ExampleProjects.audit ()` confirms all 3 `examples/logic/*.build` entries classified under `RuneOnly` |
| `bin/rune-test run 'scenarios/install/rbc'` | `6/6 PASS` | 101.4 s wall; installed tree builds and executes cleanly |
| `bin/rune-test run --tier docs-consistency` | `11/11 PASS` | All links, headings, ASCII, and documentation invariants verified |

Note on host E Prover: `/usr/bin/eprover` (`E 3.0.03-DEBUG Shangri-La`) on
Ubuntu 24.04 (`eprover 3.0.03+ds-1` / `libpicosat 965-2`) hits an upstream
packaging bug (`che_proofcontrol.c:163: sat_solver_init: Assertion 'status'
failed`, `rc=134`) because Ubuntu's `libpicosat.so.1` was built without
`-DTRACE`. `tests/runner/logicconf.sml` includes the full live
`eprover --auto --tptp3-format` harness (auto-activated whenever `eprover`
passes its startup probe), transparently reports the host bug in its oracle
banner, and cross-checks Cases 7 and 8 live against **Z3 4.8.12** and
**SWI-Prolog 9.0.4** (while `Fol.toTptp` syntax was also independently
validated).

### Performance Highlights (`tests/lib/logic/bench.sml`, `-O2 --count --bench`)

Total run: `7,377.5 ms` (`1,178,051,724` VM instructions, `2,046,131,704` bytes
allocated, `67,253,632` objects); default smoke mode completes `7/7` tests in
`1.09 s` under a 16 MiB fixed heap.

| Workload | Scope | Time (ms) | Throughput | Key Metrics |
|---|---|---:|---:|---|
| Mixfix FO + HO round-trips (`Pretty.doc`) | 300 FO + 160 HO | 2,209.6 | 243.7 / 163.5 rt/s | ASCII + Unicode + binders, 100% alpha-eq |
| Syntactic Martelli-Montanari + Plotkin lgg | 4,800 problems | 97.7 | 49.1 k prob/s | 100% verified |
| AC Stickel/Contejean-Devie (`2-2`, `3-2`, `AC1`) | 25 + 3 problems | 245.6 | 1.1 k unif/s | Exact CSU counts `7`, `25`, `1` |
| Unitary Boolean Ring SVE / Loewenheim | 1,200 problems | 36.2 | 33.2 k prob/s | Unitary MGU verified |
| Miller $L_\lambda$ HO pattern unification | 1,500 problems | 121.9 | 12.3 k prob/s | Imitation, permutation, pruning, flex-flex |
| Huet (1981) Group 10-rule completion | 20 completions | 253.2 | 79.0 comp/s | 10 rules, 104 iters/run, Newman confluent |
| Peterson-Stickel AC Abelian Group completion | 4 completions | 2,172.6 | 1.8 comp/s | 5 AC rules, 117 iters/run, `eqProof` verified |
| CDCL + verified RUP on `PHP(6,5)` | 5 x (30v, 81c) | 37.8 | 18.9 k rup/s | UNSAT, 143 verified RUP lemmas/run (`7.6 ms`/run) |
| CDCL + RUP Random 3-SAT `(45v/195c)` | 25 instances | 30.2 | 827.6 inst/s | 17 SAT / 8 UNSAT, 365 verified RUP lemmas |
| FOL `OrderedResolution` + `Superposition` | 16 + 15 proofs | 1,002.3 | 24.5 / 43.1 thm/s | Incl. Pelletier 34/47 (Steamroller)/48 & Group eq |
| Modal Kripke Tableaux (`K/T/S4/S5/K_n`) | 640 decisions | 435.1 | 1.5 k dec/s | 320 proofs + 320 verified countermodels |
| `RatGroebner` Cyclic-4 (`GrevLex` over $\mathbb{Q}$) | 100 bases | 49.0 | 2.0 k gb/s | 7 gens, 8 S-polys, 13 GM skipped (**61.9% saved**) |
| `Gf2Groebner` 3-coloring + Boolean SAT | 10 x (K3+K4+PHP32) | 173.4 | 173.0 gb/s | 132 S-polys, 737 GM skipped (**84.8% saved**) |

### Visual Example Verification (`examples/logic/`)

- `completion_rewriting_and_groebner`: validated `1057x607` PNG (`65,344` B,
  `Png.decode` luma variance `886.57`), SVG 2 (`539,593` B, `SvgValidate` `0`
  diags), `%PDF-2.0` (`16,975` B, `PdfValidate` `0` diags), `group_completion.v`
  (`1,910` B), `group_rewrite.dot` (`1,411` B).
- `sat_modal_and_fol_prover`: validated `1057x607` PNG (`91,584` B,
  `Png.decode` luma variance `1847.94`), SVG 2 (`627,180` B, `SvgValidate` `0`
  diags), `%PDF-2.0` (`19,998` B, `PdfValidate` `0` diags),
  `sat_rup_refutation.v` (`13,901` B), `fol_refutation.dot`, `kripke_model.dot`,
  and `bdd.dot`. Both rendered PNGs were visually inspected with zero text
  clipping or overlap.

---

## References

### Foundational Books & Papers

- **F. Baader & T. Nipkow (1998)**, *Term Rewriting and All That* (Cambridge University Press).
- **G. Birkhoff (1935)**, *On the Structure of Abstract Algebras*, Proc. Cambridge Phil. Soc. 31, 433-454.
- **J. A. Robinson (1965)**, *A Machine-Oriented Logic Based on the Resolution Principle*, JACM 12(1), 23-41.
- **A. Martelli & U. Montanari (1982)**, *An Efficient Unification Algorithm*, ACM TOPLAS 4(2), 258-282.
- **G. D. Plotkin (1970)**, *A Note on Inductive Generalization*, Machine Intelligence 5, 153-163.
- **M. E. Stickel (1981)**, *A Unification Algorithm for Associative-Commutative Functions*, JACM 28(3), 423-434; **F. Fages (1987)**, *Associative-Commutative Unification*, J. Symbolic Computation 3(3), 257-275; **E. Contejean & H. Devie (1994)**, *An Efficient Incremental Algorithm for Solving Systems of Linear Diophantine Equations*, Information and Computation 113(1), 143-172.
- **W. Buettner & H. Simonis (1987)**, *Embedding Boolean Expressions into Logic Programming*, J. Symbolic Computation 4(2), 191-205; **U. Martin & T. Nipkow (1989)**, *Boolean Unification -- The Story So Far*, J. Symbolic Computation 7(3-4), 275-293.
- **F. Baader & K. U. Schulz (1996)**, *Unification in the Union of Disjoint Equational Theories: Combining Decision Procedures*, J. Symbolic Computation 21(2), 211-243.
- **D. Miller (1991)**, *A Logic Programming Language with Lambda-Abstraction, Function Variables, and Simple Unification*, J. Logic and Computation 1(4), 497-536; **T. Nipkow (1993)**, *Functional Unification of Higher-Order Patterns*, LICS 1993, 64-74.
- **D. E. Knuth & P. B. Bendix (1970)**, *Simple Word Problems in Universal Algebras*, Computational Problems in Abstract Algebra, 263-297.
- **G. Huet (1981)**, *A Complete Proof of Correctness of the Knuth-Bendix Completion Algorithm*, JCSS 23(1), 11-21.
- **L. Bachmair, N. Dershowitz & D. A. Plaisted (1989)**, *Completion Without Failure*, Resolution of Equations in Algebraic Structures, Vol. 2, 1-30.
- **G. E. Peterson & M. E. Stickel (1981)**, *Complete Sets of Reductions for Some Equational Theories*, JACM 28(2), 233-264.
- **L. Bachmair & H. Ganzinger (1994, 2001)**, *Rewrite-Based Equational Theorem Proving with Selection and Simplification*, J. Logic and Computation 4(3), 217-247; *Resolution Theorem Proving*, Handbook of Automated Reasoning, Vol. I, 19-99.
- **M. Davis, G. Logemann & D. Loveland (1962)**; **J. Marques-Silva & K. Sakallah (1999)**; **M. Moskewicz et al. (2001 Chaff)**; **A. Van Gelder (2008)**, *Verifying RUP Proofs of Propositional Unsatisfiability*, ISAIM 2008.
- **R. E. Bryant (1986)**, *Graph-Based Algorithms for Boolean Function Manipulation*, IEEE Trans. Computers C-35(8), 677-691.
- **M. Fitting (1983)**, *Proof Methods for Modal and Intuitionistic Logics* (Reidel); **P. Blackburn, M. de Rijke & Y. Venema (2001)**, *Modal Logic* (Cambridge University Press).
- **N. A. Danielsson & U. Norell (2011)**, *Parsing Mixfix Operators*, IFL 2008 / LNCS 5836, 80-99.
- **R. Nieuwenhuis & A. Oliveras (2005)**, *Proof-Producing Congruence Closure*, RTA 2005 / LNCS 3467, 453-468.
- **B. Buchberger (1965)**; **R. Gebauer & H. M. Moeller (1988)**, *On an Installation of Buchberger's Algorithm*, J. Symbolic Computation 6(2-3), 275-286; **A. Giovini, T. Mora, G. Niesi, L. Robbiano & C. Traverso (1991)**, *"One Sugar Cube, Please" or Selection Strategies in the Buchberger Algorithm*, ISSAC 1991, 49-54; **D. A. Cox, J. Little & D. O'Shea (2015)**, *Ideals, Varieties, and Algorithms* (4th ed., Springer).

### Reference Implementations & Host Oracles

- **SWI-Prolog 9.0.4** (`/usr/bin/swipl`: `unify_with_occurs_check/2`, `library(clpb)`, SLD resolution), **GNU Prolog 1.4.5**, **Python 3.12.3 + SymPy 1.12** (`groebner`, `satisfiable`, `unify`), and **The Rocq Prover 9.3.0** (`/home/ruud/.local/bin/coqc`).

### Related Rune Documents

- [finance.md](finance.md) (`lib/finance`: zero-graphics Rune-only library precedent `D11`)
- [calendar.md](calendar.md) (`lib/calendar`: Rune-only `D9`, `calendarconf`, 16 MiB bomb bound)
- [plot.md](plot.md) (`lib/math`, `lib/draw`, `lib/plot`, Rune-only `D9`)
- [pdf.md](pdf.md), [image.md](image.md), [svg.md](svg.md), [xml.md](xml.md), [xml-part2.md](xml-part2.md)
- [haskell98.md](../language/haskell98.md) (`D42` Rune-only library precedent)

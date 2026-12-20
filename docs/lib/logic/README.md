# Logic, universal algebra, term rewriting, unification, and Groebner bases

Pure native Standard ML computational logic, universal algebra, general mixfix
parsing, unification modulo theories, term rewriting, completion, SAT/ROBDD,
first-order superposition, modal tableaux, and Buchberger Groebner basis
library built over `lib/collections`, `lib/binary`, `lib/unicode`, `lib/pretty`,
`lib/digest`, `lib/rational`, `lib/bdd`, and `lib/source`, with zero graphics
dependencies and zero C FFI.

Provides sorted [`Signature`](str/Signature.md) and first-order [`Term`](str/Term.md) / higher-order [`HoTerm`](str/HoTerm.md)
representations; precedence-layered [`Mixfix`](str/Mixfix.md) parsing with `SourcePos` spans;
[`UniversalAlgebra`](str/UniversalAlgebra.md) congruence closure and finite model finding; [`TermOrder`](str/TermOrder.md)
(LPO/KBO/MPO) and [`Unify`](str/Unify.md) (syntactic, C, AC, AC1, Boolean rings, and
higher-order pattern unification); [`Rewrite`](str/Rewrite.md) and [`Completion`](str/Completion.md) (Knuth-Bendix,
Huet, ordered, and Peterson-Stickel AC); CDCL/DPLL [`Sat`](str/Sat.md) and `Bdd` bridge;
[`Fol`](str/Fol.md) superposition and [`Modal`](str/Modal.md) tableaux; [`GroebnerFn`](fun/GroebnerFn.md) ([`RatGroebner`](str/RatGroebner.md),
[`Gf2Groebner`](str/Gf2Groebner.md), [`PrimeFieldFn`](fun/PrimeFieldFn.md)); [`Theories`](str/Theories.md); and [`ProofExport`](str/ProofExport.md).

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Logic and solvers

| Signature |  |
| --- | --- |
| [`COEFF_FIELD`](sig/COEFF_FIELD.md) | Exact coefficient field abstraction, multivariate polynomial rings, and Buchberger's Groebner basis algorithm with Gebauer-Moller criteria, Sugar selection, reduced bases, cofactor certificates, and ideal operations. |
| [`COMPLETION`](sig/COMPLETION.md) | Equational completion procedures: Classic Knuth-Bendix (with step-level abstract KB rules), Huet's (1981) fair inter-reducing completion, Ordered / Unfailing Completion (Bachmair-Dershowitz-Plaisted), and Peterson-Stickel AC-Completion, with verifiable equational proof chains. |
| [`FOL`](sig/FOL.md) | First-order logic with and without equality: Prenex/Skolem clausification, TPTP CNF/FOF subset codec, pure binary resolution, and Given-Clause Ordered Resolution &amp; Superposition with independently checkable refutation DAGs. |
| [`GROEBNER`](sig/GROEBNER.md) | Multivariate polynomial arithmetic and Buchberger's Groebner basis engine parameterized over an exact [`COEFF_FIELD`](sig/COEFF_FIELD.md). |
| [`HO_TERM`](sig/HO_TERM.md) | Simply-typed higher-order signatures and locally nameless lambda terms supporting HOL, quantified FOL, lambda calculus, beta-eta normalization, and lossless embeddings from binder-free first-order terms. |
| [`MIXFIX`](sig/MIXFIX.md) | General mixfix parser with precedence/associativity layers, ambiguity detection, ASCII/Unicode aliases, and parenthesis-minimal Pretty.doc printing for both first-order Term.t and higher-order HoTerm.t. |
| [`MODAL`](sig/MODAL.md) | Propositional and multi-modal logics (K, T, D, B, K4, S4, S5, K\_n): Kripke semantic tableaux with subset/ancestor blocking returning closed proofs or finite Kripke countermodels, plus Standard Translation to FOL. |
| [`PROOF_EXPORT`](sig/PROOF_EXPORT.md) | Pure-text proof and graph exporters: Rocq / Coq 9.3.0 `.v` proof scripts for equational, rewrite, propositional, and lambda proofs, plus Graphviz DOT diagrams for FOL refutations, Kripke models, ROBDDs, and congruence graphs. |
| [`REWRITE`](sig/REWRITE.md) | First-order and AC-modulo term rewriting systems (TRS), verifiable rewrite proof chains, critical pairs, and Newman local-confluence checks. |
| [`SAT`](sig/SAT.md) | Efficient propositional logic representations and solvers: Tseitin and standard CNF, DIMACS codec, classic DPLL, production CDCL (2-watched literals, 1-UIP, VSIDS, Luby restarts, RUP proofs), and `Term.t <-> Bdd` conversion over `lib/bdd`. |
| [`SIGNATURE`](sig/SIGNATURE.md) | Many-sorted first-order signatures with algebraic theory properties and general mixfix operator syntax declarations. |
| [`TERM`](sig/TERM.md) | Binder-free many-sorted first-order terms, positions, equations, and substitutions for unification, rewriting, completion, and clausal ATP. |
| [`TERM_ORDER`](sig/TERM_ORDER.md) | Reduction and simplification orders over first-order terms: Lexicographic Path Order (LPO), Knuth-Bendix Order (KBO) with weight-admissibility checking, and Multiset Path Order (MPO). |
| [`THEORIES`](sig/THEORIES.md) | Built-in catalog of standard logic and universal algebra signatures (with rich mixfix syntax and Unicode aliases), canonical axiom suites, and classic finite benchmark algebras. |
| [`UNIFY`](sig/UNIFY.md) | Syntactic unification, matching, Plotkin anti-unification, E-unification modulo C, AC, AC1, and Boolean rings (Baader-Schulz combination), E-matching, and Miller L\_lambda higher-order pattern unification. |
| [`UNIVERSAL_ALGEBRA`](sig/UNIVERSAL_ALGEBRA.md) | Many-sorted Sigma-algebras, homomorphic term evaluation, finite countermodel checking and search, explainable congruence closure, and verifiable Birkhoff equational proof trees. |

## Functors

| Functor |  |
| --- | --- |
| [`PrimeFieldFn`](fun/PrimeFieldFn.md) | PrimeFieldFn: finite prime field GF(p) backed by `math/algebra` [`PrimeFieldFn`](fun/PrimeFieldFn.md). |
| [`GroebnerFn`](fun/GroebnerFn.md) | GroebnerFn: Buchberger Groebner bases over an exact coefficient field. |

---

<sub>Generated by runedoc; do not edit.</sub>

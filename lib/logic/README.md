# Logic, universal algebra, term rewriting, and unification

<!-- Area: Logic and solvers -->

Pure native Standard ML computational logic, universal algebra, general mixfix
parsing, unification modulo theories, term rewriting, completion, SAT/ROBDD,
first-order superposition, and modal tableaux library built over
`lib/logic/rewrite`, `lib/collections`, `lib/binary`, `lib/unicode`,
`lib/pretty`, `lib/digest`, `lib/bdd`, `lib/source`, and `lib/dot`, with zero
graphics dependencies and zero C FFI.

Provides sorted `Signature` and first-order `Term` / higher-order `HoTerm`
representations; precedence-layered `Mixfix` parsing with `SourcePos` spans;
`UniversalAlgebra` congruence closure and finite model finding; `TermOrder`
(LPO/KBO/MPO) and `Unify` (syntactic, C, AC, AC1, Boolean rings, and
higher-order pattern unification); `Rewrite` and `Completion` (Knuth-Bendix,
Huet, ordered, and Peterson-Stickel AC); CDCL/DPLL `Sat` and `Bdd` bridge;
`Fol` superposition and `Modal` tableaux; `Theories`; and `ProofExport`.
(Multivariate Groebner bases live in `lib/math/poly`.)

# Logic, universal algebra, term rewriting, unification, and Groebner bases

<!-- Area: Logic and solvers -->

Pure native Standard ML computational logic, universal algebra, general mixfix
parsing, unification modulo theories, term rewriting, completion, SAT/ROBDD,
first-order superposition, modal tableaux, and Buchberger Groebner basis
library built over `lib/collections`, `lib/binary`, `lib/unicode`, `lib/pretty`,
`lib/digest`, `lib/rational`, `lib/bdd`, and `lib/source`, with zero graphics
dependencies and zero C FFI.

Provides sorted `Signature` and first-order `Term` / higher-order `HoTerm`
representations; precedence-layered `Mixfix` parsing with `SourcePos` spans;
`UniversalAlgebra` congruence closure and finite model finding; `TermOrder`
(LPO/KBO/MPO) and `Unify` (syntactic, C, AC, AC1, Boolean rings, and
higher-order pattern unification); `Rewrite` and `Completion` (Knuth-Bendix,
Huet, ordered, and Peterson-Stickel AC); CDCL/DPLL `Sat` and `Bdd` bridge;
`Fol` superposition and `Modal` tableaux; `GroebnerFn` (`RatGroebner`,
`Gf2Groebner`, `PrimeFieldFn`); `Theories`; and `ProofExport`.

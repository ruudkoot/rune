# Term rewriting and completion core

<!-- Area: Logic and solvers -->

Pure lightweight Standard ML term-rewriting, reduction-order, unification, and
Knuth-Bendix completion library extracted from `lib/logic` over
`lib/collections` and `lib/digest`, with zero `lib/bdd`, `lib/dot`,
`lib/pretty`, `lib/source`, `SAT`, `FOL`, or `Modal` dependencies.

Provides many-sorted `Signature`, first-order `Term` and simply-typed
higher-order `HoTerm` representations, `TermOrder` (LPO/KBO/MPO), `Unify`
(syntactic, C, AC, AC1, Boolean rings, and higher-order pattern unification),
`Rewrite` (normalization, proof chains, critical pairs, and Newman confluence),
`Completion` (classic Knuth-Bendix, Huet, ordered/unfailing, and
Peterson-Stickel AC), and the `RewriteCore` umbrella structure.

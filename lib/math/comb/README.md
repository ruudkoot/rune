# Algebraic Combinatorics

<!-- Area: Mathematics -->

Pure Standard ML '97 algebraic combinatorics covering Young tableaux, the
Robinson-Schensted-Knuth correspondence, Jeu de Taquin, Schutzenberger
evacuation, the plactic monoid, symmetric functions in all five classical
bases, and verified interfaces for incidence designs, Hadamard matrices,
algebraic graphs, and exact integer flow networks.

## Modules

- `Tableau` (`TABLEAU`): Standard, semistandard, and skew Young tableaux in
  English notation, hook-length and hook-content dimension formulas, SYT/SSYT
  enumeration, bijective Robinson-Schensted-Knuth (`rsk`, `rskInverse`,
  `rskBiword`, `rskBiwordInverse`), Jeu de Taquin (`jeuDeTaquin`, `rectify`),
  Bender-Knuth promotion and Schutzenberger `evacuation` / `dualEvacuation`,
  Knuth equivalence (`knuthEquivalent`), and the plactic monoid product
  (`placticProduct`).
- `SymFn` (`SYM_FN`): Symmetric functions over any commutative
  `RingCtx.ring_ctx` in all five classical bases (`Schur`, `Elem`, `Homog`,
  `Power`, `Mono`) with exact transitions (Kostka matrices, Jacobi-Trudi,
  Murnaghan-Nakayama), `omega` involution, Hall `innerProduct`,
  Littlewood-Richardson coefficients (`lrCoeff`), `skewSchur`, plethysm via
  power-sum Adams operations (`plethysm`), `frobeniusChar`, and
  `evalPolynomial`.
- `DESIGN`, `HADAMARD`, `ALG_GRAPH`, `ALG_NETWORK`: Verified P8.M0 module
  signatures for incidence structures and `t`-designs, Hadamard matrices,
  algebraic graph/multigraph bridges over `lib/graph`, and exact `IntInf.int`
  capacity flow networks.

## Quick start

    (* Load via `rune --library collections --library random --library rational --library graph --library graph/exact --library math/algebra --library math/nt --library math/poly --library math/linalg --library sparse/exact --library math/comb` *)
    val (p, q) = Tableau.rsk [3, 1, 4, 1, 5, 9, 2, 6]
    val w = Tableau.rskInverse (p, q)
    val s2 = SymFn.basisElem RingCtx.intRingCtx (SymFn.Schur, [2])
    val ple = SymFn.plethysm RingCtx.intRingCtx (s2, s2)

# Motivic L-Functions and Hypergeometric Motives

<!-- Area: Mathematics, time, and finance -->

High-level motivic L-functions (`LFun`) over `LSeries` and
Roberts-Rodriguez-Villegas-Watkins hypergeometric motives (`Hgm`) in pure
Standard ML '97 over Rune's GMP-backed `IntInf`, `lib/rational`,
`lib/math/algebra`, `lib/math/nt`, `lib/math/poly`, `lib/math/linalg`,
`lib/math/realinf`, `lib/math/nf`, `lib/math/curve`, and `lib/math/modform`.

## Modules

- `LFun` (`LFUN`): Motivic L-function constructors (`create`, `riemannZeta`,
  `fromDirichlet`, `fromNf`, `fromHecke`, `fromGChar`, `fromEll`,
  `fromGenus2`, `fromMf`, `fromEtaQuo`, `fromQf`, `fromArtin`), algebraic
  combinators (`mul`, `divL`, `dual`, `shift`, `twist`, `symPow`), and
  evaluation/inspection (`toSpec`, `an`, `params`, `conductor`, `large`,
  `mfSpec`, `mfFromLfun`).
- `Hgm` (`HGM`): Hypergeometric motive families (`init`, `alpha`, `gamma`,
  `cyclo`, `params`, `isSymmetrical`, `twist`, `byDegree`), finite-field trace
  formulas and local Euler factors (`coef`, `coefs`, `eulerFactor`), and
  global motivic L-functions with wild-prime conductor determination (`toLFun`).

## Quick start

    (* Load via `rune --library rational --library math/algebra --library math/nt --library math/poly --library math/linalg --library math/realinf --library math/nf --library math/curve --library math/modform --library math/lfun` *)
    val h1 = Hgm.init ([1, 1], [2, 2])
    val l1 = Hgm.toLFun (h1, Rational.fromInt 4)
    val c = #conductor (LFun.params l1)  (* 24 *)

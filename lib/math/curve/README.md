# Elliptic & Hyperelliptic Curves

<!-- Area: Mathematics, time, and finance -->

Elliptic curves over `Q`, number fields `K`, finite fields `F_q`, `C`, `Q_p`,
and generic `RingCtx.field_ctx` domains in pure Standard ML '97 over Rune's
GMP-backed `IntInf`, `lib/rational`, `lib/random`, `lib/compress`,
`lib/math/algebra`, `lib/math/nt`, `lib/math/poly`, `lib/math/padic`,
`lib/math/linalg`, `lib/math/realinf`, and `lib/math/nf`.

## Modules

- `Ell` (`ELL`): Generic Weierstrass group law and invariants over any
  `RingCtx.field_ctx` (`invariantsCtx`, `fromJCtx`, `isOnCurveCtx`, `addCtx`,
  `negCtx`, `subCtx`, `mulCtx`, `changeCurveCtx`, `changePointCtx`,
  `changePointInvCtx`, `changeComposeCtx`, `changeInvertCtx`, `divPolCtx`,
  `xnCtx`, `isogenyCtx`, `isogenyApplyCtx`, `weilPairingCtx`), curves over `Q`
  (`initQ`, `fromEqn`, `modelQ`, `ordinateQ`, `localRed`, `globalRed`,
  `minimalModel`, `minimalDisc`, `integralModel`, `minimalTwist`, `tamagawa`,
  `rootNo`, `twist`, `torsQ`, `orderQ`, `isDivisible`, `nonSingularMultiple`,
  `isIsomQ`, `isCmQ`, `isomatQ`, `isotreeQ`), finite-field curves and SEA
  point counting (`initFf`, `cardFf`, `traceFf`, `charPolyFf`, `groupFf`,
  `logFf`, `tatePairingFf`, `isSupersingularFf`, `supersingularJ`, `ap`, `ak`,
  `an`, `modularEqn`), curves over number fields (`initNf`, `torsNf`,
  `localRedNf`, `globalRedNf`), complex analytic and formal group
  functions (`initC`, `periods`, `eta`, `eisNum`, `wp`, `zeta`, `sigma`,
  `ellJ`, `pointToZ`, `zToPoint`, `taniyama`, `formalDiff`, `formalLog`,
  `formalExp`, `formalW`, `formalPoint`), canonical heights, BSD, Heegner
  points, and 2-descent (`height`, `bil`, `heightMatrix`, `lSeriesSpec`, `l1`,
  `analyticRank`, `bsd`, `modDegree`, `maninConstant`, `heegner`,
  `heegnerTwist`, `rankInit`, `rank`, `twoCover`, `generators`, `saturation`,
  `ratPoints`), and `p`-adic curves and heights (`initPadic`, `padicFrobenius`,
  `padicS2`, `padicLog`, `padicHeight`, `padicHeightMatrix`,
  `padicRegulator`).
- `EllDb` (`ELL_DB`): Cremona elliptic curve database lookup and streaming
  (`convertName`, `formatName`, `identify`, `searchByName`,
  `searchByConductor`, `forEll`), with built-in Cremona tables for
  conductors `N <= 100` and PARI `elldata` file loading.
- `Hyperell` (`HYPERELL`): Hyperelliptic and genus-2 curves `y^2 + Q(x)*y = P(x)`
  (`discQ`, `genus`, `isOnCurveCtx`, `ordinateQ`, `changeCurveCtx`,
  `changePointCtx`, `changePointInvCtx`, `changeComposeCtx`, `changeInvertCtx`,
  `genus2Igusa`, `genus2Red`, `red`, `minimalModel`, `minimalDisc`,
  `extremalModels`, `padicFrobenius`, `charPoly`, `genus2CharPoly`, `periods`,
  `ratPoints`, `auto`, `isIsom`).

## Quick start

    (* Load via `rune --library rational --library random --library math/algebra --library math/nt --library math/poly --library math/padic --library math/linalg --library math/realinf --library math/nf --library math/curve` *)
    val w = {a1 = Rational.zero, a2 = Rational.fromInt (~1),
             a3 = Rational.one, a4 = Rational.fromInt (~10),
             a6 = Rational.fromInt (~20)}
    val e = Ell.initQ {model = w, prec = 128}
    val gr = Ell.globalRed e     (* conductor = 11 *)
    val tr = Ell.torsQ e         (* Z/5Z *)
    val ap101 = Ell.ap (e, IntInf.fromInt 101)
    val dbEntry = EllDb.searchByName (MathData.defaultConfig, "37a1")

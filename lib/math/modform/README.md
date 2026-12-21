# Modular Forms and Modular Symbols

<!-- Area: Mathematics, time, and finance -->

Classical modular forms of integer and half-integral weight on `Gamma_0(N)`
and `Gamma_1(N)` with Nebentypus, Manin and Farey modular symbols on
`Gamma_0(N)`, and Pollack-Stevens overconvergent `p`-adic modular symbols in
pure Standard ML '97 over Rune's GMP-backed `IntInf`, `lib/rational`,
`lib/math/algebra`, `lib/math/nt`, `lib/math/poly`, `lib/math/padic`,
`lib/math/linalg`, `lib/math/realinf`, `lib/math/nf`, and `lib/math/curve`.

## Modules

- `ModForm` (`MOD_FORM`): Closed-form Riemann-Roch / Cohen-Oesterle space
  dimensions (`dim`), Sturm bounds (`sturm`), Eichler-Selberg / Hijikata trace
  forms (`traceForm`), modular form spaces and bases (`init`, `spaceOf`,
  `basis`, `toBasis`, `params`, `describe`, `fields`, `embed`), Hecke
  eigenform decomposition (`eigenBasis`, `split`), built-in constructors
  (`delta`, `ek`, `eh`, `theta`, `eisenstein`, `fromEll`, `fromEtaQuo`,
  `fromQf`), Fourier `q`-expansions (`coef`, `coefs`), Hecke operators
  (`hecke`, `heckeMat`), Atkin-Lehner involutions (`atkinInit`, `atkin`,
  `atkinEigenvalues`), cusps and cosets (`cusps`, `numCusps`, `cuspWidth`,
  `cuspIsRegular`, `cuspVal`, `cosets`, `toCoset`), analytic evaluation and
  expansions (`eval`, `slashExpansion`, `taylor`), modular symbols, period
  polynomials, Petersson inner products, and Manin periods (`symbol`,
  `symbolEval`, `periodPol`, `periodPolBasis`, `petersson`, `manin`),
  differential and Rankin-Cohen operators (`deriv`, `derivE2`, `bracket`),
  Shimura lifts and Kohnen plus-spaces (`shimura`, `kohnenBasis`,
  `kohnenEigenBasis`, `kohnenBijection`), weight-1 projective Galois
  representations (`galoisType`, `galoisProjRep`), search and `L`-functions
  (`search`, `eigenSearch`, `lSeriesSpec`), and level and algebra operations
  (`conductor`, `linear`, `mul`, `divF`, `pow`, `shift`, `bd`, `toNew`,
  `twist`, `isCm`, `isEqual`, `isEtaQuo`).
- `ModSym` (`MOD_SYM`): Modular symbol spaces and subspaces on `Gamma_0(N)`
  (`init`, `getLevel`, `getWeight`, `getSign`, `dim`, `cuspidal`,
  `eisenstein`, `newSpace`), Farey symbols and hyperbolic fundamental polygons
  (`cosets`, `farey`, `polygon`, `pathGens`, `pathLog`), Hecke and
  Atkin-Lehner operators, eigenform splitting, and integral lattices (`hecke`,
  `atkinLehner`, `star`, `split`, `lattice`, `qExpansion`, `petersson`),
  elliptic curve symbols and strong Weil curves (`fromEll`, `fromHecke`,
  `fromCusp`, `eval`, `isSymbol`, `ellWeilCurve`), and Pollack-Stevens
  overconvergent `p`-adic modular symbols and `p`-adic `L`-functions
  (`padicInit`, `toOms`, `omsEval`, `padicMoments`, `padicSeries`, `padicL`,
  `ellPadicL`, `ellPadicLambdaMu`, `ellPadicBsd`).

## Quick start

    (* Load via `rune --library rational --library math/algebra --library math/nt --library math/poly --library math/padic --library math/linalg --library math/realinf --library math/nf --library math/curve --library math/modform` *)
    val g11 = ZnStar.init (IntInf.fromInt 11)
    val triv11 = ZnStar.conreyChar (g11, IntInf.fromInt 1)
    val p = {level = 11, weight = Rational.fromInt 2, nebentypus = (g11, triv11)}
    val d = ModForm.dim (p, ModForm.NewCuspidal)  (* 1 *)
    val s = ModForm.init (p, ModForm.NewCuspidal)
    val eigs = ModForm.eigenBasis s
    val cs = ModForm.coefs (hd eigs, 7, NONE)     (* [0, 1, -2, -1, 2, 1, 2, -2] *)
    val ms = ModSym.init {level = 11, weight = 2, sign = 1}
    val dSym = ModSym.dim ms                      (* 2 *)

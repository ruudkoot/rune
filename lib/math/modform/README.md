# Modular Forms

<!-- Area: Mathematics, time, and finance -->

Classical modular forms of integer and half-integral weight on `Gamma_0(N)`
and `Gamma_1(N)` with Nebentypus in pure Standard ML '97 over Rune's GMP-backed
`IntInf`, `lib/rational`, `lib/math/algebra`, `lib/math/nt`, `lib/math/poly`,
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
  `cuspIsRegular`, `cuspVal`, `cosets`, `toCoset`), level and algebra
  operations (`conductor`, `linear`, `mul`, `divF`, `pow`, `shift`, `bd`,
  `deriv`, `toNew`, `twist`, `isCm`, `isEqual`, `isEtaQuo`).

## Quick start

    (* Load via `rune --library rational --library math/algebra --library math/nt --library math/poly --library math/linalg --library math/realinf --library math/nf --library math/curve --library math/modform` *)
    val g11 = ZnStar.init (IntInf.fromInt 11)
    val triv11 = ZnStar.conreyChar (g11, IntInf.fromInt 1)
    val p = {level = 11, weight = Rational.fromInt 2, nebentypus = (g11, triv11)}
    val d = ModForm.dim (p, ModForm.NewCuspidal)  (* 1 *)
    val s = ModForm.init (p, ModForm.NewCuspidal)
    val eigs = ModForm.eigenBasis s
    val cs = ModForm.coefs (hd eigs, 7, NONE)     (* [0, 1, -2, -1, 2, 1, 2, -2] *)

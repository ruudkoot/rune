# Modular Forms and Modular Symbols

<!-- Area: Mathematics -->

Classical modular forms of integer and half-integral weight on `Gamma_0(N)`
and `Gamma_1(N)` with Nebentypus, Manin and Farey modular symbols, congruence
subgroups, Brandt and supersingular modules, modular abelian varieties,
Hilbert and Bianchi modular forms, algebraic modular forms on definite
orthogonal and unitary groups, and admissible representations of `GL_2(Q_p)`
in pure Standard ML '97 over Rune's GMP-backed `IntInf`, `lib/rational`,
`lib/math/algebra`, `lib/math/nt`, `lib/math/poly`, `lib/math/padic`,
`lib/math/linalg`, `lib/math/realinf`, `lib/math/nf`, `lib/math/csa`, and
`lib/math/curve`.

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
- `CongSubgrp` (`CONG_SUBGRP`): Congruence and finite-index subgroups of
  `PSL_2(Z)` via Kulkarni Farey symbols (`psl2z`, `gamma0`, `gamma1`, `gamma`,
  `fromPredicate`, `fromFareySymbol`, `intersect`, `index`, `level`, `cusps`,
  `cuspWidth`, `ellipticPoints`, `genus`, `generators`, `fundamentalDomain`,
  `wordDecomposition`, `evalWord`).
- `BrandtMod` (`BRANDT_MOD`): Pizer-Kohel Brandt modules over definite
  quaternion Eichler orders in weight `2` and higher even weight `k >= 4`
  (`init`, `fromOrder`, `brandtMatrix`, `heckeOperator`, `eichlerTrace`,
  `thetaSeries`, `cuspidalSubspace`, `decompose`, `eigenformQExpansion`).
- `ModSS` (`MOD_SS`): Mestre-Oesterle supersingular divisor modules over
  `F_{p^2}` (`hassePoly`, `init`, `initWithLevel`, `jInvariants`,
  `eichlerDeuringMass`, `monodromyPairing`, `heckeOperator`,
  `frobeniusOperator`, `decompose`, `componentGroup`).
- `ModFormExt` (`MODFORM_EXT`): Half-integral weight forms, Kohnen plus-space,
  Shimura lift, explicit Pollack-Stevens truncated distributions `D_k(p^M)`,
  winding elements, intersection pairings, and algebraic modular degrees
  (`halfWeightSpace`, `cohenEisenstein`, `kohnenPlusBasis`, `shimuraLift`,
  `distFromMoments`, `distAct`, `omsInit`, `omsLiftClassical`, `omsApplyUp`,
  `windingElement`, `intersectionPairing`, `modularDegree`).
- `ModAbVar` (`MOD_AB_VAR`): Modular abelian varieties `J_0(N)`, `J_1(N)`, and
  optimal quotients `A_f` (`jZero`, `jOne`, `fromNewform`, `dimension`,
  `isSimple`, `integralHomology`, `isogenyDecomposition`, `heckeOperator`,
  `atkinLehner`, `endomorphismAlgebraDim`, `frobeniusCard`, `torsionMultiple`,
  `cuspidalTorsionOrder`, `componentGroup`, `modularDegree`, `lSeriesData`).
- `HilbertMF` (`HILBERT_MF`): Dembele-Donnelly-Voight Hilbert modular forms
  over totally real number fields via definite quaternion Eichler orders
  (`hilbertSpace`, `dimension`, `cuspidalDimension`, `quaternionAlgebra`,
  `leftIdealClassCount`, `mass`, `heckeOperator`, `atkinLehner`,
  `cuspidalSubspace`, `newformDecomposition`).
- `BianchiMF` (`BIANCHI_MF`): Cremona / Gunnells-Yasaki weight-2 Bianchi
  modular forms over Euclidean imaginary quadratic fields via hyperbolic
  3-space polyhedral tessellations (`bianchiSpace`, `fromField`, `cusps`,
  `cuspCount`, `homologyDim`, `cuspidalDimension`, `heckeOperator`,
  `atkinLehner`, `newformDecomposition`).
- `AlgMF` (`ALG_MF`): Assaf-Greenberg-Hein-Voight algebraic modular forms on
  definite orthogonal and unitary lattice genera via `LatticeExt` and Kneser
  `p`-neighbors (`orthogonalSpace`, `unitarySpace`, `dimension`, `genusSize`,
  `genusRepresentatives`, `automorphismOrders`, `mass`, `peterssonWeights`,
  `heckeOperator`, `heckeOperatorK`, `cuspidalSubspace`, `isSelfAdjoint`,
  `eigenformDecomposition`).
- `AdmissibleGL2` (`ADMISSIBLE_GL2`): Loeffler-Weinstein smooth admissible
  representations of `GL_2(Q_p)` and local components of classical newforms
  bridged to `LocalGalRep` (`principalSeries`, `unramifiedPrincipalSeries`,
  `steinberg`, `special`, `dihedralSupercuspidal`, `localComponent`,
  `localComponentFromModForm`, `kind`, `conductorExponent`, `isMinimal`,
  `eulerFactor`, `localRootNumber`, `weilDeligne`).

## Quick start

    (* Load via `rune --library rational --library math/algebra --library math/nt --library math/poly --library math/padic --library math/linalg --library math/realinf --library math/nf --library math/csa --library math/curve --library math/modform` *)
    val g11 = ZnStar.init (IntInf.fromInt 11)
    val triv11 = ZnStar.conreyChar (g11, IntInf.fromInt 1)
    val p = {level = 11, weight = Rational.fromInt 2, nebentypus = (g11, triv11)}
    val d = ModForm.dim (p, ModForm.NewCuspidal)  (* 1 *)
    val s = ModForm.init (p, ModForm.NewCuspidal)
    val eigs = ModForm.eigenBasis s
    val cs = ModForm.coefs (hd eigs, 7, NONE)     (* [0, 1, -2, -1, 2, 1, 2, -2] *)
    val ms = ModSym.init {level = 11, weight = 2, sign = 1}
    val dSym = ModSym.dim ms                      (* 2 *)

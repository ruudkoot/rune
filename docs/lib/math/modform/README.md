# Modular Forms and Modular Symbols

Classical modular forms of integer and half-integral weight on `Gamma_0(N)`
and `Gamma_1(N)` with Nebentypus, Manin and Farey modular symbols, congruence
subgroups, Brandt and supersingular modules, modular abelian varieties,
Hilbert and Bianchi modular forms, algebraic modular forms on definite
orthogonal and unitary groups, and admissible representations of `GL_2(Q_p)`
in pure Standard ML '97 over Rune's GMP-backed `IntInf`, `lib/rational`,
`lib/math/algebra`, `lib/math/nt`, `lib/math/poly`, `lib/math/padic`,
`lib/math/linalg`, `lib/math/realinf`, `lib/math/nf`, `lib/math/csa`, and
`lib/math/curve`.

\#\# Modules

- [`ModForm`](str/ModForm.md) ([`MOD_FORM`](sig/MOD_FORM.md)): Closed-form Riemann-Roch / Cohen-Oesterle space
  dimensions (`dim`), Sturm bounds (`sturm`), Eichler-Selberg / Hijikata trace
  forms (`traceForm`), modular form spaces and bases (`init`, `spaceOf`,
  `basis`, `toBasis`, `params`, `describe`, `fields`, `embed`), Hecke
  eigenform decomposition (`eigenBasis`, `split`), built-in constructors
  (`delta`, `ek`, `eh`, `theta`, `eisenstein`, `fromEll`, `fromEtaQuo`,
  `fromQf`), Fourier `q`\-expansions (`coef`, `coefs`), Hecke operators
  (`hecke`, `heckeMat`), Atkin-Lehner involutions (`atkinInit`, `atkin`,
  `atkinEigenvalues`), cusps and cosets (`cusps`, `numCusps`, `cuspWidth`,
  `cuspIsRegular`, `cuspVal`, `cosets`, `toCoset`), analytic evaluation and
  expansions (`eval`, `slashExpansion`, `taylor`), modular symbols, period
  polynomials, Petersson inner products, and Manin periods (`symbol`,
  `symbolEval`, `periodPol`, `periodPolBasis`, `petersson`, `manin`),
  differential and Rankin-Cohen operators (`deriv`, `derivE2`, `bracket`),
  Shimura lifts and Kohnen plus-spaces (`shimura`, `kohnenBasis`,
  `kohnenEigenBasis`, `kohnenBijection`), weight-1 projective Galois
  representations (`galoisType`, `galoisProjRep`), search and `L`\-functions
  (`search`, `eigenSearch`, `lSeriesSpec`), and level and algebra operations
  (`conductor`, `linear`, `mul`, `divF`, `pow`, `shift`, `bd`, `toNew`,
  `twist`, `isCm`, `isEqual`, `isEtaQuo`).
- [`ModSym`](str/ModSym.md) ([`MOD_SYM`](sig/MOD_SYM.md)): Modular symbol spaces and subspaces on `Gamma_0(N)`
  (`init`, `getLevel`, `getWeight`, `getSign`, `dim`, `cuspidal`,
  `eisenstein`, `newSpace`), Farey symbols and hyperbolic fundamental polygons
  (`cosets`, `farey`, `polygon`, `pathGens`, `pathLog`), Hecke and
  Atkin-Lehner operators, eigenform splitting, and integral lattices (`hecke`,
  `atkinLehner`, `star`, `split`, `lattice`, `qExpansion`, `petersson`),
  elliptic curve symbols and strong Weil curves (`fromEll`, `fromHecke`,
  `fromCusp`, `eval`, `isSymbol`, `ellWeilCurve`), and Pollack-Stevens
  overconvergent `p`\-adic modular symbols and `p`\-adic `L`\-functions
  (`padicInit`, `toOms`, `omsEval`, `padicMoments`, `padicSeries`, `padicL`,
  `ellPadicL`, `ellPadicLambdaMu`, `ellPadicBsd`).
- [`CongSubgrp`](str/CongSubgrp.md) ([`CONG_SUBGRP`](sig/CONG_SUBGRP.md)): Congruence and finite-index subgroups of
  `PSL_2(Z)` via Kulkarni Farey symbols (`psl2z`, `gamma0`, `gamma1`, `gamma`,
  `fromPredicate`, `fromFareySymbol`, `intersect`, `index`, `level`, `cusps`,
  `cuspWidth`, `ellipticPoints`, `genus`, `generators`, `fundamentalDomain`,
  `wordDecomposition`, `evalWord`).
- [`BrandtMod`](str/BrandtMod.md) ([`BRANDT_MOD`](sig/BRANDT_MOD.md)): Pizer-Kohel Brandt modules over definite
  quaternion Eichler orders in weight `2` and higher even weight `k >= 4`
  (`init`, `fromOrder`, `brandtMatrix`, `heckeOperator`, `eichlerTrace`,
  `thetaSeries`, `cuspidalSubspace`, `decompose`, `eigenformQExpansion`).
- [`ModSS`](str/ModSS.md) ([`MOD_SS`](sig/MOD_SS.md)): Mestre-Oesterle supersingular divisor modules over
  `F_{p^2}` (`hassePoly`, `init`, `initWithLevel`, `jInvariants`,
  `eichlerDeuringMass`, `monodromyPairing`, `heckeOperator`,
  `frobeniusOperator`, `decompose`, `componentGroup`).
- [`ModFormExt`](str/ModFormExt.md) ([`MODFORM_EXT`](sig/MODFORM_EXT.md)): Half-integral weight forms, Kohnen plus-space,
  Shimura lift, explicit Pollack-Stevens truncated distributions `D_k(p^M)`,
  winding elements, intersection pairings, and algebraic modular degrees
  (`halfWeightSpace`, `cohenEisenstein`, `kohnenPlusBasis`, `shimuraLift`,
  `distFromMoments`, `distAct`, `omsInit`, `omsLiftClassical`, `omsApplyUp`,
  `windingElement`, `intersectionPairing`, `modularDegree`).
- [`ModAbVar`](str/ModAbVar.md) ([`MOD_AB_VAR`](sig/MOD_AB_VAR.md)): Modular abelian varieties `J_0(N)`, `J_1(N)`, and
  optimal quotients `A_f` (`jZero`, `jOne`, `fromNewform`, `dimension`,
  `isSimple`, `integralHomology`, `isogenyDecomposition`, `heckeOperator`,
  `atkinLehner`, `endomorphismAlgebraDim`, `frobeniusCard`, `torsionMultiple`,
  `cuspidalTorsionOrder`, `componentGroup`, `modularDegree`, `lSeriesData`).
- [`HilbertMF`](str/HilbertMF.md) ([`HILBERT_MF`](sig/HILBERT_MF.md)): Dembele-Donnelly-Voight Hilbert modular forms
  over totally real number fields via definite quaternion Eichler orders
  (`hilbertSpace`, `dimension`, `cuspidalDimension`, `quaternionAlgebra`,
  `leftIdealClassCount`, `mass`, `heckeOperator`, `atkinLehner`,
  `cuspidalSubspace`, `newformDecomposition`).
- [`BianchiMF`](str/BianchiMF.md) ([`BIANCHI_MF`](sig/BIANCHI_MF.md)): Cremona / Gunnells-Yasaki weight-2 Bianchi
  modular forms over Euclidean imaginary quadratic fields via hyperbolic
  3-space polyhedral tessellations (`bianchiSpace`, `fromField`, `cusps`,
  `cuspCount`, `homologyDim`, `cuspidalDimension`, `heckeOperator`,
  `atkinLehner`, `newformDecomposition`).
- [`AlgMF`](str/AlgMF.md) ([`ALG_MF`](sig/ALG_MF.md)): Assaf-Greenberg-Hein-Voight algebraic modular forms on
  definite orthogonal and unitary lattice genera via `LatticeExt` and Kneser
  `p`\-neighbors (`orthogonalSpace`, `unitarySpace`, `dimension`, `genusSize`,
  `genusRepresentatives`, `automorphismOrders`, `mass`, `peterssonWeights`,
  `heckeOperator`, `heckeOperatorK`, `cuspidalSubspace`, `isSelfAdjoint`,
  `eigenformDecomposition`).
- [`AdmissibleGL2`](str/AdmissibleGL2.md) ([`ADMISSIBLE_GL2`](sig/ADMISSIBLE_GL2.md)): Loeffler-Weinstein smooth admissible
  representations of `GL_2(Q_p)` and local components of classical newforms
  bridged to `LocalGalRep` (`principalSeries`, `unramifiedPrincipalSeries`,
  `steinberg`, `special`, `dihedralSupercuspidal`, `localComponent`,
  `localComponentFromModForm`, `kind`, `conductorExponent`, `isMinimal`,
  `eulerFactor`, `localRootNumber`, `weilDeligne`).

\#\# Quick start

```sml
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
```

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`ADMISSIBLE_GL2`](sig/ADMISSIBLE_GL2.md) | Loeffler-Weinstein smooth admissible representations of `GL_2(Q_p)` and local components of classical newforms: principal series, Steinberg and twisted special, dihedral and exceptional supercuspidal types, minimal twist conductors, Euler factors, local root numbers, and `LocalGalRep` bridge. |
| [`ALG_MF`](sig/ALG_MF.md) | Assaf-Greenberg-Hein-Voight algebraic modular forms on definite orthogonal and unitary groups via `LatticeExt` genus certification and Kneser `p`\-neighbor Hecke operators `T_p` and `T_{p,k}`, Petersson inner products, cuspidal subspaces, and eigenform decomposition. |
| [`BIANCHI_MF`](sig/BIANCHI_MF.md) | Cremona / Gunnells-Yasaki Bianchi modular forms over imaginary quadratic fields via hyperbolic 3-space polyhedral tessellations and M-symbols: cusps, relative and cuspidal homology, Euclidean continued-fraction Hecke operators `T_p`, Atkin-Lehner involutions `W_p`, and newform splitting. |
| [`BRANDT_MOD`](sig/BRANDT_MOD.md) | Pizer-Kohel Brandt modules over definite quaternion Eichler orders: ideal classes, Brandt/Hecke matrices in weight `2` and higher even weight `k >= 4`, Eichler trace formula, theta series, and Hecke eigenform decomposition. |
| [`CONG_SUBGRP`](sig/CONG_SUBGRP.md) | Congruence and finite-index subgroups of `PSL_2(Z)` via Kulkarni Farey symbols: `Gamma_0(N)`, `Gamma_1(N)`, `Gamma(N)`, cusps, widths, elliptic points, genus, independent generators, fundamental domains, and word decomposition. |
| [`HILBERT_MF`](sig/HILBERT_MF.md) | Dembele-Donnelly-Voight Hilbert modular forms over totally real number fields via definite quaternion Eichler orders: left ideal classes, Eichler mass, parallel and higher even-weight spaces, Hecke operators `T_p`, Atkin-Lehner involutions `W_p`, cuspidal subspaces, and Hecke newform decomposition. |
| [`MODFORM_EXT`](sig/MODFORM_EXT.md) | Magma H144-H145 extensions over [`ModForm`](str/ModForm.md) and [`ModSym`](str/ModSym.md): half-integral weight forms, Kohnen plus-space, Shimura lift, Pollack-Stevens truncated distributions `D_k(p^M)` with explicit `U_p`, winding elements, and modular degree. |
| [`MOD_AB_VAR`](sig/MOD_AB_VAR.md) | William Stein's modular abelian varieties `J_0(N)`, `J_1(N)`, and `A_f` backed by [`ModSym`](str/ModSym.md) homology lattices: isogeny decomposition, Hecke and Atkin-Lehner operators, endomorphisms, torsion bounds, component groups, modular degree, and L-series. |
| [`MOD_FORM`](sig/MOD_FORM.md) | Classical modular forms of integer and half-integral weight on `Gamma_0(N)` and `Gamma_1(N)` with Nebentypus: trace formula, basis and newform eigenbasis decomposition, Hecke operators, Atkin-Lehner involutions, cusps, Petersson inner products, period polynomials, Rankin-Cohen brackets, Shimura/Kohnen lifts, and modular Galois representations. |
| [`MOD_SS`](sig/MOD_SS.md) | Mestre-Oesterle supersingular modules over `F_{p^2}`: Hasse invariant polynomial, all supersingular `j`\-invariants, Eichler-Deuring mass, monodromy pairing, Hecke operators via modular polynomials, and component groups. |
| [`MOD_SYM`](sig/MOD_SYM.md) | Modular symbols on `Gamma_0(N)` (Manin symbols, Farey symbols, Hecke and Atkin-Lehner operators, eigenform splitting, q-expansions, elliptic Weil curves) and Pollack-Stevens overconvergent p-adic modular symbols &amp; p-adic L-functions (`mspadic*`, `ellpadicL`, `ellpadicbsd`, `ellpadiclambdamu`). |

---

<sub>Generated by runedoc; do not edit.</sub>

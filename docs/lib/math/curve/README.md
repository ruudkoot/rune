# Algebraic, Modular, and Shimura Curves

Plane conics, elliptic curves, genus-one models, smooth plane quartics,
hyperelliptic curves and Jacobians, modular curves `X_0(N)`, and Shimura
curves `X_0^D(N)` over `Q`, number fields `K`, finite fields `F_q`, function
fields `K(t)` and `F / K(x)`, `C`, `Q_p`, and generic `RingCtx.field_ctx`
domains in pure Standard ML '97 over Rune's GMP-backed `IntInf`,
`lib/rational`, `lib/random`, `lib/math/algebra`, `lib/math/nt`,
`lib/math/poly`, `lib/math/padic`, `lib/math/linalg`, `lib/math/realinf`,
`lib/math/group`, `lib/math/commalg`, `lib/math/nf`, `lib/math/funfield`, and
`lib/math/csa`.

\#\# Modules

- [`Ell`](str/Ell.md) ([`ELL`](sig/ELL.md)): Generic Weierstrass group law and invariants over any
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
  `heegnerTwist`, `rankInit`, `rank`, [`twoCover`](sig/ELL.md#val-twocover), `generators`, `saturation`,
  [`ratPoints`](sig/ELL.md#val-ratpoints)), and `p`\-adic curves and heights (`initPadic`, `padicFrobenius`,
  `padicS2`, `padicLog`, `padicHeight`, `padicHeightMatrix`,
  `padicRegulator`).
- [`EllDb`](str/EllDb.md) ([`ELL_DB`](sig/ELL_DB.md)): Cremona elliptic curve database lookup and streaming
  (`convertName`, `formatName`, `identify`, `searchByName`,
  `searchByConductor`, `forEll`), with built-in Cremona tables for
  conductors `N <= 100` and optional `elldata` lookup hooks.
- [`Hyperell`](str/Hyperell.md) ([`HYPERELL`](sig/HYPERELL.md)): Hyperelliptic and genus-2 curves `y^2 + Q(x)*y = P(x)`
  (`discQ`, `genus`, `isOnCurveCtx`, `ordinateQ`, `changeCurveCtx`,
  `changePointCtx`, `changePointInvCtx`, `changeComposeCtx`, `changeInvertCtx`,
  `genus2Igusa`, `genus2Red`, `red`, `minimalModel`, `minimalDisc`,
  `extremalModels`, `padicFrobenius`, `charPoly`, `genus2CharPoly`, `periods`,
  [`ratPoints`](sig/ELL.md#val-ratpoints), `auto`, `isIsom`).
- [`Conic`](str/Conic.md) ([`CONIC`](sig/CONIC.md)): Smooth projective plane conics over `Q`, `F_q` (all
  characteristics including `2`), number fields `K`, and rational function
  fields `K(t)` (`make`, `fromDiagonal`, `eval`, `isOnConic`, `pointsEqual`,
  `discriminant`, `isNonsingular`, `transform`, `legendreModel`,
  `quaternionAlgebra`, `parametrization`, `applyParam`, `invertParam`,
  `badPrimesQ`, `hasRationalPointQ`, `rationalPointQ`, `hasRationalPointFf`,
  `rationalPointFf`, `badPrimesNf`, `hasRationalPointNf`, `rationalPointNf`,
  `hasRationalPointFunFf`, `rationalPointFunFf`, `rationalPointFunQ`).
- [`EllFun`](str/EllFun.md) ([`ELL_FUN`](sig/ELL_FUN.md)): Elliptic curves over rational function fields `K(t)`
  and algebraic function fields `F / K(x)` in all characteristics (`initQ`,
  `initFf`, `field`, `model`, `discriminant`, `jInvariant`, `isIsotrivial`,
  `isConstant`, `isOnCurve`, `pointEqual`, `add`, `neg`, `sub`, `mul`,
  `changeCurve`, `changePoint`, `kodairaToString`, `placeDegree`,
  `localInformation`, `badPlaces`, `conductor`, `kodairaSymbol`,
  `tamagawaNumber`, `minimalModel`, `geometricEulerChar`, `torsionSubgroup`,
  `height`, `heightPairing`, `twoSelmerRank`, `lFunction`, `initAlgFun`,
  `algModel`, `algAdd`, `algLocalInformation`, `algConductor`).
- [`Genus1Model`](str/Genus1Model.md) ([`GENUS1_MODEL`](sig/GENUS1_MODEL.md)): Tom Fisher's genus-one models of degrees
  `2, 3, 4, 5` (`degree`, `makeDeg2`, `makeDeg3`, `makeDeg4`, `makeDeg5`,
  `fromEllipticCurve`, `pencilQuartic`, `pfaffians`, `invariantsDeg2IJ`,
  `cInvariants`, `cInvariantsQ`, `cInvariantsFf`, `hessian`, `jacobian`,
  `jacobianQ`, `applyTransform`, `isEquivalent`, `nCovering`, `minimise`,
  `reduce`, `minimiseAndReduce`).
- [`PlaneQuartic`](str/PlaneQuartic.md) ([`PLANE_QUARTIC`](sig/PLANE_QUARTIC.md)): Smooth non-hyperelliptic genus-3 plane
  quartics (`fromCoeffs`, `fromTerms`, `toMPoly`, `fromMPoly`, `klein`,
  `fermat`, `eval`, `transform`, `discriminant`, `discriminantQ`,
  `isNonsingular`, `dixmierOhnoInvariants`, `dixmierOhnoInvariantsQ`,
  `dixmierOhnoToList`, `isIsomorphicGeometric`,
  `reconstructFromDixmierOhnoQ`, `reconstructFromDixmierOhnoFf`, `isBitangent`,
  `bitangentsFf`, `bitangentsQ`, `automorphismGroupFf`, `automorphismGroupQ`,
  `quadraticTwist`, `twistsFf`).
- [`EllDescent`](str/EllDescent.md) ([`ELL_DESCENT`](sig/ELL_DESCENT.md)): Small-characteristic Satoh/AGM point counting,
  finite-field abelian group structure and isogeny volcanoes, higher descents
  (`2`/`3`/`4`/`8`\-descent), Cassels-Tate pairing, Mordell-Weil saturation,
  `S`\-integral points, Heegner bridge, and Cremona/LMFDB hooks
  (`satohAgmOrder`, `abelianGroupFF`, `isogenyGraph`, `evalBinaryQuartic`,
  `evalTernaryCubic`, `isLocallySolubleQuartic`, `twoIsogenyDescent`,
  `twoDescent`, `threeDescent`, `fourDescent`, `casselsTatePairing`,
  `casselsTateMatrix`, `eightDescent`, `saturate`, `integralPoints`,
  `sIntegralPoints`, `heegnerPoint`, `lookupCurve`).
- [`JacHyp`](str/JacHyp.md) ([`JAC_HYP`](sig/JAC_HYP.md)): Hyperelliptic Jacobians with Cantor arithmetic,
  finite-field group structure, Igusa-Clebsch/Igusa/Shioda invariants, Stoll's
  2-Selmer group, torsion, `Chabauty0` and rank-1 Chabauty-Coleman `p`\-adic
  certification, Cassels-Flynn Kummer surfaces and canonical heights, and
  Richelot `(2, 2)`\-isogenies (`zero`, `isZero`, `mumfordU`, `mumfordV`,
  `fromMumford`, `fromPoint`, `fromPointPair`, `equal`, `neg`, `add`, `sub`,
  `mul`, `orderFF`, `lPolyFF`, `groupStructureFF`, `igusaClebschInvariants`,
  `igusaInvariants`, `absoluteIgusaInvariants`, `shiodaInvariants`,
  `twoSelmerGroup`, `torsionSubgroup`, `chabauty0`, `chabautyColeman`,
  `kummerSurface`, `toKummer`, `isOnKummer`, `kummerDouble`, `naiveHeight`,
  `canonicalHeight`, `richelotIsogeny`).
- [`ModCurve`](str/ModCurve.md) ([`MOD_CURVE`](sig/MOD_CURVE.md)) &amp; [`SmallModCurve`](str/SmallModCurve.md) ([`SMALL_MOD_CURVE`](sig/SMALL_MOD_CURVE.md)): Exact
  `q`\-expansions of `j(q)` and Dedekind eta-quotients, classical/Atkin/canonical
  modular polynomials `Phi_N(X, Y)`, topological invariants and explicit models
  of `X_0(N)`, Atkin-Lehner involutions, `j`\-maps, moduli curves, and built-in
  small modular curves `1 <= N <= 40` with optional LMFDB hooks (`jSeries`,
  `etaQuotient`, `modularPoly`, `evalModularPolyCtx`, `evalModularPolyQ`,
  `specializeX`, `x0Genus`, `x0Invariants`, `jMapGenus0`,
  `atkinLehnerGenus0`, `atkinLehnerEll`, `moduliCurves`, `supportedLevels`,
  `smallModularCurve`, `jInvariant`, `atkinLehner`, `isogenyPair`).
- [`ShimuraCurve`](str/ShimuraCurve.md) ([`SHIMURA_CURVE`](sig/SHIMURA_CURVE.md)): Arithmetic Fuchsian groups and Shimura
  curves `X_0^D(N)` from indefinite rational quaternion orders via John
  Voight's algorithm (`init`, `fromDiscLevel`, `algebra`, `order`,
  `discriminant`, `level`, `eichlerAreaOverPi`, `eichlerArea`,
  `ellipticCounts`, `genus`, `curveSignature`, `embedSL2`, `actH`,
  `toUnitDisc`, `fromUnitDisc`, `fundamentalDomain`, `reducePoint`,
  `presentation`).

\#\# Quick start

```sml
(* Load via `rune --library rational --library random --library math/algebra --library math/nt --library math/poly --library math/padic --library math/linalg --library math/realinf --library math/group --library math/commalg --library math/nf --library math/funfield --library math/csa --library math/curve` *)
val w = {a1 = Rational.zero, a2 = Rational.fromInt (~1),
         a3 = Rational.one, a4 = Rational.fromInt (~10),
         a6 = Rational.fromInt (~20)}
val e = Ell.initQ {model = w, prec = 128}
val gr = Ell.globalRed e     (* conductor = 11 *)
val tr = Ell.torsQ e         (* Z/5Z *)
val ap101 = Ell.ap (e, IntInf.fromInt 101)
val dbEntry = EllDb.searchByName (NONE, "37a1")
val pt = Conic.rationalPointQ (Conic.fromDiagonal (Rational.zero, Rational.one, Rational.one, Rational.fromInt (~5)))
val x0_11 = SmallModCurve.smallModularCurve (NONE, 11)
val sc6 = ShimuraCurve.fromDiscLevel (IntInf.fromInt 6, IntInf.fromInt 1)
```

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`CONIC`](sig/CONIC.md) | Smooth projective plane conics `a*X^2 + b*Y^2 + c*Z^2 + d*X*Y + e*X*Z + f*Y*Z = 0` over `Q`, finite fields `F_q` (including char `2`), number fields `K`, and rational function fields `K(t)`. |
| [`ELL`](sig/ELL.md) | Elliptic curves over `Q`, number fields `K`, finite fields `F_q`, and generic `FieldCtx` domains: Weierstrass models, group law, torsion, pairings, Velu isogenies, Tate local/global reduction, and SEA point counting. |
| [`ELL_DB`](sig/ELL_DB.md) | Cremona elliptic curve database: name conversion, lookup by label or conductor, curve identification, and streaming iteration. |
| [`ELL_DESCENT`](sig/ELL_DESCENT.md) | Higher descents, small-characteristic Satoh/AGM point counting, abelian group structure, isogeny graphs, Cassels-Tate pairing, Mordell-Weil saturation, and S-integral points on elliptic curves (Magma V2.30 H131-H133). |
| [`ELL_FUN`](sig/ELL_FUN.md) | Elliptic curves over rational function fields `K(t)` and algebraic function fields `F / K(t)` across all characteristics (including `2` and `3`). |
| [`GENUS1_MODEL`](sig/GENUS1_MODEL.md) | Tom Fisher's models of genus one curves of degrees `n = 2, 3, 4, 5`: binary quartics, ternary cubics, intersections of two quadrics in `P^3`, and `5x5` skew-symmetric linear matrices (Pfaffians in `P^4`). |
| [`HYPERELL`](sig/HYPERELL.md) | Hyperelliptic and genus-2 curves `y^2 + Q(x)*y = P(x)` over `Q`, `C`, and generic `FieldCtx` domains. |
| [`JAC_HYP`](sig/JAC_HYP.md) | Hyperelliptic Jacobians, Cantor arithmetic, Igusa-Clebsch and Shioda invariants, Stoll's 2-Selmer group, Chabauty0 and Chabauty-Coleman p-adic rational-point certification, Kummer surfaces, and Richelot (2,2)-isogenies (Magma V2.30 H137). |
| [`MOD_CURVE`](sig/MOD_CURVE.md) | Modular curves `X_0(N)` and modular polynomials (classical, Atkin, and canonical) computed from exact `q`\-expansions of `j(tau)` and Dedekind eta-quotients, Atkin-Lehner involutions, `j`\-maps, and moduli-point interpretation (Magma V2.30 H140-H141). |
| [`PLANE_QUARTIC`](sig/PLANE_QUARTIC.md) | Smooth non-hyperelliptic genus-3 plane quartic curves `F(x, y, z) = 0` in `P^2` with full Dixmier-Ohno invariants, reconstruction, 28 bitangents, projective automorphism groups, and twists. |
| [`SHIMURA_CURVE`](sig/SHIMURA_CURVE.md) | Arithmetic Fuchsian groups and Shimura curves `X_0^D(N)` from indefinite rational quaternion orders via John Voight's algorithm: Eichler hyperbolic area, elliptic cycle counts, genus, certified `RealBall` embeddings into `SL_2(R)` and `SU(1, 1)`, Dirichlet fundamental domains, side-pairing generators, and finite presentations in `FpGroup.t` (Magma V2.30 H143). |
| [`SMALL_MOD_CURVE`](sig/SMALL_MOD_CURVE.md) | Built-in database of small modular curves `X_0(N)` (`1 <= N <= 40`) with explicit genus-0 `j`\-maps, genus-1 Cremona models, genus-2 minimal hyperelliptic models, Atkin-Lehner involutions, and pure `lmfdb_hook` (Magma V2.30 H141). |

---

<sub>Generated by runedoc; do not edit.</sub>

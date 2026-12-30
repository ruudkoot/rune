# Algebraic, Modular, and Shimura Curves

<!-- Area: Mathematics -->

Plane conics, elliptic curves, genus-one models, smooth plane quartics,
hyperelliptic curves and Jacobians, modular curves `X_0(N)`, and Shimura
curves `X_0^D(N)` over `Q`, number fields `K`, finite fields `F_q`, function
fields `K(t)` and `F / K(x)`, `C`, `Q_p`, and generic `RingCtx.field_ctx`
domains in pure Standard ML '97 over Rune's GMP-backed `IntInf`,
`lib/rational`, `lib/random`, `lib/math/algebra`, `lib/math/nt`,
`lib/math/poly`, `lib/math/padic`, `lib/math/linalg`, `lib/math/realinf`,
`lib/math/group`, `lib/math/commalg`, `lib/math/nf`, `lib/math/funfield`, and
`lib/math/csa`.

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
  conductors `N <= 100` and optional `elldata` lookup hooks.
- `Hyperell` (`HYPERELL`): Hyperelliptic and genus-2 curves `y^2 + Q(x)*y = P(x)`
  (`discQ`, `genus`, `isOnCurveCtx`, `ordinateQ`, `changeCurveCtx`,
  `changePointCtx`, `changePointInvCtx`, `changeComposeCtx`, `changeInvertCtx`,
  `genus2Igusa`, `genus2Red`, `red`, `minimalModel`, `minimalDisc`,
  `extremalModels`, `padicFrobenius`, `charPoly`, `genus2CharPoly`, `periods`,
  `ratPoints`, `auto`, `isIsom`).
- `Conic` (`CONIC`): Smooth projective plane conics over `Q`, `F_q` (all
  characteristics including `2`), number fields `K`, and rational function
  fields `K(t)` (`make`, `fromDiagonal`, `eval`, `isOnConic`, `pointsEqual`,
  `discriminant`, `isNonsingular`, `transform`, `legendreModel`,
  `quaternionAlgebra`, `parametrization`, `applyParam`, `invertParam`,
  `badPrimesQ`, `hasRationalPointQ`, `rationalPointQ`, `hasRationalPointFf`,
  `rationalPointFf`, `badPrimesNf`, `hasRationalPointNf`, `rationalPointNf`,
  `hasRationalPointFunFf`, `rationalPointFunFf`, `rationalPointFunQ`).
- `EllFun` (`ELL_FUN`): Elliptic curves over rational function fields `K(t)`
  and algebraic function fields `F / K(x)` in all characteristics (`initQ`,
  `initFf`, `field`, `model`, `discriminant`, `jInvariant`, `isIsotrivial`,
  `isConstant`, `isOnCurve`, `pointEqual`, `add`, `neg`, `sub`, `mul`,
  `changeCurve`, `changePoint`, `kodairaToString`, `placeDegree`,
  `localInformation`, `badPlaces`, `conductor`, `kodairaSymbol`,
  `tamagawaNumber`, `minimalModel`, `geometricEulerChar`, `torsionSubgroup`,
  `height`, `heightPairing`, `twoSelmerRank`, `lFunction`, `initAlgFun`,
  `algModel`, `algAdd`, `algLocalInformation`, `algConductor`).
- `Genus1Model` (`GENUS1_MODEL`): Tom Fisher's genus-one models of degrees
  `2, 3, 4, 5` (`degree`, `makeDeg2`, `makeDeg3`, `makeDeg4`, `makeDeg5`,
  `fromEllipticCurve`, `pencilQuartic`, `pfaffians`, `invariantsDeg2IJ`,
  `cInvariants`, `cInvariantsQ`, `cInvariantsFf`, `hessian`, `jacobian`,
  `jacobianQ`, `applyTransform`, `isEquivalent`, `nCovering`, `minimise`,
  `reduce`, `minimiseAndReduce`).
- `PlaneQuartic` (`PLANE_QUARTIC`): Smooth non-hyperelliptic genus-3 plane
  quartics (`fromCoeffs`, `fromTerms`, `toMPoly`, `fromMPoly`, `klein`,
  `fermat`, `eval`, `transform`, `discriminant`, `discriminantQ`,
  `isNonsingular`, `dixmierOhnoInvariants`, `dixmierOhnoInvariantsQ`,
  `dixmierOhnoToList`, `isIsomorphicGeometric`,
  `reconstructFromDixmierOhnoQ`, `reconstructFromDixmierOhnoFf`, `isBitangent`,
  `bitangentsFf`, `bitangentsQ`, `automorphismGroupFf`, `automorphismGroupQ`,
  `quadraticTwist`, `twistsFf`).
- `EllDescent` (`ELL_DESCENT`): Small-characteristic Satoh/AGM point counting,
  finite-field abelian group structure and isogeny volcanoes, higher descents
  (`2`/`3`/`4`/`8`-descent), Cassels-Tate pairing, Mordell-Weil saturation,
  `S`-integral points, Heegner bridge, and Cremona/LMFDB hooks
  (`satohAgmOrder`, `abelianGroupFF`, `isogenyGraph`, `evalBinaryQuartic`,
  `evalTernaryCubic`, `isLocallySolubleQuartic`, `twoIsogenyDescent`,
  `twoDescent`, `threeDescent`, `fourDescent`, `casselsTatePairing`,
  `casselsTateMatrix`, `eightDescent`, `saturate`, `integralPoints`,
  `sIntegralPoints`, `heegnerPoint`, `lookupCurve`).
- `JacHyp` (`JAC_HYP`): Hyperelliptic Jacobians with Cantor arithmetic,
  finite-field group structure, Igusa-Clebsch/Igusa/Shioda invariants, Stoll's
  2-Selmer group, torsion, `Chabauty0` and rank-1 Chabauty-Coleman `p`-adic
  certification, Cassels-Flynn Kummer surfaces and canonical heights, and
  Richelot `(2, 2)`-isogenies (`zero`, `isZero`, `mumfordU`, `mumfordV`,
  `fromMumford`, `fromPoint`, `fromPointPair`, `equal`, `neg`, `add`, `sub`,
  `mul`, `orderFF`, `lPolyFF`, `groupStructureFF`, `igusaClebschInvariants`,
  `igusaInvariants`, `absoluteIgusaInvariants`, `shiodaInvariants`,
  `twoSelmerGroup`, `torsionSubgroup`, `chabauty0`, `chabautyColeman`,
  `kummerSurface`, `toKummer`, `isOnKummer`, `kummerDouble`, `naiveHeight`,
  `canonicalHeight`, `richelotIsogeny`).
- `ModCurve` (`MOD_CURVE`) & `SmallModCurve` (`SMALL_MOD_CURVE`): Exact
  `q`-expansions of `j(q)` and Dedekind eta-quotients, classical/Atkin/canonical
  modular polynomials `Phi_N(X, Y)`, topological invariants and explicit models
  of `X_0(N)`, Atkin-Lehner involutions, `j`-maps, moduli curves, and built-in
  small modular curves `1 <= N <= 40` with optional LMFDB hooks (`jSeries`,
  `etaQuotient`, `modularPoly`, `evalModularPolyCtx`, `evalModularPolyQ`,
  `specializeX`, `x0Genus`, `x0Invariants`, `jMapGenus0`,
  `atkinLehnerGenus0`, `atkinLehnerEll`, `moduliCurves`, `supportedLevels`,
  `smallModularCurve`, `jInvariant`, `atkinLehner`, `isogenyPair`).
- `ShimuraCurve` (`SHIMURA_CURVE`): Arithmetic Fuchsian groups and Shimura
  curves `X_0^D(N)` from indefinite rational quaternion orders via John
  Voight's algorithm (`init`, `fromDiscLevel`, `algebra`, `order`,
  `discriminant`, `level`, `eichlerAreaOverPi`, `eichlerArea`,
  `ellipticCounts`, `genus`, `curveSignature`, `embedSL2`, `actH`,
  `toUnitDisc`, `fromUnitDisc`, `fundamentalDomain`, `reducePoint`,
  `presentation`).

## Quick start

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

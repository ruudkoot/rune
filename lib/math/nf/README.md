# Number Fields

<!-- Area: Mathematics -->

Algebraic number fields `K = Q[x]/(T(x))` in pure Standard ML '97 over
Rune's GMP-backed `IntInf`, `lib/rational`, `lib/random`, `lib/math/algebra`,
`lib/math/nt`, `lib/math/poly`, `lib/math/linalg`, and `lib/math/realinf`.

## Modules

- `Nf` (`NF`): Maximal order `O_K` and discriminant computation via Dedekind's
  criterion and Zassenhaus Round 2/4 (`basis`, `disc`, `discFactors`),
  `init`/`certify`/`newPrec` with certified Minkowski roots and `T_2` Gram
  matrix (`roots`, `t2Matrix`, `diff`, `codiff`), canonical defining polynomial
  reduction via LLL and Fincke-Pohst (`polRed`, `polRedAbs`, `polRedBest`,
  `polRedOrd`, `polTschirnhaus`), exact element arithmetic in `Z_K`-basis
  coordinates (`algToBasis`, `basisToAlg`, `eltAdd`, `eltSub`, `eltMul`,
  `eltDiv`, `eltPow`, `eltDivRem`, `eltReduce`, `eltNorm`, `eltTrace`,
  `eltEmbed`, `eltSign`, `eltVal`, `eltIsSquare`, `eltIsPower`), prime-ideal
  residue fields `O_K / pr` (`modPrInit`, `modPr`, `modPrLift`, `eltMulModPr`,
  `eltDivModPr`, `eltPowModPr`, `kerModPr`, `solveModPr`), Trager norm
  polynomial factorization and roots (`factorPoly`, `factorPolyMod`,
  `rootsPoly`, `polSturm`), local Hilbert symbols and `n`-th powers (`hilbert`,
  `isLocalPower`), torsion units (`rootsOf1`), Weil height (`weilHeight`),
  field embeddings and isomorphisms (`isIsom`, `isIncl`, `compositum`,
  `splittingField`), Kluners-van Hoeij subfields (`subfields`, `subfieldsMax`,
  `subfieldsCm`), Galois automorphisms (`galoisConj`, `galoisApply`),
  `modReverse`, `bestApprNf`, and `fieldCtx`.
- `Ideal` (`IDEAL`): Fractional and integral ideals of `O_K` in canonical
  scaled column HNF and two-element form (`hnf`, `fromTwoElt`, `fromPrime`,
  `fromInt`, `twoElt`, `isIdeal`, `toMatrix`, `numDen`, `norm`, `down`),
  ideal arithmetic and CRT (`add`, `addToOne`, `mul`, `inv`, `divI`, `pow`,
  `intersect`, `coprime`, `chinese`, `appr`), Dedekind-Kummer and
  Buchmann-Lenstra prime decomposition (`primeDec`, `factor`, `factorBack`,
  `valAt`, `isMaximal`, `isPower`), LLL ideal reduction (`min`, `red`,
  `redModPower`), ray-modulus unit groups `(O_K / m)^*` and 1-units (`star`,
  `bidGroup`, `bidGens`, `log`, `principalUnits`), Galois Frobenius and
  higher ramification groups (`frobenius`, `ramGroups`), and bounded-norm
  ideal enumeration (`list`, `listArch`).
- `Bnf` (`BNF`): Buchmann's subexponential class-group and unit-group engine
  (`init`, `certify` for unconditional GRH-free certification, `classGroup`,
  `regulator`, `torsionUnit`, `fundUnits`, `sUnits`), principal ideal testing
  (`isPrincipal`), unit/S-unit membership (`isUnit`, `isSUnit`, `signUnit`),
  narrow class group (`narrow`), norm equations (`isNorm`, `isIntNorm`),
  module decoding (`decodeModule`), Jaulent `l`-adic logarithmic class groups
  (`logClassGroup`, `logDegree`, `logEf`), and Dedekind zeta Dirichlet
  coefficients (`dirZetaK`).
- `QuadField` (`QUAD_FIELD`): Specialized quadratic number field operations
  (`disc`, `poly`, `gen`, `unit`, `unitIndex`, `unitNorm`, `regulator`,
  `classUnit`), Hilbert class fields (`hilbert`), and ray class fields (`ray`).
- `Thue` (`THUE`): Thue Diophantine equation solver `F(x, y) = a` (`init`,
  `status`, `solve`) using Baker-Matveev linear forms in logarithms,
  Bilu-Hanrot LLL reduction, binary quadratic forms, and resultant elimination.
- `Rnf` (`RNF`): Relative number field extensions `L / K` and Dedekind
  pseudo-matrices (`nfHnf`, `nfHnfMod`, `nfSnf`, `nfDetInt`), relative orders,
  pseudo-bases and Steinitz classes (`init`, `equation`, `pseudoBasis`,
  `steinitz`, `isFree`, `basis`, `hnfBasis`, `disc`, `det`, `dedekind`),
  abelianity, Artin conductors, local cyclotomicity, Kummer extensions, and
  relative norm groups/equations (`isAbelian`, `conductor`, `isLocalCyclo`,
  `kummer`, `normGroup`, `isNormInit`, `isNorm`), relative element and ideal
  arithmetic (`elt*`, `algToBasis`, `basisToAlg`, `charPoly`, `ideal*`), and
  relative polynomial/Gram reduction (`polRed`, `polRedAbs`, `polRedBest`,
  `lllGram`).
- `Bnr` (`BNR`): Ray class groups `Cl_m(K)` and computational Class Field
  Theory (`init`, `bnf`, `modulus`, `group`, `classNo`, `classNoList`,
  `isPrincipal`), conductors, discriminants, Galois actions, and characters
  (`conductor`, `conductorOfChar`, `isConductor`, `disc`, `discList`,
  `charList`, `galoisApply`, `galoisMatrix`, `isGalois`, `map`, `compositum`),
  abelian class field construction combining Kummer extensions (`Rnf.kummer`)
  and Rank-1 Stark units over totally real base fields (`classField`, `stark`,
  `starkUnit`), Hecke L-values `L(1, chi)` (`l1`), Artin root numbers
  (`rootNumber`), and Grunwald-Wang cyclic extensions (`grunwaldWang`).
- `Galois` (`GALOIS`): Galois group computation via Allombert's `p`-adic
  algorithm (`init`, `splittingInit`), Stauduhar transitive group
  identification (`polGalois` for degrees 1-7 built-in and 8-11 via
  `galdata`), `galpol` queries (`identify`, `getGroup`, `getName`, `getPol`),
  group structure (`group`, `order`, `isAbelian`, `isNormal`, `conjClasses`),
  Dixon complex character tables (`charTable`, `charPoly`, `charDet`),
  subgroup and subfield lattices (`subgroups`, `fixedField`, `subfields`,
  `permToPol`, `subcyclo`), GAP/Magma export (`export`), and resolvent
  polynomials (`nfResolvent`).
- `GaloisFk` (`GALOIS_FK`): Fieker-Kluners arbitrary-degree Stauduhar Galois
  group engine (`galoisGroupQ`, `galoisGroupRatPoly`, `galoisGroupNf`,
  `galoisGroupFunField`, `galoisGroupFunFieldFF`) returning exact 1-based
  right-action `PermGroup.t` handles with certified `p`-adic root mappings,
  Frobenius cycle-type filtering, Jordan primitivity certification, `p`-adic
  LLL subfield/block-system wreath reduction, relative `H`-invariant descent
  with Tschirnhaus separation, `galoisSubfields`/`fixedSubfield`, and
  Dokchitser conjugacy-class resolvent polynomials (Magma H40).
- `ArtinRep` (`ARTIN_REP`): Tim Dokchitser's Artin representations over `Q`
  (`initField`, `irredReps`, `fromGaloisChar`, `trivial`, `fromQuadraticField`,
  `fromDirichletChar`, `regularRep`, `permRep`, `cosetPermRep`, `directSum`,
  `tensorProduct`, `dual`, `twist`, `determinant`, `restriction`, `induction`,
  `decompose`) with exact Dixon-Schneider character tables, `LocalField`
  higher ramification filtrations, exact Artin and Swan conductors, Dokchitser
  Frobenius identification, local Euler factors at unramified and ramified
  primes, complex conjugation eigenvalues, global Artin root numbers, and
  `LSeries` bridges (Magma H48).
- `GChar` (`GCHAR`): Hecke Grossencharacters over number fields (`init`,
  `newPrec`, `eval`, `conductor`, `algebraic`, `isAlgebraic`,
  `localComponent`, `log`, `dualLog`, `identify`).
- `NfTables` (`NF_TABLES`): Number field enumeration by Galois group and
  discriminant range (`nfList` with `nflistdata`/`nftables` readers and CFT
  generation) and cyclotomic Iwasawa invariants (`subcycloHMinus`,
  `subcycloIwasawa`, `subcycloPClGp`).
- `CycField` (`CYC_FIELD`): Dedicated cyclotomic fields `Q(zeta_m)` with dense
  and sparse arithmetic, Galois automorphisms, complex conjugation, exact
  conductor minimization, maximal totally real subfields, canonical embeddings,
  certified `ComplexBall` evaluations, and `Nf`/`RingCtx` adapters (Magma H38).
- `Montes` (`MONTES`): Guardia-Montes-Nart OM / Montes algorithm for prime
  ideal decomposition, `p`-maximal orders, and certified global maximal orders
  at arbitrary index divisors and higher-order Newton polygons, plus general
  non-maximal orders `O <= O_K`, conductors, colon ideals, multiplicator rings,
  invertibility, and Picard groups via the conductor exact sequence (Magma H39).
- `ModDed` (`MOD_DED`): Generic finitely generated Dedekind domain modules via
  row-convention pseudomatrices parameterized by `RingCtx.dedekind_ctx`:
  Cohen's pseudomatrix row HNF and ascending SNF, Steinitz forms and classes,
  elementary divisors, membership, submodules, sums, intersections, quotients,
  `Hom` spaces, and `MathMap.hom` module homomorphisms (Magma H61).
- `EtaleAlg` (`ETALE_ALG`): Finite etale Q-algebras `A = prod K_i` implementing
  Stefano Marseglia's algorithms for orders, conductors, trace duals,
  Gorenstein/Bass testing, Hofmann-Sircana overorders, fractional ideals, colon
  ideals, multiplicator rings, weak equivalence classes (`WKICM`), Picard
  groups, ideal class monoids (`ICM`), and exact ideal isomorphism testing
  (Magma V2.29 H42).
- `NfExt` (`NF_EXT`): Magma parity extensions over `Nf`, `Bnf`, `Bnr`, `Rnf`,
  `QuadField`, and `ZnStar` providing `MathMap.hom` field embeddings,
  automorphisms, subfields, composita, relative towers, periodic quadratic
  continued fractions, quadratic norm equations, `AbelianGroup`-backed S-unit
  groups, `FldAb`-style abelian extensions with Artin maps, and unified
  Dirichlet and finite-order Hecke character wrappers (Magma H36-H37, H39,
  H41, H43).
- `NfLattice` (`NF_LATTICE`): Markus Kirschmer's quadratic and Hermitian
  lattices over Dedekind maximal orders `O_K` in row-convention pseudobasis
  form (`quadraticLattice`, `hermitianLattice`, `freeQuadraticLattice`,
  `freeHermitianLattice`, `steinitzClass`, `isFree`, `volumeIdeal`,
  `scaleIdeal`, `normIdeal`, `isIntegral`, `isModular`, `isUnimodular`,
  `dualLattice`, `directSum`, `scale`, `rescaleIdeal`), certified `RealBall`
  definiteness (`isDefinite`), exact `Z`-trace lattices and Fincke-Pohst short
  vectors (`traceLattice`, `shortVectors`), exact `O_K`-linear automorphism
  groups and Plesken-Souvignier isometry testing with auxiliary forms
  (`automorphismGroup`, `automorphismOrder`, `isIsometric`), local `pr`-adic
  Jordan decompositions and global genera (`localJordan`, `genus`,
  `isSameGenus`), exact Kirschmer-Shimura-Siegel masses (`mass`), and
  mass-certified Kneser `pr`-neighbor genus enumeration (`pNeighbours`,
  `genusRepresentatives`) (Magma V2.30 H32).

## Quick start

    (* Load via `rune --library rational --library random --library math/algebra --library math/nt --library math/poly --library math/linalg --library math/realinf --library math/nf` *)
    val t = IntPoly.fromDescCoeffs (List.map IntInf.fromInt [1, ~1, ~2, ~8])
    val k = Nf.init {poly = t, prec = 128, partialMaxOrder = false}
    val d = Nf.fieldDisc k       (* ~503 *)
    val idx = Nf.index k         (* 2 *)
    val (canPol, _) = Nf.polRedAbs t
    val prs = Ideal.primeDec (k, IntInf.fromInt 2, NONE)
    val pr = List.hd prs
    val bid = Ideal.star (k, (Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt 2), Vector.fromList [false]))
    val grp = Ideal.bidGroup bid
    val b = Bnf.certify (Bnf.init {poly = IntPoly.fromDescCoeffs (List.map IntInf.fromInt [1, 0, 23]), prec = 128, tech = NONE})
    val th = Thue.init {poly = IntPoly.fromDescCoeffs (List.map IntInf.fromInt [1, 0, ~3, ~1]), unconditional = true}
    val sols = Thue.solve (th, IntInf.fromInt 1, NONE)

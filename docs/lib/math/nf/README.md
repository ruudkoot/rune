# Number Fields

Algebraic number fields `K = Q[x]/(T(x))` in pure Standard ML '97 over
Rune's GMP-backed `IntInf`, `lib/rational`, `lib/random`, `lib/math/algebra`,
`lib/math/nt`, `lib/math/poly`, `lib/math/linalg`, and `lib/math/realinf`.

\#\# Modules

- [`Nf`](str/Nf.md) ([`NF`](sig/NF.md)): Maximal order `O_K` and discriminant computation via Dedekind's
  criterion and Zassenhaus Round 2/4 (`basis`, `disc`, `discFactors`),
  `init`/`certify`/`newPrec` with certified Minkowski roots and `T_2` Gram
  matrix (`roots`, `t2Matrix`, `diff`, `codiff`), canonical defining polynomial
  reduction via LLL and Fincke-Pohst (`polRed`, `polRedAbs`, `polRedBest`,
  `polRedOrd`, `polTschirnhaus`), exact element arithmetic in `Z_K`\-basis
  coordinates (`algToBasis`, `basisToAlg`, `eltAdd`, `eltSub`, `eltMul`,
  `eltDiv`, `eltPow`, `eltDivRem`, `eltReduce`, `eltNorm`, `eltTrace`,
  `eltEmbed`, `eltSign`, `eltVal`, `eltIsSquare`, `eltIsPower`), prime-ideal
  residue fields `O_K / pr` (`modPrInit`, `modPr`, `modPrLift`, `eltMulModPr`,
  `eltDivModPr`, `eltPowModPr`, `kerModPr`, `solveModPr`), Trager norm
  polynomial factorization and roots (`factorPoly`, `factorPolyMod`,
  `rootsPoly`, `polSturm`), local Hilbert symbols and `n`\-th powers (`hilbert`,
  `isLocalPower`), torsion units (`rootsOf1`), Weil height (`weilHeight`),
  field embeddings and isomorphisms (`isIsom`, `isIncl`, `compositum`,
  `splittingField`), Kluners-van Hoeij subfields (`subfields`, `subfieldsMax`,
  `subfieldsCm`), Galois automorphisms (`galoisConj`, `galoisApply`),
  `modReverse`, `bestApprNf`, and `fieldCtx`.
- [`Ideal`](str/Ideal.md) ([`IDEAL`](sig/IDEAL.md)): Fractional and integral ideals of `O_K` in canonical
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
- [`Bnf`](str/Bnf.md) ([`BNF`](sig/BNF.md)): Buchmann's subexponential class-group and unit-group engine
  (`init`, `certify` for unconditional GRH-free certification, `classGroup`,
  `regulator`, `torsionUnit`, `fundUnits`, `sUnits`), principal ideal testing
  (`isPrincipal`), unit/S-unit membership (`isUnit`, `isSUnit`, `signUnit`),
  narrow class group (`narrow`), norm equations (`isNorm`, `isIntNorm`),
  module decoding (`decodeModule`), Jaulent `l`\-adic logarithmic class groups
  (`logClassGroup`, `logDegree`, `logEf`), and Dedekind zeta Dirichlet
  coefficients (`dirZetaK`).
- [`QuadField`](str/QuadField.md) ([`QUAD_FIELD`](sig/QUAD_FIELD.md)): Specialized quadratic number field operations
  (`disc`, `poly`, `gen`, `unit`, `unitIndex`, `unitNorm`, `regulator`,
  `classUnit`), Hilbert class fields (`hilbert`), and ray class fields (`ray`).
- [`Thue`](str/Thue.md) ([`THUE`](sig/THUE.md)): Thue Diophantine equation solver `F(x, y) = a` (`init`,
  `status`, `solve`) using Baker-Matveev linear forms in logarithms,
  Bilu-Hanrot LLL reduction, binary quadratic forms, and resultant elimination.
- [`Rnf`](str/Rnf.md) ([`RNF`](sig/RNF.md)): Relative number field extensions `L / K` and Dedekind
  pseudo-matrices (`nfHnf`, `nfHnfMod`, `nfSnf`, `nfDetInt`), relative orders,
  pseudo-bases and Steinitz classes (`init`, `equation`, `pseudoBasis`,
  `steinitz`, `isFree`, `basis`, `hnfBasis`, `disc`, `det`, `dedekind`),
  abelianity, Artin conductors, local cyclotomicity, Kummer extensions, and
  relative norm groups/equations (`isAbelian`, `conductor`, `isLocalCyclo`,
  `kummer`, `normGroup`, `isNormInit`, `isNorm`), relative element and ideal
  arithmetic (`elt*`, `algToBasis`, `basisToAlg`, `charPoly`, `ideal*`), and
  relative polynomial/Gram reduction (`polRed`, `polRedAbs`, `polRedBest`,
  `lllGram`).
- [`Bnr`](str/Bnr.md) ([`BNR`](sig/BNR.md)): Ray class groups `Cl_m(K)` and computational Class Field
  Theory (`init`, `bnf`, `modulus`, `group`, `classNo`, `classNoList`,
  `isPrincipal`), conductors, discriminants, Galois actions, and characters
  (`conductor`, `conductorOfChar`, `isConductor`, `disc`, `discList`,
  `charList`, `galoisApply`, `galoisMatrix`, `isGalois`, `map`, `compositum`),
  abelian class field construction combining Kummer extensions ([`Rnf.kummer`](sig/RNF.md#val-kummer))
  and Rank-1 Stark units over totally real base fields (`classField`, `stark`,
  `starkUnit`), Hecke L-values `L(1, chi)` (`l1`), Artin root numbers
  (`rootNumber`), and Grunwald-Wang cyclic extensions (`grunwaldWang`).
- [`Galois`](str/Galois.md) ([`GALOIS`](sig/GALOIS.md)): Galois group computation via Allombert's `p`\-adic
  algorithm (`init`, `splittingInit`), Stauduhar transitive group
  identification (`polGalois` for degrees 1-7 built-in and 8-11 via
  `galdata`), `galpol` queries (`identify`, `getGroup`, `getName`, `getPol`),
  group structure (`group`, `order`, `isAbelian`, `isNormal`, `conjClasses`),
  Dixon complex character tables (`charTable`, `charPoly`, `charDet`),
  subgroup and subfield lattices (`subgroups`, `fixedField`, `subfields`,
  `permToPol`, `subcyclo`), GAP/Magma export (`export`), and resolvent
  polynomials (`nfResolvent`).
- [`GChar`](str/GChar.md) ([`GCHAR`](sig/GCHAR.md)): Hecke Grossencharacters over number fields (`init`,
  `newPrec`, `eval`, `conductor`, `algebraic`, `isAlgebraic`,
  `localComponent`, `log`, `dualLog`, `identify`).
- [`NfTables`](str/NfTables.md) ([`NF_TABLES`](sig/NF_TABLES.md)): Number field enumeration by Galois group and
  discriminant range (`nfList` with `nflistdata`/`nftables` readers and CFT
  generation) and cyclotomic Iwasawa invariants (`subcycloHMinus`,
  `subcycloIwasawa`, `subcycloPClGp`).

\#\# Quick start

```sml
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
```

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics, time, and finance

| Signature |  |
| --- | --- |
| [`BNF`](sig/BNF.md) | Buchmann's subexponential class group and fundamental unit group engine (`bnf`), unconditional GRH-free certification (`bnfcertify`), principal ideal testing, S-units, norm equations, and Dedekind zeta Dirichlet coefficients. |
| [`BNR`](sig/BNR.md) | Ray class groups and computational Class Field Theory (`bnr`): conductors, class numbers, discriminant enumeration, Kummer &amp; Stark class-field construction, Hecke L-values `L(1, chi)`, root numbers, Stark units, and Grunwald-Wang extensions. |
| [`GALOIS`](sig/GALOIS.md) | Galois group computation (Allombert weakly-super-solvable `galoisinit`, Stauduhar `polgalois` \+ `galdata`/`galpol` readers), group structure, character tables, Artin resolvents, fixed fields, and subgroup/subfield lattices. |
| [`GCHAR`](sig/GCHAR.md) | Hecke Grossencharacters over number fields (`gchar*`): initialization, evaluation on ideals and elements, conductors, algebraic Grossencharacters, local components, and discrete logarithms. |
| [`IDEAL`](sig/IDEAL.md) | Fractional and integral ideals of `O_K`: HNF and two-element forms, arithmetic, prime decomposition, CRT, `(O_K / I)^*`, Galois inertia, and enumeration. |
| [`NF`](sig/NF.md) | Algebraic number fields `K = Q[x]/(T(x))`: maximal orders, discriminants, `polred*` reduction, element arithmetic, `modpr`, factoring, and subfields. |
| [`NF_TABLES`](sig/NF_TABLES.md) | Number field enumeration (`nflist` with `nflistdata`/`nftables` readers) and cyclotomic Iwasawa invariants (`subcyclohminus`, `subcycloiwasawa`, `subcyclopclgp`). |
| [`QUAD_FIELD`](sig/QUAD_FIELD.md) | Specialized quadratic number field operations: discriminants, fundamental units, regulators, class groups via binary quadratic forms, Hilbert class fields, and ray class fields of quadratic fields. |
| [`RNF`](sig/RNF.md) | Relative number field extensions `L / K` and Dedekind pseudo-matrices: HNF/SNF over `O_K`, pseudo-bases, Steinitz classes, relative discriminants, conductors, Kummer extensions, relative norm equations, and relative ideal arithmetic. |
| [`THUE`](sig/THUE.md) | Thue Diophantine equation solver `F(x, y) = a` (`deg F >= 3`, irreducible) using Baker's linear forms in logarithms, Bilu-Hanrot reduction, LLL, and [`Bnf`](str/Bnf.md) unit/norm computations. |

---

<sub>Generated by runedoc; do not edit.</sub>

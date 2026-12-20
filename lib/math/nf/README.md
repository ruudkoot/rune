# Number Fields

<!-- Area: Mathematics, time, and finance -->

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

## Quick start

    (* Load via `rune --library rational --library random --library math/algebra --library math/nt --library math/poly --library math/linalg --library math/realinf --library math/nf` *)
    val t = IntPoly.fromDescCoeffs (List.map IntInf.fromInt [1, ~1, ~2, ~8])
    val k = Nf.init {poly = t, prec = 128, partialMaxOrder = false}
    val d = Nf.fieldDisc k       (* ~503 *)
    val idx = Nf.index k         (* 2 *)
    val (canPol, _) = Nf.polRedAbs t

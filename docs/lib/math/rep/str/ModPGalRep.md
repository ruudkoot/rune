# structure ModPGalRep

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **ModPGalRep**

|  |  |
| --- | --- |
| Signature | [`MODP_GAL_REP`](../sig/MODP_GAL_REP.md) |
| Status | required |
| Members | 55 |
| Tests | not listed |
| Source | [lib/math/rep/modp\_gal\_rep.sml](../../../../../lib/math/rep/modp_gal_rep.sml) |

## Synopsis

```sml
structure ModPGalRep :> MODP_GAL_REP
```

## Members

What each means is on [`MODP_GAL_REP`](../sig/MODP_GAL_REP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bk_module`](../sig/MODP_GAL_REP.md#type-bk_module) | *a type of its own* |
| type | [`budget`](../sig/MODP_GAL_REP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`crystalline_spec`](../sig/MODP_GAL_REP.md#type-crystalline_spec) | `{frobCharPoly : Padic.t vector, hodgeTateWeights : int list, inertiaDeg : int, lInvariantOpt : Padic.t option, prime : IntInf.int}` |
| type | [`fl_module`](../sig/MODP_GAL_REP.md#type-fl_module) | *a type of its own* |
| type | [`kisin_ring`](../sig/MODP_GAL_REP.md#type-kisin_ring) | *a type of its own* |
| type | [`kisin_series`](../sig/MODP_GAL_REP.md#type-kisin_series) | *a type of its own* |
| type | [`modp_constituent`](../sig/MODP_GAL_REP.md#type-modp_constituent) | `{dim : int, residueField : FiniteField.field, tameWeights : int list, unramifiedEigenvalue : FiniteField.elt}` |
| type | [`modp_gal_rep`](../sig/MODP_GAL_REP.md#type-modp_gal_rep) | *a type of its own* |
| type | [`phi_module`](../sig/MODP_GAL_REP.md#type-phi_module) | *a type of its own* |
| type | [`wach_module`](../sig/MODP_GAL_REP.md#type-wach_module) | *a type of its own* |
| val | [`bkChangeBasis`](../sig/MODP_GAL_REP.md#val-bkchangebasis) | `bk_module * kisin_series vector vector -> bk_module` |
| val | [`bkFrobMatrix`](../sig/MODP_GAL_REP.md#val-bkfrobmatrix) | `bk_module -> kisin_series vector vector` |
| val | [`bkHeight`](../sig/MODP_GAL_REP.md#val-bkheight) | `bk_module -> int` |
| val | [`bkRank`](../sig/MODP_GAL_REP.md#val-bkrank) | `bk_module -> int` |
| val | [`bkRing`](../sig/MODP_GAL_REP.md#val-bkring) | `bk_module -> kisin_ring` |
| val | [`bkToEtalePhiModule`](../sig/MODP_GAL_REP.md#val-bktoetalephimodule) | `bk_module -> phi_module` |
| val | [`crystallineToFl`](../sig/MODP_GAL_REP.md#val-crystallinetofl) | `crystalline_spec -> fl_module option` |
| val | [`flIsAdmissible`](../sig/MODP_GAL_REP.md#val-flisadmissible) | `fl_module -> bool` |
| val | [`flTameInertiaWeights`](../sig/MODP_GAL_REP.md#val-fltameinertiaweights) | `fl_module -> int list` |
| val | [`fromWeilDeligneSpec`](../sig/MODP_GAL_REP.md#val-fromweildelignespec) | `{hodgeTateWeights : int list, wdRep : LocalGalRep.rep} -> crystalline_spec` |
| val | [`kisinAdd`](../sig/MODP_GAL_REP.md#val-kisinadd) | `kisin_ring * kisin_series * kisin_series -> kisin_series` |
| val | [`kisinCoeffRing`](../sig/MODP_GAL_REP.md#val-kisincoeffring) | `kisin_ring -> GaloisRing.ring` |
| val | [`kisinEisenstein`](../sig/MODP_GAL_REP.md#val-kisineisenstein) | `kisin_ring -> kisin_series` |
| val | [`kisinFrobenius`](../sig/MODP_GAL_REP.md#val-kisinfrobenius) | `kisin_ring * kisin_series -> kisin_series` |
| val | [`kisinFromCoeffs`](../sig/MODP_GAL_REP.md#val-kisinfromcoeffs) | `kisin_ring * GaloisRing.elt vector -> kisin_series` |
| val | [`kisinInertiaDeg`](../sig/MODP_GAL_REP.md#val-kisininertiadeg) | `kisin_ring -> int` |
| val | [`kisinMul`](../sig/MODP_GAL_REP.md#val-kisinmul) | `kisin_ring * kisin_series * kisin_series -> kisin_series` |
| val | [`kisinPrime`](../sig/MODP_GAL_REP.md#val-kisinprime) | `kisin_ring -> IntInf.int` |
| val | [`kisinRamIndex`](../sig/MODP_GAL_REP.md#val-kisinramindex) | `kisin_ring -> int` |
| val | [`kisinResidueField`](../sig/MODP_GAL_REP.md#val-kisinresiduefield) | `kisin_ring -> FiniteField.field` |
| val | [`kisinSub`](../sig/MODP_GAL_REP.md#val-kisinsub) | `kisin_ring * kisin_series * kisin_series -> kisin_series` |
| val | [`kisinToCoeffs`](../sig/MODP_GAL_REP.md#val-kisintocoeffs) | `kisin_series -> GaloisRing.elt vector` |
| val | [`makeBkModule`](../sig/MODP_GAL_REP.md#val-makebkmodule) | `{frobMat : kisin_series vector vector, height : int, rank : int, ring : kisin_ring} -> bk_module` |
| val | [`makeEtalePhiModule`](../sig/MODP_GAL_REP.md#val-makeetalephimodule) | `{frobMat : FiniteField.elt PowerSeries.ser vector vector, rank : int, residueField : FiniteField.field, uPrec : int} -> phi_module` |
| val | [`makeFontaineLaffaille`](../sig/MODP_GAL_REP.md#val-makefontainelaffaille) | `{dim : int, inertiaDeg : int, pPrec : int, phiDivMats : GaloisRing.elt vector vector list, prime : IntInf.int, weights : int list} -> fl_module` |
| val | [`makeKisinRing`](../sig/MODP_GAL_REP.md#val-makekisinring) | `{localField : LocalField.field, pPrec : int, uPrec : int} -> kisin_ring` |
| val | [`makeUnramifiedKisinRing`](../sig/MODP_GAL_REP.md#val-makeunramifiedkisinring) | `{inertiaDeg : int, pPrec : int, prime : IntInf.int, uPrec : int} -> kisin_ring` |
| val | [`makeWachModule`](../sig/MODP_GAL_REP.md#val-makewachmodule) | `{frobMat : kisin_series vector vector, gammaMat : kisin_series vector vector, height : int, inertiaDeg : int, pPrec : int, prime : IntInf.int, rank : int, uPrec : int} -> wach_module` |
| val | [`phiDirectSum`](../sig/MODP_GAL_REP.md#val-phidirectsum) | `phi_module * phi_module -> phi_module` |
| val | [`phiDual`](../sig/MODP_GAL_REP.md#val-phidual) | `phi_module -> phi_module` |
| val | [`phiFrobMatrix`](../sig/MODP_GAL_REP.md#val-phifrobmatrix) | `phi_module -> FiniteField.elt PowerSeries.ser vector vector` |
| val | [`phiNewtonSlopes`](../sig/MODP_GAL_REP.md#val-phinewtonslopes) | `phi_module -> (Rational.t * int) list` |
| val | [`phiRank`](../sig/MODP_GAL_REP.md#val-phirank) | `phi_module -> int` |
| val | [`phiResidueField`](../sig/MODP_GAL_REP.md#val-phiresiduefield) | `phi_module -> FiniteField.field` |
| val | [`phiTensor`](../sig/MODP_GAL_REP.md#val-phitensor) | `phi_module * phi_module -> phi_module` |
| val | [`reduceCrystallineModP`](../sig/MODP_GAL_REP.md#val-reducecrystallinemodp) | `budget -> crystalline_spec -> modp_gal_rep` |
| val | [`reduceSemistableModP`](../sig/MODP_GAL_REP.md#val-reducesemistablemodp) | `budget -> crystalline_spec -> modp_gal_rep` |
| val | [`repConstituents`](../sig/MODP_GAL_REP.md#val-repconstituents) | `modp_gal_rep -> modp_constituent list` |
| val | [`repDim`](../sig/MODP_GAL_REP.md#val-repdim) | `modp_gal_rep -> int` |
| val | [`repIsIrreducible`](../sig/MODP_GAL_REP.md#val-repisirreducible) | `modp_gal_rep -> bool` |
| val | [`repPrime`](../sig/MODP_GAL_REP.md#val-repprime) | `modp_gal_rep -> IntInf.int` |
| val | [`repTameWeights`](../sig/MODP_GAL_REP.md#val-reptameweights) | `modp_gal_rep -> int list` |
| val | [`repToString`](../sig/MODP_GAL_REP.md#val-reptostring) | `modp_gal_rep -> string` |
| val | [`verifyWachCompatibility`](../sig/MODP_GAL_REP.md#val-verifywachcompatibility) | `wach_module -> bool` |
| val | [`wachToBkModule`](../sig/MODP_GAL_REP.md#val-wachtobkmodule) | `wach_module -> bk_module` |

---

<sub>Generated by runedoc from lib/math/rep/modp\_gal\_rep.sml; do not edit.</sub>

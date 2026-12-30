# signature MODP_GAL_REP

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; **MODP_GAL_REP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 55 of 55 entries documented |
| Tests | not listed |
| Source | [lib/math/rep/modp\_gal\_rep\_sig.sml](../../../../../lib/math/rep/modp_gal_rep_sig.sml) |

## Synopsis

```sml
signature MODP_GAL_REP
structure ModPGalRep :> MODP_GAL_REP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ModPGalRep`](../str/ModPGalRep.md) |  | [lib/math/rep/modp\_gal\_rep.sml](../../../../../lib/math/rep/modp_gal_rep.sml) |

Mod-`p` local Galois representations (`H102`): finite-height `phi`\-modules,
Breuil-Kisin modules over `W(k)[[u]]`, Wach modules, Fontaine-Laffaille
correspondences, and mod-`p` reductions of crystalline/semistable reps.

Built directly over `lib/math/padic` ([`Padic`](../../padic/str/Padic.md), [`PadicExt`](../../padic/str/PadicExt.md), [`LocalField`](../../padic/str/LocalField.md),
[`LocalGalRep`](../../padic/str/LocalGalRep.md)) and [`GaloisRing`](../../algebra/str/GaloisRing.md) / [`FiniteField`](../../algebra/str/FiniteField.md) with zero mutable state.

**Equivalents** Magma V2.30 `H102` (`Mod p Galois Representations`),
`KisinModule`, `PhiModule`, `WachModule`, `FontaineLaffailleModule`,
`ReductionModP`, `TameInertiaWeights`, `NewtonSlopes`.

## Contents

[Types](#types) &middot;
[Breuil-Kisin ring \`W(k)\[\[u\]\]\`](#breuil-kisin-ring-wku) &middot;
[Breuil-Kisin modules and etale \`phi\`-modules](#breuil-kisin-modules-and-etale-phi-modules) &middot;
[Wach modules and Fontaine-Laffaille modules](#wach-modules-and-fontaine-laffaille-modules) &middot;
[Mod-p reduction of crystalline and semistable Galois representations](#mod-p-reduction-of-crystalline-and-semistable-galois-representations)

## Interface

<pre>
signature MODP_GAL_REP =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-budget.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-budget.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-budget.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-budget.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-budget.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-budget.maxgrouporder">maxGroupOrder</a> : int
  }
  type <a href="#type-kisin_ring">kisin_ring</a>
  type <a href="#type-kisin_series">kisin_series</a>
  type <a href="#type-bk_module">bk_module</a>
  type <a href="#type-phi_module">phi_module</a>
  type <a href="#type-wach_module">wach_module</a>
  type <a href="#type-fl_module">fl_module</a>
  type <a href="#type-crystalline_spec">crystalline_spec</a> = {
    <a href="#fld-crystalline_spec.prime">prime</a> : IntInf.int,
    <a href="#fld-crystalline_spec.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-crystalline_spec.hodgetateweights">hodgeTateWeights</a> : int list,
    <a href="#fld-crystalline_spec.frobcharpoly">frobCharPoly</a> : Padic.t PolyCtx.poly,
    <a href="#fld-crystalline_spec.linvariantopt">lInvariantOpt</a> : Padic.t option
  }
  type <a href="#type-modp_constituent">modp_constituent</a> = {
    <a href="#fld-modp_constituent.dim">dim</a> : int,
    <a href="#fld-modp_constituent.tameweights">tameWeights</a> : int list,
    <a href="#fld-modp_constituent.unramifiedeigenvalue">unramifiedEigenvalue</a> : FiniteField.elt,
    <a href="#fld-modp_constituent.residuefield">residueField</a> : FiniteField.field
  }
  type <a href="#type-modp_gal_rep">modp_gal_rep</a>
  val <a href="#val-makekisinring">makeKisinRing</a> : {<a href="#fld-makekisinring.localfield">localField</a> : LocalField.field, <a href="#fld-makekisinring.pprec">pPrec</a> : int, <a href="#fld-makekisinring.uprec">uPrec</a> : int} -&gt; kisin_ring
  val <a href="#val-makeunramifiedkisinring">makeUnramifiedKisinRing</a> : {<a href="#fld-makeunramifiedkisinring.prime">prime</a> : IntInf.int, <a href="#fld-makeunramifiedkisinring.inertiadeg">inertiaDeg</a> : int, <a href="#fld-makeunramifiedkisinring.pprec">pPrec</a> : int, <a href="#fld-makeunramifiedkisinring.uprec">uPrec</a> : int} -&gt; kisin_ring
  val <a href="#val-kisinprime">kisinPrime</a> : kisin_ring -&gt; IntInf.int
  val <a href="#val-kisininertiadeg">kisinInertiaDeg</a> : kisin_ring -&gt; int
  val <a href="#val-kisinramindex">kisinRamIndex</a> : kisin_ring -&gt; int
  val <a href="#val-kisincoeffring">kisinCoeffRing</a> : kisin_ring -&gt; GaloisRing.ring
  val <a href="#val-kisinresiduefield">kisinResidueField</a> : kisin_ring -&gt; FiniteField.field
  val <a href="#val-kisineisenstein">kisinEisenstein</a> : kisin_ring -&gt; kisin_series
  val <a href="#val-kisinfromcoeffs">kisinFromCoeffs</a> : kisin_ring * GaloisRing.elt vector -&gt; kisin_series
  val <a href="#val-kisintocoeffs">kisinToCoeffs</a> : kisin_series -&gt; GaloisRing.elt vector
  val <a href="#val-kisinadd">kisinAdd</a> : kisin_ring * kisin_series * kisin_series -&gt; kisin_series
  val <a href="#val-kisinsub">kisinSub</a> : kisin_ring * kisin_series * kisin_series -&gt; kisin_series
  val <a href="#val-kisinmul">kisinMul</a> : kisin_ring * kisin_series * kisin_series -&gt; kisin_series
  val <a href="#val-kisinfrobenius">kisinFrobenius</a> : kisin_ring * kisin_series -&gt; kisin_series
  val <a href="#val-makebkmodule">makeBkModule</a> : {
    <a href="#fld-makebkmodule.ring">ring</a> : kisin_ring,
    <a href="#fld-makebkmodule.rank">rank</a> : int,
    <a href="#fld-makebkmodule.height">height</a> : int,
    <a href="#fld-makebkmodule.frobmat">frobMat</a> : kisin_series MatCtx.mat
  } -&gt; bk_module
  val <a href="#val-bkring">bkRing</a> : bk_module -&gt; kisin_ring
  val <a href="#val-bkrank">bkRank</a> : bk_module -&gt; int
  val <a href="#val-bkheight">bkHeight</a> : bk_module -&gt; int
  val <a href="#val-bkfrobmatrix">bkFrobMatrix</a> : bk_module -&gt; kisin_series MatCtx.mat
  val <a href="#val-bkchangebasis">bkChangeBasis</a> : bk_module * kisin_series MatCtx.mat -&gt; bk_module
  val <a href="#val-bktoetalephimodule">bkToEtalePhiModule</a> : bk_module -&gt; phi_module
  val <a href="#val-makeetalephimodule">makeEtalePhiModule</a> : {
    <a href="#fld-makeetalephimodule.residuefield">residueField</a> : FiniteField.field,
    <a href="#fld-makeetalephimodule.uprec">uPrec</a> : int,
    <a href="#fld-makeetalephimodule.rank">rank</a> : int,
    <a href="#fld-makeetalephimodule.frobmat">frobMat</a> : FiniteField.elt PowerSeries.ser MatCtx.mat
  } -&gt; phi_module
  val <a href="#val-phirank">phiRank</a> : phi_module -&gt; int
  val <a href="#val-phiresiduefield">phiResidueField</a> : phi_module -&gt; FiniteField.field
  val <a href="#val-phifrobmatrix">phiFrobMatrix</a> : phi_module -&gt; FiniteField.elt PowerSeries.ser MatCtx.mat
  val <a href="#val-phidirectsum">phiDirectSum</a> : phi_module * phi_module -&gt; phi_module
  val <a href="#val-phitensor">phiTensor</a> : phi_module * phi_module -&gt; phi_module
  val <a href="#val-phidual">phiDual</a> : phi_module -&gt; phi_module
  val <a href="#val-phinewtonslopes">phiNewtonSlopes</a> : phi_module -&gt; (Rational.t * int) list
  val <a href="#val-makewachmodule">makeWachModule</a> : {
    <a href="#fld-makewachmodule.prime">prime</a> : IntInf.int,
    <a href="#fld-makewachmodule.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-makewachmodule.pprec">pPrec</a> : int,
    <a href="#fld-makewachmodule.uprec">uPrec</a> : int,
    <a href="#fld-makewachmodule.rank">rank</a> : int,
    <a href="#fld-makewachmodule.height">height</a> : int,
    <a href="#fld-makewachmodule.frobmat">frobMat</a> : kisin_series MatCtx.mat,
    <a href="#fld-makewachmodule.gammamat">gammaMat</a> : kisin_series MatCtx.mat
  } -&gt; wach_module
  val <a href="#val-verifywachcompatibility">verifyWachCompatibility</a> : wach_module -&gt; bool
  val <a href="#val-wachtobkmodule">wachToBkModule</a> : wach_module -&gt; bk_module
  val <a href="#val-makefontainelaffaille">makeFontaineLaffaille</a> : {
    <a href="#fld-makefontainelaffaille.prime">prime</a> : IntInf.int,
    <a href="#fld-makefontainelaffaille.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-makefontainelaffaille.pprec">pPrec</a> : int,
    <a href="#fld-makefontainelaffaille.dim">dim</a> : int,
    <a href="#fld-makefontainelaffaille.weights">weights</a> : int list,
    <a href="#fld-makefontainelaffaille.phidivmats">phiDivMats</a> : GaloisRing.elt MatCtx.mat list
  } -&gt; fl_module
  val <a href="#val-flisadmissible">flIsAdmissible</a> : fl_module -&gt; bool
  val <a href="#val-fltameinertiaweights">flTameInertiaWeights</a> : fl_module -&gt; int list
  val <a href="#val-crystallinetofl">crystallineToFl</a> : crystalline_spec -&gt; fl_module option
  val <a href="#val-reducecrystallinemodp">reduceCrystallineModP</a> : budget -&gt; crystalline_spec -&gt; modp_gal_rep
  val <a href="#val-reducesemistablemodp">reduceSemistableModP</a> : budget -&gt; crystalline_spec -&gt; modp_gal_rep
  val <a href="#val-fromweildelignespec">fromWeilDeligneSpec</a> : {<a href="#fld-fromweildelignespec.wdrep">wdRep</a> : LocalGalRep.rep, <a href="#fld-fromweildelignespec.hodgetateweights">hodgeTateWeights</a> : int list} -&gt; crystalline_spec
  val <a href="#val-repprime">repPrime</a> : modp_gal_rep -&gt; IntInf.int
  val <a href="#val-repdim">repDim</a> : modp_gal_rep -&gt; int
  val <a href="#val-repisirreducible">repIsIrreducible</a> : modp_gal_rep -&gt; bool
  val <a href="#val-repconstituents">repConstituents</a> : modp_gal_rep -&gt; modp_constituent list
  val <a href="#val-reptameweights">repTameWeights</a> : modp_gal_rep -&gt; int list
  val <a href="#val-reptostring">repToString</a> : modp_gal_rep -&gt; string
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit algebra and representation budget matching [`NCALG_BUDGET.t`](../../ncalg/sig/NCALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxalgdim"></a>`maxAlgDim` | `int` |  |
| <a name="fld-budget.maxgbdegree"></a>`maxGbDegree` | `int` |  |
| <a name="fld-budget.maxgbpolys"></a>`maxGbPolys` | `int` |  |
| <a name="fld-budget.maxgboverlaps"></a>`maxGbOverlaps` | `int` |  |
| <a name="fld-budget.maxresolutiondeg"></a>`maxResolutionDeg` | `int` |  |
| <a name="fld-budget.maxclifforddim"></a>`maxCliffordDim` | `int` |  |
| <a name="fld-budget.maxgrouporder"></a>`maxGroupOrder` | `int` |  |

### <a name="type-kisin_ring"></a>`kisin_ring`

```sml
type kisin_ring
```

Truncated Breuil-Kisin ring `S = W(k)[[u]] / (p^pPrec, u^uPrec)` with Eisenstein polynomial `E(u)`.

### <a name="type-kisin_series"></a>`kisin_series`

```sml
type kisin_series
```

Element of [`kisin_ring`](#type-kisin_ring) stored as ascending `u`\-power coefficients in [`GaloisRing.elt`](../../algebra/sig/GALOIS_RING.md#type-elt).

### <a name="type-bk_module"></a>`bk_module`

```sml
type bk_module
```

Breuil-Kisin module `(M, phi_M)` of rank `d` and `E(u)`\-height `<= h` over [`kisin_ring`](#type-kisin_ring).

### <a name="type-phi_module"></a>`phi_module`

```sml
type phi_module
```

Etale `phi`\-module `(M, phi_M)` of rank `d` over `k((u))` for finite residue field `k = F_{p^f}`.

### <a name="type-wach_module"></a>`wach_module`

```sml
type wach_module
```

Wach module `(N, phi_N, Gamma)` over `W(k)[[pi]]` for crystalline representations of `G_{K_0}`.

### <a name="type-fl_module"></a>`fl_module`

```sml
type fl_module
```

Fontaine-Laffaille module `(M, Fil^i M, phi_i)` over `W(k)/(p^n)` for Hodge-Tate weights of spread `< p - 1`.

### <a name="type-crystalline_spec"></a>`crystalline_spec`

```sml
type crystalline_spec = {
  prime : IntInf.int,
  inertiaDeg : int,
  hodgeTateWeights : int list,
  frobCharPoly : Padic.t PolyCtx.poly,
  lInvariantOpt : Padic.t option
}
```

Filtered `phi`\-module / crystalline or semistable local representation specification over `Q_{p^f}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crystalline_spec.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-crystalline_spec.inertiadeg"></a>`inertiaDeg` | `int` |  |
| <a name="fld-crystalline_spec.hodgetateweights"></a>`hodgeTateWeights` | `int list` |  |
| <a name="fld-crystalline_spec.frobcharpoly"></a>`frobCharPoly` | `Padic.t PolyCtx.poly` |  |
| <a name="fld-crystalline_spec.linvariantopt"></a>`lInvariantOpt` | `Padic.t option` |  |

### <a name="type-modp_constituent"></a>`modp_constituent`

```sml
type modp_constituent = {
  dim : int,
  tameWeights : int list,
  unramifiedEigenvalue : FiniteField.elt,
  residueField : FiniteField.field
}
```

Irreducible constituent descriptor of a semisimplified mod-`p` local Galois representation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modp_constituent.dim"></a>`dim` | `int` |  |
| <a name="fld-modp_constituent.tameweights"></a>`tameWeights` | `int list` |  |
| <a name="fld-modp_constituent.unramifiedeigenvalue"></a>`unramifiedEigenvalue` | `FiniteField.elt` |  |
| <a name="fld-modp_constituent.residuefield"></a>`residueField` | `FiniteField.field` |  |

### <a name="type-modp_gal_rep"></a>`modp_gal_rep`

```sml
type modp_gal_rep
```

Mod-`p` local Galois representation `rho_bar : G_K -> GL_d(F_p-bar)` with tame inertial weights.

## Breuil-Kisin ring \`W(k)\[\[u\]\]\`

### <a name="val-makekisinring"></a>`makeKisinRing`

```sml
val makeKisinRing : {localField : LocalField.field, pPrec : int, uPrec : int} -> kisin_ring
```

`makeKisinRing {localField, pPrec, uPrec}` builds `W(k)[[u]]` truncated to `(pPrec, uPrec)` for `localField`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `pPrec < 1` or `uPrec < 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makekisinring.localfield"></a>`localField` | `LocalField.field` |  |
| <a name="fld-makekisinring.pprec"></a>`pPrec` | `int` |  |
| <a name="fld-makekisinring.uprec"></a>`uPrec` | `int` |  |

### <a name="val-makeunramifiedkisinring"></a>`makeUnramifiedKisinRing`

```sml
val makeUnramifiedKisinRing : {prime : IntInf.int, inertiaDeg : int, pPrec : int, uPrec : int} -> kisin_ring
```

`makeUnramifiedKisinRing {prime, inertiaDeg, pPrec, uPrec}` builds `W(F_{p^f})[[u]]` with `E(u) = u + p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Precision`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeunramifiedkisinring.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-makeunramifiedkisinring.inertiadeg"></a>`inertiaDeg` | `int` |  |
| <a name="fld-makeunramifiedkisinring.pprec"></a>`pPrec` | `int` |  |
| <a name="fld-makeunramifiedkisinring.uprec"></a>`uPrec` | `int` |  |

### <a name="val-kisinprime"></a>`kisinPrime`

```sml
val kisinPrime : kisin_ring -> IntInf.int
```

`kisinPrime r` returns the prime `p` of `r`.

### <a name="val-kisininertiadeg"></a>`kisinInertiaDeg`

```sml
val kisinInertiaDeg : kisin_ring -> int
```

`kisinInertiaDeg r` returns the residue extension degree `f = [k : F_p]`.

### <a name="val-kisinramindex"></a>`kisinRamIndex`

```sml
val kisinRamIndex : kisin_ring -> int
```

`kisinRamIndex r` returns the Eisenstein degree `e = deg E(u)`.

### <a name="val-kisincoeffring"></a>`kisinCoeffRing`

```sml
val kisinCoeffRing : kisin_ring -> GaloisRing.ring
```

`kisinCoeffRing r` returns the truncated Witt ring `W(k)/(p^pPrec)` as a [`GaloisRing.ring`](../../algebra/sig/GALOIS_RING.md#type-ring).

### <a name="val-kisinresiduefield"></a>`kisinResidueField`

```sml
val kisinResidueField : kisin_ring -> FiniteField.field
```

`kisinResidueField r` returns the finite residue field `k = F_{p^f}`.

### <a name="val-kisineisenstein"></a>`kisinEisenstein`

```sml
val kisinEisenstein : kisin_ring -> kisin_series
```

`kisinEisenstein r` returns the defining Eisenstein polynomial `E(u)` in `r`.

### <a name="val-kisinfromcoeffs"></a>`kisinFromCoeffs`

```sml
val kisinFromCoeffs : kisin_ring * GaloisRing.elt vector -> kisin_series
```

`kisinFromCoeffs (r, cs)` builds a truncated `u`\-series from ascending [`GaloisRing.elt`](../../algebra/sig/GALOIS_RING.md#type-elt) coefficients.

### <a name="val-kisintocoeffs"></a>`kisinToCoeffs`

```sml
val kisinToCoeffs : kisin_series -> GaloisRing.elt vector
```

`kisinToCoeffs s` returns the ascending [`GaloisRing.elt`](../../algebra/sig/GALOIS_RING.md#type-elt) coefficients of `s`.

### <a name="val-kisinadd"></a>`kisinAdd`

```sml
val kisinAdd : kisin_ring * kisin_series * kisin_series -> kisin_series
```

`kisinAdd (r, a, b)` computes `a + b` in `r`.

### <a name="val-kisinsub"></a>`kisinSub`

```sml
val kisinSub : kisin_ring * kisin_series * kisin_series -> kisin_series
```

`kisinSub (r, a, b)` computes `a - b` in `r`.

### <a name="val-kisinmul"></a>`kisinMul`

```sml
val kisinMul : kisin_ring * kisin_series * kisin_series -> kisin_series
```

`kisinMul (r, a, b)` computes `a * b` in `r`.

### <a name="val-kisinfrobenius"></a>`kisinFrobenius`

```sml
val kisinFrobenius : kisin_ring * kisin_series -> kisin_series
```

`kisinFrobenius (r, s)` applies the ring endomorphism `phi(sum c_n u^n) = sum phi_W(c_n) * u^(p*n)`.

## Breuil-Kisin modules and etale \`phi\`-modules

### <a name="val-makebkmodule"></a>`makeBkModule`

```sml
val makeBkModule : {
  ring : kisin_ring,
  rank : int,
  height : int,
  frobMat : kisin_series MatCtx.mat
} -> bk_module
```

`makeBkModule {ring, rank, height, frobMat}` validates finite `E(u)`\-height `<= height` and builds a Breuil-Kisin module.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `frobMat` has wrong size or exceeds `E(u)`\-height.

**Equivalents** Magma V2.30 `KisinModule`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makebkmodule.ring"></a>`ring` | `kisin_ring` |  |
| <a name="fld-makebkmodule.rank"></a>`rank` | `int` |  |
| <a name="fld-makebkmodule.height"></a>`height` | `int` |  |
| <a name="fld-makebkmodule.frobmat"></a>`frobMat` | `kisin_series MatCtx.mat` |  |

### <a name="val-bkring"></a>`bkRing`

```sml
val bkRing : bk_module -> kisin_ring
```

`bkRing m` returns the base [`kisin_ring`](#type-kisin_ring) of `m`.

### <a name="val-bkrank"></a>`bkRank`

```sml
val bkRank : bk_module -> int
```

`bkRank m` returns the free rank `d` of `m`.

### <a name="val-bkheight"></a>`bkHeight`

```sml
val bkHeight : bk_module -> int
```

`bkHeight m` returns the validated `E(u)`\-height bound `h` of `m`.

### <a name="val-bkfrobmatrix"></a>`bkFrobMatrix`

```sml
val bkFrobMatrix : bk_module -> kisin_series MatCtx.mat
```

`bkFrobMatrix m` returns the Frobenius matrix `Phi` of `m`.

### <a name="val-bkchangebasis"></a>`bkChangeBasis`

```sml
val bkChangeBasis : bk_module * kisin_series MatCtx.mat -> bk_module
```

`bkChangeBasis (m, p)` applies semilinear basis change `Phi |-> P * Phi * phi(P)^-1` for invertible `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` or `DimensionMismatch` if `p` is not invertible over [`kisin_ring`](#type-kisin_ring).

### <a name="val-bktoetalephimodule"></a>`bkToEtalePhiModule`

```sml
val bkToEtalePhiModule : bk_module -> phi_module
```

`bkToEtalePhiModule m` reduces `m` modulo `p` and inverts `u` to obtain its etale `phi`\-module over `k((u))`.

**Equivalents** Magma V2.30 `PhiModule`.

### <a name="val-makeetalephimodule"></a>`makeEtalePhiModule`

```sml
val makeEtalePhiModule : {
  residueField : FiniteField.field,
  uPrec : int,
  rank : int,
  frobMat : FiniteField.elt PowerSeries.ser MatCtx.mat
} -> phi_module
```

`makeEtalePhiModule {residueField, uPrec, rank, frobMat}` validates invertibility over `k((u))` and constructs an etale `phi`\-module.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Singular`.

**Equivalents** Magma V2.30 `PhiModule`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeetalephimodule.residuefield"></a>`residueField` | `FiniteField.field` |  |
| <a name="fld-makeetalephimodule.uprec"></a>`uPrec` | `int` |  |
| <a name="fld-makeetalephimodule.rank"></a>`rank` | `int` |  |
| <a name="fld-makeetalephimodule.frobmat"></a>`frobMat` | `FiniteField.elt PowerSeries.ser MatCtx.mat` |  |

### <a name="val-phirank"></a>`phiRank`

```sml
val phiRank : phi_module -> int
```

`phiRank m` returns the rank `d` of `m`.

### <a name="val-phiresiduefield"></a>`phiResidueField`

```sml
val phiResidueField : phi_module -> FiniteField.field
```

`phiResidueField m` returns the residue finite field `k = F_{p^f}` of `m`.

### <a name="val-phifrobmatrix"></a>`phiFrobMatrix`

```sml
val phiFrobMatrix : phi_module -> FiniteField.elt PowerSeries.ser MatCtx.mat
```

`phiFrobMatrix m` returns the Frobenius matrix of `m` over `k((u))`.

### <a name="val-phidirectsum"></a>`phiDirectSum`

```sml
val phiDirectSum : phi_module * phi_module -> phi_module
```

`phiDirectSum (m1, m2)` forms the direct sum of compatible etale `phi`\-modules.

### <a name="val-phitensor"></a>`phiTensor`

```sml
val phiTensor : phi_module * phi_module -> phi_module
```

`phiTensor (m1, m2)` forms the tensor product of compatible etale `phi`\-modules.

### <a name="val-phidual"></a>`phiDual`

```sml
val phiDual : phi_module -> phi_module
```

`phiDual m` constructs the contragredient dual `(Phi^-1)^T` of etale `phi`\-module `m`.

### <a name="val-phinewtonslopes"></a>`phiNewtonSlopes`

```sml
val phiNewtonSlopes : phi_module -> (Rational.t * int) list
```

`phiNewtonSlopes m` computes the Frobenius-Newton `(slope, multiplicity)` polygon of `m`.

**Equivalents** Magma V2.30 `NewtonSlopes`.

## Wach modules and Fontaine-Laffaille modules

### <a name="val-makewachmodule"></a>`makeWachModule`

```sml
val makeWachModule : {
  prime : IntInf.int,
  inertiaDeg : int,
  pPrec : int,
  uPrec : int,
  rank : int,
  height : int,
  frobMat : kisin_series MatCtx.mat,
  gammaMat : kisin_series MatCtx.mat
} -> wach_module
```

`makeWachModule args` validates Wach compatibility `phi o gamma = gamma o phi` and builds a Wach module.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `NotPrime`.

**Equivalents** Magma V2.30 `WachModule`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makewachmodule.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-makewachmodule.inertiadeg"></a>`inertiaDeg` | `int` |  |
| <a name="fld-makewachmodule.pprec"></a>`pPrec` | `int` |  |
| <a name="fld-makewachmodule.uprec"></a>`uPrec` | `int` |  |
| <a name="fld-makewachmodule.rank"></a>`rank` | `int` |  |
| <a name="fld-makewachmodule.height"></a>`height` | `int` |  |
| <a name="fld-makewachmodule.frobmat"></a>`frobMat` | `kisin_series MatCtx.mat` |  |
| <a name="fld-makewachmodule.gammamat"></a>`gammaMat` | `kisin_series MatCtx.mat` |  |

### <a name="val-verifywachcompatibility"></a>`verifyWachCompatibility`

```sml
val verifyWachCompatibility : wach_module -> bool
```

`verifyWachCompatibility w` verifies Frobenius-Gamma commutation and `(gamma - 1)(N) <= pi * N`.

### <a name="val-wachtobkmodule"></a>`wachToBkModule`

```sml
val wachToBkModule : wach_module -> bk_module
```

`wachToBkModule w` converts Wach module `w` into its associated Breuil-Kisin module.

### <a name="val-makefontainelaffaille"></a>`makeFontaineLaffaille`

```sml
val makeFontaineLaffaille : {
  prime : IntInf.int,
  inertiaDeg : int,
  pPrec : int,
  dim : int,
  weights : int list,
  phiDivMats : GaloisRing.elt MatCtx.mat list
} -> fl_module
```

`makeFontaineLaffaille args` constructs a validated Fontaine-Laffaille module with Hodge-Tate weights in `[a, b]` (`b - a < p - 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotPrime`, or `DimensionMismatch` if admissibility fails.

**Equivalents** Magma V2.30 `FontaineLaffailleModule`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makefontainelaffaille.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-makefontainelaffaille.inertiadeg"></a>`inertiaDeg` | `int` |  |
| <a name="fld-makefontainelaffaille.pprec"></a>`pPrec` | `int` |  |
| <a name="fld-makefontainelaffaille.dim"></a>`dim` | `int` |  |
| <a name="fld-makefontainelaffaille.weights"></a>`weights` | `int list` |  |
| <a name="fld-makefontainelaffaille.phidivmats"></a>`phiDivMats` | `GaloisRing.elt MatCtx.mat list` |  |

### <a name="val-flisadmissible"></a>`flIsAdmissible`

```sml
val flIsAdmissible : fl_module -> bool
```

`flIsAdmissible m` checks the Fontaine-Laffaille strong divisibility and weight-spread condition `b - a < p - 1`.

### <a name="val-fltameinertiaweights"></a>`flTameInertiaWeights`

```sml
val flTameInertiaWeights : fl_module -> int list
```

`flTameInertiaWeights m` returns the fundamental-character Serre weights on tame inertia `I_t`.

**Equivalents** Magma V2.30 `TameInertiaWeights`.

## Mod-p reduction of crystalline and semistable Galois representations

### <a name="val-crystallinetofl"></a>`crystallineToFl`

```sml
val crystallineToFl : crystalline_spec -> fl_module option
```

`crystallineToFl spec` constructs the associated Fontaine-Laffaille module when weight spread `< p - 1`, else `NONE`.

### <a name="val-reducecrystallinemodp"></a>`reduceCrystallineModP`

```sml
val reduceCrystallineModP : budget -> crystalline_spec -> modp_gal_rep
```

`reduceCrystallineModP bdg spec` computes the semisimplified mod-`p` reduction `rho_bar^ss` of crystalline `spec`.

Uses Fontaine-Laffaille correspondence for low weights and Berger-Li-Zhu / Breuil-Kisin reduction beyond `p - 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotPrime`, `Unsupported`, or `Budget`.

**Equivalents** Magma V2.30 `ReductionModP`.

### <a name="val-reducesemistablemodp"></a>`reduceSemistableModP`

```sml
val reduceSemistableModP : budget -> crystalline_spec -> modp_gal_rep
```

`reduceSemistableModP bdg spec` computes the semisimplified mod-`p` reduction of a semistable rep with `L`\-invariant.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotPrime`, `Unsupported`, or `Budget`.

**Equivalents** Magma V2.30 `ReductionModP`.

### <a name="val-fromweildelignespec"></a>`fromWeilDeligneSpec`

```sml
val fromWeilDeligneSpec : {wdRep : LocalGalRep.rep, hodgeTateWeights : int list} -> crystalline_spec
```

`fromWeilDeligneSpec {wdRep, hodgeTateWeights}` lifts a Pillar 5 [`LocalGalRep.rep`](../../padic/sig/LOCAL_GAL_REP.md#type-rep) with Hodge-Tate weights into [`crystalline_spec`](#type-crystalline_spec).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if weight count differs from `LocalGalRep.dimension wdRep`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromweildelignespec.wdrep"></a>`wdRep` | `LocalGalRep.rep` |  |
| <a name="fld-fromweildelignespec.hodgetateweights"></a>`hodgeTateWeights` | `int list` |  |

### <a name="val-repprime"></a>`repPrime`

```sml
val repPrime : modp_gal_rep -> IntInf.int
```

`repPrime r` returns the residue characteristic prime `p`.

### <a name="val-repdim"></a>`repDim`

```sml
val repDim : modp_gal_rep -> int
```

`repDim r` returns the dimension `d` of `r`.

### <a name="val-repisirreducible"></a>`repIsIrreducible`

```sml
val repIsIrreducible : modp_gal_rep -> bool
```

`repIsIrreducible r` returns `true` iff `r` has a single irreducible constituent.

### <a name="val-repconstituents"></a>`repConstituents`

```sml
val repConstituents : modp_gal_rep -> modp_constituent list
```

`repConstituents r` returns the irreducible mod-`p` constituents of `r^ss`.

### <a name="val-reptameweights"></a>`repTameWeights`

```sml
val repTameWeights : modp_gal_rep -> int list
```

`repTameWeights r` returns all tame inertial fundamental-character weights of `r^ss`.

### <a name="val-reptostring"></a>`repToString`

```sml
val repToString : modp_gal_rep -> string
```

`repToString r` formats `r` in concise readable ASCII notation.

---

<sub>Generated by runedoc from lib/math/rep/modp\_gal\_rep\_sig.sml; do not edit.</sub>

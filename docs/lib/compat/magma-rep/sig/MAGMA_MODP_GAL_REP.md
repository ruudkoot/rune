# signature MAGMA_MODP_GAL_REP

[Magma V2.30 Representation Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MODP_GAL_REP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/rep/magma\_modp\_gal\_rep\_sig.sml](../../../../../lib/compat/magma/rep/magma_modp_gal_rep_sig.sml) |

## Synopsis

```sml
signature MAGMA_MODP_GAL_REP
structure MagmaModPGalRep :> MAGMA_MODP_GAL_REP where type kisin_ring = ModPGalRep.kisin_ring and type kisin_series = ModPGalRep.kisin_series and type bk_module = ModPGalRep.bk_module and type phi_module = ModPGalRep.phi_module and type wach_module = ModPGalRep.wach_module and type fl_module = ModPGalRep.fl_module and type modp_rep = ModPGalRep.modp_gal_rep
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModPGalRep`](../str/MagmaModPGalRep.md) | Typed Magma V2.30 mod-`p` Galois representation facade (`H102`), dispatching directly to `ModPGalRep`. | [lib/compat/magma/rep/magma\_modp\_gal\_rep.sml](../../../../../lib/compat/magma/rep/magma_modp_gal_rep.sml) |

Typed Magma V2.30 mod-`p` Galois representation facade (`H102`), wrapping
[`MODP_GAL_REP`](../../../math/rep/sig/MODP_GAL_REP.md) Breuil-Kisin modules, etale `phi`\-modules, Wach modules,
Fontaine-Laffaille modules, and crystalline/semistable reductions mod `p`.

**Equivalents** Magma V2.30 `H102` (`Mod p Galois Representations`),
[`KisinModule`](#val-kisinmodule), `PhiModule`, [`WachModule`](#val-wachmodule), [`FontaineLaffailleModule`](#val-fontainelaffaillemodule),
[`ReductionModP`](#val-reductionmodp), [`TameInertiaWeights`](#val-tameinertiaweights), [`NewtonSlopes`](#val-newtonslopes).

## Contents

[Types](#types) &middot;
[Breuil-Kisin, Wach, Fontaine-Laffaille, and mod-p reduction intrinsics](#breuil-kisin-wach-fontaine-laffaille-and-mod-p-reduction-intrinsics)

## Interface

<pre>
signature MAGMA_MODP_GAL_REP =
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
  type <a href="#type-modp_rep">modp_rep</a>
  type <a href="#type-crystalline_spec">crystalline_spec</a> = {
    <a href="#fld-crystalline_spec.prime">prime</a> : IntInf.int,
    <a href="#fld-crystalline_spec.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-crystalline_spec.hodgetateweights">hodgeTateWeights</a> : int list,
    <a href="#fld-crystalline_spec.frobcharpoly">frobCharPoly</a> : Padic.t PolyCtx.poly,
    <a href="#fld-crystalline_spec.linvariantopt">lInvariantOpt</a> : Padic.t option
  }
  val <a href="#val-kisinring">KisinRing</a> : {<a href="#fld-kisinring.localfield">localField</a> : LocalField.field, <a href="#fld-kisinring.pprec">pPrec</a> : int, <a href="#fld-kisinring.uprec">uPrec</a> : int} -&gt; kisin_ring
  val <a href="#val-kisinmodule">KisinModule</a> : {<a href="#fld-kisinmodule.ring">ring</a> : kisin_ring, <a href="#fld-kisinmodule.rank">rank</a> : int, <a href="#fld-kisinmodule.height">height</a> : int, <a href="#fld-kisinmodule.frobmat">frobMat</a> : kisin_series MatCtx.mat} -&gt; bk_module
  val <a href="#val-phimodulefromkisin">PhiModuleFromKisin</a> : bk_module -&gt; phi_module
  val <a href="#val-newtonslopes">NewtonSlopes</a> : phi_module -&gt; (Rational.t * int) list
  val <a href="#val-wachmodule">WachModule</a> : {
    <a href="#fld-wachmodule.prime">prime</a> : IntInf.int,
    <a href="#fld-wachmodule.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-wachmodule.pprec">pPrec</a> : int,
    <a href="#fld-wachmodule.uprec">uPrec</a> : int,
    <a href="#fld-wachmodule.rank">rank</a> : int,
    <a href="#fld-wachmodule.height">height</a> : int,
    <a href="#fld-wachmodule.frobmat">frobMat</a> : kisin_series MatCtx.mat,
    <a href="#fld-wachmodule.gammamat">gammaMat</a> : kisin_series MatCtx.mat
  } -&gt; wach_module
  val <a href="#val-fontainelaffaillemodule">FontaineLaffailleModule</a> : {
    <a href="#fld-fontainelaffaillemodule.prime">prime</a> : IntInf.int,
    <a href="#fld-fontainelaffaillemodule.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-fontainelaffaillemodule.pprec">pPrec</a> : int,
    <a href="#fld-fontainelaffaillemodule.dim">dim</a> : int,
    <a href="#fld-fontainelaffaillemodule.weights">weights</a> : int list,
    <a href="#fld-fontainelaffaillemodule.phidivmats">phiDivMats</a> : GaloisRing.elt MatCtx.mat list
  } -&gt; fl_module
  val <a href="#val-tameinertiaweights">TameInertiaWeights</a> : fl_module -&gt; int list
  val <a href="#val-reductionmodp">ReductionModP</a> : budget -&gt; crystalline_spec -&gt; modp_rep
  val <a href="#val-isirreducible">IsIrreducible</a> : modp_rep -&gt; bool
  val <a href="#val-reptameweights">RepTameWeights</a> : modp_rep -&gt; int list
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

Explicit algebra and representation budget matching [`NCALG_BUDGET.t`](../../../math/ncalg/sig/NCALG_BUDGET.md#type-t).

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

Breuil-Kisin ring ([`MODP_GAL_REP.kisin_ring`](../../../math/rep/sig/MODP_GAL_REP.md#type-kisin_ring), refined via `where type`).

### <a name="type-kisin_series"></a>`kisin_series`

```sml
type kisin_series
```

Breuil-Kisin series ([`MODP_GAL_REP.kisin_series`](../../../math/rep/sig/MODP_GAL_REP.md#type-kisin_series), refined via `where type`).

### <a name="type-bk_module"></a>`bk_module`

```sml
type bk_module
```

Breuil-Kisin module ([`MODP_GAL_REP.bk_module`](../../../math/rep/sig/MODP_GAL_REP.md#type-bk_module), refined via `where type`).

### <a name="type-phi_module"></a>`phi_module`

```sml
type phi_module
```

Etale `phi`\-module ([`MODP_GAL_REP.phi_module`](../../../math/rep/sig/MODP_GAL_REP.md#type-phi_module), refined via `where type`).

### <a name="type-wach_module"></a>`wach_module`

```sml
type wach_module
```

Wach module ([`MODP_GAL_REP.wach_module`](../../../math/rep/sig/MODP_GAL_REP.md#type-wach_module), refined via `where type`).

### <a name="type-fl_module"></a>`fl_module`

```sml
type fl_module
```

Fontaine-Laffaille module ([`MODP_GAL_REP.fl_module`](../../../math/rep/sig/MODP_GAL_REP.md#type-fl_module), refined via `where type`).

### <a name="type-modp_rep"></a>`modp_rep`

```sml
type modp_rep
```

Mod-`p` local Galois representation ([`MODP_GAL_REP.modp_gal_rep`](../../../math/rep/sig/MODP_GAL_REP.md#type-modp_gal_rep), refined via `where type`).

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

Crystalline/semistable input specification matching [`MODP_GAL_REP.crystalline_spec`](../../../math/rep/sig/MODP_GAL_REP.md#type-crystalline_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crystalline_spec.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-crystalline_spec.inertiadeg"></a>`inertiaDeg` | `int` |  |
| <a name="fld-crystalline_spec.hodgetateweights"></a>`hodgeTateWeights` | `int list` |  |
| <a name="fld-crystalline_spec.frobcharpoly"></a>`frobCharPoly` | `Padic.t PolyCtx.poly` |  |
| <a name="fld-crystalline_spec.linvariantopt"></a>`lInvariantOpt` | `Padic.t option` |  |

## Breuil-Kisin, Wach, Fontaine-Laffaille, and mod-p reduction intrinsics

### <a name="val-kisinring"></a>`KisinRing`

```sml
val KisinRing : {localField : LocalField.field, pPrec : int, uPrec : int} -> kisin_ring
```

`KisinRing {localField, pPrec, uPrec}` constructs truncated `W(k)[[u]]` for `localField`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kisinring.localfield"></a>`localField` | `LocalField.field` |  |
| <a name="fld-kisinring.pprec"></a>`pPrec` | `int` |  |
| <a name="fld-kisinring.uprec"></a>`uPrec` | `int` |  |

### <a name="val-kisinmodule"></a>`KisinModule`

```sml
val KisinModule : {ring : kisin_ring, rank : int, height : int, frobMat : kisin_series MatCtx.mat} -> bk_module
```

`KisinModule {ring, rank, height, frobMat}` validates finite `E(u)`\-height and constructs a Breuil-Kisin module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kisinmodule.ring"></a>`ring` | `kisin_ring` |  |
| <a name="fld-kisinmodule.rank"></a>`rank` | `int` |  |
| <a name="fld-kisinmodule.height"></a>`height` | `int` |  |
| <a name="fld-kisinmodule.frobmat"></a>`frobMat` | `kisin_series MatCtx.mat` |  |

### <a name="val-phimodulefromkisin"></a>`PhiModuleFromKisin`

```sml
val PhiModuleFromKisin : bk_module -> phi_module
```

`PhiModuleFromKisin m` reduces Breuil-Kisin module `m` mod `p` and inverts `u` to form its etale `phi`\-module.

### <a name="val-newtonslopes"></a>`NewtonSlopes`

```sml
val NewtonSlopes : phi_module -> (Rational.t * int) list
```

`NewtonSlopes m` computes the Frobenius-Newton `(slope, multiplicity)` polygon of etale `phi`\-module `m`.

### <a name="val-wachmodule"></a>`WachModule`

```sml
val WachModule : {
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

`WachModule args` constructs a validated Wach module over `W(k)[[pi]]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wachmodule.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-wachmodule.inertiadeg"></a>`inertiaDeg` | `int` |  |
| <a name="fld-wachmodule.pprec"></a>`pPrec` | `int` |  |
| <a name="fld-wachmodule.uprec"></a>`uPrec` | `int` |  |
| <a name="fld-wachmodule.rank"></a>`rank` | `int` |  |
| <a name="fld-wachmodule.height"></a>`height` | `int` |  |
| <a name="fld-wachmodule.frobmat"></a>`frobMat` | `kisin_series MatCtx.mat` |  |
| <a name="fld-wachmodule.gammamat"></a>`gammaMat` | `kisin_series MatCtx.mat` |  |

### <a name="val-fontainelaffaillemodule"></a>`FontaineLaffailleModule`

```sml
val FontaineLaffailleModule : {
  prime : IntInf.int,
  inertiaDeg : int,
  pPrec : int,
  dim : int,
  weights : int list,
  phiDivMats : GaloisRing.elt MatCtx.mat list
} -> fl_module
```

`FontaineLaffailleModule args` builds a validated Fontaine-Laffaille module for weights of spread `< p - 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fontainelaffaillemodule.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-fontainelaffaillemodule.inertiadeg"></a>`inertiaDeg` | `int` |  |
| <a name="fld-fontainelaffaillemodule.pprec"></a>`pPrec` | `int` |  |
| <a name="fld-fontainelaffaillemodule.dim"></a>`dim` | `int` |  |
| <a name="fld-fontainelaffaillemodule.weights"></a>`weights` | `int list` |  |
| <a name="fld-fontainelaffaillemodule.phidivmats"></a>`phiDivMats` | `GaloisRing.elt MatCtx.mat list` |  |

### <a name="val-tameinertiaweights"></a>`TameInertiaWeights`

```sml
val TameInertiaWeights : fl_module -> int list
```

`TameInertiaWeights m` extracts the tame inertial fundamental-character weights of `m`.

### <a name="val-reductionmodp"></a>`ReductionModP`

```sml
val ReductionModP : budget -> crystalline_spec -> modp_rep
```

`ReductionModP bdg spec` computes the semisimplified mod-`p` reduction of crystalline/semistable `spec`.

### <a name="val-isirreducible"></a>`IsIrreducible`

```sml
val IsIrreducible : modp_rep -> bool
```

`IsIrreducible r` tests whether `r` is irreducible over `F_p-bar`.

### <a name="val-reptameweights"></a>`RepTameWeights`

```sml
val RepTameWeights : modp_rep -> int list
```

`RepTameWeights r` returns all tame inertial Serre weights of `r`.

---

<sub>Generated by runedoc from lib/compat/magma/rep/magma\_modp\_gal\_rep\_sig.sml; do not edit.</sub>

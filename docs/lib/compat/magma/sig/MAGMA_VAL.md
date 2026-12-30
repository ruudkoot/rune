# signature MAGMA_VAL

[Magma V2.30 Unified Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_VAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/magma\_val\_sig.sml](../../../../../lib/compat/magma/magma_val_sig.sml) |

## Synopsis

```sml
signature MAGMA_VAL
structure MagmaVal :> MAGMA_VAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaVal`](../str/MagmaVal.md) | Unified dynamic Magma V2.30 value model ([`MagmaVal.t`](#type-t)), immutable execution context, canonical Magma ASCII formatter, and pure functional recursive- descent literal parser. | [lib/compat/magma/magma\_val.sml](../../../../../lib/compat/magma/magma_val.sml) |

Unified dynamic Magma V2.30 value model ([`MagmaVal.t`](#type-t)), immutable execution
context ([`MagmaVal.ctx`](#type-ctx)), and canonical Magma ASCII literal parser and
formatter.

Every [`MagmaVal.t`](#type-t) value is a thin concrete wrapper around Rune's strongly
typed Layer 1 `lib/math/*` handles across all nine Magma domain facades.
Zero hidden mutable globals exist; execution budgets, precision, random
seeds, verification mode, and external table configuration travel explicitly
in [`ctx`](#type-ctx).

**Equivalents** Magma V2.30 `Type`, `Sprint`, `eval`, `SetSeed`, `SetMemoryLimit`.

## Contents

[Execution context](#execution-context) &middot;
[Dynamic tagged value ADT](#dynamic-tagged-value-adt) &middot;
[Context constructors and updaters](#context-constructors-and-updaters) &middot;
[Type inspection, equality, formatting, and literal parsing](#type-inspection-equality-formatting-and-literal-parsing)

## Interface

<pre>
signature MAGMA_VAL =
sig
  type <a href="#type-ctx">ctx</a> = {
    <a href="#fld-ctx.budget">budget</a> : MathBudget.t,
    <a href="#fld-ctx.prec">prec</a> : int,
    <a href="#fld-ctx.rng">rng</a> : Random.gen,
    <a href="#fld-ctx.randmode">randMode</a> : MathError.rand_mode,
    <a href="#fld-ctx.tables">tables</a> : MathData.config
  }
  datatype <a href="#type-t">t</a> =
      <a href="#con-mint">MInt</a> of IntInf.int
    | <a href="#con-mrat">MRat</a> of Rational.t
    | <a href="#con-mreal">MReal</a> of RealBall.t
    | <a href="#con-mcomplex">MComplex</a> of ComplexBall.t
    | <a href="#con-mbool">MBool</a> of bool
    | <a href="#con-mstring">MString</a> of string
    | <a href="#con-mfinfield">MFinField</a> of FiniteField.field * FiniteField.elt
    | <a href="#con-mgaloisring">MGaloisRing</a> of GaloisRing.ring * GaloisRing.elt
    | <a href="#con-mintpoly">MIntPoly</a> of IntPoly.t
    | <a href="#con-mratpoly">MRatPoly</a> of Rational.t PolyCtx.poly
    | <a href="#con-mmpolyq">MMPolyQ</a> of Rational.t MPoly.mpoly
    | <a href="#con-mintmat">MIntMat</a> of IntMat.t
    | <a href="#con-mratmat">MRatMat</a> of RatMat.t
    | <a href="#con-msmatq">MSMatQ</a> of Rational.t SparseExactCore.csr
    | <a href="#con-mlat">MLat</a> of LatticeExt.t
    | <a href="#con-mperm">MPerm</a> of Perm.t
    | <a href="#con-mpermgrp">MPermGrp</a> of PermGroup.t
    | <a href="#con-mmatgrp">MMatGrp</a> of FiniteField.elt MatGroupFF.t
    | <a href="#con-mpcgrp">MPcGrp</a> of PcGroup.t
    | <a href="#con-mfpgrp">MFpGrp</a> of FpGroup.t
    | <a href="#con-mabelgrp">MAbelGrp</a> of AbelianGroup.t
    | <a href="#con-malgq">MAlgQ</a> of Rational.t StructConstAlg.t
    | <a href="#con-mchartable">MCharTable</a> of Perm.t CharTable.t
    | <a href="#con-mrootdatum">MRootDatum</a> of RootDatum.t
    | <a href="#con-mcoxetergrp">MCoxeterGrp</a> of CoxeterGroup.t
    | <a href="#con-mliealgq">MLieAlgQ</a> of Rational.t LieAlg.t
    | <a href="#con-midealq">MIdealQ</a> of Rational.t PolyIdeal.ideal
    | <a href="#con-mnumfield">MNumField</a> of Nf.t
    | <a href="#con-mnumfieldelt">MNumFieldElt</a> of Nf.t * Nf.elt
    | <a href="#con-mfunfieldq">MFunFieldQ</a> of Rational.t AlgFunField.field
    | <a href="#con-mdivisorq">MDivisorQ</a> of Rational.t Divisor.divisor
    | <a href="#con-mpolytope">MPolytope</a> of Polytope.t
    | <a href="#con-mschemeq">MSchemeQ</a> of Rational.t Scheme.scheme
    | <a href="#con-mellcurveq">MEllCurveQ</a> of Ell.curve_q
    | <a href="#con-mhypcurveq">MHypCurveQ</a> of Rational.t Hyperell.curve
    | <a href="#con-mmodform">MModForm</a> of ModForm.space
    | <a href="#con-mmodformelt">MModFormElt</a> of ModForm.space * ModForm.form
    | <a href="#con-mbrandtmod">MBrandtMod</a> of BrandtMod.t
    | <a href="#con-mlfun">MLFun</a> of LFun.t
    | <a href="#con-mcode">MCode</a> of LinCode.t
    | <a href="#con-mgraph">MGraph</a> of AlgGraph.t
    | <a href="#con-mtableau">MTableau</a> of Tableau.t
    | <a href="#con-mlist">MList</a> of t list
    | <a href="#con-mtuple">MTuple</a> of t list
    | <a href="#con-mset">MSet</a> of t list
    | <a href="#con-mmap">MMap</a> of (t -&gt; t)
  val <a href="#val-defaultctx">defaultCtx</a> : ctx
  val <a href="#val-strict16mibctx">strict16MiBCtx</a> : ctx
  val <a href="#val-withbudget">withBudget</a> : ctx * MathBudget.t -&gt; ctx
  val <a href="#val-withprec">withPrec</a> : ctx * int -&gt; ctx
  val <a href="#val-withseed">withSeed</a> : ctx * Word64.word -&gt; ctx
  val <a href="#val-withrandmode">withRandMode</a> : ctx * MathError.rand_mode -&gt; ctx
  val <a href="#val-withtables">withTables</a> : ctx * MathData.config -&gt; ctx
  val <a href="#val-typename">typeName</a> : t -&gt; string
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-format">format</a> : t -&gt; string
  val <a href="#val-parseliteral">parseLiteral</a> : string -&gt; t
end
</pre>

## Execution context

### <a name="type-ctx"></a>`ctx`

```sml
type ctx = {
  budget : MathBudget.t,
  prec : int,
  rng : Random.gen,
  randMode : MathError.rand_mode,
  tables : MathData.config
}
```

Immutable execution context carrying explicit resource budget, bit precision, PRNG state, verification mode, and table configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctx.budget"></a>`budget` | `MathBudget.t` | Explicit mathematical resource budget. |
| <a name="fld-ctx.prec"></a>`prec` | `int` | Working precision in bits for ball arithmetic and L-series. |
| <a name="fld-ctx.rng"></a>`rng` | `Random.gen` | Immutable deterministic pseudo-random generator state. |
| <a name="fld-ctx.randmode"></a>`randMode` | `MathError.rand_mode` | Verification mode (`LasVegas` or `MonteCarlo`). |
| <a name="fld-ctx.tables"></a>`tables` | `MathData.config` | Configuration for optional external mathematical data packages. |

## Dynamic tagged value ADT

### <a name="type-t"></a>`t`

```sml
datatype t =
    MInt of IntInf.int
  | MRat of Rational.t
  | MReal of RealBall.t
  | MComplex of ComplexBall.t
  | MBool of bool
  | MString of string
  | MFinField of FiniteField.field * FiniteField.elt
  | MGaloisRing of GaloisRing.ring * GaloisRing.elt
  | MIntPoly of IntPoly.t
  | MRatPoly of Rational.t PolyCtx.poly
  | MMPolyQ of Rational.t MPoly.mpoly
  | MIntMat of IntMat.t
  | MRatMat of RatMat.t
  | MSMatQ of Rational.t SparseExactCore.csr
  | MLat of LatticeExt.t
  | MPerm of Perm.t
  | MPermGrp of PermGroup.t
  | MMatGrp of FiniteField.elt MatGroupFF.t
  | MPcGrp of PcGroup.t
  | MFpGrp of FpGroup.t
  | MAbelGrp of AbelianGroup.t
  | MAlgQ of Rational.t StructConstAlg.t
  | MCharTable of Perm.t CharTable.t
  | MRootDatum of RootDatum.t
  | MCoxeterGrp of CoxeterGroup.t
  | MLieAlgQ of Rational.t LieAlg.t
  | MIdealQ of Rational.t PolyIdeal.ideal
  | MNumField of Nf.t
  | MNumFieldElt of Nf.t * Nf.elt
  | MFunFieldQ of Rational.t AlgFunField.field
  | MDivisorQ of Rational.t Divisor.divisor
  | MPolytope of Polytope.t
  | MSchemeQ of Rational.t Scheme.scheme
  | MEllCurveQ of Ell.curve_q
  | MHypCurveQ of Rational.t Hyperell.curve
  | MModForm of ModForm.space
  | MModFormElt of ModForm.space * ModForm.form
  | MBrandtMod of BrandtMod.t
  | MLFun of LFun.t
  | MCode of LinCode.t
  | MGraph of AlgGraph.t
  | MTableau of Tableau.t
  | MList of t list
  | MTuple of t list
  | MSet of t list
  | MMap of (t -> t)
```

Concrete monomorphic tagged dynamic value covering all nine Magma compatibility domains and composite containers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mint"></a>`MInt` | `IntInf.int` | Exact arbitrary-precision integer (`RngIntElt`). |
| <a name="con-mrat"></a>`MRat` | `Rational.t` | Exact rational number (`FldRatElt`). |
| <a name="con-mreal"></a>`MReal` | `RealBall.t` | Certified real midpoint-radius ball (`FldReElt`). |
| <a name="con-mcomplex"></a>`MComplex` | `ComplexBall.t` | Certified complex rectangular ball (`FldComElt`). |
| <a name="con-mbool"></a>`MBool` | `bool` | Boolean truth value (`BoolElt`). |
| <a name="con-mstring"></a>`MString` | `string` | Immutable ASCII string (`MonStgElt`). |
| <a name="con-mfinfield"></a>`MFinField` | `FiniteField.field * FiniteField.elt` | Finite-field element paired with its parent field (`FldFinElt`). |
| <a name="con-mgaloisring"></a>`MGaloisRing` | `GaloisRing.ring * GaloisRing.elt` | Galois-ring element paired with its parent ring (`RngGalElt`). |
| <a name="con-mintpoly"></a>`MIntPoly` | `IntPoly.t` | Dense univariate integer polynomial (`RngUPolElt`). |
| <a name="con-mratpoly"></a>`MRatPoly` | `Rational.t PolyCtx.poly` | Dense univariate rational polynomial (`RngUPolElt`). |
| <a name="con-mmpolyq"></a>`MMPolyQ` | `Rational.t MPoly.mpoly` | Sparse multivariate rational polynomial (`RngMPolElt`). |
| <a name="con-mintmat"></a>`MIntMat` | `IntMat.t` | Dense exact integer matrix (`AlgMatElt`). |
| <a name="con-mratmat"></a>`MRatMat` | `RatMat.t` | Dense exact rational matrix (`AlgMatElt`). |
| <a name="con-msmatq"></a>`MSMatQ` | `Rational.t SparseExactCore.csr` | Sparse exact rational CSR matrix (`MtrxSprs`). |
| <a name="con-mlat"></a>`MLat` | `LatticeExt.t` | Positive-definite rational lattice (`Lat`). |
| <a name="con-mperm"></a>`MPerm` | `Perm.t` | Finite right-action permutation (`GrpPermElt`). |
| <a name="con-mpermgrp"></a>`MPermGrp` | `PermGroup.t` | Finite permutation group (`GrpPerm`). |
| <a name="con-mmatgrp"></a>`MMatGrp` | `FiniteField.elt MatGroupFF.t` | Finite-field matrix group (`GrpMat`). |
| <a name="con-mpcgrp"></a>`MPcGrp` | `PcGroup.t` | Finite soluble PC group (`GrpPC`). |
| <a name="con-mfpgrp"></a>`MFpGrp` | `FpGroup.t` | Finitely presented group (`GrpFP`). |
| <a name="con-mabelgrp"></a>`MAbelGrp` | `AbelianGroup.t` | Finitely generated abelian group (`GrpAb`). |
| <a name="con-malgq"></a>`MAlgQ` | `Rational.t StructConstAlg.t` | Structure-constant algebra over `Q` (`AlgCon`). |
| <a name="con-mchartable"></a>`MCharTable` | `Perm.t CharTable.t` | Ordinary finite-group character table (`AlgChtr`). |
| <a name="con-mrootdatum"></a>`MRootDatum` | `RootDatum.t` | Split or twisted root datum (`RootDtm`). |
| <a name="con-mcoxetergrp"></a>`MCoxeterGrp` | `CoxeterGroup.t` | Coxeter group (`GrpCox`). |
| <a name="con-mliealgq"></a>`MLieAlgQ` | `Rational.t LieAlg.t` | Finite-dimensional Lie algebra over `Q` (`AlgLie`). |
| <a name="con-midealq"></a>`MIdealQ` | `Rational.t PolyIdeal.ideal` | Polynomial ideal over `Q` (`RngMPol`). |
| <a name="con-mnumfield"></a>`MNumField` | `Nf.t` | Algebraic number field (`FldNum`). |
| <a name="con-mnumfieldelt"></a>`MNumFieldElt` | `Nf.t * Nf.elt` | Number-field element paired with its parent field (`FldNumElt`). |
| <a name="con-mfunfieldq"></a>`MFunFieldQ` | `Rational.t AlgFunField.field` | Algebraic function field over `Q(x)` (`FldFunG`). |
| <a name="con-mdivisorq"></a>`MDivisorQ` | `Rational.t Divisor.divisor` | Function-field divisor over `Q(x)` (`DivFunElt`). |
| <a name="con-mpolytope"></a>`MPolytope` | `Polytope.t` | Convex rational polytope (`TorPol`). |
| <a name="con-mschemeq"></a>`MSchemeQ` | `Rational.t Scheme.scheme` | Algebraic scheme over `Q` (`Sch`). |
| <a name="con-mellcurveq"></a>`MEllCurveQ` | `Ell.curve_q` | Elliptic curve over `Q` (`CrvEll`). |
| <a name="con-mhypcurveq"></a>`MHypCurveQ` | `Rational.t Hyperell.curve` | Hyperelliptic curve over `Q` (`CrvHyp`). |
| <a name="con-mmodform"></a>`MModForm` | `ModForm.space` | Space of classical modular forms (`ModFrm`). |
| <a name="con-mmodformelt"></a>`MModFormElt` | `ModForm.space * ModForm.form` | Classical modular form paired with its ambient space (`ModFrmElt`). |
| <a name="con-mbrandtmod"></a>`MBrandtMod` | `BrandtMod.t` | Brandt module of quaternion ideal classes (`ModBrdt`). |
| <a name="con-mlfun"></a>`MLFun` | `LFun.t` | Motivic L-function (`LSer`). |
| <a name="con-mcode"></a>`MCode` | `LinCode.t` | Linear code over a finite field (`CodeLinFld`). |
| <a name="con-mgraph"></a>`MGraph` | `AlgGraph.t` | Simple undirected or directed algebraic graph (`GrphUnd` or `GrphDir`). |
| <a name="con-mtableau"></a>`MTableau` | `Tableau.t` | Straight or skew Young tableau (`Tbl`). |
| <a name="con-mlist"></a>`MList` | `t list` | Ordered Magma sequence (`SeqEnum`). |
| <a name="con-mtuple"></a>`MTuple` | `t list` | Cartesian Magma tuple (`Tup`). |
| <a name="con-mset"></a>`MSet` | `t list` | Enumerated Magma set (`SetEnum`). |
| <a name="con-mmap"></a>`MMap` | `t -> t` | First-class dynamic Magma map (`Map`). |

## Context constructors and updaters

### <a name="val-defaultctx"></a>`defaultCtx`

```sml
val defaultCtx : ctx
```

Default workstation execution context ([`MathBudget.default`](../../../math/algebra/sig/MATH_BUDGET.md#val-default), `prec = 128`, `LasVegas`).

### <a name="val-strict16mibctx"></a>`strict16MiBCtx`

```sml
val strict16MiBCtx : ctx
```

Tight execution context proven safe inside a 16 MiB fixed-heap VM ([`MathBudget.strict16MiB`](../../../math/algebra/sig/MATH_BUDGET.md#val-strict16mib), `prec = 64`).

### <a name="val-withbudget"></a>`withBudget`

```sml
val withBudget : ctx * MathBudget.t -> ctx
```

`withBudget (c, b)` returns `c` with its mathematical resource budget replaced by `b`.

### <a name="val-withprec"></a>`withPrec`

```sml
val withPrec : ctx * int -> ctx
```

`withPrec (c, p)` returns `c` with its working bit precision replaced by `p`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p < 1`.

### <a name="val-withseed"></a>`withSeed`

```sml
val withSeed : ctx * Word64.word -> ctx
```

`withSeed (c, s)` returns `c` with its PRNG deterministically reseeded from `s`.

### <a name="val-withrandmode"></a>`withRandMode`

```sml
val withRandMode : ctx * MathError.rand_mode -> ctx
```

`withRandMode (c, m)` returns `c` with its randomized verification mode replaced by `m`.

### <a name="val-withtables"></a>`withTables`

```sml
val withTables : ctx * MathData.config -> ctx
```

`withTables (c, cfg)` returns `c` with its external mathematical data configuration replaced by `cfg`.

## Type inspection, equality, formatting, and literal parsing

### <a name="val-typename"></a>`typeName`

```sml
val typeName : t -> string
```

`typeName v` returns the canonical Magma V2.30 category name of `v` (such as `"RngIntElt"`, `"GrpPerm"`, or `"SeqEnum"`).

**Equivalents** Magma V2.30 `Type`.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (a, b)` tests exact structural or mathematical equality of two dynamic values `a` and `b`.

**Equivalents** Magma V2.30 `eq`.

### <a name="val-format"></a>`format`

```sml
val format : t -> string
```

`format v` renders `v` in canonical Magma V2.30 ASCII notation (`[ a, b ]`, `<a, b>`, `{ a, b }`, `true`/`false`, exact scalars, and domain summaries).

**Equivalents** Magma V2.30 `Sprint`.

### <a name="val-parseliteral"></a>`parseLiteral`

```sml
val parseLiteral : string -> t
```

`parseLiteral text` parses a canonical Magma V2.30 ASCII literal into [`t`](#type-t).

Accepts signed arbitrary-precision integers, exact rationals `a/b`,
booleans `true`/`false`, double-quoted strings with standard escapes,
sequences `[ ... ]`, tuples `< ... >`, and sets `{ ... }`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on malformed input, trailing tokens, excessive nesting, or zero rational denominator.

---

<sub>Generated by runedoc from lib/compat/magma/magma\_val\_sig.sml; do not edit.</sub>

# signature MAGMA_ALG_ET_Q

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_ET_Q**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_ab\_sig.sml](../../../../../lib/compat/magma/fields/magma_fld_ab_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_ET_Q
structure MagmaAlgEtQ :> MAGMA_ALG_ET_Q where type alg = EtaleAlg.t and type elt = EtaleAlg.elt and type ord = EtaleAlg.order and type idl = EtaleAlg.ideal
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgEtQ`](../str/MagmaAlgEtQ.md) | Magma V2.30 typed Etale Algebras over `Q` compatibility facade (`H42`). | [lib/compat/magma/fields/magma\_fld\_ab.sml](../../../../../lib/compat/magma/fields/magma_fld_ab.sml) |

Magma V2.30 Etale Algebras over `Q` compatibility facade (`H42`, V2.29).

**Equivalents** Magma V2.30 H42 [`EtaleAlgebra`](#val-etalealgebra), [`Components`](#val-components),
[`OrthogonalIdempotents`](#val-orthogonalidempotents), [`MaximalOrder`](#val-maximalorder), [`EquationOrder`](#val-equationorder), [`Order`](#val-order),
[`Conductor`](#val-conductor), [`TraceDualIdeal`](#val-tracedualideal), [`IsGorenstein`](#val-isgorenstein), [`IsBass`](#val-isbass), [`OverOrders`](#val-overorders),
[`Ideal`](#val-ideal), [`ColonIdeal`](#val-colonideal), [`MultiplicatorRing`](#val-multiplicatorring), [`IsInvertible`](#val-isinvertible),
[`IsWeakEquivalent`](#val-isweakequivalent), [`WKICM`](#val-wkicm), [`PicardGroup`](#val-picardgroup), [`ICM`](#val-icm), [`IsIsomorphic`](#val-isisomorphic).

## Interface

<pre>
signature MAGMA_ALG_ET_Q =
sig
  type <a href="#type-alg">alg</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-ord">ord</a>
  eqtype <a href="#type-idl">idl</a>
  type <a href="#type-picard_data">picard_data</a> = EtaleAlg.picard_data
  type <a href="#type-icm_data">icm_data</a> = EtaleAlg.icm_data
  val <a href="#val-etalealgebra">EtaleAlgebra</a> : IntPoly.t -&gt; alg
  val <a href="#val-etalealgebrarat">EtaleAlgebraRat</a> : RatPoly.t -&gt; alg
  val <a href="#val-etalealgebrafromfields">EtaleAlgebraFromFields</a> : Nf.t list -&gt; alg
  val <a href="#val-components">Components</a> : alg -&gt; Nf.t list
  val <a href="#val-dimension">Dimension</a> : alg -&gt; int
  val <a href="#val-orthogonalidempotents">OrthogonalIdempotents</a> : alg -&gt; elt list
  val <a href="#val-discriminant">Discriminant</a> : alg -&gt; IntInf.int
  val <a href="#val-maximalorder">MaximalOrder</a> : alg -&gt; ord
  val <a href="#val-equationorder">EquationOrder</a> : alg -&gt; ord
  val <a href="#val-order">Order</a> : alg * elt list -&gt; ord
  val <a href="#val-basis">Basis</a> : ord -&gt; elt vector
  val <a href="#val-index">Index</a> : ord -&gt; IntInf.int
  val <a href="#val-conductor">Conductor</a> : ord -&gt; idl
  val <a href="#val-tracedualideal">TraceDualIdeal</a> : ord -&gt; idl
  val <a href="#val-isgorenstein">IsGorenstein</a> : ord -&gt; bool
  val <a href="#val-isbass">IsBass</a> : ord -&gt; bool
  val <a href="#val-overorders">OverOrders</a> : ord -&gt; ord list
  val <a href="#val-ideal">Ideal</a> : ord * elt list -&gt; idl
  val <a href="#val-colonideal">ColonIdeal</a> : alg * idl * idl -&gt; idl
  val <a href="#val-multiplicatorring">MultiplicatorRing</a> : alg * idl -&gt; ord
  val <a href="#val-isinvertible">IsInvertible</a> : ord * idl -&gt; bool
  val <a href="#val-isweakequivalent">IsWeakEquivalent</a> : alg * idl * idl -&gt; bool
  val <a href="#val-wkicm">WKICM</a> : ord -&gt; idl list
  val <a href="#val-picardgroup">PicardGroup</a> : ord -&gt; picard_data
  val <a href="#val-icm">ICM</a> : ord -&gt; icm_data
  val <a href="#val-isisomorphic">IsIsomorphic</a> : ord * idl * idl -&gt; bool * elt option
  val <a href="#val-norm">Norm</a> : alg * elt -&gt; Rational.t
  val <a href="#val-trace">Trace</a> : alg * elt -&gt; Rational.t
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : alg * elt -&gt; RatPoly.t
end
</pre>

### <a name="type-alg"></a>`alg`

```sml
type alg
```

Etale Q-algebra handle ([`EtaleAlg.t`](../../../math/nf/sig/ETALE_ALG.md#type-t)).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Element of an etale Q-algebra ([`EtaleAlg.elt`](../../../math/nf/sig/ETALE_ALG.md#type-elt)).

### <a name="type-ord"></a>`ord`

```sml
type ord
```

Z-order in an etale Q-algebra ([`EtaleAlg.order`](../../../math/nf/sig/ETALE_ALG.md#type-order)).

### <a name="type-idl"></a>`idl`

```sml
eqtype idl
```

Fractional order ideal ([`EtaleAlg.ideal`](../../../math/nf/sig/ETALE_ALG.md#type-ideal)).

### <a name="type-picard_data"></a>`picard_data`

```sml
type picard_data = EtaleAlg.picard_data
```

Picard group data ([`EtaleAlg.picard_data`](../../../math/nf/sig/ETALE_ALG.md#type-picard_data)).

### <a name="type-icm_data"></a>`icm_data`

```sml
type icm_data = EtaleAlg.icm_data
```

Ideal class monoid data ([`EtaleAlg.icm_data`](../../../math/nf/sig/ETALE_ALG.md#type-icm_data)).

### <a name="val-etalealgebra"></a>`EtaleAlgebra`

```sml
val EtaleAlgebra : IntPoly.t -> alg
```

`EtaleAlgebra poly` constructs `Q[x]/(poly)` for squarefree `poly in Z[x]`.

### <a name="val-etalealgebrarat"></a>`EtaleAlgebraRat`

```sml
val EtaleAlgebraRat : RatPoly.t -> alg
```

`EtaleAlgebraRat poly` constructs `Q[x]/(poly)` for squarefree `poly in Q[x]`.

### <a name="val-etalealgebrafromfields"></a>`EtaleAlgebraFromFields`

```sml
val EtaleAlgebraFromFields : Nf.t list -> alg
```

`EtaleAlgebraFromFields fields` constructs the product `prod K_i` of number fields.

### <a name="val-components"></a>`Components`

```sml
val Components : alg -> Nf.t list
```

`Components a` returns the component number fields `[K_1, ..., K_r]`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : alg -> int
```

`Dimension a` returns `dim_Q(a)`.

### <a name="val-orthogonalidempotents"></a>`OrthogonalIdempotents`

```sml
val OrthogonalIdempotents : alg -> elt list
```

`OrthogonalIdempotents a` returns the primitive orthogonal idempotents `[e_1, ..., e_r]`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : alg -> IntInf.int
```

`Discriminant a` returns `disc(O_a)`.

### <a name="val-maximalorder"></a>`MaximalOrder`

```sml
val MaximalOrder : alg -> ord
```

`MaximalOrder a` returns `O_a = prod O_{K_i}`.

### <a name="val-equationorder"></a>`EquationOrder`

```sml
val EquationOrder : alg -> ord
```

`EquationOrder a` returns `Z[x]/(f) <= O_a`.

### <a name="val-order"></a>`Order`

```sml
val Order : alg * elt list -> ord
```

`Order (a, gens)` builds the smallest Z-order containing `1_a` and `gens`.

### <a name="val-basis"></a>`Basis`

```sml
val Basis : ord -> elt vector
```

`Basis ord` returns the Z-basis of `ord`.

### <a name="val-index"></a>`Index`

```sml
val Index : ord -> IntInf.int
```

`Index ord` returns `[O_a : ord]`.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : ord -> idl
```

`Conductor ord` returns `(ord : O_a)`.

### <a name="val-tracedualideal"></a>`TraceDualIdeal`

```sml
val TraceDualIdeal : ord -> idl
```

`TraceDualIdeal ord` returns `ord^vee = {x in a : Tr(x * ord) <= Z}`.

### <a name="val-isgorenstein"></a>`IsGorenstein`

```sml
val IsGorenstein : ord -> bool
```

`IsGorenstein ord` tests whether `ord` is Gorenstein.

### <a name="val-isbass"></a>`IsBass`

```sml
val IsBass : ord -> bool
```

`IsBass ord` tests whether every overorder of `ord` is Gorenstein.

### <a name="val-overorders"></a>`OverOrders`

```sml
val OverOrders : ord -> ord list
```

`OverOrders ord` computes all overorders `ord <= S <= O_a`.

### <a name="val-ideal"></a>`Ideal`

```sml
val Ideal : ord * elt list -> idl
```

`Ideal (ord, gens)` builds the fractional `ord`\-ideal generated by `gens`.

### <a name="val-colonideal"></a>`ColonIdeal`

```sml
val ColonIdeal : alg * idl * idl -> idl
```

`ColonIdeal (a, i1, i2)` computes `(i1 : i2)`.

### <a name="val-multiplicatorring"></a>`MultiplicatorRing`

```sml
val MultiplicatorRing : alg * idl -> ord
```

`MultiplicatorRing (a, i)` computes `(i : i)`.

### <a name="val-isinvertible"></a>`IsInvertible`

```sml
val IsInvertible : ord * idl -> bool
```

`IsInvertible (ord, i)` tests invertibility of `i` over `ord`.

### <a name="val-isweakequivalent"></a>`IsWeakEquivalent`

```sml
val IsWeakEquivalent : alg * idl * idl -> bool
```

`IsWeakEquivalent (a, i1, i2)` tests whether `i1` and `i2` are weakly equivalent.

### <a name="val-wkicm"></a>`WKICM`

```sml
val WKICM : ord -> idl list
```

`WKICM ord` returns all weak equivalence classes of fractional `ord`\-ideals.

### <a name="val-picardgroup"></a>`PicardGroup`

```sml
val PicardGroup : ord -> picard_data
```

`PicardGroup ord` computes `Pic(ord)`.

### <a name="val-icm"></a>`ICM`

```sml
val ICM : ord -> icm_data
```

`ICM ord` computes the complete ideal class monoid `ICM(ord)`.

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : ord * idl * idl -> bool * elt option
```

`IsIsomorphic (ord, i1, i2)` returns `(true, SOME alpha)` with `alpha * i1 = i2`, else `(false, NONE)`.

### <a name="val-norm"></a>`Norm`

```sml
val Norm : alg * elt -> Rational.t
```

`Norm (a, x)` returns `N_{a/Q}(x)`.

### <a name="val-trace"></a>`Trace`

```sml
val Trace : alg * elt -> Rational.t
```

`Trace (a, x)` returns `Tr_{a/Q}(x)`.

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : alg * elt -> RatPoly.t
```

`MinimalPolynomial (a, x)` returns the minimal polynomial of `x` over `Q`.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_ab\_sig.sml; do not edit.</sub>

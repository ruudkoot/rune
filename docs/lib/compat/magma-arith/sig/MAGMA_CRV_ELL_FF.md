# signature MAGMA_CRV_ELL_FF

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CRV_ELL_FF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_ell\_sig.sml](../../../../../lib/compat/magma/arith/magma_crv_ell_sig.sml) |

## Synopsis

```sml
signature MAGMA_CRV_ELL_FF
structure MagmaCrvEllFF :> MAGMA_CRV_ELL_FF where type curve = Ell.curve_ff
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCrvEllFF`](../str/MagmaCrvEllFF.md) | Magma V2.30 typed Elliptic Curves over Finite Fields compatibility facade (`H132`). | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../../lib/compat/magma/arith/magma_crv_ell.sml) |

Magma V2.30 Elliptic Curves over Finite Fields compatibility facade (`H132`).

**Equivalents** Magma V2.30 `H132` ([`SEA`](#val-sea), `Satoh`, [`TraceOfFrobenius`](#val-traceoffrobenius),
[`AbelianGroup`](#val-abeliangroup), [`Log`](#val-log), [`TatePairing`](#val-tatepairing), [`IsSupersingular`](#val-issupersingular),
[`SupersingularjInvariant`](#val-supersingularjinvariant), [`IsogenyGraph`](#val-isogenygraph)).

## Interface

<pre>
signature MAGMA_CRV_ELL_FF =
sig
  type <a href="#type-curve">curve</a>
  type <a href="#type-sea_hook">sea_hook</a> = Ell.sea_hook
  type <a href="#type-small_char_result">small_char_result</a> = EllDescent.small_char_result
  type <a href="#type-group_ff_result">group_ff_result</a> = EllDescent.group_ff_result
  type <a href="#type-isogeny_graph_result">isogeny_graph_result</a> = EllDescent.isogeny_graph_result
  val <a href="#val-ellipticcurve">EllipticCurve</a> : FiniteField.field * FiniteField.elt Ell.weierstrass -&gt; curve
  val <a href="#val-cardinality">Cardinality</a> : sea_hook option * curve -&gt; IntInf.int
  val <a href="#val-sea">SEA</a> : sea_hook option * curve -&gt; IntInf.int
  val <a href="#val-traceoffrobenius">TraceOfFrobenius</a> : sea_hook option * curve -&gt; IntInf.int
  val <a href="#val-frobeniuscharacteristicpolynomial">FrobeniusCharacteristicPolynomial</a> : sea_hook option * curve -&gt; IntPoly.t
  val <a href="#val-abeliangroup">AbelianGroup</a> : sea_hook option * curve -&gt; {<a href="#fld-abeliangroup.group">group</a> : AbelianGroup.t, <a href="#fld-abeliangroup.gens">gens</a> : FiniteField.elt Ell.point list}
  val <a href="#val-log">Log</a> :
      sea_hook option * curve * FiniteField.elt Ell.point * FiniteField.elt Ell.point * IntInf.int option
      -&gt; IntInf.int option
  val <a href="#val-tatepairing">TatePairing</a> : curve * FiniteField.elt Ell.point * FiniteField.elt Ell.point * IntInf.int -&gt; FiniteField.elt
  val <a href="#val-issupersingular">IsSupersingular</a> : curve -&gt; bool
  val <a href="#val-supersingularjinvariant">SupersingularjInvariant</a> : IntInf.int -&gt; FiniteField.field * FiniteField.elt
  val <a href="#val-modularequation">ModularEquation</a> : sea_hook option * int -&gt; IntPoly.t vector
  val <a href="#val-satohorder">SatohOrder</a> : FiniteField.field * FiniteField.elt Ell.weierstrass -&gt; small_char_result
  val <a href="#val-abeliangroupstructure">AbelianGroupStructure</a> : FiniteField.field * FiniteField.elt Ell.weierstrass -&gt; group_ff_result
  val <a href="#val-isogenygraph">IsogenyGraph</a> : FiniteField.field * FiniteField.elt Ell.weierstrass * int * int -&gt; isogeny_graph_result
end
</pre>

### <a name="type-curve"></a>`curve`

```sml
type curve
```

Precomputed elliptic curve over `F_q` ([`Ell.curve_ff`](../../../math/curve/sig/ELL.md#type-curve_ff), refined via `where type`).

### <a name="type-sea_hook"></a>`sea_hook`

```sml
type sea_hook = Ell.sea_hook
```

Optional `seadata` modular-polynomial lookup hook ([`Ell.sea_hook`](../../../math/curve/sig/ELL.md#type-sea_hook)).

### <a name="type-small_char_result"></a>`small_char_result`

```sml
type small_char_result = EllDescent.small_char_result
```

Result of Satoh/AGM canonical-lift point counting ([`EllDescent.small_char_result`](../../../math/curve/sig/ELL_DESCENT.md#type-small_char_result)).

### <a name="type-group_ff_result"></a>`group_ff_result`

```sml
type group_ff_result = EllDescent.group_ff_result
```

Abelian group decomposition of `E(F_q)` ([`EllDescent.group_ff_result`](../../../math/curve/sig/ELL_DESCENT.md#type-group_ff_result)).

### <a name="type-isogeny_graph_result"></a>`isogeny_graph_result`

```sml
type isogeny_graph_result = EllDescent.isogeny_graph_result
```

Finite `ell`\-isogeny volcano / graph component ([`EllDescent.isogeny_graph_result`](../../../math/curve/sig/ELL_DESCENT.md#type-isogeny_graph_result)).

### <a name="val-ellipticcurve"></a>`EllipticCurve`

```sml
val EllipticCurve : FiniteField.field * FiniteField.elt Ell.weierstrass -> curve
```

`EllipticCurve (f, w)` initializes an elliptic curve over finite field `f`.

### <a name="val-cardinality"></a>`Cardinality`

```sml
val Cardinality : sea_hook option * curve -> IntInf.int
```

`Cardinality (hookOpt, e)` computes `#E(F_q)` via BSGS/SEA.

### <a name="val-sea"></a>`SEA`

```sml
val SEA : sea_hook option * curve -> IntInf.int
```

`SEA (hookOpt, e)` computes `#E(F_q)` using the Schoof-Elkies-Atkin algorithm.

### <a name="val-traceoffrobenius"></a>`TraceOfFrobenius`

```sml
val TraceOfFrobenius : sea_hook option * curve -> IntInf.int
```

`TraceOfFrobenius (hookOpt, e)` returns the Frobenius trace `a_q = q + 1 - #E(F_q)`.

### <a name="val-frobeniuscharacteristicpolynomial"></a>`FrobeniusCharacteristicPolynomial`

```sml
val FrobeniusCharacteristicPolynomial : sea_hook option * curve -> IntPoly.t
```

`FrobeniusCharacteristicPolynomial (hookOpt, e)` returns `x^2 - a_q*x + q`.

### <a name="val-abeliangroup"></a>`AbelianGroup`

```sml
val AbelianGroup : sea_hook option * curve -> {group : AbelianGroup.t, gens : FiniteField.elt Ell.point list}
```

`AbelianGroup (hookOpt, e)` computes the finite abelian group and generators of `E(F_q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abeliangroup.group"></a>`group` | `AbelianGroup.t` |  |
| <a name="fld-abeliangroup.gens"></a>`gens` | `FiniteField.elt Ell.point list` |  |

### <a name="val-log"></a>`Log`

```sml
val Log :
    sea_hook option * curve * FiniteField.elt Ell.point * FiniteField.elt Ell.point * IntInf.int option
    -> IntInf.int option
```

`Log (hookOpt, e, p, base, orderOpt)` computes the discrete logarithm `k` with `[k]base = p`.

### <a name="val-tatepairing"></a>`TatePairing`

```sml
val TatePairing : curve * FiniteField.elt Ell.point * FiniteField.elt Ell.point * IntInf.int -> FiniteField.elt
```

`TatePairing (e, p, q, m)` computes the reduced Tate pairing `t_m(p, q)` in `F_q^*`.

### <a name="val-issupersingular"></a>`IsSupersingular`

```sml
val IsSupersingular : curve -> bool
```

`IsSupersingular e` tests whether `e / F_q` is supersingular.

### <a name="val-supersingularjinvariant"></a>`SupersingularjInvariant`

```sml
val SupersingularjInvariant : IntInf.int -> FiniteField.field * FiniteField.elt
```

`SupersingularjInvariant p` returns a supersingular `j`\-invariant in `F_{p^2}`.

### <a name="val-modularequation"></a>`ModularEquation`

```sml
val ModularEquation : sea_hook option * int -> IntPoly.t vector
```

`ModularEquation (hookOpt, level)` returns the classical modular polynomial `Phi_level(x, y)`.

### <a name="val-satohorder"></a>`SatohOrder`

```sml
val SatohOrder : FiniteField.field * FiniteField.elt Ell.weierstrass -> small_char_result
```

`SatohOrder (f, w)` counts `#E(F_q)` via Satoh/AGM canonical lift in small char (or SEA).

### <a name="val-abeliangroupstructure"></a>`AbelianGroupStructure`

```sml
val AbelianGroupStructure : FiniteField.field * FiniteField.elt Ell.weierstrass -> group_ff_result
```

`AbelianGroupStructure (f, w)` computes `E(F_q) ~= Z/n_1 x Z/n_2` with Weil-pairing generators.

### <a name="val-isogenygraph"></a>`IsogenyGraph`

```sml
val IsogenyGraph : FiniteField.field * FiniteField.elt Ell.weierstrass * int * int -> isogeny_graph_result
```

`IsogenyGraph (f, w, ell, maxNodes)` builds the `ell`\-isogeny volcano/graph component around `w / f`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_ell\_sig.sml; do not edit.</sub>

# signature MAGMA_RNG_ORD

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_ORD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_rng\_ord\_sig.sml](../../../../../lib/compat/magma/fields/magma_rng_ord_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_ORD
structure MagmaRngOrd :> MAGMA_RNG_ORD where type ord = Montes.order and type ord_ideal = Montes.ord_ideal and type max_ideal = Ideal.t and type bnf = Bnf.t and type thue = Thue.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngOrd`](../str/MagmaRngOrd.md) | Magma V2.30 typed compatibility facades for Orders and Algebraic Fields (`H39`) and Galois Groups and Automorphisms (`H40`). | [lib/compat/magma/fields/magma\_rng\_ord.sml](../../../../../lib/compat/magma/fields/magma_rng_ord.sml) |

Magma V2.30 Orders and Algebraic Fields compatibility facade (`H39`).

**Equivalents** Magma V2.30 H39 [`MaximalOrder`](#val-maximalorder), [`EquationOrder`](#val-equationorder), [`pMaximalOrder`](#val-pmaximalorder),
[`Order`](#val-order), [`Basis`](#val-basis), [`Index`](#val-index), [`Discriminant`](#val-discriminant), [`Conductor`](#val-conductor), [`Decomposition`](#val-decomposition),
[`Ideal`](#val-ideal), [`ColonIdeal`](#val-colonideal), [`MultiplicatorRing`](#val-multiplicatorring), [`IsInvertible`](#val-isinvertible), [`Factorization`](#val-factorization),
[`Valuation`](#val-valuation), [`Norm`](#val-norm), [`ClassGroup`](#val-classgroup), [`ClassNumber`](#val-classnumber), `UnitGroup`,
[`FundamentalUnits`](#val-fundamentalunits), [`Regulator`](#val-regulator), [`SUnitGroup`](#val-sunitgroup), [`IsPrincipal`](#val-isprincipal), [`PicardGroup`](#val-picardgroup),
[`NormEquation`](#val-normequation), [`Thue`](#val-thue), [`Solutions`](#val-solutions).

## Interface

<pre>
signature MAGMA_RNG_ORD =
sig
  type <a href="#type-ord">ord</a>
  eqtype <a href="#type-ord_ideal">ord_ideal</a>
  eqtype <a href="#type-max_ideal">max_ideal</a>
  type <a href="#type-bnf">bnf</a>
  type <a href="#type-thue">thue</a>
  type <a href="#type-max_order_result">max_order_result</a> = Montes.max_order_result
  type <a href="#type-prime_dec_entry">prime_dec_entry</a> = Montes.prime_dec_entry
  type <a href="#type-picard_data">picard_data</a> = Montes.picard_data
  type <a href="#type-sunit_group">sunit_group</a> = NfExt.sunit_group
  val <a href="#val-maximalorder">MaximalOrder</a> : IntPoly.t -&gt; max_order_result
  val <a href="#val-pmaximalorder">pMaximalOrder</a> : IntPoly.t * IntInf.int -&gt; max_order_result
  val <a href="#val-maximalorderoffield">MaximalOrderOfField</a> : Nf.t -&gt; ord
  val <a href="#val-equationorder">EquationOrder</a> : Nf.t -&gt; ord
  val <a href="#val-order">Order</a> : Nf.t * Nf.elt list -&gt; ord
  val <a href="#val-orderfromconductor">OrderFromConductor</a> : Nf.t * IntInf.int -&gt; ord
  val <a href="#val-basis">Basis</a> : ord -&gt; Nf.elt vector
  val <a href="#val-index">Index</a> : ord -&gt; IntInf.int
  val <a href="#val-discriminant">Discriminant</a> : ord -&gt; IntInf.int
  val <a href="#val-conductor">Conductor</a> : ord -&gt; {<a href="#fld-conductor.ordideal">ordIdeal</a> : ord_ideal, <a href="#fld-conductor.maxideal">maxIdeal</a> : max_ideal}
  val <a href="#val-ismaximal">IsMaximal</a> : ord -&gt; bool
  val <a href="#val-decomposition">Decomposition</a> : IntPoly.t * IntInf.int -&gt; prime_dec_entry list
  val <a href="#val-primedecomposition">PrimeDecomposition</a> : Nf.t * IntInf.int -&gt; prime_dec_entry list
  val <a href="#val-ideal">Ideal</a> : Nf.t * Nf.elt list -&gt; max_ideal
  val <a href="#val-orderideal">OrderIdeal</a> : ord * Nf.elt list -&gt; ord_ideal
  val <a href="#val-colonideal">ColonIdeal</a> : ord * ord_ideal * ord_ideal -&gt; ord_ideal
  val <a href="#val-multiplicatorring">MultiplicatorRing</a> : ord * ord_ideal -&gt; ord
  val <a href="#val-isinvertible">IsInvertible</a> : ord * ord_ideal -&gt; bool
  val <a href="#val-factorization">Factorization</a> : Nf.t * max_ideal -&gt; (Nf.prime_ideal * int) list
  val <a href="#val-valuation">Valuation</a> : Nf.t * max_ideal * Nf.prime_ideal -&gt; int
  val <a href="#val-norm">Norm</a> : Nf.t * max_ideal -&gt; Rational.t
  val <a href="#val-classgroupinit">ClassGroupInit</a> : IntPoly.t -&gt; bnf
  val <a href="#val-classgroup">ClassGroup</a> : bnf -&gt; {<a href="#fld-classgroup.group">group</a> : AbelianGroup.t, <a href="#fld-classgroup.gens">gens</a> : max_ideal list}
  val <a href="#val-classnumber">ClassNumber</a> : bnf -&gt; IntInf.int
  val <a href="#val-fundamentalunits">FundamentalUnits</a> : bnf -&gt; Nf.elt list
  val <a href="#val-regulator">Regulator</a> : bnf -&gt; RealBall.t
  val <a href="#val-sunitgroup">SUnitGroup</a> : bnf * Nf.prime_ideal list -&gt; sunit_group
  val <a href="#val-isprincipal">IsPrincipal</a> : bnf * max_ideal -&gt; bool * Nf.elt option
  val <a href="#val-picardgroup">PicardGroup</a> : bnf * ord -&gt; picard_data
  val <a href="#val-normequation">NormEquation</a> : bnf * IntInf.int -&gt; Nf.elt list
  val <a href="#val-thue">Thue</a> : IntPoly.t -&gt; thue
  val <a href="#val-solutions">Solutions</a> : thue * IntInf.int -&gt; (IntInf.int * IntInf.int) list
end
</pre>

### <a name="type-ord"></a>`ord`

```sml
type ord
```

Order handle ([`Montes.order`](../../../math/nf/sig/MONTES.md#type-order), refined via `where type`).

### <a name="type-ord_ideal"></a>`ord_ideal`

```sml
eqtype ord_ideal
```

Non-maximal order fractional ideal ([`Montes.ord_ideal`](../../../math/nf/sig/MONTES.md#type-ord_ideal)).

### <a name="type-max_ideal"></a>`max_ideal`

```sml
eqtype max_ideal
```

Maximal order fractional ideal ([`Ideal.t`](../../../math/nf/sig/IDEAL.md#type-t)).

### <a name="type-bnf"></a>`bnf`

```sml
type bnf
```

Class/unit group handle ([`Bnf.t`](../../../math/nf/sig/BNF.md#type-t)).

### <a name="type-thue"></a>`thue`

```sml
type thue
```

Thue equation handle ([`Thue.t`](../../../math/nf/sig/THUE.md#type-t)).

### <a name="type-max_order_result"></a>`max_order_result`

```sml
type max_order_result = Montes.max_order_result
```

Maximal order result ([`Montes.max_order_result`](../../../math/nf/sig/MONTES.md#type-max_order_result)).

### <a name="type-prime_dec_entry"></a>`prime_dec_entry`

```sml
type prime_dec_entry = Montes.prime_dec_entry
```

Prime decomposition entry ([`Montes.prime_dec_entry`](../../../math/nf/sig/MONTES.md#type-prime_dec_entry)).

### <a name="type-picard_data"></a>`picard_data`

```sml
type picard_data = Montes.picard_data
```

Picard group data ([`Montes.picard_data`](../../../math/nf/sig/MONTES.md#type-picard_data)).

### <a name="type-sunit_group"></a>`sunit_group`

```sml
type sunit_group = NfExt.sunit_group
```

S-unit group data ([`NfExt.sunit_group`](../../../math/nf/sig/NF_EXT.md#type-sunit_group)).

### <a name="val-maximalorder"></a>`MaximalOrder`

```sml
val MaximalOrder : IntPoly.t -> max_order_result
```

`MaximalOrder poly` computes the certified global maximal order of `Q[x]/(poly)` via Montes.

### <a name="val-pmaximalorder"></a>`pMaximalOrder`

```sml
val pMaximalOrder : IntPoly.t * IntInf.int -> max_order_result
```

`pMaximalOrder (poly, p)` computes the `p`\-maximal overorder of `Z[x]/(poly)` via Montes.

### <a name="val-maximalorderoffield"></a>`MaximalOrderOfField`

```sml
val MaximalOrderOfField : Nf.t -> ord
```

`MaximalOrderOfField k` wraps the maximal order `O_k` of `k` as an [`ord`](#type-ord).

### <a name="val-equationorder"></a>`EquationOrder`

```sml
val EquationOrder : Nf.t -> ord
```

`EquationOrder k` returns the equation order `Z[theta] <= O_k`.

### <a name="val-order"></a>`Order`

```sml
val Order : Nf.t * Nf.elt list -> ord
```

`Order (k, gens)` constructs the suborder `Z[gens] <= O_k`.

### <a name="val-orderfromconductor"></a>`OrderFromConductor`

```sml
val OrderFromConductor : Nf.t * IntInf.int -> ord
```

`OrderFromConductor (k, c)` constructs the order `Z + c * O_k`.

### <a name="val-basis"></a>`Basis`

```sml
val Basis : ord -> Nf.elt vector
```

`Basis ord` returns the `Z`\-basis elements of `ord`.

### <a name="val-index"></a>`Index`

```sml
val Index : ord -> IntInf.int
```

`Index ord` returns `[O_k : ord]`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : ord -> IntInf.int
```

`Discriminant ord` returns `disc(ord)`.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : ord -> {ordIdeal : ord_ideal, maxIdeal : max_ideal}
```

`Conductor ord` returns `{ordIdeal, maxIdeal}` for `(ord : O_k)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conductor.ordideal"></a>`ordIdeal` | `ord_ideal` |  |
| <a name="fld-conductor.maxideal"></a>`maxIdeal` | `max_ideal` |  |

### <a name="val-ismaximal"></a>`IsMaximal`

```sml
val IsMaximal : ord -> bool
```

`IsMaximal ord` tests whether `ord = O_k`.

### <a name="val-decomposition"></a>`Decomposition`

```sml
val Decomposition : IntPoly.t * IntInf.int -> prime_dec_entry list
```

`Decomposition (poly, p)` computes prime ideals above `p` in `Q[x]/(poly)` via Montes.

### <a name="val-primedecomposition"></a>`PrimeDecomposition`

```sml
val PrimeDecomposition : Nf.t * IntInf.int -> prime_dec_entry list
```

`PrimeDecomposition (k, p)` computes Montes prime decomposition in [`Nf.t`](../../../math/nf/sig/NF.md#type-t) `k`.

### <a name="val-ideal"></a>`Ideal`

```sml
val Ideal : Nf.t * Nf.elt list -> max_ideal
```

`Ideal (k, gens)` constructs a fractional ideal of `O_k`.

### <a name="val-orderideal"></a>`OrderIdeal`

```sml
val OrderIdeal : ord * Nf.elt list -> ord_ideal
```

`OrderIdeal (ord, gens)` constructs a fractional ideal of general order `ord`.

### <a name="val-colonideal"></a>`ColonIdeal`

```sml
val ColonIdeal : ord * ord_ideal * ord_ideal -> ord_ideal
```

`ColonIdeal (ord, i1, i2)` computes `(i1 : i2)` for fractional ideals of `ord`.

### <a name="val-multiplicatorring"></a>`MultiplicatorRing`

```sml
val MultiplicatorRing : ord * ord_ideal -> ord
```

`MultiplicatorRing (ord, idl)` computes `(idl : idl)` as an overorder of `ord`.

### <a name="val-isinvertible"></a>`IsInvertible`

```sml
val IsInvertible : ord * ord_ideal -> bool
```

`IsInvertible (ord, idl)` tests invertibility of `idl` over `ord`.

### <a name="val-factorization"></a>`Factorization`

```sml
val Factorization : Nf.t * max_ideal -> (Nf.prime_ideal * int) list
```

`Factorization (k, idl)` factors fractional `O_k`\-ideal `idl` into prime ideals.

### <a name="val-valuation"></a>`Valuation`

```sml
val Valuation : Nf.t * max_ideal * Nf.prime_ideal -> int
```

`Valuation (k, idl, pr)` returns `v_pr(idl)`.

### <a name="val-norm"></a>`Norm`

```sml
val Norm : Nf.t * max_ideal -> Rational.t
```

`Norm (k, idl)` returns `N(idl)`.

### <a name="val-classgroupinit"></a>`ClassGroupInit`

```sml
val ClassGroupInit : IntPoly.t -> bnf
```

`ClassGroupInit poly` computes and certifies [`Bnf.t`](../../../math/nf/sig/BNF.md#type-t) for `Q[x]/(poly)`.

### <a name="val-classgroup"></a>`ClassGroup`

```sml
val ClassGroup : bnf -> {group : AbelianGroup.t, gens : max_ideal list}
```

`ClassGroup b` returns `{group, gens}` for `Cl(K)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classgroup.group"></a>`group` | `AbelianGroup.t` |  |
| <a name="fld-classgroup.gens"></a>`gens` | `max_ideal list` |  |

### <a name="val-classnumber"></a>`ClassNumber`

```sml
val ClassNumber : bnf -> IntInf.int
```

`ClassNumber b` returns `h_K = |Cl(K)|`.

### <a name="val-fundamentalunits"></a>`FundamentalUnits`

```sml
val FundamentalUnits : bnf -> Nf.elt list
```

`FundamentalUnits b` returns the fundamental units of `O_K^*`.

### <a name="val-regulator"></a>`Regulator`

```sml
val Regulator : bnf -> RealBall.t
```

`Regulator b` returns the certified regulator `R_K`.

### <a name="val-sunitgroup"></a>`SUnitGroup`

```sml
val SUnitGroup : bnf * Nf.prime_ideal list -> sunit_group
```

`SUnitGroup (b, primes)` computes the S-unit group `U_{K,S}` with abelian group map.

### <a name="val-isprincipal"></a>`IsPrincipal`

```sml
val IsPrincipal : bnf * max_ideal -> bool * Nf.elt option
```

`IsPrincipal (b, idl)` returns `(true, SOME alpha)` if `idl = alpha * O_K`, else `(false, NONE)`.

### <a name="val-picardgroup"></a>`PicardGroup`

```sml
val PicardGroup : bnf * ord -> picard_data
```

`PicardGroup (b, ord)` computes `Pic(ord)` via the conductor exact sequence.

### <a name="val-normequation"></a>`NormEquation`

```sml
val NormEquation : bnf * IntInf.int -> Nf.elt list
```

`NormEquation (b, n)` returns all integral solutions (up to units) of `N_{K/Q}(alpha) = n`.

### <a name="val-thue"></a>`Thue`

```sml
val Thue : IntPoly.t -> thue
```

`Thue poly` initializes a certified Thue equation solver for homogeneous `F(x, y)` from `poly`.

### <a name="val-solutions"></a>`Solutions`

```sml
val Solutions : thue * IntInf.int -> (IntInf.int * IntInf.int) list
```

`Solutions (th, rhs)` solves the Thue equation `F(x, y) = rhs` in integers.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_rng\_ord\_sig.sml; do not edit.</sub>

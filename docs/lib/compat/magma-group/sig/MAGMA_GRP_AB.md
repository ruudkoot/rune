# signature MAGMA_GRP_AB

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_AB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_AB
structure MagmaGrpAb :> MAGMA_GRP_AB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpAb`](../str/MagmaGrpAb.md) | Magma V2.30 typed abelian group compatibility facade (`H77`). | [lib/compat/magma/group/magma\_grp.sml](../../../../../lib/compat/magma/group/magma_grp.sml) |

Magma V2.30 typed abelian group compatibility facade (`H77`).

**Equivalents** Magma V2.30 `H77` (`Abelian Groups`), [`AbelianGroup`](#val-abeliangroup),
[`FreeAbelianGroup`](#val-freeabeliangroup), [`Invariants`](#val-invariants), [`PrimaryAbelianInvariants`](#val-primaryabelianinvariants),
[`TorsionSubgroup`](#val-torsionsubgroup), [`SylowSubgroup`](#val-sylowsubgroup), [`Subgroups`](#val-subgroups), [`IsIsomorphic`](#val-isisomorphic).

## Interface

<pre>
signature MAGMA_GRP_AB =
sig
  val <a href="#val-abeliangroup">AbelianGroup</a> : IntInf.int list -&gt; AbelianGroup.t
  val <a href="#val-freeabeliangroup">FreeAbelianGroup</a> : int -&gt; AbelianGroup.t
  val <a href="#val-invariants">Invariants</a> : AbelianGroup.t -&gt; IntInf.int list
  val <a href="#val-primaryabelianinvariants">PrimaryAbelianInvariants</a> : AbelianGroup.t -&gt; IntInf.int list
  val <a href="#val-torsionfreerank">TorsionFreeRank</a> : AbelianGroup.t -&gt; int
  val <a href="#val-order">Order</a> : AbelianGroup.t -&gt; IntInf.int
  val <a href="#val-exponent">Exponent</a> : AbelianGroup.t -&gt; IntInf.int option
  val <a href="#val-torsionsubgroup">TorsionSubgroup</a> : AbelianGroup.t -&gt; AbelianGroup.t
  val <a href="#val-sylowsubgroup">SylowSubgroup</a> : AbelianGroup.t * IntInf.int -&gt; AbelianGroup.t * (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom
  val <a href="#val-subgroups">Subgroups</a> : {<a href="#fld-subgroups.indexlimit">IndexLimit</a> : IntInf.int option, <a href="#fld-subgroups.exactindex">ExactIndex</a> : bool} -&gt; AbelianGroup.t -&gt; AbelianGroup.subgroup list
  val <a href="#val-directsum">DirectSum</a> : AbelianGroup.t * AbelianGroup.t -&gt; AbelianGroup.t
  val <a href="#val-generators">Generators</a> : AbelianGroup.t -&gt; AbelianGroup.elt list
  val <a href="#val-hom">Hom</a> : AbelianGroup.t * 'g RingCtx.group_ctx * 'g list -&gt; (AbelianGroup.elt, 'g) MathMap.hom
  val <a href="#val-isisomorphic">IsIsomorphic</a> : AbelianGroup.t * AbelianGroup.t -&gt; bool * (AbelianGroup.elt, AbelianGroup.elt) MathMap.iso option
end
</pre>

### <a name="val-abeliangroup"></a>`AbelianGroup`

```sml
val AbelianGroup : IntInf.int list -> AbelianGroup.t
```

`AbelianGroup invs` constructs the finite abelian group with cyclic invariants `invs`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry in `invs` is `<= 0`.

### <a name="val-freeabeliangroup"></a>`FreeAbelianGroup`

```sml
val FreeAbelianGroup : int -> AbelianGroup.t
```

`FreeAbelianGroup r` constructs the free abelian group `Z^r`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 0`.

### <a name="val-invariants"></a>`Invariants`

```sml
val Invariants : AbelianGroup.t -> IntInf.int list
```

`Invariants g` returns ascending torsion invariant factors `[d_1, ..., d_k]` (`d_1 | ... | d_k`).

### <a name="val-primaryabelianinvariants"></a>`PrimaryAbelianInvariants`

```sml
val PrimaryAbelianInvariants : AbelianGroup.t -> IntInf.int list
```

`PrimaryAbelianInvariants g` returns sorted prime-power elementary divisors of `g`.

### <a name="val-torsionfreerank"></a>`TorsionFreeRank`

```sml
val TorsionFreeRank : AbelianGroup.t -> int
```

`TorsionFreeRank g` returns the free rank of `g`.

### <a name="val-order"></a>`Order`

```sml
val Order : AbelianGroup.t -> IntInf.int
```

`Order g` returns `|g|` for finite `g`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is infinite.

### <a name="val-exponent"></a>`Exponent`

```sml
val Exponent : AbelianGroup.t -> IntInf.int option
```

`Exponent g` returns `SOME exp` for finite `g`, or `NONE` if infinite.

### <a name="val-torsionsubgroup"></a>`TorsionSubgroup`

```sml
val TorsionSubgroup : AbelianGroup.t -> AbelianGroup.t
```

`TorsionSubgroup g` returns the finite torsion subgroup of `g`.

### <a name="val-sylowsubgroup"></a>`SylowSubgroup`

```sml
val SylowSubgroup : AbelianGroup.t * IntInf.int -> AbelianGroup.t * (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom
```

`SylowSubgroup (g, p)` returns the `p`\-Sylow subgroup of finite `g` with its inclusion map.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain).

### <a name="val-subgroups"></a>`Subgroups`

```sml
val Subgroups : {IndexLimit : IntInf.int option, ExactIndex : bool} -> AbelianGroup.t -> AbelianGroup.subgroup list
```

`Subgroups opts g` enumerates finite-index subgroups of finite `g`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is infinite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroups.indexlimit"></a>`IndexLimit` | `IntInf.int option` |  |
| <a name="fld-subgroups.exactindex"></a>`ExactIndex` | `bool` |  |

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : AbelianGroup.t * AbelianGroup.t -> AbelianGroup.t
```

`DirectSum (g1, g2)` returns `g1 (+) g2`.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : AbelianGroup.t -> AbelianGroup.elt list
```

`Generators g` returns the canonical generating list of `g`.

### <a name="val-hom"></a>`Hom`

```sml
val Hom : AbelianGroup.t * 'g RingCtx.group_ctx * 'g list -> (AbelianGroup.elt, 'g) MathMap.hom
```

`Hom (src, dst, images)` builds a validated homomorphism `src -> dst` on canonical generators.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if torsion or commutativity relations fail.

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : AbelianGroup.t * AbelianGroup.t -> bool * (AbelianGroup.elt, AbelianGroup.elt) MathMap.iso option
```

`IsIsomorphic (g1, g2)` returns `(true, SOME iso)` if isomorphic, else `(false, NONE)`.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_sig.sml; do not edit.</sub>

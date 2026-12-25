# signature GALOIS

[Number Fields](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GALOIS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/galois\_sig.sml](../../../../../lib/math/nf/galois_sig.sml) |

## Synopsis

```sml
signature GALOIS
structure Galois :> GALOIS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Galois`](../str/Galois.md) |  | [lib/math/nf/galois.sml](../../../../../lib/math/nf/galois.sml) |

Galois group computation (Allombert weakly-super-solvable `galoisinit`,
Stauduhar `polgalois` \+ `galdata`/`galpol` readers), group structure,
character tables, Artin resolvents, fixed fields, and subgroup/subfield
lattices.

**Equivalents** PARI/GP `galoisinit`, `polgalois`, `galoisidentify`,
`galoisgetgroup`, `galoisgetname`, `galoisgetpol`, `galoisisabelian`,
`galoisisnormal`, `galoisorder`, `galoisconjclasses`, `galoischartable`,
`galoischarpoly`, `galoischardet`, `galoissubgroups`, `galoissubfields`,
`galoisfixedfield`, `galoispermtopol`, `galoissplittinginit`,
`galoissubcyclo`, `galoisexport`, `nfresolvent`.

## Contents

[Types](#types) &middot;
[Galois group computation and database queries](#galois-group-computation-and-database-queries) &middot;
[Group structure, characters, subgroups, and fixed fields](#group-structure-characters-subgroups-and-fixed-fields)

## Interface

<pre>
signature GALOIS =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-subgroup">subgroup</a> = {
    <a href="#fld-subgroup.gens">gens</a> : Perm.t list,
    <a href="#fld-subgroup.orders">orders</a> : int list
  }
  type <a href="#type-group_id">group_id</a> = {
    <a href="#fld-group_id.order">order</a> : int,
    <a href="#fld-group_id.sign">sign</a> : int,
    <a href="#fld-group_id.index">index</a> : int,
    <a href="#fld-group_id.name">name</a> : string
  }
  type <a href="#type-char_table">char_table</a> = {
    <a href="#fld-char_table.conjclasses">conjClasses</a> : Perm.t list list,
    <a href="#fld-char_table.table">table</a> : ComplexBall.t vector vector
  }
  type <a href="#type-gal_hook">gal_hook</a> = {
    <a href="#fld-gal_hook.readbytes">readBytes</a> : string -&gt; Word8Vector.vector option,
    <a href="#fld-gal_hook.readnames">readNames</a> : int -&gt; string vector option,
    <a href="#fld-gal_hook.readpoltext">readPolText</a> : int * int * string -&gt; string option
  }
  val <a href="#val-init">init</a> : IntPoly.t * IntInf.int option -&gt; t option
  val <a href="#val-splittinginit">splittingInit</a> : IntPoly.t * int option -&gt; t
  val <a href="#val-polgalois">polGalois</a> : gal_hook option * IntPoly.t -&gt; group_id
  val <a href="#val-identify">identify</a> : t -&gt; int * int
  val <a href="#val-getgroup">getGroup</a> : gal_hook option * int * int -&gt; Perm.t list
  val <a href="#val-getname">getName</a> : gal_hook option * int * int -&gt; string
  val <a href="#val-getpol">getPol</a> : gal_hook option * int * int * int option -&gt; IntPoly.t
  val <a href="#val-group">group</a> : t -&gt; Perm.t list
  val <a href="#val-order">order</a> : t -&gt; int
  val <a href="#val-isabelian">isAbelian</a> : t -&gt; bool
  val <a href="#val-isnormal">isNormal</a> : t * subgroup -&gt; bool
  val <a href="#val-conjclasses">conjClasses</a> : t -&gt; Perm.t list list
  val <a href="#val-chartable">charTable</a> : int -&gt; t -&gt; char_table
  val <a href="#val-charpoly">charPoly</a> : int -&gt; t * ComplexBall.t vector * Perm.t -&gt; ComplexBall.t PolyCtx.poly
  val <a href="#val-chardet">charDet</a> : int -&gt; t * ComplexBall.t vector -&gt; ComplexBall.t vector
  val <a href="#val-subgroups">subgroups</a> : t -&gt; subgroup list
  val <a href="#val-fixedfield">fixedField</a> : t * subgroup -&gt; IntPoly.t * RatPoly.t
  val <a href="#val-subfields">subfields</a> : t -&gt; (IntPoly.t * RatPoly.t) list
  val <a href="#val-permtopol">permToPol</a> : t * Perm.t -&gt; RatPoly.t
  val <a href="#val-subcyclo">subcyclo</a> : ZnStar.group * AbelianGroup.subgroup -&gt; IntPoly.t
  val <a href="#val-export">export</a> : t * string -&gt; string
  val <a href="#val-nfresolvent">nfResolvent</a> : IntPoly.t * int -&gt; IntPoly.t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Galois group handle for a weakly-super-solvable Galois extension (`galoisinit`).

### <a name="type-subgroup"></a>`subgroup`

```sml
type subgroup = {
  gens : Perm.t list,
  orders : int list
}
```

Subgroup represented by generators and relative orders.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroup.gens"></a>`gens` | `Perm.t list` |  |
| <a name="fld-subgroup.orders"></a>`orders` | `int list` |  |

### <a name="type-group_id"></a>`group_id`

```sml
type group_id = {
  order : int,
  sign : int,
  index : int,
  name : string
}
```

Transitive group identification `(order, signature, indexInDeg, name)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-group_id.order"></a>`order` | `int` |  |
| <a name="fld-group_id.sign"></a>`sign` | `int` |  |
| <a name="fld-group_id.index"></a>`index` | `int` |  |
| <a name="fld-group_id.name"></a>`name` | `string` |  |

### <a name="type-char_table"></a>`char_table`

```sml
type char_table = {
  conjClasses : Perm.t list list,
  table : ComplexBall.t vector vector
}
```

Character table of finite group `G`: conjugacy class sizes and character values (as cyclotomic polynomials or [`ComplexBall.t`](../../realinf/sig/COMPLEX_BALL.md#type-t)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-char_table.conjclasses"></a>`conjClasses` | `Perm.t list list` |  |
| <a name="fld-char_table.table"></a>`table` | `ComplexBall.t vector vector` |  |

### <a name="type-gal_hook"></a>`gal_hook`

```sml
type gal_hook = {
  readBytes : string -> Word8Vector.vector option,
  readNames : int -> string vector option,
  readPolText : int * int * string -> string option
}
```

Pure external table lookup hook for `galdata` ([`polGalois`](#val-polgalois)) and `galpol` ([`getGroup`](#val-getgroup)/[`getName`](#val-getname)/[`getPol`](#val-getpol)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gal_hook.readbytes"></a>`readBytes` | `string -> Word8Vector.vector option` |  |
| <a name="fld-gal_hook.readnames"></a>`readNames` | `int -> string vector option` |  |
| <a name="fld-gal_hook.readpoltext"></a>`readPolText` | `int * int * string -> string option` |  |

## Galois group computation and database queries

### <a name="val-init"></a>`init`

```sml
val init : IntPoly.t * IntInf.int option -> t option
```

`init (poly, primeOpt)` computes the Galois group [`t`](#type-t) of Galois polynomial `poly` via Allombert's p-adic algorithm.

Returns `NONE` if `poly` is not Galois over `Q` or not weakly super-solvable.

**Equivalents** PARI/GP `galoisinit`.

### <a name="val-splittinginit"></a>`splittingInit`

```sml
val splittingInit : IntPoly.t * int option -> t
```

`splittingInit (poly, degBoundOpt)` computes the Galois group of the splitting field of arbitrary irreducible `poly`.

**Equivalents** PARI/GP `galoissplittinginit`.

### <a name="val-polgalois"></a>`polGalois`

```sml
val polGalois : gal_hook option * IntPoly.t -> group_id
```

`polGalois (hookOpt, poly)` identifies the Galois group of irreducible `poly` (built-in for `deg <= 7`, `galdata` via `hookOpt` for `8 <= deg <= 11`).

**Equivalents** PARI/GP `polgalois`.

### <a name="val-identify"></a>`identify`

```sml
val identify : t -> int * int
```

`identify g` returns the GAP/PARI abstract group ID `(order, index)` of `g`.

**Equivalents** PARI/GP `galoisidentify`.

### <a name="val-getgroup"></a>`getGroup`

```sml
val getGroup : gal_hook option * int * int -> Perm.t list
```

`getGroup (hookOpt, order, index)` retrieves generators of abstract group `(order, index)` from `galpol` via `hookOpt` or built-in tables.

**Equivalents** PARI/GP `galoisgetgroup`.

### <a name="val-getname"></a>`getName`

```sml
val getName : gal_hook option * int * int -> string
```

`getName (hookOpt, order, index)` returns the human-readable name of group `(order, index)` from `galpol` via `hookOpt` or built-in tables.

**Equivalents** PARI/GP `galoisgetname`.

### <a name="val-getpol"></a>`getPol`

```sml
val getPol : gal_hook option * int * int * int option -> IntPoly.t
```

`getPol (hookOpt, order, index, subIndexOpt)` returns a realization polynomial for group `(order, index)` from `galpol` via `hookOpt` or built-in tables.

**Equivalents** PARI/GP `galoisgetpol`.

## Group structure, characters, subgroups, and fixed fields

### <a name="val-group"></a>`group`

```sml
val group : t -> Perm.t list
```

`group g` returns the list of permutation elements of `g`.

**Equivalents** PARI/GP `.group`, `.gen`, `.orders`.

### <a name="val-order"></a>`order`

```sml
val order : t -> int
```

`order g` returns `|g|`.

**Equivalents** PARI/GP `galoisorder`.

### <a name="val-isabelian"></a>`isAbelian`

```sml
val isAbelian : t -> bool
```

`isAbelian g` tests whether `g` is abelian.

**Equivalents** PARI/GP `galoisisabelian`.

### <a name="val-isnormal"></a>`isNormal`

```sml
val isNormal : t * subgroup -> bool
```

`isNormal (g, sub)` tests whether subgroup `sub` is normal in `g`.

**Equivalents** PARI/GP `galoisisnormal`.

### <a name="val-conjclasses"></a>`conjClasses`

```sml
val conjClasses : t -> Perm.t list list
```

`conjClasses g` partitions `g` into conjugacy classes.

**Equivalents** PARI/GP `galoisconjclasses`.

### <a name="val-chartable"></a>`charTable`

```sml
val charTable : int -> t -> char_table
```

`charTable prec g` computes the complex character table of `g` at `prec` bits.

**Equivalents** PARI/GP `galoischartable`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : int -> t * ComplexBall.t vector * Perm.t -> ComplexBall.t PolyCtx.poly
```

`charPoly prec (g, chi, elem)` computes the characteristic polynomial of `elem` in representation with character `chi`.

**Equivalents** PARI/GP `galoischarpoly`.

### <a name="val-chardet"></a>`charDet`

```sml
val charDet : int -> t * ComplexBall.t vector -> ComplexBall.t vector
```

`charDet prec (g, chi)` computes the determinant 1-dimensional character `det(chi)`.

**Equivalents** PARI/GP `galoischardet`.

### <a name="val-subgroups"></a>`subgroups`

```sml
val subgroups : t -> subgroup list
```

`subgroups g` enumerates all subgroups of `g`.

**Equivalents** PARI/GP `galoissubgroups`.

### <a name="val-fixedfield"></a>`fixedField`

```sml
val fixedField : t * subgroup -> IntPoly.t * RatPoly.t
```

`fixedField (g, sub)` computes a defining polynomial and embedding of the fixed field `K^sub`.

**Equivalents** PARI/GP `galoisfixedfield`.

### <a name="val-subfields"></a>`subfields`

```sml
val subfields : t -> (IntPoly.t * RatPoly.t) list
```

`subfields g` returns defining polynomials and embeddings of all subfields of `K`.

**Equivalents** PARI/GP `galoissubfields`.

### <a name="val-permtopol"></a>`permToPol`

```sml
val permToPol : t * Perm.t -> RatPoly.t
```

`permToPol (g, perm)` converts Galois permutation `perm` into the corresponding automorphism polynomial in `Q[x]`.

**Equivalents** PARI/GP `galoispermtopol`.

### <a name="val-subcyclo"></a>`subcyclo`

```sml
val subcyclo : ZnStar.group * AbelianGroup.subgroup -> IntPoly.t
```

`subcyclo (znGroup, subgroup)` constructs the fixed subfield of `Q(zeta_n)` for subgroup `H <= (Z/nZ)^*`.

**Equivalents** PARI/GP `galoissubcyclo`.

### <a name="val-export"></a>`export`

```sml
val export : t * string -> string
```

`export (g, format)` exports `g` as a GAP (`"gap"`) or Magma (`"magma"`) permutation group string.

**Equivalents** PARI/GP `galoisexport`.

### <a name="val-nfresolvent"></a>`nfResolvent`

```sml
val nfResolvent : IntPoly.t * int -> IntPoly.t
```

`nfResolvent (poly, invariantSpec)` computes a Galois resolvent polynomial of `poly` (Stauduhar/absolute resolvents).

**Equivalents** PARI/GP `nfresolvent`.

---

<sub>Generated by runedoc from lib/math/nf/galois\_sig.sml; do not edit.</sub>

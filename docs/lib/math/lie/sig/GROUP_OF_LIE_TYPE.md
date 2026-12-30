# signature GROUP_OF_LIE_TYPE

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **GROUP_OF_LIE_TYPE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/group\_of\_lie\_type\_sig.sml](../../../../../lib/math/lie/group_of_lie_type_sig.sml) |

## Synopsis

```sml
signature GROUP_OF_LIE_TYPE
structure GroupOfLieType :> GROUP_OF_LIE_TYPE where type root_datum = RootDatum.t and type coxeter_grp = CoxeterGroup.t and type ('g, 'k) grp_rep = ('g, 'k) GrpRep.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GroupOfLieType`](../str/GroupOfLieType.md) | Chevalley and twisted Steinberg, Suzuki, and Ree groups of Lie type `G(K)` (`H113`) over arbitrary exact fields `'k RingCtx.field_ctx`. | [lib/math/lie/group\_of\_lie\_type.sml](../../../../../lib/math/lie/group_of_lie_type.sml) |

Chevalley and twisted Steinberg, Suzuki, and Ree groups of Lie type `G(K)`
(`H113`) over arbitrary exact fields `'k RingCtx.field_ctx`.

Represents elements in canonical Bruhat normal form `u_1 * h * n_w * u_2`
built from Steinberg generators `x_alpha(t)`, `h_chi(u)`, `n_w` and exact
Chevalley commutator relations, with Steinberg finite-field orders, standard,
adjoint, and highest-weight representations, and Frobenius / graph maps.

**Equivalents** Magma V2.30 `H113` (`Groups of Lie Type`), [`GroupOfLieType`](../str/GroupOfLieType.md),
`TwistedGroupOfLieType`, `Bruhat`, `Order`, `FactoredOrder`,
`StandardRepresentation`, `AdjointRepresentation`,
`HighestWeightRepresentation`, `FrobeniusMap`, `GraphAutomorphism`; GAP
4\.12.1 `SimpleGroup`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Steinberg generators, Bruhat normal form, and group arithmetic](#steinberg-generators-bruhat-normal-form-and-group-arithmetic) &middot;
[Representations, homomorphisms, and Frobenius / graph maps](#representations-homomorphisms-and-frobenius--graph-maps)

## Interface

<pre>
signature GROUP_OF_LIE_TYPE =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxliedim">maxLieDim</a> : int,
    <a href="#fld-budget.maxroots">maxRoots</a> : int,
    <a href="#fld-budget.maxweylorder">maxWeylOrder</a> : int,
    <a href="#fld-budget.maxpbwdegree">maxPbwDegree</a> : int,
    <a href="#fld-budget.maxweightdim">maxWeightDim</a> : int,
    <a href="#fld-budget.maxkllength">maxKlLength</a> : int,
    <a href="#fld-budget.maxkmheight">maxKmHeight</a> : int
  }
  type <a href="#type-root_datum">root_datum</a>
  type <a href="#type-coxeter_grp">coxeter_grp</a>
  type ('g, 'k) <a href="#type-grp_rep">grp_rep</a>
  type 'k <a href="#type-root_factor">root_factor</a> = {
    <a href="#fld-root_factor.rootidx">rootIdx</a> : int,
    <a href="#fld-root_factor.param">param</a> : 'k
  }
  type 'k <a href="#type-torus_factor">torus_factor</a> = 'k vector
  type 'k <a href="#type-bruhat_form">bruhat_form</a> = {
    <a href="#fld-bruhat_form.u1">u1</a> : 'k root_factor list,
    <a href="#fld-bruhat_form.h">h</a> : 'k torus_factor,
    <a href="#fld-bruhat_form.w">w</a> : int vector,
    <a href="#fld-bruhat_form.u2">u2</a> : 'k root_factor list
  }
  type 'k <a href="#type-t">t</a>
  type 'k <a href="#type-elt">elt</a>
  val <a href="#val-make">make</a> : budget -&gt; root_datum * 'k RingCtx.field_ctx -&gt; 'k t
  val <a href="#val-fromname">fromName</a> : budget -&gt; string * 'k RingCtx.field_ctx -&gt; 'k t
  val <a href="#val-twisted">twisted</a> :
      budget -&gt; {
        <a href="#fld-twisted.datum">datum</a> : root_datum,
        <a href="#fld-twisted.field">field</a> : 'k RingCtx.field_ctx,
        <a href="#fld-twisted.fieldauto">fieldAuto</a> : 'k -&gt; 'k,
        <a href="#fld-twisted.autoorder">autoOrder</a> : int
      } -&gt; 'k t
  val <a href="#val-overfinitefield">overFiniteField</a> : budget -&gt; root_datum * 'k RingCtx.finite_field_ctx -&gt; 'k t
  val <a href="#val-rootdatum">rootDatum</a> : 'k t -&gt; root_datum
  val <a href="#val-field">field</a> : 'k t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-weylgroup">weylGroup</a> : 'k t -&gt; coxeter_grp
  val <a href="#val-rank">rank</a> : 'k t -&gt; int
  val <a href="#val-istwisted">isTwisted</a> : 'k t -&gt; bool
  val <a href="#val-identity">identity</a> : 'k t -&gt; 'k elt
  val <a href="#val-rootsubgroupelt">rootSubgroupElt</a> : 'k t * int * 'k -&gt; 'k elt
  val <a href="#val-toruselt">torusElt</a> : 'k t * 'k torus_factor -&gt; 'k elt
  val <a href="#val-weylelt">weylElt</a> : 'k t * int vector -&gt; 'k elt
  val <a href="#val-frombruhat">fromBruhat</a> : 'k t * 'k bruhat_form -&gt; 'k elt
  val <a href="#val-bruhatform">bruhatForm</a> : 'k t * 'k elt -&gt; 'k bruhat_form
  val <a href="#val-generators">generators</a> : 'k t -&gt; 'k elt list
  val <a href="#val-equal">equal</a> : 'k t * 'k elt * 'k elt -&gt; bool
  val <a href="#val-isidentity">isIdentity</a> : 'k t * 'k elt -&gt; bool
  val <a href="#val-mul">mul</a> : budget -&gt; 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-inv">inv</a> : budget -&gt; 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-pow">pow</a> : budget -&gt; 'k t * 'k elt * IntInf.int -&gt; 'k elt
  val <a href="#val-conjugate">conjugate</a> : budget -&gt; 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-commutator">commutator</a> : budget -&gt; 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-chevalleycommutator">chevalleyCommutator</a> : 'k t * int * 'k * int * 'k -&gt; 'k root_factor list
  val <a href="#val-orderfinite">orderFinite</a> : 'k t * IntInf.int -&gt; IntInf.int
  val <a href="#val-factoredorderfinite">factoredOrderFinite</a> : 'k t * IntInf.int -&gt; (IntInf.int * int) list
  val <a href="#val-random">random</a> : budget -&gt; Random.gen * (Random.gen -&gt; 'k * Random.gen) * 'k t -&gt; 'k elt * Random.gen
  val <a href="#val-groupctx">groupCtx</a> : budget -&gt; 'k t -&gt; 'k elt RingCtx.group_ctx
  val <a href="#val-tostring">toString</a> : 'k t * 'k elt -&gt; string
  val <a href="#val-standardrepresentation">standardRepresentation</a> : budget -&gt; 'k t -&gt; ('k elt, 'k) grp_rep
  val <a href="#val-adjointrepresentation">adjointRepresentation</a> : budget -&gt; 'k t -&gt; ('k elt, 'k) grp_rep
  val <a href="#val-highestweightrepresentation">highestWeightRepresentation</a> :
      budget -&gt; 'k t * IntInf.int vector -&gt; (('k elt, 'k) grp_rep, int) MathError.decision
  val <a href="#val-algebraichom">algebraicHom</a> : 'k t * 'l t * ('k -&gt; 'l) -&gt; ('k elt, 'l elt) MathMap.hom
  val <a href="#val-frobeniusmap">frobeniusMap</a> : 'k t * ('k -&gt; 'k) -&gt; ('k elt, 'k elt) MathMap.hom
  val <a href="#val-graphautomorphism">graphAutomorphism</a> : 'k t * Perm.t -&gt; ('k elt, 'k elt) MathMap.hom
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxLieDim : int,
  maxRoots : int,
  maxWeylOrder : int,
  maxPbwDegree : int,
  maxWeightDim : int,
  maxKlLength : int,
  maxKmHeight : int
}
```

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../sig/LIE_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxliedim"></a>`maxLieDim` | `int` |  |
| <a name="fld-budget.maxroots"></a>`maxRoots` | `int` |  |
| <a name="fld-budget.maxweylorder"></a>`maxWeylOrder` | `int` |  |
| <a name="fld-budget.maxpbwdegree"></a>`maxPbwDegree` | `int` |  |
| <a name="fld-budget.maxweightdim"></a>`maxWeightDim` | `int` |  |
| <a name="fld-budget.maxkllength"></a>`maxKlLength` | `int` |  |
| <a name="fld-budget.maxkmheight"></a>`maxKmHeight` | `int` |  |

### <a name="type-root_datum"></a>`root_datum`

```sml
type root_datum
```

Root datum handle ([`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t), refined via `where type`).

### <a name="type-coxeter_grp"></a>`coxeter_grp`

```sml
type coxeter_grp
```

Coxeter/Weyl group handle ([`COXETER_GROUP.t`](../sig/COXETER_GROUP.md#type-t), refined via `where type`).

### <a name="type-grp_rep"></a>`grp_rep`

```sml
type ('g, 'k) grp_rep
```

Group representation handle ([`GRP_REP.t`](../../rep/sig/GRP_REP.md#type-t), refined via `where type`).

### <a name="type-root_factor"></a>`root_factor`

```sml
type 'k root_factor = {
  rootIdx : int,
  param : 'k
}
```

Single unipotent root-subgroup factor `x_{rootIdx}(param)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-root_factor.rootidx"></a>`rootIdx` | `int` |  |
| <a name="fld-root_factor.param"></a>`param` | `'k` |  |

### <a name="type-torus_factor"></a>`torus_factor`

```sml
type 'k torus_factor = 'k vector
```

Torus element `h(u_1, ..., u_d)` given by nonzero coordinates in `K^*`.

### <a name="type-bruhat_form"></a>`bruhat_form`

```sml
type 'k bruhat_form = {
  u1 : 'k root_factor list,
  h : 'k torus_factor,
  w : int vector,
  u2 : 'k root_factor list
}
```

Canonical Bruhat decomposition `g = u1 * h * n_w * u2` with `u1 in U`, `h in H`, `w in W`, `u2 in U_w`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bruhat_form.u1"></a>`u1` | `'k root_factor list` |  |
| <a name="fld-bruhat_form.h"></a>`h` | `'k torus_factor` |  |
| <a name="fld-bruhat_form.w"></a>`w` | `int vector` |  |
| <a name="fld-bruhat_form.u2"></a>`u2` | `'k root_factor list` |  |

### <a name="type-t"></a>`t`

```sml
type 'k t
```

Chevalley or twisted group of Lie type `G(K)` over `'k RingCtx.field_ctx`.

### <a name="type-elt"></a>`elt`

```sml
type 'k elt
```

Immutable group element stored in canonical Bruhat normal form.

## Construction and inspection

### <a name="val-make"></a>`make`

```sml
val make : budget -> root_datum * 'k RingCtx.field_ctx -> 'k t
```

`make bdg (rd, ctx)` constructs the split Chevalley group of Lie type `G(rd, ctx)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `rd` is twisted (use [`twisted`](#val-twisted) or [`overFiniteField`](#val-overfinitefield)).

**Equivalents** Magma V2.30 [`GroupOfLieType`](../str/GroupOfLieType.md).

### <a name="val-fromname"></a>`fromName`

```sml
val fromName : budget -> string * 'k RingCtx.field_ctx -> 'k t
```

`fromName bdg (name, ctx)` builds the adjoint split Chevalley group for Cartan name `name` over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-twisted"></a>`twisted`

```sml
val twisted :
    budget -> {
      datum : root_datum,
      field : 'k RingCtx.field_ctx,
      fieldAuto : 'k -> 'k,
      autoOrder : int
    } -> 'k t
```

`twisted bdg {datum, field, fieldAuto, autoOrder}` builds a twisted Steinberg, Suzuki, or Ree group over `field`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `autoOrder` does not match the twist of `datum`.

**Equivalents** Magma V2.30 `TwistedGroupOfLieType`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-twisted.datum"></a>`datum` | `root_datum` |  |
| <a name="fld-twisted.field"></a>`field` | `'k RingCtx.field_ctx` |  |
| <a name="fld-twisted.fieldauto"></a>`fieldAuto` | `'k -> 'k` |  |
| <a name="fld-twisted.autoorder"></a>`autoOrder` | `int` |  |

### <a name="val-overfinitefield"></a>`overFiniteField`

```sml
val overFiniteField : budget -> root_datum * 'k RingCtx.finite_field_ctx -> 'k t
```

`overFiniteField bdg (rd, ffCtx)` builds split or twisted `G(rd, F_q)` automatically deriving the Frobenius twist when twisted.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if finite-field degree is incompatible with the twist order.

### <a name="val-rootdatum"></a>`rootDatum`

```sml
val rootDatum : 'k t -> root_datum
```

`rootDatum g` returns the underlying [`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t) of `g`.

### <a name="val-field"></a>`field`

```sml
val field : 'k t -> 'k RingCtx.field_ctx
```

`field g` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `g`.

### <a name="val-weylgroup"></a>`weylGroup`

```sml
val weylGroup : 'k t -> coxeter_grp
```

`weylGroup g` returns the Weyl group `W` of `g` as a [`COXETER_GROUP.t`](../sig/COXETER_GROUP.md#type-t).

### <a name="val-rank"></a>`rank`

```sml
val rank : 'k t -> int
```

`rank g` returns the semisimple rank of `g`.

### <a name="val-istwisted"></a>`isTwisted`

```sml
val isTwisted : 'k t -> bool
```

`isTwisted g` returns `true` iff `g` is a twisted Steinberg, Suzuki, or Ree group.

## Steinberg generators, Bruhat normal form, and group arithmetic

### <a name="val-identity"></a>`identity`

```sml
val identity : 'k t -> 'k elt
```

`identity g` returns the identity element `1` of `g`.

### <a name="val-rootsubgroupelt"></a>`rootSubgroupElt`

```sml
val rootSubgroupElt : 'k t * int * 'k -> 'k elt
```

`rootSubgroupElt (g, rootIdx, tVal)` builds Steinberg root element `x_{rootIdx}(tVal)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `rootIdx` is out of range.

### <a name="val-toruselt"></a>`torusElt`

```sml
val torusElt : 'k t * 'k torus_factor -> 'k elt
```

`torusElt (g, coords)` builds torus element `h(coords)` with nonzero coordinates in `K^*`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `DivByZero` if length mismatches or any coordinate is `0`.

### <a name="val-weylelt"></a>`weylElt`

```sml
val weylElt : 'k t * int vector -> 'k elt
```

`weylElt (g, word)` builds extended Weyl-group element `n_w` for 1-based Coxeter word `word`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any word entry is out of range.

### <a name="val-frombruhat"></a>`fromBruhat`

```sml
val fromBruhat : 'k t * 'k bruhat_form -> 'k elt
```

`fromBruhat (g, bf)` validates and normalizes Bruhat decomposition `bf` into a canonical element of `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `DivByZero`.

### <a name="val-bruhatform"></a>`bruhatForm`

```sml
val bruhatForm : 'k t * 'k elt -> 'k bruhat_form
```

`bruhatForm (g, x)` extracts the unique canonical Bruhat normal form `u1 * h * n_w * u2` of `x`.

**Equivalents** Magma V2.30 `Bruhat`.

### <a name="val-generators"></a>`generators`

```sml
val generators : 'k t -> 'k elt list
```

`generators g` returns canonical Steinberg generators (`x_i(1)`, `n_i`, and torus generators) of `g`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'k t * 'k elt * 'k elt -> bool
```

`equal (g, x, y)` tests exact equality `x = y` via canonical Bruhat normal forms.

### <a name="val-isidentity"></a>`isIdentity`

```sml
val isIdentity : 'k t * 'k elt -> bool
```

`isIdentity (g, x)` tests whether `x = 1` in `g`.

### <a name="val-mul"></a>`mul`

```sml
val mul : budget -> 'k t * 'k elt * 'k elt -> 'k elt
```

`mul bdg (g, x, y)` multiplies `x * y` and collects back into canonical Bruhat normal form via Chevalley relations.

### <a name="val-inv"></a>`inv`

```sml
val inv : budget -> 'k t * 'k elt -> 'k elt
```

`inv bdg (g, x)` computes `x^-1` in canonical Bruhat normal form.

### <a name="val-pow"></a>`pow`

```sml
val pow : budget -> 'k t * 'k elt * IntInf.int -> 'k elt
```

`pow bdg (g, x, k)` computes `x^k` in `g`.

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : budget -> 'k t * 'k elt * 'k elt -> 'k elt
```

`conjugate bdg (g, x, y)` computes `y^-1 * x * y` in `g`.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : budget -> 'k t * 'k elt * 'k elt -> 'k elt
```

`commutator bdg (g, x, y)` computes `x^-1 * y^-1 * x * y` in `g`.

### <a name="val-chevalleycommutator"></a>`chevalleyCommutator`

```sml
val chevalleyCommutator : 'k t * int * 'k * int * 'k -> 'k root_factor list
```

`chevalleyCommutator (g, alphaIdx, tVal, betaIdx, uVal)` expands `[x_alpha(tVal), x_beta(uVal)]` as ordered root factors.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `alphaIdx + betaIdx = 0` or indices are out of range.

### <a name="val-orderfinite"></a>`orderFinite`

```sml
val orderFinite : 'k t * IntInf.int -> IntInf.int
```

`orderFinite (g, q)` computes the exact Steinberg group order `|G(F_q)|` (including twisted Steinberg, Suzuki, and Ree groups).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q < 2` or incompatible with Suzuki/Ree characteristic.

**Equivalents** Magma V2.30 `Order`.

### <a name="val-factoredorderfinite"></a>`factoredOrderFinite`

```sml
val factoredOrderFinite : 'k t * IntInf.int -> (IntInf.int * int) list
```

`factoredOrderFinite (g, q)` computes the prime-power factorization of `orderFinite (g, q)`.

**Equivalents** Magma V2.30 `FactoredOrder`.

### <a name="val-random"></a>`random`

```sml
val random : budget -> Random.gen * (Random.gen -> 'k * Random.gen) * 'k t -> 'k elt * Random.gen
```

`random bdg (rng, drawScalar, g)` samples a random element of `g` threading `rng` explicitly.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : budget -> 'k t -> 'k elt RingCtx.group_ctx
```

`groupCtx bdg g` exposes `g` as a first-class [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx) guarded by `bdg`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'k t * 'k elt -> string
```

`toString (g, x)` formats `x` in canonical Bruhat Steinberg word notation.

## Representations, homomorphisms, and Frobenius / graph maps

### <a name="val-standardrepresentation"></a>`standardRepresentation`

```sml
val standardRepresentation : budget -> 'k t -> ('k elt, 'k) grp_rep
```

`standardRepresentation bdg g` constructs the natural/standard finite-dimensional matrix representation of `g`.

**Equivalents** Magma V2.30 `StandardRepresentation`.

### <a name="val-adjointrepresentation"></a>`adjointRepresentation`

```sml
val adjointRepresentation : budget -> 'k t -> ('k elt, 'k) grp_rep
```

`adjointRepresentation bdg g` constructs the adjoint representation of `g` on its Chevalley Lie algebra.

**Equivalents** Magma V2.30 `AdjointRepresentation`.

### <a name="val-highestweightrepresentation"></a>`highestWeightRepresentation`

```sml
val highestWeightRepresentation :
    budget -> 'k t * IntInf.int vector -> (('k elt, 'k) grp_rep, int) MathError.decision
```

`highestWeightRepresentation bdg (g, lambda)` builds the Weyl/highest-weight representation of `g` for dominant `lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral.

**Equivalents** Magma V2.30 `HighestWeightRepresentation`.

### <a name="val-algebraichom"></a>`algebraicHom`

```sml
val algebraicHom : 'k t * 'l t * ('k -> 'l) -> ('k elt, 'l elt) MathMap.hom
```

`algebraicHom (src, dst, fieldHom)` lifts field homomorphism `fieldHom : K -> L` to a group homomorphism `G(K) -> G(L)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `src` and `dst` have incompatible root data.

### <a name="val-frobeniusmap"></a>`frobeniusMap`

```sml
val frobeniusMap : 'k t * ('k -> 'k) -> ('k elt, 'k elt) MathMap.hom
```

`frobeniusMap (g, fieldAuto)` constructs the Frobenius endomorphism induced by field endomorphism `fieldAuto : K -> K`.

**Equivalents** Magma V2.30 `FrobeniusMap`.

### <a name="val-graphautomorphism"></a>`graphAutomorphism`

```sml
val graphAutomorphism : 'k t * Perm.t -> ('k elt, 'k elt) MathMap.hom
```

`graphAutomorphism (g, perm)` constructs the diagram automorphism of `g` induced by Dynkin permutation `perm`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `perm` is not a valid diagram automorphism of `rootDatum g`.

**Equivalents** Magma V2.30 `GraphAutomorphism`.

---

<sub>Generated by runedoc from lib/math/lie/group\_of\_lie\_type\_sig.sml; do not edit.</sub>

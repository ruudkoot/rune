# signature RING_CTX

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; **RING_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/ring\_ctx\_sig.sml](../../../../../lib/math/algebra/ring_ctx_sig.sml) |

## Synopsis

```sml
signature RING_CTX
structure RingCtx :> RING_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RingCtx`](../str/RingCtx.md) |  | [lib/math/algebra/ring\_ctx.sml](../../../../../lib/math/algebra/ring_ctx.sml) |

First-class immutable runtime algebraic domain dictionaries ([`RingCtx`](../str/RingCtx.md) v2)
covering rings, integral domains, UFDs, PIDs, Euclidean domains, Dedekind
domains, fields, ordered/finite/valued fields, groups, modules, and algebras
with optional capability probes ([`ring_caps`](#type-ring_caps)).

**Equivalents** FLINT `gr_ctx_t`; SageMath `Parent`; Nemo `Ring`; Magma `Rng`,
`Grp`, `ModRng`, `AlgGen`.

## Contents

[Runtime algebraic domain dictionaries](#runtime-algebraic-domain-dictionaries) &middot;
[Built-in canonical contexts](#built-in-canonical-contexts) &middot;
[Generic operations over any context](#generic-operations-over-any-context)

## Interface

<pre>
signature RING_CTX =
sig
  type 'a <a href="#type-ring_ctx">ring_ctx</a> = {
    <a href="#fld-ring_ctx.name">name</a> : string,
    <a href="#fld-ring_ctx.iscommutative">isCommutative</a> : bool,
    <a href="#fld-ring_ctx.characteristic">characteristic</a> : IntInf.int,
    <a href="#fld-ring_ctx.zero">zero</a> : 'a,
    <a href="#fld-ring_ctx.one">one</a> : 'a,
    <a href="#fld-ring_ctx.iszero">isZero</a> : 'a -&gt; bool,
    <a href="#fld-ring_ctx.equal">equal</a> : 'a * 'a -&gt; bool,
    <a href="#fld-ring_ctx.compare">compare</a> : 'a * 'a -&gt; order,
    <a href="#fld-ring_ctx.tostring">toString</a> : 'a -&gt; string,
    <a href="#fld-ring_ctx.add">add</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-ring_ctx.sub">sub</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-ring_ctx.neg">neg</a> : 'a -&gt; 'a,
    <a href="#fld-ring_ctx.mul">mul</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-ring_ctx.fromint">fromInt</a> : IntInf.int -&gt; 'a,
    <a href="#fld-ring_ctx.invopt">invOpt</a> : 'a -&gt; 'a option
  }
  type 'a <a href="#type-ring_caps">ring_caps</a> = {
    <a href="#fld-ring_caps.isfield">isField</a> : bool,
    <a href="#fld-ring_caps.isintegraldomain">isIntegralDomain</a> : bool,
    <a href="#fld-ring_caps.isufd">isUfd</a> : bool,
    <a href="#fld-ring_caps.isfinite">isFinite</a> : bool,
    <a href="#fld-ring_caps.orderopt">orderOpt</a> : IntInf.int option,
    <a href="#fld-ring_caps.exactdivopt">exactDivOpt</a> : ('a * 'a -&gt; 'a option) option,
    <a href="#fld-ring_caps.gcdopt">gcdOpt</a> : ('a * 'a -&gt; 'a) option,
    <a href="#fld-ring_caps.factoropt">factorOpt</a> : ('a -&gt; {unitPart : 'a, factors : ('a * int) list}) option,
    <a href="#fld-ring_caps.randomopt">randomOpt</a> : (Random.gen -&gt; 'a * Random.gen) option
  }
  type 'a <a href="#type-integral_domain_ctx">integral_domain_ctx</a> = {
    <a href="#fld-integral_domain_ctx.ring">ring</a> : 'a ring_ctx,
    <a href="#fld-integral_domain_ctx.exactdiv">exactDiv</a> : 'a * 'a -&gt; 'a option,
    <a href="#fld-integral_domain_ctx.unitnormal">unitNormal</a> : 'a -&gt; {unitPart : 'a, canonical : 'a}
  }
  type 'a <a href="#type-ufd_ctx">ufd_ctx</a> = {
    <a href="#fld-ufd_ctx.domain">domain</a> : 'a integral_domain_ctx,
    <a href="#fld-ufd_ctx.gcd">gcd</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-ufd_ctx.lcm">lcm</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-ufd_ctx.factor">factor</a> : 'a -&gt; {unitPart : 'a, factors : ('a * int) list}
  }
  type 'a <a href="#type-pid_ctx">pid_ctx</a> = {
    <a href="#fld-pid_ctx.ufd">ufd</a> : 'a ufd_ctx,
    <a href="#fld-pid_ctx.gcdext">gcdExt</a> : 'a * 'a -&gt; {g : 'a, u : 'a, v : 'a}
  }
  type 'a <a href="#type-euclidean_ctx">euclidean_ctx</a> = {
    <a href="#fld-euclidean_ctx.ring">ring</a> : 'a ring_ctx,
    <a href="#fld-euclidean_ctx.exactdiv">exactDiv</a> : 'a * 'a -&gt; 'a option,
    <a href="#fld-euclidean_ctx.unitnormal">unitNormal</a> : 'a -&gt; {unitPart : 'a, canonical : 'a},
    <a href="#fld-euclidean_ctx.divrem">divRem</a> : 'a * 'a -&gt; 'a * 'a,
    <a href="#fld-euclidean_ctx.gcd">gcd</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-euclidean_ctx.gcdext">gcdExt</a> : 'a * 'a -&gt; {g : 'a, u : 'a, v : 'a}
  }
  type ('a, 'i) <a href="#type-dedekind_ctx">dedekind_ctx</a> = {
    <a href="#fld-dedekind_ctx.domain">domain</a> : 'a integral_domain_ctx,
    <a href="#fld-dedekind_ctx.idealfromgens">idealFromGens</a> : 'a list -&gt; 'i,
    <a href="#fld-dedekind_ctx.idealadd">idealAdd</a> : 'i * 'i -&gt; 'i,
    <a href="#fld-dedekind_ctx.idealmul">idealMul</a> : 'i * 'i -&gt; 'i,
    <a href="#fld-dedekind_ctx.idealfactor">idealFactor</a> : 'i -&gt; ('i * int) list,
    <a href="#fld-dedekind_ctx.isprincipal">isPrincipal</a> : 'i -&gt; 'a option
  }
  type 'a <a href="#type-field_ctx">field_ctx</a> = {
    <a href="#fld-field_ctx.ring">ring</a> : 'a ring_ctx,
    <a href="#fld-field_ctx.inv">inv</a> : 'a -&gt; 'a,
    <a href="#fld-field_ctx.divf">divF</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-field_ctx.fromrational">fromRational</a> : Rational.t -&gt; 'a
  }
  type 'a <a href="#type-ordered_field_ctx">ordered_field_ctx</a> = {
    <a href="#fld-ordered_field_ctx.field">field</a> : 'a field_ctx,
    <a href="#fld-ordered_field_ctx.sign">sign</a> : 'a -&gt; int,
    <a href="#fld-ordered_field_ctx.abs">abs</a> : 'a -&gt; 'a
  }
  type 'a <a href="#type-finite_field_ctx">finite_field_ctx</a> = {
    <a href="#fld-finite_field_ctx.field">field</a> : 'a field_ctx,
    <a href="#fld-finite_field_ctx.prime">prime</a> : IntInf.int,
    <a href="#fld-finite_field_ctx.degree">degree</a> : int,
    <a href="#fld-finite_field_ctx.order">order</a> : IntInf.int,
    <a href="#fld-finite_field_ctx.primroot">primRoot</a> : 'a,
    <a href="#fld-finite_field_ctx.frobenius">frobenius</a> : 'a * int -&gt; 'a
  }
  type 'a <a href="#type-valued_field_ctx">valued_field_ctx</a> = {
    <a href="#fld-valued_field_ctx.field">field</a> : 'a field_ctx,
    <a href="#fld-valued_field_ctx.valuation">valuation</a> : 'a -&gt; int option,
    <a href="#fld-valued_field_ctx.precision">precision</a> : 'a -&gt; int option
  }
  type 'g <a href="#type-group_ctx">group_ctx</a> = {
    <a href="#fld-group_ctx.name">name</a> : string,
    <a href="#fld-group_ctx.isabelian">isAbelian</a> : bool,
    <a href="#fld-group_ctx.identity">identity</a> : 'g,
    <a href="#fld-group_ctx.isidentity">isIdentity</a> : 'g -&gt; bool,
    <a href="#fld-group_ctx.equal">equal</a> : 'g * 'g -&gt; bool,
    <a href="#fld-group_ctx.compare">compare</a> : 'g * 'g -&gt; order,
    <a href="#fld-group_ctx.tostring">toString</a> : 'g -&gt; string,
    <a href="#fld-group_ctx.mul">mul</a> : 'g * 'g -&gt; 'g,
    <a href="#fld-group_ctx.inv">inv</a> : 'g -&gt; 'g,
    <a href="#fld-group_ctx.pow">pow</a> : 'g * IntInf.int -&gt; 'g,
    <a href="#fld-group_ctx.orderopt">orderOpt</a> : IntInf.int option,
    <a href="#fld-group_ctx.randomopt">randomOpt</a> : (Random.gen -&gt; 'g * Random.gen) option
  }
  type ('r, 'm) <a href="#type-module_ctx">module_ctx</a> = {
    <a href="#fld-module_ctx.name">name</a> : string,
    <a href="#fld-module_ctx.ring">ring</a> : 'r ring_ctx,
    <a href="#fld-module_ctx.zero">zero</a> : 'm,
    <a href="#fld-module_ctx.iszero">isZero</a> : 'm -&gt; bool,
    <a href="#fld-module_ctx.equal">equal</a> : 'm * 'm -&gt; bool,
    <a href="#fld-module_ctx.compare">compare</a> : 'm * 'm -&gt; order,
    <a href="#fld-module_ctx.tostring">toString</a> : 'm -&gt; string,
    <a href="#fld-module_ctx.add">add</a> : 'm * 'm -&gt; 'm,
    <a href="#fld-module_ctx.sub">sub</a> : 'm * 'm -&gt; 'm,
    <a href="#fld-module_ctx.neg">neg</a> : 'm -&gt; 'm,
    <a href="#fld-module_ctx.scale">scale</a> : 'r * 'm -&gt; 'm,
    <a href="#fld-module_ctx.isfree">isFree</a> : bool,
    <a href="#fld-module_ctx.rankopt">rankOpt</a> : int option
  }
  type ('r, 'a) <a href="#type-algebra_ctx">algebra_ctx</a> = {
    <a href="#fld-algebra_ctx.modulectx">moduleCtx</a> : ('r, 'a) module_ctx,
    <a href="#fld-algebra_ctx.oneopt">oneOpt</a> : 'a option,
    <a href="#fld-algebra_ctx.mul">mul</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-algebra_ctx.isassociative">isAssociative</a> : bool,
    <a href="#fld-algebra_ctx.iscommutative">isCommutative</a> : bool,
    <a href="#fld-algebra_ctx.dimopt">dimOpt</a> : int option
  }
  val <a href="#val-inteuclideanctx">intEuclideanCtx</a> : IntInf.int euclidean_ctx
  val <a href="#val-intringctx">intRingCtx</a> : IntInf.int ring_ctx
  val <a href="#val-ratfieldctx">ratFieldCtx</a> : Rational.t field_ctx
  val <a href="#val-ratorderedfieldctx">ratOrderedFieldCtx</a> : Rational.t ordered_field_ctx
  val <a href="#val-gf2finitefieldctx">gf2FiniteFieldCtx</a> : bool finite_field_ctx
  val <a href="#val-defaultcaps">defaultCaps</a> : 'a ring_ctx -&gt; 'a ring_caps
  val <a href="#val-fieldcaps">fieldCaps</a> : 'a field_ctx -&gt; 'a ring_caps
  val <a href="#val-finitefieldcaps">finiteFieldCaps</a> : 'a finite_field_ctx -&gt; 'a ring_caps
  val <a href="#val-pow">pow</a> : 'a ring_ctx -&gt; 'a * IntInf.int -&gt; 'a
  val <a href="#val-sum">sum</a> : 'a ring_ctx -&gt; 'a list -&gt; 'a
  val <a href="#val-prod">prod</a> : 'a ring_ctx -&gt; 'a list -&gt; 'a
  val <a href="#val-lcm">lcm</a> : 'a euclidean_ctx -&gt; 'a * 'a -&gt; 'a
  val <a href="#val-euclideantodomain">euclideanToDomain</a> : 'a euclidean_ctx -&gt; 'a integral_domain_ctx
  val <a href="#val-fieldtoeuclidean">fieldToEuclidean</a> : 'a field_ctx -&gt; 'a euclidean_ctx
  val <a href="#val-ringtoalgebra">ringToAlgebra</a> : 'a ring_ctx -&gt; ('a, 'a) algebra_ctx
  val <a href="#val-polyquotientring">polyQuotientRing</a> : 'a field_ctx -&gt; 'a vector * string -&gt; 'a vector ring_ctx
end
</pre>

## Runtime algebraic domain dictionaries

### <a name="type-ring_ctx"></a>`ring_ctx`

```sml
type 'a ring_ctx = {
  name : string,
  isCommutative : bool,
  characteristic : IntInf.int,
  zero : 'a,
  one : 'a,
  isZero : 'a -> bool,
  equal : 'a * 'a -> bool,
  compare : 'a * 'a -> order,
  toString : 'a -> string,
  add : 'a * 'a -> 'a,
  sub : 'a * 'a -> 'a,
  neg : 'a -> 'a,
  mul : 'a * 'a -> 'a,
  fromInt : IntInf.int -> 'a,
  invOpt : 'a -> 'a option
}
```

Runtime dictionary for a unital ring (possibly non-commutative).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring_ctx.name"></a>`name` | `string` |  |
| <a name="fld-ring_ctx.iscommutative"></a>`isCommutative` | `bool` |  |
| <a name="fld-ring_ctx.characteristic"></a>`characteristic` | `IntInf.int` |  |
| <a name="fld-ring_ctx.zero"></a>`zero` | `'a` |  |
| <a name="fld-ring_ctx.one"></a>`one` | `'a` |  |
| <a name="fld-ring_ctx.iszero"></a>`isZero` | `'a -> bool` |  |
| <a name="fld-ring_ctx.equal"></a>`equal` | `'a * 'a -> bool` |  |
| <a name="fld-ring_ctx.compare"></a>`compare` | `'a * 'a -> order` |  |
| <a name="fld-ring_ctx.tostring"></a>`toString` | `'a -> string` |  |
| <a name="fld-ring_ctx.add"></a>`add` | `'a * 'a -> 'a` |  |
| <a name="fld-ring_ctx.sub"></a>`sub` | `'a * 'a -> 'a` |  |
| <a name="fld-ring_ctx.neg"></a>`neg` | `'a -> 'a` |  |
| <a name="fld-ring_ctx.mul"></a>`mul` | `'a * 'a -> 'a` |  |
| <a name="fld-ring_ctx.fromint"></a>`fromInt` | `IntInf.int -> 'a` |  |
| <a name="fld-ring_ctx.invopt"></a>`invOpt` | `'a -> 'a option` |  |

### <a name="type-ring_caps"></a>`ring_caps`

```sml
type 'a ring_caps = {
  isField : bool,
  isIntegralDomain : bool,
  isUfd : bool,
  isFinite : bool,
  orderOpt : IntInf.int option,
  exactDivOpt : ('a * 'a -> 'a option) option,
  gcdOpt : ('a * 'a -> 'a) option,
  factorOpt : ('a -> {unitPart : 'a, factors : ('a * int) list}) option,
  randomOpt : (Random.gen -> 'a * Random.gen) option
}
```

Optional FLINT-style runtime capability probes attached alongside a [`ring_ctx`](#type-ring_ctx).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring_caps.isfield"></a>`isField` | `bool` |  |
| <a name="fld-ring_caps.isintegraldomain"></a>`isIntegralDomain` | `bool` |  |
| <a name="fld-ring_caps.isufd"></a>`isUfd` | `bool` |  |
| <a name="fld-ring_caps.isfinite"></a>`isFinite` | `bool` |  |
| <a name="fld-ring_caps.orderopt"></a>`orderOpt` | `IntInf.int option` |  |
| <a name="fld-ring_caps.exactdivopt"></a>`exactDivOpt` | `('a * 'a -> 'a option) option` |  |
| <a name="fld-ring_caps.gcdopt"></a>`gcdOpt` | `('a * 'a -> 'a) option` |  |
| <a name="fld-ring_caps.factoropt"></a>`factorOpt` | `('a -> {unitPart : 'a, factors : ('a * int) list}) option` |  |
| <a name="fld-ring_caps.randomopt"></a>`randomOpt` | `(Random.gen -> 'a * Random.gen) option` |  |

### <a name="type-integral_domain_ctx"></a>`integral_domain_ctx`

```sml
type 'a integral_domain_ctx = {
  ring : 'a ring_ctx,
  exactDiv : 'a * 'a -> 'a option,
  unitNormal : 'a -> {unitPart : 'a, canonical : 'a}
}
```

Runtime dictionary for a commutative integral domain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-integral_domain_ctx.ring"></a>`ring` | `'a ring_ctx` |  |
| <a name="fld-integral_domain_ctx.exactdiv"></a>`exactDiv` | `'a * 'a -> 'a option` |  |
| <a name="fld-integral_domain_ctx.unitnormal"></a>`unitNormal` | `'a -> {unitPart : 'a, canonical : 'a}` |  |

### <a name="type-ufd_ctx"></a>`ufd_ctx`

```sml
type 'a ufd_ctx = {
  domain : 'a integral_domain_ctx,
  gcd : 'a * 'a -> 'a,
  lcm : 'a * 'a -> 'a,
  factor : 'a -> {unitPart : 'a, factors : ('a * int) list}
}
```

Runtime dictionary for a unique factorization domain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ufd_ctx.domain"></a>`domain` | `'a integral_domain_ctx` |  |
| <a name="fld-ufd_ctx.gcd"></a>`gcd` | `'a * 'a -> 'a` |  |
| <a name="fld-ufd_ctx.lcm"></a>`lcm` | `'a * 'a -> 'a` |  |
| <a name="fld-ufd_ctx.factor"></a>`factor` | `'a -> {unitPart : 'a, factors : ('a * int) list}` |  |

### <a name="type-pid_ctx"></a>`pid_ctx`

```sml
type 'a pid_ctx = {
  ufd : 'a ufd_ctx,
  gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}
}
```

Runtime dictionary for a principal ideal domain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pid_ctx.ufd"></a>`ufd` | `'a ufd_ctx` |  |
| <a name="fld-pid_ctx.gcdext"></a>`gcdExt` | `'a * 'a -> {g : 'a, u : 'a, v : 'a}` |  |

### <a name="type-euclidean_ctx"></a>`euclidean_ctx`

```sml
type 'a euclidean_ctx = {
  ring : 'a ring_ctx,
  exactDiv : 'a * 'a -> 'a option,
  unitNormal : 'a -> {unitPart : 'a, canonical : 'a},
  divRem : 'a * 'a -> 'a * 'a,
  gcd : 'a * 'a -> 'a,
  gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}
}
```

Runtime dictionary for a Euclidean domain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-euclidean_ctx.ring"></a>`ring` | `'a ring_ctx` |  |
| <a name="fld-euclidean_ctx.exactdiv"></a>`exactDiv` | `'a * 'a -> 'a option` |  |
| <a name="fld-euclidean_ctx.unitnormal"></a>`unitNormal` | `'a -> {unitPart : 'a, canonical : 'a}` |  |
| <a name="fld-euclidean_ctx.divrem"></a>`divRem` | `'a * 'a -> 'a * 'a` |  |
| <a name="fld-euclidean_ctx.gcd"></a>`gcd` | `'a * 'a -> 'a` |  |
| <a name="fld-euclidean_ctx.gcdext"></a>`gcdExt` | `'a * 'a -> {g : 'a, u : 'a, v : 'a}` |  |

### <a name="type-dedekind_ctx"></a>`dedekind_ctx`

```sml
type ('a, 'i) dedekind_ctx = {
  domain : 'a integral_domain_ctx,
  idealFromGens : 'a list -> 'i,
  idealAdd : 'i * 'i -> 'i,
  idealMul : 'i * 'i -> 'i,
  idealFactor : 'i -> ('i * int) list,
  isPrincipal : 'i -> 'a option
}
```

Runtime dictionary for a Dedekind domain paired with its fractional ideal type `'i`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dedekind_ctx.domain"></a>`domain` | `'a integral_domain_ctx` |  |
| <a name="fld-dedekind_ctx.idealfromgens"></a>`idealFromGens` | `'a list -> 'i` |  |
| <a name="fld-dedekind_ctx.idealadd"></a>`idealAdd` | `'i * 'i -> 'i` |  |
| <a name="fld-dedekind_ctx.idealmul"></a>`idealMul` | `'i * 'i -> 'i` |  |
| <a name="fld-dedekind_ctx.idealfactor"></a>`idealFactor` | `'i -> ('i * int) list` |  |
| <a name="fld-dedekind_ctx.isprincipal"></a>`isPrincipal` | `'i -> 'a option` |  |

### <a name="type-field_ctx"></a>`field_ctx`

```sml
type 'a field_ctx = {
  ring : 'a ring_ctx,
  inv : 'a -> 'a,
  divF : 'a * 'a -> 'a,
  fromRational : Rational.t -> 'a
}
```

Runtime dictionary for an exact field.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-field_ctx.ring"></a>`ring` | `'a ring_ctx` |  |
| <a name="fld-field_ctx.inv"></a>`inv` | `'a -> 'a` |  |
| <a name="fld-field_ctx.divf"></a>`divF` | `'a * 'a -> 'a` |  |
| <a name="fld-field_ctx.fromrational"></a>`fromRational` | `Rational.t -> 'a` |  |

### <a name="type-ordered_field_ctx"></a>`ordered_field_ctx`

```sml
type 'a ordered_field_ctx = {
  field : 'a field_ctx,
  sign : 'a -> int,
  abs : 'a -> 'a
}
```

Runtime dictionary for a totally ordered exact field.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ordered_field_ctx.field"></a>`field` | `'a field_ctx` |  |
| <a name="fld-ordered_field_ctx.sign"></a>`sign` | `'a -> int` |  |
| <a name="fld-ordered_field_ctx.abs"></a>`abs` | `'a -> 'a` |  |

### <a name="type-finite_field_ctx"></a>`finite_field_ctx`

```sml
type 'a finite_field_ctx = {
  field : 'a field_ctx,
  prime : IntInf.int,
  degree : int,
  order : IntInf.int,
  primRoot : 'a,
  frobenius : 'a * int -> 'a
}
```

Runtime dictionary for a finite field `F_{p^n}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-finite_field_ctx.field"></a>`field` | `'a field_ctx` |  |
| <a name="fld-finite_field_ctx.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-finite_field_ctx.degree"></a>`degree` | `int` |  |
| <a name="fld-finite_field_ctx.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-finite_field_ctx.primroot"></a>`primRoot` | `'a` |  |
| <a name="fld-finite_field_ctx.frobenius"></a>`frobenius` | `'a * int -> 'a` |  |

### <a name="type-valued_field_ctx"></a>`valued_field_ctx`

```sml
type 'a valued_field_ctx = {
  field : 'a field_ctx,
  valuation : 'a -> int option,
  precision : 'a -> int option
}
```

Runtime dictionary for a discrete valuation field (`Q_p`, `K((t))`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-valued_field_ctx.field"></a>`field` | `'a field_ctx` |  |
| <a name="fld-valued_field_ctx.valuation"></a>`valuation` | `'a -> int option` |  |
| <a name="fld-valued_field_ctx.precision"></a>`precision` | `'a -> int option` |  |

### <a name="type-group_ctx"></a>`group_ctx`

```sml
type 'g group_ctx = {
  name : string,
  isAbelian : bool,
  identity : 'g,
  isIdentity : 'g -> bool,
  equal : 'g * 'g -> bool,
  compare : 'g * 'g -> order,
  toString : 'g -> string,
  mul : 'g * 'g -> 'g,
  inv : 'g -> 'g,
  pow : 'g * IntInf.int -> 'g,
  orderOpt : IntInf.int option,
  randomOpt : (Random.gen -> 'g * Random.gen) option
}
```

Runtime dictionary for a group (finite or infinite, right-action convention for permutations).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-group_ctx.name"></a>`name` | `string` |  |
| <a name="fld-group_ctx.isabelian"></a>`isAbelian` | `bool` |  |
| <a name="fld-group_ctx.identity"></a>`identity` | `'g` |  |
| <a name="fld-group_ctx.isidentity"></a>`isIdentity` | `'g -> bool` |  |
| <a name="fld-group_ctx.equal"></a>`equal` | `'g * 'g -> bool` |  |
| <a name="fld-group_ctx.compare"></a>`compare` | `'g * 'g -> order` |  |
| <a name="fld-group_ctx.tostring"></a>`toString` | `'g -> string` |  |
| <a name="fld-group_ctx.mul"></a>`mul` | `'g * 'g -> 'g` |  |
| <a name="fld-group_ctx.inv"></a>`inv` | `'g -> 'g` |  |
| <a name="fld-group_ctx.pow"></a>`pow` | `'g * IntInf.int -> 'g` |  |
| <a name="fld-group_ctx.orderopt"></a>`orderOpt` | `IntInf.int option` |  |
| <a name="fld-group_ctx.randomopt"></a>`randomOpt` | `(Random.gen -> 'g * Random.gen) option` |  |

### <a name="type-module_ctx"></a>`module_ctx`

```sml
type ('r, 'm) module_ctx = {
  name : string,
  ring : 'r ring_ctx,
  zero : 'm,
  isZero : 'm -> bool,
  equal : 'm * 'm -> bool,
  compare : 'm * 'm -> order,
  toString : 'm -> string,
  add : 'm * 'm -> 'm,
  sub : 'm * 'm -> 'm,
  neg : 'm -> 'm,
  scale : 'r * 'm -> 'm,
  isFree : bool,
  rankOpt : int option
}
```

Runtime dictionary for a left/right `R`\-module (Magma row-module default: scalar action `scale (r, m)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-module_ctx.name"></a>`name` | `string` |  |
| <a name="fld-module_ctx.ring"></a>`ring` | `'r ring_ctx` |  |
| <a name="fld-module_ctx.zero"></a>`zero` | `'m` |  |
| <a name="fld-module_ctx.iszero"></a>`isZero` | `'m -> bool` |  |
| <a name="fld-module_ctx.equal"></a>`equal` | `'m * 'm -> bool` |  |
| <a name="fld-module_ctx.compare"></a>`compare` | `'m * 'm -> order` |  |
| <a name="fld-module_ctx.tostring"></a>`toString` | `'m -> string` |  |
| <a name="fld-module_ctx.add"></a>`add` | `'m * 'm -> 'm` |  |
| <a name="fld-module_ctx.sub"></a>`sub` | `'m * 'm -> 'm` |  |
| <a name="fld-module_ctx.neg"></a>`neg` | `'m -> 'm` |  |
| <a name="fld-module_ctx.scale"></a>`scale` | `'r * 'm -> 'm` |  |
| <a name="fld-module_ctx.isfree"></a>`isFree` | `bool` |  |
| <a name="fld-module_ctx.rankopt"></a>`rankOpt` | `int option` |  |

### <a name="type-algebra_ctx"></a>`algebra_ctx`

```sml
type ('r, 'a) algebra_ctx = {
  moduleCtx : ('r, 'a) module_ctx,
  oneOpt : 'a option,
  mul : 'a * 'a -> 'a,
  isAssociative : bool,
  isCommutative : bool,
  dimOpt : int option
}
```

Runtime dictionary for an `R`\-algebra (not necessarily associative, commutative, or unital).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-algebra_ctx.modulectx"></a>`moduleCtx` | `('r, 'a) module_ctx` |  |
| <a name="fld-algebra_ctx.oneopt"></a>`oneOpt` | `'a option` |  |
| <a name="fld-algebra_ctx.mul"></a>`mul` | `'a * 'a -> 'a` |  |
| <a name="fld-algebra_ctx.isassociative"></a>`isAssociative` | `bool` |  |
| <a name="fld-algebra_ctx.iscommutative"></a>`isCommutative` | `bool` |  |
| <a name="fld-algebra_ctx.dimopt"></a>`dimOpt` | `int option` |  |

## Built-in canonical contexts

### <a name="val-inteuclideanctx"></a>`intEuclideanCtx`

```sml
val intEuclideanCtx : IntInf.int euclidean_ctx
```

Runtime Euclidean context for `Z = IntInf.int`.

### <a name="val-intringctx"></a>`intRingCtx`

```sml
val intRingCtx : IntInf.int ring_ctx
```

Runtime ring context for `Z = IntInf.int`.

### <a name="val-ratfieldctx"></a>`ratFieldCtx`

```sml
val ratFieldCtx : Rational.t field_ctx
```

Runtime field context for `Q = Rational.t`.

### <a name="val-ratorderedfieldctx"></a>`ratOrderedFieldCtx`

```sml
val ratOrderedFieldCtx : Rational.t ordered_field_ctx
```

Runtime ordered-field context for `Q = Rational.t`.

### <a name="val-gf2finitefieldctx"></a>`gf2FiniteFieldCtx`

```sml
val gf2FiniteFieldCtx : bool finite_field_ctx
```

Runtime finite-field context for `F_2 = bool`.

### <a name="val-defaultcaps"></a>`defaultCaps`

```sml
val defaultCaps : 'a ring_ctx -> 'a ring_caps
```

`defaultCaps ctx` builds conservative capability probes directly from [`ring_ctx`](#type-ring_ctx).

### <a name="val-fieldcaps"></a>`fieldCaps`

```sml
val fieldCaps : 'a field_ctx -> 'a ring_caps
```

`fieldCaps ctx` builds capability probes for exact field `ctx`.

### <a name="val-finitefieldcaps"></a>`finiteFieldCaps`

```sml
val finiteFieldCaps : 'a finite_field_ctx -> 'a ring_caps
```

`finiteFieldCaps ctx` builds capability probes (including uniform `randomOpt`) for finite field `ctx`.

## Generic operations over any context

### <a name="val-pow"></a>`pow`

```sml
val pow : 'a ring_ctx -> 'a * IntInf.int -> 'a
```

`pow ctx (a, n)` computes `a^n` in `ctx` by binary exponentiation (`n < 0` uses `invOpt`).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DivByZero` if `n < 0` and `a` is not a unit.

### <a name="val-sum"></a>`sum`

```sml
val sum : 'a ring_ctx -> 'a list -> 'a
```

`sum ctx xs` sums the elements of `xs` in `ctx`, returning `#zero ctx` for `[]`.

### <a name="val-prod"></a>`prod`

```sml
val prod : 'a ring_ctx -> 'a list -> 'a
```

`prod ctx xs` multiplies the elements of `xs` in `ctx`, returning `#one ctx` for `[]`.

### <a name="val-lcm"></a>`lcm`

```sml
val lcm : 'a euclidean_ctx -> 'a * 'a -> 'a
```

`lcm ctx (a, b)` computes the canonical least common multiple in `ctx`.

### <a name="val-euclideantodomain"></a>`euclideanToDomain`

```sml
val euclideanToDomain : 'a euclidean_ctx -> 'a integral_domain_ctx
```

`euclideanToDomain ctx` views any [`euclidean_ctx`](#type-euclidean_ctx) as an [`integral_domain_ctx`](#type-integral_domain_ctx).

### <a name="val-fieldtoeuclidean"></a>`fieldToEuclidean`

```sml
val fieldToEuclidean : 'a field_ctx -> 'a euclidean_ctx
```

`fieldToEuclidean ctx` views any [`field_ctx`](#type-field_ctx) as a [`euclidean_ctx`](#type-euclidean_ctx).

### <a name="val-ringtoalgebra"></a>`ringToAlgebra`

```sml
val ringToAlgebra : 'a ring_ctx -> ('a, 'a) algebra_ctx
```

`ringToAlgebra ctx` views commutative ring `ctx` as an algebra over itself.

### <a name="val-polyquotientring"></a>`polyQuotientRing`

```sml
val polyQuotientRing : 'a field_ctx -> 'a vector * string -> 'a vector ring_ctx
```

`polyQuotientRing ctx (modulus, varName)` builds a ring context for `K[x]/(modulus)` when `K` is a field.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `modulus` is constant or empty.

---

<sub>Generated by runedoc from lib/math/algebra/ring\_ctx\_sig.sml; do not edit.</sub>

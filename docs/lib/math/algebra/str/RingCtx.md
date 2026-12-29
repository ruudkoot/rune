# structure RingCtx

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **RingCtx**

|  |  |
| --- | --- |
| Signature | [`RING_CTX`](../sig/RING_CTX.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/math/algebra/ring\_ctx.sml](../../../../../lib/math/algebra/ring_ctx.sml) |

## Synopsis

```sml
structure RingCtx :> RING_CTX
```

## Members

What each means is on [`RING_CTX`](../sig/RING_CTX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`algebra_ctx`](../sig/RING_CTX.md#type-algebra_ctx) | `{dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : ('a, 'b) module_ctx, mul : 'b * 'b -> 'b, oneOpt : 'b option}` |
| type | [`dedekind_ctx`](../sig/RING_CTX.md#type-dedekind_ctx) | `{domain : 'a integral_domain_ctx, idealAdd : 'b * 'b -> 'b, idealFactor : 'b -> ('b * int) list, idealFromGens : 'a list -> 'b, idealMul : 'b * 'b -> 'b, isPrincipal : 'b -> 'a option}` |
| type | [`euclidean_ctx`](../sig/RING_CTX.md#type-euclidean_ctx) | `{divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : 'a ring_ctx, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}}` |
| type | [`field_ctx`](../sig/RING_CTX.md#type-field_ctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : 'a ring_ctx}` |
| type | [`finite_field_ctx`](../sig/RING_CTX.md#type-finite_field_ctx) | `{degree : int, field : 'a field_ctx, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int}` |
| type | [`group_ctx`](../sig/RING_CTX.md#type-group_ctx) | `{compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string}` |
| type | [`integral_domain_ctx`](../sig/RING_CTX.md#type-integral_domain_ctx) | `{exactDiv : 'a * 'a -> 'a option, ring : 'a ring_ctx, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}}` |
| type | [`module_ctx`](../sig/RING_CTX.md#type-module_ctx) | `{add : 'b * 'b -> 'b, compare : 'b * 'b -> order, equal : 'b * 'b -> bool, isFree : bool, isZero : 'b -> bool, name : string, neg : 'b -> 'b, rankOpt : int option, ring : 'a ring_ctx, scale : 'a * 'b -> 'b, sub : 'b * 'b -> 'b, toString : 'b -> string, zero : 'b}` |
| type | [`ordered_field_ctx`](../sig/RING_CTX.md#type-ordered_field_ctx) | `{abs : 'a -> 'a, field : 'a field_ctx, sign : 'a -> int}` |
| type | [`pid_ctx`](../sig/RING_CTX.md#type-pid_ctx) | `{gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ufd : 'a ufd_ctx}` |
| type | [`ring_caps`](../sig/RING_CTX.md#type-ring_caps) | `{exactDivOpt : ('a * 'a -> 'a option) option, factorOpt : ('a -> {factors : ('a * int) list, unitPart : 'a}) option, gcdOpt : ('a * 'a -> 'a) option, isField : bool, isFinite : bool, isIntegralDomain : bool, isUfd : bool, orderOpt : IntInf.int option, randomOpt : (Random.gen -> 'a * Random.gen) option}` |
| type | [`ring_ctx`](../sig/RING_CTX.md#type-ring_ctx) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}` |
| type | [`ufd_ctx`](../sig/RING_CTX.md#type-ufd_ctx) | `{domain : 'a integral_domain_ctx, factor : 'a -> {factors : ('a * int) list, unitPart : 'a}, gcd : 'a * 'a -> 'a, lcm : 'a * 'a -> 'a}` |
| type | [`valued_field_ctx`](../sig/RING_CTX.md#type-valued_field_ctx) | `{field : 'a field_ctx, precision : 'a -> int option, valuation : 'a -> int option}` |
| val | [`defaultCaps`](../sig/RING_CTX.md#val-defaultcaps) | `'a ring_ctx -> 'a ring_caps` |
| val | [`euclideanToDomain`](../sig/RING_CTX.md#val-euclideantodomain) | `'a euclidean_ctx -> 'a integral_domain_ctx` |
| val | [`fieldCaps`](../sig/RING_CTX.md#val-fieldcaps) | `'a field_ctx -> 'a ring_caps` |
| val | [`fieldToEuclidean`](../sig/RING_CTX.md#val-fieldtoeuclidean) | `'a field_ctx -> 'a euclidean_ctx` |
| val | [`finiteFieldCaps`](../sig/RING_CTX.md#val-finitefieldcaps) | `'a finite_field_ctx -> 'a ring_caps` |
| val | [`gf2FiniteFieldCtx`](../sig/RING_CTX.md#val-gf2finitefieldctx) | `bool finite_field_ctx` |
| val | [`intEuclideanCtx`](../sig/RING_CTX.md#val-inteuclideanctx) | `IntInf.int euclidean_ctx` |
| val | [`intRingCtx`](../sig/RING_CTX.md#val-intringctx) | `IntInf.int ring_ctx` |
| val | [`lcm`](../sig/RING_CTX.md#val-lcm) | `'a euclidean_ctx -> 'a * 'a -> 'a` |
| val | [`polyQuotientRing`](../sig/RING_CTX.md#val-polyquotientring) | `'a field_ctx -> 'a vector * string -> 'a vector ring_ctx` |
| val | [`pow`](../sig/RING_CTX.md#val-pow) | `'a ring_ctx -> 'a * IntInf.int -> 'a` |
| val | [`prod`](../sig/RING_CTX.md#val-prod) | `'a ring_ctx -> 'a list -> 'a` |
| val | [`ratFieldCtx`](../sig/RING_CTX.md#val-ratfieldctx) | `Rational.t field_ctx` |
| val | [`ratOrderedFieldCtx`](../sig/RING_CTX.md#val-ratorderedfieldctx) | `Rational.t ordered_field_ctx` |
| val | [`ringToAlgebra`](../sig/RING_CTX.md#val-ringtoalgebra) | `'a ring_ctx -> ('a, 'a) algebra_ctx` |
| val | [`sum`](../sig/RING_CTX.md#val-sum) | `'a ring_ctx -> 'a list -> 'a` |

---

<sub>Generated by runedoc from lib/math/algebra/ring\_ctx.sml; do not edit.</sub>

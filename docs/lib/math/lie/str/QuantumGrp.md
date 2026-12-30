# structure QuantumGrp

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **QuantumGrp**

|  |  |
| --- | --- |
| Signature | [`QUANTUM_GRP`](../sig/QUANTUM_GRP.md) |
| Status | required |
| Members | 49 |
| Tests | not listed |
| Source | [lib/math/lie/quantum\_grp.sml](../../../../../lib/math/lie/quantum_grp.sml) |

## Synopsis

```sml
structure QuantumGrp :> QUANTUM_GRP where type root_datum = RootDatum.t
```

Quantized universal enveloping algebras `U_q(g)` (`H112`) over `Q(q)` using
de Graaf's and Lusztig's algorithms: exact `Q(q)` quantum integers/binomials,
suffix-induced Levendorskii-Soibelman PBW multiplication via Kashiwara-Lusztig
skew-derivations `r_q`/`r'_q`, Lusztig braid group automorphisms `T_i` and
`T_i^-1`, bar involution, Lusztig canonical bases of `U_q^-(g)`, exact
finite-dimensional irreducible type-1 highest-weight representations `V_q(lambda)`
over `Q(q)`, Kashiwara crystal basis graphs `B(lambda)` at `q = 0`, and
factorized universal quantum `R`\-matrices with Yang-Baxter verification.

100% pure SML '97 with zero `ref` caches.

## Members

What each means is on [`QUANTUM_GRP`](../sig/QUANTUM_GRP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/QUANTUM_GRP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`canonical_elt`](../sig/QUANTUM_GRP.md#type-canonical_elt) | `{element : elt, monomial : pbw_gen list, weight : IntInf.int vector}` |
| type | [`crystal_graph`](../sig/QUANTUM_GRP.md#type-crystal_graph) | `{highestWeight : IntInf.int vector, nodes : crystal_node vector}` |
| type | [`crystal_node`](../sig/QUANTUM_GRP.md#type-crystal_node) | `{eEdges : (int * int) list, fEdges : (int * int) list, id : int, pbwLabel : pbw_gen list, weight : IntInf.int vector}` |
| type | [`elt`](../sig/QUANTUM_GRP.md#type-elt) | *a type of its own* |
| type | [`laurent_poly`](../sig/QUANTUM_GRP.md#type-laurent_poly) | `(int * IntInf.int) list` |
| type | [`pbw_gen`](../sig/QUANTUM_GRP.md#type-pbw_gen) | `{isPositive : bool, power : int, rootIdx : int}` |
| type | [`pbw_mono`](../sig/QUANTUM_GRP.md#type-pbw_mono) | `{ePart : pbw_gen list, fPart : pbw_gen list, kPart : toral_part}` |
| type | [`q_rep`](../sig/QUANTUM_GRP.md#type-q_rep) | `{dim : int, eMatrices : q_scalar vector vector vector, fMatrices : q_scalar vector vector vector, highestWeight : IntInf.int vector, kMatrices : q_scalar vector vector vector, weights : IntInf.int vector vector}` |
| type | [`q_scalar`](../sig/QUANTUM_GRP.md#type-q_scalar) | `Rational.t RatFunc.rfrac` |
| type | [`root_datum`](../sig/QUANTUM_GRP.md#type-root_datum) | `RootDatum.t` |
| type | [`t`](../sig/QUANTUM_GRP.md#type-t) | *a type of its own* |
| type | [`toral_part`](../sig/QUANTUM_GRP.md#type-toral_part) | `{binomials : (int * int * int) list, kExps : IntInf.int vector}` |
| val | [`add`](../sig/QUANTUM_GRP.md#val-add) | `t * elt * elt -> elt` |
| val | [`barInvolution`](../sig/QUANTUM_GRP.md#val-barinvolution) | `budget -> t * elt -> elt` |
| val | [`braidAuto`](../sig/QUANTUM_GRP.md#val-braidauto) | `budget -> t * int * elt -> elt` |
| val | [`braidAutoInv`](../sig/QUANTUM_GRP.md#val-braidautoinv) | `budget -> t * int * elt -> elt` |
| val | [`canonicalElements`](../sig/QUANTUM_GRP.md#val-canonicalelements) | `budget -> t * IntInf.int vector -> (canonical_elt list, canonical_elt list) MathError.decision` |
| val | [`checkYangBaxter`](../sig/QUANTUM_GRP.md#val-checkyangbaxter) | `budget -> t * q_rep * q_rep * q_rep -> bool` |
| val | [`crystalBasis`](../sig/QUANTUM_GRP.md#val-crystalbasis) | `budget -> t * IntInf.int vector -> (crystal_graph, int) MathError.decision` |
| val | [`dividedE`](../sig/QUANTUM_GRP.md#val-dividede) | `t * int * int -> elt` |
| val | [`dividedF`](../sig/QUANTUM_GRP.md#val-dividedf) | `t * int * int -> elt` |
| val | [`equal`](../sig/QUANTUM_GRP.md#val-equal) | `t * elt * elt -> bool` |
| val | [`fromName`](../sig/QUANTUM_GRP.md#val-fromname) | `budget -> string -> t` |
| val | [`fromScalar`](../sig/QUANTUM_GRP.md#val-fromscalar) | `t * q_scalar -> elt` |
| val | [`genE`](../sig/QUANTUM_GRP.md#val-gene) | `t * int -> elt` |
| val | [`genF`](../sig/QUANTUM_GRP.md#val-genf) | `t * int -> elt` |
| val | [`genK`](../sig/QUANTUM_GRP.md#val-genk) | `t * int -> elt` |
| val | [`genKInv`](../sig/QUANTUM_GRP.md#val-genkinv) | `t * int -> elt` |
| val | [`highestWeightRep`](../sig/QUANTUM_GRP.md#val-highestweightrep) | `budget -> t * IntInf.int vector -> (q_rep, int) MathError.decision` |
| val | [`isBarInvariant`](../sig/QUANTUM_GRP.md#val-isbarinvariant) | `budget -> t * elt -> bool` |
| val | [`make`](../sig/QUANTUM_GRP.md#val-make) | `budget -> RootDatum.t * int vector option -> t` |
| val | [`mul`](../sig/QUANTUM_GRP.md#val-mul) | `budget -> t * elt * elt -> elt` |
| val | [`neg`](../sig/QUANTUM_GRP.md#val-neg) | `t * elt -> elt` |
| val | [`one`](../sig/QUANTUM_GRP.md#val-one) | `t -> elt` |
| val | [`qBinomial`](../sig/QUANTUM_GRP.md#val-qbinomial) | `int * int * int -> q_scalar` |
| val | [`qFactorial`](../sig/QUANTUM_GRP.md#val-qfactorial) | `int * int -> q_scalar` |
| val | [`qFieldCtx`](../sig/QUANTUM_GRP.md#val-qfieldctx) | `{divF : q_scalar * q_scalar -> q_scalar, fromRational : Rational.t -> q_scalar, inv : q_scalar -> q_scalar, ring : {add : q_scalar * q_scalar -> q_scalar, characteristic : IntInf.int, compare : q_scalar * q_scalar -> order, equal : q_scalar * q_scalar -> bool, fromInt : IntInf.int -> q_scalar, invOpt : q_scalar -> q_scalar option, isCommutative : bool, isZero : q_scalar -> bool, mul : q_scalar * q_scalar -> q_scalar, name : string, neg : q_scalar -> q_scalar, one : q_scalar, sub : q_scalar * q_scalar -> q_scalar, toString : q_scalar -> string, zero : q_scalar}}` |
| val | [`qInteger`](../sig/QUANTUM_GRP.md#val-qinteger) | `int * int -> q_scalar` |
| val | [`qVar`](../sig/QUANTUM_GRP.md#val-qvar) | `q_scalar` |
| val | [`rMatrix`](../sig/QUANTUM_GRP.md#val-rmatrix) | `budget -> t * q_rep * q_rep -> (q_scalar vector vector, int) MathError.decision` |
| val | [`rank`](../sig/QUANTUM_GRP.md#val-rank) | `t -> int` |
| val | [`rootDatum`](../sig/QUANTUM_GRP.md#val-rootdatum) | `t -> RootDatum.t` |
| val | [`scale`](../sig/QUANTUM_GRP.md#val-scale) | `t * q_scalar * elt -> elt` |
| val | [`sub`](../sig/QUANTUM_GRP.md#val-sub) | `t * elt * elt -> elt` |
| val | [`toString`](../sig/QUANTUM_GRP.md#val-tostring) | `t * elt -> string` |
| val | [`toTerms`](../sig/QUANTUM_GRP.md#val-toterms) | `elt -> (q_scalar * pbw_mono) list` |
| val | [`w0Word`](../sig/QUANTUM_GRP.md#val-w0word) | `t -> int vector` |
| val | [`zero`](../sig/QUANTUM_GRP.md#val-zero) | `t -> elt` |

---

<sub>Generated by runedoc from lib/math/lie/quantum\_grp.sml; do not edit.</sub>

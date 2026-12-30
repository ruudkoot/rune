# signature QUANTUM_GRP

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **QUANTUM_GRP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/quantum\_grp\_sig.sml](../../../../../lib/math/lie/quantum_grp_sig.sml) |

## Synopsis

```sml
signature QUANTUM_GRP
structure QuantumGrp :> QUANTUM_GRP where type root_datum = RootDatum.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuantumGrp`](../str/QuantumGrp.md) | Quantized universal enveloping algebras `U_q(g)` (`H112`) over `Q(q)` using de Graaf's and Lusztig's algorithms: exact `Q(q)` quantum integers/binomials, suffix-induced Levendorskii-Soibelman PBW multiplication via Kashiwara-Lusztig skew-derivations `r_q`/`r'_q`, Lusztig braid group automorphisms `T_i` and `T_i^-1`, bar involution, Lusztig canonical bases of `U_q^-(g)`, exact finite-dimensional irreducible type-1 highest-weight representations `V_q(lambda)` over `Q(q)`, Kashiwara crystal basis graphs `B(lambda)` at `q = 0`, and factorized universal quantum `R`\-matrices with Yang-Baxter verification. | [lib/math/lie/quantum\_grp.sml](../../../../../lib/math/lie/quantum_grp.sml) |

Quantized universal enveloping algebras `U_q(g)` (`H112`) over `Q(q)` using
de Graaf's algorithms: Lusztig PBW bases, Lusztig canonical bases, bar
involution, Lusztig braid automorphisms `T_i`, crystals, and `R`\-matrices.

Represents coefficients exactly in `Rational.t RatFunc.rfrac` (`Q(q)`) and
enforces `#maxPbwDegree` and `#maxWeightDim` from [`LIE_BUDGET.t`](../sig/LIE_BUDGET.md#type-t).

**Equivalents** Magma V2.30 `H112` (`Quantum Groups`), `QuantizedUEA`,
`BarMap`, `BraidGroupAction`, `CanonicalElements`,
`HighestWeightRepresentation`, `CrystalGraph`, `RMatrix`; GAP 4.12.1
`QuaGroup`.

## Contents

[Types](#types) &middot;
[Construction and quantum scalar arithmetic](#construction-and-quantum-scalar-arithmetic) &middot;
[PBW elements and Lusztig multiplication](#pbw-elements-and-lusztig-multiplication) &middot;
[Bar involution, braid automorphisms, canonical bases, crystals, and R-matrices](#bar-involution-braid-automorphisms-canonical-bases-crystals-and-r-matrices)

## Interface

<pre>
signature QUANTUM_GRP =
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
  type <a href="#type-q_scalar">q_scalar</a> = Rational.t RatFunc.rfrac
  type <a href="#type-laurent_poly">laurent_poly</a> = (int * IntInf.int) list
  type <a href="#type-pbw_gen">pbw_gen</a> = {
    <a href="#fld-pbw_gen.rootidx">rootIdx</a> : int,
    <a href="#fld-pbw_gen.power">power</a> : int,
    <a href="#fld-pbw_gen.ispositive">isPositive</a> : bool
  }
  type <a href="#type-toral_part">toral_part</a> = {
    <a href="#fld-toral_part.kexps">kExps</a> : IntInf.int vector,
    <a href="#fld-toral_part.binomials">binomials</a> : (int * int * int) list
  }
  type <a href="#type-pbw_mono">pbw_mono</a> = {
    <a href="#fld-pbw_mono.fpart">fPart</a> : pbw_gen list,
    <a href="#fld-pbw_mono.kpart">kPart</a> : toral_part,
    <a href="#fld-pbw_mono.epart">ePart</a> : pbw_gen list
  }
  type <a href="#type-t">t</a>
  type <a href="#type-elt">elt</a>
  type <a href="#type-canonical_elt">canonical_elt</a> = {
    <a href="#fld-canonical_elt.monomial">monomial</a> : pbw_gen list,
    <a href="#fld-canonical_elt.element">element</a> : elt,
    <a href="#fld-canonical_elt.weight">weight</a> : IntInf.int vector
  }
  type <a href="#type-q_rep">q_rep</a> = {
    <a href="#fld-q_rep.highestweight">highestWeight</a> : IntInf.int vector,
    <a href="#fld-q_rep.dim">dim</a> : int,
    <a href="#fld-q_rep.weights">weights</a> : IntInf.int vector vector,
    <a href="#fld-q_rep.ematrices">eMatrices</a> : q_scalar MatCtx.mat vector,
    <a href="#fld-q_rep.fmatrices">fMatrices</a> : q_scalar MatCtx.mat vector,
    <a href="#fld-q_rep.kmatrices">kMatrices</a> : q_scalar MatCtx.mat vector
  }
  type <a href="#type-crystal_node">crystal_node</a> = {
    <a href="#fld-crystal_node.id">id</a> : int,
    <a href="#fld-crystal_node.weight">weight</a> : IntInf.int vector,
    <a href="#fld-crystal_node.pbwlabel">pbwLabel</a> : pbw_gen list,
    <a href="#fld-crystal_node.eedges">eEdges</a> : (int * int) list,
    <a href="#fld-crystal_node.fedges">fEdges</a> : (int * int) list
  }
  type <a href="#type-crystal_graph">crystal_graph</a> = {
    <a href="#fld-crystal_graph.highestweight">highestWeight</a> : IntInf.int vector,
    <a href="#fld-crystal_graph.nodes">nodes</a> : crystal_node vector
  }
  val <a href="#val-make">make</a> : budget -&gt; root_datum * int vector option -&gt; t
  val <a href="#val-fromname">fromName</a> : budget -&gt; string -&gt; t
  val <a href="#val-rootdatum">rootDatum</a> : t -&gt; root_datum
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-w0word">w0Word</a> : t -&gt; int vector
  val <a href="#val-qfieldctx">qFieldCtx</a> : q_scalar RingCtx.field_ctx
  val <a href="#val-qvar">qVar</a> : q_scalar
  val <a href="#val-qinteger">qInteger</a> : int * int -&gt; q_scalar
  val <a href="#val-qfactorial">qFactorial</a> : int * int -&gt; q_scalar
  val <a href="#val-qbinomial">qBinomial</a> : int * int * int -&gt; q_scalar
  val <a href="#val-zero">zero</a> : t -&gt; elt
  val <a href="#val-one">one</a> : t -&gt; elt
  val <a href="#val-fromscalar">fromScalar</a> : t * q_scalar -&gt; elt
  val <a href="#val-gene">genE</a> : t * int -&gt; elt
  val <a href="#val-genf">genF</a> : t * int -&gt; elt
  val <a href="#val-genk">genK</a> : t * int -&gt; elt
  val <a href="#val-genkinv">genKInv</a> : t * int -&gt; elt
  val <a href="#val-dividedf">dividedF</a> : t * int * int -&gt; elt
  val <a href="#val-dividede">dividedE</a> : t * int * int -&gt; elt
  val <a href="#val-toterms">toTerms</a> : elt -&gt; (q_scalar * pbw_mono) list
  val <a href="#val-equal">equal</a> : t * elt * elt -&gt; bool
  val <a href="#val-add">add</a> : t * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : t * elt * elt -&gt; elt
  val <a href="#val-neg">neg</a> : t * elt -&gt; elt
  val <a href="#val-scale">scale</a> : t * q_scalar * elt -&gt; elt
  val <a href="#val-mul">mul</a> : budget -&gt; t * elt * elt -&gt; elt
  val <a href="#val-tostring">toString</a> : t * elt -&gt; string
  val <a href="#val-barinvolution">barInvolution</a> : budget -&gt; t * elt -&gt; elt
  val <a href="#val-isbarinvariant">isBarInvariant</a> : budget -&gt; t * elt -&gt; bool
  val <a href="#val-braidauto">braidAuto</a> : budget -&gt; t * int * elt -&gt; elt
  val <a href="#val-braidautoinv">braidAutoInv</a> : budget -&gt; t * int * elt -&gt; elt
  val <a href="#val-canonicalelements">canonicalElements</a> :
      budget -&gt; t * IntInf.int vector -&gt; (canonical_elt list, canonical_elt list) MathError.decision
  val <a href="#val-highestweightrep">highestWeightRep</a> : budget -&gt; t * IntInf.int vector -&gt; (q_rep, int) MathError.decision
  val <a href="#val-crystalbasis">crystalBasis</a> : budget -&gt; t * IntInf.int vector -&gt; (crystal_graph, int) MathError.decision
  val <a href="#val-rmatrix">rMatrix</a> : budget -&gt; t * q_rep * q_rep -&gt; (q_scalar MatCtx.mat, int) MathError.decision
  val <a href="#val-checkyangbaxter">checkYangBaxter</a> : budget -&gt; t * q_rep * q_rep * q_rep -&gt; bool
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

### <a name="type-q_scalar"></a>`q_scalar`

```sml
type q_scalar = Rational.t RatFunc.rfrac
```

Exact quantum scalar in the rational function field `Q(q)`.

### <a name="type-laurent_poly"></a>`laurent_poly`

```sml
type laurent_poly = (int * IntInf.int) list
```

Sparse Laurent polynomial in `Z[q, q^-1]` as strictly ascending `(exponent, nonzeroCoeff)` pairs.

### <a name="type-pbw_gen"></a>`pbw_gen`

```sml
type pbw_gen = {
  rootIdx : int,
  power : int,
  isPositive : bool
}
```

Single divided-power Lusztig root generator `F_alpha^(power)` or `E_alpha^(power)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pbw_gen.rootidx"></a>`rootIdx` | `int` | 0-based positive root index ordered by the reduced expression of `w_0`. |
| <a name="fld-pbw_gen.power"></a>`power` | `int` | Positive divided-power exponent `>= 1`. |
| <a name="fld-pbw_gen.ispositive"></a>`isPositive` | `bool` | `false` for `F_alpha^(k)`, `true` for `E_alpha^(k)`. |

### <a name="type-toral_part"></a>`toral_part`

```sml
type toral_part = {
  kExps : IntInf.int vector,
  binomials : (int * int * int) list
}
```

Toral Cartan part `prod K_i^{kExps[i]} * prod [K_i; c]_n` of a Lusztig PBW monomial.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toral_part.kexps"></a>`kExps` | `IntInf.int vector` |  |
| <a name="fld-toral_part.binomials"></a>`binomials` | `(int * int * int) list` |  |

### <a name="type-pbw_mono"></a>`pbw_mono`

```sml
type pbw_mono = {
  fPart : pbw_gen list,
  kPart : toral_part,
  ePart : pbw_gen list
}
```

Lusztig PBW monomial `F_part * K_part * E_part` in `U_q(g)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pbw_mono.fpart"></a>`fPart` | `pbw_gen list` |  |
| <a name="fld-pbw_mono.kpart"></a>`kPart` | `toral_part` |  |
| <a name="fld-pbw_mono.epart"></a>`ePart` | `pbw_gen list` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Quantized universal enveloping algebra `U_q(g)` over `Q(q)` with fixed reduced expression of `w_0`.

### <a name="type-elt"></a>`elt`

```sml
type elt
```

Canonical sparse `Q(q)`\-linear combination of Lusztig PBW monomials in `U_q(g)`.

### <a name="type-canonical_elt"></a>`canonical_elt`

```sml
type canonical_elt = {
  monomial : pbw_gen list,
  element : elt,
  weight : IntInf.int vector
}
```

Element of Lusztig's canonical basis of `U_q^-(g)` indexed by its leading PBW monomial and weight.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-canonical_elt.monomial"></a>`monomial` | `pbw_gen list` |  |
| <a name="fld-canonical_elt.element"></a>`element` | `elt` |  |
| <a name="fld-canonical_elt.weight"></a>`weight` | `IntInf.int vector` |  |

### <a name="type-q_rep"></a>`q_rep`

```sml
type q_rep = {
  highestWeight : IntInf.int vector,
  dim : int,
  weights : IntInf.int vector vector,
  eMatrices : q_scalar MatCtx.mat vector,
  fMatrices : q_scalar MatCtx.mat vector,
  kMatrices : q_scalar MatCtx.mat vector
}
```

Finite-dimensional irreducible type-1 `U_q(g)`\-representation `V_q(highestWeight)` over `Q(q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-q_rep.highestweight"></a>`highestWeight` | `IntInf.int vector` |  |
| <a name="fld-q_rep.dim"></a>`dim` | `int` |  |
| <a name="fld-q_rep.weights"></a>`weights` | `IntInf.int vector vector` |  |
| <a name="fld-q_rep.ematrices"></a>`eMatrices` | `q_scalar MatCtx.mat vector` |  |
| <a name="fld-q_rep.fmatrices"></a>`fMatrices` | `q_scalar MatCtx.mat vector` |  |
| <a name="fld-q_rep.kmatrices"></a>`kMatrices` | `q_scalar MatCtx.mat vector` |  |

### <a name="type-crystal_node"></a>`crystal_node`

```sml
type crystal_node = {
  id : int,
  weight : IntInf.int vector,
  pbwLabel : pbw_gen list,
  eEdges : (int * int) list,
  fEdges : (int * int) list
}
```

Vertex of a Kashiwara crystal basis graph `B(lambda)` extracted from Lusztig's canonical basis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crystal_node.id"></a>`id` | `int` |  |
| <a name="fld-crystal_node.weight"></a>`weight` | `IntInf.int vector` |  |
| <a name="fld-crystal_node.pbwlabel"></a>`pbwLabel` | `pbw_gen list` |  |
| <a name="fld-crystal_node.eedges"></a>`eEdges` | `(int * int) list` |  |
| <a name="fld-crystal_node.fedges"></a>`fEdges` | `(int * int) list` |  |

### <a name="type-crystal_graph"></a>`crystal_graph`

```sml
type crystal_graph = {
  highestWeight : IntInf.int vector,
  nodes : crystal_node vector
}
```

Complete Kashiwara crystal basis graph `B(highestWeight)` with raising/lowering arrows `e_i`, `f_i`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crystal_graph.highestweight"></a>`highestWeight` | `IntInf.int vector` |  |
| <a name="fld-crystal_graph.nodes"></a>`nodes` | `crystal_node vector` |  |

## Construction and quantum scalar arithmetic

### <a name="val-make"></a>`make`

```sml
val make : budget -> root_datum * int vector option -> t
```

`make bdg (rd, w0Opt)` constructs `U_q(g)` for semisimple `rd` with optional reduced expression `w0Opt` of `w_0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `rd` is not semisimple or `w0Opt` is not reduced for `w_0`.

**Equivalents** Magma V2.30 `QuantizedUEA`.

### <a name="val-fromname"></a>`fromName`

```sml
val fromName : budget -> string -> t
```

`fromName bdg name` constructs `U_q(g)` for finite semisimple Cartan name `name`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-rootdatum"></a>`rootDatum`

```sml
val rootDatum : t -> root_datum
```

`rootDatum uq` returns the underlying [`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t) of `uq`.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank uq` returns the semisimple rank of `uq`.

### <a name="val-w0word"></a>`w0Word`

```sml
val w0Word : t -> int vector
```

`w0Word uq` returns the fixed 1-based reduced expression of `w_0` defining the Lusztig PBW basis.

### <a name="val-qfieldctx"></a>`qFieldCtx`

```sml
val qFieldCtx : q_scalar RingCtx.field_ctx
```

Exact runtime field context for `Q(q)` (`Rational.t RatFunc.rfrac`).

### <a name="val-qvar"></a>`qVar`

```sml
val qVar : q_scalar
```

Quantum indeterminate `q` in `Q(q)`.

### <a name="val-qinteger"></a>`qInteger`

```sml
val qInteger : int * int -> q_scalar
```

`qInteger (n, d)` evaluates `[n]_{q^d} = (q^{d*n} - q^{-d*n}) / (q^d - q^{-d})` in `Q(q)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d <= 0`.

### <a name="val-qfactorial"></a>`qFactorial`

```sml
val qFactorial : int * int -> q_scalar
```

`qFactorial (n, d)` evaluates `[n]!_{q^d}` for `n >= 0`, `d > 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or `d <= 0`.

### <a name="val-qbinomial"></a>`qBinomial`

```sml
val qBinomial : int * int * int -> q_scalar
```

`qBinomial (n, k, d)` evaluates Gaussian binomial `[n choose k]_{q^d}` for `d > 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d <= 0`.

## PBW elements and Lusztig multiplication

### <a name="val-zero"></a>`zero`

```sml
val zero : t -> elt
```

`zero uq` returns `0` in `uq`.

### <a name="val-one"></a>`one`

```sml
val one : t -> elt
```

`one uq` returns `1` in `uq`.

### <a name="val-fromscalar"></a>`fromScalar`

```sml
val fromScalar : t * q_scalar -> elt
```

`fromScalar (uq, c)` embeds scalar `c in Q(q)` into `uq`.

### <a name="val-gene"></a>`genE`

```sml
val genE : t * int -> elt
```

`genE (uq, i)` returns simple Chevalley generator `E_i` (`1 <= i <= rank uq`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

### <a name="val-genf"></a>`genF`

```sml
val genF : t * int -> elt
```

`genF (uq, i)` returns simple Chevalley generator `F_i` (`1 <= i <= rank uq`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

### <a name="val-genk"></a>`genK`

```sml
val genK : t * int -> elt
```

`genK (uq, i)` returns toral generator `K_i` (`1 <= i <= rank uq`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

### <a name="val-genkinv"></a>`genKInv`

```sml
val genKInv : t * int -> elt
```

`genKInv (uq, i)` returns inverse toral generator `K_i^-1` (`1 <= i <= rank uq`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

### <a name="val-dividedf"></a>`dividedF`

```sml
val dividedF : t * int * int -> elt
```

`dividedF (uq, rootIdx, k)` constructs divided power `F_alpha^(k)` (`k >= 0`) for 0-based `rootIdx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `rootIdx` is out of range or `k < 0`.

### <a name="val-dividede"></a>`dividedE`

```sml
val dividedE : t * int * int -> elt
```

`dividedE (uq, rootIdx, k)` constructs divided power `E_alpha^(k)` (`k >= 0`) for 0-based `rootIdx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `rootIdx` is out of range or `k < 0`.

### <a name="val-toterms"></a>`toTerms`

```sml
val toTerms : elt -> (q_scalar * pbw_mono) list
```

`toTerms x` extracts canonical sorted `(q_scalar, pbw_mono)` terms of `x`.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * elt * elt -> bool
```

`equal (uq, x, y)` tests exact PBW equality `x = y` in `uq`.

### <a name="val-add"></a>`add`

```sml
val add : t * elt * elt -> elt
```

`add (uq, x, y)` computes `x + y` in `uq`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * elt * elt -> elt
```

`sub (uq, x, y)` computes `x - y` in `uq`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t * elt -> elt
```

`neg (uq, x)` computes `-x` in `uq`.

### <a name="val-scale"></a>`scale`

```sml
val scale : t * q_scalar * elt -> elt
```

`scale (uq, c, x)` computes `c * x` in `uq`.

### <a name="val-mul"></a>`mul`

```sml
val mul : budget -> t * elt * elt -> elt
```

`mul bdg (uq, x, y)` computes `x * y` via Levendorskii-Soibelman / de Graaf PBW straightening.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if degree exceeds `#maxPbwDegree bdg`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : t * elt -> string
```

`toString (uq, x)` formats `x` in readable ASCII Lusztig PBW notation.

## Bar involution, braid automorphisms, canonical bases, crystals, and R-matrices

### <a name="val-barinvolution"></a>`barInvolution`

```sml
val barInvolution : budget -> t * elt -> elt
```

`barInvolution bdg (uq, x)` applies the `Q`\-linear ring automorphism `q |-> q^-1`, `E_i |-> E_i`, `F_i |-> F_i`, `K_i |-> K_i^-1`.

**Equivalents** Magma V2.30 `BarMap`.

### <a name="val-isbarinvariant"></a>`isBarInvariant`

```sml
val isBarInvariant : budget -> t * elt -> bool
```

`isBarInvariant bdg (uq, x)` returns `true` iff `barInvolution bdg (uq, x) = x`.

### <a name="val-braidauto"></a>`braidAuto`

```sml
val braidAuto : budget -> t * int * elt -> elt
```

`braidAuto bdg (uq, i, x)` applies Lusztig braid group automorphism `T_i` (`1 <= i <= rank uq`) to `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 `BraidGroupAction`.

### <a name="val-braidautoinv"></a>`braidAutoInv`

```sml
val braidAutoInv : budget -> t * int * elt -> elt
```

`braidAutoInv bdg (uq, i, x)` applies inverse Lusztig braid automorphism `T_i^-1` (`1 <= i <= rank uq`) to `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-canonicalelements"></a>`canonicalElements`

```sml
val canonicalElements :
    budget -> t * IntInf.int vector -> (canonical_elt list, canonical_elt list) MathError.decision
```

`canonicalElements bdg (uq, beta)` computes Lusztig's canonical basis of `U_q^-(g)` at non-negative root-lattice weight `beta`.

**Equivalents** Magma V2.30 `CanonicalElements`.

### <a name="val-highestweightrep"></a>`highestWeightRep`

```sml
val highestWeightRep : budget -> t * IntInf.int vector -> (q_rep, int) MathError.decision
```

`highestWeightRep bdg (uq, lambda)` builds finite-dimensional irreducible `U_q(g)`\-module `V_q(lambda)` over `Q(q)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral.

**Equivalents** Magma V2.30 `HighestWeightRepresentation`.

### <a name="val-crystalbasis"></a>`crystalBasis`

```sml
val crystalBasis : budget -> t * IntInf.int vector -> (crystal_graph, int) MathError.decision
```

`crystalBasis bdg (uq, lambda)` extracts the Kashiwara crystal graph `B(lambda)` from the canonical basis.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral.

**Equivalents** Magma V2.30 `CrystalGraph`.

### <a name="val-rmatrix"></a>`rMatrix`

```sml
val rMatrix : budget -> t * q_rep * q_rep -> (q_scalar MatCtx.mat, int) MathError.decision
```

`rMatrix bdg (uq, rep1, rep2)` evaluates the quantum `R`\-matrix `R_{V,W} : rep1 (x) rep2 -> rep1 (x) rep2` over `Q(q)`.

**Equivalents** Magma V2.30 `RMatrix`.

### <a name="val-checkyangbaxter"></a>`checkYangBaxter`

```sml
val checkYangBaxter : budget -> t * q_rep * q_rep * q_rep -> bool
```

`checkYangBaxter bdg (uq, r1, r2, r3)` verifies `R_{12} R_{13} R_{23} = R_{23} R_{13} R_{12}` on `r1 (x) r2 (x) r3`.

---

<sub>Generated by runedoc from lib/math/lie/quantum\_grp\_sig.sml; do not edit.</sub>

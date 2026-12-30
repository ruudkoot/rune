# signature MAGMA_ALG_QEA

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_QEA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_alg\_qea\_sig.sml](../../../../../lib/compat/magma/lie/magma_alg_qea_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_QEA
structure MagmaAlgQEA :> MAGMA_ALG_QEA where type root_dtm = RootDatum.t and type qea = QuantumGrp.t and type elt = QuantumGrp.elt and type canonical_elt = QuantumGrp.canonical_elt and type q_rep = QuantumGrp.q_rep and type crystal_graph = QuantumGrp.crystal_graph
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgQEA`](../str/MagmaAlgQEA.md) | Typed Magma V2.30 quantum group compatibility facade (`H112`: [`MagmaAlgQEA`](../str/MagmaAlgQEA.md)), dispatching directly to `QuantumGrp`. | [lib/compat/magma/lie/magma\_alg\_qea.sml](../../../../../lib/compat/magma/lie/magma_alg_qea.sml) |

Typed Magma V2.30 quantum group compatibility facade (`H112`: [`MagmaAlgQEA`](../str/MagmaAlgQEA.md)),
wrapping [`QUANTUM_GRP`](../../../math/lie/sig/QUANTUM_GRP.md) for `U_q(g)` over `Q(q)`, Lusztig PBW and canonical
bases, bar involution, braid actions `T_i`, crystals, and `R`\-matrices.

**Equivalents** Magma V2.30 `H112` (`Quantum Groups`), [`QuantizedUEA`](#val-quantizeduea),
[`BarMap`](#val-barmap), [`BraidGroupAction`](#val-braidgroupaction), [`CanonicalElements`](#val-canonicalelements),
[`HighestWeightRepresentation`](#val-highestweightrepresentation), [`CrystalGraph`](#val-crystalgraph), [`RMatrix`](#val-rmatrix).

## Contents

[Types](#types) &middot;
[Construction, PBW arithmetic, canonical bases, crystals, and R-matrices](#construction-pbw-arithmetic-canonical-bases-crystals-and-r-matrices)

## Interface

<pre>
signature MAGMA_ALG_QEA =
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
  type <a href="#type-root_dtm">root_dtm</a>
  type <a href="#type-qea">qea</a>
  type <a href="#type-elt">elt</a>
  type <a href="#type-canonical_elt">canonical_elt</a>
  type <a href="#type-q_rep">q_rep</a>
  type <a href="#type-crystal_graph">crystal_graph</a>
  type <a href="#type-q_scalar">q_scalar</a> = Rational.t RatFunc.rfrac
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-quantizeduea">QuantizedUEA</a> : budget -&gt; root_dtm -&gt; qea
  val <a href="#val-quantizedueawithword">QuantizedUEAWithWord</a> : budget -&gt; root_dtm * int vector -&gt; qea
  val <a href="#val-quantizedueafromname">QuantizedUEAFromName</a> : budget -&gt; string -&gt; qea
  val <a href="#val-rootdatum">RootDatum</a> : qea -&gt; root_dtm
  val <a href="#val-rank">Rank</a> : qea -&gt; int
  val <a href="#val-generators">Generators</a> : qea -&gt; elt list * elt list * elt list
  val <a href="#val-mul">Mul</a> : budget -&gt; qea * elt * elt -&gt; elt
  val <a href="#val-barmap">BarMap</a> : budget -&gt; qea * elt -&gt; elt
  val <a href="#val-braidgroupaction">BraidGroupAction</a> : budget -&gt; qea * int * elt -&gt; elt
  val <a href="#val-canonicalelements">CanonicalElements</a> :
      budget -&gt; qea * IntInf.int vector -&gt; (canonical_elt list, canonical_elt list) MathError.decision
  val <a href="#val-highestweightrepresentation">HighestWeightRepresentation</a> : budget -&gt; qea * IntInf.int vector -&gt; (q_rep, int) MathError.decision
  val <a href="#val-crystalgraph">CrystalGraph</a> : budget -&gt; qea * IntInf.int vector -&gt; (crystal_graph, int) MathError.decision
  val <a href="#val-rmatrix">RMatrix</a> : budget -&gt; qea * q_rep * q_rep -&gt; (q_scalar MatCtx.mat, int) MathError.decision
  val <a href="#val-checkyangbaxter">CheckYangBaxter</a> : budget -&gt; qea * q_rep * q_rep * q_rep -&gt; bool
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

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../../../math/lie/sig/LIE_BUDGET.md#type-t).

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

### <a name="type-root_dtm"></a>`root_dtm`

```sml
type root_dtm
```

Root datum handle ([`ROOT_DATUM.t`](../../../math/lie/sig/ROOT_DATUM.md#type-t), refined via `where type`).

### <a name="type-qea"></a>`qea`

```sml
type qea
```

Quantized UEA handle ([`QUANTUM_GRP.t`](../../../math/lie/sig/QUANTUM_GRP.md#type-t), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
type elt
```

Quantized UEA element handle ([`QUANTUM_GRP.elt`](../../../math/lie/sig/QUANTUM_GRP.md#type-elt), refined via `where type`).

### <a name="type-canonical_elt"></a>`canonical_elt`

```sml
type canonical_elt
```

Canonical basis element handle ([`QUANTUM_GRP.canonical_elt`](../../../math/lie/sig/QUANTUM_GRP.md#type-canonical_elt), refined via `where type`).

### <a name="type-q_rep"></a>`q_rep`

```sml
type q_rep
```

Quantum highest-weight representation handle ([`QUANTUM_GRP.q_rep`](../../../math/lie/sig/QUANTUM_GRP.md#type-q_rep), refined via `where type`).

### <a name="type-crystal_graph"></a>`crystal_graph`

```sml
type crystal_graph
```

Crystal basis graph handle ([`QUANTUM_GRP.crystal_graph`](../../../math/lie/sig/QUANTUM_GRP.md#type-crystal_graph), refined via `where type`).

### <a name="type-q_scalar"></a>`q_scalar`

```sml
type q_scalar = Rational.t RatFunc.rfrac
```

Quantum scalar in `Q(q)` matching [`QUANTUM_GRP.q_scalar`](../../../math/lie/sig/QUANTUM_GRP.md#type-q_scalar).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Construction, PBW arithmetic, canonical bases, crystals, and R-matrices

### <a name="val-quantizeduea"></a>`QuantizedUEA`

```sml
val QuantizedUEA : budget -> root_dtm -> qea
```

`QuantizedUEA bdg rd` constructs `U_q(g)` for semisimple root datum `rd` over `Q(q)`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 [`QuantizedUEA`](#val-quantizeduea).

### <a name="val-quantizedueawithword"></a>`QuantizedUEAWithWord`

```sml
val QuantizedUEAWithWord : budget -> root_dtm * int vector -> qea
```

`QuantizedUEAWithWord bdg (rd, w0Word)` constructs `U_q(g)` using reduced expression `w0Word` of `w_0`.

### <a name="val-quantizedueafromname"></a>`QuantizedUEAFromName`

```sml
val QuantizedUEAFromName : budget -> string -> qea
```

`QuantizedUEAFromName bdg name` constructs `U_q(g)` for finite semisimple Cartan name `name`.

### <a name="val-rootdatum"></a>`RootDatum`

```sml
val RootDatum : qea -> root_dtm
```

`RootDatum uq` returns the [`ROOT_DATUM.t`](../../../math/lie/sig/ROOT_DATUM.md#type-t) of `uq`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : qea -> int
```

`Rank uq` returns the semisimple rank of `uq`.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : qea -> elt list * elt list * elt list
```

`Generators uq` returns `(fGens, kGens, eGens)` for simple generators `F_i`, `K_i`, `E_i`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : budget -> qea * elt * elt -> elt
```

`Mul bdg (uq, x, y)` multiplies `x * y` in `uq` via Lusztig PBW straightening.

### <a name="val-barmap"></a>`BarMap`

```sml
val BarMap : budget -> qea * elt -> elt
```

`BarMap bdg (uq, x)` applies the bar involution `q |-> q^-1`, `E_i |-> E_i`, `F_i |-> F_i`, `K_i |-> K_i^-1`.

### <a name="val-braidgroupaction"></a>`BraidGroupAction`

```sml
val BraidGroupAction : budget -> qea * int * elt -> elt
```

`BraidGroupAction bdg (uq, i, x)` applies Lusztig braid automorphism `T_i` (`1 <= i <= Rank uq`) to `x`.

### <a name="val-canonicalelements"></a>`CanonicalElements`

```sml
val CanonicalElements :
    budget -> qea * IntInf.int vector -> (canonical_elt list, canonical_elt list) MathError.decision
```

`CanonicalElements bdg (uq, beta)` returns Lusztig's canonical basis of `U_q^-(g)` at weight `beta`.

### <a name="val-highestweightrepresentation"></a>`HighestWeightRepresentation`

```sml
val HighestWeightRepresentation : budget -> qea * IntInf.int vector -> (q_rep, int) MathError.decision
```

`HighestWeightRepresentation bdg (uq, lambda)` builds finite-dimensional irreducible `V_q(lambda)` over `Q(q)`.

### <a name="val-crystalgraph"></a>`CrystalGraph`

```sml
val CrystalGraph : budget -> qea * IntInf.int vector -> (crystal_graph, int) MathError.decision
```

`CrystalGraph bdg (uq, lambda)` computes the Kashiwara crystal basis graph `B(lambda)` from canonical basis elements.

### <a name="val-rmatrix"></a>`RMatrix`

```sml
val RMatrix : budget -> qea * q_rep * q_rep -> (q_scalar MatCtx.mat, int) MathError.decision
```

`RMatrix bdg (uq, r1, r2)` computes the quantum `R`\-matrix on `r1 (x) r2` over `Q(q)`.

### <a name="val-checkyangbaxter"></a>`CheckYangBaxter`

```sml
val CheckYangBaxter : budget -> qea * q_rep * q_rep * q_rep -> bool
```

`CheckYangBaxter bdg (uq, r1, r2, r3)` verifies the quantum Yang-Baxter identity on `r1 (x) r2 (x) r3`.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_alg\_qea\_sig.sml; do not edit.</sub>

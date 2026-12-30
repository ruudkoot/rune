# signature MAGMA_REP_SYM

[Magma V2.30 Representation Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_REP_SYM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/rep/magma\_rep\_sym\_sig.sml](../../../../../lib/compat/magma/rep/magma_rep_sym_sig.sml) |

## Synopsis

```sml
signature MAGMA_REP_SYM
structure MagmaRepSym :> MAGMA_REP_SYM where type 'k specht_rep = 'k SymRep.specht_rep
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRepSym`](../str/MagmaRepSym.md) | Typed Magma V2.30 symmetric and alternating group representation facade (`H101`), dispatching directly to `SymRep`. | [lib/compat/magma/rep/magma\_rep\_sym.sml](../../../../../lib/compat/magma/rep/magma_rep_sym.sml) |

Typed Magma V2.30 symmetric and alternating group representation facade
(`H101`), wrapping [`SYM_REP`](../../../math/rep/sig/SYM_REP.md) Specht modules, Young's forms, Murnaghan-
Nakayama characters, branching, and `A_n` splitting.

**Equivalents** Magma V2.30 `H101` (`Representations of Symmetric Groups`),
[`SymmetricCharacter`](#val-symmetriccharacter), [`SymmetricCharacterDegree`](#val-symmetriccharacterdegree), `SymmetricRepresentation`,
[`AlternatingCharacter`](#val-alternatingcharacter), [`AlternatingRepresentation`](#val-alternatingrepresentation), [`StandardTableaux`](#val-standardtableaux),
`HookLength`.

## Contents

[Types](#types) &middot;
[Symmetric and alternating group representation intrinsics](#symmetric-and-alternating-group-representation-intrinsics)

## Interface

<pre>
signature MAGMA_REP_SYM =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-budget.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-budget.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-budget.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-budget.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-budget.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-budget.maxgrouporder">maxGroupOrder</a> : int
  }
  type <a href="#type-partition">partition</a> = int list
  type <a href="#type-tableau">tableau</a> = int list list
  type 'k <a href="#type-specht_rep">specht_rep</a>
  type <a href="#type-quad_val">quad_val</a> = {
    <a href="#fld-quad_val.radicand">radicand</a> : IntInf.int,
    <a href="#fld-quad_val.ratpart">ratPart</a> : Rational.t,
    <a href="#fld-quad_val.sqrtpart">sqrtPart</a> : Rational.t
  }
  val <a href="#val-symmetriccharacterdegree">SymmetricCharacterDegree</a> : partition -&gt; IntInf.int
  val <a href="#val-standardtableaux">StandardTableaux</a> : budget -&gt; partition -&gt; tableau vector
  val <a href="#val-symmetriccharacter">SymmetricCharacter</a> : partition * partition -&gt; IntInf.int
  val <a href="#val-symmetriccharacterperm">SymmetricCharacterPerm</a> : partition * Perm.t -&gt; IntInf.int
  val <a href="#val-symmetriccharactertable">SymmetricCharacterTable</a> : budget -&gt; int -&gt; partition vector * IntMat.t
  val <a href="#val-symmetricrepresentationnatural">SymmetricRepresentationNatural</a> : budget -&gt; partition -&gt; IntInf.int specht_rep
  val <a href="#val-symmetricrepresentationseminormal">SymmetricRepresentationSeminormal</a> : budget -&gt; partition -&gt; Rational.t specht_rep
  val <a href="#val-symmetricrepresentationorthogonal">SymmetricRepresentationOrthogonal</a> :
      budget -&gt; Rational.t AlgClosure.closure * partition
      -&gt; Rational.t AlgClosure.closure * Rational.t AlgClosure.elt specht_rep
  val <a href="#val-symmetricrepresentationfield">SymmetricRepresentationField</a> : budget -&gt; 'k RingCtx.field_ctx * partition -&gt; 'k specht_rep
  val <a href="#val-branchingdown">BranchingDown</a> : partition -&gt; partition list
  val <a href="#val-branchingup">BranchingUp</a> : partition -&gt; partition list
  val <a href="#val-alternatingcharacter">AlternatingCharacter</a> : partition * Perm.t -&gt; bool * quad_val * quad_val
  val <a href="#val-alternatingrepresentation">AlternatingRepresentation</a> :
      budget -&gt; Rational.t AlgClosure.closure * partition
      -&gt; bool * Rational.t AlgClosure.closure * (Perm.t -&gt; Rational.t AlgClosure.elt MatCtx.mat) list
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit algebra and representation budget matching [`NCALG_BUDGET.t`](../../../math/ncalg/sig/NCALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxalgdim"></a>`maxAlgDim` | `int` |  |
| <a name="fld-budget.maxgbdegree"></a>`maxGbDegree` | `int` |  |
| <a name="fld-budget.maxgbpolys"></a>`maxGbPolys` | `int` |  |
| <a name="fld-budget.maxgboverlaps"></a>`maxGbOverlaps` | `int` |  |
| <a name="fld-budget.maxresolutiondeg"></a>`maxResolutionDeg` | `int` |  |
| <a name="fld-budget.maxclifforddim"></a>`maxCliffordDim` | `int` |  |
| <a name="fld-budget.maxgrouporder"></a>`maxGroupOrder` | `int` |  |

### <a name="type-partition"></a>`partition`

```sml
type partition = int list
```

Integer partition matching [`SYM_REP.partition`](../../../math/rep/sig/SYM_REP.md#type-partition).

### <a name="type-tableau"></a>`tableau`

```sml
type tableau = int list list
```

Standard Young tableau matching [`SYM_REP.tableau`](../../../math/rep/sig/SYM_REP.md#type-tableau).

### <a name="type-specht_rep"></a>`specht_rep`

```sml
type 'k specht_rep
```

Specht module realization ([`SYM_REP.specht_rep`](../../../math/rep/sig/SYM_REP.md#type-specht_rep), refined via `where type`).

### <a name="type-quad_val"></a>`quad_val`

```sml
type quad_val = {
  radicand : IntInf.int,
  ratPart : Rational.t,
  sqrtPart : Rational.t
}
```

Quadratic character value matching [`SYM_REP.quad_val`](../../../math/rep/sig/SYM_REP.md#type-quad_val).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad_val.radicand"></a>`radicand` | `IntInf.int` |  |
| <a name="fld-quad_val.ratpart"></a>`ratPart` | `Rational.t` |  |
| <a name="fld-quad_val.sqrtpart"></a>`sqrtPart` | `Rational.t` |  |

## Symmetric and alternating group representation intrinsics

### <a name="val-symmetriccharacterdegree"></a>`SymmetricCharacterDegree`

```sml
val SymmetricCharacterDegree : partition -> IntInf.int
```

`SymmetricCharacterDegree lambda` computes the exact Specht degree `f^lambda` via the hook-length formula.

### <a name="val-standardtableaux"></a>`StandardTableaux`

```sml
val StandardTableaux : budget -> partition -> tableau vector
```

`StandardTableaux bdg lambda` enumerates all standard Young tableaux of shape `lambda`.

### <a name="val-symmetriccharacter"></a>`SymmetricCharacter`

```sml
val SymmetricCharacter : partition * partition -> IntInf.int
```

`SymmetricCharacter (lambda, mu)` evaluates `chi^lambda(mu)` via Murnaghan-Nakayama.

### <a name="val-symmetriccharacterperm"></a>`SymmetricCharacterPerm`

```sml
val SymmetricCharacterPerm : partition * Perm.t -> IntInf.int
```

`SymmetricCharacterPerm (lambda, p)` evaluates `chi^lambda(p)` on permutation `p`.

### <a name="val-symmetriccharactertable"></a>`SymmetricCharacterTable`

```sml
val SymmetricCharacterTable : budget -> int -> partition vector * IntMat.t
```

`SymmetricCharacterTable bdg n` returns `(partitions, table)` for `S_n`.

### <a name="val-symmetricrepresentationnatural"></a>`SymmetricRepresentationNatural`

```sml
val SymmetricRepresentationNatural : budget -> partition -> IntInf.int specht_rep
```

`SymmetricRepresentationNatural bdg lambda` builds Young's integral natural form for `S^lambda`.

### <a name="val-symmetricrepresentationseminormal"></a>`SymmetricRepresentationSeminormal`

```sml
val SymmetricRepresentationSeminormal : budget -> partition -> Rational.t specht_rep
```

`SymmetricRepresentationSeminormal bdg lambda` builds Young's rational seminormal form for `S^lambda`.

### <a name="val-symmetricrepresentationorthogonal"></a>`SymmetricRepresentationOrthogonal`

```sml
val SymmetricRepresentationOrthogonal :
    budget -> Rational.t AlgClosure.closure * partition
    -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt specht_rep
```

`SymmetricRepresentationOrthogonal bdg (ac, lambda)` builds Young's orthogonal form over [`AlgClosure`](../../../math/algebra/str/AlgClosure.md).

### <a name="val-symmetricrepresentationfield"></a>`SymmetricRepresentationField`

```sml
val SymmetricRepresentationField : budget -> 'k RingCtx.field_ctx * partition -> 'k specht_rep
```

`SymmetricRepresentationField bdg (ctx, lambda)` reduces Young's natural form over arbitrary field `ctx`.

### <a name="val-branchingdown"></a>`BranchingDown`

```sml
val BranchingDown : partition -> partition list
```

`BranchingDown lambda` returns the partitions in `Res^{S_n}_{S_{n-1}} S^lambda`.

### <a name="val-branchingup"></a>`BranchingUp`

```sml
val BranchingUp : partition -> partition list
```

`BranchingUp lambda` returns the partitions in `Ind^{S_n}_{S_{n+1}} S^lambda`.

### <a name="val-alternatingcharacter"></a>`AlternatingCharacter`

```sml
val AlternatingCharacter : partition * Perm.t -> bool * quad_val * quad_val
```

`AlternatingCharacter (lambda, p)` returns `(isSplit, plusVal, minusVal)` on even permutation `p in A_n`.

### <a name="val-alternatingrepresentation"></a>`AlternatingRepresentation`

```sml
val AlternatingRepresentation :
    budget -> Rational.t AlgClosure.closure * partition
    -> bool * Rational.t AlgClosure.closure * (Perm.t -> Rational.t AlgClosure.elt MatCtx.mat) list
```

`AlternatingRepresentation bdg (ac, lambda)` splits self-conjugate `S^lambda` on `A_n` over [`AlgClosure`](../../../math/algebra/str/AlgClosure.md).

---

<sub>Generated by runedoc from lib/compat/magma/rep/magma\_rep\_sym\_sig.sml; do not edit.</sub>

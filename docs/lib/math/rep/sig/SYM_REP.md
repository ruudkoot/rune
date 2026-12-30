# signature SYM_REP

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; **SYM_REP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/math/rep/sym\_rep\_sig.sml](../../../../../lib/math/rep/sym_rep_sig.sml) |

## Synopsis

```sml
signature SYM_REP
structure SymRep :> SYM_REP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SymRep`](../str/SymRep.md) |  | [lib/math/rep/sym\_rep.sml](../../../../../lib/math/rep/sym_rep.sml) |

Representations of symmetric and alternating groups (`H101`): partitions,
standard Young tableaux, Young's natural, seminormal, and orthogonal forms
for Specht modules `S^lambda`, Murnaghan-Nakayama characters, branching,
and splitting of self-conjugate partitions to `A_n`.

Follows Rune's right-action permutation convention (`i^(p * q) = (i^p)^q`)
so adjacent transpositions `s_i = (i, i+1)` satisfy `eval(p * q) = eval(p) * eval(q)`.

**Equivalents** Magma V2.30 `H101` (`Representations of Symmetric Groups`),
`SymmetricCharacter`, `SymmetricRepresentation`, `AlternatingCharacter`,
`AlternatingRepresentation`, `HookLength`, `StandardTableaux`,
`YoungSubgroup`; GAP 4.12.1 `CharTableSymmetric`; SymPy `SymmetricGroup`.

## Contents

[Types](#types) &middot;
[Partitions and standard Young tableaux](#partitions-and-standard-young-tableaux) &middot;
[Murnaghan-Nakayama characters, branching, Littlewood-Richardson, and Kronecker](#murnaghan-nakayama-characters-branching-littlewood-richardson-and-kronecker) &middot;
[Young's natural, seminormal, and orthogonal forms for Specht modules](#youngs-natural-seminormal-and-orthogonal-forms-for-specht-modules) &middot;
[Alternating group splitting](#alternating-group-splitting)

## Interface

<pre>
signature SYM_REP =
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
  datatype <a href="#type-young_form">young_form</a> =
      <a href="#con-naturalform">NaturalForm</a>
    | <a href="#con-seminormalform">SeminormalForm</a>
    | <a href="#con-orthogonalform">OrthogonalForm</a>
  type 'k <a href="#type-specht_rep">specht_rep</a> = {
    <a href="#fld-specht_rep.n">n</a> : int,
    <a href="#fld-specht_rep.partition">partition</a> : partition,
    <a href="#fld-specht_rep.form">form</a> : young_form,
    <a href="#fld-specht_rep.dim">dim</a> : int,
    <a href="#fld-specht_rep.tableaux">tableaux</a> : tableau vector,
    <a href="#fld-specht_rep.adjacenttranspositions">adjacentTranspositions</a> : 'k MatCtx.mat vector,
    <a href="#fld-specht_rep.evalperm">evalPerm</a> : Perm.t -&gt; 'k MatCtx.mat
  }
  type <a href="#type-quad_val">quad_val</a> = {
    <a href="#fld-quad_val.radicand">radicand</a> : IntInf.int,
    <a href="#fld-quad_val.ratpart">ratPart</a> : Rational.t,
    <a href="#fld-quad_val.sqrtpart">sqrtPart</a> : Rational.t
  }
  type <a href="#type-alt_rep_result">alt_rep_result</a> = {
    <a href="#fld-alt_rep_result.n">n</a> : int,
    <a href="#fld-alt_rep_result.partition">partition</a> : partition,
    <a href="#fld-alt_rep_result.issplit">isSplit</a> : bool,
    <a href="#fld-alt_rep_result.closure">closure</a> : Rational.t AlgClosure.closure,
    <a href="#fld-alt_rep_result.reps">reps</a> : {dim : int, evalPerm : Perm.t -&gt; Rational.t AlgClosure.elt MatCtx.mat} list
  }
  val <a href="#val-ispartition">isPartition</a> : partition -&gt; bool
  val <a href="#val-partitionweight">partitionWeight</a> : partition -&gt; int
  val <a href="#val-conjugatepartition">conjugatePartition</a> : partition -&gt; partition
  val <a href="#val-isselfconjugate">isSelfConjugate</a> : partition -&gt; bool
  val <a href="#val-partitions">partitions</a> : int -&gt; partition list
  val <a href="#val-hooklengths">hookLengths</a> : partition -&gt; int list list
  val <a href="#val-hooklengthdimension">hookLengthDimension</a> : partition -&gt; IntInf.int
  val <a href="#val-standardtableaux">standardTableaux</a> : budget -&gt; partition -&gt; tableau vector
  val <a href="#val-axialdistance">axialDistance</a> : tableau * int * int -&gt; int
  val <a href="#val-murnaghannakayama">murnaghanNakayama</a> : partition * partition -&gt; IntInf.int
  val <a href="#val-characterofperm">characterOfPerm</a> : partition * Perm.t -&gt; IntInf.int
  val <a href="#val-symmetriccharactertable">symmetricCharacterTable</a> : budget -&gt; int -&gt; {<a href="#fld-symmetriccharactertable.partitions">partitions</a> : partition vector, <a href="#fld-symmetriccharactertable.table">table</a> : IntMat.t}
  val <a href="#val-branchingdown">branchingDown</a> : partition -&gt; partition list
  val <a href="#val-branchingup">branchingUp</a> : partition -&gt; partition list
  val <a href="#val-littlewoodrichardson">littlewoodRichardson</a> : budget -&gt; partition * partition * partition -&gt; IntInf.int
  val <a href="#val-kroneckercoeff">kroneckerCoeff</a> : budget -&gt; partition * partition * partition -&gt; IntInf.int
  val <a href="#val-youngnatural">youngNatural</a> : budget -&gt; partition -&gt; IntInf.int specht_rep
  val <a href="#val-youngseminormal">youngSeminormal</a> : budget -&gt; partition -&gt; Rational.t specht_rep
  val <a href="#val-youngorthogonal">youngOrthogonal</a> :
      budget -&gt; Rational.t AlgClosure.closure * partition
      -&gt; Rational.t AlgClosure.closure * Rational.t AlgClosure.elt specht_rep
  val <a href="#val-spechtoverfield">spechtOverField</a> : budget -&gt; 'k RingCtx.field_ctx * partition -&gt; 'k specht_rep
  val <a href="#val-verifysymmetricrelations">verifySymmetricRelations</a> : 'k RingCtx.ring_ctx -&gt; 'k specht_rep -&gt; bool
  val <a href="#val-altcharactersplit">altCharacterSplit</a> : partition * Perm.t -&gt; {<a href="#fld-altcharactersplit.issplit">isSplit</a> : bool, <a href="#fld-altcharactersplit.plusval">plusVal</a> : quad_val, <a href="#fld-altcharactersplit.minusval">minusVal</a> : quad_val}
  val <a href="#val-altrepresentation">altRepresentation</a> : budget -&gt; Rational.t AlgClosure.closure * partition -&gt; alt_rep_result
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

Explicit algebra and representation budget matching [`NCALG_BUDGET.t`](../../ncalg/sig/NCALG_BUDGET.md#type-t).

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

Integer partition `lambda = [lambda_1, ..., lambda_k]` with `lambda_1 >= ... >= lambda_k > 0`.

### <a name="type-tableau"></a>`tableau`

```sml
type tableau = int list list
```

Standard Young tableau of shape `lambda` filled with `1..n` strictly increasing across rows and down columns.

### <a name="type-young_form"></a>`young_form`

```sml
datatype young_form =
    NaturalForm
  | SeminormalForm
  | OrthogonalForm
```

Basis realization of a Specht module `S^lambda`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-naturalform"></a>`NaturalForm` |  | Young's integral natural form over `Z` (reducible to arbitrary characteristic). |
| <a name="con-seminormalform"></a>`SeminormalForm` |  | Young's rational seminormal form over `Q` with sparse 1x1 and 2x2 blocks. |
| <a name="con-orthogonalform"></a>`OrthogonalForm` |  | Young's orthogonal form over `AlgClosure` with symmetric orthogonal generators. |

### <a name="type-specht_rep"></a>`specht_rep`

```sml
type 'k specht_rep = {
  n : int,
  partition : partition,
  form : young_form,
  dim : int,
  tableaux : tableau vector,
  adjacentTranspositions : 'k MatCtx.mat vector,
  evalPerm : Perm.t -> 'k MatCtx.mat
}
```

Realization of Specht module `S^lambda` of `S_n` over scalar type `'k`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-specht_rep.n"></a>`n` | `int` |  |
| <a name="fld-specht_rep.partition"></a>`partition` | `partition` |  |
| <a name="fld-specht_rep.form"></a>`form` | `young_form` |  |
| <a name="fld-specht_rep.dim"></a>`dim` | `int` |  |
| <a name="fld-specht_rep.tableaux"></a>`tableaux` | `tableau vector` |  |
| <a name="fld-specht_rep.adjacenttranspositions"></a>`adjacentTranspositions` | `'k MatCtx.mat vector` |  |
| <a name="fld-specht_rep.evalperm"></a>`evalPerm` | `Perm.t -> 'k MatCtx.mat` |  |

### <a name="type-quad_val"></a>`quad_val`

```sml
type quad_val = {
  radicand : IntInf.int,
  ratPart : Rational.t,
  sqrtPart : Rational.t
}
```

Exact value `ratPart + sqrtPart * sqrt(radicand)` for split alternating-group characters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad_val.radicand"></a>`radicand` | `IntInf.int` |  |
| <a name="fld-quad_val.ratpart"></a>`ratPart` | `Rational.t` |  |
| <a name="fld-quad_val.sqrtpart"></a>`sqrtPart` | `Rational.t` |  |

### <a name="type-alt_rep_result"></a>`alt_rep_result`

```sml
type alt_rep_result = {
  n : int,
  partition : partition,
  isSplit : bool,
  closure : Rational.t AlgClosure.closure,
  reps : {dim : int, evalPerm : Perm.t -> Rational.t AlgClosure.elt MatCtx.mat} list
}
```

Restriction of `S^lambda` to `A_n`, splitting into two non-isomorphic reps when `lambda = lambda'`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alt_rep_result.n"></a>`n` | `int` |  |
| <a name="fld-alt_rep_result.partition"></a>`partition` | `partition` |  |
| <a name="fld-alt_rep_result.issplit"></a>`isSplit` | `bool` |  |
| <a name="fld-alt_rep_result.closure"></a>`closure` | `Rational.t AlgClosure.closure` |  |
| <a name="fld-alt_rep_result.reps"></a>`reps` | `{dim : int, evalPerm : Perm.t -> Rational.t AlgClosure.elt MatCtx.mat} list` |  |

## Partitions and standard Young tableaux

### <a name="val-ispartition"></a>`isPartition`

```sml
val isPartition : partition -> bool
```

`isPartition lambda` returns `true` iff `lambda` is weakly decreasing with strictly positive parts.

### <a name="val-partitionweight"></a>`partitionWeight`

```sml
val partitionWeight : partition -> int
```

`partitionWeight lambda` returns `n = sum lambda`.

### <a name="val-conjugatepartition"></a>`conjugatePartition`

```sml
val conjugatePartition : partition -> partition
```

`conjugatePartition lambda` returns the transpose partition `lambda'`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not a valid partition.

### <a name="val-isselfconjugate"></a>`isSelfConjugate`

```sml
val isSelfConjugate : partition -> bool
```

`isSelfConjugate lambda` returns `true` iff `lambda = conjugatePartition lambda`.

### <a name="val-partitions"></a>`partitions`

```sml
val partitions : int -> partition list
```

`partitions n` enumerates all partitions of `n >= 0` in reverse lexicographic order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-hooklengths"></a>`hookLengths`

```sml
val hookLengths : partition -> int list list
```

`hookLengths lambda` returns the hook-length diagram `h(i, j)` of shape `lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is invalid.

### <a name="val-hooklengthdimension"></a>`hookLengthDimension`

```sml
val hookLengthDimension : partition -> IntInf.int
```

`hookLengthDimension lambda` computes the exact Specht dimension `f^lambda = n! / prod h(i, j)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is invalid.

**Equivalents** Magma V2.30 `SymmetricCharacterDegree`.

### <a name="val-standardtableaux"></a>`standardTableaux`

```sml
val standardTableaux : budget -> partition -> tableau vector
```

`standardTableaux bdg lambda` enumerates all standard Young tableaux of shape `lambda` in last-letter order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `lambda` is invalid or `f^lambda > #maxAlgDim bdg`.

**Equivalents** Magma V2.30 `StandardTableaux`.

### <a name="val-axialdistance"></a>`axialDistance`

```sml
val axialDistance : tableau * int * int -> int
```

`axialDistance (tab, a, b)` returns content difference `c(b) - c(a)` in standard tableau `tab`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a` or `b` is missing from `tab`.

## Murnaghan-Nakayama characters, branching, Littlewood-Richardson, and Kronecker

### <a name="val-murnaghannakayama"></a>`murnaghanNakayama`

```sml
val murnaghanNakayama : partition * partition -> IntInf.int
```

`murnaghanNakayama (lambda, mu)` evaluates irreducible character `chi^lambda(mu)` via Murnaghan-Nakayama recursion.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` or `mu` is invalid or their weights differ.

**Equivalents** Magma V2.30 `SymmetricCharacter`.

### <a name="val-characterofperm"></a>`characterOfPerm`

```sml
val characterOfPerm : partition * Perm.t -> IntInf.int
```

`characterOfPerm (lambda, p)` evaluates `chi^lambda(p)` on permutation `p in S_n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `Perm.degree p <> partitionWeight lambda`.

### <a name="val-symmetriccharactertable"></a>`symmetricCharacterTable`

```sml
val symmetricCharacterTable : budget -> int -> {partitions : partition vector, table : IntMat.t}
```

`symmetricCharacterTable bdg n` builds the complete integer character table of `S_n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `n < 0` or partition count exceeds budget.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symmetriccharactertable.partitions"></a>`partitions` | `partition vector` |  |
| <a name="fld-symmetriccharactertable.table"></a>`table` | `IntMat.t` |  |

### <a name="val-branchingdown"></a>`branchingDown`

```sml
val branchingDown : partition -> partition list
```

`branchingDown lambda` returns all partitions of `n - 1` appearing in `Res^{S_n}_{S_{n-1}} S^lambda`.

### <a name="val-branchingup"></a>`branchingUp`

```sml
val branchingUp : partition -> partition list
```

`branchingUp lambda` returns all partitions of `n + 1` appearing in `Ind^{S_n}_{S_{n+1}} S^lambda`.

### <a name="val-littlewoodrichardson"></a>`littlewoodRichardson`

```sml
val littlewoodRichardson : budget -> partition * partition * partition -> IntInf.int
```

`littlewoodRichardson bdg (lambda, mu, nu)` computes the exact Littlewood-Richardson coefficient `c^nu_{lambda, mu}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-kroneckercoeff"></a>`kroneckerCoeff`

```sml
val kroneckerCoeff : budget -> partition * partition * partition -> IntInf.int
```

`kroneckerCoeff bdg (lambda, mu, nu)` computes the exact Kronecker tensor multiplicity `<chi^lambda * chi^mu, chi^nu>`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

## Young's natural, seminormal, and orthogonal forms for Specht modules

### <a name="val-youngnatural"></a>`youngNatural`

```sml
val youngNatural : budget -> partition -> IntInf.int specht_rep
```

`youngNatural bdg lambda` constructs Young's integral natural representation of `S^lambda` over `Z`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `lambda` is invalid or `f^lambda > #maxAlgDim bdg`.

**Equivalents** Magma V2.30 `SymmetricRepresentation` (natural form).

### <a name="val-youngseminormal"></a>`youngSeminormal`

```sml
val youngSeminormal : budget -> partition -> Rational.t specht_rep
```

`youngSeminormal bdg lambda` constructs Young's rational seminormal representation of `S^lambda` over `Q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `lambda` is invalid or `f^lambda > #maxAlgDim bdg`.

**Equivalents** Magma V2.30 `SymmetricRepresentation` (seminormal form).

### <a name="val-youngorthogonal"></a>`youngOrthogonal`

```sml
val youngOrthogonal :
    budget -> Rational.t AlgClosure.closure * partition
    -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt specht_rep
```

`youngOrthogonal bdg (ac, lambda)` constructs Young's orthogonal representation of `S^lambda` over [`AlgClosure`](../../algebra/str/AlgClosure.md).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 `SymmetricRepresentation` (orthogonal form).

### <a name="val-spechtoverfield"></a>`spechtOverField`

```sml
val spechtOverField : budget -> 'k RingCtx.field_ctx * partition -> 'k specht_rep
```

`spechtOverField bdg (ctx, lambda)` reduces Young's integral natural form over arbitrary field `ctx` (including char `p`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-verifysymmetricrelations"></a>`verifySymmetricRelations`

```sml
val verifySymmetricRelations : 'k RingCtx.ring_ctx -> 'k specht_rep -> bool
```

`verifySymmetricRelations rCtx rep` checks Coxeter relations `s_i^2 = 1`, `(s_i * s_{i+1})^3 = 1`, `[s_i, s_j] = 1`.

## Alternating group splitting

### <a name="val-altcharactersplit"></a>`altCharacterSplit`

```sml
val altCharacterSplit : partition * Perm.t -> {isSplit : bool, plusVal : quad_val, minusVal : quad_val}
```

`altCharacterSplit (lambda, p)` evaluates the restriction of `chi^lambda` to even permutation `p in A_n`.

Splits into distinct `plusVal` and `minusVal` in `Q(sqrt(radicand))` when `lambda` is self-conjugate and `p` lies in a split class.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is odd or degrees mismatch.

**Equivalents** Magma V2.30 `AlternatingCharacter`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-altcharactersplit.issplit"></a>`isSplit` | `bool` |  |
| <a name="fld-altcharactersplit.plusval"></a>`plusVal` | `quad_val` |  |
| <a name="fld-altcharactersplit.minusval"></a>`minusVal` | `quad_val` |  |

### <a name="val-altrepresentation"></a>`altRepresentation`

```sml
val altRepresentation : budget -> Rational.t AlgClosure.closure * partition -> alt_rep_result
```

`altRepresentation bdg (ac, lambda)` restricts `S^lambda` to `A_n`, splitting self-conjugate partitions into two irreducibles over [`AlgClosure`](../../algebra/str/AlgClosure.md).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 `AlternatingRepresentation`.

---

<sub>Generated by runedoc from lib/math/rep/sym\_rep\_sig.sml; do not edit.</sub>

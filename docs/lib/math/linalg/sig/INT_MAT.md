# signature INT_MAT

[Linear Algebra](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **INT_MAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/int\_mat\_sig.sml](../../../../../lib/math/linalg/int_mat_sig.sml) |

## Synopsis

```sml
signature INT_MAT
structure IntMat :> INT_MAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IntMat`](../str/IntMat.md) |  | [lib/math/linalg/int\_mat.sml](../../../../../lib/math/linalg/int_mat.sml) |

Exact dense integer linear algebra over `Z`: Bareiss/modular determinant,
Hermite Normal Form (HNF), Smith Normal Form (SNF), integer kernels,
images, linear solving, permanents, characteristic/minimal polynomials,
Frobenius normal form, and `matrixqz`.

**Equivalents** PARI/GP `Mat`, `matid`, `matsize`, `mattranspose`, `matconcat`,
`matdiagonal`, `matisdiagonal`, `matmuldiagonal`, `matmultodiagonal`,
`matdet`, `matdetint`, `matkerint`, `mathnf`, `mathnfmod`, `mathnfmodid`,
`matsnf`, `snfrank`, `matrank`, `matindexrank`, `matadjoint`, `matpermanent`,
`matpascal`, `matcompanion`, `charpoly`, `minpoly`, `matfrobenius`, [`trace`](#val-trace),
`matrixqz`; FLINT `fmpz_mat.h`; SageMath `MatrixSpace(ZZ)`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Basic arithmetic and block assembly](#basic-arithmetic-and-block-assembly) &middot;
[Exact determinants, adjoint, permanent, rank, and polynomials](#exact-determinants-adjoint-permanent-rank-and-polynomials) &middot;
[Hermite Normal Form, Smith Normal Form, integer kernel, and \`matrixqz\`](#hermite-normal-form-smith-normal-form-integer-kernel-and-matrixqz)

## Interface

<pre>
signature INT_MAT =
sig
  eqtype <a href="#type-t">t</a>
  val <a href="#val-fromrows">fromRows</a> : IntInf.int vector vector -&gt; t
  val <a href="#val-fromcols">fromCols</a> : IntInf.int vector vector -&gt; t
  val <a href="#val-tabulate">tabulate</a> : int * int * (int * int -&gt; IntInf.int) -&gt; t
  val <a href="#val-zero">zero</a> : int * int -&gt; t
  val <a href="#val-identity">identity</a> : int -&gt; t
  val <a href="#val-diagonal">diagonal</a> : IntInf.int vector -&gt; t
  val <a href="#val-pascal">pascal</a> : int * IntInf.int option -&gt; t
  val <a href="#val-companion">companion</a> : IntPoly.t -&gt; t
  val <a href="#val-rows">rows</a> : t -&gt; int
  val <a href="#val-cols">cols</a> : t -&gt; int
  val <a href="#val-size">size</a> : t -&gt; int * int
  val <a href="#val-sub">sub</a> : t * int * int -&gt; IntInf.int
  val <a href="#val-torows">toRows</a> : t -&gt; IntInf.int vector vector
  val <a href="#val-tocols">toCols</a> : t -&gt; IntInf.int vector vector
  val <a href="#val-isdiagonal">isDiagonal</a> : t -&gt; bool
  val <a href="#val-transpose">transpose</a> : t -&gt; t
  val <a href="#val-concatblocks">concatBlocks</a> : t vector vector -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-submat">subMat</a> : t * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-scale">scale</a> : IntInf.int * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-muldiag">mulDiag</a> : t * IntInf.int vector -&gt; t
  val <a href="#val-multodiag">mulToDiag</a> : t * t -&gt; IntInf.int vector
  val <a href="#val-pow">pow</a> : t * IntInf.int -&gt; t
  val <a href="#val-trace">trace</a> : t -&gt; IntInf.int
  val <a href="#val-det">det</a> : t -&gt; IntInf.int
  val <a href="#val-detint">detInt</a> : t -&gt; IntInf.int
  val <a href="#val-adjoint">adjoint</a> : t -&gt; t
  val <a href="#val-permanent">permanent</a> : t -&gt; IntInf.int
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-indexrank">indexRank</a> : t -&gt; int vector * int vector
  val <a href="#val-charpoly">charPoly</a> : t -&gt; IntPoly.t
  val <a href="#val-minpoly">minPoly</a> : t -&gt; IntPoly.t
  val <a href="#val-hnf">hnf</a> : t -&gt; t
  val <a href="#val-hnfwithtransform">hnfWithTransform</a> : t -&gt; {<a href="#fld-hnfwithtransform.h">h</a> : t, <a href="#fld-hnfwithtransform.u">u</a> : t}
  val <a href="#val-hnfmod">hnfMod</a> : t * IntInf.int -&gt; t
  val <a href="#val-hnfmodid">hnfModId</a> : t * IntInf.int -&gt; t
  val <a href="#val-snf">snf</a> : t -&gt; IntInf.int vector
  val <a href="#val-snfwithtransforms">snfWithTransforms</a> : t -&gt; {<a href="#fld-snfwithtransforms.u">u</a> : t, <a href="#fld-snfwithtransforms.v">v</a> : t, <a href="#fld-snfwithtransforms.d">d</a> : IntInf.int vector}
  val <a href="#val-snfrank">snfRank</a> : IntInf.int vector * int option -&gt; int
  val <a href="#val-kerint">kerInt</a> : t -&gt; t
  val <a href="#val-matrixqz">matrixQz</a> : t * IntInf.int -&gt; t
end
</pre>

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable exact `m`\-by-`n` integer matrix stored row-major.

## Construction and inspection

### <a name="val-fromrows"></a>`fromRows`

```sml
val fromRows : IntInf.int vector vector -> t
```

`fromRows rows` builds a validated rectangular integer matrix (enforcing [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default)).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on ragged rows or `Budget` if oversized.

### <a name="val-fromcols"></a>`fromCols`

```sml
val fromCols : IntInf.int vector vector -> t
```

`fromCols cols` builds a matrix whose columns are `cols`.

### <a name="val-tabulate"></a>`tabulate`

```sml
val tabulate : int * int * (int * int -> IntInf.int) -> t
```

`tabulate (r, c, f)` builds an `r`\-by-`c` matrix with entry `(i, j)` equal to `f (i, j)`.

### <a name="val-zero"></a>`zero`

```sml
val zero : int * int -> t
```

`zero (r, c)` returns the `r`\-by-`c` zero matrix.

### <a name="val-identity"></a>`identity`

```sml
val identity : int -> t
```

`identity n` returns the `n`\-by-`n` identity matrix.

**Equivalents** PARI/GP `matid`.

### <a name="val-diagonal"></a>`diagonal`

```sml
val diagonal : IntInf.int vector -> t
```

`diagonal ds` builds a square diagonal matrix from `ds`.

**Equivalents** PARI/GP `matdiagonal`.

### <a name="val-pascal"></a>`pascal`

```sml
val pascal : int * IntInf.int option -> t
```

`pascal (n, qOpt)` returns the `(n+1)`\-by-`(n+1)` Pascal triangle matrix (with `q`\-binomial entries when `SOME q`).

**Equivalents** PARI/GP `matpascal`.

### <a name="val-companion"></a>`companion`

```sml
val companion : IntPoly.t -> t
```

`companion p` returns the companion matrix of monic integer polynomial `p`.

**Equivalents** PARI/GP `matcompanion`.

### <a name="val-rows"></a>`rows`

```sml
val rows : t -> int
```

`rows m` returns the row count of `m`.

### <a name="val-cols"></a>`cols`

```sml
val cols : t -> int
```

`cols m` returns the column count of `m`.

### <a name="val-size"></a>`size`

```sml
val size : t -> int * int
```

`size m` returns `(rows m, cols m)`.

**Equivalents** PARI/GP `matsize`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * int * int -> IntInf.int
```

`sub (m, i, j)` returns entry `(i, j)` (0-indexed).

### <a name="val-torows"></a>`toRows`

```sml
val toRows : t -> IntInf.int vector vector
```

`toRows m` extracts the row vectors of `m`.

### <a name="val-tocols"></a>`toCols`

```sml
val toCols : t -> IntInf.int vector vector
```

`toCols m` extracts the column vectors of `m`.

### <a name="val-isdiagonal"></a>`isDiagonal`

```sml
val isDiagonal : t -> bool
```

`isDiagonal m` returns `true` iff `m` is square and all off-diagonal entries are zero.

**Equivalents** PARI/GP `matisdiagonal`.

## Basic arithmetic and block assembly

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : t -> t
```

`transpose m` returns `m^T`.

**Equivalents** PARI/GP `mattranspose`.

### <a name="val-concatblocks"></a>`concatBlocks`

```sml
val concatBlocks : t vector vector -> t
```

`concatBlocks blocks` assembles a block matrix from a 2D grid of matrices.

**Equivalents** PARI/GP `matconcat`.

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` returns `a + b`.

### <a name="val-submat"></a>`subMat`

```sml
val subMat : t * t -> t
```

`subMat (a, b)` returns `a - b`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg a` returns `-a`.

### <a name="val-scale"></a>`scale`

```sml
val scale : IntInf.int * t -> t
```

`scale (c, a)` returns `c * a`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` returns `a * b`.

### <a name="val-muldiag"></a>`mulDiag`

```sml
val mulDiag : t * IntInf.int vector -> t
```

`mulDiag (a, diagVec)` multiplies `a * diag(diagVec)`.

**Equivalents** PARI/GP `matmuldiagonal`.

### <a name="val-multodiag"></a>`mulToDiag`

```sml
val mulToDiag : t * t -> IntInf.int vector
```

`mulToDiag (a, b)` computes the diagonal vector of `a * b` in `O(m*n)`.

**Equivalents** PARI/GP `matmultodiagonal`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * IntInf.int -> t
```

`pow (a, n)` returns `a^n` for square `a` and `n >= 0`.

### <a name="val-trace"></a>`trace`

```sml
val trace : t -> IntInf.int
```

`trace a` returns the trace of square matrix `a`.

**Equivalents** PARI/GP [`trace`](#val-trace).

## Exact determinants, adjoint, permanent, rank, and polynomials

### <a name="val-det"></a>`det`

```sml
val det : t -> IntInf.int
```

`det a` computes exact `det(a)` via fraction-free Bareiss / CRT modular algorithm.

**Equivalents** PARI/GP `matdet`; FLINT `fmpz_mat_det`.

### <a name="val-detint"></a>`detInt`

```sml
val detInt : t -> IntInf.int
```

`detInt a` computes a multiple of the lattice determinant of `a` via Gauss-Bareiss.

**Equivalents** PARI/GP `matdetint`.

### <a name="val-adjoint"></a>`adjoint`

```sml
val adjoint : t -> t
```

`adjoint a` computes the classical adjugate matrix `adj(a)` with `a * adj(a) = det(a) * I`.

**Equivalents** PARI/GP `matadjoint`.

### <a name="val-permanent"></a>`permanent`

```sml
val permanent : t -> IntInf.int
```

`permanent a` computes the matrix permanent via Ryser's Gray-code algorithm.

**Equivalents** PARI/GP `matpermanent`.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank a` returns the exact rank of `a` over `Q`.

**Equivalents** PARI/GP `matrank`.

### <a name="val-indexrank"></a>`indexRank`

```sml
val indexRank : t -> int vector * int vector
```

`indexRank a` returns `(rowIndices, colIndices)` of a maximal nonsingular submatrix of `a`.

**Equivalents** PARI/GP `matindexrank`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : t -> IntPoly.t
```

`charPoly a` computes `det(x * I - a)` in `Z[x]`.

**Equivalents** PARI/GP `charpoly`; FLINT `fmpz_mat_charpoly`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : t -> IntPoly.t
```

`minPoly a` computes the monic minimal polynomial of `a` in `Z[x]`.

**Equivalents** PARI/GP `minpoly`.

## Hermite Normal Form, Smith Normal Form, integer kernel, and \`matrixqz\`

### <a name="val-hnf"></a>`hnf`

```sml
val hnf : t -> t
```

`hnf a` computes the upper-triangular column Hermite Normal Form `H` of `a` (PARI convention: columns generate the lattice).

**Equivalents** PARI/GP `mathnf`; FLINT `fmpz_mat_hnf`; SymPy `hermite_normal_form`.

### <a name="val-hnfwithtransform"></a>`hnfWithTransform`

```sml
val hnfWithTransform : t -> {h : t, u : t}
```

`hnfWithTransform a` computes `{h, u}` where `a * u = h`, `u` unimodular, and `h` is in column HNF.

**Equivalents** PARI/GP `mathnf(a, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hnfwithtransform.h"></a>`h` | `t` |  |
| <a name="fld-hnfwithtransform.u"></a>`u` | `t` |  |

### <a name="val-hnfmod"></a>`hnfMod`

```sml
val hnfMod : t * IntInf.int -> t
```

`hnfMod (a, detMultiple)` computes column HNF of full-rank `a` using modular HNF modulo `detMultiple`.

**Equivalents** PARI/GP `mathnfmod`.

### <a name="val-hnfmodid"></a>`hnfModId`

```sml
val hnfModId : t * IntInf.int -> t
```

`hnfModId (a, d)` computes column HNF of `[a | d * I]` efficiently.

**Equivalents** PARI/GP `mathnfmodid`.

### <a name="val-snf"></a>`snf`

```sml
val snf : t -> IntInf.int vector
```

`snf a` returns the invariant factors `[d_1, ..., d_n]` (with `d_{i+1} | d_i`, matching PARI's `matsnf`).

**Equivalents** PARI/GP `matsnf`; FLINT `fmpz_mat_snf`.

### <a name="val-snfwithtransforms"></a>`snfWithTransforms`

```sml
val snfWithTransforms : t -> {u : t, v : t, d : IntInf.int vector}
```

`snfWithTransforms a` returns `{u, v, d}` with unimodular `u, v` satisfying `u * a * v = diag(d)`.

**Equivalents** PARI/GP `matsnf(a, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-snfwithtransforms.u"></a>`u` | `t` |  |
| <a name="fld-snfwithtransforms.v"></a>`v` | `t` |  |
| <a name="fld-snfwithtransforms.d"></a>`d` | `IntInf.int vector` |  |

### <a name="val-snfrank"></a>`snfRank`

```sml
val snfRank : IntInf.int vector * int option -> int
```

`snfRank (d, rankOpt)` computes the rank/structure summary from SNF diagonal `d`.

**Equivalents** PARI/GP `snfrank`.

### <a name="val-kerint"></a>`kerInt`

```sml
val kerInt : t -> t
```

`kerInt a` computes an LLL-reduced Z-basis of the integer right kernel `{x in Z^n : a * x = 0}`.

**Equivalents** PARI/GP `matkerint`; FLINT `fmpz_mat_nullspace`.

### <a name="val-matrixqz"></a>`matrixQz`

```sml
val matrixQz : t * IntInf.int -> t
```

`matrixQz (a, p)` modifies integer matrix `a` (`rows >= cols`) so its columns have prime-`p` content saturated.

Modes: `p = 0` saturates all primes; `p = ~1` gives a Z-basis of intersection with `Z^m`; `p = ~2` gives a Z-basis of `Q^m cap Z^m`.

**Equivalents** PARI/GP `matrixqz`.

---

<sub>Generated by runedoc from lib/math/linalg/int\_mat\_sig.sml; do not edit.</sub>

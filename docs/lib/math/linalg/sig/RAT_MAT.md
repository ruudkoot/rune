# signature RAT_MAT

[Linear Algebra](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **RAT_MAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/rat\_mat\_sig.sml](../../../../../lib/math/linalg/rat_mat_sig.sml) |

## Synopsis

```sml
signature RAT_MAT
structure RatMat :> RAT_MAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RatMat`](../str/RatMat.md) |  | [lib/math/linalg/rat\_mat.sml](../../../../../lib/math/linalg/rat_mat.sml) |

Exact dense rational linear algebra over `Q`: Gaussian elimination, kernel,
image, inverse image, intersection, basis supplement, Hilbert matrices,
Frobenius and Hessenberg normal forms, and exact linear solves.

**Equivalents** PARI/GP `matsolve`, `matinverseimage`, `matker`, `matimage`,
`matimagecompl`, `matintersect`, `matsupplement`, `mathilbert`,
`matfrobenius`, `mathess`, `matreduce`, `charpoly`, `minpoly`; FLINT
`fmpq_mat.h`; SageMath `MatrixSpace(QQ)`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Exact arithmetic and subspaces](#exact-arithmetic-and-subspaces)

## Interface

<pre>
signature RAT_MAT =
sig
  eqtype <a href="#type-t">t</a>
  val <a href="#val-fromrows">fromRows</a> : Rational.t vector vector -&gt; t
  val <a href="#val-fromintmat">fromIntMat</a> : IntMat.t -&gt; t
  val <a href="#val-cleardenom">clearDenom</a> : t -&gt; IntMat.t * IntInf.int
  val <a href="#val-identity">identity</a> : int -&gt; t
  val <a href="#val-hilbert">hilbert</a> : int -&gt; t
  val <a href="#val-rows">rows</a> : t -&gt; int
  val <a href="#val-cols">cols</a> : t -&gt; int
  val <a href="#val-sub">sub</a> : t * int * int -&gt; Rational.t
  val <a href="#val-torows">toRows</a> : t -&gt; Rational.t vector vector
  val <a href="#val-transpose">transpose</a> : t -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-submat">subMat</a> : t * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-scale">scale</a> : Rational.t * t -&gt; t
  val <a href="#val-det">det</a> : t -&gt; Rational.t
  val <a href="#val-invopt">invOpt</a> : t -&gt; t option
  val <a href="#val-solveopt">solveOpt</a> : t * t -&gt; t option
  val <a href="#val-inverseimage">inverseImage</a> : t * t -&gt; t option
  val <a href="#val-ker">ker</a> : t -&gt; t
  val <a href="#val-image">image</a> : t -&gt; t
  val <a href="#val-imagecompl">imageCompl</a> : t -&gt; int vector
  val <a href="#val-intersect">intersect</a> : t * t -&gt; t
  val <a href="#val-supplement">supplement</a> : t -&gt; t
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-charpoly">charPoly</a> : t -&gt; RatPoly.t
  val <a href="#val-minpoly">minPoly</a> : t -&gt; RatPoly.t
  val <a href="#val-frobenius">frobenius</a> : t -&gt; {<a href="#fld-frobenius.form">form</a> : t, <a href="#fld-frobenius.basis">basis</a> : t, <a href="#fld-frobenius.invariantfactors">invariantFactors</a> : RatPoly.t list}
  val <a href="#val-hessenberg">hessenberg</a> : t -&gt; t
end
</pre>

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable exact `m`\-by-`n` rational matrix stored row-major.

## Construction and inspection

### <a name="val-fromrows"></a>`fromRows`

```sml
val fromRows : Rational.t vector vector -> t
```

`fromRows rows` builds a validated rectangular rational matrix.

### <a name="val-fromintmat"></a>`fromIntMat`

```sml
val fromIntMat : IntMat.t -> t
```

`fromIntMat m` embeds [`IntMat.t`](../sig/INT_MAT.md#type-t) into `Q^{r x c}`.

### <a name="val-cleardenom"></a>`clearDenom`

```sml
val clearDenom : t -> IntMat.t * IntInf.int
```

`clearDenom m` returns `(intMat, denom)` with `m = (1/denom) * intMat`, `denom > 0`.

### <a name="val-identity"></a>`identity`

```sml
val identity : int -> t
```

`identity n` returns the `n`\-by-`n` rational identity matrix.

### <a name="val-hilbert"></a>`hilbert`

```sml
val hilbert : int -> t
```

`hilbert n` returns the exact `n`\-by-`n` Hilbert matrix `H_{i,j} = 1/(i + j + 1)`.

**Equivalents** PARI/GP `mathilbert`; FLINT `fmpq_mat_hilbert_matrix`.

### <a name="val-rows"></a>`rows`

```sml
val rows : t -> int
```

`rows m` returns the row count.

### <a name="val-cols"></a>`cols`

```sml
val cols : t -> int
```

`cols m` returns the column count.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * int * int -> Rational.t
```

`sub (m, i, j)` returns entry `(i, j)`.

### <a name="val-torows"></a>`toRows`

```sml
val toRows : t -> Rational.t vector vector
```

`toRows m` extracts the rows of `m`.

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : t -> t
```

`transpose m` returns `m^T`.

## Exact arithmetic and subspaces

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

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` returns `a * b`.

### <a name="val-scale"></a>`scale`

```sml
val scale : Rational.t * t -> t
```

`scale (c, a)` returns `c * a`.

### <a name="val-det"></a>`det`

```sml
val det : t -> Rational.t
```

`det a` computes exact `det(a)` in `Q`.

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : t -> t option
```

`invOpt a` computes exact `a^(-1)` in `Q`, or `NONE` if singular.

### <a name="val-solveopt"></a>`solveOpt`

```sml
val solveOpt : t * t -> t option
```

`solveOpt (a, b)` solves `a * X = b` for nonsingular square `a`, or `NONE` if singular.

**Equivalents** PARI/GP `matsolve`; FLINT `fmpq_mat_solve_dixon`.

### <a name="val-inverseimage"></a>`inverseImage`

```sml
val inverseImage : t * t -> t option
```

`inverseImage (a, b)` finds one `X` with `a * X = b` for arbitrary rectangular `a`, or `NONE` if inconsistent.

**Equivalents** PARI/GP `matinverseimage`.

### <a name="val-ker"></a>`ker`

```sml
val ker : t -> t
```

`ker a` returns a matrix whose columns form a basis of `ker(a)`.

**Equivalents** PARI/GP `matker`.

### <a name="val-image"></a>`image`

```sml
val image : t -> t
```

`image a` returns a matrix whose columns form a basis of `im(a)`.

**Equivalents** PARI/GP `matimage`.

### <a name="val-imagecompl"></a>`imageCompl`

```sml
val imageCompl : t -> int vector
```

`imageCompl a` returns the column indices of a basis of a complement of `im(a)`.

**Equivalents** PARI/GP `matimagecompl`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : t * t -> t
```

`intersect (a, b)` returns a basis of `im(a) cap im(b)`.

**Equivalents** PARI/GP `matintersect`.

### <a name="val-supplement"></a>`supplement`

```sml
val supplement : t -> t
```

`supplement a` extends linearly independent columns of `a` to an invertible square matrix.

**Equivalents** PARI/GP `matsupplement`.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank a` returns `rank(a)`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : t -> RatPoly.t
```

`charPoly a` computes `det(x * I - a)` in `Q[x]`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : t -> RatPoly.t
```

`minPoly a` computes the monic minimal polynomial of `a` in `Q[x]`.

### <a name="val-frobenius"></a>`frobenius`

```sml
val frobenius : t -> {form : t, basis : t, invariantFactors : RatPoly.t list}
```

`frobenius a` returns `{form, basis, blocks}` giving the rational canonical (Frobenius) normal form of `a`.

**Equivalents** PARI/GP `matfrobenius`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frobenius.form"></a>`form` | `t` |  |
| <a name="fld-frobenius.basis"></a>`basis` | `t` |  |
| <a name="fld-frobenius.invariantfactors"></a>`invariantFactors` | `RatPoly.t list` |  |

### <a name="val-hessenberg"></a>`hessenberg`

```sml
val hessenberg : t -> t
```

`hessenberg a` reduces `a` to upper Hessenberg form via exact similarity transforms.

**Equivalents** PARI/GP `mathess`.

---

<sub>Generated by runedoc from lib/math/linalg/rat\_mat\_sig.sml; do not edit.</sub>

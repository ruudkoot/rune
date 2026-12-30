# signature RAT_MAT

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **RAT_MAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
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

Exact dense rational linear algebra over `Q` following Rune's global Magma/GAP
row-vector convention: RREF with transform (`transform * A = echelon`), left
kernel (`{v : v * A = 0}`), row space ([`image`](#val-image)), left linear solves
(`X * A = B`), Jordan/Frobenius/PrimaryRational/Hessenberg normal forms,
Kronecker/direct-sum/Pfaffian, and explicit right-action helpers.

**Equivalents** Magma `EchelonForm`, `Kernel`, `Image`, `Solution`,
`FrobeniusForm`, `JordanForm`, `PrimaryRationalForm`, `Pfaffian`;
PARI/GP `matsolve`, `matker`, `matimage`, `matfrobenius`, `mathess`;
FLINT `fmpq_mat.h`; SageMath `MatrixSpace(QQ)`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Exact arithmetic, RREF, and row-vector subspaces](#exact-arithmetic-rref-and-row-vector-subspaces) &middot;
[Normal forms](#normal-forms)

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
  val <a href="#val-directsum">directSum</a> : t list -&gt; t
  val <a href="#val-kronecker">kronecker</a> : t * t -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-submat">subMat</a> : t * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-scale">scale</a> : Rational.t * t -&gt; t
  val <a href="#val-det">det</a> : t -&gt; Rational.t
  val <a href="#val-pfaffian">pfaffian</a> : t -&gt; Rational.t
  val <a href="#val-invopt">invOpt</a> : t -&gt; t option
  val <a href="#val-echelonform">echelonForm</a> : t -&gt; {<a href="#fld-echelonform.echelon">echelon</a> : t, <a href="#fld-echelonform.transform">transform</a> : t, <a href="#fld-echelonform.pivots">pivots</a> : int vector, <a href="#fld-echelonform.rank">rank</a> : int}
  val <a href="#val-solveopt">solveOpt</a> : t * t -&gt; t option
  val <a href="#val-solverightopt">solveRightOpt</a> : t * t -&gt; t option
  val <a href="#val-inverseimage">inverseImage</a> : t * t -&gt; t option
  val <a href="#val-ker">ker</a> : t -&gt; t
  val <a href="#val-rightker">rightKer</a> : t -&gt; t
  val <a href="#val-image">image</a> : t -&gt; t
  val <a href="#val-colspace">colSpace</a> : t -&gt; t
  val <a href="#val-imagecompl">imageCompl</a> : t -&gt; int vector
  val <a href="#val-intersect">intersect</a> : t * t -&gt; t
  val <a href="#val-supplement">supplement</a> : t -&gt; t
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-charpoly">charPoly</a> : t -&gt; RatPoly.t
  val <a href="#val-minpoly">minPoly</a> : t -&gt; RatPoly.t
  val <a href="#val-frobenius">frobenius</a> : t -&gt; {<a href="#fld-frobenius.form">form</a> : t, <a href="#fld-frobenius.basis">basis</a> : t, <a href="#fld-frobenius.invariantfactors">invariantFactors</a> : RatPoly.t list}
  val <a href="#val-primaryrationalform">primaryRationalForm</a> : t -&gt; {<a href="#fld-primaryrationalform.form">form</a> : t, <a href="#fld-primaryrationalform.basis">basis</a> : t, <a href="#fld-primaryrationalform.elementarydivisors">elementaryDivisors</a> : (RatPoly.t * int) list}
  val <a href="#val-jordanformopt">jordanFormOpt</a> : t -&gt; {<a href="#fld-jordanformopt.form">form</a> : t, <a href="#fld-jordanformopt.basis">basis</a> : t, <a href="#fld-jordanformopt.blocks">blocks</a> : (Rational.t * int) list} option
  val <a href="#val-hessenberg">hessenberg</a> : t -&gt; t
end
</pre>

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable exact `m`\-by-`n` rational matrix stored row-major (0-based indexing).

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

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : t list -> t
```

`directSum mats` forms the block-diagonal direct sum of `mats`.

### <a name="val-kronecker"></a>`kronecker`

```sml
val kronecker : t * t -> t
```

`kronecker (a, b)` computes the Kronecker tensor product `a (x) b`.

## Exact arithmetic, RREF, and row-vector subspaces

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

### <a name="val-pfaffian"></a>`pfaffian`

```sml
val pfaffian : t -> Rational.t
```

`pfaffian a` computes the exact Pfaffian of skew-symmetric square rational matrix `a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a` is not skew-symmetric.

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : t -> t option
```

`invOpt a` computes exact `a^(-1)` in `Q`, or `NONE` if singular.

### <a name="val-echelonform"></a>`echelonForm`

```sml
val echelonForm : t -> {echelon : t, transform : t, pivots : int vector, rank : int}
```

`echelonForm a` computes reduced row echelon form `{echelon, transform, pivots, rank}` with `transform * a = echelon`.

**Equivalents** Magma `EchelonForm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-echelonform.echelon"></a>`echelon` | `t` |  |
| <a name="fld-echelonform.transform"></a>`transform` | `t` |  |
| <a name="fld-echelonform.pivots"></a>`pivots` | `int vector` |  |
| <a name="fld-echelonform.rank"></a>`rank` | `int` |  |

### <a name="val-solveopt"></a>`solveOpt`

```sml
val solveOpt : t * t -> t option
```

`solveOpt (a, b)` solves `X * a = b` (Magma left-solution convention) for nonsingular square `a`, or `NONE`.

**Equivalents** Magma `Solution`.

### <a name="val-solverightopt"></a>`solveRightOpt`

```sml
val solveRightOpt : t * t -> t option
```

`solveRightOpt (a, b)` solves `a * X = b` for nonsingular square `a`, or `NONE` (explicit PARI helper).

**Equivalents** PARI/GP `matsolve`.

### <a name="val-inverseimage"></a>`inverseImage`

```sml
val inverseImage : t * t -> t option
```

`inverseImage (a, b)` finds one `X` with `X * a = b` for arbitrary rectangular `a`, or `NONE` if inconsistent.

**Equivalents** Magma `Solution`.

### <a name="val-ker"></a>`ker`

```sml
val ker : t -> t
```

`ker a` returns a matrix whose rows form a basis of the left kernel `{v : v * a = 0}`.

**Equivalents** Magma `Kernel`, `NullspaceMatrix`.

### <a name="val-rightker"></a>`rightKer`

```sml
val rightKer : t -> t
```

`rightKer a` returns a matrix whose columns form a basis of the right kernel `{x : a * x = 0}` (explicit PARI helper).

**Equivalents** PARI/GP `matker`.

### <a name="val-image"></a>`image`

```sml
val image : t -> t
```

`image a` returns a matrix whose rows form a basis of the row space `im(v |-> v * a)`.

**Equivalents** Magma `Image`, `RowSpace`.

### <a name="val-colspace"></a>`colSpace`

```sml
val colSpace : t -> t
```

`colSpace a` returns a matrix whose columns form a basis of the column space `im(x |-> a * x)` (explicit PARI helper).

**Equivalents** PARI/GP `matimage`.

### <a name="val-imagecompl"></a>`imageCompl`

```sml
val imageCompl : t -> int vector
```

`imageCompl a` returns the pivot-complement indices for a complement of the row space of `a`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : t * t -> t
```

`intersect (a, b)` returns a row basis of `rowSpace(a) cap rowSpace(b)`.

**Equivalents** Magma `meet` on subspaces; PARI/GP `matintersect` (on rows).

### <a name="val-supplement"></a>`supplement`

```sml
val supplement : t -> t
```

`supplement a` extends linearly independent rows of `a` to an invertible square matrix.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank a` returns `rank(a)`.

## Normal forms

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

`frobenius a` returns `{form, basis, invariantFactors}` with `basis * a * basis^-1 = form` (rational canonical form).

**Equivalents** Magma `FrobeniusForm`; PARI/GP `matfrobenius`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frobenius.form"></a>`form` | `t` |  |
| <a name="fld-frobenius.basis"></a>`basis` | `t` |  |
| <a name="fld-frobenius.invariantfactors"></a>`invariantFactors` | `RatPoly.t list` |  |

### <a name="val-primaryrationalform"></a>`primaryRationalForm`

```sml
val primaryRationalForm : t -> {form : t, basis : t, elementaryDivisors : (RatPoly.t * int) list}
```

`primaryRationalForm a` returns the primary rational (Weierstrass) canonical form `{form, basis, elementaryDivisors}` over `Q`.

**Equivalents** Magma `PrimaryRationalForm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-primaryrationalform.form"></a>`form` | `t` |  |
| <a name="fld-primaryrationalform.basis"></a>`basis` | `t` |  |
| <a name="fld-primaryrationalform.elementarydivisors"></a>`elementaryDivisors` | `(RatPoly.t * int) list` |  |

### <a name="val-jordanformopt"></a>`jordanFormOpt`

```sml
val jordanFormOpt : t -> {form : t, basis : t, blocks : (Rational.t * int) list} option
```

`jordanFormOpt a` returns `SOME {form, basis, blocks}` if all eigenvalues of `a` lie in `Q`, else `NONE`.

**Equivalents** Magma `JordanForm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jordanformopt.form"></a>`form` | `t` |  |
| <a name="fld-jordanformopt.basis"></a>`basis` | `t` |  |
| <a name="fld-jordanformopt.blocks"></a>`blocks` | `(Rational.t * int) list` |  |

### <a name="val-hessenberg"></a>`hessenberg`

```sml
val hessenberg : t -> t
```

`hessenberg a` reduces `a` to upper Hessenberg form via exact similarity transforms.

**Equivalents** PARI/GP `mathess`.

---

<sub>Generated by runedoc from lib/math/linalg/rat\_mat\_sig.sml; do not edit.</sub>

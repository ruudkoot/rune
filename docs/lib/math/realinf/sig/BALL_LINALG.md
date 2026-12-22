# signature BALL_LINALG

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **BALL_LINALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 61 of 61 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/ball\_linalg\_sig.sml](../../../../../lib/math/realinf/ball_linalg_sig.sml) |

## Synopsis

```sml
signature BALL_LINALG
structure BallLinAlg :> BALL_LINALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BallLinAlg`](../str/BallLinAlg.md) |  | [lib/math/realinf/ball\_linalg.sml](../../../../../lib/math/realinf/ball_linalg.sml) |

Certified arbitrary-precision real and complex dense linear algebra, plus
arbitrary-precision LLL lattice reduction and PSLQ integer-relation finding.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Real dense matrices](#real-dense-matrices) &middot;
[Complex dense matrices](#complex-dense-matrices) &middot;
[Arbitrary-precision lattice reduction and integer relations](#arbitrary-precision-lattice-reduction-and-integer-relations)

## Interface

<pre>
signature BALL_LINALG =
sig
  type <a href="#type-real_mat">real_mat</a>
  type <a href="#type-complex_mat">complex_mat</a>
  exception <a href="#exn-linalgerror">LinAlgError</a> of string
  val <a href="#val-maxmatrixdim">maxMatrixDim</a> : int
  val <a href="#val-realfromrows">realFromRows</a> : RealBall.t vector vector -&gt; real_mat
  val <a href="#val-realfromlists">realFromLists</a> : RealBall.t list list -&gt; real_mat
  val <a href="#val-realmat">realMat</a> : RealBall.t list list -&gt; real_mat
  val <a href="#val-realidentity">realIdentity</a> : int -&gt; real_mat
  val <a href="#val-realzero">realZero</a> : int * int -&gt; real_mat
  val <a href="#val-realrows">realRows</a> : real_mat -&gt; int
  val <a href="#val-realcols">realCols</a> : real_mat -&gt; int
  val <a href="#val-realsub">realSub</a> : real_mat * int * int -&gt; RealBall.t
  val <a href="#val-realtolists">realToLists</a> : real_mat -&gt; RealBall.t list list
  val <a href="#val-realtranspose">realTranspose</a> : real_mat -&gt; real_mat
  val <a href="#val-realfrobeniusnorm">realFrobeniusNorm</a> : int -&gt; real_mat -&gt; RealBall.t
  val <a href="#val-realinfnorm">realInfNorm</a> : int -&gt; real_mat -&gt; RealBall.t
  val <a href="#val-realadd">realAdd</a> : int -&gt; real_mat * real_mat -&gt; real_mat
  val <a href="#val-realsubmat">realSubMat</a> : int -&gt; real_mat * real_mat -&gt; real_mat
  val <a href="#val-realscale">realScale</a> : int -&gt; RealBall.t * real_mat -&gt; real_mat
  val <a href="#val-realmul">realMul</a> : int -&gt; real_mat * real_mat -&gt; real_mat
  val <a href="#val-realpow">realPow</a> : int -&gt; real_mat * int -&gt; real_mat
  val <a href="#val-realtrace">realTrace</a> : int -&gt; real_mat -&gt; RealBall.t
  val <a href="#val-reallu">realLu</a> : int -&gt; real_mat -&gt; {<a href="#fld-reallu.perm">perm</a> : int list, <a href="#fld-reallu.l">l</a> : real_mat, <a href="#fld-reallu.u">u</a> : real_mat, <a href="#fld-reallu.sign">sign</a> : int} option
  val <a href="#val-realsolve">realSolve</a> : int -&gt; real_mat * real_mat -&gt; real_mat option
  val <a href="#val-realinv">realInv</a> : int -&gt; real_mat -&gt; real_mat option
  val <a href="#val-realdet">realDet</a> : int -&gt; real_mat -&gt; RealBall.t
  val <a href="#val-realcharpoly">realCharPoly</a> : int -&gt; real_mat -&gt; BallSeries.real_series
  val <a href="#val-realqr">realQr</a> : int -&gt; real_mat -&gt; {<a href="#fld-realqr.q">q</a> : real_mat, <a href="#fld-realqr.r">r</a> : real_mat}
  val <a href="#val-realcholesky">realCholesky</a> : int -&gt; real_mat -&gt; real_mat option
  val <a href="#val-realexpmat">realExpMat</a> : int -&gt; real_mat -&gt; real_mat
  val <a href="#val-realeigenvaluessym">realEigenvaluesSym</a> : int -&gt; real_mat -&gt; RealBall.t list
  val <a href="#val-complexfromrows">complexFromRows</a> : ComplexBall.t vector vector -&gt; complex_mat
  val <a href="#val-complexfromlists">complexFromLists</a> : ComplexBall.t list list -&gt; complex_mat
  val <a href="#val-complexmat">complexMat</a> : ComplexBall.t list list -&gt; complex_mat
  val <a href="#val-complexidentity">complexIdentity</a> : int -&gt; complex_mat
  val <a href="#val-complexzero">complexZero</a> : int * int -&gt; complex_mat
  val <a href="#val-complexrows">complexRows</a> : complex_mat -&gt; int
  val <a href="#val-complexcols">complexCols</a> : complex_mat -&gt; int
  val <a href="#val-complexsub">complexSub</a> : complex_mat * int * int -&gt; ComplexBall.t
  val <a href="#val-complextolists">complexToLists</a> : complex_mat -&gt; ComplexBall.t list list
  val <a href="#val-complextranspose">complexTranspose</a> : complex_mat -&gt; complex_mat
  val <a href="#val-complexconjtranspose">complexConjTranspose</a> : complex_mat -&gt; complex_mat
  val <a href="#val-complexfrobeniusnorm">complexFrobeniusNorm</a> : int -&gt; complex_mat -&gt; RealBall.t
  val <a href="#val-complexinfnorm">complexInfNorm</a> : int -&gt; complex_mat -&gt; RealBall.t
  val <a href="#val-complexadd">complexAdd</a> : int -&gt; complex_mat * complex_mat -&gt; complex_mat
  val <a href="#val-complexsubmat">complexSubMat</a> : int -&gt; complex_mat * complex_mat -&gt; complex_mat
  val <a href="#val-complexscale">complexScale</a> : int -&gt; ComplexBall.t * complex_mat -&gt; complex_mat
  val <a href="#val-complexmul">complexMul</a> : int -&gt; complex_mat * complex_mat -&gt; complex_mat
  val <a href="#val-complexpow">complexPow</a> : int -&gt; complex_mat * int -&gt; complex_mat
  val <a href="#val-complextrace">complexTrace</a> : int -&gt; complex_mat -&gt; ComplexBall.t
  val <a href="#val-complexlu">complexLu</a> : int -&gt; complex_mat -&gt; {<a href="#fld-complexlu.perm">perm</a> : int list, <a href="#fld-complexlu.l">l</a> : complex_mat, <a href="#fld-complexlu.u">u</a> : complex_mat, <a href="#fld-complexlu.sign">sign</a> : int} option
  val <a href="#val-complexsolve">complexSolve</a> : int -&gt; complex_mat * complex_mat -&gt; complex_mat option
  val <a href="#val-complexinv">complexInv</a> : int -&gt; complex_mat -&gt; complex_mat option
  val <a href="#val-complexdet">complexDet</a> : int -&gt; complex_mat -&gt; ComplexBall.t
  val <a href="#val-complexcharpoly">complexCharPoly</a> : int -&gt; complex_mat -&gt; BallSeries.complex_series
  val <a href="#val-complexqr">complexQr</a> : int -&gt; complex_mat -&gt; {<a href="#fld-complexqr.q">q</a> : complex_mat, <a href="#fld-complexqr.r">r</a> : complex_mat}
  val <a href="#val-complexcholesky">complexCholesky</a> : int -&gt; complex_mat -&gt; complex_mat option
  val <a href="#val-complexexpmat">complexExpMat</a> : int -&gt; complex_mat -&gt; complex_mat
  val <a href="#val-complexeigenvalues">complexEigenvalues</a> : int -&gt; complex_mat -&gt; ComplexBall.t list
  val <a href="#val-lllreduce">lllReduce</a> : {<a href="#fld-lllreduce.prec">prec</a> : int, <a href="#fld-lllreduce.delta">delta</a> : Rational.t} -&gt; IntInf.int list list -&gt; IntInf.int list list
  val <a href="#val-pslq">pslq</a> : {<a href="#fld-pslq.prec">prec</a> : int, <a href="#fld-pslq.maxsteps">maxSteps</a> : int, <a href="#fld-pslq.maxcoeffbits">maxCoeffBits</a> : int} -&gt; RealBall.t list -&gt; IntInf.int list option
end
</pre>

## Types and exceptions

### <a name="type-real_mat"></a>`real_mat`

```sml
type real_mat
```

Certified dense matrix over [`RealBall.t`](../sig/REAL_BALL.md#type-t).

### <a name="type-complex_mat"></a>`complex_mat`

```sml
type complex_mat
```

Certified dense matrix over [`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t).

### <a name="exn-linalgerror"></a>`LinAlgError`

```sml
exception LinAlgError of string
```

Raised on dimension mismatch, out-of-bounds indices, or [`maxMatrixDim`](#val-maxmatrixdim) budget exceeded.

### <a name="val-maxmatrixdim"></a>`maxMatrixDim`

```sml
val maxMatrixDim : int
```

Default maximum matrix dimension (`512`) to prevent quadratic/cubic DoS allocation.

## Real dense matrices

### <a name="val-realfromrows"></a>`realFromRows`

```sml
val realFromRows : RealBall.t vector vector -> real_mat
```

`realFromRows rows` constructs a real ball matrix from a non-empty vector of equal-length row vectors.

**Raises** [`LinAlgError`](#exn-linalgerror) on empty input, ragged rows, or dimension exceeding [`maxMatrixDim`](#val-maxmatrixdim).

**Example** `realRows (realFromRows (Vector.fromList [Vector.fromList [RealBall.one, RealBall.zero]])) = 1`

### <a name="val-realfromlists"></a>`realFromLists`

```sml
val realFromLists : RealBall.t list list -> real_mat
```

`realFromLists rows` constructs a real ball matrix from non-empty rectangular row lists.

**Raises** [`LinAlgError`](#exn-linalgerror) on empty input, ragged rows, or dimension exceeding [`maxMatrixDim`](#val-maxmatrixdim).

**Example** `realRows (realFromLists [[RealBall.one, RealBall.zero]]) = 1`

### <a name="val-realmat"></a>`realMat`

```sml
val realMat : RealBall.t list list -> real_mat
```

`realMat rows` constructs a real ball matrix from non-empty rectangular row lists ([`realFromLists`](#val-realfromlists)).

**Raises** [`LinAlgError`](#exn-linalgerror) on empty input, ragged rows, or dimension exceeding [`maxMatrixDim`](#val-maxmatrixdim).

**Example** `realRows (realIdentity 3) = 3 andalso realCols (realIdentity 3) = 3`

### <a name="val-realidentity"></a>`realIdentity`

```sml
val realIdentity : int -> real_mat
```

`realIdentity n` constructs the `n x n` exact real identity matrix.

### <a name="val-realzero"></a>`realZero`

```sml
val realZero : int * int -> real_mat
```

`realZero (m, n)` constructs the `m x n` exact zero matrix.

### <a name="val-realrows"></a>`realRows`

```sml
val realRows : real_mat -> int
```

`realRows a` returns the number of rows of `a`.

### <a name="val-realcols"></a>`realCols`

```sml
val realCols : real_mat -> int
```

`realCols a` returns the number of columns of `a`.

### <a name="val-realsub"></a>`realSub`

```sml
val realSub : real_mat * int * int -> RealBall.t
```

`realSub (a, r, c)` returns entry `(r, c)` of `a` (0-indexed).

**Raises** [`LinAlgError`](#exn-linalgerror) if `(r, c)` is out of bounds.

### <a name="val-realtolists"></a>`realToLists`

```sml
val realToLists : real_mat -> RealBall.t list list
```

`realToLists a` extracts the row-major entries of `a`.

### <a name="val-realtranspose"></a>`realTranspose`

```sml
val realTranspose : real_mat -> real_mat
```

`realTranspose a` returns the transpose `a^T`.

### <a name="val-realfrobeniusnorm"></a>`realFrobeniusNorm`

```sml
val realFrobeniusNorm : int -> real_mat -> RealBall.t
```

`realFrobeniusNorm prec a` computes a certified enclosure of the Frobenius norm `||a||_F`.

### <a name="val-realinfnorm"></a>`realInfNorm`

```sml
val realInfNorm : int -> real_mat -> RealBall.t
```

`realInfNorm prec a` computes a certified enclosure of the infinity operator norm `||a||_inf`.

### <a name="val-realadd"></a>`realAdd`

```sml
val realAdd : int -> real_mat * real_mat -> real_mat
```

`realAdd prec (a, b)` computes `a + b`.

### <a name="val-realsubmat"></a>`realSubMat`

```sml
val realSubMat : int -> real_mat * real_mat -> real_mat
```

`realSubMat prec (a, b)` computes `a - b`.

### <a name="val-realscale"></a>`realScale`

```sml
val realScale : int -> RealBall.t * real_mat -> real_mat
```

`realScale prec (s, a)` scales every entry of `a` by `s`.

### <a name="val-realmul"></a>`realMul`

```sml
val realMul : int -> real_mat * real_mat -> real_mat
```

`realMul prec (a, b)` computes the certified matrix product `a * b`.

### <a name="val-realpow"></a>`realPow`

```sml
val realPow : int -> real_mat * int -> real_mat
```

`realPow prec (a, n)` computes `a^n` for square `a` and `n >= 0`.

### <a name="val-realtrace"></a>`realTrace`

```sml
val realTrace : int -> real_mat -> RealBall.t
```

`realTrace prec a` computes the trace of square matrix `a`.

### <a name="val-reallu"></a>`realLu`

```sml
val realLu : int -> real_mat -> {perm : int list, l : real_mat, u : real_mat, sign : int} option
```

`realLu prec a` computes partial-pivot `P * a = L * U`, or `NONE` if a pivot cannot be proven nonzero.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reallu.perm"></a>`perm` | `int list` |  |
| <a name="fld-reallu.l"></a>`l` | `real_mat` |  |
| <a name="fld-reallu.u"></a>`u` | `real_mat` |  |
| <a name="fld-reallu.sign"></a>`sign` | `int` |  |

### <a name="val-realsolve"></a>`realSolve`

```sml
val realSolve : int -> real_mat * real_mat -> real_mat option
```

`realSolve prec (a, b)` solves `a * X = b` via Rump's verified Krawczyk residual refinement, or `NONE`.

### <a name="val-realinv"></a>`realInv`

```sml
val realInv : int -> real_mat -> real_mat option
```

`realInv prec a` computes the verified inverse `a^(-1)`, or `NONE` if nonsingularity cannot be certified.

### <a name="val-realdet"></a>`realDet`

```sml
val realDet : int -> real_mat -> RealBall.t
```

`realDet prec a` computes a certified enclosure of `det(a)`.

### <a name="val-realcharpoly"></a>`realCharPoly`

```sml
val realCharPoly : int -> real_mat -> BallSeries.real_series
```

`realCharPoly prec a` computes the characteristic polynomial `det(x * I - a)` as a [`BallSeries.real_series`](../sig/BALL_SERIES.md#type-real_series).

### <a name="val-realqr"></a>`realQr`

```sml
val realQr : int -> real_mat -> {q : real_mat, r : real_mat}
```

`realQr prec a` computes certified Householder factorization `a = Q * R`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-realqr.q"></a>`q` | `real_mat` |  |
| <a name="fld-realqr.r"></a>`r` | `real_mat` |  |

### <a name="val-realcholesky"></a>`realCholesky`

```sml
val realCholesky : int -> real_mat -> real_mat option
```

`realCholesky prec a` computes lower-triangular `L` with `a = L * L^T`, or `NONE` if not provably SPD.

### <a name="val-realexpmat"></a>`realExpMat`

```sml
val realExpMat : int -> real_mat -> real_mat
```

`realExpMat prec a` computes the certified matrix exponential `exp(a)` via scaling and squaring.

### <a name="val-realeigenvaluessym"></a>`realEigenvaluesSym`

```sml
val realEigenvaluesSym : int -> real_mat -> RealBall.t list
```

`realEigenvaluesSym prec a` computes certified enclosures of all eigenvalues of symmetric matrix `a`.

## Complex dense matrices

### <a name="val-complexfromrows"></a>`complexFromRows`

```sml
val complexFromRows : ComplexBall.t vector vector -> complex_mat
```

`complexFromRows rows` constructs a complex ball matrix from a non-empty vector of equal-length row vectors.

**Raises** [`LinAlgError`](#exn-linalgerror) on empty input, ragged rows, or dimension exceeding [`maxMatrixDim`](#val-maxmatrixdim).

### <a name="val-complexfromlists"></a>`complexFromLists`

```sml
val complexFromLists : ComplexBall.t list list -> complex_mat
```

`complexFromLists rows` constructs a complex ball matrix from non-empty rectangular row lists.

### <a name="val-complexmat"></a>`complexMat`

```sml
val complexMat : ComplexBall.t list list -> complex_mat
```

`complexMat rows` constructs a complex ball matrix from non-empty rectangular row lists ([`complexFromLists`](#val-complexfromlists)).

### <a name="val-complexidentity"></a>`complexIdentity`

```sml
val complexIdentity : int -> complex_mat
```

`complexIdentity n` constructs the `n x n` exact complex identity matrix.

### <a name="val-complexzero"></a>`complexZero`

```sml
val complexZero : int * int -> complex_mat
```

`complexZero (m, n)` constructs the `m x n` exact complex zero matrix.

### <a name="val-complexrows"></a>`complexRows`

```sml
val complexRows : complex_mat -> int
```

`complexRows a` returns the number of rows of `a`.

### <a name="val-complexcols"></a>`complexCols`

```sml
val complexCols : complex_mat -> int
```

`complexCols a` returns the number of columns of `a`.

### <a name="val-complexsub"></a>`complexSub`

```sml
val complexSub : complex_mat * int * int -> ComplexBall.t
```

`complexSub (a, r, c)` returns entry `(r, c)` of `a` (0-indexed).

### <a name="val-complextolists"></a>`complexToLists`

```sml
val complexToLists : complex_mat -> ComplexBall.t list list
```

`complexToLists a` extracts the row-major entries of `a`.

### <a name="val-complextranspose"></a>`complexTranspose`

```sml
val complexTranspose : complex_mat -> complex_mat
```

`complexTranspose a` returns the transpose `a^T`.

### <a name="val-complexconjtranspose"></a>`complexConjTranspose`

```sml
val complexConjTranspose : complex_mat -> complex_mat
```

`complexConjTranspose a` returns the Hermitian conjugate transpose `a^H`.

### <a name="val-complexfrobeniusnorm"></a>`complexFrobeniusNorm`

```sml
val complexFrobeniusNorm : int -> complex_mat -> RealBall.t
```

`complexFrobeniusNorm prec a` computes a certified enclosure of `||a||_F`.

### <a name="val-complexinfnorm"></a>`complexInfNorm`

```sml
val complexInfNorm : int -> complex_mat -> RealBall.t
```

`complexInfNorm prec a` computes a certified enclosure of `||a||_inf`.

### <a name="val-complexadd"></a>`complexAdd`

```sml
val complexAdd : int -> complex_mat * complex_mat -> complex_mat
```

`complexAdd prec (a, b)` computes `a + b`.

### <a name="val-complexsubmat"></a>`complexSubMat`

```sml
val complexSubMat : int -> complex_mat * complex_mat -> complex_mat
```

`complexSubMat prec (a, b)` computes `a - b`.

### <a name="val-complexscale"></a>`complexScale`

```sml
val complexScale : int -> ComplexBall.t * complex_mat -> complex_mat
```

`complexScale prec (s, a)` scales every entry of `a` by `s`.

### <a name="val-complexmul"></a>`complexMul`

```sml
val complexMul : int -> complex_mat * complex_mat -> complex_mat
```

`complexMul prec (a, b)` computes the certified complex matrix product `a * b`.

### <a name="val-complexpow"></a>`complexPow`

```sml
val complexPow : int -> complex_mat * int -> complex_mat
```

`complexPow prec (a, n)` computes `a^n` for square `a` and `n >= 0`.

### <a name="val-complextrace"></a>`complexTrace`

```sml
val complexTrace : int -> complex_mat -> ComplexBall.t
```

`complexTrace prec a` computes the trace of square matrix `a`.

### <a name="val-complexlu"></a>`complexLu`

```sml
val complexLu : int -> complex_mat -> {perm : int list, l : complex_mat, u : complex_mat, sign : int} option
```

`complexLu prec a` computes partial-pivot `P * a = L * U`, or `NONE` if a pivot cannot be proven nonzero.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complexlu.perm"></a>`perm` | `int list` |  |
| <a name="fld-complexlu.l"></a>`l` | `complex_mat` |  |
| <a name="fld-complexlu.u"></a>`u` | `complex_mat` |  |
| <a name="fld-complexlu.sign"></a>`sign` | `int` |  |

### <a name="val-complexsolve"></a>`complexSolve`

```sml
val complexSolve : int -> complex_mat * complex_mat -> complex_mat option
```

`complexSolve prec (a, b)` solves `a * X = b` via Rump's verified Krawczyk residual refinement, or `NONE`.

### <a name="val-complexinv"></a>`complexInv`

```sml
val complexInv : int -> complex_mat -> complex_mat option
```

`complexInv prec a` computes the verified inverse `a^(-1)`, or `NONE`.

### <a name="val-complexdet"></a>`complexDet`

```sml
val complexDet : int -> complex_mat -> ComplexBall.t
```

`complexDet prec a` computes a certified enclosure of `det(a)`.

### <a name="val-complexcharpoly"></a>`complexCharPoly`

```sml
val complexCharPoly : int -> complex_mat -> BallSeries.complex_series
```

`complexCharPoly prec a` computes `det(z * I - a)` as a [`BallSeries.complex_series`](../sig/BALL_SERIES.md#type-complex_series).

### <a name="val-complexqr"></a>`complexQr`

```sml
val complexQr : int -> complex_mat -> {q : complex_mat, r : complex_mat}
```

`complexQr prec a` computes certified complex Householder factorization `a = Q * R`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complexqr.q"></a>`q` | `complex_mat` |  |
| <a name="fld-complexqr.r"></a>`r` | `complex_mat` |  |

### <a name="val-complexcholesky"></a>`complexCholesky`

```sml
val complexCholesky : int -> complex_mat -> complex_mat option
```

`complexCholesky prec a` computes lower-triangular `L` with `a = L * L^H`, or `NONE` if not provably HPD.

### <a name="val-complexexpmat"></a>`complexExpMat`

```sml
val complexExpMat : int -> complex_mat -> complex_mat
```

`complexExpMat prec a` computes the certified complex matrix exponential `exp(a)`.

### <a name="val-complexeigenvalues"></a>`complexEigenvalues`

```sml
val complexEigenvalues : int -> complex_mat -> ComplexBall.t list
```

`complexEigenvalues prec a` computes certified eigenvalue enclosures of square matrix `a`.

## Arbitrary-precision lattice reduction and integer relations

### <a name="val-lllreduce"></a>`lllReduce`

```sml
val lllReduce : {prec : int, delta : Rational.t} -> IntInf.int list list -> IntInf.int list list
```

`lllReduce {prec, delta} basis` computes a certified unimodular `delta`\-LLL reduced basis of integer rows.

**Raises** [`LinAlgError`](#exn-linalgerror) if `delta` is not in `(1/4, 1)` or `basis` is ragged.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lllreduce.prec"></a>`prec` | `int` |  |
| <a name="fld-lllreduce.delta"></a>`delta` | `Rational.t` |  |

### <a name="val-pslq"></a>`pslq`

```sml
val pslq : {prec : int, maxSteps : int, maxCoeffBits : int} -> RealBall.t list -> IntInf.int list option
```

`pslq {prec, maxSteps, maxCoeffBits} xs` searches for a nonzero integer vector `m` with `sum m_i x_i = 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pslq.prec"></a>`prec` | `int` |  |
| <a name="fld-pslq.maxsteps"></a>`maxSteps` | `int` |  |
| <a name="fld-pslq.maxcoeffbits"></a>`maxCoeffBits` | `int` |  |

---

<sub>Generated by runedoc from lib/math/realinf/ball\_linalg\_sig.sml; do not edit.</sub>

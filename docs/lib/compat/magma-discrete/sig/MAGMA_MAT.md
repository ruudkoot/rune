# signature MAGMA_MAT

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 63 of 63 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_ring\_mat\_sig.sml](../../../../../lib/compat/magma/discrete/magma_ring_mat_sig.sml) |

## Synopsis

```sml
signature MAGMA_MAT
structure MagmaMat :> MAGMA_MAT where type int_mat = IntMat.t and type rat_mat = RatMat.t and type real_mat = BallLinAlg.real_mat and type complex_mat = BallLinAlg.complex_mat
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaMat`](../str/MagmaMat.md) | Magma V2.30 typed Dense Matrices compatibility facade (`H27`). | [lib/compat/magma/discrete/magma\_ring\_mat.sml](../../../../../lib/compat/magma/discrete/magma_ring_mat.sml) |

Magma V2.30 Dense Matrices compatibility facade (`H27`).

**Equivalents** Magma V2.30 `H27` ([`Matrix`](#val-matrix), [`IdentityMatrix`](#val-identitymatrix), [`ZeroMatrix`](#val-zeromatrix),
[`Determinant`](#val-determinant), [`Trace`](#val-trace), [`Rank`](#val-rank), [`EchelonForm`](#val-echelonform), [`HermiteForm`](#val-hermiteform), [`SmithForm`](#val-smithform),
[`Kernel`](#val-kernel), [`Nullspace`](#val-nullspace), [`Solution`](#val-solution), [`CharacteristicPolynomial`](#val-characteristicpolynomial),
[`MinimalPolynomial`](#val-minimalpolynomial), [`Transpose`](#val-transpose), [`Inverse`](#val-inverse)).

## Contents

[Generic matrices over \`RingCtx\` / \`EuclideanCtx\` / \`FieldCtx\`](#generic-matrices-over-ringctx--euclideanctx--fieldctx) &middot;
[Specialized integer matrices (\`IntMat\`)](#specialized-integer-matrices-intmat) &middot;
[Specialized rational matrices (\`RatMat\`)](#specialized-rational-matrices-ratmat) &middot;
[Certified real and complex ball matrices (\`BallLinAlg\`)](#certified-real-and-complex-ball-matrices-balllinalg)

## Interface

<pre>
signature MAGMA_MAT =
sig
  type 'a <a href="#type-mat">mat</a> = 'a MatCtx.mat
  eqtype <a href="#type-int_mat">int_mat</a>
  eqtype <a href="#type-rat_mat">rat_mat</a>
  type <a href="#type-real_mat">real_mat</a>
  type <a href="#type-complex_mat">complex_mat</a>
  val <a href="#val-matrix">Matrix</a> : 'a vector vector -&gt; 'a mat
  val <a href="#val-identitymatrix">IdentityMatrix</a> : 'a RingCtx.ring_ctx -&gt; int -&gt; 'a mat
  val <a href="#val-zeromatrix">ZeroMatrix</a> : 'a RingCtx.ring_ctx -&gt; int * int -&gt; 'a mat
  val <a href="#val-add">Add</a> : 'a RingCtx.ring_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-sub">Sub</a> : 'a RingCtx.ring_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-mul">Mul</a> : 'a RingCtx.ring_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-transpose">Transpose</a> : 'a mat -&gt; 'a mat
  val <a href="#val-diagonaljoin">DiagonalJoin</a> : 'a RingCtx.ring_ctx -&gt; 'a mat list -&gt; 'a mat
  val <a href="#val-kroneckerproduct">KroneckerProduct</a> : 'a RingCtx.ring_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-pfaffian">Pfaffian</a> : 'a RingCtx.ring_ctx -&gt; 'a mat -&gt; 'a
  val <a href="#val-trace">Trace</a> : 'a RingCtx.ring_ctx -&gt; 'a mat -&gt; 'a
  val <a href="#val-determinant">Determinant</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a
  val <a href="#val-rank">Rank</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; int
  val <a href="#val-inverse">Inverse</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat option
  val <a href="#val-echelonform">EchelonForm</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; {<a href="#fld-echelonform.echelon">echelon</a> : 'a mat, <a href="#fld-echelonform.transform">transform</a> : 'a mat, <a href="#fld-echelonform.pivots">pivots</a> : int vector, <a href="#fld-echelonform.rank">rank</a> : int}
  val <a href="#val-hermiteform">HermiteForm</a> : 'a RingCtx.euclidean_ctx -&gt; 'a mat -&gt; {<a href="#fld-hermiteform.h">h</a> : 'a mat, <a href="#fld-hermiteform.t">t</a> : 'a mat}
  val <a href="#val-smithform">SmithForm</a> : 'a RingCtx.euclidean_ctx -&gt; 'a mat -&gt; {<a href="#fld-smithform.u">u</a> : 'a mat, <a href="#fld-smithform.v">v</a> : 'a mat, <a href="#fld-smithform.d">d</a> : 'a vector}
  val <a href="#val-kernel">Kernel</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat
  val <a href="#val-nullspace">Nullspace</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat
  val <a href="#val-rowspace">RowSpace</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat
  val <a href="#val-solution">Solution</a> : 'a RingCtx.field_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat option
  val <a href="#val-characteristicpolynomial">CharacteristicPolynomial</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a PolyCtx.poly
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a PolyCtx.poly
  val <a href="#val-frobeniusform">FrobeniusForm</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; {<a href="#fld-frobeniusform.form">form</a> : 'a mat, <a href="#fld-frobeniusform.basis">basis</a> : 'a mat, <a href="#fld-frobeniusform.invariantfactors">invariantFactors</a> : 'a PolyCtx.poly list}
  val <a href="#val-primaryrationalform">PrimaryRationalForm</a> :
      'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; ('a PolyCtx.poly * int) list)
      -&gt; 'a mat
      -&gt; {<a href="#fld-primaryrationalform.form">form</a> : 'a mat, <a href="#fld-primaryrationalform.basis">basis</a> : 'a mat, <a href="#fld-primaryrationalform.elementarydivisors">elementaryDivisors</a> : ('a PolyCtx.poly * int) list}
  val <a href="#val-jordanform">JordanForm</a> :
      'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; ('a PolyCtx.poly * int) list)
      -&gt; 'a mat
      -&gt; {<a href="#fld-jordanform.form">form</a> : 'a mat, <a href="#fld-jordanform.basis">basis</a> : 'a mat, <a href="#fld-jordanform.blocks">blocks</a> : ('a * int) list} option
  val <a href="#val-howellform">HowellForm</a> : int_mat * IntInf.int -&gt; int_mat
  val <a href="#val-intmatrix">IntMatrix</a> : IntInf.int vector vector -&gt; int_mat
  val <a href="#val-intidentitymatrix">IntIdentityMatrix</a> : int -&gt; int_mat
  val <a href="#val-intzeromatrix">IntZeroMatrix</a> : int * int -&gt; int_mat
  val <a href="#val-intdeterminant">IntDeterminant</a> : int_mat -&gt; IntInf.int
  val <a href="#val-inttrace">IntTrace</a> : int_mat -&gt; IntInf.int
  val <a href="#val-intrank">IntRank</a> : int_mat -&gt; int
  val <a href="#val-inttranspose">IntTranspose</a> : int_mat -&gt; int_mat
  val <a href="#val-inthermiteform">IntHermiteForm</a> : int_mat -&gt; {<a href="#fld-inthermiteform.h">h</a> : int_mat, <a href="#fld-inthermiteform.t">t</a> : int_mat}
  val <a href="#val-intsmithform">IntSmithForm</a> : int_mat -&gt; {<a href="#fld-intsmithform.u">u</a> : int_mat, <a href="#fld-intsmithform.v">v</a> : int_mat, <a href="#fld-intsmithform.d">d</a> : IntInf.int vector}
  val <a href="#val-intelementarydivisors">IntElementaryDivisors</a> : int_mat -&gt; IntInf.int list
  val <a href="#val-intkernel">IntKernel</a> : int_mat -&gt; int_mat
  val <a href="#val-intcharacteristicpolynomial">IntCharacteristicPolynomial</a> : int_mat -&gt; IntPoly.t
  val <a href="#val-intminimalpolynomial">IntMinimalPolynomial</a> : int_mat -&gt; IntPoly.t
  val <a href="#val-ratmatrix">RatMatrix</a> : Rational.t vector vector -&gt; rat_mat
  val <a href="#val-ratidentitymatrix">RatIdentityMatrix</a> : int -&gt; rat_mat
  val <a href="#val-ratdeterminant">RatDeterminant</a> : rat_mat -&gt; Rational.t
  val <a href="#val-ratrank">RatRank</a> : rat_mat -&gt; int
  val <a href="#val-ratinverse">RatInverse</a> : rat_mat -&gt; rat_mat option
  val <a href="#val-ratechelonform">RatEchelonForm</a> : rat_mat -&gt; {<a href="#fld-ratechelonform.echelon">echelon</a> : rat_mat, <a href="#fld-ratechelonform.transform">transform</a> : rat_mat, <a href="#fld-ratechelonform.pivots">pivots</a> : int vector, <a href="#fld-ratechelonform.rank">rank</a> : int}
  val <a href="#val-ratkernel">RatKernel</a> : rat_mat -&gt; rat_mat
  val <a href="#val-ratsolution">RatSolution</a> : rat_mat * rat_mat -&gt; rat_mat option
  val <a href="#val-ratcharacteristicpolynomial">RatCharacteristicPolynomial</a> : rat_mat -&gt; RatPoly.t
  val <a href="#val-ratminimalpolynomial">RatMinimalPolynomial</a> : rat_mat -&gt; RatPoly.t
  val <a href="#val-ratfrobeniusform">RatFrobeniusForm</a> : rat_mat -&gt; {<a href="#fld-ratfrobeniusform.form">form</a> : rat_mat, <a href="#fld-ratfrobeniusform.basis">basis</a> : rat_mat, <a href="#fld-ratfrobeniusform.invariantfactors">invariantFactors</a> : RatPoly.t list}
  val <a href="#val-ratjordanform">RatJordanForm</a> : rat_mat -&gt; {<a href="#fld-ratjordanform.form">form</a> : rat_mat, <a href="#fld-ratjordanform.basis">basis</a> : rat_mat, <a href="#fld-ratjordanform.blocks">blocks</a> : (Rational.t * int) list} option
  val <a href="#val-realmatrix">RealMatrix</a> : RealBall.t vector vector -&gt; real_mat
  val <a href="#val-realdeterminant">RealDeterminant</a> : int -&gt; real_mat -&gt; RealBall.t
  val <a href="#val-realeigenvaluessym">RealEigenvaluesSym</a> : int -&gt; real_mat -&gt; RealBall.t list
  val <a href="#val-complexmatrix">ComplexMatrix</a> : ComplexBall.t vector vector -&gt; complex_mat
  val <a href="#val-complexdeterminant">ComplexDeterminant</a> : int -&gt; complex_mat -&gt; ComplexBall.t
  val <a href="#val-complexeigenvalues">ComplexEigenvalues</a> : int -&gt; complex_mat -&gt; ComplexBall.t list
end
</pre>

### <a name="type-mat"></a>`mat`

```sml
type 'a mat = 'a MatCtx.mat
```

Generic dense row-major matrix over `'a` (`'a MatCtx.mat`).

### <a name="type-int_mat"></a>`int_mat`

```sml
eqtype int_mat
```

Exact dense integer matrix ([`IntMat.t`](../../../math/linalg/sig/INT_MAT.md#type-t), refined via `where type`).

### <a name="type-rat_mat"></a>`rat_mat`

```sml
eqtype rat_mat
```

Exact dense rational matrix ([`RatMat.t`](../../../math/linalg/sig/RAT_MAT.md#type-t), refined via `where type`).

### <a name="type-real_mat"></a>`real_mat`

```sml
type real_mat
```

Certified real-ball matrix ([`BallLinAlg.real_mat`](../../../math/realinf/sig/BALL_LINALG.md#type-real_mat), refined via `where type`).

### <a name="type-complex_mat"></a>`complex_mat`

```sml
type complex_mat
```

Certified complex-ball matrix ([`BallLinAlg.complex_mat`](../../../math/realinf/sig/BALL_LINALG.md#type-complex_mat), refined via `where type`).

## Generic matrices over \`RingCtx\` / \`EuclideanCtx\` / \`FieldCtx\`

### <a name="val-matrix"></a>`Matrix`

```sml
val Matrix : 'a vector vector -> 'a mat
```

`Matrix rows` constructs a generic dense matrix from row vectors `rows`.

### <a name="val-identitymatrix"></a>`IdentityMatrix`

```sml
val IdentityMatrix : 'a RingCtx.ring_ctx -> int -> 'a mat
```

`IdentityMatrix ctx n` builds the `n`\-by-`n` identity matrix over `ctx`.

### <a name="val-zeromatrix"></a>`ZeroMatrix`

```sml
val ZeroMatrix : 'a RingCtx.ring_ctx -> int * int -> 'a mat
```

`ZeroMatrix ctx (r, c)` builds the `r`\-by-`c` zero matrix over `ctx`.

### <a name="val-add"></a>`Add`

```sml
val Add : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat
```

`Add ctx (a, b)` returns `a + b` over `ctx`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat
```

`Sub ctx (a, b)` returns `a - b` over `ctx`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat
```

`Mul ctx (a, b)` returns `a * b` over `ctx`.

### <a name="val-transpose"></a>`Transpose`

```sml
val Transpose : 'a mat -> 'a mat
```

`Transpose a` returns `a^T`.

### <a name="val-diagonaljoin"></a>`DiagonalJoin`

```sml
val DiagonalJoin : 'a RingCtx.ring_ctx -> 'a mat list -> 'a mat
```

`DiagonalJoin ctx mats` forms the block-diagonal direct sum of `mats`.

### <a name="val-kroneckerproduct"></a>`KroneckerProduct`

```sml
val KroneckerProduct : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat
```

`KroneckerProduct ctx (a, b)` computes `a (x) b` over `ctx`.

### <a name="val-pfaffian"></a>`Pfaffian`

```sml
val Pfaffian : 'a RingCtx.ring_ctx -> 'a mat -> 'a
```

`Pfaffian ctx a` computes the exact Pfaffian of skew-symmetric square `a`.

### <a name="val-trace"></a>`Trace`

```sml
val Trace : 'a RingCtx.ring_ctx -> 'a mat -> 'a
```

`Trace ctx a` returns the trace of square matrix `a` over `ctx`.

### <a name="val-determinant"></a>`Determinant`

```sml
val Determinant : 'a RingCtx.field_ctx -> 'a mat -> 'a
```

`Determinant ctx a` computes `det(a)` over field `ctx`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : 'a RingCtx.field_ctx -> 'a mat -> int
```

`Rank ctx a` computes `rank(a)` over field `ctx`.

### <a name="val-inverse"></a>`Inverse`

```sml
val Inverse : 'a RingCtx.field_ctx -> 'a mat -> 'a mat option
```

`Inverse ctx a` computes `a^(-1)` over field `ctx`, or `NONE` if singular.

### <a name="val-echelonform"></a>`EchelonForm`

```sml
val EchelonForm : 'a RingCtx.field_ctx -> 'a mat -> {echelon : 'a mat, transform : 'a mat, pivots : int vector, rank : int}
```

`EchelonForm ctx a` returns RREF `{echelon, transform, pivots, rank}` with `transform * a = echelon`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-echelonform.echelon"></a>`echelon` | `'a mat` |  |
| <a name="fld-echelonform.transform"></a>`transform` | `'a mat` |  |
| <a name="fld-echelonform.pivots"></a>`pivots` | `int vector` |  |
| <a name="fld-echelonform.rank"></a>`rank` | `int` |  |

### <a name="val-hermiteform"></a>`HermiteForm`

```sml
val HermiteForm : 'a RingCtx.euclidean_ctx -> 'a mat -> {h : 'a mat, t : 'a mat}
```

`HermiteForm ctx a` returns row HNF `{h, t}` (`t * a = h`) over Euclidean domain `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hermiteform.h"></a>`h` | `'a mat` |  |
| <a name="fld-hermiteform.t"></a>`t` | `'a mat` |  |

### <a name="val-smithform"></a>`SmithForm`

```sml
val SmithForm : 'a RingCtx.euclidean_ctx -> 'a mat -> {u : 'a mat, v : 'a mat, d : 'a vector}
```

`SmithForm ctx a` returns ascending SNF `{u, v, d}` (`u * a * v = diag(d)`) over Euclidean domain `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smithform.u"></a>`u` | `'a mat` |  |
| <a name="fld-smithform.v"></a>`v` | `'a mat` |  |
| <a name="fld-smithform.d"></a>`d` | `'a vector` |  |

### <a name="val-kernel"></a>`Kernel`

```sml
val Kernel : 'a RingCtx.field_ctx -> 'a mat -> 'a mat
```

`Kernel ctx a` returns a row basis of the left kernel `{v : v * a = 0}` over field `ctx`.

### <a name="val-nullspace"></a>`Nullspace`

```sml
val Nullspace : 'a RingCtx.field_ctx -> 'a mat -> 'a mat
```

`Nullspace ctx a` returns a row basis of the left nullspace `{v : v * a = 0}` over field `ctx`.

### <a name="val-rowspace"></a>`RowSpace`

```sml
val RowSpace : 'a RingCtx.field_ctx -> 'a mat -> 'a mat
```

`RowSpace ctx a` returns a row basis of `im(v |-> v * a)` over field `ctx`.

### <a name="val-solution"></a>`Solution`

```sml
val Solution : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option
```

`Solution ctx (a, b)` finds one `X` with `X * a = b` over field `ctx`, or `NONE` if inconsistent.

### <a name="val-characteristicpolynomial"></a>`CharacteristicPolynomial`

```sml
val CharacteristicPolynomial : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly
```

`CharacteristicPolynomial ctx a` computes `det(x * I - a)` over field `ctx`.

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly
```

`MinimalPolynomial ctx a` computes the monic minimal polynomial of `a` over field `ctx`.

### <a name="val-frobeniusform"></a>`FrobeniusForm`

```sml
val FrobeniusForm : 'a RingCtx.field_ctx -> 'a mat -> {form : 'a mat, basis : 'a mat, invariantFactors : 'a PolyCtx.poly list}
```

`FrobeniusForm ctx a` computes the rational canonical form of `a` over field `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frobeniusform.form"></a>`form` | `'a mat` |  |
| <a name="fld-frobeniusform.basis"></a>`basis` | `'a mat` |  |
| <a name="fld-frobeniusform.invariantfactors"></a>`invariantFactors` | `'a PolyCtx.poly list` |  |

### <a name="val-primaryrationalform"></a>`PrimaryRationalForm`

```sml
val PrimaryRationalForm :
    'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
    -> 'a mat
    -> {form : 'a mat, basis : 'a mat, elementaryDivisors : ('a PolyCtx.poly * int) list}
```

`PrimaryRationalForm ctx factorPoly a` computes primary rational canonical form over `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-primaryrationalform.form"></a>`form` | `'a mat` |  |
| <a name="fld-primaryrationalform.basis"></a>`basis` | `'a mat` |  |
| <a name="fld-primaryrationalform.elementarydivisors"></a>`elementaryDivisors` | `('a PolyCtx.poly * int) list` |  |

### <a name="val-jordanform"></a>`JordanForm`

```sml
val JordanForm :
    'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
    -> 'a mat
    -> {form : 'a mat, basis : 'a mat, blocks : ('a * int) list} option
```

`JordanForm ctx factorPoly a` computes Jordan canonical form if `charPoly a` splits over `ctx`, else `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jordanform.form"></a>`form` | `'a mat` |  |
| <a name="fld-jordanform.basis"></a>`basis` | `'a mat` |  |
| <a name="fld-jordanform.blocks"></a>`blocks` | `('a * int) list` |  |

### <a name="val-howellform"></a>`HowellForm`

```sml
val HowellForm : int_mat * IntInf.int -> int_mat
```

`HowellForm (a, d)` computes the row Howell normal form of integer matrix `a` modulo `d`.

## Specialized integer matrices (\`IntMat\`)

### <a name="val-intmatrix"></a>`IntMatrix`

```sml
val IntMatrix : IntInf.int vector vector -> int_mat
```

`IntMatrix rows` constructs a validated dense integer matrix.

### <a name="val-intidentitymatrix"></a>`IntIdentityMatrix`

```sml
val IntIdentityMatrix : int -> int_mat
```

`IntIdentityMatrix n` returns the `n`\-by-`n` integer identity matrix.

### <a name="val-intzeromatrix"></a>`IntZeroMatrix`

```sml
val IntZeroMatrix : int * int -> int_mat
```

`IntZeroMatrix (r, c)` returns the `r`\-by-`c` integer zero matrix.

### <a name="val-intdeterminant"></a>`IntDeterminant`

```sml
val IntDeterminant : int_mat -> IntInf.int
```

`IntDeterminant a` computes exact `det(a)` over `Z`.

### <a name="val-inttrace"></a>`IntTrace`

```sml
val IntTrace : int_mat -> IntInf.int
```

`IntTrace a` computes the trace of square integer matrix `a`.

### <a name="val-intrank"></a>`IntRank`

```sml
val IntRank : int_mat -> int
```

`IntRank a` returns the exact rank of integer matrix `a`.

### <a name="val-inttranspose"></a>`IntTranspose`

```sml
val IntTranspose : int_mat -> int_mat
```

`IntTranspose a` returns `a^T`.

### <a name="val-inthermiteform"></a>`IntHermiteForm`

```sml
val IntHermiteForm : int_mat -> {h : int_mat, t : int_mat}
```

`IntHermiteForm a` returns `{h, t}` with unimodular `t * a = h` in row HNF.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inthermiteform.h"></a>`h` | `int_mat` |  |
| <a name="fld-inthermiteform.t"></a>`t` | `int_mat` |  |

### <a name="val-intsmithform"></a>`IntSmithForm`

```sml
val IntSmithForm : int_mat -> {u : int_mat, v : int_mat, d : IntInf.int vector}
```

`IntSmithForm a` returns `{u, v, d}` with unimodular `u * a * v = diag(d)` and ascending `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-intsmithform.u"></a>`u` | `int_mat` |  |
| <a name="fld-intsmithform.v"></a>`v` | `int_mat` |  |
| <a name="fld-intsmithform.d"></a>`d` | `IntInf.int vector` |  |

### <a name="val-intelementarydivisors"></a>`IntElementaryDivisors`

```sml
val IntElementaryDivisors : int_mat -> IntInf.int list
```

`IntElementaryDivisors a` returns the positive ascending invariant factors of `a`.

### <a name="val-intkernel"></a>`IntKernel`

```sml
val IntKernel : int_mat -> int_mat
```

`IntKernel a` returns an LLL-reduced Z-basis of the left integer kernel of `a`.

### <a name="val-intcharacteristicpolynomial"></a>`IntCharacteristicPolynomial`

```sml
val IntCharacteristicPolynomial : int_mat -> IntPoly.t
```

`IntCharacteristicPolynomial a` computes `det(x * I - a)` in `Z[x]`.

### <a name="val-intminimalpolynomial"></a>`IntMinimalPolynomial`

```sml
val IntMinimalPolynomial : int_mat -> IntPoly.t
```

`IntMinimalPolynomial a` computes the monic minimal polynomial of `a` in `Z[x]`.

## Specialized rational matrices (\`RatMat\`)

### <a name="val-ratmatrix"></a>`RatMatrix`

```sml
val RatMatrix : Rational.t vector vector -> rat_mat
```

`RatMatrix rows` constructs a validated dense rational matrix.

### <a name="val-ratidentitymatrix"></a>`RatIdentityMatrix`

```sml
val RatIdentityMatrix : int -> rat_mat
```

`RatIdentityMatrix n` returns the `n`\-by-`n` rational identity matrix.

### <a name="val-ratdeterminant"></a>`RatDeterminant`

```sml
val RatDeterminant : rat_mat -> Rational.t
```

`RatDeterminant a` computes exact `det(a)` in `Q`.

### <a name="val-ratrank"></a>`RatRank`

```sml
val RatRank : rat_mat -> int
```

`RatRank a` returns `rank(a)` over `Q`.

### <a name="val-ratinverse"></a>`RatInverse`

```sml
val RatInverse : rat_mat -> rat_mat option
```

`RatInverse a` computes `a^(-1)` in `Q`, or `NONE` if singular.

### <a name="val-ratechelonform"></a>`RatEchelonForm`

```sml
val RatEchelonForm : rat_mat -> {echelon : rat_mat, transform : rat_mat, pivots : int vector, rank : int}
```

`RatEchelonForm a` returns RREF `{echelon, transform, pivots, rank}` over `Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ratechelonform.echelon"></a>`echelon` | `rat_mat` |  |
| <a name="fld-ratechelonform.transform"></a>`transform` | `rat_mat` |  |
| <a name="fld-ratechelonform.pivots"></a>`pivots` | `int vector` |  |
| <a name="fld-ratechelonform.rank"></a>`rank` | `int` |  |

### <a name="val-ratkernel"></a>`RatKernel`

```sml
val RatKernel : rat_mat -> rat_mat
```

`RatKernel a` returns a row basis of the left kernel of `a` over `Q`.

### <a name="val-ratsolution"></a>`RatSolution`

```sml
val RatSolution : rat_mat * rat_mat -> rat_mat option
```

`RatSolution (a, b)` finds one `X` with `X * a = b` over `Q`, or `NONE`.

### <a name="val-ratcharacteristicpolynomial"></a>`RatCharacteristicPolynomial`

```sml
val RatCharacteristicPolynomial : rat_mat -> RatPoly.t
```

`RatCharacteristicPolynomial a` computes `det(x * I - a)` in `Q[x]`.

### <a name="val-ratminimalpolynomial"></a>`RatMinimalPolynomial`

```sml
val RatMinimalPolynomial : rat_mat -> RatPoly.t
```

`RatMinimalPolynomial a` computes the monic minimal polynomial of `a` in `Q[x]`.

### <a name="val-ratfrobeniusform"></a>`RatFrobeniusForm`

```sml
val RatFrobeniusForm : rat_mat -> {form : rat_mat, basis : rat_mat, invariantFactors : RatPoly.t list}
```

`RatFrobeniusForm a` computes Frobenius rational canonical form over `Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ratfrobeniusform.form"></a>`form` | `rat_mat` |  |
| <a name="fld-ratfrobeniusform.basis"></a>`basis` | `rat_mat` |  |
| <a name="fld-ratfrobeniusform.invariantfactors"></a>`invariantFactors` | `RatPoly.t list` |  |

### <a name="val-ratjordanform"></a>`RatJordanForm`

```sml
val RatJordanForm : rat_mat -> {form : rat_mat, basis : rat_mat, blocks : (Rational.t * int) list} option
```

`RatJordanForm a` computes rational Jordan form if eigenvalues lie in `Q`, else `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ratjordanform.form"></a>`form` | `rat_mat` |  |
| <a name="fld-ratjordanform.basis"></a>`basis` | `rat_mat` |  |
| <a name="fld-ratjordanform.blocks"></a>`blocks` | `(Rational.t * int) list` |  |

## Certified real and complex ball matrices (\`BallLinAlg\`)

### <a name="val-realmatrix"></a>`RealMatrix`

```sml
val RealMatrix : RealBall.t vector vector -> real_mat
```

`RealMatrix rows` constructs a certified real-ball matrix.

### <a name="val-realdeterminant"></a>`RealDeterminant`

```sml
val RealDeterminant : int -> real_mat -> RealBall.t
```

`RealDeterminant prec a` computes a certified enclosure of `det(a)`.

### <a name="val-realeigenvaluessym"></a>`RealEigenvaluesSym`

```sml
val RealEigenvaluesSym : int -> real_mat -> RealBall.t list
```

`RealEigenvaluesSym prec a` computes certified eigenvalue enclosures of symmetric `a`.

### <a name="val-complexmatrix"></a>`ComplexMatrix`

```sml
val ComplexMatrix : ComplexBall.t vector vector -> complex_mat
```

`ComplexMatrix rows` constructs a certified complex-ball matrix.

### <a name="val-complexdeterminant"></a>`ComplexDeterminant`

```sml
val ComplexDeterminant : int -> complex_mat -> ComplexBall.t
```

`ComplexDeterminant prec a` computes a certified enclosure of `det(a)`.

### <a name="val-complexeigenvalues"></a>`ComplexEigenvalues`

```sml
val ComplexEigenvalues : int -> complex_mat -> ComplexBall.t list
```

`ComplexEigenvalues prec a` computes certified eigenvalue enclosures of square `a`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_ring\_mat\_sig.sml; do not edit.</sub>

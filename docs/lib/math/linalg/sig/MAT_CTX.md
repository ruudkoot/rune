# signature MAT_CTX

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **MAT_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/mat\_sig.sml](../../../../../lib/math/linalg/mat_sig.sml) |

## Synopsis

```sml
signature MAT_CTX
structure MatCtx :> MAT_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MatCtx`](../str/MatCtx.md) |  | [lib/math/linalg/mat.sml](../../../../../lib/math/linalg/mat.sml) |

Runtime-context exact linear algebra over any [`RingCtx`](../../algebra/str/RingCtx.md) / `EuclideanCtx` /
`FieldCtx` (row-vector convention) and modular linear algebra over `Z/dZ`.

## Contents

[Generic ring operations](#generic-ring-operations) &middot;
[Generic Euclidean-domain normal forms (unlocks \`K\[x\]\`-matrices and PID modules)](#generic-euclidean-domain-normal-forms-unlocks-kx-matrices-and-pid-modules) &middot;
[Generic field linear algebra (Magma row-vector convention)](#generic-field-linear-algebra-magma-row-vector-convention) &middot;
[Modular integer matrix operations over \`Z/dZ\` (arbitrary \`d \>= 1\`, row convention)](#modular-integer-matrix-operations-over-zdz-arbitrary-d--1-row-convention)

## Interface

<pre>
signature MAT_CTX =
sig
  type 'a <a href="#type-mat">mat</a> = 'a vector vector
  val <a href="#val-add">add</a> : 'a RingCtx.ring_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-submat">subMat</a> : 'a RingCtx.ring_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-mul">mul</a> : 'a RingCtx.ring_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-transpose">transpose</a> : 'a mat -&gt; 'a mat
  val <a href="#val-directsum">directSum</a> : 'a RingCtx.ring_ctx -&gt; 'a mat list -&gt; 'a mat
  val <a href="#val-kronecker">kronecker</a> : 'a RingCtx.ring_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-pfaffian">pfaffian</a> : 'a RingCtx.ring_ctx -&gt; 'a mat -&gt; 'a
  val <a href="#val-hnfeuclidean">hnfEuclidean</a> : 'a RingCtx.euclidean_ctx -&gt; 'a mat -&gt; {<a href="#fld-hnfeuclidean.h">h</a> : 'a mat, <a href="#fld-hnfeuclidean.t">t</a> : 'a mat}
  val <a href="#val-snfeuclidean">snfEuclidean</a> : 'a RingCtx.euclidean_ctx -&gt; 'a mat -&gt; {<a href="#fld-snfeuclidean.u">u</a> : 'a mat, <a href="#fld-snfeuclidean.v">v</a> : 'a mat, <a href="#fld-snfeuclidean.d">d</a> : 'a vector}
  val <a href="#val-det">det</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a
  val <a href="#val-rank">rank</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; int
  val <a href="#val-invopt">invOpt</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat option
  val <a href="#val-echelonform">echelonForm</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; {<a href="#fld-echelonform.echelon">echelon</a> : 'a mat, <a href="#fld-echelonform.transform">transform</a> : 'a mat, <a href="#fld-echelonform.pivots">pivots</a> : int vector, <a href="#fld-echelonform.rank">rank</a> : int}
  val <a href="#val-solveopt">solveOpt</a> : 'a RingCtx.field_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat option
  val <a href="#val-solverightopt">solveRightOpt</a> : 'a RingCtx.field_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat option
  val <a href="#val-inverseimage">inverseImage</a> : 'a RingCtx.field_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat option
  val <a href="#val-ker">ker</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat
  val <a href="#val-rightker">rightKer</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat
  val <a href="#val-image">image</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat
  val <a href="#val-colspace">colSpace</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat
  val <a href="#val-intersect">intersect</a> : 'a RingCtx.field_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-supplement">supplement</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat
  val <a href="#val-charpoly">charPoly</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a PolyCtx.poly
  val <a href="#val-minpoly">minPoly</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a PolyCtx.poly
  val <a href="#val-frobenius">frobenius</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; {<a href="#fld-frobenius.form">form</a> : 'a mat, <a href="#fld-frobenius.basis">basis</a> : 'a mat, <a href="#fld-frobenius.invariantfactors">invariantFactors</a> : 'a PolyCtx.poly list}
  val <a href="#val-primaryrationalform">primaryRationalForm</a> :
      'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; ('a PolyCtx.poly * int) list)
      -&gt; 'a mat
      -&gt; {<a href="#fld-primaryrationalform.form">form</a> : 'a mat, <a href="#fld-primaryrationalform.basis">basis</a> : 'a mat, <a href="#fld-primaryrationalform.elementarydivisors">elementaryDivisors</a> : ('a PolyCtx.poly * int) list}
  val <a href="#val-jordanformopt">jordanFormOpt</a> :
      'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; ('a PolyCtx.poly * int) list)
      -&gt; 'a mat
      -&gt; {<a href="#fld-jordanformopt.form">form</a> : 'a mat, <a href="#fld-jordanformopt.basis">basis</a> : 'a mat, <a href="#fld-jordanformopt.blocks">blocks</a> : ('a * int) list} option
  val <a href="#val-detmod">detMod</a> : IntMat.t * IntInf.int -&gt; IntInf.int
  val <a href="#val-kermod">kerMod</a> : IntMat.t * IntInf.int -&gt; IntMat.t
  val <a href="#val-imagemod">imageMod</a> : IntMat.t * IntInf.int -&gt; IntMat.t
  val <a href="#val-invmod">invMod</a> : IntMat.t * IntInf.int -&gt; IntMat.t option
  val <a href="#val-solvemod">solveMod</a> : IntMat.t * IntInf.int vector * IntInf.int vector * bool -&gt; (IntInf.int vector * IntMat.t) option
  val <a href="#val-modhnf">modHnf</a> : IntMat.t * IntInf.int -&gt; IntMat.t
  val <a href="#val-matreduce">matReduce</a> : ('a * 'a -&gt; order) -&gt; ('a * IntInf.int) list -&gt; ('a * IntInf.int) list
end
</pre>

### <a name="type-mat"></a>`mat`

```sml
type 'a mat = 'a vector vector
```

Rectangular row-major matrix over `'a` (0-based indexing).

## Generic ring operations

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat
```

`add ctx (a, b)` computes `a + b` over `ctx`.

### <a name="val-submat"></a>`subMat`

```sml
val subMat : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat
```

`subMat ctx (a, b)` computes `a - b` over `ctx`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat
```

`mul ctx (a, b)` computes `a * b` over `ctx`.

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : 'a mat -> 'a mat
```

`transpose m` transposes rectangular matrix `m`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : 'a RingCtx.ring_ctx -> 'a mat list -> 'a mat
```

`directSum ctx mats` builds the block-diagonal direct sum of `mats` over `ctx`.

### <a name="val-kronecker"></a>`kronecker`

```sml
val kronecker : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat
```

`kronecker ctx (a, b)` computes `a (x) b` over `ctx`.

### <a name="val-pfaffian"></a>`pfaffian`

```sml
val pfaffian : 'a RingCtx.ring_ctx -> 'a mat -> 'a
```

`pfaffian ctx a` computes the exact Pfaffian of skew-symmetric square `a` over commutative ring `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a` is not skew-symmetric.

## Generic Euclidean-domain normal forms (unlocks \`K\[x\]\`-matrices and PID modules)

### <a name="val-hnfeuclidean"></a>`hnfEuclidean`

```sml
val hnfEuclidean : 'a RingCtx.euclidean_ctx -> 'a mat -> {h : 'a mat, t : 'a mat}
```

`hnfEuclidean ctx a` computes row HNF `{h, t}` (`t * a = h`, `t` unimodular) over Euclidean domain `ctx`.

**Equivalents** Magma `HermiteForm` over `K[x]` / Euclidean rings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hnfeuclidean.h"></a>`h` | `'a mat` |  |
| <a name="fld-hnfeuclidean.t"></a>`t` | `'a mat` |  |

### <a name="val-snfeuclidean"></a>`snfEuclidean`

```sml
val snfEuclidean : 'a RingCtx.euclidean_ctx -> 'a mat -> {u : 'a mat, v : 'a mat, d : 'a vector}
```

`snfEuclidean ctx a` computes ascending Smith Normal Form `{u, v, d}` (`u * a * v = diag(d)`, `d_1 | ... | d_k`) over Euclidean domain `ctx`.

**Equivalents** Magma `SmithForm` over `K[x]` / Euclidean rings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-snfeuclidean.u"></a>`u` | `'a mat` |  |
| <a name="fld-snfeuclidean.v"></a>`v` | `'a mat` |  |
| <a name="fld-snfeuclidean.d"></a>`d` | `'a vector` |  |

## Generic field linear algebra (Magma row-vector convention)

### <a name="val-det"></a>`det`

```sml
val det : 'a RingCtx.field_ctx -> 'a mat -> 'a
```

`det ctx a` computes `det(a)` over field `ctx`.

### <a name="val-rank"></a>`rank`

```sml
val rank : 'a RingCtx.field_ctx -> 'a mat -> int
```

`rank ctx a` computes `rank(a)` over field `ctx`.

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : 'a RingCtx.field_ctx -> 'a mat -> 'a mat option
```

`invOpt ctx a` computes `a^(-1)` over field `ctx`, or `NONE` if singular.

### <a name="val-echelonform"></a>`echelonForm`

```sml
val echelonForm : 'a RingCtx.field_ctx -> 'a mat -> {echelon : 'a mat, transform : 'a mat, pivots : int vector, rank : int}
```

`echelonForm ctx a` computes RREF `{echelon, transform, pivots, rank}` with `transform * a = echelon` over field `ctx`.

**Equivalents** Magma `EchelonForm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-echelonform.echelon"></a>`echelon` | `'a mat` |  |
| <a name="fld-echelonform.transform"></a>`transform` | `'a mat` |  |
| <a name="fld-echelonform.pivots"></a>`pivots` | `int vector` |  |
| <a name="fld-echelonform.rank"></a>`rank` | `int` |  |

### <a name="val-solveopt"></a>`solveOpt`

```sml
val solveOpt : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option
```

`solveOpt ctx (a, b)` solves `X * a = b` over field `ctx`, or `NONE` if singular.

**Equivalents** Magma `Solution`.

### <a name="val-solverightopt"></a>`solveRightOpt`

```sml
val solveRightOpt : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option
```

`solveRightOpt ctx (a, b)` solves `a * X = b` over field `ctx`, or `NONE` (explicit PARI helper).

### <a name="val-inverseimage"></a>`inverseImage`

```sml
val inverseImage : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option
```

`inverseImage ctx (a, b)` finds one `X` with `X * a = b` over field `ctx`, or `NONE`.

### <a name="val-ker"></a>`ker`

```sml
val ker : 'a RingCtx.field_ctx -> 'a mat -> 'a mat
```

`ker ctx a` returns a row basis of the left kernel `{v : v * a = 0}` over field `ctx`.

**Equivalents** Magma `Kernel`, `NullspaceMatrix`.

### <a name="val-rightker"></a>`rightKer`

```sml
val rightKer : 'a RingCtx.field_ctx -> 'a mat -> 'a mat
```

`rightKer ctx a` returns a column basis of `{x : a * x = 0}` over field `ctx` (explicit PARI helper).

### <a name="val-image"></a>`image`

```sml
val image : 'a RingCtx.field_ctx -> 'a mat -> 'a mat
```

`image ctx a` returns a row basis of the row space `im(v |-> v * a)` over field `ctx`.

**Equivalents** Magma `Image`, `RowSpace`.

### <a name="val-colspace"></a>`colSpace`

```sml
val colSpace : 'a RingCtx.field_ctx -> 'a mat -> 'a mat
```

`colSpace ctx a` returns a column basis of `im(x |-> a * x)` over field `ctx` (explicit PARI helper).

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat
```

`intersect ctx (a, b)` computes a row basis of `rowSpace(a) cap rowSpace(b)` over field `ctx`.

### <a name="val-supplement"></a>`supplement`

```sml
val supplement : 'a RingCtx.field_ctx -> 'a mat -> 'a mat
```

`supplement ctx a` extends linearly independent rows of `a` to a square basis over `ctx`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly
```

`charPoly ctx a` computes `det(x * I - a)` in `K[x]`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly
```

`minPoly ctx a` computes the monic minimal polynomial of `a` in `K[x]`.

### <a name="val-frobenius"></a>`frobenius`

```sml
val frobenius : 'a RingCtx.field_ctx -> 'a mat -> {form : 'a mat, basis : 'a mat, invariantFactors : 'a PolyCtx.poly list}
```

`frobenius ctx a` computes the Frobenius rational canonical form `{form, basis, invariantFactors}` with `basis * a * basis^-1 = form`.

**Equivalents** Magma `FrobeniusForm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frobenius.form"></a>`form` | `'a mat` |  |
| <a name="fld-frobenius.basis"></a>`basis` | `'a mat` |  |
| <a name="fld-frobenius.invariantfactors"></a>`invariantFactors` | `'a PolyCtx.poly list` |  |

### <a name="val-primaryrationalform"></a>`primaryRationalForm`

```sml
val primaryRationalForm :
    'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
    -> 'a mat
    -> {form : 'a mat, basis : 'a mat, elementaryDivisors : ('a PolyCtx.poly * int) list}
```

`primaryRationalForm ctx a` computes primary rational canonical form over `ctx` given an irreducible-factorization callback for `K[x]`.

**Equivalents** Magma `PrimaryRationalForm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-primaryrationalform.form"></a>`form` | `'a mat` |  |
| <a name="fld-primaryrationalform.basis"></a>`basis` | `'a mat` |  |
| <a name="fld-primaryrationalform.elementarydivisors"></a>`elementaryDivisors` | `('a PolyCtx.poly * int) list` |  |

### <a name="val-jordanformopt"></a>`jordanFormOpt`

```sml
val jordanFormOpt :
    'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
    -> 'a mat
    -> {form : 'a mat, basis : 'a mat, blocks : ('a * int) list} option
```

`jordanFormOpt ctx factorPoly a` returns `SOME {form, basis, blocks}` if `charPoly a` splits into linear factors over `ctx`, else `NONE`.

**Equivalents** Magma `JordanForm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jordanformopt.form"></a>`form` | `'a mat` |  |
| <a name="fld-jordanformopt.basis"></a>`basis` | `'a mat` |  |
| <a name="fld-jordanformopt.blocks"></a>`blocks` | `('a * int) list` |  |

## Modular integer matrix operations over \`Z/dZ\` (arbitrary \`d \>= 1\`, row convention)

### <a name="val-detmod"></a>`detMod`

```sml
val detMod : IntMat.t * IntInf.int -> IntInf.int
```

`detMod (a, d)` computes `det(a) mod d` for arbitrary `d >= 1`.

**Equivalents** PARI/GP `matdetmod`.

### <a name="val-kermod"></a>`kerMod`

```sml
val kerMod : IntMat.t * IntInf.int -> IntMat.t
```

`kerMod (a, d)` computes a row-Howell generating matrix of `{v mod d : v * a = 0 (mod d)}`.

**Equivalents** Magma `KernelMatrix` over `Z/dZ`; PARI/GP `matkermod` (row form).

### <a name="val-imagemod"></a>`imageMod`

```sml
val imageMod : IntMat.t * IntInf.int -> IntMat.t
```

`imageMod (a, d)` computes a row-Howell basis of the row span of `a` in `(Z/dZ)^n`.

**Equivalents** Magma `RowSpace` over `Z/dZ`; PARI/GP `matimagemod` (row form).

### <a name="val-invmod"></a>`invMod`

```sml
val invMod : IntMat.t * IntInf.int -> IntMat.t option
```

`invMod (a, d)` computes `a^(-1) mod d`, or `NONE` if `gcd (det a, d) <> 1`.

**Equivalents** PARI/GP `matinvmod`.

### <a name="val-solvemod"></a>`solveMod`

```sml
val solveMod : IntMat.t * IntInf.int vector * IntInf.int vector * bool -> (IntInf.int vector * IntMat.t) option
```

`solveMod (a, d, b, allFlag)` solves `x * a = b (mod d)` returning `NONE` if inconsistent or `SOME (x0, leftKerBasis)`.

**Equivalents** Magma `Solution` over `Z/dZ`; PARI/GP `matsolvemod` (row form).

### <a name="val-modhnf"></a>`modHnf`

```sml
val modHnf : IntMat.t * IntInf.int -> IntMat.t
```

`modHnf (a, d)` computes the row Howell normal form of `a` modulo `d`.

**Equivalents** Magma `HowellForm`; PARI/GP `matmodhnf` (row form).

### <a name="val-matreduce"></a>`matReduce`

```sml
val matReduce : ('a * 'a -> order) -> ('a * IntInf.int) list -> ('a * IntInf.int) list
```

`matReduce cmp pairs` collects and merges `(key, multiplicity)` entries into canonical sorted reduced form (PARI `matreduce`).

**Equivalents** PARI/GP `matreduce`.

---

<sub>Generated by runedoc from lib/math/linalg/mat\_sig.sml; do not edit.</sub>

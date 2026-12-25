# signature MAT_CTX

[Linear Algebra](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MAT_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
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

Runtime-context exact linear algebra over any [`RingCtx`](../../algebra/str/RingCtx.md) / `FieldCtx` and
modular linear algebra over `Z/dZ`.

## Contents

[Generic field linear algebra](#generic-field-linear-algebra) &middot;
[Modular integer matrix operations over \`Z/dZ\` (arbitrary \`d \>= 1\`)](#modular-integer-matrix-operations-over-zdz-arbitrary-d--1)

## Interface

<pre>
signature MAT_CTX =
sig
  type 'a <a href="#type-mat">mat</a> = 'a vector vector
  val <a href="#val-add">add</a> : 'a RingCtx.ring_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-submat">subMat</a> : 'a RingCtx.ring_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-mul">mul</a> : 'a RingCtx.ring_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-transpose">transpose</a> : 'a mat -&gt; 'a mat
  val <a href="#val-det">det</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a
  val <a href="#val-rank">rank</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; int
  val <a href="#val-invopt">invOpt</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat option
  val <a href="#val-solveopt">solveOpt</a> : 'a RingCtx.field_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat option
  val <a href="#val-inverseimage">inverseImage</a> : 'a RingCtx.field_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat option
  val <a href="#val-ker">ker</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat
  val <a href="#val-image">image</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat
  val <a href="#val-intersect">intersect</a> : 'a RingCtx.field_ctx -&gt; 'a mat * 'a mat -&gt; 'a mat
  val <a href="#val-supplement">supplement</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a mat
  val <a href="#val-charpoly">charPoly</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a PolyCtx.poly
  val <a href="#val-minpoly">minPoly</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; 'a PolyCtx.poly
  val <a href="#val-frobenius">frobenius</a> : 'a RingCtx.field_ctx -&gt; 'a mat -&gt; {<a href="#fld-frobenius.form">form</a> : 'a mat, <a href="#fld-frobenius.basis">basis</a> : 'a mat, <a href="#fld-frobenius.invariantfactors">invariantFactors</a> : 'a PolyCtx.poly list}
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

Rectangular row-major matrix over `'a`.

## Generic field linear algebra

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

### <a name="val-solveopt"></a>`solveOpt`

```sml
val solveOpt : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option
```

`solveOpt ctx (a, b)` solves `a * X = b` over field `ctx`, or `NONE`.

### <a name="val-inverseimage"></a>`inverseImage`

```sml
val inverseImage : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option
```

`inverseImage ctx (a, b)` finds one `X` with `a * X = b` over field `ctx`, or `NONE`.

### <a name="val-ker"></a>`ker`

```sml
val ker : 'a RingCtx.field_ctx -> 'a mat -> 'a mat
```

`ker ctx a` returns a column basis of `ker(a)` over field `ctx`.

### <a name="val-image"></a>`image`

```sml
val image : 'a RingCtx.field_ctx -> 'a mat -> 'a mat
```

`image ctx a` returns a column basis of `im(a)` over field `ctx`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat
```

`intersect ctx (a, b)` computes a basis of `im(a) cap im(b)` over field `ctx`.

### <a name="val-supplement"></a>`supplement`

```sml
val supplement : 'a RingCtx.field_ctx -> 'a mat -> 'a mat
```

`supplement ctx a` extends linearly independent columns of `a` to a square basis over `ctx`.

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

`frobenius ctx a` computes the Frobenius rational canonical form over field `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frobenius.form"></a>`form` | `'a mat` |  |
| <a name="fld-frobenius.basis"></a>`basis` | `'a mat` |  |
| <a name="fld-frobenius.invariantfactors"></a>`invariantFactors` | `'a PolyCtx.poly list` |  |

## Modular integer matrix operations over \`Z/dZ\` (arbitrary \`d \>= 1\`)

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

`kerMod (a, d)` computes a Howell-form generating matrix of `{x mod d : a * x = 0 (mod d)}`.

**Equivalents** PARI/GP `matkermod`.

### <a name="val-imagemod"></a>`imageMod`

```sml
val imageMod : IntMat.t * IntInf.int -> IntMat.t
```

`imageMod (a, d)` computes a Howell-form basis of the column span of `a` in `(Z/dZ)^m`.

**Equivalents** PARI/GP `matimagemod`.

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

`solveMod (a, d, b, allFlag)` solves `a * x = b (mod d)` returning `NONE` if inconsistent or `SOME (x0, kerBasis)`.

**Equivalents** PARI/GP `matsolvemod`.

### <a name="val-modhnf"></a>`modHnf`

```sml
val modHnf : IntMat.t * IntInf.int -> IntMat.t
```

`modHnf (a, d)` computes the Howell normal form of `a` modulo `d`.

**Equivalents** PARI/GP `matmodhnf`.

### <a name="val-matreduce"></a>`matReduce`

```sml
val matReduce : ('a * 'a -> order) -> ('a * IntInf.int) list -> ('a * IntInf.int) list
```

`matReduce cmp pairs` collects and merges `(key, multiplicity)` entries into canonical sorted reduced form (PARI `matreduce`).

**Equivalents** PARI/GP `matreduce`.

---

<sub>Generated by runedoc from lib/math/linalg/mat\_sig.sml; do not edit.</sub>

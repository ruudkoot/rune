# signature LATTICE

[Linear Algebra](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **LATTICE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/lattice\_sig.sml](../../../../../lib/math/linalg/lattice_sig.sml) |

## Synopsis

```sml
signature LATTICE
structure Lattice :> LATTICE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lattice`](../str/Lattice.md) |  | [lib/math/linalg/lattice.sml](../../../../../lib/math/linalg/lattice.sml) |

Exact and real lattice reduction, integer relation detection, short and
closest vector enumeration, and lattice automorphism/isomorphism groups.

Covers LLL / L^2 ([`lll`](#val-lll), [`lllGram`](#val-lllgram), [`lllBall`](#val-lllball)), [`linDep`](#val-lindep) / [`algDep`](#val-algdep),
Fincke-Pohst enumeration ([`qfMinim`](#val-qfminim), [`qfCvp`](#val-qfcvp), [`qfRep`](#val-qfrep), [`forQfVec`](#val-forqfvec)),
Plesken-Souvignier backtracking ([`qfAuto`](#val-qfauto), [`qfIsomInit`](#val-qfisominit), [`qfIsom`](#val-qfisom),
[`qfOrbits`](#val-qforbits)), and Voronoi perfection rank ([`qfPerfection`](#val-qfperfection)).

**Equivalents** PARI/GP `qflll`, `qflllgram`, `lindep`, `algdep`, `qfminim`,
`qfcvp`, `qfrep`, `forqfvec`, `qfauto`, `qfautoexport`, `qfisominit`,
`qfisom`, `qforbits`, `qfperfection`; FLINT `fmpz_lll.h`; SageMath
`IntegerLattice`.

## Contents

[Types](#types) &middot;
[LLL / L^2 reduction and integer relations](#lll--l2-reduction-and-integer-relations) &middot;
[Fincke-Pohst short/closest vectors and representation counts](#fincke-pohst-shortclosest-vectors-and-representation-counts) &middot;
[Lattice automorphisms, isomorphisms, orbits, and perfection](#lattice-automorphisms-isomorphisms-orbits-and-perfection)

## Interface

<pre>
signature LATTICE =
sig
  type <a href="#type-isom_data">isom_data</a>
  type <a href="#type-minim_result">minim_result</a> = {
    <a href="#fld-minim_result.count">count</a> : IntInf.int,
    <a href="#fld-minim_result.maxnorm">maxNorm</a> : Rational.t,
    <a href="#fld-minim_result.vectors">vectors</a> : IntInf.int vector list
  }
  type <a href="#type-cvp_result">cvp_result</a> = {
    <a href="#fld-cvp_result.count">count</a> : IntInf.int,
    <a href="#fld-cvp_result.maxdist">maxDist</a> : RealBall.t,
    <a href="#fld-cvp_result.vectors">vectors</a> : IntInf.int vector list
  }
  type <a href="#type-auto_group">auto_group</a> = {
    <a href="#fld-auto_group.order">order</a> : IntInf.int,
    <a href="#fld-auto_group.generators">generators</a> : IntMat.t list
  }
  val <a href="#val-lll">lll</a> : {<a href="#fld-lll.delta">delta</a> : Rational.t, <a href="#fld-lll.removedeps">removeDeps</a> : bool} -&gt; IntMat.t -&gt; IntMat.t
  val <a href="#val-lllgram">lllGram</a> : {<a href="#fld-lllgram.delta">delta</a> : Rational.t} -&gt; IntMat.t -&gt; IntMat.t
  val <a href="#val-lllball">lllBall</a> : {<a href="#fld-lllball.prec">prec</a> : int, <a href="#fld-lllball.delta">delta</a> : Rational.t} -&gt; BallLinAlg.real_mat -&gt; IntMat.t
  val <a href="#val-lindep">linDep</a> : {<a href="#fld-lindep.prec">prec</a> : int, <a href="#fld-lindep.bitdrop">bitDrop</a> : int option} -&gt; ComplexBall.t vector -&gt; IntInf.int vector
  val <a href="#val-algdep">algDep</a> : {<a href="#fld-algdep.prec">prec</a> : int, <a href="#fld-algdep.degree">degree</a> : int, <a href="#fld-algdep.bitdrop">bitDrop</a> : int option} -&gt; ComplexBall.t -&gt; IntPoly.t
  val <a href="#val-qfminim">qfMinim</a> : {<a href="#fld-qfminim.gram">gram</a> : IntMat.t, <a href="#fld-qfminim.boundopt">boundOpt</a> : IntInf.int option, <a href="#fld-qfminim.maxvecsopt">maxVecsOpt</a> : int option} -&gt; minim_result
  val <a href="#val-qfcvp">qfCvp</a> : int -&gt; {<a href="#fld-qfcvp.gram">gram</a> : IntMat.t, <a href="#fld-qfcvp.target">target</a> : RealBall.t vector, <a href="#fld-qfcvp.boundopt">boundOpt</a> : RealBall.t option, <a href="#fld-qfcvp.maxvecsopt">maxVecsOpt</a> : int option} -&gt; cvp_result
  val <a href="#val-qfrep">qfRep</a> : {<a href="#fld-qfrep.gram">gram</a> : IntMat.t, <a href="#fld-qfrep.bound">bound</a> : int, <a href="#fld-qfrep.oddonly">oddOnly</a> : bool} -&gt; IntInf.int vector
  val <a href="#val-forqfvec">forQfVec</a> : IntMat.t * IntInf.int -&gt; IntInf.int vector MathIter.stream
  val <a href="#val-qfauto">qfAuto</a> : IntMat.t * IntMat.t list -&gt; auto_group
  val <a href="#val-qfautoexport">qfAutoExport</a> : auto_group * string -&gt; string
  val <a href="#val-qfisominit">qfIsomInit</a> : IntMat.t * IntInf.int option -&gt; isom_data
  val <a href="#val-qfisom">qfIsom</a> : isom_data * IntMat.t -&gt; IntMat.t option
  val <a href="#val-qforbits">qfOrbits</a> : auto_group * IntInf.int vector list -&gt; IntInf.int vector list list
  val <a href="#val-qfperfection">qfPerfection</a> : IntMat.t -&gt; int
end
</pre>

## Types

### <a name="type-isom_data"></a>`isom_data`

```sml
type isom_data
```

Precomputed invariants for Plesken-Souvignier lattice isomorphism testing (`qfisominit`).

### <a name="type-minim_result"></a>`minim_result`

```sml
type minim_result = {
  count : IntInf.int,
  maxNorm : Rational.t,
  vectors : IntInf.int vector list
}
```

Result of Fincke-Pohst short-vector enumeration (`qfminim`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minim_result.count"></a>`count` | `IntInf.int` | Total count of nonzero lattice vectors of norm `<= bound` (both `+/- v`). |
| <a name="fld-minim_result.maxnorm"></a>`maxNorm` | `Rational.t` | Maximum norm among enumerated vectors. |
| <a name="fld-minim_result.vectors"></a>`vectors` | `IntInf.int vector list` | Up to `maxVecs` half-space representatives `v`. |

### <a name="type-cvp_result"></a>`cvp_result`

```sml
type cvp_result = {
  count : IntInf.int,
  maxDist : RealBall.t,
  vectors : IntInf.int vector list
}
```

Result of closest vector problem (`qfcvp`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cvp_result.count"></a>`count` | `IntInf.int` | Total count of closest lattice vectors within distance bound. |
| <a name="fld-cvp_result.maxdist"></a>`maxDist` | `RealBall.t` | Maximum squared distance `(x - target)^T * gram * (x - target)`. |
| <a name="fld-cvp_result.vectors"></a>`vectors` | `IntInf.int vector list` | Up to `maxVecs` closest lattice vectors `x`. |

### <a name="type-auto_group"></a>`auto_group`

```sml
type auto_group = {
  order : IntInf.int,
  generators : IntMat.t list
}
```

Result of lattice automorphism group computation (`qfauto`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-auto_group.order"></a>`order` | `IntInf.int` | Exact order of the finite automorphism group `Aut(gram)`. |
| <a name="fld-auto_group.generators"></a>`generators` | `IntMat.t list` | Unimodular integer generating matrices of `Aut(gram)`. |

## LLL / L^2 reduction and integer relations

### <a name="val-lll"></a>`lll`

```sml
val lll : {delta : Rational.t, removeDeps : bool} -> IntMat.t -> IntMat.t
```

`lll {delta, removeDeps} basisCols` computes the unimodular LLL / L^2 transformation matrix `U` reducing column lattice `basisCols`.

**Equivalents** PARI/GP `qflll`; FLINT `fmpz_lll`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lll.delta"></a>`delta` | `Rational.t` |  |
| <a name="fld-lll.removedeps"></a>`removeDeps` | `bool` |  |

### <a name="val-lllgram"></a>`lllGram`

```sml
val lllGram : {delta : Rational.t} -> IntMat.t -> IntMat.t
```

`lllGram {delta} gram` computes unimodular `U` reducing symmetric positive-semidefinite Gram matrix `gram` (`U^T * gram * U`).

**Equivalents** PARI/GP `qflllgram`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lllgram.delta"></a>`delta` | `Rational.t` |  |

### <a name="val-lllball"></a>`lllBall`

```sml
val lllBall : {prec : int, delta : Rational.t} -> BallLinAlg.real_mat -> IntMat.t
```

`lllBall {prec, delta} basisCols` computes unimodular LLL transformation `U` for a real ball basis matrix.

**Equivalents** PARI/GP `qflll` on real matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lllball.prec"></a>`prec` | `int` |  |
| <a name="fld-lllball.delta"></a>`delta` | `Rational.t` |  |

### <a name="val-lindep"></a>`linDep`

```sml
val linDep : {prec : int, bitDrop : int option} -> ComplexBall.t vector -> IntInf.int vector
```

`linDep {prec, bitDrop} xs` finds a small nonzero integer vector `m` with `sum m_i * x_i ~ 0` via LLL / PSLQ.

**Equivalents** PARI/GP `lindep`; mpmath `identify`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lindep.prec"></a>`prec` | `int` |  |
| <a name="fld-lindep.bitdrop"></a>`bitDrop` | `int option` |  |

### <a name="val-algdep"></a>`algDep`

```sml
val algDep : {prec : int, degree : int, bitDrop : int option} -> ComplexBall.t -> IntPoly.t
```

`algDep {prec, degree, bitDrop} z` finds an irreducible integer polynomial of degree `<= degree` nearly vanishing at `z`.

**Equivalents** PARI/GP `algdep`; SageMath `algdep`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-algdep.prec"></a>`prec` | `int` |  |
| <a name="fld-algdep.degree"></a>`degree` | `int` |  |
| <a name="fld-algdep.bitdrop"></a>`bitDrop` | `int option` |  |

## Fincke-Pohst short/closest vectors and representation counts

### <a name="val-qfminim"></a>`qfMinim`

```sml
val qfMinim : {gram : IntMat.t, boundOpt : IntInf.int option, maxVecsOpt : int option} -> minim_result
```

`qfMinim {gram, boundOpt, maxVecsOpt}` enumerates nonzero `x in Z^n` with `x^T * gram * x <= bound` (minimal norm if `NONE`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gram` is not positive definite.

**Equivalents** PARI/GP `qfminim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qfminim.gram"></a>`gram` | `IntMat.t` |  |
| <a name="fld-qfminim.boundopt"></a>`boundOpt` | `IntInf.int option` |  |
| <a name="fld-qfminim.maxvecsopt"></a>`maxVecsOpt` | `int option` |  |

### <a name="val-qfcvp"></a>`qfCvp`

```sml
val qfCvp : int -> {gram : IntMat.t, target : RealBall.t vector, boundOpt : RealBall.t option, maxVecsOpt : int option} -> cvp_result
```

`qfCvp prec {gram, target, boundOpt, maxVecsOpt}` finds lattice vectors `x in Z^n` closest to `target` under quadratic form `gram`.

**Equivalents** PARI/GP `qfcvp`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qfcvp.gram"></a>`gram` | `IntMat.t` |  |
| <a name="fld-qfcvp.target"></a>`target` | `RealBall.t vector` |  |
| <a name="fld-qfcvp.boundopt"></a>`boundOpt` | `RealBall.t option` |  |
| <a name="fld-qfcvp.maxvecsopt"></a>`maxVecsOpt` | `int option` |  |

### <a name="val-qfrep"></a>`qfRep`

```sml
val qfRep : {gram : IntMat.t, bound : int, oddOnly : bool} -> IntInf.int vector
```

`qfRep {gram, bound, oddOnly}` returns `[r_1, ..., r_bound]` counting half-representations `x^T * gram * x = 2*k` (or `k`).

**Equivalents** PARI/GP `qfrep`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qfrep.gram"></a>`gram` | `IntMat.t` |  |
| <a name="fld-qfrep.bound"></a>`bound` | `int` |  |
| <a name="fld-qfrep.oddonly"></a>`oddOnly` | `bool` |  |

### <a name="val-forqfvec"></a>`forQfVec`

```sml
val forQfVec : IntMat.t * IntInf.int -> IntInf.int vector MathIter.stream
```

`forQfVec (gram, bound)` lazily streams all nonzero half-space lattice vectors `x` with `x^T * gram * x <= bound`.

**Equivalents** PARI/GP `forqfvec`.

## Lattice automorphisms, isomorphisms, orbits, and perfection

### <a name="val-qfauto"></a>`qfAuto`

```sml
val qfAuto : IntMat.t * IntMat.t list -> auto_group
```

`qfAuto (gram, extraGrams)` computes the finite automorphism group `Aut(gram)` via Plesken-Souvignier backtracking.

**Equivalents** PARI/GP `qfauto`.

### <a name="val-qfautoexport"></a>`qfAutoExport`

```sml
val qfAutoExport : auto_group * string -> string
```

`qfAutoExport (grp, format)` exports `grp` as a GAP (`"gap"`) or Magma (`"magma"`) group specification string.

**Equivalents** PARI/GP `qfautoexport`.

### <a name="val-qfisominit"></a>`qfIsomInit`

```sml
val qfIsomInit : IntMat.t * IntInf.int option -> isom_data
```

`qfIsomInit (gram, maxNormOpt)` precomputes canonical fingerprints for isomorphism testing against `gram`.

**Equivalents** PARI/GP `qfisominit`.

### <a name="val-qfisom"></a>`qfIsom`

```sml
val qfIsom : isom_data * IntMat.t -> IntMat.t option
```

`qfIsom (g1, g2)` returns `SOME U` (unimodular with `U^T * g1 * U = g2`) if `g1` and `g2` are isometric, else `NONE`.

**Equivalents** PARI/GP `qfisom`.

### <a name="val-qforbits"></a>`qfOrbits`

```sml
val qfOrbits : auto_group * IntInf.int vector list -> IntInf.int vector list list
```

`qfOrbits (grp, vecs)` partitions `vecs` into disjoint orbits under the finite matrix group `grp`.

**Equivalents** PARI/GP `qforbits`.

### <a name="val-qfperfection"></a>`qfPerfection`

```sml
val qfPerfection : IntMat.t -> int
```

`qfPerfection gram` computes the perfection rank of positive-definite Gram matrix `gram`.

**Equivalents** PARI/GP `qfperfection`.

---

<sub>Generated by runedoc from lib/math/linalg/lattice\_sig.sml; do not edit.</sub>

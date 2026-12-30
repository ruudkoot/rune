# signature ASSOC_ALG

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **ASSOC_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 50 of 50 entries documented |
| Tests | not listed |
| Source | [lib/math/ncalg/assoc\_alg\_sig.sml](../../../../../lib/math/ncalg/assoc_alg_sig.sml) |

## Synopsis

```sml
signature ASSOC_ALG
structure AssocAlg :> ASSOC_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AssocAlg`](../str/AssocAlg.md) |  | [lib/math/ncalg/assoc\_alg.sml](../../../../../lib/math/ncalg/assoc_alg.sml) |

Finite-dimensional associative algebras over `Q`, `F_p`, or arbitrary runtime
[`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) given by multiplication tables: Wedderburn-Malcev radical
and simple decomposition, center, subalgebras, quotients, tensor products,
group algebras, and isomorphism testing.

Extracted from `lib/math/csa` into `lib/math/ncalg` in Pillar 0 with zero
`lib/math/nf` dependency (relative quaternion algebras over number-field
centers plug in via explicit pure hook [`rel_quat_hook`](#type-rel_quat_hook) supplied by
`lib/math/csa`), enabling `lib/math/rep` and `lib/math/lie` to build cleanly
on [`AssocAlg`](../str/AssocAlg.md) without dependency cycles.

**Equivalents** Magma `AssociativeAlgebra`, `JacobsonRadical`, `Centre`,
`DirectSumDecomposition`, `WedderburnDecomposition`; PARI/GP `algtableinit`,
`algradical`, `algsimpledec`, `algcenter`, `algsubalg`, `algquotient`,
`algtensor`, `alggroup`, `algisisom`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Element arithmetic and linear representation](#element-arithmetic-and-linear-representation) &middot;
[Structural predicates, Wedderburn decomposition, and algebra constructions](#structural-predicates-wedderburn-decomposition-and-algebra-constructions)

## Interface

<pre>
signature ASSOC_ALG =
sig
  type <a href="#type-t">t</a>
  eqtype <a href="#type-elt">elt</a>
  type 'k <a href="#type-gen_alg">gen_alg</a> = {
    <a href="#fld-gen_alg.field">field</a> : 'k RingCtx.field_ctx,
    <a href="#fld-gen_alg.dim">dim</a> : int,
    <a href="#fld-gen_alg.oneopt">oneOpt</a> : 'k vector option,
    <a href="#fld-gen_alg.multables">mulTables</a> : 'k MatCtx.mat vector
  }
  datatype <a href="#type-alg_kind">alg_kind</a> =
      <a href="#con-tablealg">TableAlg</a>
    | <a href="#con-cyclicalg">CyclicAlg</a>
    | <a href="#con-quatalg">QuatAlg</a>
  type <a href="#type-rel_quat_hook">rel_quat_hook</a> = {
    <a href="#fld-rel_quat_hook.isdivision">isDivision</a> : t -&gt; bool option,
    <a href="#fld-rel_quat_hook.isisom">isIsom</a> : t * t -&gt; RatMat.t option
  }
  val <a href="#val-tableinit">tableInit</a> : RatMat.t vector * IntInf.int option -&gt; t
  val <a href="#val-geninit">genInit</a> : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -&gt; 'k gen_alg
  val <a href="#val-genmul">genMul</a> : 'k gen_alg * 'k vector * 'k vector -&gt; 'k vector
  val <a href="#val-genalgebractx">genAlgebraCtx</a> : 'k gen_alg -&gt; ('k, 'k vector) RingCtx.algebra_ctx
  val <a href="#val-groupalg">groupAlg</a> : Perm.t list * IntInf.int option -&gt; t
  val <a href="#val-groupcenter">groupCenter</a> : Perm.t list * IntInf.int option -&gt; t
  val <a href="#val-dim">dim</a> : t -&gt; int
  val <a href="#val-char">char</a> : t -&gt; IntInf.int
  val <a href="#val-algtype">algType</a> : t -&gt; alg_kind
  val <a href="#val-multable">mulTable</a> : t -&gt; RatMat.t vector
  val <a href="#val-fromcoords">fromCoords</a> : Rational.t vector -&gt; elt
  val <a href="#val-tocoords">toCoords</a> : elt -&gt; Rational.t vector
  val <a href="#val-add">add</a> : t * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : t * elt * elt -&gt; elt
  val <a href="#val-neg">neg</a> : t * elt -&gt; elt
  val <a href="#val-mul">mul</a> : t * elt * elt -&gt; elt
  val <a href="#val-sqr">sqr</a> : t * elt -&gt; elt
  val <a href="#val-pow">pow</a> : t * elt * IntInf.int -&gt; elt
  val <a href="#val-isinv">isInv</a> : t * elt -&gt; elt option
  val <a href="#val-isdivl">isDivL</a> : t * elt * elt -&gt; elt option
  val <a href="#val-divr">divR</a> : t * elt * elt -&gt; elt option
  val <a href="#val-poleval">polEval</a> : t * RatPoly.t * elt -&gt; elt
  val <a href="#val-tomatrix">toMatrix</a> : t * elt * bool -&gt; RatMat.t
  val <a href="#val-charpoly">charPoly</a> : t * elt -&gt; RatPoly.t
  val <a href="#val-norm">norm</a> : t * elt -&gt; Rational.t
  val <a href="#val-trace">trace</a> : t * elt -&gt; Rational.t
  val <a href="#val-invol">invol</a> : t * elt -&gt; elt
  val <a href="#val-random">random</a> : Random.gen * t * IntInf.int -&gt; elt * Random.gen
  val <a href="#val-isassociative">isAssociative</a> : RatMat.t vector * IntInf.int option -&gt; bool
  val <a href="#val-iscommutative">isCommutative</a> : t -&gt; bool
  val <a href="#val-issimple">isSimple</a> : t -&gt; bool
  val <a href="#val-issemisimple">isSemisimple</a> : t -&gt; bool
  val <a href="#val-isdivision">isDivision</a> : t -&gt; bool
  val <a href="#val-isdivisionwithhook">isDivisionWithHook</a> : rel_quat_hook -&gt; t -&gt; bool
  val <a href="#val-radical">radical</a> : t -&gt; RatMat.t
  val <a href="#val-center">center</a> : t -&gt; t * RatMat.t
  val <a href="#val-simpledec">simpleDec</a> : t -&gt; RatMat.t * (t * RatMat.t) list
  val <a href="#val-centralproj">centralProj</a> : t * elt list -&gt; (t * RatMat.t) list
  val <a href="#val-subalg">subAlg</a> : t * RatMat.t -&gt; t * RatMat.t
  val <a href="#val-quotient">quotient</a> : t * RatMat.t -&gt; t * RatMat.t
  val <a href="#val-tensor">tensor</a> : t * t -&gt; t
  val <a href="#val-primesubalg">primeSubAlg</a> : t -&gt; t * RatMat.t
  val <a href="#val-isisom">isIsom</a> : t * t -&gt; RatMat.t option
  val <a href="#val-isisomwithhook">isIsomWithHook</a> : rel_quat_hook -&gt; t * t -&gt; RatMat.t option
  val <a href="#val-ringctx">ringCtx</a> : t -&gt; elt RingCtx.ring_ctx
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Finite-dimensional associative algebra over `Q` or `F_p` specified by multiplication matrices `[M_1, ..., M_d]`.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Element represented as a row coordinate vector in the algebra's basis.

### <a name="type-gen_alg"></a>`gen_alg`

```sml
type 'k gen_alg = {
  field : 'k RingCtx.field_ctx,
  dim : int,
  oneOpt : 'k vector option,
  mulTables : 'k MatCtx.mat vector
}
```

Generic structure-constant associative algebra over an arbitrary runtime [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gen_alg.field"></a>`field` | `'k RingCtx.field_ctx` |  |
| <a name="fld-gen_alg.dim"></a>`dim` | `int` |  |
| <a name="fld-gen_alg.oneopt"></a>`oneOpt` | `'k vector option` |  |
| <a name="fld-gen_alg.multables"></a>`mulTables` | `'k MatCtx.mat vector` |  |

### <a name="type-alg_kind"></a>`alg_kind`

```sml
datatype alg_kind =
    TableAlg
  | CyclicAlg
  | QuatAlg
```

Algebra representation kind matching PARI `algtype`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tablealg"></a>`TableAlg` |  | General multiplication-table algebra (`algtableinit`). |
| <a name="con-cyclicalg"></a>`CyclicAlg` |  | Cyclic algebra `(L/K, sigma, b)`. |
| <a name="con-quatalg"></a>`QuatAlg` |  | Quaternion algebra `(a, b)_K`. |

### <a name="type-rel_quat_hook"></a>`rel_quat_hook`

```sml
type rel_quat_hook = {
  isDivision : t -> bool option,
  isIsom : t * t -> RatMat.t option
}
```

Optional pure hook supplied by `lib/math/csa` for relative quaternion algebras over a number-field center (`dim Z > 1`, `d = 4 * dim Z`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rel_quat_hook.isdivision"></a>`isDivision` | `t -> bool option` |  |
| <a name="fld-rel_quat_hook.isisom"></a>`isIsom` | `t * t -> RatMat.t option` |  |

## Construction and inspection

### <a name="val-tableinit"></a>`tableInit`

```sml
val tableInit : RatMat.t vector * IntInf.int option -> t
```

`tableInit (mulTables, primeOpt)` builds an associative algebra from multiplication matrices over `Q` (`NONE`) or `F_p` (`SOME p`).

**Equivalents** Magma `AssociativeAlgebra`; PARI/GP `algtableinit`.

### <a name="val-geninit"></a>`genInit`

```sml
val genInit : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -> 'k gen_alg
```

`genInit (ctx, mulTables)` validates and constructs a generic associative algebra over runtime field `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if tables are malformed or non-associative.

**Equivalents** Magma `AssociativeAlgebra<K, n | ...>`.

### <a name="val-genmul"></a>`genMul`

```sml
val genMul : 'k gen_alg * 'k vector * 'k vector -> 'k vector
```

`genMul (al, x, y)` multiplies coordinate vectors `x` and `y` in generic algebra `al`.

### <a name="val-genalgebractx"></a>`genAlgebraCtx`

```sml
val genAlgebraCtx : 'k gen_alg -> ('k, 'k vector) RingCtx.algebra_ctx
```

`genAlgebraCtx al` exposes generic algebra `al` as a first-class [`RingCtx.algebra_ctx`](../../algebra/sig/RING_CTX.md#type-algebra_ctx).

### <a name="val-groupalg"></a>`groupAlg`

```sml
val groupAlg : Perm.t list * IntInf.int option -> t
```

`groupAlg (group, primeOpt)` builds the group algebra `K[G]` of finite permutation group `group`.

**Equivalents** Magma `GroupAlgebra`; PARI/GP `alggroup`.

### <a name="val-groupcenter"></a>`groupCenter`

```sml
val groupCenter : Perm.t list * IntInf.int option -> t
```

`groupCenter (group, primeOpt)` builds the center `Z(K[G])` of the group algebra `K[G]`.

**Equivalents** PARI/GP `alggroupcenter`.

### <a name="val-dim"></a>`dim`

```sml
val dim : t -> int
```

`dim al` returns the dimension `d` of `al` over its base field.

**Equivalents** Magma `Dimension`; PARI/GP `algdim`.

### <a name="val-char"></a>`char`

```sml
val char : t -> IntInf.int
```

`char al` returns the characteristic `p` (`0` for `Q`).

**Equivalents** Magma `Characteristic`; PARI/GP `algchar`.

### <a name="val-algtype"></a>`algType`

```sml
val algType : t -> alg_kind
```

`algType al` returns the representation kind of `al`.

**Equivalents** PARI/GP `algtype`.

### <a name="val-multable"></a>`mulTable`

```sml
val mulTable : t -> RatMat.t vector
```

`mulTable al` returns the multiplication matrices `[M_1, ..., M_d]`.

**Equivalents** PARI/GP `algmultable`.

## Element arithmetic and linear representation

### <a name="val-fromcoords"></a>`fromCoords`

```sml
val fromCoords : Rational.t vector -> elt
```

`fromCoords cs` builds an algebra element from basis coordinates.

### <a name="val-tocoords"></a>`toCoords`

```sml
val toCoords : elt -> Rational.t vector
```

`toCoords x` returns basis coordinates of `x`.

### <a name="val-add"></a>`add`

```sml
val add : t * elt * elt -> elt
```

`add (al, x, y)` computes `x + y`.

**Equivalents** PARI/GP `algadd`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * elt * elt -> elt
```

`sub (al, x, y)` computes `x - y`.

**Equivalents** PARI/GP `algsub`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t * elt -> elt
```

`neg (al, x)` computes `-x`.

**Equivalents** PARI/GP `algneg`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * elt * elt -> elt
```

`mul (al, x, y)` computes `x * y`.

**Equivalents** PARI/GP `algmul`.

### <a name="val-sqr"></a>`sqr`

```sml
val sqr : t * elt -> elt
```

`sqr (al, x)` computes `x^2`.

**Equivalents** PARI/GP `algsqr`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * elt * IntInf.int -> elt
```

`pow (al, x, n)` computes `x^n` for signed integer `n`.

**Equivalents** PARI/GP `algpow`.

### <a name="val-isinv"></a>`isInv`

```sml
val isInv : t * elt -> elt option
```

`isInv (al, x)` returns `SOME (x^-1)` if `x` is invertible, else `NONE`.

**Equivalents** Magma `IsUnit`; PARI/GP `algisinv`, `alginv`.

### <a name="val-isdivl"></a>`isDivL`

```sml
val isDivL : t * elt * elt -> elt option
```

`isDivL (al, x, y)` returns `SOME z` with `x * z = y`, or `NONE` if no left quotient exists.

**Equivalents** PARI/GP `algisdivl`, `algdivl`.

### <a name="val-divr"></a>`divR`

```sml
val divR : t * elt * elt -> elt option
```

`divR (al, x, y)` returns `SOME z` with `z * y = x`, or `NONE`.

**Equivalents** PARI/GP `algdivr`.

### <a name="val-poleval"></a>`polEval`

```sml
val polEval : t * RatPoly.t * elt -> elt
```

`polEval (al, poly, x)` evaluates scalar polynomial `poly(x)` in `al`.

**Equivalents** PARI/GP `algpoleval`.

### <a name="val-tomatrix"></a>`toMatrix`

```sml
val toMatrix : t * elt * bool -> RatMat.t
```

`toMatrix (al, x, rightMul)` returns the matrix of multiplication by `x` (`rightMul = true` for right multiplication).

**Equivalents** Magma `RepresentationMatrix`; PARI/GP `algtomatrix`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : t * elt -> RatPoly.t
```

`charPoly (al, x)` returns the reduced/regular characteristic polynomial of `x`.

**Equivalents** Magma `CharacteristicPolynomial`; PARI/GP `algcharpoly`.

### <a name="val-norm"></a>`norm`

```sml
val norm : t * elt -> Rational.t
```

`norm (al, x)` returns the norm of `x`.

**Equivalents** Magma `Norm`; PARI/GP `algnorm`.

### <a name="val-trace"></a>`trace`

```sml
val trace : t * elt -> Rational.t
```

`trace (al, x)` returns the trace of `x`.

**Equivalents** Magma `Trace`; PARI/GP `algtrace`.

### <a name="val-invol"></a>`invol`

```sml
val invol : t * elt -> elt
```

`invol (al, x)` applies the canonical involution to `x`.

**Equivalents** PARI/GP `alginvol`.

### <a name="val-random"></a>`random`

```sml
val random : Random.gen * t * IntInf.int -> elt * Random.gen
```

`random (rng, al, bound)` draws a random element of `al` with bounded coefficients.

**Equivalents** PARI/GP `algrandom`.

## Structural predicates, Wedderburn decomposition, and algebra constructions

### <a name="val-isassociative"></a>`isAssociative`

```sml
val isAssociative : RatMat.t vector * IntInf.int option -> bool
```

`isAssociative (mulTables, primeOpt)` checks whether multiplication tables define an associative algebra.

**Equivalents** Magma `IsAssociative`; PARI/GP `algisassociative`.

### <a name="val-iscommutative"></a>`isCommutative`

```sml
val isCommutative : t -> bool
```

`isCommutative al` checks whether `al` is commutative.

**Equivalents** Magma `IsCommutative`; PARI/GP `algiscommutative`.

### <a name="val-issimple"></a>`isSimple`

```sml
val isSimple : t -> bool
```

`isSimple al` checks whether `al` is a simple algebra.

**Equivalents** Magma `IsSimple`; PARI/GP `algissimple`.

### <a name="val-issemisimple"></a>`isSemisimple`

```sml
val isSemisimple : t -> bool
```

`isSemisimple al` checks whether the Jacobson radical of `al` is zero.

**Equivalents** Magma `IsSemisimple`; PARI/GP `algissemisimple`.

### <a name="val-isdivision"></a>`isDivision`

```sml
val isDivision : t -> bool
```

`isDivision al` checks whether `al` is a division algebra over `Q` or `F_p` (use [`isDivisionWithHook`](#val-isdivisionwithhook) when center is a number field of degree `> 1`).

**Equivalents** PARI/GP `algisdivision`.

### <a name="val-isdivisionwithhook"></a>`isDivisionWithHook`

```sml
val isDivisionWithHook : rel_quat_hook -> t -> bool
```

`isDivisionWithHook hook al` tests division algebra using `hook` for relative quaternion algebras over number fields.

### <a name="val-radical"></a>`radical`

```sml
val radical : t -> RatMat.t
```

`radical al` returns a row-basis matrix of the Jacobson radical `rad(al)`.

**Equivalents** Magma `JacobsonRadical`; PARI/GP `algradical`.

### <a name="val-center"></a>`center`

```sml
val center : t -> t * RatMat.t
```

`center al` returns `(centerAlg, inclusionMat)` for the center `Z(al)`.

**Equivalents** Magma `Centre`; PARI/GP `algcenter`.

### <a name="val-simpledec"></a>`simpleDec`

```sml
val simpleDec : t -> RatMat.t * (t * RatMat.t) list
```

`simpleDec al` computes `(radicalBasis, [(simpleFactor, projMat)])` via Wedderburn-Malcev decomposition.

**Equivalents** Magma `DirectSumDecomposition`; PARI/GP `algsimpledec`.

### <a name="val-centralproj"></a>`centralProj`

```sml
val centralProj : t * elt list -> (t * RatMat.t) list
```

`centralProj (al, idempotents)` decomposes `al` along central orthogonal idempotents.

**Equivalents** PARI/GP `algcentralproj`.

### <a name="val-subalg"></a>`subAlg`

```sml
val subAlg : t * RatMat.t -> t * RatMat.t
```

`subAlg (al, basisMat)` constructs the subalgebra generated by the rows of `basisMat`.

**Equivalents** Magma `sub<al | ...>`; PARI/GP `algsubalg`.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : t * RatMat.t -> t * RatMat.t
```

`quotient (al, idealBasis)` constructs the quotient algebra `al / I` (row basis `idealBasis`).

**Equivalents** Magma `quo<al | I>`; PARI/GP `algquotient`.

### <a name="val-tensor"></a>`tensor`

```sml
val tensor : t * t -> t
```

`tensor (al1, al2)` constructs the tensor product algebra `al1 (x) al2`.

**Equivalents** Magma `TensorProduct`; PARI/GP `algtensor`.

### <a name="val-primesubalg"></a>`primeSubAlg`

```sml
val primeSubAlg : t -> t * RatMat.t
```

`primeSubAlg al` computes the prime subalgebra (over `F_p` or `Q`) of `al`.

**Equivalents** PARI/GP `algprimesubalg`.

### <a name="val-isisom"></a>`isIsom`

```sml
val isIsom : t * t -> RatMat.t option
```

`isIsom (al1, al2)` returns `SOME isoMat` if `al1` and `al2` are isomorphic algebras, else `NONE`.

**Equivalents** Magma `IsIsomorphic`; PARI/GP `algisisom`.

### <a name="val-isisomwithhook"></a>`isIsomWithHook`

```sml
val isIsomWithHook : rel_quat_hook -> t * t -> RatMat.t option
```

`isIsomWithHook hook (al1, al2)` tests algebra isomorphism using `hook` for relative quaternion algebras over number fields.

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : t -> elt RingCtx.ring_ctx
```

`ringCtx al` exposes `al` as a first-class (possibly non-commutative) [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

---

<sub>Generated by runedoc from lib/math/ncalg/assoc\_alg\_sig.sml; do not edit.</sub>

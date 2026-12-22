# signature ASSOC_ALG

[Associative &amp; Central Simple Algebras](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **ASSOC_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/math/csa/assoc\_alg\_sig.sml](../../../../../lib/math/csa/assoc_alg_sig.sml) |

## Synopsis

```sml
signature ASSOC_ALG
structure AssocAlg :> ASSOC_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AssocAlg`](../str/AssocAlg.md) |  | [lib/math/csa/assoc\_alg.sml](../../../../../lib/math/csa/assoc_alg.sml) |

Finite-dimensional associative algebras over `Q`, `F_p`, or a number field
given by multiplication tables: Wedderburn-Malcev radical and simple
decomposition, center, subalgebras, quotients, tensor products, group
algebras, and isomorphism testing.

**Equivalents** PARI/GP `algtableinit`, `algadd`, `algsub`, `algneg`, `algmul`,
`algsqr`, `algpow`, `alginv`, `algdivl`, `algdivr`, `algpoleval`, `algdim`,
`algchar`, `algcharpoly`, `algnorm`, `algtrace`, `algtomatrix`, `algcenter`,
`algradical`, `algisassociative`, `algiscommutative`, `algissimple`,
`algissemisimple`, `algisdivision`, `algisinv`, `algisdivl`, `algisisom`,
`algsimpledec`, `algcentralproj`, `algsubalg`, `algquotient`, `algtensor`,
`algprimesubalg`, `alggroup`, `alggroupcenter`, `algrandom`, `alginvol`,
`algtype`, `algmultable`.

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
  datatype <a href="#type-alg_kind">alg_kind</a> =
      <a href="#con-tablealg">TableAlg</a>
    | <a href="#con-cyclicalg">CyclicAlg</a>
    | <a href="#con-quatalg">QuatAlg</a>
  val <a href="#val-tableinit">tableInit</a> : RatMat.t vector * IntInf.int option -&gt; t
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
  val <a href="#val-radical">radical</a> : t -&gt; RatMat.t
  val <a href="#val-center">center</a> : t -&gt; t * RatMat.t
  val <a href="#val-simpledec">simpleDec</a> : t -&gt; RatMat.t * (t * RatMat.t) list
  val <a href="#val-centralproj">centralProj</a> : t * elt list -&gt; (t * RatMat.t) list
  val <a href="#val-subalg">subAlg</a> : t * RatMat.t -&gt; t * RatMat.t
  val <a href="#val-quotient">quotient</a> : t * RatMat.t -&gt; t * RatMat.t
  val <a href="#val-tensor">tensor</a> : t * t -&gt; t
  val <a href="#val-primesubalg">primeSubAlg</a> : t -&gt; t * RatMat.t
  val <a href="#val-isisom">isIsom</a> : t * t -&gt; RatMat.t option
  val <a href="#val-ringctx">ringCtx</a> : t -&gt; elt RingCtx.ring_ctx
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Finite-dimensional associative algebra over `Q` or `F_p` specified by left-multiplication matrices `[M_1, ..., M_d]`.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Element represented as a coordinate vector in the algebra's basis.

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

## Construction and inspection

### <a name="val-tableinit"></a>`tableInit`

```sml
val tableInit : RatMat.t vector * IntInf.int option -> t
```

`tableInit (mulTables, primeOpt)` builds an associative algebra from left-multiplication matrices over `Q` (`NONE`) or `F_p` (`SOME p`).

**Equivalents** PARI/GP `algtableinit`.

### <a name="val-groupalg"></a>`groupAlg`

```sml
val groupAlg : Perm.t list * IntInf.int option -> t
```

`groupAlg (group, primeOpt)` builds the group algebra `K[G]` of finite permutation group `group`.

**Equivalents** PARI/GP `alggroup`.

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

**Equivalents** PARI/GP `algdim`.

### <a name="val-char"></a>`char`

```sml
val char : t -> IntInf.int
```

`char al` returns the characteristic `p` (`0` for `Q`).

**Equivalents** PARI/GP `algchar`.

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

`mulTable al` returns the left-multiplication matrices `[M_1, ..., M_d]`.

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

**Equivalents** PARI/GP `algisinv`, `alginv`.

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

`toMatrix (al, x, rightMul)` returns the matrix of left (or right when `rightMul = true`) multiplication by `x`.

**Equivalents** PARI/GP `algtomatrix`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : t * elt -> RatPoly.t
```

`charPoly (al, x)` returns the reduced/regular characteristic polynomial of `x`.

**Equivalents** PARI/GP `algcharpoly`.

### <a name="val-norm"></a>`norm`

```sml
val norm : t * elt -> Rational.t
```

`norm (al, x)` returns the norm `det(L_x)` of `x`.

**Equivalents** PARI/GP `algnorm`.

### <a name="val-trace"></a>`trace`

```sml
val trace : t * elt -> Rational.t
```

`trace (al, x)` returns the trace `Tr(L_x)` of `x`.

**Equivalents** PARI/GP `algtrace`.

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

**Equivalents** PARI/GP `algisassociative`.

### <a name="val-iscommutative"></a>`isCommutative`

```sml
val isCommutative : t -> bool
```

`isCommutative al` checks whether `al` is commutative.

**Equivalents** PARI/GP `algiscommutative`.

### <a name="val-issimple"></a>`isSimple`

```sml
val isSimple : t -> bool
```

`isSimple al` checks whether `al` is a simple algebra.

**Equivalents** PARI/GP `algissimple`.

### <a name="val-issemisimple"></a>`isSemisimple`

```sml
val isSemisimple : t -> bool
```

`isSemisimple al` checks whether the Jacobson radical of `al` is zero.

**Equivalents** PARI/GP `algissemisimple`.

### <a name="val-isdivision"></a>`isDivision`

```sml
val isDivision : t -> bool
```

`isDivision al` checks whether `al` is a division algebra.

**Equivalents** PARI/GP `algisdivision`.

### <a name="val-radical"></a>`radical`

```sml
val radical : t -> RatMat.t
```

`radical al` returns a basis matrix of the Jacobson radical `rad(al)`.

**Equivalents** PARI/GP `algradical`.

### <a name="val-center"></a>`center`

```sml
val center : t -> t * RatMat.t
```

`center al` returns `(centerAlg, inclusionMat)` for the center `Z(al)`.

**Equivalents** PARI/GP `algcenter`.

### <a name="val-simpledec"></a>`simpleDec`

```sml
val simpleDec : t -> RatMat.t * (t * RatMat.t) list
```

`simpleDec al` computes `(radicalBasis, [(simpleFactor, projMat)])` via Wedderburn-Malcev decomposition.

**Equivalents** PARI/GP `algsimpledec`.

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

`subAlg (al, basisMat)` constructs the subalgebra generated by the columns of `basisMat`.

**Equivalents** PARI/GP `algsubalg`.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : t * RatMat.t -> t * RatMat.t
```

`quotient (al, idealBasis)` constructs the quotient algebra `al / I`.

**Equivalents** PARI/GP `algquotient`.

### <a name="val-tensor"></a>`tensor`

```sml
val tensor : t * t -> t
```

`tensor (al1, al2)` constructs the tensor product algebra `al1 (x) al2`.

**Equivalents** PARI/GP `algtensor`.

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

**Equivalents** PARI/GP `algisisom`.

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : t -> elt RingCtx.ring_ctx
```

`ringCtx al` exposes `al` as a first-class (possibly non-commutative) [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

---

<sub>Generated by runedoc from lib/math/csa/assoc\_alg\_sig.sml; do not edit.</sub>

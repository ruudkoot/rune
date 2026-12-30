# signature COXETER_GROUP

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **COXETER_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 67 of 67 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/coxeter\_group\_sig.sml](../../../../../lib/math/lie/coxeter_group_sig.sml) |

## Synopsis

```sml
signature COXETER_GROUP
structure CoxeterGroup :> COXETER_GROUP where type cartan_t = Cartan.t and type root_sys = RootSys.t and type root_datum = RootDatum.t and type perm_grp = PermGroup.t and type 'k mat_grp = 'k MatGroup.t and type fp_grp = FpGroup.t and type braid_grp = BraidGroup.t and type braid_elt = BraidGroup.braid
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CoxeterGroup`](../str/CoxeterGroup.md) | Coxeter groups (`H108`) with interoperable finitely presented ([`FpCoxeter`](#con-fpcoxeter)), root-permutation ([`PermCoxeter`](#con-permcoxeter)), and Tits matrix reflection ([`MatCoxeter`](#con-matcoxeter)) realizations. | [lib/math/lie/coxeter\_group.sml](../../../../../lib/math/lie/coxeter_group.sml) |

Coxeter groups (`H108`) with interoperable finitely presented ([`FpCoxeter`](#con-fpcoxeter)),
root-permutation ([`PermCoxeter`](#con-permcoxeter)), and Tits matrix reflection ([`MatCoxeter`](#con-matcoxeter))
realizations.

Implements Tits reduced-word normal form and exchange-condition reduction,
Coxeter length `l(w)`, left/right descent sets, strong Bruhat order,
parabolic subgroups and minimal coset representatives, longest element `w_0`,
Kazhdan-Lusztig `R`\- and `P`\-polynomials, Poincare polynomials, and links to
[`BRAID_GROUP`](../../group/sig/BRAID_GROUP.md).

**Equivalents** Magma V2.30 `H108` (`Coxeter Groups`), [`CoxeterGroup`](../str/CoxeterGroup.md),
`Length`, `LongestElement`, `ReducedWord`, `LeftDescentSet`,
`RightDescentSet`, `BruhatLessOrEqual`, `BruhatDescendants`,
`ReflectionSubgroup`, `Transversal`, `PoincarePolynomial`, `RPolynomial`,
`KazhdanLusztigPolynomial`, [`BraidGroup`](../../group/str/BraidGroup.md); GAP `CHEVIE`.

## Contents

[Types](#types) &middot;
[Construction and realization conversions](#construction-and-realization-conversions) &middot;
[Elements, Tits reduced words, length, and descents](#elements-tits-reduced-words-length-and-descents) &middot;
[Bruhat order, parabolic subgroups, and coset transversals](#bruhat-order-parabolic-subgroups-and-coset-transversals) &middot;
[Poincare, R-, and Kazhdan-Lusztig polynomials](#poincare-r--and-kazhdan-lusztig-polynomials)

## Interface

<pre>
signature COXETER_GROUP =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxliedim">maxLieDim</a> : int,
    <a href="#fld-budget.maxroots">maxRoots</a> : int,
    <a href="#fld-budget.maxweylorder">maxWeylOrder</a> : int,
    <a href="#fld-budget.maxpbwdegree">maxPbwDegree</a> : int,
    <a href="#fld-budget.maxweightdim">maxWeightDim</a> : int,
    <a href="#fld-budget.maxkllength">maxKlLength</a> : int,
    <a href="#fld-budget.maxkmheight">maxKmHeight</a> : int
  }
  type <a href="#type-cartan_t">cartan_t</a>
  type <a href="#type-root_sys">root_sys</a>
  type <a href="#type-root_datum">root_datum</a>
  type <a href="#type-perm_grp">perm_grp</a>
  type 'k <a href="#type-mat_grp">mat_grp</a>
  type <a href="#type-fp_grp">fp_grp</a>
  type <a href="#type-braid_grp">braid_grp</a>
  type <a href="#type-braid_elt">braid_elt</a>
  type <a href="#type-coxeter_word">coxeter_word</a> = int vector
  datatype <a href="#type-realization">realization</a> =
      <a href="#con-fpcoxeter">FpCoxeter</a>
    | <a href="#con-permcoxeter">PermCoxeter</a>
    | <a href="#con-matcoxeter">MatCoxeter</a>
  type <a href="#type-t">t</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-parabolic_sub">parabolic_sub</a> = {
    <a href="#fld-parabolic_sub.group">group</a> : t,
    <a href="#fld-parabolic_sub.gens">gens</a> : int list,
    <a href="#fld-parabolic_sub.rank">rank</a> : int
  }
  val <a href="#val-fromcartan">fromCartan</a> : budget -&gt; cartan_t * realization -&gt; t
  val <a href="#val-fromname">fromName</a> : budget -&gt; string * realization -&gt; t
  val <a href="#val-fromcoxetermatrix">fromCoxeterMatrix</a> : budget -&gt; IntMat.t * realization -&gt; t
  val <a href="#val-fromrootsystem">fromRootSystem</a> : budget -&gt; root_sys * realization -&gt; t
  val <a href="#val-fromrootdatum">fromRootDatum</a> : budget -&gt; root_datum * realization -&gt; t
  val <a href="#val-realizationkind">realizationKind</a> : t -&gt; realization
  val <a href="#val-asfpcoxeter">asFpCoxeter</a> : t -&gt; t
  val <a href="#val-aspermcoxeter">asPermCoxeter</a> : t -&gt; t
  val <a href="#val-asmatcoxeter">asMatCoxeter</a> : t -&gt; t
  val <a href="#val-topermgroupopt">toPermGroupOpt</a> : t -&gt; perm_grp option
  val <a href="#val-tomatgroupopt">toMatGroupOpt</a> : t -&gt; Rational.t mat_grp option
  val <a href="#val-tofpgroup">toFpGroup</a> : t -&gt; fp_grp
  val <a href="#val-tobraidgroupopt">toBraidGroupOpt</a> : t -&gt; braid_grp option
  val <a href="#val-lifttobraidopt">liftToBraidOpt</a> : t * elt -&gt; braid_elt option
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-cartan">cartan</a> : t -&gt; cartan_t
  val <a href="#val-coxetermatrix">coxeterMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-isfinite">isFinite</a> : t -&gt; bool
  val <a href="#val-iscrystallographic">isCrystallographic</a> : t -&gt; bool
  val <a href="#val-orderopt">orderOpt</a> : t -&gt; IntInf.int option
  val <a href="#val-identity">identity</a> : t -&gt; elt
  val <a href="#val-generator">generator</a> : t * int -&gt; elt
  val <a href="#val-generators">generators</a> : t -&gt; elt list
  val <a href="#val-fromword">fromWord</a> : t * coxeter_word -&gt; elt
  val <a href="#val-reducedword">reducedWord</a> : t * elt -&gt; coxeter_word
  val <a href="#val-topermopt">toPermOpt</a> : t * elt -&gt; Perm.t option
  val <a href="#val-frompermopt">fromPermOpt</a> : t * Perm.t -&gt; elt option
  val <a href="#val-tomatrixopt">toMatrixOpt</a> : t * elt -&gt; RatMat.t option
  val <a href="#val-mul">mul</a> : t * elt * elt -&gt; elt
  val <a href="#val-inv">inv</a> : t * elt -&gt; elt
  val <a href="#val-pow">pow</a> : t * elt * IntInf.int -&gt; elt
  val <a href="#val-conjugate">conjugate</a> : t * elt * elt -&gt; elt
  val <a href="#val-length">length</a> : t * elt -&gt; int
  val <a href="#val-longestelementopt">longestElementOpt</a> : t -&gt; elt option
  val <a href="#val-leftdescents">leftDescents</a> : t * elt -&gt; int list
  val <a href="#val-rightdescents">rightDescents</a> : t * elt -&gt; int list
  val <a href="#val-isleftdescent">isLeftDescent</a> : t * elt * int -&gt; bool
  val <a href="#val-isrightdescent">isRightDescent</a> : t * elt * int -&gt; bool
  val <a href="#val-elements">elements</a> : budget -&gt; t -&gt; (elt list, elt list) MathError.decision
  val <a href="#val-groupctx">groupCtx</a> : t -&gt; elt RingCtx.group_ctx
  val <a href="#val-bruhatlessorequal">bruhatLessOrEqual</a> : t * elt * elt -&gt; bool
  val <a href="#val-bruhatcovers">bruhatCovers</a> : t * elt -&gt; elt list
  val <a href="#val-bruhatdescendants">bruhatDescendants</a> : budget -&gt; t * elt -&gt; (elt list, elt list) MathError.decision
  val <a href="#val-bruhatinterval">bruhatInterval</a> : budget -&gt; t * elt * elt -&gt; (elt list, elt list) MathError.decision
  val <a href="#val-parabolicsubgroup">parabolicSubgroup</a> : t * int list -&gt; parabolic_sub
  val <a href="#val-paraboliccosetdecomp">parabolicCosetDecomp</a> : t * int list * elt -&gt; {<a href="#fld-paraboliccosetdecomp.parabolic">parabolic</a> : elt, <a href="#fld-paraboliccosetdecomp.minimalrep">minimalRep</a> : elt}
  val <a href="#val-minimalcosetreps">minimalCosetReps</a> : budget -&gt; t * int list -&gt; (elt list, elt list) MathError.decision
  val <a href="#val-doublecosetreps">doubleCosetReps</a> : budget -&gt; t * int list * int list -&gt; (elt list, elt list) MathError.decision
  val <a href="#val-poincarepolynomial">poincarePolynomial</a> : t -&gt; IntPoly.t option
  val <a href="#val-rpolynomial">rPolynomial</a> : budget -&gt; t * elt * elt -&gt; (IntPoly.t, int) MathError.decision
  val <a href="#val-kazhdanlusztigpolynomial">kazhdanLusztigPolynomial</a> : budget -&gt; t * elt * elt -&gt; (IntPoly.t, int) MathError.decision
  val <a href="#val-klmu">klMu</a> : budget -&gt; t * elt * elt -&gt; (IntInf.int, int) MathError.decision
  val <a href="#val-braidrelation">braidRelation</a> : t * int * int -&gt; coxeter_word * coxeter_word
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxLieDim : int,
  maxRoots : int,
  maxWeylOrder : int,
  maxPbwDegree : int,
  maxWeightDim : int,
  maxKlLength : int,
  maxKmHeight : int
}
```

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../sig/LIE_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxliedim"></a>`maxLieDim` | `int` |  |
| <a name="fld-budget.maxroots"></a>`maxRoots` | `int` |  |
| <a name="fld-budget.maxweylorder"></a>`maxWeylOrder` | `int` |  |
| <a name="fld-budget.maxpbwdegree"></a>`maxPbwDegree` | `int` |  |
| <a name="fld-budget.maxweightdim"></a>`maxWeightDim` | `int` |  |
| <a name="fld-budget.maxkllength"></a>`maxKlLength` | `int` |  |
| <a name="fld-budget.maxkmheight"></a>`maxKmHeight` | `int` |  |

### <a name="type-cartan_t"></a>`cartan_t`

```sml
type cartan_t
```

Coxeter/Cartan system handle ([`CARTAN.t`](../sig/CARTAN.md#type-t), refined via `where type`).

### <a name="type-root_sys"></a>`root_sys`

```sml
type root_sys
```

Root system handle ([`ROOT_SYS.t`](../sig/ROOT_SYS.md#type-t), refined via `where type`).

### <a name="type-root_datum"></a>`root_datum`

```sml
type root_datum
```

Root datum handle ([`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t), refined via `where type`).

### <a name="type-perm_grp"></a>`perm_grp`

```sml
type perm_grp
```

Permutation group handle ([`PERM_GROUP.t`](../../group/sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-mat_grp"></a>`mat_grp`

```sml
type 'k mat_grp
```

Matrix group handle ([`MAT_GROUP.t`](../../group/sig/MAT_GROUP.md#type-t), refined via `where type`).

### <a name="type-fp_grp"></a>`fp_grp`

```sml
type fp_grp
```

Finitely presented group handle ([`FP_GROUP.t`](../../group/sig/FP_GROUP.md#type-t), refined via `where type`).

### <a name="type-braid_grp"></a>`braid_grp`

```sml
type braid_grp
```

Artin braid group handle ([`BRAID_GROUP.t`](../../group/sig/BRAID_GROUP.md#type-t), refined via `where type`).

### <a name="type-braid_elt"></a>`braid_elt`

```sml
type braid_elt
```

Braid element handle ([`BRAID_GROUP.braid`](../../group/sig/BRAID_GROUP.md#type-braid), refined via `where type`).

### <a name="type-coxeter_word"></a>`coxeter_word`

```sml
type coxeter_word = int vector
```

Coxeter generator word using 1-based simple generator indices `1..rank`.

### <a name="type-realization"></a>`realization`

```sml
datatype realization =
    FpCoxeter
  | PermCoxeter
  | MatCoxeter
```

Interoperable immutable realization mode for a Coxeter group.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fpcoxeter"></a>`FpCoxeter` |  | Finitely presented Tits reduced-word realization (supports finite and infinite groups). |
| <a name="con-permcoxeter"></a>`PermCoxeter` |  | Faithful permutation realization on the root set `{1, ..., 2*N}` (finite groups only). |
| <a name="con-matcoxeter"></a>`MatCoxeter` |  | Tits reflection representation in `GL_r` over `Q` or cyclotomic fields. |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable Coxeter group parent `(W, S)`.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Canonical Coxeter group element stored in Tits shortlex-minimal reduced word form.

### <a name="type-parabolic_sub"></a>`parabolic_sub`

```sml
type parabolic_sub = {
  group : t,
  gens : int list,
  rank : int
}
```

Standard parabolic subgroup `W_J = <s_j : j in gens>` of `group`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parabolic_sub.group"></a>`group` | `t` |  |
| <a name="fld-parabolic_sub.gens"></a>`gens` | `int list` |  |
| <a name="fld-parabolic_sub.rank"></a>`rank` | `int` |  |

## Construction and realization conversions

### <a name="val-fromcartan"></a>`fromCartan`

```sml
val fromCartan : budget -> cartan_t * realization -> t
```

`fromCartan bdg (c, mode)` constructs the Coxeter group of system `c` in realization `mode`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `mode = PermCoxeter` on an infinite system.

**Equivalents** Magma V2.30 [`CoxeterGroup`](../str/CoxeterGroup.md).

### <a name="val-fromname"></a>`fromName`

```sml
val fromName : budget -> string * realization -> t
```

`fromName bdg (text, mode)` parses Cartan name `text` and constructs its Coxeter group in realization `mode`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-fromcoxetermatrix"></a>`fromCoxeterMatrix`

```sml
val fromCoxeterMatrix : budget -> IntMat.t * realization -> t
```

`fromCoxeterMatrix bdg (mat, mode)` builds the Coxeter group defined by Coxeter matrix `mat` (`0` \= infinity).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-fromrootsystem"></a>`fromRootSystem`

```sml
val fromRootSystem : budget -> root_sys * realization -> t
```

`fromRootSystem bdg (rs, mode)` constructs the Weyl/Coxeter group of finite root system `rs`.

### <a name="val-fromrootdatum"></a>`fromRootDatum`

```sml
val fromRootDatum : budget -> root_datum * realization -> t
```

`fromRootDatum bdg (rd, mode)` constructs the Weyl group of root datum `rd`.

### <a name="val-realizationkind"></a>`realizationKind`

```sml
val realizationKind : t -> realization
```

`realizationKind w` returns the active realization ([`FpCoxeter`](#con-fpcoxeter), [`PermCoxeter`](#con-permcoxeter), or [`MatCoxeter`](#con-matcoxeter)).

### <a name="val-asfpcoxeter"></a>`asFpCoxeter`

```sml
val asFpCoxeter : t -> t
```

`asFpCoxeter w` views `w` in its [`FpCoxeter`](#con-fpcoxeter) realization.

### <a name="val-aspermcoxeter"></a>`asPermCoxeter`

```sml
val asPermCoxeter : t -> t
```

`asPermCoxeter w` views finite `w` in its [`PermCoxeter`](#con-permcoxeter) realization on roots.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `w` is infinite.

### <a name="val-asmatcoxeter"></a>`asMatCoxeter`

```sml
val asMatCoxeter : t -> t
```

`asMatCoxeter w` views `w` in its [`MatCoxeter`](#con-matcoxeter) Tits reflection realization.

### <a name="val-topermgroupopt"></a>`toPermGroupOpt`

```sml
val toPermGroupOpt : t -> perm_grp option
```

`toPermGroupOpt w` exports finite `w` as a [`PERM_GROUP.t`](../../group/sig/PERM_GROUP.md#type-t) acting on roots, or `NONE` if infinite.

### <a name="val-tomatgroupopt"></a>`toMatGroupOpt`

```sml
val toMatGroupOpt : t -> Rational.t mat_grp option
```

`toMatGroupOpt w` exports rational-reflection `w` as a `Rational.t MAT_GROUP.t`, or `NONE` if non-rational.

### <a name="val-tofpgroup"></a>`toFpGroup`

```sml
val toFpGroup : t -> fp_grp
```

`toFpGroup w` exports the Coxeter presentation `(s_i s_j)^{m_{ij}} = 1` as an [`FP_GROUP.t`](../../group/sig/FP_GROUP.md#type-t).

### <a name="val-tobraidgroupopt"></a>`toBraidGroupOpt`

```sml
val toBraidGroupOpt : t -> braid_grp option
```

`toBraidGroupOpt w` returns the Artin braid group `B_{n+1}` ([`BRAID_GROUP.t`](../../group/sig/BRAID_GROUP.md#type-t)) for type `A_n`, else `NONE`.

**Equivalents** Magma V2.30 [`BraidGroup`](../../group/str/BraidGroup.md).

### <a name="val-lifttobraidopt"></a>`liftToBraidOpt`

```sml
val liftToBraidOpt : t * elt -> braid_elt option
```

`liftToBraidOpt (w, x)` maps reduced word of `x` to its canonical Matsumoto positive braid lift in `B_{n+1}` for type `A_n`.

## Elements, Tits reduced words, length, and descents

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank w` returns the number of simple reflections `|S|`.

### <a name="val-cartan"></a>`cartan`

```sml
val cartan : t -> cartan_t
```

`cartan w` returns the underlying [`CARTAN.t`](../sig/CARTAN.md#type-t) system.

### <a name="val-coxetermatrix"></a>`coxeterMatrix`

```sml
val coxeterMatrix : t -> IntMat.t
```

`coxeterMatrix w` returns the Coxeter matrix `M` of `w`.

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite w` returns `true` iff `w` is a finite Coxeter group.

### <a name="val-iscrystallographic"></a>`isCrystallographic`

```sml
val isCrystallographic : t -> bool
```

`isCrystallographic w` returns `true` iff `w` is a Weyl group.

### <a name="val-orderopt"></a>`orderOpt`

```sml
val orderOpt : t -> IntInf.int option
```

`orderOpt w` returns `SOME |W|` when finite, else `NONE`.

### <a name="val-identity"></a>`identity`

```sml
val identity : t -> elt
```

`identity w` returns the identity element `1` of `w`.

### <a name="val-generator"></a>`generator`

```sml
val generator : t * int -> elt
```

`generator (w, i)` returns the `i`\-th simple reflection `s_i` (`1 <= i <= rank w`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i < 1` or `i > rank w`.

### <a name="val-generators"></a>`generators`

```sml
val generators : t -> elt list
```

`generators w` returns `[s_1, ..., s_r]`.

### <a name="val-fromword"></a>`fromWord`

```sml
val fromWord : t * coxeter_word -> elt
```

`fromWord (w, word)` reduces 1-based simple generator word `word` to canonical Tits shortlex normal form.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry lies outside `1..rank w`.

### <a name="val-reducedword"></a>`reducedWord`

```sml
val reducedWord : t * elt -> coxeter_word
```

`reducedWord (w, x)` returns the canonical shortlex-minimal reduced word of `x`.

**Equivalents** Magma V2.30 `ReducedWord`.

### <a name="val-topermopt"></a>`toPermOpt`

```sml
val toPermOpt : t * elt -> Perm.t option
```

`toPermOpt (w, x)` returns the root permutation of `x` when `w` is finite, else `NONE`.

### <a name="val-frompermopt"></a>`fromPermOpt`

```sml
val fromPermOpt : t * Perm.t -> elt option
```

`fromPermOpt (w, p)` converts root permutation `p` back to an element of finite `w`, or `NONE` if not in `w`.

### <a name="val-tomatrixopt"></a>`toMatrixOpt`

```sml
val toMatrixOpt : t * elt -> RatMat.t option
```

`toMatrixOpt (w, x)` evaluates the rational Tits reflection matrix of `x` when defined over `Q`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * elt * elt -> elt
```

`mul (w, x, y)` multiplies `x * y` via Tits exchange reduction.

### <a name="val-inv"></a>`inv`

```sml
val inv : t * elt -> elt
```

`inv (w, x)` computes `x^-1` (reversing the reduced word).

### <a name="val-pow"></a>`pow`

```sml
val pow : t * elt * IntInf.int -> elt
```

`pow (w, x, k)` computes `x^k`.

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : t * elt * elt -> elt
```

`conjugate (w, x, y)` computes `y^-1 * x * y`.

### <a name="val-length"></a>`length`

```sml
val length : t * elt -> int
```

`length (w, x)` returns the Coxeter length `l(x)` (length of any reduced expression).

**Equivalents** Magma V2.30 `Length`.

### <a name="val-longestelementopt"></a>`longestElementOpt`

```sml
val longestElementOpt : t -> elt option
```

`longestElementOpt w` returns `SOME w_0` for finite `w`, or `NONE` if infinite.

**Equivalents** Magma V2.30 `LongestElement`.

### <a name="val-leftdescents"></a>`leftDescents`

```sml
val leftDescents : t * elt -> int list
```

`leftDescents (w, x)` returns sorted `i in 1..rank w` with `l(s_i * x) < l(x)`.

**Equivalents** Magma V2.30 `LeftDescentSet`.

### <a name="val-rightdescents"></a>`rightDescents`

```sml
val rightDescents : t * elt -> int list
```

`rightDescents (w, x)` returns sorted `i in 1..rank w` with `l(x * s_i) < l(x)`.

**Equivalents** Magma V2.30 `RightDescentSet`.

### <a name="val-isleftdescent"></a>`isLeftDescent`

```sml
val isLeftDescent : t * elt * int -> bool
```

`isLeftDescent (w, x, i)` returns `true` iff `l(s_i * x) < l(x)`.

### <a name="val-isrightdescent"></a>`isRightDescent`

```sml
val isRightDescent : t * elt * int -> bool
```

`isRightDescent (w, x, i)` returns `true` iff `l(x * s_i) < l(x)`.

### <a name="val-elements"></a>`elements`

```sml
val elements : budget -> t -> (elt list, elt list) MathError.decision
```

`elements bdg w` enumerates all elements of finite `w` within `#maxWeylOrder bdg`.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : t -> elt RingCtx.group_ctx
```

`groupCtx w` exposes `w` as a first-class [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

## Bruhat order, parabolic subgroups, and coset transversals

### <a name="val-bruhatlessorequal"></a>`bruhatLessOrEqual`

```sml
val bruhatLessOrEqual : t * elt * elt -> bool
```

`bruhatLessOrEqual (w, x, y)` decides strong Bruhat order `x <= y` via the subword property.

**Equivalents** Magma V2.30 `BruhatLessOrEqual`.

### <a name="val-bruhatcovers"></a>`bruhatCovers`

```sml
val bruhatCovers : t * elt -> elt list
```

`bruhatCovers (w, x)` returns all immediate lower Bruhat covers `z < x` with `l(z) = l(x) - 1`.

### <a name="val-bruhatdescendants"></a>`bruhatDescendants`

```sml
val bruhatDescendants : budget -> t * elt -> (elt list, elt list) MathError.decision
```

`bruhatDescendants bdg (w, x)` enumerates `{z in W : z <= x}` in strong Bruhat order within `#maxWeylOrder bdg`.

**Equivalents** Magma V2.30 `BruhatDescendants`.

### <a name="val-bruhatinterval"></a>`bruhatInterval`

```sml
val bruhatInterval : budget -> t * elt * elt -> (elt list, elt list) MathError.decision
```

`bruhatInterval bdg (w, x, y)` enumerates the closed Bruhat interval `[x, y] = {z : x <= z <= y}` within `#maxWeylOrder bdg`.

### <a name="val-parabolicsubgroup"></a>`parabolicSubgroup`

```sml
val parabolicSubgroup : t * int list -> parabolic_sub
```

`parabolicSubgroup (w, gens)` forms the standard parabolic subgroup `W_J` for 1-based subset `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any index lies outside `1..rank w`.

**Equivalents** Magma V2.30 `ReflectionSubgroup`.

### <a name="val-paraboliccosetdecomp"></a>`parabolicCosetDecomp`

```sml
val parabolicCosetDecomp : t * int list * elt -> {parabolic : elt, minimalRep : elt}
```

`parabolicCosetDecomp (w, gens, x)` factors `x = u * v` with `u in W_J`, `v` minimal in `W_J * x`, and `l(x) = l(u) + l(v)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-paraboliccosetdecomp.parabolic"></a>`parabolic` | `elt` |  |
| <a name="fld-paraboliccosetdecomp.minimalrep"></a>`minimalRep` | `elt` |  |

### <a name="val-minimalcosetreps"></a>`minimalCosetReps`

```sml
val minimalCosetReps : budget -> t * int list -> (elt list, elt list) MathError.decision
```

`minimalCosetReps bdg (w, gens)` enumerates minimal-length right coset representatives `W^J` within `#maxWeylOrder bdg`.

**Equivalents** Magma V2.30 `Transversal`.

### <a name="val-doublecosetreps"></a>`doubleCosetReps`

```sml
val doubleCosetReps : budget -> t * int list * int list -> (elt list, elt list) MathError.decision
```

`doubleCosetReps bdg (w, gensI, gensJ)` enumerates minimal double coset representatives `W_I \ W / W_J`.

## Poincare, R-, and Kazhdan-Lusztig polynomials

### <a name="val-poincarepolynomial"></a>`poincarePolynomial`

```sml
val poincarePolynomial : t -> IntPoly.t option
```

`poincarePolynomial w` returns the Poincare length-generating polynomial `sum_{x in W} q^{l(x)}` for finite `w`.

**Equivalents** Magma V2.30 `PoincarePolynomial`.

### <a name="val-rpolynomial"></a>`rPolynomial`

```sml
val rPolynomial : budget -> t * elt * elt -> (IntPoly.t, int) MathError.decision
```

`rPolynomial bdg (w, x, y)` computes the Kazhdan-Lusztig `R`\-polynomial `R_{x,y}(q)` in `Z[q]`.

**Equivalents** Magma V2.30 `RPolynomial`.

### <a name="val-kazhdanlusztigpolynomial"></a>`kazhdanLusztigPolynomial`

```sml
val kazhdanLusztigPolynomial : budget -> t * elt * elt -> (IntPoly.t, int) MathError.decision
```

`kazhdanLusztigPolynomial bdg (w, x, y)` computes the Kazhdan-Lusztig polynomial `P_{x,y}(q)` in `Z[q]`.

Returns `Decided 0` when `not (x <= y)` and stops cleanly with `Undetermined` if `#maxKlLength bdg` is exceeded.

**Equivalents** Magma V2.30 `KazhdanLusztigPolynomial`.

### <a name="val-klmu"></a>`klMu`

```sml
val klMu : budget -> t * elt * elt -> (IntInf.int, int) MathError.decision
```

`klMu bdg (w, x, y)` returns the leading coefficient `mu(x, y)` of `P_{x,y}(q)` at degree `(l(y) - l(x) - 1) div 2`.

### <a name="val-braidrelation"></a>`braidRelation`

```sml
val braidRelation : t * int * int -> coxeter_word * coxeter_word
```

`braidRelation (w, i, j)` returns the alternating braid words `(s_i s_j ..., s_j s_i ...)` of length `m_{ij}` when finite.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i`, `j` are invalid, equal, or `m_{ij}` is infinite.

---

<sub>Generated by runedoc from lib/math/lie/coxeter\_group\_sig.sml; do not edit.</sub>

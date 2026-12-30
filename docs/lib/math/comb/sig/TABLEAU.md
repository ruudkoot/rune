# signature TABLEAU

[Algebraic Combinatorics](../README.md) &rsaquo; Mathematics &rsaquo; **TABLEAU**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/math/comb/tableau\_sig.sml](../../../../../lib/math/comb/tableau_sig.sml) |

## Synopsis

```sml
signature TABLEAU
structure Tableau :> TABLEAU
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Tableau`](../str/Tableau.md) |  | [lib/math/comb/tableau.sml](../../../../../lib/math/comb/tableau.sml) |

Standard, semistandard, and skew Young tableaux in English notation,
hook-length dimensions, Robinson-Schensted-Knuth bijection, Jeu de Taquin,
Schutzenberger evacuation, and the plactic monoid.

**Equivalents** Magma V2.30 [`Tableau`](../str/Tableau.md), `StandardTableaux`, `TableauxOfShape`,
`IsStandard`, `IsSkew`, `Shape`, `InnerShape`, `Weight`, `RowWord`,
`ColumnWord`, `HookLength`, `NumberOfStandardTableaux`, `RowInsert`,
`RSKCorrespondence`, `InverseRSKCorrespondence`, `JeuDeTaquin`, `Rectify`,
`Evacuation`, `IsKnuthEquivalent`, `PlacticMonoid`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Hook lengths, dimensions, and enumeration](#hook-lengths-dimensions-and-enumeration) &middot;
[Robinson-Schensted-Knuth correspondence](#robinson-schensted-knuth-correspondence) &middot;
[Jeu de Taquin, Schutzenberger evacuation, and plactic monoid](#jeu-de-taquin-schutzenberger-evacuation-and-plactic-monoid)

## Interface

<pre>
signature TABLEAU =
sig
  type <a href="#type-partition">partition</a> = int list
  type <a href="#type-word">word</a> = int list
  eqtype <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-fromrows">fromRows</a> : int list list -&gt; t
  val <a href="#val-fromskew">fromSkew</a> : {<a href="#fld-fromskew.inner">inner</a> : partition, <a href="#fld-fromskew.rows">rows</a> : int list list} -&gt; t
  val <a href="#val-rows">rows</a> : t -&gt; int list list
  val <a href="#val-shape">shape</a> : t -&gt; partition
  val <a href="#val-innershape">innerShape</a> : t -&gt; partition
  val <a href="#val-isskew">isSkew</a> : t -&gt; bool
  val <a href="#val-isstraight">isStraight</a> : t -&gt; bool
  val <a href="#val-size">size</a> : t -&gt; int
  val <a href="#val-entry">entry</a> : t * int * int -&gt; int option
  val <a href="#val-issemistandard">isSemistandard</a> : t -&gt; bool
  val <a href="#val-isstandard">isStandard</a> : t -&gt; bool
  val <a href="#val-content">content</a> : t -&gt; int list
  val <a href="#val-weight">weight</a> : t -&gt; int list
  val <a href="#val-readingword">readingWord</a> : t -&gt; word
  val <a href="#val-columnword">columnWord</a> : t -&gt; word
  val <a href="#val-conjugate">conjugate</a> : t -&gt; t
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-hooklength">hookLength</a> : partition * int * int -&gt; int
  val <a href="#val-hooklengths">hookLengths</a> : partition -&gt; int list list
  val <a href="#val-dimension">dimension</a> : partition -&gt; IntInf.int
  val <a href="#val-semistandardcount">semistandardCount</a> : partition * int -&gt; IntInf.int
  val <a href="#val-standardtableaux">standardTableaux</a> : partition -&gt; t list
  val <a href="#val-semistandardtableaux">semistandardTableaux</a> : partition * int -&gt; t list
  val <a href="#val-rowinsert">rowInsert</a> : t * int -&gt; t * (int * int)
  val <a href="#val-rowextract">rowExtract</a> : t * (int * int) -&gt; t * int
  val <a href="#val-rsk">rsk</a> : word -&gt; t * t
  val <a href="#val-rskinverse">rskInverse</a> : t * t -&gt; word
  val <a href="#val-rskbiword">rskBiword</a> : (int * int) list -&gt; t * t
  val <a href="#val-rskbiwordinverse">rskBiwordInverse</a> : t * t -&gt; (int * int) list
  val <a href="#val-jeudetaquin">jeuDeTaquin</a> : t * (int * int) -&gt; t
  val <a href="#val-rectify">rectify</a> : t -&gt; t
  val <a href="#val-promotion">promotion</a> : t -&gt; t
  val <a href="#val-evacuation">evacuation</a> : t -&gt; t
  val <a href="#val-dualevacuation">dualEvacuation</a> : t -&gt; t
  val <a href="#val-knuthequivalent">knuthEquivalent</a> : word * word -&gt; bool
  val <a href="#val-placticproduct">placticProduct</a> : t * t -&gt; t
end
</pre>

## Types

### <a name="type-partition"></a>`partition`

```sml
type partition = int list
```

Integer partition represented as a weakly decreasing list of positive parts (`[]` for zero).

### <a name="type-word"></a>`word`

```sml
type word = int list
```

Finite word over positive integer letters `1, 2, ...`.

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable straight or skew Young tableau with positive integer entries, admitting structural equality.

## Construction and inspection

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

The empty straight Young tableau of shape `[]`.

### <a name="val-fromrows"></a>`fromRows`

```sml
val fromRows : int list list -> t
```

`fromRows rows` builds a straight Young tableau from weakly decreasing non-empty rows of positive integers.

Does not require entries to be semistandard; use [`isSemistandard`](#val-issemistandard) or [`isStandard`](#val-isstandard) to test validity.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any row is empty, row lengths are not weakly decreasing, or any entry is `<= 0`.

**Equivalents** Magma V2.30 [`Tableau`](../str/Tableau.md).

### <a name="val-fromskew"></a>`fromSkew`

```sml
val fromSkew : {inner : partition, rows : int list list} -> t
```

`fromSkew {inner, rows}` builds a skew Young tableau of shape `lambda / inner` from inner offset partition and row entries.

Row `i` has offset `inner_i` (or `0` beyond `inner`) and outer length `inner_i + length (row_i)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `inner` or outer shape is invalid, `length rows < length inner`, or any entry is `<= 0`.

**Equivalents** Magma V2.30 [`Tableau`](../str/Tableau.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromskew.inner"></a>`inner` | `partition` |  |
| <a name="fld-fromskew.rows"></a>`rows` | `int list list` |  |

### <a name="val-rows"></a>`rows`

```sml
val rows : t -> int list list
```

`rows t` returns the entries of each row of `t` from top to bottom, left to right.

**Equivalents** Magma V2.30 `Rows`.

### <a name="val-shape"></a>`shape`

```sml
val shape : t -> partition
```

`shape t` returns the outer partition `lambda` of `t`.

**Equivalents** Magma V2.30 `Shape`, `OuterShape`.

### <a name="val-innershape"></a>`innerShape`

```sml
val innerShape : t -> partition
```

`innerShape t` returns the inner partition `mu` of `t` (`[]` for straight tableaux).

**Equivalents** Magma V2.30 `InnerShape`.

### <a name="val-isskew"></a>`isSkew`

```sml
val isSkew : t -> bool
```

`isSkew t` returns `true` iff `innerShape t` is non-empty.

**Equivalents** Magma V2.30 `IsSkew`.

### <a name="val-isstraight"></a>`isStraight`

```sml
val isStraight : t -> bool
```

`isStraight t` returns `true` iff `innerShape t` is empty.

### <a name="val-size"></a>`size`

```sml
val size : t -> int
```

`size t` returns the number of boxes `|shape t| - |innerShape t|` in `t`.

**Equivalents** Magma V2.30 `Weight` (total size).

### <a name="val-entry"></a>`entry`

```sml
val entry : t * int * int -> int option
```

`entry (t, r, c)` returns `SOME v` at 0-based cell `(r, c)` inside `t`, or `NONE` if outside the skew diagram.

### <a name="val-issemistandard"></a>`isSemistandard`

```sml
val isSemistandard : t -> bool
```

`isSemistandard t` returns `true` iff rows are weakly increasing left-to-right and columns strictly increasing top-to-bottom.

**Equivalents** Magma V2.30 `IsSemistandard`.

### <a name="val-isstandard"></a>`isStandard`

```sml
val isStandard : t -> bool
```

`isStandard t` returns `true` iff `t` is semistandard and its entries are each of `1 .. size t` exactly once.

**Equivalents** Magma V2.30 `IsStandard`.

### <a name="val-content"></a>`content`

```sml
val content : t -> int list
```

`content t` returns the content vector `[c_1, ..., c_m]` where `c_k` is the multiplicity of `k` in `t`.

**Equivalents** Magma V2.30 `Content`, `Weight`.

### <a name="val-weight"></a>`weight`

```sml
val weight : t -> int list
```

`weight t` is an alias for `content t`, returning entry multiplicities `[c_1, ..., c_m]`.

**Equivalents** Magma V2.30 `Weight`.

### <a name="val-readingword"></a>`readingWord`

```sml
val readingWord : t -> word
```

`readingWord t` returns the row reading word of `t`, read bottom row to top row and left to right within each row.

For any straight semistandard `t`, `#1 (rsk (readingWord t)) = t`.

**Equivalents** Magma V2.30 `RowWord`, [`Word`](../../../basis/str/Word.md).

### <a name="val-columnword"></a>`columnWord`

```sml
val columnWord : t -> word
```

`columnWord t` returns the column reading word of `t`, read left to right and bottom to top within each column.

**Equivalents** Magma V2.30 `ColumnWord`.

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : t -> t
```

`conjugate t` returns the transposed tableau of shape `lambda' / mu'` obtained by reflecting across the main diagonal.

**Equivalents** Magma V2.30 `Conjugate`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString t` formats `t` as a multi-line ASCII diagram with `.` for inner skew cells.

## Hook lengths, dimensions, and enumeration

### <a name="val-hooklength"></a>`hookLength`

```sml
val hookLength : partition * int * int -> int
```

`hookLength (lambda, r, c)` computes the hook length `h_lambda(r, c)` at 0-based cell `(r, c)` in `lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is invalid or `(r, c)` lies outside `lambda`.

**Equivalents** Magma V2.30 `HookLength`.

### <a name="val-hooklengths"></a>`hookLengths`

```sml
val hookLengths : partition -> int list list
```

`hookLengths lambda` returns the diagram of hook lengths of partition `lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not a valid partition.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : partition -> IntInf.int
```

`dimension lambda` computes the number `f^lambda` of standard Young tableaux of shape `lambda` via the hook-length formula.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not a valid partition.

**Equivalents** Magma V2.30 `NumberOfStandardTableaux`; SymPy `Dimension`.

### <a name="val-semistandardcount"></a>`semistandardCount`

```sml
val semistandardCount : partition * int -> IntInf.int
```

`semistandardCount (lambda, k)` computes the exact number of semistandard tableaux of shape `lambda` with entries in `1..k`.

Uses the Stanley hook-content formula. Returns `0` when `k < length lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is invalid or `k < 0`.

**Equivalents** Magma V2.30 `NumberOfTableauxOnAlphabet`.

### <a name="val-standardtableaux"></a>`standardTableaux`

```sml
val standardTableaux : partition -> t list
```

`standardTableaux lambda` enumerates all standard Young tableaux of shape `lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is invalid, or `Budget` if `dimension lambda` exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `StandardTableaux`.

### <a name="val-semistandardtableaux"></a>`semistandardTableaux`

```sml
val semistandardTableaux : partition * int -> t list
```

`semistandardTableaux (lambda, k)` enumerates all semistandard Young tableaux of shape `lambda` with entries in `1..k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is invalid or `k < 0`, or `Budget` if count exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `TableauxOfShape`, `TableauxOnAlphabet`.

## Robinson-Schensted-Knuth correspondence

### <a name="val-rowinsert"></a>`rowInsert`

```sml
val rowInsert : t * int -> t * (int * int)
```

`rowInsert (t, x)` performs Schensted row insertion of positive integer `x` into straight semistandard `t`.

Returns `(t', (r, c))` where `(r, c)` is the 0-based position of the newly created outer corner box.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `t` is skew or not semistandard, or `x <= 0`.

**Equivalents** Magma V2.30 `RowInsert`.

### <a name="val-rowextract"></a>`rowExtract`

```sml
val rowExtract : t * (int * int) -> t * int
```

`rowExtract (t, (r, c))` performs reverse Schensted row bumping from outer corner `(r, c)` of straight semistandard `t`.

Returns `(t', x)` inverting [`rowInsert`](#val-rowinsert).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `t` is skew or not semistandard, or `(r, c)` is not a removable outer corner.

### <a name="val-rsk"></a>`rsk`

```sml
val rsk : word -> t * t
```

`rsk w` computes the Robinson-Schensted-Knuth pair `(P, Q)` for word `w` over positive integers.

`P` is a straight semistandard insertion tableau and `Q` is a straight standard recording tableau of the same shape.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any letter in `w` is `<= 0`.

**Equivalents** Magma V2.30 `RSKCorrespondence`.

### <a name="val-rskinverse"></a>`rskInverse`

```sml
val rskInverse : t * t -> word
```

`rskInverse (p, q)` recovers the unique word `w` whose RSK pair is `(p, q)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not straight semistandard, `q` is not straight standard, or shapes differ.

**Equivalents** Magma V2.30 `InverseRSKCorrespondence`.

### <a name="val-rskbiword"></a>`rskBiword`

```sml
val rskBiword : (int * int) list -> t * t
```

`rskBiword pairs` computes the generalized RSK pair `(P, Q)` of same-shape straight semistandard tableaux for biword `pairs`.

Pairs `(u, v)` are sorted lexicographically by `u` then `v` before inserting `v` into `P` and recording `u` in `Q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry is `<= 0`.

**Equivalents** Magma V2.30 `RSKCorrespondence`.

### <a name="val-rskbiwordinverse"></a>`rskBiwordInverse`

```sml
val rskBiwordInverse : t * t -> (int * int) list
```

`rskBiwordInverse (p, q)` recovers the sorted biword whose generalized RSK pair is `(p, q)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` or `q` is not straight semistandard or their shapes differ.

**Equivalents** Magma V2.30 `InverseRSKCorrespondence`.

## Jeu de Taquin, Schutzenberger evacuation, and plactic monoid

### <a name="val-jeudetaquin"></a>`jeuDeTaquin`

```sml
val jeuDeTaquin : t * (int * int) -> t
```

`jeuDeTaquin (t, (r, c))` performs one inward Jeu de Taquin slide of skew semistandard `t` into 0-based inner corner `(r, c)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `t` is not semistandard or `(r, c)` is not an inner corner of `innerShape t`.

**Equivalents** Magma V2.30 `JeuDeTaquin`.

### <a name="val-rectify"></a>`rectify`

```sml
val rectify : t -> t
```

`rectify t` repeatedly applies inward Jeu de Taquin slides to convert skew semistandard `t` into its unique straight rectification.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `t` is not semistandard.

**Equivalents** Magma V2.30 `Rectify`.

### <a name="val-promotion"></a>`promotion`

```sml
val promotion : t -> t
```

`promotion t` applies one Bender-Knuth promotion step `t_{hi-1} ... t_lo` to semistandard tableau `t`.

Operates on the intrinsic alphabet `[lo..hi]` spanned by the entries of `t` (`1..n` for any SYT).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `t` is not semistandard.

**Equivalents** Magma V2.30 `Promotion`.

### <a name="val-evacuation"></a>`evacuation`

```sml
val evacuation : t -> t
```

`evacuation t` computes the Schutzenberger evacuation involution of semistandard tableau `t`.

Preserves shape, reverses content over `[min..max]`, and satisfies `evacuation (evacuation t) = t`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `t` is not semistandard.

**Equivalents** Magma V2.30 `Evacuation`.

### <a name="val-dualevacuation"></a>`dualEvacuation`

```sml
val dualEvacuation : t -> t
```

`dualEvacuation t` computes the Schutzenberger dual evacuation (coevacuation) involution of semistandard tableau `t`.

Preserves shape, satisfies `dualEvacuation (dualEvacuation t) = t`, and on straight SYTs obeys `dualEvacuation (evacuation t) = promotion^n t`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `t` is not semistandard.

**Equivalents** Magma V2.30 `DualEvacuation`.

### <a name="val-knuthequivalent"></a>`knuthEquivalent`

```sml
val knuthEquivalent : word * word -> bool
```

`knuthEquivalent (u, v)` tests whether words `u` and `v` are Knuth (plactic) equivalent (`#1 (rsk u) = #1 (rsk v)`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any letter in `u` or `v` is `<= 0`.

**Equivalents** Magma V2.30 `IsKnuthEquivalent`.

### <a name="val-placticproduct"></a>`placticProduct`

```sml
val placticProduct : t * t -> t
```

`placticProduct (t1, t2)` multiplies straight semistandard tableaux `t1` and `t2` in the plactic monoid.

Equals `#1 (rsk (readingWord t1 @ readingWord t2))`, forming an associative monoid with identity [`empty`](#val-empty).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either tableau is skew or not semistandard.

**Equivalents** Magma V2.30 `PlacticMonoid` product.

---

<sub>Generated by runedoc from lib/math/comb/tableau\_sig.sml; do not edit.</sub>

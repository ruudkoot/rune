# signature MAGMA_TABLEAU

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_TABLEAU**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph_sig.sml) |

## Synopsis

```sml
signature MAGMA_TABLEAU
structure MagmaTableau :> MAGMA_TABLEAU where type tableau = Tableau.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaTableau`](../str/MagmaTableau.md) | Magma V2.30 typed Young Tableaux compatibility facade (`H158`). | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |

Magma V2.30 Partitions, Words, and Young Tableaux compatibility facade (`H158`).

**Equivalents** Magma V2.30 `H158` ([`Tableau`](#val-tableau), [`SkewTableau`](#val-skewtableau),
[`StandardTableaux`](#val-standardtableaux), [`TableauxOfShape`](#val-tableauxofshape), [`IsStandard`](#val-isstandard), [`IsSemistandard`](#val-issemistandard),
[`IsSkew`](#val-isskew), [`Shape`](#val-shape), [`InnerShape`](#val-innershape), [`Weight`](#val-weight), [`RowWord`](#val-rowword), [`ColumnWord`](#val-columnword),
[`HookLength`](#val-hooklength), [`NumberOfStandardTableaux`](#val-numberofstandardtableaux), [`RowInsert`](#val-rowinsert), [`RSKCorrespondence`](#val-rskcorrespondence),
[`InverseRSKCorrespondence`](#val-inverserskcorrespondence), [`JeuDeTaquin`](#val-jeudetaquin), [`Rectify`](#val-rectify), [`Evacuation`](#val-evacuation),
[`IsKnuthEquivalent`](#val-isknuthequivalent), [`PlacticProduct`](#val-placticproduct)).

## Interface

<pre>
signature MAGMA_TABLEAU =
sig
  eqtype <a href="#type-tableau">tableau</a>
  type <a href="#type-partition">partition</a> = Tableau.partition
  type <a href="#type-word">word</a> = Tableau.word
  val <a href="#val-emptytableau">EmptyTableau</a> : tableau
  val <a href="#val-tableau">Tableau</a> : int list list -&gt; tableau
  val <a href="#val-skewtableau">SkewTableau</a> : {<a href="#fld-skewtableau.inner">inner</a> : partition, <a href="#fld-skewtableau.rows">rows</a> : int list list} -&gt; tableau
  val <a href="#val-rows">Rows</a> : tableau -&gt; int list list
  val <a href="#val-shape">Shape</a> : tableau -&gt; partition
  val <a href="#val-innershape">InnerShape</a> : tableau -&gt; partition
  val <a href="#val-isskew">IsSkew</a> : tableau -&gt; bool
  val <a href="#val-isstraight">IsStraight</a> : tableau -&gt; bool
  val <a href="#val-tableausize">TableauSize</a> : tableau -&gt; int
  val <a href="#val-entry">Entry</a> : tableau * int * int -&gt; int option
  val <a href="#val-issemistandard">IsSemistandard</a> : tableau -&gt; bool
  val <a href="#val-isstandard">IsStandard</a> : tableau -&gt; bool
  val <a href="#val-content">Content</a> : tableau -&gt; int list
  val <a href="#val-weight">Weight</a> : tableau -&gt; int list
  val <a href="#val-rowword">RowWord</a> : tableau -&gt; word
  val <a href="#val-columnword">ColumnWord</a> : tableau -&gt; word
  val <a href="#val-conjugate">Conjugate</a> : tableau -&gt; tableau
  val <a href="#val-tostring">ToString</a> : tableau -&gt; string
  val <a href="#val-hooklength">HookLength</a> : partition * int * int -&gt; int
  val <a href="#val-hooklengths">HookLengths</a> : partition -&gt; int list list
  val <a href="#val-numberofstandardtableaux">NumberOfStandardTableaux</a> : partition -&gt; IntInf.int
  val <a href="#val-numberoftableauxonalphabet">NumberOfTableauxOnAlphabet</a> : partition * int -&gt; IntInf.int
  val <a href="#val-standardtableaux">StandardTableaux</a> : partition -&gt; tableau list
  val <a href="#val-tableauxofshape">TableauxOfShape</a> : partition * int -&gt; tableau list
  val <a href="#val-rowinsert">RowInsert</a> : tableau * int -&gt; tableau * (int * int)
  val <a href="#val-rowextract">RowExtract</a> : tableau * (int * int) -&gt; tableau * int
  val <a href="#val-rskcorrespondence">RSKCorrespondence</a> : word -&gt; tableau * tableau
  val <a href="#val-inverserskcorrespondence">InverseRSKCorrespondence</a> : tableau * tableau -&gt; word
  val <a href="#val-rskbiword">RSKBiword</a> : (int * int) list -&gt; tableau * tableau
  val <a href="#val-inverserskbiword">InverseRSKBiword</a> : tableau * tableau -&gt; (int * int) list
  val <a href="#val-jeudetaquin">JeuDeTaquin</a> : tableau * (int * int) -&gt; tableau
  val <a href="#val-rectify">Rectify</a> : tableau -&gt; tableau
  val <a href="#val-promotion">Promotion</a> : tableau -&gt; tableau
  val <a href="#val-evacuation">Evacuation</a> : tableau -&gt; tableau
  val <a href="#val-dualevacuation">DualEvacuation</a> : tableau -&gt; tableau
  val <a href="#val-isknuthequivalent">IsKnuthEquivalent</a> : word * word -&gt; bool
  val <a href="#val-placticproduct">PlacticProduct</a> : tableau * tableau -&gt; tableau
end
</pre>

### <a name="type-tableau"></a>`tableau`

```sml
eqtype tableau
```

Straight or skew Young tableau ([`Tableau.t`](../../../math/comb/sig/TABLEAU.md#type-t), refined via `where type`).

### <a name="type-partition"></a>`partition`

```sml
type partition = Tableau.partition
```

Partition represented as weakly decreasing positive parts ([`Tableau.partition`](../../../math/comb/sig/TABLEAU.md#type-partition)).

### <a name="type-word"></a>`word`

```sml
type word = Tableau.word
```

Word over positive integer letters ([`Tableau.word`](../../../math/comb/sig/TABLEAU.md#type-word)).

### <a name="val-emptytableau"></a>`EmptyTableau`

```sml
val EmptyTableau : tableau
```

Empty straight Young tableau ([`Tableau.empty`](../../../math/comb/sig/TABLEAU.md#val-empty)).

### <a name="val-tableau"></a>`Tableau`

```sml
val Tableau : int list list -> tableau
```

`Tableau rows` builds a straight Young tableau from row lists `rows`.

### <a name="val-skewtableau"></a>`SkewTableau`

```sml
val SkewTableau : {inner : partition, rows : int list list} -> tableau
```

`SkewTableau spec` builds a skew Young tableau from `{inner, rows}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-skewtableau.inner"></a>`inner` | `partition` |  |
| <a name="fld-skewtableau.rows"></a>`rows` | `int list list` |  |

### <a name="val-rows"></a>`Rows`

```sml
val Rows : tableau -> int list list
```

`Rows t` returns the rows of `t`.

### <a name="val-shape"></a>`Shape`

```sml
val Shape : tableau -> partition
```

`Shape t` returns the outer partition of `t`.

### <a name="val-innershape"></a>`InnerShape`

```sml
val InnerShape : tableau -> partition
```

`InnerShape t` returns the inner partition of `t`.

### <a name="val-isskew"></a>`IsSkew`

```sml
val IsSkew : tableau -> bool
```

`IsSkew t` tests whether `InnerShape t` is non-empty.

### <a name="val-isstraight"></a>`IsStraight`

```sml
val IsStraight : tableau -> bool
```

`IsStraight t` tests whether `InnerShape t` is empty.

### <a name="val-tableausize"></a>`TableauSize`

```sml
val TableauSize : tableau -> int
```

`TableauSize t` returns the number of boxes in `t`.

### <a name="val-entry"></a>`Entry`

```sml
val Entry : tableau * int * int -> int option
```

`Entry (t, r, c)` returns `SOME v` at 0-based cell `(r, c)`, or `NONE`.

### <a name="val-issemistandard"></a>`IsSemistandard`

```sml
val IsSemistandard : tableau -> bool
```

`IsSemistandard t` tests whether `t` is semistandard.

### <a name="val-isstandard"></a>`IsStandard`

```sml
val IsStandard : tableau -> bool
```

`IsStandard t` tests whether `t` is standard.

### <a name="val-content"></a>`Content`

```sml
val Content : tableau -> int list
```

`Content t` returns the content vector of `t`.

### <a name="val-weight"></a>`Weight`

```sml
val Weight : tableau -> int list
```

`Weight t` returns the weight (content) vector of `t`.

### <a name="val-rowword"></a>`RowWord`

```sml
val RowWord : tableau -> word
```

`RowWord t` returns the row reading word of `t`.

### <a name="val-columnword"></a>`ColumnWord`

```sml
val ColumnWord : tableau -> word
```

`ColumnWord t` returns the column reading word of `t`.

### <a name="val-conjugate"></a>`Conjugate`

```sml
val Conjugate : tableau -> tableau
```

`Conjugate t` returns the transposed tableau of `t`.

### <a name="val-tostring"></a>`ToString`

```sml
val ToString : tableau -> string
```

`ToString t` formats `t` as an ASCII diagram.

### <a name="val-hooklength"></a>`HookLength`

```sml
val HookLength : partition * int * int -> int
```

`HookLength (lambda, r, c)` returns the hook length at 0-based cell `(r, c)`.

### <a name="val-hooklengths"></a>`HookLengths`

```sml
val HookLengths : partition -> int list list
```

`HookLengths lambda` returns the diagram of hook lengths of `lambda`.

### <a name="val-numberofstandardtableaux"></a>`NumberOfStandardTableaux`

```sml
val NumberOfStandardTableaux : partition -> IntInf.int
```

`NumberOfStandardTableaux lambda` computes `f^lambda` via the hook-length formula.

### <a name="val-numberoftableauxonalphabet"></a>`NumberOfTableauxOnAlphabet`

```sml
val NumberOfTableauxOnAlphabet : partition * int -> IntInf.int
```

`NumberOfTableauxOnAlphabet (lambda, k)` computes the SSYT count on alphabet `1..k`.

### <a name="val-standardtableaux"></a>`StandardTableaux`

```sml
val StandardTableaux : partition -> tableau list
```

`StandardTableaux lambda` enumerates all SYTs of shape `lambda`.

### <a name="val-tableauxofshape"></a>`TableauxOfShape`

```sml
val TableauxOfShape : partition * int -> tableau list
```

`TableauxOfShape (lambda, k)` enumerates all SSYTs of shape `lambda` on `1..k`.

### <a name="val-rowinsert"></a>`RowInsert`

```sml
val RowInsert : tableau * int -> tableau * (int * int)
```

`RowInsert (t, x)` performs Schensted row insertion of `x` into `t`.

### <a name="val-rowextract"></a>`RowExtract`

```sml
val RowExtract : tableau * (int * int) -> tableau * int
```

`RowExtract (t, corner)` performs reverse Schensted bumping from outer corner `corner`.

### <a name="val-rskcorrespondence"></a>`RSKCorrespondence`

```sml
val RSKCorrespondence : word -> tableau * tableau
```

`RSKCorrespondence w` computes the RSK pair `(P, Q)` of word `w`.

### <a name="val-inverserskcorrespondence"></a>`InverseRSKCorrespondence`

```sml
val InverseRSKCorrespondence : tableau * tableau -> word
```

`InverseRSKCorrespondence (p, q)` recovers the unique word whose RSK pair is `(p, q)`.

### <a name="val-rskbiword"></a>`RSKBiword`

```sml
val RSKBiword : (int * int) list -> tableau * tableau
```

`RSKBiword pairs` computes the generalized RSK pair `(P, Q)` for biword `pairs`.

### <a name="val-inverserskbiword"></a>`InverseRSKBiword`

```sml
val InverseRSKBiword : tableau * tableau -> (int * int) list
```

`InverseRSKBiword (p, q)` recovers the sorted biword for generalized RSK pair `(p, q)`.

### <a name="val-jeudetaquin"></a>`JeuDeTaquin`

```sml
val JeuDeTaquin : tableau * (int * int) -> tableau
```

`JeuDeTaquin (t, corner)` performs one inward Jeu de Taquin slide into inner corner `corner`.

### <a name="val-rectify"></a>`Rectify`

```sml
val Rectify : tableau -> tableau
```

`Rectify t` rectifies skew semistandard tableau `t` to its unique straight form.

### <a name="val-promotion"></a>`Promotion`

```sml
val Promotion : tableau -> tableau
```

`Promotion t` applies one Bender-Knuth promotion step to `t`.

### <a name="val-evacuation"></a>`Evacuation`

```sml
val Evacuation : tableau -> tableau
```

`Evacuation t` computes Schutzenberger evacuation of `t`.

### <a name="val-dualevacuation"></a>`DualEvacuation`

```sml
val DualEvacuation : tableau -> tableau
```

`DualEvacuation t` computes Schutzenberger dual evacuation of `t`.

### <a name="val-isknuthequivalent"></a>`IsKnuthEquivalent`

```sml
val IsKnuthEquivalent : word * word -> bool
```

`IsKnuthEquivalent (u, v)` tests plactic (Knuth) equivalence of words `u` and `v`.

### <a name="val-placticproduct"></a>`PlacticProduct`

```sml
val PlacticProduct : tableau * tableau -> tableau
```

`PlacticProduct (t1, t2)` multiplies straight semistandard tableaux `t1` and `t2` in the plactic monoid.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml; do not edit.</sub>

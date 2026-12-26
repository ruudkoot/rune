# signature SPELLCHECK

[NLP Morphology and Spellchecking](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPELLCHECK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/nlp/morph/spellcheck\_sig.sml](../../../../lib/nlp/morph/spellcheck_sig.sml) |

## Synopsis

```sml
signature SPELLCHECK
structure Spellcheck :> SPELLCHECK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Spellcheck`](../str/Spellcheck.md) | Unified spellchecking over SymSpell, BK-tree, Hunspell dictionaries, and NlpDoc.t documents (docs/plans/lib/nlp.md, M9). | [lib/nlp/morph/spellcheck.sml](../../../../lib/nlp/morph/spellcheck.sml) |

Unified spellchecking over SymSpell, BK-tree, Hunspell dictionaries, and
[`NlpDoc.t`](../../nlp/sig/NLP_DOC.md#type-t) documents.

## Interface

<pre>
signature SPELLCHECK =
sig
  type <a href="#type-symspell">symspell</a>
  type <a href="#type-symspell_hit">symspell_hit</a> = {
    <a href="#fld-symspell_hit.term">term</a> : string,
    <a href="#fld-symspell_hit.distance">distance</a> : int,
    <a href="#fld-symspell_hit.frequency">frequency</a> : int
  }
  datatype <a href="#type-metric">metric</a> =
      <a href="#con-levenshtein">Levenshtein</a>
    | <a href="#con-dameraulevenshtein">DamerauLevenshtein</a>
    | <a href="#con-osa">Osa</a>
  type <a href="#type-bktree">bktree</a>
  type <a href="#type-bktree_hit">bktree_hit</a> = {
    <a href="#fld-bktree_hit.term">term</a> : string,
    <a href="#fld-bktree_hit.distance">distance</a> : int
  }
  type <a href="#type-checker">checker</a>
  type <a href="#type-diagnostic">diagnostic</a> = {
    <a href="#fld-diagnostic.span">span</a> : NlpSpan.byte_span,
    <a href="#fld-diagnostic.token">token</a> : string,
    <a href="#fld-diagnostic.suggestions">suggestions</a> : string list
  }
  val <a href="#val-buildsymspell">buildSymSpell</a> : {<a href="#fld-buildsymspell.maxeditdistance">maxEditDistance</a> : int, <a href="#fld-buildsymspell.prefixlength">prefixLength</a> : int} -&gt; (string * int) list -&gt; symspell
  val <a href="#val-lookupsymspell">lookupSymSpell</a> : symspell -&gt; {<a href="#fld-lookupsymspell.maxeditdistance">maxEditDistance</a> : int, <a href="#fld-lookupsymspell.maxsuggestions">maxSuggestions</a> : int} -&gt; string -&gt; symspell_hit list
  val <a href="#val-buildbktree">buildBkTree</a> : metric -&gt; string list -&gt; bktree
  val <a href="#val-lookupbktree">lookupBkTree</a> : bktree -&gt; {<a href="#fld-lookupbktree.maxdistance">maxDistance</a> : int, <a href="#fld-lookupbktree.maxsuggestions">maxSuggestions</a> : int} -&gt; string -&gt; bktree_hit list
  val <a href="#val-fromhunspell">fromHunspell</a> : Hunspell.dict -&gt; checker
  val <a href="#val-fromfrequencylist">fromFrequencyList</a> : {<a href="#fld-fromfrequencylist.maxeditdistance">maxEditDistance</a> : int, <a href="#fld-fromfrequencylist.prefixlength">prefixLength</a> : int} -&gt; (string * int) list -&gt; checker
  val <a href="#val-adduserwords">addUserWords</a> : string list -&gt; checker -&gt; checker
  val <a href="#val-check">check</a> : checker -&gt; string -&gt; bool
  val <a href="#val-suggest">suggest</a> : checker -&gt; {<a href="#fld-suggest.maxsuggestions">maxSuggestions</a> : int} -&gt; string -&gt; string list
  val <a href="#val-checkdoc">checkDoc</a> : checker -&gt; {<a href="#fld-checkdoc.maxsuggestions">maxSuggestions</a> : int} -&gt; NlpDoc.t -&gt; diagnostic list
end
</pre>

### <a name="type-symspell"></a>`symspell`

```sml
type symspell
```

SymSpell symmetric-delete approximate dictionary index.

### <a name="type-symspell_hit"></a>`symspell_hit`

```sml
type symspell_hit = {
  term : string,
  distance : int,
  frequency : int
}
```

Ranked candidate returned by [`lookupSymSpell`](#val-lookupsymspell).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symspell_hit.term"></a>`term` | `string` |  |
| <a name="fld-symspell_hit.distance"></a>`distance` | `int` |  |
| <a name="fld-symspell_hit.frequency"></a>`frequency` | `int` |  |

### <a name="type-metric"></a>`metric`

```sml
datatype metric =
    Levenshtein
  | DamerauLevenshtein
  | Osa
```

Edit-distance metric for [`bktree`](#type-bktree).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-levenshtein"></a>`Levenshtein` |  | Standard Levenshtein distance. |
| <a name="con-dameraulevenshtein"></a>`DamerauLevenshtein` |  | Unrestricted Damerau-Levenshtein distance. |
| <a name="con-osa"></a>`Osa` |  | Optimal String Alignment distance. |

### <a name="type-bktree"></a>`bktree`

```sml
type bktree
```

Burkhard-Keller metric tree for approximate string lookup.

### <a name="type-bktree_hit"></a>`bktree_hit`

```sml
type bktree_hit = {
  term : string,
  distance : int
}
```

Candidate returned by [`lookupBkTree`](#val-lookupbktree).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bktree_hit.term"></a>`term` | `string` |  |
| <a name="fld-bktree_hit.distance"></a>`distance` | `int` |  |

### <a name="type-checker"></a>`checker`

```sml
type checker
```

Unified spellchecker backed by Hunspell or a frequency list plus user words.

### <a name="type-diagnostic"></a>`diagnostic`

```sml
type diagnostic = {
  span : NlpSpan.byte_span,
  token : string,
  suggestions : string list
}
```

Misspelling diagnostic aligned to a byte span in an [`NlpDoc.t`](../../nlp/sig/NLP_DOC.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diagnostic.span"></a>`span` | `NlpSpan.byte_span` |  |
| <a name="fld-diagnostic.token"></a>`token` | `string` |  |
| <a name="fld-diagnostic.suggestions"></a>`suggestions` | `string list` |  |

### <a name="val-buildsymspell"></a>`buildSymSpell`

```sml
val buildSymSpell : {maxEditDistance : int, prefixLength : int} -> (string * int) list -> symspell
```

`buildSymSpell {maxEditDistance, prefixLength} entries` builds a SymSpell index from `(term, frequency)` pairs.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` if `maxEditDistance < 0` or `prefixLength < 1`.

**Example** `let val ss = Spellcheck.buildSymSpell {maxEditDistance = 2, prefixLength = 7} [("hello", 100)] in length (Spellcheck.lookupSymSpell ss {maxEditDistance = 1, maxSuggestions = 5} "helo") = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildsymspell.maxeditdistance"></a>`maxEditDistance` | `int` |  |
| <a name="fld-buildsymspell.prefixlength"></a>`prefixLength` | `int` |  |

### <a name="val-lookupsymspell"></a>`lookupSymSpell`

```sml
val lookupSymSpell : symspell -> {maxEditDistance : int, maxSuggestions : int} -> string -> symspell_hit list
```

`lookupSymSpell ss {maxEditDistance, maxSuggestions} query` finds terms within `maxEditDistance`, ranked by distance then frequency.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` if `maxEditDistance < 0` or exceeds the index's built distance.

**Example** `let val ss = Spellcheck.buildSymSpell {maxEditDistance = 2, prefixLength = 7} [("their", 50), ("there", 100)] in #term (hd (Spellcheck.lookupSymSpell ss {maxEditDistance = 1, maxSuggestions = 2} "ther")) = "there" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lookupsymspell.maxeditdistance"></a>`maxEditDistance` | `int` |  |
| <a name="fld-lookupsymspell.maxsuggestions"></a>`maxSuggestions` | `int` |  |

### <a name="val-buildbktree"></a>`buildBkTree`

```sml
val buildBkTree : metric -> string list -> bktree
```

`buildBkTree m words` builds a BK-tree over `words` using metric `m`.

**Example** `let val bk = Spellcheck.buildBkTree Spellcheck.Levenshtein ["book", "books", "cake"] in length (Spellcheck.lookupBkTree bk {maxDistance = 1, maxSuggestions = 5} "boook") >= 1 end`

### <a name="val-lookupbktree"></a>`lookupBkTree`

```sml
val lookupBkTree : bktree -> {maxDistance : int, maxSuggestions : int} -> string -> bktree_hit list
```

`lookupBkTree bk {maxDistance, maxSuggestions} query` returns sorted terms within `maxDistance` under `bk`'s metric.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` if `maxDistance < 0`.

**Example** `let val bk = Spellcheck.buildBkTree Spellcheck.DamerauLevenshtein ["ca", "abc"] in #term (hd (Spellcheck.lookupBkTree bk {maxDistance = 2, maxSuggestions = 2} "abc")) = "abc" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lookupbktree.maxdistance"></a>`maxDistance` | `int` |  |
| <a name="fld-lookupbktree.maxsuggestions"></a>`maxSuggestions` | `int` |  |

### <a name="val-fromhunspell"></a>`fromHunspell`

```sml
val fromHunspell : Hunspell.dict -> checker
```

`fromHunspell dict` wraps a loaded [`Hunspell.dict`](../sig/HUNSPELL.md#type-dict) as a unified [`checker`](#type-checker).

### <a name="val-fromfrequencylist"></a>`fromFrequencyList`

```sml
val fromFrequencyList : {maxEditDistance : int, prefixLength : int} -> (string * int) list -> checker
```

`fromFrequencyList opts entries` builds a SymSpell-backed [`checker`](#type-checker) from `(term, frequency)` pairs.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` if `opts` bounds are invalid.

**Example** `Spellcheck.check (Spellcheck.fromFrequencyList {maxEditDistance = 2, prefixLength = 7} [("rune", 10)]) "rune"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromfrequencylist.maxeditdistance"></a>`maxEditDistance` | `int` |  |
| <a name="fld-fromfrequencylist.prefixlength"></a>`prefixLength` | `int` |  |

### <a name="val-adduserwords"></a>`addUserWords`

```sml
val addUserWords : string list -> checker -> checker
```

`addUserWords words chk` returns `chk` extended with custom dictionary `words`.

**Example** `let val c = Spellcheck.fromFrequencyList {maxEditDistance = 1, prefixLength = 5} [] in Spellcheck.check (Spellcheck.addUserWords ["sml"] c) "sml" end`

### <a name="val-check"></a>`check`

```sml
val check : checker -> string -> bool
```

`check chk word` returns `true` if `word` is accepted by `chk`.

**Example** `not (Spellcheck.check (Spellcheck.fromFrequencyList {maxEditDistance = 1, prefixLength = 5} [("cat", 1)]) "cta")`

### <a name="val-suggest"></a>`suggest`

```sml
val suggest : checker -> {maxSuggestions : int} -> string -> string list
```

`suggest chk {maxSuggestions} word` returns up to `maxSuggestions` ranked spelling corrections for `word`.

**Example** `Spellcheck.suggest (Spellcheck.fromFrequencyList {maxEditDistance = 2, prefixLength = 7} [("world", 10)]) {maxSuggestions = 3} "wrld" = ["world"]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-suggest.maxsuggestions"></a>`maxSuggestions` | `int` |  |

### <a name="val-checkdoc"></a>`checkDoc`

```sml
val checkDoc : checker -> {maxSuggestions : int} -> NlpDoc.t -> diagnostic list
```

`checkDoc chk {maxSuggestions} doc` checks word tokens in `doc` and returns span-aligned misspelling diagnostics.

**Example** `let val c = Spellcheck.fromFrequencyList {maxEditDistance = 2, prefixLength = 7} [("hello", 10), ("world", 10)] in length (Spellcheck.checkDoc c {maxSuggestions = 2} (NlpDoc.empty "Hello, wrld!")) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkdoc.maxsuggestions"></a>`maxSuggestions` | `int` |  |

## See also

`NLP_SIMILARITY`, [`HUNSPELL`](../sig/HUNSPELL.md), `NLP_DOC`, `NLP_SPAN`

---

<sub>Generated by runedoc from lib/nlp/morph/spellcheck\_sig.sml; do not edit.</sub>

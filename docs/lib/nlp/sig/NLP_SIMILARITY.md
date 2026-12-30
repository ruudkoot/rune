# signature NLP_SIMILARITY

[Natural Language Processing](../README.md) &rsaquo; Machine learning and NLP &rsaquo; **NLP_SIMILARITY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_similarity\_sig.sml](../../../../lib/nlp/nlp_similarity_sig.sml) |

## Synopsis

```sml
signature NLP_SIMILARITY
structure NlpSimilarity :> NLP_SIMILARITY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpSimilarity`](../str/NlpSimilarity.md) | String distance metrics, edit alignment, n-gram similarity, and phonetic encodings for lib/nlp (docs/plans/lib/nlp.md, M9). | [lib/nlp/nlp\_similarity.sml](../../../../lib/nlp/nlp_similarity.sml) |

String distance metrics, edit alignment, n-gram similarity, and phonetic
encodings for `lib/nlp`.

## Interface

<pre>
signature NLP_SIMILARITY =
sig
  datatype <a href="#type-edit_op">edit_op</a> =
      <a href="#con-match">Match</a> of string
    | <a href="#con-insert">Insert</a> of string
    | <a href="#con-delete">Delete</a> of string
    | <a href="#con-substitute">Substitute</a> of string * string
    | <a href="#con-transpose">Transpose</a> of string * string
  val <a href="#val-levenshtein">levenshtein</a> : string * string -&gt; int
  val <a href="#val-osa">osa</a> : string * string -&gt; int
  val <a href="#val-dameraulevenshtein">damerauLevenshtein</a> : string * string -&gt; int
  val <a href="#val-editalignment">editAlignment</a> : string * string -&gt; edit_op list
  val <a href="#val-hamming">hamming</a> : string * string -&gt; int option
  val <a href="#val-jaro">jaro</a> : string * string -&gt; real
  val <a href="#val-jarowinkler">jaroWinkler</a> : string * string -&gt; real
  val <a href="#val-jarowinklerwith">jaroWinklerWith</a> : {<a href="#fld-jarowinklerwith.prefixscale">prefixScale</a> : real, <a href="#fld-jarowinklerwith.boostthreshold">boostThreshold</a> : real} -&gt; string * string -&gt; real
  val <a href="#val-lcslength">lcsLength</a> : string * string -&gt; int
  val <a href="#val-ngramcosine">ngramCosine</a> : int -&gt; string * string -&gt; real
  val <a href="#val-ngramjaccard">ngramJaccard</a> : int -&gt; string * string -&gt; real
  val <a href="#val-ngramdice">ngramDice</a> : int -&gt; string * string -&gt; real
  val <a href="#val-soundex">soundex</a> : string -&gt; string
  val <a href="#val-nysiis">nysiis</a> : string -&gt; string
  val <a href="#val-metaphone">metaphone</a> : string -&gt; string
  val <a href="#val-doublemetaphone">doubleMetaphone</a> : string -&gt; string * string
end
</pre>

### <a name="type-edit_op"></a>`edit_op`

```sml
datatype edit_op =
    Match of string
  | Insert of string
  | Delete of string
  | Substitute of string * string
  | Transpose of string * string
```

Alignment operation between two Unicode scalar sequences.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-match"></a>`Match` | `string` | Identical scalar in both strings. |
| <a name="con-insert"></a>`Insert` | `string` | Scalar inserted into the target string. |
| <a name="con-delete"></a>`Delete` | `string` | Scalar deleted from the source string. |
| <a name="con-substitute"></a>`Substitute` | `string * string` | Source scalar replaced by target scalar. |
| <a name="con-transpose"></a>`Transpose` | `string * string` | Adjacent source scalars swapped. |

### <a name="val-levenshtein"></a>`levenshtein`

```sml
val levenshtein : string * string -> int
```

`levenshtein (a, b)` computes the Levenshtein edit distance over Unicode scalars.

**Example** `NlpSimilarity.levenshtein ("kitten", "sitting") = 3`

### <a name="val-osa"></a>`osa`

```sml
val osa : string * string -> int
```

`osa (a, b)` computes the Optimal String Alignment (restricted Damerau-Levenshtein) distance.

**Example** `NlpSimilarity.osa ("ca", "abc") = 3 andalso NlpSimilarity.osa ("ab", "ba") = 1`

### <a name="val-dameraulevenshtein"></a>`damerauLevenshtein`

```sml
val damerauLevenshtein : string * string -> int
```

`damerauLevenshtein (a, b)` computes the true unrestricted Damerau-Levenshtein distance.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if the DP matrix exceeds resource bounds.

**Example** `NlpSimilarity.damerauLevenshtein ("ca", "abc") = 2`

### <a name="val-editalignment"></a>`editAlignment`

```sml
val editAlignment : string * string -> edit_op list
```

`editAlignment (a, b)` returns an optimal sequence of [`edit_op`](#type-edit_op) edits transforming `a` into `b`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if the DP matrix exceeds resource bounds.

**Example** `NlpSimilarity.editAlignment ("ab", "ba") = [NlpSimilarity.Transpose ("a", "b")]`

### <a name="val-hamming"></a>`hamming`

```sml
val hamming : string * string -> int option
```

`hamming (a, b)` returns `SOME d` with the Hamming distance if `a` and `b` have equal scalar length, or `NONE`.

**Example** `NlpSimilarity.hamming ("karolin", "kathrin") = SOME 3 andalso NlpSimilarity.hamming ("a", "ab") = NONE`

### <a name="val-jaro"></a>`jaro`

```sml
val jaro : string * string -> real
```

`jaro (a, b)` computes the Jaro similarity in `[0.0, 1.0]` over Unicode scalars.

**Example** `NlpSimilarity.jaro ("martha", "marhta") > 0.94`

### <a name="val-jarowinkler"></a>`jaroWinkler`

```sml
val jaroWinkler : string * string -> real
```

`jaroWinkler (a, b)` computes the Jaro-Winkler similarity with prefix scale `0.1` and threshold `0.7`.

**Example** `NlpSimilarity.jaroWinkler ("martha", "marhta") > NlpSimilarity.jaro ("martha", "marhta")`

### <a name="val-jarowinklerwith"></a>`jaroWinklerWith`

```sml
val jaroWinklerWith : {prefixScale : real, boostThreshold : real} -> string * string -> real
```

`jaroWinklerWith {prefixScale, boostThreshold} (a, b)` computes Jaro-Winkler similarity with custom parameters.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `prefixScale` is outside `[0.0, 0.25]` or
`boostThreshold` is NaN.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jarowinklerwith.prefixscale"></a>`prefixScale` | `real` |  |
| <a name="fld-jarowinklerwith.boostthreshold"></a>`boostThreshold` | `real` |  |

### <a name="val-lcslength"></a>`lcsLength`

```sml
val lcsLength : string * string -> int
```

`lcsLength (a, b)` computes the length of the longest common subsequence in Unicode scalars.

**Example** `NlpSimilarity.lcsLength ("ABCDGH", "AEDFHR") = 3`

### <a name="val-ngramcosine"></a>`ngramCosine`

```sml
val ngramCosine : int -> string * string -> real
```

`ngramCosine n (a, b)` computes character `n`\-gram TF cosine similarity in `[0.0, 1.0]`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `n < 1`.

**Example** `NlpSimilarity.ngramCosine 2 ("night", "nacht") > 0.2`

### <a name="val-ngramjaccard"></a>`ngramJaccard`

```sml
val ngramJaccard : int -> string * string -> real
```

`ngramJaccard n (a, b)` computes character `n`\-gram set Jaccard similarity in `[0.0, 1.0]`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `n < 1`.

**Example** `NlpSimilarity.ngramJaccard 2 ("abc", "abc") > 0.99`

### <a name="val-ngramdice"></a>`ngramDice`

```sml
val ngramDice : int -> string * string -> real
```

`ngramDice n (a, b)` computes character `n`\-gram set Sorensen-Dice similarity in `[0.0, 1.0]`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `n < 1`.

**Example** `NlpSimilarity.ngramDice 2 ("night", "nacht") > 0.24`

### <a name="val-soundex"></a>`soundex`

```sml
val soundex : string -> string
```

`soundex s` computes the 4-character American Soundex code for ASCII letters in `s`.

**Example** `NlpSimilarity.soundex "Robert" = "R163" andalso NlpSimilarity.soundex "Ashcraft" = "A261"`

### <a name="val-nysiis"></a>`nysiis`

```sml
val nysiis : string -> string
```

`nysiis s` computes the NYSIIS phonetic encoding for ASCII letters in `s`.

**Example** `NlpSimilarity.nysiis "Watkins" = "WATCAN"`

### <a name="val-metaphone"></a>`metaphone`

```sml
val metaphone : string -> string
```

`metaphone s` computes the Metaphone phonetic encoding for ASCII letters in `s`.

**Example** `NlpSimilarity.metaphone "knight" = "NT"`

### <a name="val-doublemetaphone"></a>`doubleMetaphone`

```sml
val doubleMetaphone : string -> string * string
```

`doubleMetaphone s` computes `(primary, alternate)` Double Metaphone codes; `alternate` is `""` when identical.

**Example** `NlpSimilarity.doubleMetaphone "Smith" = ("SM0", "XMT")`

## See also

[`NLP_ERROR`](../sig/NLP_ERROR.md), `HUNSPELL`, `SPELLCHECK`

---

<sub>Generated by runedoc from lib/nlp/nlp\_similarity\_sig.sml; do not edit.</sub>

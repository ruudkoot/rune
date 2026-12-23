# signature HUNSPELL

[Natural Language Processing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **HUNSPELL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/nlp/hunspell\_sig.sml](../../../../lib/nlp/hunspell_sig.sml) |

## Synopsis

```sml
signature HUNSPELL
structure Hunspell :> HUNSPELL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Hunspell`](../str/Hunspell.md) | Pure Standard ML '97 Hunspell `.aff`/`.dic` morphological spellchecker, compound validator, stemmer, analyzer, and ranked suggester (docs/plans/lib/nlp.md, M9). | [lib/nlp/hunspell.sml](../../../../lib/nlp/hunspell.sml) |

Pure Standard ML '97 Hunspell `.aff`/`.dic` morphological spellchecker,
compound validator, stemmer, analyzer, and ranked suggester.

## Interface

<pre>
signature HUNSPELL =
sig
  type <a href="#type-dict">dict</a>
  type <a href="#type-morph_analysis">morph_analysis</a> = {
    <a href="#fld-morph_analysis.stem">stem</a> : string,
    <a href="#fld-morph_analysis.prefixes">prefixes</a> : string list,
    <a href="#fld-morph_analysis.suffixes">suffixes</a> : string list,
    <a href="#fld-morph_analysis.fields">fields</a> : (string * string) list
  }
  val <a href="#val-loadstrings">loadStrings</a> : {<a href="#fld-loadstrings.limits">limits</a> : NlpLimits.t, <a href="#fld-loadstrings.aff">aff</a> : string, <a href="#fld-loadstrings.dic">dic</a> : string} -&gt; dict
  val <a href="#val-loadfiles">loadFiles</a> : {<a href="#fld-loadfiles.limits">limits</a> : NlpLimits.t, <a href="#fld-loadfiles.affpath">affPath</a> : string, <a href="#fld-loadfiles.dicpath">dicPath</a> : string} -&gt; dict
  val <a href="#val-addword">addWord</a> : dict * string -&gt; dict
  val <a href="#val-addwordwithaffix">addWordWithAffix</a> : dict * string * string -&gt; dict
  val <a href="#val-check">check</a> : dict -&gt; string -&gt; bool
  val <a href="#val-suggest">suggest</a> : dict -&gt; {<a href="#fld-suggest.maxsuggestions">maxSuggestions</a> : int} -&gt; string -&gt; string list
  val <a href="#val-stem">stem</a> : dict -&gt; string -&gt; string list
  val <a href="#val-analyze">analyze</a> : dict -&gt; string -&gt; morph_analysis list
  val <a href="#val-generate">generate</a> : dict -&gt; string * string -&gt; string list
end
</pre>

### <a name="type-dict"></a>`dict`

```sml
type dict
```

Loaded Hunspell dictionary and affix rules.

### <a name="type-morph_analysis"></a>`morph_analysis`

```sml
type morph_analysis = {
  stem : string,
  prefixes : string list,
  suffixes : string list,
  fields : (string * string) list
}
```

Morphological derivation analysis returned by [`analyze`](#val-analyze).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-morph_analysis.stem"></a>`stem` | `string` |  |
| <a name="fld-morph_analysis.prefixes"></a>`prefixes` | `string list` |  |
| <a name="fld-morph_analysis.suffixes"></a>`suffixes` | `string list` |  |
| <a name="fld-morph_analysis.fields"></a>`fields` | `(string * string) list` |  |

### <a name="val-loadstrings"></a>`loadStrings`

```sml
val loadStrings : {limits : NlpLimits.t, aff : string, dic : string} -> dict
```

`loadStrings {limits, aff, dic}` parses Hunspell `.aff` and `.dic` text under resource caps `limits`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Affix`, `Format`, [`Utf8`](../../unicode/str/Utf8.md), or `LimitExceeded` on invalid or oversized inputs.

**Example** `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SET UTF-8\n", dic = "1\nhello\n"} in Hunspell.check d "hello" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadstrings.limits"></a>`limits` | `NlpLimits.t` |  |
| <a name="fld-loadstrings.aff"></a>`aff` | `string` |  |
| <a name="fld-loadstrings.dic"></a>`dic` | `string` |  |

### <a name="val-loadfiles"></a>`loadFiles`

```sml
val loadFiles : {limits : NlpLimits.t, affPath : string, dicPath : string} -> dict
```

`loadFiles {limits, affPath, dicPath}` loads plain or `.gz` Hunspell `.aff` and `.dic` files under `limits`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) on I/O, decompression, format, or resource-limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadfiles.limits"></a>`limits` | `NlpLimits.t` |  |
| <a name="fld-loadfiles.affpath"></a>`affPath` | `string` |  |
| <a name="fld-loadfiles.dicpath"></a>`dicPath` | `string` |  |

### <a name="val-addword"></a>`addWord`

```sml
val addWord : dict * string -> dict
```

`addWord (d, word)` returns a dictionary extending `d` with bare root `word`.

**Example** `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "", dic = "0\n"} in Hunspell.check (Hunspell.addWord (d, "rune")) "rune" end`

### <a name="val-addwordwithaffix"></a>`addWordWithAffix`

```sml
val addWordWithAffix : dict * string * string -> dict
```

`addWordWithAffix (d, word, example)` adds `word` inheriting the affix flags of `example` in `d`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Vocab` if `example` is not found in `d`.

### <a name="val-check"></a>`check`

```sml
val check : dict -> string -> bool
```

`check d word` returns `true` iff `word` is accepted by `d` via direct, affixed, case-folded, or compound rules.

**Example** `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SFX S Y 1\nSFX S 0 s .\n", dic = "1\ncat/S\n"} in Hunspell.check d "cats" end`

### <a name="val-suggest"></a>`suggest`

```sml
val suggest : dict -> {maxSuggestions : int} -> string -> string list
```

`suggest d {maxSuggestions} word` returns ranked spelling corrections for `word`, capped by `maxSuggestions`.

**Example** `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "TRY esia\n", dic = "1\ntest\n"} in List.exists (fn s => s = "test") (Hunspell.suggest d {maxSuggestions = 5} "tset") end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-suggest.maxsuggestions"></a>`maxSuggestions` | `int` |  |

### <a name="val-stem"></a>`stem`

```sml
val stem : dict -> string -> string list
```

`stem d word` returns deduplicated dictionary stems matching `word`.

**Example** `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SFX S Y 1\nSFX S 0 s .\n", dic = "1\ncat/S\n"} in Hunspell.stem d "cats" = ["cat"] end`

### <a name="val-analyze"></a>`analyze`

```sml
val analyze : dict -> string -> morph_analysis list
```

`analyze d word` returns all valid morphological analyses of `word` under `d`.

**Example** `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SFX S Y 1\nSFX S 0 s .\n", dic = "1\ncat/S\n"} in length (Hunspell.analyze d "cats") >= 1 end`

### <a name="val-generate"></a>`generate`

```sml
val generate : dict -> string * string -> string list
```

`generate d (word, example)` inflects `word` analogously to the morphological form of `example`.

**Example** `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SFX S Y 1\nSFX S 0 s .\n", dic = "2\ncat/S\ndog/S\n"} in Hunspell.generate d ("dog", "cats") = ["dogs"] end`

## See also

[`NLP_LIMITS`](../sig/NLP_LIMITS.md), [`NLP_ERROR`](../sig/NLP_ERROR.md), [`NLP_SIMILARITY`](../sig/NLP_SIMILARITY.md), [`SPELLCHECK`](../sig/SPELLCHECK.md)

---

<sub>Generated by runedoc from lib/nlp/hunspell\_sig.sml; do not edit.</sub>

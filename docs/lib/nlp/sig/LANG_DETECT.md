# signature LANG_DETECT

[Natural Language Processing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **LANG_DETECT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/nlp/lang\_detect\_sig.sml](../../../../lib/nlp/lang_detect_sig.sml) |

## Synopsis

```sml
signature LANG_DETECT
structure LangDetect :> LANG_DETECT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LangDetect`](../str/LangDetect.md) | Multi-script and character n-gram language identification over Unicode scripts and demand-loaded profiles for 77 languages (docs/plans/lib/nlp.md, M8). | [lib/nlp/lang\_detect.sml](../../../../lib/nlp/lang_detect.sml) |

Multi-script and character n-gram language identification over Unicode scripts
and demand-loaded profiles for 77 languages.

## Interface

<pre>
signature LANG_DETECT =
sig
  type <a href="#type-prediction">prediction</a> = {
    <a href="#fld-prediction.iso639_1">iso639_1</a> : string,
    <a href="#fld-prediction.iso639_3">iso639_3</a> : string,
    <a href="#fld-prediction.script">script</a> : string,
    <a href="#fld-prediction.confidence">confidence</a> : real,
    <a href="#fld-prediction.reliable">reliable</a> : bool
  }
  type <a href="#type-detector">detector</a>
  val <a href="#val-defaultdetector">defaultDetector</a> : detector
  val <a href="#val-withallowlist">withAllowList</a> : string list -&gt; detector -&gt; detector
  val <a href="#val-supportedlanguages">supportedLanguages</a> : detector -&gt; string list
  val <a href="#val-detect">detect</a> : detector -&gt; string -&gt; prediction option
  val <a href="#val-detecttopk">detectTopK</a> : detector -&gt; int -&gt; string -&gt; prediction list
  val <a href="#val-detectsegments">detectSegments</a> : detector -&gt; {<a href="#fld-detectsegments.windowchars">windowChars</a> : int} -&gt; string -&gt; (NlpSpan.byte_span * prediction) list
  val <a href="#val-trainprofile">trainProfile</a> : {<a href="#fld-trainprofile.iso639_1">iso639_1</a> : string, <a href="#fld-trainprofile.iso639_3">iso639_3</a> : string, <a href="#fld-trainprofile.script">script</a> : string} -&gt; string list -&gt; detector -&gt; detector
end
</pre>

### <a name="type-prediction"></a>`prediction`

```sml
type prediction = {
  iso639_1 : string,
  iso639_3 : string,
  script : string,
  confidence : real,
  reliable : bool
}
```

Predicted language candidate with ISO 639-1, ISO 639-3, ISO 15924 script
code, calibrated posterior confidence in `[0.0, 1.0]`, and reliability flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prediction.iso639_1"></a>`iso639_1` | `string` |  |
| <a name="fld-prediction.iso639_3"></a>`iso639_3` | `string` |  |
| <a name="fld-prediction.script"></a>`script` | `string` |  |
| <a name="fld-prediction.confidence"></a>`confidence` | `real` |  |
| <a name="fld-prediction.reliable"></a>`reliable` | `bool` |  |

### <a name="type-detector"></a>`detector`

```sml
type detector
```

Immutable language detector holding language profiles and optional allow-list.

### <a name="val-defaultdetector"></a>`defaultDetector`

```sml
val defaultDetector : detector
```

Default detector loaded lazily on demand with 77 built-in language profiles.

**Example** `Option.map #iso639_1 (LangDetect.detect LangDetect.defaultDetector "The quick brown fox jumps over the lazy dog.") = SOME "en"`

### <a name="val-withallowlist"></a>`withAllowList`

```sml
val withAllowList : string list -> detector -> detector
```

`withAllowList langs det` restricts `det` to languages matching `langs`
(accepting ISO 639-1, ISO 639-3, or BCP-47 prefixes).

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Vocab` if `langs` matches no known profile in `det`.

**Example** `List.length (LangDetect.supportedLanguages (LangDetect.withAllowList ["en", "fr"] LangDetect.defaultDetector)) = 2`

### <a name="val-supportedlanguages"></a>`supportedLanguages`

```sml
val supportedLanguages : detector -> string list
```

`supportedLanguages det` returns the sorted list of ISO 639-1 codes active in `det`.

**Example** `List.length (LangDetect.supportedLanguages LangDetect.defaultDetector) >= 70`

### <a name="val-detect"></a>`detect`

```sml
val detect : detector -> string -> prediction option
```

`detect det s` identifies the most probable language of `s`, or `NONE` if `s`
contains no classifiable linguistic characters.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `s` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `Option.map #iso639_1 (LangDetect.detect LangDetect.defaultDetector "Les \195\169tudiants pr\195\169parent leurs examens dans la grande biblioth\195\168que.") = SOME "fr"`

### <a name="val-detecttopk"></a>`detectTopK`

```sml
val detectTopK : detector -> int -> string -> prediction list
```

`detectTopK det k s` returns up to `k` candidate predictions ordered by
descending confidence.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `k < 0`, and `LimitExceeded` if `s`
exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `List.length (LangDetect.detectTopK LangDetect.defaultDetector 3 "Die Verarbeitung nat\195\188rlicher Sprache analysiert deutsche Texte.") <= 3`

### <a name="val-detectsegments"></a>`detectSegments`

```sml
val detectSegments : detector -> {windowChars : int} -> string -> (NlpSpan.byte_span * prediction) list
```

`detectSegments det {windowChars} s` segments `s` by script runs and windows
of `windowChars` scalars, merging adjacent equal-language spans.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `windowChars <= 0`, and
`LimitExceeded` if `s` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `not (List.null (LangDetect.detectSegments LangDetect.defaultDetector {windowChars = 25} "Hello world, this is English. Bonjour tout le monde, ceci est en fran\195\167ais."))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-detectsegments.windowchars"></a>`windowChars` | `int` |  |

### <a name="val-trainprofile"></a>`trainProfile`

```sml
val trainProfile : {iso639_1 : string, iso639_3 : string, script : string} -> string list -> detector -> detector
```

`trainProfile meta docs det` builds or updates a language profile from sample
texts `docs` and inserts it into `det`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `meta` has empty codes or `docs`
yields no n-grams, and `LimitExceeded` if `docs` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `List.exists (fn c => c = "xx") (LangDetect.supportedLanguages (LangDetect.trainProfile {iso639_1 = "xx", iso639_3 = "xxx", script = "Latn"} ["qzx qzx qzx vwq"] LangDetect.defaultDetector))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trainprofile.iso639_1"></a>`iso639_1` | `string` |  |
| <a name="fld-trainprofile.iso639_3"></a>`iso639_3` | `string` |  |
| <a name="fld-trainprofile.script"></a>`script` | `string` |  |

## See also

[`NLP_SEGMENT`](../sig/NLP_SEGMENT.md), [`NLP_SPAN`](../sig/NLP_SPAN.md), [`NLP_ERROR`](../sig/NLP_ERROR.md)

---

<sub>Generated by runedoc from lib/nlp/lang\_detect\_sig.sml; do not edit.</sub>

# signature SPEECH_G2P

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_G2P**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_g2p\_sig.sml](../../../../lib/nlp/speech/speech_g2p_sig.sml) |

## Synopsis

```sml
signature SPEECH_G2P
structure SpeechG2p :> SPEECH_G2P
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechG2p`](../str/SpeechG2p.md) | Grapheme-to-phoneme conversion (CMUdict + NRL/Elovitz English LTS rules) and spoken-form text normalization. | [lib/nlp/speech/speech\_g2p.sml](../../../../lib/nlp/speech/speech_g2p.sml) |

Grapheme-to-phoneme conversion (CMUdict + NRL/Elovitz English LTS rules)
and spoken-form text normalization.

## Interface

<pre>
signature SPEECH_G2P =
sig
  type <a href="#type-lexicon">lexicon</a>
  val <a href="#val-emptylexicon">emptyLexicon</a> : lexicon
  val <a href="#val-defaultlexicon">defaultLexicon</a> : unit -&gt; lexicon
  val <a href="#val-loadcmudictstring">loadCmudictString</a> : string -&gt; lexicon
  val <a href="#val-loadcmudict">loadCmudict</a> : string -&gt; lexicon
  val <a href="#val-mergelexicons">mergeLexicons</a> : lexicon * lexicon -&gt; lexicon
  val <a href="#val-lookuplexicon">lookupLexicon</a> : lexicon -&gt; string -&gt; SpeechPhoneme.phoneme list option
  val <a href="#val-wordtophonemes">wordToPhonemes</a> : lexicon -&gt; string -&gt; SpeechPhoneme.phoneme list
  val <a href="#val-texttophonemes">textToPhonemes</a> : lexicon -&gt; string -&gt; SpeechPhoneme.phoneme list
  val <a href="#val-wordtoipa">wordToIpa</a> : lexicon -&gt; string -&gt; string
  val <a href="#val-texttoipa">textToIpa</a> : lexicon -&gt; string -&gt; string
  val <a href="#val-numbertowords">numberToWords</a> : IntInf.int -&gt; string
  val <a href="#val-ordinaltowords">ordinalToWords</a> : IntInf.int -&gt; string
  val <a href="#val-normalizespoken">normalizeSpoken</a> : string -&gt; string
end
</pre>

### <a name="type-lexicon"></a>`lexicon`

```sml
type lexicon
```

Pronunciation dictionary mapping words to canonical phoneme sequences.

### <a name="val-emptylexicon"></a>`emptyLexicon`

```sml
val emptyLexicon : lexicon
```

Empty pronunciation lexicon.

### <a name="val-defaultlexicon"></a>`defaultLexicon`

```sml
val defaultLexicon : unit -> lexicon
```

`defaultLexicon ()` returns the built-in English irregular/common pronunciation lexicon.

**Example** `Option.isSome (SpeechG2p.lookupLexicon (SpeechG2p.defaultLexicon ()) "knight")`

### <a name="val-loadcmudictstring"></a>`loadCmudictString`

```sml
val loadCmudictString : string -> lexicon
```

`loadCmudictString text` parses a CMU Pronouncing Dictionary string into a [`lexicon`](#type-lexicon).

Supports `;;;` comments, stress digits (`0`/`1`/`2`), and `(N)` variant tags.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` on malformed phoneme entries.

**Example** `Option.map SpeechPhoneme.toArpaList (SpeechG2p.lookupLexicon (SpeechG2p.loadCmudictString "CAT  K AE1 T\n") "cat") = SOME ["K", "AE1", "T"]`

### <a name="val-loadcmudict"></a>`loadCmudict`

```sml
val loadCmudict : string -> lexicon
```

`loadCmudict path` loads a CMU Pronouncing Dictionary file from `path`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) on I/O, size limit, or phoneme parse errors.

### <a name="val-mergelexicons"></a>`mergeLexicons`

```sml
val mergeLexicons : lexicon * lexicon -> lexicon
```

`mergeLexicons (base, extra)` merges `extra` into `base`, with `extra` entries overriding.

**Example** `Option.isSome (SpeechG2p.lookupLexicon (SpeechG2p.mergeLexicons (SpeechG2p.emptyLexicon, SpeechG2p.defaultLexicon ())) "the")`

### <a name="val-lookuplexicon"></a>`lookupLexicon`

```sml
val lookupLexicon : lexicon -> string -> SpeechPhoneme.phoneme list option
```

`lookupLexicon lex word` looks up `word` case-insensitively in `lex`.

**Example** `Option.isSome (SpeechG2p.lookupLexicon (SpeechG2p.defaultLexicon ()) "Through")`

### <a name="val-wordtophonemes"></a>`wordToPhonemes`

```sml
val wordToPhonemes : lexicon -> string -> SpeechPhoneme.phoneme list
```

`wordToPhonemes lex word` converts a single English word to phonemes via `lex` or NRL LTS rules.

**Example** `SpeechPhoneme.toArpaList (SpeechG2p.wordToPhonemes (SpeechG2p.defaultLexicon ()) "knight") = ["N", "AY1", "T"]`

### <a name="val-texttophonemes"></a>`textToPhonemes`

```sml
val textToPhonemes : lexicon -> string -> SpeechPhoneme.phoneme list
```

`textToPhonemes lex text` normalizes spoken forms and converts `text` into phonemes with pauses.

**Example** `not (List.null (SpeechG2p.textToPhonemes (SpeechG2p.defaultLexicon ()) "Hello world!"))`

### <a name="val-wordtoipa"></a>`wordToIpa`

```sml
val wordToIpa : lexicon -> string -> string
```

`wordToIpa lex word` converts a single word directly into an IPA string.

**Example** `SpeechG2p.wordToIpa (SpeechG2p.defaultLexicon ()) "cat" = "k\203\136\195\166t"`

### <a name="val-texttoipa"></a>`textToIpa`

```sml
val textToIpa : lexicon -> string -> string
```

`textToIpa lex text` converts `text` into a space-separated IPA transcription.

**Example** `String.isSubstring "k\203\136\195\166t" (SpeechG2p.textToIpa (SpeechG2p.defaultLexicon ()) "cat")`

### <a name="val-numbertowords"></a>`numberToWords`

```sml
val numberToWords : IntInf.int -> string
```

`numberToWords n` converts an integer `n` into spoken English cardinal words.

**Example** `SpeechG2p.numberToWords 42 = "forty two"`

### <a name="val-ordinaltowords"></a>`ordinalToWords`

```sml
val ordinalToWords : IntInf.int -> string
```

`ordinalToWords n` converts an integer `n` into spoken English ordinal words.

**Example** `SpeechG2p.ordinalToWords 21 = "twenty first"`

### <a name="val-normalizespoken"></a>`normalizeSpoken`

```sml
val normalizeSpoken : string -> string
```

`normalizeSpoken text` expands numbers, ordinals, years, times, currency, decimals, and abbreviations.

**Example** `SpeechG2p.normalizeSpoken "Dr. Lee paid $12.50 at 9:05." = "doctor Lee paid twelve dollars and fifty cents at nine oh five."`

## See also

[`SPEECH_PHONEME`](../sig/SPEECH_PHONEME.md), [`SPEECH_SSML`](../sig/SPEECH_SSML.md), [`SPEECH_TTS`](../sig/SPEECH_TTS.md)

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_g2p\_sig.sml; do not edit.</sub>

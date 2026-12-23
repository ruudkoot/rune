# signature SPEECH_PHONEME

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_PHONEME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_phoneme\_sig.sml](../../../../lib/nlp/speech/speech_phoneme_sig.sml) |

## Synopsis

```sml
signature SPEECH_PHONEME
structure SpeechPhoneme :> SPEECH_PHONEME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechPhoneme`](../str/SpeechPhoneme.md) | Phoneme inventories, distinctive articulatory features, IPA/ARPAbet/X-SAMPA conversions, and Maximal-Onset syllabification. | [lib/nlp/speech/speech\_phoneme.sml](../../../../lib/nlp/speech/speech_phoneme.sml) |

Phoneme inventories, distinctive articulatory features, IPA/ARPAbet/X-SAMPA
conversions, and Maximal-Onset syllabification.

## Interface

<pre>
signature SPEECH_PHONEME =
sig
  datatype <a href="#type-stress">stress</a> =
      <a href="#con-unstressed">Unstressed</a>
    | <a href="#con-primary">Primary</a>
    | <a href="#con-secondary">Secondary</a>
  datatype <a href="#type-manner">manner</a> =
      <a href="#con-vowel">Vowel</a>
    | <a href="#con-stop">Stop</a>
    | <a href="#con-nasal">Nasal</a>
    | <a href="#con-fricative">Fricative</a>
    | <a href="#con-affricate">Affricate</a>
    | <a href="#con-approximant">Approximant</a>
    | <a href="#con-lateralapproximant">LateralApproximant</a>
    | <a href="#con-tap">Tap</a>
    | <a href="#con-trill">Trill</a>
    | <a href="#con-silence">Silence</a>
  datatype <a href="#type-place">place</a> =
      <a href="#con-bilabial">Bilabial</a> | <a href="#con-labiodental">Labiodental</a> | <a href="#con-dental">Dental</a> | <a href="#con-alveolar">Alveolar</a> | <a href="#con-postalveolar">Postalveolar</a>
    | <a href="#con-retroflex">Retroflex</a> | <a href="#con-palatal">Palatal</a> | <a href="#con-velar">Velar</a> | <a href="#con-uvular">Uvular</a> | <a href="#con-pharyngeal">Pharyngeal</a> | <a href="#con-glottal">Glottal</a>
    | <a href="#con-front">Front</a> | <a href="#con-central">Central</a> | <a href="#con-back">Back</a> | <a href="#con-unknownplace">UnknownPlace</a>
  datatype <a href="#type-height">height</a> =
      <a href="#con-high">High</a> | <a href="#con-nearhigh">NearHigh</a> | <a href="#con-highmid">HighMid</a> | <a href="#con-mid">Mid</a> | <a href="#con-lowmid">LowMid</a> | <a href="#con-nearlow">NearLow</a> | <a href="#con-low">Low</a> | <a href="#con-notvowel">NotVowel</a>
  type <a href="#type-features">features</a> = {
    <a href="#fld-features.voiced">voiced</a> : bool,
    <a href="#fld-features.sonorant">sonorant</a> : bool,
    <a href="#fld-features.consonantal">consonantal</a> : bool,
    <a href="#fld-features.syllabic">syllabic</a> : bool,
    <a href="#fld-features.continuant">continuant</a> : bool,
    <a href="#fld-features.nasal">nasal</a> : bool,
    <a href="#fld-features.strident">strident</a> : bool,
    <a href="#fld-features.rounded">rounded</a> : bool,
    <a href="#fld-features.tense">tense</a> : bool,
    <a href="#fld-features.manner">manner</a> : manner,
    <a href="#fld-features.place">place</a> : place,
    <a href="#fld-features.height">height</a> : height
  }
  type <a href="#type-phoneme">phoneme</a> = {
    <a href="#fld-phoneme.ipa">ipa</a> : string,
    <a href="#fld-phoneme.arpa">arpa</a> : string option,
    <a href="#fld-phoneme.xsampa">xsampa</a> : string,
    <a href="#fld-phoneme.stress">stress</a> : stress,
    <a href="#fld-phoneme.features">features</a> : features
  }
  type <a href="#type-syllable">syllable</a> = {
    <a href="#fld-syllable.onset">onset</a> : phoneme list,
    <a href="#fld-syllable.nucleus">nucleus</a> : phoneme list,
    <a href="#fld-syllable.coda">coda</a> : phoneme list,
    <a href="#fld-syllable.stress">stress</a> : stress
  }
  val <a href="#val-ipainventory">ipaInventory</a> : unit -&gt; phoneme list
  val <a href="#val-lookupipa">lookupIpa</a> : string -&gt; phoneme option
  val <a href="#val-lookuparpa">lookupArpa</a> : string -&gt; phoneme option
  val <a href="#val-lookupxsampa">lookupXsampa</a> : string -&gt; phoneme option
  val <a href="#val-parseipa">parseIpa</a> : string -&gt; phoneme list
  val <a href="#val-parsearpa">parseArpa</a> : string list -&gt; phoneme list
  val <a href="#val-parsearpastring">parseArpaString</a> : string -&gt; phoneme list
  val <a href="#val-parsexsampa">parseXsampa</a> : string -&gt; phoneme list
  val <a href="#val-toipastring">toIpaString</a> : phoneme list -&gt; string
  val <a href="#val-toarpalist">toArpaList</a> : phoneme list -&gt; string list
  val <a href="#val-toarpastring">toArpaString</a> : phoneme list -&gt; string
  val <a href="#val-toxsampastring">toXsampaString</a> : phoneme list -&gt; string
  val <a href="#val-ipatoarpa">ipaToArpa</a> : string -&gt; string list
  val <a href="#val-arpatoipa">arpaToIpa</a> : string list -&gt; string
  val <a href="#val-ipatoxsampa">ipaToXsampa</a> : string -&gt; string
  val <a href="#val-xsampatoipa">xsampaToIpa</a> : string -&gt; string
  val <a href="#val-arpatoxsampa">arpaToXsampa</a> : string list -&gt; string
  val <a href="#val-xsampatoarpa">xsampaToArpa</a> : string -&gt; string list
  val <a href="#val-featurevector">featureVector</a> : phoneme -&gt; real vector
  val <a href="#val-phonemedistance">phonemeDistance</a> : phoneme * phoneme -&gt; real
  val <a href="#val-sonority">sonority</a> : phoneme -&gt; int
  val <a href="#val-syllabify">syllabify</a> : phoneme list -&gt; syllable list
  val <a href="#val-formatsyllables">formatSyllables</a> : syllable list -&gt; string
end
</pre>

### <a name="type-stress"></a>`stress`

```sml
datatype stress =
    Unstressed
  | Primary
  | Secondary
```

Lexical stress level carried by a phoneme or syllable.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unstressed"></a>`Unstressed` |  | Unstressed or non-syllabic segment (`0`). |
| <a name="con-primary"></a>`Primary` |  | Primary lexical stress (`1`, IPA primary stress mark). |
| <a name="con-secondary"></a>`Secondary` |  | Secondary lexical stress (`2`, IPA secondary stress mark). |

### <a name="type-manner"></a>`manner`

```sml
datatype manner =
    Vowel
  | Stop
  | Nasal
  | Fricative
  | Affricate
  | Approximant
  | LateralApproximant
  | Tap
  | Trill
  | Silence
```

Broad manner of articulation for consonant and vowel classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vowel"></a>`Vowel` |  | Syllabic vocoid with unobstructed vocal tract. |
| <a name="con-stop"></a>`Stop` |  | Oral plosive with complete articulatory closure. |
| <a name="con-nasal"></a>`Nasal` |  | Nasal stop with lowered velum. |
| <a name="con-fricative"></a>`Fricative` |  | Turbulent constriction fricative. |
| <a name="con-affricate"></a>`Affricate` |  | Stop release into homorganic fricative. |
| <a name="con-approximant"></a>`Approximant` |  | Non-turbulent central approximant or glide. |
| <a name="con-lateralapproximant"></a>`LateralApproximant` |  | Lateral airflow approximant. |
| <a name="con-tap"></a>`Tap` |  | Single ballistic tongue tap or flap. |
| <a name="con-trill"></a>`Trill` |  | Repeated aerodynamic articulatory trill. |
| <a name="con-silence"></a>`Silence` |  | Pause or silence marker. |

### <a name="type-place"></a>`place`

```sml
datatype place =
    Bilabial | Labiodental | Dental | Alveolar | Postalveolar
  | Retroflex | Palatal | Velar | Uvular | Pharyngeal | Glottal
  | Front | Central | Back | UnknownPlace
```

Primary place of articulation or vowel frontness.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bilabial"></a>`Bilabial` |  |  |
| <a name="con-labiodental"></a>`Labiodental` |  |  |
| <a name="con-dental"></a>`Dental` |  |  |
| <a name="con-alveolar"></a>`Alveolar` |  |  |
| <a name="con-postalveolar"></a>`Postalveolar` |  |  |
| <a name="con-retroflex"></a>`Retroflex` |  |  |
| <a name="con-palatal"></a>`Palatal` |  |  |
| <a name="con-velar"></a>`Velar` |  |  |
| <a name="con-uvular"></a>`Uvular` |  |  |
| <a name="con-pharyngeal"></a>`Pharyngeal` |  |  |
| <a name="con-glottal"></a>`Glottal` |  |  |
| <a name="con-front"></a>`Front` |  |  |
| <a name="con-central"></a>`Central` |  |  |
| <a name="con-back"></a>`Back` |  |  |
| <a name="con-unknownplace"></a>`UnknownPlace` |  |  |

### <a name="type-height"></a>`height`

```sml
datatype height =
    High | NearHigh | HighMid | Mid | LowMid | NearLow | Low | NotVowel
```

Vowel tongue height classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-high"></a>`High` |  |  |
| <a name="con-nearhigh"></a>`NearHigh` |  |  |
| <a name="con-highmid"></a>`HighMid` |  |  |
| <a name="con-mid"></a>`Mid` |  |  |
| <a name="con-lowmid"></a>`LowMid` |  |  |
| <a name="con-nearlow"></a>`NearLow` |  |  |
| <a name="con-low"></a>`Low` |  |  |
| <a name="con-notvowel"></a>`NotVowel` |  |  |

### <a name="type-features"></a>`features`

```sml
type features = {
  voiced : bool,
  sonorant : bool,
  consonantal : bool,
  syllabic : bool,
  continuant : bool,
  nasal : bool,
  strident : bool,
  rounded : bool,
  tense : bool,
  manner : manner,
  place : place,
  height : height
}
```

Articulatory distinctive feature bundle for a phoneme.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-features.voiced"></a>`voiced` | `bool` |  |
| <a name="fld-features.sonorant"></a>`sonorant` | `bool` |  |
| <a name="fld-features.consonantal"></a>`consonantal` | `bool` |  |
| <a name="fld-features.syllabic"></a>`syllabic` | `bool` |  |
| <a name="fld-features.continuant"></a>`continuant` | `bool` |  |
| <a name="fld-features.nasal"></a>`nasal` | `bool` |  |
| <a name="fld-features.strident"></a>`strident` | `bool` |  |
| <a name="fld-features.rounded"></a>`rounded` | `bool` |  |
| <a name="fld-features.tense"></a>`tense` | `bool` |  |
| <a name="fld-features.manner"></a>`manner` | `manner` |  |
| <a name="fld-features.place"></a>`place` | `place` |  |
| <a name="fld-features.height"></a>`height` | `height` |  |

### <a name="type-phoneme"></a>`phoneme`

```sml
type phoneme = {
  ipa : string,
  arpa : string option,
  xsampa : string,
  stress : stress,
  features : features
}
```

Canonical phoneme representation across IPA, ARPAbet, and X-SAMPA.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-phoneme.ipa"></a>`ipa` | `string` |  |
| <a name="fld-phoneme.arpa"></a>`arpa` | `string option` |  |
| <a name="fld-phoneme.xsampa"></a>`xsampa` | `string` |  |
| <a name="fld-phoneme.stress"></a>`stress` | `stress` |  |
| <a name="fld-phoneme.features"></a>`features` | `features` |  |

### <a name="type-syllable"></a>`syllable`

```sml
type syllable = {
  onset : phoneme list,
  nucleus : phoneme list,
  coda : phoneme list,
  stress : stress
}
```

Syllabified group of phonemes partitioned into onset, nucleus, and coda.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syllable.onset"></a>`onset` | `phoneme list` |  |
| <a name="fld-syllable.nucleus"></a>`nucleus` | `phoneme list` |  |
| <a name="fld-syllable.coda"></a>`coda` | `phoneme list` |  |
| <a name="fld-syllable.stress"></a>`stress` | `stress` |  |

### <a name="val-ipainventory"></a>`ipaInventory`

```sml
val ipaInventory : unit -> phoneme list
```

`ipaInventory ()` returns the built-in inventory of supported phonemes in canonical order.

**Example** `List.length (SpeechPhoneme.ipaInventory ()) >= 50`

### <a name="val-lookupipa"></a>`lookupIpa`

```sml
val lookupIpa : string -> phoneme option
```

`lookupIpa sym` looks up a single IPA symbol `sym` (with optional stress or length marks).

**Example** `Option.isSome (SpeechPhoneme.lookupIpa "\195\166")`

### <a name="val-lookuparpa"></a>`lookupArpa`

```sml
val lookupArpa : string -> phoneme option
```

`lookupArpa sym` looks up a single ARPAbet symbol `sym` with optional stress digit `0`, `1`, or `2`.

**Example** `Option.map #ipa (SpeechPhoneme.lookupArpa "AE1") = SOME "\195\166"`

### <a name="val-lookupxsampa"></a>`lookupXsampa`

```sml
val lookupXsampa : string -> phoneme option
```

`lookupXsampa sym` looks up a single X-SAMPA phoneme symbol `sym`.

**Example** `Option.map #ipa (SpeechPhoneme.lookupXsampa "S") = SOME "\202\131"`

### <a name="val-parseipa"></a>`parseIpa`

```sml
val parseIpa : string -> phoneme list
```

`parseIpa s` parses an IPA transcription string into a list of phonemes.

Recognizes primary (`U+02C8`) and secondary (`U+02CC`) stress marks and syllable breaks.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` on unrecognized IPA symbols.

**Example** `SpeechPhoneme.toArpaList (SpeechPhoneme.parseIpa "k\203\136\195\166t") = ["K", "AE1", "T"]`

### <a name="val-parsearpa"></a>`parseArpa`

```sml
val parseArpa : string list -> phoneme list
```

`parseArpa syms` converts a list of ARPAbet tokens into phonemes.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` if any token is unknown.

**Example** `List.length (SpeechPhoneme.parseArpa ["K", "AE1", "T"]) = 3`

### <a name="val-parsearpastring"></a>`parseArpaString`

```sml
val parseArpaString : string -> phoneme list
```

`parseArpaString s` parses whitespace-separated ARPAbet tokens into phonemes.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` if any token is unknown.

**Example** `List.length (SpeechPhoneme.parseArpaString "K AE1 T") = 3`

### <a name="val-parsexsampa"></a>`parseXsampa`

```sml
val parseXsampa : string -> phoneme list
```

`parseXsampa s` parses an X-SAMPA string into phonemes.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` on unrecognized X-SAMPA symbols.

**Example** `SpeechPhoneme.toArpaList (SpeechPhoneme.parseXsampa "k\"{t") = ["K", "AE1", "T"]`

### <a name="val-toipastring"></a>`toIpaString`

```sml
val toIpaString : phoneme list -> string
```

`toIpaString ps` renders phoneme sequence `ps` as a UTF-8 IPA string with stress marks.

**Example** `SpeechPhoneme.toIpaString (SpeechPhoneme.parseArpa ["K", "AE1", "T"]) = "k\203\136\195\166t"`

### <a name="val-toarpalist"></a>`toArpaList`

```sml
val toArpaList : phoneme list -> string list
```

`toArpaList ps` converts phonemes `ps` into ARPAbet symbol strings with stress digits on vowels.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` if a phoneme has no ARPAbet mapping.

**Example** `SpeechPhoneme.toArpaList (SpeechPhoneme.parseIpa "k\203\136\195\166t") = ["K", "AE1", "T"]`

### <a name="val-toarpastring"></a>`toArpaString`

```sml
val toArpaString : phoneme list -> string
```

`toArpaString ps` formats phonemes `ps` as space-separated ARPAbet symbols.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` if a phoneme has no ARPAbet mapping.

**Example** `SpeechPhoneme.toArpaString (SpeechPhoneme.parseIpa "k\203\136\195\166t") = "K AE1 T"`

### <a name="val-toxsampastring"></a>`toXsampaString`

```sml
val toXsampaString : phoneme list -> string
```

`toXsampaString ps` formats phonemes `ps` as an X-SAMPA string with stress markers.

**Example** `SpeechPhoneme.toXsampaString (SpeechPhoneme.parseArpa ["K", "AE1", "T"]) = "k\"{t"`

### <a name="val-ipatoarpa"></a>`ipaToArpa`

```sml
val ipaToArpa : string -> string list
```

`ipaToArpa s` converts an IPA string directly to ARPAbet symbols.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` on unknown IPA or unmapped phonemes.

**Example** `SpeechPhoneme.ipaToArpa "k\203\136\195\166t" = ["K", "AE1", "T"]`

### <a name="val-arpatoipa"></a>`arpaToIpa`

```sml
val arpaToIpa : string list -> string
```

`arpaToIpa syms` converts ARPAbet symbol strings directly to an IPA string.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` if any ARPAbet symbol is unknown.

**Example** `SpeechPhoneme.arpaToIpa ["K", "AE1", "T"] = "k\203\136\195\166t"`

### <a name="val-ipatoxsampa"></a>`ipaToXsampa`

```sml
val ipaToXsampa : string -> string
```

`ipaToXsampa s` converts an IPA string directly to X-SAMPA.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` on unknown IPA symbols.

**Example** `SpeechPhoneme.ipaToXsampa "k\203\136\195\166t" = "k\"{t"`

### <a name="val-xsampatoipa"></a>`xsampaToIpa`

```sml
val xsampaToIpa : string -> string
```

`xsampaToIpa s` converts an X-SAMPA string directly to IPA.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` on unknown X-SAMPA symbols.

**Example** `SpeechPhoneme.xsampaToIpa "k\"{t" = "k\203\136\195\166t"`

### <a name="val-arpatoxsampa"></a>`arpaToXsampa`

```sml
val arpaToXsampa : string list -> string
```

`arpaToXsampa syms` converts ARPAbet symbols directly to X-SAMPA.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` if any ARPAbet symbol is unknown.

**Example** `SpeechPhoneme.arpaToXsampa ["K", "AE1", "T"] = "k\"{t"`

### <a name="val-xsampatoarpa"></a>`xsampaToArpa`

```sml
val xsampaToArpa : string -> string list
```

`xsampaToArpa s` converts an X-SAMPA string directly to ARPAbet symbols.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Phoneme` on unknown X-SAMPA or unmapped phonemes.

**Example** `SpeechPhoneme.xsampaToArpa "k\"{t" = ["K", "AE1", "T"]`

### <a name="val-featurevector"></a>`featureVector`

```sml
val featureVector : phoneme -> real vector
```

`featureVector p` returns a fixed-length articulatory feature vector in `[0.0, 1.0]`.

**Example** `Vector.length (SpeechPhoneme.featureVector (valOf (SpeechPhoneme.lookupIpa "p"))) = 18`

### <a name="val-phonemedistance"></a>`phonemeDistance`

```sml
val phonemeDistance : phoneme * phoneme -> real
```

`phonemeDistance (a, b)` computes normalized Manhattan articulatory distance in `[0.0, 1.0]`.

**Example** `SpeechPhoneme.phonemeDistance (valOf (SpeechPhoneme.lookupIpa "p"), valOf (SpeechPhoneme.lookupIpa "b")) < SpeechPhoneme.phonemeDistance (valOf (SpeechPhoneme.lookupIpa "p"), valOf (SpeechPhoneme.lookupIpa "i"))`

### <a name="val-sonority"></a>`sonority`

```sml
val sonority : phoneme -> int
```

`sonority p` returns the integer sonority rank of `p` (`0` for silence, `1..7` otherwise).

**Example** `SpeechPhoneme.sonority (valOf (SpeechPhoneme.lookupIpa "a")) > SpeechPhoneme.sonority (valOf (SpeechPhoneme.lookupIpa "p"))`

### <a name="val-syllabify"></a>`syllabify`

```sml
val syllabify : phoneme list -> syllable list
```

`syllabify ps` groups phonemes `ps` into syllables via the Maximal Onset Principle.

**Example** `List.length (SpeechPhoneme.syllabify (SpeechPhoneme.parseArpa ["K", "AE1", "T"])) = 1`

### <a name="val-formatsyllables"></a>`formatSyllables`

```sml
val formatSyllables : syllable list -> string
```

`formatSyllables syls` renders syllables as dot-separated IPA with syllable-initial stress.

**Example** `SpeechPhoneme.formatSyllables (SpeechPhoneme.syllabify (SpeechPhoneme.parseArpa ["B", "AH0", "T", "ER0"])) = "b\201\153.t\201\154"`

## See also

[`SPEECH_ERROR`](../sig/SPEECH_ERROR.md), [`SPEECH_G2P`](../sig/SPEECH_G2P.md), [`SPEECH_TTS`](../sig/SPEECH_TTS.md)

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_phoneme\_sig.sml; do not edit.</sub>

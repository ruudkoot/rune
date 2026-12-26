# signature SPEECH_SSML

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_SSML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_ssml\_sig.sml](../../../../lib/nlp/speech/speech_ssml_sig.sml) |

## Synopsis

```sml
signature SPEECH_SSML
structure SpeechSsml :> SPEECH_SSML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechSsml`](../str/SpeechSsml.md) | W3C SSML 1.1 parser, AST, and prosody-flattening engine over lib/xml. | [lib/nlp/speech/speech\_ssml.sml](../../../../lib/nlp/speech/speech_ssml.sml) |

W3C SSML 1.1 parser, AST, and prosody-flattening engine over `lib/xml`.

**Equivalents** W3C SSML 1.1; `lib/xml` typed markup parsers.

## Interface

<pre>
signature SPEECH_SSML =
sig
  datatype <a href="#type-break_strength">break_strength</a> =
      <a href="#con-breaknone">BreakNone</a> | <a href="#con-xweak">XWeak</a> | <a href="#con-weak">Weak</a> | <a href="#con-medium">Medium</a> | <a href="#con-strong">Strong</a> | <a href="#con-xstrong">XStrong</a>
  type <a href="#type-break_spec">break_spec</a> = {
    <a href="#fld-break_spec.timems">timeMs</a> : int option,
    <a href="#fld-break_spec.strength">strength</a> : break_strength option
  }
  datatype <a href="#type-emphasis_level">emphasis_level</a> =
      <a href="#con-emphstrong">EmphStrong</a> | <a href="#con-emphmoderate">EmphModerate</a> | <a href="#con-emphnone">EmphNone</a> | <a href="#con-emphreduced">EmphReduced</a>
  type <a href="#type-prosody_attrs">prosody_attrs</a> = {
    <a href="#fld-prosody_attrs.rate">rate</a> : real option,
    <a href="#fld-prosody_attrs.pitchsemitones">pitchSemitones</a> : real option,
    <a href="#fld-prosody_attrs.pitchhz">pitchHz</a> : real option,
    <a href="#fld-prosody_attrs.volumedb">volumeDb</a> : real option
  }
  datatype <a href="#type-say_as_kind">say_as_kind</a> =
      <a href="#con-characters">Characters</a> | <a href="#con-digits">Digits</a> | <a href="#con-cardinal">Cardinal</a> | <a href="#con-ordinal">Ordinal</a> | <a href="#con-date">Date</a> | <a href="#con-time">Time</a> | <a href="#con-telephone">Telephone</a>
    | <a href="#con-sayasother">SayAsOther</a> of string
  datatype <a href="#type-phoneme_alphabet">phoneme_alphabet</a> =
      <a href="#con-ipaalphabet">IpaAlphabet</a>
    | <a href="#con-xsampaalphabet">XSampaAlphabet</a>
  type <a href="#type-voice_attrs">voice_attrs</a> = {
    <a href="#fld-voice_attrs.name">name</a> : string option,
    <a href="#fld-voice_attrs.gender">gender</a> : string option,
    <a href="#fld-voice_attrs.language">language</a> : string option,
    <a href="#fld-voice_attrs.age">age</a> : int option
  }
  datatype <a href="#type-node">node</a> =
      <a href="#con-textnode">TextNode</a> of string
    | <a href="#con-paragraph">Paragraph</a> of node list
    | <a href="#con-sentence">Sentence</a> of node list
    | <a href="#con-break">Break</a> of break_spec
    | <a href="#con-prosody">Prosody</a> of prosody_attrs * node list
    | <a href="#con-emphasis">Emphasis</a> of emphasis_level * node list
    | <a href="#con-sayas">SayAs</a> of {<a href="#fld-sayas.interpretas">interpretAs</a> : say_as_kind, <a href="#fld-sayas.format">format</a> : string option, <a href="#fld-sayas.text">text</a> : string}
    | <a href="#con-phoneme">Phoneme</a> of {<a href="#fld-phoneme.alphabet">alphabet</a> : phoneme_alphabet, <a href="#fld-phoneme.ph">ph</a> : string, <a href="#fld-phoneme.text">text</a> : string}
    | <a href="#con-sub">Sub</a> of {<a href="#fld-sub.alias">alias</a> : string, <a href="#fld-sub.text">text</a> : string}
    | <a href="#con-voice">Voice</a> of voice_attrs * node list
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.version">version</a> : string,
    <a href="#fld-document.lang">lang</a> : string option,
    <a href="#fld-document.nodes">nodes</a> : node list
  }
  type <a href="#type-prosody_state">prosody_state</a> = {
    <a href="#fld-prosody_state.rate">rate</a> : real,
    <a href="#fld-prosody_state.pitchsemitones">pitchSemitones</a> : real,
    <a href="#fld-prosody_state.pitchhz">pitchHz</a> : real option,
    <a href="#fld-prosody_state.volumedb">volumeDb</a> : real,
    <a href="#fld-prosody_state.emphasis">emphasis</a> : emphasis_level,
    <a href="#fld-prosody_state.voice">voice</a> : voice_attrs option
  }
  datatype <a href="#type-segment">segment</a> =
      <a href="#con-textsegment">TextSegment</a> of {<a href="#fld-textsegment.text">text</a> : string, <a href="#fld-textsegment.prosody">prosody</a> : prosody_state}
    | <a href="#con-phonemesegment">PhonemeSegment</a> of {<a href="#fld-phonemesegment.phonemes">phonemes</a> : SpeechPhoneme.phoneme list, <a href="#fld-phonemesegment.prosody">prosody</a> : prosody_state}
    | <a href="#con-pausesegment">PauseSegment</a> of {<a href="#fld-pausesegment.durationms">durationMs</a> : int}
  val <a href="#val-parse">parse</a> : string -&gt; document
  val <a href="#val-parsewithlimits">parseWithLimits</a> : SpeechLimits.t -&gt; string -&gt; document
  val <a href="#val-toplaintext">toPlainText</a> : document -&gt; string
  val <a href="#val-toxml">toXml</a> : document -&gt; string
  val <a href="#val-flatten">flatten</a> : document -&gt; segment list
end
</pre>

### <a name="type-break_strength"></a>`break_strength`

```sml
datatype break_strength =
    BreakNone | XWeak | Weak | Medium | Strong | XStrong
```

Standardized SSML `<break>` strength levels.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-breaknone"></a>`BreakNone` |  |  |
| <a name="con-xweak"></a>`XWeak` |  |  |
| <a name="con-weak"></a>`Weak` |  |  |
| <a name="con-medium"></a>`Medium` |  |  |
| <a name="con-strong"></a>`Strong` |  |  |
| <a name="con-xstrong"></a>`XStrong` |  |  |

### <a name="type-break_spec"></a>`break_spec`

```sml
type break_spec = {
  timeMs : int option,
  strength : break_strength option
}
```

Parsed `<break>` specification with optional explicit millisecond duration or strength.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-break_spec.timems"></a>`timeMs` | `int option` |  |
| <a name="fld-break_spec.strength"></a>`strength` | `break_strength option` |  |

### <a name="type-emphasis_level"></a>`emphasis_level`

```sml
datatype emphasis_level =
    EmphStrong | EmphModerate | EmphNone | EmphReduced
```

Standardized SSML `<emphasis>` levels.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-emphstrong"></a>`EmphStrong` |  |  |
| <a name="con-emphmoderate"></a>`EmphModerate` |  |  |
| <a name="con-emphnone"></a>`EmphNone` |  |  |
| <a name="con-emphreduced"></a>`EmphReduced` |  |  |

### <a name="type-prosody_attrs"></a>`prosody_attrs`

```sml
type prosody_attrs = {
  rate : real option,
  pitchSemitones : real option,
  pitchHz : real option,
  volumeDb : real option
}
```

Relative or absolute prosodic overrides from `<prosody>`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prosody_attrs.rate"></a>`rate` | `real option` |  |
| <a name="fld-prosody_attrs.pitchsemitones"></a>`pitchSemitones` | `real option` |  |
| <a name="fld-prosody_attrs.pitchhz"></a>`pitchHz` | `real option` |  |
| <a name="fld-prosody_attrs.volumedb"></a>`volumeDb` | `real option` |  |

### <a name="type-say_as_kind"></a>`say_as_kind`

```sml
datatype say_as_kind =
    Characters | Digits | Cardinal | Ordinal | Date | Time | Telephone
  | SayAsOther of string
```

`<say-as>` `interpret-as` content categories.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-characters"></a>`Characters` |  |  |
| <a name="con-digits"></a>`Digits` |  |  |
| <a name="con-cardinal"></a>`Cardinal` |  |  |
| <a name="con-ordinal"></a>`Ordinal` |  |  |
| <a name="con-date"></a>`Date` |  |  |
| <a name="con-time"></a>`Time` |  |  |
| <a name="con-telephone"></a>`Telephone` |  |  |
| <a name="con-sayasother"></a>`SayAsOther` | `string` |  |

### <a name="type-phoneme_alphabet"></a>`phoneme_alphabet`

```sml
datatype phoneme_alphabet =
    IpaAlphabet
  | XSampaAlphabet
```

Supported `<phoneme>` transcription alphabets.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ipaalphabet"></a>`IpaAlphabet` |  |  |
| <a name="con-xsampaalphabet"></a>`XSampaAlphabet` |  |  |

### <a name="type-voice_attrs"></a>`voice_attrs`

```sml
type voice_attrs = {
  name : string option,
  gender : string option,
  language : string option,
  age : int option
}
```

Voice selection attributes carried by `<voice>`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-voice_attrs.name"></a>`name` | `string option` |  |
| <a name="fld-voice_attrs.gender"></a>`gender` | `string option` |  |
| <a name="fld-voice_attrs.language"></a>`language` | `string option` |  |
| <a name="fld-voice_attrs.age"></a>`age` | `int option` |  |

### <a name="type-node"></a>`node`

```sml
datatype node =
    TextNode of string
  | Paragraph of node list
  | Sentence of node list
  | Break of break_spec
  | Prosody of prosody_attrs * node list
  | Emphasis of emphasis_level * node list
  | SayAs of {interpretAs : say_as_kind, format : string option, text : string}
  | Phoneme of {alphabet : phoneme_alphabet, ph : string, text : string}
  | Sub of {alias : string, text : string}
  | Voice of voice_attrs * node list
```

AST node representing a W3C SSML 1.1 markup construct or text run.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-textnode"></a>`TextNode` | `string` |  |
| <a name="con-paragraph"></a>`Paragraph` | `node list` |  |
| <a name="con-sentence"></a>`Sentence` | `node list` |  |
| <a name="con-break"></a>`Break` | `break_spec` |  |
| <a name="con-prosody"></a>`Prosody` | `prosody_attrs * node list` |  |
| <a name="con-emphasis"></a>`Emphasis` | `emphasis_level * node list` |  |
| <a name="con-sayas"></a>`SayAs` | `{interpretAs : say_as_kind, format : string option, text : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sayas.interpretas"></a>`interpretAs` | `say_as_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sayas.format"></a>`format` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sayas.text"></a>`text` | `string` |  |
| <a name="con-phoneme"></a>`Phoneme` | `{alphabet : phoneme_alphabet, ph : string, text : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-phoneme.alphabet"></a>`alphabet` | `phoneme_alphabet` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-phoneme.ph"></a>`ph` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-phoneme.text"></a>`text` | `string` |  |
| <a name="con-sub"></a>`Sub` | `{alias : string, text : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sub.alias"></a>`alias` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sub.text"></a>`text` | `string` |  |
| <a name="con-voice"></a>`Voice` | `voice_attrs * node list` |  |

### <a name="type-document"></a>`document`

```sml
type document = {
  version : string,
  lang : string option,
  nodes : node list
}
```

Parsed SSML 1.1 root `<speak>` document.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.version"></a>`version` | `string` |  |
| <a name="fld-document.lang"></a>`lang` | `string option` |  |
| <a name="fld-document.nodes"></a>`nodes` | `node list` |  |

### <a name="type-prosody_state"></a>`prosody_state`

```sml
type prosody_state = {
  rate : real,
  pitchSemitones : real,
  pitchHz : real option,
  volumeDb : real,
  emphasis : emphasis_level,
  voice : voice_attrs option
}
```

Effective accumulated prosody state attached to flattened synthesis segments.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prosody_state.rate"></a>`rate` | `real` |  |
| <a name="fld-prosody_state.pitchsemitones"></a>`pitchSemitones` | `real` |  |
| <a name="fld-prosody_state.pitchhz"></a>`pitchHz` | `real option` |  |
| <a name="fld-prosody_state.volumedb"></a>`volumeDb` | `real` |  |
| <a name="fld-prosody_state.emphasis"></a>`emphasis` | `emphasis_level` |  |
| <a name="fld-prosody_state.voice"></a>`voice` | `voice_attrs option` |  |

### <a name="type-segment"></a>`segment`

```sml
datatype segment =
    TextSegment of {text : string, prosody : prosody_state}
  | PhonemeSegment of {phonemes : SpeechPhoneme.phoneme list, prosody : prosody_state}
  | PauseSegment of {durationMs : int}
```

Flattened synthesis item produced by [`flatten`](#val-flatten).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-textsegment"></a>`TextSegment` | `{text : string, prosody : prosody_state}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textsegment.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textsegment.prosody"></a>`prosody` | `prosody_state` |  |
| <a name="con-phonemesegment"></a>`PhonemeSegment` | `{phonemes : SpeechPhoneme.phoneme list, prosody : prosody_state}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-phonemesegment.phonemes"></a>`phonemes` | `SpeechPhoneme.phoneme list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-phonemesegment.prosody"></a>`prosody` | `prosody_state` |  |
| <a name="con-pausesegment"></a>`PauseSegment` | `{durationMs : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pausesegment.durationms"></a>`durationMs` | `int` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> document
```

`parse xml` parses a W3C SSML 1.1 document string under [`SpeechLimits.default`](../sig/SPEECH_LIMITS.md#val-default).

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `SsmlSyntax` or `LimitExceeded`.

**Example** `#lang (SpeechSsml.parse "<speak xml:lang=\"en-US\">Hello</speak>") = SOME "en-US"`

### <a name="val-parsewithlimits"></a>`parseWithLimits`

```sml
val parseWithLimits : SpeechLimits.t -> string -> document
```

`parseWithLimits lim xml` parses an SSML 1.1 document enforcing `lim` bounds.

Rejects entity-expansion bombs and element nesting exceeding `#maxSsmlDepth lim`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `SsmlSyntax`, [`Phoneme`](#con-phoneme), or `LimitExceeded`.

**Example** `List.length (#nodes (SpeechSsml.parseWithLimits SpeechLimits.strict "<speak><s>Hi</s></speak>")) = 1`

### <a name="val-toplaintext"></a>`toPlainText`

```sml
val toPlainText : document -> string
```

`toPlainText doc` extracts spoken plain text (applying `<sub>` aliases and `<say-as>` expansions).

**Example** `SpeechSsml.toPlainText (SpeechSsml.parse "<speak><sub alias=\"World Wide Web\">WWW</sub></speak>") = "World Wide Web"`

### <a name="val-toxml"></a>`toXml`

```sml
val toXml : document -> string
```

`toXml doc` serializes `doc` back to canonical SSML 1.1 XML markup.

**Example** `String.isPrefix "<speak" (SpeechSsml.toXml (SpeechSsml.parse "<speak>hi</speak>"))`

### <a name="val-flatten"></a>`flatten`

```sml
val flatten : document -> segment list
```

`flatten doc` walks `doc` into an ordered list of prosody-annotated text, phoneme, and pause segments.

**Example** `List.length (SpeechSsml.flatten (SpeechSsml.parse "<speak>Hi<break time=\"200ms\"/>there</speak>")) = 3`

## See also

[`SPEECH_ERROR`](../sig/SPEECH_ERROR.md), [`SPEECH_LIMITS`](../sig/SPEECH_LIMITS.md), [`SPEECH_PHONEME`](../sig/SPEECH_PHONEME.md), [`SPEECH_G2P`](../sig/SPEECH_G2P.md), [`SPEECH_TTS`](../sig/SPEECH_TTS.md)

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_ssml\_sig.sml; do not edit.</sub>

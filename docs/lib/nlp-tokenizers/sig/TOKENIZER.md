# signature TOKENIZER

[NLP Tokenizers](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **TOKENIZER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/nlp/tokenizers/tokenizer\_sig.sml](../../../../lib/nlp/tokenizers/tokenizer_sig.sml) |

## Synopsis

```sml
signature TOKENIZER
structure Tokenizer :> TOKENIZER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Tokenizer`](../str/Tokenizer.md) | Full HuggingFace tokenizer.json codec and execution pipeline (docs/plans/lib/nlp.md, M5). | [lib/nlp/tokenizers/tokenizer.sml](../../../../lib/nlp/tokenizers/tokenizer.sml) |

Full HuggingFace tokenizer.json pipeline codec, normalizers, pre-tokenizers,
models, post-processors, decoders, offset alignment, truncation, and padding.

## Interface

<pre>
signature TOKENIZER =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-truncation_strategy">truncation_strategy</a> =
      <a href="#con-longestfirst">LongestFirst</a>
    | <a href="#con-onlyfirst">OnlyFirst</a>
    | <a href="#con-onlysecond">OnlySecond</a>
  datatype <a href="#type-pad_direction">pad_direction</a> =
      <a href="#con-padright">PadRight</a>
    | <a href="#con-padleft">PadLeft</a>
  datatype <a href="#type-split_delimiter_behavior">split_delimiter_behavior</a> =
      <a href="#con-removed">Removed</a>
    | <a href="#con-isolated">Isolated</a>
    | <a href="#con-mergedwithprevious">MergedWithPrevious</a>
    | <a href="#con-mergedwithnext">MergedWithNext</a>
    | <a href="#con-contiguous">Contiguous</a>
  type <a href="#type-truncation_options">truncation_options</a> = {
    <a href="#fld-truncation_options.maxlength">maxLength</a> : int,
    <a href="#fld-truncation_options.strategy">strategy</a> : truncation_strategy,
    <a href="#fld-truncation_options.stride">stride</a> : int
  }
  type <a href="#type-padding_options">padding_options</a> = {
    <a href="#fld-padding_options.direction">direction</a> : pad_direction,
    <a href="#fld-padding_options.padid">padId</a> : int option,
    <a href="#fld-padding_options.padtypeid">padTypeId</a> : int,
    <a href="#fld-padding_options.padtoken">padToken</a> : string option,
    <a href="#fld-padding_options.length">length</a> : int option,
    <a href="#fld-padding_options.padtomultipleof">padToMultipleOf</a> : int option
  }
  type <a href="#type-added_token">added_token</a> = {
    <a href="#fld-added_token.id">id</a> : int,
    <a href="#fld-added_token.content">content</a> : string,
    <a href="#fld-added_token.singleword">singleWord</a> : bool,
    <a href="#fld-added_token.lstrip">lstrip</a> : bool,
    <a href="#fld-added_token.rstrip">rstrip</a> : bool,
    <a href="#fld-added_token.normalized">normalized</a> : bool,
    <a href="#fld-added_token.special">special</a> : bool
  }
  datatype <a href="#type-normalizer">normalizer</a> =
      <a href="#con-normnfc">NormNfc</a>
    | <a href="#con-normnfd">NormNfd</a>
    | <a href="#con-normnfkc">NormNfkc</a>
    | <a href="#con-normnfkd">NormNfkd</a>
    | <a href="#con-normlowercase">NormLowercase</a>
    | <a href="#con-normstrip">NormStrip</a> of {<a href="#fld-normstrip.left">left</a> : bool, <a href="#fld-normstrip.right">right</a> : bool}
    | <a href="#con-normstripaccents">NormStripAccents</a>
    | <a href="#con-normreplace">NormReplace</a> of {<a href="#fld-normreplace.pattern">pattern</a> : string, <a href="#fld-normreplace.isregex">isRegex</a> : bool, <a href="#fld-normreplace.content">content</a> : string}
    | <a href="#con-normbert">NormBert</a> of {
        <a href="#fld-normbert.cleantext">cleanText</a> : bool,
        <a href="#fld-normbert.handlechinesechars">handleChineseChars</a> : bool,
        <a href="#fld-normbert.stripaccents">stripAccents</a> : bool option,
        <a href="#fld-normbert.lowercase">lowercase</a> : bool
      }
    | <a href="#con-normprecompiled">NormPrecompiled</a> of Word8Vector.vector
    | <a href="#con-normbytelevel">NormByteLevel</a>
    | <a href="#con-normprepend">NormPrepend</a> of string
    | <a href="#con-normsequence">NormSequence</a> of normalizer list
  datatype <a href="#type-pre_tokenizer">pre_tokenizer</a> =
      <a href="#con-prebytelevel">PreByteLevel</a> of {<a href="#fld-prebytelevel.addprefixspace">addPrefixSpace</a> : bool, <a href="#fld-prebytelevel.trimoffsets">trimOffsets</a> : bool, <a href="#fld-prebytelevel.useregex">useRegex</a> : bool}
    | <a href="#con-premetaspace">PreMetaspace</a> of {<a href="#fld-premetaspace.replacement">replacement</a> : string, <a href="#fld-premetaspace.prependscheme">prependScheme</a> : string, <a href="#fld-premetaspace.split">split</a> : bool}
    | <a href="#con-prewhitespace">PreWhitespace</a>
    | <a href="#con-prewhitespacesplit">PreWhitespaceSplit</a>
    | <a href="#con-prepunctuation">PrePunctuation</a> of split_delimiter_behavior
    | <a href="#con-predigits">PreDigits</a> of {<a href="#fld-predigits.individualdigits">individualDigits</a> : bool}
    | <a href="#con-prebert">PreBert</a>
    | <a href="#con-presplit">PreSplit</a> of {
        <a href="#fld-presplit.pattern">pattern</a> : string,
        <a href="#fld-presplit.isregex">isRegex</a> : bool,
        <a href="#fld-presplit.behavior">behavior</a> : split_delimiter_behavior,
        <a href="#fld-presplit.invert">invert</a> : bool
      }
    | <a href="#con-preunicodescripts">PreUnicodeScripts</a>
    | <a href="#con-presequence">PreSequence</a> of pre_tokenizer list
  datatype <a href="#type-model">model</a> =
      <a href="#con-modelbpe">ModelBpe</a> of BpeTokenizer.bpe_model
    | <a href="#con-modelwordpiece">ModelWordPiece</a> of BpeTokenizer.wordpiece_model
    | <a href="#con-modelunigram">ModelUnigram</a> of {
        <a href="#fld-modelunigram.vocab">vocab</a> : (string * real) vector,
        <a href="#fld-modelunigram.unkid">unkId</a> : int option,
        <a href="#fld-modelunigram.bytefallback">byteFallback</a> : bool
      }
    | <a href="#con-modelwordlevel">ModelWordLevel</a> of {
        <a href="#fld-modelwordlevel.vocab">vocab</a> : (string * int) list,
        <a href="#fld-modelwordlevel.unktoken">unkToken</a> : string
      }
  datatype <a href="#type-template_piece">template_piece</a> =
      <a href="#con-tplsequence">TplSequence</a> of {<a href="#fld-tplsequence.id">id</a> : string, <a href="#fld-tplsequence.typeid">typeId</a> : int}
    | <a href="#con-tplspecialtoken">TplSpecialToken</a> of {<a href="#fld-tplspecialtoken.id">id</a> : string, <a href="#fld-tplspecialtoken.typeid">typeId</a> : int}
  datatype <a href="#type-post_processor">post_processor</a> =
      <a href="#con-posttemplate">PostTemplate</a> of {
        <a href="#fld-posttemplate.single">single</a> : template_piece list,
        <a href="#fld-posttemplate.pair">pair</a> : template_piece list,
        <a href="#fld-posttemplate.specialtokens">specialTokens</a> : {id : string, ids : int list, tokens : string list} list
      }
    | <a href="#con-postbert">PostBert</a> of {<a href="#fld-postbert.sep">sep</a> : string * int, <a href="#fld-postbert.cls">cls</a> : string * int}
    | <a href="#con-postroberta">PostRoberta</a> of {
        <a href="#fld-postroberta.sep">sep</a> : string * int,
        <a href="#fld-postroberta.cls">cls</a> : string * int,
        <a href="#fld-postroberta.trimoffsets">trimOffsets</a> : bool,
        <a href="#fld-postroberta.addprefixspace">addPrefixSpace</a> : bool
      }
    | <a href="#con-postbytelevel">PostByteLevel</a> of {<a href="#fld-postbytelevel.trimoffsets">trimOffsets</a> : bool}
    | <a href="#con-postsequence">PostSequence</a> of post_processor list
  datatype <a href="#type-decoder">decoder</a> =
      <a href="#con-decbytelevel">DecByteLevel</a>
    | <a href="#con-decbpe">DecBpe</a> of {<a href="#fld-decbpe.suffix">suffix</a> : string}
    | <a href="#con-decwordpiece">DecWordPiece</a> of {<a href="#fld-decwordpiece.prefix">prefix</a> : string, <a href="#fld-decwordpiece.cleanup">cleanup</a> : bool}
    | <a href="#con-decmetaspace">DecMetaspace</a> of {<a href="#fld-decmetaspace.replacement">replacement</a> : string, <a href="#fld-decmetaspace.prependscheme">prependScheme</a> : string, <a href="#fld-decmetaspace.split">split</a> : bool}
    | <a href="#con-decbytefallback">DecByteFallback</a>
    | <a href="#con-decctc">DecCtc</a> of {<a href="#fld-decctc.padtoken">padToken</a> : string, <a href="#fld-decctc.worddelimitertoken">wordDelimiterToken</a> : string, <a href="#fld-decctc.cleanup">cleanup</a> : bool}
    | <a href="#con-decfuse">DecFuse</a>
    | <a href="#con-decstrip">DecStrip</a> of {<a href="#fld-decstrip.content">content</a> : string, <a href="#fld-decstrip.startcount">startCount</a> : int, <a href="#fld-decstrip.stopcount">stopCount</a> : int}
    | <a href="#con-decreplace">DecReplace</a> of {<a href="#fld-decreplace.pattern">pattern</a> : string, <a href="#fld-decreplace.isregex">isRegex</a> : bool, <a href="#fld-decreplace.content">content</a> : string}
    | <a href="#con-decsequence">DecSequence</a> of decoder list
  type <a href="#type-encoding">encoding</a>
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.addspecialtokens">addSpecialTokens</a> : bool,
    <a href="#fld-encode_options.truncation">truncation</a> : truncation_options option,
    <a href="#fld-encode_options.padding">padding</a> : padding_options option
  }
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  val <a href="#val-fromparts">fromParts</a> : NlpLimits.t -&gt; {
    <a href="#fld-fromparts.normalizer">normalizer</a> : normalizer option,
    <a href="#fld-fromparts.pretokenizer">preTokenizer</a> : pre_tokenizer option,
    <a href="#fld-fromparts.model">model</a> : model,
    <a href="#fld-fromparts.postprocessor">postProcessor</a> : post_processor option,
    <a href="#fld-fromparts.decoder">decoder</a> : decoder option,
    <a href="#fld-fromparts.addedtokens">addedTokens</a> : added_token list,
    <a href="#fld-fromparts.truncation">truncation</a> : truncation_options option,
    <a href="#fld-fromparts.padding">padding</a> : padding_options option
  } -&gt; t
  val <a href="#val-fromjsonstring">fromJsonString</a> : NlpLimits.t -&gt; string -&gt; t
  val <a href="#val-fromjsonfile">fromJsonFile</a> : NlpLimits.t -&gt; string -&gt; t
  val <a href="#val-tojsonstring">toJsonString</a> : t -&gt; string
  val <a href="#val-vocabsize">vocabSize</a> : t -&gt; int
  val <a href="#val-tokentoid">tokenToId</a> : t * string -&gt; int option
  val <a href="#val-idtotoken">idToToken</a> : t * int -&gt; string option
  val <a href="#val-withtruncation">withTruncation</a> : t * truncation_options option -&gt; t
  val <a href="#val-withpadding">withPadding</a> : t * padding_options option -&gt; t
  val <a href="#val-encode">encode</a> : t * encode_options -&gt; string -&gt; encoding
  val <a href="#val-encodepair">encodePair</a> : t * encode_options -&gt; string * string -&gt; encoding
  val <a href="#val-encodebatch">encodeBatch</a> : t * encode_options -&gt; string list -&gt; encoding list
  val <a href="#val-encodepairbatch">encodePairBatch</a> : t * encode_options -&gt; (string * string) list -&gt; encoding list
  val <a href="#val-decode">decode</a> : t * {<a href="#fld-decode.skipspecialtokens">skipSpecialTokens</a> : bool} -&gt; int list -&gt; string
  val <a href="#val-decodebatch">decodeBatch</a> : t * {<a href="#fld-decodebatch.skipspecialtokens">skipSpecialTokens</a> : bool} -&gt; int list list -&gt; string list
  val <a href="#val-encodinglength">encodingLength</a> : encoding -&gt; int
  val <a href="#val-ids">ids</a> : encoding -&gt; int vector
  val <a href="#val-tokens">tokens</a> : encoding -&gt; string vector
  val <a href="#val-offsets">offsets</a> : encoding -&gt; NlpSpan.byte_span vector
  val <a href="#val-typeids">typeIds</a> : encoding -&gt; int vector
  val <a href="#val-attentionmask">attentionMask</a> : encoding -&gt; int vector
  val <a href="#val-specialtokensmask">specialTokensMask</a> : encoding -&gt; int vector
  val <a href="#val-wordids">wordIds</a> : encoding -&gt; int option vector
  val <a href="#val-sequenceids">sequenceIds</a> : encoding -&gt; int option vector
  val <a href="#val-overflowing">overflowing</a> : encoding -&gt; encoding list
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Compiled HuggingFace-compatible tokenization pipeline.

### <a name="type-truncation_strategy"></a>`truncation_strategy`

```sml
datatype truncation_strategy =
    LongestFirst
  | OnlyFirst
  | OnlySecond
```

Strategy for truncating sequence pairs or single sequences to `maxLength`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-longestfirst"></a>`LongestFirst` |  |  |
| <a name="con-onlyfirst"></a>`OnlyFirst` |  |  |
| <a name="con-onlysecond"></a>`OnlySecond` |  |  |

### <a name="type-pad_direction"></a>`pad_direction`

```sml
datatype pad_direction =
    PadRight
  | PadLeft
```

Direction in which padding tokens are added to reach target length.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-padright"></a>`PadRight` |  |  |
| <a name="con-padleft"></a>`PadLeft` |  |  |

### <a name="type-split_delimiter_behavior"></a>`split_delimiter_behavior`

```sml
datatype split_delimiter_behavior =
    Removed
  | Isolated
  | MergedWithPrevious
  | MergedWithNext
  | Contiguous
```

How delimiter matches are retained or dropped by [`PreSplit`](#con-presplit) and [`PrePunctuation`](#con-prepunctuation).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-removed"></a>`Removed` |  |  |
| <a name="con-isolated"></a>`Isolated` |  |  |
| <a name="con-mergedwithprevious"></a>`MergedWithPrevious` |  |  |
| <a name="con-mergedwithnext"></a>`MergedWithNext` |  |  |
| <a name="con-contiguous"></a>`Contiguous` |  |  |

### <a name="type-truncation_options"></a>`truncation_options`

```sml
type truncation_options = {
  maxLength : int,
  strategy : truncation_strategy,
  stride : int
}
```

Sequence truncation and stride configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-truncation_options.maxlength"></a>`maxLength` | `int` |  |
| <a name="fld-truncation_options.strategy"></a>`strategy` | `truncation_strategy` |  |
| <a name="fld-truncation_options.stride"></a>`stride` | `int` |  |

### <a name="type-padding_options"></a>`padding_options`

```sml
type padding_options = {
  direction : pad_direction,
  padId : int option,
  padTypeId : int,
  padToken : string option,
  length : int option,
  padToMultipleOf : int option
}
```

Sequence padding configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-padding_options.direction"></a>`direction` | `pad_direction` |  |
| <a name="fld-padding_options.padid"></a>`padId` | `int option` |  |
| <a name="fld-padding_options.padtypeid"></a>`padTypeId` | `int` |  |
| <a name="fld-padding_options.padtoken"></a>`padToken` | `string option` |  |
| <a name="fld-padding_options.length"></a>`length` | `int option` |  |
| <a name="fld-padding_options.padtomultipleof"></a>`padToMultipleOf` | `int option` |  |

### <a name="type-added_token"></a>`added_token`

```sml
type added_token = {
  id : int,
  content : string,
  singleWord : bool,
  lstrip : bool,
  rstrip : bool,
  normalized : bool,
  special : bool
}
```

Special or user-added vocabulary token matched before or after normalization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-added_token.id"></a>`id` | `int` |  |
| <a name="fld-added_token.content"></a>`content` | `string` |  |
| <a name="fld-added_token.singleword"></a>`singleWord` | `bool` |  |
| <a name="fld-added_token.lstrip"></a>`lstrip` | `bool` |  |
| <a name="fld-added_token.rstrip"></a>`rstrip` | `bool` |  |
| <a name="fld-added_token.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-added_token.special"></a>`special` | `bool` |  |

### <a name="type-normalizer"></a>`normalizer`

```sml
datatype normalizer =
    NormNfc
  | NormNfd
  | NormNfkc
  | NormNfkd
  | NormLowercase
  | NormStrip of {left : bool, right : bool}
  | NormStripAccents
  | NormReplace of {pattern : string, isRegex : bool, content : string}
  | NormBert of {
      cleanText : bool,
      handleChineseChars : bool,
      stripAccents : bool option,
      lowercase : bool
    }
  | NormPrecompiled of Word8Vector.vector
  | NormByteLevel
  | NormPrepend of string
  | NormSequence of normalizer list
```

Normalizer stages preserving piecewise byte-offset alignment to original UTF-8 text.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-normnfc"></a>`NormNfc` |  |  |
| <a name="con-normnfd"></a>`NormNfd` |  |  |
| <a name="con-normnfkc"></a>`NormNfkc` |  |  |
| <a name="con-normnfkd"></a>`NormNfkd` |  |  |
| <a name="con-normlowercase"></a>`NormLowercase` |  |  |
| <a name="con-normstrip"></a>`NormStrip` | `{left : bool, right : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-normstrip.left"></a>`left` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-normstrip.right"></a>`right` | `bool` |  |
| <a name="con-normstripaccents"></a>`NormStripAccents` |  |  |
| <a name="con-normreplace"></a>`NormReplace` | `{pattern : string, isRegex : bool, content : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-normreplace.pattern"></a>`pattern` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-normreplace.isregex"></a>`isRegex` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-normreplace.content"></a>`content` | `string` |  |
| <a name="con-normbert"></a>`NormBert` | `{ cleanText : bool, handleChineseChars : bool, stripAccents : bool option, lowercase : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-normbert.cleantext"></a>`cleanText` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-normbert.handlechinesechars"></a>`handleChineseChars` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-normbert.stripaccents"></a>`stripAccents` | `bool option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-normbert.lowercase"></a>`lowercase` | `bool` |  |
| <a name="con-normprecompiled"></a>`NormPrecompiled` | `Word8Vector.vector` |  |
| <a name="con-normbytelevel"></a>`NormByteLevel` |  |  |
| <a name="con-normprepend"></a>`NormPrepend` | `string` |  |
| <a name="con-normsequence"></a>`NormSequence` | `normalizer list` |  |

### <a name="type-pre_tokenizer"></a>`pre_tokenizer`

```sml
datatype pre_tokenizer =
    PreByteLevel of {addPrefixSpace : bool, trimOffsets : bool, useRegex : bool}
  | PreMetaspace of {replacement : string, prependScheme : string, split : bool}
  | PreWhitespace
  | PreWhitespaceSplit
  | PrePunctuation of split_delimiter_behavior
  | PreDigits of {individualDigits : bool}
  | PreBert
  | PreSplit of {
      pattern : string,
      isRegex : bool,
      behavior : split_delimiter_behavior,
      invert : bool
    }
  | PreUnicodeScripts
  | PreSequence of pre_tokenizer list
```

Pre-tokenizer stages splitting normalized text into words with original byte spans.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-prebytelevel"></a>`PreByteLevel` | `{addPrefixSpace : bool, trimOffsets : bool, useRegex : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-prebytelevel.addprefixspace"></a>`addPrefixSpace` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-prebytelevel.trimoffsets"></a>`trimOffsets` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-prebytelevel.useregex"></a>`useRegex` | `bool` |  |
| <a name="con-premetaspace"></a>`PreMetaspace` | `{replacement : string, prependScheme : string, split : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-premetaspace.replacement"></a>`replacement` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-premetaspace.prependscheme"></a>`prependScheme` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-premetaspace.split"></a>`split` | `bool` |  |
| <a name="con-prewhitespace"></a>`PreWhitespace` |  |  |
| <a name="con-prewhitespacesplit"></a>`PreWhitespaceSplit` |  |  |
| <a name="con-prepunctuation"></a>`PrePunctuation` | `split_delimiter_behavior` |  |
| <a name="con-predigits"></a>`PreDigits` | `{individualDigits : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-predigits.individualdigits"></a>`individualDigits` | `bool` |  |
| <a name="con-prebert"></a>`PreBert` |  |  |
| <a name="con-presplit"></a>`PreSplit` | `{ pattern : string, isRegex : bool, behavior : split_delimiter_behavior, invert : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-presplit.pattern"></a>`pattern` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-presplit.isregex"></a>`isRegex` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-presplit.behavior"></a>`behavior` | `split_delimiter_behavior` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-presplit.invert"></a>`invert` | `bool` |  |
| <a name="con-preunicodescripts"></a>`PreUnicodeScripts` |  |  |
| <a name="con-presequence"></a>`PreSequence` | `pre_tokenizer list` |  |

### <a name="type-model"></a>`model`

```sml
datatype model =
    ModelBpe of BpeTokenizer.bpe_model
  | ModelWordPiece of BpeTokenizer.wordpiece_model
  | ModelUnigram of {
      vocab : (string * real) vector,
      unkId : int option,
      byteFallback : bool
    }
  | ModelWordLevel of {
      vocab : (string * int) list,
      unkToken : string
    }
```

Subword or word-level tokenization model backing a [`Tokenizer.t`](#type-t).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-modelbpe"></a>`ModelBpe` | `BpeTokenizer.bpe_model` |  |
| <a name="con-modelwordpiece"></a>`ModelWordPiece` | `BpeTokenizer.wordpiece_model` |  |
| <a name="con-modelunigram"></a>`ModelUnigram` | `{ vocab : (string * real) vector, unkId : int option, byteFallback : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-modelunigram.vocab"></a>`vocab` | `(string * real) vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-modelunigram.unkid"></a>`unkId` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-modelunigram.bytefallback"></a>`byteFallback` | `bool` |  |
| <a name="con-modelwordlevel"></a>`ModelWordLevel` | `{ vocab : (string * int) list, unkToken : string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-modelwordlevel.vocab"></a>`vocab` | `(string * int) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-modelwordlevel.unktoken"></a>`unkToken` | `string` |  |

### <a name="type-template_piece"></a>`template_piece`

```sml
datatype template_piece =
    TplSequence of {id : string, typeId : int}
  | TplSpecialToken of {id : string, typeId : int}
```

Template element used by [`PostTemplate`](#con-posttemplate) for single and pair sequence layouts.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tplsequence"></a>`TplSequence` | `{id : string, typeId : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tplsequence.id"></a>`id` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tplsequence.typeid"></a>`typeId` | `int` |  |
| <a name="con-tplspecialtoken"></a>`TplSpecialToken` | `{id : string, typeId : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tplspecialtoken.id"></a>`id` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tplspecialtoken.typeid"></a>`typeId` | `int` |  |

### <a name="type-post_processor"></a>`post_processor`

```sml
datatype post_processor =
    PostTemplate of {
      single : template_piece list,
      pair : template_piece list,
      specialTokens : {id : string, ids : int list, tokens : string list} list
    }
  | PostBert of {sep : string * int, cls : string * int}
  | PostRoberta of {
      sep : string * int,
      cls : string * int,
      trimOffsets : bool,
      addPrefixSpace : bool
    }
  | PostByteLevel of {trimOffsets : bool}
  | PostSequence of post_processor list
```

Post-processor stages inserting special tokens and assigning token type IDs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-posttemplate"></a>`PostTemplate` | `{ single : template_piece list, pair : template_piece list, specialTokens : {id : string, ids : int list, tokens : string list} list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-posttemplate.single"></a>`single` | `template_piece list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-posttemplate.pair"></a>`pair` | `template_piece list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-posttemplate.specialtokens"></a>`specialTokens` | `{id : string, ids : int list, tokens : string list} list` |  |
| <a name="con-postbert"></a>`PostBert` | `{sep : string * int, cls : string * int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-postbert.sep"></a>`sep` | `string * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-postbert.cls"></a>`cls` | `string * int` |  |
| <a name="con-postroberta"></a>`PostRoberta` | `{ sep : string * int, cls : string * int, trimOffsets : bool, addPrefixSpace : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-postroberta.sep"></a>`sep` | `string * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-postroberta.cls"></a>`cls` | `string * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-postroberta.trimoffsets"></a>`trimOffsets` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-postroberta.addprefixspace"></a>`addPrefixSpace` | `bool` |  |
| <a name="con-postbytelevel"></a>`PostByteLevel` | `{trimOffsets : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-postbytelevel.trimoffsets"></a>`trimOffsets` | `bool` |  |
| <a name="con-postsequence"></a>`PostSequence` | `post_processor list` |  |

### <a name="type-decoder"></a>`decoder`

```sml
datatype decoder =
    DecByteLevel
  | DecBpe of {suffix : string}
  | DecWordPiece of {prefix : string, cleanup : bool}
  | DecMetaspace of {replacement : string, prependScheme : string, split : bool}
  | DecByteFallback
  | DecCtc of {padToken : string, wordDelimiterToken : string, cleanup : bool}
  | DecFuse
  | DecStrip of {content : string, startCount : int, stopCount : int}
  | DecReplace of {pattern : string, isRegex : bool, content : string}
  | DecSequence of decoder list
```

Decoder stages reconstructing text from decoded subword token strings.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-decbytelevel"></a>`DecByteLevel` |  |  |
| <a name="con-decbpe"></a>`DecBpe` | `{suffix : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decbpe.suffix"></a>`suffix` | `string` |  |
| <a name="con-decwordpiece"></a>`DecWordPiece` | `{prefix : string, cleanup : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decwordpiece.prefix"></a>`prefix` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decwordpiece.cleanup"></a>`cleanup` | `bool` |  |
| <a name="con-decmetaspace"></a>`DecMetaspace` | `{replacement : string, prependScheme : string, split : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decmetaspace.replacement"></a>`replacement` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decmetaspace.prependscheme"></a>`prependScheme` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decmetaspace.split"></a>`split` | `bool` |  |
| <a name="con-decbytefallback"></a>`DecByteFallback` |  |  |
| <a name="con-decctc"></a>`DecCtc` | `{padToken : string, wordDelimiterToken : string, cleanup : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decctc.padtoken"></a>`padToken` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decctc.worddelimitertoken"></a>`wordDelimiterToken` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decctc.cleanup"></a>`cleanup` | `bool` |  |
| <a name="con-decfuse"></a>`DecFuse` |  |  |
| <a name="con-decstrip"></a>`DecStrip` | `{content : string, startCount : int, stopCount : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decstrip.content"></a>`content` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decstrip.startcount"></a>`startCount` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decstrip.stopcount"></a>`stopCount` | `int` |  |
| <a name="con-decreplace"></a>`DecReplace` | `{pattern : string, isRegex : bool, content : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decreplace.pattern"></a>`pattern` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decreplace.isregex"></a>`isRegex` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-decreplace.content"></a>`content` | `string` |  |
| <a name="con-decsequence"></a>`DecSequence` | `decoder list` |  |

### <a name="type-encoding"></a>`encoding`

```sml
type encoding
```

Immutable encoding output containing token IDs, offsets, masks, and overflowing chunks.

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  addSpecialTokens : bool,
  truncation : truncation_options option,
  padding : padding_options option
}
```

Options controlling special tokens, truncation, and padding during encoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.addspecialtokens"></a>`addSpecialTokens` | `bool` |  |
| <a name="fld-encode_options.truncation"></a>`truncation` | `truncation_options option` |  |
| <a name="fld-encode_options.padding"></a>`padding` | `padding_options option` |  |

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default encoding options: add special tokens with no runtime truncation or padding override.

**Example** `#addSpecialTokens Tokenizer.defaultEncodeOptions`

### <a name="val-fromparts"></a>`fromParts`

```sml
val fromParts : NlpLimits.t -> {
  normalizer : normalizer option,
  preTokenizer : pre_tokenizer option,
  model : model,
  postProcessor : post_processor option,
  decoder : decoder option,
  addedTokens : added_token list,
  truncation : truncation_options option,
  padding : padding_options option
} -> t
```

`fromParts limits parts` constructs a tokenizer pipeline programmatically from `parts`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `LimitExceeded`, [`Regex`](../../regex/str/Regex.md), `Format`, or `Vocab` on invalid parts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromparts.normalizer"></a>`normalizer` | `normalizer option` |  |
| <a name="fld-fromparts.pretokenizer"></a>`preTokenizer` | `pre_tokenizer option` |  |
| <a name="fld-fromparts.model"></a>`model` | `model` |  |
| <a name="fld-fromparts.postprocessor"></a>`postProcessor` | `post_processor option` |  |
| <a name="fld-fromparts.decoder"></a>`decoder` | `decoder option` |  |
| <a name="fld-fromparts.addedtokens"></a>`addedTokens` | `added_token list` |  |
| <a name="fld-fromparts.truncation"></a>`truncation` | `truncation_options option` |  |
| <a name="fld-fromparts.padding"></a>`padding` | `padding_options option` |  |

### <a name="val-fromjsonstring"></a>`fromJsonString`

```sml
val fromJsonString : NlpLimits.t -> string -> t
```

`fromJsonString limits jsonStr` parses a HuggingFace tokenizer.json string under `limits`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `LimitExceeded`, `Format`, [`Regex`](../../regex/str/Regex.md), or `Vocab` on invalid JSON.

### <a name="val-fromjsonfile"></a>`fromJsonFile`

```sml
val fromJsonFile : NlpLimits.t -> string -> t
```

`fromJsonFile limits path` reads and parses a HuggingFace tokenizer.json file under `limits`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) on I/O limits, malformed JSON, or invalid pipeline components.

### <a name="val-tojsonstring"></a>`toJsonString`

```sml
val toJsonString : t -> string
```

`toJsonString tok` serializes `tok` as canonical HuggingFace tokenizer.json text.

### <a name="val-vocabsize"></a>`vocabSize`

```sml
val vocabSize : t -> int
```

`vocabSize tok` returns the total number of distinct token IDs in `tok` including added tokens.

### <a name="val-tokentoid"></a>`tokenToId`

```sml
val tokenToId : t * string -> int option
```

`tokenToId (tok, s)` returns `SOME id` if `s` is in `tok`'s vocabulary or added tokens, or `NONE`.

### <a name="val-idtotoken"></a>`idToToken`

```sml
val idToToken : t * int -> string option
```

`idToToken (tok, id)` returns `SOME s` if `id` is in `tok`'s vocabulary or added tokens, or `NONE`.

### <a name="val-withtruncation"></a>`withTruncation`

```sml
val withTruncation : t * truncation_options option -> t
```

`withTruncation (tok, trunc)` returns a copy of `tok` with default truncation set to `trunc`.

### <a name="val-withpadding"></a>`withPadding`

```sml
val withPadding : t * padding_options option -> t
```

`withPadding (tok, pad)` returns a copy of `tok` with default padding set to `pad`.

### <a name="val-encode"></a>`encode`

```sml
val encode : t * encode_options -> string -> encoding
```

`encode (tok, opts) s` tokenizes `s` through the full pipeline with offsets, masks, and options.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) on limit, regex, vocabulary, or truncation errors.

### <a name="val-encodepair"></a>`encodePair`

```sml
val encodePair : t * encode_options -> string * string -> encoding
```

`encodePair (tok, opts) (s1, s2)` tokenizes sequence pair `(s1, s2)` with post-processing.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) on limit, regex, vocabulary, or truncation errors.

### <a name="val-encodebatch"></a>`encodeBatch`

```sml
val encodeBatch : t * encode_options -> string list -> encoding list
```

`encodeBatch (tok, opts) xs` encodes every string in `xs` and applies batch-level padding.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) on limit, regex, vocabulary, or truncation errors.

### <a name="val-encodepairbatch"></a>`encodePairBatch`

```sml
val encodePairBatch : t * encode_options -> (string * string) list -> encoding list
```

`encodePairBatch (tok, opts) pairs` encodes every pair in `pairs` with batch-level padding.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) on limit, regex, vocabulary, or truncation errors.

### <a name="val-decode"></a>`decode`

```sml
val decode : t * {skipSpecialTokens : bool} -> int list -> string
```

`decode (tok, {skipSpecialTokens}) ids` decodes token IDs back to text via `tok`'s decoder.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` if an ID is unknown in `tok`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode.skipspecialtokens"></a>`skipSpecialTokens` | `bool` |  |

### <a name="val-decodebatch"></a>`decodeBatch`

```sml
val decodeBatch : t * {skipSpecialTokens : bool} -> int list list -> string list
```

`decodeBatch (tok, opts) batch` decodes each token ID list in `batch` to text.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` if any ID is unknown in `tok`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodebatch.skipspecialtokens"></a>`skipSpecialTokens` | `bool` |  |

### <a name="val-encodinglength"></a>`encodingLength`

```sml
val encodingLength : encoding -> int
```

`encodingLength enc` returns the number of tokens in `enc`.

### <a name="val-ids"></a>`ids`

```sml
val ids : encoding -> int vector
```

`ids enc` returns the token ID vector of `enc`.

### <a name="val-tokens"></a>`tokens`

```sml
val tokens : encoding -> string vector
```

`tokens enc` returns the subword token string vector of `enc`.

### <a name="val-offsets"></a>`offsets`

```sml
val offsets : encoding -> NlpSpan.byte_span vector
```

`offsets enc` returns the 0-based original UTF-8 byte spans aligned to each token in `enc`.

### <a name="val-typeids"></a>`typeIds`

```sml
val typeIds : encoding -> int vector
```

`typeIds enc` returns the segment/token type ID vector of `enc`.

### <a name="val-attentionmask"></a>`attentionMask`

```sml
val attentionMask : encoding -> int vector
```

`attentionMask enc` returns `1` for content/special tokens and `0` for padding tokens.

### <a name="val-specialtokensmask"></a>`specialTokensMask`

```sml
val specialTokensMask : encoding -> int vector
```

`specialTokensMask enc` returns `1` for special or padding tokens and `0` for regular tokens.

### <a name="val-wordids"></a>`wordIds`

```sml
val wordIds : encoding -> int option vector
```

`wordIds enc` returns the 0-based pre-tokenized word index for each regular token, or `NONE`.

### <a name="val-sequenceids"></a>`sequenceIds`

```sml
val sequenceIds : encoding -> int option vector
```

`sequenceIds enc` returns `SOME 0` / `SOME 1` for sequence A/B tokens, or `NONE` for special/pad.

### <a name="val-overflowing"></a>`overflowing`

```sml
val overflowing : encoding -> encoding list
```

`overflowing enc` returns any overflow chunks produced when truncation with `stride > 0` ran.

## See also

[`BPE_TOKENIZER`](../sig/BPE_TOKENIZER.md), `NLP_SPAN`, `NLP_LIMITS`, `NLP_ERROR`

---

<sub>Generated by runedoc from lib/nlp/tokenizers/tokenizer\_sig.sml; do not edit.</sub>

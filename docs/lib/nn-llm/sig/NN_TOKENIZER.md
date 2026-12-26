# signature NN_TOKENIZER

[Quantized GGUF &amp; LLM Inference](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_TOKENIZER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/nn/llm/nn\_tokenizer\_sig.sml](../../../../lib/nn/llm/nn_tokenizer_sig.sml) |

## Synopsis

```sml
signature NN_TOKENIZER
structure NnTokenizer :> NN_TOKENIZER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnTokenizer`](../str/NnTokenizer.md) | Pure Standard ML LLM tokenizer adapter over `lib/nlp/tokenizers` (`Tokenizer`, `BpeTokenizer`, `Tiktoken`, `TokenizerStream`), adding GGUF tokenizer metadata loading and chat-template formatting while fixing full Unicode NFKC (`Normalize.nfkc`) and HuggingFace `pre_tokenizer` / `Split` regex support. | [lib/nn/llm/nn\_tokenizer.sml](../../../../lib/nn/llm/nn_tokenizer.sml) |

Pure Standard ML self-contained LLM tokenizer supporting Byte-Level BPE,
SentencePiece BPE, SentencePiece Unigram Viterbi, and WordPiece, loaded from
GGUF metadata or HuggingFace tokenizer.json.

External equivalents: HuggingFace `tokenizers`, `sentencepiece`, `tiktoken`,
llama.cpp `llama_vocab`.

## Contents

[Loaders](#loaders) &middot;
[Inspection &amp; Vocabulary Queries](#inspection--vocabulary-queries) &middot;
[Encoding &amp; Decoding](#encoding--decoding) &middot;
[Incremental UTF-8-Safe Streaming Decode](#incremental-utf-8-safe-streaming-decode) &middot;
[Chat Templates](#chat-templates)

## Interface

<pre>
signature NN_TOKENIZER =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-model_kind">model_kind</a> =
      <a href="#con-bytebpe">ByteBpe</a>
    | <a href="#con-spmbpe">SpmBpe</a>
    | <a href="#con-unigram">Unigram</a>
    | <a href="#con-wordpiece">WordPiece</a>
  datatype <a href="#type-chat_template">chat_template</a> =
      <a href="#con-chatml">ChatML</a>
    | <a href="#con-llama3">Llama3</a>
    | <a href="#con-llama2">Llama2</a>
    | <a href="#con-gemma">Gemma</a>
    | <a href="#con-mistral">Mistral</a>
    | <a href="#con-plain">Plain</a>
  type <a href="#type-chat_message">chat_message</a> = {
    <a href="#fld-chat_message.role">role</a> : string,
    <a href="#fld-chat_message.content">content</a> : string
  }
  type <a href="#type-stream_decoder">stream_decoder</a>
  val <a href="#val-fromgguf">fromGguf</a> : NnLimits.limits -&gt; Gguf.header -&gt; t
  val <a href="#val-fromhfjson">fromHfJson</a> : NnLimits.limits -&gt; string -&gt; t
  val <a href="#val-fromhffile">fromHfFile</a> : NnLimits.limits -&gt; string -&gt; t
  val <a href="#val-modelkind">modelKind</a> : t -&gt; model_kind
  val <a href="#val-vocabsize">vocabSize</a> : t -&gt; int
  val <a href="#val-bosid">bosId</a> : t -&gt; int option
  val <a href="#val-eosid">eosId</a> : t -&gt; int option
  val <a href="#val-padid">padId</a> : t -&gt; int option
  val <a href="#val-unkid">unkId</a> : t -&gt; int option
  val <a href="#val-addbosdefault">addBosDefault</a> : t -&gt; bool
  val <a href="#val-addeosdefault">addEosDefault</a> : t -&gt; bool
  val <a href="#val-chattemplate">chatTemplate</a> : t -&gt; string option
  val <a href="#val-idtotoken">idToToken</a> : t -&gt; int -&gt; string option
  val <a href="#val-tokentoid">tokenToId</a> : t -&gt; string -&gt; int option
  val <a href="#val-isspecialtoken">isSpecialToken</a> : t -&gt; int -&gt; bool
  val <a href="#val-encode">encode</a> : {<a href="#fld-encode.addbos">addBos</a> : bool, <a href="#fld-encode.addeos">addEos</a> : bool} -&gt; t -&gt; string -&gt; int list
  val <a href="#val-decode">decode</a> : {<a href="#fld-decode.skipspecial">skipSpecial</a> : bool} -&gt; t -&gt; int list -&gt; string
  val <a href="#val-newstream">newStream</a> : {<a href="#fld-newstream.skipspecial">skipSpecial</a> : bool} -&gt; t -&gt; stream_decoder
  val <a href="#val-feedtoken">feedToken</a> : stream_decoder * int -&gt; string * stream_decoder
  val <a href="#val-flushstream">flushStream</a> : stream_decoder -&gt; string
  val <a href="#val-applychattemplate">applyChatTemplate</a> : chat_template -&gt; chat_message list -&gt; string
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable compiled tokenizer containing vocabulary, merges/scores, and normalization rules.

### <a name="type-model_kind"></a>`model_kind`

```sml
datatype model_kind =
    ByteBpe
  | SpmBpe
  | Unigram
  | WordPiece
```

Tokenization algorithm family.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bytebpe"></a>`ByteBpe` |  | GPT-2 / Llama-3 / Qwen2 / Phi-3 byte-level BPE. |
| <a name="con-spmbpe"></a>`SpmBpe` |  | SentencePiece BPE with metaspace and byte fallback. |
| <a name="con-unigram"></a>`Unigram` |  | SentencePiece Unigram with exact Viterbi dynamic programming. |
| <a name="con-wordpiece"></a>`WordPiece` |  | BERT greedy longest-prefix subword tokenizer. |

### <a name="type-chat_template"></a>`chat_template`

```sml
datatype chat_template =
    ChatML
  | Llama3
  | Llama2
  | Gemma
  | Mistral
  | Plain
```

Built-in chat conversation prompt formatting template.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-chatml"></a>`ChatML` |  | `<\|im_start\|>role\ncontent<\|im_end\|>` template (Qwen2/Yi). |
| <a name="con-llama3"></a>`Llama3` |  | `<\|begin_of_text\|><\|start_header_id\|>role<\|end_header_id\|>` template. |
| <a name="con-llama2"></a>`Llama2` |  | `[INST] <<SYS>>...<</SYS>> ... [/INST]` template. |
| <a name="con-gemma"></a>`Gemma` |  | `<start_of_turn>role\ncontent<end_of_turn>` template. |
| <a name="con-mistral"></a>`Mistral` |  | `[INST] ... [/INST]` template. |
| <a name="con-plain"></a>`Plain` |  | Simple `role: content` line-oriented template. |

### <a name="type-chat_message"></a>`chat_message`

```sml
type chat_message = {
  role : string,
  content : string
}
```

Single conversation turn passed to [`applyChatTemplate`](#val-applychattemplate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chat_message.role"></a>`role` | `string` | Speaker role such as `"system"`, `"user"`, or `"assistant"`. |
| <a name="fld-chat_message.content"></a>`content` | `string` | Message text content. |

### <a name="type-stream_decoder"></a>`stream_decoder`

```sml
type stream_decoder
```

Stateful incremental UTF-8-safe streaming decoder.

## Loaders

### <a name="val-fromgguf"></a>`fromGguf`

```sml
val fromGguf : NnLimits.limits -> Gguf.header -> t
```

`fromGguf lim hdr` builds a tokenizer from GGUF tokenizer.ggml.\* metadata under `lim`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, `MissingParameter`, or `UnsupportedOp`.

### <a name="val-fromhfjson"></a>`fromHfJson`

```sml
val fromHfJson : NnLimits.limits -> string -> t
```

`fromHfJson lim jsonText` builds a tokenizer from HuggingFace tokenizer.json text under `lim`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, or `UnsupportedOp`.

### <a name="val-fromhffile"></a>`fromHfFile`

```sml
val fromHfFile : NnLimits.limits -> string -> t
```

`fromHfFile lim path` reads and parses HuggingFace tokenizer.json at `path` under `lim`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, `UnsupportedOp`, or `IoError`.

## Inspection &amp; Vocabulary Queries

### <a name="val-modelkind"></a>`modelKind`

```sml
val modelKind : t -> model_kind
```

`modelKind tok` returns the tokenization algorithm used by `tok`.

### <a name="val-vocabsize"></a>`vocabSize`

```sml
val vocabSize : t -> int
```

`vocabSize tok` returns the number of entries in `tok`'s vocabulary.

### <a name="val-bosid"></a>`bosId`

```sml
val bosId : t -> int option
```

`bosId tok` returns the beginning-of-sequence token ID if defined.

### <a name="val-eosid"></a>`eosId`

```sml
val eosId : t -> int option
```

`eosId tok` returns the end-of-sequence token ID if defined.

### <a name="val-padid"></a>`padId`

```sml
val padId : t -> int option
```

`padId tok` returns the padding token ID if defined.

### <a name="val-unkid"></a>`unkId`

```sml
val unkId : t -> int option
```

`unkId tok` returns the unknown token ID if defined.

### <a name="val-addbosdefault"></a>`addBosDefault`

```sml
val addBosDefault : t -> bool
```

`addBosDefault tok` returns `true` iff metadata requests prepending BOS by default.

### <a name="val-addeosdefault"></a>`addEosDefault`

```sml
val addEosDefault : t -> bool
```

`addEosDefault tok` returns `true` iff metadata requests appending EOS by default.

### <a name="val-chattemplate"></a>`chatTemplate`

```sml
val chatTemplate : t -> string option
```

`chatTemplate tok` returns the raw template string from model metadata, if present.

### <a name="val-idtotoken"></a>`idToToken`

```sml
val idToToken : t -> int -> string option
```

`idToToken tok id` returns the vocabulary string for token `id`, or `NONE` if out of range.

### <a name="val-tokentoid"></a>`tokenToId`

```sml
val tokenToId : t -> string -> int option
```

`tokenToId tok s` looks up token ID for vocabulary string `s`, or `NONE` if absent.

### <a name="val-isspecialtoken"></a>`isSpecialToken`

```sml
val isSpecialToken : t -> int -> bool
```

`isSpecialToken tok id` returns `true` iff `id` is a special/control token.

## Encoding &amp; Decoding

### <a name="val-encode"></a>`encode`

```sml
val encode : {addBos : bool, addEos : bool} -> t -> string -> int list
```

`encode opts tok text` tokenizes `text` into token IDs, respecting special tokens and `addBos`/`addEos`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument` or `FormatError` on invalid input state.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode.addbos"></a>`addBos` | `bool` |  |
| <a name="fld-encode.addeos"></a>`addEos` | `bool` |  |

### <a name="val-decode"></a>`decode`

```sml
val decode : {skipSpecial : bool} -> t -> int list -> string
```

`decode opts tok ids` converts token IDs `ids` back to UTF-8 text, optionally omitting special tokens.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode.skipspecial"></a>`skipSpecial` | `bool` |  |

## Incremental UTF-8-Safe Streaming Decode

### <a name="val-newstream"></a>`newStream`

```sml
val newStream : {skipSpecial : bool} -> t -> stream_decoder
```

`newStream opts tok` initializes a streaming decoder buffering incomplete UTF-8 sequences.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newstream.skipspecial"></a>`skipSpecial` | `bool` |  |

### <a name="val-feedtoken"></a>`feedToken`

```sml
val feedToken : stream_decoder * int -> string * stream_decoder
```

`feedToken (sd, id)` feeds token `id` into `sd`, returning complete UTF-8 text and updated state.

### <a name="val-flushstream"></a>`flushStream`

```sml
val flushStream : stream_decoder -> string
```

`flushStream sd` flushes any trailing incomplete UTF-8 bytes as U+FFFD replacement text.

## Chat Templates

### <a name="val-applychattemplate"></a>`applyChatTemplate`

```sml
val applyChatTemplate : chat_template -> chat_message list -> string
```

`applyChatTemplate tmpl msgs` formats conversation turns `msgs` using `tmpl`.

---

<sub>Generated by runedoc from lib/nn/llm/nn\_tokenizer\_sig.sml; do not edit.</sub>

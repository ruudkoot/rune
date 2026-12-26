# signature TIKTOKEN

[NLP Tokenizers](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **TIKTOKEN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/nlp/tokenizers/tiktoken\_sig.sml](../../../../lib/nlp/tokenizers/tiktoken_sig.sml) |

## Synopsis

```sml
signature TIKTOKEN
structure Tiktoken :> TIKTOKEN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Tiktoken`](../str/Tiktoken.md) | OpenAI `.tiktoken` Base64 rank-file codec, preset regex splitters, and O(n log n) priority-queue byte-level BPE tokenizer (docs/plans/lib/nlp.md, M6). | [lib/nlp/tokenizers/tiktoken.sml](../../../../lib/nlp/tokenizers/tiktoken.sml) |

OpenAI `.tiktoken` Base64 rank-file codec, preset regex splitters, and
O(n log n) priority-queue byte-level BPE tokenizer.

## Interface

<pre>
signature TIKTOKEN =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-preset">preset</a> =
      <a href="#con-r50kbase">R50kBase</a>
    | <a href="#con-p50kbase">P50kBase</a>
    | <a href="#con-p50kedit">P50kEdit</a>
    | <a href="#con-cl100kbase">Cl100kBase</a>
    | <a href="#con-o200kbase">O200kBase</a>
    | <a href="#con-llama3">Llama3</a>
    | <a href="#con-qwen2">Qwen2</a>
  val <a href="#val-presetpattern">presetPattern</a> : preset -&gt; string
  val <a href="#val-presetspecialtokens">presetSpecialTokens</a> : preset -&gt; (string * int) list
  val <a href="#val-fromrankstring">fromRankString</a> : {
    <a href="#fld-fromrankstring.limits">limits</a> : NlpLimits.t,
    <a href="#fld-fromrankstring.pattern">pattern</a> : string,
    <a href="#fld-fromrankstring.specialtokens">specialTokens</a> : (string * int) list
  } -&gt; string -&gt; t
  val <a href="#val-frompresetfile">fromPresetFile</a> : {
    <a href="#fld-frompresetfile.limits">limits</a> : NlpLimits.t,
    <a href="#fld-frompresetfile.preset">preset</a> : preset,
    <a href="#fld-frompresetfile.path">path</a> : string
  } -&gt; t
  val <a href="#val-torankstring">toRankString</a> : t -&gt; string
  val <a href="#val-vocabsize">vocabSize</a> : t -&gt; int
  val <a href="#val-encode">encode</a> : t -&gt; string -&gt; int vector
  val <a href="#val-encodeordinary">encodeOrdinary</a> : t -&gt; string -&gt; int vector
  val <a href="#val-encodewithoffsets">encodeWithOffsets</a> : t -&gt; string -&gt; (int * NlpSpan.byte_span) vector
  val <a href="#val-decode">decode</a> : t -&gt; int vector -&gt; string
  val <a href="#val-decodebytes">decodeBytes</a> : t -&gt; int vector -&gt; Word8Vector.vector
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Compiled Tiktoken byte-level BPE encoding with optional special tokens.

### <a name="type-preset"></a>`preset`

```sml
datatype preset =
    R50kBase
  | P50kBase
  | P50kEdit
  | Cl100kBase
  | O200kBase
  | Llama3
  | Qwen2
```

Built-in LLM regex pre-tokenization and special-token presets.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-r50kbase"></a>`R50kBase` |  | GPT-2 / GPT-3 `r50k_base` encoding. |
| <a name="con-p50kbase"></a>`P50kBase` |  | Codex `p50k_base` encoding. |
| <a name="con-p50kedit"></a>`P50kEdit` |  | Edit-mode `p50k_edit` encoding with FIM tokens. |
| <a name="con-cl100kbase"></a>`Cl100kBase` |  | GPT-4 / GPT-3.5 `cl100k_base` encoding. |
| <a name="con-o200kbase"></a>`O200kBase` |  | GPT-4o `o200k_base` encoding. |
| <a name="con-llama3"></a>`Llama3` |  | Meta Llama-3 encoding regex and special tokens. |
| <a name="con-qwen2"></a>`Qwen2` |  | Alibaba Qwen-2 encoding regex and single-digit splitting. |

### <a name="val-presetpattern"></a>`presetPattern`

```sml
val presetPattern : preset -> string
```

`presetPattern p` returns the [`Regex.PcreLite`](../../regex/sig/REGEX.md#con-pcrelite) pre-tokenization pattern for `p`.

**Example** `String.isPrefix "'" (Tiktoken.presetPattern Tiktoken.R50kBase)`

### <a name="val-presetspecialtokens"></a>`presetSpecialTokens`

```sml
val presetSpecialTokens : preset -> (string * int) list
```

`presetSpecialTokens p` returns the canonical `(token, id)` special tokens for `p`.

**Example** `Tiktoken.presetSpecialTokens Tiktoken.R50kBase = [("<|endoftext|>", 50256)]`

### <a name="val-fromrankstring"></a>`fromRankString`

```sml
val fromRankString : {
  limits : NlpLimits.t,
  pattern : string,
  specialTokens : (string * int) list
} -> string -> t
```

`fromRankString opts rankStr` parses a `.tiktoken` Base64 rank table under `opts`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `LimitExceeded`, `Format`, [`Regex`](../../regex/str/Regex.md), or `Vocab` on invalid inputs.

**Example** `let val tk = Tiktoken.fromRankString {limits = NlpLimits.strict, pattern = Tiktoken.presetPattern Tiktoken.R50kBase, specialTokens = [("<|endoftext|>", 10)]} "YQ== 0\nYg== 1\nYWI= 2\n" in Vector.sub (Tiktoken.encode tk "ab<|endoftext|>", 0) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrankstring.limits"></a>`limits` | `NlpLimits.t` |  |
| <a name="fld-fromrankstring.pattern"></a>`pattern` | `string` |  |
| <a name="fld-fromrankstring.specialtokens"></a>`specialTokens` | `(string * int) list` |  |

### <a name="val-frompresetfile"></a>`fromPresetFile`

```sml
val fromPresetFile : {
  limits : NlpLimits.t,
  preset : preset,
  path : string
} -> t
```

`fromPresetFile {limits, preset, path}` reads a `.tiktoken` rank file using `preset`'s pattern and specials.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) on I/O limits, malformed lines, or vocabulary errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frompresetfile.limits"></a>`limits` | `NlpLimits.t` |  |
| <a name="fld-frompresetfile.preset"></a>`preset` | `preset` |  |
| <a name="fld-frompresetfile.path"></a>`path` | `string` |  |

### <a name="val-torankstring"></a>`toRankString`

```sml
val toRankString : t -> string
```

`toRankString tk` formats `tk`'s BPE rank table in canonical `.tiktoken` Base64 format.

### <a name="val-vocabsize"></a>`vocabSize`

```sml
val vocabSize : t -> int
```

`vocabSize tk` returns the total number of BPE ranks plus special tokens in `tk`.

### <a name="val-encode"></a>`encode`

```sml
val encode : t -> string -> int vector
```

`encode tk text` encodes `text` into token IDs while recognizing configured special tokens.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) on limit, regex, or unknown-byte errors.

### <a name="val-encodeordinary"></a>`encodeOrdinary`

```sml
val encodeOrdinary : t -> string -> int vector
```

`encodeOrdinary tk text` encodes `text` ignoring special tokens (treating them as ordinary text).

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) on limit, regex, or unknown-byte errors.

### <a name="val-encodewithoffsets"></a>`encodeWithOffsets`

```sml
val encodeWithOffsets : t -> string -> (int * NlpSpan.byte_span) vector
```

`encodeWithOffsets tk text` encodes `text` into `(id, byteSpan)` pairs relative to `text`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) on limit, regex, or unknown-byte errors.

### <a name="val-decode"></a>`decode`

```sml
val decode : t -> int vector -> string
```

`decode tk ids` decodes `ids` into a UTF-8 string (replacing invalid UTF-8 bytes with U+FFFD).

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` or `LimitExceeded` on unknown IDs or token limits.

### <a name="val-decodebytes"></a>`decodeBytes`

```sml
val decodeBytes : t -> int vector -> Word8Vector.vector
```

`decodeBytes tk ids` decodes `ids` into raw concatenated bytes.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` or `LimitExceeded` on unknown IDs or token limits.

## See also

[`BPE_TOKENIZER`](../sig/BPE_TOKENIZER.md), [`TOKENIZER`](../sig/TOKENIZER.md), `NLP_LIMITS`, `NLP_ERROR`

---

<sub>Generated by runedoc from lib/nlp/tokenizers/tiktoken\_sig.sml; do not edit.</sub>

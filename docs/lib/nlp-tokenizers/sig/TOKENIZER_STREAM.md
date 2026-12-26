# signature TOKENIZER_STREAM

[NLP Tokenizers](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **TOKENIZER_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/nlp/tokenizers/tokenizer\_stream\_sig.sml](../../../../lib/nlp/tokenizers/tokenizer_stream_sig.sml) |

## Synopsis

```sml
signature TOKENIZER_STREAM
structure TokenizerStream :> TOKENIZER_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TokenizerStream`](../str/TokenizerStream.md) | Incremental UTF-8-safe streaming token decoder for `lib/nlp/tokenizers` (docs/plans/lib/lib-refactor4.md, D8 &amp; M8). | [lib/nlp/tokenizers/tokenizer\_stream.sml](../../../../lib/nlp/tokenizers/tokenizer_stream.sml) |

Incremental UTF-8-safe streaming token decoder for `lib/nlp/tokenizers`,
buffering incomplete byte sequences until completed or flushed.

Reused by `lib/nn/llm` (`NnTokenizer`) and `lib/nn/whisper` (`SpeechWhisper`)
so multi-byte UTF-8 byte-level BPE and `<0xXX>` byte-fallback sequences
never emit torn replacement characters mid-stream.

**Equivalents** HuggingFace `tokenizers::DecodeStream`; `llama.cpp` piece
streaming decoder; Python `transformers.TextIteratorStreamer`.

## Interface

<pre>
signature TOKENIZER_STREAM =
sig
  type <a href="#type-stream">stream</a>
  val <a href="#val-newstream">newStream</a> : {<a href="#fld-newstream.skipspecialtokens">skipSpecialTokens</a> : bool} -&gt; Tokenizer.t -&gt; stream
  val <a href="#val-feedtoken">feedToken</a> : stream * int -&gt; string * stream
  val <a href="#val-feedtokens">feedTokens</a> : stream * int list -&gt; string * stream
  val <a href="#val-flushstream">flushStream</a> : stream -&gt; string * stream
end
</pre>

### <a name="type-stream"></a>`stream`

```sml
type stream
```

Mutable or persistent incremental UTF-8-safe token decode state.

### <a name="val-newstream"></a>`newStream`

```sml
val newStream : {skipSpecialTokens : bool} -> Tokenizer.t -> stream
```

`newStream {skipSpecialTokens} tok` initializes an empty incremental decode stream for `tok`.

**Example** `let val tok = Tokenizer.fromParts NlpLimits.strict {normalizer = NONE, preTokenizer = NONE, model = Tokenizer.ModelWordLevel {vocab = [("hi", 0), ("<unk>", 1)], unkToken = "<unk>"}, postProcessor = NONE, decoder = NONE, addedTokens = [], truncation = NONE, padding = NONE} val st = TokenizerStream.newStream {skipSpecialTokens = true} tok in #1 (TokenizerStream.feedToken (st, 0)) = "hi" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newstream.skipspecialtokens"></a>`skipSpecialTokens` | `bool` |  |

### <a name="val-feedtoken"></a>`feedToken`

```sml
val feedToken : stream * int -> string * stream
```

`feedToken (st, tokenId)` advances `st` by `tokenId`, returning any newly completed valid UTF-8 text prefix and the updated stream state.

Incomplete trailing UTF-8 byte sequences are buffered until subsequent tokens complete them or [`flushStream`](#val-flushstream) is called.
Raises: [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` if `tokenId` is unknown in the underlying tokenizer.

**Example** `let val m = BpeTokenizer.newBpe NlpLimits.strict {vocab = [(BpeTokenizer.byteLevelEncode "\240\159", 0), (BpeTokenizer.byteLevelEncode "\152\128", 1)], merges = [], unkToken = NONE, continuingSubwordPrefix = NONE, endOfWordSuffix = NONE, fuseUnk = false, byteFallback = false, dropout = NONE, ignoreMerges = false} val tok = Tokenizer.fromParts NlpLimits.strict {normalizer = NONE, preTokenizer = NONE, model = Tokenizer.ModelBpe m, postProcessor = NONE, decoder = SOME Tokenizer.DecByteLevel, addedTokens = [], truncation = NONE, padding = NONE} val st0 = TokenizerStream.newStream {skipSpecialTokens = true} tok val (s1, st1) = TokenizerStream.feedToken (st0, 0) val (s2, _) = TokenizerStream.feedToken (st1, 1) in s1 = "" andalso s2 = "\240\159\152\128" end`

### <a name="val-feedtokens"></a>`feedTokens`

```sml
val feedTokens : stream * int list -> string * stream
```

`feedTokens (st, tokenIds)` feeds a list of token IDs sequentially, returning all newly emitted valid UTF-8 text and the updated state.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` if any ID in `tokenIds` is unknown.

**Example** `let val tok = Tokenizer.fromParts NlpLimits.strict {normalizer = NONE, preTokenizer = NONE, model = Tokenizer.ModelWordLevel {vocab = [("a", 0), ("b", 1), ("<unk>", 2)], unkToken = "<unk>"}, postProcessor = NONE, decoder = SOME Tokenizer.DecFuse, addedTokens = [], truncation = NONE, padding = NONE} val st = TokenizerStream.newStream {skipSpecialTokens = true} tok in #1 (TokenizerStream.feedTokens (st, [0, 1])) = "ab" end`

### <a name="val-flushstream"></a>`flushStream`

```sml
val flushStream : stream -> string * stream
```

`flushStream st` flushes any remaining buffered bytes (replacing truncated trailing UTF-8 sequences with U+FFFD) and resets the buffer.

**Example** `let val m = BpeTokenizer.newBpe NlpLimits.strict {vocab = [(BpeTokenizer.byteLevelEncode "\240\159", 0)], merges = [], unkToken = NONE, continuingSubwordPrefix = NONE, endOfWordSuffix = NONE, fuseUnk = false, byteFallback = false, dropout = NONE, ignoreMerges = false} val tok = Tokenizer.fromParts NlpLimits.strict {normalizer = NONE, preTokenizer = NONE, model = Tokenizer.ModelBpe m, postProcessor = NONE, decoder = SOME Tokenizer.DecByteLevel, addedTokens = [], truncation = NONE, padding = NONE} val (_, st1) = TokenizerStream.feedToken (TokenizerStream.newStream {skipSpecialTokens = true} tok, 0) in #1 (TokenizerStream.flushStream st1) = "\239\191\189" end`

---

<sub>Generated by runedoc from lib/nlp/tokenizers/tokenizer\_stream\_sig.sml; do not edit.</sub>

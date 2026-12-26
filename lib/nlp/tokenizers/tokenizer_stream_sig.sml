(* Incremental UTF-8-safe streaming token decoder for `lib/nlp/tokenizers`,
   buffering incomplete byte sequences until completed or flushed.

   Reused by `lib/nn/llm` (`NnTokenizer`) and `lib/nn/whisper` (`SpeechWhisper`)
   so multi-byte UTF-8 byte-level BPE and `<0xXX>` byte-fallback sequences
   never emit torn replacement characters mid-stream.

   Area: Machine learning, NLP, and vision

   Equivalents: HuggingFace `tokenizers::DecodeStream`; `llama.cpp` piece
   streaming decoder; Python `transformers.TextIteratorStreamer`. *)
signature TOKENIZER_STREAM =
sig
  (* Mutable or persistent incremental UTF-8-safe token decode state. *)
  type stream

  (* `newStream {skipSpecialTokens} tok` initializes an empty incremental decode stream for `tok`.

     Example: `let val tok = Tokenizer.fromParts NlpLimits.strict {normalizer = NONE, preTokenizer = NONE, model = Tokenizer.ModelWordLevel {vocab = [("hi", 0), ("<unk>", 1)], unkToken = "<unk>"}, postProcessor = NONE, decoder = NONE, addedTokens = [], truncation = NONE, padding = NONE} val st = TokenizerStream.newStream {skipSpecialTokens = true} tok in #1 (TokenizerStream.feedToken (st, 0)) = "hi" end` *)
  val newStream : {skipSpecialTokens : bool} -> Tokenizer.t -> stream

  (* `feedToken (st, tokenId)` advances `st` by `tokenId`, returning any newly completed valid UTF-8 text prefix and the updated stream state.

     Incomplete trailing UTF-8 byte sequences are buffered until subsequent tokens complete them or `flushStream` is called.
     Raises: `NlpError.Error` with `Vocab` if `tokenId` is unknown in the underlying tokenizer.

     Example: `let val m = BpeTokenizer.newBpe NlpLimits.strict {vocab = [(BpeTokenizer.byteLevelEncode "\240\159", 0), (BpeTokenizer.byteLevelEncode "\152\128", 1)], merges = [], unkToken = NONE, continuingSubwordPrefix = NONE, endOfWordSuffix = NONE, fuseUnk = false, byteFallback = false, dropout = NONE, ignoreMerges = false} val tok = Tokenizer.fromParts NlpLimits.strict {normalizer = NONE, preTokenizer = NONE, model = Tokenizer.ModelBpe m, postProcessor = NONE, decoder = SOME Tokenizer.DecByteLevel, addedTokens = [], truncation = NONE, padding = NONE} val st0 = TokenizerStream.newStream {skipSpecialTokens = true} tok val (s1, st1) = TokenizerStream.feedToken (st0, 0) val (s2, _) = TokenizerStream.feedToken (st1, 1) in s1 = "" andalso s2 = "\240\159\152\128" end` *)
  val feedToken : stream * int -> string * stream

  (* `feedTokens (st, tokenIds)` feeds a list of token IDs sequentially, returning all newly emitted valid UTF-8 text and the updated state.

     Raises: `NlpError.Error` with `Vocab` if any ID in `tokenIds` is unknown.

     Example: `let val tok = Tokenizer.fromParts NlpLimits.strict {normalizer = NONE, preTokenizer = NONE, model = Tokenizer.ModelWordLevel {vocab = [("a", 0), ("b", 1), ("<unk>", 2)], unkToken = "<unk>"}, postProcessor = NONE, decoder = SOME Tokenizer.DecFuse, addedTokens = [], truncation = NONE, padding = NONE} val st = TokenizerStream.newStream {skipSpecialTokens = true} tok in #1 (TokenizerStream.feedTokens (st, [0, 1])) = "ab" end` *)
  val feedTokens : stream * int list -> string * stream

  (* `flushStream st` flushes any remaining buffered bytes (replacing truncated trailing UTF-8 sequences with U+FFFD) and resets the buffer.

     Example: `let val m = BpeTokenizer.newBpe NlpLimits.strict {vocab = [(BpeTokenizer.byteLevelEncode "\240\159", 0)], merges = [], unkToken = NONE, continuingSubwordPrefix = NONE, endOfWordSuffix = NONE, fuseUnk = false, byteFallback = false, dropout = NONE, ignoreMerges = false} val tok = Tokenizer.fromParts NlpLimits.strict {normalizer = NONE, preTokenizer = NONE, model = Tokenizer.ModelBpe m, postProcessor = NONE, decoder = SOME Tokenizer.DecByteLevel, addedTokens = [], truncation = NONE, padding = NONE} val (_, st1) = TokenizerStream.feedToken (TokenizerStream.newStream {skipSpecialTokens = true} tok, 0) in #1 (TokenizerStream.flushStream st1) = "\239\191\189" end` *)
  val flushStream : stream -> string * stream
end

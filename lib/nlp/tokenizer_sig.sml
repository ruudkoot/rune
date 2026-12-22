(* Full HuggingFace `tokenizer.json` pipeline codec, normalizers, pre-tokenizers,
   models, post-processors, decoders, offset alignment, truncation, and padding.

   Area: Machine learning, NLP, and vision

   See also: `BPE_TOKENIZER`, `NLP_SPAN`, `NLP_LIMITS`, `NLP_ERROR` *)
signature TOKENIZER =
sig
  (* Compiled HuggingFace-compatible tokenization pipeline. *)
  type t

  (* Strategy for truncating sequence pairs or single sequences to `maxLength`. *)
  datatype truncation_strategy =
      LongestFirst
    | OnlyFirst
    | OnlySecond

  (* Direction in which padding tokens are added to reach target length. *)
  datatype pad_direction =
      PadRight
    | PadLeft

  (* How delimiter matches are retained or dropped by `PreSplit` and `PrePunctuation`. *)
  datatype split_delimiter_behavior =
      Removed
    | Isolated
    | MergedWithPrevious
    | MergedWithNext
    | Contiguous

  (* Sequence truncation and stride configuration. *)
  type truncation_options = {
    maxLength : int,
    strategy : truncation_strategy,
    stride : int
  }

  (* Sequence padding configuration. *)
  type padding_options = {
    direction : pad_direction,
    padId : int option,
    padTypeId : int,
    padToken : string option,
    length : int option,
    padToMultipleOf : int option
  }

  (* Special or user-added vocabulary token matched before or after normalization. *)
  type added_token = {
    id : int,
    content : string,
    singleWord : bool,
    lstrip : bool,
    rstrip : bool,
    normalized : bool,
    special : bool
  }

  (* Normalizer stages preserving piecewise byte-offset alignment to original UTF-8 text. *)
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

  (* Pre-tokenizer stages splitting normalized text into words with original byte spans. *)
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

  (* Subword or word-level tokenization model backing a `Tokenizer.t`. *)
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

  (* Template element used by `PostTemplate` for single and pair sequence layouts. *)
  datatype template_piece =
      TplSequence of {id : string, typeId : int}
    | TplSpecialToken of {id : string, typeId : int}

  (* Post-processor stages inserting special tokens and assigning token type IDs. *)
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

  (* Decoder stages reconstructing text from decoded subword token strings. *)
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

  (* Immutable encoding output containing token IDs, offsets, masks, and overflowing chunks. *)
  type encoding

  (* Options controlling special tokens, truncation, and padding during encoding. *)
  type encode_options = {
    addSpecialTokens : bool,
    truncation : truncation_options option,
    padding : padding_options option
  }

  (* Default encoding options: add special tokens with no runtime truncation or padding override.

     Example: `#addSpecialTokens Tokenizer.defaultEncodeOptions` *)
  val defaultEncodeOptions : encode_options

  (* `fromParts limits parts` constructs a tokenizer pipeline programmatically from `parts`.

     Raises: `NlpError.Error` with `LimitExceeded`, `Regex`, `Format`, or `Vocab` on invalid parts. *)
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

  (* `fromJsonString limits jsonStr` parses a HuggingFace `tokenizer.json` string under `limits`.

     Raises: `NlpError.Error` with `LimitExceeded`, `Format`, `Regex`, or `Vocab` on invalid JSON. *)
  val fromJsonString : NlpLimits.t -> string -> t

  (* `fromJsonFile limits path` reads and parses a HuggingFace `tokenizer.json` file under `limits`.

     Raises: `NlpError.Error` on I/O limits, malformed JSON, or invalid pipeline components. *)
  val fromJsonFile : NlpLimits.t -> string -> t

  (* `toJsonString tok` serializes `tok` as canonical HuggingFace `tokenizer.json` text. *)
  val toJsonString : t -> string

  (* `vocabSize tok` returns the total number of distinct token IDs in `tok` including added tokens. *)
  val vocabSize : t -> int

  (* `tokenToId (tok, s)` returns `SOME id` if `s` is in `tok`'s vocabulary or added tokens, or `NONE`. *)
  val tokenToId : t * string -> int option

  (* `idToToken (tok, id)` returns `SOME s` if `id` is in `tok`'s vocabulary or added tokens, or `NONE`. *)
  val idToToken : t * int -> string option

  (* `withTruncation (tok, trunc)` returns a copy of `tok` with default truncation set to `trunc`. *)
  val withTruncation : t * truncation_options option -> t

  (* `withPadding (tok, pad)` returns a copy of `tok` with default padding set to `pad`. *)
  val withPadding : t * padding_options option -> t

  (* `encode (tok, opts) s` tokenizes `s` through the full pipeline with offsets, masks, and options.

     Raises: `NlpError.Error` on limit, regex, vocabulary, or truncation errors. *)
  val encode : t * encode_options -> string -> encoding

  (* `encodePair (tok, opts) (s1, s2)` tokenizes sequence pair `(s1, s2)` with post-processing.

     Raises: `NlpError.Error` on limit, regex, vocabulary, or truncation errors. *)
  val encodePair : t * encode_options -> string * string -> encoding

  (* `encodeBatch (tok, opts) xs` encodes every string in `xs` and applies batch-level padding.

     Raises: `NlpError.Error` on limit, regex, vocabulary, or truncation errors. *)
  val encodeBatch : t * encode_options -> string list -> encoding list

  (* `encodePairBatch (tok, opts) pairs` encodes every pair in `pairs` with batch-level padding.

     Raises: `NlpError.Error` on limit, regex, vocabulary, or truncation errors. *)
  val encodePairBatch : t * encode_options -> (string * string) list -> encoding list

  (* `decode (tok, {skipSpecialTokens}) ids` decodes token IDs back to text via `tok`'s decoder.

     Raises: `NlpError.Error` with `Vocab` if an ID is unknown in `tok`. *)
  val decode : t * {skipSpecialTokens : bool} -> int list -> string

  (* `decodeBatch (tok, opts) batch` decodes each token ID list in `batch` to text.

     Raises: `NlpError.Error` with `Vocab` if any ID is unknown in `tok`. *)
  val decodeBatch : t * {skipSpecialTokens : bool} -> int list list -> string list

  (* `encodingLength enc` returns the number of tokens in `enc`. *)
  val encodingLength : encoding -> int

  (* `ids enc` returns the token ID vector of `enc`. *)
  val ids : encoding -> int vector

  (* `tokens enc` returns the subword token string vector of `enc`. *)
  val tokens : encoding -> string vector

  (* `offsets enc` returns the 0-based original UTF-8 byte spans aligned to each token in `enc`. *)
  val offsets : encoding -> NlpSpan.byte_span vector

  (* `typeIds enc` returns the segment/token type ID vector of `enc`. *)
  val typeIds : encoding -> int vector

  (* `attentionMask enc` returns `1` for content/special tokens and `0` for padding tokens. *)
  val attentionMask : encoding -> int vector

  (* `specialTokensMask enc` returns `1` for special or padding tokens and `0` for regular tokens. *)
  val specialTokensMask : encoding -> int vector

  (* `wordIds enc` returns the 0-based pre-tokenized word index for each regular token, or `NONE`. *)
  val wordIds : encoding -> int option vector

  (* `sequenceIds enc` returns `SOME 0` / `SOME 1` for sequence A/B tokens, or `NONE` for special/pad. *)
  val sequenceIds : encoding -> int option vector

  (* `overflowing enc` returns any overflow chunks produced when truncation with `stride > 0` ran. *)
  val overflowing : encoding -> encoding list
end

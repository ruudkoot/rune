(* Full HuggingFace tokenizer.json codec and execution pipeline
   (docs/plans/lib/nlp.md, M5).

   Implements: TOKENIZER *)
structure Tokenizer :> TOKENIZER =
struct
  datatype truncation_strategy =
      LongestFirst
    | OnlyFirst
    | OnlySecond

  datatype pad_direction =
      PadRight
    | PadLeft

  datatype split_delimiter_behavior =
      Removed
    | Isolated
    | MergedWithPrevious
    | MergedWithNext
    | Contiguous

  type truncation_options = {
    maxLength : int,
    strategy : truncation_strategy,
    stride : int
  }

  type padding_options = {
    direction : pad_direction,
    padId : int option,
    padTypeId : int,
    padToken : string option,
    length : int option,
    padToMultipleOf : int option
  }

  type added_token = {
    id : int,
    content : string,
    singleWord : bool,
    lstrip : bool,
    rstrip : bool,
    normalized : bool,
    special : bool
  }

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

  datatype template_piece =
      TplSequence of {id : string, typeId : int}
    | TplSpecialToken of {id : string, typeId : int}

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

  datatype encoding = Encoding of {
    ids : int vector,
    tokens : string vector,
    offsets : NlpSpan.byte_span vector,
    typeIds : int vector,
    attentionMask : int vector,
    specialTokensMask : int vector,
    wordIds : int option vector,
    sequenceIds : int option vector,
    overflowing : encoding list
  }

  type encode_options = {
    addSpecialTokens : bool,
    truncation : truncation_options option,
    padding : padding_options option
  }

  val defaultEncodeOptions : encode_options = {
    addSpecialTokens = true,
    truncation = NONE,
    padding = NONE
  }

  (* ---- Internal compiled representations ---- *)

  datatype c_normalizer =
      CNormNfc
    | CNormNfd
    | CNormNfkc
    | CNormNfkd
    | CNormLowercase
    | CNormStrip of {left : bool, right : bool}
    | CNormStripAccents
    | CNormReplaceLit of {pattern : string, content : string}
    | CNormReplaceRe of {re : Regex.regex, content : string}
    | CNormBert of {
        cleanText : bool,
        handleChineseChars : bool,
        stripAccents : bool option,
        lowercase : bool
      }
    | CNormPrecompiled of {
        units : Word32.word vector,
        pool : string
      }
    | CNormByteLevel
    | CNormPrepend of string
    | CNormSequence of c_normalizer list

  datatype c_pre_tokenizer =
      CPreByteLevel of {addPrefixSpace : bool, trimOffsets : bool, useRegex : bool}
    | CPreMetaspace of {replacement : string, prependScheme : string, split : bool}
    | CPreWhitespace
    | CPreWhitespaceSplit
    | CPrePunctuation of split_delimiter_behavior
    | CPreDigits of {individualDigits : bool}
    | CPreBert
    | CPreSplitLit of {pattern : string, behavior : split_delimiter_behavior, invert : bool}
    | CPreSplitRe of {re : Regex.regex, behavior : split_delimiter_behavior, invert : bool}
    | CPreUnicodeScripts
    | CPreSequence of c_pre_tokenizer list

  type compiled_unigram = {
    vocab : (string * real) vector,
    scores : real vector,
    idToTok : string vector,
    tokToId : int StringTable.table,
    trie : NlpTrie.DaTrie.t,
    unkId : int option,
    unkScore : real,
    byteFallback : bool,
    byteIds : int option vector option
  }

  type compiled_wordlevel = {
    tokToId : int StringTable.table,
    idToTok : string IntTable.table,
    unkToken : string,
    unkId : int,
    count : int
  }

  datatype c_model =
      CModelBpe of BpeTokenizer.bpe_model
    | CModelWordPiece of BpeTokenizer.wordpiece_model
    | CModelUnigram of compiled_unigram
    | CModelWordLevel of compiled_wordlevel

  datatype c_decoder =
      CDecByteLevel
    | CDecBpe of {suffix : string}
    | CDecWordPiece of {prefix : string, cleanup : bool}
    | CDecMetaspace of {replacement : string, prependScheme : string, split : bool}
    | CDecByteFallback
    | CDecCtc of {padToken : string, wordDelimiterToken : string, cleanup : bool}
    | CDecFuse
    | CDecStrip of {content : string, startCount : int, stopCount : int}
    | CDecReplaceLit of {pattern : string, content : string}
    | CDecReplaceRe of {re : Regex.regex, content : string}
    | CDecSequence of c_decoder list

  type t = {
    limits : NlpLimits.t,
    rawNormalizer : normalizer option,
    rawPreTokenizer : pre_tokenizer option,
    rawModel : model,
    rawPostProcessor : post_processor option,
    rawDecoder : decoder option,
    cNormalizer : c_normalizer option,
    cPreTokenizer : c_pre_tokenizer option,
    cModel : c_model,
    cDecoder : c_decoder option,
    addedTokens : added_token list,
    rawAddedTokens : added_token list,
    normAddedTokens : added_token list,
    addedById : added_token IntTable.table,
    addedByStr : added_token StringTable.table,
    truncation : truncation_options option,
    padding : padding_options option
  }

  (* ---- Regex compilation ---- *)

  fun compilePcre (pat : string) : Regex.regex =
    Regex.compile {dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = SOME 200000} pat
      handle Regex.RegexError {message, ...} =>
        NlpError.fail (NlpError.Regex, "invalid PcreLite regex '" ^ pat ^ "': " ^ message)

  val gpt2RegexLazy : Regex.regex option ref = ref NONE
  fun getGpt2Regex () : Regex.regex =
    case !gpt2RegexLazy of
      SOME r => r
    | NONE =>
        let
          val pat = "'(?:[sdmt]|ll|ve|re)| ?\\p{L}+| ?\\p{N}+| ?[^\\s\\p{L}\\p{N}]+|\\s+(?!\\S)|\\s+"
          val r = compilePcre pat
        in
          gpt2RegexLazy := SOME r;
          r
        end

  val whitespaceRegexLazy : Regex.regex option ref = ref NONE
  fun getWhitespaceRegex () : Regex.regex =
    case !whitespaceRegexLazy of
      SOME r => r
    | NONE =>
        let
          val r = compilePcre "\\w+|[^\\w\\s]+"
        in
          whitespaceRegexLazy := SOME r;
          r
        end

  (* ---- Precompiled double-array charmap ---- *)

  fun parsePrecompiled (limits : NlpLimits.t) (bytes : Word8Vector.vector)
      : {units : Word32.word vector, pool : string} =
    let
      val total = Word8Vector.length bytes
      val () = NlpLimits.checkCap ("decompressedBytes", #maxDecompressedBytes limits, total)
      val () =
        if total < 4 then
          NlpError.fail (NlpError.Format, "precompiled_charsmap too short")
        else ()
      val trieBlobSizeW = Binary.getU32LE (bytes, 0)
      val trieBlobSizeInf = Word32.toLargeInt trieBlobSizeW
      val () =
        if trieBlobSizeInf > IntInf.fromInt (#maxDecompressedBytes limits)
           orelse trieBlobSizeInf + 4 > IntInf.fromInt total
        then
          NlpError.fail (NlpError.LimitExceeded, "precompiled_charsmap trie exceeds bounds")
        else ()
      val trieBlobSize = IntInf.toInt trieBlobSizeInf
      val () =
        if trieBlobSize mod 4 <> 0 then
          NlpError.fail (NlpError.Format, "precompiled_charsmap trie size not multiple of 4")
        else ()
      val numUnits = trieBlobSize div 4
      val units = Vector.tabulate (numUnits, fn i => Binary.getU32LE (bytes, 4 + i * 4))
      val poolLen = total - 4 - trieBlobSize
      val pool =
        CharVector.tabulate (poolLen, fn i =>
          Char.chr (Word8.toInt (Word8Vector.sub (bytes, 4 + trieBlobSize + i))))
    in
      {units = units, pool = pool}
    end

  fun precompiledPrefixSearch (units : Word32.word vector, pool : string, text : string, startByte : int)
      : (int * string) option =
    let
      val trieLen = Vector.length units
      val textLen = String.size text
      val poolLen = String.size pool
      fun unitOffset (u : Word32.word) : Word32.word =
        let
          val base = Word32.>> (u, 0w10)
        in
          if Word32.andb (u, 0wx200) <> 0w0 then Word32.<< (base, 0w3) else base
        end
      fun readCString (off : int) : string =
        if off < 0 orelse off >= poolLen then
          NlpError.fail (NlpError.Format, "precompiled_charsmap pool offset out of bounds")
        else
          let
            fun findEnd i =
              if i >= poolLen then i
              else if String.sub (pool, i) = #"\000" then i
              else findEnd (i + 1)
            val endIdx = findEnd off
          in
            String.substring (pool, off, endIdx - off)
          end
    in
      if trieLen = 0 orelse startByte >= textLen then NONE
      else
        let
          val u0 = Vector.sub (units, 0)
          val initPosW = unitOffset u0
          fun step (i : int, nodePosW : Word32.word, best : (int * string) option) =
            if i >= textLen then best
            else
              let
                val c = Char.ord (String.sub (text, i))
                val nextPosW = Word32.xorb (nodePosW, Word32.fromInt c)
              in
                if Word32.toLargeInt nextPosW >= IntInf.fromInt trieLen then best
                else
                  let
                    val nextPos = Word32.toInt nextPosW
                    val u = Vector.sub (units, nextPos)
                  in
                    if Word32.andb (u, 0wx800000FF) <> Word32.fromInt c then best
                    else
                      let
                        val nextNodeW = Word32.xorb (nextPosW, unitOffset u)
                      in
                        if Word32.toLargeInt nextNodeW >= IntInf.fromInt trieLen then best
                        else
                          let
                            val best' =
                              if Word32.andb (u, 0wx100) <> 0w0 then
                                let
                                  val leaf = Vector.sub (units, Word32.toInt nextNodeW)
                                in
                                  if Word32.andb (leaf, 0wx80000000) <> 0w0 then
                                    let
                                      val poolOff = Word32.toInt (Word32.andb (leaf, 0wx7FFFFFFF))
                                    in
                                      SOME (i + 1, readCString poolOff)
                                    end
                                  else best
                                end
                              else best
                          in
                            step (i + 1, nextNodeW, best')
                          end
                      end
                  end
              end
        in
          if Word32.toLargeInt initPosW >= IntInf.fromInt trieLen then NONE
          else step (startByte, initPosW, NONE)
        end
    end

  (* ---- Compile stages ---- *)

  val maxStageDepth = 64

  fun compileNormalizer (limits : NlpLimits.t) (depth : int) (n : normalizer) : c_normalizer =
    if depth > maxStageDepth then
      NlpError.fail (NlpError.LimitExceeded, "normalizer nesting exceeds limit")
    else
      case n of
        NormNfc => CNormNfc
      | NormNfd => CNormNfd
      | NormNfkc => CNormNfkc
      | NormNfkd => CNormNfkd
      | NormLowercase => CNormLowercase
      | NormStrip x => CNormStrip x
      | NormStripAccents => CNormStripAccents
      | NormReplace {pattern, isRegex, content} =>
          if isRegex then CNormReplaceRe {re = compilePcre pattern, content = content}
          else CNormReplaceLit {pattern = pattern, content = content}
      | NormBert x => CNormBert x
      | NormPrecompiled bytes => CNormPrecompiled (parsePrecompiled limits bytes)
      | NormByteLevel => CNormByteLevel
      | NormPrepend p => CNormPrepend p
      | NormSequence ns => CNormSequence (List.map (compileNormalizer limits (depth + 1)) ns)

  fun compilePreTokenizer (depth : int) (p : pre_tokenizer) : c_pre_tokenizer =
    if depth > maxStageDepth then
      NlpError.fail (NlpError.LimitExceeded, "pre_tokenizer nesting exceeds limit")
    else
      case p of
        PreByteLevel x => CPreByteLevel x
      | PreMetaspace x => CPreMetaspace x
      | PreWhitespace => CPreWhitespace
      | PreWhitespaceSplit => CPreWhitespaceSplit
      | PrePunctuation b => CPrePunctuation b
      | PreDigits x => CPreDigits x
      | PreBert => CPreBert
      | PreSplit {pattern, isRegex, behavior, invert} =>
          if isRegex then
            CPreSplitRe {re = compilePcre pattern, behavior = behavior, invert = invert}
          else
            CPreSplitLit {pattern = pattern, behavior = behavior, invert = invert}
      | PreUnicodeScripts => CPreUnicodeScripts
      | PreSequence ps => CPreSequence (List.map (compilePreTokenizer (depth + 1)) ps)

  fun compileDecoder (depth : int) (d : decoder) : c_decoder =
    if depth > maxStageDepth then
      NlpError.fail (NlpError.LimitExceeded, "decoder nesting exceeds limit")
    else
      case d of
        DecByteLevel => CDecByteLevel
      | DecBpe x => CDecBpe x
      | DecWordPiece x => CDecWordPiece x
      | DecMetaspace x => CDecMetaspace x
      | DecByteFallback => CDecByteFallback
      | DecCtc x => CDecCtc x
      | DecFuse => CDecFuse
      | DecStrip x => CDecStrip x
      | DecReplace {pattern, isRegex, content} =>
          if isRegex then CDecReplaceRe {re = compilePcre pattern, content = content}
          else CDecReplaceLit {pattern = pattern, content = content}
      | DecSequence ds => CDecSequence (List.map (compileDecoder (depth + 1)) ds)

  fun hexByteTok (b : int) : string =
    let
      fun hd n = if n < 10 then Char.chr (48 + n) else Char.chr (65 + (n - 10))
    in
      "<0x" ^ String.implode [hd (b div 16), hd (b mod 16)] ^ ">"
    end

  fun compileUnigram (limits : NlpLimits.t) {vocab, unkId, byteFallback} : compiled_unigram =
    let
      val n = Vector.length vocab
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, n)
      val tokToId = StringTable.new (if n < 16 then 16 else n * 2)
      val idToTokArr = Array.array (n, "")
      val scoreArr = Array.array (n, 0.0)
      val triePairs = ref []
      val minScore = ref 0.0
      val hasFinite = ref false
      val () =
        Vector.appi (fn (i, (tok, sc)) =>
          (Array.update (idToTokArr, i, tok);
           Array.update (scoreArr, i, sc);
           if not (StringTable.member (tokToId, tok)) then
             (StringTable.insert (tokToId, tok, i);
              triePairs := ((tok, i) :: !triePairs))
           else ();
           if Real.isFinite sc then
             (if not (!hasFinite) orelse sc < !minScore then
                (minScore := sc; hasFinite := true)
              else ())
           else ())) vocab
      val () =
        case unkId of
          NONE => ()
        | SOME uid =>
            if uid < 0 orelse uid >= n then
              NlpError.fail (NlpError.Vocab, "Unigram unkId out of bounds: " ^ Int.toString uid)
            else ()
      val trie = NlpTrie.DaTrie.build (List.rev (!triePairs))
      val byteIds =
        if byteFallback then
          SOME (Vector.tabulate (256, fn b => StringTable.find (tokToId, hexByteTok b)))
        else NONE
    in
      {
        vocab = vocab,
        scores = Array.vector scoreArr,
        idToTok = Array.vector idToTokArr,
        tokToId = tokToId,
        trie = trie,
        unkId = unkId,
        unkScore = if !hasFinite then !minScore - 10.0 else ~20.0,
        byteFallback = byteFallback,
        byteIds = byteIds
      }
    end

  fun compileWordLevel (limits : NlpLimits.t) {vocab, unkToken}
      (addedTokens : added_token list) : compiled_wordlevel =
    let
      val count = List.length vocab
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, count)
      val tokToId = StringTable.new (if count < 16 then 16 else count * 2)
      val idToTok = IntTable.new (if count < 16 then 16 else count * 2)
      val () =
        List.app (fn (tok, id) =>
          if id < 0 then
            NlpError.fail (NlpError.Vocab, "negative WordLevel token id for '" ^ tok ^ "'")
          else if StringTable.member (tokToId, tok) then
            NlpError.fail (NlpError.Vocab, "duplicate WordLevel token '" ^ tok ^ "'")
          else
            (StringTable.insert (tokToId, tok, id);
             IntTable.insert (idToTok, id, tok))) vocab
      val unkId =
        case StringTable.find (tokToId, unkToken) of
          SOME id => id
        | NONE =>
            (case List.find (fn at => #content at = unkToken) addedTokens of
               SOME at => #id at
             | NONE =>
                 NlpError.fail (NlpError.Vocab, "WordLevel unkToken '" ^ unkToken ^ "' not in vocab"))
    in
      {
        tokToId = tokToId,
        idToTok = idToTok,
        unkToken = unkToken,
        unkId = unkId,
        count = count
      }
    end

  fun validateAddedTokens (limits : NlpLimits.t) (ats : added_token list) =
    let
      val () = NlpLimits.checkCap ("addedTokens", #maxVocabSize limits, List.length ats)
      val byId = IntTable.new 32
      val byStr = StringTable.new 32
      val () =
        List.app (fn at =>
          if #id at < 0 then
            NlpError.fail (NlpError.Vocab, "negative added_token id for '" ^ #content at ^ "'")
          else if #content at = "" then
            NlpError.fail (NlpError.Vocab, "empty added_token content")
          else
            (IntTable.insert (byId, #id at, at);
             StringTable.insert (byStr, #content at, at))) ats
    in
      (byId, byStr)
    end

  fun fromParts (limits : NlpLimits.t) parts : t =
    let
      val () = NlpLimits.validate limits
      val () =
        case #truncation parts of
          SOME tr =>
            if #maxLength tr < 0 orelse #stride tr < 0 then
              NlpError.fail (NlpError.Format, "truncation maxLength and stride must be non-negative")
            else ()
        | NONE => ()
      val () =
        case #padding parts of
          SOME pad =>
            (case #length pad of
               SOME L => if L < 0 then NlpError.fail (NlpError.Format, "padding length must be non-negative") else ()
             | NONE => ();
             case #padToMultipleOf pad of
               SOME m => if m <= 0 then NlpError.fail (NlpError.Format, "padToMultipleOf must be positive") else ()
             | NONE => ())
        | NONE => ()
      val (addedById, addedByStr) = validateAddedTokens limits (#addedTokens parts)
      val cNorm = Option.map (compileNormalizer limits 0) (#normalizer parts)
      val cPre = Option.map (compilePreTokenizer 0) (#preTokenizer parts)
      val cDec = Option.map (compileDecoder 0) (#decoder parts)
      val cMod =
        case #model parts of
          ModelBpe m => CModelBpe m
        | ModelWordPiece m => CModelWordPiece m
        | ModelUnigram u => CModelUnigram (compileUnigram limits u)
        | ModelWordLevel wl => CModelWordLevel (compileWordLevel limits wl (#addedTokens parts))
      val rawAts = List.filter (fn a => not (#normalized a)) (#addedTokens parts)
      val normAts = List.filter (fn a => #normalized a) (#addedTokens parts)
    in
      {
        limits = limits,
        rawNormalizer = #normalizer parts,
        rawPreTokenizer = #preTokenizer parts,
        rawModel = #model parts,
        rawPostProcessor = #postProcessor parts,
        rawDecoder = #decoder parts,
        cNormalizer = cNorm,
        cPreTokenizer = cPre,
        cModel = cMod,
        cDecoder = cDec,
        addedTokens = #addedTokens parts,
        rawAddedTokens = rawAts,
        normAddedTokens = normAts,
        addedById = addedById,
        addedByStr = addedByStr,
        truncation = #truncation parts,
        padding = #padding parts
      }
    end

  fun tokenToId (tok : t, s : string) : int option =
    let
      val modelRes =
        case #cModel tok of
          CModelBpe m => BpeTokenizer.tokenToId (m, s)
        | CModelWordPiece m => BpeTokenizer.wordPieceTokenToId (m, s)
        | CModelUnigram u => StringTable.find (#tokToId u, s)
        | CModelWordLevel wl => StringTable.find (#tokToId wl, s)
    in
      case modelRes of
        SOME id => SOME id
      | NONE => Option.map #id (StringTable.find (#addedByStr tok, s))
    end

  fun idToToken (tok : t, id : int) : string option =
    case IntTable.find (#addedById tok, id) of
      SOME at => SOME (#content at)
    | NONE =>
        (case #cModel tok of
           CModelBpe m => BpeTokenizer.idToToken (m, id)
         | CModelWordPiece m => BpeTokenizer.wordPieceIdToToken (m, id)
         | CModelUnigram u =>
             if id >= 0 andalso id < Vector.length (#idToTok u) then
               SOME (Vector.sub (#idToTok u, id))
             else NONE
         | CModelWordLevel wl => IntTable.find (#idToTok wl, id))

  fun vocabSize (tok : t) : int =
    let
      val baseCount =
        case #cModel tok of
          CModelBpe m => BpeTokenizer.vocabSize m
        | CModelWordPiece m => BpeTokenizer.wordPieceVocabSize m
        | CModelUnigram u => Vector.length (#idToTok u)
        | CModelWordLevel wl => #count wl
      fun baseHasId id =
        case #cModel tok of
          CModelBpe m => Option.isSome (BpeTokenizer.idToToken (m, id))
        | CModelWordPiece m => Option.isSome (BpeTokenizer.wordPieceIdToToken (m, id))
        | CModelUnigram u => id >= 0 andalso id < Vector.length (#idToTok u)
        | CModelWordLevel wl => IntTable.member (#idToTok wl, id)
      val seenExtra = IntTable.new 16
      val extra = ref 0
      val () =
        List.app (fn at =>
          let val id = #id at
          in
            if not (baseHasId id) andalso not (IntTable.member (seenExtra, id)) then
              (IntTable.insert (seenExtra, id, ()); extra := !extra + 1)
            else ()
          end) (#addedTokens tok)
    in
      baseCount + !extra
    end

  fun withTruncation (tok : t, trunc : truncation_options option) : t =
    let
      val () =
        case trunc of
          SOME tr =>
            if #maxLength tr < 0 orelse #stride tr < 0 then
              NlpError.fail (NlpError.Format, "truncation maxLength and stride must be non-negative")
            else ()
        | NONE => ()
    in
      {
        limits = #limits tok,
        rawNormalizer = #rawNormalizer tok,
        rawPreTokenizer = #rawPreTokenizer tok,
        rawModel = #rawModel tok,
        rawPostProcessor = #rawPostProcessor tok,
        rawDecoder = #rawDecoder tok,
        cNormalizer = #cNormalizer tok,
        cPreTokenizer = #cPreTokenizer tok,
        cModel = #cModel tok,
        cDecoder = #cDecoder tok,
        addedTokens = #addedTokens tok,
        rawAddedTokens = #rawAddedTokens tok,
        normAddedTokens = #normAddedTokens tok,
        addedById = #addedById tok,
        addedByStr = #addedByStr tok,
        truncation = trunc,
        padding = #padding tok
      }
    end

  fun withPadding (tok : t, pad : padding_options option) : t =
    let
      val () =
        case pad of
          SOME p =>
            (case #length p of
               SOME L => if L < 0 then NlpError.fail (NlpError.Format, "padding length must be non-negative") else ()
             | NONE => ();
             case #padToMultipleOf p of
               SOME m => if m <= 0 then NlpError.fail (NlpError.Format, "padToMultipleOf must be positive") else ()
             | NONE => ())
        | NONE => ()
    in
      {
        limits = #limits tok,
        rawNormalizer = #rawNormalizer tok,
        rawPreTokenizer = #rawPreTokenizer tok,
        rawModel = #rawModel tok,
        rawPostProcessor = #rawPostProcessor tok,
        rawDecoder = #rawDecoder tok,
        cNormalizer = #cNormalizer tok,
        cPreTokenizer = #cPreTokenizer tok,
        cModel = #cModel tok,
        cDecoder = #cDecoder tok,
        addedTokens = #addedTokens tok,
        rawAddedTokens = #rawAddedTokens tok,
        normAddedTokens = #normAddedTokens tok,
        addedById = #addedById tok,
        addedByStr = #addedByStr tok,
        truncation = #truncation tok,
        padding = pad
      }
    end

  (* ---- NormalizedString with piecewise affine byte-offset alignment ---- *)

  type norm_str = {
    text : string,
    origStart : int vector,
    origEnd : int vector,
    origBase : int,
    origLen : int
  }

  fun initNormStr (s : string, origBase : int) : norm_str =
    let
      val n = String.size s
      val os = Array.array (n, 0)
      val oe = Array.array (n, 0)
      fun fill i =
        if i >= n then ()
        else
          let
            val (_, w) = Utf8.next (s, i)
            val sb = origBase + i
            val eb = origBase + i + w
            fun setBytes j =
              if j >= i + w then ()
              else (Array.update (os, j, sb); Array.update (oe, j, eb); setBytes (j + 1))
          in
            setBytes i;
            fill (i + w)
          end
      val () = fill 0
    in
      {
        text = s,
        origStart = Array.vector os,
        origEnd = Array.vector oe,
        origBase = origBase,
        origLen = n
      }
    end

  fun mapNormSpan (ns : norm_str, curLo : int, curHi : int) : NlpSpan.byte_span =
    let
      val len = String.size (#text ns)
      val os = #origStart ns
      val oe = #origEnd ns
    in
      if len = 0 then
        {startByte = #origBase ns, endByte = #origBase ns}
      else if curLo >= curHi then
        let
          val p =
            if curLo < len then Vector.sub (os, curLo)
            else Vector.sub (oe, len - 1)
        in
          {startByte = p, endByte = p}
        end
      else
        let
          val lo = Int.max (0, Int.min (curLo, len - 1))
          val hi = Int.max (lo + 1, Int.min (curHi, len))
          fun scan (i, minS, maxE) =
            if i >= hi then {startByte = minS, endByte = maxE}
            else
              let
                val s0 = Vector.sub (os, i)
                val e0 = Vector.sub (oe, i)
              in
                scan (i + 1, Int.min (minS, s0), Int.max (maxE, e0))
              end
        in
          scan (lo + 1, Vector.sub (os, lo), Vector.sub (oe, lo))
        end
    end

  datatype norm_chunk =
      CopySlice of int * int
    | ReplaceSlice of int * int * string

  fun transformChunks (ns : norm_str, chunks : norm_chunk list) : norm_str =
    let
      val s = #text ns
      val os = #origStart ns
      val oe = #origEnd ns
      val buf = CharBuf.new (if String.size s < 16 then 16 else String.size s)
      val osDyn = DynArray.new (if String.size s < 16 then 16 else String.size s, 0)
      val oeDyn = DynArray.new (if String.size s < 16 then 16 else String.size s, 0)
      fun pushRep (oLo, oHi, rep) =
        let val m = String.size rep
        in
          CharBuf.pushString (buf, rep);
          let fun k i = if i >= m then () else (DynArray.push (osDyn, oLo); DynArray.push (oeDyn, oHi); k (i + 1))
          in k 0 end
        end
      fun pushCopy (lo, hi) =
        if hi <= lo then ()
        else
          let
            val () = CharBuf.pushString (buf, String.substring (s, lo, hi - lo))
            fun k i =
              if i >= hi then ()
              else (DynArray.push (osDyn, Vector.sub (os, i));
                    DynArray.push (oeDyn, Vector.sub (oe, i));
                    k (i + 1))
          in
            k lo
          end
      fun loop [] = ()
        | loop (CopySlice (lo, hi) :: rest) = (pushCopy (lo, hi); loop rest)
        | loop (ReplaceSlice (curLo, curHi, rep) :: rest) =
            let
              val {startByte = oLo, endByte = oHi} = mapNormSpan (ns, curLo, curHi)
            in
              pushRep (oLo, oHi, rep);
              loop rest
            end
      val () = loop chunks
    in
      {
        text = CharBuf.toString buf,
        origStart = DynArray.toVector osDyn,
        origEnd = DynArray.toVector oeDyn,
        origBase = #origBase ns,
        origLen = #origLen ns
      }
    end

  fun isSafeStarterForNorm (isComp : bool, isCompat : bool, cp : int) : bool =
    if cp < 0x80 then true
    else if Normalize.combiningClass cp <> 0 then false
    else if cp >= 0x1100 andalso cp <= 0x11FF then false
    else
      let
        fun isQcYes c =
          if isCompat then Normalize.quickCheckNFKCList [c] = Normalize.Yes
          else Normalize.quickCheckList [c] = Normalize.Yes
      in
        if isComp then
          let
            val qc =
              if isCompat then Normalize.quickCheckNFKCList [cp]
              else Normalize.quickCheckList [cp]
          in
            case qc of
              Normalize.Yes => true
            | Normalize.Maybe => false
            | Normalize.No =>
                let
                  val decomp = if isCompat then Normalize.nfkdList [cp] else Normalize.nfdList [cp]
                in
                  case decomp of
                    [] => true
                  | c0 :: _ =>
                      Normalize.combiningClass c0 = 0
                      andalso not (c0 >= 0x1100 andalso c0 <= 0x11FF)
                      andalso isQcYes c0
                end
          end
        else
          let
            val decomp = if isCompat then Normalize.nfkdList [cp] else Normalize.nfdList [cp]
          in
            case decomp of
              [] => true
            | c0 :: _ =>
                Normalize.combiningClass c0 = 0
                andalso not (c0 >= 0x1100 andalso c0 <= 0x11FF)
          end
      end

  fun applyUnicodeNorm (isComp : bool, isCompat : bool, normFn : string -> string) (ns : norm_str) : norm_str =
    let
      val s = #text ns
      val n = String.size s
      fun mkSeg (lo, hi) =
        let
          val piece = String.substring (s, lo, hi - lo)
          val normed = normFn piece
        in
          if normed = piece then CopySlice (lo, hi)
          else ReplaceSlice (lo, hi, normed)
        end
      fun go (i, segStart, acc) =
        if i >= n then
          if i > segStart then List.rev (mkSeg (segStart, i) :: acc)
          else List.rev acc
        else
          let
            val (cp, w) = Utf8.next (s, i)
          in
            if i > segStart andalso isSafeStarterForNorm (isComp, isCompat, cp) then
              go (i + w, i, mkSeg (segStart, i) :: acc)
            else
              go (i + w, segStart, acc)
          end
    in
      if n = 0 then ns else transformChunks (ns, go (0, 0, []))
    end

  fun applyLowercase (ns : norm_str) : norm_str =
    let
      val s = #text ns
      val n = String.size s
      fun scanScalars (i, hasSigma, acc) =
        if i >= n then (hasSigma, List.rev acc)
        else
          let
            val (cp, w) = Utf8.next (s, i)
          in
            scanScalars (i + w, hasSigma orelse cp = 0x3A3, (cp, i, i + w) :: acc)
          end
      val (hasSigma, scalars) = scanScalars (0, false, [])
    in
      if n = 0 then ns
      else if not hasSigma then
        let
          val chunks =
            List.map (fn (cp, sb, eb) =>
              if cp < 0x80 then
                if cp >= 0x41 andalso cp <= 0x5A then
                  ReplaceSlice (sb, eb, String.str (Char.chr (cp + 32)))
                else CopySlice (sb, eb)
              else
                let
                  val outV = CaseFold.toLowerCodes (Vector.fromList [cp])
                  val rep = Utf8.implode (Vector.foldr op:: [] outV)
                in
                  if rep = String.substring (s, sb, eb - sb) then CopySlice (sb, eb)
                  else ReplaceSlice (sb, eb, rep)
                end) scalars
        in
          transformChunks (ns, chunks)
        end
      else
        let
          val cpVec = Vector.fromList (List.map #1 scalars)
          val outVec = CaseFold.toLowerCodes cpVec
          val outLen = Vector.length outVec
          fun align ([], _, acc) = List.rev acc
            | align ((cp, sb, eb) :: rest, oi, acc) =
                let
                  val k =
                    if cp = 0x3A3 then 1
                    else Vector.length (CaseFold.toLowerCodes (Vector.fromList [cp]))
                  fun take (j, cps) =
                    if j >= k orelse oi + j >= outLen then Utf8.implode (List.rev cps)
                    else take (j + 1, Vector.sub (outVec, oi + j) :: cps)
                in
                  align (rest, oi + k, ReplaceSlice (sb, eb, take (0, [])) :: acc)
                end
        in
          transformChunks (ns, align (scalars, 0, []))
        end
    end

  fun applyStrip (left : bool, right : bool) (ns : norm_str) : norm_str =
    let
      val s = #text ns
      val n = String.size s
      fun findLeft i =
        if i >= n then n
        else
          let val (cp, w) = Utf8.next (s, i)
          in if CodePoint.isWhiteSpace cp then findLeft (i + w) else i end
      fun findRight i =
        let
          fun loop (pos, lastNonWsEnd) =
            if pos >= n then lastNonWsEnd
            else
              let val (cp, w) = Utf8.next (s, pos)
              in
                if CodePoint.isWhiteSpace cp then loop (pos + w, lastNonWsEnd)
                else loop (pos + w, pos + w)
              end
        in
          loop (i, i)
        end
      val lo = if left then findLeft 0 else 0
      val hi = if right then findRight lo else n
    in
      if lo = 0 andalso hi = n then ns
      else transformChunks (ns, [CopySlice (lo, hi)])
    end

  fun applyStripAccents (ns : norm_str) : norm_str =
    let
      val nsNfd = applyUnicodeNorm (false, false, Normalize.nfd) ns
      val s = #text nsNfd
      val n = String.size s
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val (cp, w) = Utf8.next (s, i)
            val chunk =
              if CodePoint.category cp = CodePoint.NonspacingMark then ReplaceSlice (i, i + w, "")
              else CopySlice (i, i + w)
          in
            go (i + w, chunk :: acc)
          end
    in
      if n = 0 then nsNfd else transformChunks (nsNfd, go (0, []))
    end

  fun findLiteralFrom (s : string, pat : string, from : int) : int option =
    let
      val n = String.size s
      val m = String.size pat
      fun matchAt i =
        let
          fun check j =
            if j >= m then true
            else if String.sub (s, i + j) = String.sub (pat, j) then check (j + 1)
            else false
        in
          i + m <= n andalso check 0
        end
      fun scan i =
        if i + m > n then NONE
        else if matchAt i then SOME i
        else scan (i + 1)
    in
      if m = 0 then NONE else scan from
    end

  fun applyReplaceLit (pat : string, content : string) (ns : norm_str) : norm_str =
    let
      val s = #text ns
      val n = String.size s
      val m = String.size pat
      fun go (pos, acc) =
        if pos >= n then List.rev acc
        else
          case findLiteralFrom (s, pat, pos) of
            NONE => List.rev (CopySlice (pos, n) :: acc)
          | SOME idx =>
              let
                val acc' =
                  if idx > pos then CopySlice (pos, idx) :: acc
                  else acc
              in
                go (idx + m, ReplaceSlice (idx, idx + m, content) :: acc')
              end
    in
      if m = 0 orelse n = 0 then ns else transformChunks (ns, go (0, []))
    end

  fun applyReplaceRe (re : Regex.regex, content : string) (ns : norm_str) : norm_str =
    let
      val s = #text ns
      val n = String.size s
      val matches =
        Regex.findAll (re, s)
          handle Regex.RegexError {message, ...} =>
            NlpError.fail (NlpError.Regex, "regex replace failed: " ^ message)
      fun build ([], pos, acc) =
            if pos < n then List.rev (CopySlice (pos, n) :: acc)
            else List.rev acc
        | build (m :: rest, pos, acc) =
            let
              val st = #start (#whole m)
              val len = #length (#whole m)
              val acc' =
                if st > pos then CopySlice (pos, st) :: acc
                else acc
            in
              build (rest, st + len, ReplaceSlice (st, st + len, content) :: acc')
            end
    in
      if List.null matches then ns else transformChunks (ns, build (matches, 0, []))
    end

  fun isCjkIdeograph (cp : int) : bool =
    (cp >= 0x4E00 andalso cp <= 0x9FFF)
    orelse (cp >= 0x3400 andalso cp <= 0x4DBF)
    orelse (cp >= 0x20000 andalso cp <= 0x2A6DF)
    orelse (cp >= 0x2A700 andalso cp <= 0x2B73F)
    orelse (cp >= 0x2B740 andalso cp <= 0x2B81F)
    orelse (cp >= 0x2B820 andalso cp <= 0x2CEAF)
    orelse (cp >= 0xF900 andalso cp <= 0xFAFF)
    orelse (cp >= 0x2F800 andalso cp <= 0x2FA1F)

  fun applyBertNormalizer {cleanText, handleChineseChars, stripAccents, lowercase} (ns : norm_str) : norm_str =
    let
      fun doClean ns0 =
        if not cleanText then ns0
        else
          let
            val s = #text ns0
            val n = String.size s
            fun isCtrl cp =
              if cp = 0 orelse cp = 0xFFFD then true
              else if cp = 9 orelse cp = 10 orelse cp = 13 then false
              else CodePoint.category cp = CodePoint.Control
            fun go (i, acc) =
              if i >= n then List.rev acc
              else
                let
                  val (cp, w) = Utf8.next (s, i)
                  val chunk =
                    if isCtrl cp then ReplaceSlice (i, i + w, "")
                    else if cp = 9 orelse cp = 10 orelse cp = 13 orelse CodePoint.isWhiteSpace cp then
                      ReplaceSlice (i, i + w, " ")
                    else CopySlice (i, i + w)
                in
                  go (i + w, chunk :: acc)
                end
          in
            if n = 0 then ns0 else transformChunks (ns0, go (0, []))
          end

      fun doCjk ns0 =
        if not handleChineseChars then ns0
        else
          let
            val s = #text ns0
            val n = String.size s
            fun go (i, acc) =
              if i >= n then List.rev acc
              else
                let
                  val (cp, w) = Utf8.next (s, i)
                  val chunk =
                    if isCjkIdeograph cp then
                      ReplaceSlice (i, i + w, " " ^ String.substring (s, i, w) ^ " ")
                    else CopySlice (i, i + w)
                in
                  go (i + w, chunk :: acc)
                end
          in
            if n = 0 then ns0 else transformChunks (ns0, go (0, []))
          end

      val ns1 = doClean ns
      val ns2 = doCjk ns1
      val doStrip = Option.getOpt (stripAccents, lowercase)
      val ns3 = if doStrip then applyStripAccents ns2 else ns2
      val ns4 = if lowercase then applyLowercase ns3 else ns3
    in
      ns4
    end

  fun applyPrecompiled {units, pool} (ns : norm_str) : norm_str =
    let
      val s = #text ns
      val n = String.size s
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          case precompiledPrefixSearch (units, pool, s, i) of
            SOME (endByte, rep) => go (endByte, ReplaceSlice (i, endByte, rep) :: acc)
          | NONE =>
              let val (_, w) = Utf8.next (s, i)
              in go (i + w, CopySlice (i, i + w) :: acc) end
    in
      if n = 0 then ns else transformChunks (ns, go (0, []))
    end

  fun applyNormByteLevel (ns : norm_str) : norm_str =
    let
      val s = #text ns
      val n = String.size s
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val b = Char.ord (String.sub (s, i))
            val rep = Utf8.encode (BpeTokenizer.byteToUnicodeScalar b)
          in
            go (i + 1, ReplaceSlice (i, i + 1, rep) :: acc)
          end
    in
      if n = 0 then ns else transformChunks (ns, go (0, []))
    end

  fun applyPrepend (pfx : string) (ns : norm_str) : norm_str =
    let
      val s = #text ns
      val n = String.size s
    in
      if n = 0 orelse pfx = "" then ns
      else transformChunks (ns, [ReplaceSlice (0, 0, pfx), CopySlice (0, n)])
    end

  fun runNormalizer (cn : c_normalizer) (ns : norm_str) : norm_str =
    case cn of
      CNormNfc => applyUnicodeNorm (true, false, Normalize.nfc) ns
    | CNormNfd => applyUnicodeNorm (false, false, Normalize.nfd) ns
    | CNormNfkc => applyUnicodeNorm (true, true, Normalize.nfkc) ns
    | CNormNfkd => applyUnicodeNorm (false, true, Normalize.nfkd) ns
    | CNormLowercase => applyLowercase ns
    | CNormStrip {left, right} => applyStrip (left, right) ns
    | CNormStripAccents => applyStripAccents ns
    | CNormReplaceLit {pattern, content} => applyReplaceLit (pattern, content) ns
    | CNormReplaceRe {re, content} => applyReplaceRe (re, content) ns
    | CNormBert x => applyBertNormalizer x ns
    | CNormPrecompiled x => applyPrecompiled x ns
    | CNormByteLevel => applyNormByteLevel ns
    | CNormPrepend p => applyPrepend p ns
    | CNormSequence seq => List.foldl (fn (sub, cur) => runNormalizer sub cur) ns seq

  (* ---- PreTokenizer execution ---- *)

  type pre_piece = {
    text : string,
    origStart : int vector,
    origEnd : int vector,
    origBase : int
  }

  fun normStrToPiece (ns : norm_str) : pre_piece = {
    text = #text ns,
    origStart = #origStart ns,
    origEnd = #origEnd ns,
    origBase = #origBase ns
  }

  fun subPiece (p : pre_piece, lo : int, hi : int) : pre_piece =
    let
      val len = hi - lo
      val os = Vector.tabulate (len, fn i => Vector.sub (#origStart p, lo + i))
      val oe = Vector.tabulate (len, fn i => Vector.sub (#origEnd p, lo + i))
      val base = if len > 0 then Vector.sub (os, 0) else #origBase p
    in
      {
        text = String.substring (#text p, lo, len),
        origStart = os,
        origEnd = oe,
        origBase = base
      }
    end

  fun concatPieces (ps : pre_piece list) : pre_piece =
    let
      val buf = CharBuf.new 32
      val osDyn = DynArray.new (32, 0)
      val oeDyn = DynArray.new (32, 0)
      val base =
        case ps of
          p :: _ => #origBase p
        | [] => 0
      val () =
        List.app (fn p =>
          (CharBuf.pushString (buf, #text p);
           Vector.app (fn x => DynArray.push (osDyn, x)) (#origStart p);
           Vector.app (fn x => DynArray.push (oeDyn, x)) (#origEnd p))) ps
    in
      {
        text = CharBuf.toString buf,
        origStart = DynArray.toVector osDyn,
        origEnd = DynArray.toVector oeDyn,
        origBase = base
      }
    end

  fun pieceToNormStr (p : pre_piece) : norm_str = {
    text = #text p,
    origStart = #origStart p,
    origEnd = #origEnd p,
    origBase = #origBase p,
    origLen = String.size (#text p)
  }

  fun splitByMatches (p : pre_piece, matches : (int * int) list, behavior : split_delimiter_behavior, invert : bool)
      : pre_piece list =
    let
      val n = String.size (#text p)
      (* Build tagged intervals (isDelim, lo, hi) *)
      fun collect ([], pos, acc) =
            let
              val acc' = if pos < n then (invert, pos, n) :: acc else acc
            in
              List.rev acc'
            end
        | collect ((lo, hi) :: rest, pos, acc) =
            let
              val acc1 = if lo > pos then (invert, pos, lo) :: acc else acc
              val acc2 = if hi > lo then (not invert, lo, hi) :: acc1 else acc1
            in
              collect (rest, hi, acc2)
            end
      val segs = collect (matches, 0, [])

      (* Merge adjacent delimiters when behavior = Contiguous *)
      fun mergeContig [] = []
        | mergeContig [(d, lo, hi)] = [(d, lo, hi)]
        | mergeContig ((true, lo1, hi1) :: (true, lo2, hi2) :: rest) =
            if hi1 = lo2 then mergeContig ((true, lo1, hi2) :: rest)
            else (true, lo1, hi1) :: mergeContig ((true, lo2, hi2) :: rest)
        | mergeContig (x :: rest) = x :: mergeContig rest

      fun applyBehavior ([], acc) = List.rev acc
        | applyBehavior ((false, lo, hi) :: rest, acc) =
            applyBehavior (rest, subPiece (p, lo, hi) :: acc)
        | applyBehavior ((true, lo, hi) :: rest, acc) =
            case behavior of
              Removed => applyBehavior (rest, acc)
            | Isolated => applyBehavior (rest, subPiece (p, lo, hi) :: acc)
            | Contiguous => applyBehavior (rest, subPiece (p, lo, hi) :: acc)
            | MergedWithPrevious =>
                (case acc of
                   prev :: accRest =>
                     applyBehavior (rest, concatPieces [prev, subPiece (p, lo, hi)] :: accRest)
                 | [] => applyBehavior (rest, subPiece (p, lo, hi) :: acc))
            | MergedWithNext =>
                (case rest of
                   (false, loN, hiN) :: restTail =>
                     applyBehavior (restTail, concatPieces [subPiece (p, lo, hi), subPiece (p, loN, hiN)] :: acc)
                 | _ => applyBehavior (rest, subPiece (p, lo, hi) :: acc))
    in
      case behavior of
        Contiguous => applyBehavior (mergeContig segs, [])
      | _ => applyBehavior (segs, [])
    end

  fun isAsciiPunctChar c =
    let val o0 = Char.ord c
    in (o0 >= 33 andalso o0 <= 47)
       orelse (o0 >= 58 andalso o0 <= 64)
       orelse (o0 >= 91 andalso o0 <= 96)
       orelse (o0 >= 123 andalso o0 <= 126)
    end

  fun isPunctuationCp cp =
    if cp < 0x80 then isAsciiPunctChar (Char.chr cp)
    else CodePoint.major (CodePoint.category cp) = CodePoint.Punctuation

  fun isDigitCp cp =
    if cp < 0x80 then cp >= 48 andalso cp <= 57
    else CodePoint.category cp = CodePoint.DecimalNumber

  fun runPreSingle (cp : c_pre_tokenizer) (p : pre_piece) : pre_piece list =
    let
      val s = #text p
      val n = String.size s
    in
      if n = 0 then []
      else
        case cp of
          CPreByteLevel {addPrefixSpace, useRegex, ...} =>
            let
              val ns0 = pieceToNormStr p
              val ns1 =
                if addPrefixSpace andalso String.sub (#text ns0, 0) <> #" " then
                  applyPrepend " " ns0
                else ns0
              val p1 = normStrToPiece ns1
              val chunks =
                if useRegex then
                  let
                    val re = getGpt2Regex ()
                    val ms =
                      Regex.findAll (re, #text p1)
                        handle Regex.RegexError {message, ...} =>
                          NlpError.fail (NlpError.Regex, "ByteLevel regex failed: " ^ message)
                  in
                    List.map (fn m => subPiece (p1, #start (#whole m), #start (#whole m) + #length (#whole m))) ms
                  end
                else [p1]
            in
              List.map (fn ch => normStrToPiece (applyNormByteLevel (pieceToNormStr ch))) chunks
            end

        | CPreMetaspace {replacement, prependScheme, split} =>
            let
              val ns0 = pieceToNormStr p
              val s0 = #text ns0
              val repChar0 =
                let
                  fun go (i, acc) =
                    if i >= String.size s0 then List.rev acc
                    else
                      let val (c, w) = Utf8.next (s0, i)
                      in
                        if c = 32 then go (i + w, ReplaceSlice (i, i + w, replacement) :: acc)
                        else go (i + w, CopySlice (i, i + w) :: acc)
                      end
                in
                  transformChunks (ns0, go (0, []))
                end
              val ns1 =
                if prependScheme = "always" andalso not (String.isPrefix replacement (#text repChar0)) then
                  applyPrepend replacement repChar0
                else repChar0
              val p1 = normStrToPiece ns1
            in
              if not split orelse replacement = "" then [p1]
              else
                let
                  val s1 = #text p1
                  val rLen = String.size replacement
                  fun findAllLit (pos, acc) =
                    case findLiteralFrom (s1, replacement, pos) of
                      NONE => List.rev acc
                    | SOME idx => findAllLit (idx + rLen, (idx, idx + rLen) :: acc)
                  val ms = findAllLit (0, [])
                in
                  splitByMatches (p1, ms, MergedWithNext, false)
                end
            end

        | CPreWhitespace =>
            let
              val re = getWhitespaceRegex ()
              val ms =
                Regex.findAll (re, s)
                  handle Regex.RegexError {message, ...} =>
                    NlpError.fail (NlpError.Regex, "Whitespace regex failed: " ^ message)
            in
              List.map (fn m => subPiece (p, #start (#whole m), #start (#whole m) + #length (#whole m))) ms
            end

        | CPreWhitespaceSplit =>
            let
              fun scan (i, acc) =
                if i >= n then List.rev acc
                else
                  let val (c, w) = Utf8.next (s, i)
                  in if CodePoint.isWhiteSpace c then scan (i + w, (i, i + w) :: acc)
                     else scan (i + w, acc) end
            in
              splitByMatches (p, scan (0, []), Removed, false)
            end

        | CPreBert =>
            let
              fun scanWs (i, acc) =
                if i >= n then List.rev acc
                else
                  let val (c, w) = Utf8.next (s, i)
                  in if CodePoint.isWhiteSpace c then scanWs (i + w, (i, i + w) :: acc)
                     else scanWs (i + w, acc) end
              val nonWs = splitByMatches (p, scanWs (0, []), Removed, false)
              fun splitPunct piece =
                let
                  val ps = #text piece
                  val pn = String.size ps
                  fun scanP (i, acc) =
                    if i >= pn then List.rev acc
                    else
                      let val (c, w) = Utf8.next (ps, i)
                      in if isPunctuationCp c then scanP (i + w, (i, i + w) :: acc)
                         else scanP (i + w, acc) end
                in
                  splitByMatches (piece, scanP (0, []), Isolated, false)
                end
            in
              List.concat (List.map splitPunct nonWs)
            end

        | CPrePunctuation behavior =>
            let
              fun scan (i, acc) =
                if i >= n then List.rev acc
                else
                  let val (c, w) = Utf8.next (s, i)
                  in if isPunctuationCp c then scan (i + w, (i, i + w) :: acc)
                     else scan (i + w, acc) end
            in
              splitByMatches (p, scan (0, []), behavior, false)
            end

        | CPreDigits {individualDigits} =>
            let
              fun scan (i, curStart, acc) =
                if i >= n then
                  let val acc' = case curStart of SOME st => (st, n) :: acc | NONE => acc
                  in List.rev acc' end
                else
                  let val (c, w) = Utf8.next (s, i)
                  in
                    if isDigitCp c then
                      if individualDigits then
                        scan (i + w, NONE, (i, i + w) :: acc)
                      else
                        (case curStart of
                           SOME _ => scan (i + w, curStart, acc)
                         | NONE => scan (i + w, SOME i, acc))
                    else
                      let val acc' = case curStart of SOME st => (st, i) :: acc | NONE => acc
                      in scan (i + w, NONE, acc') end
                  end
            in
              splitByMatches (p, scan (0, NONE, []), Isolated, false)
            end

        | CPreSplitLit {pattern, behavior, invert} =>
            let
              val m = String.size pattern
              fun scan (pos, acc) =
                if m = 0 then []
                else
                  case findLiteralFrom (s, pattern, pos) of
                    NONE => List.rev acc
                  | SOME idx => scan (idx + m, (idx, idx + m) :: acc)
            in
              if m = 0 then [p]
              else splitByMatches (p, scan (0, []), behavior, invert)
            end

        | CPreSplitRe {re, behavior, invert} =>
            let
              val ms =
                Regex.findAll (re, s)
                  handle Regex.RegexError {message, ...} =>
                    NlpError.fail (NlpError.Regex, "Split regex failed: " ^ message)
              val spans = List.map (fn m => (#start (#whole m), #start (#whole m) + #length (#whole m))) ms
            in
              splitByMatches (p, spans, behavior, invert)
            end

        | CPreUnicodeScripts =>
            let
              fun collect (i, cps, offs) =
                if i >= n then (Vector.fromList (List.rev cps), Vector.fromList (List.rev (n :: offs)))
                else
                  let val (c, w) = Utf8.next (s, i)
                  in collect (i + w, c :: cps, i :: offs) end
              val (cpVec, offVec) = collect (0, [], [])
              val scripts = Script.resolveScripts cpVec
              val numCps = Vector.length cpVec
              fun group (idx, startIdx, curSc, acc) =
                if idx >= numCps then
                  if idx > startIdx then
                    List.rev (subPiece (p, Vector.sub (offVec, startIdx), n) :: acc)
                  else List.rev acc
                else
                  let val sc = Vector.sub (scripts, idx)
                  in
                    if sc = curSc then group (idx + 1, startIdx, curSc, acc)
                    else
                      let
                        val piece = subPiece (p, Vector.sub (offVec, startIdx), Vector.sub (offVec, idx))
                      in
                        group (idx + 1, idx, sc, piece :: acc)
                      end
                  end
            in
              if numCps = 0 then []
              else group (1, 0, Vector.sub (scripts, 0), [])
            end

        | CPreSequence seq =>
            List.foldl (fn (sub, pieces) =>
              List.concat (List.map (runPreSingle sub) pieces)) [p] seq
    end

  fun runPreTokenizer (cpOpt : c_pre_tokenizer option, ns : norm_str) : pre_piece list =
    let
      val base = normStrToPiece ns
    in
      if String.size (#text base) = 0 then []
      else
        case cpOpt of
          NONE => [base]
        | SOME (CPreMetaspace {replacement, prependScheme, split}) =>
            let
              (* Handle prependScheme = "first" on the whole segment once *)
              val effScheme = if prependScheme = "first" then "always" else prependScheme
              val cp' = CPreMetaspace {replacement = replacement, prependScheme = effScheme, split = split}
            in
              runPreSingle cp' base
            end
        | SOME cp => runPreSingle cp base
    end

  (* ---- Model encoding over pre_piece ---- *)

  type tok_item = {
    id : int,
    token : string,
    offset : NlpSpan.byte_span,
    typeId : int,
    special : bool,
    wordId : int option,
    seqId : int option
  }

  fun encodeUnigramPiece (u : compiled_unigram) (w : string) : BpeTokenizer.token_span list =
    let
      val n = String.size w
    in
      if n = 0 then []
      else
        let
          val bestScore = Array.array (n + 1, Real.negInf)
          val bestPrev = Array.array (n + 1, ~1)
          val bestTok = Array.array (n + 1, ~1)
          val () = Array.update (bestScore, 0, 0.0)
          val scores = #scores u
          val trie = #trie u
          val unkIdOpt = #unkId u
          val unkScore = #unkScore u

          fun dp pos =
            if pos >= n then ()
            else
              let
                val (_, charW) = Utf8.next (w, pos)
                val scPos = Array.sub (bestScore, pos)
              in
                if Real.isFinite scPos then
                  let
                    val matches = NlpTrie.DaTrie.commonPrefixSearch (trie, w, pos)
                    val matchedSingle = ref false
                    val () =
                      List.app (fn (bLen, tid) =>
                        if bLen > 0 andalso (case unkIdOpt of SOME uid => tid <> uid | NONE => true) then
                          let
                            val cand = scPos + Vector.sub (scores, tid)
                          in
                            if bLen = charW then matchedSingle := true else ();
                            if cand > Array.sub (bestScore, pos + bLen) then
                              (Array.update (bestScore, pos + bLen, cand);
                               Array.update (bestPrev, pos + bLen, pos);
                               Array.update (bestTok, pos + bLen, tid))
                            else ()
                          end
                        else ()) matches
                    val () =
                      if not (!matchedSingle) then
                        let val cand = scPos + unkScore
                        in
                          if cand > Array.sub (bestScore, pos + charW) then
                            (Array.update (bestScore, pos + charW, cand);
                             Array.update (bestPrev, pos + charW, pos);
                             Array.update (bestTok, pos + charW, ~2))
                          else ()
                        end
                      else ()
                  in
                    dp (pos + charW)
                  end
                else
                  dp (pos + charW)
              end
          val () = dp 0

          fun emitUnk (sb, eb, acc) =
            case #byteIds u of
              SOME bVec =>
                let
                  fun pushB (i, a) =
                    if i >= eb then a
                    else
                      let val b = Char.ord (String.sub (w, i))
                      in
                        case Vector.sub (bVec, b) of
                          SOME bid =>
                            pushB (i + 1, {
                              id = bid,
                              token = Vector.sub (#idToTok u, bid),
                              startByte = sb,
                              endByte = eb
                            } :: a)
                        | NONE =>
                            (case unkIdOpt of
                               SOME uid =>
                                 [{id = uid, token = Vector.sub (#idToTok u, uid), startByte = sb, endByte = eb}]
                             | NONE =>
                                 NlpError.fail (NlpError.Vocab, "Unigram missing byteFallback or unkId"))
                      end
                in
                  pushB (sb, acc)
                end
            | NONE =>
                (case unkIdOpt of
                   SOME uid =>
                     let val unkTok = Vector.sub (#idToTok u, uid)
                     in
                       case acc of
                         prev :: rest =>
                           if #id prev = uid andalso #endByte prev = sb then
                             {id = uid, token = unkTok, startByte = #startByte prev, endByte = eb} :: rest
                           else
                             {id = uid, token = unkTok, startByte = sb, endByte = eb} :: acc
                       | [] => [{id = uid, token = unkTok, startByte = sb, endByte = eb}]
                     end
                 | NONE => NlpError.fail (NlpError.Vocab, "Unigram missing unkId for unknown scalar"))

          fun backtrack (pos, rawSegs) =
            if pos <= 0 then rawSegs
            else
              let
                val prev = Array.sub (bestPrev, pos)
                val tid = Array.sub (bestTok, pos)
              in
                if prev < 0 then
                  NlpError.fail (NlpError.Model, "Unigram Viterbi failed to reach end of input")
                else
                  backtrack (prev, (tid, prev, pos) :: rawSegs)
              end
          val segs = backtrack (n, [])
          fun buildOut ([], acc) = List.rev acc
            | buildOut ((tid, sb, eb) :: rest, acc) =
                if tid = ~2 then buildOut (rest, emitUnk (sb, eb, acc))
                else
                  buildOut (rest, {
                    id = tid,
                    token = Vector.sub (#idToTok u, tid),
                    startByte = sb,
                    endByte = eb
                  } :: acc)
        in
          buildOut (segs, [])
        end
    end

  fun encodeModelPiece (cm : c_model, p : pre_piece, wordIdx : int, seqIdx : int) : tok_item list =
    let
      val ns = pieceToNormStr p
      val s = #text p
      val spans =
        case cm of
          CModelBpe m => BpeTokenizer.encodeBpeWithOffsets m s
        | CModelWordPiece m => BpeTokenizer.encodeWordPieceWithOffsets m s
        | CModelUnigram u => encodeUnigramPiece u s
        | CModelWordLevel wl =>
            (case StringTable.find (#tokToId wl, s) of
               SOME id => [{id = id, token = s, startByte = 0, endByte = String.size s}]
             | NONE => [{id = #unkId wl, token = #unkToken wl, startByte = 0, endByte = String.size s}])
    in
      List.map (fn sp => {
        id = #id sp,
        token = #token sp,
        offset = mapNormSpan (ns, #startByte sp, #endByte sp),
        typeId = 0,
        special = false,
        wordId = SOME wordIdx,
        seqId = SOME seqIdx
      }) spans
    end

  (* ---- AddedTokens matcher ---- *)

  datatype seg_part =
      TextPart of {text : string, base : int}
    | AddedPart of {at : added_token, span : NlpSpan.byte_span}

  fun isWordCharCp cp =
    if cp < 0x80 then
      (cp >= 65 andalso cp <= 90)
      orelse (cp >= 97 andalso cp <= 122)
      orelse (cp >= 48 andalso cp <= 57)
      orelse cp = 95
    else
      case CodePoint.major (CodePoint.category cp) of
        CodePoint.Letter => true
      | CodePoint.Number => true
      | _ => false

  fun scalarBefore (s : string, pos : int) : int option =
    if pos <= 0 then NONE
    else
      let
        fun findLead i =
          if i < 0 then 0
          else
            let val b = Char.ord (String.sub (s, i))
            in if b >= 0x80 andalso b < 0xC0 then findLead (i - 1) else i end
        val lead = findLead (pos - 1)
        val (cp, _) = Utf8.next (s, lead)
      in
        SOME cp
      end

  fun splitOnAddedTokens (ats : added_token list, s : string, base : int) : seg_part list =
    let
      val n = String.size s
      fun checkSingleWord (matchStart, matchEnd) =
        let
          val okLeft =
            case scalarBefore (s, matchStart) of
              NONE => true
            | SOME cp => not (isWordCharCp cp)
          val okRight =
            if matchEnd >= n then true
            else
              let val (cp, _) = Utf8.next (s, matchEnd)
              in not (isWordCharCp cp) end
        in
          okLeft andalso okRight
        end

      fun findNextMatch (fromPos : int) : (added_token * int * int * int) option =
        (* Returns (at, spanStart, matchStart, spanEnd) for earliest start, longest match *)
        let
          fun scan i =
            if i >= n then NONE
            else
              let
                fun tryTokens ([], best) = best
                  | tryTokens (at :: rest, best) =
                      let
                        val pat = #content at
                        val m = String.size pat
                        fun matchesAt () =
                          i + m <= n
                          andalso String.substring (s, i, m) = pat
                          andalso (not (#singleWord at) orelse checkSingleWord (i, i + m))
                      in
                        if matchesAt () then
                          let
                            val isBetter =
                              case best of
                                NONE => true
                              | SOME (_, _, _, bestEnd) => i + m > bestEnd
                            val best' =
                              if isBetter then SOME (at, i, i, i + m) else best
                          in
                            tryTokens (rest, best')
                          end
                        else tryTokens (rest, best)
                      end
              in
                case tryTokens (ats, NONE) of
                  SOME (at, _, ms, me) =>
                    let
                      fun expandLeft p =
                        if p <= fromPos then fromPos
                        else
                          case scalarBefore (s, p) of
                            SOME cp =>
                              if CodePoint.isWhiteSpace cp then
                                let
                                  fun findLead j =
                                    let val b = Char.ord (String.sub (s, j))
                                    in if b >= 0x80 andalso b < 0xC0 then findLead (j - 1) else j end
                                in
                                  expandLeft (findLead (p - 1))
                                end
                              else p
                          | NONE => p
                      fun expandRight p =
                        if p >= n then n
                        else
                          let val (cp, w) = Utf8.next (s, p)
                          in if CodePoint.isWhiteSpace cp then expandRight (p + w) else p end
                      val spanStart = if #lstrip at then expandLeft ms else ms
                      val spanEnd = if #rstrip at then expandRight me else me
                    in
                      SOME (at, spanStart, ms, spanEnd)
                    end
                | NONE =>
                    let val (_, w) = Utf8.next (s, i)
                    in scan (i + w) end
              end
        in
          scan fromPos
        end

      fun go (pos, acc) =
        if pos >= n then List.rev acc
        else
          case findNextMatch pos of
            NONE => List.rev (TextPart {text = String.substring (s, pos, n - pos), base = base + pos} :: acc)
          | SOME (at, spStart, _, spEnd) =>
              let
                val acc1 =
                  if spStart > pos then
                    TextPart {text = String.substring (s, pos, spStart - pos), base = base + pos} :: acc
                  else acc
                val acc2 =
                  AddedPart {at = at, span = {startByte = base + spStart, endByte = base + spEnd}} :: acc1
              in
                go (spEnd, acc2)
              end
    in
      if List.null ats orelse n = 0 then
        if n = 0 then [] else [TextPart {text = s, base = base}]
      else
        go (0, [])
    end

  fun encodeSingleRaw (tok : t) (seqIdx : int) (s : string) : tok_item list =
    let
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes (#limits tok), String.size s)
      val rawSegs = splitOnAddedTokens (#rawAddedTokens tok, s, 0)
      val wordCounter = ref 0

      fun processNormalizedPart (ns : norm_str) : tok_item list =
        let
          val normAts = #normAddedTokens tok
          val subParts = splitOnAddedTokens (normAts, #text ns, 0)
        in
          List.concat (List.map (fn sp =>
            case sp of
              AddedPart {at, span} =>
                [{
                  id = #id at,
                  token = #content at,
                  offset = mapNormSpan (ns, #startByte span, #endByte span),
                  typeId = 0,
                  special = #special at,
                  wordId = NONE,
                  seqId = SOME seqIdx
                }]
            | TextPart {text, base} =>
                let
                  val subNs =
                    if base = 0 andalso String.size text = String.size (#text ns) then ns
                    else
                      let
                        val len = String.size text
                        val os = Vector.tabulate (len, fn i => Vector.sub (#origStart ns, base + i))
                        val oe = Vector.tabulate (len, fn i => Vector.sub (#origEnd ns, base + i))
                      in
                        {text = text, origStart = os, origEnd = oe, origBase = #origBase ns, origLen = len}
                      end
                  val pieces = runPreTokenizer (#cPreTokenizer tok, subNs)
                in
                  List.concat (List.map (fn piece =>
                    let
                      val wi = !wordCounter
                      val () = wordCounter := wi + 1
                    in
                      encodeModelPiece (#cModel tok, piece, wi, seqIdx)
                    end) pieces)
                end) subParts)
        end

      fun processRawPart (TextPart {text, base}) =
            let
              val ns0 = initNormStr (text, base)
              val ns1 =
                case #cNormalizer tok of
                  NONE => ns0
                | SOME cn => runNormalizer cn ns0
            in
              processNormalizedPart ns1
            end
        | processRawPart (AddedPart {at, span}) =
            [{
              id = #id at,
              token = #content at,
              offset = span,
              typeId = 0,
              special = #special at,
              wordId = NONE,
              seqId = SOME seqIdx
            }]
    in
      List.concat (List.map processRawPart rawSegs)
    end

  (* ---- PostProcessor execution ---- *)

  fun trimByteLevelOffsets (origText : string, items : tok_item list) : tok_item list =
    let
      val n = String.size origText
      fun isWsChar ch = ch = #" " orelse ch = #"\t" orelse ch = #"\n" orelse ch = #"\r"
      fun trimOne (it : tok_item) =
        if #special it then it
        else
          let
            val lo = #startByte (#offset it)
            val hi = #endByte (#offset it)
            fun trimL p = if p < hi andalso p < n andalso isWsChar (String.sub (origText, p)) then trimL (p + 1) else p
            fun trimR p = if p > lo andalso p <= n andalso p > 0 andalso isWsChar (String.sub (origText, p - 1)) then trimR (p - 1) else p
            val lo' = trimL lo
            val hi' = trimR hi
          in
            if lo' < hi' then
              {
                id = #id it, token = #token it,
                offset = {startByte = lo', endByte = hi'},
                typeId = #typeId it, special = #special it,
                wordId = #wordId it, seqId = #seqId it
              }
            else it
          end
    in
      List.map trimOne items
    end

  fun resolveSpecialToken (tok : t) (name : string) : (int * string) =
    case tokenToId (tok, name) of
      SOME id => (id, name)
    | NONE => NlpError.fail (NlpError.Vocab, "post-processor special token '" ^ name ^ "' not in vocab")

  fun applyPostProcessor (tok : t) (ppOpt : post_processor option) (addSpecial : bool)
      (origA : string, itemsA : tok_item list)
      (pairOpt : (string * tok_item list) option) : tok_item list =
    let
      fun setType tid (it : tok_item) : tok_item = {
        id = #id it, token = #token it, offset = #offset it,
        typeId = tid, special = #special it, wordId = #wordId it, seqId = #seqId it
      }
      fun mkSpecial (id, token, tid) : tok_item = {
        id = id, token = token, offset = {startByte = 0, endByte = 0},
        typeId = tid, special = true, wordId = NONE, seqId = NONE
      }
      fun runOne (pp : post_processor) (curA : tok_item list) (curBOpt : tok_item list option) : tok_item list =
        case pp of
          PostByteLevel {trimOffsets} =>
            let
              val a' = if trimOffsets then trimByteLevelOffsets (origA, curA) else curA
              val b' =
                case (curBOpt, pairOpt) of
                  (SOME bs, SOME (origB, _)) => if trimOffsets then trimByteLevelOffsets (origB, bs) else bs
                | (SOME bs, NONE) => bs
                | (NONE, _) => []
            in
              a' @ b'
            end
        | PostBert {sep = (sepTok, sepId), cls = (clsTok, clsId)} =>
            if not addSpecial then
              curA @ Option.getOpt (curBOpt, [])
            else
              let
                val clsItem = mkSpecial (clsId, clsTok, 0)
                val sepItem0 = mkSpecial (sepId, sepTok, 0)
              in
                case curBOpt of
                  NONE => [clsItem] @ List.map (setType 0) curA @ [sepItem0]
                | SOME curB =>
                    let val sepItem1 = mkSpecial (sepId, sepTok, 1)
                    in [clsItem] @ List.map (setType 0) curA @ [sepItem0] @ List.map (setType 1) curB @ [sepItem1] end
              end
        | PostRoberta {sep = (sepTok, sepId), cls = (clsTok, clsId), trimOffsets, ...} =>
            let
              val a' = if trimOffsets then trimByteLevelOffsets (origA, curA) else curA
              val bOpt' =
                case (curBOpt, pairOpt) of
                  (SOME bs, SOME (origB, _)) => SOME (if trimOffsets then trimByteLevelOffsets (origB, bs) else bs)
                | (SOME bs, NONE) => SOME bs
                | (NONE, _) => NONE
            in
              if not addSpecial then
                a' @ Option.getOpt (bOpt', [])
              else
                let
                  val clsItem = mkSpecial (clsId, clsTok, 0)
                  val sepItem = mkSpecial (sepId, sepTok, 0)
                in
                  case bOpt' of
                    NONE => [clsItem] @ List.map (setType 0) a' @ [sepItem]
                  | SOME b' => [clsItem] @ List.map (setType 0) a' @ [sepItem, sepItem] @ List.map (setType 0) b' @ [sepItem]
                end
            end
        | PostTemplate {single, pair, specialTokens} =>
            let
              val tpl = case curBOpt of NONE => single | SOME _ => pair
              fun findSpecial idName =
                case List.find (fn st => #id st = idName) specialTokens of
                  SOME st =>
                    ListPair.map (fn (tid, tstr) => (tid, tstr)) (#ids st, #tokens st)
                | NONE => [resolveSpecialToken tok idName]
              fun expandPiece (TplSequence {id, typeId}) =
                    if id = "A" then List.map (setType typeId) curA
                    else if id = "B" then List.map (setType typeId) (Option.getOpt (curBOpt, []))
                    else []
                | expandPiece (TplSpecialToken {id, typeId}) =
                    if not addSpecial then []
                    else List.map (fn (tid, tstr) => mkSpecial (tid, tstr, typeId)) (findSpecial id)
            in
              List.concat (List.map expandPiece tpl)
            end
        | PostSequence ps =>
            (* Chain sequence trimming/post-processing cleanly *)
            let
              fun step ([], cur) = cur
                | step (PostByteLevel {trimOffsets} :: rest, cur) =
                    if trimOffsets then
                      let
                        val trimmed =
                          List.map (fn it =>
                            if #seqId it = SOME 0 then hd (trimByteLevelOffsets (origA, [it]))
                            else if #seqId it = SOME 1 then
                              case pairOpt of
                                SOME (origB, _) => hd (trimByteLevelOffsets (origB, [it]))
                              | NONE => it
                            else it) cur
                      in
                        step (rest, trimmed)
                      end
                    else step (rest, cur)
                | step (p :: rest, cur) =
                    let
                      val aPart = List.filter (fn it => #seqId it = SOME 0 andalso not (#special it)) cur
                      val bPart = List.filter (fn it => #seqId it = SOME 1 andalso not (#special it)) cur
                      val nextCur =
                        case curBOpt of
                          NONE => runOne p aPart NONE
                        | SOME _ => runOne p aPart (SOME bPart)
                    in
                      step (rest, nextCur)
                    end
            in
              step (ps, curA @ Option.getOpt (curBOpt, []))
            end
    in
      case ppOpt of
        NONE => itemsA @ Option.getOpt (Option.map #2 pairOpt, [])
      | SOME pp => runOne pp itemsA (Option.map #2 pairOpt)
    end

  (* ---- Truncation, Overflowing, Padding ---- *)

  fun itemsToEncoding (items : tok_item list, padMask : int list, ovfs : encoding list) : encoding =
    Encoding {
      ids = Vector.fromList (List.map #id items),
      tokens = Vector.fromList (List.map #token items),
      offsets = Vector.fromList (List.map #offset items),
      typeIds = Vector.fromList (List.map #typeId items),
      attentionMask = Vector.fromList padMask,
      specialTokensMask = Vector.fromList (List.map (fn it => if #special it then 1 else 0) items),
      wordIds = Vector.fromList (List.map #wordId items),
      sequenceIds = Vector.fromList (List.map #seqId items),
      overflowing = ovfs
    }

  fun applyTruncation (limits : NlpLimits.t) (trOpt : truncation_options option) (items : tok_item list)
      : tok_item list * tok_item list list =
    case trOpt of
      NONE => (items, [])
    | SOME {maxLength, strategy, stride} =>
        let
          val total = List.length items
        in
          if total <= maxLength then (items, [])
          else
            let
              val seqACount = List.length (List.filter (fn it => #seqId it = SOME 0 andalso not (#special it)) items)
              val seqBCount = List.length (List.filter (fn it => #seqId it = SOME 1 andalso not (#special it)) items)
              val numSpecial = total - seqACount - seqBCount
              val () =
                if maxLength < numSpecial then
                  NlpError.fail (
                    NlpError.Format,
                    "truncation maxLength (" ^ Int.toString maxLength
                    ^ ") smaller than special token count (" ^ Int.toString numSpecial ^ ")"
                  )
                else ()
              val maxContent = maxLength - numSpecial
              val excess = total - maxLength

              fun computeKeep (a, b, rem) =
                if rem <= 0 then (a, b)
                else
                  case strategy of
                    LongestFirst =>
                      if a >= b then
                        if a <= 0 then NlpError.fail (NlpError.Format, "cannot truncate empty sequence")
                        else computeKeep (a - 1, b, rem - 1)
                      else
                        computeKeep (a, b - 1, rem - 1)
                  | OnlyFirst =>
                      if a < rem then NlpError.fail (NlpError.Format, "OnlyFirst truncation cannot reach maxLength")
                      else (a - rem, b)
                  | OnlySecond =>
                      if b < rem then NlpError.fail (NlpError.Format, "OnlySecond truncation cannot reach maxLength")
                      else (a, b - rem)

              val (keepA, keepB) = computeKeep (seqACount, seqBCount, excess)

              fun takeKeep ([], _, _, acc) = List.rev acc
                | takeKeep (it :: rest, aLeft, bLeft, acc) =
                    if #special it then takeKeep (rest, aLeft, bLeft, it :: acc)
                    else if #seqId it = SOME 0 then
                      if aLeft > 0 then takeKeep (rest, aLeft - 1, bLeft, it :: acc)
                      else takeKeep (rest, 0, bLeft, acc)
                    else if #seqId it = SOME 1 then
                      if bLeft > 0 then takeKeep (rest, aLeft, bLeft - 1, it :: acc)
                      else takeKeep (rest, aLeft, 0, acc)
                    else takeKeep (rest, aLeft, bLeft, it :: acc)

              val mainItems = takeKeep (items, keepA, keepB, [])

              val ovfs =
                if stride <= 0 then []
                else
                  let
                    val allA = List.filter (fn it => #seqId it = SOME 0 andalso not (#special it)) items
                    val allB = List.filter (fn it => #seqId it = SOME 1 andalso not (#special it)) items
                    val aTruncated = keepA < seqACount
                    val bTruncated = keepB < seqBCount

                    fun replaceSeq (seqTag, sliceItems) =
                      let
                        fun walk ([], _, acc) = List.rev acc
                          | walk (it :: rest, inserted, acc) =
                              if #special it then walk (rest, inserted, it :: acc)
                              else if #seqId it = SOME seqTag then
                                if inserted then walk (rest, true, acc)
                                else walk (rest, true, List.revAppend (sliceItems, acc))
                              else walk (rest, inserted, it :: acc)
                      in
                        walk (items, false, [])
                      end

                    fun makeWindows (seqVec : tok_item vector, winLen : int, seqTag : int) =
                      let
                        val totalLen = Vector.length seqVec
                        val () =
                          if stride >= winLen then
                            NlpError.fail (NlpError.Format, "truncation stride must be less than kept window length")
                          else ()
                        val step = winLen - stride
                        fun slice (lo, hi) =
                          List.tabulate (hi - lo, fn i => Vector.sub (seqVec, lo + i))
                        fun gen (startIdx, count, acc) =
                          if startIdx >= totalLen then List.rev acc
                          else
                            let
                              val () = NlpLimits.checkCap ("overflowChunks", #maxTokens limits, count + 1)
                              val endIdx = Int.min (totalLen, startIdx + winLen)
                              val chunk = replaceSeq (seqTag, slice (startIdx, endIdx))
                            in
                              if endIdx >= totalLen then List.rev (chunk :: acc)
                              else gen (startIdx + step, count + 1, chunk :: acc)
                            end
                      in
                        if winLen <= 0 orelse step <= 0 then []
                        else gen (step, 0, [])
                      end
                  in
                    if aTruncated andalso not bTruncated then
                      makeWindows (Vector.fromList allA, keepA, 0)
                    else if bTruncated andalso not aTruncated then
                      makeWindows (Vector.fromList allB, keepB, 1)
                    else if aTruncated then
                      makeWindows (Vector.fromList allA, keepA, 0)
                    else []
                  end
            in
              (mainItems, ovfs)
            end
        end

  fun resolvePadDefaults (tok : t) (pad : padding_options) : {padId : int, padToken : string, padTypeId : int, direction : pad_direction} =
    let
      val tokStr =
        case #padToken pad of
          SOME s => s
        | NONE =>
            (case #padId pad of
               SOME id => Option.getOpt (idToToken (tok, id), "[PAD]")
             | NONE => "[PAD]")
      val pid =
        case #padId pad of
          SOME id => id
        | NONE => Option.getOpt (tokenToId (tok, tokStr), 0)
    in
      {padId = pid, padToken = tokStr, padTypeId = #padTypeId pad, direction = #direction pad}
    end

  fun padSingleToTarget (tok : t) (pad : padding_options) (targetLen : int) (enc : encoding) : encoding =
    let
      val Encoding r = enc
      val curLen = Vector.length (#ids r)
      val ovfs' = List.map (padSingleToTarget tok pad targetLen) (#overflowing r)
    in
      if curLen >= targetLen then
        Encoding {
          ids = #ids r,
          tokens = #tokens r,
          offsets = #offsets r,
          typeIds = #typeIds r,
          attentionMask = #attentionMask r,
          specialTokensMask = #specialTokensMask r,
          wordIds = #wordIds r,
          sequenceIds = #sequenceIds r,
          overflowing = ovfs'
        }
      else
        let
          val padCount = targetLen - curLen
          val () = NlpLimits.checkCap ("tokens", #maxTokens (#limits tok), targetLen)
          val {padId, padToken, padTypeId, direction} = resolvePadDefaults tok pad
          val padIds = Vector.tabulate (padCount, fn _ => padId)
          val padToks = Vector.tabulate (padCount, fn _ => padToken)
          val padOffs = Vector.tabulate (padCount, fn _ => {startByte = 0, endByte = 0})
          val padTypes = Vector.tabulate (padCount, fn _ => padTypeId)
          val padAttn = Vector.tabulate (padCount, fn _ => 0)
          val padSpec = Vector.tabulate (padCount, fn _ => 1)
          val padWords = Vector.tabulate (padCount, fn _ => NONE)
          val padSeqs = Vector.tabulate (padCount, fn _ => NONE)
          fun cat (a, b) = Vector.concat (case direction of PadRight => [a, b] | PadLeft => [b, a])
        in
          Encoding {
            ids = cat (#ids r, padIds),
            tokens = cat (#tokens r, padToks),
            offsets = cat (#offsets r, padOffs),
            typeIds = cat (#typeIds r, padTypes),
            attentionMask = cat (#attentionMask r, padAttn),
            specialTokensMask = cat (#specialTokensMask r, padSpec),
            wordIds = cat (#wordIds r, padWords),
            sequenceIds = cat (#sequenceIds r, padSeqs),
            overflowing = ovfs'
          }
        end
    end

  fun computePadLength (curLen : int) (pad : padding_options) : int =
    let
      val len1 =
        case #length pad of
          SOME L => Int.max (curLen, L)
        | NONE => curLen
      val len2 =
        case #padToMultipleOf pad of
          SOME m =>
            if m > 0 andalso len1 mod m <> 0 then ((len1 div m) + 1) * m
            else len1
        | NONE => len1
    in
      len2
    end

  fun encodeCommon (tok : t, opts : encode_options) (s1 : string, s2Opt : string option) (applyPadNow : bool) : encoding =
    let
      val itemsA = encodeSingleRaw tok 0 s1
      val pairOpt =
        case s2Opt of
          NONE => NONE
        | SOME s2 => SOME (s2, encodeSingleRaw tok 1 s2)
      val postItems = applyPostProcessor tok (#rawPostProcessor tok) (#addSpecialTokens opts) (s1, itemsA) pairOpt
      val truncOpt = case #truncation opts of SOME x => SOME x | NONE => #truncation tok
      val (mainItems, ovfItemsList) = applyTruncation (#limits tok) truncOpt postItems
      val () = NlpLimits.checkCap ("tokens", #maxTokens (#limits tok), List.length mainItems)
      val ovfs = List.map (fn ois =>
        itemsToEncoding (ois, List.tabulate (List.length ois, fn _ => 1), [])) ovfItemsList
      val rawEnc = itemsToEncoding (mainItems, List.tabulate (List.length mainItems, fn _ => 1), ovfs)
      val padOpt = case #padding opts of SOME x => SOME x | NONE => #padding tok
    in
      if not applyPadNow then rawEnc
      else
        case padOpt of
          NONE => rawEnc
        | SOME pad =>
            let
              val Encoding r = rawEnc
              val targetLen = computePadLength (Vector.length (#ids r)) pad
            in
              padSingleToTarget tok pad targetLen rawEnc
            end
    end

  fun encode (tok, opts) s = encodeCommon (tok, opts) (s, NONE) true
  fun encodePair (tok, opts) (s1, s2) = encodeCommon (tok, opts) (s1, SOME s2) true

  fun encodeBatchWith (tok, opts) (inputs : (string * string option) list) : encoding list =
    let
      val encs = List.map (fn inp => encodeCommon (tok, opts) inp false) inputs
      val padOpt = case #padding opts of SOME x => SOME x | NONE => #padding tok
    in
      case padOpt of
        NONE => encs
      | SOME pad =>
          let
            val maxLen =
              List.foldl (fn (Encoding r, acc) => Int.max (acc, Vector.length (#ids r))) 0 encs
            val targetLen = computePadLength maxLen pad
          in
            List.map (padSingleToTarget tok pad targetLen) encs
          end
    end

  fun encodeBatch (tok, opts) xs =
    encodeBatchWith (tok, opts) (List.map (fn s => (s, NONE)) xs)

  fun encodePairBatch (tok, opts) pairs =
    encodeBatchWith (tok, opts) (List.map (fn (a, b) => (a, SOME b)) pairs)

  (* ---- Decoders ---- *)

  fun hexByteVal (c : char) : int option =
    let val o0 = Char.ord c
    in
      if o0 >= 48 andalso o0 <= 57 then SOME (o0 - 48)
      else if o0 >= 65 andalso o0 <= 70 then SOME (o0 - 55)
      else if o0 >= 97 andalso o0 <= 102 then SOME (o0 - 87)
      else NONE
    end

  fun parseByteFallbackToken (tok : string) : Word8.word option =
    if String.size tok = 6
       andalso String.isPrefix "<0x" tok
       andalso String.sub (tok, 5) = #">"
    then
      case (hexByteVal (String.sub (tok, 3)), hexByteVal (String.sub (tok, 4))) of
        (SOME hi, SOME lo) => SOME (Word8.fromInt (hi * 16 + lo))
      | _ => NONE
    else NONE

  fun decodeByteFallbackChain (toks : string list) : string list =
    let
      fun flushBytes ([], acc) = acc
        | flushBytes (revBytes, acc) =
            let
              val vec = Word8Vector.fromList (List.rev revBytes)
              val decoded = Encoding.decodeBytesWith (Encoding.Utf8, Encoding.Replace, vec)
            in
              decoded :: acc
            end
      fun go ([], byteAcc, acc) = List.rev (flushBytes (byteAcc, acc))
        | go (t :: rest, byteAcc, acc) =
            case parseByteFallbackToken t of
              SOME b => go (rest, b :: byteAcc, acc)
            | NONE => go (rest, [], t :: flushBytes (byteAcc, acc))
    in
      go (toks, [], [])
    end

  fun replaceAllLit (s : string, pat : string, rep : string) : string =
    let
      val n = String.size s
      val m = String.size pat
      val buf = CharBuf.new (if n < 16 then 16 else n)
      fun go pos =
        if pos >= n then CharBuf.toString buf
        else
          case findLiteralFrom (s, pat, pos) of
            NONE => (CharBuf.pushString (buf, String.substring (s, pos, n - pos)); CharBuf.toString buf)
          | SOME idx =>
              (if idx > pos then CharBuf.pushString (buf, String.substring (s, pos, idx - pos)) else ();
               CharBuf.pushString (buf, rep);
               go (idx + m))
    in
      if m = 0 then s else go 0
    end

  fun replaceAllRe (s : string, re : Regex.regex, rep : string) : string =
    let
      val n = String.size s
      val ms =
        Regex.findAll (re, s)
          handle Regex.RegexError {message, ...} =>
            NlpError.fail (NlpError.Regex, "decoder regex failed: " ^ message)
      val buf = CharBuf.new (if n < 16 then 16 else n)
      fun go ([], pos) =
            (if pos < n then CharBuf.pushString (buf, String.substring (s, pos, n - pos)) else ();
             CharBuf.toString buf)
        | go (m :: rest, pos) =
            let
              val st = #start (#whole m)
              val len = #length (#whole m)
            in
              if st > pos then CharBuf.pushString (buf, String.substring (s, pos, st - pos)) else ();
              CharBuf.pushString (buf, rep);
              go (rest, st + len)
            end
    in
      if List.null ms then s else go (ms, 0)
    end

  fun cleanUpWordPieceText (s : string) : string =
    let
      val pairs = [
        (" .", "."), (" ?", "?"), (" !", "!"), (" ,", ","),
        (" ' ", "'"), (" n't", "n't"), (" 'm", "'m"),
        (" do not", " don't"), (" 's", "'s"), (" 've", "'ve"), (" 're", "'re")
      ]
    in
      List.foldl (fn ((pat, rep), cur) => replaceAllLit (cur, pat, rep)) s pairs
    end

  fun stripEnds (content : string, startCount : int, stopCount : int) (s : string) : string =
    if content = "" then s
    else
      let
        val clen = String.size content
        fun stripStart (str, k) =
          if k <= 0 orelse not (String.isPrefix content str) then str
          else stripStart (String.extract (str, clen, NONE), k - 1)
        fun stripStop (str, k) =
          if k <= 0 orelse not (String.isSuffix content str) then str
          else stripStop (String.substring (str, 0, String.size str - clen), k - 1)
      in
        stripStop (stripStart (s, startCount), stopCount)
      end

  fun runDecoderChain (cd : c_decoder) (toks : string list) : string list =
    case cd of
      CDecByteLevel => List.map BpeTokenizer.byteLevelDecode toks
    | CDecBpe {suffix} =>
        if suffix = "" then toks
        else
          let
            val sxLen = String.size suffix
            fun mapLast ([], acc) = List.rev acc
              | mapLast ([t], acc) =
                  let val t' = if String.isSuffix suffix t then String.substring (t, 0, String.size t - sxLen) else t
                  in List.rev (t' :: acc) end
              | mapLast (t :: rest, acc) =
                  let val t' = if String.isSuffix suffix t then String.substring (t, 0, String.size t - sxLen) ^ " " else t
                  in mapLast (rest, t' :: acc) end
          in
            mapLast (toks, [])
          end
    | CDecWordPiece {prefix, cleanup} =>
        let
          val pfxLen = String.size prefix
          fun join ([], _, acc) = List.rev acc
            | join (t :: rest, first, acc) =
                let
                  val piece =
                    if pfxLen > 0 andalso String.isPrefix prefix t then
                      String.extract (t, pfxLen, NONE)
                    else
                      if first then t else " " ^ t
                in
                  join (rest, false, piece :: acc)
                end
          val raw = String.concat (join (toks, true, []))
        in
          [if cleanup then cleanUpWordPieceText raw else raw]
        end
    | CDecMetaspace {replacement, prependScheme, ...} =>
        let
          val mapped = List.map (fn t => replaceAllLit (t, replacement, " ")) toks
        in
          case mapped of
            [] => []
          | first :: rest =>
              if prependScheme <> "never" andalso String.isPrefix " " first then
                String.extract (first, 1, NONE) :: rest
              else mapped
        end
    | CDecByteFallback => decodeByteFallbackChain toks
    | CDecCtc {padToken, wordDelimiterToken, cleanup} =>
        let
          fun collapse ([], _, acc) = List.rev acc
            | collapse (t :: rest, prevOpt, acc) =
                if prevOpt = SOME t then collapse (rest, prevOpt, acc)
                else if t = padToken then collapse (rest, SOME t, acc)
                else
                  let
                    val t' =
                      if cleanup andalso t = wordDelimiterToken then " "
                      else t
                  in
                    collapse (rest, SOME t, t' :: acc)
                  end
        in
          collapse (toks, NONE, [])
        end
    | CDecFuse => [String.concat toks]
    | CDecStrip {content, startCount, stopCount} =>
        List.map (stripEnds (content, startCount, stopCount)) toks
    | CDecReplaceLit {pattern, content} =>
        List.map (fn t => replaceAllLit (t, pattern, content)) toks
    | CDecReplaceRe {re, content} =>
        List.map (fn t => replaceAllRe (t, re, content)) toks
    | CDecSequence seq =>
        List.foldl (fn (sub, cur) => runDecoderChain sub cur) toks seq

  fun decode (tok : t, {skipSpecialTokens}) (idsList : int list) : string =
    let
      fun isSpecialId id =
        case IntTable.find (#addedById tok, id) of
          SOME at => #special at
        | NONE => false
      fun resolve [] acc = List.rev acc
        | resolve (id :: rest) acc =
            if skipSpecialTokens andalso isSpecialId id then
              resolve rest acc
            else
              case idToToken (tok, id) of
                SOME s => resolve rest (s :: acc)
              | NONE => NlpError.fail (NlpError.Vocab, "unknown token id " ^ Int.toString id)
      val strs = resolve idsList []
    in
      case #cDecoder tok of
        SOME cd => String.concat (runDecoderChain cd strs)
      | NONE =>
          (case #cModel tok of
             CModelWordPiece m =>
               let
                 val pfx = #continuingSubwordPrefix (BpeTokenizer.wordPieceConfig m)
               in
                 String.concat (runDecoderChain (CDecWordPiece {prefix = pfx, cleanup = true}) strs)
               end
           | _ => String.concatWith " " strs)
    end

  fun decodeBatch (tok, opts) batch = List.map (decode (tok, opts)) batch

  (* ---- Encoding accessors ---- *)

  fun encodingLength (Encoding r) = Vector.length (#ids r)
  fun ids (Encoding r) = #ids r
  fun tokens (Encoding r) = #tokens r
  fun offsets (Encoding r) = #offsets r
  fun typeIds (Encoding r) = #typeIds r
  fun attentionMask (Encoding r) = #attentionMask r
  fun specialTokensMask (Encoding r) = #specialTokensMask r
  fun wordIds (Encoding r) = #wordIds r
  fun sequenceIds (Encoding r) = #sequenceIds r
  fun overflowing (Encoding r) = #overflowing r

  (* ---- HuggingFace tokenizer.json reader & writer ---- *)

  fun jsonErr msg = NlpError.fail (NlpError.Format, msg)

  fun getOptField (k, obj) = Json.getField (k, obj)

  fun getStrField (k, obj, defOpt) =
    case Json.getField (k, obj) of
      NONE => (case defOpt of SOME d => d | NONE => jsonErr ("missing string field '" ^ k ^ "'"))
    | SOME Json.Null => (case defOpt of SOME d => d | NONE => jsonErr ("null string field '" ^ k ^ "'"))
    | SOME v =>
        (case Json.toStringVal v of
           SOME s => s
         | NONE => jsonErr ("expected string for field '" ^ k ^ "'"))

  fun getOptStrField (k, obj) =
    case Json.getField (k, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME v =>
        (case Json.toStringVal v of
           SOME s => SOME s
         | NONE => jsonErr ("expected string or null for field '" ^ k ^ "'"))

  fun getBoolField (k, obj, def) =
    case Json.getField (k, obj) of
      NONE => def
    | SOME Json.Null => def
    | SOME v =>
        (case Json.toBool v of
           SOME b => b
         | NONE => jsonErr ("expected bool for field '" ^ k ^ "'"))

  fun getOptBoolField (k, obj) =
    case Json.getField (k, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME v =>
        (case Json.toBool v of
           SOME b => SOME b
         | NONE => jsonErr ("expected bool or null for field '" ^ k ^ "'"))

  fun getIntField (k, obj, defOpt) =
    case Json.getField (k, obj) of
      NONE => (case defOpt of SOME d => d | NONE => jsonErr ("missing int field '" ^ k ^ "'"))
    | SOME Json.Null => (case defOpt of SOME d => d | NONE => jsonErr ("null int field '" ^ k ^ "'"))
    | SOME v =>
        (case Json.toInt v of
           SOME i => i
         | NONE => jsonErr ("expected int for field '" ^ k ^ "'"))

  fun getOptIntField (k, obj) =
    case Json.getField (k, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME v =>
        (case Json.toInt v of
           SOME i => SOME i
         | NONE => jsonErr ("expected int or null for field '" ^ k ^ "'"))

  fun getOptRealField (k, obj) =
    case Json.getField (k, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME v =>
        (case Json.toReal v of
           SOME r => SOME r
         | NONE => jsonErr ("expected number or null for field '" ^ k ^ "'"))

  fun parseBehavior s =
    case s of
      "Removed" => Removed
    | "Isolated" => Isolated
    | "MergedWithPrevious" => MergedWithPrevious
    | "MergedWithNext" => MergedWithNext
    | "Contiguous" => Contiguous
    | _ => jsonErr ("unknown SplitDelimiterBehavior: '" ^ s ^ "'")

  fun behaviorToString b =
    case b of
      Removed => "Removed"
    | Isolated => "Isolated"
    | MergedWithPrevious => "MergedWithPrevious"
    | MergedWithNext => "MergedWithNext"
    | Contiguous => "Contiguous"

  fun parsePattern v =
    case Json.getField ("String", v) of
      SOME sv =>
        (case Json.toStringVal sv of
           SOME s => (s, false)
         | NONE => jsonErr "Replace/Split String pattern must be string")
    | NONE =>
        (case Json.getField ("Regex", v) of
           SOME rv =>
             (case Json.toStringVal rv of
                SOME r => (r, true)
              | NONE => jsonErr "Replace/Split Regex pattern must be string")
         | NONE => jsonErr "Pattern must be {\"String\": ...} or {\"Regex\": ...}")

  fun patternToJson (pat, isRegex) =
    if isRegex then Json.Object [("Regex", Json.String pat)]
    else Json.Object [("String", Json.String pat)]

  fun parseNormalizer (limits : NlpLimits.t) (depth : int) (v : Json.value) : normalizer option =
    if depth > maxStageDepth then
      NlpError.fail (NlpError.LimitExceeded, "JSON normalizer nesting exceeds limit")
    else
      case v of
        Json.Null => NONE
      | Json.Object _ =>
          let val ty = getStrField ("type", v, NONE)
          in
            SOME (case ty of
              "NFC" => NormNfc
            | "NFD" => NormNfd
            | "NFKC" => NormNfkc
            | "NFKD" => NormNfkd
            | "Lowercase" => NormLowercase
            | "Strip" => NormStrip {
                left = getBoolField ("strip_left", v, true),
                right = getBoolField ("strip_right", v, true)
              }
            | "StripAccents" => NormStripAccents
            | "Replace" =>
                let
                  val pObj = case Json.getField ("pattern", v) of SOME p => p | NONE => jsonErr "Replace missing pattern"
                  val (pat, isRe) = parsePattern pObj
                in
                  NormReplace {pattern = pat, isRegex = isRe, content = getStrField ("content", v, SOME "")}
                end
            | "BertNormalizer" => NormBert {
                cleanText = getBoolField ("clean_text", v, true),
                handleChineseChars = getBoolField ("handle_chinese_chars", v, true),
                stripAccents = getOptBoolField ("strip_accents", v),
                lowercase = getBoolField ("lowercase", v, true)
              }
            | "Precompiled" =>
                let
                  val b64 = getStrField ("precompiled_charsmap", v, NONE)
                  val () = NlpLimits.checkCap ("decompressedBytes", #maxDecompressedBytes limits, String.size b64)
                  val bytes =
                    case Base64.decodeWith Base64.standardLenient b64 of
                      SOME bs => bs
                    | NONE => jsonErr "invalid Base64 in Precompiled precompiled_charsmap"
                in
                  NormPrecompiled bytes
                end
            | "ByteLevel" => NormByteLevel
            | "Prepend" => NormPrepend (getStrField ("prepend", v, NONE))
            | "Sequence" =>
                let
                  val arr =
                    case Json.getField ("normalizers", v) of
                      SOME (Json.Array xs) => xs
                    | _ => jsonErr "Sequence normalizer missing normalizers array"
                  val subs = List.mapPartial (parseNormalizer limits (depth + 1)) arr
                in
                  NormSequence subs
                end
            | other => NlpError.fail (NlpError.Unsupported, "unsupported normalizer type: '" ^ other ^ "'"))
          end
      | _ => jsonErr "normalizer must be object or null"

  fun normalizerToJson (n : normalizer) : Json.value =
    case n of
      NormNfc => Json.Object [("type", Json.String "NFC")]
    | NormNfd => Json.Object [("type", Json.String "NFD")]
    | NormNfkc => Json.Object [("type", Json.String "NFKC")]
    | NormNfkd => Json.Object [("type", Json.String "NFKD")]
    | NormLowercase => Json.Object [("type", Json.String "Lowercase")]
    | NormStrip {left, right} =>
        Json.Object [("type", Json.String "Strip"), ("strip_left", Json.Bool left), ("strip_right", Json.Bool right)]
    | NormStripAccents => Json.Object [("type", Json.String "StripAccents")]
    | NormReplace {pattern, isRegex, content} =>
        Json.Object [("type", Json.String "Replace"), ("pattern", patternToJson (pattern, isRegex)), ("content", Json.String content)]
    | NormBert {cleanText, handleChineseChars, stripAccents, lowercase} =>
        Json.Object [
          ("type", Json.String "BertNormalizer"),
          ("clean_text", Json.Bool cleanText),
          ("handle_chinese_chars", Json.Bool handleChineseChars),
          ("strip_accents", case stripAccents of SOME b => Json.Bool b | NONE => Json.Null),
          ("lowercase", Json.Bool lowercase)
        ]
    | NormPrecompiled bytes =>
        Json.Object [("type", Json.String "Precompiled"), ("precompiled_charsmap", Json.String (Base64.encode bytes))]
    | NormByteLevel => Json.Object [("type", Json.String "ByteLevel")]
    | NormPrepend p => Json.Object [("type", Json.String "Prepend"), ("prepend", Json.String p)]
    | NormSequence ns => Json.Object [("type", Json.String "Sequence"), ("normalizers", Json.Array (List.map normalizerToJson ns))]

  fun parsePreTokenizer (depth : int) (v : Json.value) : pre_tokenizer option =
    if depth > maxStageDepth then
      NlpError.fail (NlpError.LimitExceeded, "JSON pre_tokenizer nesting exceeds limit")
    else
      case v of
        Json.Null => NONE
      | Json.Object _ =>
          let val ty = getStrField ("type", v, NONE)
          in
            SOME (case ty of
              "ByteLevel" => PreByteLevel {
                addPrefixSpace = getBoolField ("add_prefix_space", v, true),
                trimOffsets = getBoolField ("trim_offsets", v, true),
                useRegex = getBoolField ("use_regex", v, true)
              }
            | "Metaspace" =>
                let
                  val rep = getStrField ("replacement", v, SOME "\226\150\129")
                  val scheme =
                    case getOptStrField ("prepend_scheme", v) of
                      SOME sc => sc
                    | NONE => if getBoolField ("add_prefix_space", v, true) then "always" else "never"
                  val split = getBoolField ("split", v, true)
                in
                  PreMetaspace {replacement = rep, prependScheme = scheme, split = split}
                end
            | "Whitespace" => PreWhitespace
            | "WhitespaceSplit" => PreWhitespaceSplit
            | "Punctuation" => PrePunctuation (parseBehavior (getStrField ("behavior", v, SOME "Isolated")))
            | "Digits" => PreDigits {individualDigits = getBoolField ("individual_digits", v, false)}
            | "BertPreTokenizer" => PreBert
            | "Split" =>
                let
                  val pObj = case Json.getField ("pattern", v) of SOME p => p | NONE => jsonErr "Split missing pattern"
                  val (pat, isRe) = parsePattern pObj
                in
                  PreSplit {
                    pattern = pat,
                    isRegex = isRe,
                    behavior = parseBehavior (getStrField ("behavior", v, NONE)),
                    invert = getBoolField ("invert", v, false)
                  }
                end
            | "UnicodeScripts" => PreUnicodeScripts
            | "Sequence" =>
                let
                  val arr =
                    case Json.getField ("pretokenizers", v) of
                      SOME (Json.Array xs) => xs
                    | _ => jsonErr "Sequence pre_tokenizer missing pretokenizers array"
                in
                  PreSequence (List.mapPartial (parsePreTokenizer (depth + 1)) arr)
                end
            | other => NlpError.fail (NlpError.Unsupported, "unsupported pre_tokenizer type: '" ^ other ^ "'"))
          end
      | _ => jsonErr "pre_tokenizer must be object or null"

  fun preTokenizerToJson (p : pre_tokenizer) : Json.value =
    case p of
      PreByteLevel {addPrefixSpace, trimOffsets, useRegex} =>
        Json.Object [
          ("type", Json.String "ByteLevel"),
          ("add_prefix_space", Json.Bool addPrefixSpace),
          ("trim_offsets", Json.Bool trimOffsets),
          ("use_regex", Json.Bool useRegex)
        ]
    | PreMetaspace {replacement, prependScheme, split} =>
        Json.Object [
          ("type", Json.String "Metaspace"),
          ("replacement", Json.String replacement),
          ("prepend_scheme", Json.String prependScheme),
          ("split", Json.Bool split)
        ]
    | PreWhitespace => Json.Object [("type", Json.String "Whitespace")]
    | PreWhitespaceSplit => Json.Object [("type", Json.String "WhitespaceSplit")]
    | PrePunctuation b => Json.Object [("type", Json.String "Punctuation"), ("behavior", Json.String (behaviorToString b))]
    | PreDigits {individualDigits} => Json.Object [("type", Json.String "Digits"), ("individual_digits", Json.Bool individualDigits)]
    | PreBert => Json.Object [("type", Json.String "BertPreTokenizer")]
    | PreSplit {pattern, isRegex, behavior, invert} =>
        Json.Object [
          ("type", Json.String "Split"),
          ("pattern", patternToJson (pattern, isRegex)),
          ("behavior", Json.String (behaviorToString behavior)),
          ("invert", Json.Bool invert)
        ]
    | PreUnicodeScripts => Json.Object [("type", Json.String "UnicodeScripts")]
    | PreSequence ps => Json.Object [("type", Json.String "Sequence"), ("pretokenizers", Json.Array (List.map preTokenizerToJson ps))]

  fun parsePairStrInt (v : Json.value) : string * int =
    case v of
      Json.Array [a, b] =>
        (case (Json.toStringVal a, Json.toInt b) of
           (SOME s, SOME i) => (s, i)
         | _ => jsonErr "expected [string, int] pair")
    | _ => jsonErr "expected [string, int] array"

  fun parsePostProcessor (depth : int) (v : Json.value) : post_processor option =
    if depth > maxStageDepth then
      NlpError.fail (NlpError.LimitExceeded, "JSON post_processor nesting exceeds limit")
    else
      case v of
        Json.Null => NONE
      | Json.Object _ =>
          let val ty = getStrField ("type", v, NONE)
          in
            SOME (case ty of
              "TemplateProcessing" =>
                let
                  fun parsePieces k =
                    case Json.getField (k, v) of
                      SOME (Json.Array xs) =>
                        List.map (fn item =>
                          case Json.getField ("Sequence", item) of
                            SOME seqObj =>
                              TplSequence {
                                id = getStrField ("id", seqObj, NONE),
                                typeId = getIntField ("type_id", seqObj, SOME 0)
                              }
                          | NONE =>
                              (case Json.getField ("SpecialToken", item) of
                                 SOME stObj =>
                                   TplSpecialToken {
                                     id = getStrField ("id", stObj, NONE),
                                     typeId = getIntField ("type_id", stObj, SOME 0)
                                   }
                               | NONE => jsonErr "TemplateProcessing piece must be Sequence or SpecialToken")) xs
                    | _ => jsonErr ("TemplateProcessing missing array '" ^ k ^ "'")
                  val stObj =
                    case Json.getField ("special_tokens", v) of
                      SOME (Json.Object ms) => ms
                    | SOME Json.Null => []
                    | NONE => []
                    | _ => jsonErr "TemplateProcessing special_tokens must be object"
                  val specialTokens =
                    List.map (fn (_, sv) =>
                      let
                        val idStr = getStrField ("id", sv, NONE)
                        val idsArr =
                          case Json.getField ("ids", sv) of
                            SOME (Json.Array xs) =>
                              List.map (fn x => Option.getOpt (Json.toInt x, 0)) xs
                          | _ => jsonErr "special_tokens entry missing ids"
                        val toksArr =
                          case Json.getField ("tokens", sv) of
                            SOME (Json.Array xs) =>
                              List.map (fn x => case Json.toStringVal x of SOME s => s | NONE => jsonErr "expected string token") xs
                          | _ => jsonErr "special_tokens entry missing tokens"
                      in
                        {id = idStr, ids = idsArr, tokens = toksArr}
                      end) stObj
                in
                  PostTemplate {
                    single = parsePieces "single",
                    pair = parsePieces "pair",
                    specialTokens = specialTokens
                  }
                end
            | "BertProcessing" =>
                let
                  val sep = parsePairStrInt (Option.valOf (Json.getField ("sep", v)) handle Option => jsonErr "BertProcessing missing sep")
                  val cls = parsePairStrInt (Option.valOf (Json.getField ("cls", v)) handle Option => jsonErr "BertProcessing missing cls")
                in
                  PostBert {sep = sep, cls = cls}
                end
            | "RobertaProcessing" =>
                let
                  val sep = parsePairStrInt (Option.valOf (Json.getField ("sep", v)) handle Option => jsonErr "RobertaProcessing missing sep")
                  val cls = parsePairStrInt (Option.valOf (Json.getField ("cls", v)) handle Option => jsonErr "RobertaProcessing missing cls")
                in
                  PostRoberta {
                    sep = sep,
                    cls = cls,
                    trimOffsets = getBoolField ("trim_offsets", v, true),
                    addPrefixSpace = getBoolField ("add_prefix_space", v, true)
                  }
                end
            | "ByteLevel" => PostByteLevel {trimOffsets = getBoolField ("trim_offsets", v, true)}
            | "Sequence" =>
                let
                  val arr =
                    case Json.getField ("processors", v) of
                      SOME (Json.Array xs) => xs
                    | _ => jsonErr "Sequence post_processor missing processors array"
                in
                  PostSequence (List.mapPartial (parsePostProcessor (depth + 1)) arr)
                end
            | other => NlpError.fail (NlpError.Unsupported, "unsupported post_processor type: '" ^ other ^ "'"))
          end
      | _ => jsonErr "post_processor must be object or null"

  fun postProcessorToJson (pp : post_processor) : Json.value =
    case pp of
      PostTemplate {single, pair, specialTokens} =>
        let
          fun pieceToJson (TplSequence {id, typeId}) =
                Json.Object [("Sequence", Json.Object [("id", Json.String id), ("type_id", Json.int typeId)])]
            | pieceToJson (TplSpecialToken {id, typeId}) =
                Json.Object [("SpecialToken", Json.Object [("id", Json.String id), ("type_id", Json.int typeId)])]
          val stJson =
            Json.Object (List.map (fn st =>
              (#id st, Json.Object [
                ("id", Json.String (#id st)),
                ("ids", Json.Array (List.map Json.int (#ids st))),
                ("tokens", Json.Array (List.map Json.String (#tokens st)))
              ])) specialTokens)
        in
          Json.Object [
            ("type", Json.String "TemplateProcessing"),
            ("single", Json.Array (List.map pieceToJson single)),
            ("pair", Json.Array (List.map pieceToJson pair)),
            ("special_tokens", stJson)
          ]
        end
    | PostBert {sep = (s1, i1), cls = (s2, i2)} =>
        Json.Object [
          ("type", Json.String "BertProcessing"),
          ("sep", Json.Array [Json.String s1, Json.int i1]),
          ("cls", Json.Array [Json.String s2, Json.int i2])
        ]
    | PostRoberta {sep = (s1, i1), cls = (s2, i2), trimOffsets, addPrefixSpace} =>
        Json.Object [
          ("type", Json.String "RobertaProcessing"),
          ("sep", Json.Array [Json.String s1, Json.int i1]),
          ("cls", Json.Array [Json.String s2, Json.int i2]),
          ("trim_offsets", Json.Bool trimOffsets),
          ("add_prefix_space", Json.Bool addPrefixSpace)
        ]
    | PostByteLevel {trimOffsets} =>
        Json.Object [("type", Json.String "ByteLevel"), ("trim_offsets", Json.Bool trimOffsets)]
    | PostSequence ps =>
        Json.Object [("type", Json.String "Sequence"), ("processors", Json.Array (List.map postProcessorToJson ps))]

  fun parseDecoder (depth : int) (v : Json.value) : decoder option =
    if depth > maxStageDepth then
      NlpError.fail (NlpError.LimitExceeded, "JSON decoder nesting exceeds limit")
    else
      case v of
        Json.Null => NONE
      | Json.Object _ =>
          let val ty = getStrField ("type", v, NONE)
          in
            SOME (case ty of
              "ByteLevel" => DecByteLevel
            | "BPE" => DecBpe {suffix = getStrField ("suffix", v, SOME "")}
            | "WordPiece" => DecWordPiece {
                prefix = getStrField ("prefix", v, SOME "##"),
                cleanup = getBoolField ("cleanup", v, true)
              }
            | "Metaspace" =>
                let
                  val rep = getStrField ("replacement", v, SOME "\226\150\129")
                  val scheme =
                    case getOptStrField ("prepend_scheme", v) of
                      SOME sc => sc
                    | NONE => if getBoolField ("add_prefix_space", v, true) then "always" else "never"
                  val split = getBoolField ("split", v, true)
                in
                  DecMetaspace {replacement = rep, prependScheme = scheme, split = split}
                end
            | "ByteFallback" => DecByteFallback
            | "CTC" => DecCtc {
                padToken = getStrField ("pad_token", v, SOME "<pad>"),
                wordDelimiterToken = getStrField ("word_delimiter_token", v, SOME "|"),
                cleanup = getBoolField ("cleanup", v, true)
              }
            | "Fuse" => DecFuse
            | "Strip" => DecStrip {
                content = getStrField ("content", v, SOME " "),
                startCount = getIntField ("start", v, SOME 0),
                stopCount = getIntField ("stop", v, SOME 0)
              }
            | "Replace" =>
                let
                  val pObj = case Json.getField ("pattern", v) of SOME p => p | NONE => jsonErr "Decoder Replace missing pattern"
                  val (pat, isRe) = parsePattern pObj
                in
                  DecReplace {pattern = pat, isRegex = isRe, content = getStrField ("content", v, SOME "")}
                end
            | "Sequence" =>
                let
                  val arr =
                    case Json.getField ("decoders", v) of
                      SOME (Json.Array xs) => xs
                    | _ => jsonErr "Sequence decoder missing decoders array"
                in
                  DecSequence (List.mapPartial (parseDecoder (depth + 1)) arr)
                end
            | other => NlpError.fail (NlpError.Unsupported, "unsupported decoder type: '" ^ other ^ "'"))
          end
      | _ => jsonErr "decoder must be object or null"

  fun decoderToJson (d : decoder) : Json.value =
    case d of
      DecByteLevel => Json.Object [("type", Json.String "ByteLevel")]
    | DecBpe {suffix} => Json.Object [("type", Json.String "BPE"), ("suffix", Json.String suffix)]
    | DecWordPiece {prefix, cleanup} =>
        Json.Object [("type", Json.String "WordPiece"), ("prefix", Json.String prefix), ("cleanup", Json.Bool cleanup)]
    | DecMetaspace {replacement, prependScheme, split} =>
        Json.Object [
          ("type", Json.String "Metaspace"),
          ("replacement", Json.String replacement),
          ("prepend_scheme", Json.String prependScheme),
          ("split", Json.Bool split)
        ]
    | DecByteFallback => Json.Object [("type", Json.String "ByteFallback")]
    | DecCtc {padToken, wordDelimiterToken, cleanup} =>
        Json.Object [
          ("type", Json.String "CTC"),
          ("pad_token", Json.String padToken),
          ("word_delimiter_token", Json.String wordDelimiterToken),
          ("cleanup", Json.Bool cleanup)
        ]
    | DecFuse => Json.Object [("type", Json.String "Fuse")]
    | DecStrip {content, startCount, stopCount} =>
        Json.Object [
          ("type", Json.String "Strip"),
          ("content", Json.String content),
          ("start", Json.int startCount),
          ("stop", Json.int stopCount)
        ]
    | DecReplace {pattern, isRegex, content} =>
        Json.Object [("type", Json.String "Replace"), ("pattern", patternToJson (pattern, isRegex)), ("content", Json.String content)]
    | DecSequence ds =>
        Json.Object [("type", Json.String "Sequence"), ("decoders", Json.Array (List.map decoderToJson ds))]

  fun parseVocabMap (limits : NlpLimits.t) (v : Json.value) : (string * int) list =
    case Json.toObject v of
      NONE => jsonErr "vocab must be JSON object"
    | SOME fields =>
        let
          val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, List.length fields)
        in
          List.map (fn (k, idVal) =>
            case Json.toInt idVal of
              SOME id => (k, id)
            | NONE => jsonErr ("non-integer vocab id for '" ^ k ^ "'")) fields
        end

  fun parseModel (limits : NlpLimits.t) (addedTokens : added_token list) (v : Json.value) : model =
    let
      val ty = getStrField ("type", v, NONE)
      fun withAddedIfMissing (vocab : (string * int) list, tokOpt : string option) =
        case tokOpt of
          NONE => vocab
        | SOME tok =>
            if List.exists (fn (t, _) => t = tok) vocab then vocab
            else
              case List.find (fn at => #content at = tok) addedTokens of
                SOME at => vocab @ [(tok, #id at)]
              | NONE => vocab
    in
      case ty of
        "BPE" =>
          let
            val vocabObj =
              case Json.getField ("vocab", v) of
                SOME vo => vo
              | NONE => jsonErr "BPE model missing vocab"
            val unkOpt = getOptStrField ("unk_token", v)
            val vocab = withAddedIfMissing (parseVocabMap limits vocabObj, unkOpt)
            val mergesArr =
              case Json.getField ("merges", v) of
                SOME (Json.Array xs) => xs
              | NONE => []
              | _ => jsonErr "BPE merges must be array"
            val () = NlpLimits.checkCap ("merges", #maxMerges limits, List.length mergesArr)
            val merges =
              List.map (fn mv =>
                case mv of
                  Json.String s =>
                    let
                      val n = String.size s
                      fun findSp i =
                        if i >= n then jsonErr ("malformed BPE merge string: '" ^ s ^ "'")
                        else if String.sub (s, i) = #" " then
                          (String.substring (s, 0, i), String.substring (s, i + 1, n - i - 1))
                        else findSp (i + 1)
                    in
                      findSp 0
                    end
                | Json.Array [a, b] =>
                    (case (Json.toStringVal a, Json.toStringVal b) of
                       (SOME sa, SOME sb) => (sa, sb)
                     | _ => jsonErr "BPE merge array elements must be strings")
                | _ => jsonErr "BPE merge entry must be string or [a, b]") mergesArr
            val m = BpeTokenizer.newBpe limits {
              vocab = vocab,
              merges = merges,
              unkToken = unkOpt,
              continuingSubwordPrefix = getOptStrField ("continuing_subword_prefix", v),
              endOfWordSuffix = getOptStrField ("end_of_word_suffix", v),
              fuseUnk = getBoolField ("fuse_unk", v, false),
              byteFallback = getBoolField ("byte_fallback", v, false),
              dropout = getOptRealField ("dropout", v),
              ignoreMerges = getBoolField ("ignore_merges", v, false)
            }
          in
            ModelBpe m
          end
      | "WordPiece" =>
          let
            val vocabObj =
              case Json.getField ("vocab", v) of
                SOME vo => vo
              | NONE => jsonErr "WordPiece model missing vocab"
            val unkTok = getStrField ("unk_token", v, SOME "[UNK]")
            val vocab = withAddedIfMissing (parseVocabMap limits vocabObj, SOME unkTok)
            val m = BpeTokenizer.newWordPiece limits {
              vocab = vocab,
              unkToken = unkTok,
              continuingSubwordPrefix = getStrField ("continuing_subword_prefix", v, SOME "##"),
              maxInputCharsPerWord = getIntField ("max_input_chars_per_word", v, SOME 100)
            }
          in
            ModelWordPiece m
          end
      | "Unigram" =>
          let
            val vocabArr =
              case Json.getField ("vocab", v) of
                SOME (Json.Array xs) => xs
              | _ => jsonErr "Unigram model missing vocab array"
            val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, List.length vocabArr)
            val vocabVec =
              Vector.fromList (List.map (fn entry =>
                case entry of
                  Json.Array [tokV, scV] =>
                    (case (Json.toStringVal tokV, Json.toReal scV) of
                       (SOME tok, SOME sc) => (tok, sc)
                     | _ => jsonErr "Unigram vocab entry must be [string, number]")
                | _ => jsonErr "Unigram vocab entry must be [string, number]") vocabArr)
          in
            ModelUnigram {
              vocab = vocabVec,
              unkId = getOptIntField ("unk_id", v),
              byteFallback = getBoolField ("byte_fallback", v, false)
            }
          end
      | "WordLevel" =>
          let
            val vocabObj =
              case Json.getField ("vocab", v) of
                SOME vo => vo
              | NONE => jsonErr "WordLevel model missing vocab"
            val vocab = parseVocabMap limits vocabObj
          in
            ModelWordLevel {
              vocab = vocab,
              unkToken = getStrField ("unk_token", v, SOME "[UNK]")
            }
          end
      | other => NlpError.fail (NlpError.Unsupported, "unsupported model type: '" ^ other ^ "'")
    end

  fun realToJson (r : real) : Json.value =
    if not (Real.isFinite r) then Json.Number "0.0"
    else
      let
        val s = Real.fmt (StringCvt.GEN (SOME 12)) r
        val s' =
          let
            val buf = CharBuf.new (String.size s)
            val () =
              CharVector.app (fn c =>
                if c = #"~" then CharBuf.pushChar (buf, #"-")
                else if c = #"E" then CharBuf.pushChar (buf, #"e")
                else CharBuf.pushChar (buf, c)) s
          in
            CharBuf.toString buf
          end
      in
        Json.Number s'
      end

  fun modelToJson (m : model) : Json.value =
    case m of
      ModelBpe bm =>
        let
          val cfg = BpeTokenizer.bpeConfig bm
          val sortedVocab = ListSort.sort (fn ((_, a), (_, b)) => Int.compare (a, b)) (#vocab cfg)
          val vocabJson = Json.Object (List.map (fn (t, id) => (t, Json.int id)) sortedVocab)
          val mergesJson =
            Json.Array (List.map (fn (a, b) =>
              if CharVector.exists (fn c => c = #" ") a orelse CharVector.exists (fn c => c = #" ") b then
                Json.Array [Json.String a, Json.String b]
              else
                Json.String (a ^ " " ^ b)) (#merges cfg))
          fun optStr NONE = Json.Null
            | optStr (SOME s) = Json.String s
        in
          Json.Object [
            ("type", Json.String "BPE"),
            ("dropout", case #dropout cfg of SOME r => realToJson r | NONE => Json.Null),
            ("unk_token", optStr (#unkToken cfg)),
            ("continuing_subword_prefix", optStr (#continuingSubwordPrefix cfg)),
            ("end_of_word_suffix", optStr (#endOfWordSuffix cfg)),
            ("fuse_unk", Json.Bool (#fuseUnk cfg)),
            ("byte_fallback", Json.Bool (#byteFallback cfg)),
            ("ignore_merges", Json.Bool (#ignoreMerges cfg)),
            ("vocab", vocabJson),
            ("merges", mergesJson)
          ]
        end
    | ModelWordPiece wp =>
        let
          val cfg = BpeTokenizer.wordPieceConfig wp
          val sortedVocab = ListSort.sort (fn ((_, a), (_, b)) => Int.compare (a, b)) (#vocab cfg)
        in
          Json.Object [
            ("type", Json.String "WordPiece"),
            ("unk_token", Json.String (#unkToken cfg)),
            ("continuing_subword_prefix", Json.String (#continuingSubwordPrefix cfg)),
            ("max_input_chars_per_word", Json.int (#maxInputCharsPerWord cfg)),
            ("vocab", Json.Object (List.map (fn (t, id) => (t, Json.int id)) sortedVocab))
          ]
        end
    | ModelUnigram {vocab, unkId, byteFallback} =>
        Json.Object [
          ("type", Json.String "Unigram"),
          ("unk_id", case unkId of SOME i => Json.int i | NONE => Json.Null),
          ("byte_fallback", Json.Bool byteFallback),
          ("vocab", Json.Array (Vector.foldr (fn ((t, sc), acc) =>
            Json.Array [Json.String t, realToJson sc] :: acc) [] vocab))
        ]
    | ModelWordLevel {vocab, unkToken} =>
        let
          val sortedVocab = ListSort.sort (fn ((_, a), (_, b)) => Int.compare (a, b)) vocab
        in
          Json.Object [
            ("type", Json.String "WordLevel"),
            ("unk_token", Json.String unkToken),
            ("vocab", Json.Object (List.map (fn (t, id) => (t, Json.int id)) sortedVocab))
          ]
        end

  fun parseAddedTokens (limits : NlpLimits.t) (vOpt : Json.value option) : added_token list =
    case vOpt of
      NONE => []
    | SOME Json.Null => []
    | SOME (Json.Array xs) =>
        let
          val () = NlpLimits.checkCap ("addedTokens", #maxVocabSize limits, List.length xs)
        in
          List.map (fn item => {
            id = getIntField ("id", item, NONE),
            content = getStrField ("content", item, NONE),
            singleWord = getBoolField ("single_word", item, false),
            lstrip = getBoolField ("lstrip", item, false),
            rstrip = getBoolField ("rstrip", item, false),
            normalized = getBoolField ("normalized", item, false),
            special = getBoolField ("special", item, false)
          }) xs
        end
    | _ => jsonErr "added_tokens must be array or null"

  fun parseTruncation (vOpt : Json.value option) : truncation_options option =
    case vOpt of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME v =>
        let
          val strat =
            case getStrField ("strategy", v, SOME "longest_first") of
              "longest_first" => LongestFirst
            | "only_first" => OnlyFirst
            | "only_second" => OnlySecond
            | other => jsonErr ("unknown truncation strategy: '" ^ other ^ "'")
        in
          SOME {
            maxLength = getIntField ("max_length", v, NONE),
            strategy = strat,
            stride = getIntField ("stride", v, SOME 0)
          }
        end

  fun parsePadding (vOpt : Json.value option) : padding_options option =
    case vOpt of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME v =>
        let
          val dir =
            case getStrField ("direction", v, SOME "Right") of
              "Right" => PadRight
            | "Left" => PadLeft
            | other => jsonErr ("unknown padding direction: '" ^ other ^ "'")
        in
          SOME {
            direction = dir,
            padId = getOptIntField ("pad_id", v),
            padTypeId = getIntField ("pad_type_id", v, SOME 0),
            padToken = getOptStrField ("pad_token", v),
            length = getOptIntField ("length", v),
            padToMultipleOf = getOptIntField ("pad_to_multiple_of", v)
          }
        end

  fun fromJsonString (limits : NlpLimits.t) (jsonStr : string) : t =
    let
      val () = NlpLimits.validate limits
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes limits, String.size jsonStr)
      val root =
        Json.parse jsonStr
          handle JsonPos.JsonError {message, ...} =>
            NlpError.fail (NlpError.Format, "invalid tokenizer.json: " ^ message)
      val addedTokens = parseAddedTokens limits (Json.getField ("added_tokens", root))
      val normalizer =
        case Json.getField ("normalizer", root) of
          NONE => NONE
        | SOME nv => parseNormalizer limits 0 nv
      val preTokenizer =
        case Json.getField ("pre_tokenizer", root) of
          NONE => NONE
        | SOME pv => parsePreTokenizer 0 pv
      val postProcessor =
        case Json.getField ("post_processor", root) of
          NONE => NONE
        | SOME ppv => parsePostProcessor 0 ppv
      val decoder =
        case Json.getField ("decoder", root) of
          NONE => NONE
        | SOME dv => parseDecoder 0 dv
      val modelVal =
        case Json.getField ("model", root) of
          SOME mv => mv
        | NONE => jsonErr "tokenizer.json missing 'model'"
      val mdl = parseModel limits addedTokens modelVal
      val trunc = parseTruncation (Json.getField ("truncation", root))
      val pad = parsePadding (Json.getField ("padding", root))
    in
      fromParts limits {
        normalizer = normalizer,
        preTokenizer = preTokenizer,
        model = mdl,
        postProcessor = postProcessor,
        decoder = decoder,
        addedTokens = addedTokens,
        truncation = trunc,
        padding = pad
      }
    end

  fun fromJsonFile (limits : NlpLimits.t) (path : string) : t =
    let
      val () = NlpLimits.validate limits
      val txt =
        FileIo.readTextBounded (IntInf.fromInt (#maxInputBytes limits), path)
          handle FileIo.FileTooLarge {limit, ...} =>
            NlpError.fail (
              NlpError.LimitExceeded,
              "tokenizer.json exceeds maxInputBytes (" ^ IntInf.toString limit ^ ")"
            )
          | IO.Io {name, ...} =>
            NlpError.fail (NlpError.Format, "unable to read tokenizer.json '" ^ name ^ "'")
    in
      fromJsonString limits txt
    end

  fun toJsonString (tok : t) : string =
    let
      fun optVal f NONE = Json.Null
        | optVal f (SOME x) = f x
      val truncJson =
        optVal (fn tr =>
          let
            val sStr =
              case #strategy tr of
                LongestFirst => "longest_first"
              | OnlyFirst => "only_first"
              | OnlySecond => "only_second"
          in
            Json.Object [
              ("direction", Json.String "Right"),
              ("max_length", Json.int (#maxLength tr)),
              ("strategy", Json.String sStr),
              ("stride", Json.int (#stride tr))
            ]
          end) (#truncation tok)
      val padJson =
        optVal (fn p =>
          let
            val {padId, padToken, padTypeId, direction} = resolvePadDefaults tok p
            val dStr = case direction of PadRight => "Right" | PadLeft => "Left"
          in
            Json.Object [
              ("direction", Json.String dStr),
              ("pad_id", Json.int padId),
              ("pad_type_id", Json.int padTypeId),
              ("pad_token", Json.String padToken),
              ("length", case #length p of SOME L => Json.int L | NONE => Json.Null),
              ("pad_to_multiple_of", case #padToMultipleOf p of SOME m => Json.int m | NONE => Json.Null)
            ]
          end) (#padding tok)
      val addedJson =
        Json.Array (List.map (fn at =>
          Json.Object [
            ("id", Json.int (#id at)),
            ("content", Json.String (#content at)),
            ("single_word", Json.Bool (#singleWord at)),
            ("lstrip", Json.Bool (#lstrip at)),
            ("rstrip", Json.Bool (#rstrip at)),
            ("normalized", Json.Bool (#normalized at)),
            ("special", Json.Bool (#special at))
          ]) (#addedTokens tok))
      val root =
        Json.Object [
          ("version", Json.String "1.0"),
          ("truncation", truncJson),
          ("padding", padJson),
          ("added_tokens", addedJson),
          ("normalizer", optVal normalizerToJson (#rawNormalizer tok)),
          ("pre_tokenizer", optVal preTokenizerToJson (#rawPreTokenizer tok)),
          ("post_processor", optVal postProcessorToJson (#rawPostProcessor tok)),
          ("decoder", optVal decoderToJson (#rawDecoder tok)),
          ("model", modelToJson (#rawModel tok))
        ]
    in
      Json.encode root
    end
end

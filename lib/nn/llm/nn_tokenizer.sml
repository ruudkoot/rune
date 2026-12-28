(* Pure Standard ML LLM tokenizer adapter over `lib/nlp/tokenizers`
   (`Tokenizer`, `BpeTokenizer`, `Tiktoken`, `TokenizerStream`), adding GGUF
   tokenizer metadata loading and chat-template formatting while fixing full
   Unicode NFKC (`Normalize.nfkc`) and HuggingFace `pre_tokenizer` / `Split`
   regex support.

   Implements: NN_TOKENIZER *)
structure NnTokenizer :> NN_TOKENIZER =
struct
  datatype model_kind = ByteBpe | SpmBpe | Unigram | WordPiece

  datatype chat_template = ChatML | Llama3 | Llama2 | Gemma | Mistral | Plain

  type chat_message = {role : string, content : string}

  type t = {
    tok : Tokenizer.t,
    kind : model_kind,
    vocabVec : string vector option,
    specialSet : unit IntTable.table,
    bosId : int option,
    eosId : int option,
    padId : int option,
    unkId : int option,
    addBos : bool,
    addEos : bool,
    chatTmpl : string option
  }

  type stream_decoder = TokenizerStream.stream

  val metaspaceStr = "\226\150\129"

  (* ---- Limits & Error Mapping ---- *)

  fun toNlpLimits (lim : NnLimits.limits) (minMerges : int) : NlpLimits.t =
    {
      maxInputBytes = Int.max (1, #maxHeaderBytes lim),
      maxTokens = Int.max (1, #maxTokens lim),
      maxVocabSize = Int.max (1, #maxTokens lim),
      maxMerges = Int.max (1, Int.max (#maxMerges lim, minMerges)),
      maxAffixRules = 1,
      maxCompoundDepth = 1,
      maxSuggestions = 1,
      maxChartLen = 1,
      maxBeamWidth = 1,
      maxDecompressedBytes = Int.max (1, #maxHeaderBytes lim)
    }

  fun mapNlpError (opName : string, ex : exn) : 'a =
    case ex of
      NlpError.Error {category = NlpError.LimitExceeded, message, ...} =>
        NnError.limitError (opName, message)
    | NlpError.Error {category = NlpError.Unsupported, message, ...} =>
        NnError.unsupportedError (opName, message)
    | NlpError.Error {message, ...} =>
        NnError.formatError (opName, message)
    | _ => raise ex

  fun parseByteToken (s : string) : Word8.word option =
    if String.size s = 6 andalso String.isPrefix "<0x" s andalso String.sub (s, 5) = #">" then
      let
        fun hexVal c =
          if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
          else if c >= #"a" andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
          else if c >= #"A" andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
          else NONE
      in
        case (hexVal (String.sub (s, 3)), hexVal (String.sub (s, 4))) of
          (SOME hi, SOME lo) => SOME (Word8.fromInt (hi * 16 + lo))
        | _ => NONE
      end
    else NONE

  fun checkOptId (nToks : int) (opt : int option) : int option =
    case opt of
      NONE => NONE
    | SOME tid => if tid >= 0 andalso tid < nToks then SOME tid else NONE

  (* ---- GGUF Loader ---- *)

  fun splitMergeLine (opName : string, s : string) : string * string =
    let
      val n = String.size s
      fun findSpace i =
        if i >= n then NnError.formatError (opName, "invalid BPE merge entry '" ^ s ^ "'")
        else if String.sub (s, i) = #" " then
          if i = 0 orelse i + 1 >= n then
            NnError.formatError (opName, "empty token in BPE merge entry '" ^ s ^ "'")
          else
            (String.substring (s, 0, i), String.substring (s, i + 1, n - i - 1))
        else findSpace (i + 1)
    in
      findSpace 0
    end

  fun compareScoreDesc (s1 : real, s2 : real) : order =
    case (Real.isNan s1, Real.isNan s2) of
      (true, true) => EQUAL
    | (true, false) => GREATER
    | (false, true) => LESS
    | (false, false) => Real.compare (s2, s1)

  fun synthesizeScoreMerges (tokens : string vector, scores : real vector,
                             isSpecialAt : int -> bool, tokToId : int StringTable.table,
                             maxOut : int)
      : (string * string) list =
    let
      val nToks = Vector.length tokens
      val cands =
        List.mapPartial (fn id =>
          let val s = Vector.sub (tokens, id)
          in
            if isSpecialAt id orelse String.size s <= 1
               orelse Option.isSome (parseByteToken s) then NONE
            else SOME (id, s, Vector.sub (scores, id))
          end) (List.tabulate (nToks, fn i => i))
      val sorted =
        ListSort.sort (fn ((id1, _, s1), (id2, _, s2)) =>
          case compareScoreDesc (s1, s2) of
            EQUAL => Int.compare (id1, id2)
          | ord => ord) cands
      val acc = ref []
      val count = ref 0
      val () =
        List.app (fn (_, s, _) =>
          if !count >= maxOut then ()
          else
            let
              val len = String.size s
              fun splits pos =
                if pos >= len orelse !count >= maxOut then ()
                else
                  let
                    val (_, cw0) = Utf8.next (s, pos)
                    val cw = if cw0 <= 0 then 1 else cw0
                  in
                    if pos + cw < len then
                      let
                        val l = String.substring (s, 0, pos + cw)
                        val r = String.substring (s, pos + cw, len - pos - cw)
                      in
                        if StringTable.member (tokToId, l)
                           andalso StringTable.member (tokToId, r) then
                          (acc := ((l, r) :: !acc);
                           count := !count + 1)
                        else ();
                        splits (pos + cw)
                      end
                    else ()
                  end
            in
              splits 0
            end) sorted
    in
      List.rev (!acc)
    end

  fun ggufBytePreTokenizer (preStr : string) : Tokenizer.pre_tokenizer =
    let
      fun wrapSplit pat =
        Tokenizer.PreSequence [
          Tokenizer.PreSplit {
            pattern = pat,
            isRegex = true,
            behavior = Tokenizer.Isolated,
            invert = false
          },
          Tokenizer.PreByteLevel {addPrefixSpace = false, trimOffsets = true, useRegex = false}
        ]
    in
      case preStr of
        "gpt2" => Tokenizer.PreByteLevel {addPrefixSpace = false, trimOffsets = true, useRegex = true}
      | "qwen2" => wrapSplit (Tiktoken.presetPattern Tiktoken.Qwen2)
      | "cl100k" => wrapSplit (Tiktoken.presetPattern Tiktoken.Cl100kBase)
      | "o200k" => wrapSplit (Tiktoken.presetPattern Tiktoken.O200kBase)
      | "llama3" => wrapSplit (Tiktoken.presetPattern Tiktoken.Llama3)
      | "llama-bpe" => wrapSplit (Tiktoken.presetPattern Tiktoken.Llama3)
      | _ => wrapSplit (Tiktoken.presetPattern Tiktoken.Llama3)
    end

  fun fromGguf (lim : NnLimits.limits) (hdr : Gguf.header) : t =
    let
      val opName = "NnTokenizer.fromGguf"
      val modelStr =
        case Gguf.getString hdr "tokenizer.ggml.model" of
          SOME s => s
        | NONE => NnError.paramError (opName, "missing GGUF key 'tokenizer.ggml.model'")
      val tokens =
        case Gguf.getStringArray hdr "tokenizer.ggml.tokens" of
          SOME ts => ts
        | NONE => NnError.paramError (opName, "missing GGUF key 'tokenizer.ggml.tokens'")
      val nToks = List.length tokens
      val () =
        if nToks <= 0 then
          NnError.formatError (opName, "empty tokenizer vocabulary")
        else if nToks > #maxTokens lim then
          NnError.limitError (opName,
            "GGUF token count " ^ Int.toString nToks
            ^ " exceeds maxTokens " ^ Int.toString (#maxTokens lim))
        else ()
      val mergesRaw = Option.getOpt (Gguf.getStringArray hdr "tokenizer.ggml.merges", [])
      val () =
        if List.length mergesRaw > #maxMerges lim then
          NnError.limitError (opName,
            "GGUF merge count " ^ Int.toString (List.length mergesRaw)
            ^ " exceeds maxMerges " ^ Int.toString (#maxMerges lim))
        else ()
      val mergesExplicit = List.map (fn s => splitMergeLine (opName, s)) mergesRaw
      val scoresOpt = Gguf.getRealArray hdr "tokenizer.ggml.scores"
      val () =
        case scoresOpt of
          NONE => ()
        | SOME ss =>
            if List.length ss <> nToks then
              NnError.formatError (opName,
                "scores length " ^ Int.toString (List.length ss)
                ^ " does not match vocab size " ^ Int.toString nToks)
            else ()
      val tokTypesOpt = Gguf.getIntArray hdr "tokenizer.ggml.token_type"
      val () =
        case tokTypesOpt of
          NONE => ()
        | SOME ts =>
            if List.length ts <> nToks then
              NnError.formatError (opName, "tokenizer.ggml.token_type length mismatch")
            else ()

      val kind =
        case modelStr of
          "gpt2" => ByteBpe
        | "llama" => SpmBpe
        | "spm" => SpmBpe
        | "t5" => Unigram
        | "unigram" => Unigram
        | "bert" => WordPiece
        | "wordpiece" => WordPiece
        | _ => NnError.unsupportedError (opName, "unsupported GGUF tokenizer model '" ^ modelStr ^ "'")

      val preStr = Option.getOpt (Gguf.getString hdr "tokenizer.ggml.pre", "")
      val addSpacePrefix =
        case Gguf.getBool hdr "tokenizer.ggml.add_space_prefix" of
          SOME b => b
        | NONE => (kind = SpmBpe orelse kind = Unigram)

      val tokVec = Vector.fromList tokens
      val specialSet = IntTable.new 32
      val specialVec =
        case tokTypesOpt of
          NONE => Vector.tabulate (nToks, fn _ => false)
        | SOME ts =>
            let
              val tv = Vector.fromList ts
            in
              Vector.tabulate (nToks, fn i =>
                let val ty = Vector.sub (tv, i)
                in
                  if ty = 3 orelse ty = 4 then
                    (IntTable.insert (specialSet, i, ()); true)
                  else false
                end)
            end

      val addedTokens =
        Vector.foldri (fn (id, s, acc) =>
          if Vector.sub (specialVec, id) andalso s <> "" then
            {
              id = id, content = s, singleWord = false,
              lstrip = false, rstrip = false, normalized = false, special = true
            } :: acc
          else acc) [] tokVec

      val tokToId = StringTable.new (Int.max (16, nToks))
      val uniqueVocab = ref []
      val () =
        Vector.appi (fn (id, s) =>
          if not (StringTable.member (tokToId, s)) then
            (StringTable.insert (tokToId, s, id);
             uniqueVocab := ((s, id) :: !uniqueVocab))
          else ()) tokVec
      val uniqueVocabPairs = List.rev (!uniqueVocab)

      val bosId = checkOptId nToks (Gguf.getInt hdr "tokenizer.ggml.bos_token_id")
      val eosId = checkOptId nToks (Gguf.getInt hdr "tokenizer.ggml.eos_token_id")
      val unkId = checkOptId nToks (Gguf.getInt hdr "tokenizer.ggml.unknown_token_id")
      val padId = checkOptId nToks (Gguf.getInt hdr "tokenizer.ggml.padding_token_id")
      val addBos = Option.getOpt (Gguf.getBool hdr "tokenizer.ggml.add_bos_token", kind = SpmBpe)
      val addEos = Option.getOpt (Gguf.getBool hdr "tokenizer.ggml.add_eos_token", false)
      val chatTmpl = Gguf.getString hdr "tokenizer.chat_template"

      val mergesList =
        if kind = SpmBpe andalso List.null mergesExplicit then
          case scoresOpt of
            SOME ss =>
              let
                val maxSynth = Int.max (1024, Int.max (#maxMerges lim, nToks * 4))
              in
                synthesizeScoreMerges (tokVec, Vector.fromList ss, fn i => Vector.sub (specialVec, i), tokToId, maxSynth)
              end
          | NONE => []
        else mergesExplicit
      val nlpLim = toNlpLimits lim (if List.null mergesExplicit then List.length mergesList else 0)

      val unkStrOpt = Option.map (fn uid => Vector.sub (tokVec, uid)) unkId
      val wpExtraUnkOpt =
        if kind = WordPiece then
          let val wpUnk = Option.getOpt (unkStrOpt, "[UNK]")
          in if StringTable.member (tokToId, wpUnk) then NONE else SOME wpUnk end
        else NONE
      val tokVecFinal =
        case wpExtraUnkOpt of
          NONE => tokVec
        | SOME wpUnk => Vector.tabulate (nToks + 1, fn i => if i < nToks then Vector.sub (tokVec, i) else wpUnk)
      val unkIdFinal =
        case wpExtraUnkOpt of
          NONE => unkId
        | SOME _ => SOME nToks
      val normOpt =
        case kind of
          ByteBpe => NONE
        | WordPiece =>
            SOME (Tokenizer.NormBert {
              cleanText = true, handleChineseChars = true,
              stripAccents = SOME true, lowercase = true
            })
        | SpmBpe => SOME Tokenizer.NormNfkc
        | Unigram => SOME Tokenizer.NormNfkc

      val preOpt =
        case kind of
          ByteBpe => SOME (ggufBytePreTokenizer preStr)
        | WordPiece => SOME Tokenizer.PreBert
        | _ =>
            SOME (Tokenizer.PreMetaspace {
              replacement = metaspaceStr,
              prependScheme = if addSpacePrefix then "always" else "never",
              split = false
            })

      val decOpt =
        case kind of
          ByteBpe => SOME Tokenizer.DecByteLevel
        | WordPiece => SOME (Tokenizer.DecWordPiece {prefix = "##", cleanup = true})
        | _ =>
            let
              val baseDecs = [
                Tokenizer.DecReplace {pattern = metaspaceStr, isRegex = false, content = " "},
                Tokenizer.DecByteFallback,
                Tokenizer.DecFuse
              ]
              val fullDecs =
                if addSpacePrefix then
                  baseDecs @ [Tokenizer.DecStrip {content = " ", startCount = 1, stopCount = 0}]
                else baseDecs
            in
              SOME (Tokenizer.DecSequence fullDecs)
            end

      val tokLim =
        if Option.isSome wpExtraUnkOpt then
          {
            maxInputBytes = #maxInputBytes nlpLim,
            maxTokens = #maxTokens nlpLim + 1,
            maxVocabSize = #maxVocabSize nlpLim + 1,
            maxMerges = #maxMerges nlpLim,
            maxAffixRules = #maxAffixRules nlpLim,
            maxCompoundDepth = #maxCompoundDepth nlpLim,
            maxSuggestions = #maxSuggestions nlpLim,
            maxChartLen = #maxChartLen nlpLim,
            maxBeamWidth = #maxBeamWidth nlpLim,
            maxDecompressedBytes = #maxDecompressedBytes nlpLim
          }
        else nlpLim

      val model =
        (case kind of
           ByteBpe =>
             Tokenizer.ModelBpe (BpeTokenizer.newBpe nlpLim {
               vocab = uniqueVocabPairs,
               merges = mergesList,
               unkToken = unkStrOpt,
               continuingSubwordPrefix = NONE,
               endOfWordSuffix = NONE,
               fuseUnk = false,
               byteFallback = false,
               dropout = NONE,
               ignoreMerges = false
             })
         | SpmBpe =>
             Tokenizer.ModelBpe (BpeTokenizer.newBpe nlpLim {
               vocab = uniqueVocabPairs,
               merges = mergesList,
               unkToken = unkStrOpt,
               continuingSubwordPrefix = NONE,
               endOfWordSuffix = NONE,
               fuseUnk = true,
               byteFallback = true,
               dropout = NONE,
               ignoreMerges = false
             })
         | WordPiece =>
             let
               val wpUnk = Option.getOpt (unkStrOpt, "[UNK]")
               val wpVocab =
                 case wpExtraUnkOpt of
                   NONE => uniqueVocabPairs
                 | SOME _ => uniqueVocabPairs @ [(wpUnk, nToks)]
             in
               Tokenizer.ModelWordPiece (BpeTokenizer.newWordPiece tokLim {
                 vocab = wpVocab,
                 unkToken = wpUnk,
                 continuingSubwordPrefix = "##",
                 maxInputCharsPerWord = 100
               })
             end
         | Unigram =>
             let
               val scVec =
                 case scoresOpt of
                   SOME ss => Vector.fromList (List.map (fn r => if Real.isNan r then ~1.0e30 else r) ss)
                 | NONE => Vector.tabulate (nToks, fn _ => 0.0)
             in
               Tokenizer.ModelUnigram {
                 vocab = Vector.tabulate (nToks, fn i => (Vector.sub (tokVec, i), Vector.sub (scVec, i))),
                 unkId = unkId,
                 byteFallback = true
               }
             end)
        handle ex => mapNlpError (opName, ex)

      val tok =
        Tokenizer.fromParts tokLim {
          normalizer = normOpt,
          preTokenizer = preOpt,
          model = model,
          postProcessor = NONE,
          decoder = decOpt,
          addedTokens = addedTokens,
          truncation = NONE,
          padding = NONE
        }
        handle ex => mapNlpError (opName, ex)
    in
      {
        tok = tok,
        kind = kind,
        vocabVec = SOME tokVecFinal,
        specialSet = specialSet,
        bosId = bosId,
        eosId = eosId,
        padId = padId,
        unkId = unkIdFinal,
        addBos = addBos,
        addEos = addEos,
        chatTmpl = chatTmpl
      }
    end

  (* ---- HuggingFace tokenizer.json Loader ---- *)

  fun jsonStrField (k : string, v : Json.value) : string option =
    Option.mapPartial Json.toStringVal (Json.getField (k, v))

  fun jsonBoolField (k : string, v : Json.value) : bool option =
    Option.mapPartial Json.toBool (Json.getField (k, v))

  fun jsonIntField (k : string, v : Json.value) : int option =
    Option.mapPartial Json.toInt (Json.getField (k, v))

  fun preUsesMetaspace (v : Json.value) : bool =
    case jsonStrField ("type", v) of
      SOME "Metaspace" => true
    | SOME "Sequence" =>
        (case Option.mapPartial Json.toArray (Json.getField ("pretokenizers", v)) of
           SOME ps => List.exists preUsesMetaspace ps
         | NONE => false)
    | _ => false

  fun preUsesByteLevel (v : Json.value) : bool =
    case jsonStrField ("type", v) of
      SOME "ByteLevel" => true
    | SOME "Sequence" =>
        (case Option.mapPartial Json.toArray (Json.getField ("pretokenizers", v)) of
           SOME ps => List.exists preUsesByteLevel ps
         | NONE => false)
    | _ => false

  fun fromHfJson (lim : NnLimits.limits) (jsonText : string) : t =
    let
      val opName = "NnTokenizer.fromHfJson"
      val () =
        if String.size jsonText > #maxHeaderBytes lim then
          NnError.limitError (opName,
            "tokenizer.json length " ^ Int.toString (String.size jsonText)
            ^ " exceeds maxHeaderBytes " ^ Int.toString (#maxHeaderBytes lim))
        else ()
      val maxItems = Int.max (#maxTokens lim, #maxMerges lim)
      val jLim : JsonConfig.limits = {
        maxDepth = SOME (#maxMetadataDepth lim),
        maxStringBytes = SOME (#maxStringBytes lim),
        maxNumberBytes = SOME 128,
        maxArrayItems = SOME maxItems,
        maxObjectMembers = SOME maxItems,
        maxInputBytes = SOME (#maxHeaderBytes lim),
        maxPatchCopyNodes = SOME maxItems
      }
      val cfg = JsonConfig.withLimits jLim JsonConfig.default
      val root =
        Json.parseWith cfg jsonText
        handle JsonPos.JsonError err =>
          let val msg = #message err
          in
            if #category err = JsonPos.Limit
               orelse String.isSubstring "limit" msg
               orelse String.isSubstring "depth" msg
               orelse String.isSubstring "maximum" msg then
              NnError.limitError (opName, "tokenizer.json exceeded limits: " ^ msg)
            else
              NnError.formatError (opName, "malformed tokenizer.json: " ^ msg)
          end

      val modelObj =
        case Json.getField ("model", root) of
          SOME m => m
        | NONE => NnError.formatError (opName, "tokenizer.json missing 'model' object")
      val modelTypeStr =
        case jsonStrField ("type", modelObj) of
          SOME s => s
        | NONE =>
            if Option.isSome (Json.getField ("merges", modelObj)) then "BPE"
            else NnError.formatError (opName, "tokenizer.json model missing 'type'")

      (* Enforce NnLimits vocab & merges caps before invoking Tokenizer *)
      val () =
        case Json.getField ("vocab", modelObj) of
          SOME (Json.Object ms) =>
            if List.length ms > #maxTokens lim then
              NnError.limitError (opName, "vocab size exceeds maxTokens")
            else ()
        | SOME (Json.Array xs) =>
            if List.length xs > #maxTokens lim then
              NnError.limitError (opName, "vocab size exceeds maxTokens")
            else ()
        | _ => ()
      val () =
        case Json.getField ("merges", modelObj) of
          SOME (Json.Array ms) =>
            if List.length ms > #maxMerges lim then
              NnError.limitError (opName, "merges count exceeds maxMerges")
            else ()
        | _ => ()

      val preValOpt = Json.getField ("pre_tokenizer", root)
      val hasMetaspacePre =
        case preValOpt of
          SOME pv => preUsesMetaspace pv
        | NONE => false
      val hasByteLevelPre =
        case preValOpt of
          SOME pv => preUsesByteLevel pv
        | NONE => false
      val byteFallback = Option.getOpt (jsonBoolField ("byte_fallback", modelObj), false)

      val kind =
        case modelTypeStr of
          "BPE" => if hasMetaspacePre orelse byteFallback then SpmBpe else ByteBpe
        | "Unigram" => Unigram
        | "WordPiece" => WordPiece
        | _ => NnError.unsupportedError (opName, "unsupported HF tokenizer model type '" ^ modelTypeStr ^ "'")

      (* Check for duplicate keys in BPE/WordPiece vocab JSON object *)
      val dupVocabPairs : (string * int) list =
        case Json.getField ("vocab", modelObj) of
          SOME (Json.Object ms) =>
            let
              val seen = StringTable.new (Int.max (16, List.length ms))
              val dups = ref []
              val () =
                List.app (fn (k, v) =>
                  if StringTable.member (seen, k) then
                    case Json.toInt v of
                      SOME id => dups := ((k, id) :: !dups)
                    | NONE => ()
                  else StringTable.insert (seen, k, ())) ms
            in
              List.rev (!dups)
            end
        | _ => []

      (* Supply default ByteLevel decoder when HF BPE omits "decoder", ensure model "type" exists,
         and deduplicate any duplicate vocab keys into added_tokens *)
      val effectiveJson =
        let
          val needType = not (Option.isSome (jsonStrField ("type", modelObj)))
          val decMissing =
            case Json.getField ("decoder", root) of
              NONE => true
            | SOME Json.Null => true
            | _ => false
          val needByteDec = decMissing andalso (kind = ByteBpe) andalso hasByteLevelPre
          val needDedup = not (List.null dupVocabPairs)
        in
          if not needType andalso not needByteDec andalso not needDedup then jsonText
          else
            case Json.toObject root of
              NONE => jsonText
            | SOME fields =>
                let
                  fun dedupVocab (Json.Object ms) =
                        let
                          val seen = StringTable.new (Int.max (16, List.length ms))
                          val out = ref []
                          val () =
                            List.app (fn (k, v) =>
                              if StringTable.member (seen, k) then ()
                              else (StringTable.insert (seen, k, ()); out := ((k, v) :: !out))) ms
                        in
                          Json.Object (List.rev (!out))
                        end
                    | dedupVocab other = other
                  fun rewriteModel mv =
                    case Json.toObject mv of
                      NONE => mv
                    | SOME mfs =>
                        let
                          val mfs1 =
                            if not needType then mfs
                            else ("type", Json.String modelTypeStr) :: mfs
                          val mfs2 =
                            if not needDedup then mfs1
                            else List.map (fn (k, v) =>
                              if k = "vocab" then (k, dedupVocab v) else (k, v)) mfs1
                        in
                          Json.Object mfs2
                        end
                  val fields1 =
                    if not needType andalso not needDedup then fields
                    else List.map (fn (k, v) => if k = "model" then (k, rewriteModel v) else (k, v)) fields
                  val fields2 =
                    if not needByteDec then fields1
                    else
                      ("decoder", Json.Object [("type", Json.String "ByteLevel")])
                      :: List.filter (fn (k, _) => k <> "decoder") fields1
                  val extraAdded =
                    List.map (fn (k, id) =>
                      Json.Object [
                        ("id", Json.int id),
                        ("content", Json.String k),
                        ("special", Json.Bool false)
                      ]) dupVocabPairs
                  val fields3 =
                    if not needDedup then fields2
                    else
                      let
                        val hasAdded = List.exists (fn (k, _) => k = "added_tokens") fields2
                      in
                        if hasAdded then
                          List.map (fn (k, v) =>
                            if k = "added_tokens" then
                              case v of
                                Json.Array xs => (k, Json.Array (xs @ extraAdded))
                              | _ => (k, Json.Array extraAdded)
                            else (k, v)) fields2
                        else ("added_tokens", Json.Array extraAdded) :: fields2
                      end
                in
                  Json.encode (Json.Object fields3)
                end
        end

      val nlpLim0 = toNlpLimits lim 0
      val effBytes = Int.max (#maxInputBytes nlpLim0, String.size effectiveJson)
      val nlpLim : NlpLimits.t = {
        maxInputBytes = effBytes,
        maxTokens = #maxTokens nlpLim0,
        maxVocabSize = #maxVocabSize nlpLim0,
        maxMerges = #maxMerges nlpLim0,
        maxAffixRules = #maxAffixRules nlpLim0,
        maxCompoundDepth = #maxCompoundDepth nlpLim0,
        maxSuggestions = #maxSuggestions nlpLim0,
        maxChartLen = #maxChartLen nlpLim0,
        maxBeamWidth = #maxBeamWidth nlpLim0,
        maxDecompressedBytes = Int.max (#maxDecompressedBytes nlpLim0, effBytes)
      }
      val tok =
        Tokenizer.fromJsonString nlpLim effectiveJson
        handle ex => mapNlpError (opName, ex)
      val vSize = Tokenizer.vocabSize tok
      val () =
        if vSize <= 0 then
          NnError.formatError (opName, "empty tokenizer vocabulary")
        else ()

      val specialSet = IntTable.new 32
      val () =
        case Option.mapPartial Json.toArray (Json.getField ("added_tokens", root)) of
          NONE => ()
        | SOME items =>
            List.app (fn av =>
              case (jsonIntField ("id", av), jsonBoolField ("special", av)) of
                (SOME tid, SOME true) =>
                  if tid >= 0 andalso Option.isSome (Tokenizer.idToToken (tok, tid)) then
                    IntTable.insert (specialSet, tid, ())
                  else ()
              | _ => ()) items

      fun findFirstId [] = NONE
        | findFirstId (name :: rest) =
            case Tokenizer.tokenToId (tok, name) of
              SOME id => SOME id
            | NONE => findFirstId rest

      val bosId = findFirstId ["<s>", "<bos>", "<|begin_of_text|>", "<|startoftext|>", "[CLS]"]
      val eosId = findFirstId ["</s>", "<eos>", "<|end_of_text|>", "<|endoftext|>", "<|im_end|>", "[SEP]"]
      val padId = findFirstId ["<pad>", "[PAD]", "<|finetune_right_pad_id|>"]
      val unkId =
        case jsonIntField ("unk_id", modelObj) of
          SOME uid =>
            if uid >= 0 andalso Option.isSome (Tokenizer.idToToken (tok, uid)) then SOME uid
            else NONE
        | NONE =>
            (case jsonStrField ("unk_token", modelObj) of
               SOME u => findFirstId [u]
             | NONE => findFirstId ["<unk>", "[UNK]"])
    in
      {
        tok = tok,
        kind = kind,
        vocabVec = NONE,
        specialSet = specialSet,
        bosId = bosId,
        eosId = eosId,
        padId = padId,
        unkId = unkId,
        addBos = (kind = SpmBpe orelse kind = Unigram),
        addEos = false,
        chatTmpl = jsonStrField ("chat_template", root)
      }
    end

  fun fromHfFile (lim : NnLimits.limits) (path : string) : t =
    let
      val opName = "NnTokenizer.fromHfFile"
      val text =
        FileIo.readTextBounded (IntInf.fromInt (#maxHeaderBytes lim), path)
        handle FileIo.FileTooLarge _ =>
          NnError.limitError (opName,
            "tokenizer file '" ^ path ^ "' exceeds maxHeaderBytes "
            ^ Int.toString (#maxHeaderBytes lim))
             | IO.Io e =>
          NnError.ioError (opName, "cannot read '" ^ path ^ "': " ^ #name e)
    in
      fromHfJson lim text
    end

  (* ---- Inspection & Vocabulary Queries ---- *)

  fun modelKind (t : t) : model_kind = #kind t
  fun vocabSize (t : t) : int =
    case #vocabVec t of
      SOME vv => Vector.length vv
    | NONE => Tokenizer.vocabSize (#tok t)
  fun bosId (t : t) : int option = #bosId t
  fun eosId (t : t) : int option = #eosId t
  fun padId (t : t) : int option = #padId t
  fun unkId (t : t) : int option = #unkId t
  fun addBosDefault (t : t) : bool = #addBos t
  fun addEosDefault (t : t) : bool = #addEos t
  fun chatTemplate (t : t) : string option = #chatTmpl t

  fun idToToken (t : t) (id : int) : string option =
    case #vocabVec t of
      SOME vv =>
        if id >= 0 andalso id < Vector.length vv then SOME (Vector.sub (vv, id))
        else Tokenizer.idToToken (#tok t, id)
    | NONE => Tokenizer.idToToken (#tok t, id)

  fun tokenToId (t : t) (s : string) : int option =
    Tokenizer.tokenToId (#tok t, s)

  fun isSpecialToken (t : t) (id : int) : bool =
    IntTable.member (#specialSet t, id)

  (* ---- Encoding, Decoding & Streaming ---- *)

  fun encode {addBos : bool, addEos : bool} (t : t) (text : string) : int list =
    let
      val enc =
        Tokenizer.encode (#tok t, {addSpecialTokens = false, truncation = NONE, padding = NONE}) text
        handle ex => mapNlpError ("NnTokenizer.encode", ex)
      val body = Vector.foldr (op ::) [] (Tokenizer.ids enc)
      val withBos =
        if addBos then
          case #bosId t of SOME b => b :: body | NONE => body
        else body
      val withEos =
        if addEos then
          case #eosId t of SOME e => withBos @ [e] | NONE => withBos
        else withBos
    in
      withEos
    end

  fun decode {skipSpecial : bool} (t : t) (ids : int list) : string =
    let
      val validIds = List.filter (fn id => Option.isSome (Tokenizer.idToToken (#tok t, id))) ids
    in
      Tokenizer.decode (#tok t, {skipSpecialTokens = skipSpecial}) validIds
      handle ex => mapNlpError ("NnTokenizer.decode", ex)
    end

  fun newStream {skipSpecial : bool} (t : t) : stream_decoder =
    TokenizerStream.newStream {skipSpecialTokens = skipSpecial} (#tok t)

  fun feedToken (sd : stream_decoder, tid : int) : string * stream_decoder =
    TokenizerStream.feedToken (sd, tid)
    handle NlpError.Error {category = NlpError.Vocab, ...} => ("", sd)
         | ex => mapNlpError ("NnTokenizer.feedToken", ex)

  fun flushStream (sd : stream_decoder) : string =
    #1 (TokenizerStream.flushStream sd)

  (* ---- Chat Templates ---- *)

  fun applyChatTemplate (tmpl : chat_template) (msgs : chat_message list) : string =
    let
      val cb = CharBuf.new 256
      val lastIsAssistant =
        case List.rev msgs of
          ({role, ...} :: _) => role = "assistant"
        | [] => false
    in
      case tmpl of
        ChatML =>
          (List.app (fn {role, content} =>
             CharBuf.pushString (cb, "<|im_start|>" ^ role ^ "\n" ^ content ^ "<|im_end|>\n")) msgs;
           if not lastIsAssistant then CharBuf.pushString (cb, "<|im_start|>assistant\n") else ();
           CharBuf.toString cb)
      | Llama3 =>
          (CharBuf.pushString (cb, "<|begin_of_text|>");
           List.app (fn {role, content} =>
             CharBuf.pushString (cb,
               "<|start_header_id|>" ^ role ^ "<|end_header_id|>\n\n" ^ content ^ "<|eot_id|>")) msgs;
           if not lastIsAssistant then
             CharBuf.pushString (cb, "<|start_header_id|>assistant<|end_header_id|>\n\n")
           else ();
           CharBuf.toString cb)
      | Gemma =>
          let
            fun foldGemma ([], sysOpt) =
                  (case sysOpt of
                     SOME sys => CharBuf.pushString (cb, "<start_of_turn>user\n" ^ sys ^ "<end_of_turn>\n")
                   | NONE => ())
              | foldGemma ({role, content} :: rest, sysOpt) =
                  if role = "system" then foldGemma (rest, SOME content)
                  else
                    let
                      val rName = if role = "assistant" then "model" else role
                      val body =
                        case (role, sysOpt) of
                          ("user", SOME sys) => sys ^ "\n\n" ^ content
                        | _ => content
                      val sysNext = if role = "user" then NONE else sysOpt
                    in
                      CharBuf.pushString (cb, "<start_of_turn>" ^ rName ^ "\n" ^ body ^ "<end_of_turn>\n");
                      foldGemma (rest, sysNext)
                    end
          in
            foldGemma (msgs, NONE);
            if not lastIsAssistant then CharBuf.pushString (cb, "<start_of_turn>model\n") else ();
            CharBuf.toString cb
          end
      | Llama2 =>
          let
            fun foldL2 ([], sysOpt) =
                  (case sysOpt of
                     SOME sys => CharBuf.pushString (cb, "<s>[INST] <<SYS>>\n" ^ sys ^ "\n<</SYS>>\n\n [/INST]")
                   | NONE => ())
              | foldL2 ({role, content} :: rest, sysOpt) =
                  if role = "system" then foldL2 (rest, SOME content)
                  else if role = "user" then
                    let
                      val body =
                        case sysOpt of
                          SOME sys => "<<SYS>>\n" ^ sys ^ "\n<</SYS>>\n\n" ^ content
                        | NONE => content
                    in
                      CharBuf.pushString (cb, "<s>[INST] " ^ body ^ " [/INST]");
                      foldL2 (rest, NONE)
                    end
                  else
                    (CharBuf.pushString (cb, " " ^ content ^ " </s>");
                     foldL2 (rest, sysOpt))
          in
            foldL2 (msgs, NONE);
            CharBuf.toString cb
          end
      | Mistral =>
          let
            fun foldMis ([], sysOpt) =
                  (case sysOpt of
                     SOME sys => CharBuf.pushString (cb, "[INST] " ^ sys ^ " [/INST]")
                   | NONE => ())
              | foldMis ({role, content} :: rest, sysOpt) =
                  if role = "system" then foldMis (rest, SOME content)
                  else if role = "user" then
                    let
                      val body =
                        case sysOpt of
                          SOME sys => sys ^ "\n\n" ^ content
                        | NONE => content
                    in
                      CharBuf.pushString (cb, "[INST] " ^ body ^ " [/INST]");
                      foldMis (rest, NONE)
                    end
                  else
                    (CharBuf.pushString (cb, content ^ "</s>");
                     foldMis (rest, sysOpt))
          in
            foldMis (msgs, NONE);
            CharBuf.toString cb
          end
      | Plain =>
          (List.app (fn {role, content} =>
             CharBuf.pushString (cb, role ^ ": " ^ content ^ "\n")) msgs;
           if not lastIsAssistant then CharBuf.pushString (cb, "assistant: ") else ();
           CharBuf.toString cb)
    end
end

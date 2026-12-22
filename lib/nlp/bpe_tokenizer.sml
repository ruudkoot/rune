(* Byte-Pair Encoding (BPE) and WordPiece subword tokenization, GPT-2 and BERT
   legacy loaders, and pure-SML corpus trainers (docs/plans/lib/nlp.md, M5).

   Implements: BPE_TOKENIZER *)
structure BpeTokenizer :> BPE_TOKENIZER =
struct
  type token_span = {
    id : int,
    token : string,
    startByte : int,
    endByte : int
  }

  type bpe_config = {
    vocab : (string * int) list,
    merges : (string * string) list,
    unkToken : string option,
    continuingSubwordPrefix : string option,
    endOfWordSuffix : string option,
    fuseUnk : bool,
    byteFallback : bool,
    dropout : real option,
    ignoreMerges : bool
  }

  type wordpiece_config = {
    vocab : (string * int) list,
    unkToken : string,
    continuingSubwordPrefix : string,
    maxInputCharsPerWord : int
  }

  structure PairKey : HASH_KEY =
  struct
    type hash_key = int * int
    val hash = Hash.pair (Hash.int, Hash.int)
    fun same ((a1, b1), (a2, b2)) = a1 = a2 andalso b1 = b2
  end

  structure PairTable = HashTableFn (PairKey)

  type id_table = {
    dense : string option vector option,
    sparse : string IntTable.table,
    count : int
  }

  type bpe_model = {
    limits : NlpLimits.t,
    config : bpe_config,
    tokToId : int StringTable.table,
    idToTok : id_table,
    merges : (int * int) PairTable.table,
    unkId : int option,
    byteIds : int vector option
  }

  type wordpiece_model = {
    limits : NlpLimits.t,
    config : wordpiece_config,
    tokToId : int StringTable.table,
    idToTok : id_table,
    unkId : int
  }

  (* ---- GPT-2 byte-level 256-byte bijection ---- *)

  val (byteToCpVec, byteToStrVec, cpToByteVec, bytesToUniVec) =
    let
      val cpArr = Array.array (256, 0)
      val strArr = Array.array (256, "")
      val revArr = Array.array (324, NONE)
      fun isDirect b =
        (b >= 33 andalso b <= 126)
        orelse (b >= 161 andalso b <= 172)
        orelse (b >= 174 andalso b <= 255)
      fun loop (b, extra) =
        if b >= 256 then ()
        else
          let
            val (cp, nextExtra) =
              if isDirect b then (b, extra)
              else (256 + extra, extra + 1)
            val s = Utf8.encode cp
          in
            Array.update (cpArr, b, cp);
            Array.update (strArr, b, s);
            Array.update (revArr, cp, SOME b);
            loop (b + 1, nextExtra)
          end
      val () = loop (0, 0)
      val cpVec = Array.vector cpArr
      val strVec = Array.vector strArr
      val revVec = Array.vector revArr
      val pairs = Vector.tabulate (256, fn b => (b, Vector.sub (strVec, b)))
    in
      (cpVec, strVec, revVec, pairs)
    end

  fun bytesToUnicode () = bytesToUniVec

  fun byteToUnicodeScalar b =
    if b < 0 orelse b > 255 then
      NlpError.fail (NlpError.Format, "byte out of 0..255 range: " ^ Int.toString b)
    else
      Vector.sub (byteToCpVec, b)

  fun unicodeScalarToByte cp =
    if cp >= 0 andalso cp < Vector.length cpToByteVec then
      Vector.sub (cpToByteVec, cp)
    else
      NONE

  fun byteLevelEncode (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (if n < 16 then 16 else n * 2)
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let
            val b = Char.ord (String.sub (s, i))
          in
            CharBuf.pushString (buf, Vector.sub (byteToStrVec, b));
            loop (i + 1)
          end
    in
      loop 0
    end

  fun byteLevelDecode (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (if n < 16 then 16 else n)
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let
            val (cp, w) = Utf8.next (s, i)
          in
            case unicodeScalarToByte cp of
              SOME b => CharBuf.pushChar (buf, Char.chr b)
            | NONE => CharBuf.pushString (buf, String.substring (s, i, w));
            loop (i + w)
          end
    in
      loop 0
    end

  (* ---- Shared vocabulary helpers ---- *)

  fun buildVocabTables (limits : NlpLimits.t) (vocab : (string * int) list)
      : int StringTable.table * id_table =
    let
      val count = List.length vocab
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, count)
      val tokToId = StringTable.new (if count < 16 then 16 else count * 2)
      val sparse = IntTable.new (if count < 16 then 16 else count * 2)
      fun scan ([], maxId) = maxId
        | scan ((tok, id) :: rest, maxId) =
            if id < 0 then
              NlpError.fail (NlpError.Vocab, "negative token id for '" ^ tok ^ "'")
            else if StringTable.member (tokToId, tok) then
              NlpError.fail (NlpError.Vocab, "duplicate vocabulary token: '" ^ tok ^ "'")
            else if IntTable.member (sparse, id) then
              NlpError.fail (NlpError.Vocab, "duplicate vocabulary id: " ^ Int.toString id)
            else
              (StringTable.insert (tokToId, tok, id);
               IntTable.insert (sparse, id, tok);
               scan (rest, if id > maxId then id else maxId))
      val maxId = scan (vocab, ~1)
      val dense =
        if maxId >= 0 andalso maxId <= #maxVocabSize limits andalso maxId < count * 2 + 256 then
          let
            val arr = Array.array (maxId + 1, NONE)
            val () = List.app (fn (tok, id) => Array.update (arr, id, SOME tok)) vocab
          in
            SOME (Array.vector arr)
          end
        else
          NONE
    in
      (tokToId, {dense = dense, sparse = sparse, count = count})
    end

  fun lookupId (tbl : id_table, id : int) : string option =
    if id < 0 then NONE
    else
      case #dense tbl of
        SOME v =>
          if id < Vector.length v then Vector.sub (v, id) else NONE
      | NONE => IntTable.find (#sparse tbl, id)

  fun hexByteToken (b : int) : string =
    let
      fun hexDigit n =
        if n < 10 then Char.chr (48 + n)
        else Char.chr (65 + (n - 10))
      val hi = hexDigit (b div 16)
      val lo = hexDigit (b mod 16)
    in
      "<0x" ^ String.implode [hi, lo] ^ ">"
    end

  fun buildByteFallbackIds (tokToId : int StringTable.table) : int vector option =
    let
      val arr = Array.array (256, ~1)
      fun check i =
        if i >= 256 then SOME (Array.vector arr)
        else
          case StringTable.find (tokToId, hexByteToken i) of
            SOME id => (Array.update (arr, i, id); check (i + 1))
          | NONE => NONE
    in
      check 0
    end

  fun checkDropout (NONE : real option) = ()
    | checkDropout (SOME p) =
        if Real.isNan p orelse p < 0.0 orelse p >= 1.0 then
          NlpError.fail (NlpError.Format, "dropout must be in [0.0, 1.0)")
        else ()

  (* ---- BPE model construction & GPT-2 loader ---- *)

  fun newBpe (limits : NlpLimits.t) (cfg : bpe_config) : bpe_model =
    let
      val () = NlpLimits.validate limits
      val () = checkDropout (#dropout cfg)
      val (tokToId, idToTok) = buildVocabTables limits (#vocab cfg)
      val mergeCount = List.length (#merges cfg)
      val () = NlpLimits.checkCap ("merges", #maxMerges limits, mergeCount)
      val unkId =
        case #unkToken cfg of
          NONE => NONE
        | SOME u =>
            (case StringTable.find (tokToId, u) of
               SOME id => SOME id
             | NONE => NlpError.fail (NlpError.Vocab, "unkToken '" ^ u ^ "' not found in vocab"))
      val merges = PairTable.new (if mergeCount < 16 then 16 else mergeCount * 2)
      val pfxOpt = #continuingSubwordPrefix cfg
      fun combineToks (a : string, b : string) : string =
        case pfxOpt of
          NONE => a ^ b
        | SOME pfx =>
            if String.isPrefix pfx b then
              a ^ String.extract (b, String.size pfx, NONE)
            else
              a ^ b
      fun addMerges ([], _) = ()
        | addMerges ((a, b) :: rest, rank) =
            (case (StringTable.find (tokToId, a), StringTable.find (tokToId, b),
                   StringTable.find (tokToId, combineToks (a, b))) of
               (SOME idA, SOME idB, SOME idAB) =>
                 if PairTable.member (merges, (idA, idB)) then ()
                 else PairTable.insert (merges, (idA, idB), (rank, idAB))
             | _ => ();
             addMerges (rest, rank + 1))
      val () = addMerges (#merges cfg, 0)
      val byteIds =
        if #byteFallback cfg then buildByteFallbackIds tokToId else NONE
    in
      {
        limits = limits,
        config = cfg,
        tokToId = tokToId,
        idToTok = idToTok,
        merges = merges,
        unkId = unkId,
        byteIds = byteIds
      }
    end

  fun splitLines (s : string) : string list =
    let
      val n = String.size s
      fun trimCR line =
        let val m = String.size line
        in if m > 0 andalso String.sub (line, m - 1) = #"\r" then
             String.substring (line, 0, m - 1)
           else line
        end
      fun go (i, start, acc) =
        if i >= n then
          let
            val last = trimCR (String.substring (s, start, n - start))
          in
            if last = "" then List.rev acc else List.rev (last :: acc)
          end
        else if String.sub (s, i) = #"\n" then
          let
            val line = trimCR (String.substring (s, start, i - start))
          in
            go (i + 1, i + 1, line :: acc)
          end
        else
          go (i + 1, start, acc)
    in
      if n = 0 then [] else go (0, 0, [])
    end

  fun parseMergeLine (line : string) : (string * string) option =
    let
      val n = String.size line
      fun findSpace i =
        if i >= n then NONE
        else if String.sub (line, i) = #" " then SOME i
        else findSpace (i + 1)
    in
      if n = 0 orelse String.sub (line, 0) = #"#" then NONE
      else
        case findSpace 0 of
          NONE =>
            NlpError.fail (NlpError.Format, "malformed BPE merge line: '" ^ line ^ "'")
        | SOME sp =>
            let
              val a = String.substring (line, 0, sp)
              val b = String.substring (line, sp + 1, n - sp - 1)
            in
              if a = "" orelse b = "" then
                NlpError.fail (NlpError.Format, "malformed BPE merge line: '" ^ line ^ "'")
              else
                SOME (a, b)
            end
    end

  fun fromGpt2Strings (limits : NlpLimits.t) {vocabJson : string, mergesTxt : string} : bpe_model =
    let
      val () = NlpLimits.validate limits
      val () = NlpLimits.checkCap ("vocabJson", #maxInputBytes limits, String.size vocabJson)
      val () = NlpLimits.checkCap ("mergesTxt", #maxInputBytes limits, String.size mergesTxt)
      val jv = Json.parse vocabJson
        handle JsonPos.JsonError {message, ...} =>
          NlpError.fail (NlpError.Format, "invalid GPT-2 vocab JSON: " ^ message)
      val fields =
        case Json.toObject jv of
          SOME fs => fs
        | NONE => NlpError.fail (NlpError.Format, "GPT-2 vocab JSON must be an object")
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, List.length fields)
      val vocab =
        List.map (fn (k, v) =>
          case Json.toInt v of
            SOME id => (k, id)
          | NONE => NlpError.fail (NlpError.Format, "non-integer id in GPT-2 vocab for '" ^ k ^ "'"))
          fields
      val lines = splitLines mergesTxt
      fun collectMerges ([], count, acc) = List.rev acc
        | collectMerges (ln :: rest, count, acc) =
            case parseMergeLine ln of
              NONE => collectMerges (rest, count, acc)
            | SOME pair =>
                let
                  val count' = count + 1
                  val () = NlpLimits.checkCap ("merges", #maxMerges limits, count')
                in
                  collectMerges (rest, count', pair :: acc)
                end
      val merges = collectMerges (lines, 0, [])
    in
      newBpe limits {
        vocab = vocab,
        merges = merges,
        unkToken = NONE,
        continuingSubwordPrefix = NONE,
        endOfWordSuffix = NONE,
        fuseUnk = false,
        byteFallback = false,
        dropout = NONE,
        ignoreMerges = false
      }
    end

  fun withBpeDropout (m : bpe_model, p : real option) : bpe_model =
    let
      val () = checkDropout p
      val c = #config m
    in
      {
        limits = #limits m,
        config = {
          vocab = #vocab c,
          merges = #merges c,
          unkToken = #unkToken c,
          continuingSubwordPrefix = #continuingSubwordPrefix c,
          endOfWordSuffix = #endOfWordSuffix c,
          fuseUnk = #fuseUnk c,
          byteFallback = #byteFallback c,
          dropout = p,
          ignoreMerges = #ignoreMerges c
        },
        tokToId = #tokToId m,
        idToTok = #idToTok m,
        merges = #merges m,
        unkId = #unkId m,
        byteIds = #byteIds m
      }
    end

  fun vocabSize (m : bpe_model) : int = #count (#idToTok m)
  fun tokenToId (m : bpe_model, tok : string) : int option = StringTable.find (#tokToId m, tok)
  fun idToToken (m : bpe_model, id : int) : string option = lookupId (#idToTok m, id)
  fun bpeConfig (m : bpe_model) : bpe_config = #config m

  (* ---- Priority-queue O(n log n) BPE inference ---- *)

  type heap_cand = {
    rank : int,
    pos : int,
    verL : int,
    verR : int
  }

  fun cmpCand (a : heap_cand, b : heap_cand) : order =
    case Int.compare (#rank a, #rank b) of
      EQUAL => Int.compare (#pos a, #pos b)
    | ord => ord

  fun encodeBpeSampleWithOffsets (m : bpe_model, seed : Word64.word) (s : string) : token_span list =
    let
      val n = String.size s
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes (#limits m), n)
    in
      if n = 0 then []
      else
        let
          val cfg = #config m
          val tokToId = #tokToId m
          val idToTok = #idToTok m
          val merges = #merges m
          val unkId = #unkId m
          val pfxOpt = #continuingSubwordPrefix cfg
          val sfxOpt = #endOfWordSuffix cfg
          val fuseUnk = #fuseUnk cfg
        in
          if #ignoreMerges cfg then
            case StringTable.find (tokToId, s) of
              SOME id => [{id = id, token = s, startByte = 0, endByte = n}]
            | NONE => encodeBpeUncached (m, seed, s, n)
          else
            encodeBpeUncached (m, seed, s, n)
        end
    end

  and encodeBpeUncached (m : bpe_model, seed : Word64.word, s : string, n : int) : token_span list =
    let
      val cfg = #config m
      val tokToId = #tokToId m
      val idToTok = #idToTok m
      val merges = #merges m
      val unkId = #unkId m
      val pfxOpt = #continuingSubwordPrefix cfg
      val sfxOpt = #endOfWordSuffix cfg
      val fuseUnk = #fuseUnk cfg

      (* Split s into UTF-8 scalars with byte spans *)
      fun collectScalars (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val (_, w) = Utf8.next (s, i)
          in
            collectScalars (i + w, (i, i + w) :: acc)
          end
      val scalars = collectScalars (0, [])

      fun pushInitialSym (id, sb, eb, acc) =
        if fuseUnk andalso (case unkId of SOME u => id = u | NONE => false) then
          case acc of
            (prevId, prevSb, _) :: rest =>
              if prevId = id then (prevId, prevSb, eb) :: rest
              else (id, sb, eb) :: acc
          | [] => (id, sb, eb) :: acc
        else
          (id, sb, eb) :: acc

      fun pushBytes (raw, sb, eb, byteVec, idx, rawLen, acc) =
        if idx >= rawLen then acc
        else
          let
            val b = Char.ord (String.sub (raw, idx))
            val bid = Vector.sub (byteVec, b)
          in
            pushBytes (raw, sb, eb, byteVec, idx + 1, rawLen, (bid, sb, eb) :: acc)
          end

      fun buildInit ([], _, acc) = List.rev acc
        | buildInit ((sb, eb) :: rest, isFirst, acc) =
            let
              val isLast = List.null rest
              val raw = String.substring (s, sb, eb - sb)
              val symStr0 =
                if not isFirst then
                  case pfxOpt of SOME p => p ^ raw | NONE => raw
                else raw
              val symStr =
                if isLast then
                  case sfxOpt of SOME sx => symStr0 ^ sx | NONE => symStr0
                else symStr0
              val acc' =
                case StringTable.find (tokToId, symStr) of
                  SOME id => pushInitialSym (id, sb, eb, acc)
                | NONE =>
                    (case #byteIds m of
                       SOME bVec =>
                         pushBytes (raw, sb, eb, bVec, 0, String.size raw, acc)
                     | NONE =>
                         (case unkId of
                            SOME uid => pushInitialSym (uid, sb, eb, acc)
                          | NONE =>
                              NlpError.fail (
                                NlpError.Vocab,
                                "unknown BPE symbol '" ^ symStr ^ "' and no unkToken configured"
                              )))
            in
              buildInit (rest, false, acc')
            end

      val initSyms = buildInit (scalars, true, [])
      val numSyms = List.length initSyms
    in
      if numSyms = 0 then []
      else if numSyms = 1 then
        let
          val (id, sb, eb) = hd initSyms
          val tok =
            case lookupId (idToTok, id) of
              SOME t => t
            | NONE => NlpError.fail (NlpError.Vocab, "missing token id " ^ Int.toString id)
        in
          [{id = id, token = tok, startByte = sb, endByte = eb}]
        end
      else
        let
          val symArr = Array.array (numSyms, ~1)
          val prevArr = Array.array (numSyms, ~1)
          val nextArr = Array.array (numSyms, ~1)
          val sbArr = Array.array (numSyms, 0)
          val ebArr = Array.array (numSyms, 0)
          val aliveArr = Array.array (numSyms, true)
          val verArr = Array.array (numSyms, 0)

          fun fill ([], _) = ()
            | fill ((id, sb, eb) :: rest, i) =
                (Array.update (symArr, i, id);
                 Array.update (prevArr, i, i - 1);
                 Array.update (nextArr, i, if i + 1 < numSyms then i + 1 else ~1);
                 Array.update (sbArr, i, sb);
                 Array.update (ebArr, i, eb);
                 fill (rest, i + 1))
          val () = fill (initSyms, 0)

          val pq = PriorityQueue.new cmpCand

          fun pushPair i =
            if i < 0 then ()
            else
              let
                val j = Array.sub (nextArr, i)
              in
                if j < 0 then ()
                else
                  case PairTable.find (merges, (Array.sub (symArr, i), Array.sub (symArr, j))) of
                    SOME (rank, _) =>
                      PriorityQueue.push (pq, {
                        rank = rank,
                        pos = i,
                        verL = Array.sub (verArr, i),
                        verR = Array.sub (verArr, j)
                      })
                  | NONE => ()
              end

          fun initPairs i =
            if i >= numSyms - 1 then ()
            else (pushPair i; initPairs (i + 1))
          val () = initPairs 0

          val dropoutOpt = #dropout cfg

          fun isFresh (c : heap_cand) =
            let
              val i = #pos c
            in
              Array.sub (aliveArr, i)
              andalso Array.sub (verArr, i) = #verL c
              andalso let val j = Array.sub (nextArr, i) in
                        j >= 0
                        andalso Array.sub (aliveArr, j)
                        andalso Array.sub (verArr, j) = #verR c
                      end
            end

          fun doMerge (i : int, rng : Random.gen, skipped : heap_cand list) =
            let
              val j = Array.sub (nextArr, i)
              val a = Array.sub (symArr, i)
              val b = Array.sub (symArr, j)
            in
              case PairTable.find (merges, (a, b)) of
                NONE => loopMerge (rng, skipped)
              | SOME (_, mergedId) =>
                  let
                    val k = Array.sub (nextArr, j)
                    val p = Array.sub (prevArr, i)
                  in
                    Array.update (symArr, i, mergedId);
                    Array.update (ebArr, i, Array.sub (ebArr, j));
                    Array.update (verArr, i, Array.sub (verArr, i) + 1);
                    Array.update (aliveArr, j, false);
                    Array.update (verArr, j, Array.sub (verArr, j) + 1);
                    Array.update (nextArr, i, k);
                    if k >= 0 then Array.update (prevArr, k, i) else ();
                    List.app (fn sc =>
                      if isFresh sc then PriorityQueue.push (pq, sc) else ()) skipped;
                    pushPair p;
                    pushPair i;
                    loopMerge (rng, [])
                  end
            end

          and loopMerge (rng : Random.gen, skipped : heap_cand list) =
            case PriorityQueue.pop pq of
              NONE => ()
            | SOME c =>
                if not (isFresh c) then
                  loopMerge (rng, skipped)
                else
                  case dropoutOpt of
                    NONE => doMerge (#pos c, rng, skipped)
                  | SOME p =>
                      let
                        val (u, rng') = Random.real rng
                      in
                        if u < p then
                          loopMerge (rng', c :: skipped)
                        else
                          doMerge (#pos c, rng', skipped)
                      end

          val () = loopMerge (Random.fromSeed seed, [])

          fun collect (i, acc) =
            if i < 0 then List.rev acc
            else
              let
                val id = Array.sub (symArr, i)
                val tok =
                  case lookupId (idToTok, id) of
                    SOME t => t
                  | NONE => NlpError.fail (NlpError.Vocab, "missing token id " ^ Int.toString id)
                val item : token_span = {
                  id = id,
                  token = tok,
                  startByte = Array.sub (sbArr, i),
                  endByte = Array.sub (ebArr, i)
                }
              in
                collect (Array.sub (nextArr, i), item :: acc)
              end
        in
          collect (0, [])
        end
    end

  fun encodeBpeWithOffsets m s = encodeBpeSampleWithOffsets (m, 0w0) s
  fun encodeBpeSample (m, seed) s = List.map #id (encodeBpeSampleWithOffsets (m, seed) s)
  fun encodeBpe m s = List.map #id (encodeBpeSampleWithOffsets (m, 0w0) s)

  fun decodeBpe (m : bpe_model) (ids : int list) : string =
    let
      val buf = CharBuf.new 64
      val idToTok = #idToTok m
      fun go [] = CharBuf.toString buf
        | go (id :: rest) =
            (case lookupId (idToTok, id) of
               SOME tok => CharBuf.pushString (buf, tok)
             | NONE => NlpError.fail (NlpError.Vocab, "unknown token id " ^ Int.toString id);
             go rest)
    in
      go ids
    end

  (* ---- WordPiece construction, BERT loader & inference ---- *)

  fun newWordPiece (limits : NlpLimits.t) (cfg : wordpiece_config) : wordpiece_model =
    let
      val () = NlpLimits.validate limits
      val () =
        if #maxInputCharsPerWord cfg <= 0 then
          NlpError.fail (NlpError.Format, "maxInputCharsPerWord must be positive")
        else ()
      val (tokToId, idToTok) = buildVocabTables limits (#vocab cfg)
      val unkId =
        case StringTable.find (tokToId, #unkToken cfg) of
          SOME id => id
        | NONE =>
            NlpError.fail (
              NlpError.Vocab,
              "unkToken '" ^ #unkToken cfg ^ "' not found in WordPiece vocab"
            )
    in
      {
        limits = limits,
        config = cfg,
        tokToId = tokToId,
        idToTok = idToTok,
        unkId = unkId
      }
    end

  fun fromBertVocabString (limits : NlpLimits.t) (vocabTxt : string) : wordpiece_model =
    let
      val () = NlpLimits.validate limits
      val () = NlpLimits.checkCap ("bertVocab", #maxInputBytes limits, String.size vocabTxt)
      val n = String.size vocabTxt
      fun trimCR line =
        let val m = String.size line
        in if m > 0 andalso String.sub (line, m - 1) = #"\r" then
             String.substring (line, 0, m - 1)
           else line
        end
      fun readLines (i, start, idx, acc) =
        if i >= n then
          let
            val last = trimCR (String.substring (vocabTxt, start, n - start))
          in
            if last = "" then List.rev acc
            else
              let
                val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, idx + 1)
              in
                List.rev ((last, idx) :: acc)
              end
          end
        else if String.sub (vocabTxt, i) = #"\n" then
          let
            val line = trimCR (String.substring (vocabTxt, start, i - start))
            val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, idx + 1)
          in
            readLines (i + 1, i + 1, idx + 1, (line, idx) :: acc)
          end
        else
          readLines (i + 1, start, idx, acc)
      val vocab = if n = 0 then [] else readLines (0, 0, 0, [])
    in
      newWordPiece limits {
        vocab = vocab,
        unkToken = "[UNK]",
        continuingSubwordPrefix = "##",
        maxInputCharsPerWord = 100
      }
    end

  fun wordPieceVocabSize (m : wordpiece_model) : int = #count (#idToTok m)
  fun wordPieceTokenToId (m : wordpiece_model, tok : string) : int option = StringTable.find (#tokToId m, tok)
  fun wordPieceIdToToken (m : wordpiece_model, id : int) : string option = lookupId (#idToTok m, id)
  fun wordPieceConfig (m : wordpiece_model) : wordpiece_config = #config m

  fun encodeWordPieceWithOffsets (m : wordpiece_model) (word : string) : token_span list =
    let
      val n = String.size word
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes (#limits m), n)
    in
      if n = 0 then []
      else
        let
          val cfg = #config m
          val tokToId = #tokToId m
          val unkTok = #unkToken cfg
          val unkId = #unkId m
          val pfx = #continuingSubwordPrefix cfg
          val maxChars = #maxInputCharsPerWord cfg

          (* Collect scalar boundary byte offsets [0, b1, b2, ..., n] *)
          fun scanBounds (i, count, acc) =
            if i >= n then (count, Vector.fromList (List.rev (n :: acc)))
            else
              let
                val (_, w) = Utf8.next (word, i)
              in
                scanBounds (i + w, count + 1, i :: acc)
              end
          val (charCount, bounds) = scanBounds (0, 0, [])
        in
          if charCount > maxChars then
            [{id = unkId, token = unkTok, startByte = 0, endByte = n}]
          else
            let
              fun greedy (startIdx : int, acc : token_span list) : token_span list =
                if startIdx >= charCount then List.rev acc
                else
                  let
                    val startByte = Vector.sub (bounds, startIdx)
                    fun tryEnd endIdx =
                      if endIdx <= startIdx then NONE
                      else
                        let
                          val endByte = Vector.sub (bounds, endIdx)
                          val raw = String.substring (word, startByte, endByte - startByte)
                          val cand = if startIdx > 0 then pfx ^ raw else raw
                        in
                          case StringTable.find (tokToId, cand) of
                            SOME id =>
                              SOME ({id = id, token = cand, startByte = startByte, endByte = endByte}, endIdx)
                          | NONE => tryEnd (endIdx - 1)
                        end
                  in
                    case tryEnd charCount of
                      SOME (item, nextIdx) => greedy (nextIdx, item :: acc)
                    | NONE => [{id = unkId, token = unkTok, startByte = 0, endByte = n}]
                  end
            in
              greedy (0, [])
            end
        end
    end

  fun encodeWordPiece m word = List.map #id (encodeWordPieceWithOffsets m word)

  fun decodeWordPiece (m : wordpiece_model) (ids : int list) : string =
    let
      val cfg = #config m
      val pfx = #continuingSubwordPrefix cfg
      val pfxLen = String.size pfx
      val idToTok = #idToTok m
      val buf = CharBuf.new 64
      fun go ([], _) = CharBuf.toString buf
        | go (id :: rest, first) =
            let
              val tok =
                case lookupId (idToTok, id) of
                  SOME t => t
                | NONE => NlpError.fail (NlpError.Vocab, "unknown WordPiece id " ^ Int.toString id)
            in
              if pfxLen > 0 andalso String.isPrefix pfx tok then
                CharBuf.pushString (buf, String.extract (tok, pfxLen, NONE))
              else
                (if not first then CharBuf.pushChar (buf, #" ") else ();
                 CharBuf.pushString (buf, tok));
              go (rest, false)
            end
    in
      go (ids, true)
    end

  (* ---- Pure-SML BPE & WordPiece corpus trainers ---- *)

  fun splitWordsWhitespace (s : string) : string list =
    let
      val n = String.size s
      fun isWs cp = CodePoint.isWhiteSpace cp
      fun go (i, startOpt, acc) =
        if i >= n then
          case startOpt of
            NONE => List.rev acc
          | SOME st => List.rev (String.substring (s, st, n - st) :: acc)
        else
          let
            val (cp, w) = Utf8.next (s, i)
          in
            if isWs cp then
              case startOpt of
                NONE => go (i + w, NONE, acc)
              | SOME st => go (i + w, NONE, String.substring (s, st, i - st) :: acc)
            else
              case startOpt of
                NONE => go (i + w, SOME i, acc)
              | SOME st => go (i + w, SOME st, acc)
          end
    in
      go (0, NONE, [])
    end

  (* Byte-level pre-tokenization preserving leading spaces like GPT-2 *)
  fun splitWordsByteLevel (s : string) : string list =
    let
      val n = String.size s
      fun isWs cp = CodePoint.isWhiteSpace cp
      fun go (i, start, inWs, acc) =
        if i >= n then
          if i > start then List.rev (String.substring (s, start, i - start) :: acc)
          else List.rev acc
        else
          let
            val (cp, w) = Utf8.next (s, i)
            val ws = isWs cp
          in
            if ws andalso not inWs then
              let
                val acc' =
                  if i > start then String.substring (s, start, i - start) :: acc
                  else acc
              in
                go (i + w, i, true, acc')
              end
            else
              go (i + w, start, ws, acc)
          end
    in
      go (0, 0, true, [])
    end

  fun countCorpusWords (limits : NlpLimits.t, byteLevel : bool, corpus : string list)
      : (string * int) list =
    let
      val tbl = StringTable.new 256
      val wordsDyn = DynArray.new (128, "")
      fun addWord w =
        if w = "" then ()
        else
          let
            val w' = if byteLevel then byteLevelEncode w else w
          in
            case StringTable.find (tbl, w') of
              SOME c => StringTable.insert (tbl, w', c + 1)
            | NONE => (StringTable.insert (tbl, w', 1); DynArray.push (wordsDyn, w'))
          end
      fun loopDocs ([], totalBytes) = totalBytes
        | loopDocs (doc :: rest, totalBytes) =
            let
              val totalBytes' = totalBytes + String.size doc
              val () = NlpLimits.checkCap ("corpusBytes", #maxInputBytes limits, totalBytes')
              val ws = if byteLevel then splitWordsByteLevel doc else splitWordsWhitespace doc
            in
              List.app addWord ws;
              loopDocs (rest, totalBytes')
            end
      val _ = loopDocs (corpus, 0)
      val keys = ListSort.sort String.compare (DynArray.toList wordsDyn)
    in
      List.map (fn w => (w, StringTable.lookup (tbl, w))) keys
    end

  fun splitScalarTokens (word : string, pfxOpt : string option, sfxOpt : string option) : string list =
    let
      val n = String.size word
      fun collect (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val (_, w) = Utf8.next (word, i)
          in
            collect (i + w, String.substring (word, i, w) :: acc)
          end
      val raw = collect (0, [])
      fun decorate ([], _, acc) = List.rev acc
        | decorate (ch :: rest, isFirst, acc) =
            let
              val isLast = List.null rest
              val s0 =
                if not isFirst then
                  case pfxOpt of SOME p => p ^ ch | NONE => ch
                else ch
              val s1 =
                if isLast then
                  case sfxOpt of SOME sx => s0 ^ sx | NONE => s0
                else s0
            in
              decorate (rest, false, s1 :: acc)
            end
    in
      decorate (raw, true, [])
    end

  fun trainBpe (limits : NlpLimits.t)
      (opts : {
        vocabSize : int,
        minFrequency : int,
        specialTokens : string list,
        continuingSubwordPrefix : string option,
        endOfWordSuffix : string option,
        byteLevel : bool,
        unkToken : string option
      }) (corpus : string list) : bpe_model =
    let
      val () = NlpLimits.validate limits
      val targetVocab = #vocabSize opts
      val minFreq = #minFrequency opts
      val () =
        if targetVocab <= 0 orelse minFreq <= 0 then
          NlpError.fail (NlpError.Format, "vocabSize and minFrequency must be positive")
        else ()
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, targetVocab)

      val wordFreqs = countCorpusWords (limits, #byteLevel opts, corpus)
      val pfxOpt = #continuingSubwordPrefix opts
      val sfxOpt = #endOfWordSuffix opts

      (* Collect special tokens + unkToken + initial character tokens *)
      val vocabDyn = DynArray.new (if targetVocab < 256 then targetVocab else 256, "")
      val tokToId = StringTable.new 256
      fun addTok t =
        if StringTable.member (tokToId, t) then ()
        else if DynArray.length vocabDyn < targetVocab then
          let val id = DynArray.length vocabDyn
          in StringTable.insert (tokToId, t, id); DynArray.push (vocabDyn, t) end
        else ()

      val () =
        case #unkToken opts of
          SOME u => addTok u
        | NONE => ()
      val () = List.app addTok (#specialTokens opts)

      val charSet = StringTable.new 128
      val charDyn = DynArray.new (128, "")
      val wordSymsList =
        List.map (fn (w, freq) =>
          let
            val syms = splitScalarTokens (w, pfxOpt, sfxOpt)
            val () = List.app (fn s =>
              if StringTable.member (charSet, s) then ()
              else (StringTable.insert (charSet, s, ()); DynArray.push (charDyn, s))) syms
          in
            (syms, freq)
          end) wordFreqs
      val sortedChars = ListSort.sort String.compare (DynArray.toList charDyn)
      val () = List.app addTok sortedChars

      val numWords = List.length wordSymsList
      val wordSeqs = Array.array (numWords, [])
      val wordFreqArr = Array.array (numWords, 0)
      fun initWords ([], _) = ()
        | initWords ((syms, freq) :: rest, wi) =
            let
              val ids = List.mapPartial (fn s => StringTable.find (tokToId, s)) syms
            in
              Array.update (wordSeqs, wi, ids);
              Array.update (wordFreqArr, wi, freq);
              initWords (rest, wi + 1)
            end
      val () = initWords (wordSymsList, 0)

      val pairCounts = PairTable.new 1024
      val pairOccs : IntSet.set PairTable.table = PairTable.new 1024

      fun addPairCount (pair : int * int, delta : int, wi : int) =
        let
          val prev = Option.getOpt (PairTable.find (pairCounts, pair), 0)
          val next = prev + delta
        in
          if next <= 0 then PairTable.insert (pairCounts, pair, 0)
          else PairTable.insert (pairCounts, pair, next);
          if delta > 0 then
            let
              val s0 = Option.getOpt (PairTable.find (pairOccs, pair), IntSet.empty)
            in
              PairTable.insert (pairOccs, pair, IntSet.add (s0, wi))
            end
          else ()
        end

      fun countWordPairs wi =
        let
          val freq = Array.sub (wordFreqArr, wi)
          fun walk (a :: (rest as b :: _)) =
                (addPairCount ((a, b), freq, wi); walk rest)
            | walk _ = ()
        in
          walk (Array.sub (wordSeqs, wi))
        end
      val () =
        let fun loop i = if i >= numWords then () else (countWordPairs i; loop (i + 1))
        in loop 0 end

      (* Priority queue of (count, pair) ordered by count descending, then pair ascending *)
      type pq_item = int * (int * int)
      fun cmpTrain ((c1, (a1, b1)) : pq_item, (c2, (a2, b2)) : pq_item) : order =
        case Int.compare (c2, c1) of
          EQUAL =>
            (case Int.compare (a1, a2) of
               EQUAL => Int.compare (b1, b2)
             | ord => ord)
        | ord => ord
      val pq = PriorityQueue.new cmpTrain

      (* Seed priority queue deterministically over initial word pairs *)
      val seededPairs = PairTable.new 1024
      fun seedWord wi =
        let
          fun walk (a :: (rest as b :: _)) =
                let val p = (a, b)
                in
                  if PairTable.member (seededPairs, p) then ()
                  else
                    let val cnt = Option.getOpt (PairTable.find (pairCounts, p), 0)
                    in
                      PairTable.insert (seededPairs, p, ());
                      if cnt >= minFreq then PriorityQueue.push (pq, (cnt, p)) else ()
                    end;
                  walk rest
                end
            | walk _ = ()
        in
          walk (Array.sub (wordSeqs, wi))
        end
      val () =
        let fun loop i = if i >= numWords then () else (seedWord i; loop (i + 1))
        in loop 0 end

      val mergesDyn = DynArray.new (256, ("", ""))

      fun combinePairToks (a : string, b : string) : string =
        case pfxOpt of
          NONE => a ^ b
        | SOME pfx =>
            if String.isPrefix pfx b then
              a ^ String.extract (b, String.size pfx, NONE)
            else
              a ^ b

      fun replaceInWord (wi : int, idA : int, idB : int, newId : int, dirty : (int * int) list ref) =
        let
          val freq = Array.sub (wordFreqArr, wi)
          val seq = Array.sub (wordSeqs, wi)
          fun touch p = dirty := (p :: !dirty)
          fun walk ([], acc) = List.rev acc
            | walk ([x], acc) = List.rev (x :: acc)
            | walk (x :: y :: rest, acc) =
                if x = idA andalso y = idB then
                  let
                    val _ =
                      case acc of
                        prev :: _ =>
                          (addPairCount ((prev, idA), ~freq, wi);
                           addPairCount ((prev, newId), freq, wi);
                           touch (prev, idA);
                           touch (prev, newId))
                      | [] => ()
                    val _ =
                      (addPairCount ((idA, idB), ~freq, wi);
                       touch (idA, idB))
                    val _ =
                      case rest of
                        nxt :: _ =>
                          (addPairCount ((idB, nxt), ~freq, wi);
                           addPairCount ((newId, nxt), freq, wi);
                           touch (idB, nxt);
                           touch (newId, nxt))
                      | [] => ()
                  in
                    walk (rest, newId :: acc)
                  end
                else
                  walk (y :: rest, x :: acc)
          val seq' = walk (seq, [])
        in
          Array.update (wordSeqs, wi, seq')
        end

      fun trainLoop () =
        if DynArray.length vocabDyn >= targetVocab then ()
        else
          case PriorityQueue.pop pq of
            NONE => ()
          | SOME (cnt, p as (idA, idB)) =>
              let
                val cur = Option.getOpt (PairTable.find (pairCounts, p), 0)
              in
                if cur <> cnt then
                  (if cur >= minFreq then PriorityQueue.push (pq, (cur, p)) else ();
                   trainLoop ())
                else if cur < minFreq then
                  ()
                else
                  let
                    val tokA = DynArray.sub (vocabDyn, idA)
                    val tokB = DynArray.sub (vocabDyn, idB)
                    val newTok = combinePairToks (tokA, tokB)
                    val newId =
                      case StringTable.find (tokToId, newTok) of
                        SOME existing => existing
                      | NONE =>
                          let val nid = DynArray.length vocabDyn
                          in
                            StringTable.insert (tokToId, newTok, nid);
                            DynArray.push (vocabDyn, newTok);
                            nid
                          end
                    val () = NlpLimits.checkCap ("merges", #maxMerges limits, DynArray.length mergesDyn + 1)
                    val () = DynArray.push (mergesDyn, (tokA, tokB))
                    val occSet = Option.getOpt (PairTable.find (pairOccs, p), IntSet.empty)
                    val dirty = ref []
                    val () = IntSet.app (fn wi => replaceInWord (wi, idA, idB, newId, dirty)) occSet
                    val pushed = PairTable.new 16
                    val () = List.app (fn dp =>
                      if PairTable.member (pushed, dp) then ()
                      else
                        let val dcnt = Option.getOpt (PairTable.find (pairCounts, dp), 0)
                        in
                          PairTable.insert (pushed, dp, ());
                          if dcnt >= minFreq then PriorityQueue.push (pq, (dcnt, dp)) else ()
                        end) (!dirty)
                  in
                    trainLoop ()
                  end
              end

      val () = trainLoop ()
      val vocabList = DynArray.foldli (fn (i, t, acc) => (t, i) :: acc) [] vocabDyn
      val mergesList = DynArray.toList mergesDyn
    in
      newBpe limits {
        vocab = List.rev vocabList,
        merges = mergesList,
        unkToken = #unkToken opts,
        continuingSubwordPrefix = pfxOpt,
        endOfWordSuffix = sfxOpt,
        fuseUnk = false,
        byteFallback = false,
        dropout = NONE,
        ignoreMerges = false
      }
    end

  fun trainWordPiece (limits : NlpLimits.t)
      (opts : {
        vocabSize : int,
        minFrequency : int,
        specialTokens : string list,
        continuingSubwordPrefix : string,
        unkToken : string,
        maxInputCharsPerWord : int
      }) (corpus : string list) : wordpiece_model =
    let
      val () = NlpLimits.validate limits
      val targetVocab = #vocabSize opts
      val minFreq = #minFrequency opts
      val pfx = #continuingSubwordPrefix opts
      val () =
        if targetVocab <= 0 orelse minFreq <= 0 orelse #maxInputCharsPerWord opts <= 0 then
          NlpError.fail (NlpError.Format, "WordPiece training parameters must be positive")
        else ()
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, targetVocab)

      val wordFreqs = countCorpusWords (limits, false, corpus)

      val vocabDyn = DynArray.new (if targetVocab < 256 then targetVocab else 256, "")
      val tokToId = StringTable.new 256
      fun addTok t =
        if StringTable.member (tokToId, t) then ()
        else if DynArray.length vocabDyn < targetVocab then
          let val id = DynArray.length vocabDyn
          in StringTable.insert (tokToId, t, id); DynArray.push (vocabDyn, t) end
        else ()

      val () = addTok (#unkToken opts)
      val () = List.app addTok (#specialTokens opts)

      val charSet = StringTable.new 128
      val charDyn = DynArray.new (128, "")
      val wordSymsList =
        List.map (fn (w, freq) =>
          let
            val syms = splitScalarTokens (w, SOME pfx, NONE)
            val () = List.app (fn s =>
              if StringTable.member (charSet, s) then ()
              else (StringTable.insert (charSet, s, ()); DynArray.push (charDyn, s))) syms
          in
            (syms, freq)
          end) wordFreqs
      val sortedChars = ListSort.sort String.compare (DynArray.toList charDyn)
      val () = List.app addTok sortedChars

      val numWords = List.length wordSymsList
      val wordSeqs = Array.array (numWords, [])
      val wordFreqArr = Array.array (numWords, 0)
      val symFreqs = IntTable.new 256

      fun addSymFreq (id, delta) =
        let val cur = Option.getOpt (IntTable.find (symFreqs, id), 0)
        in IntTable.insert (symFreqs, id, if cur + delta < 0 then 0 else cur + delta) end

      fun initWords ([], _) = ()
        | initWords ((syms, freq) :: rest, wi) =
            let
              val ids = List.mapPartial (fn s => StringTable.find (tokToId, s)) syms
            in
              Array.update (wordSeqs, wi, ids);
              Array.update (wordFreqArr, wi, freq);
              List.app (fn id => addSymFreq (id, freq)) ids;
              initWords (rest, wi + 1)
            end
      val () = initWords (wordSymsList, 0)

      val pairCounts = PairTable.new 1024
      val pairOccs : IntSet.set PairTable.table = PairTable.new 1024
      val activePairs = DynArray.new (256, (0, 0))
      val activeKnown = PairTable.new 1024

      fun addPairCount (pair : int * int, delta : int, wi : int) =
        let
          val prev = Option.getOpt (PairTable.find (pairCounts, pair), 0)
          val next = prev + delta
        in
          if next <= 0 then PairTable.insert (pairCounts, pair, 0)
          else PairTable.insert (pairCounts, pair, next);
          if delta > 0 then
            let
              val s0 = Option.getOpt (PairTable.find (pairOccs, pair), IntSet.empty)
            in
              PairTable.insert (pairOccs, pair, IntSet.add (s0, wi));
              if not (PairTable.member (activeKnown, pair)) then
                (PairTable.insert (activeKnown, pair, ()); DynArray.push (activePairs, pair))
              else ()
            end
          else ()
        end

      val () =
        let
          fun countWord wi =
            let
              val freq = Array.sub (wordFreqArr, wi)
              fun walk (a :: (rest as b :: _)) =
                    (addPairCount ((a, b), freq, wi); walk rest)
                | walk _ = ()
            in
              walk (Array.sub (wordSeqs, wi))
            end
          fun loop i = if i >= numWords then () else (countWord i; loop (i + 1))
        in
          loop 0
        end

      fun pairScore (a : int, b : int) : real =
        let
          val pc = Option.getOpt (PairTable.find (pairCounts, (a, b)), 0)
        in
          if pc < minFreq then ~1.0
          else
            let
              val fa = Real.fromInt (Option.getOpt (IntTable.find (symFreqs, a), 0))
              val fb = Real.fromInt (Option.getOpt (IntTable.find (symFreqs, b), 0))
            in
              if fa <= 0.0 orelse fb <= 0.0 then ~1.0
              else Real.fromInt pc / (fa * fb)
            end
        end

      type wp_cand = real * (int * int)
      fun cmpWp ((s1, (a1, b1)) : wp_cand, (s2, (a2, b2)) : wp_cand) : order =
        case Real.compare (s2, s1) of
          EQUAL =>
            (case Int.compare (a1, a2) of
               EQUAL => Int.compare (b1, b2)
             | ord => ord)
        | ord => ord
      val pq = PriorityQueue.new cmpWp

      val () = DynArray.app (fn p =>
        let val sc = pairScore p
        in if sc > 0.0 then PriorityQueue.push (pq, (sc, p)) else () end) activePairs

      fun combinePairToks (a : string, b : string) : string =
        if String.isPrefix pfx b then
          a ^ String.extract (b, String.size pfx, NONE)
        else
          a ^ b

      fun replaceInWord (wi : int, idA : int, idB : int, newId : int, dirty : (int * int) list ref) =
        let
          val freq = Array.sub (wordFreqArr, wi)
          val seq = Array.sub (wordSeqs, wi)
          fun touch p = dirty := (p :: !dirty)
          fun walk ([], acc) = List.rev acc
            | walk ([x], acc) = List.rev (x :: acc)
            | walk (x :: y :: rest, acc) =
                if x = idA andalso y = idB then
                  let
                    val () = addSymFreq (idA, ~freq)
                    val () = addSymFreq (idB, ~freq)
                    val () = addSymFreq (newId, freq)
                    val _ =
                      case acc of
                        prev :: _ =>
                          (addPairCount ((prev, idA), ~freq, wi);
                           addPairCount ((prev, newId), freq, wi);
                           touch (prev, idA);
                           touch (prev, newId))
                      | [] => ()
                    val _ =
                      (addPairCount ((idA, idB), ~freq, wi);
                       touch (idA, idB))
                    val _ =
                      case rest of
                        nxt :: _ =>
                          (addPairCount ((idB, nxt), ~freq, wi);
                           addPairCount ((newId, nxt), freq, wi);
                           touch (idB, nxt);
                           touch (newId, nxt))
                      | [] => ()
                  in
                    walk (rest, newId :: acc)
                  end
                else
                  walk (y :: rest, x :: acc)
          val seq' = walk (seq, [])
        in
          Array.update (wordSeqs, wi, seq')
        end

      fun trainLoop () =
        if DynArray.length vocabDyn >= targetVocab then ()
        else
          case PriorityQueue.pop pq of
            NONE => ()
          | SOME (sc, p as (idA, idB)) =>
              let
                val cur = pairScore p
              in
                if Real.abs (cur - sc) > 1e~12 then
                  (if cur > 0.0 then PriorityQueue.push (pq, (cur, p)) else ();
                   trainLoop ())
                else if cur <= 0.0 then
                  ()
                else
                  let
                    val tokA = DynArray.sub (vocabDyn, idA)
                    val tokB = DynArray.sub (vocabDyn, idB)
                    val newTok = combinePairToks (tokA, tokB)
                    val newId =
                      case StringTable.find (tokToId, newTok) of
                        SOME existing => existing
                      | NONE =>
                          let val nid = DynArray.length vocabDyn
                          in
                            StringTable.insert (tokToId, newTok, nid);
                            DynArray.push (vocabDyn, newTok);
                            nid
                          end
                    val occSet = Option.getOpt (PairTable.find (pairOccs, p), IntSet.empty)
                    val dirty = ref []
                    val () = IntSet.app (fn wi => replaceInWord (wi, idA, idB, newId, dirty)) occSet
                    val pushed = PairTable.new 16
                    val () = List.app (fn dp =>
                      if PairTable.member (pushed, dp) then ()
                      else
                        let val dsc = pairScore dp
                        in
                          PairTable.insert (pushed, dp, ());
                          if dsc > 0.0 then PriorityQueue.push (pq, (dsc, dp)) else ()
                        end) (!dirty)
                    (* Also refresh active pairs containing idA or idB since their symFreq decreased *)
                    val () = DynArray.app (fn ap as (x, y) =>
                      if (x = idA orelse y = idA orelse x = idB orelse y = idB)
                         andalso not (PairTable.member (pushed, ap))
                      then
                        let val asc = pairScore ap
                        in
                          PairTable.insert (pushed, ap, ());
                          if asc > 0.0 then PriorityQueue.push (pq, (asc, ap)) else ()
                        end
                      else ()) activePairs
                  in
                    trainLoop ()
                  end
              end

      val () = trainLoop ()
      val vocabList = DynArray.foldli (fn (i, t, acc) => (t, i) :: acc) [] vocabDyn
    in
      newWordPiece limits {
        vocab = List.rev vocabList,
        unkToken = #unkToken opts,
        continuingSubwordPrefix = pfx,
        maxInputCharsPerWord = #maxInputCharsPerWord opts
      }
    end
end

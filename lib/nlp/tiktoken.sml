(* OpenAI `.tiktoken` Base64 rank-file codec, preset regex splitters, and
   O(n log n) priority-queue byte-level BPE tokenizer (docs/plans/lib/nlp.md, M6).

   Implements: TIKTOKEN *)
structure Tiktoken :> TIKTOKEN =
struct
  datatype preset =
      R50kBase
    | P50kBase
    | P50kEdit
    | Cl100kBase
    | O200kBase
    | Llama3
    | Qwen2

  type t = {
    limits : NlpLimits.t,
    regex : Regex.regex,
    pieceToRank : int StringTable.table,
    rankToBytes : Word8Vector.vector IntTable.table,
    denseBytes : Word8Vector.vector option vector option,
    rankList : (int * Word8Vector.vector) list,
    specialAc : NlpTrie.AhoCorasick.t option,
    specialIdVec : int vector,
    specialBytes : Word8Vector.vector IntTable.table,
    totalVocab : int
  }

  fun presetPattern (p : preset) : string =
    case p of
      R50kBase =>
        "'(?:[sdmt]|ll|ve|re)| ?\\p{L}+| ?\\p{N}+| ?[^\\s\\p{L}\\p{N}]+|\\s+(?!\\S)|\\s+"
    | P50kBase =>
        "'(?:[sdmt]|ll|ve|re)| ?\\p{L}+| ?\\p{N}+| ?[^\\s\\p{L}\\p{N}]+|\\s+(?!\\S)|\\s+"
    | P50kEdit =>
        "'(?:[sdmt]|ll|ve|re)| ?\\p{L}+| ?\\p{N}+| ?[^\\s\\p{L}\\p{N}]+|\\s+(?!\\S)|\\s+"
    | Cl100kBase =>
        "(?i:'s|'t|'re|'ve|'m|'ll|'d)|[^\\r\\n\\p{L}\\p{N}]?\\p{L}+|\\p{N}{1,3}| ?[^\\s\\p{L}\\p{N}]+[\\r\\n]*|\\s*[\\r\\n]+|\\s+(?!\\S)|\\s+"
    | O200kBase =>
        "[^\\r\\n\\p{L}\\p{N}]?[\\p{Lu}\\p{Lt}\\p{Lm}\\p{Lo}\\p{M}]*[\\p{Ll}\\p{Lm}\\p{Lo}\\p{M}]+(?i:'s|'t|'re|'ve|'m|'ll|'d)?|[^\\r\\n\\p{L}\\p{N}]?[\\p{Lu}\\p{Lt}\\p{Lm}\\p{Lo}\\p{M}]+[\\p{Ll}\\p{Lm}\\p{Lo}\\p{M}]*(?i:'s|'t|'re|'ve|'m|'ll|'d)?|\\p{N}{1,3}| ?[^\\s\\p{L}\\p{N}]+[\\r\\n/]*|\\s*[\\r\\n]+|\\s+(?!\\S)|\\s+"
    | Llama3 =>
        "(?i:'s|'t|'re|'ve|'m|'ll|'d)|[^\\r\\n\\p{L}\\p{N}]?\\p{L}+|\\p{N}{1,3}| ?[^\\s\\p{L}\\p{N}]+[\\r\\n]*|\\s*[\\r\\n]+|\\s+(?!\\S)|\\s+"
    | Qwen2 =>
        "(?i:'s|'t|'re|'ve|'m|'ll|'d)|[^\\r\\n\\p{L}\\p{N}]?\\p{L}+|\\p{N}| ?[^\\s\\p{L}\\p{N}]+[\\r\\n]*|\\s*[\\r\\n]+|\\s+(?!\\S)|\\s+"

  fun presetSpecialTokens (p : preset) : (string * int) list =
    case p of
      R50kBase => [("<|endoftext|>", 50256)]
    | P50kBase => [("<|endoftext|>", 50256)]
    | P50kEdit => [
        ("<|endoftext|>", 50256),
        ("<|fim_prefix|>", 50279),
        ("<|fim_middle|>", 50280),
        ("<|fim_suffix|>", 50281)
      ]
    | Cl100kBase => [
        ("<|endoftext|>", 100257),
        ("<|fim_prefix|>", 100258),
        ("<|fim_middle|>", 100259),
        ("<|fim_suffix|>", 100260),
        ("<|endofprompt|>", 100276)
      ]
    | O200kBase => [
        ("<|endoftext|>", 199999),
        ("<|endofprompt|>", 200018)
      ]
    | Llama3 => [
        ("<|begin_of_text|>", 128000),
        ("<|end_of_text|>", 128001),
        ("<|start_header_id|>", 128006),
        ("<|end_header_id|>", 128007),
        ("<|eot_id|>", 128009)
      ]
    | Qwen2 => [
        ("<|endoftext|>", 151643),
        ("<|im_start|>", 151644),
        ("<|im_end|>", 151645)
      ]

  fun parseStrictNonNegInt (s : string) : int option =
    let
      val n = String.size s
      fun allDigits i =
        if i >= n then true
        else
          let val c = Char.ord (String.sub (s, i))
          in c >= 48 andalso c <= 57 andalso allDigits (i + 1) end
    in
      if n = 0 orelse not (allDigits 0) then NONE
      else
        (case Int.fromString s of
           SOME v => if v >= 0 then SOME v else NONE
         | NONE => NONE)
        handle Overflow => NONE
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
          let val last = trimCR (String.substring (s, start, n - start))
          in if last = "" then List.rev acc else List.rev (last :: acc) end
        else if String.sub (s, i) = #"\n" then
          let val line = trimCR (String.substring (s, start, i - start))
          in go (i + 1, i + 1, if line = "" then acc else line :: acc) end
        else
          go (i + 1, start, acc)
    in
      if n = 0 then [] else go (0, 0, [])
    end

  fun parseRankLine (line : string) : Word8Vector.vector * int =
    let
      val n = String.size line
      fun findSp i =
        if i >= n then NONE
        else if String.sub (line, i) = #" " then SOME i
        else findSp (i + 1)
    in
      case findSp 0 of
        NONE => NlpError.fail (NlpError.Format, "malformed tiktoken rank line: '" ^ line ^ "'")
      | SOME sp =>
          let
            val b64 = String.substring (line, 0, sp)
            val rankStr = String.substring (line, sp + 1, n - sp - 1)
          in
            if b64 = "" orelse rankStr = "" then
              NlpError.fail (NlpError.Format, "malformed tiktoken rank line: '" ^ line ^ "'")
            else
              let
                val bytes =
                  case Base64.decodeWith Base64.standardStrict b64 of
                    SOME v => v
                  | NONE => NlpError.fail (NlpError.Format, "invalid Base64 in tiktoken line: '" ^ b64 ^ "'")
                val rank =
                  case parseStrictNonNegInt rankStr of
                    SOME r => r
                  | NONE => NlpError.fail (NlpError.Format, "invalid rank in tiktoken line: '" ^ rankStr ^ "'")
              in
                (bytes, rank)
              end
          end
    end

  fun fromRankString
      {limits : NlpLimits.t, pattern : string, specialTokens : (string * int) list}
      (rankStr : string) : t =
    let
      val () = NlpLimits.validate limits
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes limits, String.size rankStr)
      val regex =
        Regex.compile {dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = SOME 1000000} pattern
          handle Regex.RegexError {message, ...} =>
            NlpError.fail (NlpError.Regex, "invalid tiktoken PcreLite pattern: " ^ message)
      val lines = splitLines rankStr
      val numLines = List.length lines
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, numLines)
      val pieceToRank = StringTable.new (if numLines < 32 then 32 else numLines * 2)
      val rankToBytes = IntTable.new (if numLines < 32 then 32 else numLines * 2)
      val entriesRev = ref []
      val maxRankRef = ref ~1
      val () =
        List.app (fn ln =>
          let
            val (bvec, rank) = parseRankLine ln
            val bstr = Byte.bytesToString bvec
          in
            if StringTable.member (pieceToRank, bstr) then
              NlpError.fail (NlpError.Vocab, "duplicate byte token in tiktoken rank table")
            else if IntTable.member (rankToBytes, rank) then
              NlpError.fail (NlpError.Vocab, "duplicate rank in tiktoken rank table: " ^ Int.toString rank)
            else
              (StringTable.insert (pieceToRank, bstr, rank);
               IntTable.insert (rankToBytes, rank, bvec);
               entriesRev := ((rank, bvec) :: !entriesRev);
               if rank > !maxRankRef then maxRankRef := rank else ())
          end) lines

      val numSpecial = List.length specialTokens
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize limits, numLines + numSpecial)
      val specialSeen = StringTable.new (if numSpecial < 16 then 16 else numSpecial * 2)
      val specialBytes = IntTable.new (if numSpecial < 16 then 16 else numSpecial * 2)
      val specialAcPairs = ref []
      val specialIdDyn = DynArray.new (if numSpecial < 8 then 8 else numSpecial, 0)
      val () =
        List.app (fn (tok, id) =>
          if tok = "" then
            NlpError.fail (NlpError.Vocab, "empty special token in tiktoken")
          else if id < 0 then
            NlpError.fail (NlpError.Vocab, "negative special token id: " ^ Int.toString id)
          else if StringTable.member (specialSeen, tok) then
            NlpError.fail (NlpError.Vocab, "duplicate special token: '" ^ tok ^ "'")
          else if IntTable.member (rankToBytes, id) orelse IntTable.member (specialBytes, id) then
            NlpError.fail (NlpError.Vocab, "special token id collides with existing id: " ^ Int.toString id)
          else
            let
              val patId = DynArray.length specialIdDyn
            in
              StringTable.insert (specialSeen, tok, ());
              IntTable.insert (specialBytes, id, Byte.stringToBytes tok);
              DynArray.push (specialIdDyn, id);
              specialAcPairs := ((tok, patId) :: !specialAcPairs)
            end) specialTokens

      val specialAc =
        if numSpecial = 0 then NONE
        else SOME (NlpTrie.AhoCorasick.buildWithIds (List.rev (!specialAcPairs)))

      val maxRank = !maxRankRef
      val denseBytes =
        if maxRank >= 0 andalso maxRank <= #maxVocabSize limits andalso maxRank < numLines * 2 + 256 then
          let
            val arr = Array.array (maxRank + 1, NONE)
            val () = List.app (fn (r, v) => Array.update (arr, r, SOME v)) (!entriesRev)
          in
            SOME (Array.vector arr)
          end
        else NONE

      val sortedRanks =
        ListSort.sort (fn ((r1, _), (r2, _)) => Int.compare (r1, r2)) (!entriesRev)
    in
      {
        limits = limits,
        regex = regex,
        pieceToRank = pieceToRank,
        rankToBytes = rankToBytes,
        denseBytes = denseBytes,
        rankList = sortedRanks,
        specialAc = specialAc,
        specialIdVec = DynArray.toVector specialIdDyn,
        specialBytes = specialBytes,
        totalVocab = numLines + numSpecial
      }
    end

  fun fromPresetFile {limits : NlpLimits.t, preset : preset, path : string} : t =
    let
      val () = NlpLimits.validate limits
      val txt =
        FileIo.readTextBounded (IntInf.fromInt (#maxInputBytes limits), path)
          handle FileIo.FileTooLarge {limit, ...} =>
            NlpError.fail (
              NlpError.LimitExceeded,
              "tiktoken rank file exceeds maxInputBytes (" ^ IntInf.toString limit ^ ")"
            )
          | IO.Io {name, ...} =>
            NlpError.fail (NlpError.Format, "unable to read tiktoken rank file '" ^ name ^ "'")
    in
      fromRankString {
        limits = limits,
        pattern = presetPattern preset,
        specialTokens = presetSpecialTokens preset
      } txt
    end

  fun toRankString (tk : t) : string =
    let
      val buf = CharBuf.new (Int.max (64, List.length (#rankList tk) * 16))
      val () =
        List.app (fn (rank, bytes) =>
          (CharBuf.pushString (buf, Base64.encode bytes);
           CharBuf.pushChar (buf, #" ");
           CharBuf.pushString (buf, Int.toString rank);
           CharBuf.pushChar (buf, #"\n"))) (#rankList tk)
    in
      CharBuf.toString buf
    end

  fun vocabSize (tk : t) : int = #totalVocab tk

  (* ---- O(n log n) priority-queue byte-level BPE ---- *)

  type bpe_cand = {
    rank : int,
    pos : int,
    verL : int,
    verR : int
  }

  fun cmpCand (a : bpe_cand, b : bpe_cand) : order =
    case Int.compare (#rank a, #rank b) of
      EQUAL => Int.compare (#pos a, #pos b)
    | ord => ord

  fun bytePairEncode (tk : t) (piece : string) (baseOff : int)
      : (int * NlpSpan.byte_span) list =
    let
      val n = String.size piece
      val pieceToRank = #pieceToRank tk
    in
      if n = 0 then []
      else
        case StringTable.find (pieceToRank, piece) of
          SOME r => [(r, {startByte = baseOff, endByte = baseOff + n})]
        | NONE =>
            if n = 1 then
              NlpError.fail (NlpError.Vocab, "byte not in tiktoken vocabulary")
            else
              let
                val sbArr = Array.tabulate (n, fn i => i)
                val ebArr = Array.tabulate (n, fn i => i + 1)
                val prevArr = Array.tabulate (n, fn i => i - 1)
                val nextArr = Array.tabulate (n, fn i => if i + 1 < n then i + 1 else ~1)
                val aliveArr = Array.array (n, true)
                val verArr = Array.array (n, 0)
                val pq = PriorityQueue.new cmpCand

                fun pairRank (i, j) =
                  let
                    val sb = Array.sub (sbArr, i)
                    val eb = Array.sub (ebArr, j)
                  in
                    StringTable.find (pieceToRank, String.substring (piece, sb, eb - sb))
                  end

                fun pushPair i =
                  if i < 0 then ()
                  else
                    let val j = Array.sub (nextArr, i)
                    in
                      if j < 0 then ()
                      else
                        case pairRank (i, j) of
                          SOME r =>
                            PriorityQueue.push (pq, {
                              rank = r,
                              pos = i,
                              verL = Array.sub (verArr, i),
                              verR = Array.sub (verArr, j)
                            })
                        | NONE => ()
                    end

                fun initPairs i =
                  if i >= n - 1 then () else (pushPair i; initPairs (i + 1))
                val () = initPairs 0

                fun isFresh (c : bpe_cand) =
                  let val i = #pos c
                  in
                    Array.sub (aliveArr, i)
                    andalso Array.sub (verArr, i) = #verL c
                    andalso let val j = Array.sub (nextArr, i) in
                              j >= 0 andalso Array.sub (aliveArr, j) andalso Array.sub (verArr, j) = #verR c
                            end
                  end

                fun mergeLoop () =
                  case PriorityQueue.pop pq of
                    NONE => ()
                  | SOME c =>
                      if not (isFresh c) then mergeLoop ()
                      else
                        let
                          val i = #pos c
                          val j = Array.sub (nextArr, i)
                          val k = Array.sub (nextArr, j)
                          val p = Array.sub (prevArr, i)
                        in
                          Array.update (ebArr, i, Array.sub (ebArr, j));
                          Array.update (verArr, i, Array.sub (verArr, i) + 1);
                          Array.update (aliveArr, j, false);
                          Array.update (verArr, j, Array.sub (verArr, j) + 1);
                          Array.update (nextArr, i, k);
                          if k >= 0 then Array.update (prevArr, k, i) else ();
                          pushPair p;
                          pushPair i;
                          mergeLoop ()
                        end
                val () = mergeLoop ()

                fun collect (i, acc) =
                  if i < 0 then List.rev acc
                  else
                    let
                      val sb = Array.sub (sbArr, i)
                      val eb = Array.sub (ebArr, i)
                      val sub = String.substring (piece, sb, eb - sb)
                      val rank =
                        case StringTable.find (pieceToRank, sub) of
                          SOME r => r
                        | NONE => NlpError.fail (NlpError.Vocab, "byte token not in tiktoken vocabulary")
                      val item = (rank, {startByte = baseOff + sb, endByte = baseOff + eb})
                    in
                      collect (Array.sub (nextArr, i), item :: acc)
                    end
              in
                collect (0, [])
              end
    end

  fun encodeOrdinarySlice (tk : t, text : string, segStart : int, segEnd : int, acc : (int * NlpSpan.byte_span) list)
      : (int * NlpSpan.byte_span) list =
    if segEnd <= segStart then acc
    else
      let
        val slice = String.substring (text, segStart, segEnd - segStart)
        val matches =
          Regex.findAll (#regex tk, slice)
            handle Regex.RegexError {message, ...} =>
              NlpError.fail (NlpError.Regex, "tiktoken regex matching failed: " ^ message)
      in
        List.foldl (fn (m, curAcc) =>
          let
            val st = #start (#whole m)
            val len = #length (#whole m)
            val piece = String.substring (slice, st, len)
            val toks = bytePairEncode tk piece (segStart + st)
          in
            List.revAppend (toks, curAcc)
          end) acc matches
      end

  fun encodeWithOffsets (tk : t) (text : string) : (int * NlpSpan.byte_span) vector =
    let
      val n = String.size text
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes (#limits tk), n)
    in
      if n = 0 then Vector.fromList []
      else
        let
          val accRev =
            case #specialAc tk of
              NONE => encodeOrdinarySlice (tk, text, 0, n, [])
            | SOME ac =>
                let
                  val matches = NlpTrie.AhoCorasick.searchLeftmostLongest (ac, text)
                  val spIds = #specialIdVec tk
                  fun walk ([], pos, curAcc) =
                        encodeOrdinarySlice (tk, text, pos, n, curAcc)
                    | walk (m :: rest, pos, curAcc) =
                        let
                          val sb = #startByte m
                          val eb = #endByte m
                          val acc1 = encodeOrdinarySlice (tk, text, pos, sb, curAcc)
                          val sid = Vector.sub (spIds, #patternId m)
                          val acc2 = (sid, {startByte = sb, endByte = eb}) :: acc1
                        in
                          walk (rest, eb, acc2)
                        end
                in
                  walk (matches, 0, [])
                end
          val vec = Vector.fromList (List.rev accRev)
          val () = NlpLimits.checkCap ("tokens", #maxTokens (#limits tk), Vector.length vec)
        in
          vec
        end
    end

  fun encode (tk : t) (text : string) : int vector =
    Vector.map #1 (encodeWithOffsets tk text)

  fun encodeOrdinary (tk : t) (text : string) : int vector =
    let
      val n = String.size text
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes (#limits tk), n)
    in
      if n = 0 then Vector.fromList []
      else
        let
          val accRev = encodeOrdinarySlice (tk, text, 0, n, [])
          val vec = Vector.fromList (List.rev (List.map #1 accRev))
          val () = NlpLimits.checkCap ("tokens", #maxTokens (#limits tk), Vector.length vec)
        in
          vec
        end
    end

  fun lookupBytesForId (tk : t, id : int) : Word8Vector.vector =
    if id < 0 then
      NlpError.fail (NlpError.Vocab, "negative tiktoken id: " ^ Int.toString id)
    else
      let
        val fromDense =
          case #denseBytes tk of
            SOME v =>
              if id < Vector.length v then Vector.sub (v, id) else NONE
          | NONE => IntTable.find (#rankToBytes tk, id)
      in
        case fromDense of
          SOME bv => bv
        | NONE =>
            (case IntTable.find (#specialBytes tk, id) of
               SOME bv => bv
             | NONE => NlpError.fail (NlpError.Vocab, "unknown tiktoken id: " ^ Int.toString id))
      end

  fun decodeBytes (tk : t) (ids : int vector) : Word8Vector.vector =
    let
      val n = Vector.length ids
      val () = NlpLimits.checkCap ("tokens", #maxTokens (#limits tk), n)
      val buf = ByteBuf.new (Int.max (16, n * 4))
      val () =
        Vector.app (fn id => ByteBuf.pushBytes (buf, lookupBytesForId (tk, id))) ids
    in
      ByteBuf.toVector buf
    end

  fun decode (tk : t) (ids : int vector) : string =
    Encoding.decodeBytesWith (Encoding.Utf8, Encoding.Replace, decodeBytes tk ids)
end

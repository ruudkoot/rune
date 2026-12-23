(* Pure Standard ML self-contained LLM tokenizer supporting Byte-Level BPE,
   SentencePiece BPE, SentencePiece Unigram Viterbi, and WordPiece, loaded from
   GGUF metadata or HuggingFace tokenizer.json.

   Implements: NN_TOKENIZER *)
structure NnTokenizer :> NN_TOKENIZER =
struct
  datatype model_kind = ByteBpe | SpmBpe | Unigram | WordPiece

  datatype chat_template = ChatML | Llama3 | Llama2 | Gemma | Mistral | Plain

  type chat_message = {role : string, content : string}

  datatype pre_kind =
      PreGpt2
    | PreLlama3
    | PreQwen2
    | PreMetaspace
    | PreBert
    | PreWhitespace
    | PreNone

  datatype norm_kind =
      NormNone
    | NormNfc
    | NormNfkc
    | NormLowerNfkc
    | NormBert of {cleanText : bool, handleChinese : bool, stripAccents : bool, lowercase : bool}

  datatype token_kind =
      TokNormal
    | TokSpecial
    | TokByte of Word8.word

  type added_tok = {
    id : int,
    content : string,
    lstrip : bool,
    rstrip : bool,
    singleWord : bool,
    special : bool
  }

  structure PairMap = OrdMapFn (
    struct
      type ord_key = string * string
      fun compare ((a1, b1), (a2, b2)) =
        case String.compare (a1, a2) of
          EQUAL => String.compare (b1, b2)
        | c => c
    end)

  datatype trie_node = TrieNode of {
    leaf : (int * real) option,
    children : (int * trie_node) list
  }

  type t = {
    kind : model_kind,
    pre : pre_kind,
    norm : norm_kind,
    addSpacePrefix : bool,
    byteFallback : bool,
    fuseUnk : bool,
    contPrefix : string,
    maxWordChars : int,
    vocab : string vector,
    scores : real vector,
    tokKinds : token_kind vector,
    tokMap : int StringTable.table,
    merges : int PairMap.map,
    useScoreMerges : bool,
    unigramTrie : trie_node,
    unkScore : real,
    byteIds : int option vector,
    addedByFirst : added_tok list vector,
    bosId : int option,
    eosId : int option,
    padId : int option,
    unkId : int option,
    addBos : bool,
    addEos : bool,
    chatTmpl : string option
  }

  type stream_decoder = {
    tok : t,
    skipSpecial : bool,
    pending : Word8Vector.vector,
    started : bool,
    prevWasPiece : bool
  }

  (* ---- GPT-2 Byte-to-Unicode Bijection ---- *)

  val (byteToUniVec : string vector, uniToByteMap : Word8.word IntMap.map) =
    let
      fun isDirect b =
        (b >= 33 andalso b <= 126)
        orelse (b >= 161 andalso b <= 172)
        orelse (b >= 174 andalso b <= 255)
      val arr = Array.array (256, "")
      fun loop (b, extra, mp) =
        if b >= 256 then (Array.vector arr, mp)
        else
          let
            val (cp, extra') =
              if isDirect b then (b, extra)
              else (256 + extra, extra + 1)
            val s = Utf8.encode cp
            val () = Array.update (arr, b, s)
            val mp' = IntMap.insert (mp, cp, Word8.fromInt b)
          in
            loop (b + 1, extra', mp')
          end
    in
      loop (0, 0, IntMap.empty)
    end

  fun bytesToGpt2Unicode (s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new (n * 2)
      fun loop i =
        if i >= n then CharBuf.toString cb
        else
          let
            val b = Char.ord (String.sub (s, i))
          in
            CharBuf.pushString (cb, Vector.sub (byteToUniVec, b));
            loop (i + 1)
          end
    in
      loop 0
    end

  fun gpt2UnicodeToBytes (s : string) : Word8Vector.vector =
    let
      val n = String.size s
      val bb = ByteBuf.new n
      fun loop i =
        if i >= n then ByteBuf.toVector bb
        else
          let
            val (cp, len) = Utf8.next (s, i)
          in
            case IntMap.find (uniToByteMap, cp) of
              SOME w => ByteBuf.pushByte (bb, w)
            | NONE => ByteBuf.pushString (bb, Utf8.encode cp);
            loop (i + len)
          end
    in
      loop 0
    end

  (* ---- Hex Byte-Fallback Token Parsing (<0xXX>) ---- *)

  fun hexVal (c : char) : int option =
    if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
    else if c >= #"a" andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
    else if c >= #"A" andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
    else NONE

  fun parseByteToken (s : string) : Word8.word option =
    if String.size s = 6 andalso String.isPrefix "<0x" s andalso String.sub (s, 5) = #">" then
      case (hexVal (String.sub (s, 3)), hexVal (String.sub (s, 4))) of
        (SOME hi, SOME lo) => SOME (Word8.fromInt (hi * 16 + lo))
      | _ => NONE
    else NONE

  fun hexByteTokenName (b : int) : string =
    let
      val hex = "0123456789ABCDEF"
      val hi = String.sub (hex, b div 16)
      val lo = String.sub (hex, b mod 16)
    in
      "<0x" ^ Char.toString hi ^ Char.toString lo ^ ">"
    end

  (* ---- Unicode Normalization (NFC / NFKC / BERT) ---- *)

  fun nfkcCompatCp (cp : int) : int list =
    if cp >= 0xFF01 andalso cp <= 0xFF5E then [cp - 0xFEE0]
    else if cp = 0x3000 orelse cp = 0x00A0 orelse (cp >= 0x2000 andalso cp <= 0x200A) then [0x20]
    else if cp = 0x202F orelse cp = 0x205F then [0x20]
    else
      case cp of
        0xFB00 => [0x66, 0x66]         (* ff *)
      | 0xFB01 => [0x66, 0x69]         (* fi *)
      | 0xFB02 => [0x66, 0x6C]         (* fl *)
      | 0xFB03 => [0x66, 0x66, 0x69]   (* ffi *)
      | 0xFB04 => [0x66, 0x66, 0x6C]   (* ffl *)
      | 0xFB05 => [0x73, 0x74]         (* st *)
      | 0xFB06 => [0x73, 0x74]         (* st *)
      | 0x00B2 => [0x32]               (* ^2 *)
      | 0x00B3 => [0x33]               (* ^3 *)
      | 0x00B9 => [0x31]               (* ^1 *)
      | 0x00BA => [0x6F]
      | 0x00AA => [0x61]
      | 0x00BC => [0x31, 0x2044, 0x34] (* 1/4 *)
      | 0x00BD => [0x31, 0x2044, 0x32] (* 1/2 *)
      | 0x00BE => [0x33, 0x2044, 0x34] (* 3/4 *)
      | 0x2122 => [0x54, 0x4D]         (* TM *)
      | 0x212B => [0xC5]               (* Angstrom *)
      | 0x2126 => [0x3A9]              (* Ohm *)
      | 0x212A => [0x4B]               (* Kelvin *)
      | _ =>
          if cp >= 0x2070 andalso cp <= 0x2079 then
            if cp = 0x2071 then [0x69]
            else [0x30 + (cp - 0x2070)]
          else if cp >= 0x2080 andalso cp <= 0x2089 then [0x30 + (cp - 0x2080)]
          else if cp >= 0x2460 andalso cp <= 0x2473 then
            let val n = cp - 0x2460 + 1
            in if n < 10 then [0x30 + n] else [0x30 + n div 10, 0x30 + n mod 10] end
          else [cp]

  fun toNfkc (s : string) : string =
    let
      val cps = Utf8.explode s
      val mapped = List.concat (List.map nfkcCompatCp cps)
    in
      Utf8.implode (Normalize.nfcList mapped)
    end

  fun isCjkChar (cp : int) : bool =
    (cp >= 0x4E00 andalso cp <= 0x9FFF)
    orelse (cp >= 0x3400 andalso cp <= 0x4DBF)
    orelse (cp >= 0x20000 andalso cp <= 0x2A6DF)
    orelse (cp >= 0x2A700 andalso cp <= 0x2B73F)
    orelse (cp >= 0x2B740 andalso cp <= 0x2B81F)
    orelse (cp >= 0x2B820 andalso cp <= 0x2CEAF)
    orelse (cp >= 0xF900 andalso cp <= 0xFAFF)
    orelse (cp >= 0x2F800 andalso cp <= 0x2FA1F)

  fun isBertControl (cp : int) : bool =
    if cp = 0x09 orelse cp = 0x0A orelse cp = 0x0D then false
    else
      case CodePoint.category cp of
        CodePoint.Control => true
      | CodePoint.Format => true
      | CodePoint.Surrogate => true
      | CodePoint.PrivateUse => true
      | CodePoint.Unassigned => true
      | _ => false

  fun isBertPunct (cp : int) : bool =
    if (cp >= 33 andalso cp <= 47)
       orelse (cp >= 58 andalso cp <= 64)
       orelse (cp >= 91 andalso cp <= 96)
       orelse (cp >= 123 andalso cp <= 126) then true
    else CodePoint.major (CodePoint.category cp) = CodePoint.Punctuation

  fun normalizeBert ({cleanText, handleChinese, stripAccents, lowercase}, s : string) : string =
    let
      val cps = Utf8.explode s
      val step1 =
        if not cleanText then cps
        else
          List.mapPartial (fn cp =>
            if cp = 0 orelse cp = 0xFFFD orelse isBertControl cp then NONE
            else if CodePoint.isWhiteSpace cp then SOME 0x20
            else SOME cp) cps
      val step2 =
        if not handleChinese then step1
        else
          List.concat (List.map (fn cp =>
            if isCjkChar cp then [0x20, cp, 0x20] else [cp]) step1)
      val step3 =
        if not lowercase then step2
        else List.map CodePoint.toLower step2
      val step4 =
        if not stripAccents then step3
        else
          List.filter (fn cp => CodePoint.category cp <> CodePoint.NonspacingMark)
            (Normalize.nfdList step3)
    in
      Utf8.implode step4
    end

  fun applyNorm (norm : norm_kind, s : string) : string =
    case norm of
      NormNone => s
    | NormNfc => Normalize.nfc s
    | NormNfkc => toNfkc s
    | NormLowerNfkc => Utf8.implode (List.map CodePoint.toLower (Utf8.explode (toNfkc s)))
    | NormBert cfg => normalizeBert (cfg, s)

  (* ---- Pre-Tokenizers ---- *)

  fun isLetterCp (cp : int) : bool =
    CodePoint.major (CodePoint.category cp) = CodePoint.Letter

  fun isNumberCp (cp : int) : bool =
    CodePoint.major (CodePoint.category cp) = CodePoint.Number

  fun isSpaceCp (cp : int) : bool =
    CodePoint.isWhiteSpace cp

  fun isCrLf (cp : int) : bool = cp = 0x0D orelse cp = 0x0A

  fun isContractionAt (v : int vector, i : int, ci : bool) : int option =
    let
      val n = Vector.length v
      fun ch k =
        let val c = Vector.sub (v, k)
        in if ci then CodePoint.toLower c else c end
    in
      if i >= n orelse Vector.sub (v, i) <> 0x27 then NONE
      else if i + 1 >= n then NONE
      else
        let val c1 = ch (i + 1)
        in
          if c1 = 0x73 orelse c1 = 0x74 orelse c1 = 0x6D orelse c1 = 0x64 then SOME 2
          else if i + 2 < n then
            let val c2 = ch (i + 2)
            in
              if (c1 = 0x72 andalso c2 = 0x65)
                 orelse (c1 = 0x76 andalso c2 = 0x65)
                 orelse (c1 = 0x6C andalso c2 = 0x6C) then SOME 3
              else NONE
            end
          else NONE
        end
    end

  fun sliceCpVec (v : int vector, start : int, stop : int) : string =
    let
      fun loop (k, acc) =
        if k >= stop then Utf8.implode (List.rev acc)
        else loop (k + 1, Vector.sub (v, k) :: acc)
    in
      loop (start, [])
    end

  fun preTokenizeRegex (caseInsensitiveContractions : bool,
                        allowAnyNonWordPrefix : bool,
                        maxDigitRun : int option,
                        trailingCrLfOnPunct : bool,
                        s : string) : string list =
    let
      val v = Vector.fromList (Utf8.explode s)
      val n = Vector.length v
      fun scanLetters k =
        if k < n andalso isLetterCp (Vector.sub (v, k)) then scanLetters (k + 1) else k
      fun scanNumbers (k, cnt) =
        let
          val okCount = case maxDigitRun of NONE => true | SOME m => cnt < m
        in
          if k < n andalso okCount andalso isNumberCp (Vector.sub (v, k)) then
            scanNumbers (k + 1, cnt + 1)
          else k
        end
      fun scanPunct k =
        if k < n andalso not (isSpaceCp (Vector.sub (v, k)))
           andalso not (isLetterCp (Vector.sub (v, k)))
           andalso not (isNumberCp (Vector.sub (v, k))) then
          scanPunct (k + 1)
        else k
      fun scanCrLf k =
        if k < n andalso isCrLf (Vector.sub (v, k)) then scanCrLf (k + 1) else k
      fun scanSpaces k =
        if k < n andalso isSpaceCp (Vector.sub (v, k)) then scanSpaces (k + 1) else k

      fun step (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val cp0 = Vector.sub (v, i)
            val nextEnd =
              case isContractionAt (v, i, caseInsensitiveContractions) of
                SOME len => i + len
              | NONE =>
                  if isLetterCp cp0 then scanLetters (i + 1)
                  else if allowAnyNonWordPrefix andalso not (isCrLf cp0)
                          andalso not (isNumberCp cp0) andalso i + 1 < n
                          andalso isLetterCp (Vector.sub (v, i + 1)) then
                    scanLetters (i + 2)
                  else if (not allowAnyNonWordPrefix) andalso cp0 = 0x20
                          andalso i + 1 < n andalso isLetterCp (Vector.sub (v, i + 1)) then
                    scanLetters (i + 2)
                  else if isNumberCp cp0 then
                    scanNumbers (i + 1, 1)
                  else if (not allowAnyNonWordPrefix) andalso cp0 = 0x20
                          andalso i + 1 < n andalso isNumberCp (Vector.sub (v, i + 1)) then
                    scanNumbers (i + 2, 1)
                  else if not (isSpaceCp cp0) andalso not (isLetterCp cp0) andalso not (isNumberCp cp0) then
                    let val pEnd = scanPunct (i + 1)
                    in if trailingCrLfOnPunct then scanCrLf pEnd else pEnd end
                  else if cp0 = 0x20 andalso i + 1 < n
                          andalso not (isSpaceCp (Vector.sub (v, i + 1)))
                          andalso not (isLetterCp (Vector.sub (v, i + 1)))
                          andalso not (isNumberCp (Vector.sub (v, i + 1))) then
                    let val pEnd = scanPunct (i + 2)
                    in if trailingCrLfOnPunct then scanCrLf pEnd else pEnd end
                  else
                    (* Whitespace run *)
                    let
                      val spEnd = scanSpaces (i + 1)
                    in
                      if trailingCrLfOnPunct then
                        (* Check \s*[\r\n]+ *)
                        let
                          fun lastCrLf (k, best) =
                            if k >= spEnd then best
                            else if isCrLf (Vector.sub (v, k)) then lastCrLf (k + 1, k + 1)
                            else lastCrLf (k + 1, best)
                          val nlEnd = lastCrLf (i, ~1)
                        in
                          if nlEnd > i then nlEnd
                          else if spEnd < n andalso spEnd - i > 1 then spEnd - 1
                          else spEnd
                        end
                      else
                        if spEnd < n andalso spEnd - i > 1 then spEnd - 1
                        else spEnd
                    end
          in
            step (nextEnd, sliceCpVec (v, i, nextEnd) :: acc)
          end
    in
      step (0, [])
    end

  fun replaceSpacesWithMetaspace (addPrefix : bool, s : string) : string =
    if s = "" then ""
    else
      let
        val metaspace = "\226\150\129"
        val cb = CharBuf.new (String.size s * 2 + 4)
        val () = if addPrefix then CharBuf.pushString (cb, metaspace) else ()
        val n = String.size s
        fun loop i =
          if i >= n then CharBuf.toString cb
          else
            let val c = String.sub (s, i)
            in
              if c = #" " then CharBuf.pushString (cb, metaspace)
              else CharBuf.pushChar (cb, c);
              loop (i + 1)
            end
      in
        loop 0
      end

  fun preTokenizeBert (s : string) : string list =
    let
      val v = Vector.fromList (Utf8.explode s)
      val n = Vector.length v
      fun loop (i, curStart, acc) =
        if i >= n then
          let val acc' = if curStart < n then sliceCpVec (v, curStart, n) :: acc else acc
          in List.rev acc' end
        else
          let val cp = Vector.sub (v, i)
          in
            if isSpaceCp cp then
              let val acc' = if curStart < i then sliceCpVec (v, curStart, i) :: acc else acc
              in loop (i + 1, i + 1, acc') end
            else if isBertPunct cp then
              let
                val acc1 = if curStart < i then sliceCpVec (v, curStart, i) :: acc else acc
                val acc2 = sliceCpVec (v, i, i + 1) :: acc1
              in
                loop (i + 1, i + 1, acc2)
              end
            else
              loop (i + 1, curStart, acc)
          end
    in
      loop (0, 0, [])
    end

  (* ---- O(n log n) Priority-Queue BPE Merges ---- *)

  type bpe_cand = {rank : real, pos : int, vL : int, vR : int}

  fun cmpBpeCand (a : bpe_cand, b : bpe_cand) : order =
    case Real.compare (#rank a, #rank b) of
      EQUAL => Int.compare (#pos a, #pos b)
    | c => c

  fun runBpeOnSymbols (tok : t, initSyms : string list) : string list =
    let
      val m = List.length initSyms
    in
      if m <= 1 then initSyms
      else
        let
          val sym = Array.fromList initSyms
          val prev = Array.tabulate (m, fn i => i - 1)
          val next = Array.tabulate (m, fn i => if i + 1 < m then i + 1 else ~1)
          val alive = Array.array (m, true)
          val ver = Array.array (m, 0)
          val pq = PriorityQueue.new cmpBpeCand
          val merges = #merges tok
          val useScores = #useScoreMerges tok
          val tokMap = #tokMap tok
          val scores = #scores tok

          fun pairPriority (s1 : string, s2 : string) : real option =
            if not useScores then
              Option.map Real.fromInt (PairMap.find (merges, (s1, s2)))
            else
              case PairMap.find (merges, (s1, s2)) of
                SOME r => SOME (Real.fromInt r)
              | NONE =>
                  (case StringTable.find (tokMap, s1 ^ s2) of
                     SOME tid => SOME (~ (Vector.sub (scores, tid)))
                   | NONE => NONE)

          fun pushIfMerge (l : int) : unit =
            if l < 0 then ()
            else
              let val r = Array.sub (next, l)
              in
                if r < 0 then ()
                else
                  case pairPriority (Array.sub (sym, l), Array.sub (sym, r)) of
                    SOME rk =>
                      PriorityQueue.push (pq, {
                        rank = rk,
                        pos = l,
                        vL = Array.sub (ver, l),
                        vR = Array.sub (ver, r)
                      })
                  | NONE => ()
              end

          fun initLoop i =
            if i >= m - 1 then ()
            else (pushIfMerge i; initLoop (i + 1))
          val () = initLoop 0

          fun mergeLoop () =
            case PriorityQueue.pop pq of
              NONE => ()
            | SOME {pos = l, vL, vR, ...} =>
                let
                  val r = Array.sub (next, l)
                in
                  if Array.sub (alive, l) andalso r >= 0 andalso Array.sub (alive, r)
                     andalso Array.sub (ver, l) = vL andalso Array.sub (ver, r) = vR then
                    let
                      val merged = Array.sub (sym, l) ^ Array.sub (sym, r)
                      val rn = Array.sub (next, r)
                      val () = Array.update (sym, l, merged)
                      val () = Array.update (ver, l, vL + 1)
                      val () = Array.update (alive, r, false)
                      val () = Array.update (next, l, rn)
                      val () = if rn >= 0 then Array.update (prev, rn, l) else ()
                      val () = pushIfMerge (Array.sub (prev, l))
                      val () = pushIfMerge l
                    in
                      mergeLoop ()
                    end
                  else
                    mergeLoop ()
                end
          val () = mergeLoop ()

          fun collect (i, acc) =
            if i < 0 then List.rev acc
            else collect (Array.sub (next, i), Array.sub (sym, i) :: acc)
        in
          collect (0, [])
        end
    end

  fun emitPieceFallback (tok : t, piece : string, acc : int list) : int list =
    case StringTable.find (#tokMap tok, piece) of
      SOME tid => tid :: acc
    | NONE =>
        if #byteFallback tok then
          let
            val n = String.size piece
            fun loop (i, a) =
              if i >= n then a
              else
                let val b = Char.ord (String.sub (piece, i))
                in
                  case Vector.sub (#byteIds tok, b) of
                    SOME bid => loop (i + 1, bid :: a)
                  | NONE =>
                      (case #unkId tok of
                         SOME uid => loop (i + 1, uid :: a)
                       | NONE => loop (i + 1, a))
                end
          in
            loop (0, acc)
          end
        else
          case #unkId tok of
            SOME uid => uid :: acc
          | NONE => acc

  fun encodeByteBpePiece (tok : t, piece : string, acc : int list) : int list =
    let
      val uni = bytesToGpt2Unicode piece
      val syms = List.map Utf8.encode (Utf8.explode uni)
      val merged = runBpeOnSymbols (tok, syms)
    in
      List.foldl (fn (p, a) => emitPieceFallback (tok, p, a)) acc merged
    end

  fun encodeSpmBpe (tok : t, text : string, acc : int list) : int list =
    let
      val syms = List.map Utf8.encode (Utf8.explode text)
      val merged = runBpeOnSymbols (tok, syms)
    in
      List.foldl (fn (p, a) => emitPieceFallback (tok, p, a)) acc merged
    end

  (* ---- Unigram Prefix Trie & Exact Viterbi DP ---- *)

  val emptyTrie : trie_node = TrieNode {leaf = NONE, children = []}

  fun insertTrie (TrieNode {leaf, children}, s : string, idx : int, tid : int, sc : real) : trie_node =
    if idx >= String.size s then
      TrieNode {leaf = SOME (tid, sc), children = children}
    else
      let
        val b = Char.ord (String.sub (s, idx))
        fun updateKids [] = [(b, insertTrie (emptyTrie, s, idx + 1, tid, sc))]
          | updateKids ((k, child) :: rest) =
              if k = b then (k, insertTrie (child, s, idx + 1, tid, sc)) :: rest
              else (k, child) :: updateKids rest
      in
        TrieNode {leaf = leaf, children = updateKids children}
      end

  fun findChild (children : (int * trie_node) list, b : int) : trie_node option =
    case children of
      [] => NONE
    | (k, ch) :: rest => if k = b then SOME ch else findChild (rest, b)

  fun encodeUnigram (tok : t, text : string, acc : int list) : int list =
    if text = "" then acc
    else
      let
        val nBytes = String.size text
        (* Collect UTF-8 codepoint boundary offsets *)
        fun collectOffsets (byteOff, accOff) =
          if byteOff >= nBytes then List.rev (nBytes :: accOff)
          else
            let val (_, len) = Utf8.next (text, byteOff)
            in collectOffsets (byteOff + len, byteOff :: accOff) end
        val cpOffs = Vector.fromList (collectOffsets (0, []))
        val k = Vector.length cpOffs - 1
        val byteToCp = Array.array (nBytes + 1, ~1)
        fun fillB2C i =
          if i > k then ()
          else (Array.update (byteToCp, Vector.sub (cpOffs, i), i); fillB2C (i + 1))
        val () = fillB2C 0

        val bestScore = Array.array (k + 1, Real.negInf)
        val bestPrev = Array.array (k + 1, ~1)
        val bestId = Array.array (k + 1, ~1)
        val () = Array.update (bestScore, 0, 0.0)
        val unkSc = #unkScore tok

        fun walkTrie (node : trie_node, bytePos : int, startCp : int, baseScore : real) : unit =
          let
            val TrieNode {leaf, children} = node
            val () =
              case leaf of
                NONE => ()
              | SOME (tid, sc) =>
                  let val j = Array.sub (byteToCp, bytePos)
                  in
                    if j > startCp then
                      let val cand = baseScore + sc
                      in
                        if cand > Array.sub (bestScore, j) then
                          (Array.update (bestScore, j, cand);
                           Array.update (bestPrev, j, startCp);
                           Array.update (bestId, j, tid))
                        else ()
                      end
                    else ()
                  end
          in
            if bytePos >= nBytes then ()
            else
              let val b = Char.ord (String.sub (text, bytePos))
              in
                case findChild (children, b) of
                  NONE => ()
                | SOME child => walkTrie (child, bytePos + 1, startCp, baseScore)
              end
          end

        fun dp i =
          if i >= k then ()
          else
            let
              val curScore = Array.sub (bestScore, i)
            in
              if Real.isFinite curScore then
                (walkTrie (#unigramTrie tok, Vector.sub (cpOffs, i), i, curScore);
                 (* Ensure single-codepoint fallback transition if needed *)
                 let val fallbackScore = curScore + unkSc
                 in
                   if Array.sub (bestId, i + 1) = ~1
                      andalso fallbackScore > Array.sub (bestScore, i + 1) then
                     (Array.update (bestScore, i + 1, fallbackScore);
                      Array.update (bestPrev, i + 1, i);
                      Array.update (bestId, i + 1, ~2))
                   else ()
                 end)
              else ();
              dp (i + 1)
            end
        val () = dp 0

        fun backtrack (j, revIds) =
          if j <= 0 then revIds
          else
            let
              val p = Array.sub (bestPrev, j)
              val tid = Array.sub (bestId, j)
            in
              if p < 0 then revIds
              else backtrack (p, (tid, p, j) :: revIds)
            end
        val path = backtrack (k, [])

        fun emitSeg ((tid, cpStart, cpEnd), (prevWasUnk, a)) =
          if tid >= 0 then (false, tid :: a)
          else
            let
              val bStart = Vector.sub (cpOffs, cpStart)
              val bEnd = Vector.sub (cpOffs, cpEnd)
              val seg = String.substring (text, bStart, bEnd - bStart)
            in
              if #byteFallback tok then
                let
                  fun pushBytes (bi, aAcc) =
                    if bi >= String.size seg then aAcc
                    else
                      let val b = Char.ord (String.sub (seg, bi))
                      in
                        case Vector.sub (#byteIds tok, b) of
                          SOME bid => pushBytes (bi + 1, bid :: aAcc)
                        | NONE =>
                            (case #unkId tok of
                               SOME uid => pushBytes (bi + 1, uid :: aAcc)
                             | NONE => pushBytes (bi + 1, aAcc))
                      end
                in
                  (false, pushBytes (0, a))
                end
              else
                case #unkId tok of
                  NONE => (false, a)
                | SOME uid =>
                    if #fuseUnk tok andalso prevWasUnk then (true, a)
                    else (true, uid :: a)
            end
        val (_, outAcc) = List.foldl emitSeg (false, acc) path
      in
        outAcc
      end

  (* ---- WordPiece Greedy Longest-Prefix ---- *)

  fun encodeWordPieceWord (tok : t, word : string, acc : int list) : int list =
    let
      val nBytes = String.size word
      val nCps = Utf8.size word
    in
      if nCps = 0 then acc
      else if nCps > #maxWordChars tok then
        (case #unkId tok of SOME uid => uid :: acc | NONE => acc)
      else
        let
          (* Collect valid UTF-8 codepoint boundaries *)
          fun collectOffs (b, ls) =
            if b >= nBytes then List.rev (nBytes :: ls)
            else
              let val (_, l) = Utf8.next (word, b)
              in collectOffs (b + l, b :: ls) end
          val offs = Vector.fromList (collectOffs (0, []))
          val k = Vector.length offs - 1
          val tokMap = #tokMap tok
          val prefix = #contPrefix tok

          fun matchFrom (startCp : int, subIds : int list) : int list option =
            if startCp >= k then SOME (List.rev subIds)
            else
              let
                val bStart = Vector.sub (offs, startCp)
                fun tryEnd endCp =
                  if endCp <= startCp then NONE
                  else
                    let
                      val bEnd = Vector.sub (offs, endCp)
                      val raw = String.substring (word, bStart, bEnd - bStart)
                      val cand = if startCp = 0 then raw else prefix ^ raw
                    in
                      case StringTable.find (tokMap, cand) of
                        SOME tid => SOME (endCp, tid)
                      | NONE => tryEnd (endCp - 1)
                    end
              in
                case tryEnd k of
                  NONE => NONE
                | SOME (nextCp, tid) => matchFrom (nextCp, tid :: subIds)
              end
        in
          case matchFrom (0, []) of
            SOME ids => List.foldl (fn (id, a) => id :: a) acc ids
          | NONE => (case #unkId tok of SOME uid => uid :: acc | NONE => acc)
        end
    end

  (* ---- Special / Added Token Splitting ---- *)

  datatype text_seg =
      SegText of string
    | SegToken of int

  fun isWordCharAt (s : string, byteIdx : int) : bool =
    let
      val (cp, _) = Utf8.next (s, byteIdx)
    in
      isLetterCp cp orelse isNumberCp cp orelse cp = 0x5F
    end

  fun prevCharStart (s : string, pos : int) : int =
    let
      fun back p =
        if p <= 0 then 0
        else
          let val b = Char.ord (String.sub (s, p))
          in if b >= 0x80 andalso b < 0xC0 then back (p - 1) else p end
    in
      back (pos - 1)
    end

  fun stripTrailingWs (s : string) : string =
    let
      fun scan p =
        if p <= 0 then 0
        else
          let
            val st = prevCharStart (s, p)
            val (cp, _) = Utf8.next (s, st)
          in
            if isSpaceCp cp then scan st else p
          end
      val endPos = scan (String.size s)
    in
      String.substring (s, 0, endPos)
    end

  fun skipLeadingWs (s : string, i : int) : int =
    let
      val n = String.size s
      fun loop p =
        if p >= n then n
        else
          let val (cp, len) = Utf8.next (s, p)
          in if isSpaceCp cp then loop (p + len) else p end
    in
      loop i
    end

  fun splitSpecialTokens (tok : t, s : string) : text_seg list =
    let
      val n = String.size s
      val tbl = #addedByFirst tok
      fun isSubAt (sub : string, pos : int) : bool =
        let
          val m = String.size sub
        in
          if pos + m > n then false
          else
            let
              fun eq k =
                if k >= m then true
                else String.sub (s, pos + k) = String.sub (sub, k) andalso eq (k + 1)
            in
              eq 0
            end
        end

      fun findMatch (pos : int) : added_tok option =
        let
          val cands = Vector.sub (tbl, Char.ord (String.sub (s, pos)))
          fun tryList [] = NONE
            | tryList (at :: rest) =
                let
                  val m = String.size (#content at)
                in
                  if isSubAt (#content at, pos) then
                    let
                      val swOk =
                        if not (#singleWord at) then true
                        else
                          let
                            val leftWord =
                              if pos = 0 then false
                              else isWordCharAt (s, prevCharStart (s, pos))
                            val rightWord =
                              if pos + m >= n then false
                              else isWordCharAt (s, pos + m)
                          in
                            not leftWord andalso not rightWord
                          end
                    in
                      if swOk then SOME at else tryList rest
                    end
                  else tryList rest
                end
        in
          tryList cands
        end

      fun scan (pos : int, segStart : int, acc : text_seg list) : text_seg list =
        if pos >= n then
          let
            val acc' =
              if segStart < n then SegText (String.substring (s, segStart, n - segStart)) :: acc
              else acc
          in
            List.rev acc'
          end
        else
          case findMatch pos of
            NONE => scan (pos + 1, segStart, acc)
          | SOME at =>
              let
                val rawLeft = String.substring (s, segStart, pos - segStart)
                val left = if #lstrip at then stripTrailingWs rawLeft else rawLeft
                val acc1 = if left <> "" then SegText left :: acc else acc
                val acc2 = SegToken (#id at) :: acc1
                val nextPos0 = pos + String.size (#content at)
                val nextPos = if #rstrip at then skipLeadingWs (s, nextPos0) else nextPos0
              in
                scan (nextPos, nextPos, acc2)
              end
    in
      scan (0, 0, [])
    end

  (* ---- Main Encode Pipeline ---- *)

  fun encodeTextSegment (tok : t, s : string, acc : int list) : int list =
    let
      val normed = applyNorm (#norm tok, s)
    in
      if normed = "" then acc
      else
        case #kind tok of
          ByteBpe =>
            let
              val pieces =
                case #pre tok of
                  PreGpt2 => preTokenizeRegex (false, false, NONE, false, normed)
                | PreLlama3 => preTokenizeRegex (true, true, SOME 3, true, normed)
                | PreQwen2 => preTokenizeRegex (true, true, SOME 1, true, normed)
                | PreWhitespace => preTokenizeRegex (false, false, NONE, false, normed)
                | PreNone => [normed]
                | PreMetaspace => [replaceSpacesWithMetaspace (#addSpacePrefix tok, normed)]
                | PreBert => preTokenizeBert normed
            in
              List.foldl (fn (p, a) => encodeByteBpePiece (tok, p, a)) acc pieces
            end
        | SpmBpe =>
            let
              val prepared =
                case #pre tok of
                  PreNone => normed
                | _ => replaceSpacesWithMetaspace (#addSpacePrefix tok, normed)
            in
              encodeSpmBpe (tok, prepared, acc)
            end
        | Unigram =>
            let
              val prepared =
                case #pre tok of
                  PreNone => normed
                | _ => replaceSpacesWithMetaspace (#addSpacePrefix tok, normed)
            in
              encodeUnigram (tok, prepared, acc)
            end
        | WordPiece =>
            let
              val words = preTokenizeBert normed
            in
              List.foldl (fn (w, a) => encodeWordPieceWord (tok, w, a)) acc words
            end
    end

  fun encode {addBos : bool, addEos : bool} (tok : t) (text : string) : int list =
    let
      val segs = splitSpecialTokens (tok, text)
      val bodyRev =
        List.foldl (fn (seg, acc) =>
          case seg of
            SegToken tid => tid :: acc
          | SegText s => encodeTextSegment (tok, s, acc)) [] segs
      val body = List.rev bodyRev
      val withBos =
        if addBos then
          case #bosId tok of SOME b => b :: body | NONE => body
        else body
      val withEos =
        if addEos then
          case #eosId tok of SOME e => withBos @ [e] | NONE => withBos
        else withBos
    in
      withEos
    end

  (* ---- UTF-8-Safe Streaming & Batch Decode ---- *)

  fun extractValidUtf8Prefix (bytes : Word8Vector.vector) : string * Word8Vector.vector =
    let
      val n = Word8Vector.length bytes
    in
      if n = 0 then ("", bytes)
      else
        let
          val s = Byte.bytesToString bytes
          val cb = CharBuf.new n
          fun isCont i =
            let val b = Word8.toInt (Word8Vector.sub (bytes, i))
            in b >= 0x80 andalso b <= 0xBF end
          fun isIncompletePrefix i =
            let val b = Word8.toInt (Word8Vector.sub (bytes, i))
            in
              case Utf8.leadWidth b of
                NONE => false
              | SOME w =>
                  if i + w <= n then false
                  else
                    let
                      fun allCont k =
                        if k >= n then true
                        else isCont k andalso allCont (k + 1)
                    in
                      allCont (i + 1)
                    end
            end
          fun loop i =
            if i >= n then (CharBuf.toString cb, Word8Vector.fromList [])
            else
              case Utf8.decode (s, i) of
                SOME (cp, len) =>
                  (CharBuf.pushString (cb, Utf8.encode cp);
                   loop (i + len))
              | NONE =>
                  if isIncompletePrefix i then
                    let
                      val rem = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, i, NONE))
                    in
                      (CharBuf.toString cb, rem)
                    end
                  else
                    let
                      val (_, len) = Utf8.next (s, i)
                    in
                      CharBuf.pushString (cb, "\239\191\189");
                      loop (i + len)
                    end
        in
          loop 0
        end
    end

  fun flushBytesAsUtf8 (bytes : Word8Vector.vector) : string =
    if Word8Vector.length bytes = 0 then ""
    else Utf8.implode (Utf8.explode (Byte.bytesToString bytes))

  fun newStream {skipSpecial : bool} (tok : t) : stream_decoder =
    {
      tok = tok,
      skipSpecial = skipSpecial,
      pending = Word8Vector.fromList [],
      started = false,
      prevWasPiece = false
    }

  fun replaceMetaspaceWithSpaces (s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.toString cb
        else
          let val (cp, len) = Utf8.next (s, i)
          in
            if cp = 0x2581 then CharBuf.pushChar (cb, #" ")
            else CharBuf.pushString (cb, String.substring (s, i, len));
            loop (i + len)
          end
    in
      loop 0
    end

  fun concatBytes (a : Word8Vector.vector, b : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length a = 0 then b
    else if Word8Vector.length b = 0 then a
    else Word8Vector.concat [a, b]

  fun isWordPiecePunctStr (s : string) : bool =
    if s = "" then false
    else
      let val (cp, len) = Utf8.next (s, 0)
      in len = String.size s andalso isBertPunct cp end

  fun feedToken (sd : stream_decoder, tid : int) : string * stream_decoder =
    let
      val tok = #tok sd
      val vLen = Vector.length (#vocab tok)
    in
      if tid < 0 orelse tid >= vLen then ("", sd)
      else
        let
          val piece = Vector.sub (#vocab tok, tid)
          val kind = Vector.sub (#tokKinds tok, tid)
        in
          case kind of
            TokSpecial =>
              if #skipSpecial sd then ("", sd)
              else
                let
                  val flushed = flushBytesAsUtf8 (#pending sd)
                  val sd' = {
                    tok = tok,
                    skipSpecial = #skipSpecial sd,
                    pending = Word8Vector.fromList [],
                    started = true,
                    prevWasPiece = true
                  }
                in
                  (flushed ^ piece, sd')
                end
          | TokByte b =>
              let
                val combined = concatBytes (#pending sd, Word8Vector.fromList [b])
                val (txt0, rem) = extractValidUtf8Prefix combined
                val (txt, started') =
                  if (not (#started sd)) andalso (#addSpacePrefix tok) andalso String.isPrefix " " txt0 then
                    (String.extract (txt0, 1, NONE), true)
                  else
                    (txt0, #started sd orelse txt0 <> "")
              in
                (txt, {tok = tok, skipSpecial = #skipSpecial sd,
                       pending = rem, started = started', prevWasPiece = false})
              end
          | TokNormal =>
              (case #kind tok of
                 ByteBpe =>
                   let
                     val rawBytes = gpt2UnicodeToBytes piece
                     val combined = concatBytes (#pending sd, rawBytes)
                     val (txt, rem) = extractValidUtf8Prefix combined
                   in
                     (txt, {tok = tok, skipSpecial = #skipSpecial sd,
                            pending = rem, started = #started sd orelse txt <> "",
                            prevWasPiece = false})
                   end
               | WordPiece =>
                   let
                     val flushed = flushBytesAsUtf8 (#pending sd)
                     val pref = #contPrefix tok
                     val out =
                       if pref <> "" andalso String.isPrefix pref piece then
                         String.extract (piece, String.size pref, NONE)
                       else if #prevWasPiece sd andalso not (isWordPiecePunctStr piece) then
                         " " ^ piece
                       else
                         piece
                     val sd' = {
                       tok = tok,
                       skipSpecial = #skipSpecial sd,
                       pending = Word8Vector.fromList [],
                       started = true,
                       prevWasPiece = true
                     }
                   in
                     (flushed ^ out, sd')
                   end
               | _ =>
                   (* SpmBpe or Unigram *)
                   let
                     val spaced = replaceMetaspaceWithSpaces piece
                     val combined = concatBytes (#pending sd, Byte.stringToBytes spaced)
                     val (txt0, rem) = extractValidUtf8Prefix combined
                     val (txt, started') =
                       if (not (#started sd)) andalso (#addSpacePrefix tok) andalso String.isPrefix " " txt0 then
                         (String.extract (txt0, 1, NONE), true)
                       else
                         (txt0, #started sd orelse txt0 <> "")
                   in
                     (txt, {tok = tok, skipSpecial = #skipSpecial sd,
                            pending = rem, started = started', prevWasPiece = false})
                   end)
        end
    end

  fun flushStream (sd : stream_decoder) : string =
    flushBytesAsUtf8 (#pending sd)

  fun decode {skipSpecial : bool} (tok : t) (ids : int list) : string =
    let
      val sd0 = newStream {skipSpecial = skipSpecial} tok
      val cb = CharBuf.new (List.length ids * 4)
      fun loop ([], sd) =
            (CharBuf.pushString (cb, flushStream sd);
             CharBuf.toString cb)
        | loop (id :: rest, sd) =
            let val (chunk, sd') = feedToken (sd, id)
            in CharBuf.pushString (cb, chunk); loop (rest, sd') end
    in
      loop (ids, sd0)
    end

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
          let
            val () =
              List.app (fn {role, content} =>
                CharBuf.pushString (cb, "<|im_start|>" ^ role ^ "\n" ^ content ^ "<|im_end|>\n")) msgs
            val () =
              if not lastIsAssistant then CharBuf.pushString (cb, "<|im_start|>assistant\n")
              else ()
          in
            CharBuf.toString cb
          end
      | Llama3 =>
          let
            val () = CharBuf.pushString (cb, "<|begin_of_text|>")
            val () =
              List.app (fn {role, content} =>
                CharBuf.pushString (cb,
                  "<|start_header_id|>" ^ role ^ "<|end_header_id|>\n\n" ^ content ^ "<|eot_id|>")) msgs
            val () =
              if not lastIsAssistant then
                CharBuf.pushString (cb, "<|start_header_id|>assistant<|end_header_id|>\n\n")
              else ()
          in
            CharBuf.toString cb
          end
      | Gemma =>
          let
            fun foldGemma ([], sysOpt) =
                  (case sysOpt of
                     SOME sys => CharBuf.pushString (cb, "<start_of_turn>user\n" ^ sys ^ "<end_of_turn>\n")
                   | NONE => ())
              | foldGemma ({role, content} :: rest, sysOpt) =
                  if role = "system" then
                    foldGemma (rest, SOME content)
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
            val () = foldGemma (msgs, NONE)
            val () =
              if not lastIsAssistant then CharBuf.pushString (cb, "<start_of_turn>model\n")
              else ()
          in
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
          let
            val () =
              List.app (fn {role, content} =>
                CharBuf.pushString (cb, role ^ ": " ^ content ^ "\n")) msgs
            val () =
              if not lastIsAssistant then CharBuf.pushString (cb, "assistant: ")
              else ()
          in
            CharBuf.toString cb
          end
    end

  (* ---- Shared Builder from Parsed Vocab/Merges/AddedTokens ---- *)

  fun buildAddedIndex (added : added_tok list) : added_tok list vector =
    let
      (* Sort descending by content length so longest special token matches first *)
      fun cmpLen (a : added_tok, b : added_tok) =
        case Int.compare (String.size (#content b), String.size (#content a)) of
          EQUAL => String.compare (#content a, #content b)
        | c => c
      val sorted = ListSort.sort cmpLen added
      val arr = Array.array (256, [] : added_tok list)
      val () =
        List.app (fn at =>
          if #content at = "" then ()
          else
            let val b = Char.ord (String.sub (#content at, 0))
            in Array.update (arr, b, at :: Array.sub (arr, b)) end) (List.rev sorted)
    in
      Array.vector arr
    end

  fun buildTokenizer (opName : string, lim : NnLimits.limits, {
    kind : model_kind,
    pre : pre_kind,
    norm : norm_kind,
    addSpacePrefix : bool,
    byteFallback : bool,
    fuseUnk : bool,
    contPrefix : string,
    maxWordChars : int,
    tokens : string list,
    scoresOpt : real list option,
    kindsOpt : token_kind list option,
    mergesList : (string * string) list,
    addedTokens : added_tok list,
    bosId : int option,
    eosId : int option,
    padId : int option,
    unkId : int option,
    addBos : bool,
    addEos : bool,
    chatTmpl : string option
  }) : t =
    let
      val nToks = List.length tokens
      val nMerges = List.length mergesList
      val () =
        if nToks <= 0 then
          NnError.formatError (opName, "empty tokenizer vocabulary")
        else if nToks > #maxTokens lim then
          NnError.limitError (opName,
            "vocabulary size " ^ Int.toString nToks ^ " exceeds maxTokens " ^ Int.toString (#maxTokens lim))
        else if nMerges > #maxMerges lim then
          NnError.limitError (opName,
            "merge count " ^ Int.toString nMerges ^ " exceeds maxMerges " ^ Int.toString (#maxMerges lim))
        else ()

      val vocabArr = Array.fromList tokens
      val scoresArr =
        case scoresOpt of
          NONE => Array.array (nToks, 0.0)
        | SOME ss =>
            if List.length ss <> nToks then
              NnError.formatError (opName,
                "scores length " ^ Int.toString (List.length ss)
                ^ " does not match vocab size " ^ Int.toString nToks)
            else Array.fromList ss

      val kindsArr =
        case kindsOpt of
          NONE =>
            Array.tabulate (nToks, fn i =>
              case parseByteToken (Array.sub (vocabArr, i)) of
                SOME b => TokByte b
              | NONE => TokNormal)
        | SOME ks =>
            if List.length ks <> nToks then
              NnError.formatError (opName, "token_type length does not match vocab size")
            else Array.fromList ks

      val tokMap = StringTable.new (Int.max (16, nToks))
      val byteArr = Array.array (256, NONE : int option)
      fun indexVocab i =
        if i >= nToks then ()
        else
          let
            val s = Array.sub (vocabArr, i)
            val () =
              case StringTable.find (tokMap, s) of
                NONE => StringTable.insert (tokMap, s, i)
              | SOME _ => ()
            val () =
              case Array.sub (kindsArr, i) of
                TokByte b => Array.update (byteArr, Word8.toInt b, SOME i)
              | _ =>
                  (case parseByteToken s of
                     SOME b => Array.update (byteArr, Word8.toInt b, SOME i)
                   | NONE => ())
          in
            indexVocab (i + 1)
          end
      val () = indexVocab 0

      (* Fold in addedTokens special/byte status and collect special token splitter entries *)
      val extraAdded = ref ([] : added_tok list)
      fun markExistingAdded i =
        if i >= nToks then ()
        else
          (case Array.sub (kindsArr, i) of
             TokSpecial =>
               extraAdded := {
                 id = i, content = Array.sub (vocabArr, i),
                 lstrip = false, rstrip = false, singleWord = false, special = true
               } :: !extraAdded
           | _ => ();
           markExistingAdded (i + 1))
      val () = markExistingAdded 0

      val () =
        List.app (fn at =>
          let val tid = #id at
          in
            if tid >= 0 andalso tid < nToks then
              (if #special at then Array.update (kindsArr, tid, TokSpecial) else ();
               if StringTable.find (tokMap, #content at) = NONE then
                 StringTable.insert (tokMap, #content at, tid)
               else ())
            else ()
          end) addedTokens

      val allAdded =
        let
          val seen = StringTable.new 64
          val mergedAcc = ref []
          val () =
            List.app (fn at =>
              if not (StringTable.member (seen, #content at)) then
                (StringTable.insert (seen, #content at, ());
                 mergedAcc := at :: !mergedAcc)
              else ()) addedTokens
          val () =
            List.app (fn at =>
              if not (StringTable.member (seen, #content at)) then
                (StringTable.insert (seen, #content at, ());
                 mergedAcc := at :: !mergedAcc)
              else ()) (!extraAdded)
        in
          List.rev (!mergedAcc)
        end

      val (mergesMap, _) =
        List.foldl (fn (p, (mp, r)) => (PairMap.insert (mp, p, r), r + 1))
          (PairMap.empty, 0) mergesList
      val useScoreMerges = (kind = SpmBpe andalso null mergesList andalso Option.isSome scoresOpt)

      val (trie, minSc) =
        if kind <> Unigram then (emptyTrie, 0.0)
        else
          let
            fun build (i, tr, mn) =
              if i >= nToks then (tr, mn)
              else
                case Array.sub (kindsArr, i) of
                  TokNormal =>
                    let
                      val s = Array.sub (vocabArr, i)
                      val sc = Array.sub (scoresArr, i)
                    in
                      if s = "" then build (i + 1, tr, mn)
                      else build (i + 1, insertTrie (tr, s, 0, i, sc), Real.min (mn, sc))
                    end
                | _ => build (i + 1, tr, mn)
          in
            build (0, emptyTrie, 0.0)
          end

      val hasAllBytes =
        let
          fun chk i = if i >= 256 then true else Option.isSome (Array.sub (byteArr, i)) andalso chk (i + 1)
        in
          chk 0
        end

      fun checkOptId opt =
        case opt of
          NONE => NONE
        | SOME tid => if tid >= 0 andalso tid < nToks then SOME tid else NONE
    in
      {
        kind = kind,
        pre = pre,
        norm = norm,
        addSpacePrefix = addSpacePrefix,
        byteFallback = byteFallback orelse hasAllBytes,
        fuseUnk = fuseUnk,
        contPrefix = contPrefix,
        maxWordChars = maxWordChars,
        vocab = Array.vector vocabArr,
        scores = Array.vector scoresArr,
        tokKinds = Array.vector kindsArr,
        tokMap = tokMap,
        merges = mergesMap,
        useScoreMerges = useScoreMerges,
        unigramTrie = trie,
        unkScore = minSc - 10.0,
        byteIds = Array.vector byteArr,
        addedByFirst = buildAddedIndex allAdded,
        bosId = checkOptId bosId,
        eosId = checkOptId eosId,
        padId = checkOptId padId,
        unkId = checkOptId unkId,
        addBos = addBos,
        addEos = addEos,
        chatTmpl = chatTmpl
      }
    end

  (* ---- GGUF Loader ---- *)

  fun splitMergeLine (opName : string, s : string) : string * string =
    let
      val n = String.size s
      fun findSpace i =
        if i >= n then NnError.formatError (opName, "invalid BPE merge entry '" ^ s ^ "'")
        else if String.sub (s, i) = #" " then
          (String.substring (s, 0, i), String.substring (s, i + 1, n - i - 1))
        else findSpace (i + 1)
    in
      findSpace 0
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
      val () =
        if List.length tokens > #maxTokens lim then
          NnError.limitError (opName,
            "GGUF token count " ^ Int.toString (List.length tokens)
            ^ " exceeds maxTokens " ^ Int.toString (#maxTokens lim))
        else ()
      val mergesRaw = Option.getOpt (Gguf.getStringArray hdr "tokenizer.ggml.merges", [])
      val () =
        if List.length mergesRaw > #maxMerges lim then
          NnError.limitError (opName,
            "GGUF merge count " ^ Int.toString (List.length mergesRaw)
            ^ " exceeds maxMerges " ^ Int.toString (#maxMerges lim))
        else ()
      val merges = List.map (fn s => splitMergeLine (opName, s)) mergesRaw
      val scoresOpt = Gguf.getRealArray hdr "tokenizer.ggml.scores"
      val preStr = Option.getOpt (Gguf.getString hdr "tokenizer.ggml.pre", "")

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

      val pre =
        case (kind, preStr) of
          (ByteBpe, "llama3") => PreLlama3
        | (ByteBpe, "llama-bpe") => PreLlama3
        | (ByteBpe, "qwen2") => PreQwen2
        | (ByteBpe, "gpt2") => PreGpt2
        | (ByteBpe, _) => PreLlama3
        | (WordPiece, _) => PreBert
        | (_, _) => PreMetaspace

      val norm =
        case kind of
          ByteBpe => NormNone
        | WordPiece => NormBert {cleanText = true, handleChinese = true, stripAccents = true, lowercase = true}
        | _ => NormNfkc

      val addSpacePrefix =
        case Gguf.getBool hdr "tokenizer.ggml.add_space_prefix" of
          SOME b => b
        | NONE => (kind = SpmBpe orelse kind = Unigram)

      val tokTypesOpt = Gguf.getIntArray hdr "tokenizer.ggml.token_type"
      val kindsOpt =
        case tokTypesOpt of
          NONE => NONE
        | SOME ts =>
            if List.length ts <> List.length tokens then
              NnError.formatError (opName, "tokenizer.ggml.token_type length mismatch")
            else
              SOME (ListPair.map (fn (s, ty) =>
                case ty of
                  3 => TokSpecial (* CONTROL *)
                | 4 => TokSpecial (* USER_DEFINED *)
                | 6 =>
                    (case parseByteToken s of
                       SOME b => TokByte b
                     | NONE => TokNormal)
                | _ =>
                    (case parseByteToken s of
                       SOME b => TokByte b
                     | NONE => TokNormal)) (tokens, ts))

      val bosId = Gguf.getInt hdr "tokenizer.ggml.bos_token_id"
      val eosId = Gguf.getInt hdr "tokenizer.ggml.eos_token_id"
      val unkId = Gguf.getInt hdr "tokenizer.ggml.unknown_token_id"
      val padId = Gguf.getInt hdr "tokenizer.ggml.padding_token_id"
      val addBos = Option.getOpt (Gguf.getBool hdr "tokenizer.ggml.add_bos_token", kind = SpmBpe)
      val addEos = Option.getOpt (Gguf.getBool hdr "tokenizer.ggml.add_eos_token", false)
      val chatTmpl = Gguf.getString hdr "tokenizer.chat_template"
    in
      buildTokenizer (opName, lim, {
        kind = kind,
        pre = pre,
        norm = norm,
        addSpacePrefix = addSpacePrefix,
        byteFallback = (kind = SpmBpe orelse kind = Unigram),
        fuseUnk = (kind = Unigram),
        contPrefix = "##",
        maxWordChars = 100,
        tokens = tokens,
        scoresOpt = scoresOpt,
        kindsOpt = kindsOpt,
        mergesList = merges,
        addedTokens = [],
        bosId = bosId,
        eosId = eosId,
        padId = padId,
        unkId = unkId,
        addBos = addBos,
        addEos = addEos,
        chatTmpl = chatTmpl
      })
    end

  (* ---- HuggingFace tokenizer.json Loader ---- *)

  fun jsonStrField (k : string, v : Json.value) : string option =
    Option.mapPartial Json.toStringVal (Json.getField (k, v))

  fun jsonBoolField (k : string, v : Json.value) : bool option =
    Option.mapPartial Json.toBool (Json.getField (k, v))

  fun jsonIntField (k : string, v : Json.value) : int option =
    Option.mapPartial Json.toInt (Json.getField (k, v))

  fun parseHfNorm (v : Json.value) : norm_kind =
    case Json.isNull v of
      true => NormNone
    | false =>
        (case jsonStrField ("type", v) of
           SOME "NFC" => NormNfc
         | SOME "NFKC" => NormNfkc
         | SOME "Lowercase" => NormLowerNfkc
         | SOME "BertNormalizer" =>
             NormBert {
               cleanText = Option.getOpt (jsonBoolField ("clean_text", v), true),
               handleChinese = Option.getOpt (jsonBoolField ("handle_chinese_chars", v), true),
               stripAccents = Option.getOpt (jsonBoolField ("strip_accents", v),
                                Option.getOpt (jsonBoolField ("lowercase", v), true)),
               lowercase = Option.getOpt (jsonBoolField ("lowercase", v), true)
             }
         | SOME "Sequence" =>
             (case Option.mapPartial Json.toArray (Json.getField ("normalizers", v)) of
                SOME ns =>
                  let
                    val parsed = List.map parseHfNorm ns
                    fun pick [] = NormNone
                      | pick (NormBert b :: _) = NormBert b
                      | pick (NormLowerNfkc :: _) = NormLowerNfkc
                      | pick (NormNfkc :: _) = NormNfkc
                      | pick (NormNfc :: rest) = (case pick rest of NormNone => NormNfc | x => x)
                      | pick (_ :: rest) = pick rest
                  in
                    pick parsed
                  end
              | NONE => NormNone)
         | _ => NormNone)

  fun parseHfPre (v : Json.value) : pre_kind * bool =
    if Json.isNull v then (PreNone, false)
    else
      case jsonStrField ("type", v) of
        SOME "ByteLevel" => (PreLlama3, false)
      | SOME "Metaspace" =>
          let
            val prep = Option.getOpt (jsonStrField ("prepend_scheme", v),
                         if Option.getOpt (jsonBoolField ("add_prefix_space", v), true)
                         then "always" else "never")
          in
            (PreMetaspace, prep <> "never")
          end
      | SOME "BertPreTokenizer" => (PreBert, false)
      | SOME "Whitespace" => (PreWhitespace, false)
      | SOME "Sequence" =>
          (case Option.mapPartial Json.toArray (Json.getField ("pretokenizers", v)) of
             SOME ps =>
               let
                 fun scan ([], curPre, curAdd) = (curPre, curAdd)
                   | scan (p :: rest, curPre, curAdd) =
                       let val (pk, ad) = parseHfPre p
                       in
                         case pk of
                           PreNone => scan (rest, curPre, curAdd orelse ad)
                         | _ => scan (rest, pk, curAdd orelse ad)
                       end
               in
                 scan (ps, PreNone, false)
               end
           | NONE => (PreNone, false))
      | _ => (PreLlama3, false)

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
            if String.isSubstring "limit" msg orelse String.isSubstring "depth" msg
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

      val norm =
        case Json.getField ("normalizer", root) of
          SOME nv => parseHfNorm nv
        | NONE => NormNone
      val (pre0, preAddSpace) =
        case Json.getField ("pre_tokenizer", root) of
          SOME pv => parseHfPre pv
        | NONE => (PreNone, false)

      val addedList : added_tok list =
        case Option.mapPartial Json.toArray (Json.getField ("added_tokens", root)) of
          NONE => []
        | SOME items =>
            List.map (fn av =>
              let
                val tid =
                  case jsonIntField ("id", av) of
                    SOME i => i
                  | NONE => NnError.formatError (opName, "added_token missing integer 'id'")
                val content =
                  case jsonStrField ("content", av) of
                    SOME c => c
                  | NONE => NnError.formatError (opName, "added_token missing string 'content'")
              in
                {
                  id = tid,
                  content = content,
                  lstrip = Option.getOpt (jsonBoolField ("lstrip", av), false),
                  rstrip = Option.getOpt (jsonBoolField ("rstrip", av), false),
                  singleWord = Option.getOpt (jsonBoolField ("single_word", av), false),
                  special = Option.getOpt (jsonBoolField ("special", av), false)
                }
              end) items

      (* Parse vocab depending on model type *)
      val (kind, baseVocabPairs, scoresOpt, mergesList, unkTokStrOpt, unkIdOpt, contPref, maxWC, bfOpt) =
        case modelTypeStr of
          "BPE" =>
            let
              val vocabObj =
                case Json.getField ("vocab", modelObj) of
                  SOME vo => vo
                | NONE => NnError.formatError (opName, "BPE model missing 'vocab'")
              val members =
                case Json.toObject vocabObj of
                  SOME ms => ms
                | NONE => NnError.formatError (opName, "BPE 'vocab' must be a JSON object")
              val () =
                if List.length members > #maxTokens lim then
                  NnError.limitError (opName, "BPE vocab size exceeds maxTokens")
                else ()
              val pairs =
                List.map (fn (k, v) =>
                  case Json.toInt v of
                    SOME id => (k, id)
                  | NONE => NnError.formatError (opName, "BPE vocab ID for '" ^ k ^ "' must be integer")) members
              val mergesArr =
                case Option.mapPartial Json.toArray (Json.getField ("merges", modelObj)) of
                  SOME ms => ms
                | NONE => []
              val () =
                if List.length mergesArr > #maxMerges lim then
                  NnError.limitError (opName, "BPE merges count exceeds maxMerges")
                else ()
              val merges =
                List.map (fn mv =>
                  case Json.toStringVal mv of
                    SOME line => splitMergeLine (opName, line)
                  | NONE =>
                      (case Json.toArray mv of
                         SOME [a, b] =>
                           (case (Json.toStringVal a, Json.toStringVal b) of
                              (SOME s1, SOME s2) => (s1, s2)
                            | _ => NnError.formatError (opName, "BPE merge pair elements must be strings"))
                       | _ => NnError.formatError (opName, "BPE merge entry must be string or 2-array"))) mergesArr
              val bf = Option.getOpt (jsonBoolField ("byte_fallback", modelObj), false)
              val knd = if pre0 = PreMetaspace orelse bf then SpmBpe else ByteBpe
            in
              (knd, pairs, NONE, merges, jsonStrField ("unk_token", modelObj), NONE, "##", 100, bf)
            end
        | "Unigram" =>
            let
              val vocabArr =
                case Option.mapPartial Json.toArray (Json.getField ("vocab", modelObj)) of
                  SOME vs => vs
                | NONE => NnError.formatError (opName, "Unigram model missing 'vocab' array")
              val () =
                if List.length vocabArr > #maxTokens lim then
                  NnError.limitError (opName, "Unigram vocab size exceeds maxTokens")
                else ()
              fun parseUnigram ([], i, vpAcc, scAcc) = (List.rev vpAcc, List.rev scAcc)
                | parseUnigram (entry :: rest, i, vpAcc, scAcc) =
                    (case Json.toArray entry of
                       SOME [tv, sv] =>
                         (case (Json.toStringVal tv, Json.toReal sv) of
                            (SOME tokStr, SOME sc) =>
                              parseUnigram (rest, i + 1, (tokStr, i) :: vpAcc, sc :: scAcc)
                          | _ => NnError.formatError (opName, "Unigram vocab entry must be [string, number]"))
                     | _ => NnError.formatError (opName, "Unigram vocab entry must be [string, number]"))
              val (pairs, scs) = parseUnigram (vocabArr, 0, [], [])
              val bf = Option.getOpt (jsonBoolField ("byte_fallback", modelObj), false)
            in
              (Unigram, pairs, SOME scs, [], NONE, jsonIntField ("unk_id", modelObj), "##", 100, bf)
            end
        | "WordPiece" =>
            let
              val vocabObj =
                case Json.getField ("vocab", modelObj) of
                  SOME vo => vo
                | NONE => NnError.formatError (opName, "WordPiece model missing 'vocab'")
              val members =
                case Json.toObject vocabObj of
                  SOME ms => ms
                | NONE => NnError.formatError (opName, "WordPiece 'vocab' must be a JSON object")
              val () =
                if List.length members > #maxTokens lim then
                  NnError.limitError (opName, "WordPiece vocab size exceeds maxTokens")
                else ()
              val pairs =
                List.map (fn (k, v) =>
                  case Json.toInt v of
                    SOME id => (k, id)
                  | NONE => NnError.formatError (opName, "WordPiece vocab ID must be integer")) members
              val cp = Option.getOpt (jsonStrField ("continuing_subword_prefix", modelObj), "##")
              val mw = Option.getOpt (jsonIntField ("max_input_chars_per_word", modelObj), 100)
            in
              (WordPiece, pairs, NONE, [], jsonStrField ("unk_token", modelObj), NONE, cp, mw, false)
            end
        | _ => NnError.unsupportedError (opName, "unsupported HF tokenizer model type '" ^ modelTypeStr ^ "'")

      (* Merge baseVocabPairs and addedList into dense 0..maxId array *)
      val maxId =
        let
          val m1 = List.foldl (fn ((_, id), mx) => Int.max (mx, id)) ~1 baseVocabPairs
          val m2 = List.foldl (fn (at, mx) => Int.max (mx, #id at)) m1 addedList
        in
          m2
        end
      val totalSize = maxId + 1
      val () =
        if totalSize <= 0 then NnError.formatError (opName, "empty tokenizer vocabulary")
        else if totalSize > #maxTokens lim then
          NnError.limitError (opName,
            "vocabulary size " ^ Int.toString totalSize ^ " exceeds maxTokens "
            ^ Int.toString (#maxTokens lim))
        else ()

      val tokArr = Array.array (totalSize, "")
      val kindArr = Array.array (totalSize, TokNormal)
      val () =
        List.app (fn (s, id) =>
          if id < 0 orelse id >= totalSize then
            NnError.formatError (opName, "vocab token ID out of bounds")
          else
            (Array.update (tokArr, id, s);
             case parseByteToken s of
               SOME b => Array.update (kindArr, id, TokByte b)
             | NONE => ())) baseVocabPairs
      val () =
        List.app (fn at =>
          let val id = #id at
          in
            if id < 0 orelse id >= totalSize then
              NnError.formatError (opName, "added_token ID out of bounds")
            else
              (Array.update (tokArr, id, #content at);
               if #special at then Array.update (kindArr, id, TokSpecial) else ())
          end) addedList

      val scoresFullOpt =
        case scoresOpt of
          NONE => NONE
        | SOME scs =>
            let
              val arr = Array.array (totalSize, 0.0)
              fun fill (_, []) = ()
                | fill (i, s :: rest) = (Array.update (arr, i, s); fill (i + 1, rest))
              val () = fill (0, scs)
            in
              SOME (Array.foldr (op ::) [] arr)
            end

      val tokens = Array.foldr (op ::) [] tokArr
      val kinds = Array.foldr (op ::) [] kindArr

      fun findFirstId [] = NONE
        | findFirstId (name :: rest) =
            (case List.find (fn at => #content at = name) addedList of
               SOME at => SOME (#id at)
             | NONE =>
                 (case List.find (fn (s, _) => s = name) baseVocabPairs of
                    SOME (_, id) => SOME id
                  | NONE => findFirstId rest))

      val bosId = findFirstId ["<s>", "<bos>", "<|begin_of_text|>", "<|startoftext|>", "[CLS]"]
      val eosId = findFirstId ["</s>", "<eos>", "<|end_of_text|>", "<|endoftext|>", "<|im_end|>", "[SEP]"]
      val padId = findFirstId ["<pad>", "[PAD]", "<|finetune_right_pad_id|>"]
      val unkId =
        case unkIdOpt of
          SOME _ => unkIdOpt
        | NONE =>
            case unkTokStrOpt of
              SOME u => findFirstId [u]
            | NONE => findFirstId ["<unk>", "[UNK]"]

      val pre =
        case (kind, pre0) of
          (ByteBpe, PreNone) => PreLlama3
        | (WordPiece, PreNone) => PreBert
        | _ => pre0
      val normFinal =
        case (kind, norm) of
          (Unigram, NormNone) => NormNfkc
        | (WordPiece, NormNone) => NormBert {cleanText = true, handleChinese = true, stripAccents = true, lowercase = true}
        | _ => norm
      val addSpace =
        if kind = SpmBpe orelse kind = Unigram then
          (if pre0 = PreMetaspace then preAddSpace else true)
        else false
    in
      buildTokenizer (opName, lim, {
        kind = kind,
        pre = pre,
        norm = normFinal,
        addSpacePrefix = addSpace,
        byteFallback = bfOpt,
        fuseUnk = (kind = Unigram),
        contPrefix = contPref,
        maxWordChars = maxWC,
        tokens = tokens,
        scoresOpt = scoresFullOpt,
        kindsOpt = SOME kinds,
        mergesList = mergesList,
        addedTokens = addedList,
        bosId = bosId,
        eosId = eosId,
        padId = padId,
        unkId = unkId,
        addBos = (kind = SpmBpe orelse kind = Unigram),
        addEos = false,
        chatTmpl = jsonStrField ("chat_template", root)
      })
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

  (* ---- Accessors ---- *)

  fun modelKind (t : t) : model_kind = #kind t
  fun vocabSize (t : t) : int = Vector.length (#vocab t)
  fun bosId (t : t) : int option = #bosId t
  fun eosId (t : t) : int option = #eosId t
  fun padId (t : t) : int option = #padId t
  fun unkId (t : t) : int option = #unkId t
  fun addBosDefault (t : t) : bool = #addBos t
  fun addEosDefault (t : t) : bool = #addEos t
  fun chatTemplate (t : t) : string option = #chatTmpl t

  fun idToToken (t : t) (id : int) : string option =
    if id < 0 orelse id >= Vector.length (#vocab t) then NONE
    else SOME (Vector.sub (#vocab t, id))

  fun tokenToId (t : t) (s : string) : int option =
    StringTable.find (#tokMap t, s)

  fun isSpecialToken (t : t) (id : int) : bool =
    if id < 0 orelse id >= Vector.length (#tokKinds t) then false
    else
      case Vector.sub (#tokKinds t, id) of
        TokSpecial => true
      | _ => false
end

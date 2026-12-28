(* Classical ASR decoders and language models: Sakoe-Chiba banded DTW, ARPA
   n-gram backoff LM, HMM-GMM Viterbi and token-passing beam search, and CTC
   greedy and prefix beam search with LM shallow fusion.

   Implements: SPEECH_ASR *)
structure SpeechAsr :> SPEECH_ASR =
struct
  val negInf = ~1.0e30
  val negInfThresh = ~1.0e20
  val ln10 = Math.ln 10.0
  val ln2Pi = Math.ln (2.0 * Math.pi)

  fun failAudio (msg : string) : 'a = SpeechError.fail (SpeechError.AudioFormat, msg)
  fun failModel (msg : string) : 'a = SpeechError.fail (SpeechError.ModelFormat, msg)
  fun failDecode (msg : string) : 'a = SpeechError.fail (SpeechError.Decode, msg)

  fun logAddExp (a : real, b : real) : real =
    if a <= negInfThresh then b
    else if b <= negInfThresh then a
    else
      let val m = Real.max (a, b)
      in m + Math.ln (1.0 + Math.exp (~(Real.abs (a - b)))) end

  fun sanitizeLogProb (msg : string, x : real) : real =
    if Real.isNan x orelse Real.== (x, Real.posInf) then failModel (msg ^ " must not be NaN or +inf")
    else if x <= negInfThresh then negInf
    else x

  (* ---- Sakoe-Chiba Banded DTW ---- *)

  type dtw_options = {
    bandWidth : int option
  }

  type dtw_alignment = {
    distance : real,
    normalizedDistance : real,
    path : (int * int) list
  }

  type dtw_result = {
    label : string,
    distance : real,
    scores : (string * real) list
  }

  val defaultDtwOptions : dtw_options = {
    bandWidth = NONE
  }

  fun extractFeatureMatrix (name : string, m : real Tensor.t) : int * int * RealVector.vector =
    case Tensor.shape m of
      [d, t] =>
        if d <= 0 orelse t <= 0 then
          failAudio (name ^ ": feature matrix dimensions must be positive")
        else
          let
            val () = SpeechLimits.checkCap ("audioFrames", #maxAudioFrames SpeechLimits.default, t)
            val vec = Tensor.toRealVector (Tensor.contiguous m)
            val () =
              RealVector.app (fn x =>
                if not (Real.isFinite x) then
                  failAudio (name ^ ": feature matrix contains non-finite value")
                else ()) vec
          in
            (d, t, vec)
          end
    | _ => failAudio (name ^ ": expected 2-D [nFeatures, nFrames] feature matrix")

  fun dtwCore (opts : dtw_options, a : real Tensor.t, b : real Tensor.t, wantPath : bool) : dtw_alignment =
    let
      val (d1, t1, va) = extractFeatureMatrix ("dtw", a)
      val (d2, t2, vb) = extractFeatureMatrix ("dtw", b)
      val () =
        if d1 <> d2 then
          failAudio ("dtw: feature dimension mismatch (" ^ Int.toString d1 ^ " vs " ^ Int.toString d2 ^ ")")
        else ()
      val () = SpeechLimits.checkCapInf ("dtwCells", IntInf.fromInt (#maxAudioFrames SpeechLimits.default),
        IntInf.* (IntInf.fromInt t1, IntInf.fromInt t2))
      val bandOpt =
        case #bandWidth opts of
          NONE => NONE
        | SOME w =>
            if w < 0 then failAudio ("dtw: bandWidth must be >= 0, got " ^ Int.toString w)
            else if w = 0 then SOME 0
            else
              let
                val minT = Int.min (t1, t2)
                val maxT = Int.max (t1, t2)
                val minReach = (maxT + minT - 1) div (2 * minT) + 1
              in
                SOME (Int.max (w, minReach))
              end

      fun frameDist (i : int, j : int) : real =
        let
          fun loop (k, acc) =
            if k >= d1 then Math.sqrt acc
            else
              let
                val da = RealVector.sub (va, k * t1 + i) - RealVector.sub (vb, k * t2 + j)
              in
                loop (k + 1, acc + da * da)
              end
        in
          loop (0, 0.0)
        end

      fun colBounds (i : int) : int * int =
        case bandOpt of
          NONE => (0, t2 - 1)
        | SOME w =>
            if t1 <= 1 then (0, t2 - 1)
            else
              let
                val jCenter = Real.round (Real.fromInt i * Real.fromInt (t2 - 1) / Real.fromInt (t1 - 1))
                val lo = Int.max (0, jCenter - w)
                val hi = Int.min (t2 - 1, jCenter + w)
              in
                (lo, hi)
              end

      val inf = 1.0e300
      val (total, path) =
        if not wantPath then
          let
            val prevRow = RealArray.array (t2, inf)
            val currRow = RealArray.array (t2, inf)
            fun fillRow i =
              if i >= t1 then ()
              else
                let
                  val (jLo, jHi) = colBounds i
                  val () = RealArray.modify (fn _ => inf) currRow
                  fun fillCol j =
                    if j > jHi then ()
                    else
                      let
                        val cost = frameDist (i, j)
                        val bestPrev =
                          if i = 0 andalso j = 0 then 0.0
                          else
                            let
                              val diag = if i > 0 andalso j > 0 then RealArray.sub (prevRow, j - 1) else inf
                              val up   = if i > 0 then RealArray.sub (prevRow, j) else inf
                              val left = if j > 0 then RealArray.sub (currRow, j - 1) else inf
                            in
                              Real.min (diag, Real.min (up, left))
                            end
                      in
                        if bestPrev < inf * 0.5 then
                          RealArray.update (currRow, j, cost + bestPrev)
                        else ();
                        fillCol (j + 1)
                      end
                in
                  fillCol jLo;
                  RealArray.copy {src = currRow, dst = prevRow, di = 0};
                  fillRow (i + 1)
                end
            val () = fillRow 0
            val tot = RealArray.sub (prevRow, t2 - 1)
            val () =
              if not (Real.isFinite tot) orelse tot >= inf * 0.5 then
                failAudio "dtw: Sakoe-Chiba bandWidth is too narrow to align sequences"
              else ()
          in
            (tot, [])
          end
        else
          let
            val dp = RealArray.array (t1 * t2, inf)
            (* bt: ~1 = unreachable, 0 = diag (i-1, j-1), 1 = up (i-1, j), 2 = left (i, j-1) *)
            val bt = Array.array (t1 * t2, ~1)

            fun fillRow i =
              if i >= t1 then ()
              else
                let
                  val (jLo, jHi) = colBounds i
                  val rowOff = i * t2
                  fun fillCol j =
                    if j > jHi then ()
                    else
                      let
                        val cost = frameDist (i, j)
                        val (bestPrev, dir) =
                          if i = 0 andalso j = 0 then (0.0, 0)
                          else
                            let
                              val diag = if i > 0 andalso j > 0 then RealArray.sub (dp, (i - 1) * t2 + (j - 1)) else inf
                              val up   = if i > 0 then RealArray.sub (dp, (i - 1) * t2 + j) else inf
                              val left = if j > 0 then RealArray.sub (dp, rowOff + (j - 1)) else inf
                            in
                              if diag <= up andalso diag <= left then (diag, 0)
                              else if up <= left then (up, 1)
                              else (left, 2)
                            end
                      in
                        if bestPrev < inf * 0.5 then (
                          RealArray.update (dp, rowOff + j, cost + bestPrev);
                          Array.update (bt, rowOff + j, dir)
                        ) else ();
                        fillCol (j + 1)
                      end
                in
                  fillCol jLo;
                  fillRow (i + 1)
                end
            val () = fillRow 0
            val tot = RealArray.sub (dp, (t1 - 1) * t2 + (t2 - 1))
            val () =
              if not (Real.isFinite tot) orelse tot >= inf * 0.5 then
                failAudio "dtw: Sakoe-Chiba bandWidth is too narrow to align sequences"
              else ()

            fun trace (i, j, acc) =
              let val acc' = (i, j) :: acc
              in
                if i = 0 andalso j = 0 then acc'
                else
                  case Array.sub (bt, i * t2 + j) of
                    0 => trace (i - 1, j - 1, acc')
                  | 1 => trace (i - 1, j, acc')
                  | 2 => trace (i, j - 1, acc')
                  | _ => acc'
              end
          in
            (tot, trace (t1 - 1, t2 - 1, []))
          end
      val norm = total / Real.fromInt (t1 + t2)
    in
      {distance = total, normalizedDistance = norm, path = path}
    end

  fun dtwDistance (opts : dtw_options) ((a, b) : real Tensor.t * real Tensor.t) : real =
    #distance (dtwCore (opts, a, b, false))

  fun dtwAlign (opts : dtw_options) ((a, b) : real Tensor.t * real Tensor.t) : dtw_alignment =
    dtwCore (opts, a, b, true)

  fun recognizeDtw (opts : dtw_options) (templates : (string * real Tensor.t) list) (query : real Tensor.t) : dtw_result =
    if null templates then failModel "recognizeDtw: templates list must be non-empty"
    else
      let
        val scored = List.map (fn (lbl, tmpl) =>
          (lbl, #normalizedDistance (dtwCore (opts, query, tmpl, false)))) templates
        val sorted = ListSort.sort (fn ((_, d1), (_, d2)) => Real.compare (d1, d2)) scored
        val (bestLbl, bestDist) = hd sorted
      in
        {label = bestLbl, distance = bestDist, scores = sorted}
      end

  (* ---- ARPA Backoff N-Gram Language Model ---- *)

  type arpa_lm = {
    maxOrder : int,
    counts : int list,
    wordToId : int StringTable.table,
    unkId : int option,
    unigrams : (real * real) vector,
    ngrams : (real * real) StringTable.table vector
  }

  fun isSpaceChar (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trim (s : string) : string =
    let
      val ss = Substring.full s
      val ss1 = Substring.dropl isSpaceChar ss
      val ss2 = Substring.dropr isSpaceChar ss1
    in
      Substring.string ss2
    end

  fun encodeIntKey (ids : int list) : string =
    let
      val buf = CharBuf.new (4 * List.length ids)
      fun pushInt x =
        let
          val w = Word32.fromInt x
        in
          CharBuf.pushChar (buf, Char.chr (Word32.toInt (Word32.andb (w, 0wxFF))));
          CharBuf.pushChar (buf, Char.chr (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
          CharBuf.pushChar (buf, Char.chr (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
          CharBuf.pushChar (buf, Char.chr (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))))
        end
    in
      List.app pushInt ids;
      CharBuf.toString buf
    end

  fun stripBom (s : string) : string =
    if String.size s >= 3
       andalso String.sub (s, 0) = #"\239"
       andalso String.sub (s, 1) = #"\187"
       andalso String.sub (s, 2) = #"\191"
    then String.extract (s, 3, NONE)
    else s

  fun parseNonNegIntStrict (s : string) : int option =
    let
      val t = trim s
      val n = String.size t
      fun allDig i =
        if i >= n then true
        else Char.isDigit (String.sub (t, i)) andalso allDig (i + 1)
    in
      if n = 0 orelse not (allDig 0) then NONE
      else (Int.fromString t handle Overflow => NONE)
    end

  fun parseArpaFloat (label : string, tok : string) : real =
    let
      val t = trim tok
      val low = String.map Char.toLower t
    in
      if low = "-inf" orelse low = "~inf" then ~99.0
      else
        let
          val n = String.size t
          fun scanDigits i =
            if i < n andalso Char.isDigit (String.sub (t, i)) then scanDigits (i + 1) else i
          val (neg, i1) =
            if n > 0 andalso (String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"~") then (true, 1)
            else if n > 0 andalso String.sub (t, 0) = #"+" then (false, 1)
            else (false, 0)
          val i2 = scanDigits i1
          val intCount = i2 - i1
          val (hasDot, i3, fracStart, fracCount) =
            if i2 < n andalso String.sub (t, i2) = #"." then
              let val j = scanDigits (i2 + 1)
              in (true, j, i2 + 1, j - (i2 + 1)) end
            else (false, i2, i2, 0)
          val () =
            if intCount + fracCount = 0 then failModel ("invalid ARPA " ^ label ^ ": " ^ tok)
            else ()
          val (expOk, iEnd, expStr) =
            if i3 < n andalso (String.sub (t, i3) = #"e" orelse String.sub (t, i3) = #"E") then
              let
                val (eNeg, i4) =
                  if i3 + 1 < n andalso (String.sub (t, i3 + 1) = #"-" orelse String.sub (t, i3 + 1) = #"~") then (true, i3 + 2)
                  else if i3 + 1 < n andalso String.sub (t, i3 + 1) = #"+" then (false, i3 + 2)
                  else (false, i3 + 1)
                val i5 = scanDigits i4
              in
                if i5 > i4 then
                  (true, i5, "e" ^ (if eNeg then "~" else "") ^ String.substring (t, i4, i5 - i4))
                else (false, i5, "")
              end
            else (true, i3, "")
          val () =
            if not expOk orelse iEnd <> n then failModel ("invalid ARPA " ^ label ^ ": " ^ tok)
            else ()
          val intPart = if intCount > 0 then String.substring (t, i1, intCount) else "0"
          val fracPart =
            if hasDot andalso fracCount > 0 then "." ^ String.substring (t, fracStart, fracCount)
            else ""
          val norm = (if neg then "~" else "") ^ intPart ^ fracPart ^ expStr
        in
          case Real.fromString norm of
            SOME v =>
              if Real.isFinite v then v
              else failModel ("non-finite ARPA " ^ label ^ ": " ^ tok)
          | NONE => failModel ("invalid ARPA " ^ label ^ ": " ^ tok)
        end
    end

  fun parseGramHeader (line : string) : int option =
    let
      val t = trim line
      val n = String.size t
    in
      if n >= 9 andalso String.isPrefix "\\" t andalso String.isSuffix "-grams:" t then
        let val numStr = String.substring (t, 1, n - 8)
        in
          case parseNonNegIntStrict numStr of
            SOME k => if k >= 1 andalso k <= 16 then SOME k else failModel ("ARPA n-gram order out of range: " ^ numStr)
          | NONE => failModel ("invalid ARPA n-gram section header: " ^ t)
        end
      else NONE
    end

  fun loadArpaStringWithLimits (lim : SpeechLimits.t) (raw : string) : arpa_lm =
    let
      val () = SpeechLimits.validate lim
      val () = SpeechLimits.checkCapInf ("arpaBytes", #maxModelBytes lim, IntInf.fromInt (String.size raw))
      val maxInt31 =
        case Int.maxInt of
          SOME m => Int.min (m, 1073741823)
        | NONE => 1073741823
      val ngramsCapInf = IntInf.div (#maxModelBytes lim, IntInf.fromInt 16)
      val maxNgrams =
        Int.max (1,
          if IntInf.> (ngramsCapInf, IntInf.fromInt maxInt31) then maxInt31
          else IntInf.toInt ngramsCapInf)
      val lines = String.fields (fn c => c = #"\n") (stripBom raw)

      val wordToId : int StringTable.table = StringTable.new 64
      val nextId = ref 0
      val unigramVec : (real * real) DynArray.t = DynArray.new (64, (~99.0, 0.0))
      fun internWord (w : string) : int =
        case StringTable.find (wordToId, w) of
          SOME id => id
        | NONE =>
            let val id = !nextId
            in
              nextId := id + 1;
              StringTable.insert (wordToId, w, id);
              DynArray.push (unigramVec, (~99.0, 0.0));
              id
            end

      fun splitDataHeader [] = failModel "missing \\data\\ section in ARPA LM"
        | splitDataHeader (ln :: rest) =
            if trim ln = "\\data\\" then rest
            else if trim ln = "" then splitDataHeader rest
            else splitDataHeader rest

      val afterData = splitDataHeader lines

      fun parseCounts ([], acc) = (acc, [])
        | parseCounts (ln :: rest, acc) =
            let val t = trim ln
            in
              if t = "" then parseCounts (rest, acc)
              else if String.isPrefix "\\" t then (acc, ln :: rest)
              else if String.isPrefix "ngram " t then
                let
                  val eqPart = String.extract (t, 6, NONE)
                in
                  case String.fields (fn c => c = #"=") eqPart of
                    [ordStr, cntStr] =>
                      (case parseNonNegIntStrict ordStr of
                        SOME ord =>
                          let
                            val () =
                              if ord < 1 orelse ord > 16 then
                                failModel ("ARPA order out of range (1..16): " ^ ordStr)
                              else ()
                            val cntStrT = trim cntStr
                            val cntInf =
                              if cntStrT <> "" andalso CharVector.all Char.isDigit cntStrT then
                                case IntInf.fromString cntStrT of
                                  SOME v => v
                                | NONE => failModel ("malformed ARPA ngram count line: " ^ t)
                              else failModel ("malformed ARPA ngram count line: " ^ t)
                            val () = SpeechLimits.checkCapInf ("arpaNgramCount", IntInf.fromInt maxNgrams, cntInf)
                          in
                            parseCounts (rest, (ord, IntInf.toInt cntInf) :: acc)
                          end
                      | NONE => failModel ("malformed ARPA ngram count line: " ^ t))
                  | _ => failModel ("malformed ARPA ngram count line: " ^ t)
                end
              else failModel ("unexpected line in ARPA \\data\\ section: " ^ t)
            end

      val (ordCounts, bodyLines) = parseCounts (afterData, [])
      val () = if null ordCounts then failModel "ARPA \\data\\ declared zero n-gram orders" else ()
      val maxOrder = List.foldl (fn ((ord, _), mx) => Int.max (ord, mx)) 0 ordCounts
      val totalDeclaredInf =
        List.foldl (fn ((_, cnt), acc) => IntInf.+ (acc, IntInf.fromInt cnt)) (IntInf.fromInt 0) ordCounts
      val () = SpeechLimits.checkCapInf ("arpaTotalNgrams", IntInf.fromInt maxNgrams, totalDeclaredInf)
      val countsArr = Array.array (maxOrder, 0)
      val () = List.app (fn (ord, cnt) => Array.update (countsArr, ord - 1, cnt)) ordCounts

      val higherTables =
        Vector.tabulate (Int.max (0, maxOrder - 1), fn i =>
          let val cap = Int.max (16, Int.min (65536, Array.sub (countsArr, i + 1) * 2))
          in StringTable.new cap end)

      val seenEnd = ref false
      val totalParsed = ref 0

      fun parseBody (curOrder : int, [] : string list) = ()
        | parseBody (curOrder, ln :: rest) =
            let val t = trim ln
            in
              if t = "" then parseBody (curOrder, rest)
              else if t = "\\end\\" then seenEnd := true
              else
                case parseGramHeader t of
                  SOME ord =>
                    if ord > maxOrder then
                      failModel ("ARPA section \\" ^ Int.toString ord ^ "-grams: exceeds max declared order")
                    else
                      parseBody (ord, rest)
                | NONE =>
                    if curOrder <= 0 then
                      failModel ("ARPA entry found before \\1-grams: section: " ^ t)
                    else
                      let
                        val () = totalParsed := !totalParsed + 1
                        val () = SpeechLimits.checkCap ("arpaParsedEntries", maxNgrams, !totalParsed)
                        val toks = String.tokens isSpaceChar t
                      in
                        if List.length toks < curOrder + 1 orelse List.length toks > curOrder + 2 then
                          failModel ("invalid ARPA " ^ Int.toString curOrder ^ "-gram line: " ^ t)
                        else
                          let
                            val probStr = hd toks
                            val prob = parseArpaFloat ("prob", probStr)
                            val rem = tl toks
                            fun splitWords (0, xs, acc) = (List.rev acc, xs)
                              | splitWords (k, x :: xs, acc) = splitWords (k - 1, xs, x :: acc)
                              | splitWords _ = ([], [])
                            val (words, bowList) = splitWords (curOrder, rem, [])
                            val bow =
                              case bowList of
                                [] => 0.0
                              | [b] => parseArpaFloat ("bow", b)
                              | _ => failModel ("unexpected trailing tokens in ARPA line: " ^ t)
                          in
                            if curOrder = 1 then
                              let
                                val w = hd words
                                val wid = internWord w
                              in
                                DynArray.update (unigramVec, wid, (prob, bow))
                              end
                            else
                              let
                                val ids = List.map internWord words
                                val key = encodeIntKey ids
                                val tbl = Vector.sub (higherTables, curOrder - 2)
                              in
                                StringTable.insert (tbl, key, (prob, bow))
                              end;
                            parseBody (curOrder, rest)
                          end
                      end
            end

      val () = parseBody (0, bodyLines)
      val () = if not (!seenEnd) then failModel "missing \\end\\ terminator in ARPA LM" else ()
      val unkId = StringTable.find (wordToId, "<unk>")
      val unigrams =
        Vector.tabulate (DynArray.length unigramVec, fn i => DynArray.sub (unigramVec, i))
    in
      {
        maxOrder = maxOrder,
        counts = Array.foldr op :: [] countsArr,
        wordToId = wordToId,
        unkId = unkId,
        unigrams = unigrams,
        ngrams = higherTables
      }
    end

  fun loadArpaString s = loadArpaStringWithLimits SpeechLimits.default s

  fun loadArpaFileWithLimits (lim : SpeechLimits.t) (path : string) : arpa_lm =
    let
      val () = SpeechLimits.validate lim
      val text =
        FileIo.readTextBounded (#maxModelBytes lim, path)
        handle FileIo.FileTooLarge _ =>
                 SpeechError.fail (SpeechError.LimitExceeded, "ARPA file exceeds maxModelBytes: " ^ path)
             | IO.Io {name, ...} =>
                 failModel ("failed to read ARPA file: " ^ name)
    in
      loadArpaStringWithLimits lim text
    end

  fun loadArpaFile path = loadArpaFileWithLimits SpeechLimits.default path

  fun arpaOrder (lm : arpa_lm) : int = #maxOrder lm
  fun arpaCounts (lm : arpa_lm) : int list = #counts lm
  fun arpaHasWord (lm : arpa_lm) (w : string) : bool =
    Option.isSome (StringTable.find (#wordToId lm, w))

  fun mapWordId (lm : arpa_lm) (w : string) : int =
    case StringTable.find (#wordToId lm, w) of
      SOME id => id
    | NONE => Option.getOpt (#unkId lm, ~1)

  fun unigramEntry (lm : arpa_lm, wid : int) : (real * real) option =
    if wid >= 0 andalso wid < Vector.length (#unigrams lm) then
      SOME (Vector.sub (#unigrams lm, wid))
    else NONE

  fun lookupBow (lm : arpa_lm, ctxIds : int list) : real =
    case ctxIds of
      [] => 0.0
    | [w] =>
        (case unigramEntry (lm, w) of
          SOME (_, bow) => bow
        | NONE => 0.0)
    | _ =>
        let
          val m = List.length ctxIds
        in
          if m > #maxOrder lm then 0.0
          else
            let val tbl = Vector.sub (#ngrams lm, m - 2)
            in
              case StringTable.find (tbl, encodeIntKey ctxIds) of
                SOME (_, bow) => bow
              | NONE => 0.0
            end
        end

  fun scoreCondIds (lm : arpa_lm, ctxIds : int list, targetId : int) : real =
    case ctxIds of
      [] =>
        (case unigramEntry (lm, targetId) of
          SOME (p, _) => p
        | NONE => ~99.0)
    | _ :: tailCtx =>
        let
          val order = List.length ctxIds + 1
          val tbl = Vector.sub (#ngrams lm, order - 2)
          val fullKey = encodeIntKey (ctxIds @ [targetId])
        in
          case StringTable.find (tbl, fullKey) of
            SOME (p, _) => p
          | NONE => lookupBow (lm, ctxIds) + scoreCondIds (lm, tailCtx, targetId)
        end

  fun takeLast (n : int, xs : 'a list) : 'a list =
    let
      val len = List.length xs
    in
      if n <= 0 then []
      else if len <= n then xs
      else List.drop (xs, len - n)
    end

  fun scoreArpaNgram (lm : arpa_lm) (words : string list) : real =
    if null words then failDecode "scoreArpaNgram: word list must be non-empty"
    else
      let
        val ids = List.map (mapWordId lm) words
        val revIds = List.rev ids
        val targetId = hd revIds
        val rawCtx = List.rev (tl revIds)
        val ctx = takeLast (#maxOrder lm - 1, rawCtx)
      in
        scoreCondIds (lm, ctx, targetId)
      end

  fun scoreArpaSentence (lm : arpa_lm) ({addBos, addEos} : {addBos : bool, addEos : bool}) (words : string list) : real =
    let
      val initCtx = if addBos then [mapWordId lm "<s>"] else []
      val maxCtx = #maxOrder lm - 1
      fun step (w : string, (ctx, total)) =
        let
          val wid = mapWordId lm w
          val ctxTrim = takeLast (maxCtx, ctx)
          val lp = scoreCondIds (lm, ctxTrim, wid)
          val ctxNext = takeLast (maxCtx, ctxTrim @ [wid])
        in
          (ctxNext, total + lp)
        end
      val (ctx1, sum1) = List.foldl step (initCtx, 0.0) words
    in
      if addEos then #2 (step ("</s>", (ctx1, sum1)))
      else sum1
    end

  fun arpaPerplexity (lm : arpa_lm) ({addBos, addEos} : {addBos : bool, addEos : bool}) (words : string list) : real =
    let
      val nScored = List.length words + (if addEos then 1 else 0)
      val () = if nScored <= 0 then failDecode "arpaPerplexity: zero scored words" else ()
      val totalLog10 = scoreArpaSentence lm {addBos = addBos, addEos = addEos} words
      val avgNegLog10 = ~totalLog10 / Real.fromInt nScored
    in
      Math.pow (10.0, avgNegLog10)
    end

  (* ---- HMM-GMM Acoustic Model & Viterbi / Token-Passing Beam Decoder ---- *)

  type gmm = {
    dim : int,
    nComp : int,
    logConsts : RealVector.vector,
    means : RealVector.vector,
    invVars : RealVector.vector
  }

  type word_hmm = {
    label : string,
    states : gmm vector,
    initLogProbs : real vector,
    transLogProbs : real Tensor.t,
    exitLogProbs : real vector
  }

  type hmm_decode_result = {
    label : string,
    logLikelihood : real,
    statePath : int vector,
    scores : (string * real) list
  }

  type hmm_word_alignment = {
    word : string,
    startFrame : int,
    endFrame : int
  }

  type hmm_beam_options = {
    beamWidth : int,
    beamThreshold : real,
    lm : arpa_lm option,
    lmWeight : real,
    wordInsertionPenalty : real
  }

  type hmm_beam_result = {
    words : string list,
    logLikelihood : real,
    alignments : hmm_word_alignment list
  }

  fun makeGmm ({weights, means, vars} : {weights : real vector, means : real Tensor.t, vars : real Tensor.t}) : gmm =
    let
      val m = Vector.length weights
      val () = if m <= 0 then failModel "makeGmm: weights must be non-empty" else ()
      val mShape = Tensor.shape means
      val vShape = Tensor.shape vars
      val (mm, d) =
        case mShape of
          [r, c] =>
            if r <> m orelse c <= 0 then
              failModel "makeGmm: means shape must be [M, D] with M = length weights, D > 0"
            else (r, c)
        | _ => failModel "makeGmm: means must be 2-D [M, D]"
      val () =
        if vShape <> [mm, d] then
          failModel "makeGmm: vars shape must match means [M, D]"
        else ()
      val wSum =
        Vector.foldl (fn (w, acc) =>
          if not (Real.isFinite w) orelse w <= 0.0 then
            failModel "makeGmm: all mixture weights must be finite and positive"
          else acc + w) 0.0 weights
      val () =
        if not (Real.isFinite wSum) orelse wSum <= 0.0 then
          failModel "makeGmm: mixture weight sum must be finite and positive"
        else ()
      val meansVec = Tensor.toRealVector (Tensor.contiguous means)
      val varsVec = Tensor.toRealVector (Tensor.contiguous vars)
      val invVars =
        RealVector.tabulate (mm * d, fn i =>
          let
            val v = RealVector.sub (varsVec, i)
            val inv = if Real.isFinite v andalso v > 0.0 then 1.0 / v else Real.posInf
          in
            if not (Real.isFinite inv) then
              failModel "makeGmm: all variances must be finite, positive, and invertible"
            else inv
          end)
      val () =
        RealVector.app (fn x =>
          if not (Real.isFinite x) then failModel "makeGmm: means must be finite" else ()) meansVec
      val dLn2Pi = Real.fromInt d * ln2Pi
      val logConsts =
        RealVector.tabulate (mm, fn comp =>
          let
            val wNorm = Vector.sub (weights, comp) / wSum
            val off = comp * d
            fun sumLogVar (k, acc) =
              if k >= d then acc
              else sumLogVar (k + 1, acc + Math.ln (RealVector.sub (varsVec, off + k)))
          in
            Math.ln wNorm - 0.5 * (dLn2Pi + sumLogVar (0, 0.0))
          end)
    in
      {
        dim = d,
        nComp = mm,
        logConsts = logConsts,
        means = meansVec,
        invVars = invVars
      }
    end

  fun gmmDim (g : gmm) : int = #dim g
  fun gmmComponents (g : gmm) : int = #nComp g

  fun scoreGmmObs (g : gmm, getX : int -> real) : real =
    let
      val d = #dim g
      val m = #nComp g
      val lcs = #logConsts g
      val means = #means g
      val invVars = #invVars g
      fun compLoop (comp, acc) =
        if comp >= m then acc
        else
          let
            val off = comp * d
            fun quad (k, q) =
              if k >= d then q
              else
                let
                  val diff = getX k - RealVector.sub (means, off + k)
                in
                  quad (k + 1, q + diff * diff * RealVector.sub (invVars, off + k))
                end
            val rawLp = RealVector.sub (lcs, comp) - 0.5 * quad (0, 0.0)
            val lp = if not (Real.isFinite rawLp) orelse rawLp <= negInfThresh then negInf else rawLp
          in
            compLoop (comp + 1, logAddExp (acc, lp))
          end
    in
      compLoop (0, negInf)
    end

  fun scoreGmm (g : gmm) (x : real vector) : real =
    if Vector.length x <> #dim g then
      failAudio ("scoreGmm: expected vector of length " ^ Int.toString (#dim g)
                 ^ ", got " ^ Int.toString (Vector.length x))
    else
      (Vector.app (fn v =>
        if not (Real.isFinite v) then failAudio "scoreGmm: observation contains non-finite value"
        else ()) x;
       scoreGmmObs (g, fn k => Vector.sub (x, k)))

  fun scoreGmmFrames (g : gmm) (feats : real Tensor.t) : real vector =
    let
      val (d, t, v) = extractFeatureMatrix ("scoreGmmFrames", feats)
      val () =
        if d <> #dim g then
          failAudio ("scoreGmmFrames: expected feature dim " ^ Int.toString (#dim g) ^ ", got " ^ Int.toString d)
        else ()
    in
      Vector.tabulate (t, fn frame =>
        scoreGmmObs (g, fn k => RealVector.sub (v, k * t + frame)))
    end

  val defaultHmmBeamOptions : hmm_beam_options = {
    beamWidth = 16,
    beamThreshold = 50.0,
    lm = NONE,
    lmWeight = 1.0,
    wordInsertionPenalty = 0.0
  }

  type validated_unit = {
    label : string,
    nStates : int,
    states : gmm vector,
    initLP : RealVector.vector,
    transLP : RealVector.vector,
    exitLP : RealVector.vector
  }

  fun validateWordUnits (units : word_hmm list, expectedDim : int) : validated_unit vector =
    if null units then failModel "HMM decoder requires non-empty unit list"
    else
      Vector.fromList (List.map (fn (u : word_hmm) =>
        let
          val s = Vector.length (#states u)
          val () = if s <= 0 then failModel ("word_hmm \"" ^ #label u ^ "\" has 0 states") else ()
          val () =
            Vector.app (fn g =>
              if gmmDim g <> expectedDim then
                failAudio ("word_hmm \"" ^ #label u ^ "\" GMM dim mismatch with features")
              else ()) (#states u)
          val () =
            if Vector.length (#initLogProbs u) <> s then
              failModel ("word_hmm \"" ^ #label u ^ "\" initLogProbs length mismatch")
            else if Tensor.shape (#transLogProbs u) <> [s, s] then
              failModel ("word_hmm \"" ^ #label u ^ "\" transLogProbs shape must be [S, S]")
            else if Vector.length (#exitLogProbs u) <> s then
              failModel ("word_hmm \"" ^ #label u ^ "\" exitLogProbs length mismatch")
            else ()
          val initLP = RealVector.tabulate (s, fn i =>
            sanitizeLogProb ("initLogProbs", Vector.sub (#initLogProbs u, i)))
          val tRaw = Tensor.toRealVector (Tensor.contiguous (#transLogProbs u))
          val transLP = RealVector.tabulate (s * s, fn i =>
            sanitizeLogProb ("transLogProbs", RealVector.sub (tRaw, i)))
          val exitLP = RealVector.tabulate (s, fn i =>
            sanitizeLogProb ("exitLogProbs", Vector.sub (#exitLogProbs u, i)))
        in
          {
            label = #label u,
            nStates = s,
            states = #states u,
            initLP = initLP,
            transLP = transLP,
            exitLP = exitLP
          }
        end) units)

  fun viterbiSingleUnit (u : validated_unit, tFrames : int, featsVec : RealVector.vector) : real * int vector =
    let
      val s = #nStates u
      val initLP = #initLP u
      val transLP = #transLP u
      val exitLP = #exitLP u
      val states = #states u

      fun emit (st : int, frame : int) : real =
        scoreGmmObs (Vector.sub (states, st), fn k => RealVector.sub (featsVec, k * tFrames + frame))

      val () = SpeechLimits.checkCapInf ("viterbiCells", IntInf.fromInt (#maxAudioFrames SpeechLimits.default),
        IntInf.* (IntInf.fromInt tFrames, IntInf.fromInt s))
      val prev = RealArray.array (s, negInf)
      val curr = RealArray.array (s, negInf)
      val bt = Array.array (tFrames * s, 0)

      fun initS st =
        if st >= s then ()
        else
          let val ilp = RealVector.sub (initLP, st)
          in
            RealArray.update (prev, st, if ilp <= negInfThresh then negInf else ilp + emit (st, 0));
            initS (st + 1)
          end
      val () = initS 0

      fun stepFrame t =
        if t >= tFrames then ()
        else
          let
            fun stepDest dst =
              if dst >= s then ()
              else
                let
                  fun bestSrc (src, bestSc, bestId) =
                    if src >= s then (bestSc, bestId)
                    else
                      let
                        val p = RealArray.sub (prev, src)
                        val tr = RealVector.sub (transLP, src * s + dst)
                        val cand = if p <= negInfThresh orelse tr <= negInfThresh then negInf else p + tr
                      in
                        if cand > bestSc then bestSrc (src + 1, cand, src)
                        else bestSrc (src + 1, bestSc, bestId)
                      end
                  val (bestSc, bestId) = bestSrc (0, negInf, 0)
                  val sc = if bestSc <= negInfThresh then negInf else bestSc + emit (dst, t)
                in
                  RealArray.update (curr, dst, sc);
                  Array.update (bt, t * s + dst, bestId);
                  stepDest (dst + 1)
                end
          in
            stepDest 0;
            RealArray.copy {src = curr, dst = prev, di = 0};
            stepFrame (t + 1)
          end
      val () = stepFrame 1

      val hasFiniteExit =
        let
          fun chk i =
            if i >= s then false
            else if RealVector.sub (exitLP, i) > negInfThresh then true
            else chk (i + 1)
        in chk 0 end

      val (bestFinal, bestState) =
        let
          fun loop (st, bSc, bId) =
            if st >= s then (bSc, bId)
            else
              let
                val ex = if hasFiniteExit then RealVector.sub (exitLP, st) else 0.0
                val p = RealArray.sub (prev, st)
                val sc = if p <= negInfThresh orelse ex <= negInfThresh then negInf else p + ex
              in
                if sc > bSc then loop (st + 1, sc, st) else loop (st + 1, bSc, bId)
              end
        in
          loop (0, negInf, 0)
        end

      val pathArr = Array.array (tFrames, bestState)
      fun trace (t, st) =
        if t <= 0 then ()
        else
          let val prevSt = Array.sub (bt, t * s + st)
          in
            Array.update (pathArr, t - 1, prevSt);
            trace (t - 1, prevSt)
          end
      val () = trace (tFrames - 1, bestState)
    in
      (bestFinal, Array.vector pathArr)
    end

  fun hmmDecode (units : word_hmm list) (feats : real Tensor.t) : hmm_decode_result =
    let
      val (d, tFrames, featsVec) = extractFeatureMatrix ("hmmDecode", feats)
      val vUnits = validateWordUnits (units, d)
      val results =
        List.tabulate (Vector.length vUnits, fn idx =>
          let
            val u = Vector.sub (vUnits, idx)
            val (ll, path) = viterbiSingleUnit (u, tFrames, featsVec)
          in
            (#label u, ll, path)
          end)
      val sorted =
        ListSort.sort (fn ((_, a, _), (_, b, _)) => Real.compare (b, a)) results
      val (bestLbl, bestLl, bestPath) = hd sorted
      val scores = List.map (fn (l, ll, _) => (l, ll)) sorted
    in
      {
        label = bestLbl,
        logLikelihood = bestLl,
        statePath = bestPath,
        scores = scores
      }
    end

  fun hmmForcedAlign (seq : word_hmm list) (feats : real Tensor.t)
      : {logLikelihood : real, alignments : hmm_word_alignment list, statePath : (string * int) vector} =
    let
      val (d, tFrames, featsVec) = extractFeatureMatrix ("hmmForcedAlign", feats)
      val vUnits = validateWordUnits (seq, d)
      val nUnits = Vector.length vUnits

      (* Flatten states across all units in seq into composite state indices 0..totalS-1. *)
      val unitOffsets = Array.array (nUnits, 0)
      val totalS =
        let
          fun loop (i, off) =
            if i >= nUnits then off
            else (Array.update (unitOffsets, i, off);
                  loop (i + 1, off + #nStates (Vector.sub (vUnits, i))))
        in loop (0, 0) end

      val () =
        if tFrames < nUnits then
          failDecode "hmmForcedAlign: fewer frames than word units in sequence"
        else ()
      val () = SpeechLimits.checkCapInf ("viterbiCells", IntInf.fromInt (#maxAudioFrames SpeechLimits.default),
        IntInf.* (IntInf.fromInt tFrames, IntInf.fromInt totalS))

      val unitOf = Array.array (totalS, 0)
      val localOf = Array.array (totalS, 0)
      val gmmOf = Array.array (totalS, Vector.sub (#states (Vector.sub (vUnits, 0)), 0))
      val () =
        let
          fun fillU i =
            if i >= nUnits then ()
            else
              let
                val u = Vector.sub (vUnits, i)
                val off = Array.sub (unitOffsets, i)
                fun fillS s =
                  if s >= #nStates u then ()
                  else
                    (Array.update (unitOf, off + s, i);
                     Array.update (localOf, off + s, s);
                     Array.update (gmmOf, off + s, Vector.sub (#states u, s));
                     fillS (s + 1))
              in
                fillS 0;
                fillU (i + 1)
              end
        in fillU 0 end

      val prev = RealArray.array (totalS, negInf)
      val curr = RealArray.array (totalS, negInf)
      val bt = Array.array (tFrames * totalS, ~1)

      (* Frame 0: only first unit u0 can start. *)
      val () =
        let
          val u0 = Vector.sub (vUnits, 0)
          fun initS s =
            if s >= #nStates u0 then ()
            else
              let val ilp = RealVector.sub (#initLP u0, s)
              in
                if ilp > negInfThresh then
                  let val e = scoreGmmObs (Array.sub (gmmOf, s), fn k => RealVector.sub (featsVec, k * tFrames))
                  in RealArray.update (prev, s, ilp + e) end
                else ();
                initS (s + 1)
              end
        in initS 0 end

      fun stepFrame t =
        if t >= tFrames then ()
        else
          let
            fun stepUnit uIdx =
              if uIdx >= nUnits then ()
              else
                let
                  val u = Vector.sub (vUnits, uIdx)
                  val sCnt = #nStates u
                  val off = Array.sub (unitOffsets, uIdx)
                  fun stepDst dstLocal =
                    if dstLocal >= sCnt then ()
                    else
                      let
                        val dstGlobal = off + dstLocal
                        val bestIntra =
                          let
                            fun loop (srcL, bSc, bId) =
                              if srcL >= sCnt then (bSc, bId)
                              else
                                let
                                  val p = RealArray.sub (prev, off + srcL)
                                  val tr = RealVector.sub (#transLP u, srcL * sCnt + dstLocal)
                                  val cand = if p <= negInfThresh orelse tr <= negInfThresh then negInf else p + tr
                                in
                                  if cand > bSc then loop (srcL + 1, cand, off + srcL)
                                  else loop (srcL + 1, bSc, bId)
                                end
                          in loop (0, negInf, ~1) end
                        val (bestSc, bestSrc) =
                          if uIdx = 0 then bestIntra
                          else
                            let
                              val ilp = RealVector.sub (#initLP u, dstLocal)
                            in
                              if ilp <= negInfThresh then bestIntra
                              else
                                let
                                  val prevU = Vector.sub (vUnits, uIdx - 1)
                                  val prevOff = Array.sub (unitOffsets, uIdx - 1)
                                  val prevSCnt = #nStates prevU
                                  fun crossLoop (srcL, bSc, bId) =
                                    if srcL >= prevSCnt then (bSc, bId)
                                    else
                                      let
                                        val p = RealArray.sub (prev, prevOff + srcL)
                                        val ex = RealVector.sub (#exitLP prevU, srcL)
                                        val cand =
                                          if p <= negInfThresh orelse ex <= negInfThresh then negInf
                                          else p + ex + ilp
                                      in
                                        if cand > bSc then crossLoop (srcL + 1, cand, prevOff + srcL)
                                        else crossLoop (srcL + 1, bSc, bId)
                                      end
                                in
                                  crossLoop (0, #1 bestIntra, #2 bestIntra)
                                end
                            end
                        val sc =
                          if bestSc <= negInfThresh then negInf
                          else
                            bestSc + scoreGmmObs (Array.sub (gmmOf, dstGlobal),
                                                  fn k => RealVector.sub (featsVec, k * tFrames + t))
                      in
                        RealArray.update (curr, dstGlobal, sc);
                        Array.update (bt, t * totalS + dstGlobal, bestSrc);
                        stepDst (dstLocal + 1)
                      end
                in
                  stepDst 0;
                  stepUnit (uIdx + 1)
                end
          in
            RealArray.modify (fn _ => negInf) curr;
            stepUnit 0;
            RealArray.copy {src = curr, dst = prev, di = 0};
            stepFrame (t + 1)
          end
      val () = stepFrame 1

      val lastIdx = nUnits - 1
      val lastU = Vector.sub (vUnits, lastIdx)
      val lastOff = Array.sub (unitOffsets, lastIdx)
      val (bestFinal, bestEndState) =
        let
          fun loop (s, bSc, bId) =
            if s >= #nStates lastU then (bSc, bId)
            else
              let
                val p = RealArray.sub (prev, lastOff + s)
                val ex = RealVector.sub (#exitLP lastU, s)
                val cand = if p <= negInfThresh orelse ex <= negInfThresh then negInf else p + ex
              in
                if cand > bSc then loop (s + 1, cand, lastOff + s)
                else loop (s + 1, bSc, bId)
              end
        in loop (0, negInf, ~1) end

      val () =
        if bestEndState < 0 orelse bestFinal <= negInfThresh then
          failDecode "hmmForcedAlign: no valid alignment reaches final word exit state"
        else ()

      val globalPath = Array.array (tFrames, bestEndState)
      fun trace (t, gs) =
        if t <= 0 then ()
        else
          let val ps = Array.sub (bt, t * totalS + gs)
          in
            if ps < 0 then failDecode "hmmForcedAlign: broken Viterbi backpointer"
            else (
              Array.update (globalPath, t - 1, ps);
              trace (t - 1, ps)
            )
          end
      val () = trace (tFrames - 1, bestEndState)

      val statePath =
        Vector.tabulate (tFrames, fn t =>
          let val gs = Array.sub (globalPath, t)
          in (#label (Vector.sub (vUnits, Array.sub (unitOf, gs))), Array.sub (localOf, gs)) end)

      fun buildAligns (t, curU, curStart, acc) =
        if t >= tFrames then
          List.rev ({word = #label (Vector.sub (vUnits, curU)), startFrame = curStart, endFrame = tFrames} :: acc)
        else
          let val u = Array.sub (unitOf, Array.sub (globalPath, t))
          in
            if u = curU then buildAligns (t + 1, curU, curStart, acc)
            else buildAligns (t + 1, u, t,
                  {word = #label (Vector.sub (vUnits, curU)), startFrame = curStart, endFrame = t} :: acc)
          end
      val alignments = buildAligns (1, Array.sub (unitOf, Array.sub (globalPath, 0)), 0, [])
    in
      {logLikelihood = bestFinal, alignments = alignments, statePath = statePath}
    end

  (* ---- Token-Passing Continuous HMM Beam Decoder ---- *)

  datatype word_bp = WordBp of {
    word : string,
    startFrame : int,
    endFrame : int,
    prev : word_bp option
  }

  type hmm_token = {
    unitIdx : int,
    stateIdx : int,
    score : real,
    history : string list,
    wordStart : int,
    bp : word_bp option
  }

  fun unwindBp (bpOpt : word_bp option) : hmm_word_alignment list =
    let
      fun loop (NONE, acc) = acc
        | loop (SOME (WordBp {word, startFrame, endFrame, prev}), acc) =
            loop (prev, {word = word, startFrame = startFrame, endFrame = endFrame} :: acc)
    in
      loop (bpOpt, [])
    end

  fun hmmBeamDecodeWithLimits (lim : SpeechLimits.t) (opts : hmm_beam_options)
      (units : word_hmm list) (feats : real Tensor.t) : hmm_beam_result =
    let
      val () = SpeechLimits.validate lim
      val () = SpeechLimits.checkCap ("beamWidth", #maxBeamWidth lim, #beamWidth opts)
      val () =
        if #beamWidth opts < 1 then failDecode "hmmBeamDecode: beamWidth must be >= 1"
        else if not (Real.isFinite (#beamThreshold opts)) orelse #beamThreshold opts <= 0.0 then
          failDecode "hmmBeamDecode: beamThreshold must be positive and finite"
        else if not (Real.isFinite (#lmWeight opts)) orelse not (Real.isFinite (#wordInsertionPenalty opts)) then
          failDecode "hmmBeamDecode: lmWeight and wordInsertionPenalty must be finite"
        else ()
      val (d, tFrames, featsVec) = extractFeatureMatrix ("hmmBeamDecode", feats)
      val () = SpeechLimits.checkCap ("audioFrames", #maxAudioFrames lim, tFrames)
      val vUnits = validateWordUnits (units, d)
      val nUnits = Vector.length vUnits
      val beamW = #beamWidth opts
      val beamThresh = #beamThreshold opts
      val lmOpt = #lm opts
      val lmW = #lmWeight opts
      val wip = #wordInsertionPenalty opts
      val maxCtx =
        case lmOpt of
          NONE => 0
        | SOME lm => Int.max (0, arpaOrder lm - 1)

      fun lmDelta (hist : string list, nextWord : string) : real =
        case lmOpt of
          NONE => 0.0
        | SOME lm => lmW * scoreArpaNgram lm (hist @ [nextWord]) * ln10

      fun frameEmits (t : int) : RealVector.vector vector =
        Vector.tabulate (nUnits, fn uIdx =>
          let val u = Vector.sub (vUnits, uIdx)
          in
            RealVector.tabulate (#nStates u, fn st =>
              scoreGmmObs (Vector.sub (#states u, st), fn k => RealVector.sub (featsVec, k * tFrames + t)))
          end)

      fun tokenKey (uIdx : int, st : int, hist : string list) : string =
        Int.toString uIdx ^ "\000" ^ Int.toString st ^ "\000"
        ^ String.concatWith "\001" (takeLast (maxCtx, hist))

      fun insertOrKeep (tbl : hmm_token StringTable.table, keysRev : string list ref, tok : hmm_token) : unit =
        let
          val k = tokenKey (#unitIdx tok, #stateIdx tok, #history tok)
        in
          case StringTable.find (tbl, k) of
            NONE => (keysRev := k :: !keysRev; StringTable.insert (tbl, k, tok))
          | SOME old =>
              if #score tok > #score old then StringTable.insert (tbl, k, tok) else ()
        end

      fun pruneBeam (tbl : hmm_token StringTable.table, keysRev : string list ref) : hmm_token list =
        let
          val all = List.map (fn k => StringTable.lookup (tbl, k)) (List.rev (!keysRev))
        in
          if null all then []
          else
            let
              val sorted = ListSort.sort (fn (a, b) => Real.compare (#score b, #score a)) all
              val bestSc = #score (hd sorted)
              val cutoff = bestSc - beamThresh
              fun takeTop (_, []) = []
                | takeTop (0, _) = []
                | takeTop (k, x :: xs) =
                    if #score x < cutoff then []
                    else x :: takeTop (k - 1, xs)
            in
              takeTop (beamW, sorted)
            end
        end

      val initBos =
        case lmOpt of
          NONE => []
        | SOME lm => if arpaHasWord lm "<s>" then ["<s>"] else []

      val emits0 = frameEmits 0
      val tbl0 : hmm_token StringTable.table = StringTable.new (Int.max (16, beamW * 2))
      val keys0 : string list ref = ref []
      val () =
        let
          fun enterU uIdx =
            if uIdx >= nUnits then ()
            else
              let
                val u = Vector.sub (vUnits, uIdx)
                val eVec = Vector.sub (emits0, uIdx)
                val lmSc = lmDelta (initBos, #label u)
                val hist' = takeLast (maxCtx, initBos @ [#label u])
                fun enterS st =
                  if st >= #nStates u then ()
                  else
                    let val ilp = RealVector.sub (#initLP u, st)
                    in
                      if ilp > negInfThresh then
                        insertOrKeep (tbl0, keys0, {
                          unitIdx = uIdx,
                          stateIdx = st,
                          score = ilp + wip + lmSc + RealVector.sub (eVec, st),
                          history = hist',
                          wordStart = 0,
                          bp = NONE
                        })
                      else ();
                      enterS (st + 1)
                    end
              in
                enterS 0;
                enterU (uIdx + 1)
              end
        in enterU 0 end

      val beam0 = pruneBeam (tbl0, keys0)

      fun stepFrame (t : int, beam : hmm_token list) : hmm_token list =
        if t >= tFrames then beam
        else if null beam then []
        else
          let
            val emits = frameEmits t
            val tbl : hmm_token StringTable.table = StringTable.new (Int.max (16, beamW * 4))
            val keysRev : string list ref = ref []
            val exitsRev = ref ([] : (real * string list * word_bp option) list)
            val () =
              List.app (fn tok =>
                let
                  val uIdx = #unitIdx tok
                  val st = #stateIdx tok
                  val u = Vector.sub (vUnits, uIdx)
                  val sCnt = #nStates u
                  val eVec = Vector.sub (emits, uIdx)
                  (* Intra-word transitions *)
                  fun intraDst dst =
                    if dst >= sCnt then ()
                    else
                      let val tr = RealVector.sub (#transLP u, st * sCnt + dst)
                      in
                        if tr > negInfThresh then
                          insertOrKeep (tbl, keysRev, {
                            unitIdx = uIdx,
                            stateIdx = dst,
                            score = #score tok + tr + RealVector.sub (eVec, dst),
                            history = #history tok,
                            wordStart = #wordStart tok,
                            bp = #bp tok
                          })
                        else ();
                        intraDst (dst + 1)
                      end
                  val () = intraDst 0
                  (* Exit eligibility *)
                  val ex = RealVector.sub (#exitLP u, st)
                in
                  if ex > negInfThresh then
                    let
                      val bp' = SOME (WordBp {
                        word = #label u,
                        startFrame = #wordStart tok,
                        endFrame = t,
                        prev = #bp tok
                      })
                    in
                      exitsRev := (#score tok + ex, #history tok, bp') :: !exitsRev
                    end
                  else ()
                end) beam

            (* Word-boundary recombination per history key before entering next words *)
            val exitTbl : (real * string list * word_bp option) StringTable.table =
              StringTable.new (Int.max (16, beamW))
            val exitKeysRev : string list ref = ref []
            val () =
              List.app (fn (sc, hist, bpOpt) =>
                let val hk = String.concatWith "\001" hist
                in
                  case StringTable.find (exitTbl, hk) of
                    NONE => (exitKeysRev := hk :: !exitKeysRev; StringTable.insert (exitTbl, hk, (sc, hist, bpOpt)))
                  | SOME (oldSc, _, _) =>
                      if sc > oldSc then StringTable.insert (exitTbl, hk, (sc, hist, bpOpt)) else ()
                end) (!exitsRev)
            val bestExits =
              let
                val xs = List.map (fn hk => StringTable.lookup (exitTbl, hk)) (List.rev (!exitKeysRev))
                val sorted = ListSort.sort (fn ((a, _, _), (b, _, _)) => Real.compare (b, a)) xs
                fun takeN (_, []) = []
                  | takeN (0, _) = []
                  | takeN (k, x :: rest) = x :: takeN (k - 1, rest)
              in
                takeN (beamW, sorted)
              end
            val () =
              List.app (fn (exSc, hist, bpOpt) =>
                let
                  fun enterU uIdx =
                    if uIdx >= nUnits then ()
                    else
                      let
                        val u = Vector.sub (vUnits, uIdx)
                        val eVec = Vector.sub (emits, uIdx)
                        val lmSc = lmDelta (hist, #label u)
                        val hist' = takeLast (maxCtx, hist @ [#label u])
                        fun enterS dst =
                          if dst >= #nStates u then ()
                          else
                            let val ilp = RealVector.sub (#initLP u, dst)
                            in
                              if ilp > negInfThresh then
                                insertOrKeep (tbl, keysRev, {
                                  unitIdx = uIdx,
                                  stateIdx = dst,
                                  score = exSc + wip + lmSc + ilp + RealVector.sub (eVec, dst),
                                  history = hist',
                                  wordStart = t,
                                  bp = bpOpt
                                })
                              else ();
                              enterS (dst + 1)
                            end
                      in
                        enterS 0;
                        enterU (uIdx + 1)
                      end
                in enterU 0 end) bestExits
          in
            stepFrame (t + 1, pruneBeam (tbl, keysRev))
          end

      val finalBeam = stepFrame (1, beam0)
      val finished =
        List.mapPartial (fn tok =>
          let
            val u = Vector.sub (vUnits, #unitIdx tok)
            val ex = RealVector.sub (#exitLP u, #stateIdx tok)
          in
            if ex <= negInfThresh then NONE
            else
              let
                val eosSc =
                  case lmOpt of
                    NONE => 0.0
                  | SOME lm =>
                      if arpaHasWord lm "</s>" then lmW * scoreArpaNgram lm (#history tok @ ["</s>"]) * ln10
                      else 0.0
                val bp' = SOME (WordBp {
                  word = #label u,
                  startFrame = #wordStart tok,
                  endFrame = tFrames,
                  prev = #bp tok
                })
              in
                SOME (#score tok + ex + eosSc, bp')
              end
          end) finalBeam
    in
      case finished of
        [] => failDecode "hmmBeamDecode: no active hypothesis reached a valid word exit state"
      | _ =>
          let
            val (bestSc, bestBp) =
              List.foldl (fn ((sc, bp), (bSc, bBp)) => if sc > bSc then (sc, bp) else (bSc, bBp))
                (hd finished) (tl finished)
            val aligns = unwindBp bestBp
            val words = List.map #word aligns
            val () = SpeechLimits.checkCap ("decodeTokens", #maxDecodeTokens lim, List.length words)
          in
            {words = words, logLikelihood = bestSc, alignments = aligns}
          end
    end

  fun hmmBeamDecode opts units feats = hmmBeamDecodeWithLimits SpeechLimits.default opts units feats

  (* ---- CTC Greedy & Prefix Beam Search Decoder ---- *)

  type ctc_token_span = {
    token : string,
    tokenId : int,
    startFrame : int,
    endFrame : int
  }

  type ctc_result = {
    tokens : string list,
    tokenIds : int list,
    text : string,
    score : real,
    spans : ctc_token_span list
  }

  type ctc_beam_options = {
    blankId : int,
    beamWidth : int,
    isLogits : bool,
    lm : arpa_lm option,
    lmWeight : real,
    wordInsertionBonus : real,
    wordDelimiter : string option
  }

  val defaultCtcBeamOptions : ctc_beam_options = {
    blankId = 0,
    beamWidth = 8,
    isLogits = false,
    lm = NONE,
    lmWeight = 1.0,
    wordInsertionBonus = 0.0,
    wordDelimiter = NONE
  }

  fun prepareCtcMatrix (lim : SpeechLimits.t, blankId : int, isLogits : bool,
                        vocab : string vector, scores : real Tensor.t) : int * int * RealVector.vector =
    let
      val vLen = Vector.length vocab
      val () = if vLen <= 0 then failDecode "CTC vocab must be non-empty" else ()
      val () =
        if blankId < 0 orelse blankId >= vLen then
          failDecode ("CTC blankId out of range: " ^ Int.toString blankId)
        else ()
      val (tFrames, vDim) =
        case Tensor.shape scores of
          [t, v] =>
            if v <> vLen then
              failAudio ("CTC score matrix vocab dim (" ^ Int.toString v ^ ") <> vocab length (" ^ Int.toString vLen ^ ")")
            else if t < 0 then
              failAudio "CTC frame count must be non-negative"
            else (t, v)
        | _ => failAudio "CTC score matrix must be 2-D [T, V]"
      val () = SpeechLimits.checkCap ("audioFrames", #maxAudioFrames lim, tFrames)
      val logProbs =
        if isLogits andalso tFrames > 0 then Tensor.logSoftmax {axis = 1} scores
        else scores
      val vec = Tensor.toRealVector (Tensor.contiguous logProbs)
      val () =
        RealVector.app (fn x =>
          if Real.isNan x orelse Real.== (x, Real.posInf) then
            failAudio "CTC scores must not contain NaN or +inf"
          else ()) vec
    in
      (tFrames, vDim, vec)
    end

  fun renderCtcText (delimOpt : string option, toks : string list) : string =
    case delimOpt of
      NONE => String.concatWith " " toks
    | SOME delim =>
        let
          val joined =
            String.concat (List.map (fn t => if t = delim then " " else t) toks)
          val words = String.tokens isSpaceChar joined
        in
          String.concatWith " " words
        end

  fun inferWordDelim (vocab : string vector, blankId : int) : string option =
    let
      val n = Vector.length vocab
      fun hasDelim i =
        if i >= n then NONE
        else if i = blankId then hasDelim (i + 1)
        else
          let val s = Vector.sub (vocab, i)
          in
            if s = " " then SOME " "
            else if s = "|" then SOME "|"
            else hasDelim (i + 1)
          end
    in
      hasDelim 0
    end

  fun ctcGreedyWithLimits (lim : SpeechLimits.t) ({blankId, isLogits} : {blankId : int, isLogits : bool})
      (vocab : string vector) (scores : real Tensor.t) : ctc_result =
    let
      val () = SpeechLimits.validate lim
      val (tFrames, vDim, vec) = prepareCtcMatrix (lim, blankId, isLogits, vocab, scores)

      fun frameLoop (t, prevRaw, totalSc, spansAcc) =
        if t >= tFrames then (totalSc, List.rev spansAcc)
        else
          let
            val rowOff = t * vDim
            fun argmax (v, bestV, bestSc) =
              if v >= vDim then (bestV, bestSc)
              else
                let val s = RealVector.sub (vec, rowOff + v)
                in if s > bestSc then argmax (v + 1, v, s) else argmax (v + 1, bestV, bestSc) end
            val (bestV, bestSc) = argmax (1, 0, RealVector.sub (vec, rowOff))
            val spansAcc' =
              if bestV = blankId then spansAcc
              else if bestV = prevRaw then
                case spansAcc of
                  {token, tokenId, startFrame, endFrame = _} :: rest =>
                    {token = token, tokenId = tokenId, startFrame = startFrame, endFrame = t + 1} :: rest
                | [] =>
                    [{token = Vector.sub (vocab, bestV), tokenId = bestV, startFrame = t, endFrame = t + 1}]
              else
                {token = Vector.sub (vocab, bestV), tokenId = bestV, startFrame = t, endFrame = t + 1} :: spansAcc
          in
            frameLoop (t + 1, bestV, totalSc + bestSc, spansAcc')
          end

      val (score, spans) = frameLoop (0, ~1, 0.0, [])
      val () = SpeechLimits.checkCap ("decodeTokens", #maxDecodeTokens lim, List.length spans)
      val tokenIds = List.map #tokenId spans
      val tokens = List.map #token spans
      val text = renderCtcText (inferWordDelim (vocab, blankId), tokens)
    in
      {tokens = tokens, tokenIds = tokenIds, text = text, score = score, spans = spans}
    end

  fun ctcGreedy cfg vocab scores = ctcGreedyWithLimits SpeechLimits.default cfg vocab scores

  type ctc_beam_entry = {
    nodeId : int,
    parentId : int,
    prefixIdsRev : int list,
    lastId : int,
    pb : real,
    pnb : real,
    completedWords : string list,
    partialCharsRev : string list,
    lmLogProb : real,
    wordCount : int,
    spansRev : ctc_token_span list
  }

  fun ctcPrefixBeamWithLimits (lim : SpeechLimits.t) (opts : ctc_beam_options)
      (vocab : string vector) (scores : real Tensor.t) : {best : ctc_result, nbest : ctc_result list} =
    let
      val () = SpeechLimits.validate lim
      val () = SpeechLimits.checkCap ("beamWidth", #maxBeamWidth lim, #beamWidth opts)
      val () = if #beamWidth opts < 1 then failDecode "ctcPrefixBeam: beamWidth must be >= 1" else ()
      val blankId = #blankId opts
      val beamW = #beamWidth opts
      val lmOpt = #lm opts
      val lmW = #lmWeight opts
      val wBonus = #wordInsertionBonus opts
      val () =
        if not (Real.isFinite lmW) orelse not (Real.isFinite wBonus) then
          failDecode "ctcPrefixBeam: lmWeight and wordInsertionBonus must be finite"
        else ()
      val (tFrames, vDim, vec) = prepareCtcMatrix (lim, blankId, #isLogits opts, vocab, scores)
      val delimOpt = #wordDelimiter opts
      val maxCtx =
        case lmOpt of
          NONE => 0
        | SOME lm => Int.max (0, arpaOrder lm - 1)

      val bosWords =
        case lmOpt of
          NONE => []
        | SOME lm => if arpaHasWord lm "<s>" then ["<s>"] else []

      fun scoreWord (hist : string list, w : string) : real =
        case lmOpt of
          NONE => 0.0
        | SOME lm => scoreArpaNgram lm (hist @ [w]) * ln10

      fun totalEntryScore (e : ctc_beam_entry) : real =
        logAddExp (#pb e, #pnb e) + lmW * #lmLogProb e + wBonus * Real.fromInt (#wordCount e)

      val initEntry : ctc_beam_entry = {
        nodeId = 0,
        parentId = ~1,
        prefixIdsRev = [],
        lastId = ~1,
        pb = 0.0,
        pnb = negInf,
        completedWords = bosWords,
        partialCharsRev = [],
        lmLogProb = 0.0,
        wordCount = 0,
        spansRev = []
      }

      (* Canonical prefix-trie node IDs: O(1) prefix lookup & merging with zero O(t) key hashing. *)
      val childTbl : (int IntTable.table) IntTable.table = IntTable.new (Int.max (16, beamW * 4))
      val nextNodeId = ref 1

      fun lookupChild (pid : int, tok : int) : int option =
        case IntTable.find (childTbl, pid) of
          NONE => NONE
        | SOME sub => IntTable.find (sub, tok)

      fun registerChild (pid : int, tok : int, cid : int) : unit =
        case IntTable.find (childTbl, pid) of
          SOME sub => IntTable.insert (sub, tok, cid)
        | NONE =>
            let val sub = IntTable.new 4
            in
              IntTable.insert (sub, tok, cid);
              IntTable.insert (childTbl, pid, sub)
            end

      fun extendLmState (e : ctc_beam_entry, tokStr : string) : string list * string list * real * int =
        case delimOpt of
          NONE =>
            let
              val dlp = scoreWord (#completedWords e, tokStr)
              val cw' = takeLast (maxCtx, #completedWords e @ [tokStr])
            in
              (cw', [], #lmLogProb e + dlp, #wordCount e + 1)
            end
        | SOME delim =>
            if tokStr = delim then
              if null (#partialCharsRev e) then
                (#completedWords e, [], #lmLogProb e, #wordCount e)
              else
                let
                  val w = String.concat (List.rev (#partialCharsRev e))
                  val dlp = scoreWord (#completedWords e, w)
                  val cw' = takeLast (maxCtx, #completedWords e @ [w])
                in
                  (cw', [], #lmLogProb e + dlp, #wordCount e + 1)
                end
            else
              (#completedWords e, tokStr :: #partialCharsRev e, #lmLogProb e, #wordCount e)

      (* For large vocabularies, prune candidate non-blanks per frame to top K for efficiency. *)
      fun topTokensForFrame (t : int) : int list =
        let
          val rowOff = t * vDim
        in
          if vDim <= 128 then
            List.tabulate (vDim, fn v => v)
          else
            let
              val kKeep = Int.min (vDim, Int.max (64, beamW * 4))
              val pairs = List.tabulate (vDim, fn v => (v, RealVector.sub (vec, rowOff + v)))
              val sorted = ListSort.sort (fn ((_, a), (_, b)) => Real.compare (b, a)) pairs
              fun takeK (0, _) = []
                | takeK (_, []) = []
                | takeK (k, (v, _) :: rest) = v :: takeK (k - 1, rest)
              val top = takeK (kKeep, sorted)
            in
              if List.exists (fn v => v = blankId) top then top else blankId :: top
            end
        end

      fun stepFrame (t : int, beam : ctc_beam_entry list) : ctc_beam_entry list =
        if t >= tFrames then beam
        else if null beam then []
        else
          let
            val rowOff = t * vDim
            val existingTbl : ctc_beam_entry IntTable.table = IntTable.new (Int.max (16, beamW * 4))
            val existingKeysRev : int list ref = ref []
            val freshRev : ctc_beam_entry list ref = ref []
            val cands = topTokensForFrame t

            fun mergeExisting (nid : int, cand : ctc_beam_entry) : unit =
              case IntTable.find (existingTbl, nid) of
                NONE => (existingKeysRev := nid :: !existingKeysRev; IntTable.insert (existingTbl, nid, cand))
              | SOME cur =>
                  let
                    val pb' = logAddExp (#pb cur, #pb cand)
                    val pnb' = logAddExp (#pnb cur, #pnb cand)
                    val curTot = logAddExp (#pb cur, #pnb cur)
                    val candTot = logAddExp (#pb cand, #pnb cand)
                    val bestSpans = if candTot > curTot then #spansRev cand else #spansRev cur
                  in
                    IntTable.insert (existingTbl, nid, {
                      nodeId = nid,
                      parentId = #parentId cur,
                      prefixIdsRev = #prefixIdsRev cur,
                      lastId = #lastId cur,
                      pb = pb',
                      pnb = pnb',
                      completedWords = #completedWords cur,
                      partialCharsRev = #partialCharsRev cur,
                      lmLogProb = #lmLogProb cur,
                      wordCount = #wordCount cur,
                      spansRev = bestSpans
                    })
                  end

            fun emitExtension (e : ctc_beam_entry, c : int, pnbVal : real) : unit =
              let
                val tokStr = Vector.sub (vocab, c)
                val pIds' = c :: #prefixIdsRev e
                val (cw', pc', lm', wc') = extendLmState (e, tokStr)
                val sp = {token = tokStr, tokenId = c, startFrame = t, endFrame = t + 1}
              in
                case lookupChild (#nodeId e, c) of
                  SOME cid =>
                    mergeExisting (cid, {
                      nodeId = cid,
                      parentId = #nodeId e,
                      prefixIdsRev = pIds',
                      lastId = c,
                      pb = negInf,
                      pnb = pnbVal,
                      completedWords = cw',
                      partialCharsRev = pc',
                      lmLogProb = lm',
                      wordCount = wc',
                      spansRev = sp :: #spansRev e
                    })
                | NONE =>
                    freshRev := {
                      nodeId = ~1,
                      parentId = #nodeId e,
                      prefixIdsRev = pIds',
                      lastId = c,
                      pb = negInf,
                      pnb = pnbVal,
                      completedWords = cw',
                      partialCharsRev = pc',
                      lmLogProb = lm',
                      wordCount = wc',
                      spansRev = sp :: #spansRev e
                    } :: !freshRev
              end

            val () =
              List.app (fn e =>
                let
                  val pTotal = logAddExp (#pb e, #pnb e)
                  val selfId = #nodeId e
                in
                  List.app (fn c =>
                    let val lp = RealVector.sub (vec, rowOff + c)
                    in
                      if lp <= negInfThresh then ()
                      else if c = blankId then
                        mergeExisting (selfId, {
                          nodeId = selfId,
                          parentId = #parentId e,
                          prefixIdsRev = #prefixIdsRev e,
                          lastId = #lastId e,
                          pb = pTotal + lp,
                          pnb = negInf,
                          completedWords = #completedWords e,
                          partialCharsRev = #partialCharsRev e,
                          lmLogProb = #lmLogProb e,
                          wordCount = #wordCount e,
                          spansRev = #spansRev e
                        })
                      else if c = #lastId e then
                        let
                          (* 1. Continue same token without intervening blank -> same prefix *)
                          val () =
                            if #pnb e > negInfThresh then
                              let
                                val spans' =
                                  case #spansRev e of
                                    {token, tokenId, startFrame, endFrame = _} :: rest =>
                                      {token = token, tokenId = tokenId, startFrame = startFrame, endFrame = t + 1} :: rest
                                  | [] => []
                              in
                                mergeExisting (selfId, {
                                  nodeId = selfId,
                                  parentId = #parentId e,
                                  prefixIdsRev = #prefixIdsRev e,
                                  lastId = #lastId e,
                                  pb = negInf,
                                  pnb = #pnb e + lp,
                                  completedWords = #completedWords e,
                                  partialCharsRev = #partialCharsRev e,
                                  lmLogProb = #lmLogProb e,
                                  wordCount = #wordCount e,
                                  spansRev = spans'
                                })
                              end
                            else ()
                          (* 2. Repeat token after blank -> extended prefix *)
                          val () =
                            if #pb e > negInfThresh then
                              emitExtension (e, c, #pb e + lp)
                            else ()
                        in
                          ()
                        end
                      else
                        emitExtension (e, c, pTotal + lp)
                    end) cands
                end) beam

            val existingList = List.map (fn k => IntTable.lookup (existingTbl, k)) (List.rev (!existingKeysRev))
            val nextList = List.revAppend (!freshRev, existingList)
            val sorted = ListSort.sort (fn (a, b) => Real.compare (totalEntryScore b, totalEntryScore a)) nextList
            fun takeW (_, []) = []
              | takeW (0, _) = []
              | takeW (k, x :: xs) = x :: takeW (k - 1, xs)
            val survivors =
              List.map (fn e =>
                if #nodeId e >= 0 then e
                else
                  let
                    val cid = !nextNodeId
                    val () = nextNodeId := cid + 1
                    val () = registerChild (#parentId e, #lastId e, cid)
                  in
                    {
                      nodeId = cid,
                      parentId = #parentId e,
                      prefixIdsRev = #prefixIdsRev e,
                      lastId = #lastId e,
                      pb = #pb e,
                      pnb = #pnb e,
                      completedWords = #completedWords e,
                      partialCharsRev = #partialCharsRev e,
                      lmLogProb = #lmLogProb e,
                      wordCount = #wordCount e,
                      spansRev = #spansRev e
                    }
                  end) (takeW (beamW, sorted))
          in
            stepFrame (t + 1, survivors)
          end

      val finalBeamRaw = stepFrame (0, [initEntry])

      fun finalizeEntry (e : ctc_beam_entry) : ctc_result =
        let
          val (cw1, lm1, wc1) =
            case (delimOpt, #partialCharsRev e) of
              (SOME _, _ :: _) =>
                let
                  val w = String.concat (List.rev (#partialCharsRev e))
                  val dlp = scoreWord (#completedWords e, w)
                in
                  (takeLast (maxCtx, #completedWords e @ [w]), #lmLogProb e + dlp, #wordCount e + 1)
                end
            | _ => (#completedWords e, #lmLogProb e, #wordCount e)
          val eosBonus =
            case lmOpt of
              NONE => 0.0
            | SOME lm => if arpaHasWord lm "</s>" then scoreWord (cw1, "</s>") else 0.0
          val totalSc = logAddExp (#pb e, #pnb e) + lmW * (lm1 + eosBonus) + wBonus * Real.fromInt wc1
          val tokenIds = List.rev (#prefixIdsRev e)
          val tokens = List.map (fn id => Vector.sub (vocab, id)) tokenIds
          val spans = List.rev (#spansRev e)
          val text = renderCtcText (delimOpt, tokens)
        in
          {tokens = tokens, tokenIds = tokenIds, text = text, score = totalSc, spans = spans}
        end

      val finalized =
        ListSort.sort (fn (a, b) => Real.compare (#score b, #score a)) (List.map finalizeEntry finalBeamRaw)
      val best =
        case finalized of
          b :: _ => b
        | [] => {tokens = [], tokenIds = [], text = "", score = negInf, spans = []}
      val () = SpeechLimits.checkCap ("decodeTokens", #maxDecodeTokens lim, List.length (#tokens best))
    in
      {best = best, nbest = finalized}
    end

  fun ctcPrefixBeam opts vocab scores = ctcPrefixBeamWithLimits SpeechLimits.default opts vocab scores

  (* ---- Transcript Converters ---- *)

  fun ctcToTranscript ({frameShiftSec, language} : {frameShiftSec : real, language : string option})
      (res : ctc_result) : SpeechTranscript.t =
    let
      val () =
        if not (Real.isFinite frameShiftSec) orelse frameShiftSec <= 0.0 then
          failDecode "ctcToTranscript: frameShiftSec must be positive and finite"
        else ()
      val wordTimings =
        List.map (fn (sp : ctc_token_span) => {
          word = #token sp,
          startSec = Real.fromInt (#startFrame sp) * frameShiftSec,
          endSec = Real.fromInt (#endFrame sp) * frameShiftSec,
          confidence = NONE
        }) (#spans res)
      val (s0, e0) =
        case wordTimings of
          [] => (0.0, 0.0)
        | w :: ws =>
            let val lastW = List.foldl (fn (x, _) => x) w ws
            in (#startSec w, #endSec lastW) end
      val segs =
        if #text res = "" andalso null wordTimings then []
        else [{
          id = 0,
          startSec = s0,
          endSec = e0,
          text = #text res,
          speaker = NONE,
          confidence = NONE,
          words = wordTimings
        }]
    in
      SpeechTranscript.fromSegments {language = language, segments = segs}
    end

  fun hmmToTranscript ({frameShiftSec, language} : {frameShiftSec : real, language : string option})
      (res : hmm_beam_result) : SpeechTranscript.t =
    let
      val () =
        if not (Real.isFinite frameShiftSec) orelse frameShiftSec <= 0.0 then
          failDecode "hmmToTranscript: frameShiftSec must be positive and finite"
        else ()
      val wordTimings =
        List.map (fn (al : hmm_word_alignment) => {
          word = #word al,
          startSec = Real.fromInt (#startFrame al) * frameShiftSec,
          endSec = Real.fromInt (#endFrame al) * frameShiftSec,
          confidence = NONE
        }) (#alignments res)
      val (s0, e0) =
        case wordTimings of
          [] => (0.0, 0.0)
        | w :: ws =>
            let val lastW = List.foldl (fn (x, _) => x) w ws
            in (#startSec w, #endSec lastW) end
      val txt = String.concatWith " " (#words res)
      val segs =
        if txt = "" andalso null wordTimings then []
        else [{
          id = 0,
          startSec = s0,
          endSec = e0,
          text = txt,
          speaker = NONE,
          confidence = NONE,
          words = wordTimings
        }]
    in
      SpeechTranscript.fromSegments {language = language, segments = segs}
    end
end

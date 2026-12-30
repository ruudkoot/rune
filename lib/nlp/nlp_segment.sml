(* Unicode word/sentence tokenization, unsupervised Punkt sentence boundary
   detection, and multi-language stopword lookup (docs/plans/lib/nlp.md, M4).

   Implements: NLP_SEGMENT *)
structure NlpSegment :> NLP_SEGMENT =
struct
  val orthoBegUc = 1
  val orthoMidUc = 2
  val orthoBegLc = 8
  val orthoMidLc = 16

  type punkt_model = {
    abbrevTypes : StringSet.set,
    collocations : StringSet.set,
    sentStarters : StringSet.set,
    orthoContext : int StringMap.map
  }

  fun checkInputLen (s : string) : unit =
    NlpLimits.checkCap ("inputBytes", #maxInputBytes NlpLimits.defaults, String.size s)

  fun isAllWhitespace (s : string, lo : int, hi : int) : bool =
    let
      fun go i =
        if i >= hi then true
        else
          let
            val (cp, w) = Utf8.next (s, i)
            val isWs =
              CodePoint.isWhiteSpace cp
              orelse (case WordBreak.property cp of
                        WordBreak.CR => true
                      | WordBreak.LF => true
                      | WordBreak.Newline => true
                      | WordBreak.WSegSpace => true
                      | _ => false)
          in
            if isWs then go (i + w) else false
          end
    in
      go lo
    end

  fun buildTokens (s : string, spans : (int * int) list) : NlpDoc.token vector =
    let
      val n = String.size s
      val vec = Vector.fromList spans
      val count = Vector.length vec
      val () = NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, count)
    in
      Vector.tabulate (count, fn i =>
        let
          val (lo, hi) = Vector.sub (vec, i)
          val nextStart =
            if i + 1 < count then #1 (Vector.sub (vec, i + 1))
            else n
          val spaceAfter = hi < nextStart
        in
          {
            id = i + 1,
            form = String.substring (s, lo, hi - lo),
            span = NlpSpan.byteSpan (lo, hi),
            lemma = NONE,
            upos = NONE,
            xpos = NONE,
            feats = [],
            head = NONE,
            deprel = NONE,
            spaceAfter = spaceAfter
          }
        end)
    end

  fun wordBreakTokens (s : string) : NlpDoc.token vector =
    let
      val () = checkInputLen s
      val n = String.size s
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val j = WordBreak.next (s, i)
            val acc' = if isAllWhitespace (s, i, j) then acc else (i, j) :: acc
          in
            go (j, acc')
          end
    in
      buildTokens (s, go (0, []))
    end

  fun wordBreakWords (s : string) : NlpDoc.token vector =
    let
      val () = checkInputLen s
      val ws = WordBreak.words s
      val spans = List.map (fn (lo, hi, _) => (lo, hi)) ws
    in
      buildTokens (s, spans)
    end

  fun sentenceBreakSpans (s : string) : NlpSpan.byte_span vector =
    let
      val () = checkInputLen s
      val sents = SentenceBreak.sentences s
    in
      Vector.fromList (List.map (fn (lo, hi, _) => NlpSpan.byteSpan (lo, hi)) sents)
    end

  fun tokenizeWhitespace (s : string) : NlpDoc.token vector =
    let
      val () = checkInputLen s
      val n = String.size s
      fun skipWs i =
        if i >= n then n
        else
          let val (cp, w) = Utf8.next (s, i)
          in if CodePoint.isWhiteSpace cp then skipWs (i + w) else i end
      fun scanTok i =
        if i >= n then n
        else
          let val (cp, w) = Utf8.next (s, i)
          in if CodePoint.isWhiteSpace cp then i else scanTok (i + w) end
      fun go (i, acc) =
        let val lo = skipWs i
        in
          if lo >= n then List.rev acc
          else
            let val hi = scanTok lo
            in go (hi, (lo, hi) :: acc) end
        end
    in
      buildTokens (s, go (0, []))
    end

  fun wrapRegexErr (f : unit -> 'a) : 'a =
    f ()
    handle Regex.RegexError {message, ...} =>
      NlpError.fail (NlpError.Regex, message)

  fun tokenizeWithRegex (re : Regex.regex) (s : string) : NlpDoc.token vector =
    let
      val () = checkInputLen s
      val matches = wrapRegexErr (fn () => Regex.findAll (re, s))
      fun toSpan (m : Regex.match_result, acc) =
        let
          val {start, length} = #whole m
        in
          if length > 0 then (start, start + length) :: acc
          else acc
        end
      val spans = List.rev (List.foldl toSpan [] matches)
    in
      buildTokens (s, spans)
    end

  fun tokenizeRegex (pattern : string) (s : string) : NlpDoc.token vector =
    let
      val re = wrapRegexErr (fn () =>
        Regex.compile {
          dialect = Regex.PcreLite,
          flags = Regex.defaultFlags,
          maxSteps = NONE
        } pattern)
    in
      tokenizeWithRegex re s
    end

  (* ---- Punkt unsupervised sentence boundary detection ---- *)

  type ptok = {
    raw : string,
    startByte : int,
    endByte : int,
    typeLower : string,
    hasPeriod : bool,
    isSentEndPunct : bool,
    isEllipsis : bool,
    isWord : bool,
    isAlpha : bool,
    startsUpper : bool,
    startsLower : bool,
    isInitial : bool,
    hasInternalPeriod : bool,
    isClosePunct : bool
  }

  fun isClosingCp (cp : int) : bool =
    cp = 0x22 orelse cp = 0x27 orelse cp = 0x29 orelse cp = 0x5D orelse cp = 0x7D
    orelse cp = 0xBB orelse cp = 0x2019 orelse cp = 0x201D orelse cp = 0x203A
    orelse (case CodePoint.category cp of
              CodePoint.ClosePunctuation => true
            | CodePoint.FinalPunctuation => true
            | _ => false)

  fun isSentEndCp (cp : int) : bool =
    cp = 0x21 orelse cp = 0x3F
    orelse cp = 0x203C orelse cp = 0x203D orelse cp = 0x2047
    orelse cp = 0x2048 orelse cp = 0x2049
    orelse cp = 0x3002 orelse cp = 0xFF01 orelse cp = 0xFF1F

  fun analyzeRawSeg (raw : string, lo : int, hi : int) : ptok =
    let
      val len = String.size raw
      val hasPeriod = len > 0 andalso String.sub (raw, len - 1) = #"."
      val stem =
        if hasPeriod then String.substring (raw, 0, len - 1)
        else raw
      val typeLower = CaseFold.toLowerString stem
      val (firstCp, _) = if len > 0 then Utf8.next (raw, 0) else (0, 0)
      val firstCat = CodePoint.category firstCp
      val startsUpper =
        firstCat = CodePoint.UppercaseLetter orelse firstCat = CodePoint.TitlecaseLetter
      val startsLower = firstCat = CodePoint.LowercaseLetter
      fun scanProps (i, hasLet, hasDig, dotCount, charCount, allSentEnd, allClose) =
        if i >= len then (hasLet, hasDig, dotCount, charCount, allSentEnd, allClose)
        else
          let
            val (cp, w) = Utf8.next (raw, i)
            val maj = CodePoint.major (CodePoint.category cp)
            val isLet = maj = CodePoint.Letter
            val isDig = maj = CodePoint.Number
            val isDot = cp = 0x2E
            val isEnd = isSentEndCp cp
            val isCls = isClosingCp cp
          in
            scanProps (i + w,
                       hasLet orelse isLet,
                       hasDig orelse isDig,
                       dotCount + (if isDot then 1 else 0),
                       charCount + 1,
                       allSentEnd andalso isEnd,
                       allClose andalso isCls)
          end
      val (hasLet, hasDig, dotCount, charCount, allSentEnd, allClose) =
        scanProps (0, false, false, 0, 0, len > 0, len > 0)
      val stemDotCount =
        if hasPeriod then dotCount - 1 else dotCount
      val isWord = hasLet orelse hasDig
      val isEllipsis = (dotCount >= 2 andalso not isWord) orelse raw = "\226\128\166"
      val isInitial = hasPeriod andalso hasLet andalso charCount = 2 andalso stemDotCount = 0
      val hasInternalPeriod = hasPeriod andalso isWord andalso stemDotCount >= 1
    in
      {
        raw = raw,
        startByte = lo,
        endByte = hi,
        typeLower = typeLower,
        hasPeriod = hasPeriod andalso not isEllipsis,
        isSentEndPunct = allSentEnd orelse (not isWord andalso not isEllipsis andalso len > 0 andalso isSentEndCp firstCp),
        isEllipsis = isEllipsis,
        isWord = isWord,
        isAlpha = hasLet,
        startsUpper = startsUpper,
        startsLower = startsLower,
        isInitial = isInitial,
        hasInternalPeriod = hasInternalPeriod,
        isClosePunct = allClose
      }
    end

  fun punktTokenize (s : string) : ptok vector =
    let
      val n = String.size s
      fun rawSegs (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val j = WordBreak.next (s, i)
            val acc' =
              if isAllWhitespace (s, i, j) then acc
              else (i, j, String.substring (s, i, j - i)) :: acc
          in
            rawSegs (j, acc')
          end
      val segs = rawSegs (0, [])

      (* Coalesce adjacent "." segments into ellipsis "...", and attach single "."
         to immediately preceding word segment ("Dr" + "." -> "Dr."). *)
      fun mergeSegs ([], acc) = List.rev acc
        | mergeSegs ((lo1, hi1, r1) :: (lo2, hi2, r2) :: rest, acc) =
            if r1 = "." andalso r2 = "." andalso hi1 = lo2 then
              let
                fun takeDots (curHi, xs) =
                  case xs of
                    (loK, hiK, ".") :: xs' =>
                      if curHi = loK then takeDots (hiK, xs')
                      else (curHi, xs)
                  | _ => (curHi, xs)
                val (endHi, rem) = takeDots (hi2, rest)
                val ellStr = String.substring (s, lo1, endHi - lo1)
              in
                mergeSegs (rem, analyzeRawSeg (ellStr, lo1, endHi) :: acc)
              end
            else if r2 = "." andalso hi1 = lo2 andalso r1 <> "." then
              let
                val nextIsDot =
                  case rest of
                    (lo3, _, ".") :: _ => hi2 = lo3
                  | _ => false
              in
                if nextIsDot then
                  (* Preceding word followed by ellipsis ("Wait..."): keep word separate *)
                  mergeSegs ((lo2, hi2, r2) :: rest, analyzeRawSeg (r1, lo1, hi1) :: acc)
                else
                  let
                    val firstCp = #1 (Utf8.next (r1, 0))
                    val maj = CodePoint.major (CodePoint.category firstCp)
                  in
                    if maj = CodePoint.Letter orelse maj = CodePoint.Number then
                      mergeSegs (rest, analyzeRawSeg (r1 ^ ".", lo1, hi2) :: acc)
                    else
                      mergeSegs ((lo2, hi2, r2) :: rest, analyzeRawSeg (r1, lo1, hi1) :: acc)
                  end
              end
            else
              mergeSegs ((lo2, hi2, r2) :: rest, analyzeRawSeg (r1, lo1, hi1) :: acc)
        | mergeSegs ((lo1, hi1, r1) :: rest, acc) =
            mergeSegs (rest, analyzeRawSeg (r1, lo1, hi1) :: acc)
    in
      Vector.fromList (mergeSegs (segs, []))
    end

  fun colocKey (a : string, b : string) : string = a ^ "\000" ^ b

  fun dunningLogLikelihood (countA : int, countB : int, countAB : int, n : int) : real =
    if n <= 0 orelse countA <= 0 orelse countB <= 0 orelse countAB <= 0
       orelse countAB > countA orelse countAB > countB orelse countA >= n orelse countB >= n
    then 0.0
    else
      let
        val rn = Real.fromInt n
        val rA = Real.fromInt countA
        val rB = Real.fromInt countB
        val rAB = Real.fromInt countAB
        val p = rA / rn
        val p1 = rAB / rB
        val p2 = (rA - rAB) / (rn - rB)
        fun logL (k : real, tot : real, r : real) : real =
          if k <= 0.0 then
            if tot - k <= 0.0 then 0.0
            else if r >= 1.0 then 0.0
            else (tot - k) * Math.ln (1.0 - r)
          else if tot - k <= 0.0 then
            if r <= 0.0 then 0.0
            else k * Math.ln r
          else
            let
              val t1 = if r > 0.0 then k * Math.ln r else 0.0
              val t2 = if r < 1.0 then (tot - k) * Math.ln (1.0 - r) else 0.0
            in
              t1 + t2
            end
        val ll =
          logL (rAB, rB, p)
          + logL (rA - rAB, rn - rB, p)
          - logL (rAB, rB, p1)
          - logL (rA - rAB, rn - rB, p2)
      in
        ~2.0 * ll
      end

  fun hasBit (mask : int, bit : int) : bool =
    Word.andb (Word.fromInt mask, Word.fromInt bit) <> 0w0

  fun setBit (mask : int, bit : int) : int =
    Word.toInt (Word.orb (Word.fromInt mask, Word.fromInt bit))

  fun isAbbrevTok (model : punkt_model, tok : ptok) : bool =
    #hasPeriod tok
    andalso (StringSet.member (#abbrevTypes model, #typeLower tok)
             orelse #hasInternalPeriod tok
             orelse #isInitial tok)

  fun findNextWord (toks : ptok vector, idx : int) : (int * ptok) option =
    let
      val len = Vector.length toks
      fun go j =
        if j >= len then NONE
        else
          let val t = Vector.sub (toks, j)
          in
            if #isWord t then SOME (j, t)
            else if #isClosePunct t orelse #raw t = "(" orelse #raw t = "["
                    orelse #raw t = "\"" orelse #raw t = "'"
                    orelse #raw t = "\226\128\156" orelse #raw t = "\226\128\152" then
              go (j + 1)
            else NONE
          end
    in
      go (idx + 1)
    end

  fun isPunktBreak (model : punkt_model, toks : ptok vector, i : int) : bool =
    let
      val t = Vector.sub (toks, i)
      val len = Vector.length toks
      val nextTokOpt = if i + 1 < len then SOME (Vector.sub (toks, i + 1)) else NONE
    in
      if #isSentEndPunct t then
        (* Do not split inside "?!" or "!!" *)
        (case nextTokOpt of
           SOME nt => not (#isSentEndPunct nt)
         | NONE => true)
      else if #isEllipsis t then
        (case findNextWord (toks, i) of
           NONE => true
         | SOME (_, nw) =>
             if #startsUpper nw then
               StringSet.member (#sentStarters model, #typeLower nw)
               orelse (case StringMap.find (#orthoContext model, #typeLower nw) of
                         SOME m => hasBit (m, orthoBegUc) andalso not (hasBit (m, orthoMidUc))
                                   andalso (hasBit (m, orthoMidLc) orelse hasBit (m, orthoBegLc))
                       | NONE => false)
             else false)
      else if #hasPeriod t then
        (case findNextWord (toks, i) of
           NONE => true
         | SOME (_, nw) =>
             let
               val abbrev = isAbbrevTok (model, t)
               val isColoc = StringSet.member (#collocations model, colocKey (#typeLower t, #typeLower nw))
             in
               if isColoc then false
               else if abbrev then
                 if #startsLower nw then false
                 else if #startsUpper nw then
                   StringSet.member (#sentStarters model, #typeLower nw)
                   orelse (case StringMap.find (#orthoContext model, #typeLower nw) of
                             SOME m =>
                               hasBit (m, orthoBegUc)
                               andalso not (hasBit (m, orthoMidUc))
                               andalso (hasBit (m, orthoMidLc) orelse hasBit (m, orthoBegLc))
                           | NONE => false)
                 else false
               else
                 if #startsLower nw then false
                 else true
             end)
      else false
    end

  fun punktSentences (model : punkt_model) (s : string) : NlpSpan.byte_span vector =
    let
      val () = checkInputLen s
      val toks = punktTokenize s
      val len = Vector.length toks
      fun extendClose i =
        let
          fun go j =
            if j + 1 >= len then j
            else
              let
                val cur = Vector.sub (toks, j)
                val nxt = Vector.sub (toks, j + 1)
              in
                if (#isClosePunct nxt orelse #isSentEndPunct nxt)
                   andalso #endByte cur = #startByte nxt
                then go (j + 1)
                else j
              end
        in
          go i
        end
      fun collect (i, sentStartIdx, acc) =
        if i >= len then
          if sentStartIdx < len then
            let
              val sLo = #startByte (Vector.sub (toks, sentStartIdx))
              val sHi = #endByte (Vector.sub (toks, len - 1))
            in
              List.rev (NlpSpan.byteSpan (sLo, sHi) :: acc)
            end
          else List.rev acc
        else if isPunktBreak (model, toks, i) then
          let
            val endIdx = extendClose i
            val sLo = #startByte (Vector.sub (toks, sentStartIdx))
            val sHi = #endByte (Vector.sub (toks, endIdx))
          in
            collect (endIdx + 1, endIdx + 1, NlpSpan.byteSpan (sLo, sHi) :: acc)
          end
        else
          collect (i + 1, sentStartIdx, acc)
    in
      if len = 0 then Vector.fromList []
      else Vector.fromList (collect (0, 0, []))
    end

  fun stripDots (s : string) : string =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (s, i)
          in if c = #"." then go (i + 1, acc) else go (i + 1, c :: acc) end
    in
      go (0, [])
    end

  fun countDots (s : string) : int =
    let
      val n = String.size s
      fun go (i, c) =
        if i >= n then c
        else go (i + 1, if String.sub (s, i) = #"." then c + 1 else c)
    in
      go (0, 0)
    end

  fun trainPunkt (docs : string list) : punkt_model =
    let
      val docToks = List.map (fn d => (checkInputLen d; punktTokenize d)) docs
      val typeWordCnt = ref (StringMap.empty : int StringMap.map)
      val typePeriodCnt = ref (StringMap.empty : int StringMap.map)
      val totalToks = ref 0
      val totalPeriods = ref 0

      fun incMap (mRef, k, d) =
        mRef := StringMap.insertWith (fn (a, b) => a + b) (!mRef, k, d)

      (* Pass 1: gather type counts and period counts *)
      val () = List.app (fn toks =>
        Vector.app (fn t =>
          if #isWord t then
            (totalToks := !totalToks + 1;
             incMap (typeWordCnt, #typeLower t, 1);
             if #hasPeriod t then
               (totalPeriods := !totalPeriods + 1;
                incMap (typePeriodCnt, #typeLower t, 1))
             else ())
          else ())
          toks)
        docToks

      val nToks = !totalToks
      val nPer = !totalPeriods
      val abbrevThreshold = 0.3

      val learnedAbbrevs =
        if nToks <= 0 orelse nPer <= 0 then StringSet.empty
        else
          StringMap.foldli (fn (ty, cPer, acc) =>
            let
              val cWord = Option.getOpt (StringMap.find (!typeWordCnt, ty), cPer)
              val p = Real.fromInt nPer / Real.fromInt nToks
              val p1 = Real.fromInt cPer / Real.fromInt cWord
            in
              if p1 > p then
                let
                  val nonPer = cWord - cPer
                  val noDots = stripDots ty
                  val charLen = Utf8.size noDots
                  val ll = dunningLogLikelihood (nPer, cWord, cPer, nToks)
                  val fLen = Math.exp (~ (Real.fromInt (Int.min (charLen, 20))))
                  val fPer = Real.fromInt (countDots ty + 1)
                  val fPen = 1.0 / Math.exp (Real.fromInt (Int.min (nonPer, 20)))
                  val score = ll * fLen * fPer * fPen
                  val backoff = (cPer >= 4 andalso nonPer = 0)
                                orelse (countDots ty >= 1 andalso nonPer = 0)
                in
                  if score >= abbrevThreshold orelse backoff then
                    StringSet.add (acc, ty)
                  else acc
                end
              else acc
            end)
          StringSet.empty (!typePeriodCnt)

      (* Pass 2: orthographic context, collocations, and sentence starters *)
      val orthoMap = ref (StringMap.empty : int StringMap.map)
      val colocCnt = ref (StringMap.empty : int StringMap.map)
      val starterCnt = ref (StringMap.empty : int StringMap.map)
      val totalBreaks = ref 0

      fun addOrtho (ty, bit) =
        orthoMap := StringMap.insertWith (fn (a, b) => setBit (a, b)) (!orthoMap, ty, bit)

      val () = List.app (fn toks =>
        let
          val len = Vector.length toks
          fun walk (i, atStart) =
            if i >= len then ()
            else
              let
                val t = Vector.sub (toks, i)
                val () =
                  if #isWord t then
                    if atStart then
                      if #startsUpper t then addOrtho (#typeLower t, orthoBegUc)
                      else if #startsLower t then addOrtho (#typeLower t, orthoBegLc)
                      else ()
                    else
                      if #startsUpper t then addOrtho (#typeLower t, orthoMidUc)
                      else if #startsLower t then addOrtho (#typeLower t, orthoMidLc)
                      else ()
                  else ()
                val isAbbrev =
                  #hasPeriod t
                  andalso (StringSet.member (learnedAbbrevs, #typeLower t)
                           orelse #hasInternalPeriod t
                           orelse #isInitial t)
                val breaksHere =
                  #isSentEndPunct t
                  orelse (#hasPeriod t andalso not isAbbrev)
              in
                if #hasPeriod t then
                  (case findNextWord (toks, i) of
                     SOME (_, nw) =>
                       if isAbbrev then
                         incMap (colocCnt, colocKey (#typeLower t, #typeLower nw), 1)
                       else if breaksHere then
                         (totalBreaks := !totalBreaks + 1;
                          incMap (starterCnt, #typeLower nw, 1))
                       else ()
                   | NONE => ())
                else if #isSentEndPunct t then
                  (case findNextWord (toks, i) of
                     SOME (_, nw) =>
                       (totalBreaks := !totalBreaks + 1;
                        incMap (starterCnt, #typeLower nw, 1))
                   | NONE => ())
                else ();
                walk (i + 1, if #isWord t orelse #hasPeriod t orelse #isSentEndPunct t then breaksHere else atStart)
              end
        in
          walk (0, true)
        end)
        docToks

      val learnedColocs =
        StringMap.foldli (fn (ck, c12, acc) =>
          if c12 < 2 orelse nToks <= 0 then acc
          else
            let
              val parts = String.fields (fn c => c = #"\000") ck
            in
              case parts of
                [w1, w2] =>
                  let
                    val c1 = Option.getOpt (StringMap.find (!typeWordCnt, w1), c12)
                    val c2 = Option.getOpt (StringMap.find (!typeWordCnt, w2), c12)
                    val ll = dunningLogLikelihood (c1, c2, c12, nToks)
                    val expected = Real.fromInt c1 * Real.fromInt c2 / Real.fromInt nToks
                  in
                    if Real.fromInt c12 > expected andalso ll >= 7.88 then
                      StringSet.add (acc, ck)
                    else acc
                  end
              | _ => acc
            end)
        StringSet.empty (!colocCnt)

      val nBrk = !totalBreaks
      val starterThreshold = if nToks >= 5000 then 30.0 else 10.83
      val learnedStarters =
        if nBrk <= 0 orelse nToks <= 0 then StringSet.empty
        else
          StringMap.foldli (fn (w, cBW, acc) =>
            let
              val cW = Option.getOpt (StringMap.find (!typeWordCnt, w), cBW)
              val p = Real.fromInt nBrk / Real.fromInt nToks
              val p1 = Real.fromInt cBW / Real.fromInt cW
              val ll = dunningLogLikelihood (nBrk, cW, cBW, nToks)
            in
              if p1 > p andalso ll >= starterThreshold then
                StringSet.add (acc, w)
              else acc
            end)
          StringSet.empty (!starterCnt)
    in
      {
        abbrevTypes = learnedAbbrevs,
        collocations = learnedColocs,
        sentStarters = learnedStarters,
        orthoContext = !orthoMap
      }
    end

  val defaultPunktEnglish : punkt_model =
    let
      val abbrevs = [
        "a.m", "al", "approx", "apr", "assn", "aug", "ave",
        "b.a", "b.s", "blvd",
        "ca", "capt", "cf", "ch", "co", "col", "corp",
        "dec", "dept", "dr",
        "e.g", "ed", "eds", "eq", "est", "etc",
        "feb", "fig", "figs", "fri", "ft",
        "gen", "gov",
        "hon",
        "i.e", "inc",
        "jan", "jr",
        "llc", "lt", "ltd",
        "m.a", "m.d", "m.s", "mar", "mon", "mr", "mrs", "ms", "mt",
        "no", "nos", "nov",
        "oct",
        "p", "p.m", "ph.d", "pp", "pres", "prof",
        "rd", "ref", "rep", "rev",
        "sat", "sec", "sen", "sep", "sept", "sgt", "sr", "st", "sun",
        "thu", "tue",
        "u.k", "u.s", "u.s.a", "univ",
        "viz", "vol", "vs",
        "wed"
      ]
      val colocs = [
        "et\000al", "fig\0001", "fig\0002", "no\0001", "no\0002",
        "st\000john", "st\000louis", "st\000paul", "vs\000the"
      ]
      val starters = [
        "a", "according", "additionally", "after", "all", "although", "an", "and",
        "as", "at", "because", "before", "both", "but", "by", "consequently",
        "during", "each", "either", "every", "few", "finally", "first", "for",
        "fortunately", "from", "furthermore", "he", "her", "here", "his", "how",
        "however", "i", "if", "in", "indeed", "instead", "it", "its", "later",
        "many", "meanwhile", "moreover", "most", "my", "neither", "nevertheless",
        "next", "no", "nor", "now", "of", "on", "one", "or", "otherwise", "our",
        "overall", "perhaps", "second", "several", "she", "since", "so", "some",
        "soon", "that", "the", "their", "then", "there", "therefore", "these",
        "they", "third", "this", "those", "though", "three", "to", "today",
        "tomorrow", "two", "unfortunately", "unless", "until", "we", "what",
        "when", "where", "which", "while", "who", "whom", "whose", "why", "with",
        "yes", "yesterday", "yet", "you", "your"
      ]
      val ortho = List.foldl
        (fn (w, m) => StringMap.insert (m, w, orthoBegUc + orthoMidLc))
        StringMap.empty
        starters
    in
      {
        abbrevTypes = StringSet.fromList abbrevs,
        collocations = StringSet.fromList colocs,
        sentStarters = StringSet.fromList starters,
        orthoContext = ortho
      }
    end

  fun punktAbbrevTypes (model : punkt_model) : string list =
    StringSet.toList (#abbrevTypes model)

  fun segmentDoc (punktOpt : punkt_model option) (s : string) : NlpDoc.t =
    let
      val toks = wordBreakTokens s
      val sentSpans =
        case punktOpt of
          SOME m => punktSentences m s
        | NONE => sentenceBreakSpans s
      val nToks = Vector.length toks
      val nSents = Vector.length sentSpans
      val tokArr = Array.tabulate (nToks, fn i => Vector.sub (toks, i))

      fun alignSents (si, ti, acc) =
        if si >= nSents then List.rev acc
        else
          let
            val sp = Vector.sub (sentSpans, si)
            val sLo = #startByte sp
            val sHi = #endByte sp
            fun skipBefore k =
              if k >= nToks then k
              else if #endByte (#span (Array.sub (tokArr, k))) <= sLo then skipBefore (k + 1)
              else k
            val tStart = skipBefore ti
            fun takeInside (k, localId) =
              if k >= nToks then k
              else
                let
                  val tok = Array.sub (tokArr, k)
                  val tsp = #span tok
                in
                  if #startByte tsp >= sHi then k
                  else
                    (Array.update (tokArr, k, {
                       id = localId,
                       form = #form tok,
                       span = tsp,
                       lemma = #lemma tok,
                       upos = #upos tok,
                       xpos = #xpos tok,
                       feats = #feats tok,
                       head = #head tok,
                       deprel = #deprel tok,
                       spaceAfter = #spaceAfter tok
                     });
                     takeInside (k + 1, localId + 1))
                end
            val tEnd = takeInside (tStart, 1)
          in
            if tEnd > tStart then
              let
                val sent : NlpDoc.sentence = {
                  startToken = tStart,
                  endToken = tEnd,
                  span = sp
                }
              in
                alignSents (si + 1, tEnd, sent :: acc)
              end
            else
              alignSents (si + 1, tEnd, acc)
          end

      val sents = Vector.fromList (alignSents (0, 0, []))
      val finalToks = Vector.tabulate (nToks, fn i => Array.sub (tokArr, i))
    in
      NlpDoc.fromTokens {text = s, tokens = finalToks, sentences = sents}
    end

  fun stopwords (lang : string) : string list =
    NlpStopwordsData.stopwords lang

  fun isStopword (lang : string) (word : string) : bool =
    NlpStopwordsData.isStopword lang word

  val supportedStopwordLanguages : string list =
    NlpStopwordsData.supportedLanguages
end

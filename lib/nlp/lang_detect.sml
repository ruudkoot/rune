(* Multi-script and character n-gram language identification over Unicode scripts
   and demand-loaded profiles for 77 languages (docs/plans/lib/nlp.md, M8).

   Implements: LANG_DETECT *)
structure LangDetect :> LANG_DETECT =
struct
  type prediction = {
    iso639_1 : string,
    iso639_3 : string,
    script : string,
    confidence : real,
    reliable : bool
  }

  type profile = {
    iso639_1 : string,
    iso639_3 : string,
    script : string,
    grams : real StringMap.map,
    words : real StringMap.map,
    diag : real StringMap.map
  }

  type compiled_index = {
    profiles : profile vector,
    gramIdx : (int * real) list StringTable.table,
    wordIdx : (int * real) list StringTable.table,
    diagIdx : (int * real) list StringTable.table
  }

  type detector = {
    useBuiltIn : bool,
    allow : StringSet.set option,
    overrides : profile list,
    indexCache : compiled_index option ref
  }

  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val cell = ref NONE
    in
      fn () =>
        case !cell of
          SOME v => v
        | NONE => let val v = build () in cell := SOME v; v end
    end

  fun isUnspacedScript (sc : string) : bool =
    sc = "Hani" orelse sc = "Jpan" orelse sc = "Thai"
    orelse sc = "Laoo" orelse sc = "Mymr" orelse sc = "Khmr"

  fun isLetterOrMark (cp : int) : bool =
    case CodePoint.major (CodePoint.category cp) of
      CodePoint.Letter => true
    | CodePoint.Mark => true
    | _ => false

  fun isApostrophe (cp : int) : bool =
    cp = 0x27 orelse cp = 0x2019

  fun isWordCp (cp : int, prevLet : bool, nextLet : bool) : bool =
    isLetterOrMark cp orelse (isApostrophe cp andalso (prevLet orelse nextLet))

  fun bucketScript (cp : int) : string option =
    if not (isLetterOrMark cp) then NONE
    else
      let
        val sc = Script.script cp
      in
        if sc = "Zyyy" orelse sc = "Zinh" orelse sc = "Zzzz" then NONE
        else if sc = "Hira" orelse sc = "Kana" then SOME "Jpan"
        else SOME sc
      end

  fun addWeight (m : real StringMap.map, k : string, w : real) : real StringMap.map =
    StringMap.insertWith (fn (a, b) => a + b) (m, k, w)

  (* Decodes normalized text into UTF-8 single-char strings and classifies word tokens. *)
  fun decodeNormalizedChars (s : string) : (int * string) vector =
    let
      val norm = CaseFold.toLowerString (Normalize.nfc s)
      val n = String.size norm
      fun go (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let
            val (cp, w) = Utf8.next (norm, i)
            val ch = String.substring (norm, i, w)
          in
            go (i + w, (cp, ch) :: acc)
          end
    in
      go (0, [])
    end

  type extracted = {
    words : (string * real) list,
    grams : (string * real) list,
    nonAscii : (string * real) list,
    totalWeight : real
  }

  fun extractFeatures (isUnspaced : bool) (s : string) : extracted =
    let
      val chars = decodeNormalizedChars s
      val n = Vector.length chars

      fun cpAt i = #1 (Vector.sub (chars, i))
      fun strAt i = #2 (Vector.sub (chars, i))
      fun letAt i = i >= 0 andalso i < n andalso isLetterOrMark (cpAt i)

      val wordAcc = ref ([] : string list)
      val nonAsciiMap = ref (StringMap.empty : real StringMap.map)
      val gramMap = ref (StringMap.empty : real StringMap.map)

      fun addGram (k, w) = gramMap := addWeight (!gramMap, k, w)
      fun addNonAscii (k, w) = nonAsciiMap := addWeight (!nonAsciiMap, k, w)

      fun scanTokens i =
        if i >= n then ()
        else
          let
            val cp = cpAt i
          in
            if not (isWordCp (cp, letAt (i - 1), letAt (i + 1))) then
              scanTokens (i + 1)
            else
              let
                fun scanEnd j =
                  if j >= n then j
                  else if isWordCp (cpAt j, letAt (j - 1), letAt (j + 1)) then scanEnd (j + 1)
                  else j
                val j = scanEnd (i + 1)
                val len = j - i
                val tokStrs = Vector.tabulate (len, fn k => strAt (i + k))
                val tokCps = Vector.tabulate (len, fn k => cpAt (i + k))
                val wordStr = String.concat (Vector.foldr (op ::) [] tokStrs)
                val () =
                  if len <= 24 then wordAcc := wordStr :: !wordAcc
                  else ()
                val () =
                  let
                    fun scanNonAscii k =
                      if k >= len then ()
                      else (
                        if Vector.sub (tokCps, k) >= 128 then
                          addNonAscii (Vector.sub (tokStrs, k), 1.0)
                        else ();
                        scanNonAscii (k + 1)
                      )
                  in
                    scanNonAscii 0
                  end
                val () =
                  if isUnspaced then
                    let
                      fun loop k =
                        if k >= len then ()
                        else
                          let
                            val s1 = Vector.sub (tokStrs, k)
                            val () = addGram (s1, 1.0)
                            val () =
                              if k + 2 <= len then
                                addGram (s1 ^ Vector.sub (tokStrs, k + 1), 1.3)
                              else ()
                            val () =
                              if k + 3 <= len then
                                addGram (s1 ^ Vector.sub (tokStrs, k + 1) ^ Vector.sub (tokStrs, k + 2), 1.6)
                              else ()
                            val () =
                              if k + 4 <= len then
                                addGram (s1 ^ Vector.sub (tokStrs, k + 1) ^ Vector.sub (tokStrs, k + 2)
                                         ^ Vector.sub (tokStrs, k + 3), 1.9)
                              else ()
                          in
                            loop (k + 1)
                          end
                    in
                      loop 0
                    end
                  else
                    let
                      val padLen = len + 2
                      val padded = Vector.tabulate (padLen, fn k =>
                        if k = 0 orelse k = padLen - 1 then "_"
                        else Vector.sub (tokStrs, k - 1))
                      fun loop2 k =
                        if k + 1 >= padLen then ()
                        else (addGram (Vector.sub (padded, k) ^ Vector.sub (padded, k + 1), 0.5);
                              loop2 (k + 1))
                      fun loop3 k =
                        if k + 2 >= padLen then ()
                        else (addGram (Vector.sub (padded, k) ^ Vector.sub (padded, k + 1)
                                       ^ Vector.sub (padded, k + 2), 1.4);
                              loop3 (k + 1))
                      fun loop4 k =
                        if k + 3 >= padLen then ()
                        else (addGram (Vector.sub (padded, k) ^ Vector.sub (padded, k + 1)
                                       ^ Vector.sub (padded, k + 2) ^ Vector.sub (padded, k + 3), 1.9);
                              loop4 (k + 1))
                    in
                      loop2 0;
                      loop3 0;
                      loop4 0
                    end
              in
                scanTokens j
              end
          end

      val () = scanTokens 0

      val wordMap = List.foldl (fn (w, m) => addWeight (m, w, 1.0)) StringMap.empty (!wordAcc)
      val wordsList = StringMap.toList wordMap
      val gramsList = StringMap.toList (!gramMap)
      val nonAsciiList = StringMap.toList (!nonAsciiMap)
      val sumG = List.foldl (fn ((_, w), acc) => acc + w) 0.0 gramsList
      val sumW = List.foldl (fn ((_, w), acc) => acc + 2.5 * w) 0.0 wordsList
    in
      {
        words = wordsList,
        grams = gramsList,
        nonAscii = nonAsciiList,
        totalWeight = sumG + sumW
      }
    end

  fun buildProfileFromRaw (raw : NlpLangData.raw_profile) : profile =
    let
      val sc = #script raw
      val isUnspaced = isUnspacedScript sc
      val wTokens = String.tokens (fn c => c = #" ") (#words raw)

      fun addWords ([], _, wMap, gMap) = (wMap, gMap)
        | addWords (w :: ws, rank, wMap, gMap) =
            let
              val rw = 2.5 / (1.0 + 0.05 * Real.fromInt rank)
              val wNorm = CaseFold.toLowerString (Normalize.nfc w)
              val wMap' = addWeight (wMap, wNorm, rw)
              val feat = extractFeatures isUnspaced wNorm
              val gMap' = List.foldl (fn ((g, gw), acc) => addWeight (acc, g, gw * rw)) gMap (#grams feat)
            in
              addWords (ws, rank + 1, wMap', gMap')
            end

      val (wordWeights, gramWeights0) = addWords (wTokens, 0, StringMap.empty, StringMap.empty)
      val textFeat = extractFeatures isUnspaced (#text raw)
      val gramWeights = List.foldl (fn ((g, gw), acc) => addWeight (acc, g, gw * 1.4)) gramWeights0 (#grams textFeat)

      val sortedGrams = ListSort.sort (fn ((g1, v1), (g2, v2)) =>
        case Real.compare (v2, v1) of
          EQUAL => String.compare (g1, g2)
        | ord => ord) (StringMap.toList gramWeights)

      fun takeN (_, []) = []
        | takeN (0, _) = []
        | takeN (k, x :: xs) = x :: takeN (k - 1, xs)

      val topGrams = takeN (350, sortedGrams)
      val sumG = List.foldl (fn ((_, v), acc) => acc + v) 0.0 topGrams
      val totalG = if sumG > 0.0 then sumG else 1.0
      val sumW = StringMap.foldl (fn (v, acc) => acc + v) 0.0 wordWeights
      val totalW = if sumW > 0.0 then sumW else 1.0

      val normGrams = List.foldl (fn ((g, v), acc) =>
        StringMap.insert (acc, g, Math.ln (1.0 + (v * 1000.0 / totalG) / 0.1)))
        StringMap.empty topGrams
      val normWords = StringMap.map (fn v =>
        Math.ln (1.0 + (v * 1000.0 / totalW) / 0.12)) wordWeights

      val diagChars = decodeNormalizedChars (#diagChars raw)
      val diagLen = Vector.length diagChars
      fun buildDiag (i, acc) =
        if i >= diagLen then acc
        else
          let
            val (_, ch) = Vector.sub (diagChars, i)
            val w = 3.5 / (1.0 + 0.15 * Real.fromInt i)
          in
            buildDiag (i + 1, StringMap.insert (acc, ch, w))
          end
      val diagMap = buildDiag (0, StringMap.empty)
    in
      {
        iso639_1 = #iso639_1 raw,
        iso639_3 = #iso639_3 raw,
        script = sc,
        grams = normGrams,
        words = normWords,
        diag = diagMap
      }
    end

  val builtInProfiles : unit -> profile vector =
    once (fn () => Vector.fromList (List.map buildProfileFromRaw (NlpLangData.rawProfiles ())))

  val defaultDetector : detector = {
    useBuiltIn = true,
    allow = NONE,
    overrides = [],
    indexCache = ref NONE
  }

  fun allBaseProfiles (det : detector) : profile list =
    let
      val base =
        if #useBuiltIn det then Vector.foldr (op ::) [] (builtInProfiles ())
        else []
      fun applyOverride (ov : profile, ps : profile list) : profile list =
        let
          val rest = List.filter (fn p =>
            not (#iso639_1 p = #iso639_1 ov andalso #script p = #script ov)) ps
        in
          ov :: rest
        end
    in
      List.foldl applyOverride base (#overrides det)
    end

  fun activeProfilesList (det : detector) : profile list =
    let
      val allP = allBaseProfiles det
    in
      case #allow det of
        NONE => allP
      | SOME set => List.filter (fn p => StringSet.member (set, #iso639_1 p)) allP
    end

  fun compileIndex (det : detector) : compiled_index =
    case !(#indexCache det) of
      SOME idx => idx
    | NONE =>
        let
          val pvec = Vector.fromList (activeProfilesList det)
          val n = Vector.length pvec
          val gramIdx : (int * real) list StringTable.table = StringTable.new (Int.max (64, n * 180))
          val wordIdx : (int * real) list StringTable.table = StringTable.new (Int.max (64, n * 64))
          val diagIdx : (int * real) list StringTable.table = StringTable.new (Int.max (32, n * 8))

          fun addToTable (tbl, k, idx, w) =
            StringTable.update (tbl, k, fn
              NONE => [(idx, w)]
            | SOME xs => (idx, w) :: xs)

          fun addProf i =
            if i >= n then ()
            else
              let
                val p = Vector.sub (pvec, i)
              in
                StringMap.appi (fn (g, w) => addToTable (gramIdx, g, i, w)) (#grams p);
                StringMap.appi (fn (w, wt) => addToTable (wordIdx, w, i, wt)) (#words p);
                StringMap.appi (fn (ch, wt) => addToTable (diagIdx, ch, i, wt)) (#diag p);
                addProf (i + 1)
              end
          val () = addProf 0
          val compiled = {
            profiles = pvec,
            gramIdx = gramIdx,
            wordIdx = wordIdx,
            diagIdx = diagIdx
          }
          val () = #indexCache det := SOME compiled
        in
          compiled
        end

  fun normalizeLangCode (s : string) : string =
    let
      val n = String.size s
      fun findSep i =
        if i >= n then n
        else
          let val c = String.sub (s, i)
          in if c = #"-" orelse c = #"_" then i else findSep (i + 1) end
      val head = Ascii.toLower (String.substring (s, 0, findSep 0))
    in
      if head = "nb" orelse head = "nn" then "no" else head
    end

  fun withAllowList (langs : string list) (det : detector) : detector =
    let
      val allP = allBaseProfiles det
      val wanted = List.map normalizeLangCode langs
      val wantedSet = StringSet.fromList wanted
      val matched = List.foldl (fn (p, acc) =>
        let
          val i1 = Ascii.toLower (#iso639_1 p)
          val i3 = Ascii.toLower (#iso639_3 p)
        in
          if StringSet.member (wantedSet, i1) orelse StringSet.member (wantedSet, i3) then
            StringSet.add (acc, #iso639_1 p)
          else acc
        end) StringSet.empty allP
      val finalSet =
        case #allow det of
          NONE => matched
        | SOME prev => StringSet.intersection (prev, matched)
    in
      if StringSet.isEmpty finalSet then
        NlpError.fail (NlpError.Vocab, "withAllowList: no supported languages matched allow-list")
      else
        {
          useBuiltIn = #useBuiltIn det,
          allow = SOME finalSet,
          overrides = #overrides det,
          indexCache = ref NONE
        }
    end

  fun supportedLanguages (det : detector) : string list =
    let
      val ps = activeProfilesList det
      val codes = List.map #iso639_1 ps
    in
      ListSort.sortUnique String.compare codes
    end

  fun analyzeScripts (s : string) : {domScript : string, letterCount : int, hasHani : bool} option =
    let
      val n = String.size s
      fun scan (i, counts, letterCount, hasJpan, hasHani) =
        if i >= n then (counts, letterCount, hasJpan, hasHani)
        else
          let
            val (cp, w) = Utf8.next (s, i)
            val isLet = isLetterOrMark cp
            val letterCount' = if isLet then letterCount + 1 else letterCount
          in
            case bucketScript cp of
              NONE => scan (i + w, counts, letterCount', hasJpan, hasHani)
            | SOME sc =>
                let
                  val counts' = StringMap.insertWith (op +) (counts, sc, 1)
                  val hasJpan' = hasJpan orelse sc = "Jpan"
                  val hasHani' = hasHani orelse sc = "Hani"
                in
                  scan (i + w, counts', letterCount', hasJpan', hasHani')
                end
          end
      val (counts, letterCount, hasJpan, hasHani) = scan (0, StringMap.empty, 0, false, false)
    in
      if StringMap.isEmpty counts then NONE
      else
        let
          val mergedCounts =
            if hasJpan andalso hasHani then
              let
                val jCnt = Option.getOpt (StringMap.find (counts, "Jpan"), 0)
                val hCnt = Option.getOpt (StringMap.find (counts, "Hani"), 0)
              in
                StringMap.insert (StringMap.remove (counts, "Hani"), "Jpan", jCnt + hCnt)
              end
            else counts
          val best = StringMap.foldli (fn (sc, cnt, accOpt) =>
            case accOpt of
              NONE => SOME (sc, cnt)
            | SOME (bestSc, bestCnt) =>
                if cnt > bestCnt orelse (cnt = bestCnt andalso sc < bestSc) then SOME (sc, cnt)
                else accOpt) NONE mergedCounts
        in
          case best of
            NONE => NONE
          | SOME (domSc, _) => SOME {domScript = domSc, letterCount = letterCount, hasHani = hasHani}
        end
    end

  fun clampReal (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun detectTopK (det : detector) (k : int) (s : string) : prediction list =
    let
      val () =
        if k < 0 then NlpError.fail (NlpError.Format, "detectTopK: k must be non-negative")
        else ()
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes NlpLimits.defaults, String.size s)
    in
      if k = 0 orelse String.size s = 0 then []
      else
        case analyzeScripts s of
          NONE => []
        | SOME {domScript, letterCount, hasHani = _} =>
            let
              val idx = compileIndex det
              val pvec = #profiles idx
              val nProfs = Vector.length pvec

              fun collectCands targetSc =
                let
                  fun go (i, acc) =
                    if i >= nProfs then List.rev acc
                    else
                      let val p = Vector.sub (pvec, i)
                      in
                        if #script p = targetSc orelse #script p = "Zyyy" then go (i + 1, i :: acc)
                        else go (i + 1, acc)
                      end
                in
                  go (0, [])
                end

              val candIdxs =
                case collectCands domScript of
                  [] =>
                    if domScript = "Jpan" then collectCands "Hani"
                    else if domScript = "Hani" then collectCands "Jpan"
                    else []
                | xs => xs
            in
              if List.null candIdxs then []
              else
                let
                  val activeFlag = Array.array (nProfs, false)
                  val () = List.app (fn i => Array.update (activeFlag, i, true)) candIdxs
                  val scores = Array.array (nProfs, 0.0)
                  val hitWeights = Array.array (nProfs, 0.0)

                  val isUnspaced = isUnspacedScript domScript
                  val feat = extractFeatures isUnspaced s

                  fun applyHits (tbl, items, mult) =
                    List.app (fn (key, cnt) =>
                      case StringTable.find (tbl, key) of
                        NONE => ()
                      | SOME entries =>
                          List.app (fn (pi, wt) =>
                            if Array.sub (activeFlag, pi) then
                              (Array.update (scores, pi, Array.sub (scores, pi) + cnt * mult * wt);
                               Array.update (hitWeights, pi, Array.sub (hitWeights, pi) + cnt * mult))
                            else ()) entries) items

                  val () = applyHits (#gramIdx idx, #grams feat, 1.0)
                  val () = applyHits (#wordIdx idx, #words feat, 2.5)
                  val () = applyHits (#diagIdx idx, #nonAscii feat, 1.0)

                  val rawList = List.map (fn pi =>
                    (pi, Array.sub (scores, pi), Array.sub (hitWeights, pi))) candIdxs

                  (* Deduplicate by iso639_1 keeping highest scoring script variant *)
                  val bestByIso = List.foldl (fn ((pi, sc, hw), m) =>
                    let
                      val iso1 = #iso639_1 (Vector.sub (pvec, pi))
                    in
                      case StringMap.find (m, iso1) of
                        NONE => StringMap.insert (m, iso1, (pi, sc, hw))
                      | SOME (_, oldSc, _) =>
                          if sc > oldSc then StringMap.insert (m, iso1, (pi, sc, hw))
                          else m
                    end) StringMap.empty rawList

                  val cands = ListSort.sort (fn ((pi1, s1, _), (pi2, s2, _)) =>
                    case Real.compare (s2, s1) of
                      EQUAL => String.compare (#iso639_1 (Vector.sub (pvec, pi1)),
                                               #iso639_1 (Vector.sub (pvec, pi2)))
                    | ord => ord) (StringMap.values bestByIso)

                  val m = List.length cands
                  val maxScore = #2 (List.hd cands)
                  val totalW = #totalWeight feat
                  val bestHitW = #3 (List.hd cands)
                  val hitRatio =
                    if totalW > 0.0 then clampReal (0.0, 1.0, bestHitW / totalW)
                    else 0.0
                  val minLetters = if isUnspaced then 2 else 4
                  val lenTarget = if isUnspaced then 3.0 else 6.0
                  val lenFactor = clampReal (0.0, 1.0, Real.fromInt letterCount / lenTarget)

                  val preds =
                    if m = 1 then
                      let
                        val (pi, _, _) = List.hd cands
                        val p = Vector.sub (pvec, pi)
                        val conf =
                          if bestHitW <= 0.0 then 0.15
                          else clampReal (0.15, 0.9999,
                            0.15 + 0.84 * clampReal (0.0, 1.0, hitRatio / 0.15) * lenFactor)
                        val rel = conf >= 0.55 andalso hitRatio >= 0.08 andalso letterCount >= minLetters
                      in
                        [{
                          iso639_1 = #iso639_1 p,
                          iso639_3 = #iso639_3 p,
                          script = #script p,
                          confidence = conf,
                          reliable = rel
                        }]
                      end
                    else
                      let
                        val temp = 1.0 / (1.0 + 0.0035 * totalW)
                        val exps = List.map (fn (_, sc, _) =>
                          Math.exp (clampReal (~60.0, 0.0, temp * (sc - maxScore)))) cands
                        val sumExp = List.foldl (op +) 0.0 exps
                        val qualScale =
                          if bestHitW <= 0.0 then 0.1
                          else (0.25 + 0.75 * clampReal (0.0, 1.0, hitRatio / 0.16)) * lenFactor
                        fun zipBuild ([], _) = []
                          | zipBuild (_, []) = []
                          | zipBuild ((pi, _, _) :: cs, ex :: es) =
                              let
                                val p = Vector.sub (pvec, pi)
                                val post = if sumExp > 0.0 then ex / sumExp else 0.0
                                val conf = clampReal (0.0, 0.9999, post * qualScale)
                                val rel = conf >= 0.55 andalso hitRatio >= 0.08
                                          andalso letterCount >= minLetters
                              in
                                {
                                  iso639_1 = #iso639_1 p,
                                  iso639_3 = #iso639_3 p,
                                  script = #script p,
                                  confidence = conf,
                                  reliable = rel
                                } :: zipBuild (cs, es)
                              end
                      in
                        zipBuild (cands, exps)
                      end

                  fun takeK (_, []) = []
                    | takeK (0, _) = []
                    | takeK (n, x :: xs) = x :: takeK (n - 1, xs)
                in
                  takeK (k, preds)
                end
            end
    end

  fun detect (det : detector) (s : string) : prediction option =
    case detectTopK det 1 s of
      p :: _ => SOME p
    | [] => NONE

  fun detectSegments (det : detector) ({windowChars} : {windowChars : int}) (s : string)
      : (NlpSpan.byte_span * prediction) list =
    let
      val () =
        if windowChars <= 0 then
          NlpError.fail (NlpError.Format, "detectSegments: windowChars must be positive")
        else ()
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes NlpLimits.defaults, String.size s)
      val n = String.size s
    in
      if n = 0 then []
      else
        let
          (* Step 1: decode scalars with byte offsets and script buckets *)
          fun decodeAll (i, acc) =
            if i >= n then Vector.fromList (List.rev acc)
            else
              let
                val (cp, w) = Utf8.next (s, i)
                val scOpt = bucketScript cp
              in
                decodeAll (i + w, (i, i + w, cp, scOpt) :: acc)
              end
          val items = decodeAll (0, [])
          val numItems = Vector.length items

          fun sameScript (a : string, b : string) : bool =
            a = b orelse (a = "Jpan" andalso b = "Hani") orelse (a = "Hani" andalso b = "Jpan")

          fun mergeScriptTag (a : string, b : string) : string =
            if a = "Jpan" orelse b = "Jpan" then "Jpan" else a

          (* Step 2: partition into script-coherent scalar index ranges [loIdx, hiIdx) *)
          fun buildScriptRuns (i, runStart, curScOpt, acc) =
            if i >= numItems then
              if runStart < numItems then List.rev ((runStart, numItems) :: acc)
              else List.rev acc
            else
              let
                val (_, _, _, scOpt) = Vector.sub (items, i)
              in
                case (curScOpt, scOpt) of
                  (NONE, NONE) => buildScriptRuns (i + 1, runStart, NONE, acc)
                | (NONE, SOME sc) => buildScriptRuns (i + 1, runStart, SOME sc, acc)
                | (SOME curSc, NONE) => buildScriptRuns (i + 1, runStart, SOME curSc, acc)
                | (SOME curSc, SOME sc) =>
                    if sameScript (curSc, sc) then
                      buildScriptRuns (i + 1, runStart, SOME (mergeScriptTag (curSc, sc)), acc)
                    else
                      (* Split cleanly right before this new script character *)
                      buildScriptRuns (i + 1, i, SOME sc, (runStart, i) :: acc)
              end

          val scriptRuns = buildScriptRuns (0, 0, NONE, [])

          fun isBreakSpace (cp : int) : bool =
            CodePoint.isWhiteSpace cp

          (* Step 3: split each script run into windows of ~windowChars scalars *)
          fun splitRunWindows ((rLo, rHi), acc) =
            if rLo >= rHi then acc
            else
              let
                fun step wStart accW =
                  if wStart >= rHi then accW
                  else
                    let
                      val target = Int.min (rHi, wStart + windowChars)
                      val rawSplit =
                        if target >= rHi then rHi
                        else
                          let
                            val searchLo = Int.max (wStart + 1, target - 6)
                            val searchHi = Int.min (rHi - 1, target + 8)
                            fun findBack k =
                              if k < searchLo then NONE
                              else if isBreakSpace (#3 (Vector.sub (items, k))) then SOME (k + 1)
                              else findBack (k - 1)
                            fun findFwd k =
                              if k > searchHi then target
                              else if isBreakSpace (#3 (Vector.sub (items, k))) then k + 1
                              else findFwd (k + 1)
                          in
                            case findBack target of
                              SOME pos => pos
                            | NONE => findFwd (target + 1)
                          end
                      val splitAt =
                        if rHi - rawSplit < Int.max (4, windowChars div 2) then rHi
                        else rawSplit
                      val bLo = #1 (Vector.sub (items, wStart))
                      val bHi = #2 (Vector.sub (items, splitAt - 1))
                    in
                      step splitAt ((bLo, bHi) :: accW)
                    end
              in
                step rLo acc
              end

          val rawWindows = List.rev (List.foldl splitRunWindows [] scriptRuns)

          (* Step 4: classify each window, absorbing unclassified boundary spans *)
          fun classifyWindows ([], acc) = List.rev acc
            | classifyWindows ((bLo, bHi) :: rest, acc) =
                let
                  val sub = String.substring (s, bLo, bHi - bLo)
                in
                  case detect det sub of
                    SOME pred => classifyWindows (rest, (bLo, bHi, pred) :: acc)
                  | NONE =>
                      (case acc of
                         (pLo, _, pPred) :: tail =>
                           classifyWindows (rest, (pLo, bHi, pPred) :: tail)
                       | [] =>
                           (case rest of
                              (_, nHi) :: rTail => classifyWindows ((bLo, nHi) :: rTail, acc)
                            | [] => classifyWindows (rest, acc)))
                end

          val classified = classifyWindows (rawWindows, [])

          (* Step 5: coalesce consecutive windows with identical iso639_1 and script,
             re-scoring each merged span once in O(n) total time. *)
          fun mergeSame ([], acc) = List.rev acc
            | mergeSame ((bLo, bHi, pred) :: rest, []) =
                mergeSame (rest, [(bLo, bHi, pred, false)])
            | mergeSame ((bLo, bHi, pred) :: rest, (pLo, pHi, pPred, wasMerged) :: accTail) =
                if #iso639_1 pred = #iso639_1 pPred andalso #script pred = #script pPred then
                  mergeSame (rest, (pLo, bHi, pPred, true) :: accTail)
                else
                  mergeSame (rest, (bLo, bHi, pred, false) :: (pLo, pHi, pPred, wasMerged) :: accTail)

          val merged = mergeSame (classified, [])
        in
          List.map (fn (lo, hi, pred, wasMerged) =>
            let
              val finalPred =
                if wasMerged then
                  Option.getOpt (detect det (String.substring (s, lo, hi - lo)), pred)
                else pred
            in
              (NlpSpan.byteSpan (lo, hi), finalPred)
            end) merged
        end
    end

  fun trainProfile
      ({iso639_1, iso639_3, script} : {iso639_1 : string, iso639_3 : string, script : string})
      (docs : string list)
      (det : detector) : detector =
    let
      val () =
        if String.size iso639_1 = 0 orelse String.size iso639_3 = 0 orelse String.size script = 0 then
          NlpError.fail (NlpError.Format, "trainProfile: iso639_1, iso639_3, and script must be non-empty")
        else ()
      val totalBytes = List.foldl (fn (d, acc) => acc + String.size d) 0 docs
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes NlpLimits.defaults, totalBytes)
      val isUnspaced = isUnspacedScript script

      val (wordWeights, gramWeights, diagWeights) =
        List.foldl (fn (doc, (wAcc, gAcc, dAcc)) =>
          let
            val feat = extractFeatures isUnspaced doc
            val wAcc' = List.foldl (fn ((w, cnt), m) => addWeight (m, w, cnt)) wAcc (#words feat)
            val gAcc' = List.foldl (fn ((g, cnt), m) => addWeight (m, g, cnt)) gAcc (#grams feat)
            val dAcc' = List.foldl (fn ((ch, cnt), m) => addWeight (m, ch, cnt)) dAcc (#nonAscii feat)
          in
            (wAcc', gAcc', dAcc')
          end) (StringMap.empty, StringMap.empty, StringMap.empty) docs
    in
      if StringMap.isEmpty wordWeights andalso StringMap.isEmpty gramWeights then
        NlpError.fail (NlpError.Format, "trainProfile: sample documents yielded no linguistic features")
      else
        let
          val sortedGrams = ListSort.sort (fn ((g1, v1), (g2, v2)) =>
            case Real.compare (v2, v1) of
              EQUAL => String.compare (g1, g2)
            | ord => ord) (StringMap.toList gramWeights)

          fun takeN (_, []) = []
            | takeN (0, _) = []
            | takeN (k, x :: xs) = x :: takeN (k - 1, xs)

          val topGrams = takeN (350, sortedGrams)
          val sumG = List.foldl (fn ((_, v), acc) => acc + v) 0.0 topGrams
          val totalG = if sumG > 0.0 then sumG else 1.0
          val sumW = StringMap.foldl (fn (v, acc) => acc + v) 0.0 wordWeights
          val totalW = if sumW > 0.0 then sumW else 1.0

          val normGrams = List.foldl (fn ((g, v), acc) =>
            StringMap.insert (acc, g, Math.ln (1.0 + (v * 1000.0 / totalG) / 0.1)))
            StringMap.empty topGrams
          val normWords = StringMap.map (fn v =>
            Math.ln (1.0 + (v * 1000.0 / totalW) / 0.12)) wordWeights
          val normDiag = StringMap.map (fn v =>
            clampReal (0.5, 3.0, Math.ln (1.0 + v))) diagWeights

          val prof : profile = {
            iso639_1 = iso639_1,
            iso639_3 = iso639_3,
            script = script,
            grams = normGrams,
            words = normWords,
            diag = normDiag
          }
          val prevOverrides = List.filter (fn p =>
            not (#iso639_1 p = iso639_1 andalso #script p = script)) (#overrides det)
          val allow' =
            case #allow det of
              NONE => NONE
            | SOME set => SOME (StringSet.add (set, iso639_1))
        in
          {
            useBuiltIn = #useBuiltIn det,
            allow = allow',
            overrides = prof :: prevOverrides,
            indexCache = ref NONE
          }
        end
    end
end

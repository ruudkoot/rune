(* Pure-SML Unicode UAX #9 Bidirectional Algorithm over Unicode 18.0.0
   tables in lib/unicode/bidi_data.sml. *)

(* Implements: BIDI *)
structure Bidi :> BIDI =
struct
  structure D = UnicodeBidiData

  val version = D.version

  datatype bidi_class =
      L | R | AL | EN | ES | ET | AN | CS | NSM | BN
    | B | S | WS | ON | LRE | LRO | RLE | RLO | PDF
    | LRI | RLI | FSI | PDI

  datatype bracket_type = BracketOpen | BracketClose
  datatype base_dir = DirAuto | DirLtr | DirRtl
  datatype dir = Ltr | Rtl

  type run = {
    startByte : int,
    endByte : int,
    level : int,
    dir : dir
  }

  (* ---- Internal class codes (matching UnicodeBidiData) ---- *)
  val cL : int = 0
  val cR : int = 1
  val cAL : int = 2
  val cEN : int = 3
  val cES : int = 4
  val cET : int = 5
  val cAN : int = 6
  val cCS : int = 7
  val cNSM : int = 8
  val cBN : int = 9
  val cB : int = 10
  val cS : int = 11
  val cWS : int = 12
  val cON : int = 13
  val cLRE : int = 14
  val cLRO : int = 15
  val cRLE : int = 16
  val cRLO : int = 17
  val cPDF : int = 18
  val cLRI : int = 19
  val cRLI : int = 20
  val cFSI : int = 21
  val cPDI : int = 22

  fun codeToClass k =
    case k of
      0 => L | 1 => R | 2 => AL | 3 => EN | 4 => ES | 5 => ET
    | 6 => AN | 7 => CS | 8 => NSM | 9 => BN | 10 => B | 11 => S
    | 12 => WS | 13 => ON | 14 => LRE | 15 => LRO | 16 => RLE | 17 => RLO
    | 18 => PDF | 19 => LRI | 20 => RLI | 21 => FSI | 22 => PDI
    | _ => L

  fun lookupRange (v : int vector) (cp : int) (defaultVal : int) : int =
    let
      fun go (lo, hi) =
        if lo >= hi then defaultVal
        else
          let
            val m = (lo + hi) div 2
            val a = Vector.sub (v, 3 * m)
            val b = Vector.sub (v, 3 * m + 1)
          in
            if cp < a then go (lo, m)
            else if cp > b then go (m + 1, hi)
            else Vector.sub (v, 3 * m + 2)
          end
    in
      go (0, Vector.length v div 3)
    end

  fun bidiCode (cp : int) : int =
    if cp < 0 orelse cp > 0x10FFFF then cL
    else if cp < 0x100 then Char.ord (String.sub (D.latin1, cp)) - 48
    else lookupRange (D.bidiClass ()) cp cL

  fun bidiClass cp = codeToClass (bidiCode cp)

  fun mirrorCodepoint (cp : int) : int option =
    if cp < 0 orelse cp > 0x10FFFF then NONE
    else
      let
        val v = D.mirror ()
        fun go (lo, hi) =
          if lo >= hi then NONE
          else
            let
              val m = (lo + hi) div 2
              val k = Vector.sub (v, 2 * m)
            in
              if cp < k then go (lo, m)
              else if cp > k then go (m + 1, hi)
              else SOME (Vector.sub (v, 2 * m + 1))
            end
      in
        go (0, Vector.length v div 2)
      end

  fun pairedBracketRaw (cp : int) : (int * bool) option =
    if cp < 0 orelse cp > 0x10FFFF then NONE
    else
      let
        val v = D.brackets ()
        fun go (lo, hi) =
          if lo >= hi then NONE
          else
            let
              val m = (lo + hi) div 2
              val k = Vector.sub (v, 3 * m)
            in
              if cp < k then go (lo, m)
              else if cp > k then go (m + 1, hi)
              else SOME (Vector.sub (v, 3 * m + 1), Vector.sub (v, 3 * m + 2) <> 0)
            end
      in
        go (0, Vector.length v div 3)
      end

  fun pairedBracket cp =
    case pairedBracketRaw cp of
      SOME (p, true) => SOME (p, BracketOpen)
    | SOME (p, false) => SOME (p, BracketClose)
    | NONE => NONE

  fun sortPairs (xs : (int * int) list) : (int * int) list =
    UnicodeUtil.sortBy (fn ((a, _), (b, _)) => a <= b) xs

  (* ---- UAX #9 Bidirectional Algorithm ---- *)

  val maxDepth : int = 125

  fun isIsolateInit (bc : int) : bool =
    bc = cLRI orelse bc = cRLI orelse bc = cFSI

  fun isRemovedByX9 (bc : int) : bool =
    bc = cRLE orelse bc = cLRE orelse bc = cRLO
    orelse bc = cLRO orelse bc = cPDF orelse bc = cBN

  fun isNeutralOrIsolate (bc : int) : bool =
    bc = cB orelse bc = cS orelse bc = cWS orelse bc = cON
    orelse bc = cFSI orelse bc = cLRI orelse bc = cRLI orelse bc = cPDI

  fun isResetByL1 (bc : int) : bool =
    bc = cWS orelse bc = cFSI orelse bc = cLRI orelse bc = cRLI
    orelse bc = cPDI orelse isRemovedByX9 bc

  fun dirOfLevel (lvl : int) : int =
    if lvl mod 2 = 0 then cL else cR

  fun nextEven (lvl : int) : int =
    if lvl mod 2 = 0 then lvl + 2 else lvl + 1

  fun nextOdd (lvl : int) : int =
    if lvl mod 2 = 1 then lvl + 2 else lvl + 1

  fun canonBracket (cp : int) : int =
    if cp = 0x2329 then 0x3008
    else if cp = 0x232A then 0x3009
    else cp

  fun resolveParagraph (cps : int vector, origTypes : int vector,
                        pStart : int, pEnd : int, baseDir : base_dir,
                        levelsArr : int array) : int =
    let
      val len = pEnd - pStart
      (* Single O(len) prepass computing BD8 matching PDIs, X5c FSI directions,
         and P2-P3 paragraph base direction (skipping unmatched PDIs at depth 0). *)
      val matchPdi = Array.array (len, ~1)
      val fsiDir = Array.array (len, 0)
      val autoParaDir =
        let
          fun finish [] = ()
            | finish ((initIdx, scopeDir) :: rest) =
                (Array.update (fsiDir, initIdx, if scopeDir = 1 then 1 else 0);
                 finish rest)
          fun scan (i, topDir, isoStk) =
            if i >= len then
              (finish isoStk; if topDir = 1 then 1 else 0)
            else
              let val bc = Vector.sub (origTypes, pStart + i)
              in
                if isIsolateInit bc then
                  scan (i + 1, topDir, (i, ~1) :: isoStk)
                else if bc = cPDI then
                  (case isoStk of
                     (initIdx, scopeDir) :: rest =>
                       (Array.update (matchPdi, initIdx, i);
                        Array.update (fsiDir, initIdx, if scopeDir = 1 then 1 else 0);
                        scan (i + 1, topDir, rest))
                   | [] =>
                       scan (i + 1, topDir, []))
                else if bc = cL orelse bc = cR orelse bc = cAL then
                  let val d = if bc = cL then 0 else 1
                  in
                    case isoStk of
                      (initIdx, ~1) :: rest =>
                        scan (i + 1, topDir, (initIdx, d) :: rest)
                    | [] =>
                        scan (i + 1, if topDir = ~1 then d else topDir, [])
                    | _ => scan (i + 1, topDir, isoStk)
                  end
                else scan (i + 1, topDir, isoStk)
              end
        in
          scan (0, ~1, [])
        end

      val paraLevel =
        case baseDir of
          DirLtr => 0
        | DirRtl => 1
        | DirAuto => autoParaDir

      val curTypes = Array.tabulate (len, fn i => Vector.sub (origTypes, pStart + i))
      val curLevels = Array.array (len, paraLevel)

      val stack : (int * int * bool) list ref = ref [(paraLevel, 0, false)]
      val overflowIso = ref 0
      val overflowEmb = ref 0
      val validIso = ref 0

      fun topEntry () =
        case !stack of
          e :: _ => e
        | [] => (paraLevel, 0, false)

      fun applyOverride (idx : int, ov : int) =
        if ov = 1 then Array.update (curTypes, idx, cL)
        else if ov = 2 then Array.update (curTypes, idx, cR)
        else ()

      fun pushExplicit (newLvl : int, newOv : int, isIso : bool) =
        if isIso then
          if newLvl <= maxDepth andalso !overflowIso = 0 andalso !overflowEmb = 0 then
            (validIso := !validIso + 1;
             stack := (newLvl, newOv, true) :: !stack)
          else
            overflowIso := !overflowIso + 1
        else
          if newLvl <= maxDepth andalso !overflowIso = 0 andalso !overflowEmb = 0 then
            stack := (newLvl, newOv, false) :: !stack
          else if !overflowIso = 0 then
            overflowEmb := !overflowEmb + 1
          else ()

      fun runX i =
        if i >= len then ()
        else
          let
            val bc = Vector.sub (origTypes, pStart + i)
            val (topLvl, topOv, _) = topEntry ()
          in
            if bc = cRLE then
              (Array.update (curLevels, i, topLvl);
               pushExplicit (nextOdd topLvl, 0, false))
            else if bc = cLRE then
              (Array.update (curLevels, i, topLvl);
               pushExplicit (nextEven topLvl, 0, false))
            else if bc = cRLO then
              (Array.update (curLevels, i, topLvl);
               pushExplicit (nextOdd topLvl, 2, false))
            else if bc = cLRO then
              (Array.update (curLevels, i, topLvl);
               pushExplicit (nextEven topLvl, 1, false))
            else if bc = cRLI then
              (Array.update (curLevels, i, topLvl);
               applyOverride (i, topOv);
               pushExplicit (nextOdd topLvl, 0, true))
            else if bc = cLRI then
              (Array.update (curLevels, i, topLvl);
               applyOverride (i, topOv);
               pushExplicit (nextEven topLvl, 0, true))
            else if bc = cFSI then
              let val d = Array.sub (fsiDir, i)
              in
                Array.update (curLevels, i, topLvl);
                applyOverride (i, topOv);
                pushExplicit (if d = 1 then nextOdd topLvl else nextEven topLvl, 0, true)
              end
            else if bc = cPDI then
              (if !overflowIso > 0 then
                 overflowIso := !overflowIso - 1
               else if !validIso = 0 then ()
               else
                 let
                   fun popToIso [] = [(paraLevel, 0, false)]
                     | popToIso ((_, _, true) :: rest) =
                         (case rest of [] => [(paraLevel, 0, false)] | _ => rest)
                     | popToIso ((_, _, false) :: rest) = popToIso rest
                 in
                   overflowEmb := 0;
                   stack := popToIso (!stack);
                   validIso := !validIso - 1
                 end;
               let val (nl, nov, _) = topEntry ()
               in
                 Array.update (curLevels, i, nl);
                 applyOverride (i, nov)
               end)
            else if bc = cPDF then
              (Array.update (curLevels, i, topLvl);
               if !overflowIso > 0 then ()
               else if !overflowEmb > 0 then overflowEmb := !overflowEmb - 1
               else
                 case !stack of
                   (_, _, false) :: (rest as (_ :: _)) => stack := rest
                 | _ => ())
            else if bc = cB then
              Array.update (curLevels, i, paraLevel)
            else
              (Array.update (curLevels, i, topLvl);
               applyOverride (i, topOv));
            runX (i + 1)
          end

      val () = runX 0

      val nonX9 : int list =
        let
          fun collect (i, acc) =
            if i >= len then List.rev acc
            else if isRemovedByX9 (Vector.sub (origTypes, pStart + i)) then
              collect (i + 1, acc)
            else collect (i + 1, i :: acc)
        in collect (0, []) end

      val runOfChar = Array.array (len, ~1)
      val levelRuns : (int * int * int * int list) vector =
        let
          fun group ([], curLvl, firstIdx, lastIdx, curList, rIdx, acc) =
                let
                  val acc' =
                    if List.null curList then acc
                    else (curLvl, firstIdx, lastIdx, List.rev curList) :: acc
                in Vector.fromList (List.rev acc') end
            | group (idx :: rest, curLvl, firstIdx, lastIdx, curList, rIdx, acc) =
                let val lv = Array.sub (curLevels, idx)
                in
                  if List.null curList then
                    (Array.update (runOfChar, idx, rIdx);
                     group (rest, lv, idx, idx, [idx], rIdx, acc))
                  else if lv = curLvl then
                    (Array.update (runOfChar, idx, rIdx);
                     group (rest, curLvl, firstIdx, idx, idx :: curList, rIdx, acc))
                  else
                    let val rNext = rIdx + 1
                    in
                      Array.update (runOfChar, idx, rNext);
                      group (rest, lv, idx, idx, [idx], rNext,
                             (curLvl, firstIdx, lastIdx, List.rev curList) :: acc)
                    end
                end
        in group (nonX9, paraLevel, ~1, ~1, [], 0, []) end

      val nRuns = Vector.length levelRuns
      val runNext = Array.array (nRuns, ~1)
      val runHasPrev = Array.array (nRuns, false)

      fun linkRuns r =
        if r >= nRuns then ()
        else
          let
            val (rLvl, _, lastIdx, _) = Vector.sub (levelRuns, r)
          in
            if lastIdx >= 0 andalso isIsolateInit (Vector.sub (origTypes, pStart + lastIdx)) then
              let val pdiIdx = Array.sub (matchPdi, lastIdx)
              in
                if pdiIdx >= 0 then
                  let val k = Array.sub (runOfChar, pdiIdx)
                  in
                    if k > r then
                      let val (kLvl, firstK, _, _) = Vector.sub (levelRuns, k)
                      in
                        if kLvl = rLvl andalso firstK = pdiIdx then
                          (Array.update (runNext, r, k);
                           Array.update (runHasPrev, k, true))
                        else ()
                      end
                    else ()
                  end
                else ()
              end
            else ();
            linkRuns (r + 1)
          end

      val () = linkRuns 0

      fun resolveSeq (seqArr : int vector, seqLvl : int, sos : int, eos : int) : unit =
        let
          val m = Vector.length seqArr
          fun getT k = Array.sub (curTypes, Vector.sub (seqArr, k))
          fun setT (k, v) = Array.update (curTypes, Vector.sub (seqArr, k), v)
          fun origT k = Vector.sub (origTypes, pStart + Vector.sub (seqArr, k))
          fun cpAt k = Vector.sub (cps, pStart + Vector.sub (seqArr, k))

          fun runW1 (k, prev) =
            if k >= m then ()
            else
              let val t = getT k
              in
                if t = cNSM then
                  let val nt = if isIsolateInit prev orelse prev = cPDI then cON else prev
                  in setT (k, nt); runW1 (k + 1, nt) end
                else runW1 (k + 1, t)
              end
          val () = runW1 (0, sos)

          fun runW2 (k, lastStrong) =
            if k >= m then ()
            else
              let val t = getT k
              in
                if t = cEN andalso lastStrong = cAL then
                  (setT (k, cAN); runW2 (k + 1, lastStrong))
                else if t = cL orelse t = cR orelse t = cAL then
                  runW2 (k + 1, t)
                else runW2 (k + 1, lastStrong)
              end
          val () = runW2 (0, sos)

          fun runW3 k =
            if k >= m then ()
            else (if getT k = cAL then setT (k, cR) else (); runW3 (k + 1))
          val () = runW3 0

          fun runW4 k =
            if k >= m - 1 then ()
            else
              let
                val t = getT k
                val p = getT (k - 1)
                val nx = getT (k + 1)
              in
                if t = cES andalso p = cEN andalso nx = cEN then setT (k, cEN)
                else if t = cCS andalso p = cEN andalso nx = cEN then setT (k, cEN)
                else if t = cCS andalso p = cAN andalso nx = cAN then setT (k, cAN)
                else ();
                runW4 (k + 1)
              end
          val () = if m >= 3 then runW4 1 else ()

          fun runW5 k =
            if k >= m then ()
            else if getT k = cET then
              let
                fun endEt j = if j < m andalso getT j = cET then endEt (j + 1) else j
                val e = endEt (k + 1)
                val adjEn =
                  (k > 0 andalso getT (k - 1) = cEN)
                  orelse (e < m andalso getT e = cEN)
                fun fill j = if j >= e then () else (setT (j, cEN); fill (j + 1))
              in
                if adjEn then fill k else ();
                runW5 e
              end
            else runW5 (k + 1)
          val () = runW5 0

          fun runW6 k =
            if k >= m then ()
            else
              let val t = getT k
              in
                if t = cES orelse t = cET orelse t = cCS then setT (k, cON) else ();
                runW6 (k + 1)
              end
          val () = runW6 0

          fun runW7 (k, lastStrong) =
            if k >= m then ()
            else
              let val t = getT k
              in
                if t = cEN andalso lastStrong = cL then
                  (setT (k, cL); runW7 (k + 1, lastStrong))
                else if t = cL orelse t = cR then
                  runW7 (k + 1, t)
                else runW7 (k + 1, lastStrong)
              end
          val () = runW7 (0, sos)

          val embDir = dirOfLevel seqLvl
          val oppDir = if embDir = cL then cR else cL

          fun collectBracketPairs () : (int * int) list =
            let
              fun scan (k, stk, stkLen, pairs) =
                if k >= m then pairs
                else if getT k <> cON then scan (k + 1, stk, stkLen, pairs)
                else
                  case pairedBracketRaw (cpAt k) of
                    NONE => scan (k + 1, stk, stkLen, pairs)
                  | SOME (pairCp, isOpen) =>
                      if isOpen then
                        if stkLen >= 63 then pairs
                        else scan (k + 1, (k, canonBracket pairCp) :: stk, stkLen + 1, pairs)
                      else
                        let
                          val want = canonBracket (cpAt k)
                          fun findMatch ([], _) = NONE
                            | findMatch ((oi, expected) :: rest, dropped) =
                                if expected = want then SOME (oi, rest, dropped + 1)
                                else findMatch (rest, dropped + 1)
                        in
                          case findMatch (stk, 0) of
                            NONE => scan (k + 1, stk, stkLen, pairs)
                          | SOME (oi, rest, dropped) =>
                              scan (k + 1, rest, stkLen - dropped, (oi, k) :: pairs)
                        end
            in
              sortPairs (scan (0, [], 0, []))
            end

          fun strongForN0 t =
            if t = cL then SOME cL
            else if t = cR orelse t = cEN orelse t = cAN then SOME cR
            else NONE

          fun propagateNsm (idx : int, dirT : int) =
            let
              fun lp j =
                if j >= m then ()
                else if origT j = cNSM then (setT (j, dirT); lp (j + 1))
                else ()
            in lp (idx + 1) end

          fun resolvePair (oIdx : int, cIdx : int) =
            let
              fun scanInner (k, foundEmb, foundOpp) =
                if k >= cIdx then (foundEmb, foundOpp)
                else
                  case strongForN0 (getT k) of
                    SOME s =>
                      if s = embDir then (true, foundOpp)
                      else scanInner (k + 1, foundEmb, true)
                  | NONE => scanInner (k + 1, foundEmb, foundOpp)
              val (hasEmb, hasOpp) = scanInner (oIdx + 1, false, false)
              val chosenOpt =
                if hasEmb then SOME embDir
                else if hasOpp then
                  let
                    fun scanBack k =
                      if k < 0 then SOME sos
                      else
                        case strongForN0 (getT k) of
                          SOME s => SOME s
                        | NONE => scanBack (k - 1)
                  in
                    case scanBack (oIdx - 1) of
                      SOME ctx => SOME (if ctx = oppDir then oppDir else embDir)
                    | NONE => SOME embDir
                  end
                else NONE
            in
              case chosenOpt of
                NONE => ()
              | SOME d =>
                  (setT (oIdx, d); setT (cIdx, d);
                   propagateNsm (oIdx, d); propagateNsm (cIdx, d))
            end

          val () = List.app resolvePair (collectBracketPairs ())

          fun strongForN1 t =
            if t = cL then SOME cL
            else if t = cR orelse t = cEN orelse t = cAN then SOME cR
            else NONE

          fun runN1N2 k =
            if k >= m then ()
            else if isNeutralOrIsolate (getT k) then
              let
                fun endNi j = if j < m andalso isNeutralOrIsolate (getT j) then endNi (j + 1) else j
                val e = endNi (k + 1)
                val leftDir =
                  if k = 0 then sos
                  else (case strongForN1 (getT (k - 1)) of SOME s => s | NONE => embDir)
                val rightDir =
                  if e >= m then eos
                  else (case strongForN1 (getT e) of SOME s => s | NONE => embDir)
                val fillT = if leftDir = rightDir then leftDir else embDir
                fun fill j = if j >= e then () else (setT (j, fillT); fill (j + 1))
              in
                fill k;
                runN1N2 e
              end
            else runN1N2 (k + 1)
          val () = runN1N2 0

          fun runI k =
            if k >= m then ()
            else
              let
                val idx = Vector.sub (seqArr, k)
                val t = getT k
                val newLv =
                  if seqLvl mod 2 = 0 then
                    if t = cR then seqLvl + 1
                    else if t = cAN orelse t = cEN then seqLvl + 2
                    else seqLvl
                  else
                    if t = cL orelse t = cEN orelse t = cAN then seqLvl + 1
                    else seqLvl
              in
                Array.update (curLevels, idx, newLv);
                runI (k + 1)
              end
        in
          runI 0
        end

      fun prevNonX9Level (firstRunIdx : int) : int =
        if firstRunIdx <= 0 then paraLevel
        else #1 (Vector.sub (levelRuns, firstRunIdx - 1))

      fun nextNonX9Level (lastRunIdx : int) : int =
        let
          val (_, _, lastChar, _) = Vector.sub (levelRuns, lastRunIdx)
          val endsIso = lastChar >= 0 andalso isIsolateInit (Vector.sub (origTypes, pStart + lastChar))
        in
          if endsIso orelse lastRunIdx + 1 >= nRuns then paraLevel
          else #1 (Vector.sub (levelRuns, lastRunIdx + 1))
        end

      fun processSeqs r =
        if r >= nRuns then ()
        else
          (if not (Array.sub (runHasPrev, r)) then
             let
               val (seqLvl, _, _, _) = Vector.sub (levelRuns, r)
               fun gather (k, acc, lastR) =
                 let
                   val (_, _, _, idxs) = Vector.sub (levelRuns, k)
                   val acc' = List.revAppend (idxs, acc)
                   val nxt = Array.sub (runNext, k)
                 in
                   if nxt >= 0 then gather (nxt, acc', nxt)
                   else (Vector.fromList (List.rev acc'), lastR)
                 end
               val (seqVec, lastR) = gather (r, [], r)
               val sos = dirOfLevel (Int.max (seqLvl, prevNonX9Level r))
               val eos = dirOfLevel (Int.max (seqLvl, nextNonX9Level lastR))
             in
               resolveSeq (seqVec, seqLvl, sos, eos)
             end
           else ();
           processSeqs (r + 1))

      val () = processSeqs 0

      fun fixX9 (i, prevLv) =
        if i >= len then ()
        else if isRemovedByX9 (Vector.sub (origTypes, pStart + i)) then
          (Array.update (curLevels, i, prevLv); fixX9 (i + 1, prevLv))
        else fixX9 (i + 1, Array.sub (curLevels, i))
      val () = fixX9 (0, paraLevel)

      fun resetBack k =
        if k < 0 then ()
        else if isResetByL1 (Vector.sub (origTypes, pStart + k)) then
          (Array.update (curLevels, k, paraLevel); resetBack (k - 1))
        else ()

      fun runL1 i =
        if i >= len then resetBack (len - 1)
        else
          let val bc = Vector.sub (origTypes, pStart + i)
          in
            if bc = cS orelse bc = cB then
              (Array.update (curLevels, i, paraLevel); resetBack (i - 1))
            else ();
            runL1 (i + 1)
          end
      val () = runL1 0

      fun copyOut i =
        if i >= len then ()
        else (Array.update (levelsArr, pStart + i, Array.sub (curLevels, i)); copyOut (i + 1))
      val () = copyOut 0
    in
      paraLevel
    end

  fun resolveLevels (baseDir : base_dir) (cps : int vector) : {baseLevel : int, levels : int vector} =
    let
      val n = Vector.length cps
    in
      if n = 0 then
        {baseLevel = (case baseDir of DirRtl => 1 | _ => 0), levels = Vector.fromList []}
      else
        let
          val origTypes = Vector.tabulate (n, fn i => bidiCode (Vector.sub (cps, i)))
          val levelsArr = Array.array (n, 0)
          fun splitParas (i, firstBase) =
            if i >= n then firstBase
            else
              let
                fun findEnd j =
                  if j >= n then n
                  else if Vector.sub (origTypes, j) = cB then
                    if Vector.sub (cps, j) = 0x0D
                       andalso j + 1 < n
                       andalso Vector.sub (cps, j + 1) = 0x0A
                    then j + 2
                    else j + 1
                  else findEnd (j + 1)
                val pEnd = findEnd i
                val lv = resolveParagraph (cps, origTypes, i, pEnd, baseDir, levelsArr)
                val fb = case firstBase of NONE => SOME lv | SOME _ => firstBase
              in
                splitParas (pEnd, fb)
              end
          val baseLevel = case splitParas (0, NONE) of SOME lv => lv | NONE => 0
        in
          {baseLevel = baseLevel, levels = Array.vector levelsArr}
        end
    end

  fun itemize (baseDir : base_dir) (s : string) : {baseLevel : int, runs : run list} =
    let
      val nBytes = String.size s
      fun decode (i, acc) =
        if i >= nBytes then Vector.fromList (List.rev acc)
        else
          let val (cp, len) = Utf8.next (s, i)
          in decode (i + len, (cp, i, i + len) :: acc) end
      val chars = decode (0, [])
      val n = Vector.length chars
    in
      if n = 0 then
        {baseLevel = (case baseDir of DirRtl => 1 | _ => 0), runs = []}
      else
        let
          val cps = Vector.tabulate (n, fn i => #1 (Vector.sub (chars, i)))
          val {baseLevel, levels} = resolveLevels baseDir cps
          fun buildRuns (i, acc) =
            if i >= n then List.rev acc
            else
              let
                val lv = Vector.sub (levels, i)
                fun endLvl j =
                  if j < n andalso Vector.sub (levels, j) = lv then endLvl (j + 1) else j
                val lvEnd = endLvl (i + 1)
                val r : run = {
                  startByte = #2 (Vector.sub (chars, i)),
                  endByte = #3 (Vector.sub (chars, lvEnd - 1)),
                  level = lv,
                  dir = if lv mod 2 = 0 then Ltr else Rtl
                }
              in
                buildRuns (lvEnd, r :: acc)
              end
        in
          {baseLevel = baseLevel, runs = buildRuns (0, [])}
        end
    end

  fun reorderByLevel (getLevel : 'a -> int) (runs : 'a list) : 'a list =
    case runs of
      [] => []
    | [_] => runs
    | _ =>
        let
          val arr = Array.fromList runs
          val n = Array.length arr
          val lvls = Array.tabulate (n, fn i => getLevel (Array.sub (arr, i)))
          val minOddOpt =
            Array.foldl (fn (lv, acc) =>
              if lv > 0 andalso lv mod 2 = 1 then
                (case acc of NONE => SOME lv | SOME m => SOME (Int.min (lv, m)))
              else acc) NONE lvls
        in
          case minOddOpt of
            NONE => runs
          | SOME minOdd =>
              let
                fun collectLvls (i, acc) =
                  if i >= n then acc
                  else
                    let val lv = Array.sub (lvls, i)
                    in collectLvls (i + 1, if lv >= minOdd then lv :: acc else acc) end
                fun dedupDesc ([], acc) = acc
                  | dedupDesc (x :: rest, []) = dedupDesc (rest, [x])
                  | dedupDesc (x :: rest, acc as (y :: _)) =
                      if x = y then dedupDesc (rest, acc)
                      else dedupDesc (rest, x :: acc)
                val sortedAsc = UnicodeUtil.sortBy (op <=) (collectLvls (0, []))
                val descLvls = dedupDesc (sortedAsc, [])

                fun revRange (lo, hi) =
                  if lo >= hi then ()
                  else
                    let
                      val a = Array.sub (arr, lo)
                      val b = Array.sub (arr, hi)
                      val la = Array.sub (lvls, lo)
                      val lb = Array.sub (lvls, hi)
                    in
                      Array.update (arr, lo, b);
                      Array.update (arr, hi, a);
                      Array.update (lvls, lo, lb);
                      Array.update (lvls, hi, la);
                      revRange (lo + 1, hi - 1)
                    end

                fun reverseGe threshold =
                  let
                    fun scan i =
                      if i >= n then ()
                      else if Array.sub (lvls, i) >= threshold then
                        let
                          fun findEnd j =
                            if j < n andalso Array.sub (lvls, j) >= threshold then findEnd (j + 1)
                            else j
                          val e = findEnd (i + 1)
                        in
                          revRange (i, e - 1);
                          scan e
                        end
                      else scan (i + 1)
                  in
                    scan 0
                  end

                fun runPasses [] = ()
                  | runPasses (lvl :: rest) =
                      let
                        val nextFloor =
                          case rest of
                            nxt :: _ => nxt
                          | [] => minOdd - 1
                      in
                        if (lvl - nextFloor) mod 2 = 1 then reverseGe lvl else ();
                        runPasses rest
                      end

                fun toList (i, acc) =
                  if i < 0 then acc
                  else toList (i - 1, Array.sub (arr, i) :: acc)
              in
                runPasses descLvls;
                toList (n - 1, [])
              end
        end

  fun reorderVisual (runs : run list) : run list =
    reorderByLevel #level runs
end

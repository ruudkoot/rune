(* Pure-SML Unicode UAX #9 Bidirectional Algorithm (rules P2-P3, X1-X10, W1-W7,
   N0-N2, I1-I2, L1-L4), UAX #24 Script Itemization, and UAX #14 Line Breaking. *)

(* Implements: FONT_BIDI *)
structure FontBidi :> FONT_BIDI =
struct
  structure U = FontUcdTables

  datatype base_dir = DirAuto | DirLtr | DirRtl
  datatype dir = Ltr | Rtl
  datatype break_kind = BreakMandatory | BreakAllowed | BreakProhibited

  type bidi_run = {
    startByte : int,
    endByte : int,
    level : int,
    dir : dir,
    script : string
  }

  (* ---- UTF-8 decoding with byte offsets ---- *)

  type char_rec = {
    cp : int,
    startByte : int,
    endByte : int
  }

  fun decodeChars (s : string) : char_rec vector =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val (cp, len) = Utf8.next (s, i)
          in lp (i + len, {cp = cp, startByte = i, endByte = i + len} :: acc) end
    in lp (0, []) end

  (* ---- Public codepoint queries ---- *)

  fun mirrorCodepoint (cp : int) : int option = U.mirrorCodepoint cp

  fun scriptOf (cp : int) : string = U.scriptTag cp

  (* ---- UAX #9 Bidirectional Algorithm ---- *)

  val maxDepth : int = 125

  fun isIsolateInit (bc : int) : bool =
    bc = U.bcLRI orelse bc = U.bcRLI orelse bc = U.bcFSI

  fun isRemovedByX9 (bc : int) : bool =
    bc = U.bcRLE orelse bc = U.bcLRE orelse bc = U.bcRLO
    orelse bc = U.bcLRO orelse bc = U.bcPDF orelse bc = U.bcBN

  fun isNeutralOrIsolate (bc : int) : bool =
    bc = U.bcB orelse bc = U.bcS orelse bc = U.bcWS orelse bc = U.bcON
    orelse bc = U.bcFSI orelse bc = U.bcLRI orelse bc = U.bcRLI orelse bc = U.bcPDI

  fun isResetByL1 (bc : int) : bool =
    bc = U.bcWS orelse bc = U.bcFSI orelse bc = U.bcLRI orelse bc = U.bcRLI
    orelse bc = U.bcPDI orelse isRemovedByX9 bc

  fun dirOfLevel (lvl : int) : int =
    if lvl mod 2 = 0 then U.bcL else U.bcR

  fun nextEven (lvl : int) : int =
    if lvl mod 2 = 0 then lvl + 2 else lvl + 1

  fun nextOdd (lvl : int) : int =
    if lvl mod 2 = 1 then lvl + 2 else lvl + 1

  (* P2/P3 first strong character scan skipping isolate spans *)
  fun detectStrongDir (origTypes : int vector, startIdx : int, endIdx : int) : int =
    let
      fun scan (i, isoDepth) =
        if i >= endIdx then 0
        else
          let val bc = Vector.sub (origTypes, i)
          in
            if isIsolateInit bc then scan (i + 1, isoDepth + 1)
            else if bc = U.bcPDI then
              if isoDepth > 0 then scan (i + 1, isoDepth - 1)
              else 0 (* End of enclosing FSI span *)
            else if isoDepth > 0 then scan (i + 1, isoDepth)
            else if bc = U.bcL then 0
            else if bc = U.bcR orelse bc = U.bcAL then 1
            else scan (i + 1, 0)
          end
    in scan (startIdx, 0) end

  (* Canonical equivalence for BD16 paired brackets (U+2329/U+3008, U+232A/U+3009) *)
  fun canonBracket (cp : int) : int =
    if cp = 0x2329 then 0x3008
    else if cp = 0x232A then 0x3009
    else cp

  (* Resolve one paragraph slice [pStart, pEnd) writing resolved levels into levelsArr *)
  fun resolveParagraph (chars : char_rec vector, origTypes : int vector,
                        pStart : int, pEnd : int, baseDir : base_dir,
                        levelsArr : int array) : int =
    let
      val paraLevel =
        case baseDir of
          DirLtr => 0
        | DirRtl => 1
        | DirAuto => detectStrongDir (origTypes, pStart, pEnd)

      val len = pEnd - pStart
      val curTypes = Array.tabulate (len, fn i => Vector.sub (origTypes, pStart + i))
      val curLevels = Array.array (len, paraLevel)

      (* X1..X8: directional status stack *)
      (* Stack entry: (level, override: 0=N, 1=L, 2=R, isIsolate) *)
      val stack : (int * int * bool) list ref = ref [(paraLevel, 0, false)]
      val overflowIso = ref 0
      val overflowEmb = ref 0
      val validIso = ref 0

      fun topEntry () =
        case !stack of
          e :: _ => e
        | [] => (paraLevel, 0, false)

      fun applyOverride (idx : int, ov : int) =
        if ov = 1 then Array.update (curTypes, idx, U.bcL)
        else if ov = 2 then Array.update (curTypes, idx, U.bcR)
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
            if bc = U.bcRLE then
              (Array.update (curLevels, i, topLvl);
               pushExplicit (nextOdd topLvl, 0, false))
            else if bc = U.bcLRE then
              (Array.update (curLevels, i, topLvl);
               pushExplicit (nextEven topLvl, 0, false))
            else if bc = U.bcRLO then
              (Array.update (curLevels, i, topLvl);
               pushExplicit (nextOdd topLvl, 2, false))
            else if bc = U.bcLRO then
              (Array.update (curLevels, i, topLvl);
               pushExplicit (nextEven topLvl, 1, false))
            else if bc = U.bcRLI then
              (Array.update (curLevels, i, topLvl);
               applyOverride (i, topOv);
               pushExplicit (nextOdd topLvl, 0, true))
            else if bc = U.bcLRI then
              (Array.update (curLevels, i, topLvl);
               applyOverride (i, topOv);
               pushExplicit (nextEven topLvl, 0, true))
            else if bc = U.bcFSI then
              let val fsiDir = detectStrongDir (origTypes, pStart + i + 1, pEnd)
              in
                Array.update (curLevels, i, topLvl);
                applyOverride (i, topOv);
                pushExplicit (if fsiDir = 1 then nextOdd topLvl else nextEven topLvl, 0, true)
              end
            else if bc = U.bcPDI then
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
            else if bc = U.bcPDF then
              (Array.update (curLevels, i, topLvl);
               if !overflowIso > 0 then ()
               else if !overflowEmb > 0 then overflowEmb := !overflowEmb - 1
               else
                 case !stack of
                   (_, _, false) :: (rest as (_ :: _)) => stack := rest
                 | _ => ())
            else if bc = U.bcB then
              Array.update (curLevels, i, paraLevel)
            else
              (Array.update (curLevels, i, topLvl);
               applyOverride (i, topOv));
            runX (i + 1)
          end

      val () = runX 0

      (* X10: Build level runs (excluding X9 removed chars) and isolating run sequences *)
      val nonX9 : int list =
        let
          fun collect (i, acc) =
            if i >= len then List.rev acc
            else if isRemovedByX9 (Vector.sub (origTypes, pStart + i)) then
              collect (i + 1, acc)
            else collect (i + 1, i :: acc)
        in collect (0, []) end

      (* Partition nonX9 into contiguous level runs *)
      val levelRuns : (int * int list) vector =
        let
          fun group ([], curLvl, curList, acc) =
                let val acc' = if List.null curList then acc else (curLvl, List.rev curList) :: acc
                in Vector.fromList (List.rev acc') end
            | group (idx :: rest, curLvl, curList, acc) =
                let val lv = Array.sub (curLevels, idx)
                in
                  if List.null curList then group (rest, lv, [idx], acc)
                  else if lv = curLvl then group (rest, curLvl, idx :: curList, acc)
                  else group (rest, lv, [idx], (curLvl, List.rev curList) :: acc)
                end
        in group (nonX9, paraLevel, [], []) end

      val nRuns = Vector.length levelRuns

      (* Match isolate initiators at end of run r to PDI at start of later run at same level *)
      val runNext = Array.array (nRuns, ~1)
      val runHasPrev = Array.array (nRuns, false)

      fun lastElem [] = ~1
        | lastElem [x] = x
        | lastElem (_ :: r) = lastElem r

      fun linkRuns r =
        if r >= nRuns then ()
        else
          let
            val (rLvl, rIdxs) = Vector.sub (levelRuns, r)
            val lastIdx = lastElem rIdxs
          in
            if lastIdx >= 0 andalso isIsolateInit (Vector.sub (origTypes, pStart + lastIdx)) then
              let
                fun findPdi (k, depth) =
                  if k >= nRuns then ()
                  else
                    let
                      val (kLvl, kIdxs) = Vector.sub (levelRuns, k)
                      val firstK = case kIdxs of h :: _ => h | [] => ~1
                      val lastK = lastElem kIdxs
                      val firstIsPdi =
                        firstK >= 0 andalso Vector.sub (origTypes, pStart + firstK) = U.bcPDI
                    in
                      if firstIsPdi andalso kLvl = rLvl andalso depth = 0 then
                        (Array.update (runNext, r, k);
                         Array.update (runHasPrev, k, true))
                      else
                        let
                          val d1 = if firstIsPdi andalso depth > 0 then depth - 1 else depth
                          val d2 =
                            if lastK >= 0 andalso isIsolateInit (Vector.sub (origTypes, pStart + lastK))
                            then d1 + 1 else d1
                        in
                          findPdi (k + 1, d2)
                        end
                    end
              in
                findPdi (r + 1, 0)
              end
            else ();
            linkRuns (r + 1)
          end

      val () = linkRuns 0

      (* Resolve W1-W7, N0-N2, I1-I2 for a single isolating run sequence *)
      fun resolveSeq (seqArr : int vector, seqLvl : int, sos : int, eos : int) : unit =
        let
          val m = Vector.length seqArr
          fun getT k = Array.sub (curTypes, Vector.sub (seqArr, k))
          fun setT (k, v) = Array.update (curTypes, Vector.sub (seqArr, k), v)
          fun origT k = Vector.sub (origTypes, pStart + Vector.sub (seqArr, k))
          fun cpAt k = #cp (Vector.sub (chars, pStart + Vector.sub (seqArr, k)))

          (* W1: NSM *)
          fun runW1 (k, prev) =
            if k >= m then ()
            else
              let val t = getT k
              in
                if t = U.bcNSM then
                  let val nt = if isIsolateInit prev orelse prev = U.bcPDI then U.bcON else prev
                  in setT (k, nt); runW1 (k + 1, nt) end
                else runW1 (k + 1, t)
              end
          val () = runW1 (0, sos)

          (* W2: EN -> AN after AL *)
          fun runW2 (k, lastStrong) =
            if k >= m then ()
            else
              let val t = getT k
              in
                if t = U.bcEN andalso lastStrong = U.bcAL then
                  (setT (k, U.bcAN); runW2 (k + 1, lastStrong))
                else if t = U.bcL orelse t = U.bcR orelse t = U.bcAL then
                  runW2 (k + 1, t)
                else runW2 (k + 1, lastStrong)
              end
          val () = runW2 (0, sos)

          (* W3: AL -> R *)
          fun runW3 k =
            if k >= m then ()
            else (if getT k = U.bcAL then setT (k, U.bcR) else (); runW3 (k + 1))
          val () = runW3 0

          (* W4: single ES/CS between EN/AN *)
          fun runW4 k =
            if k >= m - 1 then ()
            else
              let
                val t = getT k
                val p = getT (k - 1)
                val nx = getT (k + 1)
              in
                if t = U.bcES andalso p = U.bcEN andalso nx = U.bcEN then setT (k, U.bcEN)
                else if t = U.bcCS andalso p = U.bcEN andalso nx = U.bcEN then setT (k, U.bcEN)
                else if t = U.bcCS andalso p = U.bcAN andalso nx = U.bcAN then setT (k, U.bcAN)
                else ();
                runW4 (k + 1)
              end
          val () = if m >= 3 then runW4 1 else ()

          (* W5: ET sequences adjacent to EN -> EN *)
          fun runW5 k =
            if k >= m then ()
            else if getT k = U.bcET then
              let
                fun endEt j = if j < m andalso getT j = U.bcET then endEt (j + 1) else j
                val e = endEt (k + 1)
                val adjEn =
                  (k > 0 andalso getT (k - 1) = U.bcEN)
                  orelse (e < m andalso getT e = U.bcEN)
                fun fill j = if j >= e then () else (setT (j, U.bcEN); fill (j + 1))
              in
                if adjEn then fill k else ();
                runW5 e
              end
            else runW5 (k + 1)
          val () = runW5 0

          (* W6: remaining ES, ET, CS -> ON *)
          fun runW6 k =
            if k >= m then ()
            else
              let val t = getT k
              in
                if t = U.bcES orelse t = U.bcET orelse t = U.bcCS then setT (k, U.bcON) else ();
                runW6 (k + 1)
              end
          val () = runW6 0

          (* W7: EN -> L if previous strong type is L *)
          fun runW7 (k, lastStrong) =
            if k >= m then ()
            else
              let val t = getT k
              in
                if t = U.bcEN andalso lastStrong = U.bcL then
                  (setT (k, U.bcL); runW7 (k + 1, lastStrong))
                else if t = U.bcL orelse t = U.bcR then
                  runW7 (k + 1, t)
                else runW7 (k + 1, lastStrong)
              end
          val () = runW7 (0, sos)

          (* N0: Paired brackets (BD16, max stack depth 63) *)
          val embDir = dirOfLevel seqLvl
          val oppDir = if embDir = U.bcL then U.bcR else U.bcL

          fun collectBracketPairs () : (int * int) list =
            let
              fun scan (k, stk, stkLen, pairs) =
                if k >= m then pairs
                else if getT k <> U.bcON then scan (k + 1, stk, stkLen, pairs)
                else
                  case U.pairedBracket (cpAt k) of
                    NONE => scan (k + 1, stk, stkLen, pairs)
                  | SOME (pairCp, isOpen) =>
                      if isOpen then
                        if stkLen >= 63 then pairs (* BD16: stop if stack > 63 *)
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
              val rawPairs = scan (0, [], 0, [])
              fun sortByOpen xs =
                let
                  fun ins (x as (a, _), []) = [x]
                    | ins (x as (a, _), (y as (b, _)) :: ys) =
                        if a <= b then x :: y :: ys else y :: ins (x, ys)
                in List.foldl ins [] xs end
            in
              sortByOpen rawPairs
            end

          fun strongForN0 t =
            if t = U.bcL then SOME U.bcL
            else if t = U.bcR orelse t = U.bcEN orelse t = U.bcAN then SOME U.bcR
            else NONE

          fun propagateNsm (idx : int, dirT : int) =
            let
              fun lp j =
                if j >= m then ()
                else if origT j = U.bcNSM then (setT (j, dirT); lp (j + 1))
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

          (* N1 & N2: Neutrals *)
          fun strongForN1 t =
            if t = U.bcL then SOME U.bcL
            else if t = U.bcR orelse t = U.bcEN orelse t = U.bcAN then SOME U.bcR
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

          (* I1 & I2: Implicit levels *)
          fun runI k =
            if k >= m then ()
            else
              let
                val idx = Vector.sub (seqArr, k)
                val t = getT k
                val newLv =
                  if seqLvl mod 2 = 0 then
                    if t = U.bcR then seqLvl + 1
                    else if t = U.bcAN orelse t = U.bcEN then seqLvl + 2
                    else seqLvl
                  else
                    if t = U.bcL orelse t = U.bcEN orelse t = U.bcAN then seqLvl + 1
                    else seqLvl
              in
                Array.update (curLevels, idx, newLv);
                runI (k + 1)
              end
        in
          runI 0
        end

      (* Traverse each isolating run sequence head *)
      fun prevNonX9Level (firstRunIdx : int) : int =
        if firstRunIdx <= 0 then paraLevel
        else #1 (Vector.sub (levelRuns, firstRunIdx - 1))

      fun nextNonX9Level (lastRunIdx : int) : int =
        let
          val (_, lastIdxs) = Vector.sub (levelRuns, lastRunIdx)
          val lastChar = lastElem lastIdxs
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
               val (seqLvl, _) = Vector.sub (levelRuns, r)
               fun gather (k, acc, lastR) =
                 let
                   val (_, idxs) = Vector.sub (levelRuns, k)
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

      (* Propagate resolved levels to X9-removed chars (preceding level or paraLevel) *)
      fun fixX9 (i, prevLv) =
        if i >= len then ()
        else if isRemovedByX9 (Vector.sub (origTypes, pStart + i)) then
          (Array.update (curLevels, i, prevLv); fixX9 (i + 1, prevLv))
        else fixX9 (i + 1, Array.sub (curLevels, i))
      val () = fixX9 (0, paraLevel)

      (* L1: Reset S, B, and trailing WS/isolate/X9 before S, B, or end of paragraph *)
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
            if bc = U.bcS orelse bc = U.bcB then
              (Array.update (curLevels, i, paraLevel); resetBack (i - 1))
            else ();
            runL1 (i + 1)
          end
      val () = runL1 0

      (* Copy into global levelsArr *)
      fun copyOut i =
        if i >= len then ()
        else (Array.update (levelsArr, pStart + i, Array.sub (curLevels, i)); copyOut (i + 1))
      val () = copyOut 0
    in
      paraLevel
    end

  (* ---- UAX #24 Script resolution on a BiDi level run ---- *)

  fun isCommonOrInherited (sc : string) : bool =
    sc = "Zyyy" orelse sc = "Zinh" orelse sc = "Zzzz"

  fun resolveScriptsForRange (chars : char_rec vector, startIdx : int, endIdx : int)
      : string array =
    let
      val len = endIdx - startIdx
      val scArr = Array.tabulate (len, fn i => U.scriptTag (#cp (Vector.sub (chars, startIdx + i))))
      (* Find first concrete script in run *)
      fun findFirst i =
        if i >= len then "Latn"
        else
          let val s = Array.sub (scArr, i)
          in if isCommonOrInherited s then findFirst (i + 1) else s end
      val firstConcrete = findFirst 0
      (* Resolve Common/Inherited to active script, pairing brackets *)
      fun resolve (i, curSc, brStack) =
        if i >= len then ()
        else
          let
            val cp = #cp (Vector.sub (chars, startIdx + i))
            val sc = Array.sub (scArr, i)
          in
            if not (isCommonOrInherited sc) then
              resolve (i + 1, sc, brStack)
            else
              case U.pairedBracket cp of
                SOME (pairCp, true) =>
                  (Array.update (scArr, i, curSc);
                   resolve (i + 1, curSc, (canonBracket pairCp, curSc) :: brStack))
              | SOME (_, false) =>
                  let
                    val want = canonBracket cp
                    fun popMatch [] = (curSc, [])
                      | popMatch ((expCp, openSc) :: rest) =
                          if expCp = want then (openSc, rest)
                          else popMatch rest
                    val (useSc, restStk) = popMatch brStack
                  in
                    Array.update (scArr, i, useSc);
                    resolve (i + 1, curSc, restStk)
                  end
              | NONE =>
                  (Array.update (scArr, i, curSc);
                   resolve (i + 1, curSc, brStack))
          end
      val () = resolve (0, firstConcrete, [])
    in
      scArr
    end

  fun itemize (baseDir : base_dir) (s : string) : {baseLevel : int, runs : bidi_run list} =
    let
      val chars = decodeChars s
      val n = Vector.length chars
    in
      if n = 0 then
        {baseLevel = case baseDir of DirRtl => 1 | _ => 0, runs = []}
      else
        let
          val origTypes = Vector.tabulate (n, fn i => U.bidiClass (#cp (Vector.sub (chars, i))))
          val levelsArr = Array.array (n, 0)

          (* Split into paragraphs at B (keeping CR+LF together) *)
          fun splitParas (i, firstBase) =
            if i >= n then firstBase
            else
              let
                fun findEnd j =
                  if j >= n then n
                  else if Vector.sub (origTypes, j) = U.bcB then
                    if #cp (Vector.sub (chars, j)) = 0x0D
                       andalso j + 1 < n
                       andalso #cp (Vector.sub (chars, j + 1)) = 0x0A
                    then j + 2
                    else j + 1
                  else findEnd (j + 1)
                val pEnd = findEnd i
                val lv = resolveParagraph (chars, origTypes, i, pEnd, baseDir, levelsArr)
                val fb = case firstBase of NONE => SOME lv | SOME _ => firstBase
              in
                splitParas (pEnd, fb)
              end
          val baseLevel = case splitParas (0, NONE) of SOME lv => lv | NONE => 0

          (* Build (level, script) runs *)
          fun buildRuns (i, acc) =
            if i >= n then List.rev acc
            else
              let
                val lv = Array.sub (levelsArr, i)
                fun endLvl j =
                  if j < n andalso Array.sub (levelsArr, j) = lv then endLvl (j + 1) else j
                val lvEnd = endLvl (i + 1)
                val scArr = resolveScriptsForRange (chars, i, lvEnd)
                val d = if lv mod 2 = 0 then Ltr else Rtl
                fun emitSc (k, a) =
                  if k >= lvEnd - i then a
                  else
                    let
                      val sc = Array.sub (scArr, k)
                      fun endSc j =
                        if j < lvEnd - i andalso Array.sub (scArr, j) = sc then endSc (j + 1)
                        else j
                      val ke = endSc (k + 1)
                      val run : bidi_run = {
                        startByte = #startByte (Vector.sub (chars, i + k)),
                        endByte = #endByte (Vector.sub (chars, i + ke - 1)),
                        level = lv,
                        dir = d,
                        script = sc
                      }
                    in
                      emitSc (ke, run :: a)
                    end
              in
                buildRuns (lvEnd, emitSc (0, acc))
              end
        in
          {baseLevel = baseLevel, runs = buildRuns (0, [])}
        end
    end

  (* ---- UAX #9 Rule L2 visual reordering ---- *)

  fun reorderLineVisual (runs : bidi_run list) : bidi_run list =
    case runs of
      [] => []
    | [_] => runs
    | _ =>
        let
          val arr = Array.fromList runs
          val n = Array.length arr
          val maxLvl =
            Array.foldl (fn (r : bidi_run, m) => Int.max (#level r, m)) 0 arr
          val minOdd =
            Array.foldl (fn (r : bidi_run, m) =>
              if #level r mod 2 = 1 then Int.min (#level r, m) else m)
              (maxLvl + 1) arr

          fun revRange (lo, hi) =
            if lo >= hi then ()
            else
              let
                val a = Array.sub (arr, lo)
                val b = Array.sub (arr, hi)
              in
                Array.update (arr, lo, b);
                Array.update (arr, hi, a);
                revRange (lo + 1, hi - 1)
              end

          fun pass lvl =
            if lvl < minOdd then ()
            else
              let
                fun scan i =
                  if i >= n then ()
                  else if #level (Array.sub (arr, i)) >= lvl then
                    let
                      fun findEnd j =
                        if j < n andalso #level (Array.sub (arr, j)) >= lvl then findEnd (j + 1)
                        else j
                      val e = findEnd (i + 1)
                    in
                      revRange (i, e - 1);
                      scan e
                    end
                  else scan (i + 1)
              in
                scan 0;
                pass (lvl - 1)
              end
          val () = if minOdd <= maxLvl then pass maxLvl else ()
        in
          List.tabulate (n, fn i => Array.sub (arr, i))
        end

  (* ---- UAX #14 Line Breaking Opportunities ---- *)

  fun lineBreakOpportunities (s : string) : (int * break_kind) vector =
    let
      val chars = decodeChars s
      val n = Vector.length chars
    in
      if n = 0 then Vector.fromList []
      else
        let
          (* Map ambiguous/unresolved classes per LB1: AI, SG, XX -> AL; SA -> AL; CJ -> NS *)
          fun normLb cp =
            let val c = U.lineBreakClass cp
            in
              if c = U.lbAI orelse c = U.lbSG orelse c = U.lbXX orelse c = U.lbSA then U.lbAL
              else if c = U.lbCJ then U.lbNS
              else c
            end

          val rawLb = Vector.tabulate (n, fn i => normLb (#cp (Vector.sub (chars, i))))
          val out = Array.array (n, (0, BreakAllowed))

          fun isNonBaseForCm c =
            c = U.lbBK orelse c = U.lbCR orelse c = U.lbLF orelse c = U.lbNL
            orelse c = U.lbSP orelse c = U.lbZW

          (* Effective class of index i after LB9/LB10 combining mark absorption *)
          val effLb = Array.array (n, U.lbAL)
          fun buildEff i =
            if i >= n then ()
            else
              let val c = Vector.sub (rawLb, i)
              in
                if (c = U.lbCM orelse c = U.lbZWJ) then
                  if i > 0 andalso not (isNonBaseForCm (Array.sub (effLb, i - 1))) then
                    Array.update (effLb, i, Array.sub (effLb, i - 1))
                  else
                    Array.update (effLb, i, if c = U.lbCM then U.lbAL else U.lbZWJ)
                else
                  Array.update (effLb, i, c);
                buildEff (i + 1)
              end
          val () = buildEff 0

          (* Scan backward over SP (and CM/ZWJ attached to non-SP) to find preceding non-SP class *)
          fun prevNonSp idx =
            if idx < 0 then (~1, ~1)
            else
              let val c = Vector.sub (rawLb, idx)
              in
                if c = U.lbSP then prevNonSp (idx - 1)
                else (idx, Array.sub (effLb, idx))
              end

          (* Decide break between char i and char i+1 *)
          fun decideBreak (i : int) : break_kind =
            if i = n - 1 then BreakMandatory (* LB3 *)
            else
              let
                val lRaw = Vector.sub (rawLb, i)
                val rRaw = Vector.sub (rawLb, i + 1)
                val l = Array.sub (effLb, i)
                val r = Array.sub (effLb, i + 1)
                val (prevIdx, prevCls) = prevNonSp i
                val hadSp = prevIdx < i
                fun isAlHl x = x = U.lbAL orelse x = U.lbHL
                fun isIdEbEm x = x = U.lbID orelse x = U.lbEB orelse x = U.lbEM
                fun isOpQu x = x = U.lbOP orelse x = U.lbQU
                fun isNumTerm x = x = U.lbNU orelse x = U.lbSY orelse x = U.lbIS
              in
                (* LB4 *)
                if lRaw = U.lbBK then BreakMandatory
                (* LB5 *)
                else if lRaw = U.lbCR andalso rRaw = U.lbLF then BreakProhibited
                else if lRaw = U.lbCR orelse lRaw = U.lbLF orelse lRaw = U.lbNL then BreakMandatory
                (* LB6 *)
                else if rRaw = U.lbBK orelse rRaw = U.lbCR orelse rRaw = U.lbLF orelse rRaw = U.lbNL then
                  BreakProhibited
                (* LB7 *)
                else if rRaw = U.lbSP orelse rRaw = U.lbZW then BreakProhibited
                (* LB8: ZW SP* / *)
                else if prevCls = U.lbZW then BreakAllowed
                (* LB8a: ZWJ x *)
                else if lRaw = U.lbZWJ then BreakProhibited
                (* LB9: X x (CM | ZWJ) when X not BK/CR/LF/NL/SP/ZW *)
                else if (rRaw = U.lbCM orelse rRaw = U.lbZWJ) andalso not (isNonBaseForCm lRaw) then
                  BreakProhibited
                (* LB11: x WJ, WJ x *)
                else if r = U.lbWJ orelse l = U.lbWJ then BreakProhibited
                (* LB12: GL x *)
                else if l = U.lbGL then BreakProhibited
                (* LB12a: [^SP BA HY] x GL *)
                else if r = U.lbGL andalso lRaw <> U.lbSP andalso l <> U.lbBA andalso l <> U.lbHY then
                  BreakProhibited
                (* LB13: x CL, x CP, x EX, x SY (and x IS) *)
                else if r = U.lbCL orelse r = U.lbCP orelse r = U.lbEX
                        orelse r = U.lbSY orelse r = U.lbIS then
                  BreakProhibited
                (* LB14: OP SP* x *)
                else if prevCls = U.lbOP then BreakProhibited
                (* LB15: QU SP* x OP *)
                else if prevCls = U.lbQU andalso r = U.lbOP then BreakProhibited
                (* LB16: (CL | CP) SP* x NS *)
                else if (prevCls = U.lbCL orelse prevCls = U.lbCP) andalso r = U.lbNS then
                  BreakProhibited
                (* LB17: B2 SP* x B2 *)
                else if prevCls = U.lbB2 andalso r = U.lbB2 then BreakProhibited
                (* LB18: SP / *)
                else if lRaw = U.lbSP orelse hadSp then BreakAllowed
                (* LB19: x QU, QU x *)
                else if r = U.lbQU orelse l = U.lbQU then BreakProhibited
                (* LB20: / CB, CB / *)
                else if r = U.lbCB orelse l = U.lbCB then BreakAllowed
                (* LB21: x BA, x HY, x NS, BB x *)
                else if r = U.lbBA orelse r = U.lbHY orelse r = U.lbNS orelse l = U.lbBB then
                  BreakProhibited
                (* LB21a: HL (HY | BA) x [^HL] *)
                else if (l = U.lbHY orelse l = U.lbBA) andalso r <> U.lbHL
                        andalso i > 0 andalso Array.sub (effLb, i - 1) = U.lbHL then
                  BreakProhibited
                (* LB21b: SY x HL *)
                else if l = U.lbSY andalso r = U.lbHL then BreakProhibited
                (* LB22: x IN *)
                else if r = U.lbIN then BreakProhibited
                (* LB23: (AL|HL) x NU, NU x (AL|HL) *)
                else if (isAlHl l andalso r = U.lbNU) orelse (l = U.lbNU andalso isAlHl r) then
                  BreakProhibited
                (* LB23a: PR x (ID|EB|EM), (ID|EB|EM) x PO *)
                else if (l = U.lbPR andalso isIdEbEm r) orelse (isIdEbEm l andalso r = U.lbPO) then
                  BreakProhibited
                (* LB24: (PR|PO) x (AL|HL), (AL|HL) x (PR|PO) *)
                else if ((l = U.lbPR orelse l = U.lbPO) andalso isAlHl r)
                        orelse (isAlHl l andalso (r = U.lbPR orelse r = U.lbPO)) then
                  BreakProhibited
                (* LB25: Numeric sequences *)
                else if (l = U.lbCL orelse l = U.lbCP) andalso (r = U.lbPO orelse r = U.lbPR) then
                  BreakProhibited
                else if (l = U.lbPO orelse l = U.lbPR) andalso (r = U.lbOP orelse r = U.lbHY orelse r = U.lbNU) then
                  BreakProhibited
                else if (l = U.lbHY orelse l = U.lbIS orelse l = U.lbSY orelse l = U.lbNU)
                        andalso r = U.lbNU then
                  BreakProhibited
                else if l = U.lbNU andalso (r = U.lbPO orelse r = U.lbPR orelse r = U.lbSY orelse r = U.lbIS) then
                  BreakProhibited
                else if isNumTerm l andalso (r = U.lbPO orelse r = U.lbPR) then
                  BreakProhibited
                (* LB26 & LB27: Korean Hangul *)
                else if l = U.lbJL andalso (r = U.lbJL orelse r = U.lbJV orelse r = U.lbH2 orelse r = U.lbH3) then
                  BreakProhibited
                else if (l = U.lbJV orelse l = U.lbH2) andalso (r = U.lbJV orelse r = U.lbJT) then
                  BreakProhibited
                else if (l = U.lbJT orelse l = U.lbH3) andalso r = U.lbJT then
                  BreakProhibited
                else if (l = U.lbJL orelse l = U.lbJV orelse l = U.lbJT orelse l = U.lbH2 orelse l = U.lbH3)
                        andalso r = U.lbPO then
                  BreakProhibited
                else if l = U.lbPR
                        andalso (r = U.lbJL orelse r = U.lbJV orelse r = U.lbJT orelse r = U.lbH2 orelse r = U.lbH3) then
                  BreakProhibited
                (* LB28: (AL|HL) x (AL|HL) *)
                else if isAlHl l andalso isAlHl r then BreakProhibited
                (* LB29: IS x (AL|HL) *)
                else if l = U.lbIS andalso isAlHl r then BreakProhibited
                (* LB30: (AL|HL|NU) x OP, CP x (AL|HL|NU) *)
                else if ((isAlHl l orelse l = U.lbNU) andalso r = U.lbOP)
                        orelse (l = U.lbCP andalso (isAlHl r orelse r = U.lbNU)) then
                  BreakProhibited
                (* LB30a: Regional indicator pairs *)
                else if l = U.lbRI andalso r = U.lbRI then
                  let
                    fun countRi (k, cnt) =
                      if k >= 0 andalso Array.sub (effLb, k) = U.lbRI then countRi (k - 1, cnt + 1)
                      else cnt
                  in
                    if countRi (i, 0) mod 2 = 1 then BreakProhibited else BreakAllowed
                  end
                (* LB30b: EB x EM *)
                else if l = U.lbEB andalso r = U.lbEM then BreakProhibited
                (* LB31: ALL / ALL (includes ID / ID, HY /, BA /) *)
                else if isOpQu l andalso false then BreakProhibited
                else BreakAllowed
              end

          fun fill i =
            if i >= n then ()
            else
              (Array.update (out, i, (#endByte (Vector.sub (chars, i)), decideBreak i));
               fill (i + 1))
          val () = fill 0
        in
          Array.vector out
        end
    end
end

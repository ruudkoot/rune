(* OpenType kern, GDEF, GSUB, GPOS, and fvar layout queries. *)

(* Implements: OPENTYPE_LAYOUT *)
structure OpenTypeLayout :> OPENTYPE_LAYOUT =
struct
  structure B = OtBin

  datatype glyph_class =
      ClassUnassigned
    | ClassBase
    | ClassLigature
    | ClassMark
    | ClassComponent

  type variation_axis = {
    tag : string,
    minValue : real,
    defaultValue : real,
    maxValue : real,
    nameId : int
  }

  (* ---- Common OpenType Layout subtable helpers (Coverage, ClassDef, FeatureList) ---- *)

  fun lookupCoverage (v : Word8Vector.vector, covOff : int, gid : int) : int option =
    let
      val len = Word8Vector.length v
    in
      if covOff <= 0 orelse covOff + 4 > len then NONE
      else
        let val fmt = B.u16 (v, covOff)
        in
          if fmt = 1 then
            let
              val cnt = B.u16 (v, covOff + 2)
              fun bsearch (lo, hi) =
                if lo > hi then NONE
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val g = B.u16 (v, covOff + 4 + mid * 2)
                  in
                    if gid < g then bsearch (lo, mid - 1)
                    else if gid > g then bsearch (mid + 1, hi)
                    else SOME mid
                  end
            in
              if covOff + 4 + cnt * 2 > len then NONE
              else bsearch (0, cnt - 1)
            end
          else if fmt = 2 then
            let
              val cnt = B.u16 (v, covOff + 2)
              fun bsearch (lo, hi) =
                if lo > hi then NONE
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val rOff = covOff + 4 + mid * 6
                    val sg = B.u16 (v, rOff)
                    val eg = B.u16 (v, rOff + 2)
                  in
                    if gid < sg then bsearch (lo, mid - 1)
                    else if gid > eg then bsearch (mid + 1, hi)
                    else SOME (B.u16 (v, rOff + 4) + (gid - sg))
                  end
            in
              if covOff + 4 + cnt * 6 > len then NONE
              else bsearch (0, cnt - 1)
            end
          else NONE
        end
    end
    handle B.BinError _ => NONE

  fun lookupClassDef (v : Word8Vector.vector, cdOff : int, gid : int) : int =
    let
      val len = Word8Vector.length v
    in
      if cdOff <= 0 orelse cdOff + 4 > len then 0
      else
        let val fmt = B.u16 (v, cdOff)
        in
          if fmt = 1 then
            if cdOff + 6 > len then 0
            else
              let
                val startGid = B.u16 (v, cdOff + 2)
                val cnt = B.u16 (v, cdOff + 4)
                val idx = gid - startGid
              in
                if idx >= 0 andalso idx < cnt andalso cdOff + 6 + idx * 2 + 2 <= len then
                  B.u16 (v, cdOff + 6 + idx * 2)
                else 0
              end
          else if fmt = 2 then
            let
              val cnt = B.u16 (v, cdOff + 2)
              fun bsearch (lo, hi) =
                if lo > hi then 0
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val rOff = cdOff + 4 + mid * 6
                    val sg = B.u16 (v, rOff)
                    val eg = B.u16 (v, rOff + 2)
                  in
                    if gid < sg then bsearch (lo, mid - 1)
                    else if gid > eg then bsearch (mid + 1, hi)
                    else B.u16 (v, rOff + 4)
                  end
            in
              if cdOff + 4 + cnt * 6 > len then 0
              else bsearch (0, cnt - 1)
            end
          else 0
        end
    end
    handle B.BinError _ => 0

  fun dedupSortedInt (xs : int list) : int list =
    let
      val sorted = B.sortBy Int.compare xs
      fun dd [] = []
        | dd [x] = [x]
        | dd (a :: b :: t) = if a = b then dd (b :: t) else a :: dd (b :: t)
    in
      dd sorted
    end

  fun dedupSortedStr (xs : string list) : string list =
    let
      val sorted = B.sortBy String.compare xs
      fun dd [] = []
        | dd [x] = [x]
        | dd (a :: b :: t) = if a = b then dd (b :: t) else a :: dd (b :: t)
    in
      dd sorted
    end

  fun collectFeatureTagsFrom (tblOpt : Word8Vector.vector option) : string list =
    case tblOpt of
      NONE => []
    | SOME v =>
        let
          val len = Word8Vector.length v
        in
          if len < 10 then []
          else
            let val flOff = B.u16 (v, 6)
            in
              if flOff <= 0 orelse flOff + 2 > len then []
              else
                let
                  val cnt = B.u16 (v, flOff)
                  fun lp (i, acc) =
                    if i >= cnt orelse flOff + 2 + i * 6 + 6 > len then
                      dedupSortedStr acc
                    else
                      lp (i + 1, B.tag (v, flOff + 2 + i * 6) :: acc)
                in
                  lp (0, [])
                end
            end
        end
        handle B.BinError _ => []

  fun lookupIndicesForFeatures (v : Word8Vector.vector, wanted : string list) : int list =
    let
      val len = Word8Vector.length v
      fun isWanted t = List.exists (fn w => w = t) wanted
    in
      if len < 10 orelse List.null wanted then []
      else
        let val flOff = B.u16 (v, 6)
        in
          if flOff <= 0 orelse flOff + 2 > len then []
          else
            let
              val cnt = B.u16 (v, flOff)
              fun lp (i, acc) =
                if i >= cnt orelse flOff + 2 + i * 6 + 6 > len then
                  dedupSortedInt acc
                else
                  let
                    val rOff = flOff + 2 + i * 6
                    val t = B.tag (v, rOff)
                    val fRel = B.u16 (v, rOff + 4)
                  in
                    if not (isWanted t) then lp (i + 1, acc)
                    else
                      let val fOff = flOff + fRel
                      in
                        if fOff + 4 > len then lp (i + 1, acc)
                        else
                          let
                            val lkCnt = B.u16 (v, fOff + 2)
                            fun readLks (k, a) =
                              if k >= lkCnt orelse fOff + 4 + k * 2 + 2 > len then a
                              else readLks (k + 1, B.u16 (v, fOff + 4 + k * 2) :: a)
                          in
                            lp (i + 1, readLks (0, acc))
                          end
                      end
                  end
            in
              lp (0, [])
            end
        end
    end
    handle B.BinError _ => []

  (* ---- GPOS PairPos + legacy kern ---- *)

  fun popcount8 (n : int) : int =
    let
      val w = Word.andb (Word.fromInt n, 0wxFF)
      fun lp (bit, acc) =
        if bit >= 8 then acc
        else
          let val set = Word.andb (Word.>> (w, Word.fromInt bit), 0w1) <> 0w0
          in lp (bit + 1, if set then acc + 1 else acc) end
    in
      lp (0, 0)
    end

  fun valueRecordXAdvance (v : Word8Vector.vector, off : int, vf : int) : int =
    let val w = Word.fromInt vf
    in
      if Word.andb (w, 0wx0004) = 0w0 then 0
      else
        let
          val priorWords = popcount8 (Word.toInt (Word.andb (w, 0wx0003)))
          val xAdvOff = off + priorWords * 2
        in
          if xAdvOff + 2 <= Word8Vector.length v then B.i16 (v, xAdvOff)
          else 0
        end
    end

  fun evalPairPosSubtable (v : Word8Vector.vector, stOff : int, leftGid : int, rightGid : int) : int option =
    let
      val len = Word8Vector.length v
    in
      if stOff <= 0 orelse stOff + 10 > len then NONE
      else
        let
          val fmt = B.u16 (v, stOff)
          val covRel = B.u16 (v, stOff + 2)
          val vf1 = B.u16 (v, stOff + 4)
          val vf2 = B.u16 (v, stOff + 6)
          val vr1Size = popcount8 vf1 * 2
          val vr2Size = popcount8 vf2 * 2
          val pairVrSize = vr1Size + vr2Size
        in
          case lookupCoverage (v, stOff + covRel, leftGid) of
            NONE => NONE
          | SOME covIdx =>
              if fmt = 1 then
                let
                  val pairSetCnt = B.u16 (v, stOff + 8)
                in
                  if covIdx >= pairSetCnt orelse stOff + 10 + covIdx * 2 + 2 > len then NONE
                  else
                    let
                      val psRel = B.u16 (v, stOff + 10 + covIdx * 2)
                      val psOff = stOff + psRel
                    in
                      if psOff + 2 > len then NONE
                      else
                        let
                          val pvCnt = B.u16 (v, psOff)
                          val recSize = 2 + pairVrSize
                          fun bsearch (lo, hi) =
                            if lo > hi then NONE
                            else
                              let
                                val mid = lo + (hi - lo) div 2
                                val rOff = psOff + 2 + mid * recSize
                              in
                                if rOff + recSize > len then NONE
                                else
                                  let val g2 = B.u16 (v, rOff)
                                  in
                                    if rightGid < g2 then bsearch (lo, mid - 1)
                                    else if rightGid > g2 then bsearch (mid + 1, hi)
                                    else SOME (valueRecordXAdvance (v, rOff + 2, vf1))
                                  end
                              end
                        in
                          bsearch (0, pvCnt - 1)
                        end
                    end
                end
              else if fmt = 2 then
                if stOff + 16 > len then NONE
                else
                  let
                    val cd1Rel = B.u16 (v, stOff + 8)
                    val cd2Rel = B.u16 (v, stOff + 10)
                    val c1Cnt = B.u16 (v, stOff + 12)
                    val c2Cnt = B.u16 (v, stOff + 14)
                    val c1 = lookupClassDef (v, stOff + cd1Rel, leftGid)
                    val c2 = lookupClassDef (v, stOff + cd2Rel, rightGid)
                  in
                    if c1 < 0 orelse c1 >= c1Cnt orelse c2 < 0 orelse c2 >= c2Cnt then NONE
                    else
                      let val recOff = stOff + 16 + (c1 * c2Cnt + c2) * pairVrSize
                      in
                        if recOff + pairVrSize > len then NONE
                        else SOME (valueRecordXAdvance (v, recOff, vf1))
                      end
                  end
              else NONE
        end
    end
    handle B.BinError _ => NONE

  fun queryGposKern (gpos : Word8Vector.vector, leftGid : int, rightGid : int) : int option =
    let
      val kernLookups = lookupIndicesForFeatures (gpos, ["kern"])
    in
      if List.null kernLookups then NONE
      else
        let
          val len = Word8Vector.length gpos
          val llOff = B.u16 (gpos, 8)
        in
          if llOff <= 0 orelse llOff + 2 > len then NONE
          else
            let
              val lkCount = B.u16 (gpos, llOff)
              fun evalLookup lkIdx =
                if lkIdx < 0 orelse lkIdx >= lkCount orelse llOff + 2 + lkIdx * 2 + 2 > len then 0
                else
                  let
                    val lkOff = llOff + B.u16 (gpos, llOff + 2 + lkIdx * 2)
                  in
                    if lkOff + 6 > len then 0
                    else
                      let
                        val lkType = B.u16 (gpos, lkOff)
                        val stCnt = B.u16 (gpos, lkOff + 4)
                        fun trySubs i =
                          if i >= stCnt orelse lkOff + 6 + i * 2 + 2 > len then 0
                          else
                            let
                              val stOff = lkOff + B.u16 (gpos, lkOff + 6 + i * 2)
                              val resOpt =
                                if lkType = 2 then
                                  evalPairPosSubtable (gpos, stOff, leftGid, rightGid)
                                else if lkType = 9 andalso stOff + 8 <= len then
                                  let
                                    val extType = B.u16 (gpos, stOff + 2)
                                    val extRel = B.u32 (gpos, stOff + 4)
                                  in
                                    if extType = 2 then
                                      evalPairPosSubtable (gpos, stOff + extRel, leftGid, rightGid)
                                    else NONE
                                  end
                                else NONE
                            in
                              case resOpt of
                                SOME dx => dx
                              | NONE => trySubs (i + 1)
                            end
                      in
                        trySubs 0
                      end
                  end
            in
              SOME (List.foldl (fn (lkIdx, acc) => acc + evalLookup lkIdx) 0 kernLookups)
            end
        end
    end
    handle B.BinError _ => NONE

  fun queryLegacyKern (kern : Word8Vector.vector, leftGid : int, rightGid : int) : int =
    let
      val len = Word8Vector.length kern
      fun bsearchFmt0 (pairsOff : int, nPairs : int) : int option =
        let
          fun lp (lo, hi) =
            if lo > hi then NONE
            else
              let
                val mid = lo + (hi - lo) div 2
                val pOff = pairsOff + mid * 6
              in
                if pOff + 6 > len then NONE
                else
                  let
                    val lg = B.u16 (kern, pOff)
                    val rg = B.u16 (kern, pOff + 2)
                  in
                    if leftGid < lg orelse (leftGid = lg andalso rightGid < rg) then
                      lp (lo, mid - 1)
                    else if leftGid > lg orelse (leftGid = lg andalso rightGid > rg) then
                      lp (mid + 1, hi)
                    else
                      SOME (B.i16 (kern, pOff + 4))
                  end
              end
        in
          lp (0, nPairs - 1)
        end
    in
      if len < 4 then 0
      else
        let val ver = B.u16 (kern, 0)
        in
          if ver = 0 then
            (* Microsoft OpenType kern table *)
            let
              val nTables = B.u16 (kern, 2)
              fun scan (i, pos, acc) =
                if i >= nTables orelse pos + 6 > len then acc
                else
                  let
                    val subLen = B.u16 (kern, pos + 2)
                    val cov = Word.fromInt (B.u16 (kern, pos + 4))
                    val fmt = Word.toInt (Word.>> (cov, 0w8))
                    val horiz = Word.andb (cov, 0wx01) <> 0w0
                    val minimum = Word.andb (cov, 0wx02) <> 0w0
                    val cross = Word.andb (cov, 0wx04) <> 0w0
                    val ovr = Word.andb (cov, 0wx08) <> 0w0
                    val nextPos = pos + (if subLen < 6 then 6 else subLen)
                  in
                    if fmt = 0 andalso horiz andalso (not minimum) andalso (not cross)
                       andalso pos + 14 <= len
                    then
                      let val nPairs = B.u16 (kern, pos + 6)
                      in
                        case bsearchFmt0 (pos + 14, nPairs) of
                          NONE => scan (i + 1, nextPos, acc)
                        | SOME v => scan (i + 1, nextPos, if ovr then v else acc + v)
                      end
                    else
                      scan (i + 1, nextPos, acc)
                  end
            in
              scan (0, 4, 0)
            end
          else if len >= 8 andalso B.u32w (kern, 0) = 0wx00010000 then
            (* Apple AAT kern table *)
            let
              val nTables = B.u32 (kern, 4)
              fun scan (i, pos, acc) =
                if i >= nTables orelse pos + 8 > len then acc
                else
                  let
                    val subLen = B.u32 (kern, pos)
                    val cov = Word.fromInt (B.u16 (kern, pos + 4))
                    val fmt = Word.toInt (Word.andb (cov, 0wxFF))
                    val vert = Word.andb (cov, 0wx8000) <> 0w0
                    val cross = Word.andb (cov, 0wx4000) <> 0w0
                    val nextPos = pos + (if subLen < 8 then 8 else subLen)
                  in
                    if fmt = 0 andalso (not vert) andalso (not cross) andalso pos + 16 <= len then
                      let val nPairs = B.u16 (kern, pos + 8)
                      in
                        case bsearchFmt0 (pos + 16, nPairs) of
                          NONE => scan (i + 1, nextPos, acc)
                        | SOME v => scan (i + 1, nextPos, acc + v)
                      end
                    else
                      scan (i + 1, nextPos, acc)
                  end
            in
              scan (0, 8, 0)
            end
          else 0
        end
    end
    handle B.BinError _ => 0

  fun kerningPair (font : OpenType.font, leftGid : int, rightGid : int) : int =
    case OpenType.rawTable (font, "GPOS") of
      SOME gpos =>
        (case queryGposKern (gpos, leftGid, rightGid) of
           SOME v => v
         | NONE =>
             (case OpenType.rawTable (font, "kern") of
                SOME kern => queryLegacyKern (kern, leftGid, rightGid)
              | NONE => 0))
    | NONE =>
        (case OpenType.rawTable (font, "kern") of
           SOME kern => queryLegacyKern (kern, leftGid, rightGid)
         | NONE => 0)

  (* ---- GDEF glyphClass ---- *)

  fun glyphClass (font : OpenType.font, gid : int) : glyph_class =
    case OpenType.rawTable (font, "GDEF") of
      NONE => ClassUnassigned
    | SOME gdef =>
        if Word8Vector.length gdef < 12 then ClassUnassigned
        else
          let
            val cdOff = B.u16 (gdef, 4)
            val cls = if cdOff = 0 then 0 else lookupClassDef (gdef, cdOff, gid)
          in
            case cls of
              1 => ClassBase
            | 2 => ClassLigature
            | 3 => ClassMark
            | 4 => ClassComponent
            | _ => ClassUnassigned
          end
        handle B.BinError _ => ClassUnassigned

  (* ---- featureTags ---- *)

  fun featureTags (font : OpenType.font) : {gsub : string list, gpos : string list} =
    {
      gsub = collectFeatureTagsFrom (OpenType.rawTable (font, "GSUB")),
      gpos = collectFeatureTagsFrom (OpenType.rawTable (font, "GPOS"))
    }

  (* ---- fvar variationAxes ---- *)

  fun variationAxes (font : OpenType.font) : variation_axis list =
    case OpenType.rawTable (font, "fvar") of
      NONE => []
    | SOME fvar =>
        let val len = Word8Vector.length fvar
        in
          if len < 16 then []
          else
            let
              val axesOff = B.u16 (fvar, 4)
              val axisCount = B.u16 (fvar, 8)
              val axisSize = B.u16 (fvar, 10)
            in
              if axisSize < 20 orelse axesOff + axisCount * axisSize > len then []
              else
                List.tabulate (axisCount, fn i =>
                  let val p = axesOff + i * axisSize
                  in
                    {
                      tag = B.tag (fvar, p),
                      minValue = B.fixed (fvar, p + 4),
                      defaultValue = B.fixed (fvar, p + 8),
                      maxValue = B.fixed (fvar, p + 12),
                      nameId = B.u16 (fvar, p + 18)
                    }
                  end)
            end
        end
        handle B.BinError _ => []

  (* ---- GSUB simple substitutions (Types 1, 2, 4 + Type 7 Extension) ---- *)

  fun trySubtableAt (gsub : Word8Vector.vector, lkType : int, stOff : int, gids : int list)
      : (int list * int list) option =
    let val len = Word8Vector.length gsub
    in
      case gids of
        [] => NONE
      | g0 :: rest =>
          if lkType = 7 then
            if stOff + 8 > len then NONE
            else
              let
                val extType = B.u16 (gsub, stOff + 2)
                val extRel = B.u32 (gsub, stOff + 4)
              in
                trySubtableAt (gsub, extType, stOff + extRel, gids)
              end
          else if lkType = 1 then
            (* Single Substitution *)
            if stOff + 6 > len then NONE
            else
              let
                val fmt = B.u16 (gsub, stOff)
                val covRel = B.u16 (gsub, stOff + 2)
              in
                case lookupCoverage (gsub, stOff + covRel, g0) of
                  NONE => NONE
                | SOME covIdx =>
                    if fmt = 1 then
                      let
                        val delta = B.i16 (gsub, stOff + 4)
                        val outG = Word.toInt (Word.andb (Word.fromInt (g0 + delta), 0wxFFFF))
                      in
                        SOME ([outG], rest)
                      end
                    else if fmt = 2 then
                      let val cnt = B.u16 (gsub, stOff + 4)
                      in
                        if covIdx < cnt andalso stOff + 6 + covIdx * 2 + 2 <= len then
                          SOME ([B.u16 (gsub, stOff + 6 + covIdx * 2)], rest)
                        else NONE
                      end
                    else NONE
              end
          else if lkType = 2 then
            (* Multiple Substitution *)
            if stOff + 6 > len then NONE
            else
              let
                val fmt = B.u16 (gsub, stOff)
                val covRel = B.u16 (gsub, stOff + 2)
                val seqCnt = B.u16 (gsub, stOff + 4)
              in
                if fmt <> 1 then NONE
                else
                  case lookupCoverage (gsub, stOff + covRel, g0) of
                    NONE => NONE
                  | SOME covIdx =>
                      if covIdx >= seqCnt orelse stOff + 6 + covIdx * 2 + 2 > len then NONE
                      else
                        let val seqOff = stOff + B.u16 (gsub, stOff + 6 + covIdx * 2)
                        in
                          if seqOff + 2 > len then NONE
                          else
                            let val gCnt = B.u16 (gsub, seqOff)
                            in
                              if seqOff + 2 + gCnt * 2 > len then NONE
                              else
                                SOME (List.tabulate (gCnt, fn k => B.u16 (gsub, seqOff + 2 + k * 2)), rest)
                            end
                        end
              end
          else if lkType = 4 then
            (* Ligature Substitution *)
            if stOff + 6 > len then NONE
            else
              let
                val fmt = B.u16 (gsub, stOff)
                val covRel = B.u16 (gsub, stOff + 2)
                val lsCnt = B.u16 (gsub, stOff + 4)
              in
                if fmt <> 1 then NONE
                else
                  case lookupCoverage (gsub, stOff + covRel, g0) of
                    NONE => NONE
                  | SOME covIdx =>
                      if covIdx >= lsCnt orelse stOff + 6 + covIdx * 2 + 2 > len then NONE
                      else
                        let val lsOff = stOff + B.u16 (gsub, stOff + 6 + covIdx * 2)
                        in
                          if lsOff + 2 > len then NONE
                          else
                            let
                              val ligCnt = B.u16 (gsub, lsOff)
                              fun matchComps (ligOff, compIdx, compRem, stream) =
                                if compRem <= 0 then SOME stream
                                else
                                  case stream of
                                    [] => NONE
                                  | s :: sr =>
                                      if s = B.u16 (gsub, ligOff + 4 + compIdx * 2) then
                                        matchComps (ligOff, compIdx + 1, compRem - 1, sr)
                                      else NONE
                              fun tryLigs i =
                                if i >= ligCnt orelse lsOff + 2 + i * 2 + 2 > len then NONE
                                else
                                  let val ligOff = lsOff + B.u16 (gsub, lsOff + 2 + i * 2)
                                  in
                                    if ligOff + 4 > len then tryLigs (i + 1)
                                    else
                                      let
                                        val ligGlyph = B.u16 (gsub, ligOff)
                                        val compCnt = B.u16 (gsub, ligOff + 2)
                                      in
                                        if compCnt < 1 orelse ligOff + 4 + (compCnt - 1) * 2 > len then
                                          tryLigs (i + 1)
                                        else
                                          case matchComps (ligOff, 0, compCnt - 1, rest) of
                                            SOME after => SOME ([ligGlyph], after)
                                          | NONE => tryLigs (i + 1)
                                      end
                                  end
                            in
                              tryLigs 0
                            end
                        end
              end
          else NONE
    end
    handle B.BinError _ => NONE

  fun applySimpleSubstitutions (font : OpenType.font, features : string list, gids : int list) : int list =
    if List.null features orelse List.null gids then gids
    else
      case OpenType.rawTable (font, "GSUB") of
        NONE => gids
      | SOME gsub =>
          let
            val len = Word8Vector.length gsub
            val lkIndices = lookupIndicesForFeatures (gsub, features)
          in
            if List.null lkIndices orelse len < 10 then gids
            else
              let
                val llOff = B.u16 (gsub, 8)
                val lkCount = if llOff > 0 andalso llOff + 2 <= len then B.u16 (gsub, llOff) else 0
                fun applyLookup (lkIdx, curGids) =
                  if lkIdx < 0 orelse lkIdx >= lkCount orelse llOff + 2 + lkIdx * 2 + 2 > len then curGids
                  else
                    let val lkOff = llOff + B.u16 (gsub, llOff + 2 + lkIdx * 2)
                    in
                      if lkOff + 6 > len then curGids
                      else
                        let
                          val lkType = B.u16 (gsub, lkOff)
                          val stCnt = B.u16 (gsub, lkOff + 4)
                          val subOffs =
                            List.tabulate (stCnt, fn i =>
                              if lkOff + 6 + i * 2 + 2 <= len then
                                lkOff + B.u16 (gsub, lkOff + 6 + i * 2)
                              else 0)
                          fun tryAll ([], _) = NONE
                            | tryAll (stOff :: sr, gs) =
                                case trySubtableAt (gsub, lkType, stOff, gs) of
                                  SOME res => SOME res
                                | NONE => tryAll (sr, gs)
                          fun walk ([], acc) = List.rev acc
                            | walk (gs as (g :: r), acc) =
                                case tryAll (subOffs, gs) of
                                  SOME (outGs, after) => walk (after, List.revAppend (outGs, acc))
                                | NONE => walk (r, g :: acc)
                        in
                          walk (curGids, [])
                        end
                    end
              in
                List.foldl applyLookup gids lkIndices
              end
          end
          handle B.BinError _ => gids
end

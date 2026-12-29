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

  type gdef_info = {
    raw : Word8Vector.vector option,
    glyphClassOff : int,
    markAttachOff : int,
    markGlyphSetsOff : int
  }

  type lookup_header = {
    lookupType : int,
    lookupFlag : int,
    subtableOffsets : int list,
    markFilteringSet : int option
  }

  type value_record = {
    xPos : int,
    yPos : int,
    xAdv : int,
    yAdv : int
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
            in
              if covOff + 4 + cnt * 2 > len then NONE
              else
                let
                  val i = BinarySearch.partitionPoint
                    (fn m => B.u16 (v, covOff + 4 + m * 2) < gid) (0, cnt)
                in
                  if i < cnt andalso B.u16 (v, covOff + 4 + i * 2) = gid then SOME i
                  else NONE
                end
            end
          else if fmt = 2 then
            let
              val cnt = B.u16 (v, covOff + 2)
            in
              if covOff + 4 + cnt * 6 > len then NONE
              else
                let
                  val i = BinarySearch.partitionPoint
                    (fn m => B.u16 (v, covOff + 4 + m * 6 + 2) < gid) (0, cnt)
                in
                  if i < cnt then
                    let
                      val rOff = covOff + 4 + i * 6
                      val sg = B.u16 (v, rOff)
                    in
                      if gid >= sg then SOME (B.u16 (v, rOff + 4) + (gid - sg))
                      else NONE
                    end
                  else NONE
                end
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
            in
              if cdOff + 4 + cnt * 6 > len then 0
              else
                let
                  val i = BinarySearch.partitionPoint
                    (fn m => B.u16 (v, cdOff + 4 + m * 6 + 2) < gid) (0, cnt)
                in
                  if i < cnt then
                    let
                      val rOff = cdOff + 4 + i * 6
                      val sg = B.u16 (v, rOff)
                    in
                      if gid >= sg then B.u16 (v, rOff + 4) else 0
                    end
                  else 0
                end
            end
          else 0
        end
    end
    handle B.BinError _ => 0

  fun dedupSortedInt (xs : int list) : int list =
    ListSort.sortUnique Int.compare xs

  fun dedupSortedStr (xs : string list) : string list =
    ListSort.sortUnique String.compare xs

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

  (* ---- GDEF table queries ---- *)

  fun readGdef (font : OpenType.font) : gdef_info =
    case OpenType.rawTable (font, "GDEF") of
      NONE => {raw = NONE, glyphClassOff = 0, markAttachOff = 0, markGlyphSetsOff = 0}
    | SOME v =>
        let val len = Word8Vector.length v
        in
          if len < 12 then
            {raw = NONE, glyphClassOff = 0, markAttachOff = 0, markGlyphSetsOff = 0}
          else
            let
              val major = B.u16 (v, 0)
              val minor = B.u16 (v, 2)
              val gcOff = B.u16 (v, 4)
              val maOff = B.u16 (v, 10)
              val mgsOff =
                if major = 1 andalso minor >= 2 andalso len >= 14 then B.u16 (v, 12)
                else 0
            in
              {raw = SOME v, glyphClassOff = gcOff, markAttachOff = maOff, markGlyphSetsOff = mgsOff}
            end
        end
        handle B.BinError _ =>
          {raw = NONE, glyphClassOff = 0, markAttachOff = 0, markGlyphSetsOff = 0}

  fun gdefGlyphClass (gdef : gdef_info, gid : int) : glyph_class =
    case #raw gdef of
      NONE => ClassUnassigned
    | SOME v =>
        if #glyphClassOff gdef = 0 then ClassUnassigned
        else
          case lookupClassDef (v, #glyphClassOff gdef, gid) of
            1 => ClassBase
          | 2 => ClassLigature
          | 3 => ClassMark
          | 4 => ClassComponent
          | _ => ClassUnassigned

  fun gdefMarkAttachClass (gdef : gdef_info, gid : int) : int =
    case #raw gdef of
      NONE => 0
    | SOME v =>
        if #markAttachOff gdef = 0 then 0
        else lookupClassDef (v, #markAttachOff gdef, gid)

  fun gdefInMarkGlyphSet (gdef : gdef_info, setIdx : int, gid : int) : bool =
    case #raw gdef of
      NONE => false
    | SOME v =>
        let
          val mgsOff = #markGlyphSetsOff gdef
          val len = Word8Vector.length v
        in
          if mgsOff <= 0 orelse mgsOff + 4 > len then false
          else
            let val cnt = B.u16 (v, mgsOff + 2)
            in
              if setIdx < 0 orelse setIdx >= cnt orelse mgsOff + 4 + setIdx * 4 + 4 > len then
                false
              else
                let val covRel = B.u32 (v, mgsOff + 4 + setIdx * 4)
                in
                  if covRel <= 0 orelse covRel > len - mgsOff then false
                  else Option.isSome (lookupCoverage (v, mgsOff + covRel, gid))
                end
            end
        end
        handle B.BinError _ => false

  (* ---- ScriptList / LangSys / FeatureList / LookupList ---- *)

  fun sortDedupLookups (xs : (int * int) list) : (int * int) list =
    let
      val sorted = ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) xs
      fun merge ([], acc) = List.rev acc
        | merge ([x], acc) = List.rev (x :: acc)
        | merge ((i1, a1) :: (i2, a2) :: r, acc) =
            if i1 = i2 then merge ((i2, if a2 <> 0 then a2 else a1) :: r, acc)
            else merge ((i2, a2) :: r, (i1, a1) :: acc)
    in
      merge (sorted, [])
    end

  fun resolveScriptFeatureIndices (v : Word8Vector.vector, scriptTags : string list,
                                   langTagOpt : string option) : int list option =
    let val len = Word8Vector.length v
    in
      if len < 10 then NONE
      else
        let val slOff = B.u16 (v, 4)
        in
          if slOff <= 0 orelse slOff + 2 > len then NONE
          else
            let
              val sCnt = B.u16 (v, slOff)
              fun findScript wantTag =
                let
                  fun lp i =
                    if i >= sCnt orelse slOff + 2 + i * 6 + 6 > len then NONE
                    else if B.tag (v, slOff + 2 + i * 6) = wantTag then
                      SOME (slOff + B.u16 (v, slOff + 2 + i * 6 + 4))
                    else lp (i + 1)
                in lp 0 end
              fun tryScripts [] = NONE
                | tryScripts (t :: tr) =
                    case findScript t of
                      SOME off => SOME off
                    | NONE => tryScripts tr
            in
              case tryScripts scriptTags of
                NONE => NONE
              | SOME sOff =>
                  if sOff + 4 > len then NONE
                  else
                    let
                      val defLangRel = B.u16 (v, sOff)
                      val langCnt = B.u16 (v, sOff + 2)
                      fun findLang wantLang =
                        let
                          fun lp i =
                            if i >= langCnt orelse sOff + 4 + i * 6 + 6 > len then NONE
                            else if B.tag (v, sOff + 4 + i * 6) = wantLang then
                              SOME (sOff + B.u16 (v, sOff + 4 + i * 6 + 4))
                            else lp (i + 1)
                        in lp 0 end
                      val lsOffOpt =
                        case langTagOpt of
                          SOME lt =>
                            (case findLang lt of
                               SOME off => SOME off
                             | NONE => if defLangRel > 0 then SOME (sOff + defLangRel) else NONE)
                        | NONE => if defLangRel > 0 then SOME (sOff + defLangRel) else NONE
                    in
                      case lsOffOpt of
                        NONE => NONE
                      | SOME lsOff =>
                          if lsOff + 6 > len then NONE
                          else
                            let
                              val reqIdx = B.u16 (v, lsOff + 2)
                              val fCnt = B.u16 (v, lsOff + 4)
                              fun readF (i, acc) =
                                if i >= fCnt orelse lsOff + 6 + i * 2 + 2 > len then List.rev acc
                                else readF (i + 1, B.u16 (v, lsOff + 6 + i * 2) :: acc)
                              val base = readF (0, [])
                            in
                              SOME (if reqIdx <> 0xFFFF then reqIdx :: base else base)
                            end
                    end
            end
        end
    end
    handle B.BinError _ => NONE

  fun collectActiveLookups (v : Word8Vector.vector, scriptTags : string list,
                            langTagOpt : string option,
                            features : (string * int) list) : (int * int) list =
    let
      val len = Word8Vector.length v
      fun featValue (t : string) : int option =
        let
          fun lp ([], cur) = cur
            | lp ((ft, fv) :: r, cur) = lp (r, if ft = t then SOME fv else cur)
        in lp (features, NONE) end
    in
      if len < 10 orelse List.null features then []
      else
        let val flOff = B.u16 (v, 6)
        in
          if flOff <= 0 orelse flOff + 2 > len then []
          else
            let
              val fCnt = B.u16 (v, flOff)
              val maxFeat = Int.min (fCnt, (len - flOff - 2) div 6)
              val candidateIndices =
                case resolveScriptFeatureIndices (v, scriptTags, langTagOpt) of
                  SOME idxs => idxs
                | NONE => List.tabulate (maxFeat, fn i => i)
              fun addFeatureIdx (fIdx, acc) =
                if fIdx < 0 orelse fIdx >= fCnt orelse flOff + 2 + fIdx * 6 + 6 > len then acc
                else
                  let
                    val rOff = flOff + 2 + fIdx * 6
                    val ft = B.tag (v, rOff)
                    val fRel = B.u16 (v, rOff + 4)
                  in
                    case featValue ft of
                      NONE => acc
                    | SOME fv =>
                        if fv <= 0 then acc
                        else
                          let val fOff = flOff + fRel
                          in
                            if fOff + 4 > len then acc
                            else
                              let
                                val lkCnt = B.u16 (v, fOff + 2)
                                fun readLks (k, a) =
                                  if k >= lkCnt orelse fOff + 4 + k * 2 + 2 > len then a
                                  else readLks (k + 1, (B.u16 (v, fOff + 4 + k * 2), fv) :: a)
                              in readLks (0, acc) end
                          end
                  end
            in
              sortDedupLookups (List.foldl addFeatureIdx [] candidateIndices)
            end
        end
    end
    handle B.BinError _ => []

  fun readLookupHeader (tbl : Word8Vector.vector, llOff : int, lkIdx : int) : lookup_header option =
    let val len = Word8Vector.length tbl
    in
      if llOff <= 0 orelse llOff + 2 > len then NONE
      else
        let val lkCnt = B.u16 (tbl, llOff)
        in
          if lkIdx < 0 orelse lkIdx >= lkCnt orelse llOff + 2 + lkIdx * 2 + 2 > len then NONE
          else
            let val lkOff = llOff + B.u16 (tbl, llOff + 2 + lkIdx * 2)
            in
              if lkOff + 6 > len then NONE
              else
                let
                  val lkType = B.u16 (tbl, lkOff)
                  val lkFlag = B.u16 (tbl, lkOff + 2)
                  val stCnt = B.u16 (tbl, lkOff + 4)
                in
                  if stCnt > (len - lkOff - 6) div 2 then NONE
                  else
                    let
                      val subs =
                        List.tabulate (stCnt, fn i => lkOff + B.u16 (tbl, lkOff + 6 + i * 2))
                      val useMfs = Word.andb (Word.fromInt lkFlag, 0wx0010) <> 0w0
                      val mfsOff = lkOff + 6 + stCnt * 2
                      val mfs =
                        if useMfs andalso mfsOff + 2 <= len then SOME (B.u16 (tbl, mfsOff))
                        else NONE
                    in
                      SOME {
                        lookupType = lkType,
                        lookupFlag = lkFlag,
                        subtableOffsets = subs,
                        markFilteringSet = mfs
                      }
                    end
                end
            end
        end
    end
    handle B.BinError _ => NONE

  fun readExtensionSubtable (tbl : Word8Vector.vector, stOff : int)
      : {lookupType : int, subtableOffset : int} option =
    let val len = Word8Vector.length tbl
    in
      if stOff <= 0 orelse stOff + 8 > len then NONE
      else
        let
          val fmt = B.u16 (tbl, stOff)
          val extType = B.u16 (tbl, stOff + 2)
          val extRel = B.u32 (tbl, stOff + 4)
        in
          if fmt <> 1 orelse extRel <= 0 orelse extRel > len - stOff then NONE
          else SOME {lookupType = extType, subtableOffset = stOff + extRel}
        end
    end
    handle B.BinError _ => NONE

  (* ---- GPOS ValueRecord, PairPos, and legacy kern ---- *)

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

  fun valueRecordSize (vf : int) : int = popcount8 vf * 2

  val zeroValueRecord : value_record = {xPos = 0, yPos = 0, xAdv = 0, yAdv = 0}

  fun readValueRecord (v : Word8Vector.vector, off : int, vf : int) : value_record =
    let
      val w = Word.fromInt vf
      val len = Word8Vector.length v
      fun rd (b, curOff) =
        if Word.andb (w, b) <> 0w0 then
          let val vl = if curOff >= 0 andalso curOff + 2 <= len then B.i16 (v, curOff) else 0
          in (vl, curOff + 2) end
        else (0, curOff)
      val (xp, o1) = rd (0wx0001, off)
      val (yp, o2) = rd (0wx0002, o1)
      val (xa, o3) = rd (0wx0004, o2)
      val (ya, _)  = rd (0wx0008, o3)
    in
      {xPos = xp, yPos = yp, xAdv = xa, yAdv = ya}
    end
    handle B.BinError _ => zeroValueRecord

  fun queryPairPosSubtable (v : Word8Vector.vector, stOff : int, leftGid : int, rightGid : int)
      : {value1 : value_record, value2 : value_record, hasSecond : bool} option =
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
          val vr1Size = valueRecordSize vf1
          val vr2Size = valueRecordSize vf2
          val pairVrSize = vr1Size + vr2Size
          val hasSecond = Word.andb (Word.fromInt vf2, 0wxFF) <> 0w0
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
                          val avail = Int.max (0, Int.min (pvCnt, (len - psOff - 2) div recSize))
                          val i = BinarySearch.partitionPoint
                            (fn m => B.u16 (v, psOff + 2 + m * recSize) < rightGid) (0, avail)
                        in
                          if i < avail then
                            let val rOff = psOff + 2 + i * recSize
                            in
                              if B.u16 (v, rOff) = rightGid then
                                SOME {
                                  value1 = readValueRecord (v, rOff + 2, vf1),
                                  value2 = readValueRecord (v, rOff + 2 + vr1Size, vf2),
                                  hasSecond = hasSecond
                                }
                              else NONE
                            end
                          else NONE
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
                    else if pairVrSize = 0 then
                      SOME {value1 = zeroValueRecord, value2 = zeroValueRecord, hasSecond = false}
                    else
                      let
                        val relByteInf =
                          IntInf.* (IntInf.+ (IntInf.* (IntInf.fromInt c1, IntInf.fromInt c2Cnt),
                                              IntInf.fromInt c2),
                                    IntInf.fromInt pairVrSize)
                        val availInf = IntInf.fromInt (len - stOff - 16)
                      in
                        if IntInf.> (IntInf.+ (relByteInf, IntInf.fromInt pairVrSize), availInf) then NONE
                        else
                          let val recOff = stOff + 16 + IntInf.toInt relByteInf
                          in
                            SOME {
                              value1 = readValueRecord (v, recOff, vf1),
                              value2 = readValueRecord (v, recOff + vr1Size, vf2),
                              hasSecond = hasSecond
                            }
                          end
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
          fun evalLookup lkIdx =
            case readLookupHeader (gpos, llOff, lkIdx) of
              NONE => 0
            | SOME {lookupType, subtableOffsets, ...} =>
                let
                  fun trySubs [] = 0
                    | trySubs (stOff :: rest) =
                        let
                          val resOpt =
                            if lookupType = 2 then
                              queryPairPosSubtable (gpos, stOff, leftGid, rightGid)
                            else if lookupType = 9 then
                              (case readExtensionSubtable (gpos, stOff) of
                                 SOME {lookupType = 2, subtableOffset} =>
                                   queryPairPosSubtable (gpos, subtableOffset, leftGid, rightGid)
                               | _ => NONE)
                            else NONE
                        in
                          case resOpt of
                            SOME r => #xAdv (#value1 r)
                          | NONE => trySubs rest
                        end
                in
                  trySubs subtableOffsets
                end
        in
          if llOff <= 0 orelse llOff + 2 > len then NONE
          else SOME (List.foldl (fn (lkIdx, acc) => acc + evalLookup lkIdx) 0 kernLookups)
        end
    end
    handle B.BinError _ => NONE

  fun queryLegacyKern (kern : Word8Vector.vector, leftGid : int, rightGid : int) : int =
    let
      val len = Word8Vector.length kern
      fun bsearchFmt0 (pairsOff : int, nPairs : int) : int option =
        let
          val avail = Int.max (0, Int.min (nPairs, (len - pairsOff) div 6))
          val i = BinarySearch.partitionPoint (fn m =>
            let
              val pOff = pairsOff + m * 6
              val lg = B.u16 (kern, pOff)
              val rg = B.u16 (kern, pOff + 2)
            in
              lg < leftGid orelse (lg = leftGid andalso rg < rightGid)
            end) (0, avail)
        in
          if i < avail then
            let val pOff = pairsOff + i * 6
            in
              if B.u16 (kern, pOff) = leftGid andalso B.u16 (kern, pOff + 2) = rightGid then
                SOME (B.i16 (kern, pOff + 4))
              else NONE
            end
          else NONE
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
                    val nextPos =
                      if subLen < 8 then pos + 8
                      else if subLen > len - pos then len
                      else pos + subLen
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
    gdefGlyphClass (readGdef font, gid)

  (* ---- GPOS optical size & post fixed-pitch ---- *)

  fun opticalSizeFromGpos (font : OpenType.font) : real option =
    case OpenType.rawTable (font, "GPOS") of
      NONE => NONE
    | SOME gpos =>
        let val len = Word8Vector.length gpos
        in
          if len < 10 then NONE
          else
            let val flOff = B.u16 (gpos, 6)
            in
              if flOff <= 0 orelse flOff + 2 > len then NONE
              else
                let
                  val cnt = B.u16 (gpos, flOff)
                  fun scan i =
                    if i >= cnt orelse flOff + 2 + i * 6 + 6 > len then NONE
                    else
                      let
                        val rOff = flOff + 2 + i * 6
                        val ft = B.tag (gpos, rOff)
                      in
                        if ft = "size" then
                          let val fOff = flOff + B.u16 (gpos, rOff + 4)
                          in
                            if fOff + 4 > len then NONE
                            else
                              let val fpRel = B.u16 (gpos, fOff)
                              in
                                if fpRel = 0 orelse fOff + fpRel + 2 > len then NONE
                                else
                                  let val designSz = B.u16 (gpos, fOff + fpRel)
                                  in
                                    if designSz <= 0 then NONE
                                    else if designSz >= 30 then SOME (Real.fromInt designSz / 10.0)
                                    else SOME (Real.fromInt designSz)
                                  end
                              end
                          end
                        else scan (i + 1)
                      end
                in scan 0 end
            end
        end
        handle B.BinError _ => NONE

  fun isFixedPitch (font : OpenType.font) : bool =
    case OpenType.rawTable (font, "post") of
      NONE => false
    | SOME post =>
        if Word8Vector.length post >= 16 then
          B.u32w (post, 12) <> 0w0
        else false
        handle B.BinError _ => false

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
              if axisSize < 20 orelse axesOff > len orelse axisCount > (len - axesOff) div axisSize then []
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
            (case readExtensionSubtable (gsub, stOff) of
               SOME {lookupType = extType, subtableOffset} =>
                 if extType = 7 then NONE
                 else trySubtableAt (gsub, extType, subtableOffset, gids)
             | NONE => NONE)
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
                val inLen = List.length gids
                val maxOut =
                  if inLen > 15625 then Int.max (1000000, inLen)
                  else Int.max (4096, inLen * 64)
                fun applyLookup (lkIdx, curGids) =
                  case readLookupHeader (gsub, llOff, lkIdx) of
                    NONE => curGids
                  | SOME {lookupType, subtableOffsets, ...} =>
                      let
                        fun tryAll ([], _) = NONE
                          | tryAll (stOff :: sr, gs) =
                              case trySubtableAt (gsub, lookupType, stOff, gs) of
                                SOME res => SOME res
                              | NONE => tryAll (sr, gs)
                        fun walk ([], _, acc) = List.rev acc
                          | walk (gs as (g :: r), totalLen, acc) =
                              case tryAll (subtableOffsets, gs) of
                                SOME (outGs, after) =>
                                  let val nOut = List.length outGs
                                  in
                                    if nOut > 1 andalso (nOut - 1) > maxOut - totalLen then
                                      List.revAppend (acc, gs)
                                    else
                                      let val nextLen = if nOut > 1 then totalLen + (nOut - 1) else totalLen
                                      in walk (after, nextLen, List.revAppend (outGs, acc)) end
                                  end
                              | NONE => walk (r, totalLen, g :: acc)
                      in
                        walk (curGids, List.length curGids, [])
                      end
              in
                List.foldl applyLookup gids lkIndices
              end
          end
          handle B.BinError _ => gids

  fun applyGlyphFeature (font : OpenType.font, scriptTags : string list, langTagOpt : string option,
                         featTag : string, featVal : int, gid : int) : int =
    if featVal <= 0 then gid
    else
      case OpenType.rawTable (font, "GSUB") of
        NONE => gid
      | SOME gsub =>
          let
            val len = Word8Vector.length gsub
          in
            if len < 10 then gid
            else
              let
                val llOff = B.u16 (gsub, 8)
                val lookups = collectActiveLookups (gsub, scriptTags, langTagOpt, [(featTag, featVal)])
                fun applyLk (lkIdx, curG) =
                  case readLookupHeader (gsub, llOff, lkIdx) of
                    NONE => curG
                  | SOME {lookupType, subtableOffsets, ...} =>
                      let
                        fun trySub (t, stOff) =
                          if stOff <= 0 orelse stOff + 6 > len then NONE
                          else if t = 7 then
                            (case readExtensionSubtable (gsub, stOff) of
                               SOME {lookupType = extType, subtableOffset} =>
                                 if extType = 7 then NONE else trySub (extType, subtableOffset)
                             | NONE => NONE)
                          else if t = 1 then
                            let
                              val fmt = B.u16 (gsub, stOff)
                              val covOff = stOff + B.u16 (gsub, stOff + 2)
                            in
                              case lookupCoverage (gsub, covOff, curG) of
                                NONE => NONE
                              | SOME ci =>
                                  if fmt = 1 then
                                    SOME (Word.toInt (Word.andb (Word.fromInt (curG + B.i16 (gsub, stOff + 4)), 0wxFFFF)))
                                  else if fmt = 2 andalso ci < B.u16 (gsub, stOff + 4)
                                          andalso stOff + 6 + ci * 2 + 2 <= len then
                                    SOME (B.u16 (gsub, stOff + 6 + ci * 2))
                                  else NONE
                            end
                          else if t = 3 then
                            let
                              val covOff = stOff + B.u16 (gsub, stOff + 2)
                              val cnt = B.u16 (gsub, stOff + 4)
                            in
                              case lookupCoverage (gsub, covOff, curG) of
                                NONE => NONE
                              | SOME ci =>
                                  if ci >= cnt orelse stOff + 6 + ci * 2 + 2 > len then NONE
                                  else
                                    let val asOff = stOff + B.u16 (gsub, stOff + 6 + ci * 2)
                                    in
                                      if asOff + 2 > len then NONE
                                      else
                                        let
                                          val gCnt = B.u16 (gsub, asOff)
                                          val pick = Int.max (0, Int.min (gCnt - 1, featVal - 1))
                                        in
                                          if gCnt > 0 andalso asOff + 2 + pick * 2 + 2 <= len then
                                            SOME (B.u16 (gsub, asOff + 2 + pick * 2))
                                          else NONE
                                        end
                                    end
                            end
                          else NONE
                        fun scanSubs [] = curG
                          | scanSubs (stOff :: rest) =
                              case trySub (lookupType, stOff) of
                                SOME ng => ng
                              | NONE => scanSubs rest
                      in
                        scanSubs subtableOffsets
                      end
              in
                List.foldl (fn ((lkIdx, _), g) => applyLk (lkIdx, g)) gid lookups
              end
          end
          handle B.BinError _ => gid
end

(* Internal OpenType cmap parser (formats 0, 4, 6, 12, 13, 14) and writer (formats 4 & 12). *)
structure OtCmap =
struct
  structure B = OtBin

  type fmt4_seg = {
    startCode : int,
    endCode : int,
    idDelta : int,
    idRangeOffset : int,
    rangeOffPos : int
  }

  type fmt12_group = {
    startChar : int,
    endChar : int,
    startGlyph : int
  }

  datatype base_map =
      NoMap
    | Fmt0 of int vector
    | Fmt4 of {bytes : Word8Vector.vector, subEnd : int, segs : fmt4_seg vector}
    | Fmt6 of {firstCode : int, gids : int vector}
    | Fmt12 of fmt12_group vector
    | Fmt13 of fmt12_group vector

  type uvs_record = {
    varSelector : int,
    defOff : int,
    defCount : int,
    nonDefOff : int,
    nonDefCount : int
  }

  type uvs_table = {
    bytes : Word8Vector.vector,
    recs : uvs_record vector
  }

  type parsed_cmap = {
    base : base_map,
    uvs : uvs_table
  }

  val emptyUvs : uvs_table = {bytes = Word8Vector.fromList [], recs = Vector.fromList []}
  val empty : parsed_cmap = {base = NoMap, uvs = emptyUvs}

  fun mod65536 (x : int) : int =
    Word.toInt (Word.andb (Word.fromInt x, 0wxFFFF))

  (* ---- Format parsers ---- *)

  fun parseFmt0 (v : Word8Vector.vector, subOff : int) : base_map =
    let
      val () = B.checkRange (v, subOff, 262)
      val gids = Vector.tabulate (256, fn i => B.u8 (v, subOff + 6 + i))
    in
      Fmt0 gids
    end

  fun parseFmt4 (v : Word8Vector.vector, subOff : int) : base_map =
    let
      val () = B.checkRange (v, subOff, 14)
      val subLen = B.u16 (v, subOff + 2)
      val totalLen = Word8Vector.length v
      val subEnd = if subLen > totalLen - subOff then totalLen else subOff + subLen
      val segCountX2 = B.u16 (v, subOff + 6)
      val segCount = segCountX2 div 2
      val need = 16 + 8 * segCount
      val () =
        if segCount <= 0 orelse segCountX2 mod 2 <> 0 then
          B.fail (B.CorruptTable, SOME subOff, "invalid cmap format 4 segCountX2")
        else
          B.checkRange (v, subOff, need)
      val endCodeOff = subOff + 14
      val startCodeOff = endCodeOff + 2 * segCount + 2
      val idDeltaOff = startCodeOff + 2 * segCount
      val idRangeOff = idDeltaOff + 2 * segCount
      val rawSegs = Vector.tabulate (segCount, fn i =>
        {
          startCode = B.u16 (v, startCodeOff + 2 * i),
          endCode = B.u16 (v, endCodeOff + 2 * i),
          idDelta = B.i16 (v, idDeltaOff + 2 * i),
          idRangeOffset = B.u16 (v, idRangeOff + 2 * i),
          rangeOffPos = idRangeOff + 2 * i
        })
      fun isSorted i =
        i + 1 >= segCount
        orelse (#endCode (Vector.sub (rawSegs, i)) <= #endCode (Vector.sub (rawSegs, i + 1))
                andalso isSorted (i + 1))
      val segs =
        if isSorted 0 then rawSegs
        else
          Vector.fromList (B.sortBy (fn (a, b) => Int.compare (#endCode a, #endCode b))
                                    (List.tabulate (segCount, fn i => Vector.sub (rawSegs, i))))
    in
      Fmt4 {bytes = v, subEnd = subEnd, segs = segs}
    end

  fun parseFmt6 (v : Word8Vector.vector, subOff : int) : base_map =
    let
      val () = B.checkRange (v, subOff, 10)
      val firstCode = B.u16 (v, subOff + 6)
      val entryCount = B.u16 (v, subOff + 8)
      val () = B.checkRange (v, subOff + 10, entryCount * 2)
      val gids = Vector.tabulate (entryCount, fn i => B.u16 (v, subOff + 10 + 2 * i))
    in
      Fmt6 {firstCode = firstCode, gids = gids}
    end

  fun parseFmt12Or13 (isFmt13 : bool) (v : Word8Vector.vector, subOff : int) : base_map =
    let
      val () = B.checkRange (v, subOff, 16)
      val numGroups = B.u32 (v, subOff + 12)
      val avail = Word8Vector.length v - (subOff + 16)
      val () =
        if avail < 0 orelse numGroups > avail div 12 then
          B.fail (B.TruncatedData, SOME subOff, "cmap format 12/13 group table truncated")
        else ()
      val maxCpW = 0wx10FFFF : Word32.word
      val maxGidW = 0wxFFFF : Word32.word
      fun collect (i, prevEnd, acc) =
        if i >= numGroups then Vector.fromList (List.rev acc)
        else
          let
            val base = subOff + 16 + i * 12
            val scW = B.u32w (v, base)
            val ecW = B.u32w (v, base + 4)
            val sgW = B.u32w (v, base + 8)
          in
            if Word32.> (scW, maxCpW) orelse Word32.< (ecW, scW)
               orelse Word32.> (sgW, maxGidW)
            then
              collect (i + 1, prevEnd, acc)
            else
              let
                val sc = Word32.toInt scW
                val ec0 = Word32.toInt (if Word32.> (ecW, maxCpW) then maxCpW else ecW)
                val sg = Word32.toInt sgW
                val ec =
                  if isFmt13 then ec0
                  else Int.min (ec0, sc + (65535 - sg))
              in
                if sc <= prevEnd orelse ec < sc then
                  collect (i + 1, prevEnd, acc)
                else
                  let
                    val grp = {startChar = sc, endChar = ec, startGlyph = sg}
                  in
                    collect (i + 1, ec, grp :: acc)
                  end
              end
          end
      val groups = collect (0, ~1, [])
    in
      if isFmt13 then Fmt13 groups else Fmt12 groups
    end

  fun parseFmt14 (v : Word8Vector.vector, subOff : int) : uvs_table =
    let
      val len = Word8Vector.length v
      val () = B.checkRange (v, subOff, 10)
      val numRecs = B.u32 (v, subOff + 6)
      val avail = len - (subOff + 10)
      val () =
        if avail < 0 orelse numRecs > avail div 11 then
          B.fail (B.TruncatedData, SOME subOff, "cmap format 14 record table truncated")
        else ()
      fun validateSub (0, _) = (0, 0)
        | validateSub (relOff, entrySize) =
            if relOff < 0 orelse relOff > len - subOff - 4 then
              B.fail (B.TruncatedData, SOME subOff, "cmap format 14 subtable offset out of bounds")
            else
              let
                val pos = subOff + relOff
                val count = B.u32 (v, pos)
                val rem = len - (pos + 4)
              in
                if rem < 0 orelse count > rem div entrySize then
                  B.fail (B.TruncatedData, SOME pos, "cmap format 14 subtable truncated")
                else
                  (pos + 4, count)
              end
      val rawRecs = Vector.tabulate (numRecs, fn i =>
        let
          val rOff = subOff + 10 + i * 11
          val vs = B.u24 (v, rOff)
          val defRel = B.u32 (v, rOff + 3)
          val nonDefRel = B.u32 (v, rOff + 7)
          val (defOff, defCount) = validateSub (defRel, 4)
          val (nonDefOff, nonDefCount) = validateSub (nonDefRel, 5)
        in
          {
            varSelector = vs,
            defOff = defOff,
            defCount = defCount,
            nonDefOff = nonDefOff,
            nonDefCount = nonDefCount
          }
        end)
      fun isSorted i =
        i + 1 >= numRecs
        orelse (#varSelector (Vector.sub (rawRecs, i)) <= #varSelector (Vector.sub (rawRecs, i + 1))
                andalso isSorted (i + 1))
      val recs =
        if isSorted 0 then rawRecs
        else
          Vector.fromList (B.sortBy (fn (a, b) => Int.compare (#varSelector a, #varSelector b))
                                    (List.tabulate (numRecs, fn i => Vector.sub (rawRecs, i))))
    in
      {bytes = v, recs = recs}
    end

  (* Priority score for Unicode cmap subtable selection; higher is better.
     Prefers (3,10) > (0,4) > (0,6) > (3,1) > (0,3) > (0,0..2) > (1,0) > (3,0). *)
  fun subtablePriority (plat : int, enc : int, fmt : int) : int =
    let
      val fmtBonus =
        case fmt of
          12 => 40
        | 13 => 38
        | 4 => 30
        | 6 => 20
        | 0 => 10
        | _ => 0
      val peScore =
        case (plat, enc) of
          (3, 10) => 1000
        | (0, 4)  => 900
        | (0, 6)  => 850
        | (3, 1)  => 800
        | (0, 3)  => 700
        | (0, 2)  => 600
        | (0, 1)  => 550
        | (0, 0)  => 500
        | (1, 0)  => 300
        | (3, 0)  => 200
        | _ => 0
    in
      if fmtBonus = 0 orelse peScore = 0 then 0 else peScore + fmtBonus
    end

  fun parse (v : Word8Vector.vector) : parsed_cmap =
    let
      val len = Word8Vector.length v
      val () = B.checkRange (v, 0, 4)
      val numTables = B.u16 (v, 2)
      val () = B.checkRange (v, 4, numTables * 8)
      fun scan (i, bestScore, bestInfo, uvsOffOpt) =
        if i >= numTables then (bestInfo, uvsOffOpt)
        else
          let
            val recOff = 4 + i * 8
            val plat = B.u16 (v, recOff)
            val enc = B.u16 (v, recOff + 2)
            val subOff = B.u32 (v, recOff + 4)
          in
            if subOff < 0 orelse subOff > len - 2 then
              scan (i + 1, bestScore, bestInfo, uvsOffOpt)
            else
              let val fmt = B.u16 (v, subOff)
              in
                if fmt = 14 then
                  scan (i + 1, bestScore, bestInfo,
                        case uvsOffOpt of NONE => SOME subOff | SOME _ => uvsOffOpt)
                else
                  let val sc = subtablePriority (plat, enc, fmt)
                  in
                    if sc > bestScore then
                      scan (i + 1, sc, SOME (fmt, subOff), uvsOffOpt)
                    else
                      scan (i + 1, bestScore, bestInfo, uvsOffOpt)
                  end
              end
          end
      val (bestInfo, uvsOffOpt) = scan (0, 0, NONE, NONE)
      val base =
        case bestInfo of
          NONE => NoMap
        | SOME (0, off) => parseFmt0 (v, off)
        | SOME (4, off) => parseFmt4 (v, off)
        | SOME (6, off) => parseFmt6 (v, off)
        | SOME (12, off) => parseFmt12Or13 false (v, off)
        | SOME (13, off) => parseFmt12Or13 true (v, off)
        | SOME _ => NoMap
      val uvs =
        case uvsOffOpt of
          NONE => emptyUvs
        | SOME off => parseFmt14 (v, off)
    in
      {base = base, uvs = uvs}
    end

  (* ---- Lookup helpers ---- *)

  fun fmt4LookupSeg (bytes : Word8Vector.vector, subEnd : int, seg : fmt4_seg, cp : int) : int =
    if #idRangeOffset seg = 0 then
      mod65536 (cp + #idDelta seg)
    else
      let
        val addr = #rangeOffPos seg + #idRangeOffset seg + 2 * (cp - #startCode seg)
      in
        if addr < 0 orelse addr > subEnd - 2 then 0
        else
          let val raw = B.u16 (bytes, addr)
          in if raw = 0 then 0 else mod65536 (raw + #idDelta seg) end
      end

  fun lookupBase (base : base_map, cp : int) : int option =
    if cp < 0 orelse cp > 0x10FFFF then NONE
    else
      case base of
        NoMap => NONE
      | Fmt0 gids =>
          if cp < 256 then
            let val g = Vector.sub (gids, cp)
            in if g = 0 then NONE else SOME g end
          else NONE
      | Fmt6 {firstCode, gids} =>
          let val idx = cp - firstCode
          in
            if idx >= 0 andalso idx < Vector.length gids then
              let val g = Vector.sub (gids, idx)
              in if g = 0 then NONE else SOME g end
            else NONE
          end
      | Fmt4 {bytes, subEnd, segs} =>
          if cp > 0xFFFF then NONE
          else
            let
              val n = Vector.length segs
              val i = BinarySearch.partitionPoint (fn m => #endCode (Vector.sub (segs, m)) < cp) (0, n)
            in
              if i < n then
                let val s = Vector.sub (segs, i)
                in
                  if cp >= #startCode s then
                    let val g = fmt4LookupSeg (bytes, subEnd, s, cp)
                    in if g = 0 then NONE else SOME g end
                  else NONE
                end
              else NONE
            end
      | Fmt12 groups =>
          let
            val n = Vector.length groups
            val i = BinarySearch.partitionPoint (fn m => #endChar (Vector.sub (groups, m)) < cp) (0, n)
          in
            if i < n then
              let val grp = Vector.sub (groups, i)
              in
                if cp >= #startChar grp then
                  let val g = #startGlyph grp + (cp - #startChar grp)
                  in if g = 0 then NONE else SOME g end
                else NONE
              end
            else NONE
          end
      | Fmt13 groups =>
          let
            val n = Vector.length groups
            val i = BinarySearch.partitionPoint (fn m => #endChar (Vector.sub (groups, m)) < cp) (0, n)
          in
            if i < n then
              let val grp = Vector.sub (groups, i)
              in
                if cp >= #startChar grp then
                  let val g = #startGlyph grp
                  in if g = 0 then NONE else SOME g end
                else NONE
              end
            else NONE
          end

  fun lookup (cm : parsed_cmap, cp : int) : int option =
    lookupBase (#base cm, cp)

  fun lookupVariation (cm : parsed_cmap, cp : int, vs : int) : int option =
    let
      val {bytes, recs} = #uvs cm
      val nRecs = Vector.length recs
      val vsIdx = BinarySearch.partitionPoint (fn m => #varSelector (Vector.sub (recs, m)) < vs) (0, nRecs)
    in
      if vsIdx < nRecs andalso #varSelector (Vector.sub (recs, vsIdx)) = vs then
        let
          val r = Vector.sub (recs, vsIdx)
          val ndOff = #nonDefOff r
          val nNonDefs = #nonDefCount r
          val ndIdx = BinarySearch.partitionPoint (fn m => B.u24 (bytes, ndOff + m * 5) < cp) (0, nNonDefs)
        in
          if ndIdx < nNonDefs andalso B.u24 (bytes, ndOff + ndIdx * 5) = cp then
            let val g = B.u16 (bytes, ndOff + ndIdx * 5 + 3)
            in if g = 0 then NONE else SOME g end
          else
            let
              val dOff = #defOff r
              val nDefs = #defCount r
              val dIdx = BinarySearch.partitionPoint (fn m =>
                let val p = dOff + m * 4
                in B.u24 (bytes, p) + B.u8 (bytes, p + 3) < cp end) (0, nDefs)
            in
              if dIdx < nDefs andalso cp >= B.u24 (bytes, dOff + dIdx * 4) then
                lookup (cm, cp)
              else NONE
            end
        end
      else NONE
    end

  fun entries (cm : parsed_cmap) : (int * int) list =
    case #base cm of
      NoMap => []
    | Fmt0 gids =>
        let
          fun lp (i, acc) =
            if i >= 256 then List.rev acc
            else
              let val g = Vector.sub (gids, i)
              in lp (i + 1, if g = 0 then acc else (i, g) :: acc) end
        in lp (0, []) end
    | Fmt6 {firstCode, gids} =>
        let
          val n = Vector.length gids
          fun lp (i, acc) =
            if i >= n then List.rev acc
            else
              let val g = Vector.sub (gids, i)
              in lp (i + 1, if g = 0 then acc else (firstCode + i, g) :: acc) end
        in lp (0, []) end
    | Fmt4 {bytes, subEnd, segs} =>
        let
          val nSegs = Vector.length segs
          fun walkSegs (si, acc) =
            if si >= nSegs then List.rev acc
            else
              let
                val s = Vector.sub (segs, si)
                val sc = #startCode s
                val ec = #endCode s
                fun walkCp (cp, a) =
                  if cp > ec then a
                  else
                    let val g = fmt4LookupSeg (bytes, subEnd, s, cp)
                    in walkCp (cp + 1, if g = 0 then a else (cp, g) :: a) end
              in
                if sc = 0xFFFF andalso ec = 0xFFFF then walkSegs (si + 1, acc)
                else walkSegs (si + 1, walkCp (sc, acc))
              end
        in
          walkSegs (0, [])
        end
    | Fmt12 groups =>
        let
          val nGrps = Vector.length groups
          fun walkGrps (gi, acc) =
            if gi >= nGrps then List.rev acc
            else
              let
                val grp = Vector.sub (groups, gi)
                val sc = #startChar grp
                val ec = #endChar grp
                val sg = #startGlyph grp
                fun walkCp (cp, a) =
                  if cp > ec then a
                  else
                    let val g = sg + (cp - sc)
                    in walkCp (cp + 1, if g = 0 then a else (cp, g) :: a) end
              in
                walkGrps (gi + 1, walkCp (sc, acc))
              end
        in
          walkGrps (0, [])
        end
    | Fmt13 groups =>
        let
          val nGrps = Vector.length groups
          fun walkGrps (gi, acc) =
            if gi >= nGrps then List.rev acc
            else
              let
                val grp = Vector.sub (groups, gi)
                val sc = #startChar grp
                val ec = #endChar grp
                val sg = #startGlyph grp
                fun walkCp (cp, a) =
                  if cp > ec then a
                  else walkCp (cp + 1, (cp, sg) :: a)
              in
                if sg = 0 then walkGrps (gi + 1, acc)
                else walkGrps (gi + 1, walkCp (sc, acc))
              end
        in
          walkGrps (0, [])
        end

  (* ---- Optimal cmap Format 4 (BMP) + Format 12 (non-BMP) encoder ---- *)

  datatype enc_seg4 =
      DeltaSeg of {startCode : int, endCode : int, delta : int}
    | ArraySeg of {startCode : int, endCode : int, revGids : int list}

  fun normalizeEntries (pairs : (int * int) list) : (int * int) list =
    let
      val filtered =
        List.filter (fn (cp, gid) => cp >= 0 andalso cp <= 0x10FFFF andalso gid > 0 andalso gid <= 65535) pairs
      val sorted = B.sortBy (fn ((c1, _), (c2, _)) => Int.compare (c1, c2)) filtered
      (* Deduplicate keeping last value for identical codepoint *)
      fun dedup ([], acc) = List.rev acc
        | dedup ([x], acc) = List.rev (x :: acc)
        | dedup ((c1, g1) :: (c2, g2) :: t, acc) =
            if c1 = c2 then dedup ((c2, g2) :: t, acc)
            else dedup ((c2, g2) :: t, (c1, g1) :: acc)
    in
      dedup (sorted, [])
    end

  fun tryBuildFmt4Subtable (bmpPairs : (int * int) list) : Word8Vector.vector option =
    let
      val validBmp = List.filter (fn (cp, _) => cp >= 0 andalso cp < 0xFFFF) bmpPairs
      (* Step 1: group into maximal constant-delta contiguous runs *)
      fun groupDelta ([], acc) = List.rev acc
        | groupDelta ((cp, gid) :: rest, acc) =
            let
              val d = mod65536 (gid - cp)
              fun extend (sc, ec, []) = List.rev (DeltaSeg {startCode = sc, endCode = ec, delta = d} :: acc)
                | extend (sc, ec, (c, g) :: r) =
                    if c = ec + 1 andalso mod65536 (g - c) = d then
                      extend (sc, c, r)
                    else
                      groupDelta ((c, g) :: r, DeltaSeg {startCode = sc, endCode = ec, delta = d} :: acc)
            in
              extend (cp, cp, rest)
            end
      val rawSegs = groupDelta (validBmp, [])
      (* Step 2: coalesce adjacent short delta segments (len <= 3) in O(n) using reversed revGids *)
      fun pushDeltaRev (sc, ec, d, acc) =
        let
          fun lp (c, a) =
            if c > ec then a
            else lp (c + 1, mod65536 (c + d) :: a)
        in lp (sc, acc) end
      fun coalesce ([], acc) = List.rev acc
        | coalesce ([s], acc) = List.rev (s :: acc)
        | coalesce (DeltaSeg s1 :: DeltaSeg s2 :: rest, acc) =
            if #endCode s1 + 1 = #startCode s2
               andalso (#endCode s1 - #startCode s1) <= 2
               andalso (#endCode s2 - #startCode s2) <= 2
            then
              let
                val r1 = pushDeltaRev (#startCode s1, #endCode s1, #delta s1, [])
                val r2 = pushDeltaRev (#startCode s2, #endCode s2, #delta s2, r1)
              in
                coalesce (ArraySeg {startCode = #startCode s1, endCode = #endCode s2, revGids = r2} :: rest, acc)
              end
            else coalesce (DeltaSeg s2 :: rest, DeltaSeg s1 :: acc)
        | coalesce (ArraySeg a :: DeltaSeg s2 :: rest, acc) =
            if #endCode a + 1 = #startCode s2 andalso (#endCode s2 - #startCode s2) <= 2 then
              let val r2 = pushDeltaRev (#startCode s2, #endCode s2, #delta s2, #revGids a)
              in coalesce (ArraySeg {startCode = #startCode a, endCode = #endCode s2, revGids = r2} :: rest, acc) end
            else coalesce (DeltaSeg s2 :: rest, ArraySeg a :: acc)
        | coalesce (s :: rest, acc) = coalesce (rest, s :: acc)

      val segs = coalesce (rawSegs, []) @ [DeltaSeg {startCode = 0xFFFF, endCode = 0xFFFF, delta = 1}]
      val segCount = List.length segs
      val segCountX2 = segCount * 2
      val (p, k) = B.maxPow2AndLog segCount
      val searchRange = p * 2
      val entrySelector = k
      val rangeShift = segCountX2 - searchRange

      (* Build glyphIdArray and idRangeOffset values *)
      fun computeOffsets ([], _, gCnt, glyphAcc, roAcc) = (gCnt, List.rev glyphAcc, List.rev roAcc)
        | computeOffsets (DeltaSeg _ :: rest, idx, gCnt, glyphAcc, roAcc) =
            computeOffsets (rest, idx + 1, gCnt, glyphAcc, 0 :: roAcc)
        | computeOffsets (ArraySeg {revGids, ...} :: rest, idx, gCnt, glyphAcc, roAcc) =
            let
              val wordsAfterRo = (segCount - idx) + gCnt
              val ro = wordsAfterRo * 2
              val nG = List.length revGids
            in
              computeOffsets (rest, idx + 1, gCnt + nG,
                              revGids @ glyphAcc, ro :: roAcc)
            end
      val (glyphCount, glyphArray, rangeOffsets) = computeOffsets (segs, 0, 0, [], [])
      val subLen = 16 + 8 * segCount + 2 * glyphCount
    in
      if subLen > 65535 then NONE
      else
        let
          val b = B.newBuf subLen
          fun segStart (DeltaSeg s) = #startCode s
            | segStart (ArraySeg a) = #startCode a
          fun segEnd (DeltaSeg s) = #endCode s
            | segEnd (ArraySeg a) = #endCode a
          fun segDelta (DeltaSeg s) = #delta s
            | segDelta (ArraySeg _) = 0
        in
          B.putU16 (b, 4);
          B.putU16 (b, subLen);
          B.putU16 (b, 0); (* language *)
          B.putU16 (b, segCountX2);
          B.putU16 (b, searchRange);
          B.putU16 (b, entrySelector);
          B.putU16 (b, rangeShift);
          List.app (fn s => B.putU16 (b, segEnd s)) segs;
          B.putU16 (b, 0); (* reservedPad *)
          List.app (fn s => B.putU16 (b, segStart s)) segs;
          List.app (fn s => B.putU16 (b, segDelta s)) segs;
          List.app (fn ro => B.putU16 (b, ro)) rangeOffsets;
          List.app (fn g => B.putU16 (b, g)) glyphArray;
          SOME (B.toVector b)
        end
    end

  fun buildFmt12Subtable (allPairs : (int * int) list) : Word8Vector.vector =
    let
      fun groupRuns ([], acc) = List.rev acc
        | groupRuns ((cp, gid) :: rest, acc) =
            let
              fun extend (sc, ec, sg, []) = List.rev ((sc, ec, sg) :: acc)
                | extend (sc, ec, sg, (c, g) :: r) =
                    if c = ec + 1 andalso g = sg + (c - sc) then
                      extend (sc, c, sg, r)
                    else
                      groupRuns ((c, g) :: r, (sc, ec, sg) :: acc)
            in
              extend (cp, cp, gid, rest)
            end
      val groups = groupRuns (allPairs, [])
      val numGroups = List.length groups
      val subLen = 16 + numGroups * 12
      val b = B.newBuf subLen
    in
      B.putU16 (b, 12);
      B.putU16 (b, 0);
      B.putU32 (b, subLen);
      B.putU32 (b, 0);
      B.putU32 (b, numGroups);
      List.app (fn (sc, ec, sg) => (B.putU32 (b, sc); B.putU32 (b, ec); B.putU32 (b, sg))) groups;
      B.toVector b
    end

  fun encode (rawPairs : (int * int) list) : Word8Vector.vector =
    let
      val pairs = normalizeEntries rawPairs
      val hasAstral = List.exists (fn (cp, _) => cp > 0xFFFF) pairs
      val bmpPairs = List.filter (fn (cp, _) => cp <= 0xFFFF) pairs
      val fmt4Opt = tryBuildFmt4Subtable bmpPairs
    in
      case (fmt4Opt, hasAstral) of
        (SOME fmt4, false) =>
          let
            (* Two encoding records: (0, 3) Unicode BMP and (3, 1) Windows BMP, sharing fmt4 *)
            val off4 = 4 + 2 * 8
            val b = B.newBuf (off4 + Word8Vector.length fmt4)
          in
            B.putU16 (b, 0); (* version *)
            B.putU16 (b, 2); (* numTables *)
            B.putU16 (b, 0); B.putU16 (b, 3); B.putU32 (b, off4);
            B.putU16 (b, 3); B.putU16 (b, 1); B.putU32 (b, off4);
            B.putBytes (b, fmt4);
            B.toVector b
          end
      | (SOME fmt4, true) =>
          let
            (* Four encoding records: (0,3) fmt4, (0,4) fmt12, (3,1) fmt4, (3,10) fmt12 *)
            val fmt12 = buildFmt12Subtable pairs
            val off4 = 4 + 4 * 8
            val off12 = off4 + Word8Vector.length fmt4
            val b = B.newBuf (off12 + Word8Vector.length fmt12)
          in
            B.putU16 (b, 0); (* version *)
            B.putU16 (b, 4); (* numTables *)
            B.putU16 (b, 0); B.putU16 (b, 3); B.putU32 (b, off4);
            B.putU16 (b, 0); B.putU16 (b, 4); B.putU32 (b, off12);
            B.putU16 (b, 3); B.putU16 (b, 1); B.putU32 (b, off4);
            B.putU16 (b, 3); B.putU16 (b, 10); B.putU32 (b, off12);
            B.putBytes (b, fmt4);
            B.putBytes (b, fmt12);
            B.toVector b
          end
      | (NONE, _) =>
          let
            (* Format 4 exceeded 65535 bytes: emit Format 12 for (0, 4) and (3, 10) *)
            val fmt12 = buildFmt12Subtable pairs
            val off12 = 4 + 2 * 8
            val b = B.newBuf (off12 + Word8Vector.length fmt12)
          in
            B.putU16 (b, 0);
            B.putU16 (b, 2);
            B.putU16 (b, 0); B.putU16 (b, 4); B.putU32 (b, off12);
            B.putU16 (b, 3); B.putU16 (b, 10); B.putU32 (b, off12);
            B.putBytes (b, fmt12);
            B.toVector b
          end
    end
end

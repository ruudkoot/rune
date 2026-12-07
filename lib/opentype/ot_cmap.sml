(* Internal OpenType cmap parser (formats 0, 4, 6, 12, 14) and writer (formats 4 & 12). *)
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

  type uvs_record = {
    varSelector : int,
    defaults : (int * int) vector,
    nonDefaults : (int * int) vector
  }

  type parsed_cmap = {
    base : base_map,
    uvs : uvs_record vector
  }

  val empty : parsed_cmap = {base = NoMap, uvs = Vector.fromList []}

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
      val subEnd = Int.min (subOff + subLen, totalLen)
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
      val segs = Vector.tabulate (segCount, fn i =>
        {
          startCode = B.u16 (v, startCodeOff + 2 * i),
          endCode = B.u16 (v, endCodeOff + 2 * i),
          idDelta = B.i16 (v, idDeltaOff + 2 * i),
          idRangeOffset = B.u16 (v, idRangeOff + 2 * i),
          rangeOffPos = idRangeOff + 2 * i
        })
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

  fun parseFmt12 (v : Word8Vector.vector, subOff : int) : base_map =
    let
      val () = B.checkRange (v, subOff, 16)
      val numGroups = B.u32 (v, subOff + 12)
      val () = B.checkRange (v, subOff + 16, numGroups * 12)
      val maxCpW = 0wx10FFFF : Word32.word
      fun collect (i, acc) =
        if i >= numGroups then Vector.fromList (List.rev acc)
        else
          let
            val base = subOff + 16 + i * 12
            val scW = B.u32w (v, base)
            val ecW = B.u32w (v, base + 4)
            val sgW = B.u32w (v, base + 8)
          in
            if Word32.> (scW, maxCpW) orelse Word32.< (ecW, scW)
               orelse Word32.> (sgW, B.maxSafeIntW32)
            then
              collect (i + 1, acc)
            else
              let
                val ecClamped = if Word32.> (ecW, maxCpW) then maxCpW else ecW
                val grp = {
                  startChar = Word32.toInt scW,
                  endChar = Word32.toInt ecClamped,
                  startGlyph = Word32.toInt sgW
                }
              in
                collect (i + 1, grp :: acc)
              end
          end
    in
      Fmt12 (collect (0, []))
    end

  fun parseFmt14 (v : Word8Vector.vector, subOff : int) : uvs_record vector =
    let
      val () = B.checkRange (v, subOff, 10)
      val numRecs = B.u32 (v, subOff + 6)
      val () = B.checkRange (v, subOff + 10, numRecs * 11)
      fun parseDefaults 0 = Vector.fromList []
        | parseDefaults relOff =
            let
              val pos = subOff + relOff
              val count = B.u32 (v, pos)
              val () = B.checkRange (v, pos + 4, count * 4)
            in
              Vector.tabulate (count, fn i =>
                let
                  val s = B.u24 (v, pos + 4 + i * 4)
                  val add = B.u8 (v, pos + 4 + i * 4 + 3)
                in
                  (s, s + add)
                end)
            end
      fun parseNonDefaults 0 = Vector.fromList []
        | parseNonDefaults relOff =
            let
              val pos = subOff + relOff
              val count = B.u32 (v, pos)
              val () = B.checkRange (v, pos + 4, count * 5)
            in
              Vector.tabulate (count, fn i =>
                let
                  val cp = B.u24 (v, pos + 4 + i * 5)
                  val gid = B.u16 (v, pos + 4 + i * 5 + 3)
                in
                  (cp, gid)
                end)
            end
    in
      Vector.tabulate (numRecs, fn i =>
        let
          val rOff = subOff + 10 + i * 11
          val vs = B.u24 (v, rOff)
          val defOff = B.u32 (v, rOff + 3)
          val nonDefOff = B.u32 (v, rOff + 7)
        in
          {
            varSelector = vs,
            defaults = parseDefaults defOff,
            nonDefaults = parseNonDefaults nonDefOff
          }
        end)
    end

  (* Priority score for Unicode cmap subtable selection; higher is better.
     Prefers (3,10) > (0,4) > (0,6) > (3,1) > (0,3) > (0,0..2) > (1,0) > (3,0). *)
  fun subtablePriority (plat : int, enc : int, fmt : int) : int =
    let
      val fmtBonus =
        case fmt of
          12 => 40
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
            if subOff + 2 > Word8Vector.length v then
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
        | SOME (12, off) => parseFmt12 (v, off)
        | SOME _ => NoMap
      val uvs =
        case uvsOffOpt of
          NONE => Vector.fromList []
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
        if addr < 0 orelse addr + 2 > subEnd then 0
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
              (* Binary search for first segment with endCode >= cp *)
              fun bsearch (lo, hi) =
                if lo > hi then NONE
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val s = Vector.sub (segs, mid)
                  in
                    if cp > #endCode s then bsearch (mid + 1, hi)
                    else if cp < #startCode s then bsearch (lo, mid - 1)
                    else
                      let val g = fmt4LookupSeg (bytes, subEnd, s, cp)
                      in if g = 0 then NONE else SOME g end
                  end
            in
              bsearch (0, Vector.length segs - 1)
            end
      | Fmt12 groups =>
          let
            fun bsearch (lo, hi) =
              if lo > hi then NONE
              else
                let
                  val mid = lo + (hi - lo) div 2
                  val grp = Vector.sub (groups, mid)
                in
                  if cp > #endChar grp then bsearch (mid + 1, hi)
                  else if cp < #startChar grp then bsearch (lo, mid - 1)
                  else
                    let val g = #startGlyph grp + (cp - #startChar grp)
                    in if g = 0 then NONE else SOME g end
                end
          in
            bsearch (0, Vector.length groups - 1)
          end

  fun lookup (cm : parsed_cmap, cp : int) : int option =
    lookupBase (#base cm, cp)

  fun lookupVariation (cm : parsed_cmap, cp : int, vs : int) : int option =
    let
      val recs = #uvs cm
      fun findVs (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val r = Vector.sub (recs, mid)
          in
            if vs > #varSelector r then findVs (mid + 1, hi)
            else if vs < #varSelector r then findVs (lo, mid - 1)
            else SOME r
          end
      fun findNonDef (v : (int * int) vector, lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (c, g) = Vector.sub (v, mid)
          in
            if cp > c then findNonDef (v, mid + 1, hi)
            else if cp < c then findNonDef (v, lo, mid - 1)
            else if g = 0 then NONE else SOME g
          end
      fun inDefaults (v : (int * int) vector, lo, hi) =
        if lo > hi then false
        else
          let
            val mid = lo + (hi - lo) div 2
            val (s, e) = Vector.sub (v, mid)
          in
            if cp > e then inDefaults (v, mid + 1, hi)
            else if cp < s then inDefaults (v, lo, mid - 1)
            else true
          end
    in
      case findVs (0, Vector.length recs - 1) of
        NONE => NONE
      | SOME r =>
          (case findNonDef (#nonDefaults r, 0, Vector.length (#nonDefaults r) - 1) of
             SOME g => SOME g
           | NONE =>
               if inDefaults (#defaults r, 0, Vector.length (#defaults r) - 1) then
                 lookup (cm, cp)
               else NONE)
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

  (* ---- Optimal cmap Format 4 (BMP) + Format 12 (non-BMP) encoder ---- *)

  datatype enc_seg4 =
      DeltaSeg of {startCode : int, endCode : int, delta : int}
    | ArraySeg of {startCode : int, endCode : int, gids : int list}

  fun normalizeEntries (pairs : (int * int) list) : (int * int) list =
    let
      val filtered =
        List.filter (fn (cp, gid) => cp >= 0 andalso cp <= 0x10FFFF andalso gid > 0 andalso gid <= 65535) pairs
      val sorted = B.sortBy (fn ((c1, _), (c2, _)) => Int.compare (c1, c2)) filtered
      (* Deduplicate keeping last value for identical codepoint *)
      fun dedup [] = []
        | dedup [x] = [x]
        | dedup ((c1, g1) :: (c2, g2) :: t) =
            if c1 = c2 then dedup ((c2, g2) :: t)
            else (c1, g1) :: dedup ((c2, g2) :: t)
    in
      dedup sorted
    end

  fun buildFmt4Subtable (bmpPairs : (int * int) list) : Word8Vector.vector =
    let
      val validBmp = List.filter (fn (cp, _) => cp >= 0 andalso cp < 0xFFFF) bmpPairs
      (* Step 1: group into maximal constant-delta contiguous runs *)
      fun groupDelta [] = []
        | groupDelta ((cp, gid) :: rest) =
            let
              val d = mod65536 (gid - cp)
              fun extend (sc, ec, []) = [DeltaSeg {startCode = sc, endCode = ec, delta = d}]
                | extend (sc, ec, (c, g) :: r) =
                    if c = ec + 1 andalso mod65536 (g - c) = d then
                      extend (sc, c, r)
                    else
                      DeltaSeg {startCode = sc, endCode = ec, delta = d} :: groupDelta ((c, g) :: r)
            in
              extend (cp, cp, rest)
            end
      val rawSegs = groupDelta validBmp
      (* Step 2: coalesce adjacent short delta segments (len <= 3) into ArraySegs to keep
         Format 4 well under its 65535-byte limit even for huge scattered BMP maps. *)
      fun expandDelta (sc, ec, d) =
        let
          fun lp (c, acc) =
            if c > ec then List.rev acc
            else lp (c + 1, mod65536 (c + d) :: acc)
        in lp (sc, []) end
      fun coalesce [] = []
        | coalesce [s] = [s]
        | coalesce (DeltaSeg s1 :: DeltaSeg s2 :: rest) =
            if #endCode s1 + 1 = #startCode s2
               andalso (#endCode s1 - #startCode s1) <= 2
               andalso (#endCode s2 - #startCode s2) <= 2
            then
              let
                val gs = expandDelta (#startCode s1, #endCode s1, #delta s1)
                         @ expandDelta (#startCode s2, #endCode s2, #delta s2)
              in
                coalesce (ArraySeg {startCode = #startCode s1, endCode = #endCode s2, gids = gs} :: rest)
              end
            else DeltaSeg s1 :: coalesce (DeltaSeg s2 :: rest)
        | coalesce (ArraySeg a :: DeltaSeg s2 :: rest) =
            if #endCode a + 1 = #startCode s2 andalso (#endCode s2 - #startCode s2) <= 2 then
              let val gs = #gids a @ expandDelta (#startCode s2, #endCode s2, #delta s2)
              in coalesce (ArraySeg {startCode = #startCode a, endCode = #endCode s2, gids = gs} :: rest) end
            else ArraySeg a :: coalesce (DeltaSeg s2 :: rest)
        | coalesce (s :: rest) = s :: coalesce rest

      val segs = coalesce rawSegs @ [DeltaSeg {startCode = 0xFFFF, endCode = 0xFFFF, delta = 1}]
      val segCount = List.length segs
      val segCountX2 = segCount * 2
      val (p, k) = B.maxPow2AndLog segCount
      val searchRange = p * 2
      val entrySelector = k
      val rangeShift = segCountX2 - searchRange

      (* Build glyphIdArray and idRangeOffset values *)
      fun computeOffsets ([], _, _, glyphAcc, roAcc) = (List.rev glyphAcc, List.rev roAcc)
        | computeOffsets (DeltaSeg _ :: rest, idx, gCnt, glyphAcc, roAcc) =
            computeOffsets (rest, idx + 1, gCnt, glyphAcc, 0 :: roAcc)
        | computeOffsets (ArraySeg {gids, ...} :: rest, idx, gCnt, glyphAcc, roAcc) =
            let
              val wordsAfterRo = (segCount - idx) + gCnt
              val ro = wordsAfterRo * 2
            in
              computeOffsets (rest, idx + 1, gCnt + List.length gids,
                              List.revAppend (gids, glyphAcc), ro :: roAcc)
            end
      val (glyphArray, rangeOffsets) = computeOffsets (segs, 0, 0, [], [])
      val subLen = 16 + 8 * segCount + 2 * List.length glyphArray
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
      B.toVector b
    end

  fun buildFmt12Subtable (allPairs : (int * int) list) : Word8Vector.vector =
    let
      fun groupRuns [] = []
        | groupRuns ((cp, gid) :: rest) =
            let
              fun extend (sc, ec, sg, []) = [(sc, ec, sg)]
                | extend (sc, ec, sg, (c, g) :: r) =
                    if c = ec + 1 andalso g = sg + (c - sc) then
                      extend (sc, c, sg, r)
                    else
                      (sc, ec, sg) :: groupRuns ((c, g) :: r)
            in
              extend (cp, cp, gid, rest)
            end
      val groups = groupRuns allPairs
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
      val fmt4 = buildFmt4Subtable bmpPairs
    in
      if not hasAstral then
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
      else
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
    end
end

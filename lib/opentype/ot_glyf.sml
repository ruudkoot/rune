(* Internal TrueType loca/glyf decoder (simple and recursive F2Dot14 composite),
   contour compiler, hinting stripper, and composite remapper. *)
structure OtGlyf =
struct
  structure B = OtBin
  structure G = Geom2d

  fun mapErrCode c =
    case c of
      B.InvalidHeader => OpenType.InvalidHeader
    | B.InvalidTableDirectory => OpenType.InvalidTableDirectory
    | B.InvalidChecksum => OpenType.InvalidChecksum
    | B.MissingRequiredTable => OpenType.MissingRequiredTable
    | B.CorruptTable => OpenType.CorruptTable
    | B.UnsupportedFormat => OpenType.UnsupportedFormat
    | B.RecursionLimitExceeded => OpenType.RecursionLimitExceeded
    | B.TruncatedData => OpenType.TruncatedData

  fun fail (code, off, msg) =
    raise OpenType.OpenTypeError {code = code, offset = off, message = msg}

  fun wrapBin (f : unit -> 'a) : 'a =
    f ()
    handle B.BinError {code, offset, message} =>
      fail (mapErrCode code, offset, message)

  fun computeBBox (contours : G.segment list list) : G.bbox =
    List.foldl (fn (segs, acc) =>
      List.foldl (fn (seg, bb) => G.unionBBox (bb, G.Box (G.segmentBounds seg))) acc segs)
      G.EmptyBox contours

  (* ---- loca parsing ---- *)

  fun parseLoca (head : Word8Vector.vector, loca : Word8Vector.vector, numGlyphs : int) : int vector =
    wrapBin (fn () =>
      let
        val () = if Word8Vector.length head < 54 then
                   fail (OpenType.TruncatedData, SOME 0, "head table shorter than 54 bytes")
                 else ()
        val locFmt = B.i16 (head, 50)
      in
        if locFmt = 0 then
          let
            val () = B.checkRange (loca, 0, (numGlyphs + 1) * 2)
          in
            Vector.tabulate (numGlyphs + 1, fn i => B.u16 (loca, i * 2) * 2)
          end
        else if locFmt = 1 then
          let
            val () = B.checkRange (loca, 0, (numGlyphs + 1) * 4)
          in
            Vector.tabulate (numGlyphs + 1, fn i => B.u32 (loca, i * 4))
          end
        else
          fail (OpenType.CorruptTable, SOME 50,
                "invalid head.indexToLocFormat: " ^ Int.toString locFmt)
      end)

  (* ---- Simple glyph decoding ---- *)

  fun ptEq (a : G.point, b : G.point) : bool =
    Real.abs (#x a - #x b) < 1.0e~9 andalso Real.abs (#y a - #y b) < 1.0e~9

  fun midPt (a : G.point, b : G.point) : G.point =
    G.pt ((#x a + #x b) * 0.5, (#y a + #y b) * 0.5)

  (* Convert a closed TrueType contour ring of (point, onCurve) to Geom2d segments. *)
  fun contourToSegments (pts : (G.point * bool) list) : G.segment list =
    case pts of
      [] => []
    | [_] => []
    | _ =>
        let
          val v = Vector.fromList pts
          val n = Vector.length v
          val (p0, on0) = Vector.sub (v, 0)
          val (pLast, onLast) = Vector.sub (v, n - 1)
          val (startPt, ordered) =
            if on0 then
              (p0, List.tabulate (n - 1, fn i => Vector.sub (v, i + 1)))
            else if onLast then
              (pLast, List.tabulate (n - 1, fn i => Vector.sub (v, i)))
            else
              (midPt (pLast, p0), List.tabulate (n, fn i => Vector.sub (v, i)))
          fun walk ([], cur, pending, acc) =
                (case pending of
                   NONE =>
                     if ptEq (cur, startPt) then List.rev acc
                     else List.rev (G.SegLine (cur, startPt) :: acc)
                 | SOME c =>
                     List.rev (G.SegQuad (cur, c, startPt) :: acc))
            | walk ((q, on) :: rest, cur, pending, acc) =
                if on then
                  case pending of
                    NONE =>
                      if ptEq (cur, q) then walk (rest, q, NONE, acc)
                      else walk (rest, q, NONE, G.SegLine (cur, q) :: acc)
                  | SOME c =>
                      walk (rest, q, NONE, G.SegQuad (cur, c, q) :: acc)
                else
                  case pending of
                    NONE => walk (rest, cur, SOME q, acc)
                  | SOME c =>
                      let val m = midPt (c, q)
                      in walk (rest, m, SOME q, G.SegQuad (cur, c, m) :: acc) end
        in
          walk (ordered, startPt, NONE, [])
        end

  val maxCompositeDepth = 32
  val maxTotalComponents = 4096
  val maxTotalPoints = 131072

  fun decodeSimple (glyf : Word8Vector.vector, startOff : int, endOff : int,
                    nContours : int, ptBudget : int ref) : G.segment list list * G.point list =
    if nContours = 0 then ([], [])
    else
      let
        val () = if startOff + 10 + nContours * 2 + 2 > endOff then
                   fail (OpenType.TruncatedData, SOME startOff, "truncated simple glyph header")
                 else ()
        val endPts = Vector.tabulate (nContours, fn i => B.u16 (glyf, startOff + 10 + i * 2))
        (* Verify non-decreasing contour endpoints *)
        fun checkEnds i =
          if i >= nContours then ()
          else if i > 0 andalso Vector.sub (endPts, i) < Vector.sub (endPts, i - 1) then
            fail (OpenType.CorruptTable, SOME startOff, "non-monotonic endPtsOfContours")
          else checkEnds (i + 1)
        val () = checkEnds 0
        val nPoints = Vector.sub (endPts, nContours - 1) + 1
        val () =
          if nPoints > maxTotalPoints - !ptBudget then
            fail (OpenType.RecursionLimitExceeded, SOME startOff,
                  "glyph outline point count exceeded safety limit of " ^ Int.toString maxTotalPoints)
          else
            ptBudget := !ptBudget + nPoints
        val instrLenOff = startOff + 10 + nContours * 2
        val instrLen = B.u16 (glyf, instrLenOff)
        val flagsStart = instrLenOff + 2 + instrLen
        val () = if flagsStart > endOff then
                   fail (OpenType.TruncatedData, SOME instrLenOff, "truncated glyph instructions")
                 else ()
        (* Unpack RLE flags *)
        val flagsArr = Array.array (nPoints, 0)
        fun readFlags (pos, idx) =
          if idx >= nPoints then pos
          else if pos >= endOff then
            fail (OpenType.TruncatedData, SOME pos, "truncated simple glyph flags")
          else
            let
              val fl = B.u8 (glyf, pos)
              val hasRepeat = Word.andb (Word.fromInt fl, 0wx08) <> 0w0
            in
              if hasRepeat then
                if pos + 1 >= endOff then
                  fail (OpenType.TruncatedData, SOME (pos + 1), "truncated flag repeat count")
                else
                  let
                    val rep = B.u8 (glyf, pos + 1)
                    val cnt = rep + 1
                    val () = if idx + cnt > nPoints then
                               fail (OpenType.CorruptTable, SOME pos, "flag repeat exceeds numPoints")
                             else ()
                    fun fill k =
                      if k >= cnt then ()
                      else (Array.update (flagsArr, idx + k, fl); fill (k + 1))
                    val () = fill 0
                  in
                    readFlags (pos + 2, idx + cnt)
                  end
              else
                (Array.update (flagsArr, idx, fl);
                 readFlags (pos + 1, idx + 1))
            end
        val xStart = readFlags (flagsStart, 0)
        val xsArr = Array.array (nPoints, 0)
        val ysArr = Array.array (nPoints, 0)
        fun readCoords (pos, idx, cur, shortBit, posBit, outArr) =
          if idx >= nPoints then pos
          else
            let
              val fl = Word.fromInt (Array.sub (flagsArr, idx))
              val isShort = Word.andb (fl, shortBit) <> 0w0
              val isSameOrPos = Word.andb (fl, posBit) <> 0w0
            in
              if isShort then
                if pos >= endOff then
                  fail (OpenType.TruncatedData, SOME pos, "truncated short coordinate")
                else
                  let
                    val d = B.u8 (glyf, pos)
                    val nxt = if isSameOrPos then cur + d else cur - d
                  in
                    Array.update (outArr, idx, nxt);
                    readCoords (pos + 1, idx + 1, nxt, shortBit, posBit, outArr)
                  end
              else if isSameOrPos then
                (Array.update (outArr, idx, cur);
                 readCoords (pos, idx + 1, cur, shortBit, posBit, outArr))
              else
                if pos + 2 > endOff then
                  fail (OpenType.TruncatedData, SOME pos, "truncated 16-bit coordinate")
                else
                  let
                    val d = B.i16 (glyf, pos)
                    val nxt = cur + d
                  in
                    Array.update (outArr, idx, nxt);
                    readCoords (pos + 2, idx + 1, nxt, shortBit, posBit, outArr)
                  end
            end
        val yStart = readCoords (xStart, 0, 0, 0wx02, 0wx10, xsArr)
        val _ = readCoords (yStart, 0, 0, 0wx04, 0wx20, ysArr)
        val allPts =
          List.tabulate (nPoints, fn i =>
            G.pt (Real.fromInt (Array.sub (xsArr, i)), Real.fromInt (Array.sub (ysArr, i))))
        fun buildContours (ci, prevEnd, acc) =
          if ci >= nContours then List.rev acc
          else
            let
              val e = Vector.sub (endPts, ci)
              val cPts =
                List.tabulate (e - prevEnd + 1, fn k =>
                  let
                    val i = prevEnd + k
                    val on = Word.andb (Word.fromInt (Array.sub (flagsArr, i)), 0wx01) <> 0w0
                  in
                    (G.pt (Real.fromInt (Array.sub (xsArr, i)),
                           Real.fromInt (Array.sub (ysArr, i))), on)
                  end)
              val segs = contourToSegments cPts
            in
              buildContours (ci + 1, e + 1,
                             case segs of [] => acc | _ => segs :: acc)
            end
      in
        (buildContours (0, 0, []), allPts)
      end

  (* ---- Composite glyph decoding (recursive, depth cap <= 32, total component & point caps) ---- *)

  fun decodeGlyphRec (glyf : Word8Vector.vector, locaOffsets : int vector,
                      numGlyphs : int, gid : int, depth : int,
                      compBudget : int ref, ptBudget : int ref) : G.segment list list * G.point list =
    if depth > maxCompositeDepth then
      fail (OpenType.RecursionLimitExceeded, NONE,
            "composite glyph recursion exceeded depth limit of " ^ Int.toString maxCompositeDepth)
    else if gid < 0 orelse gid >= numGlyphs then
      fail (OpenType.CorruptTable, NONE, "glyph ID out of range: " ^ Int.toString gid)
    else
      let
        val startOff = Vector.sub (locaOffsets, gid)
        val endOff = Vector.sub (locaOffsets, gid + 1)
        val glyfLen = Word8Vector.length glyf
      in
        if startOff = endOff then ([], [])
        else if startOff < 0 orelse endOff < startOff orelse endOff > glyfLen then
          fail (OpenType.TruncatedData, SOME startOff, "invalid loca offset range for glyph " ^ Int.toString gid)
        else if endOff - startOff < 10 then
          fail (OpenType.TruncatedData, SOME startOff, "glyph record shorter than 10 bytes")
        else
          let val nContours = B.i16 (glyf, startOff)
          in
            if nContours >= 0 then
              decodeSimple (glyf, startOff, endOff, nContours, ptBudget)
            else
              decodeComposite (glyf, locaOffsets, numGlyphs, startOff + 10, endOff, depth, compBudget, ptBudget)
          end
      end

  and decodeComposite (glyf : Word8Vector.vector, locaOffsets : int vector,
                       numGlyphs : int, startPos : int, endOff : int, depth : int,
                       compBudget : int ref, ptBudget : int ref)
      : G.segment list list * G.point list =
    let
      fun loop (pos, contoursRev, ptsRev) =
        if pos + 4 > endOff then
          fail (OpenType.TruncatedData, SOME pos, "truncated composite glyph component")
        else
          let
            val () =
              if !compBudget >= maxTotalComponents then
                fail (OpenType.RecursionLimitExceeded, SOME pos,
                      "composite glyph component count exceeded safety limit of " ^ Int.toString maxTotalComponents)
              else
                compBudget := !compBudget + 1
            val flW = Word.fromInt (B.u16 (glyf, pos))
            val compGid = B.u16 (glyf, pos + 2)
            val argWords  = Word.andb (flW, 0wx0001) <> 0w0
            val argsXY    = Word.andb (flW, 0wx0002) <> 0w0
            val hasScale  = Word.andb (flW, 0wx0008) <> 0w0
            val moreComps = Word.andb (flW, 0wx0020) <> 0w0
            val hasXYSc   = Word.andb (flW, 0wx0040) <> 0w0
            val has2x2    = Word.andb (flW, 0wx0080) <> 0w0
            val scaledOff = Word.andb (flW, 0wx0800) <> 0w0
            val unscaled  = Word.andb (flW, 0wx1000) <> 0w0
            val (arg1, arg2, pos1) =
              if argWords then
                if pos + 8 > endOff then
                  fail (OpenType.TruncatedData, SOME pos, "truncated composite 16-bit args")
                else if argsXY then
                  (B.i16 (glyf, pos + 4), B.i16 (glyf, pos + 6), pos + 8)
                else
                  (B.u16 (glyf, pos + 4), B.u16 (glyf, pos + 6), pos + 8)
              else
                if pos + 6 > endOff then
                  fail (OpenType.TruncatedData, SOME pos, "truncated composite 8-bit args")
                else if argsXY then
                  (B.i8 (glyf, pos + 4), B.i8 (glyf, pos + 5), pos + 6)
                else
                  (B.u8 (glyf, pos + 4), B.u8 (glyf, pos + 5), pos + 6)
            (* OpenType 2x2 order: xscale, scale01, scale10, yscale.
               x' = x*xscale + y*scale10 + dx, y' = x*scale01 + y*yscale + dy.
               Geom2d matrix {a,b,c,d,e,f}: x' = a*x + c*y + e, y' = b*x + d*y + f. *)
            val (a, b, c, d, pos2) =
              if hasScale then
                if pos1 + 2 > endOff then
                  fail (OpenType.TruncatedData, SOME pos1, "truncated composite scale")
                else
                  let val s = B.f2dot14 (glyf, pos1)
                  in (s, 0.0, 0.0, s, pos1 + 2) end
              else if hasXYSc then
                if pos1 + 4 > endOff then
                  fail (OpenType.TruncatedData, SOME pos1, "truncated composite xy-scale")
                else
                  (B.f2dot14 (glyf, pos1), 0.0, 0.0, B.f2dot14 (glyf, pos1 + 2), pos1 + 4)
              else if has2x2 then
                if pos1 + 8 > endOff then
                  fail (OpenType.TruncatedData, SOME pos1, "truncated composite 2x2")
                else
                  (B.f2dot14 (glyf, pos1),     (* a = xscale *)
                   B.f2dot14 (glyf, pos1 + 2), (* b = scale01 *)
                   B.f2dot14 (glyf, pos1 + 4), (* c = scale10 *)
                   B.f2dot14 (glyf, pos1 + 6), (* d = yscale *)
                   pos1 + 8)
              else
                (1.0, 0.0, 0.0, 1.0, pos1)
            val (compContours, compPts) =
              decodeGlyphRec (glyf, locaOffsets, numGlyphs, compGid, depth + 1, compBudget, ptBudget)
            val (tx, ty) =
              if argsXY then
                let
                  val dx = Real.fromInt arg1
                  val dy = Real.fromInt arg2
                in
                  if scaledOff andalso not unscaled then
                    (a * dx + c * dy, b * dx + d * dy)
                  else (dx, dy)
                end
              else
                let
                  val linM : G.matrix = {a = a, b = b, c = c, d = d, e = 0.0, f = 0.0}
                  val parentVec = Vector.fromList (List.rev ptsRev)
                  val compVec = Vector.fromList compPts
                in
                  if arg1 >= 0 andalso arg1 < Vector.length parentVec
                     andalso arg2 >= 0 andalso arg2 < Vector.length compVec
                  then
                    let
                      val pp = Vector.sub (parentVec, arg1)
                      val cp = G.applyPoint (linM, Vector.sub (compVec, arg2))
                    in
                      (#x pp - #x cp, #y pp - #y cp)
                    end
                  else (0.0, 0.0)
                end
            val mat : G.matrix = {a = a, b = b, c = c, d = d, e = tx, f = ty}
            val xformedContours =
              List.map (fn segs => List.map (fn s => G.transformSegment (mat, s)) segs) compContours
            val xformedPts = List.map (fn p => G.applyPoint (mat, p)) compPts
            val nextContoursRev = List.revAppend (xformedContours, contoursRev)
            val nextPtsRev = List.revAppend (xformedPts, ptsRev)
          in
            if moreComps then loop (pos2, nextContoursRev, nextPtsRev)
            else (List.rev nextContoursRev, List.rev nextPtsRev)
          end
    in
      loop (startPos, [], [])
    end

  fun decodeGlyph (glyf : Word8Vector.vector, locaOffsets : int vector,
                   numGlyphs : int, gid : int) : G.segment list list =
    wrapBin (fn () => #1 (decodeGlyphRec (glyf, locaOffsets, numGlyphs, gid, 0, ref 0, ref 0)))

  (* ---- Composite component inspection, hinting strip, and GID remapping (for subsetter) ---- *)

  fun collectDirectComponents (glyf : Word8Vector.vector, locaOffsets : int vector,
                               numGlyphs : int, gid : int) : int list =
    wrapBin (fn () =>
      if gid < 0 orelse gid >= numGlyphs then []
      else
        let
          val startOff = Vector.sub (locaOffsets, gid)
          val endOff = Vector.sub (locaOffsets, gid + 1)
          val glyfLen = Word8Vector.length glyf
        in
          if startOff = endOff then []
          else if startOff < 0 orelse endOff < startOff orelse endOff > glyfLen then
            fail (OpenType.TruncatedData, SOME startOff, "invalid loca offset range for glyph " ^ Int.toString gid)
          else if endOff - startOff < 10 then []
          else if B.i16 (glyf, startOff) >= 0 then []
          else
            let
              fun loop (pos, acc) =
                if pos + 4 > endOff then List.rev acc
                else
                  let
                    val flW = Word.fromInt (B.u16 (glyf, pos))
                    val compGid = B.u16 (glyf, pos + 2)
                    val argWords  = Word.andb (flW, 0wx0001) <> 0w0
                    val hasScale  = Word.andb (flW, 0wx0008) <> 0w0
                    val moreComps = Word.andb (flW, 0wx0020) <> 0w0
                    val hasXYSc   = Word.andb (flW, 0wx0040) <> 0w0
                    val has2x2    = Word.andb (flW, 0wx0080) <> 0w0
                    val pos1 = pos + 4 + (if argWords then 4 else 2)
                    val pos2 = pos1 + (if hasScale then 2 else if hasXYSc then 4 else if has2x2 then 8 else 0)
                  in
                    if moreComps then loop (pos2, compGid :: acc)
                    else List.rev (compGid :: acc)
                  end
            in
              loop (startOff + 10, [])
            end
        end)

  fun stripHintingAndRemap (glyphBytes : Word8Vector.vector, dropHinting : bool,
                            remapOpt : (int -> int) option) : Word8Vector.vector =
    wrapBin (fn () =>
      let val len = Word8Vector.length glyphBytes
      in
        if len = 0 then glyphBytes
        else if len < 10 then glyphBytes
        else
          let val nContours = B.i16 (glyphBytes, 0)
          in
            if nContours >= 0 then
              if not dropHinting then glyphBytes
              else
                let
                  val instrLenOff = 10 + nContours * 2
                in
                  if instrLenOff + 2 > len then glyphBytes
                  else
                    let
                      val instrLen = B.u16 (glyphBytes, instrLenOff)
                      val restOff = instrLenOff + 2 + instrLen
                    in
                      if instrLen = 0 orelse restOff > len then glyphBytes
                      else
                        let
                          val b = B.newBuf (len - instrLen)
                        in
                          B.putBytes (b, B.slice (glyphBytes, 0, instrLenOff));
                          B.putU16 (b, 0);
                          B.putBytes (b, B.slice (glyphBytes, restOff, len - restOff));
                          B.toVector b
                        end
                    end
                end
            else
              (* Composite glyph: rewrite component headers if dropping hints or remapping GIDs *)
              if not dropHinting andalso not (Option.isSome remapOpt) then glyphBytes
              else
                let
                  val b = B.newBuf len
                  val () = B.putBytes (b, B.slice (glyphBytes, 0, 10))
                  fun loop (pos, hasInstr) =
                    if pos + 4 > len then (pos, hasInstr)
                    else
                      let
                        val flW = Word.fromInt (B.u16 (glyphBytes, pos))
                        val compGid = B.u16 (glyphBytes, pos + 2)
                        val newGid =
                          case remapOpt of
                            NONE => compGid
                          | SOME f => f compGid
                        val outFlW =
                          if dropHinting then Word.andb (flW, Word.notb 0wx0100)
                          else flW
                        val argWords  = Word.andb (flW, 0wx0001) <> 0w0
                        val hasScale  = Word.andb (flW, 0wx0008) <> 0w0
                        val moreComps = Word.andb (flW, 0wx0020) <> 0w0
                        val hasXYSc   = Word.andb (flW, 0wx0040) <> 0w0
                        val has2x2    = Word.andb (flW, 0wx0080) <> 0w0
                        val compInstr = Word.andb (flW, 0wx0100) <> 0w0
                        val extraLen =
                          (if argWords then 4 else 2)
                          + (if hasScale then 2 else if hasXYSc then 4 else if has2x2 then 8 else 0)
                        val endComp = Int.min (len, pos + 4 + extraLen)
                      in
                        B.putU16 (b, Word.toInt outFlW);
                        B.putU16 (b, newGid);
                        B.putBytes (b, B.slice (glyphBytes, pos + 4, endComp - (pos + 4)));
                        if moreComps then loop (endComp, hasInstr orelse compInstr)
                        else (endComp, hasInstr orelse compInstr)
                      end
                  val (tailPos, hasInstr) = loop (10, false)
                  val () =
                    if (not dropHinting) andalso hasInstr andalso tailPos < len then
                      B.putBytes (b, B.slice (glyphBytes, tailPos, len - tailPos))
                    else ()
                in
                  B.toVector b
                end
          end
      end)

  (* ---- TrueType simple glyph compiler (authoring) ---- *)

  (* Adaptively approximate a cubic Bezier as quadratic Beziers within 0.5 font units. *)
  fun cubicToQuads (p0 : G.point, p1 : G.point, p2 : G.point, p3 : G.point, depth : int)
      : (G.point * G.point * G.point) list =
    let
      val c1x = 1.5 * #x p1 - 0.5 * #x p0
      val c1y = 1.5 * #y p1 - 0.5 * #y p0
      val c2x = 1.5 * #x p2 - 0.5 * #x p3
      val c2y = 1.5 * #y p2 - 0.5 * #y p3
      val dx = c1x - c2x
      val dy = c1y - c2y
      (* Max error of midpoint quadratic approximation is |c1 - c2| / 6 *)
      val errSq = (dx * dx + dy * dy) / 36.0
    in
      if depth >= 6 orelse errSq <= 0.25 then
        [(p0, G.pt ((c1x + c2x) * 0.5, (c1y + c2y) * 0.5), p3)]
      else
        let
          val (s1, s2) = G.splitSegment (G.SegCubic (p0, p1, p2, p3), 0.5)
        in
          case (s1, s2) of
            (G.SegCubic (a0, a1, a2, a3), G.SegCubic (b0, b1, b2, b3)) =>
              cubicToQuads (a0, a1, a2, a3, depth + 1)
              @ cubicToQuads (b0, b1, b2, b3, depth + 1)
          | _ => [(p0, G.pt ((c1x + c2x) * 0.5, (c1y + c2y) * 0.5), p3)]
        end
    end

  fun safeRoundCoord (x : real) : int =
    if not (Real.isFinite x) then 0
    else if x < ~32768.0 then ~32768
    else if x > 32767.0 then 32767
    else Real.round x

  fun segToTTPoints (seg : G.segment) : (int * int * bool) list =
    let
      fun rd (p : G.point, on : bool) = (safeRoundCoord (#x p), safeRoundCoord (#y p), on)
    in
      case seg of
        G.SegLine (p0, p1) => [rd (p0, true), rd (p1, true)]
      | G.SegQuad (p0, p1, p2) => [rd (p0, true), rd (p1, false), rd (p2, true)]
      | G.SegCubic (p0, p1, p2, p3) =>
          List.concat (List.map (fn (q0, q1, q2) => [rd (q0, true), rd (q1, false), rd (q2, true)])
                                (cubicToQuads (p0, p1, p2, p3, 0)))
      | G.SegArc arc =>
          List.concat (List.map (fn (c0, c1, c2, c3) =>
            List.concat (List.map (fn (q0, q1, q2) => [rd (q0, true), rd (q1, false), rd (q2, true)])
                                  (cubicToQuads (c0, c1, c2, c3, 0))))
            (G.arcToCubics arc))
    end

  fun contourToTTPoints (segs : G.segment list) : (int * int * bool) list =
    let
      val raw = List.concat (List.map segToTTPoints segs)
      fun dedup [] = []
        | dedup [x] = [x]
        | dedup ((x1, y1, on1) :: (x2, y2, on2) :: rest) =
            if x1 = x2 andalso y1 = y2 andalso on1 andalso on2 then
              dedup ((x1, y1, true) :: rest)
            else
              (x1, y1, on1) :: dedup ((x2, y2, on2) :: rest)
      val cleaned = dedup raw
      (* Remove redundant closing point if identical to first on-curve point *)
      val trimmed =
        case cleaned of
          [] => []
        | [_] => cleaned
        | (x0, y0, on0) :: _ =>
            (case List.rev cleaned of
               (xl, yl, onl) :: revInit =>
                 if x0 = xl andalso y0 = yl andalso on0 andalso onl then
                   List.rev revInit
                 else cleaned
             | [] => [])
    in
      trimmed
    end

  type encoded_glyph = {
    bytes : Word8Vector.vector,
    numPoints : int,
    numContours : int,
    bbox : (int * int * int * int) option
  }

  fun encodeSimpleGlyph (contours : G.segment list list) : encoded_glyph =
    let
      val ttContours =
        List.filter (fn pts => List.length pts >= 2) (List.map contourToTTPoints contours)
    in
      case ttContours of
        [] => {bytes = Word8Vector.fromList [], numPoints = 0, numContours = 0, bbox = NONE}
      | _ =>
          let
            val nContours = List.length ttContours
            val allPts = List.concat ttContours
            val nPoints = List.length allPts
            val (x0, y0, _) = List.hd allPts
            val (xMin, yMin, xMax, yMax) =
              List.foldl (fn ((x, y, _), (x0, y0, x1, y1)) =>
                (Int.min (x, x0), Int.min (y, y0), Int.max (x, x1), Int.max (y, y1)))
                (x0, y0, x0, y0) allPts
            fun buildEnds ([], _, acc) = List.rev acc
              | buildEnds (c :: rest, cur, acc) =
                  let val e = cur + List.length c - 1
                  in buildEnds (rest, e + 1, e :: acc) end
            val endPts = buildEnds (ttContours, 0, [])

            val flagBuf = B.newBuf nPoints
            val xBuf = B.newBuf (nPoints * 2)
            val yBuf = B.newBuf (nPoints * 2)
            fun emitPts ([], _, _) = ()
              | emitPts ((x, y, on) :: rest, prevX, prevY) =
                  let
                    val dx = x - prevX
                    val dy = y - prevY
                    val f0 = if on then 0wx01 : Word.word else 0w0
                    val f1 =
                      if dx = 0 then Word.orb (f0, 0wx10)
                      else if dx >= ~255 andalso dx <= 255 then
                        (B.putU8 (xBuf, Int.abs dx);
                         Word.orb (f0, if dx > 0 then 0wx12 else 0wx02))
                      else
                        (B.putI16 (xBuf, dx); f0)
                    val f2 =
                      if dy = 0 then Word.orb (f1, 0wx20)
                      else if dy >= ~255 andalso dy <= 255 then
                        (B.putU8 (yBuf, Int.abs dy);
                         Word.orb (f1, if dy > 0 then 0wx24 else 0wx04))
                      else
                        (B.putI16 (yBuf, dy); f1)
                  in
                    B.putU8 (flagBuf, Word.toInt f2);
                    emitPts (rest, x, y)
                  end
            val () = emitPts (allPts, 0, 0)
            val b = B.newBuf (12 + nContours * 2 + B.bufLen flagBuf + B.bufLen xBuf + B.bufLen yBuf + 4)
            val () = (
              B.putI16 (b, nContours);
              B.putI16 (b, xMin);
              B.putI16 (b, yMin);
              B.putI16 (b, xMax);
              B.putI16 (b, yMax);
              List.app (fn e => B.putU16 (b, e)) endPts;
              B.putU16 (b, 0); (* instructionLength = 0 *)
              B.putBytes (b, B.toVector flagBuf);
              B.putBytes (b, B.toVector xBuf);
              B.putBytes (b, B.toVector yBuf);
              B.pad4 b
            )
          in
            {
              bytes = B.toVector b,
              numPoints = nPoints,
              numContours = nContours,
              bbox = SOME (xMin, yMin, xMax, yMax)
            }
          end
    end

  fun buildGlyfAndLoca (glyphRecords : Word8Vector.vector list)
      : {glyf : Word8Vector.vector, loca : Word8Vector.vector, indexToLocFormat : int} =
    let
      val glyfBuf = B.newBuf 256
      fun appendGlyphs ([], offsAcc) = List.rev (B.bufLen glyfBuf :: offsAcc)
        | appendGlyphs (g :: rest, offsAcc) =
            let
              val startOff = B.bufLen glyfBuf
              val () =
                if Word8Vector.length g > 0 then (B.putBytes (glyfBuf, g); B.pad4 glyfBuf)
                else ()
            in
              appendGlyphs (rest, startOff :: offsAcc)
            end
      val offsets = appendGlyphs (glyphRecords, [])
      val totalLen = B.bufLen glyfBuf
      val useShort = totalLen < 131072 andalso List.all (fn o' => o' mod 2 = 0) offsets
      val locaBuf = B.newBuf (List.length offsets * (if useShort then 2 else 4))
      val () =
        if useShort then
          List.app (fn o' => B.putU16 (locaBuf, o' div 2)) offsets
        else
          List.app (fn o' => B.putU32 (locaBuf, o')) offsets
    in
      {
        glyf = B.toVector glyfBuf,
        loca = B.toVector locaBuf,
        indexToLocFormat = if useShort then 0 else 1
      }
    end
end

(* Standalone example: geometric TrueType (.ttf) and OpenType CFF (.otf)
   authoring from Geom2d contours with BMP + Latin-1 + astral Unicode cmap
   (Format 4 + Format 12), TTC collection packaging, checksum/metric/name
   inspection, tight Geom2d.bbox outline extraction, replaceGlyph editing,
   and compact vs. retainGids subsetting with byte-savings reporting. *)
structure OpenTypeInspectorSubsetExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("font_inspector_subset failed: " ^ msg)

  fun fmt1 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 1)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 1)) x

  fun approx (eps : real, a : real, b : real) : bool =
    Real.abs (a - b) <= eps

  fun bboxMatches (eps : real, bb : Geom2d.bbox,
                   x0 : real, y0 : real, x1 : real, y1 : real) : bool =
    case bb of
      Geom2d.EmptyBox => false
    | Geom2d.Box b =>
        approx (eps, #minX b, x0) andalso approx (eps, #minY b, y0)
        andalso approx (eps, #maxX b, x1) andalso approx (eps, #maxY b, y1)

  fun bboxEqual (eps : real, a : Geom2d.bbox, b : Geom2d.bbox) : bool =
    case (a, b) of
      (Geom2d.EmptyBox, Geom2d.EmptyBox) => true
    | (Geom2d.Box ba, Geom2d.Box bb) =>
        approx (eps, #minX ba, #minX bb) andalso approx (eps, #minY ba, #minY bb)
        andalso approx (eps, #maxX ba, #maxX bb) andalso approx (eps, #maxY ba, #maxY bb)
    | _ => false

  fun fmtBBox (bb : Geom2d.bbox) : string =
    case bb of
      Geom2d.EmptyBox => "empty"
    | Geom2d.Box b =>
        "[" ^ fmt1 (#minX b) ^ "," ^ fmt1 (#minY b) ^ ".." ^
        fmt1 (#maxX b) ^ "," ^ fmt1 (#maxY b) ^ "]"

  fun flavorName (f : OpenType.flavor) : string =
    case f of
      OpenType.TrueType => "TrueType"
    | OpenType.Cff => "CFF"
    | OpenType.Cff2 => "CFF2"

  fun rectCw (x0 : real, y0 : real, x1 : real, y1 : real) : Geom2d.segment list =
    [Geom2d.SegLine (Geom2d.pt (x0, y0), Geom2d.pt (x0, y1)),
     Geom2d.SegLine (Geom2d.pt (x0, y1), Geom2d.pt (x1, y1)),
     Geom2d.SegLine (Geom2d.pt (x1, y1), Geom2d.pt (x1, y0)),
     Geom2d.SegLine (Geom2d.pt (x1, y0), Geom2d.pt (x0, y0))]

  fun rectCcw (x0 : real, y0 : real, x1 : real, y1 : real) : Geom2d.segment list =
    [Geom2d.SegLine (Geom2d.pt (x0, y0), Geom2d.pt (x1, y0)),
     Geom2d.SegLine (Geom2d.pt (x1, y0), Geom2d.pt (x1, y1)),
     Geom2d.SegLine (Geom2d.pt (x1, y1), Geom2d.pt (x0, y1)),
     Geom2d.SegLine (Geom2d.pt (x0, y1), Geom2d.pt (x0, y0))]

  (* Arch contour with exact quadratic peak at y = 700.0 over [80, 520] x [0, 700]. *)
  fun quadArchContour () : Geom2d.segment list =
    [Geom2d.SegLine (Geom2d.pt (80.0, 0.0), Geom2d.pt (80.0, 500.0)),
     Geom2d.SegQuad (Geom2d.pt (80.0, 500.0), Geom2d.pt (300.0, 900.0), Geom2d.pt (520.0, 500.0)),
     Geom2d.SegLine (Geom2d.pt (520.0, 500.0), Geom2d.pt (520.0, 0.0)),
     Geom2d.SegLine (Geom2d.pt (520.0, 0.0), Geom2d.pt (80.0, 0.0))]

  (* Closed cubic oval contour over [60, 540] x [0, 700]. *)
  fun cubicOvalContour (x0 : real, y0 : real, x1 : real, y1 : real) : Geom2d.segment list =
    let
      val cx = 0.5 * (x0 + x1)
      val cy = 0.5 * (y0 + y1)
      val rx = 0.5 * (x1 - x0)
      val ry = 0.5 * (y1 - y0)
      val k = 0.5522847498
      val kx = rx * k
      val ky = ry * k
    in
      [Geom2d.SegCubic (Geom2d.pt (cx, y1), Geom2d.pt (cx + kx, y1),
                        Geom2d.pt (x1, cy + ky), Geom2d.pt (x1, cy)),
       Geom2d.SegCubic (Geom2d.pt (x1, cy), Geom2d.pt (x1, cy - ky),
                        Geom2d.pt (cx + kx, y0), Geom2d.pt (cx, y0)),
       Geom2d.SegCubic (Geom2d.pt (cx, y0), Geom2d.pt (cx - kx, y0),
                        Geom2d.pt (x0, cy - ky), Geom2d.pt (x0, cy)),
       Geom2d.SegCubic (Geom2d.pt (x0, cy), Geom2d.pt (x0, cy + ky),
                        Geom2d.pt (cx - kx, y1), Geom2d.pt (cx, y1))]
    end

  (* Closed elliptical-arc D-shape contour over [80, 520] x [0, 700]. *)
  fun arcBadgeContour () : Geom2d.segment list =
    [Geom2d.SegLine (Geom2d.pt (80.0, 0.0), Geom2d.pt (80.0, 700.0)),
     Geom2d.SegLine (Geom2d.pt (80.0, 700.0), Geom2d.pt (260.0, 700.0)),
     Geom2d.SegArc {
       from = Geom2d.pt (260.0, 700.0),
       rx = 260.0,
       ry = 350.0,
       xAxisRotationDeg = 0.0,
       largeArc = false,
       sweep = false,
       to = Geom2d.pt (260.0, 0.0)
     },
     Geom2d.SegLine (Geom2d.pt (260.0, 0.0), Geom2d.pt (80.0, 0.0))]

  fun buildGlyphSpecs () : OpenTypeOutline.glyph_spec list =
    let
      val notdef : OpenTypeOutline.glyph_spec = {
        name = ".notdef",
        codepoints = [],
        advanceWidth = 500,
        lsb = 50,
        contours = [rectCw (50.0, 0.0, 450.0, 700.0), rectCcw (110.0, 60.0, 390.0, 640.0)]
      }
      val space : OpenTypeOutline.glyph_spec = {
        name = "space",
        codepoints = [0x20],
        advanceWidth = 300,
        lsb = 0,
        contours = []
      }
      val glyphA : OpenTypeOutline.glyph_spec = {
        name = "A",
        codepoints = [0x41],
        advanceWidth = 600,
        lsb = 80,
        contours = [quadArchContour (), rectCcw (200.0, 220.0, 400.0, 420.0)]
      }
      val glyphB : OpenTypeOutline.glyph_spec = {
        name = "B",
        codepoints = [0x42],
        advanceWidth = 580,
        lsb = 80,
        contours = [rectCw (80.0, 0.0, 480.0, 700.0),
                    rectCcw (170.0, 380.0, 390.0, 610.0),
                    rectCcw (170.0, 90.0, 390.0, 310.0)]
      }
      val glyphC : OpenTypeOutline.glyph_spec = {
        name = "C",
        codepoints = [0x43],
        advanceWidth = 600,
        lsb = 80,
        contours = [arcBadgeContour ()]
      }
      val glyphD : OpenTypeOutline.glyph_spec = {
        name = "D",
        codepoints = [0x44],
        advanceWidth = 620,
        lsb = 80,
        contours = [arcBadgeContour (), rectCcw (160.0, 110.0, 340.0, 590.0)]
      }
      val glyphE : OpenTypeOutline.glyph_spec = {
        name = "E",
        codepoints = [0x45],
        advanceWidth = 560,
        lsb = 80,
        contours = [rectCw (80.0, 0.0, 180.0, 700.0),
                    rectCw (180.0, 600.0, 480.0, 700.0),
                    rectCw (180.0, 300.0, 430.0, 400.0),
                    rectCw (180.0, 0.0, 480.0, 100.0)]
      }
      val glyphH : OpenTypeOutline.glyph_spec = {
        name = "H",
        codepoints = [0x48],
        advanceWidth = 640,
        lsb = 80,
        contours = [rectCw (80.0, 0.0, 180.0, 700.0),
                    rectCw (460.0, 0.0, 560.0, 700.0),
                    rectCw (180.0, 300.0, 460.0, 400.0)]
      }
      val glyphO : OpenTypeOutline.glyph_spec = {
        name = "O",
        codepoints = [0x4F],
        advanceWidth = 600,
        lsb = 60,
        contours = [cubicOvalContour (60.0, 0.0, 540.0, 700.0),
                    rectCcw (180.0, 140.0, 420.0, 560.0)]
      }
      val glyphI : OpenTypeOutline.glyph_spec = {
        name = "i",
        codepoints = [0x69],
        advanceWidth = 320,
        lsb = 110,
        contours = [rectCw (110.0, 0.0, 210.0, 480.0),
                    rectCw (110.0, 560.0, 210.0, 660.0)]
      }
      val glyphEacute : OpenTypeOutline.glyph_spec = {
        name = "eacute",
        codepoints = [0x00E9],
        advanceWidth = 540,
        lsb = 70,
        contours = [rectCw (70.0, 0.0, 470.0, 480.0),
                    rectCcw (160.0, 90.0, 380.0, 220.0),
                    rectCcw (160.0, 300.0, 380.0, 390.0),
                    [Geom2d.SegLine (Geom2d.pt (210.0, 560.0), Geom2d.pt (350.0, 720.0)),
                     Geom2d.SegLine (Geom2d.pt (350.0, 720.0), Geom2d.pt (410.0, 670.0)),
                     Geom2d.SegLine (Geom2d.pt (410.0, 670.0), Geom2d.pt (270.0, 510.0)),
                     Geom2d.SegLine (Geom2d.pt (270.0, 510.0), Geom2d.pt (210.0, 560.0))]]
      }
      val glyphGrin : OpenTypeOutline.glyph_spec = {
        name = "u1F600",
        codepoints = [0x1F600],
        advanceWidth = 700,
        lsb = 50,
        contours = [cubicOvalContour (50.0, 0.0, 650.0, 600.0),
                    rectCcw (200.0, 360.0, 260.0, 440.0),
                    rectCcw (440.0, 360.0, 500.0, 440.0),
                    rectCcw (210.0, 140.0, 490.0, 220.0)]
      }
    in
      [notdef, space, glyphA, glyphB, glyphC, glyphD, glyphE, glyphH, glyphO, glyphI,
       glyphEacute, glyphGrin]
    end

  fun requireGid (font : OpenType.font, cp : int, label : string) : int =
    case OpenType.glyphId (font, cp) of
      SOME gid => gid
    | NONE => raise Fail ("missing cmap entry for " ^ label)

  fun pctSaved (fullBytes : int, subBytes : int) : real =
    100.0 * Real.fromInt (fullBytes - subBytes) / Real.fromInt fullBytes

  fun main () =
    let
      val glyphs = buildGlyphSpecs ()
      val ttfSpec : OpenTypeOutline.font_spec = {
        familyName = "RuneGeom",
        styleName = "Regular",
        postScriptName = "RuneGeom-Regular",
        unitsPerEm = 1000,
        ascender = 800,
        descender = ~200,
        lineGap = 100,
        glyphs = glyphs
      }
      val cffSpec : OpenTypeOutline.font_spec = {
        familyName = "RuneGeom",
        styleName = "Display",
        postScriptName = "RuneGeom-Display",
        unitsPerEm = 1000,
        ascender = 800,
        descender = ~200,
        lineGap = 100,
        glyphs = glyphs
      }

      (* 1. Author TrueType (.ttf) and OpenType CFF (.otf) faces in memory. *)
      val ttfFont = OpenTypeOutline.createTrueType ttfSpec
      val cffFont = OpenTypeOutline.createCff cffSpec

      val ttfBytes = OpenType.toBytes ttfFont
      val cffBytes = OpenType.toBytes cffFont
      val ttfSumOk = OpenType.verifyChecksums ttfBytes
      val cffSumOk = OpenType.verifyChecksums cffBytes
      val () = need (ttfSumOk, "TrueType sfnt checksum verification failed")
      val () = need (cffSumOk, "OpenType CFF sfnt checksum verification failed")

      val () = need (OpenType.flavor ttfFont = OpenType.TrueType, "expected TrueType flavor")
      val () = need (OpenType.flavor cffFont = OpenType.Cff, "expected Cff flavor")
      val () = need (OpenType.glyphCount ttfFont = 12 andalso OpenType.glyphCount cffFont = 12,
                     "expected 12 authored glyphs per face")

      (* 2. Package both faces into a .ttc collection and re-parse. *)
      val ttcBytes = OpenType.toCollectionBytes (Vector.fromList [ttfFont, cffFont])
      val ttcFaces = OpenType.parseCollection ttcBytes
      val () = need (Vector.length ttcFaces = 2, "TTC collection must contain 2 faces")
      val ttcFace0 = Vector.sub (ttcFaces, 0)
      val ttcFace1 = Vector.sub (ttcFaces, 1)
      val () = need (OpenType.flavor ttcFace0 = OpenType.TrueType
                     andalso OpenType.flavor ttcFace1 = OpenType.Cff,
                     "TTC face flavors mismatch")
      val () = need (OpenType.familyName ttcFace0 = SOME "RuneGeom"
                     andalso OpenType.styleName ttcFace0 = SOME "Regular"
                     andalso OpenType.postScriptName ttcFace0 = SOME "RuneGeom-Regular"
                     andalso OpenType.styleName ttcFace1 = SOME "Display"
                     andalso OpenType.postScriptName ttcFace1 = SOME "RuneGeom-Display",
                     "TTC face name table mismatch")

      (* 3. Inspect metrics, permissions, table tags, and BMP + astral cmap. *)
      val ttfMetrics = OpenType.metrics ttcFace0
      val cffMetrics = OpenType.metrics ttcFace1
      val () = need (#unitsPerEm ttfMetrics = 1000 andalso #ascender ttfMetrics = 800
                     andalso #descender ttfMetrics = ~200 andalso #numGlyphs ttfMetrics = 12,
                     "TrueType font metrics mismatch")
      val () = need (#unitsPerEm cffMetrics = 1000 andalso #numGlyphs cffMetrics = 12,
                     "CFF font metrics mismatch")
      val perms = OpenType.embeddingPermissions ttcFace0
      val () = need (#embeddable perms andalso #subsettable perms,
                     "expected installable/subsettable OS/2 permissions")
      val () = need (not (List.null (OpenType.names ttcFace0)), "empty name records")
      val () = need (List.exists (fn t => t = "glyf") (OpenType.tableTags ttcFace0)
                     andalso List.exists (fn t => t = "CFF ") (OpenType.tableTags ttcFace1),
                     "expected glyf in TrueType and CFF in OpenType CFF")

      val cmapList = OpenType.cmapEntries ttcFace0
      val () = need (List.length cmapList = 11, "expected 11 mapped cmap entries (BMP + astral)")
      val gidA = requireGid (ttcFace0, 0x41, "A")
      val gidB = requireGid (ttcFace0, 0x42, "B")
      val gidH = requireGid (ttcFace0, 0x48, "H")
      val gidEacute = requireGid (ttcFace0, 0x00E9, "U+00E9")
      val gidGrin = requireGid (ttcFace0, 0x1F600, "U+1F600")
      val () = need (OpenType.glyphId (ttcFace1, 0x1F600) = SOME gidGrin,
                     "CFF astral U+1F600 cmap mapping mismatch")

      (* 4. Extract outlines and verify tight Geom2d.bbox bounds on both faces. *)
      val outATtf = OpenTypeOutline.glyphOutline (ttcFace0, gidA)
      val outACff = OpenTypeOutline.glyphOutline (ttcFace1, gidA)
      val () = need (bboxMatches (0.5, #bbox outATtf, 80.0, 0.0, 520.0, 700.0),
                     "TrueType 'A' tight bbox mismatch")
      val () = need (bboxMatches (0.5, #bbox outACff, 80.0, 0.0, 520.0, 700.0),
                     "CFF 'A' tight bbox mismatch")

      val outGrinTtf = OpenTypeOutline.glyphOutline (ttcFace0, gidGrin)
      val outGrinCff = OpenTypeOutline.glyphOutline (ttcFace1, gidGrin)
      val () = need (bboxMatches (2.0, #bbox outGrinTtf, 50.0, 0.0, 650.0, 600.0),
                     "TrueType U+1F600 tight bbox mismatch")
      val () = need (bboxMatches (0.5, #bbox outGrinCff, 50.0, 0.0, 650.0, 600.0),
                     "CFF U+1F600 tight bbox mismatch")

      val outEacuteTtf = OpenTypeOutline.glyphOutline (ttcFace0, gidEacute)
      val () = need (bboxMatches (0.5, #bbox outEacuteTtf, 70.0, 0.0, 470.0, 720.0),
                     "TrueType U+00E9 tight bbox mismatch")

      (* 5. Modify glyph 'B' via replaceGlyph on both faces and verify updates. *)
      val newBContours = [rectCw (60.0, 0.0, 600.0, 720.0), rectCcw (160.0, 120.0, 500.0, 600.0)]
      val ttfEdited = OpenTypeOutline.replaceGlyph (ttcFace0, gidB, {
        advanceWidth = 660, lsb = 60, contours = newBContours
      })
      val cffEdited = OpenTypeOutline.replaceGlyph (ttcFace1, gidB, {
        advanceWidth = 660, lsb = 60, contours = newBContours
      })
      val ttfEditedBytes = OpenType.toBytes ttfEdited
      val cffEditedBytes = OpenType.toBytes cffEdited
      val () = need (OpenType.verifyChecksums ttfEditedBytes
                     andalso OpenType.verifyChecksums cffEditedBytes,
                     "replaceGlyph broke sfnt checksums")
      val outBTtf = OpenTypeOutline.glyphOutline (ttfEdited, gidB)
      val outBCff = OpenTypeOutline.glyphOutline (cffEdited, gidB)
      val () = need (#advanceWidth outBTtf = 660 andalso #lsb outBTtf = 60
                     andalso bboxMatches (0.5, #bbox outBTtf, 60.0, 0.0, 600.0, 720.0),
                     "TrueType replaceGlyph 'B' outline/metric mismatch")
      val () = need (#advanceWidth outBCff = 660 andalso #lsb outBCff = 60
                     andalso bboxMatches (0.5, #bbox outBCff, 60.0, 0.0, 600.0, 720.0),
                     "CFF replaceGlyph 'B' outline/metric mismatch")

      (* 6. Subset both faces to {H, i, U+00E9, U+1F600} under retainGids = false and true. *)
      val targetCps = [0x48, 0x69, 0x00E9, 0x1F600]
      val ttfSubCompact = OpenTypeSubset.subsetByCodepoints
        {retainGids = false, dropHinting = true} (ttfEdited, targetCps)
      val ttfSubRetain = OpenTypeSubset.subsetByCodepoints
        {retainGids = true, dropHinting = true} (ttfEdited, targetCps)
      val cffSubCompact = OpenTypeSubset.subsetByCodepoints
        {retainGids = false, dropHinting = true} (cffEdited, targetCps)
      val cffSubRetain = OpenTypeSubset.subsetByCodepoints
        {retainGids = true, dropHinting = true} (cffEdited, targetCps)

      fun verifySubset (label : string, origFont : OpenType.font,
                        res : OpenTypeSubset.subset_result, retain : bool) =
        let
          val subFont = #font res
          val () = need (OpenType.verifyChecksums (#bytes res),
                         label ^ ": subset checksum invalid")
          val () = need (OpenType.flavor subFont = OpenType.flavor origFont,
                         label ^ ": subset flavor changed")
          val () =
            if retain then
              need (OpenType.glyphCount subFont = 12, label ^ ": retainGids glyphCount <> 12")
            else
              need (OpenType.glyphCount subFont = 5, label ^ ": compact glyphCount <> 5")
          val () = need (OpenType.glyphId (subFont, 0x41) = NONE
                         andalso OpenType.glyphId (subFont, 0x42) = NONE
                         andalso OpenType.glyphId (subFont, 0x43) = NONE,
                         label ^ ": dropped ASCII codepoints still mapped")
          fun checkCp cp =
            let
              val origGid = requireGid (origFont, cp, label ^ " orig cp")
              val newGid = requireGid (subFont, cp, label ^ " sub cp")
              val () = if retain then need (newGid = origGid, label ^ ": GID not retained") else ()
              val origOut = OpenTypeOutline.glyphOutline (origFont, origGid)
              val newOut = OpenTypeOutline.glyphOutline (subFont, newGid)
              val origHm = OpenType.horizontalMetric (origFont, origGid)
              val newHm = OpenType.horizontalMetric (subFont, newGid)
            in
              need (#advanceWidth origHm = #advanceWidth newHm
                    andalso #lsb origHm = #lsb newHm,
                    label ^ ": horizontal metric drifted");
              need (bboxEqual (0.5, #bbox origOut, #bbox newOut),
                    label ^ ": subset outline bbox drifted")
            end
        in
          List.app checkCp targetCps
        end

      val () = verifySubset ("ttf-compact", ttfEdited, ttfSubCompact, false)
      val () = verifySubset ("ttf-retain", ttfEdited, ttfSubRetain, true)
      val () = verifySubset ("cff-compact", cffEdited, cffSubCompact, false)
      val () = verifySubset ("cff-retain", cffEdited, cffSubRetain, true)

      val ttfFullLen = Word8Vector.length ttfEditedBytes
      val ttfCompactLen = Word8Vector.length (#bytes ttfSubCompact)
      val ttfRetainLen = Word8Vector.length (#bytes ttfSubRetain)
      val cffFullLen = Word8Vector.length cffEditedBytes
      val cffCompactLen = Word8Vector.length (#bytes cffSubCompact)
      val cffRetainLen = Word8Vector.length (#bytes cffSubRetain)

      val () = need (ttfCompactLen < ttfFullLen andalso cffCompactLen < cffFullLen,
                     "compact subsets did not reduce font byte size")
      val outHTtf = OpenTypeOutline.glyphOutline (ttfEdited, gidH)
    in
      print "OpenType Font Inspector & Subset Example\n";
      print ("  authored-ttf: flavor=" ^ flavorName (OpenType.flavor ttfFont) ^
             " glyphs=" ^ Int.toString (OpenType.glyphCount ttfFont) ^
             " bytes=" ^ Int.toString (Word8Vector.length ttfBytes) ^
             " checksums=" ^ Bool.toString ttfSumOk ^ "\n");
      print ("  authored-cff: flavor=" ^ flavorName (OpenType.flavor cffFont) ^
             " glyphs=" ^ Int.toString (OpenType.glyphCount cffFont) ^
             " bytes=" ^ Int.toString (Word8Vector.length cffBytes) ^
             " checksums=" ^ Bool.toString cffSumOk ^ "\n");
      print ("  collection-ttc: faces=" ^ Int.toString (Vector.length ttcFaces) ^
             " bytes=" ^ Int.toString (Word8Vector.length ttcBytes) ^
             " cmapEntries=" ^ Int.toString (List.length cmapList) ^
             " astralGid(U+1F600)=" ^ Int.toString gidGrin ^ "\n");
      print ("  outlines: A=" ^ fmtBBox (#bbox outATtf) ^
             " H=" ^ fmtBBox (#bbox outHTtf) ^
             " U+00E9=" ^ fmtBBox (#bbox outEacuteTtf) ^
             " U+1F600=" ^ fmtBBox (#bbox outGrinCff) ^ "\n");
      print ("  replace-glyph(B): adv=660 lsb=60 bbox=" ^ fmtBBox (#bbox outBTtf) ^
             " checksums=true\n");
      print ("  subset-ttf: full=" ^ Int.toString ttfFullLen ^
             " compact=" ^ Int.toString ttfCompactLen ^
             " (saved " ^ fmt1 (pctSaved (ttfFullLen, ttfCompactLen)) ^ "%)" ^
             " retainGids=" ^ Int.toString ttfRetainLen ^ "\n");
      print ("  subset-cff: full=" ^ Int.toString cffFullLen ^
             " compact=" ^ Int.toString cffCompactLen ^
             " (saved " ^ fmt1 (pctSaved (cffFullLen, cffCompactLen)) ^ "%)" ^
             " retainGids=" ^ Int.toString cffRetainLen ^ "\n")
    end
end

val () = OpenTypeInspectorSubsetExample.main ()

(* Demand-loaded one-way vector Draw.scene -> PDF 2.0 exporter inside lib/pdf
   with subsetted OpenType Unicode font embedding and vector shading
   (docs/plans/lib/plot.md, M11). *)

(* Implements: PDF_DRAW *)
structure PdfDraw :> PDF_DRAW =
struct
  structure G = Geom2d
  structure P = DrawPath

  type options = {
    version : Pdf.version,
    title : string option,
    author : string option,
    embedOutlineFallback : bool
  }

  val defaultOptions : options = {
    version = Pdf.Pdf2_0,
    title = NONE,
    author = NONE,
    embedOutlineFallback = false
  }

  val maxSceneDepth : int = 256

  (* ---- Small numeric and geometry helpers ---- *)

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  val isFinitePt = G.isFinitePoint
  val isFiniteSeg = G.isFiniteSegment
  val isFiniteMat = G.isFiniteMatrix
  val isIdentityMat = G.isIdentityMatrix

  fun matrixToObj ({a, b, c, d, e, f} : G.matrix) : PdfCos.obj =
    PdfCos.Array (Vector.fromList [
      PdfCos.Real a, PdfCos.Real b, PdfCos.Real c,
      PdfCos.Real d, PdfCos.Real e, PdfCos.Real f
    ])

  fun boxToArray (llx : real, lly : real, urx : real, ury : real) : PdfCos.obj =
    PdfCos.Array (Vector.fromList [
      PdfCos.Real llx, PdfCos.Real lly, PdfCos.Real urx, PdfCos.Real ury
    ])

  fun realArray (xs : real list) : PdfCos.obj =
    PdfCos.Array (Vector.fromList (List.map PdfCos.Real xs))

  fun intArray (xs : int list) : PdfCos.obj =
    PdfCos.Array (Vector.fromList (List.map PdfCos.Int xs))

  fun colorRgb (c : Color.t) : real * real * real * real =
    let val s = Color.toSrgb c
    in (clamp01 (#r s), clamp01 (#g s), clamp01 (#b s), clamp01 (#a s)) end

  val contoursBBox = G.contoursBounds

  fun contoursToPdfOps (closeClosed : bool, contours : G.segment list list) : PdfContent.op_code list =
    let
      val segStart = G.segmentStart
      val segEnd = G.segmentEnd

      fun isFiniteOp (opv : PdfContent.op_code) : bool =
        case opv of
          PdfContent.MoveTo (x, y) => Real.isFinite x andalso Real.isFinite y
        | PdfContent.LineTo (x, y) => Real.isFinite x andalso Real.isFinite y
        | PdfContent.CurveTo (x1, y1, x2, y2, x3, y3) =>
            Real.isFinite x1 andalso Real.isFinite y1
            andalso Real.isFinite x2 andalso Real.isFinite y2
            andalso Real.isFinite x3 andalso Real.isFinite y3
        | _ => true

      fun oneContour (segs : G.segment list) : PdfContent.op_code list =
        let
          val valid = List.filter isFiniteSeg segs
        in
          case valid of
            [] => []
          | first :: _ =>
              let
                val baseOps = PdfContent.fromGeom2dSegments valid
              in
                if not (List.all isFiniteOp baseOps) then []
                else
                  let
                    val startPt = segStart first
                    val endPt = segEnd (List.last valid)
                  in
                    if closeClosed andalso G.dist (startPt, endPt) <= 1.0e~6 then
                      baseOps @ [PdfContent.ClosePath]
                    else baseOps
                  end
              end
        end
    in
      List.concat (List.map oneContour contours)
    end

  val sortGradientStops = Draw.sortGradientStops

  (* Ensure sorted stops cover [0.0, 1.0] and snap near-boundary offsets *)
  fun normalizeStops (pairs : (real * Color.t) list) : (real * Color.t) list =
    let
      val eps = 1.0e~5
      val snapped =
        List.map (fn (o', c) =>
          if o' <= eps then (0.0, c)
          else if o' >= 1.0 - eps then (1.0, c)
          else (o', c)) pairs
    in
      case snapped of
        [] => []
      | (o0, c0) :: _ =>
          let
            val withStart = if o0 > eps then (0.0, c0) :: snapped else snapped
            val (oLast, cLast) = List.last withStart
            val withEnd = if oLast < 1.0 - eps then withStart @ [(1.0, cLast)] else withStart
          in
            withEnd
          end
    end

  fun blendModePdfName (bm : Draw.blend_mode) : string =
    case bm of
      Draw.SrcOver => "Normal"
    | Draw.Multiply => "Multiply"
    | Draw.Screen => "Screen"
    | Draw.Overlay => "Overlay"
    | Draw.Darken => "Darken"
    | Draw.Lighten => "Lighten"

  (* ---- OpenType Font Subsetting & /Type0 /Identity-H Embedding ---- *)

  fun sanitizePsName (raw : string) : string =
    let
      val chars =
        List.filter (fn c =>
          let val o' = Char.ord c
          in o' >= 0x21 andalso o' <= 0x7E
             andalso c <> #"/" andalso c <> #"%" andalso c <> #"(" andalso c <> #")"
             andalso c <> #"<" andalso c <> #">" andalso c <> #"[" andalso c <> #"]"
             andalso c <> #"{" andalso c <> #"}" andalso c <> #"#"
          end) (String.explode raw)
      val s = String.implode chars
    in
      if String.size s = 0 then "RuneFont"
      else if String.size s > 120 then String.substring (s, 0, 120)
      else s
    end

  fun fontFingerprint (font : OpenType.font) : string =
    let
      val m = OpenType.metrics font
      val ps = getOpt (OpenType.postScriptName font, "")
      val fam = getOpt (OpenType.familyName font, "")
      val sty = getOpt (OpenType.styleName font, "")
      val headBytes = getOpt (OpenType.rawTable (font, "head"), Word8Vector.fromList [])
      val maxpBytes = getOpt (OpenType.rawTable (font, "maxp"), Word8Vector.fromList [])
      val nameBytes = getOpt (OpenType.rawTable (font, "name"), Word8Vector.fromList [])
      val keyData =
        ps ^ "|" ^ fam ^ "|" ^ sty ^ "|"
        ^ Int.toString (#unitsPerEm m) ^ "|"
        ^ Int.toString (#numGlyphs m) ^ "|"
        ^ Byte.bytesToString headBytes ^ "|"
        ^ Byte.bytesToString maxpBytes ^ "|"
        ^ Byte.bytesToString nameBytes
    in
      Byte.bytesToString (Sha256.digestString keyData)
    end

  fun canEmbedFont (font : OpenType.font) : bool =
    let
      val flv = OpenType.flavor font
      val perms = OpenType.embeddingPermissions font
    in
      flv <> OpenType.Cff2 andalso #embeddable perms andalso not (#bitmapOnly perms)
    end

  fun scale1000 (upem : int, v : int) : int =
    let
      val scaled = Real.fromInt v * 1000.0 / Real.fromInt (Int.max (1, upem))
    in
      if not (Real.isFinite scaled) then 0
      else if scaled >= 1000000.0 then 1000000
      else if scaled <= ~1000000.0 then ~1000000
      else Real.round scaled
    end

  fun subsetTag (psName : string, retainedGids : int vector) : string =
    let
      val parts = Vector.foldr (fn (g, acc) => (Int.toString g ^ ",") :: acc) [] retainedGids
      val digest = Sha256.digest (Byte.stringToBytes (String.concat (psName :: ":" :: parts)))
      fun letter i =
        Char.chr (Char.ord #"A" + (Word8.toInt (Word8Vector.sub (digest, i)) mod 26))
    in
      CharVector.tabulate (6, letter)
    end

  fun buildWArray (gidWidths : (int * int) list) : PdfCos.obj =
    let
      fun groupRuns [] = []
        | groupRuns ((g0, w0) :: rest) =
            let
              fun go ([], rStart, _, wAcc, outAcc) =
                    List.rev ((rStart, List.rev wAcc) :: outAcc)
                | go ((g, w) :: xs, rStart, prevG, wAcc, outAcc) =
                    if g = prevG + 1 then
                      go (xs, rStart, g, w :: wAcc, outAcc)
                    else
                      go (xs, g, g, [w], (rStart, List.rev wAcc) :: outAcc)
            in
              go (rest, g0, g0, [w0], [])
            end
      val runs = groupRuns gidWidths
      val elems =
        List.concat (List.map (fn (startGid, ws) =>
          [PdfCos.Int startGid,
           PdfCos.Array (Vector.fromList (List.map PdfCos.Int ws))]) runs)
    in
      PdfCos.Array (Vector.fromList elems)
    end

  type font_entry = {
    key : string,
    resName : string,
    fontRef : PdfCos.obj_ref,
    font : OpenType.font,
    usedGids : (int * int option) list ref,
    revCmap : int IntMap.map
  }

  fun buildRevCmap (font : OpenType.font) : int IntMap.map =
    List.foldl (fn ((cp, gid), m) =>
      if gid > 0 andalso cp > 0 then IntMap.insertIfAbsent (m, gid, cp)
      else m) IntMap.empty (OpenType.cmapEntries font)

  fun embedFontEntry (st0 : PdfCos.store, fe : font_entry) : PdfCos.store =
    let
      val font = #font fe
      val nGlyphs = OpenType.glyphCount font
      val revCmap = #revCmap fe

      (* Deduplicate requested GIDs and build (gid, codepoint) map for /ToUnicode *)
      val (gidSet, cpMap) =
        List.foldl (fn ((gid, cpOpt), (gs, cm)) =>
          if gid > 0 andalso gid < nGlyphs then
            let
              val gs' = IntSet.add (gs, gid)
              val effCpOpt =
                case cpOpt of
                  SOME cp => if cp > 0 then SOME cp else IntMap.find (revCmap, gid)
                | NONE => IntMap.find (revCmap, gid)
              val cm' =
                case effCpOpt of
                  SOME cp => IntMap.insertIfAbsent (cm, gid, cp)
                | NONE => cm
            in
              (gs', cm')
            end
          else (gs, cm)) (IntSet.empty, IntMap.empty) (List.rev (!(#usedGids fe)))

      val reqGids = IntSet.toList gidSet
      val toUnicodePairs = IntMap.toList cpMap

      val subRes =
        OpenTypeSubset.subsetByGlyphIds {retainGids = true, dropHinting = true} (font, reqGids)
      val subsetBytes = #bytes subRes
      val retainedGids = #retainedGids subRes

      val m = OpenType.metrics font
      val upem = #unitsPerEm m
      val rawPs = getOpt (OpenType.postScriptName font, "RuneFont")
      val psName = sanitizePsName rawPs
      val taggedName = subsetTag (psName, retainedGids) ^ "+" ^ psName

      val flv = OpenType.flavor font
      val isTrueType = (flv = OpenType.TrueType)
      val compressedFont =
        PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} subsetBytes
      val ffStream =
        if isTrueType then
          PdfCos.Stream {
            dict = [
              ("Length", PdfCos.Int (Word8Vector.length compressedFont)),
              ("Length1", PdfCos.Int (Word8Vector.length subsetBytes)),
              ("Filter", PdfCos.Name "FlateDecode")
            ],
            rawData = compressedFont
          }
        else
          PdfCos.Stream {
            dict = [
              ("Subtype", PdfCos.Name "OpenType"),
              ("Length", PdfCos.Int (Word8Vector.length compressedFont)),
              ("Filter", PdfCos.Name "FlateDecode")
            ],
            rawData = compressedFont
          }

      val toUnicodeRaw = PdfFont.buildToUnicodeCMap toUnicodePairs
      val toUnicodeComp =
        PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} toUnicodeRaw
      val tuStream = PdfCos.Stream {
        dict = [
          ("Length", PdfCos.Int (Word8Vector.length toUnicodeComp)),
          ("Filter", PdfCos.Name "FlateDecode")
        ],
        rawData = toUnicodeComp
      }

      val italicAngle = if Real.isFinite (#italicAngle m) then #italicAngle m else 0.0
      val flags =
        let val f0 = 4 (* Symbolic *)
        in if Real.abs italicAngle > 1.0e~4 then f0 + 64 else f0 end
      val capH =
        case #capHeight m of
          SOME c => scale1000 (upem, c)
        | NONE => scale1000 (upem, #ascender m)
      val stemV =
        case #weightClass m of
          SOME w => if w >= 600 then 120 else 80
        | NONE => 80
      val bbox = intArray [
        scale1000 (upem, #xMin m),
        scale1000 (upem, #yMin m),
        scale1000 (upem, #xMax m),
        scale1000 (upem, #yMax m)
      ]

      fun safeAdvance (gid : int) : int =
        #advanceWidth (OpenType.horizontalMetric (font, gid))
        handle OpenType.OpenTypeError _ => 0

      val dw = scale1000 (upem, safeAdvance 0)
      val gidWidths =
        Vector.foldr (fn (gid, acc) =>
          (gid, scale1000 (upem, safeAdvance gid)) :: acc)
          [] retainedGids
      val wArr = buildWArray gidWidths

      val (st1, ffRef) = PdfCos.alloc (st0, ffStream)
      val (st2, tuRef) = PdfCos.alloc (st1, tuStream)

      val ffKey = if isTrueType then "FontFile2" else "FontFile3"
      val descDict = PdfCos.Dict [
        ("Type", PdfCos.Name "FontDescriptor"),
        ("FontName", PdfCos.Name taggedName),
        ("Flags", PdfCos.Int flags),
        ("FontBBox", bbox),
        ("ItalicAngle", PdfCos.Real italicAngle),
        ("Ascent", PdfCos.Int (scale1000 (upem, #ascender m))),
        ("Descent", PdfCos.Int (scale1000 (upem, #descender m))),
        ("CapHeight", PdfCos.Int capH),
        ("StemV", PdfCos.Int stemV),
        (ffKey, PdfCos.Ref ffRef)
      ]
      val (st3, descRef) = PdfCos.alloc (st2, descDict)

      val cidSysInfo = PdfCos.Dict [
        ("Registry", PdfCos.Str (Byte.stringToBytes "Adobe")),
        ("Ordering", PdfCos.Str (Byte.stringToBytes "Identity")),
        ("Supplement", PdfCos.Int 0)
      ]
      val cidSubtype = if isTrueType then "CIDFontType2" else "CIDFontType0"
      val cidBase = [
        ("Type", PdfCos.Name "Font"),
        ("Subtype", PdfCos.Name cidSubtype),
        ("BaseFont", PdfCos.Name taggedName),
        ("CIDSystemInfo", cidSysInfo),
        ("FontDescriptor", PdfCos.Ref descRef),
        ("DW", PdfCos.Int dw),
        ("W", wArr)
      ]
      val cidDict =
        PdfCos.Dict (
          if isTrueType then cidBase @ [("CIDToGIDMap", PdfCos.Name "Identity")]
          else cidBase)
      val (st4, cidRef) = PdfCos.alloc (st3, cidDict)

      val type0Dict = PdfCos.Dict [
        ("Type", PdfCos.Name "Font"),
        ("Subtype", PdfCos.Name "Type0"),
        ("BaseFont", PdfCos.Name taggedName),
        ("Encoding", PdfCos.Name "Identity-H"),
        ("DescendantFonts", PdfCos.Array (Vector.fromList [PdfCos.Ref cidRef])),
        ("ToUnicode", PdfCos.Ref tuRef)
      ]
    in
      PdfCos.update (st4, #fontRef fe, type0Dict)
    end

  (* ---- PDF Function Builders for Shadings ---- *)

  fun buildRgbFunction (st0 : PdfCos.store, space : ColorPalette.interp_space,
                        stops : (real * Color.t) list) : PdfCos.store * PdfCos.obj_ref =
    let
      val norm = normalizeStops stops
      fun rgbVec c =
        let val (r, g, b, _) = colorRgb c
        in realArray [r, g, b] end
      fun mkType2 (c0 : Color.t, c1 : Color.t) : PdfCos.obj =
        PdfCos.Dict [
          ("FunctionType", PdfCos.Int 2),
          ("Domain", realArray [0.0, 1.0]),
          ("C0", rgbVec c0),
          ("C1", rgbVec c1),
          ("N", PdfCos.Real 1.0)
        ]
    in
      case (space, norm) of
        (_, []) => PdfCos.alloc (st0, mkType2 (Color.black, Color.black))
      | (_, [(_, c)]) => PdfCos.alloc (st0, mkType2 (c, c))
      | (ColorPalette.InterpSrgb, [(_, c0), (_, c1)]) =>
          PdfCos.alloc (st0, mkType2 (c0, c1))
      | (ColorPalette.InterpSrgb, _) =>
          (* Build Type 3 Stitching Function with strictly separated intervals >= 1e-5 *)
          let
            val minStep = 1.0e~5
            fun collectSegs ([], _, acc) = List.rev acc
              | collectSegs ((o1, c1) :: rest, (anchorO, anchorC), acc) =
                  if o1 - anchorO >= minStep then
                    collectSegs (rest, (o1, c1), (anchorO, o1, anchorC, c1) :: acc)
                  else
                    (* Preserve sharp-stop right-hand color while keeping anchorO strictly separated *)
                    collectSegs (rest, (anchorO, c1), acc)
            val segs =
              case norm of
                [] => []
              | hd :: tl => collectSegs (tl, hd, [])
          in
            case segs of
              [] => PdfCos.alloc (st0, mkType2 (#2 (List.hd norm), #2 (List.last norm)))
            | [(_, _, c0, c1)] => PdfCos.alloc (st0, mkType2 (c0, c1))
            | _ =>
                let
                  val funcs = List.map (fn (_, _, c0, c1) => mkType2 (c0, c1)) segs
                  val bounds =
                    let
                      fun dropLast [] = []
                        | dropLast [_] = []
                        | dropLast (x :: xs) = x :: dropLast xs
                    in
                      List.map (fn (_, o1, _, _) => PdfCos.Real o1) (dropLast segs)
                    end
                  val encode =
                    List.concat (List.map (fn _ => [PdfCos.Real 0.0, PdfCos.Real 1.0]) segs)
                  val stDict = PdfCos.Dict [
                    ("FunctionType", PdfCos.Int 3),
                    ("Domain", realArray [0.0, 1.0]),
                    ("Functions", PdfCos.Array (Vector.fromList funcs)),
                    ("Bounds", PdfCos.Array (Vector.fromList bounds)),
                    ("Encode", PdfCos.Array (Vector.fromList encode))
                  ]
                in
                  PdfCos.alloc (st0, stDict)
                end
          end
      | _ =>
          (* Perceptual Oklab / Oklch / LinearRGB: 256-entry Type 0 Sampled Function *)
          let
            val n = 256
            val nf = Real.fromInt (n - 1)
            val arr = Word8Array.array (n * 3, 0w0)
            fun fill i =
              if i >= n then ()
              else
                let
                  val t = Real.fromInt i / nf
                  val col = ColorPalette.ramp space norm t
                  val s8 = Color.toSrgb8 col
                in
                  Word8Array.update (arr, i * 3, #r s8);
                  Word8Array.update (arr, i * 3 + 1, #g s8);
                  Word8Array.update (arr, i * 3 + 2, #b s8);
                  fill (i + 1)
                end
            val () = fill 0
            val raw = Word8Array.vector arr
            val comp = PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} raw
            val fnStm = PdfCos.Stream {
              dict = [
                ("FunctionType", PdfCos.Int 0),
                ("Domain", realArray [0.0, 1.0]),
                ("Range", realArray [0.0, 1.0, 0.0, 1.0, 0.0, 1.0]),
                ("Size", intArray [n]),
                ("BitsPerSample", PdfCos.Int 8),
                ("Order", PdfCos.Int 1),
                ("Filter", PdfCos.Name "FlateDecode"),
                ("Length", PdfCos.Int (Word8Vector.length comp))
              ],
              rawData = comp
            }
          in
            PdfCos.alloc (st0, fnStm)
          end
    end

  fun buildAlphaFunction (st0 : PdfCos.store, space : ColorPalette.interp_space,
                          stops : (real * Color.t) list) : PdfCos.store * PdfCos.obj_ref =
    let
      val norm = normalizeStops stops
      val n = 256
      val nf = Real.fromInt (n - 1)
      val arr = Word8Array.array (n, 0w255)
      fun fill i =
        if i >= n then ()
        else
          let
            val t = Real.fromInt i / nf
            val col = ColorPalette.ramp space norm t
            val a8 = Word8.fromInt (Int.max (0, Int.min (255, Real.round (clamp01 (Color.alpha col) * 255.0))))
          in
            Word8Array.update (arr, i, a8);
            fill (i + 1)
          end
      val () = fill 0
      val raw = Word8Array.vector arr
      val comp = PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} raw
      val fnStm = PdfCos.Stream {
        dict = [
          ("FunctionType", PdfCos.Int 0),
          ("Domain", realArray [0.0, 1.0]),
          ("Range", realArray [0.0, 1.0]),
          ("Size", intArray [n]),
          ("BitsPerSample", PdfCos.Int 8),
          ("Order", PdfCos.Int 1),
          ("Filter", PdfCos.Name "FlateDecode"),
          ("Length", PdfCos.Int (Word8Vector.length comp))
        ],
        rawData = comp
      }
    in
      PdfCos.alloc (st0, fnStm)
    end

  (* ---- Main Exporter ---- *)

  fun fromDraw (_ : FontBook.t, opts : options) (sc : Draw.scene) : Pdf.document =
    let
      val w = #widthPt sc
      val h = #heightPt sc
      val () =
        if not (Real.isFinite w) orelse not (Real.isFinite h)
           orelse w <= 0.0 orelse h <= 0.0 then
          raise PdfCos.PdfError {
            code = PdfCos.SyntaxError,
            offset = NONE,
            message = "PdfDraw requires positive finite scene widthPt and heightPt"
          }
        else ()

      val seedDoc = Pdf.emptyWith (#version opts)
      val catRef = Pdf.catalogRef seedDoc
      val stRef : PdfCos.store ref = ref (Pdf.store seedDoc)
      fun allocObj (ob : PdfCos.obj) : PdfCos.obj_ref =
        let val (s', r) = PdfCos.alloc (!stRef, ob)
        in stRef := s'; r end

      val pagesRef =
        case PdfCos.resolve (!stRef, PdfCos.Ref catRef) of
          PdfCos.Dict d =>
            (case PdfCos.dictGet (d, "Pages") of
               SOME (PdfCos.Ref r) => r
             | _ =>
                 raise PdfCos.PdfError {
                   code = PdfCos.SyntaxError,
                   offset = NONE,
                   message = "PdfDraw missing /Pages in empty catalog"
                 })
        | _ =>
            raise PdfCos.PdfError {
              code = PdfCos.SyntaxError,
              offset = NONE,
              message = "PdfDraw missing /Catalog in empty document"
            }
      val resRef = allocObj PdfCos.Null
      val pageRef = allocObj PdfCos.Null

      (* Page resource registries *)
      val fontsRef : font_entry list ref = ref []
      val fontMapRef : font_entry StringMap.map ref = ref StringMap.empty
      val fontSeqRef = ref 0
      val xobjsRef : (string * PdfCos.obj_ref) list ref = ref []
      val imgSeqRef = ref 0
      val formSeqRef = ref 0
      val gstatesRef : (string * PdfCos.obj_ref) list ref = ref []
      val gsCacheRef : string StringMap.map ref = ref StringMap.empty
      val gsSeqRef = ref 0
      val shadingsRef : (string * PdfCos.obj_ref) list ref = ref []
      val shSeqRef = ref 0
      val patternsRef : (string * PdfCos.obj_ref) list ref = ref []
      val patSeqRef = ref 0
      val usesTransparencyRef = ref false

      fun safeBox (llx : real, lly : real, urx : real, ury : real) : real * real * real * real =
        if Real.isFinite llx andalso Real.isFinite lly
           andalso Real.isFinite urx andalso Real.isFinite ury
           andalso urx >= llx andalso ury >= lly
        then (llx, lly, urx, ury)
        else (0.0, 0.0, w, h)

      fun registerExtGState (cacheKey : string, dictEntries : (string * PdfCos.obj) list) : string =
        case StringMap.find (!gsCacheRef, cacheKey) of
          SOME nm => nm
        | NONE =>
            let
              val () = gsSeqRef := !gsSeqRef + 1
              val nm = "GS" ^ Int.toString (!gsSeqRef)
              val gsRef = allocObj (PdfCos.Dict (("Type", PdfCos.Name "ExtGState") :: dictEntries))
              val () = gstatesRef := (nm, gsRef) :: !gstatesRef
              val () = gsCacheRef := StringMap.insert (!gsCacheRef, cacheKey, nm)
              val () = usesTransparencyRef := true
            in
              nm
            end

      fun registerAlphaGs (isFill : bool, alpha : real) : string =
        let
          val a = clamp01 alpha
          val key = (if isFill then "ca:" else "CA:") ^ PdfCos.formatReal a
          val entry = (if isFill then "ca" else "CA", PdfCos.Real a)
        in
          registerExtGState (key, [entry])
        end

      fun registerBothAlphaGs (alpha : real) : string =
        let
          val a = clamp01 alpha
          val key = "both:" ^ PdfCos.formatReal a
        in
          registerExtGState (key, [("ca", PdfCos.Real a), ("CA", PdfCos.Real a)])
        end

      fun registerBlendGs (bm : Draw.blend_mode) : string =
        let
          val nm = blendModePdfName bm
        in
          registerExtGState ("BM:" ^ nm, [("BM", PdfCos.Name nm)])
        end

      fun registerFormXObject (bbox : real * real * real * real,
                               groupCs : string option,
                               isolated : bool,
                               ops : PdfContent.op_code list) : string * PdfCos.obj_ref =
        let
          val (llx, lly, urx, ury) = bbox
          val raw = PdfContent.serialize ops
          val comp = PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} raw
          val groupEntry =
            case groupCs of
              NONE => []
            | SOME cs =>
                let
                  val gBase = [
                    ("Type", PdfCos.Name "Group"),
                    ("S", PdfCos.Name "Transparency"),
                    ("CS", PdfCos.Name cs)
                  ]
                  val gDict = if isolated then gBase @ [("I", PdfCos.Bool true)] else gBase
                in
                  [("Group", PdfCos.Dict gDict)]
                end
          val formStm = PdfCos.Stream {
            dict = [
              ("Type", PdfCos.Name "XObject"),
              ("Subtype", PdfCos.Name "Form"),
              ("BBox", boxToArray (llx, lly, urx, ury)),
              ("Resources", PdfCos.Ref resRef),
              ("Filter", PdfCos.Name "FlateDecode"),
              ("Length", PdfCos.Int (Word8Vector.length comp))
            ] @ groupEntry,
            rawData = comp
          }
          val () = formSeqRef := !formSeqRef + 1
          val nm = "Fm" ^ Int.toString (!formSeqRef)
          val fRef = allocObj formStm
          val () = xobjsRef := (nm, fRef) :: !xobjsRef
        in
          (nm, fRef)
        end

      fun registerImageXObject (img : Image.t) : string * PdfCos.obj_ref =
        let
          val (s', iRef) = PdfImage.embedImage (!stRef, img)
          val () = stRef := s'
          val () = imgSeqRef := !imgSeqRef + 1
          val nm = "Im" ^ Int.toString (!imgSeqRef)
          val () = xobjsRef := (nm, iRef) :: !xobjsRef
          val () = if Image.alphaMode img <> Image.Opaque then usesTransparencyRef := true else ()
        in
          (nm, iRef)
        end

      fun registerShading (shDict : (string * PdfCos.obj) list) : string =
        let
          val () = shSeqRef := !shSeqRef + 1
          val nm = "Sh" ^ Int.toString (!shSeqRef)
          val shRef = allocObj (PdfCos.Dict shDict)
          val () = shadingsRef := (nm, shRef) :: !shadingsRef
        in
          nm
        end

      fun registerPattern (patStm : PdfCos.obj) : string =
        let
          val () = patSeqRef := !patSeqRef + 1
          val nm = "P" ^ Int.toString (!patSeqRef)
          val pRef = allocObj patStm
          val () = patternsRef := (nm, pRef) :: !patternsRef
        in
          nm
        end

      fun getOrRegisterFont (font : OpenType.font) : font_entry =
        let
          val key = fontFingerprint font
        in
          case StringMap.find (!fontMapRef, key) of
            SOME e => e
          | NONE =>
              let
                val () = fontSeqRef := !fontSeqRef + 1
                val nm = "F" ^ Int.toString (!fontSeqRef)
                val fRef = allocObj PdfCos.Null
                val e : font_entry = {
                  key = key,
                  resName = nm,
                  fontRef = fRef,
                  font = font,
                  usedGids = ref [],
                  revCmap = buildRevCmap font
                }
                val () = fontsRef := e :: !fontsRef
                val () = fontMapRef := StringMap.insert (!fontMapRef, key, e)
              in
                e
              end
        end

      (* ---- Gradient & Pattern Paint Helpers ---- *)

      fun stopAlphaStats (stops : (real * Color.t) list) : real * real =
        case stops of
          [] => (1.0, 1.0)
        | (_, c0) :: rest =>
            let val a0 = clamp01 (Color.alpha c0)
            in
              List.foldl (fn ((_, c), (mn, mx)) =>
                let val a = clamp01 (Color.alpha c)
                in (Real.min (mn, a), Real.max (mx, a)) end) (a0, a0) rest
            end

      fun emitGradientFill (contours : G.segment list list, rule : Draw.fill_rule,
                            space : ColorPalette.interp_space,
                            stops : Draw.gradient_stop list,
                            mkShadingDict : string * PdfCos.obj_ref -> (string * PdfCos.obj) list)
          : PdfContent.op_code list =
        let
          val sorted = sortGradientStops stops
          val pathOps = contoursToPdfOps (true, contours)
        in
          if List.null pathOps orelse List.null sorted then []
          else
            let
              val (minA, maxA) = stopAlphaStats sorted
            in
              if maxA <= 1.0e~9 then []
              else
                let
                  val (s1, rgbFnRef) = buildRgbFunction (!stRef, space, sorted)
                  val () = stRef := s1
                  val shName = registerShading (mkShadingDict ("DeviceRGB", rgbFnRef))
                  val clipOp = case rule of Draw.NonZero => PdfContent.Clip | Draw.EvenOdd => PdfContent.ClipEvenOdd
                  val alphaGsOps =
                    if minA >= 1.0 - 1.0e~6 then []
                    else if maxA - minA <= 1.0e~4 then
                      [PdfContent.SetExtGState (registerAlphaGs (true, minA))]
                    else
                      let
                        val (s2, aFnRef) = buildAlphaFunction (!stRef, space, sorted)
                        val () = stRef := s2
                        val aShName = registerShading (mkShadingDict ("DeviceGray", aFnRef))
                        val bb =
                          case contoursBBox contours of
                            G.Box b => safeBox (#minX b - 2.0, #minY b - 2.0, #maxX b + 2.0, #maxY b + 2.0)
                          | G.EmptyBox => (0.0, 0.0, w, h)
                        val (_, maskFormRef) = registerFormXObject (bb, SOME "DeviceGray", true, [
                          PdfContent.PaintShading aShName
                        ])
                        val smaskDict = PdfCos.Dict [
                          ("Type", PdfCos.Name "Mask"),
                          ("S", PdfCos.Name "Luminosity"),
                          ("G", PdfCos.Ref maskFormRef)
                        ]
                        val () = gsSeqRef := !gsSeqRef + 1
                        val gsName = "GS" ^ Int.toString (!gsSeqRef)
                        val gsRef = allocObj (PdfCos.Dict [
                          ("Type", PdfCos.Name "ExtGState"),
                          ("SMask", smaskDict)
                        ])
                        val () = gstatesRef := (gsName, gsRef) :: !gstatesRef
                        val () = usesTransparencyRef := true
                      in
                        [PdfContent.SetExtGState gsName]
                      end
                in
                  [PdfContent.Save]
                  @ pathOps
                  @ [clipOp, PdfContent.EndPath]
                  @ alphaGsOps
                  @ [PdfContent.PaintShading shName, PdfContent.Restore]
                end
            end
        end

      fun emitFillOps (curCtm : G.matrix, contours : G.segment list list,
                       rule : Draw.fill_rule, paint : Draw.paint) : PdfContent.op_code list =
        let
          val pathOps = contoursToPdfOps (true, contours)
          val fillOp = case rule of Draw.NonZero => PdfContent.Fill | Draw.EvenOdd => PdfContent.FillEvenOdd
        in
          if List.null pathOps then []
          else
            case paint of
              Draw.Solid col =>
                let val (r, g, b, a) = colorRgb col
                in
                  if a <= 1.0e~9 then []
                  else if a >= 1.0 - 1.0e~6 then
                    [PdfContent.Save, PdfContent.SetFillRgb (r, g, b)]
                    @ pathOps @ [fillOp, PdfContent.Restore]
                  else
                    let val gs = registerAlphaGs (true, a)
                    in
                      [PdfContent.Save, PdfContent.SetExtGState gs, PdfContent.SetFillRgb (r, g, b)]
                      @ pathOps @ [fillOp, PdfContent.Restore]
                    end
                end
            | Draw.LinearGradient {p0, p1, space, stops} =>
                if not (isFinitePt p0 andalso isFinitePt p1) then []
                else
                  let
                    val dx = #x p1 - #x p0
                    val dy = #y p1 - #y p0
                  in
                    if not (Real.isFinite dx andalso Real.isFinite dy) then []
                    else if Real.max (Real.abs dx, Real.abs dy) <= 1.0e~9 then
                      (case sortGradientStops stops of
                         [] => []
                       | (_, c0) :: _ => emitFillOps (curCtm, contours, rule, Draw.Solid c0))
                    else
                      emitGradientFill (contours, rule, space, stops, fn (csName, fnRef) => [
                        ("ShadingType", PdfCos.Int 2),
                        ("ColorSpace", PdfCos.Name csName),
                        ("Coords", realArray [#x p0, #y p0, #x p1, #y p1]),
                        ("Domain", realArray [0.0, 1.0]),
                        ("Function", PdfCos.Ref fnRef),
                        ("Extend", PdfCos.Array (Vector.fromList [PdfCos.Bool true, PdfCos.Bool true]))
                      ])
                  end
            | Draw.RadialGradient {center, focal, radius, space, stops} =>
                if not (isFinitePt center andalso isFinitePt focal andalso Real.isFinite radius) then []
                else if radius <= 1.0e~12 then
                  (case sortGradientStops stops of
                     [] => []
                   | xs => emitFillOps (curCtm, contours, rule, Draw.Solid (#2 (List.last xs))))
                else
                  let
                    val cx = #x center
                    val cy = #y center
                    val rawDx = #x focal - cx
                    val rawDy = #y focal - cy
                    val (fx, fy) =
                      if not (Real.isFinite rawDx andalso Real.isFinite rawDy) then (cx, cy)
                      else
                        let
                          val adx = Real.abs rawDx
                          val ady = Real.abs rawDy
                          val m = Real.max (adx, ady)
                          val fDist =
                            if m <= 0.0 then 0.0
                            else
                              let val rx = rawDx / m; val ry = rawDy / m
                              in m * Math.sqrt (rx * rx + ry * ry) end
                        in
                          if not (Real.isFinite fDist) then (cx, cy)
                          else if fDist >= radius * 0.999 andalso fDist > 1.0e~12 then
                            let
                              val s = (radius * 0.999) / fDist
                              val candX = cx + rawDx * s
                              val candY = cy + rawDy * s
                            in
                              if Real.isFinite candX andalso Real.isFinite candY then (candX, candY)
                              else (cx, cy)
                            end
                          else (#x focal, #y focal)
                        end
                  in
                    emitGradientFill (contours, rule, space, stops, fn (csName, fnRef) => [
                      ("ShadingType", PdfCos.Int 3),
                      ("ColorSpace", PdfCos.Name csName),
                      ("Coords", realArray [fx, fy, 0.0, cx, cy, radius]),
                      ("Domain", realArray [0.0, 1.0]),
                      ("Function", PdfCos.Ref fnRef),
                      ("Extend", PdfCos.Array (Vector.fromList [PdfCos.Bool true, PdfCos.Bool true]))
                    ])
                  end
            | Draw.ImagePattern {image, transform, ...} =>
                if not (isFiniteMat transform)
                   orelse Image.width image <= 0 orelse Image.height image <= 0 then []
                else
                  let
                    val patMat = G.mul (curCtm, transform)
                  in
                    if not (isFiniteMat patMat) then []
                    else
                      let
                        val iw = Real.fromInt (Image.width image)
                        val ih = Real.fromInt (Image.height image)
                        val (imName, imRef) = registerImageXObject image
                        val cellOps = [
                          PdfContent.Save,
                          PdfContent.ConcatMatrix {a = iw, b = 0.0, c = 0.0, d = ~ih, e = 0.0, f = ih},
                          PdfContent.PaintXObject imName,
                          PdfContent.Restore
                        ]
                        val cellRaw = PdfContent.serialize cellOps
                        val cellComp = PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} cellRaw
                        val patStm = PdfCos.Stream {
                          dict = [
                            ("Type", PdfCos.Name "Pattern"),
                            ("PatternType", PdfCos.Int 1),
                            ("PaintType", PdfCos.Int 1),
                            ("TilingType", PdfCos.Int 1),
                            ("BBox", boxToArray (0.0, 0.0, iw, ih)),
                            ("XStep", PdfCos.Real iw),
                            ("YStep", PdfCos.Real ih),
                            ("Matrix", matrixToObj patMat),
                            ("Resources", PdfCos.Dict [("XObject", PdfCos.Dict [(imName, PdfCos.Ref imRef)])]),
                            ("Filter", PdfCos.Name "FlateDecode"),
                            ("Length", PdfCos.Int (Word8Vector.length cellComp))
                          ],
                          rawData = cellComp
                        }
                        val patName = registerPattern patStm
                      in
                        [PdfContent.Save,
                         PdfContent.SetFillColorSpace "Pattern",
                         PdfContent.SetFillColorN ([], SOME patName)]
                        @ pathOps @ [fillOp, PdfContent.Restore]
                      end
                  end
        end

      fun sanitizeStrokeStyle (style : P.stroke_style) : P.stroke_style =
        let
          val validDashes = List.filter (fn d => Real.isFinite d andalso d >= 0.0) (#dash style)
          val hasPosDash = List.exists (fn d => d > 1.0e~9) validDashes
          val join' =
            case #join style of
              P.JoinMiter lim =>
                P.JoinMiter (if Real.isFinite lim andalso lim >= 1.0 then lim else 4.0)
            | other => other
        in
          {
            widthPt = #widthPt style,
            cap = #cap style,
            join = join',
            dash = if hasPosDash then validDashes else [],
            dashOffset = if hasPosDash andalso Real.isFinite (#dashOffset style) then #dashOffset style else 0.0
          }
        end

      fun strokeStyleOps (style : P.stroke_style) : PdfContent.op_code list =
        let
          val s = sanitizeStrokeStyle style
          val capCode =
            case #cap s of
              P.CapButt => 0
            | P.CapRound => 1
            | P.CapSquare => 2
          val joinOps =
            case #join s of
              P.JoinMiter lim => [PdfContent.SetLineJoin 0, PdfContent.SetMiterLimit lim]
            | P.JoinRound => [PdfContent.SetLineJoin 1]
            | P.JoinBevel => [PdfContent.SetLineJoin 2]
          val dashOp = PdfContent.SetDash (#dash s, #dashOffset s)
        in
          [PdfContent.SetLineWidth (#widthPt s), PdfContent.SetLineCap capCode]
          @ joinOps @ [dashOp]
        end

      fun emitStrokeOps (curCtm : G.matrix, contours : G.segment list list,
                         style : P.stroke_style, paint : Draw.paint) : PdfContent.op_code list =
        if not (Real.isFinite (#widthPt style)) orelse #widthPt style <= 1.0e~9 then []
        else
          case paint of
            Draw.Solid col =>
              let
                val (r, g, b, a) = colorRgb col
                val pathOps = contoursToPdfOps (true, contours)
              in
                if List.null pathOps orelse a <= 1.0e~9 then []
                else
                  let
                    val gsOps =
                      if a < 1.0 - 1.0e~6 then [PdfContent.SetExtGState (registerAlphaGs (false, a))]
                      else []
                  in
                    [PdfContent.Save]
                    @ gsOps
                    @ [PdfContent.SetStrokeRgb (r, g, b)]
                    @ strokeStyleOps style
                    @ pathOps
                    @ [PdfContent.Stroke, PdfContent.Restore]
                  end
              end
          | _ =>
              (* Non-solid stroke: expand via Kurbo strokeToFill and fill with gradient/pattern *)
              emitFillOps (curCtm, P.strokeToFill (sanitizeStrokeStyle style) contours, Draw.NonZero, paint)

      (* ---- Glyph / Paragraph / Math Rendering ---- *)

      type placed_glyph = {
        font : OpenType.font,
        gid : int,
        cpOpt : int option,
        sizePt : real,
        xPt : real,
        yPt : real
      }

      fun isValidPlacedGlyph (gl : placed_glyph) : bool =
        let
          val nGlyphs = OpenType.glyphCount (#font gl)
        in
          Real.isFinite (#sizePt gl) andalso #sizePt gl > 1.0e~6
          andalso Real.isFinite (#xPt gl) andalso Real.isFinite (#yPt gl)
          andalso #gid gl >= 0 andalso #gid gl < nGlyphs andalso #gid gl <= 65535
        end

      fun isValidRule ((x0, y0, x1, y1) : real * real * real * real) : bool =
        Real.isFinite x0 andalso Real.isFinite y0
        andalso Real.isFinite x1 andalso Real.isFinite y1
        andalso x1 > x0 andalso y1 > y0
        andalso Real.isFinite (x1 - x0) andalso Real.isFinite (y1 - y0)

      fun glyphOutlineContours (g : placed_glyph) : G.segment list list =
        let
          val upm = Real.fromInt (Int.max (1, #unitsPerEm (OpenType.metrics (#font g))))
          val s = #sizePt g / upm
          val out = OpenTypeOutline.glyphOutline (#font g, #gid g)
          val m = G.mul (G.translate (#xPt g, #yPt g), G.scale (s, ~s))
        in
          List.map (List.map (fn seg => G.transformSegment (m, seg))) (#contours out)
        end
        handle OpenType.OpenTypeError _ => []

      fun emitGlyphsAsOutlines (curCtm : G.matrix, glyphs : placed_glyph list,
                                rules : (real * real * real * real) list,
                                paint : Draw.paint) : PdfContent.op_code list =
        let
          val validGs = List.filter isValidPlacedGlyph glyphs
          val validRs = List.filter isValidRule rules
          val gCs = List.concat (List.map glyphOutlineContours validGs)
          val rCs =
            List.concat (List.map (fn (x0, y0, x1, y1) =>
              P.rect {minX = x0, minY = y0, maxX = x1, maxY = y1}) validRs)
        in
          emitFillOps (curCtm, gCs @ rCs, Draw.NonZero, paint)
        end

      fun emitPlacedGlyphs (curCtm : G.matrix, glyphs : placed_glyph list,
                            rules : (real * real * real * real) list,
                            paint : Draw.paint) : PdfContent.op_code list =
        let
          val validGs = List.filter isValidPlacedGlyph glyphs
          val validRs = List.filter isValidRule rules
        in
          if List.null validGs andalso List.null validRs then []
          else if #embedOutlineFallback opts then
            emitGlyphsAsOutlines (curCtm, validGs, validRs, paint)
          else
            case paint of
              Draw.Solid col =>
                let val (r, g, b, a) = colorRgb col
                in
                  if a <= 1.0e~9 then []
                  else
                    let
                      val gsOps =
                        if a < 1.0 - 1.0e~6 then [PdfContent.SetExtGState (registerAlphaGs (true, a))]
                        else []
                      (* Partition valid glyphs into embeddable text glyphs vs non-embeddable outline fallback *)
                      val (embedGs, fallbackGs) =
                        List.partition (fn gl => canEmbedFont (#font gl)) validGs

                      (* Build BT ... ET ops packing same-font, same-size, same-baseline glyphs into TJ *)
                      fun buildTextOps [] = []
                        | buildTextOps gs =
                            let
                              fun gidBytes (gid : int) : Word8.word list =
                                [Word8.fromInt ((gid div 256) mod 256),
                                 Word8.fromInt (gid mod 256)]

                              fun flushTj (curBytesRev : Word8.word list, tjRev : PdfContent.tj_item list)
                                  : PdfContent.op_code list =
                                let
                                  val items =
                                    if List.null curBytesRev then List.rev tjRev
                                    else List.rev (PdfContent.TjText (Word8Vector.fromList (List.rev curBytesRev)) :: tjRev)
                                in
                                  case items of
                                    [] => []
                                  | [PdfContent.TjText bs] => [PdfContent.ShowText bs]
                                  | many => [PdfContent.ShowTextAdjusted many]
                                end

                              fun step ([], curRunOpt, opsAcc) =
                                    let
                                      val finalOps =
                                        case curRunOpt of
                                          NONE => opsAcc
                                        | SOME (_, _, _, _, bytesRev, tjRev) =>
                                            List.revAppend (flushTj (bytesRev, tjRev), opsAcc)
                                    in
                                      PdfContent.BeginText :: List.rev (PdfContent.EndText :: finalOps)
                                    end
                                | step ((gl : placed_glyph) :: rest, curRunOpt, opsAcc) =
                                    let
                                      val fe = getOrRegisterFont (#font gl)
                                      val () = #usedGids fe := (#gid gl, #cpOpt gl) :: !(#usedGids fe)
                                      val upemInt = Int.max (1, #unitsPerEm (OpenType.metrics (#font gl)))
                                      val advUnits =
                                        (#advanceWidth (OpenType.horizontalMetric (#font gl, #gid gl)))
                                        handle OpenType.OpenTypeError _ => 0
                                      (* Match the integer width written into PDF /W *)
                                      val advPt = Real.fromInt (scale1000 (upemInt, advUnits)) * #sizePt gl / 1000.0
                                      val nextX = #xPt gl + advPt
                                      val gBytesRev = List.rev (gidBytes (#gid gl))
                                      fun startNewRun (opsBefore : PdfContent.op_code list, needFont : bool) =
                                        let
                                          val fontOps =
                                            if needFont then [PdfContent.SetFont (#resName fe, #sizePt gl)]
                                            else []
                                          val tmOp = PdfContent.SetTextMatrix {
                                            a = 1.0, b = 0.0, c = 0.0, d = ~1.0,
                                            e = #xPt gl, f = #yPt gl
                                          }
                                        in
                                          step (rest,
                                                SOME (#resName fe, #sizePt gl, #yPt gl, nextX,
                                                      gBytesRev, []),
                                                tmOp :: List.revAppend (fontOps, opsBefore))
                                        end
                                    in
                                      case curRunOpt of
                                        SOME (fName, fSize, baseY, expectedX, bytesRev, tjRev) =>
                                          let
                                            val delta = #xPt gl - expectedX
                                            val adj = ~(delta * 1000.0 / fSize)
                                            val sameRun =
                                              fName = #resName fe
                                              andalso Real.abs (fSize - #sizePt gl) <= 1.0e~6
                                              andalso Real.abs (baseY - #yPt gl) <= 1.0e~4
                                              andalso Real.isFinite expectedX
                                              andalso Real.isFinite delta
                                              andalso Real.isFinite adj
                                              andalso Real.abs delta <= 20.0 * fSize
                                          in
                                            if sameRun then
                                              if Real.abs delta <= 1.0e~3 then
                                                step (rest,
                                                      SOME (fName, fSize, baseY, nextX,
                                                            gBytesRev @ bytesRev, tjRev),
                                                      opsAcc)
                                              else
                                                let
                                                  val tj1 =
                                                    if List.null bytesRev then tjRev
                                                    else PdfContent.TjText (Word8Vector.fromList (List.rev bytesRev)) :: tjRev
                                                  val tj2 = PdfContent.TjAdjust adj :: tj1
                                                in
                                                  step (rest,
                                                        SOME (fName, fSize, baseY, nextX,
                                                              gBytesRev, tj2),
                                                        opsAcc)
                                                end
                                            else
                                              let
                                                val flushed = flushTj (bytesRev, tjRev)
                                                val ops1 = List.revAppend (flushed, opsAcc)
                                                val needFont =
                                                  not (fName = #resName fe andalso Real.abs (fSize - #sizePt gl) <= 1.0e~6)
                                              in
                                                startNewRun (ops1, needFont)
                                              end
                                          end
                                      | NONE => startNewRun (opsAcc, true)
                                    end
                            in
                              step (gs, NONE, [])
                            end

                      val textOps = buildTextOps embedGs
                      val ruleOps =
                        List.concat (List.map (fn (x0, y0, x1, y1) =>
                          [PdfContent.Rect (x0, y0, x1 - x0, y1 - y0), PdfContent.Fill]) validRs)
                      val fbOps =
                        if List.null fallbackGs then []
                        else emitGlyphsAsOutlines (curCtm, fallbackGs, [], paint)
                      val mainOps =
                        if List.null textOps andalso List.null ruleOps then []
                        else
                          [PdfContent.Save]
                          @ gsOps
                          @ [PdfContent.SetFillRgb (r, g, b)]
                          @ textOps
                          @ ruleOps
                          @ [PdfContent.Restore]
                    in
                      mainOps @ fbOps
                    end
                end
            | _ => emitGlyphsAsOutlines (curCtm, validGs, validRs, paint)
        end

      (* ---- Recursive Scene Node Emission ---- *)

      fun paddedNodeBBox (n : Draw.node) : real * real * real * real =
        case Draw.bounds n of
          G.Box b => safeBox (#minX b - 2.0, #minY b - 2.0, #maxX b + 2.0, #maxY b + 2.0)
        | G.EmptyBox => (0.0, 0.0, w, h)

      fun emitNode (depth : int, curCtm : G.matrix, n : Draw.node) : PdfContent.op_code list =
        if depth > maxSceneDepth orelse not (isFiniteMat curCtm) then []
        else
          case n of
            Draw.Empty => []
          | Draw.Fill {contours, rule, paint} =>
              emitFillOps (curCtm, contours, rule, paint)
          | Draw.Stroke {contours, style, paint} =>
              emitStrokeOps (curCtm, contours, style, paint)
          | Draw.FillAndStroke {contours, rule, fill, style, stroke} =>
              emitFillOps (curCtm, contours, rule, fill)
              @ emitStrokeOps (curCtm, contours, style, stroke)
          | Draw.GlyphRun {origin, glyphs, paint} =>
              if not (isFinitePt origin) then []
              else
                let
                  fun collect ([], _, _, acc) = List.rev acc
                    | collect ((g : FontShape.shaped_glyph) :: rest, px, py, acc) =
                        let
                          val pg : placed_glyph = {
                            font = #font g,
                            gid = #glyphId g,
                            cpOpt = #codepoint g,
                            sizePt = #sizePt g,
                            xPt = px + #xOffsetPt g,
                            yPt = py - #yOffsetPt g
                          }
                        in
                          collect (rest, px + #xAdvancePt g, py - #yAdvancePt g, pg :: acc)
                        end
                in
                  emitPlacedGlyphs (curCtm, collect (glyphs, #x origin, #y origin, []), [], paint)
                end
          | Draw.Paragraph {origin, paragraph, paint} =>
              if not (isFinitePt origin) then []
              else
                let
                  val ox = #x origin
                  val oy = #y origin
                  fun collectLine (ln : FontLayout.line, (gAcc, rAcc)) =
                    let
                      val baseY = oy + #baselineYPt ln
                      val gAcc' =
                        List.foldl (fn (g : FontLayout.positioned_glyph, a) =>
                          {font = #font g, gid = #glyphId g, cpOpt = #codepoint g,
                           sizePt = #sizePt g, xPt = ox + #xPt g, yPt = baseY - #yPt g} :: a)
                          gAcc (#glyphs ln)
                      val rAcc' =
                        List.foldl (fn (r : FontLayout.rule_box, a) =>
                          if #widthPt r <= 0.0 orelse #heightPt r <= 0.0 then a
                          else
                            let val x0 = ox + #xPt r; val y1 = baseY - #yPt r
                            in (x0, y1 - #heightPt r, x0 + #widthPt r, y1) :: a end)
                          rAcc (#rules ln)
                    in
                      (gAcc', rAcc')
                    end
                  val (gRev, rRev) = List.foldl collectLine ([], []) (#lines paragraph)
                in
                  emitPlacedGlyphs (curCtm, List.rev gRev, List.rev rRev, paint)
                end
          | Draw.Math {origin, mathBox, paint} =>
              if not (isFinitePt origin) then []
              else
                let
                  val ox = #x origin
                  val oy = #y origin
                  fun splitPrim (FontMath.MathGlyph g, (gAcc, rAcc)) =
                        ({font = #font g, gid = #glyphId g, cpOpt = #codepoint g,
                          sizePt = #sizePt g, xPt = ox + #xPt g, yPt = oy - #yPt g} :: gAcc, rAcc)
                    | splitPrim (FontMath.MathRule r, (gAcc, rAcc)) =
                        if #widthPt r <= 0.0 orelse #heightPt r <= 0.0 then (gAcc, rAcc)
                        else
                          let val x0 = ox + #xPt r; val y1 = oy - #yPt r
                          in (gAcc, (x0, y1 - #heightPt r, x0 + #widthPt r, y1) :: rAcc) end
                  val (gRev, rRev) = List.foldl splitPrim ([], []) (#prims mathBox)
                in
                  emitPlacedGlyphs (curCtm, List.rev gRev, List.rev rRev, paint)
                end
          | Draw.Raster {image, dest, ...} =>
              if not (Real.isFinite (#minX dest) andalso Real.isFinite (#minY dest)
                      andalso Real.isFinite (#maxX dest) andalso Real.isFinite (#maxY dest)) then []
              else
                let
                  val x0 = Real.min (#minX dest, #maxX dest)
                  val y0 = Real.min (#minY dest, #maxY dest)
                  val x1 = Real.max (#minX dest, #maxX dest)
                  val y1 = Real.max (#minY dest, #maxY dest)
                  val dw = x1 - x0
                  val dh = y1 - y0
                in
                  if not (Real.isFinite dw andalso Real.isFinite dh)
                     orelse dw <= 1.0e~9 orelse dh <= 1.0e~9
                     orelse Image.width image <= 0 orelse Image.height image <= 0 then []
                  else
                    let
                      val (imName, _) = registerImageXObject image
                      (* Flip image vertically so row 0 lands at minY under root M_flip *)
                      val placeM : G.matrix = {a = dw, b = 0.0, c = 0.0, d = ~dh, e = x0, f = y1}
                    in
                      [PdfContent.Save,
                       PdfContent.ConcatMatrix placeM,
                       PdfContent.PaintXObject imName,
                       PdfContent.Restore]
                    end
                end
          | Draw.Tagged {child, ...} =>
              emitNode (depth + 1, curCtm, child)
          | Draw.Group ns =>
              List.concat (List.map (fn c => emitNode (depth + 1, curCtm, c)) ns)
          | Draw.Transform (m, child) =>
              if not (isFiniteMat m) then []
              else if isIdentityMat m then emitNode (depth + 1, curCtm, child)
              else
                let val childOps = emitNode (depth + 1, G.mul (curCtm, m), child)
                in
                  if List.null childOps then []
                  else [PdfContent.Save, PdfContent.ConcatMatrix m] @ childOps @ [PdfContent.Restore]
                end
          | Draw.Clip {contours, rule, child} =>
              let
                val pathOps = contoursToPdfOps (true, contours)
                val childOps = emitNode (depth + 1, curCtm, child)
              in
                if List.null pathOps orelse List.null childOps then []
                else
                  let
                    val clipOp =
                      case rule of
                        Draw.NonZero => PdfContent.Clip
                      | Draw.EvenOdd => PdfContent.ClipEvenOdd
                  in
                    [PdfContent.Save] @ pathOps @ [clipOp, PdfContent.EndPath] @ childOps @ [PdfContent.Restore]
                  end
              end
          | Draw.Mask {mode, mask, child} =>
              let
                (* Mask Form XObject starts with identity CTM in the form's own space *)
                val maskOps = emitNode (depth + 1, G.identity, mask)
                val childOps = emitNode (depth + 1, curCtm, child)
              in
                if List.null maskOps orelse List.null childOps then []
                else
                  let
                    val bb =
                      case G.unionBBox (Draw.bounds mask, Draw.bounds child) of
                        G.Box b => safeBox (#minX b - 2.0, #minY b - 2.0, #maxX b + 2.0, #maxY b + 2.0)
                      | G.EmptyBox => (0.0, 0.0, w, h)
                    val (_, maskFormRef) = registerFormXObject (bb, SOME "DeviceRGB", true, maskOps)
                    val sName =
                      case mode of
                        Draw.MaskAlpha => "Alpha"
                      | Draw.MaskLuminance => "Luminosity"
                    val () = gsSeqRef := !gsSeqRef + 1
                    val gsName = "GS" ^ Int.toString (!gsSeqRef)
                    val gsRef = allocObj (PdfCos.Dict [
                      ("Type", PdfCos.Name "ExtGState"),
                      ("SMask", PdfCos.Dict [
                        ("Type", PdfCos.Name "Mask"),
                        ("S", PdfCos.Name sName),
                        ("G", PdfCos.Ref maskFormRef)
                      ])
                    ])
                    val () = gstatesRef := (gsName, gsRef) :: !gstatesRef
                    val () = usesTransparencyRef := true
                  in
                    [PdfContent.Save, PdfContent.SetExtGState gsName] @ childOps @ [PdfContent.Restore]
                  end
              end
          | Draw.Opacity (alpha, child) =>
              if not (Real.isFinite alpha) orelse alpha <= 1.0e~9 then []
              else if alpha >= 1.0 - 1.0e~6 then emitNode (depth + 1, curCtm, child)
              else
                let
                  (* Opacity Form XObject starts with identity CTM in the form's own space *)
                  val childOps = emitNode (depth + 1, G.identity, child)
                in
                  if List.null childOps then []
                  else
                    let
                      val bb = paddedNodeBBox child
                      val (fmName, _) = registerFormXObject (bb, SOME "DeviceRGB", true, childOps)
                      val gsName = registerBothAlphaGs alpha
                    in
                      [PdfContent.Save, PdfContent.SetExtGState gsName,
                       PdfContent.PaintXObject fmName, PdfContent.Restore]
                    end
                end
          | Draw.Blend (mode, child) =>
              let val childOps = emitNode (depth + 1, curCtm, child)
              in
                if List.null childOps then []
                else
                  case mode of
                    Draw.SrcOver => childOps
                  | _ =>
                      let val gsName = registerBlendGs mode
                      in
                        [PdfContent.Save, PdfContent.SetExtGState gsName] @ childOps @ [PdfContent.Restore]
                      end
              end
          | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
              let
                val childOps = emitNode (depth + 1, curCtm, child)
              in
                if List.null childOps then []
                else
                  let
                    val dx = if Real.isFinite dxPt then dxPt else 0.0
                    val dy = if Real.isFinite dyPt then dyPt else 0.0
                    val blur =
                      if Real.isFinite blurRadiusPt then
                        Real.max (0.0, Real.min (32.0, blurRadiusPt))
                      else 0.0
                    val a = clamp01 (Color.alpha color)
                  in
                    if a <= 1.0e~9 then childOps
                    else
                      let
                        val shadowRgb = Color.withAlpha 1.0 color
                        fun recolor (d : int, n : Draw.node) : Draw.node =
                          if d > maxSceneDepth then Draw.Empty
                          else
                            case n of
                              Draw.Empty => Draw.Empty
                            | Draw.Fill {contours, rule, ...} =>
                                Draw.Fill {contours = contours, rule = rule, paint = Draw.Solid shadowRgb}
                            | Draw.Stroke {contours, style, ...} =>
                                Draw.Stroke {contours = contours, style = style, paint = Draw.Solid shadowRgb}
                            | Draw.FillAndStroke {contours, rule, style, ...} =>
                                Draw.FillAndStroke {
                                  contours = contours, rule = rule,
                                  fill = Draw.Solid shadowRgb, style = style, stroke = Draw.Solid shadowRgb
                                }
                            | Draw.GlyphRun {origin, glyphs, ...} =>
                                Draw.GlyphRun {origin = origin, glyphs = glyphs, paint = Draw.Solid shadowRgb}
                            | Draw.Paragraph {origin, paragraph, ...} =>
                                Draw.Paragraph {origin = origin, paragraph = paragraph, paint = Draw.Solid shadowRgb}
                            | Draw.Math {origin, mathBox, ...} =>
                                Draw.Math {origin = origin, mathBox = mathBox, paint = Draw.Solid shadowRgb}
                            | Draw.Raster {dest, ...} =>
                                Draw.Fill {contours = P.rect dest, rule = Draw.NonZero, paint = Draw.Solid shadowRgb}
                            | Draw.Tagged {child = c, ...} => recolor (d + 1, c)
                            | Draw.Group ns => Draw.Group (List.map (fn c => recolor (d + 1, c)) ns)
                            | Draw.Transform (m, c) => Draw.Transform (m, recolor (d + 1, c))
                            | Draw.Clip {contours, rule, child = c} =>
                                Draw.Clip {contours = contours, rule = rule, child = recolor (d + 1, c)}
                            | Draw.Mask {mode, mask, child = c} =>
                                Draw.Mask {mode = mode, mask = mask, child = recolor (d + 1, c)}
                            | Draw.Opacity (al, c) => Draw.Opacity (al, recolor (d + 1, c))
                            | Draw.Blend (_, c) => recolor (d + 1, c)
                            | Draw.DropShadow {child = c, ...} => recolor (d + 1, c)
                        val shadowNode = recolor (depth + 1, child)
                        val shadowOps = emitNode (depth + 1, G.identity, shadowNode)
                      in
                        if List.null shadowOps then childOps
                        else
                          let
                            val bb = paddedNodeBBox shadowNode
                            val (fmName, _) = registerFormXObject (bb, SOME "DeviceRGB", true, shadowOps)
                            fun paintAt (ox, oy, alphaLayer) =
                              if not (Real.isFinite ox andalso Real.isFinite oy) then []
                              else
                                let val gs = registerBothAlphaGs alphaLayer
                                in
                                  [PdfContent.Save,
                                   PdfContent.ConcatMatrix (G.translate (ox, oy)),
                                   PdfContent.SetExtGState gs,
                                   PdfContent.PaintXObject fmName,
                                   PdfContent.Restore]
                                end
                            val layers =
                              if blur <= 0.5 then
                                paintAt (dx, dy, a)
                              else
                                let val d = 0.35 * blur
                                in
                                  paintAt (dx + d, dy + d, 0.20 * a)
                                  @ paintAt (dx - 0.5 * d, dy - 0.5 * d, 0.20 * a)
                                  @ paintAt (dx, dy, 0.45 * a)
                                end
                          in
                            layers @ childOps
                          end
                      end
                  end
              end

      (* ---- Assemble Root Content Stream, Resources, Page, Catalog, and XMP ---- *)

      val rootFlip : G.matrix = {a = 1.0, b = 0.0, c = 0.0, d = ~1.0, e = 0.0, f = h}

      val bgOps =
        case #background sc of
          NONE => []
        | SOME bg =>
            let val (r, g, b, a) = colorRgb bg
            in
              if a <= 1.0e~9 then []
              else
                let
                  val gsOps =
                    if a < 1.0 - 1.0e~6 then [PdfContent.SetExtGState (registerAlphaGs (true, a))]
                    else []
                in
                  [PdfContent.Save]
                  @ gsOps
                  @ [PdfContent.SetFillRgb (r, g, b),
                     PdfContent.Rect (0.0, 0.0, w, h),
                     PdfContent.Fill,
                     PdfContent.Restore]
                end
            end

      val bodyOps = emitNode (0, rootFlip, #root sc)
      val allOps =
        [PdfContent.Save, PdfContent.ConcatMatrix rootFlip]
        @ bgOps
        @ bodyOps
        @ [PdfContent.Restore]

      val contentRaw = PdfContent.serialize allOps
      val contentComp = PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} contentRaw
      val contentRef = allocObj (PdfCos.Stream {
        dict = [
          ("Filter", PdfCos.Name "FlateDecode"),
          ("Length", PdfCos.Int (Word8Vector.length contentComp))
        ],
        rawData = contentComp
      })

      (* Finalize all used OpenType font subsets into the store *)
      val () =
        List.app (fn fe =>
          stRef := embedFontEntry (!stRef, fe)) (List.rev (!fontsRef))

      fun mkSubDict (entries : (string * PdfCos.obj_ref) list) : PdfCos.obj =
        PdfCos.Dict (List.map (fn (k, r) => (k, PdfCos.Ref r)) (List.rev entries))

      val fontEntries = List.map (fn (fe : font_entry) => (#resName fe, #fontRef fe)) (!fontsRef)
      val resDict =
        [("Font", mkSubDict fontEntries),
         ("XObject", mkSubDict (!xobjsRef))]
        @ (if List.null (!gstatesRef) then [] else [("ExtGState", mkSubDict (!gstatesRef))])
        @ (if List.null (!shadingsRef) then [] else [("Shading", mkSubDict (!shadingsRef))])
        @ (if List.null (!patternsRef) then [] else [("Pattern", mkSubDict (!patternsRef))])
      val () = stRef := PdfCos.update (!stRef, resRef, PdfCos.Dict resDict)

      val pageGroupEntries =
        if !usesTransparencyRef then
          [("Group", PdfCos.Dict [
            ("Type", PdfCos.Name "Group"),
            ("S", PdfCos.Name "Transparency"),
            ("CS", PdfCos.Name "DeviceRGB")
          ])]
        else []

      val pageDict = PdfCos.Dict ([
        ("Type", PdfCos.Name "Page"),
        ("Parent", PdfCos.Ref pagesRef),
        ("MediaBox", boxToArray (0.0, 0.0, w, h)),
        ("Resources", PdfCos.Ref resRef),
        ("Contents", PdfCos.Ref contentRef)
      ] @ pageGroupEntries)
      val () = stRef := PdfCos.update (!stRef, pageRef, pageDict)

      val pagesDict = PdfCos.Dict [
        ("Type", PdfCos.Name "Pages"),
        ("Kids", PdfCos.Array (Vector.fromList [PdfCos.Ref pageRef])),
        ("Count", PdfCos.Int 1)
      ]
      val () = stRef := PdfCos.update (!stRef, pagesRef, pagesDict)

      val catDict = PdfCos.Dict [
        ("Type", PdfCos.Name "Catalog"),
        ("Pages", PdfCos.Ref pagesRef)
      ]
      val () = stRef := PdfCos.update (!stRef, catRef, catDict)

      val baseDoc = Pdf.withStore (!stRef) seedDoc
    in
      case (#title opts, #author opts) of
        (NONE, NONE) => baseDoc
      | (tOpt, aOpt) =>
          Pdf.withXmpMetadata {
            title = tOpt,
            authors = (case aOpt of SOME a => [a] | NONE => []),
            subject = NONE,
            keywords = [],
            creatorTool = SOME "Rune PdfDraw",
            producer = SOME "Rune PDF",
            createDate = NONE,
            modifyDate = NONE,
            pdfaPart = NONE
          } baseDoc
    end

  fun fromDrawBytes (book : FontBook.t, opts : options) (sc : Draw.scene) : Word8Vector.vector =
    let
      val doc = fromDraw (book, opts) sc
      val xrefMode =
        case #version opts of
          Pdf.Pdf1_7 => Pdf.ClassicXref
        | Pdf.Pdf2_0 => Pdf.XrefStream {useObjectStreams = false}
    in
      Pdf.writeWith {
        version = #version opts,
        xref = xrefMode,
        compressStreams = true,
        deterministicId = true
      } doc
    end
end

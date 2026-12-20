(* Standalone Rune-only example: Native 3D vector scene (Draw3d + Geom3d)
   with orbit camera, directional/hemisphere shading, intersecting shaded
   polyhedra and cyclic overlapping fins wrapped in Tagged3d, 3D wireframe
   tripod and piercing colored helix, and billboarded LaTeX math labels;
   rendering BOTH exact vector hidden-surface removal via
   Draw3d.projectTo2d (BspExactVector) -> Draw.hitTest + SvgDraw + PdfDraw
   (%PDF-2.0, 0 diagnostics) AND software supersampled Z-buffer raster via
   Draw3d.rasterizeZBuffer -> Png.encode. *)
structure DrawScene3dProjectionExample =
struct
  structure G2 = Geom2d
  structure G3 = Geom3d

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("scene_3d_projection failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun hasAsciiPrefix (v : Word8Vector.vector, s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else Word8.toInt (Word8Vector.sub (v, i)) = Char.ord (String.sub (s, i))
             andalso lp (i + 1)
    in
      Word8Vector.length v >= n andalso lp 0
    end

  fun bytesEqual (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
      fun lp i =
        if i >= n then true
        else if Word8Vector.sub (a, i) <> Word8Vector.sub (b, i) then false
        else lp (i + 1)
    in
      n = Word8Vector.length b andalso lp 0
    end

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  (* Build an octahedron mesh centered at origin with outward vertex normals. *)
  fun makeOctahedron (radius : real) : Draw3d.node3d =
    let
      val verts = Vector.fromList [
        G3.pt3 (radius, 0.0, 0.0),
        G3.pt3 (~radius, 0.0, 0.0),
        G3.pt3 (0.0, radius, 0.0),
        G3.pt3 (0.0, ~radius, 0.0),
        G3.pt3 (0.0, 0.0, radius),
        G3.pt3 (0.0, 0.0, ~radius)
      ]
      val norms = Vector.map (fn p => G3.normalize3 (G3.vec3 (#x p, #y p, #z p))) verts
      val cSky = Vector.sub (ColorPalette.okabeIto, 1)
      val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val cTeal = Vector.sub (ColorPalette.okabeIto, 2)
      val cOrange = Vector.sub (ColorPalette.okabeIto, 0)
      val colors = Vector.fromList [cSky, cBlue, cTeal, cOrange, cSky, cBlue]
      val tris = Vector.fromList [
        (0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4),
        (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)
      ]
    in
      Draw3d.Mesh3d {
        vertices = verts,
        normals = SOME norms,
        colors = colors,
        triangles = tris,
        shading = Draw3d.ShadedWireframe {
          wireColor = Color.fromRgb8 (24, 34, 52),
          wireWidthPt = 0.8
        },
        opacity = 1.0
      }
    end

  fun countDistinctColors (img : Image.t) : int =
    let
      val w = Image.width img
      val h = Image.height img
      val seen = Array.array (512, false)
      val cnt = ref 0
      fun row y =
        if y >= h then ()
        else
          let
            fun col x =
              if x >= w then ()
              else
                let
                  val (r, g, b, _) = Image.getRgba8 (img, x, y)
                  val bucket = (Word8.toInt r div 32) * 64 + (Word8.toInt g div 32) * 8 + (Word8.toInt b div 32)
                in
                  if not (Array.sub (seen, bucket)) then (
                    Array.update (seen, bucket, true);
                    cnt := !cnt + 1
                  ) else ();
                  col (x + 2)
                end
          in col 0; row (y + 2) end
    in
      row 0;
      !cnt
    end

  fun countNonWhitePixels (img : Image.t) : int =
    let
      val w = Image.width img
      val h = Image.height img
      fun row (y, acc) =
        if y >= h then acc
        else
          let
            fun col (x, c) =
              if x >= w then c
              else
                let val (r, g, b, _) = Image.getRgba8 (img, x, y)
                in col (x + 1, if r < 0w250 orelse g < 0w250 orelse b < 0w250 then c + 1 else c) end
          in row (y + 1, col (0, acc)) end
    in
      row (0, 0)
    end

  fun dominantChannel (img : Image.t, x : int, y : int) : string =
    let
      val (r, g, b, _) = Image.getRgba8 (img, x, y)
      val ri = Word8.toInt r; val gi = Word8.toInt g; val bi = Word8.toInt b
    in
      if ri > gi + 50 andalso ri > bi + 50 then "R"
      else if gi > ri + 50 andalso gi > bi + 50 then "G"
      else if bi > ri + 50 andalso bi > gi + 50 then "B"
      else "OTHER"
    end

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  (* Assign unique SVG-safe tag IDs to split BSP fragments while keeping each
     object's first fragment ID intact so exported SVG 2 has zero duplicate IDs. *)
  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 10000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  fun runExample (outOpt : string option) : unit =
    let
      val book = FontBook.default ()
      val w = 360.0
      val h = 260.0

      (* 1. Orbit camera + quaternion SLERP + unprojectRay consistency check. *)
      val cam = G3.orbitCamera {
        target = G3.origin3,
        distance = 5.4,
        azimuthDeg = 38.0,
        elevationDeg = 26.0,
        projection = G3.Perspective {
          fovYRad = Math.pi / 4.2,
          aspect = w / h,
          near = 0.5,
          far = 30.0
        }
      }
      val q0 = G3.quatIdentity
      val q1 = G3.quatFromAxisAngle (G3.unitZ, Math.pi / 3.0)
      val qMid = G3.quatSlerp (q0, q1, 0.5)
      val vMid = G3.quatRotateVec (qMid, G3.unitX)
      val () = need (Real.abs (#dx vMid - Math.cos (Math.pi / 6.0)) < 1.0e~9
                     andalso Real.abs (#dy vMid - Math.sin (Math.pi / 6.0)) < 1.0e~9,
                     "quatSlerp midpoint rotation inaccurate")

      val vp = G3.viewProjMatrix cam
      val vport : G2.box = {minX = 0.0, minY = 0.0, maxX = w, maxY = h}
      val centerRay = G3.unprojectRay (vp, vport) (G2.pt (w * 0.5, h * 0.5))
      val () = need (Option.isSome centerRay, "unprojectRay failed at viewport center")

      (* 2. Build 3D scene: shaded octahedron penetrated by two intersecting
            planar slices, coordinate tripod, piercing 3D colored helix, vector
            arrows, and billboarded LaTeX math labels. *)
      val octaNode =
        Draw3d.Tagged3d {
          id = 10,
          role = "octahedron",
          child = Draw3d.Transform3d (G3.quatToMat4 qMid, makeOctahedron 1.05)
        }

      val sliceA =
        Draw3d.Tagged3d {
          id = 20,
          role = "slice-a",
          child = Draw3d.Polygon3d {
            vertices = Vector.fromList [
              G3.pt3 (~1.45, ~1.15, ~0.25),
              G3.pt3 (1.45, ~1.15, 0.35),
              G3.pt3 (1.45, 1.15, 0.35),
              G3.pt3 (~1.45, 1.15, ~0.25)
            ],
            fill = Vector.sub (ColorPalette.okabeIto, 5),
            stroke = SOME (Color.fromRgb8 (40, 20, 15), 0.9),
            shading = Draw3d.FlatDirectional,
            opacity = 1.0
          }
        }

      val sliceB =
        Draw3d.Tagged3d {
          id = 30,
          role = "slice-b",
          child = Draw3d.Polygon3d {
            vertices = Vector.fromList [
              G3.pt3 (~0.9, 0.0, ~1.35),
              G3.pt3 (0.9, 0.0, ~1.35),
              G3.pt3 (0.9, 0.0, 1.35),
              G3.pt3 (~0.9, 0.0, 1.35)
            ],
            fill = Vector.sub (ColorPalette.okabeIto, 2),
            stroke = SOME (Color.fromRgb8 (10, 45, 35), 0.9),
            shading = Draw3d.FlatDirectional,
            opacity = 1.0
          }
        }

      (* 3D coordinate tripod + piercing colored space helix + field arrows. *)
      val tripod = Draw3d.Group3d [
        Draw3d.Polyline3d {
          points = Vector.fromList [G3.pt3 (~1.8, 0.0, 0.0), G3.pt3 (1.9, 0.0, 0.0)],
          color = Color.fromRgb8 (210, 45, 45), widthPt = 1.4, dash = []
        },
        Draw3d.Polyline3d {
          points = Vector.fromList [G3.pt3 (0.0, ~1.8, 0.0), G3.pt3 (0.0, 1.9, 0.0)],
          color = Color.fromRgb8 (35, 155, 70), widthPt = 1.4, dash = []
        },
        Draw3d.Polyline3d {
          points = Vector.fromList [G3.pt3 (0.0, 0.0, ~1.6), G3.pt3 (0.0, 0.0, 1.9)],
          color = Color.fromRgb8 (35, 95, 210), widthPt = 1.4, dash = []
        }
      ]

      val helixPts = Vector.tabulate (36, fn i =>
        let
          val u = Real.fromInt i / 35.0
          val ang = u * 3.0 * Math.pi
          val r = 1.35
          val p = G3.pt3 (r * Math.cos ang, r * Math.sin ang, ~1.25 + 2.5 * u)
          val col = ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.viridis u
        in
          (p, col)
        end)
      val helix = Draw3d.ColoredPolyline3d {points = helixPts, widthPt = 1.8}

      val arrows = Draw3d.Arrows3d {
        arrows = Vector.fromList [
          {origin = G3.pt3 (1.4, 0.0, 0.0), dir = G3.vec3 (0.5, 0.0, 0.0), color = Color.fromRgb8 (210, 45, 45)},
          {origin = G3.pt3 (0.0, 1.4, 0.0), dir = G3.vec3 (0.0, 0.5, 0.0), color = Color.fromRgb8 (35, 155, 70)},
          {origin = G3.pt3 (0.0, 0.0, 1.4), dir = G3.vec3 (0.0, 0.0, 0.5), color = Color.fromRgb8 (35, 95, 210)}
        ],
        widthPt = 1.4,
        headSizePt = 5.5
      }

      (* Billboarded LaTeX math labels anchored in 3D space. *)
      fun mathBillboard (anchor : G3.point3, latex : string, col : Color.t) : Draw3d.node3d =
        let
          val mb = FontMath.typeset (book, {
            typeface = FontBook.latinModernPair, sizePt = 11.0, style = FontMath.TextStyle
          }) latex
        in
          Draw3d.Billboard3d {
            anchor = anchor,
            offsetPt = G2.vec (4.0, ~4.0),
            node = Draw.Math {origin = G2.origin, mathBox = mb, paint = Draw.Solid col}
          }
        end

      val labels = Draw3d.Group3d [
        mathBillboard (G3.pt3 (2.05, 0.0, 0.0), "x", Color.fromRgb8 (180, 30, 30)),
        mathBillboard (G3.pt3 (0.0, 2.05, 0.0), "y", Color.fromRgb8 (25, 125, 55)),
        mathBillboard (G3.pt3 (0.0, 0.0, 2.05), "z", Color.fromRgb8 (25, 80, 180)),
        mathBillboard (G3.pt3 (~1.4, 1.2, 1.35), "\\mathbf{n} = \\mathbf{u} \\times \\mathbf{v}",
                       Color.fromRgb8 (20, 30, 48))
      ]

      val scene3d : Draw3d.scene3d = {
        widthPt = w,
        heightPt = h,
        background = SOME Color.white,
        camera = cam,
        lightDir = G3.normalize3 (G3.vec3 (0.55, 0.45, 0.95)),
        ambient = 0.28,
        root = Draw3d.Group3d [tripod, octaNode, sliceA, sliceB, helix, arrows, labels]
      }

      (* 3. Exact vector HSR via Draw3d.projectTo2d (BspExactVector). *)
      val bspScene = Draw3d.projectTo2d (Draw3d.BspExactVector {maxBspFragments = 200000}) scene3d
      val () = need (Real.abs (#widthPt bspScene - w) < 1.0e~6
                     andalso Real.abs (#heightPt bspScene - h) < 1.0e~6,
                     "projected 2D scene dimensions mismatch")
      val () =
        case Draw.bounds (#root bspScene) of
          G2.EmptyBox => need (false, "projected 2D scene has empty bounds")
        | G2.Box b =>
            need (Real.isFinite (#minX b) andalso Real.isFinite (#maxX b)
                  andalso Real.isFinite (#minY b) andalso Real.isFinite (#maxY b),
                  "projected 2D scene bounds non-finite")

      (* Verify Tagged3d -> Draw.Tagged hit testing at projected 3D points. *)
      val hitCenter = Draw.hitTest (bspScene, G2.pt (w * 0.5, h * 0.5), 2.0)
      val () = need (memberInt (10, hitCenter) orelse memberInt (20, hitCenter) orelse memberInt (30, hitCenter),
                     "expected Tagged3d hit at projected scene center")

      (* Export BSP vector scene to SVG 2 + %PDF-2.0 and validate both. *)
      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds bspScene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "3D BSP SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune 3D BSP Vector Projection",
        author = SOME "Rune Draw3d Example",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) bspScene
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")
      val pdfDoc = Pdf.parse pdfBytes
      val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
      val () = need (Pdf.version pdfDoc = Pdf.Pdf2_0 andalso Pdf.pageCount pdfDoc = 1
                     andalso List.null pdfDiags,
                     "3D BSP PDF 2.0 validation failed")

      (* 4. Software supersampled Z-buffer rasterizer -> Png.encode. *)
      val zbufImg = Draw3d.rasterizeZBuffer {dpi = 72.0, supersample = 2} scene3d
      val () = need (Image.width zbufImg = 360 andalso Image.height zbufImg = 260,
                     "Z-buffer raster dimensions mismatch")
      val zbufColors = countDistinctColors zbufImg
      val zbufInk = countNonWhitePixels zbufImg
      val () = need (zbufColors >= 10 andalso zbufInk > 4000,
                     "Z-buffer raster appears blank or unshaded")
      val pngBytes = Png.encode zbufImg
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr = 360 andalso #height pngHdr = 260, "PNG header mismatch")
      val () = need (bytesEqual (Image.toCompactBytes zbufImg, Image.toCompactBytes (Png.decode pngBytes)),
                     "PNG decode mismatch")

      (* 5. Explicit cyclic 3-triangle Penrose overlap verification: BSP == Z-buffer. *)
      val cycCam : G3.camera = {
        eye = G3.pt3 (0.0, 0.0, 5.0),
        target = G3.origin3,
        up = G3.unitY,
        projection = G3.Orthographic {left = ~1.5, right = 1.5, bottom = ~1.5, top = 1.5, near = 0.5, far = 20.0}
      }
      val cycScene : Draw3d.scene3d = {
        widthPt = 100.0, heightPt = 100.0, background = SOME Color.white,
        camera = cycCam, lightDir = G3.unitZ, ambient = 1.0,
        root = Draw3d.Group3d [
          Draw3d.Tagged3d {
            id = 1, role = "red",
            child = Draw3d.Polygon3d {
              vertices = Vector.fromList [G3.pt3 (~1.0, 0.9, 0.6), G3.pt3 (0.2, 0.7, 0.4), G3.pt3 (~0.1, ~1.0, ~0.6)],
              fill = Color.fromRgb8 (235, 35, 35), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
            }
          },
          Draw3d.Tagged3d {
            id = 2, role = "green",
            child = Draw3d.Polygon3d {
              vertices = Vector.fromList [G3.pt3 (1.1, 0.2, 0.6), G3.pt3 (0.4, ~0.6, 0.4), G3.pt3 (~0.9, 0.8, ~0.6)],
              fill = Color.fromRgb8 (35, 205, 45), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
            }
          },
          Draw3d.Tagged3d {
            id = 3, role = "blue",
            child = Draw3d.Polygon3d {
              vertices = Vector.fromList [G3.pt3 (~0.3, ~1.0, 0.6), G3.pt3 (~0.7, ~0.4, 0.4), G3.pt3 (1.0, 0.0, ~0.6)],
              fill = Color.fromRgb8 (35, 75, 235), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
            }
          }
        ]
      }
      val cycBsp = Draw3d.projectTo2d Draw3d.defaultHsr cycScene
      val opts72 : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      val cycBspImg = DrawRaster.rasterize opts72 cycBsp
      val cycZImg = Draw3d.rasterizeZBuffer {dpi = 72.0, supersample = 2} cycScene
      val cycVp = G3.viewProjMatrix cycCam
      val cycBox : G2.box = {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 100.0}
      fun cycPx (x, y) =
        case G3.projectPoint (cycVp, cycBox) (G3.pt3 (x, y, 0.0)) of
          SOME (q, _) => (Real.round (#x q), Real.round (#y q))
        | NONE => (50, 50)
      val (p1x, p1y) = cycPx (~0.40, 0.55)
      val (p2x, p2y) = cycPx (0.55, ~0.10)
      val (p3x, p3y) = cycPx (~0.15, ~0.55)
      val cycAgree =
        dominantChannel (cycBspImg, p1x, p1y) = "R"
        andalso dominantChannel (cycBspImg, p2x, p2y) = "G"
        andalso dominantChannel (cycBspImg, p3x, p3y) = "B"
        andalso dominantChannel (cycZImg, p1x, p1y) = "R"
        andalso dominantChannel (cycZImg, p2x, p2y) = "G"
        andalso dominantChannel (cycZImg, p3x, p3y) = "B"
      val () = need (cycAgree, "cyclic 3-triangle BSP and Z-buffer occlusion mismatch")

      (* Write verified SVG, PDF, and PNG to --out DIR (or a temp dir cleaned up on exit). *)
      val (svgSz, pdfSz, pngSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "scene_3d.svg")
            val pPdf = OS.Path.concat (dir, "scene_3d.pdf")
            val pPng = OS.Path.concat (dir, "scene_3d.png")
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val () = writeBytes (pPng, pngBytes)
            val s1 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s2 = Position.toInt (OS.FileSys.fileSize pPdf)
            val s3 = Position.toInt (OS.FileSys.fileSize pPng)
            val () = need (s1 = String.size svgText
                           andalso s2 = Word8Vector.length pdfBytes
                           andalso s3 = Word8Vector.length pngBytes,
                           "output artifact size mismatch")
          in (s1, s2, s3) end)
    in
      print "Draw3d BSP Vector Projection and Z-Buffer Raster Example\n";
      print ("  scene3d: " ^ fmt2 w ^ "x" ^ fmt2 h ^
             "pt orbit=(az=38, el=26, dist=5.4)" ^
             " centerHits=[" ^ String.concatWith "," (List.map Int.toString hitCenter) ^ "]\n");
      print ("  cyclic-hsr: bspExact=(R>G,G>B,B>R) zbufferAgreement=" ^
             Bool.toString cycAgree ^ "\n");
      print ("  bsp-vector: svg2Bytes=" ^ Int.toString svgSz ^
             "(diags=0) pdf2Bytes=" ^ Int.toString pdfSz ^ "(diags=0)\n");
      print ("  zbuf-png: 360x260 supersample=2x distinctColors=" ^
             Int.toString zbufColors ^ " inkPixels=" ^ Int.toString zbufInk ^
             " pngBytes=" ^ Int.toString pngSz ^ "\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (scene_3d.svg, scene_3d.pdf, scene_3d.png)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: scene_3d_projection [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = DrawScene3dProjectionExample.main ()

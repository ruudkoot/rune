(* libraries: test/unit unicode encoding uri pretty compress xml xlink color geom2d css *)
(* M10 live differential oracle tests (docs/plans/lib/svg.md):
   - Oracle 1: Apache Batik 1.17 (/usr/share/java/batik-all.jar) SVG 1.1 DOM/CSS/
     GVT bridge verification and GraphicsNode.getPrimitiveBounds() checks. On
     Java 19 or later (the runner's capability batik): before 19 the JDK's
     bounds of a curve took in its control points (JDK-8176501), wider than
     SvgEdit.bounds, which are the curve's.
   - Oracle 2: GNOME librsvg 2.58.0 + Cairo (librsvg-2.so.2 + libcairo.so.2 via
     python3 ctypes) bounding-box checks and 200x200 ARGB32 pixel-equivalence
     checks across parse/toString, inlineStylesheets, shapesToPaths,
     normalizePaths, and prefixIds.
   - Oracle 3: /usr/bin/xmllint XML well-formedness on all emitted Svg1_1 and
     Svg2 documents, plus /bin/gzip -t / -dc verification on emitted .svgz. *)
structure SvgDiffOracles =
struct
  val check = Expect.that
  val tmpSeq = ref 0

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in
      ()
    end

  fun writeBytesFile (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in
      ()
    end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in
      s
    end

  fun readBytesFile (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val v = BinIO.inputN (ins, 16384)
        in if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc) else loop (v :: acc) end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      res
    end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in
      tryNext ()
    end

  fun rmTree (path : string) : unit =
    (if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (path ^ "/" ^ name); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun parseRealAscii (s : string) : real option =
    SvgNum.parse (trim s)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun fmtBox (minX : real, minY : real, maxX : real, maxY : real) : string =
    "[" ^ Real.fmt (StringCvt.FIX (SOME 3)) minX ^ ", " ^
    Real.fmt (StringCvt.FIX (SOME 3)) minY ^ ", " ^
    Real.fmt (StringCvt.FIX (SOME 3)) maxX ^ ", " ^
    Real.fmt (StringCvt.FIX (SOME 3)) maxY ^ "]"

  val writeCfg11 : Svg.write_config = {
    profile = Svg.Svg1_1,
    precision = 6,
    writeXmlDecl = true,
    pretty = false,
    prettyWidth = 80,
    compactPaths = false,
    gzipLevel = Deflate.Default
  }

  val writeCfg2 : Svg.write_config = {
    profile = Svg.Svg2,
    precision = 6,
    writeXmlDecl = true,
    pretty = false,
    prettyWidth = 80,
    compactPaths = false,
    gzipLevel = Deflate.Default
  }

  (* ---- Shared Svg1_1 corpus for Oracle 1 (Batik) and Oracle 3 (xmllint) ---- *)

  type batik_case = {
    name : string,
    doc : Svg.document,
    checkBounds : bool
  }

  fun batikCases () : batik_case list =
    let
      (* 1. Oklch + alpha downgrade split into fill-opacity and stroke-opacity *)
      val oklchFill = Color.fromOklch {l = 0.62, c = 0.16, h = 245.0, a = 0.75}
      val oklchStroke = Color.fromOklch {l = 0.58, c = 0.18, h = 30.0, a = 0.60}
      val docOklch =
        SvgBuild.doc {width = 200.0, height = 200.0} [
          SvgBuild.rect [SvgBuild.id "outer", SvgBuild.fillColor oklchFill]
            {x = 10.0, y = 20.0, width = 120.0, height = 80.0},
          SvgBuild.rect [SvgBuild.id "inner", SvgBuild.noFill,
                         SvgBuild.strokeColor oklchStroke, SvgBuild.strokeWidth 4.0]
            {x = 30.0, y = 35.0, width = 60.0, height = 40.0}
        ]

      (* 2. xlink:href <use> of <g> and <symbol> *)
      val docUse =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
          "<defs>",
          "<g id=\"tile\"><rect x=\"0\" y=\"0\" width=\"30\" height=\"20\" fill=\"#2563eb\"/></g>",
          "<symbol id=\"badge\" viewBox=\"0 0 20 20\"><circle cx=\"10\" cy=\"10\" r=\"8\" fill=\"#16a34a\"/></symbol>",
          "</defs>",
          "<use href=\"#tile\" x=\"15\" y=\"25\"/>",
          "<use href=\"#badge\" x=\"80\" y=\"60\" width=\"40\" height=\"40\"/>",
          "</svg>"
        ])

      (* 3. xlink:href <linearGradient> inheritance with alpha stop downgrade *)
      val docGrad =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
          "<defs>",
          "<linearGradient id=\"gBase\">",
          "<stop offset=\"0\" stop-color=\"rgba(220, 38, 38, 0.8)\"/>",
          "<stop offset=\"1\" stop-color=\"rgba(37, 99, 235, 0.5)\"/>",
          "</linearGradient>",
          "<linearGradient id=\"gDerived\" href=\"#gBase\" x1=\"0\" y1=\"0\" x2=\"1\" y2=\"1\"/>",
          "</defs>",
          "<rect x=\"20\" y=\"30\" width=\"110\" height=\"75\" fill=\"url(#gDerived)\"/>",
          "<circle cx=\"150\" cy=\"140\" r=\"25\" fill=\"url(#gBase)\"/>",
          "</svg>"
        ])

      (* 4. Cubic Bezier + smooth cubic path *)
      val docCubic =
        SvgBuild.doc {width = 200.0, height = 200.0} [
          SvgBuild.path [SvgBuild.fillHex "#0f766e"]
            (SvgPath.parse "M 15 110 C 40 15 100 15 125 90 S 175 165 185 70 Z")
        ]

      (* 5. Quadratic Bezier + smooth quadratic path *)
      val docQuad =
        SvgBuild.doc {width = 200.0, height = 200.0} [
          SvgBuild.path [SvgBuild.fillHex "#b45309"]
            (SvgPath.parse "M 20 120 Q 70 20 120 120 T 185 80 Z")
        ]

      (* 6. Elliptical arcs (axis-aligned + rotated elliptical arc) *)
      val docArc =
        SvgBuild.doc {width = 200.0, height = 200.0} [
          SvgBuild.path [SvgBuild.fillHex "#4f46e5"]
            (SvgPath.parse "M 30 120 A 30 20 0 0 1 90 120 A 25 18 20 0 1 125 145 L 30 145 Z")
        ]

      (* 7. Nested transforms (translate + scale + oblique rotate + scale) *)
      val docTransforms =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
          "<g transform=\"translate(20 15) scale(1.25 0.9)\">",
          "<g transform=\"translate(30 25) rotate(28) scale(1.2 0.85)\">",
          "<rect x=\"0\" y=\"0\" width=\"55\" height=\"30\" fill=\"#0284c7\"/>",
          "</g>",
          "</g>",
          "</svg>"
        ])

      (* 8. Basic shapes: rounded rect, circle, ellipse, polygon *)
      val docShapes =
        SvgBuild.doc {width = 200.0, height = 200.0} [
          SvgBuild.roundedRect [SvgBuild.fillHex "#1d4ed8"]
            {x = 12.0, y = 18.0, width = 64.0, height = 42.0, rx = 8.0, ry = 6.0},
          SvgBuild.circle [SvgBuild.fillHex "#dc2626"] {cx = 135.0, cy = 50.0, r = 24.0},
          SvgBuild.ellipse [SvgBuild.fillHex "#16a34a"] {cx = 60.0, cy = 135.0, rx = 38.0, ry = 18.0},
          SvgBuild.polygon [SvgBuild.fillHex "#9333ea"]
            [Geom2d.pt (120.0, 110.0), Geom2d.pt (180.0, 125.0), Geom2d.pt (150.0, 180.0)]
        ]

      (* 9. <marker> with SVG 1.1 orient="auto" *)
      val docMarker =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
          "<defs>",
          "<marker id=\"arr11\" viewBox=\"0 0 10 10\" refX=\"5\" refY=\"5\" markerWidth=\"6\" markerHeight=\"6\" orient=\"auto\">",
          "<path d=\"M 0 0 L 10 5 L 0 10 Z\" fill=\"#1e293b\"/>",
          "</marker>",
          "</defs>",
          "<path d=\"M 25 100 L 110 45 L 175 135\" fill=\"none\" stroke=\"#1e293b\" stroke-width=\"3\" ",
          "marker-start=\"url(#arr11)\" marker-end=\"url(#arr11)\"/>",
          "</svg>"
        ])

      (* 10. <clipPath> applied to grouped shapes *)
      val docClip =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
          "<defs>",
          "<clipPath id=\"cp1\"><rect x=\"25\" y=\"25\" width=\"130\" height=\"110\"/></clipPath>",
          "</defs>",
          "<g clip-path=\"url(#cp1)\">",
          "<circle cx=\"80\" cy=\"80\" r=\"70\" fill=\"#0ea5e9\"/>",
          "<polygon points=\"20,160 180,160 100,10\" fill=\"#f97316\" fill-opacity=\"0.7\"/>",
          "</g>",
          "</svg>"
        ])

      (* 11. <filter> with feGaussianBlur + feOffset + feMerge *)
      val docFilter =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
          "<defs>",
          "<filter id=\"sh11\" x=\"-20%\" y=\"-20%\" width=\"150%\" height=\"150%\">",
          "<feGaussianBlur in=\"SourceAlpha\" stdDeviation=\"3\" result=\"blur\"/>",
          "<feOffset in=\"blur\" dx=\"4\" dy=\"4\" result=\"off\"/>",
          "<feMerge><feMergeNode in=\"off\"/><feMergeNode in=\"SourceGraphic\"/></feMerge>",
          "</filter>",
          "</defs>",
          "<rect x=\"30\" y=\"35\" width=\"110\" height=\"75\" rx=\"8\" fill=\"#2563eb\" filter=\"url(#sh11)\"/>",
          "</svg>"
        ])

      (* 12. Combined radialGradient + pattern + polyline + line + text *)
      val docScene =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
          "<defs>",
          "<radialGradient id=\"rg1\" cx=\"0.5\" cy=\"0.5\" r=\"0.5\">",
          "<stop offset=\"0\" stop-color=\"#fef08a\"/>",
          "<stop offset=\"1\" stop-color=\"#ca8a04\"/>",
          "</radialGradient>",
          "<pattern id=\"pat1\" width=\"10\" height=\"10\" patternUnits=\"userSpaceOnUse\">",
          "<rect width=\"10\" height=\"10\" fill=\"#e2e8f0\"/>",
          "<line x1=\"0\" y1=\"10\" x2=\"10\" y2=\"0\" stroke=\"#94a3b8\" stroke-width=\"1\"/>",
          "</pattern>",
          "</defs>",
          "<rect x=\"10\" y=\"10\" width=\"180\" height=\"180\" fill=\"url(#pat1)\"/>",
          "<circle cx=\"100\" cy=\"75\" r=\"40\" fill=\"url(#rg1)\"/>",
          "<polyline points=\"20,165 65,130 120,150 180,115\" fill=\"none\" stroke=\"#0f172a\" stroke-width=\"2\"/>",
          "<text x=\"100\" y=\"188\" text-anchor=\"middle\" font-size=\"12\" fill=\"#0f172a\" lang=\"en\">Rune SVG 1.1</text>",
          "</svg>"
        ])
    in
      [{name = "oklch-alpha-downgrade", doc = docOklch, checkBounds = true},
       {name = "xlink-use", doc = docUse, checkBounds = true},
       {name = "xlink-linear-gradient", doc = docGrad, checkBounds = true},
       {name = "cubic-bezier-path", doc = docCubic, checkBounds = true},
       {name = "quadratic-bezier-path", doc = docQuad, checkBounds = true},
       {name = "elliptical-arc-path", doc = docArc, checkBounds = true},
       {name = "nested-transforms", doc = docTransforms, checkBounds = true},
       {name = "basic-shapes-polygon", doc = docShapes, checkBounds = true},
       {name = "marker-arrows", doc = docMarker, checkBounds = false},
       {name = "clippath-group", doc = docClip, checkBounds = false},
       {name = "filter-blur-offset-merge", doc = docFilter, checkBounds = false},
       {name = "radial-pattern-text-scene", doc = docScene, checkBounds = false}]
    end

  (* ---- Shared 15-case geometry corpus for Oracle 2A (librsvg) and Oracle 3 ---- *)

  fun librsvgGeometryCases () : (string * string) list =
    [("01-rect",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<rect x=\"15\" y=\"25\" width=\"70\" height=\"45\" fill=\"#2a6f97\"/></svg>"),
     ("02-rounded-rect",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<rect x=\"20\" y=\"30\" width=\"90\" height=\"50\" rx=\"12\" ry=\"8\" fill=\"#468faf\"/></svg>"),
     ("03-circle",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<circle cx=\"95\" cy=\"85\" r=\"37.5\" fill=\"#d97706\"/></svg>"),
     ("04-ellipse",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<ellipse cx=\"100\" cy=\"90\" rx=\"55\" ry=\"28\" fill=\"#059669\"/></svg>"),
     ("05-line",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<line x1=\"12\" y1=\"24\" x2=\"178\" y2=\"146\" stroke=\"#111827\" stroke-width=\"2\"/></svg>"),
     ("06-polyline",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<polyline points=\"15,150 55,40 110,120 175,30\" fill=\"none\" stroke=\"#1d4ed8\" stroke-width=\"2\"/></svg>"),
     ("07-polygon",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<polygon points=\"100,15 165,65 140,155 60,155 35,65\" fill=\"#7c3aed\"/></svg>"),
     ("08-quadratic-bezier",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<path d=\"M 15 140 Q 90 10 175 130 T 190 60\" fill=\"none\" stroke=\"#dc2626\" stroke-width=\"2\"/></svg>"),
     ("09-cubic-bezier",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<path d=\"M 10 120 C 40 10 130 180 180 40\" fill=\"none\" stroke=\"#0f766e\" stroke-width=\"2\"/></svg>"),
     ("10-rotated-arc",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<path d=\"M 30 100 A 45 25 35 0 1 150 110\" fill=\"none\" stroke=\"#4f46e5\" stroke-width=\"2\"/></svg>"),
     ("11-scaled-arc-lambda-gt-1",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<path d=\"M 20 100 A 12 8 20 0 1 160 100\" fill=\"none\" stroke=\"#be123c\" stroke-width=\"2\"/></svg>"),
     ("12-nested-transforms",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<g transform=\"translate(80 30) rotate(90) scale(1.5 0.8)\">" ^
      "<g transform=\"translate(10 15) scale(1.2 1.1)\">" ^
      "<rect x=\"0\" y=\"0\" width=\"40\" height=\"25\" fill=\"#0369a1\"/>" ^
      "<circle cx=\"55\" cy=\"18\" r=\"10\" fill=\"#f59e0b\"/>" ^
      "</g></g></svg>"),
     ("13-use-of-symbol",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<defs><symbol id=\"badge\" viewBox=\"0 0 20 20\">" ^
      "<circle cx=\"10\" cy=\"10\" r=\"8\" fill=\"#16a34a\"/></symbol></defs>" ^
      "<use href=\"#badge\" x=\"40\" y=\"50\" width=\"60\" height=\"40\"/></svg>"),
     ("14-use-of-group",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<defs><g id=\"unit\" transform=\"scale(1.5 1.5)\">" ^
      "<rect x=\"4\" y=\"6\" width=\"20\" height=\"14\" fill=\"#ea580c\"/>" ^
      "<circle cx=\"30\" cy=\"14\" r=\"6\" fill=\"#0284c7\"/></g></defs>" ^
      "<use href=\"#unit\" x=\"25\" y=\"35\"/></svg>"),
     ("15-svg2-paint-order-context-stroke",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">" ^
      "<defs><marker id=\"arr\" viewBox=\"0 0 10 10\" refX=\"5\" refY=\"5\" " ^
      "markerWidth=\"6\" markerHeight=\"6\" orient=\"auto-start-reverse\">" ^
      "<path d=\"M 0 0 L 10 5 L 0 10 Z\" fill=\"context-stroke\"/></marker></defs>" ^
      "<rect x=\"25\" y=\"30\" width=\"80\" height=\"50\" fill=\"#fde047\" stroke=\"#1e293b\" " ^
      "stroke-width=\"6\" paint-order=\"stroke fill\"/>" ^
      "<path d=\"M 30 140 L 160 140\" fill=\"none\" stroke=\"#dc2626\" stroke-width=\"3\" " ^
      "marker-start=\"url(#arr)\" marker-end=\"url(#arr)\"/></svg>")]

  (* ---- Shared pixel-equivalence pairs for Oracle 2B and Oracle 3 ---- *)

  type pixel_case = {
    name : string,
    refSvg : string,
    actualSvg : string,
    maxAllowedDelta : int
  }

  fun librsvgPixelCases () : pixel_case list =
    let
      (* 1. Svg.toString (Svg.parse src) exact round-trip (maxDelta = 0) *)
      val rtSrc1 = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
        "<rect x=\"12\" y=\"14\" width=\"75\" height=\"48\" rx=\"8\" fill=\"#1d4ed8\" fill-opacity=\"0.85\"/>",
        "<path d=\"M 20 120 a25,25-30 0150,-25 l 40 35 z\" fill=\"#dc2626\" stroke=\"#111827\" stroke-width=\"2\"/>",
        "<g transform=\"translate(135 55) rotate(25)\">",
        "<polygon points=\"0,-25 22,18 -22,18\" fill=\"#059669\"/>",
        "</g>",
        "</svg>"
      ]
      val rtOut1 = Svg.toString (Svg.parse rtSrc1)

      val rtSrc2 = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
        "<defs>",
        "<linearGradient id=\"lg\" x1=\"0\" y1=\"0\" x2=\"1\" y2=\"1\">",
        "<stop offset=\"0\" stop-color=\"#f59e0b\"/>",
        "<stop offset=\"1\" stop-color=\"#7c3aed\"/>",
        "</linearGradient>",
        "<marker id=\"m2\" viewBox=\"0 0 10 10\" refX=\"5\" refY=\"5\" markerWidth=\"6\" markerHeight=\"6\" orient=\"auto-start-reverse\">",
        "<path d=\"M 0 0 L 10 5 L 0 10 Z\" fill=\"context-stroke\"/>",
        "</marker>",
        "<filter id=\"ds\"><feDropShadow dx=\"3\" dy=\"3\" stdDeviation=\"2\" flood-color=\"#0f172a\" flood-opacity=\"0.4\"/></filter>",
        "</defs>",
        "<rect x=\"20\" y=\"20\" width=\"110\" height=\"70\" rx=\"10\" fill=\"url(#lg)\" stroke=\"#0f172a\" stroke-width=\"5\" paint-order=\"stroke fill\" filter=\"url(#ds)\"/>",
        "<path d=\"M 30 145 L 165 145\" fill=\"none\" stroke=\"#be123c\" stroke-width=\"4\" marker-start=\"url(#m2)\" marker-end=\"url(#m2)\"/>",
        "</svg>"
      ]
      val rtOut2 = Svg.toString (Svg.parse rtSrc2)

      (* 2a. inlineStylesheets on <style> + class/ID/combinator/!important (exact maxDelta = 0) *)
      val cssCombSrc = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
        "<style>",
        "rect { fill: #94a3b8; stroke: #0f172a; stroke-width: 2; }",
        "g.panel > rect.hi { fill: #e11d48; }",
        "#forced { fill: #15803d !important; }",
        "g.panel circle { fill: #2563eb; }",
        "</style>",
        "<g class=\"panel\">",
        "<rect x=\"15\" y=\"20\" width=\"50\" height=\"50\"/>",
        "<rect class=\"hi\" x=\"75\" y=\"20\" width=\"50\" height=\"50\"/>",
        "<rect id=\"forced\" class=\"hi\" style=\"fill: #0000ff\" x=\"135\" y=\"20\" width=\"50\" height=\"50\"/>",
        "<circle cx=\"100\" cy=\"135\" r=\"35\"/>",
        "</g>",
        "</svg>"
      ]
      val cssCombInlined =
        Svg.toString
          (SvgEdit.inlineStylesheets {media = CssMedia.defaultEnv, dropStyleElements = true}
            (Svg.parse cssCombSrc))

      (* 2b. inlineStylesheets resolving :root --var + combinators + classes + IDs (exact maxDelta = 0 vs concrete ref) *)
      val cssVarSrc = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
        "<style>",
        ":root { --brand: #1d4ed8; --accent: #dc2626; --ink: #111827; }",
        "g.chart > rect.bar { fill: var(--brand); stroke: var(--ink); stroke-width: 2; }",
        "#peak { fill: var(--accent); }",
        "</style>",
        "<g class=\"chart\">",
        "<rect class=\"bar\" x=\"20\" y=\"80\" width=\"40\" height=\"90\"/>",
        "<rect id=\"peak\" class=\"bar\" x=\"80\" y=\"30\" width=\"40\" height=\"140\"/>",
        "<rect class=\"bar\" x=\"140\" y=\"60\" width=\"40\" height=\"110\"/>",
        "</g>",
        "</svg>"
      ]
      val cssVarExpectedRef = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
        "<g class=\"chart\">",
        "<rect class=\"bar\" x=\"20\" y=\"80\" width=\"40\" height=\"90\" fill=\"#1d4ed8\" stroke=\"#111827\" stroke-width=\"2\"/>",
        "<rect id=\"peak\" class=\"bar\" x=\"80\" y=\"30\" width=\"40\" height=\"140\" fill=\"#dc2626\" stroke=\"#111827\" stroke-width=\"2\"/>",
        "<rect class=\"bar\" x=\"140\" y=\"60\" width=\"40\" height=\"110\" fill=\"#1d4ed8\" stroke=\"#111827\" stroke-width=\"2\"/>",
        "</g>",
        "</svg>"
      ]
      val cssVarInlined =
        Svg.toString
          (SvgEdit.inlineStylesheets {media = CssMedia.defaultEnv, dropStyleElements = true}
            (Svg.parse cssVarSrc))

      (* 3. shapesToPaths across all basic shapes (maxDelta <= 2 anti-aliasing) *)
      val shapesSrc = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
        "<rect x=\"10\" y=\"10\" width=\"50\" height=\"35\" fill=\"#2563eb\"/>",
        "<rect x=\"70\" y=\"10\" width=\"55\" height=\"35\" rx=\"10\" ry=\"8\" fill=\"#0891b2\"/>",
        "<circle cx=\"160\" cy=\"32\" r=\"20\" fill=\"#dc2626\"/>",
        "<ellipse cx=\"55\" cy=\"90\" rx=\"40\" ry=\"22\" fill=\"#16a34a\"/>",
        "<line x1=\"115\" y1=\"70\" x2=\"185\" y2=\"110\" stroke=\"#0f172a\" stroke-width=\"4\"/>",
        "<polyline points=\"15,175 55,135 95,165 135,130\" fill=\"none\" stroke=\"#d97706\" stroke-width=\"3\"/>",
        "<polygon points=\"165,125 190,175 140,175\" fill=\"#7c3aed\"/>",
        "</svg>"
      ]
      val shapesOut = Svg.toString (SvgEdit.shapesToPaths (Svg.parse shapesSrc))

      (* 4. normalizePaths {relative = false, expandShorthands = true, arcsToCubics = true} (maxDelta <= 3) *)
      val pathsSrc = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
        "<path d=\"M 15 45 h 45 v 25 c 15 -20 35 -20 50 0 s 35 20 50 0\" fill=\"none\" stroke=\"#1d4ed8\" stroke-width=\"3\"/>",
        "<path d=\"M 15 110 q 35 -35 70 0 t 70 0\" fill=\"none\" stroke=\"#059669\" stroke-width=\"3\"/>",
        "<path d=\"M 35 160 A 80 50 -15 0 0 85 155 a 70 45 20 0 1 50 -15\" fill=\"none\" stroke=\"#dc2626\" stroke-width=\"3\"/>",
        "</svg>"
      ]
      val pathsNormDoc =
        SvgEdit.normalizePaths {relative = false, expandShorthands = true, arcsToCubics = true}
          (Svg.parse pathsSrc)
      val pathsOut = Svg.toString pathsNormDoc

      (* 5. prefixIds "panelA_" across gradients, clipPaths, markers, <use>, and <style> #id (exact maxDelta = 0) *)
      val prefixSrc = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
        "<style>#hero { stroke: #0f172a; stroke-width: 3; }</style>",
        "<defs>",
        "<linearGradient id=\"g1\" x1=\"0\" y1=\"0\" x2=\"1\" y2=\"0\">",
        "<stop offset=\"0\" stop-color=\"#38bdf8\"/>",
        "<stop offset=\"1\" stop-color=\"#6366f1\"/>",
        "</linearGradient>",
        "<clipPath id=\"cp\"><rect x=\"15\" y=\"15\" width=\"120\" height=\"90\" rx=\"8\"/></clipPath>",
        "<marker id=\"dot\" viewBox=\"0 0 10 10\" refX=\"5\" refY=\"5\" markerWidth=\"6\" markerHeight=\"6\" orient=\"auto\">",
        "<circle cx=\"5\" cy=\"5\" r=\"4\" fill=\"#e11d48\"/>",
        "</marker>",
        "<g id=\"stamp\"><circle cx=\"15\" cy=\"15\" r=\"12\" fill=\"#f59e0b\"/></g>",
        "</defs>",
        "<g clip-path=\"url(#cp)\">",
        "<rect id=\"hero\" x=\"10\" y=\"10\" width=\"130\" height=\"100\" fill=\"url(#g1)\"/>",
        "</g>",
        "<path d=\"M 25 145 L 155 145\" fill=\"none\" stroke=\"#0f172a\" stroke-width=\"3\" marker-start=\"url(#dot)\" marker-end=\"url(#dot)\"/>",
        "<use href=\"#stamp\" x=\"150\" y=\"35\"/>",
        "</svg>"
      ]
      val prefixOut = Svg.toString (SvgEdit.prefixIds "panelA_" (Svg.parse prefixSrc))
    in
      [{name = "roundtrip-shapes-packed-arcs", refSvg = rtSrc1, actualSvg = rtOut1, maxAllowedDelta = 0},
       {name = "roundtrip-svg2-grad-marker-shadow", refSvg = rtSrc2, actualSvg = rtOut2, maxAllowedDelta = 0},
       {name = "inlineStylesheets-combinators-id-important", refSvg = cssCombSrc, actualSvg = cssCombInlined, maxAllowedDelta = 0},
       {name = "inlineStylesheets-css-vars", refSvg = cssVarExpectedRef, actualSvg = cssVarInlined, maxAllowedDelta = 0},
       {name = "shapesToPaths-all-7-shapes", refSvg = shapesSrc, actualSvg = shapesOut, maxAllowedDelta = 2},
       {name = "normalizePaths-shorthands-arcs-to-cubics", refSvg = pathsSrc, actualSvg = pathsOut, maxAllowedDelta = 3},
       {name = "prefixIds-panelA-grad-clip-marker-use-style", refSvg = prefixSrc, actualSvg = prefixOut, maxAllowedDelta = 0}]
    end

  (* ---- Oracle 1: Apache Batik 1.17 ---- *)

  fun batikClasspath () : string =
    let
      val base = ["/usr/share/java/batik-all.jar"]
      val extras =
        List.filter isReadable [
          "/usr/share/java/xml-apis-ext.jar",
          "/usr/share/java/xmlgraphics-commons.jar"
        ]
    in
      String.concatWith ":" (base @ extras)
    end

  fun hasBatik () : bool =
    isReadable "/usr/share/java/batik-all.jar"
    andalso isExec "/usr/bin/javac"
    andalso isExec "/usr/bin/java"

  val batikVerifierJava : string = String.concatWith "\n" [
    "import java.awt.geom.Rectangle2D;",
    "import java.io.File;",
    "import java.util.ArrayList;",
    "import java.util.List;",
    "import org.apache.batik.anim.dom.SAXSVGDocumentFactory;",
    "import org.apache.batik.bridge.BridgeContext;",
    "import org.apache.batik.bridge.DocumentLoader;",
    "import org.apache.batik.bridge.GVTBuilder;",
    "import org.apache.batik.bridge.UserAgentAdapter;",
    "import org.apache.batik.gvt.GraphicsNode;",
    "import org.apache.batik.util.XMLResourceDescriptor;",
    "import org.w3c.dom.Document;",
    "",
    "public class BatikVerifier {",
    "  public static void main(String[] args) {",
    "    System.setProperty(\"java.awt.headless\", \"true\");",
    "    String parser = XMLResourceDescriptor.getXMLParserClassName();",
    "    SAXSVGDocumentFactory factory = new SAXSVGDocumentFactory(parser);",
    "    for (int i = 0; i < args.length; i++) {",
    "      String path = args[i];",
    "      try {",
    "        final List<String> errs = new ArrayList<String>();",
    "        UserAgentAdapter ua = new UserAgentAdapter() {",
    "          public void displayError(Exception ex) { errs.add(String.valueOf(ex)); }",
    "          public void displayError(String msg) { errs.add(msg); }",
    "        };",
    "        Document doc = factory.createDocument(new File(path).toURI().toString());",
    "        DocumentLoader loader = new DocumentLoader(ua);",
    "        BridgeContext ctx = new BridgeContext(ua, loader);",
    "        ctx.setDynamicState(BridgeContext.STATIC);",
    "        GVTBuilder builder = new GVTBuilder();",
    "        GraphicsNode root = builder.build(ctx, doc);",
    "        Rectangle2D pb = root.getPrimitiveBounds();",
    "        ctx.dispose();",
    "        if (!errs.isEmpty()) {",
    "          System.out.println(\"ERR\\t\" + errs.get(0).replace('\\n', ' ').replace('\\t', ' '));",
    "        } else if (pb == null) {",
    "          System.out.println(\"ERR\\tnull-primitive-bounds\");",
    "        } else {",
    "          System.out.println(\"OK\\t\" + pb.getMinX() + \"\\t\" + pb.getMinY() + \"\\t\" + pb.getMaxX() + \"\\t\" + pb.getMaxY());",
    "        }",
    "      } catch (Throwable t) {",
    "        String m = t.getClass().getName() + \": \" + String.valueOf(t.getMessage());",
    "        System.out.println(\"ERR\\t\" + m.replace('\\n', ' ').replace('\\t', ' '));",
    "      }",
    "    }",
    "  }",
    "}",
    ""
  ]

  fun testBatikOracle () : unit =
    if not (hasBatik ()) then
      check ("batik/java/javac absent (skipped)", true)
    else
      withTempDir "rune-svg-batik" (fn dir =>
        let
          val cases = batikCases ()
          val cp = batikClasspath ()
          val javaSrc = dir ^ "/BatikVerifier.java"
          val compileErr = dir ^ "/javac.err"
          val outPath = dir ^ "/batik.out"
          val runErr = dir ^ "/java.err"
          val () = writeTextFile (javaSrc, batikVerifierJava)

          fun emitIndexed ([], _, acc) = List.rev acc
            | emitIndexed (c :: rest, idx, acc) =
                let
                  val xml = Svg.write writeCfg11 (#doc c)
                  val fpath = dir ^ "/case_" ^ Int.toString idx ^ ".svg"
                  val () = writeTextFile (fpath, xml)
                  val () =
                    check ("batik[" ^ #name c ^ "] SvgValidate.isValid Svg1_1",
                           SvgValidate.isValid Svg.Svg1_1 (#doc c))
                  val () =
                    if #name c = "oklch-alpha-downgrade" then
                      check ("batik[oklch-alpha-downgrade] splits fill-opacity & stroke-opacity with no oklch/rgba",
                             String.isSubstring "fill-opacity=" xml
                             andalso String.isSubstring "stroke-opacity=" xml
                             andalso not (String.isSubstring "oklch(" xml)
                             andalso not (String.isSubstring "rgba(" xml))
                    else if #name c = "xlink-use" orelse #name c = "xlink-linear-gradient" then
                      check ("batik[" ^ #name c ^ "] emits xmlns:xlink and xlink:href",
                             String.isSubstring "xmlns:xlink=\"http://www.w3.org/1999/xlink\"" xml
                             andalso String.isSubstring "xlink:href=" xml)
                    else ()
                in
                  emitIndexed (rest, idx + 1, (c, fpath) :: acc)
                end

          val emitted = emitIndexed (cases, 0, [])
          val javacCmd =
            "/usr/bin/javac -cp " ^ shQuote cp ^ " " ^ shQuote javaSrc ^
            " >" ^ shQuote compileErr ^ " 2>&1"
          val javacOk = OS.Process.isSuccess (OS.Process.system javacCmd)
          val () =
            check ("javac compiled BatikVerifier cleanly" ^
                   (if javacOk then "" else ": " ^ trim (readTextFile compileErr)),
                   javacOk)
        in
          if not javacOk then ()
          else
            let
              val argStr = String.concatWith " " (List.map (fn (_, p) => shQuote p) emitted)
              val runCp = dir ^ ":" ^ cp
              val javaCmd =
                "/usr/bin/java -Djava.awt.headless=true -cp " ^ shQuote runCp ^
                " BatikVerifier " ^ argStr ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote runErr
              val javaOk = OS.Process.isSuccess (OS.Process.system javaCmd)
              val lines =
                List.filter (fn l => size (trim l) > 0)
                  (String.fields (fn c => c = #"\n") (readTextFile outPath))
              val () =
                check ("java BatikVerifier ran cleanly and returned " ^ Int.toString (List.length emitted) ^ " rows",
                       javaOk andalso List.length lines = List.length emitted)
              val parsedCount = ref 0
              val boundsCount = ref 0

              fun verifyPairs ([], []) = ()
                | verifyPairs ((c : batik_case, _) :: cs, line :: ls) =
                    (case String.fields (fn ch => ch = #"\t") line of
                       ["OK", x0s, y0s, x1s, y1s] =>
                         (case (parseRealAscii x0s, parseRealAscii y0s, parseRealAscii x1s, parseRealAscii y1s) of
                            (SOME bx0, SOME by0, SOME bx1, SOME by1) =>
                              let
                                val finiteOk =
                                  Real.isFinite bx0 andalso Real.isFinite by0
                                  andalso Real.isFinite bx1 andalso Real.isFinite by1
                              in
                                parsedCount := !parsedCount + 1;
                                check ("batik[" ^ #name c ^ "] parsed + built GVT with finite bounds", finiteOk);
                                if #checkBounds c then
                                  (boundsCount := !boundsCount + 1;
                                   case SvgEdit.bounds (#doc c) of
                                     Geom2d.EmptyBox =>
                                       check ("batik[" ^ #name c ^ "] SvgEdit.bounds non-empty", false)
                                   | Geom2d.Box rb =>
                                       let
                                         val ok =
                                           approx (0.1, #minX rb, bx0)
                                           andalso approx (0.1, #minY rb, by0)
                                           andalso approx (0.1, #maxX rb, bx1)
                                           andalso approx (0.1, #maxY rb, by1)
                                       in
                                         check ("batik[" ^ #name c ^ "] getPrimitiveBounds matches SvgEdit.bounds <= 0.1px" ^
                                                (if ok then ""
                                                 else " (rune=" ^ fmtBox (#minX rb, #minY rb, #maxX rb, #maxY rb) ^
                                                      " batik=" ^ fmtBox (bx0, by0, bx1, by1) ^ ")"),
                                                ok)
                                       end)
                                else ()
                              end
                          | _ => check ("batik[" ^ #name c ^ "] parse numeric bounds: " ^ line, false))
                     | _ => check ("batik[" ^ #name c ^ "] GVT build failed: " ^ line, false);
                     verifyPairs (cs, ls))
                | verifyPairs _ = ()

              val () = if javaOk andalso List.length lines = List.length emitted then verifyPairs (emitted, lines) else ()
            in
              print ("INFO oracle-batik: " ^ Int.toString (!parsedCount) ^ "/" ^
                     Int.toString (List.length emitted) ^ " Svg1_1 docs GVT-verified, " ^
                     Int.toString (!boundsCount) ^ " primitive-bounds compared (<= 0.1 px)\n")
            end
        end)

  (* ---- Oracle 2: GNOME Rust librsvg 2.58.0 + Cairo ---- *)

  fun hasLibrsvgCairo () : bool =
    if not (isExec "/usr/bin/python3") then false
    else
      OS.Process.isSuccess
        (OS.Process.system
          "/usr/bin/python3 -c 'import ctypes; ctypes.CDLL(\"librsvg-2.so.2\"); ctypes.CDLL(\"libcairo.so.2\")' >/dev/null 2>&1")

  val librsvgGeomPy : string = String.concatWith "\n" [
    "import ctypes, sys",
    "",
    "class RsvgRectangle(ctypes.Structure):",
    "  _fields_ = [('x', ctypes.c_double), ('y', ctypes.c_double),",
    "              ('width', ctypes.c_double), ('height', ctypes.c_double)]",
    "",
    "rsvg = ctypes.CDLL('librsvg-2.so.2')",
    "gobj = ctypes.CDLL('libgobject-2.0.so.0')",
    "rsvg.rsvg_handle_new_from_data.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_void_p)]",
    "rsvg.rsvg_handle_new_from_data.restype = ctypes.c_void_p",
    "rsvg.rsvg_handle_set_dpi.argtypes = [ctypes.c_void_p, ctypes.c_double]",
    "rsvg.rsvg_handle_get_geometry_for_layer.argtypes = [",
    "  ctypes.c_void_p, ctypes.c_char_p, ctypes.POINTER(RsvgRectangle),",
    "  ctypes.POINTER(RsvgRectangle), ctypes.POINTER(RsvgRectangle), ctypes.POINTER(ctypes.c_void_p)",
    "]",
    "rsvg.rsvg_handle_get_geometry_for_layer.restype = ctypes.c_int",
    "gobj.g_object_unref.argtypes = [ctypes.c_void_p]",
    "",
    "out_lines = []",
    "for path in sys.argv[2:]:",
    "  with open(path, 'rb') as f:",
    "    data = f.read()",
    "  err = ctypes.c_void_p()",
    "  h = rsvg.rsvg_handle_new_from_data(data, len(data), ctypes.byref(err))",
    "  if not h:",
    "    out_lines.append('ERR\\tnull-handle')",
    "    continue",
    "  rsvg.rsvg_handle_set_dpi(h, 96.0)",
    "  vp = RsvgRectangle(0.0, 0.0, 200.0, 200.0)",
    "  ink = RsvgRectangle()",
    "  log = RsvgRectangle()",
    "  ok = rsvg.rsvg_handle_get_geometry_for_layer(h, None, ctypes.byref(vp), ctypes.byref(ink), ctypes.byref(log), ctypes.byref(err))",
    "  gobj.g_object_unref(h)",
    "  if not ok:",
    "    out_lines.append('ERR\\tgeometry-failed')",
    "  else:",
    "    out_lines.append(f'OK\\t{log.x:.9f}\\t{log.y:.9f}\\t{log.x + log.width:.9f}\\t{log.y + log.height:.9f}')",
    "with open(sys.argv[1], 'w', encoding='utf-8') as of:",
    "  of.write('\\n'.join(out_lines) + '\\n')",
    ""
  ]

  val librsvgPixelPy : string = String.concatWith "\n" [
    "import ctypes, sys",
    "",
    "class RsvgRectangle(ctypes.Structure):",
    "  _fields_ = [('x', ctypes.c_double), ('y', ctypes.c_double),",
    "              ('width', ctypes.c_double), ('height', ctypes.c_double)]",
    "",
    "rsvg = ctypes.CDLL('librsvg-2.so.2')",
    "cairo = ctypes.CDLL('libcairo.so.2')",
    "gobj = ctypes.CDLL('libgobject-2.0.so.0')",
    "rsvg.rsvg_handle_new_from_data.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_void_p)]",
    "rsvg.rsvg_handle_new_from_data.restype = ctypes.c_void_p",
    "rsvg.rsvg_handle_set_dpi.argtypes = [ctypes.c_void_p, ctypes.c_double]",
    "rsvg.rsvg_handle_render_document.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(RsvgRectangle), ctypes.POINTER(ctypes.c_void_p)]",
    "rsvg.rsvg_handle_render_document.restype = ctypes.c_int",
    "cairo.cairo_image_surface_create.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_int]",
    "cairo.cairo_image_surface_create.restype = ctypes.c_void_p",
    "cairo.cairo_create.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_create.restype = ctypes.c_void_p",
    "cairo.cairo_surface_flush.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_image_surface_get_data.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_image_surface_get_data.restype = ctypes.c_void_p",
    "cairo.cairo_image_surface_get_stride.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_image_surface_get_stride.restype = ctypes.c_int",
    "cairo.cairo_destroy.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_surface_destroy.argtypes = [ctypes.c_void_p]",
    "gobj.g_object_unref.argtypes = [ctypes.c_void_p]",
    "",
    "def render(path):",
    "  with open(path, 'rb') as f:",
    "    data = f.read()",
    "  err = ctypes.c_void_p()",
    "  h = rsvg.rsvg_handle_new_from_data(data, len(data), ctypes.byref(err))",
    "  if not h:",
    "    return None",
    "  rsvg.rsvg_handle_set_dpi(h, 96.0)",
    "  surf = cairo.cairo_image_surface_create(0, 200, 200)",
    "  cr = cairo.cairo_create(surf)",
    "  vp = RsvgRectangle(0.0, 0.0, 200.0, 200.0)",
    "  ok = rsvg.rsvg_handle_render_document(h, cr, ctypes.byref(vp), ctypes.byref(err))",
    "  cairo.cairo_surface_flush(surf)",
    "  ptr = cairo.cairo_image_surface_get_data(surf)",
    "  stride = cairo.cairo_image_surface_get_stride(surf)",
    "  buf = ctypes.string_at(ptr, stride * 200) if ok else None",
    "  cairo.cairo_destroy(cr)",
    "  cairo.cairo_surface_destroy(surf)",
    "  gobj.g_object_unref(h)",
    "  return buf",
    "",
    "out_lines = []",
    "with open(sys.argv[1], 'r', encoding='utf-8') as mf:",
    "  for raw in mf:",
    "    line = raw.rstrip('\\r\\n')",
    "    if not line:",
    "      continue",
    "    name, p1, p2 = line.split('\\t')",
    "    b1 = render(p1)",
    "    b2 = render(p2)",
    "    if b1 is None or b2 is None:",
    "      out_lines.append(name + '\\tERR\\trender-failed')",
    "      continue",
    "    nz1 = sum(1 for x in b1 if x != 0)",
    "    nz2 = sum(1 for x in b2 if x != 0)",
    "    max_d = 0 if b1 == b2 else max(abs(x - y) for x, y in zip(b1, b2))",
    "    out_lines.append(f'{name}\\tOK\\t{max_d}\\t{nz1}\\t{nz2}')",
    "with open(sys.argv[2], 'w', encoding='utf-8') as of:",
    "  of.write('\\n'.join(out_lines) + '\\n')",
    ""
  ]

  fun testLibrsvgGeometryOracle () : unit =
    if not (hasLibrsvgCairo ()) then
      check ("librsvg/python3 absent (skipped)", true)
    else
      withTempDir "rune-svg-rsvg-geom" (fn dir =>
        let
          val cases = librsvgGeometryCases ()
          val scriptPath = dir ^ "/geom.py"
          val outPath = dir ^ "/geom.out"
          val () = writeTextFile (scriptPath, librsvgGeomPy)

          fun writeCases ([], _, acc) = List.rev acc
            | writeCases ((nm, src) :: rest, idx, acc) =
                let
                  val doc = Svg.parse src
                  val fpath = dir ^ "/g_" ^ Int.toString idx ^ ".svg"
                  val () = writeTextFile (fpath, src)
                in
                  writeCases (rest, idx + 1, (nm, doc, fpath) :: acc)
                end

          val written = writeCases (cases, 0, [])
          val argsStr = String.concatWith " " (List.map (fn (_, _, p) => shQuote p) written)
          val cmd =
            "/usr/bin/python3 " ^ shQuote scriptPath ^ " " ^ shQuote outPath ^ " " ^ argsStr ^ " >/dev/null 2>&1"
          val okRun = OS.Process.isSuccess (OS.Process.system cmd)
          val lines =
            List.filter (fn l => size (trim l) > 0)
              (String.fields (fn c => c = #"\n") (readTextFile outPath))
          val () =
            check ("librsvg geometry helper ran cleanly for all " ^ Int.toString (List.length written) ^ " SVGs",
                   okRun andalso List.length lines = List.length written)

          val checkedN = ref 0
          fun compareAll ([], []) = ()
            | compareAll ((nm, doc, _) :: cs, line :: ls) =
                (case String.fields (fn c => c = #"\t") line of
                   ["OK", x0s, y0s, x1s, y1s] =>
                     (case (parseRealAscii x0s, parseRealAscii y0s, parseRealAscii x1s, parseRealAscii y1s) of
                        (SOME lx0, SOME ly0, SOME lx1, SOME ly1) =>
                          (checkedN := !checkedN + 1;
                           case SvgEdit.bounds doc of
                             Geom2d.EmptyBox =>
                               check ("librsvg-geom[" ^ nm ^ "] SvgEdit.bounds non-empty", false)
                           | Geom2d.Box rb =>
                               let
                                 val ok =
                                   approx (0.15, #minX rb, lx0)
                                   andalso approx (0.15, #minY rb, ly0)
                                   andalso approx (0.15, #maxX rb, lx1)
                                   andalso approx (0.15, #maxY rb, ly1)
                               in
                                 check ("librsvg-geom[" ^ nm ^ "] SvgEdit.bounds matches librsvg <= 0.15px" ^
                                        (if ok then ""
                                         else " (rune=" ^ fmtBox (#minX rb, #minY rb, #maxX rb, #maxY rb) ^
                                              " librsvg=" ^ fmtBox (lx0, ly0, lx1, ly1) ^ ")"),
                                        ok)
                               end)
                      | _ => check ("librsvg-geom[" ^ nm ^ "] numeric parse failed: " ^ line, false))
                 | _ => check ("librsvg-geom[" ^ nm ^ "] librsvg returned error: " ^ line, false);
                 compareAll (cs, ls))
            | compareAll _ = ()

          val () = if okRun andalso List.length lines = List.length written then compareAll (written, lines) else ()
        in
          print ("INFO oracle-librsvg-geom: " ^ Int.toString (!checkedN) ^ "/" ^
                 Int.toString (List.length written) ^ " SVG bounds matched librsvg (<= 0.15 px)\n")
        end)

  fun testLibrsvgPixelOracle () : unit =
    if not (hasLibrsvgCairo ()) then
      check ("librsvg/cairo/python3 absent (skipped)", true)
    else
      withTempDir "rune-svg-rsvg-px" (fn dir =>
        let
          val cases = librsvgPixelCases ()
          val scriptPath = dir ^ "/pixels.py"
          val manifestPath = dir ^ "/manifest.tsv"
          val outPath = dir ^ "/pixels.out"
          val () = writeTextFile (scriptPath, librsvgPixelPy)

          fun emitPairs ([], _, acc) = List.rev acc
            | emitPairs (c :: rest, idx, acc) =
                let
                  val p1 = dir ^ "/ref_" ^ Int.toString idx ^ ".svg"
                  val p2 = dir ^ "/act_" ^ Int.toString idx ^ ".svg"
                  val () = writeTextFile (p1, #refSvg c)
                  val () = writeTextFile (p2, #actualSvg c)
                  val () =
                    if String.isPrefix "inlineStylesheets-" (#name c) then
                      check ("librsvg-px[" ^ #name c ^ "] drops <style> elements",
                             not (String.isSubstring "<style" (#actualSvg c)))
                    else if String.isPrefix "shapesToPaths-" (#name c) then
                      check ("librsvg-px[" ^ #name c ^ "] converts all shapes to <path>",
                             not (String.isSubstring "<rect" (#actualSvg c))
                             andalso not (String.isSubstring "<circle" (#actualSvg c))
                             andalso not (String.isSubstring "<ellipse" (#actualSvg c))
                             andalso not (String.isSubstring "<line" (#actualSvg c))
                             andalso not (String.isSubstring "<polyline" (#actualSvg c))
                             andalso not (String.isSubstring "<polygon" (#actualSvg c)))
                    else if String.isPrefix "normalizePaths-" (#name c) then
                      check ("librsvg-px[" ^ #name c ^ "] removes all arcs and shorthands",
                             not (String.isSubstring " A " (#actualSvg c))
                             andalso not (String.isSubstring " a " (#actualSvg c))
                             andalso not (String.isSubstring " s " (#actualSvg c))
                             andalso not (String.isSubstring " t " (#actualSvg c)))
                    else if String.isPrefix "prefixIds-" (#name c) then
                      check ("librsvg-px[" ^ #name c ^ "] rewrites IDs with panelA_",
                             String.isSubstring "panelA_g1" (#actualSvg c)
                             andalso String.isSubstring "panelA_cp" (#actualSvg c)
                             andalso String.isSubstring "panelA_dot" (#actualSvg c)
                             andalso String.isSubstring "panelA_stamp" (#actualSvg c)
                             andalso String.isSubstring "#panelA_hero" (#actualSvg c))
                    else ()
                in
                  emitPairs (rest, idx + 1, (#name c ^ "\t" ^ p1 ^ "\t" ^ p2) :: acc)
                end

          val manifestLines = emitPairs (cases, 0, [])
          val () = writeTextFile (manifestPath, String.concatWith "\n" manifestLines ^ "\n")
          val cmd =
            "/usr/bin/python3 " ^ shQuote scriptPath ^ " " ^ shQuote manifestPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1"
          val okRun = OS.Process.isSuccess (OS.Process.system cmd)
          val lines =
            List.filter (fn l => size (trim l) > 0)
              (String.fields (fn c => c = #"\n") (readTextFile outPath))
          val () =
            check ("librsvg Cairo pixel oracle ran cleanly for all " ^ Int.toString (List.length cases) ^ " pairs",
                   okRun andalso List.length lines = List.length cases)

          val checkedN = ref 0
          val exactN = ref 0
          fun verifyAll ([], []) = ()
            | verifyAll (c :: cs, line :: ls) =
                (case String.fields (fn ch => ch = #"\t") line of
                   [_, "OK", maxDs, nz1s, nz2s] =>
                     (case (Int.fromString maxDs, Int.fromString nz1s, Int.fromString nz2s) of
                        (SOME maxD, SOME nz1, SOME nz2) =>
                          (checkedN := !checkedN + 1;
                           if maxD = 0 then exactN := !exactN + 1 else ();
                           check ("librsvg-px[" ^ #name c ^ "] non-empty render (nz1=" ^
                                  Int.toString nz1 ^ ", nz2=" ^ Int.toString nz2 ^ ")",
                                  nz1 > 0 andalso nz2 > 0);
                           check ("librsvg-px[" ^ #name c ^ "] Cairo ARGB32 maxDelta=" ^
                                  Int.toString maxD ^ " <= " ^ Int.toString (#maxAllowedDelta c),
                                  maxD <= #maxAllowedDelta c))
                      | _ => check ("librsvg-px[" ^ #name c ^ "] parse result failed: " ^ line, false))
                 | _ => check ("librsvg-px[" ^ #name c ^ "] render error: " ^ line, false);
                 verifyAll (cs, ls))
            | verifyAll _ = ()

          val () = if okRun andalso List.length lines = List.length cases then verifyAll (cases, lines) else ()
        in
          print ("INFO oracle-librsvg-pixels: " ^ Int.toString (!checkedN) ^ "/" ^
                 Int.toString (List.length cases) ^ " Cairo 200x200 ARGB32 pairs verified (" ^
                 Int.toString (!exactN) ^ " exact maxDelta=0)\n")
        end)

  (* ---- Oracle 3: /usr/bin/xmllint well-formedness & /bin/gzip -t .svgz ---- *)

  fun gzipBin () : string option =
    if isExec "/bin/gzip" then SOME "/bin/gzip"
    else if isExec "/usr/bin/gzip" then SOME "/usr/bin/gzip"
    else NONE

  fun testXmllintAndGzipOracle () : unit =
    let
      val hasLint = isExec "/usr/bin/xmllint"
      val gzOpt = gzipBin ()
    in
      if not hasLint andalso not (Option.isSome gzOpt) then
        check ("xmllint and gzip absent (skipped)", true)
      else
        withTempDir "rune-svg-xmllint" (fn dir =>
          let
            val bCases = batikCases ()
            val gCases = librsvgGeometryCases ()
            val pCases = librsvgPixelCases ()

            (* Collect all emitted Svg1_1 and Svg2 XML documents *)
            val docs11 =
              List.map (fn c => ("svg11-" ^ #name c, Svg.write writeCfg11 (#doc c))) bCases
            val docs2Geom =
              List.map (fn (nm, src) => ("svg2-geom-" ^ nm, Svg.write writeCfg2 (Svg.parse src))) gCases
            val docs2Px =
              List.map (fn c => ("svg2-px-" ^ #name c, #actualSvg c)) pCases
            val docsPretty =
              [("svg2-pretty-scene", Svg.pretty 80 (#doc (List.last bCases))),
               ("svg11-pretty-oklch",
                Svg.write {profile = Svg.Svg1_1, precision = 6, writeXmlDecl = true,
                           pretty = true, prettyWidth = 80, compactPaths = false,
                           gzipLevel = Deflate.Default}
                  (#doc (List.hd bCases)))]
            val allXmlDocs = docs11 @ docs2Geom @ docs2Px @ docsPretty

            val xmlPassed = ref 0
            val () =
              if not hasLint then
                check ("xmllint absent (skipped)", true)
              else
                let
                  fun checkEach ([], _) = ()
                    | checkEach ((nm, xml) :: rest, idx) =
                        let
                          val fpath = dir ^ "/doc_" ^ Int.toString idx ^ ".svg"
                          val () = writeTextFile (fpath, xml)
                          val ok =
                            OS.Process.isSuccess
                              (OS.Process.system ("/usr/bin/xmllint --noout " ^ shQuote fpath ^ " >/dev/null 2>&1"))
                        in
                          if ok then xmlPassed := !xmlPassed + 1 else ();
                          check ("xmllint well-formed [" ^ nm ^ "]", ok);
                          checkEach (rest, idx + 1)
                        end
                in
                  checkEach (allXmlDocs, 0)
                end

            val gzPassed = ref 0
            val () =
              case gzOpt of
                NONE => check ("gzip absent (skipped)", true)
              | SOME gzBin =>
                  let
                    val levels = [
                      ("store", Deflate.Store),
                      ("fast", Deflate.Fast),
                      ("default", Deflate.Default),
                      ("best", Deflate.Best)
                    ]
                    val sampleDocs = [
                      ("svg2-scene", Svg.Svg2, #doc (List.last bCases)),
                      ("svg11-oklch", Svg.Svg1_1, #doc (List.hd bCases))
                    ]
                    fun checkPair ((dName, prof, doc), (lName, lvl)) =
                      let
                        val cfg : Svg.write_config = {
                          profile = prof,
                          precision = 6,
                          writeXmlDecl = true,
                          pretty = false,
                          prettyWidth = 80,
                          compactPaths = false,
                          gzipLevel = lvl
                        }
                        val expectedXml = Svg.write cfg doc
                        val gzBytes = Svg.toSvgz cfg doc
                        val gzPath = dir ^ "/" ^ dName ^ "_" ^ lName ^ ".svgz"
                        val outPath = dir ^ "/" ^ dName ^ "_" ^ lName ^ ".out"
                        val () = writeBytesFile (gzPath, gzBytes)
                        val testOk =
                          OS.Process.isSuccess
                            (OS.Process.system (shQuote gzBin ^ " -t " ^ shQuote gzPath ^ " >/dev/null 2>&1"))
                        val decOk =
                          OS.Process.isSuccess
                            (OS.Process.system (shQuote gzBin ^ " -dc " ^ shQuote gzPath ^ " >" ^ shQuote outPath ^ " 2>/dev/null"))
                        val matches =
                          decOk andalso Byte.bytesToString (readBytesFile outPath) = expectedXml
                      in
                        if testOk andalso matches then gzPassed := !gzPassed + 1 else ();
                        check ("gzip -t & -dc [" ^ dName ^ "/" ^ lName ^ "] exact match", testOk andalso matches)
                      end
                  in
                    List.app (fn d => List.app (fn l => checkPair (d, l)) levels) sampleDocs
                  end
          in
            print ("INFO oracle-xmllint-gzip: " ^ Int.toString (!xmlPassed) ^ "/" ^
                   Int.toString (List.length allXmlDocs) ^ " XML docs well-formed, " ^
                   Int.toString (!gzPassed) ^ "/8 .svgz streams verified via gzip -t/-dc\n")
          end)
    end

  val tests =
    Test.describe "svg/diff-oracles"
      [Test.requires ["batik", "java", "javac"] (Test.it "apache-batik-1.17" testBatikOracle),
       Test.requires ["python3", "librsvg"] (Test.it "librsvg-2.58-geometry" testLibrsvgGeometryOracle),
       Test.requires ["python3", "librsvg", "cairo"] (Test.it "librsvg-2.58-cairo-pixels" testLibrsvgPixelOracle),
       Test.requires ["xmllint", "gzip"] (Test.it "xmllint-and-gzip-svgz" testXmllintAndGzipOracle)]
end

structure SvgDiffOraclesMain = Main (struct val name = "svg-diff-oracles" val tests = SvgDiffOracles.tests end)
val () = SvgDiffOraclesMain.main ()

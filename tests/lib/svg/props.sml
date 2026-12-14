(* libraries: test/unit test/property random unicode encoding uri pretty compress xml xlink color geom2d css *)
(* M9 QuickCheck property laws for lib/svg:
   1. Svg.parse (Svg.toString doc), Svg.pretty, and Svg.toSvgz round-trip + no '~' law.
   2. SvgEdit.prefixIds zero dangling refs + disjointness across composed docs law.
   3. Svg1_1 serialized output passes SvgValidate.isValid Svg.Svg1_1 law.
   4. SvgEdit.flattenTransforms preserves exact SvgEdit.bounds law.
   5. <use> exponential DAG bomb stopped in O(1) time (bounded by maxUseExpansion). *)
structure SvgPropsTests =
struct
  fun hasTilde (s : string) : bool =
    let
      val n = String.size s
      fun go i = i < n andalso (String.sub (s, i) = #"~" orelse go (i + 1))
    in
      go 0
    end

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun bboxApproxEq (eps : real) (a : Geom2d.bbox, b : Geom2d.bbox) : bool =
    case (a, b) of
      (Geom2d.EmptyBox, Geom2d.EmptyBox) => true
    | (Geom2d.Box x, Geom2d.Box y) =>
        approx (eps, #minX x, #minX y)
        andalso approx (eps, #minY x, #minY y)
        andalso approx (eps, #maxX x, #maxX y)
        andalso approx (eps, #maxY x, #maxY y)
    | _ => false

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 60,
        maxDiscards = cases * 5,
        maxShrinks = 500,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  (* ---- Generators for valid random SVG documents ---- *)

  val genCoord : real Gen.gen =
    Gen.map (fn n => Real.fromInt n * 0.5) (Gen.intRange (~200, 200))

  val genPosDim : real Gen.gen =
    Gen.map (fn n => Real.fromInt n * 0.5) (Gen.intRange (2, 160))

  val genColor : Color.t Gen.gen =
    Gen.map
      (fn (r, g, b) => Color.fromRgb8 (r, g, b))
      (Gen.triple (Gen.intRange (0, 255), Gen.intRange (0, 255), Gen.intRange (0, 255)))

  val genTranslucentColor : Color.t Gen.gen =
    Gen.map2
      (fn (col, aInt) => Color.withAlpha (Real.fromInt aInt / 10.0) col)
      (genColor, Gen.intRange (2, 10))

  fun genShapeNode (idx : int) : Svg.node Gen.gen =
    Gen.bind (Gen.intRange (0, 4)) (fn kind =>
      Gen.bind genTranslucentColor (fn col =>
        let val idMod = SvgBuild.id ("s" ^ Int.toString idx)
        in
          case kind of
            0 =>
              Gen.map2
                (fn ((x, y), (w, h)) =>
                  SvgBuild.rect [idMod, SvgBuild.fillColor col] {x = x, y = y, width = w, height = h})
                (Gen.pair (genCoord, genCoord), Gen.pair (genPosDim, genPosDim))
          | 1 =>
              Gen.map2
                (fn ((cx, cy), r) =>
                  SvgBuild.circle [idMod, SvgBuild.fillColor col] {cx = cx, cy = cy, r = r})
                (Gen.pair (genCoord, genCoord), genPosDim)
          | 2 =>
              Gen.map2
                (fn ((cx, cy), (rx, ry)) =>
                  SvgBuild.ellipse [idMod, SvgBuild.fillColor col] {cx = cx, cy = cy, rx = rx, ry = ry})
                (Gen.pair (genCoord, genCoord), Gen.pair (genPosDim, genPosDim))
          | 3 =>
              Gen.map2
                (fn ((x1, y1), (x2, y2)) =>
                  SvgBuild.line [idMod, SvgBuild.strokeColor col, SvgBuild.strokeWidth 1.5]
                    {x1 = x1, y1 = y1, x2 = x2, y2 = y2})
                (Gen.pair (genCoord, genCoord), Gen.pair (genCoord, genCoord))
          | _ =>
              Gen.map2
                (fn ((x, y), (dx, dy)) =>
                  SvgBuild.path [idMod, SvgBuild.fillColor col]
                    [SvgPath.MoveTo {rel = false, pt = Geom2d.pt (x, y)},
                     SvgPath.LineTo {rel = false, pt = Geom2d.pt (x + dx, y)},
                     SvgPath.LineTo {rel = false, pt = Geom2d.pt (x + dx, y + dy)},
                     SvgPath.ClosePath])
                (Gen.pair (genCoord, genCoord), Gen.pair (genPosDim, genPosDim))
        end))

  fun genNodeList (n : int) : Svg.node list Gen.gen =
    let
      fun go i =
        if i >= n then Gen.return []
        else Gen.map2 (fn (h, t) => h :: t) (genShapeNode i, go (i + 1))
    in
      go 0
    end

  val genValidDoc : Svg.document Gen.gen =
    Gen.bind (Gen.intRange (1, 6)) (fn n =>
      Gen.bind (genNodeList n) (fn shapes =>
        Gen.map2
          (fn (c1, c2) =>
            let
              val (gradPaint, b1) =
                SvgBuild.addLinearGradient {
                  x1 = 0.0, y1 = 0.0, x2 = 1.0, y2 = 0.0,
                  stops = [(0.0, c1), (1.0, c2)]
                } SvgBuild.emptyDefs
              val (clipId, b2) =
                SvgBuild.addClipRect {x = ~200.0, y = ~200.0, width = 400.0, height = 400.0} b1
              val styled =
                SvgBuild.g [SvgBuild.id "grp", SvgBuild.clipPath clipId]
                  (SvgBuild.rect [SvgBuild.id "bg", SvgBuild.fill gradPaint]
                    {x = 0.0, y = 0.0, width = 50.0, height = 30.0}
                   :: shapes)
              val css = SvgBuild.styleSheet "#bg { opacity: 0.9; }"
            in
              SvgBuild.buildDoc
                {width = SOME 200.0, height = SOME 200.0,
                 viewBox = {minX = ~100.0, minY = ~100.0, width = 200.0, height = 200.0}}
                b2 [css, styled]
            end)
          (genColor, genColor)))

  (* ---- 1. Svg.toString / Svg.pretty / Svg.toSvgz round-trip + no-tilde ---- *)

  fun lawCodecRoundTrip () =
    runProp ("svg-toString-pretty-svgz-roundtrip", 100,
      Prop.forAllGen (genValidDoc, fn d => Svg.toString d) (fn doc =>
        let
          val compact = Svg.toString doc
          val prettyStr = Svg.pretty 72 doc
          val svgz = Svg.toSvgz Svg.defaultWriteConfig doc
          val rtCompact = Svg.parse compact
          val rtPretty = Svg.parse prettyStr
          val rtSvgz = Svg.parseBytes Svg.defaultParseConfig svgz
          val b0 = SvgEdit.bounds doc
          val bc = SvgEdit.bounds rtCompact
          val bp = SvgEdit.bounds rtPretty
          val bg = SvgEdit.bounds rtSvgz
        in
          Prop.holds (
            not (hasTilde compact)
            andalso not (hasTilde prettyStr)
            andalso Gzip.isGzip svgz
            andalso List.length (#children (#root rtCompact)) = List.length (#children (#root doc))
            andalso List.length (#children (#root rtPretty)) = List.length (#children (#root doc))
            andalso List.length (#children (#root rtSvgz)) = List.length (#children (#root doc))
            andalso bboxApproxEq 1.0e~4 (b0, bc)
            andalso bboxApproxEq 1.0e~4 (b0, bp)
            andalso bboxApproxEq 1.0e~4 (b0, bg))
        end))

  (* ---- 2. prefixIds zero dangling refs + disjointness across composed docs ---- *)

  fun collectAllIds (doc : Svg.document) : string list =
    let
      fun walk (n : Svg.node, acc : string list) : string list =
        let
          val acc1 =
            case n of
              Svg.SvgEl r => (case #id (#common r) of SOME s => s :: acc | NONE => acc)
            | Svg.Group r => (case #id (#common r) of SOME s => s :: acc | NONE => acc)
            | Svg.Defs r => (case #id (#common r) of SOME s => s :: acc | NONE => acc)
            | Svg.Symbol r => (case #id (#common r) of SOME s => s :: acc | NONE => acc)
            | Svg.Use r => (case #id (#common r) of SOME s => s :: acc | NONE => acc)
            | Svg.Shape r => (case #id (#common r) of SOME s => s :: acc | NONE => acc)
            | Svg.LinearGradient r => (case #id (#common r) of SOME s => s :: acc | NONE => acc)
            | Svg.RadialGradient r => (case #id (#common r) of SOME s => s :: acc | NONE => acc)
            | Svg.ClipPath r => (case #id (#common r) of SOME s => s :: acc | NONE => acc)
            | Svg.Marker r => (case #id (#common r) of SOME s => s :: acc | NONE => acc)
            | Svg.Filter r => (case #id (#common r) of SOME s => s :: acc | NONE => acc)
            | _ => acc
          val kids =
            case n of
              Svg.Group r => #children r
            | Svg.Defs r => #children r
            | Svg.ClipPath r => #children r
            | Svg.SvgEl r => #children r
            | _ => []
        in
          List.foldl walk acc1 kids
        end
    in
      List.foldl walk [] (#children (#root doc))
    end

  fun lawPrefixIdsComposition () =
    runProp ("prefixIds-disjoint-and-valid-composition", 80,
      Prop.forAllGen (genValidDoc, fn _ => "<svg>") (fn doc =>
        let
          val dA = SvgEdit.prefixIds "figA_" doc
          val dB = SvgEdit.prefixIds "figB_" doc
          val idsA = collectAllIds dA
          val idsB = collectAllIds dB
          val disjoint =
            List.all (fn a => not (List.exists (fn b => a = b) idsB)) idsA
          val combined =
            SvgBuild.doc {width = 400.0, height = 200.0}
              (#children (#root dA) @ #children (#root dB))
          val rtCombined = Svg.parse (Svg.toString combined)
        in
          Prop.holds (
            not (List.null idsA)
            andalso disjoint
            andalso SvgValidate.isValid Svg.Svg2 dA
            andalso SvgValidate.isValid Svg.Svg2 dB
            andalso SvgValidate.isValid Svg.Svg2 combined
            andalso SvgValidate.isValid Svg.Svg2 rtCombined)
        end))

  (* ---- 3. Svg1_1 serialized output passes SvgValidate.isValid Svg.Svg1_1 ---- *)

  fun lawSvg11ValidOutput () =
    runProp ("svg11-serialized-output-isValid", 80,
      Prop.forAllGen (genValidDoc, fn _ => "<svg11>") (fn doc =>
        let
          val cfg11 : Svg.write_config = {
            profile = Svg.Svg1_1,
            precision = 5,
            writeXmlDecl = false,
            pretty = false,
            prettyWidth = 80,
            compactPaths = false,
            gzipLevel = Deflate.Default
          }
          val out11 = Svg.write cfg11 doc
          val parsed11 = Svg.parse out11
        in
          Prop.holds (
            String.isSubstring "version=\"1.1\"" out11
            andalso #profile parsed11 = Svg.Svg1_1
            andalso SvgValidate.isValid Svg.Svg1_1 parsed11)
        end))

  (* ---- 4. flattenTransforms preserves exact analytical bounds ---- *)

  val genTransformDoc : Svg.document Gen.gen =
    Gen.map2
      (fn ((tx, ty), (ang, (cx, cy, r))) =>
        SvgBuild.doc {width = 200.0, height = 200.0} [
          SvgBuild.g [SvgBuild.translate (tx, ty), SvgBuild.rotate ang] [
            SvgBuild.rect [SvgBuild.fillColor Color.black] {x = 0.0, y = 0.0, width = 20.0, height = 10.0},
            SvgBuild.circle [SvgBuild.fillColor Color.white] {cx = cx, cy = cy, r = r}
          ]
        ])
      (Gen.pair (genCoord, genCoord),
       Gen.pair (Gen.map Real.fromInt (Gen.intRange (~180, 180)),
                 Gen.triple (genCoord, genCoord, genPosDim)))

  fun lawFlattenPreservesBounds () =
    runProp ("flattenTransforms-preserves-bounds", 80,
      Prop.forAllGen (genTransformDoc, fn _ => "<transformed>") (fn doc =>
        let
          val flat = SvgEdit.flattenTransforms doc
          val b0 = SvgEdit.bounds doc
          val b1 = SvgEdit.bounds flat
          val groupCleared =
            case #children (#root flat) of
              [Svg.Group {common, ...}] => List.null (#transform common)
            | _ => false
        in
          Prop.holds (groupCleared andalso bboxApproxEq 1.0e~4 (b0, b1))
        end))

  (* ---- 5. Exponential <use> DAG bomb stopped in O(1) time ---- *)

  fun lawUseDagBombStopped () =
    runProp ("use-dag-bomb-stopped-quickly", 10,
      Prop.forAllGen (Gen.intRange (16, 30), Int.toString) (fn depth =>
        let
          fun mkLevel 0 =
                SvgBuild.g [SvgBuild.id "u0"]
                  [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 1.0, height = 1.0}]
            | mkLevel k =
                let val prev = "#u" ^ Int.toString (k - 1)
                in
                  SvgBuild.g [SvgBuild.id ("u" ^ Int.toString k)] [
                    SvgBuild.use [] {href = prev, x = 0.0, y = 0.0},
                    SvgBuild.use [] {href = prev, x = 1.0, y = 0.0}
                  ]
                end
          val bomb =
            SvgBuild.doc {width = 10.0, height = 10.0} [
              SvgBuild.defs (List.tabulate (depth + 1, mkLevel)),
              SvgBuild.use [] {href = "#u" ^ Int.toString depth, x = 0.0, y = 0.0}
            ]
          val boundsBlocked =
            (ignore (SvgEdit.bounds bomb); false)
            handle Svg.SvgError {code = "USE-EXPANSION-LIMIT", ...} => true
          val sanitizeBlocked =
            (ignore (SvgEdit.sanitize SvgEdit.defaultSanitizeConfig bomb); false)
            handle Svg.SvgError {code = "USE-EXPANSION-LIMIT", ...} => true
        in
          Prop.holds (boundsBlocked andalso sanitizeBlocked)
        end))

  val tests =
    Test.describe "svg/props"
      [Test.it "law-codec-roundtrip" lawCodecRoundTrip,
       Test.it "law-prefixIds-composition" lawPrefixIdsComposition,
       Test.it "law-svg11-valid-output" lawSvg11ValidOutput,
       Test.it "law-flatten-preserves-bounds" lawFlattenPreservesBounds,
       Test.it "law-use-dag-bomb-stopped" lawUseDagBombStopped]
end

structure SvgPropsTestsMain =
  Main (struct val name = "svg/props" val tests = SvgPropsTests.tests end)
val () = SvgPropsTestsMain.main ()

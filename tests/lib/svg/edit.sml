(* libraries: test/unit unicode encoding uri pretty compress xml xlink color geom2d css *)
(* M9 tests for SvgEdit: Huet zipper navigation & edits, findById, CSS select,
   mapNodes/filterNodes, inlineStylesheets (specificity, @media, inlineStyle,
   !important, var()), shapesToPaths, normalizePaths, flattenTransforms (safe &
   unsafe cases), pruneUnusedDefs (transitive + empty defs), and prefixIds
   (including <style> #id selectors without corrupting hex colors). *)
structure SvgEditTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testZipper () =
    let
      val d0 =
        SvgBuild.doc {width = 100.0, height = 100.0} [
          SvgBuild.g [SvgBuild.id "g1"] [
            SvgBuild.rect [SvgBuild.id "r1"] {x = 0.0, y = 0.0, width = 10.0, height = 10.0},
            SvgBuild.circle [SvgBuild.id "c1"] {cx = 20.0, cy = 20.0, r = 5.0}
          ],
          SvgBuild.title "End"
        ]
      val zRoot = SvgEdit.fromDocument d0
      val zG = valOf (SvgEdit.firstChild zRoot)
      val zR1 = valOf (SvgEdit.firstChild zG)
      val zC1 = valOf (SvgEdit.nextSibling zR1)
      val zR1Back = valOf (SvgEdit.prevSibling zC1)
      val zEdited =
        SvgEdit.insertAfter (SvgBuild.desc "Mid")
          (SvgEdit.insertBefore (SvgBuild.title "Start")
            (SvgEdit.replace (SvgBuild.rect [SvgBuild.id "r1-new"] {x = 1.0, y = 1.0, width = 8.0, height = 8.0}) zR1Back))
      val d1 = SvgEdit.toDocument zEdited
      val g1Kids =
        case SvgEdit.findById (d1, "g1") of
          SOME (Svg.Group {children, ...}) => children
        | _ => []
      (* Delete the newly replaced node and verify focus moves to next sibling ("Mid"). *)
      val zDel = SvgEdit.delete zEdited
      val delCur = SvgEdit.current zDel
      val d2 = SvgEdit.toDocument zDel
      (* Delete single child of root -> back at root with empty children. *)
      val dSingle = SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "Only"]
      val zSingleDel = SvgEdit.delete (valOf (SvgEdit.firstChild (SvgEdit.fromDocument dSingle)))
    in
      check ("root has current = NONE and up = NONE",
             not (Option.isSome (SvgEdit.current zRoot))
             andalso not (Option.isSome (SvgEdit.up zRoot)));
      check ("firstChild / nextSibling / prevSibling navigation",
             (case SvgEdit.current zC1 of SOME (Svg.Shape {shape = Svg.Circle _, ...}) => true | _ => false)
             andalso (case SvgEdit.current zR1Back of SOME (Svg.Shape {shape = Svg.Rect _, ...}) => true | _ => false)
             andalso not (Option.isSome (SvgEdit.prevSibling zR1))
             andalso not (Option.isSome (SvgEdit.nextSibling zC1)));
      check ("replace + insertBefore + insertAfter produce 4 ordered kids in g1",
             List.length g1Kids = 4
             andalso (case List.nth (g1Kids, 0) of Svg.Title {text = "Start", ...} => true | _ => false)
             andalso (case List.nth (g1Kids, 1) of Svg.Shape {common, ...} => #id common = SOME "r1-new" | _ => false)
             andalso (case List.nth (g1Kids, 2) of Svg.Desc {text = "Mid", ...} => true | _ => false)
             andalso (case List.nth (g1Kids, 3) of Svg.Shape {common, ...} => #id common = SOME "c1" | _ => false));
      check ("delete moves focus to next sibling",
             case delCur of SOME (Svg.Desc {text = "Mid", ...}) => true | _ => false);
      check ("toDocument after delete has 3 kids in g1",
             case SvgEdit.findById (d2, "g1") of
               SOME (Svg.Group {children, ...}) => List.length children = 3
             | _ => false);
      check ("delete sole child returns to empty root",
             not (Option.isSome (SvgEdit.current zSingleDel))
             andalso List.null (#children (#root (SvgEdit.toDocument zSingleDel))))
    end

  fun testQueriesAndTraversals () =
    let
      val d =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\">",
          "<!-- note -->",
          "<g id=\"layer\" class=\"main\">",
          "<rect id=\"a\" class=\"bar hi\" width=\"10\" height=\"20\"/>",
          "<rect id=\"b\" class=\"bar\" width=\"10\" height=\"30\"/>",
          "<circle id=\"c\" class=\"hi\" cx=\"5\" cy=\"5\" r=\"4\"/>",
          "</g>",
          "</svg>"
        ])
      val bars = SvgEdit.select CssMedia.defaultEnv "g.main > rect.bar" d
      val his = SvgEdit.select CssMedia.defaultEnv ".hi" d
      val noComments = SvgEdit.filterNodes (fn Svg.Comment _ => false | _ => true) d
      val tagged =
        SvgEdit.mapNodes (fn n =>
          case n of
            Svg.Shape {shape = Svg.Circle r, common, children} =>
              Svg.Shape {shape = Svg.Circle r, common = SvgBuild.cls "mapped" common, children = children}
          | other => other) d
      val badSelRaised =
        (ignore (SvgEdit.select CssMedia.defaultEnv "rect >>> [" d); false)
        handle Svg.SvgError {code = "SVG-SELECTOR", ...} => true
    in
      check ("findById locates nested element", Option.isSome (SvgEdit.findById (d, "b")));
      check ("findById returns NONE for missing id", not (Option.isSome (SvgEdit.findById (d, "missing"))));
      check ("CSS select g.main > rect.bar returns 2 rects", List.length bars = 2);
      check ("CSS select .hi returns rect#a and circle#c in preorder",
             List.length his = 2
             andalso (case List.nth (his, 0) of Svg.Shape {common, ...} => #id common = SOME "a" | _ => false)
             andalso (case List.nth (his, 1) of Svg.Shape {common, ...} => #id common = SOME "c" | _ => false));
      check ("filterNodes strips comments", List.length (#children (#root noComments)) = 1);
      check ("mapNodes updates circle recursively",
             case SvgEdit.findById (tagged, "c") of
               SOME (Svg.Shape {common, ...}) => List.exists (fn s => s = "mapped") (#classes common)
             | _ => false);
      check ("invalid CSS selector raises SVG-SELECTOR", badSelRaised)
    end

  fun testInlineStylesheets () =
    let
      val src = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\">",
        "<style>",
        ":root { --brand: #114488; }",
        "rect { fill: var(--brand); stroke: #222222; }",
        ".hi { fill: #ff0000; }",
        "#forced { fill: #00aa00 !important; }",
        "@media print { .hi { fill: #000000; } }",
        "</style>",
        "<style media=\"print\">rect { stroke-width: 5; }</style>",
        "<rect id=\"r1\" fill=\"#cccccc\" width=\"10\" height=\"10\"/>",
        "<rect id=\"r2\" class=\"hi\" style=\"fill: #0000ff\" width=\"10\" height=\"10\"/>",
        "<rect id=\"forced\" style=\"fill: #0000ff\" width=\"10\" height=\"10\"/>",
        "</svg>"
      ]
      val d = Svg.parse src
      val inlinedScreen =
        SvgEdit.inlineStylesheets {media = CssMedia.defaultEnv, dropStyleElements = true} d
      val printEnv : CssMedia.env = {
        mediaType = CssMedia.MediaPrint,
        widthPx = 800.0, heightPx = 600.0, resolutionDpi = 300.0,
        colorScheme = CssMedia.Light, reducedMotion = false
      }
      val inlinedPrint =
        SvgEdit.inlineStylesheets {media = printEnv, dropStyleElements = false} d

      fun fillHexOf (doc, idStr) =
        case SvgEdit.findById (doc, idStr) of
          SOME (Svg.Shape {common, ...}) =>
            let val st = SvgStyle.merge (#style common, SvgStyle.fromDeclarations (#inlineStyle common))
            in
              case #fill st of
                SOME (SvgStyle.PaintColor col) => SOME (Color.toHex col)
              | _ => NONE
            end
        | _ => NONE
    in
      check ("dropStyleElements removes both <style> nodes",
             List.length (#children (#root inlinedScreen)) = 3);
      check ("stylesheet var(--brand) beats presentation attribute on r1",
             fillHexOf (inlinedScreen, "r1") = SOME "#114488");
      check ("explicit inlineStyle on r2 wins over non-important .hi rule",
             fillHexOf (inlinedScreen, "r2") = SOME "#0000ff");
      check ("!important stylesheet rule overrides normal inlineStyle on #forced",
             fillHexOf (inlinedScreen, "forced") = SOME "#00aa00");
      check ("dropStyleElements = false retains <style> nodes",
             List.length (#children (#root inlinedPrint)) = 5);
      check ("@media print & <style media=\"print\"> apply under print env",
             case SvgEdit.findById (inlinedPrint, "r1") of
               SOME (Svg.Shape {common, ...}) => Option.isSome (#strokeWidth (#style common))
             | _ => false)
    end

  fun testShapesPathsAndFlatten () =
    let
      val dShapes =
        SvgBuild.doc {width = 100.0, height = 100.0} [
          SvgBuild.rect [] {x = 1.0, y = 2.0, width = 10.0, height = 5.0},
          SvgBuild.roundedRect [] {x = 0.0, y = 0.0, width = 20.0, height = 10.0, rx = 2.0, ry = 2.0},
          SvgBuild.circle [] {cx = 10.0, cy = 10.0, r = 4.0},
          SvgBuild.ellipse [] {cx = 20.0, cy = 20.0, rx = 5.0, ry = 3.0},
          SvgBuild.line [] {x1 = 0.0, y1 = 0.0, x2 = 10.0, y2 = 10.0},
          SvgBuild.polyline [] [Geom2d.pt (0.0, 0.0), Geom2d.pt (5.0, 5.0)],
          SvgBuild.polygon [] [Geom2d.pt (0.0, 0.0), Geom2d.pt (4.0, 0.0), Geom2d.pt (2.0, 4.0)]
        ]
      val dPaths = SvgEdit.shapesToPaths dShapes
      val allPaths =
        List.all (fn Svg.Shape {shape = Svg.Path _, ...} => true | _ => false) (#children (#root dPaths))
      val dNormAbs =
        SvgEdit.normalizePaths {relative = false, expandShorthands = true, arcsToCubics = true} dPaths
      val noArcs =
        List.all (fn Svg.Shape {shape = Svg.Path {d, ...}, ...} =>
          List.all (fn SvgPath.ArcTo _ => false | _ => true) d | _ => false)
          (#children (#root dNormAbs))
      val dNormRel =
        SvgEdit.normalizePaths {relative = true, expandShorthands = false, arcsToCubics = false}
          (SvgBuild.doc {width = 50.0, height = 50.0} [SvgBuild.path [] (SvgPath.parse "M 10 10 L 20 25")])
      val hasRelLine =
        case #children (#root dNormRel) of
          [Svg.Shape {shape = Svg.Path {d = [_, SvgPath.LineTo {rel = true, ...}], ...}, ...}] => true
        | _ => false

      (* flattenTransforms: safe group & shape flattened; clip/non-scaling/gradient preserved *)
      val dFlat =
        SvgBuild.doc {width = 200.0, height = 200.0} [
          SvgBuild.defs [
            SvgBuild.clipRect {id = "c1", x = 0.0, y = 0.0, width = 50.0, height = 50.0},
            SvgBuild.linearGradient {id = "g1", x1 = 0.0, y1 = 0.0, x2 = 1.0, y2 = 0.0,
                                     stops = [(0.0, Color.black), (1.0, Color.white)]}
          ],
          SvgBuild.g [SvgBuild.id "safe-g", SvgBuild.translate (10.0, 20.0)] [
            SvgBuild.rect [SvgBuild.id "safe-r", SvgBuild.fillColor Color.black]
              {x = 0.0, y = 0.0, width = 30.0, height = 10.0}
          ],
          SvgBuild.rect [SvgBuild.id "clipped", SvgBuild.translate (5.0, 5.0), SvgBuild.clipPath "c1"]
            {x = 0.0, y = 0.0, width = 10.0, height = 10.0},
          SvgBuild.path [SvgBuild.id "nss", SvgBuild.scale (2.0, 2.0), SvgBuild.strokeColor Color.black,
                         SvgBuild.strokeWidth 2.0, SvgBuild.nonScalingStroke]
            (SvgPath.parse "M 0 0 L 10 0"),
          SvgBuild.rect [SvgBuild.id "grad-r", SvgBuild.rotate 45.0, SvgBuild.fillRef "g1"]
            {x = 0.0, y = 0.0, width = 10.0, height = 10.0}
        ]
      val flat = SvgEdit.flattenTransforms dFlat
      val bOrig = SvgEdit.bounds dFlat
      val bFlat = SvgEdit.bounds flat
    in
      check ("shapesToPaths converts all 7 basic shapes", allPaths);
      check ("normalizePaths arcsToCubics removes all ArcTo", noArcs);
      check ("normalizePaths relative produces relative commands", hasRelLine);
      check ("safe group transform is cleared and baked into child rect",
             (case SvgEdit.findById (flat, "safe-g") of
                SOME (Svg.Group {common, ...}) => List.null (#transform common)
              | _ => false)
             andalso (case SvgEdit.findById (flat, "safe-r") of
                        SOME (Svg.Shape {shape = Svg.Rect {x = SOME (CssValue.DimLen (xv, CssValue.Px)),
                                                           y = SOME (CssValue.DimLen (yv, CssValue.Px)), ...},
                                         common, ...}) =>
                          List.null (#transform common) andalso approx (1e~9, xv, 10.0) andalso approx (1e~9, yv, 20.0)
                      | _ => false));
      check ("clipped rect keeps transform",
             case SvgEdit.findById (flat, "clipped") of
               SOME (Svg.Shape {common, ...}) => not (List.null (#transform common))
             | _ => false);
      check ("NonScalingStroke path keeps transform",
             case SvgEdit.findById (flat, "nss") of
               SOME (Svg.Shape {common, ...}) => not (List.null (#transform common))
             | _ => false);
      check ("gradient-filled rect keeps transform",
             case SvgEdit.findById (flat, "grad-r") of
               SOME (Svg.Shape {common, ...}) => not (List.null (#transform common))
             | _ => false);
      check ("flattenTransforms preserves exact bounding box",
             case (bOrig, bFlat) of
               (Geom2d.Box a, Geom2d.Box b) =>
                 approx (1e~9, #minX a, #minX b) andalso approx (1e~9, #minY a, #minY b)
                 andalso approx (1e~9, #maxX a, #maxX b) andalso approx (1e~9, #maxY a, #maxY b)
             | _ => false)
    end

  fun testPruneDefsAndPrefixIds () =
    let
      (* Transitive defs: rect uses #g2 which hrefs #g1; #unused1 and #unused2 are dead *)
      val d =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\">",
          "<style>#box { fill: #ff00aa; filter: url(#f1); }</style>",
          "<defs>",
          "<linearGradient id=\"g1\"><stop offset=\"0\" stop-color=\"#000\"/></linearGradient>",
          "<linearGradient id=\"g2\" href=\"#g1\"/>",
          "<linearGradient id=\"dead1\" href=\"#dead2\"/>",
          "<linearGradient id=\"dead2\"/>",
          "<filter id=\"f1\"><feGaussianBlur stdDeviation=\"2\"/></filter>",
          "<clipPath id=\"deadClip\"><rect width=\"5\" height=\"5\"/></clipPath>",
          "</defs>",
          "<rect id=\"box\" fill=\"url(#g2)\" width=\"20\" height=\"10\"/>",
          "</svg>"
        ])
      val pruned = SvgEdit.pruneUnusedDefs d
      val prefixed = SvgEdit.prefixIds "figA_" pruned
      val prefXml = Svg.toString prefixed
      val inlinedAfterPrefix =
        SvgEdit.inlineStylesheets {media = CssMedia.defaultEnv, dropStyleElements = true} prefixed
    in
      check ("pruneUnusedDefs keeps directly and transitively referenced defs + style-referenced filter",
             Option.isSome (SvgEdit.findById (pruned, "g1"))
             andalso Option.isSome (SvgEdit.findById (pruned, "g2"))
             andalso Option.isSome (SvgEdit.findById (pruned, "f1")));
      check ("pruneUnusedDefs drops dead defs",
             not (Option.isSome (SvgEdit.findById (pruned, "dead1")))
             andalso not (Option.isSome (SvgEdit.findById (pruned, "dead2")))
             andalso not (Option.isSome (SvgEdit.findById (pruned, "deadClip"))));
      check ("prefixIds renames all IDs, hrefs, url(#...), and <style> #id selectors",
             Option.isSome (SvgEdit.findById (prefixed, "figA_box"))
             andalso Option.isSome (SvgEdit.findById (prefixed, "figA_g1"))
             andalso Option.isSome (SvgEdit.findById (prefixed, "figA_g2"))
             andalso Option.isSome (SvgEdit.findById (prefixed, "figA_f1"))
             andalso String.isSubstring "#figA_box" prefXml
             andalso String.isSubstring "url(#figA_g2)" prefXml
             andalso String.isSubstring "url(#figA_f1)" prefXml);
      check ("prefixIds does NOT corrupt hex color #ff00aa inside <style>",
             String.isSubstring "#ff00aa" prefXml
             andalso not (String.isSubstring "#figA_ff00aa" prefXml));
      check ("prefixIds preserves validity (zero dangling refs)",
             SvgValidate.isValid Svg.Svg2 prefixed);
      check ("prefixed <style> still matches prefixed #figA_box during inlineStylesheets",
             case SvgEdit.findById (inlinedAfterPrefix, "figA_box") of
               SOME (Svg.Shape {common, ...}) =>
                 #filter (#style common) = SOME "url(#figA_f1)"
             | _ => false)
    end

  fun testAuditRegressions () =
    let
      (* 1. flattenTransforms non-uniform scale on <rect rx="2"/> (omitted ry) sets rx'=6, ry'=4 *)
      val dRounded =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><rect id=\"rr\" transform=\"scale(3 2)\" x=\"1\" y=\"2\" width=\"20\" height=\"10\" rx=\"2\"/></svg>"
      val flatRounded = SvgEdit.flattenTransforms dRounded
      val roundedOk =
        case SvgEdit.findById (flatRounded, "rr") of
          SOME (Svg.Shape {shape = Svg.Rect {rx = SOME (CssValue.DimLen (rxv, CssValue.Px)),
                                             ry = SOME (CssValue.DimLen (ryv, CssValue.Px)), ...},
                           common, ...}) =>
            List.null (#transform common)
            andalso approx (1.0e~9, rxv, 6.0)
            andalso approx (1.0e~9, ryv, 4.0)
        | _ => false

      (* 2. pruneUnusedDefs preserves a <defs> filter whose primitive ID is referenced *)
      val dFilterPrimRef =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\">",
          "<defs><filter id=\"fKeep\"><feGaussianBlur id=\"blurPrim\" stdDeviation=\"1\"/></filter></defs>",
          "<a href=\"#blurPrim\"><rect width=\"10\" height=\"10\"/></a>",
          "</svg>"
        ])
      val prunedF = SvgEdit.pruneUnusedDefs dFilterPrimRef

      (* 3. 1600-deep <g> tree works iteratively in findById, mapNodes, filterNodes *)
      fun buildDeepG (0, acc) = acc
        | buildDeepG (k, acc) =
            buildDeepG (k - 1, Svg.Group {common = Svg.emptyCommon, children = [acc]})
      val deepDoc =
        SvgBuild.doc {width = 50.0, height = 50.0} [
          buildDeepG (1600, SvgBuild.rect [SvgBuild.id "leafId"] {x = 0.0, y = 0.0, width = 5.0, height = 5.0})
        ]
      val foundDeep = Option.isSome (SvgEdit.findById (deepDoc, "leafId"))
      val mappedDeep =
        SvgEdit.mapNodes (fn n =>
          case n of
            Svg.Shape {shape = Svg.Rect r, common, children} =>
              Svg.Shape {shape = Svg.Rect r, common = SvgBuild.cls "hit" common, children = children}
          | other => other) deepDoc
      val mappedHit =
        case SvgEdit.findById (mappedDeep, "leafId") of
          SOME (Svg.Shape {common, ...}) => List.exists (fn c => c = "hit") (#classes common)
        | _ => false
      val filteredDeep =
        SvgEdit.filterNodes (fn Svg.Shape _ => false | _ => true) deepDoc
      val filteredGone = not (Option.isSome (SvgEdit.findById (filteredDeep, "leafId")))
    in
      check ("flattenTransforms scales omitted ry alongside rx under non-uniform scale", roundedOk);
      check ("pruneUnusedDefs tracks IDs defined on filter primitives",
             Option.isSome (SvgEdit.findById (prunedF, "fKeep")));
      check ("1600-deep <g> tree supports findById, mapNodes, and filterNodes iteratively",
             foundDeep andalso mappedHit andalso filteredGone)
    end

  val tests =
    Test.describe "svg/edit"
      [Test.it "huet-zipper" testZipper,
       Test.it "queries-and-traversals" testQueriesAndTraversals,
       Test.it "inline-stylesheets" testInlineStylesheets,
       Test.it "shapes-paths-and-flatten" testShapesPathsAndFlatten,
       Test.it "prune-defs-and-prefix-ids" testPruneDefsAndPrefixIds,
       Test.it "audit-regressions" testAuditRegressions]
end

structure SvgEditTestsMain = Main (struct val name = "svg/edit" val tests = SvgEditTests.tests end)
val () = SvgEditTestsMain.main ()

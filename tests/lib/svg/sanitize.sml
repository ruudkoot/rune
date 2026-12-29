(* libraries: test/unit unicode encoding uri pretty compress xml xlink color geom2d css *)
(* M9 tests for SvgEdit.sanitize: stripping <script>, on* event handlers,
   javascript:/vbscript: URIs, <foreignObject>, external non-#fragment URIs,
   preserving safe local #fragment refs and geometry, and stopping <use>
   exponential DAG bombs with USE-EXPANSION-LIMIT. *)
structure SvgSanitizeTests =
struct
  val check = Expect.that

  fun testXssAndExternalStripping () =
    let
      val hostile =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" onload=\"alert(1)\">",
          "<defs>",
          "<linearGradient id=\"g1\"><stop offset=\"0\" stop-color=\"#000\"/></linearGradient>",
          "<filter id=\"f1\"><feImage href=\"https://evil.example/a.png\"/></filter>",
          "<rect id=\"safeShape\" width=\"10\" height=\"10\"/>",
          "</defs>",
          "<script>alert('xss')</script>",
          "<foreignObject x=\"0\" y=\"0\" width=\"50\" height=\"50\"><div xmlns=\"http://www.w3.org/1999/xhtml\">hi</div></foreignObject>",
          "<a href=\"javascript:alert(2)\" onclick=\"evil()\"><rect id=\"r1\" fill=\"url(#g1)\" width=\"10\" height=\"10\"/></a>",
          "<a href=\"  JaVaScRiPt:alert(3)\"><circle cx=\"5\" cy=\"5\" r=\"3\"/></a>",
          "<a href=\"vbscript:msgbox(1)\"><line x1=\"0\" y1=\"0\" x2=\"5\" y2=\"5\"/></a>",
          "<image href=\"https://evil.example/img.png\" width=\"20\" height=\"20\"/>",
          "<use href=\"https://evil.example/x.svg#a\" x=\"0\" y=\"0\"/>",
          "<use href=\"#safeShape\" x=\"5\" y=\"5\" onmouseover=\"steal()\"/>",
          "<style>@import url(\"https://evil.example/x.css\"); rect { fill: #336699; background: url(https://evil.example/bg.png); }</style>",
          "</svg>"
        ])
      val clean = SvgEdit.sanitize SvgEdit.defaultSanitizeConfig hostile
      val out = Svg.toString clean
    in
      check ("<script> stripped", not (String.isSubstring "<script" out));
      check ("<foreignObject> stripped", not (String.isSubstring "foreignObject" out));
      check ("on* event attributes stripped on root and descendants",
             not (String.isSubstring "onload=" out)
             andalso not (String.isSubstring "onclick=" out)
             andalso not (String.isSubstring "onmouseover=" out));
      check ("javascript: and vbscript: URIs stripped",
             not (String.isSubstring "javascript:" out)
             andalso not (String.isSubstring "JaVaScRiPt:" out)
             andalso not (String.isSubstring "vbscript:" out));
      check ("external https:// URIs stripped from image, use, feImage, and @import/style",
             not (String.isSubstring "evil.example" out));
      check ("safe local #g1 and #safeShape references and child shapes preserved",
             String.isSubstring "url(#g1)" out
             andalso String.isSubstring "href=\"#safeShape\"" out
             andalso Option.isSome (SvgEdit.findById (clean, "r1")))
    end

  fun testSelectiveConfig () =
    let
      val src = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\">",
        "<foreignObject width=\"20\" height=\"20\"><div xmlns=\"http://www.w3.org/1999/xhtml\" onclick=\"bad()\">ok</div></foreignObject>",
        "<image href=\"https://cdn.example/pic.png\" width=\"10\" height=\"10\"/>",
        "<a href=\"javascript:void(0)\"><rect width=\"5\" height=\"5\"/></a>",
        "</svg>"
      ]
      val d = Svg.parse src
      val relaxedCfg : SvgEdit.sanitize_config = {
        stripScripts = true,
        stripEventAttrs = true,
        stripForeignObject = false,
        stripExternalRefs = false,
        maxUseExpansion = 10000
      }
      val out = Svg.toString (SvgEdit.sanitize relaxedCfg d)
    in
      check ("stripForeignObject=false keeps foreignObject but still strips nested onclick",
             String.isSubstring "foreignObject" out andalso not (String.isSubstring "onclick=" out));
      check ("stripExternalRefs=false preserves https:// image href",
             String.isSubstring "https://cdn.example/pic.png" out);
      check ("javascript: href is STILL stripped even when stripExternalRefs=false",
             not (String.isSubstring "javascript:" out))
    end

  fun testUseBombRejected () =
    let
      fun mkLevel 0 =
            SvgBuild.g [SvgBuild.id "b0"]
              [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 1.0, height = 1.0}]
        | mkLevel k =
            let val p = "#b" ^ Int.toString (k - 1)
            in
              SvgBuild.g [SvgBuild.id ("b" ^ Int.toString k)] [
                SvgBuild.use [] {href = p, x = 0.0, y = 0.0},
                SvgBuild.use [] {href = p, x = 1.0, y = 0.0}
              ]
            end
      val bomb =
        SvgBuild.doc {width = 100.0, height = 100.0} [
          SvgBuild.defs (List.tabulate (20, mkLevel)),
          SvgBuild.use [] {href = "#b19", x = 0.0, y = 0.0}
        ]
      val rejected =
        (ignore (SvgEdit.sanitize SvgEdit.defaultSanitizeConfig bomb); false)
        handle Svg.SvgError {code = "USE-EXPANSION-LIMIT", ...} => true
    in
      check ("sanitize stops 2^19 <use> DAG bomb with USE-EXPANSION-LIMIT", rejected)
    end

  fun testPngDataUriAllowlist () =
    let
      val pngData = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
      val doc =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"20\" height=\"20\">",
          "<image id=\"okPng\" xlink:href=\"", pngData, "\" x=\"0\" y=\"0\" width=\"10\" height=\"10\"/>",
          "<image id=\"badSvg\" xlink:href=\"data:image/svg+xml;base64,PHN2Zy8+\" x=\"0\" y=\"0\" width=\"10\" height=\"10\"/>",
          "<image id=\"badHtml\" href=\"data:text/html,&lt;script&gt;\" x=\"0\" y=\"0\" width=\"10\" height=\"10\"/>",
          "<image id=\"badChars\" href=\"data:image/png;base64,abc!def\" x=\"0\" y=\"0\" width=\"10\" height=\"10\"/>",
          "<image id=\"emptyPng\" href=\"data:image/png;base64,\" x=\"0\" y=\"0\" width=\"10\" height=\"10\"/>",
          "<a id=\"badAnchor\" href=\"", pngData, "\"><rect width=\"5\" height=\"5\"/></a>",
          "</svg>"
        ])
      val clean = SvgEdit.sanitize SvgEdit.defaultSanitizeConfig doc
      fun hrefOf idStr =
        case SvgEdit.findById (clean, idStr) of
          SOME (Svg.Image r) => #href r
        | SOME (Svg.Anchor r) => #href r
        | _ => NONE
    in
      check ("strict data:image/png;base64,... retained on <image>",
             hrefOf "okPng" = SOME pngData);
      check ("data:image/svg+xml stripped from <image>",
             not (Option.isSome (hrefOf "badSvg")));
      check ("data:text/html stripped from <image>",
             not (Option.isSome (hrefOf "badHtml")));
      check ("malformed base64 in data:image/png stripped from <image>",
             not (Option.isSome (hrefOf "badChars"))
             andalso not (Option.isSome (hrefOf "emptyPng")));
      check ("data:image/png stripped from <a>",
             not (Option.isSome (hrefOf "badAnchor")))
    end

  fun testAuditSecurityRegressions () =
    let
      (* 1. SMIL <animate>/<set> XSS, CSS expression/behavior/@font-face/@keyframes,
            <handler>, filter light/func children, and xml-stylesheet PIs *)
      val hostile =
        Svg.parse (String.concat [
          "<?xml-stylesheet type=\"text/css\" href=\"https://evil.example/ext.css\"?>",
          "<?xml-stylesheet type=\"text/css\" href=\"#localStyle\"?>",
          "<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\">",
          "<defs>",
          "<filter id=\"fComp\">",
          "<feComponentTransfer><script>bad1()</script><feFuncR type=\"linear\" onload=\"bad2()\"/></feComponentTransfer>",
          "<feDiffuseLighting><fePointLight x=\"1\" y=\"2\" z=\"3\" onclick=\"bad3()\"/></feDiffuseLighting>",
          "</filter>",
          "</defs>",
          "<handler>evilHandler()</handler>",
          "<a id=\"a1\" href=\"#ok\">",
          "<animate attributeName=\"href\" to=\"javascript:alert(1)\" dur=\"1s\"/>",
          "<set attributeName=\"xlink:href\" to=\"javascript:alert(2)\"/>",
          "<animate attributeName=\"href\" values=\"#ok; javascript:alert(3)\"/>",
          "<set attributeName=\"onload\" to=\"alert(4)\"/>",
          "<animate attributeName=\"style\" to=\"width: expression(alert(5))\"/>",
          "<animate id=\"safeAnim\" attributeName=\"opacity\" from=\"0\" to=\"1\" dur=\"1s\" onbegin=\"bad4()\"/>",
          "<rect width=\"10\" height=\"10\"/>",
          "</a>",
          "<rect id=\"cssEvil\" width=\"10\" height=\"10\" style=\"width: expression(alert(6)); behavior: url(#x); -moz-binding: url(#y); fill: #00aa00\"/>",
          "<style>",
          "@font-face { font-family: Evil; src: url(\"https://evil.example/f.woff2\"); }",
          "@keyframes kf { from { background: url(https://evil.example/kf.png); opacity: 0; } to { opacity: 1; } }",
          "rect { background-image: image-set(\"https://evil.example/is.png\" 1x); width: e\\78 pression(alert(7)); stroke: #112233; }",
          "</style>",
          "<style>???invalid { background: url(javascript:alert(8)); }</style>",
          "<?xml-stylesheet type=\"text/css\" href=\"javascript:alert(9)\"?>",
          "</svg>"
        ])
      val clean = SvgEdit.sanitize SvgEdit.defaultSanitizeConfig hostile
      val out = Svg.toString clean

      (* 2. data:image/svg+xml stripped even when stripExternalRefs = false *)
      val svgDataDoc =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><image id=\"imgSvg\" href=\"data:image/svg+xml;base64,PHN2Zy8+\" width=\"10\" height=\"10\"/></svg>"
      val relaxedCfg : SvgEdit.sanitize_config = {
        stripScripts = true,
        stripEventAttrs = true,
        stripForeignObject = false,
        stripExternalRefs = false,
        maxUseExpansion = 10000
      }
      val cleanRelaxed = SvgEdit.sanitize relaxedCfg svgDataDoc

      (* 3. <use> diamond bomb hidden inside <defs><pattern> referenced via fill and via <style> *)
      fun mkLevel 0 =
            SvgBuild.g [SvgBuild.id "p0"]
              [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 1.0, height = 1.0}]
        | mkLevel k =
            let val prev = "#p" ^ Int.toString (k - 1)
            in
              SvgBuild.g [SvgBuild.id ("p" ^ Int.toString k)] [
                SvgBuild.use [] {href = prev, x = 0.0, y = 0.0},
                SvgBuild.use [] {href = prev, x = 1.0, y = 0.0}
              ]
            end
      val patBomb =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\">",
          "<defs>",
          "<pattern id=\"pat1\" width=\"10\" height=\"10\"><use href=\"#p19\"/></pattern>",
          "</defs>",
          "<rect width=\"10\" height=\"10\" fill=\"url(#pat1)\"/>",
          "</svg>"
        ])
      val patBombDoc : Svg.document = {
        profile = #profile patBomb,
        baseUri = #baseUri patBomb,
        prolog = [],
        root = {
          width = #width (#root patBomb),
          height = #height (#root patBomb),
          viewBox = #viewBox (#root patBomb),
          preserveAspectRatio = #preserveAspectRatio (#root patBomb),
          namespaces = #namespaces (#root patBomb),
          common = #common (#root patBomb),
          children = SvgBuild.defs (List.tabulate (20, mkLevel)) :: #children (#root patBomb)
        },
        epilog = []
      }
      val patBombRejected =
        (ignore (SvgEdit.sanitize SvgEdit.defaultSanitizeConfig patBombDoc); false)
        handle Svg.SvgError {code = "USE-EXPANSION-LIMIT", ...} => true

      (* 4. Deep >64 <use> chain rejected and negative maxUseExpansion rejected *)
      fun mkChain 0 = SvgBuild.g [SvgBuild.id "c0"] [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 1.0, height = 1.0}]
        | mkChain k = SvgBuild.g [SvgBuild.id ("c" ^ Int.toString k)]
                        [SvgBuild.use [] {href = "#c" ^ Int.toString (k - 1), x = 0.0, y = 0.0}]
      val deepChainDoc =
        SvgBuild.doc {width = 10.0, height = 10.0} [
          SvgBuild.defs (List.tabulate (70, mkChain)),
          SvgBuild.use [] {href = "#c69", x = 0.0, y = 0.0}
        ]
      val deepChainRejected =
        (ignore (SvgEdit.sanitize SvgEdit.defaultSanitizeConfig deepChainDoc); false)
        handle Svg.SvgError {code = "USE-EXPANSION-LIMIT", ...} => true
      val negBudgetRejected =
        (ignore (SvgEdit.sanitize {
           stripScripts = true, stripEventAttrs = true,
           stripForeignObject = true, stripExternalRefs = true,
           maxUseExpansion = ~1
         } (SvgBuild.doc {width = 10.0, height = 10.0} [])); false)
        handle Svg.SvgError {code = "USE-EXPANSION-LIMIT", ...} => true

      (* 5. 1600-deep <g> tree sanitized iteratively without stack overflow *)
      fun buildDeepG (0, acc) = acc
        | buildDeepG (k, acc) =
            buildDeepG (k - 1, Svg.Group {common = Svg.emptyCommon, children = [acc]})
      val deepSafe =
        SvgBuild.doc {width = 10.0, height = 10.0}
          [buildDeepG (1600, SvgBuild.rect [SvgBuild.id "deepLeaf"] {x = 0.0, y = 0.0, width = 5.0, height = 5.0})]
      val deepSanitized = SvgEdit.sanitize SvgEdit.defaultSanitizeConfig deepSafe
    in
      check ("SMIL animate/set javascript:/onload/expression stripped",
             not (String.isSubstring "javascript:" out)
             andalso not (String.isSubstring "alert(" out)
             andalso not (String.isSubstring "onload" out)
             andalso not (String.isSubstring "onbegin" out));
      check ("safe SMIL opacity animation preserved",
             Option.isSome (SvgEdit.findById (clean, "safeAnim")));
      check ("CSS expression, behavior, -moz-binding, @font-face/@keyframes/image-set external URLs stripped",
             not (String.isSubstring "expression(" out)
             andalso not (String.isSubstring "behavior" out)
             andalso not (String.isSubstring "-moz-binding" out)
             andalso not (String.isSubstring "evil.example" out));
      check ("safe CSS declarations preserved alongside stripped ones",
             String.isSubstring "#00aa00" out andalso String.isSubstring "#112233" out);
      check ("<handler> and filter-child <script>/onload/onclick stripped",
             not (String.isSubstring "<handler" out)
             andalso not (String.isSubstring "<script" out)
             andalso not (String.isSubstring "onclick" out));
      check ("external/javascript xml-stylesheet PI stripped while local #localStyle kept",
             not (String.isSubstring "ext.css" out)
             andalso String.isSubstring "#localStyle" out);
      check ("data:image/svg+xml stripped even when stripExternalRefs=false",
             case SvgEdit.findById (cleanRelaxed, "imgSvg") of
               SOME (Svg.Image {href = NONE, ...}) => true
             | _ => false);
      check ("<use> diamond bomb inside <defs><pattern> rejected", patBombRejected);
      check ("<use> chain exceeding max depth 64 rejected", deepChainRejected);
      check ("negative maxUseExpansion rejected", negBudgetRejected);
      check ("1600-deep <g> tree sanitizes cleanly and preserves leaf",
             Option.isSome (SvgEdit.findById (deepSanitized, "deepLeaf")))
    end

  val tests =
    Test.describe "svg/sanitize"
      [Test.it "xss-and-external-stripping" testXssAndExternalStripping,
       Test.it "selective-config" testSelectiveConfig,
       Test.it "use-bomb-rejected" testUseBombRejected,
       Test.it "png-data-uri-allowlist" testPngDataUriAllowlist,
       Test.it "audit-security-regressions" testAuditSecurityRegressions]
end

structure SvgSanitizeTestsMain = Main (struct val name = "svg/sanitize" val tests = SvgSanitizeTests.tests end)
val () = SvgSanitizeTestsMain.main ()

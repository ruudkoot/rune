(* libraries: test/unit unicode encoding uri pretty compress xml xlink color geom2d css *)
(* Svg: typed DOM parsing & serialization for all structural, shape, text,
   paint server, clip/mask/marker, all 17 <fe*> filter primitives, SMIL
   animations, <foreignObject>, lossless vendor/legacy elements, href >
   xlink:href precedence, SVG 1.1 vs SVG 2 dual-profile emission, and
   whitespace-safe Pretty printing. *)
structure SvgDomTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesSvgCode (wantCode : string) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Svg.SvgError {code, ...} => code = wantCode

  fun rootValidationAndProfiles () =
    let
      val dAutoNoNs = Svg.parse "<svg width=\"100\" height=\"50\"><rect width=\"10\" height=\"5\"/></svg>"
      val d11 = Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\" version=\"1.1\" viewBox=\"0 0 200 100\"/>"
      val cfgStrict2 : Svg.parse_config = {
        profile = Svg.Svg2,
        xmlConfig = XmlConfig.default,
        allowSvgz = true,
        maxDecompressedBytes = SOME (1024 * 1024)
      }
    in
      check ("svgNamespace constant", Svg.svgNamespace = "http://www.w3.org/2000/svg");
      check ("Auto accepts unnamespaced <svg>",
             List.length (#children (#root dAutoNoNs)) = 1);
      check ("Auto detects version=1.1 as Svg1_1", #profile d11 = Svg.Svg1_1);
      check ("reject non-<svg> root",
             raisesSvgCode "SVG-NOT-ROOT" (fn () => Svg.parse "<html/>"));
      check ("reject foreign-namespace <svg>",
             raisesSvgCode "SVG-NOT-ROOT" (fn () => Svg.parse "<svg xmlns=\"http://example.org/other\"/>"));
      check ("Svg2 profile rejects unnamespaced <svg>",
             raisesSvgCode "SVG-NOT-ROOT" (fn () => Svg.parseWith cfgStrict2 "<svg/>"));
      check ("malformed XML raises SvgError",
             raisesSvgCode "SVG-XML" (fn () => Svg.parse "<svg><rect></svg>"))
    end

  fun all7ShapesAndCompactPaths () =
    let
      val src = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\" preserveAspectRatio=\"xMidYMid slice\">",
        "<rect id=\"r1\" x=\"10\" y=\"20\" width=\"30\" height=\"40\" rx=\"4\" ry=\"6\"><title>Box</title></rect>",
        "<circle cx=\"50\" cy=\"60\" r=\"25\"/>",
        "<ellipse cx=\"70\" cy=\"80\" rx=\"15\" ry=\"10\"/>",
        "<line x1=\"0\" y1=\"0\" x2=\"100\" y2=\"50\"/>",
        "<polyline points=\"0,0 10,20 30,-5\"/>",
        "<polygon points=\"0,0 20,0 10,20\"/>",
        "<path d=\"M 0 0 L 10 20 L 30 -5 Z\" pathLength=\"100\"/>",
        "</svg>"
      ]
      val doc = Svg.parse src
      val xmlCompact =
        Svg.write {
          profile = Svg.Svg2, precision = 2, writeXmlDecl = false,
          pretty = false, prettyWidth = 80, compactPaths = true, gzipLevel = Deflate.Default
        } doc
      val rt = Svg.parse xmlCompact
      val ch = #children (#root rt)
      val nanDoc : Svg.document = {
        profile = Svg.Svg2, baseUri = NONE, prolog = [], epilog = [],
        root = {
          width = NONE, height = NONE, viewBox = NONE, preserveAspectRatio = NONE,
          namespaces = [], common = Svg.emptyCommon,
          children = [
            Svg.Shape {
              shape = Svg.Circle {cx = NONE, cy = NONE, r = CssValue.DimLen (0.0 / 0.0, CssValue.Px)},
              common = Svg.emptyCommon, children = []
            }
          ]
        }
      }
    in
      check ("7 shapes parsed & round-tripped", List.length ch = 7);
      check ("viewBox & preserveAspectRatio round-tripped",
             (case (#viewBox (#root rt), #preserveAspectRatio (#root rt)) of
                (SOME vb, SOME par) =>
                  approx (1e~6, #width vb, 200.0)
                  andalso #align par = Geom2d.XMidYMid
                  andalso #meetOrSlice par = Geom2d.Slice
              | _ => false));
      check ("rect with child title",
             case List.nth (ch, 0) of
               Svg.Shape {shape = Svg.Rect {rx = SOME _, ry = SOME _, ...}, common, children = [Svg.Title {text = "Box", ...}]} =>
                 #id common = SOME "r1"
             | _ => false);
      check ("circle", case List.nth (ch, 1) of Svg.Shape {shape = Svg.Circle _, ...} => true | _ => false);
      check ("ellipse", case List.nth (ch, 2) of Svg.Shape {shape = Svg.Ellipse _, ...} => true | _ => false);
      check ("line", case List.nth (ch, 3) of Svg.Shape {shape = Svg.Line _, ...} => true | _ => false);
      check ("polyline 3 points",
             case List.nth (ch, 4) of Svg.Shape {shape = Svg.Polyline pts, ...} => List.length pts = 3 | _ => false);
      check ("polygon 3 points",
             case List.nth (ch, 5) of Svg.Shape {shape = Svg.Polygon pts, ...} => List.length pts = 3 | _ => false);
      check ("path compact output and pathLength",
             String.isSubstring "d=\"M0 0 10 20 30-5Z\"" xmlCompact
             andalso (case List.nth (ch, 6) of
                        Svg.Shape {shape = Svg.Path {d, pathLength = SOME pl}, ...} =>
                          List.length d = 4 andalso approx (1e~6, pl, 100.0)
                      | _ => false));
      check ("non-finite coordinate raises NON-FINITE-NUMBER",
             raisesSvgCode "NON-FINITE-NUMBER" (fn () => Svg.toString nanDoc))
    end

  fun textAndPrettyWhitespace () =
    let
      val src = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\">",
        "<g>",
        "<text id=\"t1\" x=\"10 20\" y=\"30\" dx=\"1\" dy=\"-2\" rotate=\"0 15\" textLength=\"120\">",
        "<tspan font-weight=\"bold\">Hello</tspan> <tspan>World</tspan>",
        "<textPath path=\"M 0 0 L 100 0\" startOffset=\"10%\" side=\"right\">Curved</textPath>",
        "<a href=\"https://example.org\" target=\"_blank\">Link</a>",
        "</text>",
        "<text id=\"t2\"><tspan>AB</tspan><tspan>CD</tspan></text>",
        "<text id=\"t3\" xml:space=\"preserve\">  spaced   words  </text>",
        "</g>",
        "</svg>"
      ]
      val d1 = Svg.parse src
      val pStr = Svg.pretty 80 d1
      val d2 = Svg.parse pStr
      val gKids =
        case #children (#root d2) of
          [Svg.Group {children, ...}] => children
        | _ => []
    in
      check ("pretty output indents container elements",
             String.isSubstring "\n  <g>\n    <text" pStr);
      check ("pretty preserves space between tspans verbatim",
             String.isSubstring ">Hello</tspan> <tspan>World</tspan>" pStr);
      check ("pretty does not insert space between adjacent tspans",
             String.isSubstring "<tspan>AB</tspan><tspan>CD</tspan>" pStr);
      check ("pretty preserves xml:space=preserve whitespace",
             String.isSubstring ">  spaced   words  </text>" pStr);
      check ("text1 children round-trip with exact TextChars space & inline textPath",
             case gKids of
               Svg.Text {x, rotate, textLength = SOME _, children = [
                 Svg.TSpan {children = [Svg.TextChars "Hello"], ...},
                 Svg.TextChars " ",
                 Svg.TSpan {children = [Svg.TextChars "World"], ...},
                 Svg.TextPath {path = SOME pth, startOffset = SOME _, side = SOME "right",
                               children = [Svg.TextChars "Curved"], ...},
                 Svg.TextAnchor {href = SOME "https://example.org", target = SOME "_blank",
                                 children = [Svg.TextChars "Link"], ...}
               ], ...} :: _ =>
                 List.length x = 2 andalso List.length rotate = 2 andalso List.length pth = 2
             | _ => false);
      check ("text2 keeps exactly 2 adjacent tspans with no injected whitespace",
             case gKids of
               _ :: Svg.Text {children = [Svg.TSpan _, Svg.TSpan _], ...} :: _ => true
             | _ => false);
      check ("text3 preserves leading/internal/trailing spaces",
             case gKids of
               _ :: _ :: Svg.Text {children = [Svg.TextChars "  spaced   words  "], ...} :: _ => true
             | _ => false)
    end

  fun gradientsPatternsMasksMarkersAndStructure () =
    let
      val src = String.concat [
        "<!-- prolog comment -->",
        "<svg xmlns=\"http://www.w3.org/2000/svg\">",
        "<defs>",
        "<linearGradient id=\"lg\" x1=\"0%\" y1=\"0%\" x2=\"100%\" y2=\"0%\" gradientUnits=\"objectBoundingBox\" gradientTransform=\"rotate(45)\" spreadMethod=\"reflect\">",
        "<stop offset=\"0%\" stop-color=\"#ff0000\" stop-opacity=\"0.8\"/>",
        "<stop offset=\"1\" stop-color=\"#0000ff\"/>",
        "</linearGradient>",
        "<radialGradient id=\"rg\" cx=\"50%\" cy=\"50%\" r=\"50%\" fx=\"40%\" fy=\"40%\" fr=\"5%\" href=\"#lg\"/>",
        "<pattern id=\"pat\" width=\"10\" height=\"10\" viewBox=\"0 0 10 10\" patternUnits=\"userSpaceOnUse\" patternContentUnits=\"objectBoundingBox\" patternTransform=\"scale(2)\"><rect width=\"5\" height=\"5\"/></pattern>",
        "<clipPath id=\"cp\" clipPathUnits=\"objectBoundingBox\"><circle cx=\"0.5\" cy=\"0.5\" r=\"0.5\"/></clipPath>",
        "<mask id=\"mk\" maskUnits=\"userSpaceOnUse\" maskContentUnits=\"userSpaceOnUse\" mask-type=\"alpha\"><rect width=\"10\" height=\"10\"/></mask>",
        "<marker id=\"arr\" viewBox=\"0 0 10 10\" refX=\"right\" refY=\"center\" markerWidth=\"6\" markerHeight=\"6\" markerUnits=\"strokeWidth\" orient=\"auto-start-reverse\"><path d=\"M 0 0 L 10 5 L 0 10 Z\"/></marker>",
        "<symbol id=\"sym\" viewBox=\"0 0 24 24\" refX=\"center\" refY=\"bottom\" width=\"24\" height=\"24\"><circle cx=\"12\" cy=\"12\" r=\"10\"/></symbol>",
        "</defs>",
        "<style media=\"screen\" type=\"text/css\">.a { fill: red; }</style>",
        "<svg x=\"5\" y=\"6\" width=\"50\" height=\"50\"><use href=\"#sym\" x=\"1\" y=\"2\"/></svg>",
        "<switch><a href=\"#top\" target=\"_self\" download=\"out.svg\" rel=\"noopener\"><image href=\"pic.png\" width=\"10\" height=\"10\"/></a></switch>",
        "<view id=\"v1\" viewBox=\"0 0 50 50\"/>",
        "<desc>Chart description</desc>",
        "<metadata><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><rdf:Description/></rdf:RDF></metadata>",
        "<foreignObject x=\"0\" y=\"0\" width=\"80\" height=\"40\"><div xmlns=\"http://www.w3.org/1999/xhtml\">Hello HTML</div></foreignObject>",
        "</svg>",
        "<!-- epilog comment -->"
      ]
      val d = Svg.parse (Svg.toString (Svg.parse src))
      val ch = #children (#root d)
      val defsKids =
        case ch of
          Svg.Defs {children, ...} :: _ => children
        | _ => []
    in
      check ("prolog and epilog comments preserved",
             List.length (#prolog d) = 1 andalso List.length (#epilog d) = 1);
      check ("7 defs items parsed", List.length defsKids = 7);
      check ("linearGradient with transform, reflect, 2 stops",
             case List.nth (defsKids, 0) of
               Svg.LinearGradient {gradientUnits = SOME Svg.ObjectBoundingBox,
                                   gradientTransform = [SvgTransform.Rotate _],
                                   spreadMethod = SOME Svg.Reflect,
                                   stops = [s1, s2], ...} =>
                 approx (1e~6, #offset s1, 0.0) andalso approx (1e~6, #offset s2, 1.0)
             | _ => false);
      check ("radialGradient with SVG 2 fr and href",
             case List.nth (defsKids, 1) of
               Svg.RadialGradient {fr = SOME (CssValue.DimLen (frV, CssValue.Percent)),
                                   href = SOME "#lg", ...} => approx (1e~6, frV, 5.0)
             | _ => false);
      check ("pattern with units and transform",
             case List.nth (defsKids, 2) of
               Svg.Pattern {patternUnits = SOME Svg.UserSpaceOnUse,
                            patternContentUnits = SOME Svg.ObjectBoundingBox,
                            patternTransform = [SvgTransform.Scale _],
                            children = [_], ...} => true
             | _ => false);
      check ("clipPath",
             case List.nth (defsKids, 3) of
               Svg.ClipPath {clipPathUnits = SOME Svg.ObjectBoundingBox, children = [_], ...} => true
             | _ => false);
      check ("mask with mask-type=alpha",
             case List.nth (defsKids, 4) of
               Svg.Mask {maskType = SOME Svg.MaskAlpha, children = [_], ...} => true
             | _ => false);
      check ("marker with refX=right, refY=center, orient=auto-start-reverse",
             case List.nth (defsKids, 5) of
               Svg.Marker {refX = SOME Svg.RefRight, refY = SOME Svg.RefCenter,
                           orient = SOME Svg.OrientAutoStartReverse, ...} => true
             | _ => false);
      check ("symbol with refX=center, refY=bottom",
             case List.nth (defsKids, 6) of
               Svg.Symbol {refX = SOME Svg.RefCenter, refY = SOME Svg.RefBottom, ...} => true
             | _ => false);
      check ("style parsed into CssSheet.t",
             case List.nth (ch, 1) of
               Svg.StyleSheet {media = SOME "screen", cssType = SOME "text/css", sheet, ...} =>
                 List.length sheet = 1
             | _ => false);
      check ("nested svg with use",
             case List.nth (ch, 2) of
               Svg.SvgEl {children = [Svg.Use {href = "#sym", ...}], ...} => true
             | _ => false);
      check ("switch -> anchor -> image",
             case List.nth (ch, 3) of
               Svg.Switch {children = [Svg.Anchor {href = SOME "#top", download = SOME "out.svg",
                                                   rel = SOME "noopener",
                                                   children = [Svg.Image {href = SOME "pic.png", ...}], ...}], ...} => true
             | _ => false);
      check ("view, desc, metadata, foreignObject preserved",
             (case List.nth (ch, 4) of Svg.View {viewBox = SOME _, ...} => true | _ => false)
             andalso (case List.nth (ch, 5) of Svg.Desc {text = "Chart description", ...} => true | _ => false)
             andalso (case List.nth (ch, 6) of Svg.Metadata {xmlChildren = [Xml.Element _], ...} => true | _ => false)
             andalso (case List.nth (ch, 7) of Svg.ForeignObject {xmlChildren = [Xml.Element _], ...} => true | _ => false))
    end

  fun all17FiltersAndSmilAnimations () =
    let
      val src = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\">",
        "<defs><filter id=\"fAll\" filterUnits=\"userSpaceOnUse\" primitiveUnits=\"objectBoundingBox\">",
        "<feBlend in=\"SourceGraphic\" in2=\"BackgroundImage\" mode=\"multiply\" result=\"b\"/>",
        "<feColorMatrix in=\"b\" type=\"saturate\" values=\"0.5\" result=\"cm\"/>",
        "<feComponentTransfer in=\"cm\" result=\"ct\"><feFuncR type=\"linear\" slope=\"1.2\"/></feComponentTransfer>",
        "<feComposite in=\"ct\" in2=\"b\" operator=\"arithmetic\" k1=\"0\" k2=\"1\" k3=\"0.5\" k4=\"0\" result=\"comp\"/>",
        "<feConvolveMatrix in=\"comp\" order=\"3 3\" kernelMatrix=\"0 -1 0 -1 5 -1 0 -1 0\" result=\"conv\"/>",
        "<feDiffuseLighting in=\"conv\" surfaceScale=\"2\" diffuseConstant=\"1.5\" result=\"dl\"><feDistantLight azimuth=\"45\" elevation=\"60\"/></feDiffuseLighting>",
        "<feDisplacementMap in=\"dl\" in2=\"conv\" scale=\"10\" xChannelSelector=\"R\" yChannelSelector=\"G\" result=\"dm\"/>",
        "<feDropShadow in=\"dm\" dx=\"2\" dy=\"3\" stdDeviation=\"4 5\" flood-color=\"#000000\" flood-opacity=\"0.4\" result=\"ds\"/>",
        "<feFlood flood-color=\"#ff0000\" flood-opacity=\"0.5\" result=\"fl\"/>",
        "<feGaussianBlur in=\"fl\" stdDeviation=\"2.5\" edgeMode=\"duplicate\" result=\"gb\"/>",
        "<feImage href=\"tex.png\" preserveAspectRatio=\"none\" result=\"img\"/>",
        "<feMerge result=\"mg\"><feMergeNode in=\"ds\"/><feMergeNode in=\"gb\"/></feMerge>",
        "<feMorphology in=\"mg\" operator=\"dilate\" radius=\"1 2\" result=\"mo\"/>",
        "<feOffset in=\"mo\" dx=\"3\" dy=\"-2\" result=\"off\"/>",
        "<feSpecularLighting in=\"off\" surfaceScale=\"1\" specularConstant=\"0.8\" specularExponent=\"20\" result=\"sl\"><fePointLight x=\"10\" y=\"20\" z=\"30\"/></feSpecularLighting>",
        "<feTile in=\"sl\" result=\"tl\"/>",
        "<feTurbulence baseFrequency=\"0.05 0.1\" numOctaves=\"3\" seed=\"42\" type=\"fractalNoise\" result=\"tb\"/>",
        "<feCustomExtra foo=\"bar\"/>",
        "</filter></defs>",
        "<rect width=\"10\" height=\"10\">",
        "<animate attributeName=\"x\" from=\"0\" to=\"50\" dur=\"2s\" begin=\"0s\" repeatCount=\"indefinite\" fill=\"freeze\" calcMode=\"paced\"/>",
        "<set attributeName=\"visibility\" to=\"visible\" begin=\"1s\"/>",
        "<animateMotion dur=\"3s\" path=\"M 0 0 L 10 10\" rotate=\"auto\"><mpath href=\"#p1\"/></animateMotion>",
        "<animateTransform attributeName=\"transform\" type=\"rotate\" values=\"0;360\" dur=\"4s\" keyTimes=\"0;1\"/>",
        "<animateColor attributeName=\"fill\" from=\"red\" to=\"blue\" dur=\"1s\"/>",
        "</rect>",
        "</svg>"
      ]
      val d = Svg.parse (Svg.toString (Svg.parse src))
      val prims =
        case #children (#root d) of
          Svg.Defs {children = [Svg.Filter {primitives, ...}], ...} :: _ => primitives
        | _ => []
      val anims =
        case #children (#root d) of
          _ :: Svg.Shape {children, ...} :: _ => children
        | _ => []
    in
      check ("all 17 fe* primitives + FeRaw = 18", List.length prims = 18);
      check ("feBlend", case List.nth (prims, 0) of Svg.FeBlend {mode = "multiply", ...} => true | _ => false);
      check ("feColorMatrix", case List.nth (prims, 1) of Svg.FeColorMatrix {matrixType = "saturate", values = [v], ...} => approx (1e~6, v, 0.5) | _ => false);
      check ("feComponentTransfer", case List.nth (prims, 2) of Svg.FeComponentTransfer {funcs = [_], ...} => true | _ => false);
      check ("feComposite k1..k4", case List.nth (prims, 3) of Svg.FeComposite {operator = "arithmetic", k = SOME (_, k2, k3, _), ...} => approx (1e~6, k2, 1.0) andalso approx (1e~6, k3, 0.5) | _ => false);
      check ("feConvolveMatrix", case List.nth (prims, 4) of Svg.FeConvolveMatrix {order = (3, 3), kernel, ...} => List.length kernel = 9 | _ => false);
      check ("feDiffuseLighting", case List.nth (prims, 5) of Svg.FeDiffuseLighting {light = SOME _, ...} => true | _ => false);
      check ("feDisplacementMap", case List.nth (prims, 6) of Svg.FeDisplacementMap {xChannel = SOME "R", yChannel = SOME "G", ...} => true | _ => false);
      check ("feDropShadow", case List.nth (prims, 7) of Svg.FeDropShadow {stdDeviation = (sx, SOME sy), ...} => approx (1e~6, sx, 4.0) andalso approx (1e~6, sy, 5.0) | _ => false);
      check ("feFlood", case List.nth (prims, 8) of Svg.FeFlood {floodColor = SOME _, floodOpacity = SOME fo, ...} => approx (1e~6, fo, 0.5) | _ => false);
      check ("feGaussianBlur", case List.nth (prims, 9) of Svg.FeGaussianBlur {stdDeviation = (sd, NONE), edgeMode = SOME "duplicate", ...} => approx (1e~6, sd, 2.5) | _ => false);
      check ("feImage", case List.nth (prims, 10) of Svg.FeImage {href = SOME "tex.png", ...} => true | _ => false);
      check ("feMerge", case List.nth (prims, 11) of Svg.FeMerge {nodes = ["ds", "gb"], ...} => true | _ => false);
      check ("feMorphology", case List.nth (prims, 12) of Svg.FeMorphology {operator = "dilate", radius = (rx, SOME ry), ...} => approx (1e~6, rx, 1.0) andalso approx (1e~6, ry, 2.0) | _ => false);
      check ("feOffset", case List.nth (prims, 13) of Svg.FeOffset {dx = SOME dx, dy = SOME dy, ...} => approx (1e~6, dx, 3.0) andalso approx (1e~6, dy, ~2.0) | _ => false);
      check ("feSpecularLighting", case List.nth (prims, 14) of Svg.FeSpecularLighting {specularExponent = SOME se, light = SOME _, ...} => approx (1e~6, se, 20.0) | _ => false);
      check ("feTile", case List.nth (prims, 15) of Svg.FeTile {in1 = SOME "sl", ...} => true | _ => false);
      check ("feTurbulence", case List.nth (prims, 16) of Svg.FeTurbulence {numOctaves = SOME 3, turbType = SOME "fractalNoise", ...} => true | _ => false);
      check ("FeRaw preserved", case List.nth (prims, 17) of Svg.FeRaw e => #localName (#name e) = "feCustomExtra" | _ => false);
      check ("all 5 SMIL animations round-tripped with extraXml intact",
             List.length anims = 5
             andalso (case List.nth (anims, 0) of
                        Svg.Anim {kind = Svg.Animate, attributeName = SOME "x", fillMode = SOME "freeze", extraXml, ...} =>
                          List.exists (fn a => #localName (#name a) = "calcMode" andalso #value a = "paced") (#attributes extraXml)
                      | _ => false)
             andalso (case List.nth (anims, 1) of Svg.Anim {kind = Svg.SetAnim, ...} => true | _ => false)
             andalso (case List.nth (anims, 2) of
                        Svg.Anim {kind = Svg.AnimateMotion, extraXml, ...} =>
                          List.length (#children extraXml) = 1
                      | _ => false)
             andalso (case List.nth (anims, 3) of
                        Svg.Anim {kind = Svg.AnimateTransform, values = SOME "0;360", extraXml, ...} =>
                          List.exists (fn a => #localName (#name a) = "type" andalso #value a = "rotate") (#attributes extraXml)
                      | _ => false)
             andalso (case List.nth (anims, 4) of Svg.Anim {kind = Svg.AnimateColor, ...} => true | _ => false))
    end

  fun hrefPrecedenceLosslessVendorAndSvg11 () =
    let
      val src = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" ",
        "xmlns:xlink=\"http://www.w3.org/1999/xlink\" ",
        "xmlns:inkscape=\"http://www.inkscape.org/namespaces/inkscape\" ",
        "xmlns:sodipodi=\"http://sodipodi.sourceforge.net/DTD/sodipodi-0.dtd\">",
        "<sodipodi:namedview id=\"base\"/>",
        "<defs>",
        "<font id=\"legacyFont\"><glyph unicode=\"A\"/></font>",
        "<linearGradient id=\"g1\"><stop offset=\"0\" stop-color=\"rgba(255, 0, 0, 0.5)\" stop-opacity=\"0.5\"/></linearGradient>",
        "<filter id=\"f1\"><feFlood flood-color=\"rgba(0, 255, 0, 0.5)\" flood-opacity=\"0.4\"/></filter>",
        "</defs>",
        "<g id=\"layer1\" class=\"plot main\" lang=\"en\" tabindex=\"0\" aria-label=\"Main layer\" role=\"group\" ",
        "data-series=\"alpha\" inkscape:label=\"Layer 1\" style=\"cursor: pointer\" ",
        "fill=\"rgba(0, 0, 255, 0.5)\" fill-opacity=\"0.5\">",
        "<use xlink:href=\"#old\" href=\"#new\" x=\"10\" y=\"20\"/>",
        "<a xlink:href=\"https://old.example\" href=\"https://new.example\"><rect width=\"5\" height=\"5\"/></a>",
        "<image xlink:href=\"legacy.png\" width=\"10\" height=\"10\"/>",
        "</g>",
        "</svg>"
      ]
      val d = Svg.parse src
      val wcfg11 : Svg.write_config = {
        profile = Svg.Svg1_1,
        precision = 4,
        writeXmlDecl = false,
        pretty = false,
        prettyWidth = 80,
        compactPaths = false,
        gzipLevel = Deflate.Default
      }
      val out2 = Svg.toString d
      val out11 = Svg.write wcfg11 d
      val dFrom11 = Svg.parse out11
      val noLinkSvg = Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><rect width=\"5\" height=\"5\"/></svg>"
      val out11NoLink = Svg.write wcfg11 noLinkSvg
    in
      (* SVG 2 section 5.12: bare href wins over xlink:href *)
      check ("href beats xlink:href on <use> and <a>; xlink:href fallback on <image>",
             case #children (#root d) of
               _ :: _ :: Svg.Group {common, children = [
                 Svg.Use {href = "#new", ...},
                 Svg.Anchor {href = SOME "https://new.example", ...},
                 Svg.Image {href = SOME "legacy.png", ...}
               ]} :: _ =>
                 #id common = SOME "layer1"
                 andalso #classes common = ["plot", "main"]
                 andalso #lang common = SOME "en"
                 andalso #tabindex common = SOME 0
                 andalso #ariaLabel common = SOME "Main layer"
                 andalso #role common = SOME "group"
                 andalso #dataAttrs common = [("series", "alpha")]
                 andalso List.exists (fn a => #localName (#name a) = "label" andalso #value a = "Layer 1")
                           (#extraAttrs common)
             | _ => false);
      (* Lossless RawElement preservation of sodipodi:namedview and legacy <font> *)
      check ("RawElement preserves sodipodi:namedview and legacy <font>",
             case #children (#root dFrom11) of
               Svg.RawElement e1 :: Svg.Defs {children = Svg.RawElement e2 :: _, ...} :: _ =>
                 #localName (#name e1) = "namedview" andalso #localName (#name e2) = "font"
             | _ => false);
      (* SVG 2 output omits version, emits bare href, omits unused xmlns:xlink *)
      check ("Svg2 omits version and unused xmlns:xlink, emits bare href",
             not (String.isSubstring "version=\"1.1\"" out2)
             andalso not (String.isSubstring "xmlns:xlink=" out2)
             andalso String.isSubstring "href=\"#new\"" out2
             andalso String.isSubstring "inkscape:label=\"Layer 1\"" out2);
      (* SVG 1.1 output emits version=1.1, auto xmlns:xlink, xlink:href, xml:lang, and color/opacity downgrade *)
      check ("Svg1_1 emits version=1.1, auto xmlns:xlink, xlink:href, xml:lang",
             String.isSubstring "version=\"1.1\"" out11
             andalso String.isSubstring "xmlns:xlink=\"http://www.w3.org/1999/xlink\"" out11
             andalso String.isSubstring "xlink:href=\"#new\"" out11
             andalso String.isSubstring "xml:lang=\"en\"" out11);
      check ("Svg1_1 downgrades fill, stop-color, and flood-color multiplicatively",
             String.isSubstring "fill=\"#0000ff\" fill-opacity=\"0.25\"" out11
             andalso String.isSubstring "stop-color=\"#ff0000\" stop-opacity=\"0.25\"" out11
             andalso String.isSubstring "flood-color=\"#00ff00\" flood-opacity=\"0.2\"" out11);
      check ("Svg1_1 omits xmlns:xlink when no xlink attrs exist",
             String.isSubstring "version=\"1.1\"" out11NoLink
             andalso not (String.isSubstring "xmlns:xlink=" out11NoLink))
    end

  fun auditRegressions () =
    let
      (* 1. write_config profile = Svg.Auto honors #profile doc = Svg1_1 *)
      val d11 =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" version=\"1.1\"><use xlink:href=\"#a\"/></svg>"
      val wcfgAuto : Svg.write_config = {
        profile = Svg.Auto,
        precision = 4,
        writeXmlDecl = false,
        pretty = false,
        prettyWidth = 80,
        compactPaths = false,
        gzipLevel = Deflate.Default
      }
      val outAuto11 = Svg.write wcfgAuto d11
      val d2 = Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><use href=\"#a\"/></svg>"
      val outAuto2 = Svg.write wcfgAuto d2

      (* 2. Int.minInt parses cleanly in tabindex without Overflow *)
      val minIntAscii =
        case Int.minInt of
          SOME m =>
            let val s = Int.toString m
            in
              if String.size s > 0 andalso String.sub (s, 0) = #"~" then
                "-" ^ String.extract (s, 1, NONE)
              else s
            end
        | NONE => "-2147483648"
      val dMinTab =
        Svg.parse ("<svg xmlns=\"http://www.w3.org/2000/svg\"><rect tabindex=\"" ^ minIntAscii ^ "\" width=\"5\" height=\"5\"/></svg>")
      val parsedTab =
        case #children (#root dMinTab) of
          [Svg.Shape {common, ...}] => #tabindex common
        | _ => NONE

      (* 3. 1600-deep <g> tree stack-safe in toXml, fromXml, and pretty *)
      fun buildDeepG (0, acc) = acc
        | buildDeepG (k, acc) =
            buildDeepG (k - 1, Svg.Group {common = Svg.emptyCommon, children = [acc]})
      val leaf = Svg.Shape {
        shape = Svg.Rect {
          x = NONE, y = NONE,
          width = CssValue.DimLen (10.0, CssValue.Px),
          height = CssValue.DimLen (5.0, CssValue.Px),
          rx = NONE, ry = NONE
        },
        common = Svg.emptyCommon,
        children = []
      }
      val deepDoc : Svg.document = {
        profile = Svg.Svg2,
        baseUri = NONE,
        prolog = [],
        root = {
          width = NONE, height = NONE, viewBox = NONE, preserveAspectRatio = NONE,
          namespaces = [], common = Svg.emptyCommon,
          children = [buildDeepG (1600, leaf)]
        },
        epilog = []
      }
      val deepXml = Svg.toXml Svg.defaultWriteConfig deepDoc
      val deepRt = Svg.fromXml Svg.defaultParseConfig deepXml
      val deepPretty = Svg.pretty 80 deepRt
      fun countDepth (n, acc) =
        case n of
          Svg.Group {children = [ch], ...} => countDepth (ch, acc + 1)
        | _ => acc
      val rtDepth =
        case #children (#root deepRt) of
          [top] => countDepth (top, 0)
        | _ => ~1
    in
      check ("write profile=Auto emits SVG 1.1 for Svg1_1 doc",
             String.isSubstring "version=\"1.1\"" outAuto11
             andalso String.isSubstring "xlink:href=\"#a\"" outAuto11);
      check ("write profile=Auto emits SVG 2 for Svg2 doc",
             not (String.isSubstring "version=\"1.1\"" outAuto2)
             andalso String.isSubstring "href=\"#a\"" outAuto2);
      check ("Int.minInt parses in tabindex without Overflow",
             case Int.minInt of
               SOME m => parsedTab = SOME m
             | NONE => isSome parsedTab);
      check ("1600-deep <g> tree round-trips via toXml/fromXml and pretty-prints",
             rtDepth = 1600 andalso String.isSubstring "<rect" deepPretty)
    end

  val tests =
    Test.describe "svg/dom"
      [Test.it "root-validation-and-profiles" rootValidationAndProfiles,
       Test.it "all-7-shapes-and-compact-paths" all7ShapesAndCompactPaths,
       Test.it "text-and-pretty-whitespace" textAndPrettyWhitespace,
       Test.it "gradients-patterns-masks-markers-structure" gradientsPatternsMasksMarkersAndStructure,
       Test.it "all-17-filters-and-smil-animations" all17FiltersAndSmilAnimations,
       Test.it "href-precedence-lossless-vendor-and-svg11" hrefPrecedenceLosslessVendorAndSvg11,
       Test.it "audit-regressions" auditRegressions]
end

structure SvgDomTestsMain = Main (struct val name = "svg/dom" val tests = SvgDomTests.tests end)
val () = SvgDomTestsMain.main ()

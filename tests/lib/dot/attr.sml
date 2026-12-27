(* libraries: test/unit color dot *)
(* Unit tests for DotAttr typed attributes and X11 / ColorBrewer resolution. *)
structure DotAttrTests =
struct
  val check = Expect.that

  fun testColorResolution () =
    let
      val cHex6 = DotAttr.resolveColor NONE "#1a2b3c"
      val cHex8 = DotAttr.resolveColor NONE "#1a2b3c80"
      val cInlineBrewer = DotAttr.resolveColor NONE "/blues5/3"
      val cSchemeBrewer = DotAttr.resolveColor (SOME "set19") "1"
      val cDiverging = DotAttr.resolveColorScheme "rdylbu11" 6
      val cSteel3 = DotAttr.resolveColor NONE "steelblue3"
      val cLightGold2 = DotAttr.resolveColor NONE "lightgoldenrod2"
      val cGray50 = DotAttr.resolveColor NONE "gray50"
      val cHsv = DotAttr.resolveColor NONE "0.0 1.0 1.0"
      val cNone = DotAttr.resolveColor NONE "none"
    in
      check ("#rrggbb parsed", Option.map Color.toHex cHex6 = SOME "#1a2b3c");
      check ("#rrggbbaa parsed", Option.map Color.toHex cHex8 = SOME "#1a2b3c80");
      check ("/blues5/3 matches Graphviz #6baed6", Option.map Color.toHex cInlineBrewer = SOME "#6baed6");
      check ("set19 index 1 matches #e41a1c", Option.map Color.toHex cSchemeBrewer = SOME "#e41a1c");
      check ("rdylbu11 index 6 matches #ffffbf", Option.map Color.toHex cDiverging = SOME "#ffffbf");
      check ("X11 steelblue3 matches #4f94cd", Option.map Color.toHex cSteel3 = SOME "#4f94cd");
      check ("X11 lightgoldenrod2 matches #eedc82", Option.map Color.toHex cLightGold2 = SOME "#eedc82");
      check ("X11 gray50 resolved", Option.isSome cGray50);
      check ("HSV red resolved to #ff0000", Option.map Color.toHex cHsv = SOME "#ff0000");
      check ("none resolved to transparent", Option.map Color.toHex cNone = SOME "#00000000")
    end

  fun testTypedAttributesAndGeometry () =
    let
      val ga = DotAttr.parseGraphAttrs [
        DotAst.attr ("rankdir", DotAst.Ident "LR"),
        DotAst.attr ("splines", DotAst.Ident "ortho"),
        DotAst.attr ("overlap", DotAst.Ident "prism"),
        DotAst.attr ("nodesep", DotAst.Numeral "0.5"),
        DotAst.attr ("ranksep", DotAst.Numeral "1.25"),
        DotAst.attr ("bb", DotAst.Quoted "0,0,200,100"),
        DotAst.attr ("compound", DotAst.Ident "true")
      ]
      val na = DotAttr.parseNodeAttrs [
        DotAst.attr ("shape", DotAst.Ident "Mrecord"),
        DotAst.attr ("style", DotAst.Quoted "filled,rounded"),
        DotAst.attr ("colorscheme", DotAst.Ident "blues5"),
        DotAst.attr ("fillcolor", DotAst.Ident "2"),
        DotAst.attr ("pos", DotAst.Quoted "50,60!"),
        DotAst.attr ("label", DotAst.Html "<B>Node</B>")
      ]
      val ea = DotAttr.parseEdgeAttrs [
        DotAst.attr ("arrowhead", DotAst.Ident "odiamondnormal"),
        DotAst.attr ("dir", DotAst.Ident "both"),
        DotAst.attr ("minlen", DotAst.Numeral "2"),
        DotAst.attr ("weight", DotAst.Numeral "3.5"),
        DotAst.attr ("pos", DotAst.Quoted "s,0,0 e,10,20 2,4 5,10 8,16")
      ]
      val expanded = DotAttr.expandLabel {
        label = "\\N@\\G (\\T->\\H)",
        nodeName = "n1",
        edgeName = "e1",
        graphName = "G",
        tailName = "a",
        headName = "b"
      }
    in
      check ("graph rankdir LR & splines ortho",
             #rankdir ga = SOME DotAttr.RankLR
             andalso #splines ga = SOME DotAttr.SplinesOrtho
             andalso #overlap ga = SOME DotAttr.OverlapPrism
             andalso #compound ga = SOME true);
      check ("node Mrecord + style + brewer fill + html label",
             #shape na = SOME DotAttr.ShapeMrecord
             andalso length (#style na) = 2
             andalso Option.map Color.toHex (#fillcolor na) = SOME "#bdd7e7"
             andalso (case #label na of SOME (DotAttr.HtmlLabel _) => true | _ => false));
      check ("edge dir both, minlen 2, spline_pos",
             #dir ea = SOME DotAttr.DirBoth
             andalso #minlen ea = SOME 2
             andalso (case #pos ea of
                        SOME {startPt = SOME _, endPt = SOME _, points} => length points = 3
                      | _ => false));
      check ("expandLabel expands Graphviz macros", expanded = "n1@G (a->b)")
    end

  fun testStrictParsingWeightedColorsAndMerge () =
    let
      fun raisesAttr (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle DotError.DotError {code = DotError.AttrError, ...} => true
             | _ => false
      val weighted = DotAttr.resolveColor NONE "red;0.5:blue;0.5"
      val hugeGray = DotAttr.resolveColor NONE "gray9999999999999999999999999"
      val hugeBrewer = DotAttr.resolveColor (SOME "blues5") "9999999999999999999999999"
      (* Large mergeRaw (uses StringTable O(n+m) path) preserves order & last-write-wins *)
      val baseAttrs = List.tabulate (25, fn i => DotAst.attr ("k" ^ Int.toString i, DotAst.Ident ("v" ^ Int.toString i)))
      val deltaAttrs = [DotAst.attr ("k5", DotAst.Ident "updated5"), DotAst.attr ("kNew", DotAst.Ident "vNew")]
      val merged = DotAttr.mergeNodeAttrs (DotAttr.parseNodeAttrs baseAttrs, deltaAttrs)
      val rawNames = List.map (fn {name, ...} => DotAst.idValue name) (#raw merged)
      val k5Val = Option.map (fn {value, ...} => DotAst.idValue value)
                    (List.find (fn {name, ...} => DotAst.idValue name = "k5") (#raw merged))
      (* Full round-trip of typed fields when raw = [] *)
      val eaClean = {
        style = [], color = NONE, fillcolor = NONE, fontcolor = NONE,
        colorscheme = SOME "blues5", fontname = NONE, fontsize = NONE, label = NONE,
        headlabel = SOME (DotAttr.TextLabel "H"), taillabel = NONE, xlabel = NONE,
        arrowhead = NONE, arrowtail = NONE, arrowsize = SOME 1.5, dir = NONE,
        penwidth = NONE, constraint = SOME false, minlen = SOME 3, weight = NONE,
        lhead = SOME "cluster_1", ltail = NONE, samehead = NONE, sametail = NONE,
        tailport = SOME "e", headport = SOME "w", pos = NONE, lp = NONE, raw = []
      }
      val eaBack = DotAttr.parseEdgeAttrs (DotAttr.edgeAttrsToAst eaClean)
    in
      check ("weighted colorList resolves primary color", Option.map Color.toHex weighted = SOME "#ff0000");
      check ("huge gray/brewer index returns NONE without Overflow",
             not (Option.isSome hugeGray) andalso not (Option.isSome hugeBrewer));
      check ("strict geometry parsers reject trailing junk and SML tilde",
             not (Option.isSome (DotAttr.parsePos "12abc,34"))
             andalso not (Option.isSome (DotAttr.parsePos "~1,2"))
             andalso not (Option.isSome (DotAttr.parseRect "0,0,10x,20"))
             andalso not (Option.isSome (DotAttr.parseMargin "1.5foo")));
      check ("strict int/real attrs reject overflow and trailing junk",
             raisesAttr (fn () => DotAttr.parseEdgeAttrs [DotAst.attr ("minlen", DotAst.Ident "99999999999999999999999")])
             andalso raisesAttr (fn () => DotAttr.parseEdgeAttrs [DotAst.attr ("minlen", DotAst.Ident "2abc")])
             andalso raisesAttr (fn () => DotAttr.parseNodeAttrs [DotAst.attr ("width", DotAst.Ident "1.5xyz")]));
      check ("large mergeRaw preserves first-seen order and updates in place",
             length (#raw merged) = 26
             andalso hd rawNames = "k0"
             andalso List.last rawNames = "kNew"
             andalso k5Val = SOME "updated5");
      check ("edgeAttrsToAst preserves extended typed fields when raw = []",
             #minlen eaBack = SOME 3
             andalso #constraint eaBack = SOME false
             andalso #lhead eaBack = SOME "cluster_1"
             andalso #tailport eaBack = SOME "e"
             andalso #headport eaBack = SOME "w"
             andalso #colorscheme eaBack = SOME "blues5")
    end

  val tests =
    Test.describe "dot/attr"
      [Test.it "color-resolution-x11-brewer-hsv" testColorResolution,
       Test.it "typed-attrs-geometry-and-macros" testTypedAttributesAndGeometry,
       Test.it "strict-parsing-weighted-colors-and-merge" testStrictParsingWeightedColorsAndMerge]
end

structure DotAttrTestsMain =
  Main (struct val name = "dot/attr" val tests = DotAttrTests.tests end)
val () = DotAttrTestsMain.main ()

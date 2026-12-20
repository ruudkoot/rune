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

  val tests =
    Test.describe "dot/attr"
      [Test.it "color-resolution-x11-brewer-hsv" testColorResolution,
       Test.it "typed-attrs-geometry-and-macros" testTypedAttributesAndGeometry]
end

structure DotAttrTestsMain =
  Main (struct val name = "dot/attr" val tests = DotAttrTests.tests end)
val () = DotAttrTestsMain.main ()

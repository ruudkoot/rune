(* libraries: test/unit unicode uri pretty color xml *)
(* M5 tests for CssCascade: svgRegistry completeness, Level 4 origin/importance/
   specificity cascade, presentation attributes below author rules, inheritance,
   CSS-wide keywords, @media/@supports/@namespace/@import Deny-by-default,
   shorthand expansion with var(), and cyclic --*/var(...) breaking. *)
structure CssCascadeTests =
struct
  val check = Expect.that

  val testPresRegistry : CssCascade.registry =
    CssCascade.registerAll [
      {name = "fill", inherited = true, initial = "black"},
      {name = "stroke", inherited = true, initial = "none"},
      {name = "stroke-width", inherited = true, initial = "1"},
      {name = "marker-start", inherited = true, initial = "none"},
      {name = "marker-mid", inherited = true, initial = "none"},
      {name = "marker-end", inherited = true, initial = "none"}
    ] CssCascade.coreRegistry

  val testPresCfg : CssCascade.config = {
    registry = testPresRegistry,
    media = #media CssCascade.defaultConfig,
    matchEnv = #matchEnv CssCascade.defaultConfig,
    userAgentSheets = [],
    authorSheets = [],
    importResolver = NONE,
    presAttrNames = List.filter (fn n =>
      n = "fill" orelse n = "stroke" orelse n = "stroke-width"
      orelse n = "opacity" orelse n = "color")
  }

  fun testCoreRegistryAndRegister () =
    let
      val inheritedCore = ["color", "font-family", "font-size", "font-weight", "font-style", "visibility", "white-space", "letter-spacing", "word-spacing"]
      val nonInheritedCore = ["opacity", "display", "overflow", "transform", "background-color", "width", "height"]
      fun checkInh p =
        case CssCascade.lookupProperty (CssCascade.coreRegistry, p) of
          SOME s => #inherited s
        | NONE => false
      fun checkNonInh p =
        case CssCascade.lookupProperty (CssCascade.coreRegistry, p) of
          SOME s => not (#inherited s)
        | NONE => false
    in
      check ("core inherited properties registered as inherited",
             List.all checkInh inheritedCore);
      check ("core non-inherited properties registered as non-inherited",
             List.all checkNonInh nonInheritedCore);
      check ("custom registry spot checks",
             Option.map #initial (CssCascade.lookupProperty (testPresRegistry, "fill")) = SOME "black"
             andalso Option.map #initial (CssCascade.lookupProperty (testPresRegistry, "stroke")) = SOME "none"
             andalso Option.map #initial (CssCascade.lookupProperty (testPresRegistry, "opacity")) = SOME "1"
             andalso Option.map #initial (CssCascade.lookupProperty (testPresRegistry, "visibility")) = SOME "visible");
      check ("emptyRegistry and register",
             not (Option.isSome (CssCascade.lookupProperty (CssCascade.emptyRegistry, "fill")))
             andalso Option.isSome (CssCascade.lookupProperty
               (CssCascade.register {name = "custom-prop", inherited = true, initial = "auto"}
                  CssCascade.emptyRegistry,
                "CUSTOM-PROP")))
    end

  fun testOriginImportanceSpecificity () =
    let
      val doc = Xml.parse
        ("<svg>"
         ^ "<style>"
         ^ "  * { fill: blue; stroke: gray; }"
         ^ "  rect { fill: green; }"
         ^ "  .box { fill: orange; }"
         ^ "  #target { fill: purple; }"
         ^ "  .imp { stroke: cyan !important; color: magenta !important; }"
         ^ "</style>"
         ^ "<rect id=\"p\" fill=\"red\"/>"
         ^ "<rect id=\"target\" class=\"box imp\" fill=\"red\" style=\"fill: yellow; stroke: brown; color: lime !important\"/>"
         ^ "</svg>")
      val uaSheet = CssSheet.parse "rect { fill: black; color: white !important; }"
      val cfg : CssCascade.config = {
        registry = #registry testPresCfg,
        media = #media testPresCfg,
        matchEnv = #matchEnv testPresCfg,
        userAgentSheets = [uaSheet],
        authorSheets = [],
        importResolver = NONE,
        presAttrNames = #presAttrNames testPresCfg
      }
      val styles = XmlCssCascade.cascadeDocument cfg doc
      (* Preorder indices: 0=svg, 1=style, 2=rect#p, 3=rect#target *)
      val sP = Vector.sub (styles, 2)
      val sTarget = Vector.sub (styles, 3)
    in
      check ("preorder vector has 4 elements", Vector.length styles = 4);
      check ("author universal * beats presentation attribute fill='red'",
             CssCascade.get (sP, "fill") = SOME "green");
      check ("presentation attribute beats UA normal when no author rule matches",
             let
               val doc2 = Xml.parse "<svg><rect fill=\"red\"/></svg>"
               val st2 = XmlCssCascade.cascadeDocument cfg doc2
             in
               CssCascade.get (Vector.sub (st2, 1), "fill") = SOME "red"
             end);
      check ("* (0,0,0) alone still beats presentation attribute",
             let
               val doc3 = Xml.parse "<svg><style>* { fill: blue; }</style><rect fill=\"red\"/></svg>"
               val st3 = XmlCssCascade.cascadeDocument testPresCfg doc3
             in
               CssCascade.get (Vector.sub (st3, 2), "fill") = SOME "blue"
             end);
      check ("inline style beats #id selector",
             CssCascade.get (sTarget, "fill") = SOME "yellow");
      check ("author !important beats inline normal",
             CssCascade.get (sTarget, "stroke") = SOME "cyan");
      check ("UA !important beats inline !important and author !important",
             CssCascade.get (sTarget, "color") = SOME "white")
    end

  fun testInheritanceKeywordsAndShorthands () =
    let
      val doc = Xml.parse
        ("<svg fill=\"navy\" opacity=\"0.5\" style=\"--brand: teal; --m: url(#dot)\">"
         ^ "<g style=\"font: italic bold 18px/1.4 Georgia, serif; overflow: hidden; marker: var(--m)\">"
         ^ "  <rect id=\"r1\"/>"
         ^ "  <rect id=\"r2\" style=\"fill: initial; opacity: inherit; font-weight: unset\"/>"
         ^ "  <rect id=\"r3\" style=\"fill: revert\"/>"
         ^ "</g>"
         ^ "</svg>")
      val uaSheet = CssSheet.parse "#r3 { fill: silver; }"
      val cfg : CssCascade.config = {
        registry = #registry testPresCfg,
        media = #media testPresCfg,
        matchEnv = #matchEnv testPresCfg,
        userAgentSheets = [uaSheet],
        authorSheets = [CssSheet.parse "#r3 { fill: gold; }"],
        importResolver = NONE,
        presAttrNames = #presAttrNames testPresCfg
      }
      val styles = XmlCssCascade.cascadeDocument cfg doc
      (* 0=svg, 1=g, 2=r1, 3=r2, 4=r3 *)
      val sG = Vector.sub (styles, 1)
      val sR1 = Vector.sub (styles, 2)
      val sR2 = Vector.sub (styles, 3)
      val sR3 = Vector.sub (styles, 4)
    in
      check ("inherited fill and font-size propagate through <g> to <rect>",
             CssCascade.get (sR1, "fill") = SOME "navy"
             andalso CssCascade.get (sR1, "font-size") = SOME "18px"
             andalso CssCascade.get (sR1, "font-style") = SOME "italic"
             andalso CssCascade.get (sR1, "font-weight") = SOME "bold"
             andalso CssCascade.get (sR1, "font-family") = SOME "Georgia, serif");
      check ("non-inherited opacity and overflow do not inherit to child",
             CssCascade.get (sG, "overflow") = SOME "hidden"
             andalso CssCascade.get (sG, "overflow-x") = SOME "hidden"
             andalso CssCascade.get (sR1, "overflow") = SOME "visible"
             andalso CssCascade.get (sR1, "opacity") = SOME "1");
      check ("pending var() shorthand marker: var(--m) expands after substitution and inherits",
             CssCascade.get (sG, "marker-start") = SOME "url(#dot)"
             andalso CssCascade.get (sG, "marker-mid") = SOME "url(#dot)"
             andalso CssCascade.get (sG, "marker-end") = SOME "url(#dot)"
             andalso CssCascade.get (sR1, "marker-start") = SOME "url(#dot)");
      check ("initial resets fill to black, inherit copies opacity, unset inherits font-weight",
             CssCascade.get (sR2, "fill") = SOME "black"
             andalso CssCascade.get (sR2, "opacity") = SOME "1" (* parent <g> has opacity 1 *)
             andalso CssCascade.get (sR2, "font-weight") = SOME "bold");
      check ("revert falls back to UA stylesheet value",
             CssCascade.get (sR3, "fill") = SOME "silver");
      check ("custom property inherits to descendants",
             CssCascade.getCustom (sR1, "--brand") = SOME "teal")
    end

  fun testMediaSupportsNamespaceAndImport () =
    let
      val doc = Xml.parse
        ("<svg xmlns=\"http://www.w3.org/2000/svg\">"
         ^ "<style>"
         ^ "  @import \"ext.css\";"
         ^ "  @namespace s \"http://www.w3.org/2000/svg\";"
         ^ "  s|rect { fill: #111111; }"
         ^ "  @media (prefers-color-scheme: dark) { s|rect { fill: #eeeeee; } }"
         ^ "  @supports (stroke-width: 2px) and selector(:has(*)) { s|rect { stroke: green; } }"
         ^ "  @supports (nonexistent-prop: 1) { s|rect { stroke: red; } }"
         ^ "</style>"
         ^ "<rect/>"
         ^ "</svg>")
      val darkEnv : CssMedia.env = {
        mediaType = CssMedia.MediaScreen,
        widthPx = 800.0,
        heightPx = 600.0,
        resolutionDpi = 96.0,
        colorScheme = CssMedia.Dark,
        reducedMotion = false
      }
      val cfgLight = testPresCfg
      val cfgDark : CssCascade.config = {
        registry = #registry cfgLight,
        media = darkEnv,
        matchEnv = #matchEnv cfgLight,
        userAgentSheets = [],
        authorSheets = [],
        importResolver = NONE,
        presAttrNames = #presAttrNames cfgLight
      }
      val cfgWithImport : CssCascade.config = {
        registry = #registry cfgLight,
        media = #media cfgLight,
        matchEnv = #matchEnv cfgLight,
        userAgentSheets = [],
        authorSheets = [],
        importResolver = SOME (fn "ext.css" => SOME "@import \"ext.css\"; rect { opacity: 0.25; }" | _ => NONE),
        presAttrNames = #presAttrNames cfgLight
      }
      val stLight = Vector.sub (XmlCssCascade.cascadeDocument cfgLight doc, 2)
      val stDark = Vector.sub (XmlCssCascade.cascadeDocument cfgDark doc, 2)
      val stImp = Vector.sub (XmlCssCascade.cascadeDocument cfgWithImport doc, 2)
    in
      check ("@namespace + @media light vs dark",
             CssCascade.get (stLight, "fill") = SOME "#111111"
             andalso CssCascade.get (stDark, "fill") = SOME "#eeeeee");
      check ("@supports accepts known prop + selector() and skips unknown prop",
             CssCascade.get (stLight, "stroke") = SOME "green");
      check ("@import denied by default (importResolver = NONE)",
             CssCascade.get (stLight, "opacity") = SOME "1");
      check ("@import resolved when importResolver = SOME and breaks self-import cycle",
             CssCascade.get (stImp, "opacity") = SOME "0.25")
    end

  fun testCustomVarsAndCycleBreaking () =
    let
      val cyc2 = [("--a", "var(--b)"), ("--b", "var(--a)")]
      val cycFb = [("--a", "var(--b, red)"), ("--b", "var(--a)")]
      val selfCyc = [("--x", "var(--x, blue)")]
      val dag = [("--base", "10px"), ("--double", "calc(var(--base) * 2)")]

      fun resolveStr (cs, s) =
        Option.map CssSyntax.formatValues
          (CssCascade.resolveVars (cs, CssSyntax.parseComponentValues s))

      (* Exponential blowup chain: 20 levels => 2^20 tokens if unguarded *)
      val blowup = [
        ("--v0", "a b"),
        ("--v1", "var(--v0) var(--v0)"),
        ("--v2", "var(--v1) var(--v1)"),
        ("--v3", "var(--v2) var(--v2)"),
        ("--v4", "var(--v3) var(--v3)"),
        ("--v5", "var(--v4) var(--v4)"),
        ("--v6", "var(--v5) var(--v5)"),
        ("--v7", "var(--v6) var(--v6)"),
        ("--v8", "var(--v7) var(--v7)"),
        ("--v9", "var(--v8) var(--v8)"),
        ("--v10", "var(--v9) var(--v9)"),
        ("--v11", "var(--v10) var(--v10)"),
        ("--v12", "var(--v11) var(--v11)")
      ]

      (* Exponential fallback bomb: 30 levels of failing var(--v(k-1), var(--v(k-1))) *)
      val fallbackBomb =
        ("--f0", "var(--missing)")
        :: List.tabulate (28, fn i =>
             let
               val cur = "--f" ^ Int.toString (i + 1)
               val prev = "--f" ^ Int.toString i
             in
               (cur, "var(" ^ prev ^ ", var(" ^ prev ^ "))")
             end)

      val doc = Xml.parse
        ("<svg style=\"--a: var(--b); --b: var(--a); --ok: crimson\">"
         ^ "<rect id=\"r1\" fill=\"orange\" style=\"fill: var(--a)\"/>"
         ^ "<rect id=\"r2\" style=\"fill: var(--a, forestgreen)\"/>"
         ^ "<rect id=\"r3\" style=\"fill: var(--ok); stroke-width: calc(var(--missing, 3px) + 1px)\"/>"
         ^ "<rect id=\"r4\" style=\"margin-top: 20px; margin: var(--missing)\"/>"
         ^ "</svg>")
      val styles = XmlCssCascade.cascadeDocument testPresCfg doc
      val sRoot = Vector.sub (styles, 0)
      val sR1 = Vector.sub (styles, 1)
      val sR2 = Vector.sub (styles, 2)
      val sR3 = Vector.sub (styles, 3)
      val sR4 = Vector.sub (styles, 4)

      (* var() expanding to revert (via fallback and via custom-prop substitution) chains to UA stylesheet;
         a bare CSS-wide keyword on a custom property (--bare: revert) reverts --bare itself per CSS Custom Props 1. *)
      val varRevertDoc = Xml.parse
        ("<svg style=\"--bare: revert; --empty: ; --rv: var(--empty) revert\">"
         ^ "<rect id=\"vr\" style=\"fill: var(--rv)\"/>"
         ^ "<rect id=\"vr2\" style=\"fill: var(--missing, revert)\"/>"
         ^ "</svg>")
      val varRevertCfg : CssCascade.config = {
        registry = #registry testPresCfg,
        media = #media testPresCfg,
        matchEnv = #matchEnv testPresCfg,
        userAgentSheets = [CssSheet.parse "#vr, #vr2 { fill: silver; }"],
        authorSheets = [CssSheet.parse "#vr, #vr2 { fill: gold; }"],
        importResolver = NONE,
        presAttrNames = #presAttrNames testPresCfg
      }
      val varRevertStyles = XmlCssCascade.cascadeDocument varRevertCfg varRevertDoc
      val varRevertRoot = Vector.sub (varRevertStyles, 0)
      val varRevertStyle1 = Vector.sub (varRevertStyles, 1)
      val varRevertStyle2 = Vector.sub (varRevertStyles, 2)
    in
      check ("2-cycle --a <-> --b resolves var(--a) to NONE",
             not (Option.isSome (resolveStr (cyc2, "var(--a)")))
             andalso not (Option.isSome (resolveStr (cyc2, "var(--b)"))));
      check ("2-cycle with outer fallback uses fallback",
             resolveStr (cyc2, "var(--a, green)") = SOME "green");
      check ("cycle with internal fallback does NOT break cycle (guaranteed-invalid)",
             not (Option.isSome (resolveStr (cycFb, "var(--a)")))
             andalso not (Option.isSome (resolveStr (selfCyc, "var(--x)"))));
      check ("DAG var() inside calc()",
             resolveStr (dag, "var(--double)") = SOME "calc(10px * 2)");
      check ("exponential var() blowup hits token budget cleanly and returns NONE",
             not (Option.isSome (resolveStr (blowup, "var(--v12)"))));
      check ("exponential var() fallback bomb hits step budget cleanly and returns NONE",
             not (Option.isSome (resolveStr (fallbackBomb, "var(--f28)"))));
      check ("cyclic custom props absent in getCustom while non-cyclic present",
             not (Option.isSome (CssCascade.getCustom (sRoot, "--a")))
             andalso not (Option.isSome (CssCascade.getCustom (sRoot, "--b")))
             andalso CssCascade.getCustom (sRoot, "--ok") = SOME "crimson");
      check ("property referencing cyclic var() without fallback falls back to inherited/initial (black)",
             CssCascade.get (sR1, "fill") = SOME "black");
      check ("property referencing cyclic var() with fallback uses fallback",
             CssCascade.get (sR2, "fill") = SOME "forestgreen");
      check ("valid var() and nested fallback inside calc()",
             CssCascade.get (sR3, "fill") = SOME "crimson"
             andalso CssCascade.get (sR3, "stroke-width") = SOME "calc(3px + 1px)");
      check ("invalid shorthand var() resets longhands to unset/initial instead of letting earlier decl win",
             CssCascade.get (sR4, "margin-top") = SOME "0");
      check ("var() resolving to revert reverts to UA stylesheet while bare --bare: revert reverts itself",
             not (Option.isSome (CssCascade.getCustom (varRevertRoot, "--bare")))
             andalso CssCascade.get (varRevertStyle1, "fill") = SOME "silver"
             andalso CssCascade.get (varRevertStyle2, "fill") = SOME "silver")
    end

  fun testCascadeLayersAndOrdering () =
    let
      val doc = Xml.parse
        ("<svg>"
         ^ "<style>"
         ^ "  @layer base, theme;"
         ^ "  @layer theme { .t, #u { fill: red; stroke: orange !important; } }"
         ^ "  @layer base { #t { fill: blue; stroke: purple !important; color: navy !important; } }"
         ^ "  #t { color: gray !important; }"
         ^ "  rect.unlayered { fill: green; }"
         ^ "  @layer outer { @layer inner { #n { fill: yellow; stroke: pink !important; } } #n { fill: teal; stroke: brown !important; } }"
         ^ "  @import \"late.css\";"
         ^ "</style>"
         ^ "<rect id=\"t\" class=\"t\"/>"
         ^ "<rect id=\"u\" class=\"t unlayered\"/>"
         ^ "<rect id=\"n\"/>"
         ^ "</svg>")
      val cfg : CssCascade.config = {
        registry = #registry testPresCfg,
        media = #media testPresCfg,
        matchEnv = #matchEnv testPresCfg,
        userAgentSheets = [],
        authorSheets = [],
        importResolver = SOME (fn _ => SOME "rect { opacity: 0.1; }"),
        presAttrNames = #presAttrNames testPresCfg
      }
      val styles = XmlCssCascade.cascadeDocument cfg doc
      (* 0=svg, 1=style, 2=rect#t, 3=rect#u, 4=rect#n *)
      val sT = Vector.sub (styles, 2)
      val sU = Vector.sub (styles, 3)
      val sN = Vector.sub (styles, 4)
    in
      check ("later @layer beats earlier @layer even with lower specificity",
             CssCascade.get (sT, "fill") = SOME "red");
      check ("earlier @layer !important beats later @layer !important",
             CssCascade.get (sT, "stroke") = SOME "purple");
      check ("layered !important beats unlayered !important",
             CssCascade.get (sT, "color") = SOME "navy");
      check ("unlayered normal beats layered normal regardless of specificity",
             CssCascade.get (sU, "fill") = SOME "green");
      check ("nested @layer: parent layer beats sublayer for normal, sublayer beats parent for !important",
             CssCascade.get (sN, "fill") = SOME "teal"
             andalso CssCascade.get (sN, "stroke") = SOME "pink");
      check ("late @import after style rules is ignored per CSS Cascade 4",
             CssCascade.get (sT, "opacity") = SOME "1")
    end

  val tests =
    Test.describe "css/cascade"
      [Test.it "core-registry-and-register" testCoreRegistryAndRegister,
       Test.it "origin-importance-specificity" testOriginImportanceSpecificity,
       Test.it "inheritance-keywords-and-shorthands" testInheritanceKeywordsAndShorthands,
       Test.it "media-supports-namespace-and-import" testMediaSupportsNamespaceAndImport,
       Test.it "custom-vars-and-cycle-breaking" testCustomVarsAndCycleBreaking,
       Test.it "cascade-layers-and-ordering" testCascadeLayersAndOrdering]
end

structure CssCascadeTestsMain =
  Main (struct val name = "css/cascade" val tests = CssCascadeTests.tests end)
val () = CssCascadeTestsMain.main ()

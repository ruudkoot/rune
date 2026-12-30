(* libraries: test/unit unicode uri pretty color xml *)
(* M4 tests for CssValue: all CSS length/angle/time/resolution/URL/color/number
   parsers, dimensional calc/min/max/clamp evaluation, ASCII-minus formatting,
   and SVG/CSS shorthand expansion. *)
structure CssValueTests =
struct
  val check = Expect.that

  fun approx (eps : real) (a : real, b : real) : bool =
    Real.abs (a - b) <= eps

  fun parseLenPx (env, s) =
    case CssValue.parseLength (CssSyntax.parseComponentValues s) of
      SOME l => CssValue.resolveLengthPx env l
    | NONE => NONE

  fun checkLenPx (label, env, s, expected, eps) =
    check (label,
           case parseLenPx (env, s) of
             SOME px => approx eps (px, expected)
           | NONE => false)

  fun testCssWideAndUnits () =
    let
      val env = CssValue.defaultEnv
      val env2 : CssValue.resolve_env = {
        dpi = 96.0,
        fontSizePx = 20.0,
        rootFontSizePx = 10.0,
        viewportWidthPx = 1000.0,
        viewportHeightPx = 500.0,
        percentBasePx = 200.0
      }
      val env300 : CssValue.resolve_env = {
        dpi = 300.0,
        fontSizePx = 16.0,
        rootFontSizePx = 16.0,
        viewportWidthPx = 800.0,
        viewportHeightPx = 600.0,
        percentBasePx = 100.0
      }
    in
      check ("parseCssWide initial/inherit/unset/revert",
             CssValue.parseCssWide (CssSyntax.parseComponentValues "initial") = SOME CssValue.Initial
             andalso CssValue.parseCssWide (CssSyntax.parseComponentValues "INHERIT") = SOME CssValue.Inherit
             andalso CssValue.parseCssWide (CssSyntax.parseComponentValues " Unset ") = SOME CssValue.Unset
             andalso CssValue.parseCssWide (CssSyntax.parseComponentValues "revert") = SOME CssValue.Revert
             andalso not (Option.isSome (CssValue.parseCssWide (CssSyntax.parseComponentValues "auto"))));

      (* Exact CSS physical unit identities: 1in = 96px = 2.54cm = 25.4mm = 72pt = 6pc = 101.6Q *)
      checkLenPx ("0", env, "0", 0.0, 1e~9);
      checkLenPx ("96px", env, "96px", 96.0, 1e~9);
      checkLenPx ("1in = 96px", env, "1in", 96.0, 1e~9);
      checkLenPx ("2.54cm = 96px", env, "2.54cm", 96.0, 1e~6);
      checkLenPx ("25.4mm = 96px", env, "25.4mm", 96.0, 1e~6);
      checkLenPx ("72pt = 96px", env, "72pt", 96.0, 1e~6);
      checkLenPx ("6pc = 96px", env, "6pc", 96.0, 1e~6);
      checkLenPx ("101.6Q = 96px", env, "101.6Q", 96.0, 1e~6);
      checkLenPx ("1in at 300dpi = 300px", env300, "1in", 300.0, 1e~9);

      (* Font, viewport, and percentage units *)
      checkLenPx ("2em", env2, "2em", 40.0, 1e~9);
      checkLenPx ("2ex", env2, "2ex", 20.0, 1e~9);
      checkLenPx ("4ch", env2, "4ch", 40.0, 1e~9);
      checkLenPx ("3rem", env2, "3rem", 30.0, 1e~9);
      checkLenPx ("1lh", env2, "1lh", 24.0, 1e~9);
      checkLenPx ("10vw", env2, "10vw", 100.0, 1e~9);
      checkLenPx ("10vh", env2, "10vh", 50.0, 1e~9);
      checkLenPx ("10vmin", env2, "10vmin", 50.0, 1e~9);
      checkLenPx ("10vmax", env2, "10vmax", 100.0, 1e~9);
      checkLenPx ("25%", env2, "25%", 50.0, 1e~9);

      (* parseLength rejects unitless non-zero; parseLengthOrNumber accepts it *)
      check ("parseLength rejects unitless 12",
             not (Option.isSome (CssValue.parseLength (CssSyntax.parseComponentValues "12"))));
      check ("parseLengthOrNumber accepts unitless 12.5",
             case CssValue.parseLengthOrNumber (CssSyntax.parseComponentValues "12.5") of
               SOME l =>
                 (case CssValue.resolveLengthPx env l of
                    SOME px => approx 1e~9 (px, 12.5)
                  | NONE => false)
             | NONE => false);

      (* formatLength uses ASCII minus *)
      check ("formatLength negative uses ASCII minus",
             CssValue.formatLength (CssValue.DimLen (~15.5, CssValue.Px)) = "-15.5px");
      check ("formatLength ZeroLen",
             CssValue.formatLength CssValue.ZeroLen = "0")
    end

  fun testCalcMinMaxClamp () =
    let
      val env : CssValue.resolve_env = {
        dpi = 96.0,
        fontSizePx = 16.0,
        rootFontSizePx = 16.0,
        viewportWidthPx = 800.0,
        viewportHeightPx = 600.0,
        percentBasePx = 200.0
      }
      val divZero = CssValue.parseLength (CssSyntax.parseComponentValues "calc(10px / 0)")
      val calcLen = CssValue.parseLength (CssSyntax.parseComponentValues "calc(10px + 2 * 5px)")
    in
      checkLenPx ("calc precedence + and *", env, "calc(10px + 2 * 5px)", 20.0, 1e~9);
      checkLenPx ("calc parens and mixed units", env, "calc((1in + 2em) / 2 - 10%)", 44.0, 1e~6);
      checkLenPx ("min with mixed units", env, "min(1in, 50%, 40px)", 40.0, 1e~9);
      checkLenPx ("max with mixed units", env, "max(2em, 10%, 10vw)", 80.0, 1e~9);
      checkLenPx ("clamp middle", env, "clamp(10px, 5vw, 100px)", 40.0, 1e~9);
      checkLenPx ("clamp lower bound", env, "clamp(50px, 5vw, 100px)", 50.0, 1e~9);
      checkLenPx ("clamp upper bound", env, "clamp(10px, 50vw, 100px)", 100.0, 1e~9);
      checkLenPx ("clamp min > max picks min", env, "clamp(60px, 30px, 20px)", 60.0, 1e~9);
      checkLenPx ("nested min inside calc", env, "calc(10px + min(20px, 50%))", 30.0, 1e~9);
      checkLenPx ("calc with comment splitting whitespace before + and -",
                  env, "calc(10px /*c*/ + 20px /*c*/ - 5px)", 25.0, 1e~9);
      check ("deeply nested calc returns NONE safely",
             let
               val opens = String.concat (List.tabulate (160, fn _ => "("))
               val closes = String.concat (List.tabulate (160, fn _ => ")"))
               val expr = "calc(" ^ opens ^ "10px" ^ closes ^ ")"
             in
               not (Option.isSome (CssValue.parseLength (CssSyntax.parseComponentValues expr)))
             end);

      (* Strict CSS calc rejections *)
      check ("calc requires spaces around +",
             not (Option.isSome (CssValue.parseLength (CssSyntax.parseComponentValues "calc(10px+5px)"))));
      check ("calc rejects length * length",
             not (Option.isSome (CssValue.parseLength (CssSyntax.parseComponentValues "calc(10px * 2px)"))));
      check ("calc rejects length + number",
             not (Option.isSome (CssValue.parseLength (CssSyntax.parseComponentValues "calc(10px + 5)"))));
      check ("calc rejects angle in parseLength",
             not (Option.isSome (CssValue.parseLength (CssSyntax.parseComponentValues "calc(90deg + 90deg)"))));
      check ("calc division by zero resolves to NONE",
             case divZero of
               SOME l => not (Option.isSome (CssValue.resolveLengthPx env l))
             | NONE => true);
      check ("formatLength calc round-trip",
             case calcLen of
               SOME l =>
                 let val s = CssValue.formatLength l
                 in
                   case parseLenPx (env, s) of
                     SOME px => approx 1e~9 (px, 20.0)
                   | NONE => false
                 end
             | NONE => false)
    end

  fun testOtherValueParsers () =
    let
      fun chkOpt (label, opt, expected, eps) =
        check (label,
               case opt of
                 SOME x => approx eps (x, expected)
               | NONE => false)
    in
      (* Angles *)
      chkOpt ("90deg", CssValue.parseAngleDeg (CssSyntax.parseComponentValues "90deg"), 90.0, 1e~9);
      chkOpt ("200grad", CssValue.parseAngleDeg (CssSyntax.parseComponentValues "200grad"), 180.0, 1e~9);
      chkOpt ("pi rad", CssValue.parseAngleDeg (CssSyntax.parseComponentValues "3.141592653589793rad"), 180.0, 1e~6);
      chkOpt ("0.25turn", CssValue.parseAngleDeg (CssSyntax.parseComponentValues "0.25turn"), 90.0, 1e~9);
      chkOpt ("calc angle", CssValue.parseAngleDeg (CssSyntax.parseComponentValues "calc(90deg + 0.25turn)"), 180.0, 1e~6);
      check ("reject unitless angle",
             not (Option.isSome (CssValue.parseAngleDeg (CssSyntax.parseComponentValues "90"))));

      (* Times *)
      chkOpt ("1.5s", CssValue.parseTimeSec (CssSyntax.parseComponentValues "1.5s"), 1.5, 1e~9);
      chkOpt ("250ms", CssValue.parseTimeSec (CssSyntax.parseComponentValues "250ms"), 0.25, 1e~9);

      (* Resolutions *)
      chkOpt ("300dpi", CssValue.parseResolutionDpi (CssSyntax.parseComponentValues "300dpi"), 300.0, 1e~9);
      chkOpt ("100dpcm", CssValue.parseResolutionDpi (CssSyntax.parseComponentValues "100dpcm"), 254.0, 1e~6);
      chkOpt ("2dppx", CssValue.parseResolutionDpi (CssSyntax.parseComponentValues "2dppx"), 192.0, 1e~9);
      chkOpt ("3x", CssValue.parseResolutionDpi (CssSyntax.parseComponentValues "3x"), 288.0, 1e~9);
      check ("reject negative resolution",
             not (Option.isSome (CssValue.parseResolutionDpi (CssSyntax.parseComponentValues "-96dpi"))));

      (* URLs *)
      check ("parseUrl unquoted",
             CssValue.parseUrl (CssSyntax.parseComponentValues "url(#arrow)") = SOME "#arrow");
      check ("parseUrl quoted",
             CssValue.parseUrl (CssSyntax.parseComponentValues "url(\"https://example.org/a.svg\")")
             = SOME "https://example.org/a.svg");
      check ("parseUrl rejects bad url",
             not (Option.isSome (CssValue.parseUrl (CssSyntax.parseComponentValues "url(a b)"))));

      (* Colors via lib/color *)
      check ("parseColor hex",
             Option.map Color.toHex (CssValue.parseColor (CssSyntax.parseComponentValues "#f08")) = SOME "#ff0088");
      check ("parseColor css4 rgb",
             Option.map Color.toHex (CssValue.parseColor (CssSyntax.parseComponentValues "rgb(255 0 128 / 50%)"))
             = SOME "#ff008080");
      check ("parseColor rejects invalid",
             not (Option.isSome (CssValue.parseColor (CssSyntax.parseComponentValues "notacolor"))));

      (* Number lists *)
      check ("parseNumberList mixed comma and space",
             case CssValue.parseNumberList (CssSyntax.parseComponentValues "1, -2.5 3, 4") of
               SOME [a, b, c, d] =>
                 approx 1e~9 (a, 1.0) andalso approx 1e~9 (b, ~2.5)
                 andalso approx 1e~9 (c, 3.0) andalso approx 1e~9 (d, 4.0)
             | _ => false);
      check ("parseNumberList rejects trailing comma",
             not (Option.isSome (CssValue.parseNumberList (CssSyntax.parseComponentValues "1, 2,"))));
      check ("parseNumberList rejects dimensions",
             not (Option.isSome (CssValue.parseNumberList (CssSyntax.parseComponentValues "1px 2px"))))
    end

  fun testShorthandExpansion () =
    let
      fun expand s =
        let val d = hd (CssSyntax.parseDeclarations s)
        in
          List.map (fn x => (#name x, CssSyntax.formatValues (#value x), #important x))
            (CssValue.expandShorthand d)
        end
    in
      check ("marker expands to start/mid/end preserving !important",
             expand "marker: url(#dot) !important"
             = [("marker-start", "url(#dot)", true),
                ("marker-mid", "url(#dot)", true),
                ("marker-end", "url(#dot)", true)]);
      check ("overflow 1 value",
             expand "overflow: hidden"
             = [("overflow-x", "hidden", false), ("overflow-y", "hidden", false)]);
      check ("overflow 2 values",
             expand "overflow: hidden scroll"
             = [("overflow-x", "hidden", false), ("overflow-y", "scroll", false)]);
      check ("margin 1 value",
             expand "margin: 10px"
             = [("margin-top", "10px", false), ("margin-right", "10px", false),
                ("margin-bottom", "10px", false), ("margin-left", "10px", false)]);
      check ("margin 2 values",
             expand "margin: 10px 20px"
             = [("margin-top", "10px", false), ("margin-right", "20px", false),
                ("margin-bottom", "10px", false), ("margin-left", "20px", false)]);
      check ("padding 3 values",
             expand "padding: 1px 2px 3px"
             = [("padding-top", "1px", false), ("padding-right", "2px", false),
                ("padding-bottom", "3px", false), ("padding-left", "2px", false)]);
      check ("margin 4 values with calc",
             expand "margin: 1px calc(2px + 3px) 4px 5px"
             = [("margin-top", "1px", false), ("margin-right", "calc(2px + 3px)", false),
                ("margin-bottom", "4px", false), ("margin-left", "5px", false)]);
      check ("border-width 2 values",
             expand "border-width: 1px 2px"
             = [("border-top-width", "1px", false), ("border-right-width", "2px", false),
                ("border-bottom-width", "1px", false), ("border-left-width", "2px", false)]);
      check ("border-color 1 value",
             expand "border-color: red"
             = [("border-top-color", "red", false), ("border-right-color", "red", false),
                ("border-bottom-color", "red", false), ("border-left-color", "red", false)]);
      check ("border-style 2 values",
             expand "border-style: solid dashed"
             = [("border-top-style", "solid", false), ("border-right-style", "dashed", false),
                ("border-bottom-style", "solid", false), ("border-left-style", "dashed", false)]);
      check ("border expands to 12 longhands",
             List.length (expand "border: 2px solid #333") = 12);
      check ("border rejects percentage and negative width",
             List.length (expand "border: 50% solid red") = 1
             andalso List.length (expand "border: -2px solid red") = 1);
      check ("font shorthand rejects excessive prefix slots and negative sizes",
             List.length (expand "font: bold italic small-caps normal 12px sans-serif") = 1
             andalso List.length (expand "font: -12px sans-serif") = 1
             andalso List.length (expand "font: 12px/-1 sans-serif") = 1);
      check ("font shorthand full",
             expand "font: italic small-caps bold 14px/1.5 \"Helvetica Neue\", sans-serif"
             = [("font-style", "italic", false),
                ("font-variant", "small-caps", false),
                ("font-weight", "bold", false),
                ("font-size", "14px", false),
                ("line-height", "1.5", false),
                ("font-family", "\"Helvetica Neue\", sans-serif", false)]);
      check ("font shorthand minimal resets omitted properties to normal",
             expand "font: 12pt serif !important"
             = [("font-style", "normal", true),
                ("font-variant", "normal", true),
                ("font-weight", "normal", true),
                ("font-size", "12pt", true),
                ("line-height", "normal", true),
                ("font-family", "serif", true)]);
      check ("shorthand containing var() is NOT expanded prematurely",
             expand "margin: var(--space)" = [("margin", "var(--space)", false)])
    end

  val tests =
    Test.describe "css/values"
      [Test.it "css-wide-and-units" testCssWideAndUnits,
       Test.it "calc-min-max-clamp" testCalcMinMaxClamp,
       Test.it "other-value-parsers" testOtherValueParsers,
       Test.it "shorthand-expansion" testShorthandExpansion]
end

structure CssValueTestsMain =
  Main (struct val name = "css/values" val tests = CssValueTests.tests end)
val () = CssValueTestsMain.main ()

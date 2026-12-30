(* libraries: test/unit unicode *)
(* Color: all 148 CSS Color 4 / SVG 1.1 named colors, hex syntax, CSS Color 3
   and 4 functional grammar edge cases, formatters, and SVG 1.1 downgrade. *)
structure ColorCssParseTests =
struct
  val check = Expect.that

  fun upperAscii s =
    CharVector.tabulate (String.size s, fn i =>
      let val c = String.sub (s, i)
      in if c >= #"a" andalso c <= #"z" then Char.chr (Char.ord c - 32) else c end)

  fun hasTilde s =
    let
      val n = String.size s
      fun go i = i < n andalso (String.sub (s, i) = #"~" orelse go (i + 1))
    in
      go 0
    end

  fun all148NamedColors () =
    let
      val list = Color.namedList
      fun strictlySorted [] = true
        | strictlySorted [_] = true
        | strictlySorted ((a, _) :: (rest as ((b, _) :: _))) =
            a < b andalso strictlySorted rest
      fun allLookupOk [] = true
        | allLookupOk ((name, c) :: rest) =
            let
              val ok1 = case Color.named name of SOME c' => Color.approxEqual 1e~9 (c, c') | NONE => false
              val ok2 = case Color.named (upperAscii name) of SOME c' => Color.approxEqual 1e~9 (c, c') | NONE => false
              val ok3 = case Color.parse ("  " ^ name ^ "\t") of SOME c' => Color.approxEqual 1e~9 (c, c') | NONE => false
            in
              ok1 andalso ok2 andalso ok3 andalso allLookupOk rest
            end
      val spotChecks = [
        ("aliceblue",            "#f0f8ff"),
        ("aqua",                 "#00ffff"),
        ("cyan",                 "#00ffff"),
        ("fuchsia",              "#ff00ff"),
        ("magenta",              "#ff00ff"),
        ("gray",                 "#808080"),
        ("grey",                 "#808080"),
        ("darkgray",             "#a9a9a9"),
        ("darkgrey",             "#a9a9a9"),
        ("darkslategray",        "#2f4f4f"),
        ("darkslategrey",        "#2f4f4f"),
        ("dimgray",              "#696969"),
        ("dimgrey",              "#696969"),
        ("lightgray",            "#d3d3d3"),
        ("lightgrey",            "#d3d3d3"),
        ("lightslategray",       "#778899"),
        ("lightslategrey",       "#778899"),
        ("slategray",            "#708090"),
        ("slategrey",            "#708090"),
        ("rebeccapurple",        "#663399"),
        ("steelblue",            "#4682b4"),
        ("tomato",               "#ff6347"),
        ("yellowgreen",          "#9acd32"),
        ("transparent",          "#00000000"),
        ("TRANSPARENT",          "#00000000")
      ]
    in
      check ("namedList has 148 entries", List.length list = 148);
      check ("namedList strictly sorted", strictlySorted list);
      check ("first is aliceblue", #1 (hd list) = "aliceblue");
      check ("last is yellowgreen", #1 (List.last list) = "yellowgreen");
      check ("all 148 lookup case-insensitively and parse", allLookupOk list);
      List.app (fn (name, hex) =>
        check ("named " ^ name,
               Option.map Color.toHex (Color.named name) = SOME hex)) spotChecks;
      check ("unknown named returns NONE",
             not (Option.isSome (Color.named "notacolor"))
             andalso not (Option.isSome (Color.named ""))
             andalso not (Option.isSome (Color.named "currentcolor")))
    end

  fun hexParsing () =
    let
      val valid = [
        ("#f08",        "#ff0088"),
        ("#F08",        "#ff0088"),
        (" #f08a ",     "#ff0088aa"),
        ("#663399",     "#663399"),
        ("#66339980",   "#66339980"),
        ("#00000000",   "#00000000"),
        ("#ffffffFF",   "#ffffff")
      ]
      val invalid = [
        "", "#", "#1", "#12", "#12345", "#1234567", "#123456789",
        "#ggg", "#12345z", "ff0000", "#ff0000 extra"
      ]
    in
      List.app (fn (src, expected) =>
        check ("fromHex " ^ src,
               Option.map Color.toHex (Color.fromHex src) = SOME expected
               andalso Option.map Color.toHex (Color.parse src) = SOME expected)) valid;
      List.app (fn src =>
        check ("reject hex " ^ src,
               not (Option.isSome (Color.fromHex src)))) invalid
    end

  fun css3AndCss4Functional () =
    let
      fun expectHex (src, hex) =
        check ("parse " ^ src,
               Option.map Color.toHex (Color.parse src) = SOME hex)
      fun expectNear (src, target, eps) =
        check ("parse near " ^ src,
               case Color.parse src of
                 SOME c => Color.approxEqual eps (c, target)
               | NONE => false)
      fun expectReject src =
        check ("reject " ^ src, not (Option.isSome (Color.parse src)))
      val red = Color.fromRgb8 (255, 0, 0)
      val lime = Color.fromRgb8 (0, 255, 0)
      val blue = Color.fromRgb8 (0, 0, 255)
    in
      (* Legacy CSS Color 3 rgb/rgba/hsl/hsla *)
      expectHex ("rgb(255, 0, 128)", "#ff0080");
      expectHex ("RGB(255,0,128)", "#ff0080");
      expectHex ("rgb(100%, 0%, 50%)", "#ff0080");
      expectHex ("rgba(255, 0, 128, 0.5)", "#ff008080");
      expectHex ("rgba(255, 0, 128, 50%)", "#ff008080");
      expectHex ("rgb(300, -10, 128)", "#ff0080");
      expectHex ("rgb(255, 0, 128, 0.0)", "#ff008000");
      expectHex ("rgba(255, 0, 128)", "#ff0080");
      expectHex ("hsl(120, 100%, 50%)", "#00ff00");
      expectHex ("hsla(240, 100%, 50%, 0.5)", "#0000ff80");
      expectHex ("hsl(0.5turn, 100%, 50%)", "#00ffff");

      (* Modern CSS Color 4 space + / syntax and angle units *)
      expectHex ("rgb(255 0 128)", "#ff0080");
      expectHex ("rgb(255 0 128 / 50%)", "#ff008080");
      expectHex ("rgb(255 0 128/0.5)", "#ff008080");
      expectHex ("rgb(100% 0 128 / 1)", "#ff0080");
      expectHex ("rgb(none 128 255 / none)", "#0080ff00");
      expectHex ("hsl(120deg 100% 50% / 0.5)", "#00ff0080");
      expectHex ("hsl(200grad 100% 50%)", "#00ffff");
      expectHex ("hsl(3.141592653589793rad 100% 50%)", "#00ffff");
      expectHex ("hsl(0.25turn 100 50)", "#80ff00");
      expectHex ("hsl(-120deg 100% 50%)", "#0000ff");
      expectHex ("hwb(120deg 0% 0%)", "#00ff00");
      expectHex ("hwb(0 50% 50% / 0.5)", "#80808080");
      expectHex ("hwb(180 60% 60%)", "#808080");

      (* Perceptual CSS4 lab / lch / oklab / oklch / color() *)
      expectNear ("lab(54.2905% 80.8049 69.8910)", red, 1e~3);
      expectNear ("lab(54.2905 64.6439% 55.9128% / 50%)", Color.withAlpha 0.5 red, 1e~3);
      expectNear ("lch(54.2905% 106.839 40.853deg)", red, 2e~3);
      expectNear ("oklab(0.627955 0.224863 0.125846)", red, 1e~3);
      expectNear ("oklab(62.7955% 56.2158% 31.4615% / 0.5)", Color.withAlpha 0.5 red, 1e~3);
      expectNear ("oklch(0.866440 0.294827 142.4953deg)", lime, 1e~3);
      expectNear ("oklch(45.2014% 78.3035% 264.052 / 100%)", blue, 1e~3);
      expectNear ("color(srgb 1 0 0.5 / 0.25)", Color.fromSrgb {r = 1.0, g = 0.0, b = 0.5, a = 0.25}, 1e~6);
      expectNear ("color(srgb 100% 50% 0%)", Color.fromSrgb {r = 1.0, g = 0.5, b = 0.0, a = 1.0}, 1e~6);
      expectNear ("color(srgb 1.2 -0.1 0.5)", Color.fromSrgb {r = 1.2, g = ~0.1, b = 0.5, a = 1.0}, 1e~6);
      expectNear ("color(srgb-linear 0.21404114 0 0)", Color.fromSrgb {r = 0.5, g = 0.0, b = 0.0, a = 1.0}, 1e~4);
      expectNear ("color(xyz-d65 0.950456 1 1.089058)", Color.white, 1e~4);
      expectNear ("color(xyz 0 0 0)", Color.black, 1e~6);
      expectNear ("color(xyz-d50 0.964296 1 0.825105)", Color.white, 1e~4);
      expectNear ("color(display-p3 1 1 1)", Color.white, 1e~4);
      expectNear ("color(a98-rgb 1 1 1)", Color.white, 1e~6);
      expectNear ("color(a98-rgb 0.5 0.5 0.5)",
                  Color.fromSrgb {r = 0.503993, g = 0.503993, b = 0.503993, a = 1.0}, 1e~5);
      expectNear ("color(a98-rgb 0 1 0)",
                  Color.fromSrgb {r = ~0.663950, g = 1.0, b = ~0.229161, a = 1.0}, 1e~4);
      expectNear ("color(prophoto-rgb 1 1 1)", Color.white, 1e~6);
      expectNear ("color(prophoto-rgb 0.5 0.5 0.5)",
                  Color.fromSrgb {r = 0.572307, g = 0.572307, b = 0.572307, a = 1.0}, 1e~5);
      expectNear ("color(rec2020 1 1 1)", Color.white, 1e~6);
      expectNear ("color(rec2020 0.5 0.5 0.5 / 50%)",
                  Color.fromSrgb {r = 0.546584, g = 0.546584, b = 0.546584, a = 0.5}, 1e~5);
      (* Scientific notation and leading decimal dot *)
      expectHex ("rgb(1e2 0 .5e2)", "#640032");
      expectNear ("color(srgb .5 1e-1 0 / 50%)",
                  Color.fromSrgb {r = 0.5, g = 0.1, b = 0.0, a = 0.5}, 1e~6);
      expectHex ("hsl(1.2e2deg 100% 50%)", "#00ff00");

      (* Grammar separation and strict rejections *)
      List.app expectReject [
        "rgb(255, 0, 128 / 0.5)",
        "rgb(255 0 128, 0.5)",
        "rgb(255, 0 128)",
        "rgb(255, 0%, 128)",
        "hsl(120, 100, 50)",
        "hwb(120, 0%, 0%)",
        "lab(50, 10, 20)",
        "lch(50, 20, 120)",
        "oklab(0.5, 0.1, 0.1)",
        "oklch(0.5, 0.1, 120)",
        "color(srgb, 1, 0, 0)",
        "rgb (255, 0, 0)",
        "rgb(255, 0, 0,)",
        "rgb(255 0 0 /)",
        "rgb(255 0 0 / 0.5 / 0.5)",
        "rgb(~10, 0, 0)",
        "rgb(1. 0 0)",
        "rgb(255 0-10)",
        "hsl(120px 100% 50%)",
        "color(unknown 1 0 0)",
        "rgb(nan 0 0)",
        "rgb(inf 0 0)",
        "rgb(none, 0, 0)",
        "rgb(255, 0, 0) trailing"
      ]
    end

  fun formattersAndSvg11 () =
    let
      val red = Color.fromRgb8 (255, 0, 0)
      val redHalf = Color.withAlpha 0.5 red
      val steel = Color.fromRgb8 (70, 130, 180)
      val ext = Color.fromSrgb {r = ~0.25, g = 0.5, b = 1.25, a = 0.5}
      val svgOpaque = Color.toSvg1_1 red
      val svgNearOpaque = Color.toSvg1_1 (Color.withAlpha (1.0 - 1e~10) red)
      val svgHalf = Color.toSvg1_1 redHalf
      val svgTrans = Color.toSvg1_1 Color.transparent
      val css4Ext = Color.toCss4 ext
      val okRed = Color.toOklchCss red
      val okHalf = Color.toOklchCss redHalf
    in
      check ("toHex opaque", Color.toHex red = "#ff0000");
      check ("toHex translucent", Color.toHex redHalf = "#ff000080");
      check ("toHex6 ignores alpha", Color.toHex6 redHalf = "#ff0000");
      check ("toCss3 opaque", Color.toCss3 red = "#ff0000");
      check ("toCss3 translucent", Color.toCss3 redHalf = "rgba(255, 0, 0, 0.5)");
      check ("toCss4 short #rgb", Color.toCss4 red = "#f00" andalso Color.toCss4 Color.black = "#000");
      check ("toCss4 #rrggbb", Color.toCss4 steel = "#4682b4");
      check ("toCss4 #rgba", Color.toCss4 Color.transparent = "#0000");
      check ("toCss4 exact alpha 0.5", Color.toCss4 redHalf = "rgb(255 0 0 / 0.5)");
      check ("toCss4 extended uses ASCII minus, never tilde",
             css4Ext = "color(srgb -0.25 0.5 1.25 / 0.5)" andalso not (hasTilde css4Ext));
      check ("toOklchCss never emits tilde",
             not (hasTilde okRed) andalso not (hasTilde okHalf));
      check ("toOklchCss parses back accurately",
             case Color.parse okHalf of
               SOME c => Color.approxEqual 1e~3 (c, redHalf)
             | NONE => false);
      check ("toSvg1_1 opaque has opacity NONE",
             #color svgOpaque = "#ff0000" andalso not (Option.isSome (#opacity svgOpaque)));
      check ("toSvg1_1 near-opaque >= 1 - 1e~9 has opacity NONE",
             #color svgNearOpaque = "#ff0000" andalso not (Option.isSome (#opacity svgNearOpaque)));
      check ("toSvg1_1 translucent splits opacity",
             #color svgHalf = "#ff0000"
             andalso (case #opacity svgHalf of SOME a => Real.== (a, 0.5) | NONE => false));
      check ("toSvg1_1 transparent splits opacity 0.0",
             #color svgTrans = "#000000"
             andalso (case #opacity svgTrans of SOME a => Real.== (a, 0.0) | NONE => false))
    end

  val tests =
    Test.describe "color/css_parse"
      [Test.it "all-148-named-colors" all148NamedColors,
       Test.it "hex-parsing" hexParsing,
       Test.it "css3-and-css4-functional" css3AndCss4Functional,
       Test.it "formatters-and-svg1-1" formattersAndSvg11]
end

structure ColorCssParseTestsMain =
  Main (struct val name = "color/css_parse" val tests = ColorCssParseTests.tests end)
val () = ColorCssParseTestsMain.main ()

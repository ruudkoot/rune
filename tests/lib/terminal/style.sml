(* libraries: test/unit random *)
(* Style: the escapes of styles, the styles of parameters, and the
   colours a terminal with fewer has instead. *)
structure StyleTest =
struct
  val check = Expect.that

  open Style

  fun with' (f : style -> style) = f plain
  fun fg c ({bg, bold, faint, italic, underline, reverse, struck, ...} : style) =
    {fg = c, bg = bg, bold = bold, faint = faint, italic = italic, underline = underline, reverse = reverse,
     struck = struck}

  (* a random style *)
  fun draw g =
    let
      fun color g =
        let val (k, g) = Random.int (0, 3) g
        in
          case k of
            0 => (Default, g)
          | 1 => let val (n, g) = Random.int (0, 15) g in (Ansi n, g) end
          | 2 => let val (n, g) = Random.int (0, 255) g in (Indexed n, g) end
          | _ => let val (r, g) = Random.int (0, 255) g val (gr, g) = Random.int (0, 255) g
                     val (b, g) = Random.int (0, 255) g in (Rgb (r, gr, b), g) end
        end
      val (f, g) = color g
      val (b, g) = color g
      fun bit g = Random.bool g
      val (b1, g) = bit g val (b2, g) = bit g val (b3, g) = bit g
      val (b4, g) = bit g val (b5, g) = bit g val (b6, g) = bit g
    in
      ({fg = f, bg = b, bold = b1, faint = b2, italic = b3, underline = b4, reverse = b5, struck = b6}, g)
    end

  (* what sgr writes, read back by parameters *)
  fun body s = let val e = sgr s in String.substring (e, 2, size e - 3) end

  fun roundTrip () =
    let
      fun go (0, _) = true
        | go (k, g) = let val (s, g) = draw g in parameters (body s) = s andalso go (k - 1, g) end
    in
      check ("parameters reads what sgr writes", go (2000, Random.fromSeed 0w7))
    end

  fun escapes () =
    (check ("plain", sgr plain = "\027[0m");
     check ("bold red", sgr (parameters "1;31") = "\027[0;1;31m");
     check ("bright", sgr (with' (fg (Ansi 9))) = "\027[0;91m");
     check ("256 and 24 bits", sgr (parameters "38;5;203;48;2;1;2;3") = "\027[0;38;5;203;48;2;1;2;3m");
     check ("change", change (plain, plain) = "" andalso change (plain, parameters "4") = "\027[0;4m");
     check ("39 and 49", parameters "31;41;39;49" = plain);
     check ("a bad part ends it", parameters "1;x;31" = parameters "1");
     check ("out of range", parameters "38;5;300" = plain))

  fun downgrades () =
    (check ("rgb to 256", #fg (downgrade Colors256 (parameters "38;2;255;0;0")) = Indexed 196);
     check ("gray to 256", #fg (downgrade Colors256 (parameters "38;2;128;128;128")) = Indexed 244);
     check ("256 to 16", #fg (downgrade Colors16 (parameters "38;5;196")) = Ansi 9);
     check ("16 stay", #fg (downgrade Colors16 (parameters "31")) = Ansi 1);
     check ("mono keeps the attributes", downgrade Mono (parameters "1;4;31;42") = parameters "1;4");
     check ("true colour keeps", downgrade TrueColor (parameters "38;2;1;2;3") = parameters "38;2;1;2;3"))

  fun choices () =
    check ("always and never", enabled (Always, false) andalso not (enabled (Never, true)))

  fun colonAndEdgeCases () =
    let
      val huge = parameters "99999999999999999999999999;31"
      val emptyReset = parameters "1;31;;32"
      val trailingEmpty = parameters "1;"
      val leadingEmpty = parameters ";31"
      val ituIdx = parameters "38:5:203;48:5:17"
      val ituRgbCs = parameters "38:2:0:255:95:95"
      val ituRgbEmptyCs = parameters "38:2::10:20:30;48:2::40:50:60"
      val ituRgbShort = parameters "1;38:2:12:34:56;4:3"
      val ituUnderlineOff = parameters "4:3;4:0"
      val outAnsi = with' (fg (Ansi (~5)))
      val outAnsiHi = with' (fg (Ansi 99))
      val outIdx = with' (fg (Indexed (~3)))
      val outIdxHi = with' (fg (Indexed 999))
      val outRgb = with' (fg (Rgb (~10, 300, 128)))
    in
      check ("huge SGR number saturates without Overflow", huge = parameters "31");
      check ("omitted SGR parameters default to 0 (reset)",
             emptyReset = parameters "32" andalso trailingEmpty = plain andalso leadingEmpty = parameters "31");
      check ("ITU T.416 colon indexed colors",
             #fg ituIdx = Indexed 203 andalso #bg ituIdx = Indexed 17);
      check ("ITU T.416 colon RGB with colorspace",
             #fg ituRgbCs = Rgb (255, 95, 95));
      check ("ITU T.416 colon RGB with omitted colorspace",
             #fg ituRgbEmptyCs = Rgb (10, 20, 30) andalso #bg ituRgbEmptyCs = Rgb (40, 50, 60));
      check ("ITU T.416 5-part colon RGB and curly underline",
             #bold ituRgbShort andalso #fg ituRgbShort = Rgb (12, 34, 56) andalso #underline ituRgbShort);
      check ("ITU T.416 4:0 disables underline",
             not (#underline ituUnderlineOff));
      check ("out-of-range colors clamp safely in sgr and downgrade",
             sgr outAnsi = "\027[0;30m"
             andalso sgr outAnsiHi = "\027[0;97m"
             andalso sgr outIdx = "\027[0;38;5;0m"
             andalso sgr outIdxHi = "\027[0;38;5;255m"
             andalso sgr outRgb = "\027[0;38;2;0;255;128m"
             andalso #fg (downgrade Colors16 outAnsi) = Ansi 0
             andalso #fg (downgrade Colors16 outAnsiHi) = Ansi 15
             andalso #fg (downgrade Colors16 outIdx) = Ansi 0
             andalso #fg (downgrade Colors16 outIdxHi) = Ansi 7
             andalso #fg (downgrade Colors16 outIdxHi) = #fg (downgrade Colors16 (with' (fg (Indexed 255))))
             andalso #fg (downgrade Colors256 outRgb) = Indexed 48
             andalso #fg (downgrade TrueColor outRgb) = Rgb (0, 255, 128))
    end

  val tests =
    Test.describe "terminal/style"
      [Test.it "round-trip" roundTrip, Test.it "escapes" escapes, Test.it "downgrades" downgrades,
       Test.it "choices" choices, Test.it "colon-and-edge-cases" colonAndEdgeCases]
end

structure StyleMain = Main (struct val name = "terminal/style" val tests = StyleTest.tests end)
val () = StyleMain.main ()

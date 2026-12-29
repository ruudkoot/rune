(* libraries: test/unit unicode *)
(* Emulator: what a terminal shows after text, wrapping, wide clusters,
   moves and erasing, as xterm does. *)
structure EmulatorTest =
struct
  val check = Expect.that

  fun screen (cols, rows, bytes) =
    Emulator.write (Emulator.new {columns = cols, rows = rows, policy = Grapheme.ByCluster}, bytes)
  fun shows (name, cols, rows, bytes, want) =
    let val got = Emulator.text (screen (cols, rows, bytes))
    in check (name ^ ": " ^ String.toString got, got = want) end

  fun screens () =
    (shows ("text", 10, 3, "hello", "hello");
     shows ("wrap", 4, 3, "abcdef", "abcd\nef");
     shows ("pending wrap", 4, 3, "abcd\r\nx", "abcd\nx");
     shows ("pending wrap then CR", 4, 3, "abcd\rX", "Xbcd");
     shows ("wide", 5, 3, "a\228\184\173b", "a\228\184\173b");
     shows ("wide at the margin", 4, 3, "abc\228\184\173", "abc\n\228\184\173");
     shows ("a wide one overwritten by half", 4, 2, "\228\184\173\rx", "x");
     shows ("combining", 5, 2, "e\204\129x", "e\204\129x");
     shows ("emoji", 5, 2, "\240\159\152\128x", "\240\159\152\128x");
     shows ("CUU CUD CUF CUB", 10, 4, "a\r\nb\027[1A\027[3Cc\027[1B\027[2Dd", "a   c\nb  d");
     shows ("CHA", 10, 2, "abcdef\027[3GX", "abXdef");
     shows ("EL", 10, 2, "abcdef\027[3G\027[K", "ab");
     shows ("EL 1", 10, 2, "abcdef\027[3G\027[1K", "   def");
     shows ("ED", 10, 3, "a\r\nb\r\nc\027[2A\027[J", "a");
     shows ("scroll", 5, 2, "a\r\nb\r\nc", "b\nc");
     shows ("split writes", 10, 2, "", ""))

  fun acrossWrites () =
    let
      val s = Emulator.write (Emulator.write (Emulator.new {columns = 10, rows = 2, policy = Grapheme.ByCluster},
                                              "a\027["), "1Gb\226\130")
      val s = Emulator.write (s, "\172c")
    in
      check ("an escape and a character across writes", Emulator.text s = "b\226\130\172c");
      check ("OSC title is not screen text", Emulator.text (screen (20, 2, "a\027]0;window title\007b")) = "ab");
      check ("OSC split across writes", Emulator.text (Emulator.write (screen (20, 2, "a\027]133;A\027"), "\\b")) = "ab")
    end

  fun styles () =
    let val s = screen (10, 2, "\027[1;31mab\027[0mc")
    in
      check ("styles", map #style (Emulator.row (s, 0)) = [Style.parameters "1;31", Style.parameters "1;31", Style.plain]);
      check ("selective style reset preserves colour", Style.parameters "1;2;3;4;7;9;31;22;23;24;27;29" = Style.parameters "31");
      check ("ConPTY bold reset", map #style (Emulator.row (screen (10, 2, "\027[1ma\027[22mb"), 0)) = [Style.parameters "1", Style.plain])
    end

  fun cursor () =
    (check ("cursor", Emulator.cursor (screen (10, 3, "ab\r\ncd")) = (1, 2));
     check ("cursor at the margin", Emulator.cursor (screen (4, 3, "abcd")) = (0, 3)))

  fun scrolled () = check ("scrolled", Emulator.scrolled (screen (5, 2, "a\r\nb\r\nc\r\nd")) = 2)

  fun modes () =
    check ("modes", Emulator.modes (screen (5, 2, "\027[?2004h\027[?25l")) = {bracketedPaste = true, cursorVisible = false})

  fun resize () =
    let val s = screen (5, 3, "a\228\184\173b\r\n\027[1mstyled\027[?2004h")
        val small = Emulator.resize (s, {columns = 2, rows = 2})
        val large = Emulator.resize (small, {columns = 8, rows = 4})
    in check ("resize clips a wide cell whole", Emulator.text small = "a\nst");
       check ("resize preserves modes", #bracketedPaste (Emulator.modes large));
       check ("resize preserves styles", #bold (#style (hd (Emulator.row (large, 1)))));
       check ("resize grows with blank cells", Emulator.text large = Emulator.text small);
       check ("resize clamps the cursor", #2 (Emulator.cursor small) < 2)
    end

  fun advancedSequencesAndSafety () =
    let
      val badNew = (ignore (Emulator.new {columns = 0, rows = 2, policy = Grapheme.ByCluster}); false)
                   handle Size => true
      (* Huge CSI parameters must never overflow or crash *)
      val hugeMove = screen (10, 4, "hi\027[99999999999999999999B\027[99999999999999999999CX")
      val hugeSgr = screen (10, 2, "\027[99999999999999999999;31mA")
      val hugeScroll = screen (5, 3, "a\r\nb\027[999999999S")
      (* ESC ( B charset designation must not print 'B' *)
      val charset = screen (10, 2, "a\027(Bb\027)0c")
      (* SOS / DCS / PM / APC and UTF-8 checkmark (0xE2 0x9C 0x93) inside OSC *)
      val ctrlStrings = screen (20, 2, "a\027Xsecret\027\\b\027]0;\226\156\147 done\007c\027Pdcs\027\\d\027_apc\027\\e")
      (* 8-bit C1 controls: 0x9B CSI, 0x9D OSC .. 0x9C ST *)
      val c1 = screen (20, 2, "a\15531m\1570;title\156b")
      (* DECSTBM scroll region rows 2..3 on a 4-row screen: header & footer stay fixed *)
      val region = screen (10, 4, "HDR\r\nL1\r\nL2\r\nFTR\027[2;3r\027[3;1H\r\nL3")
      (* Alternate screen buffer (1049) preserves primary screen across alt writes and resize *)
      val primary = screen (6, 3, "main\027[?1049halt\027[?1049l")
      val altResized =
        Emulator.write
          (Emulator.resize (screen (6, 3, "main\027[?1049halt"), {columns = 3, rows = 2}),
           "\027[?1049l")
      (* Wide char eraseLine boundary repair *)
      val elWide = screen (5, 2, "a\228\184\173b\027[3G\027[K")
      val elWide1 = screen (5, 2, "a\228\184\173b\027[2G\027[1K")
      (* Combining mark after wide char across writes joins head cell, not right half *)
      val combWide =
        Emulator.write (screen (6, 2, "\228\184\173"), "\204\129x")
      (* 1-column screen wide char does not skip row 0 *)
      val col1 = screen (1, 2, "\228\184\173")
      (* ByCodePoint ZWJ family emoji advances cursor by 6 columns *)
      val family = "\240\159\145\168\226\128\141\240\159\145\169\226\128\141\240\159\145\167"
      val byCp = Emulator.write (Emulator.new {columns = 10, rows = 2, policy = Grapheme.ByCodePoint}, family)
      (* ICH / DCH / ECH and colon SGR *)
      val ichDch = screen (6, 2, "abcd\027[2G\027[1@X\027[4G\027[1P")
      val colonSgr = screen (10, 2, "\027[38:2::10:20:30mA")
    in
      check ("new rejects non-positive dimensions", badNew);
      check ("huge CSI movement clamps without Overflow",
             Emulator.cursor hugeMove = (3, 9) andalso #text (List.last (Emulator.row (hugeMove, 3))) = "X");
      check ("huge SGR param does not crash",
             #fg (#style (hd (Emulator.row (hugeSgr, 0)))) = Style.Ansi 1);
      check ("huge SU scroll clamps cleanly", Emulator.text hugeScroll = "");
      check ("ESC ( B and ESC ) 0 consumed without printing", Emulator.text charset = "abc");
      check ("SOS/OSC-with-UTF8-0x9C/DCS/APC consumed", Emulator.text ctrlStrings = "abcde");
      check ("8-bit C1 CSI and OSC..ST handled",
             Emulator.text c1 = "ab" andalso #fg (#style (List.nth (Emulator.row (c1, 0), 1))) = Style.Ansi 1);
      check ("DECSTBM scrolls only inside region", Emulator.text region = "HDR\nL2\nL3\nFTR");
      check ("alternate screen 1049 restores primary", Emulator.text primary = "main");
      check ("alternate screen survives resize before restore", Emulator.text altResized = "mai");
      check ("EL 0 repairs split wide char", Emulator.text elWide = "a");
      check ("EL 1 repairs split wide char", Emulator.text elWide1 = "   b");
      check ("combining mark after wide char attaches to head cell",
             Emulator.text combWide = "\228\184\173\204\129x"
             andalso #text (List.nth (Emulator.row (combWide, 0), 1)) = "");
      check ("1-column screen puts wide char on row 0", Emulator.text col1 = "\228\184\173");
      check ("ByCodePoint ZWJ family takes 6 columns", Emulator.cursor byCp = (0, 6));
      check ("ICH and DCH shift row characters", Emulator.text ichDch = "aXbd");
      check ("ITU T.416 colon truecolor SGR applied in emulator",
             #fg (#style (hd (Emulator.row (colonSgr, 0)))) = Style.Rgb (10, 20, 30))
    end

  val tests =
    Test.describe "terminal/emulator"
      [Test.it "screens" screens, Test.it "across-writes" acrossWrites, Test.it "styles" styles,
       Test.it "cursor" cursor, Test.it "scrolled" scrolled, Test.it "modes" modes, Test.it "resize" resize,
       Test.it "advanced-sequences-and-safety" advancedSequencesAndSafety]
end

structure EmulatorMain = Main (struct val name = "terminal/emulator" val tests = EmulatorTest.tests end)
val () = EmulatorMain.main ()

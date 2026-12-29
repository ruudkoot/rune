(* libraries: test/unit *)
(* Unit tests for lib/source (SourcePos): positions, spans, >32-bit IntInf byte
   offsets, line extraction across LF/CRLF/CR, diagnostic formatting, and hex dumps.
   100% 6-host SML '97 portable. *)
structure SourceTest =
struct
  val check = Expect.that

  fun mkInf (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME n => n
    | NONE => raise Fail ("bad IntInf literal: " ^ s)

  fun testPositionsAndSpans () =
    let
      val bigOff = mkInf "8589934592" (* 2^33 = 8 GiB, > 32-bit *)
      val bigHi = mkInf "8589934656"
      val sp0 = SourcePos.emptySpan
      val spAt = SourcePos.atByte (SOME "blob.bin", bigOff)
      val spNeg = SourcePos.atByte (NONE, IntInf.fromInt (~42))
      val spRng = SourcePos.byteRange (SOME "blob.bin", bigOff, bigHi)
      val spSwap = SourcePos.byteRange (NONE, IntInf.fromInt 20, IntInf.fromInt 10)
      val p1 = {byteOffset = IntInf.fromInt 5, bitOffset = 3, line = 0, column = 0}
      val p2 = {byteOffset = IntInf.fromInt 12, bitOffset = 0, line = 2, column = 7}
      val sp1 = SourcePos.spanAt (SOME "a.asn", p1)
      val sp2 = SourcePos.spanAt (SOME "b.asn", p2)
      val merged = SourcePos.spanBetween (sp1, sp2)
      val mergedNone = SourcePos.spanBetween (SourcePos.spanAt (NONE, p1), sp2)
    in
      check ("start",
        #byteOffset SourcePos.start = IntInf.fromInt 0
        andalso #bitOffset SourcePos.start = 0
        andalso #line SourcePos.start = 1
        andalso #column SourcePos.start = 1);
      check ("emptySpan",
        #source sp0 = NONE
        andalso #startPos sp0 = SourcePos.start
        andalso #endPos sp0 = SourcePos.start);
      check ("atByte >32-bit",
        #source spAt = SOME "blob.bin"
        andalso #byteOffset (#startPos spAt) = bigOff
        andalso #line (#startPos spAt) = 0
        andalso #bitOffset (#startPos spAt) = 0);
      check ("atByte clamps negative",
        #byteOffset (#startPos spNeg) = IntInf.fromInt 0);
      check ("byteRange normal & reversed",
        #byteOffset (#startPos spRng) = bigOff
        andalso #byteOffset (#endPos spRng) = bigHi
        andalso #byteOffset (#startPos spSwap) = IntInf.fromInt 20
        andalso #byteOffset (#endPos spSwap) = IntInf.fromInt 20);
      check ("spanBetween source precedence",
        #source merged = SOME "a.asn"
        andalso #startPos merged = p1
        andalso #endPos merged = p2
        andalso #source mergedNone = SOME "b.asn");
      check ("formatPos",
        SourcePos.formatPos SourcePos.start = "1:1"
        andalso SourcePos.formatPos p2 = "2:7"
        andalso SourcePos.formatPos p1 = "byte 5:3"
        andalso SourcePos.formatPos (#startPos spAt) = "byte 8589934592");
      check ("formatSpan",
        SourcePos.formatSpan sp0 = "1:1"
        andalso SourcePos.formatSpan spAt = "blob.bin:byte 8589934592"
        andalso SourcePos.formatSpan {source = SOME "a.json", startPos = SourcePos.start, endPos = SourcePos.start} = "a.json:1:1")
    end

  fun testExtractLine () =
    let
      val lf = "alpha\nbeta\ngamma"
      val crlf = "one\r\ntwo\r\n\r\nfour\r\n"
      val cr = "first\rsecond\rthird"
    in
      check ("extractLine LF",
        SourcePos.extractLine (lf, 0) = NONE
        andalso SourcePos.extractLine (lf, 1) = SOME "alpha"
        andalso SourcePos.extractLine (lf, 2) = SOME "beta"
        andalso SourcePos.extractLine (lf, 3) = SOME "gamma"
        andalso SourcePos.extractLine (lf, 4) = NONE);
      check ("extractLine CRLF + blank line",
        SourcePos.extractLine (crlf, 1) = SOME "one"
        andalso SourcePos.extractLine (crlf, 2) = SOME "two"
        andalso SourcePos.extractLine (crlf, 3) = SOME ""
        andalso SourcePos.extractLine (crlf, 4) = SOME "four"
        andalso SourcePos.extractLine (crlf, 5) = SOME ""
        andalso SourcePos.extractLine (crlf, 6) = NONE);
      check ("extractLine CR",
        SourcePos.extractLine (cr, 1) = SOME "first"
        andalso SourcePos.extractLine (cr, 2) = SOME "second"
        andalso SourcePos.extractLine (cr, 3) = SOME "third"
        andalso SourcePos.extractLine (cr, 4) = NONE);
      check ("extractLine empty string",
        SourcePos.extractLine ("", 1) = SOME ""
        andalso SourcePos.extractLine ("", 2) = NONE)
    end

  fun testDiagnostics () =
    let
      val sp = {
        source = SOME "cfg.toml",
        startPos = {byteOffset = IntInf.fromInt 12, bitOffset = 0, line = 2, column = 5},
        endPos = {byteOffset = IntInf.fromInt 16, bitOffset = 0, line = 2, column = 9}
      }
      val d = {
        category = "Syntax",
        code = "E042",
        message = "bad value",
        span = sp,
        context = SOME "in table [pkg]"
      }
      val dNoCtx = {
        category = "Syntax",
        code = "E001",
        message = "bad",
        span = {source = SOME "a.json", startPos = SourcePos.start, endPos = SourcePos.start},
        context = NONE
      }
      val src = "[pkg]\nkey = oops\nnext = 1\n"
      val rendered = SourcePos.formatDiagnosticWithSource (fn s => s) (src, d)
      val want =
        "cfg.toml:2:5: [Syntax/E042] bad value (in table [pkg])\n"
        ^ "2 | key = oops\n"
        ^ "  |     ^^^^"
      val binDiag = {
        category = "Decode",
        code = "B001",
        message = "truncated TLV",
        span = SourcePos.atByte (SOME "der.bin", IntInf.fromInt 3),
        context = NONE
      }

      (* Unicode display-width caret alignment: CJK (2 cols), combining (0 cols), tab, and huge column clamp *)
      val maxCol = case Int.maxInt of SOME m => m | NONE => 1073741823
      fun mkDiag (ln, sc, ec) = {
        category = "Syntax",
        code = "U1",
        message = "m",
        span = {
          source = NONE,
          startPos = {byteOffset = IntInf.fromInt 0, bitOffset = 0, line = ln, column = sc},
          endPos = {byteOffset = IntInf.fromInt 0, bitOffset = 0, line = ln, column = ec}
        },
        context = NONE
      }
      val cjkSrc = "a\228\184\173z"
      val cjkAfter = SourcePos.formatDiagnosticWithSource (fn s => s) (cjkSrc, mkDiag (1, 3, 4))
      val cjkWide = SourcePos.formatDiagnosticWithSource (fn s => s) (cjkSrc, mkDiag (1, 2, 3))
      val combSrc = "e\204\129x"
      val combAfter = SourcePos.formatDiagnosticWithSource (fn s => s) (combSrc, mkDiag (1, 3, 4))
      val tabSrc = "\tfoo"
      val tabSpan = SourcePos.formatDiagnosticWithSource (fn s => s) (tabSrc, mkDiag (1, 2, 5))
      val hugeStart = SourcePos.formatDiagnosticWithSource (fn s => s) ("abc", mkDiag (1, maxCol, maxCol))
      val hugeEnd = SourcePos.formatDiagnosticWithSource (fn s => s) ("abc", mkDiag (1, 2, maxCol))
    in
      check ("formatDiagnostic without context",
        SourcePos.formatDiagnostic (fn s => s) dNoCtx = "a.json:1:1: [Syntax/E001] bad");
      check ("formatDiagnostic with context",
        SourcePos.formatDiagnostic (fn s => s) d = "cfg.toml:2:5: [Syntax/E042] bad value (in table [pkg])");
      check ("formatDiagnosticWithSource caret span", rendered = want);
      check ("formatDiagnosticWithSource binary fallback (line 0)",
        SourcePos.formatDiagnosticWithSource (fn s => s) (src, binDiag) = "der.bin:byte 3: [Decode/B001] truncated TLV");
      check ("formatDiagnosticWithSource Unicode display width, tabs, and huge column clamp",
        cjkAfter = "1:3: [Syntax/U1] m\n1 | " ^ cjkSrc ^ "\n  |    ^"
        andalso cjkWide = "1:2: [Syntax/U1] m\n1 | " ^ cjkSrc ^ "\n  |  ^^"
        andalso combAfter = "1:3: [Syntax/U1] m\n1 | " ^ combSrc ^ "\n  |  ^"
        andalso tabSpan = "1:2: [Syntax/U1] m\n1 | \tfoo\n  | \t^^^"
        andalso hugeStart = "1:" ^ Int.toString maxCol ^ ": [Syntax/U1] m\n1 | abc\n  |    ^"
        andalso hugeEnd = "1:2: [Syntax/U1] m\n1 | abc\n  |  ^^")
    end

  fun testHexDump () =
    let
      val v = Byte.stringToBytes "Hello\000World!\001\002\003\004XYZ"
      val dump = SourcePos.formatHexDump (v, IntInf.fromInt 6, 12)
      val emptyDump = SourcePos.formatHexDump (Byte.stringToBytes "", IntInf.fromInt 0, 16)
      val negDump = SourcePos.formatHexDump (v, IntInf.fromInt (~5), 4)
      val maxWin = case Int.maxInt of SOME m => m | NONE => 1073741823
      val minWin = case Int.minInt of SOME m => m | NONE => ~1073741824
      val maxWinDump = SourcePos.formatHexDump (v, IntInf.fromInt 10, maxWin)
      val minWinDump = SourcePos.formatHexDump (v, IntInf.fromInt 10, minWin)
      val pastEndDump = SourcePos.formatHexDump (v, mkInf "8589934592", 16)
      val hasRow0 = String.isSubstring "00000000: 48 65 6C 6C 6F 00 57 6F 72 6C 64 21 01 02 03 04 |Hello.World!....|" dump
      val hasRow16 = String.isSubstring "00000010: 58 59 5A" dump
      val hasCaret = String.isSubstring "^^" dump
    in
      check ("formatHexDump multi-row + ASCII + caret",
        hasRow0 andalso hasRow16 andalso hasCaret);
      check ("formatHexDump empty",
        String.isSubstring "00000000:" emptyDump andalso String.isSubstring "^^" emptyDump);
      check ("formatHexDump negative offset clamped to 0",
        String.isSubstring "00000000:" negDump andalso String.isSubstring "          ^^" negDump);
      check ("formatHexDump extreme window (maxInt/minInt) and >32-bit offset clamp without Overflow",
        String.isSubstring "00000000:" maxWinDump
        andalso String.isSubstring "00000010:" maxWinDump
        andalso String.isSubstring "^^" maxWinDump
        andalso String.isSubstring "^^" minWinDump
        andalso String.isSubstring "00000010:" pastEndDump
        andalso String.isSubstring "^^" pastEndDump)
    end

  fun testLineTable () =
    let
      val emptyTbl = LineTable.build ""
      val singleTbl = LineTable.build "hello"
      val multiTbl = LineTable.build "a\nb\nc"
      val crlfTbl = LineTable.build "one\r\ntwo\r\n\r\nfour"
      val crTbl = LineTable.build "first\rsecond"
      (* UTF-8: "a" (1B) + U+00E9 (2B: \195\169) + U+4E2D (3B: \228\184\173)
                + U+1F600 (4B: \240\159\152\128) + "z\nb" *)
      val utf8Src = "a\195\169\228\184\173\240\159\152\128z\nb"
      val utf8Tbl = LineTable.build utf8Src
      val p0 = LineTable.posAt (utf8Tbl, 0)
      val pZ = LineTable.posAt (utf8Tbl, 10)
      val pB = LineTable.posAt (utf8Tbl, 12)
      val sp = LineTable.spanOf (utf8Tbl, SOME "u.sml", 1, 10)
      val spRev = LineTable.spanOf (utf8Tbl, NONE, 10, 2)
      val badUtf8Tbl = LineTable.build "a\240\159\nb"
      val maxOff = case Int.maxInt of SOME m => m | NONE => 1073741823
      val minOff = case Int.minInt of SOME m => m | NONE => ~1073741824
      val escaped = LineTable.escapeFileName "dir/file\n\r\t\000\027name.sml"
      val escapedC1 = LineTable.escapeFileName "x\194\155[31my"
      fun noControls s =
        List.all (fn c => Char.ord c >= 32 andalso Char.ord c <> 127) (String.explode s)
    in
      check ("LineTable.lineCount across LF, CRLF, CR, empty",
        LineTable.lineCount emptyTbl = 1
        andalso LineTable.lineCount singleTbl = 1
        andalso LineTable.lineCount multiTbl = 3
        andalso LineTable.lineCount crlfTbl = 4
        andalso LineTable.lineCount crTbl = 2);
      check ("LineTable.lineCol 1-based byte columns, CRLF mid-terminator & extreme clamping",
        LineTable.lineCol (multiTbl, 0) = (1, 1)
        andalso LineTable.lineCol (multiTbl, 2) = (2, 1)
        andalso LineTable.lineCol (multiTbl, 4) = (3, 1)
        andalso LineTable.lineCol (multiTbl, ~5) = (1, 1)
        andalso LineTable.lineCol (emptyTbl, 0) = (1, 1)
        andalso LineTable.lineCol (emptyTbl, maxOff) = (1, 1)
        andalso LineTable.lineCol (emptyTbl, minOff) = (1, 1)
        andalso LineTable.lineCol (crlfTbl, 3) = (1, 4)
        andalso LineTable.lineCol (crlfTbl, 4) = (1, 5)
        andalso LineTable.lineCol (crlfTbl, 5) = (2, 1)
        andalso LineTable.lineCol (crlfTbl, 10) = (3, 1)
        andalso LineTable.lineCol (crlfTbl, 12) = (4, 1)
        andalso LineTable.lineCol (crTbl, 6) = (2, 1));
      check ("LineTable.utf8Col scalar vs byte columns including mid-scalar & ill-formed UTF-8",
        LineTable.lineCol (utf8Tbl, 0) = (1, 1)
        andalso LineTable.utf8Col (utf8Tbl, 0) = (1, 1)
        andalso LineTable.lineCol (utf8Tbl, 1) = (1, 2)
        andalso LineTable.utf8Col (utf8Tbl, 1) = (1, 2)
        andalso LineTable.utf8Col (utf8Tbl, 2) = (1, 2)
        andalso LineTable.lineCol (utf8Tbl, 3) = (1, 4)
        andalso LineTable.utf8Col (utf8Tbl, 3) = (1, 3)
        andalso LineTable.utf8Col (utf8Tbl, 4) = (1, 3)
        andalso LineTable.utf8Col (utf8Tbl, 5) = (1, 3)
        andalso LineTable.lineCol (utf8Tbl, 6) = (1, 7)
        andalso LineTable.utf8Col (utf8Tbl, 6) = (1, 4)
        andalso LineTable.utf8Col (utf8Tbl, 7) = (1, 4)
        andalso LineTable.utf8Col (utf8Tbl, 8) = (1, 4)
        andalso LineTable.utf8Col (utf8Tbl, 9) = (1, 4)
        andalso LineTable.lineCol (utf8Tbl, 10) = (1, 11)
        andalso LineTable.utf8Col (utf8Tbl, 10) = (1, 5)
        andalso LineTable.lineCol (utf8Tbl, 12) = (2, 1)
        andalso LineTable.utf8Col (utf8Tbl, 12) = (2, 1)
        andalso LineTable.utf8Col (utf8Tbl, 13) = (2, 2)
        andalso LineTable.utf8Col (utf8Tbl, maxOff) = (2, 2)
        andalso LineTable.utf8Col (utf8Tbl, minOff) = (1, 1)
        andalso LineTable.utf8Col (badUtf8Tbl, 1) = (1, 2)
        andalso LineTable.utf8Col (badUtf8Tbl, 2) = (1, 2)
        andalso LineTable.utf8Col (badUtf8Tbl, 3) = (1, 3)
        andalso LineTable.utf8Col (badUtf8Tbl, 4) = (2, 1));
      check ("LineTable.posAt and spanOf (normal and reversed)",
        #byteOffset p0 = IntInf.fromInt 0
        andalso #bitOffset p0 = 0
        andalso #line p0 = 1
        andalso #column p0 = 1
        andalso #byteOffset pZ = IntInf.fromInt 10
        andalso #line pZ = 1
        andalso #column pZ = 5
        andalso #byteOffset pB = IntInf.fromInt 12
        andalso #line pB = 2
        andalso #column pB = 1
        andalso #source sp = SOME "u.sml"
        andalso #byteOffset (#startPos sp) = IntInf.fromInt 1
        andalso #line (#startPos sp) = 1
        andalso #column (#startPos sp) = 2
        andalso #byteOffset (#endPos sp) = IntInf.fromInt 10
        andalso #line (#endPos sp) = 1
        andalso #column (#endPos sp) = 5
        andalso #startPos spRev = pZ
        andalso #endPos spRev = pZ);
      check ("LineTable.escapeFileName preserves safe/UTF-8 paths & escapes C0/DEL/C1 controls",
        LineTable.escapeFileName "src/foo/bar.sml" = "src/foo/bar.sml"
        andalso LineTable.escapeFileName "caf\195\169.sml" = "caf\195\169.sml"
        andalso LineTable.escapeFileName "x\194\160y" = "x\194\160y"
        andalso escapedC1 = "x\\x9b;[31my"
        andalso noControls escaped
        andalso String.isSubstring "dir/file" escaped
        andalso String.isSubstring "name.sml" escaped)
    end

  val tests =
    Test.describe "source"
      [Test.it "positions-and-spans" testPositionsAndSpans,
       Test.it "extract-line" testExtractLine,
       Test.it "diagnostics" testDiagnostics,
       Test.it "hex-dump" testHexDump,
       Test.it "line-table" testLineTable]
end

structure SourceMain = Main (struct val name = "source" val tests = SourceTest.tests end)
val () = SourceMain.main ()

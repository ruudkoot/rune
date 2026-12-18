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
    in
      check ("formatDiagnostic without context",
        SourcePos.formatDiagnostic (fn s => s) dNoCtx = "a.json:1:1: [Syntax/E001] bad");
      check ("formatDiagnostic with context",
        SourcePos.formatDiagnostic (fn s => s) d = "cfg.toml:2:5: [Syntax/E042] bad value (in table [pkg])");
      check ("formatDiagnosticWithSource caret span", rendered = want);
      check ("formatDiagnosticWithSource binary fallback (line 0)",
        SourcePos.formatDiagnosticWithSource (fn s => s) (src, binDiag) = "der.bin:byte 3: [Decode/B001] truncated TLV")
    end

  fun testHexDump () =
    let
      val v = Byte.stringToBytes "Hello\000World!\001\002\003\004XYZ"
      val dump = SourcePos.formatHexDump (v, IntInf.fromInt 6, 12)
      val emptyDump = SourcePos.formatHexDump (Byte.stringToBytes "", IntInf.fromInt 0, 16)
      val negDump = SourcePos.formatHexDump (v, IntInf.fromInt (~5), 4)
      val hasRow0 = String.isSubstring "00000000: 48 65 6C 6C 6F 00 57 6F 72 6C 64 21 01 02 03 04 |Hello.World!....|" dump
      val hasRow16 = String.isSubstring "00000010: 58 59 5A" dump
      val hasCaret = String.isSubstring "^^" dump
    in
      check ("formatHexDump multi-row + ASCII + caret",
        hasRow0 andalso hasRow16 andalso hasCaret);
      check ("formatHexDump empty",
        String.isSubstring "00000000:" emptyDump andalso String.isSubstring "^^" emptyDump);
      check ("formatHexDump negative offset clamped to 0",
        String.isSubstring "00000000:" negDump andalso String.isSubstring "          ^^" negDump)
    end

  val tests =
    Test.describe "source"
      [Test.it "positions-and-spans" testPositionsAndSpans,
       Test.it "extract-line" testExtractLine,
       Test.it "diagnostics" testDiagnostics,
       Test.it "hex-dump" testHexDump]
end

structure SourceMain = Main (struct val name = "source" val tests = SourceTest.tests end)
val () = SourceMain.main ()

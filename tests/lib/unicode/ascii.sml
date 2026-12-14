(* libraries: test/unit *)
(* Ascii: exhaustive byte classification, case folding, trimming, and
   prefix/suffix predicates (docs/plans/lib/lib-refactor1.md, C.1). *)
structure AsciiTest =
struct
  val check = Expect.that

  fun byteClassifiers () =
    let
      fun expectedSpace b =
        b = 0x20 orelse b = 0x09 orelse b = 0x0A orelse b = 0x0C orelse b = 0x0D
      fun expectedDigit b = b >= 0x30 andalso b <= 0x39
      fun expectedUpper b = b >= 0x41 andalso b <= 0x5A
      fun expectedLower b = b >= 0x61 andalso b <= 0x7A
      fun expectedAlpha b = expectedUpper b orelse expectedLower b
      fun expectedHex b =
        expectedDigit b
        orelse (b >= 0x41 andalso b <= 0x46)
        orelse (b >= 0x61 andalso b <= 0x66)
      fun expectedHexVal b =
        if b >= 0x30 andalso b <= 0x39 then SOME (b - 0x30)
        else if b >= 0x41 andalso b <= 0x46 then SOME (b - 0x41 + 10)
        else if b >= 0x61 andalso b <= 0x66 then SOME (b - 0x61 + 10)
        else NONE

      fun go b =
        if b > 255 then true
        else
          let
            val c = Char.chr b
            val expLow = if expectedUpper b then Char.chr (b + 32) else c
            val expUp = if expectedLower b then Char.chr (b - 32) else c
          in
            Ascii.isSpace c = expectedSpace b
            andalso Ascii.isDigit c = expectedDigit b
            andalso Ascii.isAlpha c = expectedAlpha b
            andalso Ascii.isAlphaNum c = (expectedAlpha b orelse expectedDigit b)
            andalso Ascii.isHexDigit c = expectedHex b
            andalso Ascii.hexVal c = expectedHexVal b
            andalso Ascii.toLowerChar c = expLow
            andalso Ascii.toUpperChar c = expUp
            andalso go (b + 1)
          end
    in
      check ("all 256 bytes match ASCII tables", go 0);
      check ("vertical tab is not Ascii.isSpace", not (Ascii.isSpace #"\011"));
      check ("form feed is Ascii.isSpace", Ascii.isSpace #"\012");
      check ("non-breaking space lead byte is not Ascii.isSpace", not (Ascii.isSpace (Char.chr 0xA0)))
    end

  fun caseFolding () =
    (check ("toLower empty", Ascii.toLower "" = "");
     check ("toLower already lower", Ascii.toLower "already-lower_09" = "already-lower_09");
     check ("toLower HTTP/1.1", Ascii.toLower "HTTP/1.1" = "http/1.1");
     check ("toLower preserves non-ASCII UTF-8 bytes",
            Ascii.toLower "CAF\195\137 \195\156ber" = "caf\195\137 \195\156ber");
     check ("toUpper empty", Ascii.toUpper "" = "");
     check ("toUpper already upper", Ascii.toUpper "ALREADY_UPPER-09" = "ALREADY_UPPER-09");
     check ("toUpper mixed", Ascii.toUpper "Utf-8/ascii!" = "UTF-8/ASCII!");
     check ("toUpper preserves non-ASCII UTF-8 bytes",
            Ascii.toUpper "caf\195\169 \195\188ber" = "CAF\195\169 \195\188BER");
     check ("eqIgnoreCase match", Ascii.eqIgnoreCase ("Utf-8", "UTF-8"));
     check ("eqIgnoreCase empty", Ascii.eqIgnoreCase ("", ""));
     check ("eqIgnoreCase length mismatch", not (Ascii.eqIgnoreCase ("abc", "abcd")));
     check ("eqIgnoreCase char mismatch", not (Ascii.eqIgnoreCase ("abc", "abd")));
     check ("eqIgnoreCase non-ASCII exact byte match",
            Ascii.eqIgnoreCase ("Caf\195\169", "cAF\195\169")
            andalso not (Ascii.eqIgnoreCase ("Caf\195\169", "Caf\195\137"))))

  fun trimming () =
    (check ("trim empty", Ascii.trim "" = "");
     check ("trim all spaces", Ascii.trim " \t\n\012\r " = "");
     check ("trim none", Ascii.trim "hello" = "hello");
     check ("trim both sides", Ascii.trim " \t\012hi there\r\n " = "hi there");
     check ("trim leaves vertical tab", Ascii.trim "\011hi\011" = "\011hi\011");
     check ("trimLeft", Ascii.trimLeft " \t\r\nhi  " = "hi  ");
     check ("trimLeft all spaces", Ascii.trimLeft "   " = "");
     check ("trimLeft none", Ascii.trimLeft "hi  " = "hi  ");
     check ("trimRight", Ascii.trimRight "  hi \t\r\n" = "  hi");
     check ("trimRight all spaces", Ascii.trimRight "   " = "");
     check ("trimRight none", Ascii.trimRight "  hi" = "  hi");
     check ("trimWith custom predicate", Ascii.trimWith (fn c => c = #"/" orelse c = #".") "//.foo/bar.//" = "foo/bar");
     check ("trimLeftWith custom predicate", Ascii.trimLeftWith Ascii.isDigit "007bond007" = "bond007");
     check ("trimRightWith custom predicate", Ascii.trimRightWith Ascii.isDigit "007bond007" = "007bond");
     check ("trimWith all matching", Ascii.trimWith Ascii.isDigit "12345" = ""))

  fun prefixSuffix () =
    (check ("startsWith basic", Ascii.startsWith {prefix = "http://", text = "http://example.org"});
     check ("startsWith empty prefix", Ascii.startsWith {prefix = "", text = "abc"});
     check ("startsWith empty both", Ascii.startsWith {prefix = "", text = ""});
     check ("startsWith exact", Ascii.startsWith {prefix = "abc", text = "abc"});
     check ("startsWith longer prefix", not (Ascii.startsWith {prefix = "abcd", text = "abc"}));
     check ("startsWith case sensitive", not (Ascii.startsWith {prefix = "HTTP", text = "http"}));
     check ("endsWith basic", Ascii.endsWith {suffix = ".sml", text = "ascii.sml"});
     check ("endsWith empty suffix", Ascii.endsWith {suffix = "", text = "abc"});
     check ("endsWith empty both", Ascii.endsWith {suffix = "", text = ""});
     check ("endsWith exact", Ascii.endsWith {suffix = "abc", text = "abc"});
     check ("endsWith longer suffix", not (Ascii.endsWith {suffix = "abcd", text = "abc"}));
     check ("endsWith case sensitive", not (Ascii.endsWith {suffix = ".SML", text = "ascii.sml"})))

  val tests =
    Test.describe "unicode/ascii"
      [Test.it "byte-classifiers" byteClassifiers,
       Test.it "case-folding" caseFolding,
       Test.it "trimming" trimming,
       Test.it "prefix-suffix" prefixSuffix]
end

structure AsciiMain = Main (struct val name = "unicode/ascii" val tests = AsciiTest.tests end)
val () = AsciiMain.main ()

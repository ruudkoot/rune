(* libraries: test/unit unicode *)
(* Idna: RFC 5890-5894 IDNA2008 Lookup & Registration, RFC 5892 CONTEXTJ &
   CONTEXTO rules, RFC 5893 Bidi rules, RFC 5890 label classification, and
   WHATWG URL Standard section 3.3 domainToAscii / domainToUnicode. *)
structure Idna2008Suite =
struct
  val check = Expect.that

  fun idna2008ProfileChecks () =
    let
      (* Symbols like U+2615 coffee are valid in UTS #46, disallowed in IDNA2008 *)
      val coffee = "\226\152\149.us"
      val sharpS = "fa\195\159.de"
      val upperSharpS = "Fa\195\159.de"
      val decomp = "bu\204\136cher.de"
      val preproc = Idna.preprocessForIdna2008 upperSharpS
    in
      check ("UTS #46 allows coffee, IDNA2008 rejects it",
             Idna.isValid coffee
             andalso not (Idna.isValidWith Idna.idna2008Lookup coffee)
             andalso not (Idna.isValidWith Idna.idna2008Register coffee));
      check ("IDNA2008 accepts lowercase NFC sharp s",
             Idna.toAsciiWith Idna.idna2008Lookup sharpS = "xn--fa-hia.de"
             andalso Idna.toAsciiWith Idna.idna2008Register sharpS = "xn--fa-hia.de");
      check ("IDNA2008 without mapping rejects uppercase and NFD",
             not (Idna.isValidWith Idna.idna2008Lookup upperSharpS)
             andalso not (Idna.isValidWith Idna.idna2008Lookup decomp));
      check ("UTS #46 C3 preprocessing + IDNA2008 accepts uppercase and NFD",
             #unicode preproc = sharpS andalso null (#errors preproc)
             andalso Idna.isValidWith Idna.idna2008Lookup (#unicode preproc)
             andalso Idna.toAsciiWith (Idna.withStandard Idna.Idna2008WithUts46Mapping Idna.idna2008Lookup) decomp
                     = "xn--bcher-kva.de");
      check ("IDNA2008 rejects RFC 6452 U+19DA",
             not (Idna.isValidWith Idna.idna2008Lookup (Utf8.encode 0x19DA)));
      check ("IDNA2008 rejects unassigned U+0378 with UnassignedCodePoint",
             let val r = Idna.toAsciiResult Idna.idna2008Lookup (Utf8.encode 0x0378)
             in List.exists (fn e => #code e = Idna.UnassignedCodePoint) (#errors r) end);
      check ("IDNA2008 A-label round-trip check accepts canonical xn--bcher-kva",
             Idna.toUnicodeWith Idna.idna2008Lookup "xn--bcher-kva.de" = "b\195\188cher.de")
    end

  fun contextJAndOChecks () =
    ( (* CONTEXTJ A.1 ZWNJ: virama or Arabic/Persian joining (with transparent marks) *)
      check ("CONTEXTJ ZWNJ after Devanagari Virama valid",
             null (Idna.checkContextJ [0x0915, 0x094D, 0x200C, 0x0916]));
      check ("CONTEXTJ ZWNJ between Arabic Dual/Right joining (including JoinT) valid",
             null (Idna.checkContextJ [0x0628, 0x200C, 0x0628])
             andalso null (Idna.checkContextJ [0x0628, 0x064E, 0x200C, 0x064F, 0x0627]));
      check ("CONTEXTJ ZWNJ between Latin or doubled invalid (C1)",
             List.exists (fn e => #code e = Idna.ContextJInvalidZwnj)
               (Idna.checkContextJ [0x61, 0x200C, 0x62])
             andalso List.exists (fn e => #code e = Idna.ContextJInvalidZwnj)
                       (Idna.checkContextJ [0x0628, 0x200C, 0x200C, 0x0628]));
      (* CONTEXTJ A.2 ZWJ: only after Virama *)
      check ("CONTEXTJ ZWJ after Sinhala Virama U+0DCA valid",
             null (Idna.checkContextJ [0x0DC1, 0x0DCA, 0x200D, 0x0DBB]));
      check ("CONTEXTJ ZWJ between Arabic letters or at start invalid (C2)",
             List.exists (fn e => #code e = Idna.ContextJInvalidZwj)
               (Idna.checkContextJ [0x0628, 0x200D, 0x0628])
             andalso List.exists (fn e => #code e = Idna.ContextJInvalidZwj)
                       (Idna.checkContextJ [0x200D, 0x0915]));
      (* CONTEXTO A.3 U+00B7 middle dot *)
      check ("CONTEXTO A.3 Catalan l.l valid, a.b invalid",
             null (Idna.checkContextO [0x6C, 0x00B7, 0x6C])
             andalso not (null (Idna.checkContextO [0x61, 0x00B7, 0x6C]))
             andalso not (null (Idna.checkContextO [0x00B7, 0x6C])));
      check ("idna2008Register enforces A.3, idna2008Lookup skips CONTEXTO",
             Idna.isValidWith Idna.idna2008Register "l\194\183l.cat"
             andalso not (Idna.isValidWith Idna.idna2008Register "a\194\183a.cat")
             andalso Idna.isValidWith Idna.idna2008Lookup "a\194\183a.cat");
      (* CONTEXTO A.4 U+0375 Greek Keraia *)
      check ("CONTEXTO A.4 Greek keraia before Greek valid, before Latin invalid",
             null (Idna.checkContextO [0x0375, 0x03B1])
             andalso not (null (Idna.checkContextO [0x0375, 0x61]))
             andalso not (null (Idna.checkContextO [0x0375])));
      (* CONTEXTO A.5 & A.6 Hebrew Geresh/Gershayim *)
      check ("CONTEXTO A.5/A.6 Hebrew punctuation after Hebrew valid, after Latin invalid",
             null (Idna.checkContextO [0x05D0, 0x05F3])
             andalso null (Idna.checkContextO [0x05D0, 0x05F4])
             andalso not (null (Idna.checkContextO [0x61, 0x05F3]))
             andalso not (null (Idna.checkContextO [0x05F4])));
      (* CONTEXTO A.7 U+30FB Katakana Middle Dot *)
      check ("CONTEXTO A.7 U+30FB with Katakana/Hiragana/Han valid, with only Common U+30FC invalid",
             null (Idna.checkContextO [0x30A2, 0x30FB, 0x30A4])
             andalso null (Idna.checkContextO [0x4E2D, 0x30FB])
             andalso not (null (Idna.checkContextO [0x61, 0x30FB, 0x62]))
             andalso not (null (Idna.checkContextO [0x30FC, 0x30FB])));
      (* CONTEXTO A.8 & A.9 Arabic-Indic vs Extended Arabic-Indic digits *)
      check ("CONTEXTO A.8/A.9 pure Arabic-Indic or pure Extended valid, mixed invalid",
             null (Idna.checkContextO [0x0628, 0x0661, 0x0662])
             andalso null (Idna.checkContextO [0x0628, 0x06F1, 0x06F2])
             andalso not (null (Idna.checkContextO [0x0628, 0x0661, 0x06F2]))) )

  fun bidiAndLabelClassChecks () =
    (check ("Bidi domain checks all 6 rules B1-B6 directly",
            null (Idna.checkBidiDomain [[0x05D0, 0x05D1], [0x63, 0x6F, 0x6D]])
            andalso null (Idna.checkBidiDomain [[0x05D0, 0x0308], [0x61, 0x30, 0x0308]])
            andalso List.exists (fn e => #code e = Idna.BidiFirstChar)
                      (Idna.checkBidiDomain [[0x30, 0x61], [0x05D0]])
            andalso List.exists (fn e => #code e = Idna.BidiRtlChar)
                      (Idna.checkBidiDomain [[0x05D0, 0x61, 0x05D1]])
            andalso List.exists (fn e => #code e = Idna.BidiRtlEnd)
                      (Idna.checkBidiDomain [[0x05D0, 0x2D]])
            andalso List.exists (fn e => #code e = Idna.BidiMixedDigits)
                      (Idna.checkBidiDomain [[0x05D0, 0x30, 0x0660, 0x05D0]])
            andalso List.exists (fn e => #code e = Idna.BidiLtrChar)
                      (Idna.checkBidiDomain [[0x61, 0x05D0, 0x62]])
            andalso List.exists (fn e => #code e = Idna.BidiLtrEnd)
                      (Idna.checkBidiDomain [[0x61, 0x2D], [0x05D0]]));
     check ("classifyLabel ALabel / ULabel / AsciiLdh / NonLdhAscii / InvalidLabel",
            Idna.classifyLabel "example" = Idna.AsciiLdh
            andalso Idna.classifyLabel "xn--bcher-kva" = Idna.ALabel
            andalso Idna.classifyLabel "XN--BCHER-KVA" = Idna.ALabel
            andalso Idna.isALabel "xn--bcher-kva"
            andalso Idna.classifyLabel "b\195\188cher" = Idna.ULabel
            andalso Idna.isULabel "b\195\188cher"
            andalso Idna.classifyLabel "_dmarc" = Idna.NonLdhAscii
            andalso Idna.classifyLabel ("_" ^ CharVector.tabulate (63, fn _ => #"a")) = Idna.InvalidLabel
            andalso Idna.classifyLabel "ab--cd" = Idna.InvalidLabel
            andalso Idna.classifyLabel "xn--0" = Idna.InvalidLabel
            andalso Idna.classifyLabel "xn--abc-" = Idna.InvalidLabel
            andalso Idna.classifyLabel "-bad" = Idna.InvalidLabel
            andalso Idna.classifyLabel "" = Idna.InvalidLabel))

  fun whatwgChecks () =
    let
      val oversizedAscii = CharVector.tabulate (4200, fn _ => #"a")
    in
      check ("WHATWG domainToAscii strict vs lenient and maxInputBytes guard",
             Idna.domainToAscii {beStrict = false} "B\195\188cher.example" = SOME "xn--bcher-kva.example"
             andalso Idna.domainToAscii {beStrict = true} "B\195\188cher.example" = SOME "xn--bcher-kva.example"
             andalso Idna.domainToAscii {beStrict = false} "_dmarc.example.com" = SOME "_dmarc.example.com"
             andalso Idna.domainToAscii {beStrict = true} "_dmarc.example.com" = NONE
             andalso Idna.domainToAscii {beStrict = false} "r3---sn.example.com" = SOME "r3---sn.example.com"
             andalso Idna.domainToAscii {beStrict = true} "r3---sn.example.com" = NONE
             andalso Idna.domainToAscii {beStrict = false} "" = NONE
             andalso Idna.domainToAscii {beStrict = false} "exa#mple.org" = NONE
             andalso Idna.domainToAscii {beStrict = false} "XN--0.PT" = SOME "xn--0.pt"
             andalso Idna.domainToAscii {beStrict = true} "XN--0.PT" = NONE
             andalso Idna.domainToAscii {beStrict = false} oversizedAscii = NONE
             andalso Idna.domainToAscii {beStrict = true} oversizedAscii = NONE);
      check ("WHATWG domainToUnicode",
             Idna.domainToUnicode "xn--bcher-kva.example" = "b\195\188cher.example"
             andalso Idna.domainToUnicode "_dmarc.xn--bcher-kva.example" = "_dmarc.b\195\188cher.example")
    end

  val tests =
    Test.describe "idna/idna2008"
      [Test.it "idna2008-lookup-and-register" idna2008ProfileChecks,
       Test.it "contextj-and-contexto" contextJAndOChecks,
       Test.it "bidi-and-label-classification" bidiAndLabelClassChecks,
       Test.it "whatwg-url-section-3.3" whatwgChecks]
end

structure Idna2008Main = Main (struct val name = "idna/idna2008" val tests = Idna2008Suite.tests end)
val () = Idna2008Main.main ()

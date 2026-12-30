(* libraries: test/unit unicode *)
(* IdnaTable: Unicode 18.0.0 version lock, UTS #46 status/mapping spot checks,
   RFC 5892 IDNA2008 categories, RFC 5893 Bidi_Class (including @missing
   unassigned defaults), Joining_Type, CONTEXTO raw scripts, and Nd decimal
   numbering-system zero bases. *)
structure IdnaTablesSuite =
struct
  val check = Expect.that

  fun versionLock () =
    (check ("IdnaTable.version = 18.0.0", IdnaTable.version = "18.0.0");
     check ("locked to Normalize.version", IdnaTable.version = Normalize.version);
     check ("locked to CodePoint.version", IdnaTable.version = CodePoint.version);
     check ("locked to UnicodeSecurity.version", IdnaTable.version = UnicodeSecurity.version);
     check ("Idna.version matches", Idna.version = IdnaTable.version))

  fun uts46Checks () =
    (check ("ASCII a valid, not NV8",
            IdnaTable.uts46Status 0x61 = IdnaTable.Valid andalso not (IdnaTable.isNv8 0x61));
     check ("ASCII A mapped to a", IdnaTable.uts46Status 0x41 = IdnaTable.Mapped [0x61]);
     check ("ASCII _ valid with NV8",
            IdnaTable.uts46Status 0x5F = IdnaTable.Valid andalso IdnaTable.isNv8 0x5F);
     check ("C1 control 0x80 disallowed", IdnaTable.uts46Status 0x80 = IdnaTable.Disallowed);
     check ("soft hyphen U+00AD ignored", IdnaTable.uts46Status 0xAD = IdnaTable.Ignored);
     check ("sharp s U+00DF deviation -> ss", IdnaTable.uts46Status 0xDF = IdnaTable.Deviation [0x73, 0x73]);
     check ("capital sharp s U+1E9E mapped -> U+00DF (Unicode 15.1+)",
            IdnaTable.uts46Status 0x1E9E = IdnaTable.Mapped [0xDF]);
     check ("final sigma U+03C2 deviation -> U+03C3",
            IdnaTable.uts46Status 0x03C2 = IdnaTable.Deviation [0x03C3]);
     check ("ZWNJ U+200C deviation -> []", IdnaTable.uts46Status 0x200C = IdnaTable.Deviation []);
     check ("ZWJ U+200D deviation -> []", IdnaTable.uts46Status 0x200D = IdnaTable.Deviation []);
     check ("label separators map to U+002E",
            IdnaTable.uts46Status 0x3002 = IdnaTable.Mapped [0x2E]
            andalso IdnaTable.uts46Status 0xFF0E = IdnaTable.Mapped [0x2E]
            andalso IdnaTable.uts46Status 0xFF61 = IdnaTable.Mapped [0x2E]);
     check ("U+2488 digit one full stop disallowed",
            IdnaTable.uts46Status 0x2488 = IdnaTable.Disallowed);
     check ("U+2615 coffee valid with NV8",
            IdnaTable.uts46Status 0x2615 = IdnaTable.Valid andalso IdnaTable.isNv8 0x2615);
     check ("U+19DA valid with XV8 or NV8",
            IdnaTable.uts46Status 0x19DA = IdnaTable.Valid
            andalso (IdnaTable.isXv8 0x19DA orelse IdnaTable.isNv8 0x19DA));
     check ("U+FDFA multi-codepoint mapping length 18",
            case IdnaTable.uts46Status 0xFDFA of
              IdnaTable.Mapped ms => length ms = 18
            | _ => false);
     check ("out of range disallowed",
            IdnaTable.uts46Status ~1 = IdnaTable.Disallowed
            andalso IdnaTable.uts46Status 0x110000 = IdnaTable.Disallowed
            andalso not (IdnaTable.isNv8 ~1)
            andalso not (IdnaTable.isNv8 0x110000)
            andalso not (IdnaTable.isXv8 ~1)
            andalso not (IdnaTable.isXv8 0x110000));
     check ("ASCII isNv8/isXv8 fast path exact for 0..127",
            List.all (fn c =>
              let
                val isLdhOrDotOrUpper =
                  c = 0x2D orelse c = 0x2E
                  orelse (c >= 0x30 andalso c <= 0x39)
                  orelse (c >= 0x41 andalso c <= 0x5A)
                  orelse (c >= 0x61 andalso c <= 0x7A)
              in
                IdnaTable.isNv8 c = not isLdhOrDotOrUpper
                andalso not (IdnaTable.isXv8 c)
              end) (List.tabulate (128, fn i => i))))

  fun idna2008Checks () =
    (check ("ASCII LDH PValid",
            IdnaTable.idna2008Category 0x2D = IdnaTable.PValid
            andalso IdnaTable.idna2008Category 0x30 = IdnaTable.PValid
            andalso IdnaTable.idna2008Category 0x61 = IdnaTable.PValid);
     check ("ASCII uppercase and underscore Disallowed2008",
            IdnaTable.idna2008Category 0x41 = IdnaTable.Disallowed2008
            andalso IdnaTable.idna2008Category 0x5F = IdnaTable.Disallowed2008);
     check ("sharp s & final sigma PValid",
            IdnaTable.idna2008Category 0xDF = IdnaTable.PValid
            andalso IdnaTable.idna2008Category 0x03C2 = IdnaTable.PValid);
     check ("ZWNJ & ZWJ ContextJ",
            IdnaTable.idna2008Category 0x200C = IdnaTable.ContextJ
            andalso IdnaTable.idna2008Category 0x200D = IdnaTable.ContextJ);
     check ("CONTEXTO chars",
            IdnaTable.idna2008Category 0x00B7 = IdnaTable.ContextO
            andalso IdnaTable.idna2008Category 0x0375 = IdnaTable.ContextO
            andalso IdnaTable.idna2008Category 0x05F3 = IdnaTable.ContextO
            andalso IdnaTable.idna2008Category 0x05F4 = IdnaTable.ContextO
            andalso IdnaTable.idna2008Category 0x30FB = IdnaTable.ContextO
            andalso IdnaTable.idna2008Category 0x0660 = IdnaTable.ContextO
            andalso IdnaTable.idna2008Category 0x06F0 = IdnaTable.ContextO);
     check ("RFC 6452 U+19DA Disallowed2008",
            IdnaTable.idna2008Category 0x19DA = IdnaTable.Disallowed2008);
     check ("U+2615 coffee Disallowed2008",
            IdnaTable.idna2008Category 0x2615 = IdnaTable.Disallowed2008);
     check ("unassigned U+0378 and out-of-range",
            IdnaTable.idna2008Category 0x0378 = IdnaTable.Unassigned
            andalso IdnaTable.idna2008Category ~1 = IdnaTable.Unassigned
            andalso IdnaTable.idna2008Category 0x110000 = IdnaTable.Unassigned))

  fun bidiJoiningScriptDecimalChecks () =
    (check ("Bidi classes L/R/AL/EN/AN/NSM",
            IdnaTable.bidiClass 0x61 = IdnaTable.BidiL
            andalso IdnaTable.bidiClass 0x05D0 = IdnaTable.BidiR
            andalso IdnaTable.bidiClass 0x0628 = IdnaTable.BidiAL
            andalso IdnaTable.bidiClass 0x30 = IdnaTable.BidiEN
            andalso IdnaTable.bidiClass 0x0660 = IdnaTable.BidiAN
            andalso IdnaTable.bidiClass 0x0308 = IdnaTable.BidiNSM);
     check ("Bidi @missing default for unassigned Hebrew U+05CF is R",
            IdnaTable.bidiClass 0x05CF = IdnaTable.BidiR);
     check ("Bidi @missing default for unassigned Arabic U+0600 block",
            IdnaTable.bidiClass 0x074B = IdnaTable.BidiAL);
     check ("isBidiDomainChar",
            IdnaTable.isBidiDomainChar 0x05D0
            andalso IdnaTable.isBidiDomainChar 0x0628
            andalso IdnaTable.isBidiDomainChar 0x0660
            andalso not (IdnaTable.isBidiDomainChar 0x61)
            andalso not (IdnaTable.isBidiDomainChar 0x30));
     check ("Joining_Type D/R/T/U",
            IdnaTable.joiningType 0x0628 = IdnaTable.JoinD
            andalso IdnaTable.joiningType 0x0627 = IdnaTable.JoinR
            andalso IdnaTable.joiningType 0x0308 = IdnaTable.JoinT
            andalso IdnaTable.joiningType 0x61 = IdnaTable.JoinU);
     check ("Raw Script checks avoid Script_Extensions false positives (U+30FC is Common!)",
            IdnaTable.isGreekScript 0x03B1
            andalso not (IdnaTable.isGreekScript 0x61)
            andalso IdnaTable.isHebrewScript 0x05D0
            andalso IdnaTable.isJapaneseOrHanScript 0x3042
            andalso IdnaTable.isJapaneseOrHanScript 0x30A2
            andalso IdnaTable.isJapaneseOrHanScript 0x4E2D
            andalso not (IdnaTable.isJapaneseOrHanScript 0x30FC));
     check ("Nd decimalZeroBase distinguishes contiguous math digit blocks",
            IdnaTable.decimalZeroBase 0x0037 = SOME 0x0030
            andalso IdnaTable.decimalZeroBase 0x0665 = SOME 0x0660
            andalso IdnaTable.decimalZeroBase 0x06F5 = SOME 0x06F0
            andalso IdnaTable.decimalZeroBase 0x1D7CE = SOME 0x1D7CE
            andalso IdnaTable.decimalZeroBase 0x1D7D8 = SOME 0x1D7D8
            andalso IdnaTable.decimalZeroBase 0x0061 = NONE))

  val tests =
    Test.describe "idna/tables"
      [Test.it "version-lock" versionLock,
       Test.it "uts46-table" uts46Checks,
       Test.it "idna2008-table" idna2008Checks,
       Test.it "bidi-joining-script-decimal" bidiJoiningScriptDecimalChecks]
end

structure IdnaTablesMain = Main (struct val name = "idna/tables" val tests = IdnaTablesSuite.tests end)
val () = IdnaTablesMain.main ()

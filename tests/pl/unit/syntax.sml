(* libraries: test/unit test/property unicode language/prolog *)
(* Comprehensive unit and QuickCheck property tests for M6 Prolog front-end
   syntax: PlSource, PlOp, PlToken, PlAst, PlLexer, PlParser, and PlPrint.
   Covers ISO/IEC 13211-1 (TC1/TC2/TC3), ISO/IEC WD TS 13211-4 Unicode quoted
   characters, Ulrich Neumerkel syntax torture tests, SWI-7 feature-flagged
   extensions, live file directives, and parse-print-parse round-trips. *)
structure PlSyntaxTest =
struct
  structure S = PlSource
  structure T = PlToken
  structure O = PlOp
  structure A = PlAst
  structure L = PlLexer
  structure P = PlParser
  structure Pr = PlPrint

  val ns = S.noSpan

  fun parseIso src = P.parseTerm (P.strictIsoState, "<iso>", src)
  fun parseSwi src = P.parseTerm (P.swiState, "<swi>", src)
  fun parseWith st src = P.parseTerm (st, "<test>", src)

  fun canonIso src = Pr.showCanonical (parseIso src)
  fun canonSwi src = Pr.showCanonical (parseSwi src)
  fun canonWith st src = Pr.showCanonical (parseWith st src)

  fun isSyntaxErr (S.SyntaxError _) = true
    | isSyntaxErr _ = false

  fun isSyntaxKind want (S.SyntaxError {kind, ...}) = kind = want
    | isSyntaxKind _ _ = false

  fun isOpErr want (O.OpError {kind, ...}) = kind = want
    | isOpErr _ _ = false

  fun expectCanon (label, src, want) =
    Expect.eq (fn s => s) (label, want, fn () => canonIso src)

  fun expectSwiCanon (label, src, want) =
    Expect.eq (fn s => s) (label, want, fn () => canonSwi src)

  fun expectFails (label, src) =
    Expect.raises (label, isSyntaxErr, fn () => parseIso src)

  fun expectFailsKind (label, kind, src) =
    Expect.raises (label, isSyntaxKind kind, fn () => parseIso src)

  fun expectSwiFails (label, src) =
    Expect.raises (label, isSyntaxErr, fn () => parseSwi src)

  fun expectSwiFailsKind (label, kind, src) =
    Expect.raises (label, isSyntaxKind kind, fn () => parseSwi src)

  fun withOps specs =
    let
      val ops =
        List.foldl (fn ((p, f, n), tbl) => O.define (tbl, p, f, n)) O.iso specs
    in
      {ops = ops, lexer = L.strictIsoConfig}
    end

  fun testSource () =
    let
      val src = "caf\195\169\n\206\187x\r\n\240\159\152\128y"
      val txt = S.text {file = "test.pl", bytes = src}
      val p0 = S.position (txt, 0)
      val pCafeEnd = S.position (txt, 5)
      val pLam = S.position (txt, 6)
      val pX = S.position (txt, 8)
      val pEmoji = S.position (txt, 11)
      val pY = S.position (txt, 15)
      val sp1 = S.spanOf (txt, 6, 9)
      val sp2 = S.spanOf (txt, 11, 16)
      val joined = S.join (sp1, sp2)
      val ctrlSpan = S.make {file = "a\027b.pl", start = 0, stop = 1, line = 2, column = 3}
    in
      Expect.that ("file name", S.file txt = "test.pl");
      Expect.that ("pos start", #line p0 = 1 andalso #column p0 = 1);
      Expect.that ("pos after UTF-8 cafe", #line pCafeEnd = 1 andalso #column pCafeEnd = 5);
      Expect.that ("pos line 2 lambda", #line pLam = 2 andalso #column pLam = 1);
      Expect.that ("pos line 2 x after 2-byte lambda", #line pX = 2 andalso #column pX = 2);
      Expect.that ("pos line 3 after CRLF", #line pEmoji = 3 andalso #column pEmoji = 1);
      Expect.that ("pos line 3 y after 4-byte emoji", #line pY = 3 andalso #column pY = 2);
      Expect.that ("join spans", #start joined = 6 andalso #stop joined = 16 andalso #line joined = 2);
      Expect.that ("join noSpan left", S.join (S.noSpan, sp1) = sp1);
      Expect.that ("join noSpan right", S.join (sp1, S.noSpan) = sp1);
      Expect.eq (fn s => s) ("formatSpan escapes control", "a\\u{1B}b.pl:2:3", fn () => S.formatSpan ctrlSpan);
      Expect.eq (fn s => s) ("formatError", "test.pl:2:1: syntax_error(unexpected_token): bad",
                 fn () => S.formatError {span = sp1, kind = "unexpected_token", message = "bad"})
    end

  fun testOpTable () =
    let
      val t1 = O.define (O.iso, 500, O.XFX, "loves")
      val t2 = O.define (O.iso, 0, O.FY, "-")
      val t3 = O.define (O.iso, 500, O.XFX, "foo")
      val t4 = O.define (O.define (t3, 0, O.XFX, "foo"), 500, O.XF, "foo")
      val allOps = O.all O.iso
      fun isSorted [] = true
        | isSorted [_] = true
        | isSorted (a :: (b :: rest)) =
            (case String.compare (#name a, #name b) of
               LESS => true
             | GREATER => false
             | EQUAL => O.classOf (#fixity a) = O.Prefix)
            andalso isSorted (b :: rest)
    in
      Expect.that ("iso has TC2 bar 1105 xfy", O.lookupInfix (O.iso, "|") = SOME (1105, O.XFY));
      Expect.that ("iso has TC2 div 400 yfx", O.lookupInfix (O.iso, "div") = SOME (400, O.YFX));
      Expect.that ("iso has TC1 prefix + 200 fy", O.lookupPrefix (O.iso, "+") = SOME (200, O.FY));
      Expect.that ("iso has module : 600 xfy", O.lookupInfix (O.iso, ":") = SOME (600, O.XFY));
      Expect.that ("isoCore omits :", O.lookupInfix (O.isoCore, ":") = NONE);
      Expect.that ("iso has :- both prefix and infix",
                   O.lookupPrefix (O.iso, ":-") = SOME (1200, O.FX)
                   andalso O.lookupInfix (O.iso, ":-") = SOME (1200, O.XFX));
      Expect.that ("iso has --> 1200 xfx", O.lookupInfix (O.iso, "-->") = SOME (1200, O.XFX));
      Expect.that ("immutability: iso unchanged", O.lookupInfix (O.iso, "loves") = NONE);
      Expect.that ("defined loves", O.lookupInfix (t1, "loves") = SOME (500, O.XFX));
      Expect.that ("remove prefix - keeps infix -",
                   O.lookupPrefix (t2, "-") = NONE
                   andalso O.lookupInfix (t2, "-") = SOME (500, O.YFX));
      Expect.raises ("priority < 0", isOpErr "domain_error", fn () => O.define (O.iso, ~1, O.FX, "z"));
      Expect.raises ("priority > 1200", isOpErr "domain_error", fn () => O.define (O.iso, 1201, O.FX, "z"));
      Expect.raises ("cannot modify comma", isOpErr "permission_error", fn () => O.define (O.iso, 500, O.XFX, ","));
      Expect.raises ("cannot create []", isOpErr "permission_error", fn () => O.define (O.iso, 500, O.FX, "[]"));
      Expect.raises ("cannot create {}", isOpErr "permission_error", fn () => O.define (O.iso, 500, O.FX, "{}"));
      Expect.raises ("cannot lower bar below 1001", isOpErr "permission_error", fn () => O.define (O.iso, 1000, O.XFY, "|"));
      Expect.raises ("cannot make bar prefix", isOpErr "permission_error", fn () => O.define (O.iso, 1105, O.FX, "|"));
      Expect.raises ("cannot remove bar", isOpErr "permission_error", fn () => O.define (O.iso, 0, O.XFY, "|"));
      Expect.raises ("infix+postfix conflict", isOpErr "permission_error", fn () => O.define (t3, 500, O.XF, "foo"));
      Expect.that ("remove infix then add postfix", O.lookupPostfix (t4, "foo") = SOME (500, O.XF));
      Expect.that ("all sorted deterministically", isSorted allOps);
      Expect.that ("matching priority 1200", List.length (O.matching (O.iso, SOME 1200, NONE, NONE)) = 4);
      Expect.that ("fixity round-trip",
                   List.all (fn f => O.fixityFromString (O.fixityToString f) = SOME f)
                            [O.FX, O.FY, O.XF, O.YF, O.XFX, O.XFY, O.YFX]);
      Expect.that ("ext tables merge",
                   O.lookupPrefix (O.merge (O.iso, O.swiExt), "table") = SOME (1150, O.FX)
                   andalso O.lookupInfix (O.merge (O.iso, O.clpfdExt), "#=") = SOME (700, O.XFX)
                   andalso O.lookupInfix (O.merge (O.iso, O.rationalExt), "rdiv") = SOME (400, O.YFX))
    end

  fun tokKinds cfg src =
    List.map #token (L.tokenizeString (cfg, "<lex>", src))

  fun tokListEq ([], []) = true
    | tokListEq (x :: xs, y :: ys) = T.equal (x, y) andalso tokListEq (xs, ys)
    | tokListEq _ = false

  fun expectToks (label, cfg, src, want) =
    Expect.equal
      (tokListEq, fn ts => "[" ^ String.concatWith ", " (List.map T.show ts) ^ "]")
      (label, want, fn () => tokKinds cfg src)

  fun testLexerIso () =
    let
      val ccTbl = L.setCharConv (L.emptyCharConv, Char.ord #"a", Char.ord #"b")
      val cfgCC = {
        doubleQuotes = L.DQCodes,
        backQuotes = L.BQCodes,
        characterEscapes = true,
        charConversion = true,
        charConvTable = ccTbl,
        rationals = false,
        swiStrings = false,
        swiDicts = false,
        unicodeIdentifiers = false
      }
      val cfgDQChars = {
        doubleQuotes = L.DQChars,
        backQuotes = L.BQChars,
        characterEscapes = true,
        charConversion = false,
        charConvTable = L.emptyCharConv,
        rationals = false,
        swiStrings = false,
        swiDicts = false,
        unicodeIdentifiers = false
      }
      val cfgDQAtom = {
        doubleQuotes = L.DQAtom,
        backQuotes = L.BQAtom,
        characterEscapes = true,
        charConversion = false,
        charConvTable = L.emptyCharConv,
        rationals = false,
        swiStrings = false,
        swiDicts = false,
        unicodeIdentifiers = false
      }
      val bigStr = "1234567890123456789012345678901234567890"
      val bigVal = Option.valOf (IntInf.fromString bigStr)
    in
      (* OpenCT vs Open *)
      expectToks ("OpenCT for f(a)", L.strictIsoConfig, "f(a).",
                  [T.TokAtom ("f", false), T.TokOpenCT, T.TokAtom ("a", false), T.TokClose, T.TokEnd, T.TokEof]);
      expectToks ("Open for f (a)", L.strictIsoConfig, "f (a).",
                  [T.TokAtom ("f", false), T.TokOpen, T.TokAtom ("a", false), T.TokClose, T.TokEnd, T.TokEof]);
      expectToks ("Open after block comment f/*c*/(a)", L.strictIsoConfig, "f/*c*/(a).",
                  [T.TokAtom ("f", false), T.TokOpen, T.TokAtom ("a", false), T.TokClose, T.TokEnd, T.TokEof]);
      (* Comments & BOM *)
      expectToks ("UTF-8 BOM skipped", L.strictIsoConfig, "\239\187\191foo.",
                  [T.TokAtom ("foo", false), T.TokEnd, T.TokEof]);
      expectToks ("non-nesting block comment", L.strictIsoConfig, "/* /* inner */ a. % line comment",
                  [T.TokAtom ("a", false), T.TokEnd, T.TokEof]);
      expectToks ("dot before % is End", L.strictIsoConfig, "a.%comment\n",
                  [T.TokAtom ("a", false), T.TokEnd, T.TokEof]);
      expectToks ("dot before /* is graphic ./*", L.strictIsoConfig, "a./*c*/",
                  [T.TokAtom ("a", false), T.TokAtom ("./*", false), T.TokAtom ("c", false),
                   T.TokAtom ("*/", false), T.TokEof]);
      expectToks ("solo !! splits into two atoms", L.strictIsoConfig, "!!;;",
                  [T.TokAtom ("!", false), T.TokAtom ("!", false),
                   T.TokAtom (";", false), T.TokAtom (";", false), T.TokEof]);
      Expect.raises ("unterminated block comment",
                     isSyntaxKind "unterminated_comment",
                     fn () => L.tokenizeString (L.strictIsoConfig, "<lex>", "/* nope"));
      (* Integers and bases *)
      Expect.that ("big IntInf literal",
                   A.equal (parseIso (bigStr ^ "."), A.Int (bigVal, ns)));
      expectCanon ("0b binary", "0b101101.", "45");
      expectCanon ("0o octal", "0o755.", "493");
      expectCanon ("0x hex", "0xDeadBeef.", "3735928559");
      (* 50,000 digits: a reader that makes a product for each takes a minute *)
      let
        fun zeros n = CharVector.tabulate (n, fn _ => #"0")
        val i = IntInf.fromInt
      in
        Expect.that ("long integers",
                     tokListEq (tokKinds L.strictIsoConfig ("1" ^ zeros 49998 ^ "7 0x1" ^ zeros 40000 ^ " 0o1" ^ zeros 40000 ^ " ."),
                                [T.TokInt (IntInf.+ (IntInf.pow (i 10, 49999), i 7)), T.TokInt (IntInf.pow (i 16, 40000)),
                                 T.TokInt (IntInf.pow (i 8, 40000)), T.TokEnd, T.TokEof]))
      end;
      expectToks ("0x maximal munch without hex digits", L.strictIsoConfig, "0x.",
                  [T.TokInt (IntInf.fromInt 0), T.TokAtom ("x", false), T.TokEnd, T.TokEof]);
      expectToks ("0b maximal munch without bin digits", L.strictIsoConfig, "0b 1.",
                  [T.TokInt (IntInf.fromInt 0), T.TokAtom ("b", false),
                   T.TokInt (IntInf.fromInt 1), T.TokEnd, T.TokEof]);
      expectToks ("1.0e+a maximal munch", L.strictIsoConfig, "1.0e+a.",
                  [T.TokFloat 1.0, T.TokAtom ("e", false), T.TokAtom ("+", false),
                   T.TokAtom ("a", false), T.TokEnd, T.TokEof]);
      (* Character codes 0'c *)
      expectCanon ("0'a", "0'a.", "97");
      expectCanon ("0' space", "0' .", "32");
      expectCanon ("0'+", "0'+.", "43");
      expectCanon ("0'.", "0'.. ", "46");
      expectCanon ("0''' doubled quote", "0'''.", "39");
      expectCanon ("0'\\' escaped quote", "0'\\'.", "39");
      expectCanon ("0'\\\\ escaped backslash", "0'\\\\.", "92");
      expectCanon ("0'\\n newline escape", "0'\\n.", "10");
      expectCanon ("0'\\x41\\ hex escape", "0'\\x41\\.", "65");
      expectCanon ("0'\\101\\ octal escape", "0'\\101\\.", "65");
      expectCanon ("0'\\u03BB Unicode", "0'\\u03BB.", "955");
      expectCanon ("0'\\U0001F600 Unicode", "0'\\U0001F600.", "128512");
      expectCanon ("0'lambda UTF-8", "0'\206\187.", "955");
      expectCanon ("0'emoji UTF-8", "0'\240\159\152\128.", "128512");
      expectCanon ("0'' unescaped single quote (TC2)", "0''.", "39");
      expectFailsKind ("raw newline in 0' rejected", "invalid_character_code", "0'\n.");
      expectFailsKind ("continuation in 0' rejected", "invalid_escape", "0'\\\na.");
      expectFailsKind ("raw tab in 0' rejected", "invalid_character_code", "0'\t.");
      (* Floats *)
      expectCanon ("float simple", "1.5.", "1.5");
      expectCanon ("float exp neg", "1.5e-3.", "0.0015");
      expectCanon ("float exp pos", "2.5E+2.", "250.0");
      expectFailsKind ("float overflow rejected", "float_overflow", "1.0e9999.");
      (* Quoted atoms & ISO + WD TS 13211-4 escapes *)
      Expect.that ("doubled quote in atom",
                   A.equal (parseIso "'it''s'.", A.Atom ("it's", ns)));
      Expect.that ("line continuation LF and CRLF",
                   A.equal (parseIso "'ab\\\ncd\\\r\nef'.", A.Atom ("abcdef", ns)));
      Expect.that ("all ISO control & meta escapes",
                   A.equal (parseIso "'\\a\\b\\f\\n\\r\\t\\v\\\\\\'\\\"\\`'.",
                            A.Atom ("\007\008\012\n\r\t\011\\'\"`", ns)));
      Expect.that ("octal & hex escapes",
                   A.equal (parseIso "'\\101\\\\x42\\\\x03BB\\'.",
                            A.Atom ("AB\206\187", ns)));
      Expect.that ("WD TS 13211-4 \\uXXXX and \\UXXXXXXXX",
                   A.equal (parseIso "'\\u03BB\\U0001F600'.",
                            A.Atom ("\206\187\240\159\152\128", ns)));
      Expect.that ("direct UTF-8 in quoted atom",
                   A.equal (parseIso "'caf\195\169\206\187\240\159\152\128'.",
                            A.Atom ("caf\195\169\206\187\240\159\152\128", ns)));
      (* Unicode error rejections *)
      expectFailsKind ("\\uD800 surrogate rejected", "invalid_unicode_escape", "'\\uD800'.");
      expectFailsKind ("\\uDFFF surrogate rejected", "invalid_unicode_escape", "'\\uDFFF'.");
      expectFailsKind ("\\U0000D800 surrogate rejected", "invalid_unicode_escape", "'\\U0000D800'.");
      expectFailsKind ("\\U00110000 > U+10FFFF rejected", "invalid_unicode_escape", "'\\U00110000'.");
      expectFailsKind ("\\xD800\\ surrogate rejected", "invalid_unicode_escape", "'\\xD800\\'.");
      expectFailsKind ("\\x110000\\ > U+10FFFF rejected", "invalid_unicode_escape", "'\\x110000\\'.");
      expectFailsKind ("octal surrogate rejected", "invalid_unicode_escape", "'\\154000\\'.");
      expectFailsKind ("truncated \\u03B rejected", "invalid_unicode_escape", "'\\u03B'.");
      expectFailsKind ("truncated \\U0001F60 rejected", "invalid_unicode_escape", "'\\U0001F60'.");
      expectFailsKind ("empty \\x\\ rejected", "invalid_escape", "'\\x\\'.");
      expectFailsKind ("unknown \\z escape rejected", "invalid_escape", "'\\z'.");
      expectFailsKind ("unterminated quoted atom", "unterminated_quoted_atom", "'abc");
      expectFailsKind ("unescaped newline in quoted atom", "unescaped_newline", "'a\nb'.");
      expectFailsKind ("unescaped tab in quoted atom", "invalid_character", "'a\tb'.");
      expectFailsKind ("invalid UTF-8 byte", "invalid_utf8", "'\255'.");
      expectFailsKind ("overlong UTF-8", "invalid_utf8", "'\192\128'.");
      expectFailsKind ("UTF-8 encoded surrogate", "invalid_utf8", "'\237\160\128'.");
      expectFailsKind ("non-ASCII unquoted ident rejected in strict ISO", "invalid_character", "\206\187.");
      (* char_conversion *)
      expectCanon ("char_conversion off leaves a alone", "f(a, 'a', 0'a).", "f(a,a,97)");
      Expect.eq (fn s => s)
        ("char_conversion on converts outside quotes and in 0'c, not inside quotes",
         "f(b,a,98,'.'(97,[]))",
         fn () => canonWith {ops = O.iso, lexer = cfgCC} "f(a, 'a', 0'a, \"a\").");
      (* double_quotes modes *)
      expectCanon ("double_quotes=codes with Unicode", "\"A\206\187\".", "'.'(65,'.'(955,[]))");
      Expect.eq (fn s => s)
        ("double_quotes=chars with Unicode",
         "'.'(a,'.'('\206\187',[]))",
         fn () => canonWith {ops = O.iso, lexer = cfgDQChars} "\"a\206\187\".");
      Expect.eq (fn s => s)
        ("double_quotes=atom",
         "hello",
         fn () => canonWith {ops = O.iso, lexer = cfgDQAtom} "\"hello\".");
      expectCanon ("empty double quotes codes", "\"\".", "[]");
      expectCanon ("back quotes codes", "`ab`.", "'.'(97,'.'(98,[]))")
    end

  fun testParserIsoTorture () =
    let
      val stNoUnaryMinus = withOps [(0, O.FY, "-")]
      val stFyF = withOps [(100, O.FY, "f")]
      val stFxG = withOps [(100, O.FX, "g")]
      val stFxPXfQ = withOps [(100, O.FX, "p"), (100, O.XF, "q")]
      val stFyPXfQ = withOps [(100, O.FY, "p"), (100, O.XF, "q")]
      val stFxPYfQ = withOps [(100, O.FX, "p"), (100, O.YF, "q")]
      val stFyRYfS = withOps [(100, O.FY, "r"), (200, O.YF, "s")]
      val stFyR2YfS2 = withOps [(200, O.FY, "r2"), (100, O.YF, "s2")]
      val stFx500F = withOps [(500, O.FX, "f")]
      val stFx200P = withOps [(200, O.FX, "p")]
      val stPostE = withOps [(100, O.XF, "e"), (100, O.XF, "x"), (100, O.XFX, "b")]
    in
      (* Negative numbers vs prefix minus vs canonical minus (ISO 6.3.1.2 + TC2) *)
      expectCanon ("-1", "-1.", "-1");
      expectCanon ("- 1 (ISO 6.3.1.2)", "- 1.", "-1");
      expectCanon ("- /*c*/ 1", "- /*c*/ 1.", "-1");
      expectCanon ("-(1) canonical compound", "-(1).", "-(1)");
      expectCanon ("- (1) prefix minus", "- (1).", "-(1)");
      expectCanon ("'-' 1 quoted minus is prefix op", "'-' 1.", "-(1)");
      expectCanon ("'-'1 quoted minus is prefix op", "'-'1.", "-(1)");
      expectCanon ("-1^2", "-1^2.", "^(-1,2)");
      expectCanon ("- 1^2 (ISO 6.3.1.2)", "- 1^2.", "^(-1,2)");
      expectCanon ("-(1)^2", "-(1)^2.", "^(-(1),2)");
      expectCanon ("- (1)^2", "- (1)^2.", "-(^(1,2))");
      expectCanon ("- a^2", "- a^2.", "-(^(a,2))");
      expectCanon ("- -1", "- -1.", "-(-1)");
      expectCanon ("- - 1", "- - 1.", "-(-1)");
      expectCanon ("- + 1", "- + 1.", "-(+(1))");
      expectCanon ("a + -1", "a + -1.", "+(a,-1)");
      expectCanon ("a + - b", "a + - b.", "+(a,-(b))");
      expectCanon (":- -1", ":- -1.", ":-(-1)");
      expectFails ("--1 is graphic --", "--1.");
      expectFails ("-/*c*/1 is graphic -/*", "-/*c*/1.");
      Expect.that ("-0.0 preserves negative zero",
                   case parseIso "-0.0." of A.Float (r, _) => Real.== (r, 0.0) andalso Real.signBit r | _ => false);
      (* With prefix - removed *)
      Expect.eq (fn s => s) ("no prefix -: -1 still int", "-1", fn () => canonWith stNoUnaryMinus "-1.");
      Expect.eq (fn s => s) ("no prefix -: - 1 still int", "-1", fn () => canonWith stNoUnaryMinus "- 1.");
      Expect.eq (fn s => s) ("no prefix -: -(1) still compound", "-(1)", fn () => canonWith stNoUnaryMinus "-(1).");
      Expect.raises ("no prefix -: - (1) fails", isSyntaxErr, fn () => parseWith stNoUnaryMinus "- (1).");
      (* OpenCT vs Open *)
      expectCanon ("f(a, b)", "f(a, b).", "f(a,b)");
      expectFails ("f (a, b) fails without prefix op", "f (a, b).");
      expectFails ("f/*c*/(1) fails without prefix op", "f/*c*/(1).");
      expectFails ("f() empty arg list rejected in strict ISO", "f().");
      expectFails ("X(1) variable functor rejected", "X(1).");
      expectCanon (":-(a, b) arity 2", ":-(a, b).", ":-(a,b)");
      expectCanon (":- (a, b) arity 1", ":- (a, b).", ":-(','(a,b))");
      (* Lists, curly, empty atoms *)
      expectCanon ("[]", "[].", "[]");
      expectCanon ("[ /* c */ ]", "[ /* c */ ].", "[]");
      expectCanon ("{}", "{}.", "{}");
      expectCanon ("{ /* c */ }", "{ /* c */ }.", "{}");
      expectCanon ("[](1)", "[](1).", "[](1)");
      expectCanon ("[ ](1)", "[ ](1).", "[](1)");
      expectCanon ("'[]'(1)", "'[]'(1).", "[](1)");
      expectCanon ("{}(1)", "{}(1).", "{}(1)");
      expectCanon ("{ }(1)", "{ }(1).", "{}(1)");
      expectCanon ("{a, b}", "{a, b}.", "{}(','(a,b))");
      expectCanon ("[a, b, c]", "[a, b, c].", "'.'(a,'.'(b,'.'(c,[])))");
      expectCanon ("[a, b | c]", "[a, b | c].", "'.'(a,'.'(b,c))");
      expectFails ("[a | b, c] invalid list tail", "[a | b, c].");
      (* TC2 bar, comma, operator priority 1201, associativity *)
      expectCanon ("a | b", "a | b.", "'|'(a,b)");
      expectCanon ("a | b | c right-assoc", "a | b | c.", "'|'(a,'|'(b,c))");
      expectCanon ("a ; b | c precedence", "a ; b | c.", "'|'(;(a,b),c)");
      expectCanon ("a ',' b", "a ',' b.", "','(a,b)");
      expectFails ("f(a ',' b) rejected in strict ISO", "f(a ',' b).");
      expectFails ("[a '|' b] rejected in strict ISO", "[a '|' b].");
      expectCanon ("f((a ',' b))", "f((a ',' b)).", "f(','(a,b))");
      expectCanon ("f(',')", "f(',').", "f(',')");
      expectCanon ("f('|')", "f('|').", "f('|')");
      expectFails ("(,) rejected", "(,).");
      expectFails ("(|) rejected", "(|).");
      expectFails ("f(,) rejected", "f(,).");
      expectFails ("f(|) rejected", "f(|).");
      expectCanon (":- . standalone op atom", ":- .", ":-");
      expectCanon ("(:-).", "(:-).", ":-");
      expectCanon ("{:-}.", "{:-}.", "{}(:-)");
      expectCanon ("f(:-, +).", "f(:-, +).", "f(:-,+)");
      expectCanon ("[:-].", "[:-].", "'.'(:-,[])");
      expectCanon ("[a | :-].", "[a | :-].", "'.'(a,:-)");
      expectFails ("1 + + . rejected", "1 + + .");
      expectFails ("a = :- . rejected", "a = :- .");
      expectFails ("a = + . rejected", "a = + .");
      expectCanon ("1 + (+).", "1 + (+).", "+(1,+)");
      expectCanon ("a = (:-).", "a = (:-).", "=(a,:-)");
      expectFails ("a = b = c non-assoc xfx", "a = b = c.");
      expectCanon ("a + b + c left-assoc yfx", "a + b + c.", "+(+(a,b),c)");
      expectCanon ("a -> b -> c right-assoc xfy", "a -> b -> c.", "->(a,->(b,c))");
      expectCanon ("\\+ \\+ a right-assoc fy", "\\+ \\+ a.", "\\+(\\+(a))");
      expectFails (":- :- a non-assoc fx", ":- :- a.");
      expectFails ("a :- b :- c non-assoc xfx", "a :- b :- c.");
      expectCanon ("clause with cut", "a :- b, !, c.", ":-(a,','(b,','(!,c)))");
      (* Custom operator torture tests *)
      Expect.eq (fn s => s) ("op(100,fy,f): f f a", "f(f(a))", fn () => canonWith stFyF "f f a.");
      Expect.eq (fn s => s) ("op(100,fy,f): f (a)", "f(a)", fn () => canonWith stFyF "f (a).");
      Expect.raises ("op(100,fx,g): g g a fails", isSyntaxErr, fn () => parseWith stFxG "g g a.");
      Expect.raises ("fx 100 p + xf 100 q: p a q fails", isSyntaxErr, fn () => parseWith stFxPXfQ "p a q.");
      Expect.eq (fn s => s) ("fx 100 p + xf 100 q: p(a) q", "q(p(a))", fn () => canonWith stFxPXfQ "p(a) q.");
      Expect.raises ("fx 100 p + xf 100 q: p (a) q fails", isSyntaxErr, fn () => parseWith stFxPXfQ "p (a) q.");
      Expect.eq (fn s => s) ("fy 100 p + xf 100 q: p a q", "p(q(a))", fn () => canonWith stFyPXfQ "p a q.");
      Expect.eq (fn s => s) ("fx 100 p + yf 100 q: p a q", "q(p(a))", fn () => canonWith stFxPYfQ "p a q.");
      Expect.eq (fn s => s) ("fy 100 r + yf 200 s: r a s", "s(r(a))", fn () => canonWith stFyRYfS "r a s.");
      Expect.eq (fn s => s) ("fy 200 r2 + yf 100 s2: r2 a s2", "r2(s2(a))", fn () => canonWith stFyR2YfS2 "r2 a s2.");
      Expect.raises ("fx 500 f: f * 1 fails", isSyntaxErr, fn () => parseWith stFx500F "f * 1.");
      Expect.eq (fn s => s) ("fx 500 f: f + 1", "f(+(1))", fn () => canonWith stFx500F "f + 1.");
      Expect.raises ("fx 500 f: f = 1 fails", isSyntaxErr, fn () => parseWith stFx500F "f = 1.");
      Expect.eq (fn s => s) ("fx 500 f: (f) = 1", "=(f,1)", fn () => canonWith stFx500F "(f) = 1.");
      Expect.eq (fn s => s) ("fx 200 p: p -1", "p(-1)", fn () => canonWith stFx200P "p -1.");
      Expect.eq (fn s => s) ("fx 200 p: p -(1)", "p(-(1))", fn () => canonWith stFx200P "p -(1).");
      Expect.raises ("fx 200 p: p - (1) fails", isSyntaxErr, fn () => parseWith stFx200P "p - (1).");
      Expect.eq (fn s => s) ("maximal munch 1.0e.", "e(1.0)", fn () => canonWith stPostE "1.0e.");
      Expect.eq (fn s => s) ("maximal munch 0x.", "x(0)", fn () => canonWith stPostE "0x.");
      Expect.eq (fn s => s) ("maximal munch 0b 1.", "b(0,1)", fn () => canonWith stPostE "0b 1.");
      expectFailsKind ("missing full stop", "missing_full_stop", "a + b");
      expectFails ("trailing tokens after full stop", "a. b.")
    end

  fun testLiveDirectives () =
    let
      val src = String.concatWith "\n"
        [":- op(500, xfx, loves).",
         "alice loves bob.",
         ":- op(700, xfx, [eq1, eq2]).",
         "a eq1 b.",
         ":- op(500, xfx, likes), op(400, yfx, with).",
         "alice likes tea with honey.",
         ":- set_prolog_flag(double_quotes, chars).",
         "greeting(\"hi\").",
         ":- set_prolog_flag(character_escapes, false).",
         "raw('\\n').",
         ":- set_prolog_flag(character_escapes, true).",
         ":- char_conversion(x, y).",
         ":- set_prolog_flag(char_conversion, on).",
         "cc(x, 'x').",
         ":- set_prolog_flag(char_conversion, off).",
         "cc2(x)."]
      val (items, finalSt) = P.parseFile (P.strictIsoState, "live.pl", src)
      fun clauseCanon idx =
        case List.nth (items, idx) of
          A.Clause (t, _) => Pr.showCanonical t
        | A.Directive (g, _) => "DIR:" ^ Pr.showCanonical g
    in
      Expect.eq Int.toString ("item count", 16, fn () => List.length items);
      Expect.eq (fn s => s) ("directive 0", "DIR:op(500,xfx,loves)", fn () => clauseCanon 0);
      Expect.eq (fn s => s) ("loves infix", "loves(alice,bob)", fn () => clauseCanon 1);
      Expect.eq (fn s => s) ("eq1 infix from list", "eq1(a,b)", fn () => clauseCanon 3);
      Expect.eq (fn s => s) ("conjunctive op directive", "likes(alice,with(tea,honey))", fn () => clauseCanon 5);
      Expect.eq (fn s => s) ("double_quotes=chars", "greeting('.'(h,'.'(i,[])))", fn () => clauseCanon 7);
      Expect.eq (fn s => s) ("character_escapes=false", "raw('\\\\n')", fn () => clauseCanon 9);
      Expect.eq (fn s => s) ("char_conversion on", "cc(y,x)", fn () => clauseCanon 13);
      Expect.eq (fn s => s) ("char_conversion off", "cc2(x)", fn () => clauseCanon 15);
      Expect.that ("final state keeps loves op", O.lookupInfix (#ops finalSt, "loves") = SOME (500, O.XFX));
      Expect.raises ("double_quotes=string rejected under strictIsoState",
                     isSyntaxKind "extension_disabled",
                     fn () => P.parseFile (P.strictIsoState, "bad.pl",
                                           ":- set_prolog_flag(double_quotes, string).\ns(\"hi\")."));
      Expect.raises ("invalid op directive priority rejected",
                     isSyntaxKind "domain_error",
                     fn () => P.parseFile (P.strictIsoState, "bad.pl", ":- op(1500, fx, foo)."))
    end

  fun testSwi7Extensions () =
    let
      val (swiItems, _) =
        P.parseFile (P.swiState, "swi.pl",
                     ":- table fib/2.\n:- set_prolog_flag(double_quotes, string).\ns(\"ok\").\n")
    in
      (* Rejected in strict ISO *)
      expectFails ("1r3 rejected in strict ISO", "1r3.");
      expectFails ("dict rejected in strict ISO", "point{x:1, y:2}.");
      expectFails ("D.x rejected in strict ISO", "D.x.");
      (* Accepted in SWI mode *)
      expectSwiCanon ("rational 1r3", "1r3.", "1r3");
      expectSwiCanon ("rational 2r4 reduces to 1r2", "2r4.", "1r2");
      expectSwiCanon ("rational 6r3 normalizes to Int 2", "6r3.", "2");
      expectSwiCanon ("negative rational -1r3", "-1r3.", "-1r3");
      expectSwiFailsKind ("1r0 zero denominator rejected", "invalid_number", "1r0.");
      Expect.that ("SWI atomic string",
                   A.equal (parseSwi "\"hello \206\187\".", A.String ("hello \206\187", ns)));
      Expect.that ("SWI empty string",
                   A.equal (parseSwi "\"\".", A.String ("", ns)));
      expectSwiCanon ("dict point{x:1, y:2}", "point{x:1, y:2}.", "point{x:1,y:2}");
      expectSwiCanon ("empty dict point{}", "point{}.", "point{}");
      expectSwiCanon ("var-tagged dict X{a:1, -2:b}", "X{a:1, -2:b}.", "X{a:1,-2:b}");
      expectSwiFails ("space before { is not dict", "point {x:1}.");
      expectSwiFailsKind ("duplicate dict key rejected", "duplicate_key", "p{a:1, a:2}.");
      expectSwiCanon ("functional dot D.x", "D.x.", "'.'(D,x)");
      expectSwiCanon ("chained dot D.a.b", "D.a.b.", "'.'('.'(D,a),b)");
      expectSwiCanon ("dot method D.put(x, 2)", "D.put(x, 2).", "'.'(D,put(x,2))");
      expectSwiCanon ("CLPFD expression", "X #= Y + 1.", "#=(X,+(Y,1))");
      expectSwiCanon ("CLPFD domain", "X in 1..10.", "in(X,..(1,10))");
      expectSwiCanon ("CHR rule", "a, b <=> c | d.", "<=>(','(a,b),'|'(c,d))");
      expectSwiCanon ("Unicode identifiers in SWI mode", "\206\177(\206\148).", "'\206\177'(\206\148)");
      Expect.eq Int.toString ("SWI file items", 3, fn () => List.length swiItems);
      Expect.that ("SWI :- table fib/2 parsed",
                   case List.nth (swiItems, 0) of
                     A.Directive (A.Compound ("table", [A.Compound ("/", [A.Atom ("fib", _), A.Int _], _)], _), _) => true
                   | _ => false)
    end

  fun testPrinterAndManualRoundTrips () =
    let
      val nvOpts = {
        quoted = true,
        ignoreOps = false,
        numbervars = true,
        maxDepth = NONE,
        opTable = O.iso
      }
      val depthOpts = {
        quoted = true,
        ignoreOps = false,
        numbervars = false,
        maxDepth = SOME 2,
        opTable = O.iso
      }
      val nvTerm =
        A.Compound ("p",
          [A.Compound ("$VAR", [A.Int (IntInf.fromInt 0, ns)], ns),
           A.Compound ("$VAR", [A.Int (IntInf.fromInt 25, ns)], ns),
           A.Compound ("$VAR", [A.Int (IntInf.fromInt 26, ns)], ns),
           A.Compound ("$VAR", [A.Int (IntInf.fromInt 27, ns)], ns)], ns)
      val deepTerm =
        A.Compound ("f", [A.Compound ("g", [A.Compound ("h", [A.Atom ("x", ns)], ns)], ns)], ns)

      fun checkRoundTrip (label, st, t) =
        let
          val opts = {quoted = true, ignoreOps = false, numbervars = false, maxDepth = NONE, opTable = #ops st}
          val canonItem = Pr.showItem {quoted = true, ignoreOps = true, numbervars = false, maxDepth = NONE, opTable = #ops st}
                                      (A.Clause (t, ns))
          val prettyItem = Pr.showItem opts (A.Clause (t, ns))
          val tCanon = parseWith st canonItem
          val tPretty = parseWith st prettyItem
        in
          Expect.that (label ^ " canonical (" ^ canonItem ^ ")", A.equal (t, tCanon));
          Expect.that (label ^ " pretty (" ^ prettyItem ^ ")", A.equal (t, tPretty))
        end

      val trickyTerms = [
        ("prefix minus of positive int", A.Compound ("-", [A.Int (IntInf.fromInt 1, ns)], ns)),
        ("prefix minus of negative int", A.Compound ("-", [A.Int (IntInf.fromInt (~1), ns)], ns)),
        ("prefix minus of power starting with digit",
         A.Compound ("-", [A.Compound ("^", [A.Int (IntInf.fromInt 1, ns), A.Int (IntInf.fromInt 2, ns)], ns)], ns)),
        ("negative int base of power",
         A.Compound ("^", [A.Int (IntInf.fromInt (~1), ns), A.Int (IntInf.fromInt 2, ns)], ns)),
        ("prefix minus compound base of power",
         A.Compound ("^", [A.Compound ("-", [A.Int (IntInf.fromInt 1, ns)], ns), A.Int (IntInf.fromInt 2, ns)], ns)),
        ("prefix minus var base of power",
         A.Compound ("^", [A.Compound ("-", [A.Var ("X", ns)], ns), A.Int (IntInf.fromInt 2, ns)], ns)),
        ("standalone operator + inside +",
         A.Compound ("+", [A.Atom ("a", ns), A.Atom ("+", ns)], ns)),
        ("directive-like unary :- of comma",
         A.Compound (":-", [A.Compound (",", [A.Atom ("a", ns), A.Atom ("b", ns)], ns)], ns)),
        ("standalone graphic atom +", A.Atom ("+", ns)),
        ("standalone graphic atom :-", A.Atom (":-", ns)),
        ("atom starting with /*", A.Atom ("/*abc", ns)),
        ("empty atom", A.Atom ("", ns)),
        ("comma atom", A.Atom (",", ns)),
        ("bar atom", A.Atom ("|", ns)),
        ("dot atom", A.Atom (".", ns)),
        ("compound []/1", A.Compound ("[]", [A.Int (IntInf.fromInt 1, ns)], ns)),
        ("compound {}/2", A.Compound ("{}", [A.Atom ("a", ns), A.Atom ("b", ns)], ns)),
        ("negative zero float", A.Float (~0.0, ns)),
        ("subnormal float", A.Float (1.0e~308, ns)),
        ("Unicode atom with controls", A.Atom ("\206\187\n\t\000\240\159\152\128'\\", ns))
      ]

      val stFyYfx = withOps [(200, O.FY, "pre"), (200, O.YFX, "inf"), (200, O.YF, "post"), (200, O.XFY, "rinf")]
      val fyYfxTerm = A.Compound ("inf", [A.Compound ("pre", [A.Atom ("a", ns)], ns), A.Atom ("b", ns)], ns)
      val fyYfTerm = A.Compound ("post", [A.Compound ("pre", [A.Atom ("a", ns)], ns)], ns)
      val xfyYfxTerm = A.Compound ("inf", [A.Compound ("rinf", [A.Atom ("a", ns), A.Atom ("b", ns)], ns), A.Atom ("c", ns)], ns)
      val xfyYfTerm = A.Compound ("post", [A.Compound ("rinf", [A.Atom ("a", ns), A.Atom ("b", ns)], ns)], ns)
      val swiTricky = [
        ("dict with negative int value", A.Dict (A.Atom ("pt", ns), [("a", A.Int (IntInf.fromInt (~1), ns))], ns)),
        ("dict with graphic-tagged dict value", A.Dict (A.Atom ("pt", ns), [("a", A.Dict (A.Atom ("+", ns), [], ns))], ns)),
        ("dict with graphic key", A.Dict (A.Atom ("pt", ns), [("+", A.Int (IntInf.fromInt 1, ns))], ns))
      ]
      val preToks = L.tokenizeString (L.strictIsoConfig, "<toks>", "p(X) :- q(X, [1, 2 | T]).")
      val fromTokTerm = P.parseTermFromTokens (P.strictIsoState, preToks)
      val fileSrc = ":- op(500, xfx, loves).\nalice loves bob.\np(X) :- q(X), !.\n"
      val (fileItems, _) = P.parseFile (P.strictIsoState, "rt.pl", fileSrc)
      val filePrinted =
        let
          fun go ([], _, acc) = String.concatWith "\n" (List.rev acc)
            | go (it :: rest, ops, acc) =
                let
                  val opts = {quoted = true, ignoreOps = false, numbervars = false, maxDepth = NONE, opTable = ops}
                  val line = Pr.showItem opts it
                  val ops' =
                    case it of
                      A.Directive (A.Compound ("op", [A.Int (z, _), A.Atom (fx, _), A.Atom (nm, _)], _), _) =>
                        (case O.fixityFromString fx of SOME f => O.define (ops, IntInf.toInt z, f, nm) | NONE => ops)
                    | _ => ops
                in
                  go (rest, ops', line :: acc)
                end
        in
          go (fileItems, O.iso, [])
        end
      val (fileItems2, _) = P.parseFile (P.strictIsoState, "rt2.pl", filePrinted)
      fun allItemsEq ([], []) = true
        | allItemsEq (x :: xs, y :: ys) = A.itemEqual (x, y) andalso allItemsEq (xs, ys)
        | allItemsEq _ = false
    in
      Expect.eq (fn s => s) ("numbervars A, Z, A1, B1", "p(A, Z, A1, B1)", fn () => Pr.showTerm nvOpts nvTerm);
      Expect.eq (fn s => s) ("maxDepth=2 truncates", "f(g(...))", fn () => Pr.showTerm depthOpts deepTerm);
      Expect.eq (fn s => s) ("showAst format", "Compound('f', [Int(1), Var(X), Anon])",
                 fn () => Pr.showAst (A.Compound ("f", [A.Int (IntInf.fromInt 1, ns), A.Var ("X", ns), A.Anon ns], ns)));
      Expect.eq (fn s => s) ("showItem graphic spacing", "+ .",
                 fn () => Pr.showItem Pr.quotedOptions (A.Clause (A.Atom ("+", ns), ns)));
      Expect.eq (fn s => s) ("parseTermFromTokens", ":-(p(X),q(X,'.'(1,'.'(2,T))))",
                 fn () => Pr.showCanonical fromTokTerm);
      Expect.that ("parseFile round-trip", allItemsEq (fileItems, fileItems2));
      List.app (fn (lbl, t) => checkRoundTrip (lbl, P.strictIsoState, t)) trickyTerms;
      List.app (fn (lbl, t) => checkRoundTrip (lbl, P.swiState, t)) swiTricky;
      checkRoundTrip ("same-priority fy inside yfx", stFyYfx, fyYfxTerm);
      checkRoundTrip ("same-priority fy inside yf", stFyYfx, fyYfTerm);
      checkRoundTrip ("same-priority xfy inside yfx", stFyYfx, xfyYfxTerm);
      checkRoundTrip ("same-priority xfy inside yf", stFyYfx, xfyYfTerm)
    end

  (* ---- QuickCheck parse-print-parse round-trip generators ---- *)

  val atomPool = Vector.fromList [
    "a", "b", "foo", "x_1", "", ".", ",", "|", "!", ";", "[]", "{}",
    "+", "-", "*", "/", ":-", "-->", "->", "\\+", "=", "\\=", "^", "**", ":",
    "/*", "/*/", "a b", "Cap", "0digit", "it's", "line\nbreak", "tab\there",
    "null\000byte", "backslash\\", "\206\187", "caf\195\169", "\240\159\152\128"
  ]

  val varPool = Vector.fromList ["X", "Y", "Z", "Foo_1", "_bar", "_1"]

  val opUnaryPool = Vector.fromList ["-", "+", "\\", "\\+", ":-", "?-", "{}", "f", "[]"]
  val opBinaryPool = Vector.fromList [".", ",", ";", "|", "->", ":-", "-->", "=", ":", "+", "-", "*", "/", "^", "**", "g"]

  val genAtom : string Gen.gen = Gen.elements atomPool
  val genVar : string Gen.gen = Gen.elements varPool

  val genFloat : real Gen.gen =
    Gen.oneOf [
      Gen.return 0.0,
      Gen.return (~0.0),
      Gen.return 1.0,
      Gen.return (~1.5),
      Gen.return 3.141592653589793,
      Gen.return 1.0e~10,
      Gen.return 1.0e20,
      Gen.return (~2.5e~5),
      Gen.map (fn n => Real.fromInt n / 7.0) (Gen.intRange (~1000, 1000))
    ]

  fun genIsoTerm () : A.term Gen.gen =
    Gen.fix (fn self =>
      Gen.sized (fn sz =>
        if sz <= 0 then
          Gen.oneOf [
            Gen.map (fn s => A.Atom (s, ns)) genAtom,
            Gen.map (fn s => A.Var (s, ns)) genVar,
            Gen.return (A.Anon ns),
            Gen.map (fn z => A.Int (z, ns)) Gen.intInf,
            Gen.map (fn r => A.Float (r, ns)) genFloat
          ]
        else
          let val child = Gen.resize (sz div 2) self in
            Gen.frequency [
              (3, Gen.map (fn s => A.Atom (s, ns)) genAtom),
              (2, Gen.map (fn s => A.Var (s, ns)) genVar),
              (1, Gen.return (A.Anon ns)),
              (3, Gen.map (fn z => A.Int (z, ns)) Gen.intInf),
              (2, Gen.map (fn r => A.Float (r, ns)) genFloat),
              (4, Gen.map2 (fn (f, a) => A.Compound (f, [a], ns))
                           (Gen.elements opUnaryPool, child)),
              (5, Gen.map2 (fn (f, (a, b)) => A.Compound (f, [a, b], ns))
                           (Gen.elements opBinaryPool, Gen.pair (child, child))),
              (2, Gen.map2 (fn (f, (a, b, c)) => A.Compound (f, [a, b, c], ns))
                           (genAtom, Gen.triple (child, child, child))),
              (2, Gen.map (fn xs => A.mkList (xs, ns))
                          (Gen.resize (Int.min (4, sz)) (Gen.list child)))
            ]
          end))

  fun genSwiTerm () : A.term Gen.gen =
    Gen.fix (fn self =>
      Gen.sized (fn sz =>
        if sz <= 0 then
          Gen.oneOf [
            Gen.map (fn s => A.Atom (s, ns)) genAtom,
            Gen.map (fn s => A.Var (s, ns)) genVar,
            Gen.return (A.Anon ns),
            Gen.map (fn z => A.Int (z, ns)) Gen.intInf,
            Gen.map (fn r => A.Float (r, ns)) genFloat,
            Gen.map (fn s => A.String (s, ns)) genAtom,
            Gen.map2 (fn (p, q) =>
                        let
                          val pInf = IntInf.fromInt p
                          val qInf = IntInf.fromInt q
                          fun gcd (a, b) = if b = IntInf.fromInt 0 then a else gcd (b, IntInf.rem (a, b))
                          val g = gcd (IntInf.abs pInf, qInf)
                          val p' = IntInf.div (pInf, g)
                          val q' = IntInf.div (qInf, g)
                        in
                          if q' = IntInf.fromInt 1 then A.Int (p', ns)
                          else A.Rat ((p', q'), ns)
                        end)
                     (Gen.intRange (~200, 200), Gen.intRange (2, 100))
          ]
        else
          let
            val child = Gen.resize (sz div 2) self
            val dictTag = Gen.oneOf [
              Gen.map (fn s => A.Atom (s, ns)) (Gen.elements (Vector.fromList ["pt", "tag", "+", "."])),
              Gen.map (fn s => A.Var (s, ns)) genVar,
              Gen.return (A.Anon ns)
            ]
            val dictKeys = ["a", "+", "k_1", "1", "-2", ":-", "key space"]
            fun genPairs () =
              Gen.bind (Gen.intRange (0, 4)) (fn k =>
                let
                  val ks = List.take (dictKeys, k)
                  fun build [] = Gen.return []
                    | build (key :: rest) =
                        Gen.map2 (fn (v, tl) => (key, v) :: tl) (child, build rest)
                in
                  build ks
                end)
          in
            Gen.frequency [
              (3, Gen.resize 0 self),
              (3, Gen.map2 (fn (f, a) => A.Compound (f, [a], ns))
                           (Gen.elements opUnaryPool, child)),
              (4, Gen.map2 (fn (f, (a, b)) => A.Compound (f, [a, b], ns))
                           (Gen.elements opBinaryPool, Gen.pair (child, child))),
              (3, Gen.map2 (fn (tag, kvs) => A.Dict (tag, kvs, ns))
                           (dictTag, genPairs ()))
            ]
          end))

  fun propIsoCanonicalRoundTrip () =
    Prop.forAllGen (genIsoTerm (), Pr.showAst) (fn t =>
      let
        val printed = Pr.showItem Pr.canonicalOptions (A.Clause (t, ns))
        val reparsed = parseIso printed
      in
        Prop.holds (A.equal (t, reparsed))
      end)

  fun propIsoPrettyRoundTrip () =
    Prop.forAllGen (genIsoTerm (), Pr.showAst) (fn t =>
      let
        val printed = Pr.showItem Pr.quotedOptions (A.Clause (t, ns))
        val reparsed = parseIso printed
      in
        Prop.holds (A.equal (t, reparsed))
      end)

  fun propSwiRoundTrip () =
    let
      val swiCanonOpts = {quoted = true, ignoreOps = true, numbervars = false, maxDepth = NONE, opTable = #ops P.swiState}
      val swiPrettyOpts = {quoted = true, ignoreOps = false, numbervars = false, maxDepth = NONE, opTable = #ops P.swiState}
    in
      Prop.forAllGen (genSwiTerm (), Pr.showAst) (fn t =>
        let
          val cStr = Pr.showItem swiCanonOpts (A.Clause (t, ns))
          val pStr = Pr.showItem swiPrettyOpts (A.Clause (t, ns))
          val tC = parseSwi cStr
          val tP = parseSwi pStr
        in
          Prop.holds (A.equal (t, tC) andalso A.equal (t, tP))
        end)
    end

  fun propCustomOpsRoundTrip () =
    let
      val stCustom = withOps [
        (100, O.FX, "fx1"),
        (100, O.FY, "fy1"),
        (100, O.XF, "xf1"),
        (100, O.YF, "yf1"),
        (100, O.YFX, "yfx1"),
        (200, O.FY, "fy2"),
        (200, O.YFX, "yfx2"),
        (200, O.XFY, "xfy2"),
        (200, O.XFX, "xfx2")
      ]
      val opts = {quoted = true, ignoreOps = false, numbervars = false, maxDepth = NONE, opTable = #ops stCustom}
      val customUnary = Vector.fromList ["fx1", "fy1", "xf1", "yf1", "fy2", "-"]
      val customBinary = Vector.fromList ["yfx1", "yfx2", "xfy2", "xfx2", "+", "^", ","]
      val genCustom =
        Gen.fix (fn self =>
          Gen.sized (fn sz =>
            if sz <= 0 then
              Gen.oneOf [
                Gen.map (fn s => A.Atom (s, ns)) (Gen.elements (Vector.fromList ["a", "b", "fx1", "yfx1", "-"])),
                Gen.map (fn n => A.Int (IntInf.fromInt n, ns)) (Gen.intRange (~10, 10))
              ]
            else
              let val child = Gen.resize (sz div 2) self in
                Gen.frequency [
                  (2, Gen.resize 0 self),
                  (3, Gen.map2 (fn (f, a) => A.Compound (f, [a], ns)) (Gen.elements customUnary, child)),
                  (4, Gen.map2 (fn (f, (a, b)) => A.Compound (f, [a, b], ns))
                               (Gen.elements customBinary, Gen.pair (child, child)))
                ]
              end))
    in
      Prop.forAllGen (genCustom, Pr.showAst) (fn t =>
        let
          val printed = Pr.showItem opts (A.Clause (t, ns))
          val reparsed = parseWith stCustom printed
        in
          Prop.holds (A.equal (t, reparsed))
        end)
    end

  val tests =
    Test.describe "prolog/syntax"
      [Test.it "source" testSource,
       Test.it "op-table" testOpTable,
       Test.it "lexer-iso" testLexerIso,
       Test.it "parser-iso-torture" testParserIsoTorture,
       Test.it "live-directives" testLiveDirectives,
       Test.it "swi7-extensions" testSwi7Extensions,
       Test.it "printer-and-roundtrip" testPrinterAndManualRoundTrips,
       Test.property "roundtrip-iso-canonical" propIsoCanonicalRoundTrip,
       Test.property "roundtrip-iso-pretty" propIsoPrettyRoundTrip,
       Test.property "roundtrip-swi7" propSwiRoundTrip,
       Test.property "roundtrip-custom-ops" propCustomOpsRoundTrip]
end

structure PlSyntaxMain = Main (struct val name = "prolog/syntax" val tests = PlSyntaxTest.tests end)
val () = PlSyntaxMain.main ()

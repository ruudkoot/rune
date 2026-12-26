(* libraries: test/unit test/property collections unicode rational math/float *)
(* Unit and QuickCheck property tests for Milestone M4:
   ScmSource, ScmDialect, ScmDatum, ScmLexer, ScmReader, and ScmPrint
   (docs/plans/language/scheme.md). *)
structure ScmSyntaxTest =
struct
  structure S = ScmSource
  structure D = ScmDialect
  structure Da = ScmDatum
  structure L = ScmLexer
  structure R = ScmReader
  structure P = ScmPrint

  val check = Expect.that
  fun z n = IntInf.fromInt n
  val z0 = z 0
  val z1 = z 1

  fun cfg std = D.configFor std
  val r7 = cfg D.R7rsSmall
  val r6 = cfg D.R6rs
  val r5 = cfg D.R5rs
  val r4 = cfg D.R4rs
  val ieee = cfg D.Ieee1178

  fun isLexErr (L.LexError _) = true
    | isLexErr _ = false

  fun isReadErr (R.ReadError _) = true
    | isReadErr _ = false

  fun readAll c src =
    List.map #1 (R.readDatum (c, "<test>", src))

  fun readOneD c src =
    case readAll c src of
      [d] => d
    | ds => Expect.fail ("expected 1 datum for '" ^ src ^ "', got " ^ Int.toString (List.length ds))

  fun expectReadErr (label, c, src) =
    Expect.raises (label, isReadErr, fn () => R.readDatum (c, "<test>", src))

  fun expectLexErr (label, c, src) =
    Expect.raises (label, isLexErr, fn () => L.tokenize (c, "<test>", src))

  fun expectWrite (label, c, src, want) =
    let
      val d = readOneD c src
      val got = P.formatDatum P.Write d
    in
      Expect.eq (fn s => s) (label, want, fn () => got)
    end

  fun expectDatumEq (label, got, want) =
    Expect.equal (Da.equal, P.formatDatum P.Write) (label, want, fn () => got)

  (* ---- 1. Source spans and dialects ---- *)

  fun testSourceAndDialect () =
    let
      val src = "caf\195\169\n(\206\187\r\n  x)"
      val ds = R.readSpanned (r7, "a.scm", src)
      val () = check ("two top-level spanned datums", List.length ds = 2)
      val d0 = List.nth (ds, 0)
      val d1 = List.nth (ds, 1)
      val sp0 = Da.spanOf d0
      val sp1 = Da.spanOf d1
      val () = check ("first datum line=1 col=1", #line (#start sp0) = 1 andalso #col (#start sp0) = 1)
      val () = check ("first datum stop col=5", #col (#stop sp0) = 5 andalso #offset (#stop sp0) = 5)
      val () = check ("second datum line=2 col=1", #line (#start sp1) = 2 andalso #col (#start sp1) = 1)
      val () = check ("second datum stop line=3 col=5", #line (#stop sp1) = 3 andalso #col (#stop sp1) = 5)
      val () = check ("formatSpan", S.formatSpan sp0 = "a.scm:1:1")
      val () = check ("formatSpan noSpan", S.formatSpan S.noSpan = "<unknown>")
      val () = check ("join noSpan", S.join (S.noSpan, sp0) = sp0 andalso S.join (sp0, S.noSpan) = sp0)

      val () =
        List.app
          (fn (s, name, fc) =>
            (check ("stdName " ^ name, D.stdName s = name);
             check ("parseStd " ^ name, D.parseStd name = SOME s);
             check ("caseFoldDefault " ^ name, D.isCaseFoldDefault s = fc)))
          [(D.Ieee1178, "ieee", true),
           (D.R4rs, "r4rs", true),
           (D.R5rs, "r5rs", true),
           (D.R6rs, "r6rs", false),
           (D.R7rsSmall, "r7rs-small", false)]
      val () = check ("parseStd invalid", D.parseStd "r8rs" = NONE)
      val () = check ("defaultConfig is r7rs-small explicit",
        #std D.defaultConfig = D.R7rsSmall andalso #phasing D.defaultConfig = D.Explicit)
      val cSrfi = {std = D.R7rsSmall, phasing = D.Explicit, exts = {srfi = [1, 13], r4rsMacros = false}}
      val () = check ("hasSrfi", D.hasSrfi (cSrfi, 1) andalso not (D.hasSrfi (cSrfi, 9)))
    in
      ()
    end

  (* ---- 2. IEEE 1178 / R4RS / R5RS lexical rules ---- *)

  fun testLegacyDialects () =
    let
      val () =
        List.app
          (fn (name, c) =>
            (expectWrite (name ^ " case-insensitive", c, "(Foo BAR Lambda)", "(foo bar lambda)");
             expectWrite (name ^ " line comment", c, "(a ; comment\n b)", "(a b)");
             expectWrite (name ^ " char space/newline ci", c, "(#\\Space #\\NEWLINE #\\A)", "(#\\space #\\newline #\\A)");
             expectWrite (name ^ " string escapes", c, "\"a\\\"b\\\\c\"", "\"a\\\"b\\\\c\"");
             expectWrite (name ^ " peculiar idents", c, "(+ - ...)", "(+ - ...)");
             expectWrite (name ^ " hash digits inexact", c, "1#", "10.0");
             expectWrite (name ^ " hash digits exact", c, "#e1#", "10");
             expectWrite (name ^ " hash rat inexact", c, "1#/2#", "0.5");
             expectReadErr (name ^ " rejects #|...|#", c, "#| comment |# 1");
             expectReadErr (name ^ " rejects #;", c, "#; 1 2");
             expectReadErr (name ^ " rejects [...]", c, "[1 2]");
             expectReadErr (name ^ " rejects |...|", c, "|foo|");
             expectReadErr (name ^ " rejects #u8", c, "#u8(1)");
             expectReadErr (name ^ " rejects #vu8", c, "#vu8(1)");
             expectReadErr (name ^ " rejects #true", c, "#true");
             expectReadErr (name ^ " rejects #false", c, "#false");
             expectReadErr (name ^ " rejects #!fold-case", c, "#!fold-case foo");
             expectReadErr (name ^ " rejects #!r6rs", c, "#!r6rs foo");
             expectReadErr (name ^ " rejects #0=", c, "#0=(1 . #0#)");
             expectReadErr (name ^ " rejects +inf.0", c, "+inf.0");
             expectReadErr (name ^ " rejects ->", c, "->");
             expectReadErr (name ^ " rejects \\n in string", c, "\"a\\nb\"");
             expectReadErr (name ^ " rejects #\\x41", c, "#\\x41");
             expectReadErr (name ^ " rejects #\\tab", c, "#\\tab")))
          [("ieee", ieee), ("r4rs", r4), ("r5rs", r5)]
    in
      ()
    end

  (* ---- 3. R6RS lexical rules ---- *)

  fun testR6rsDialect () =
    let
      val () = expectWrite ("r6rs case-sensitive", r6, "(Foo BAR)", "(Foo BAR)")
      val () = expectWrite ("r6rs fold-case/no-fold-case", r6,
        "(#!fold-case Foo BAR #!no-fold-case Baz)", "(foo bar Baz)")
      val () = expectWrite ("r6rs #!r6rs resets fold-case", r6,
        "(#!fold-case Foo #!r6rs BAR)", "(foo BAR)")
      val () = expectWrite ("r6rs nested block comments", r6,
        "#| outer #| inner |# outer |# 42", "42")
      val () = expectWrite ("r6rs #||# empty block comment", r6, "#||# 7", "7")
      val () = expectWrite ("r6rs #; datum comment", r6, "(1 #;(2 3) 4)", "(1 4)")
      val () = expectWrite ("r6rs stacked #;", r6, "#; #; 1 2 3", "3")
      val () = expectWrite ("r6rs brackets", r6, "[1 (2 [3])]", "(1 (2 (3)))")
      val () = expectReadErr ("r6rs mismatched ( ]", r6, "(1 2]")
      val () = expectReadErr ("r6rs mismatched [ )", r6, "[1 2)")
      val () = expectReadErr ("r6rs mismatched #( ]", r6, "#(1 2]")
      val () = expectReadErr ("r6rs mismatched #vu8 ]", r6, "#vu8(1 2]")
      val () =
        Expect.eq (fn s => s)
          ("r6rs #vu8 print",
           "#vu8(0 1 255)",
           fn () => P.formatDatumFor D.R6rs P.Write (readOneD r6 "#vu8(0 1 255)"))
      val () = expectReadErr ("r6rs rejects #u8(", r6, "#u8(1)")
      val () = expectReadErr ("r6rs #vu8 out of range", r6, "#vu8(256)")
      val () = expectReadErr ("r6rs #vu8 negative", r6, "#vu8(-1)")
      val () = expectWrite ("r6rs syntax abbreviations", r6,
        "(#'a #`b #,c #,@d)",
        "((syntax a) (quasisyntax b) (unsyntax c) (unsyntax-splicing d))")
      val () = expectWrite ("r6rs peculiar ->", r6, "(-> ->string ... + -)", "(-> ->string ... + -)")
      val () = expectReadErr ("r6rs rejects -->", r6, "-->")
      val () = expectReadErr ("r6rs rejects +foo", r6, "+foo")
      val () = expectReadErr ("r6rs rejects |foo|", r6, "|foo|")
      val () = expectReadErr ("r6rs rejects #true", r6, "#true")
      val () = expectReadErr ("r6rs rejects #0=", r6, "#0=(1)")
      val () = expectReadErr ("r6rs rejects hash digits", r6, "1#")
      val () = expectDatumEq ("r6rs inline hex ident",
        readOneD r6 "foo\\x3bb;bar",
        Da.DSym "foo\206\187bar")
      val () = expectDatumEq ("r6rs inline hex initial digit",
        readOneD r6 "\\x31;foo",
        Da.DSym "1foo")
      val () = expectDatumEq ("r6rs unicode lambda ident",
        readOneD r6 "\206\187",
        Da.DSym "\206\187")
      val () = expectDatumEq ("r6rs string escapes & line cont",
        readOneD r6 "\"\\a\\b\\t\\n\\v\\f\\r\\\"\\\\\\x41;\\\n  z\"",
        Da.DStr "\007\008\009\010\011\012\013\"\\Az")
      val () = expectReadErr ("r6rs rejects \\| in string", r6, "\"\\|\"")
      val () = expectReadErr ("r6rs rejects surrogate hex", r6, "\"\\xD800;\"")
      val () = expectReadErr ("r6rs rejects >10FFFF hex", r6, "\"\\x110000;\"")
      val () = expectReadErr ("r6rs rejects #\\Space", r6, "#\\Space")
      val () = expectDatumEq ("r6rs #\\nul #\\esc #\\x3bb",
        readOneD r6 "(#\\nul #\\esc #\\linefeed #\\vtab #\\page #\\x3bb)",
        Da.DPair (Da.DChar 0,
          Da.DPair (Da.DChar 27,
            Da.DPair (Da.DChar 10,
              Da.DPair (Da.DChar 11,
                Da.DPair (Da.DChar 12,
                  Da.DPair (Da.DChar 0x3BB, Da.DNull)))))))
      val () = expectDatumEq ("r6rs mantissa width",
        readOneD r6 "1.5|53",
        Da.DNum (Da.LitReal (Da.LitInexact 1.5)))
    in
      ()
    end

  (* ---- 4. R7RS-small lexical rules & datum labels ---- *)

  fun testR7rsDialect () =
    let
      val () = expectWrite ("r7rs case-sensitive", r7, "(Foo bar)", "(Foo bar)")
      val () = expectWrite ("r7rs fold-case skips |...|", r7,
        "(#!fold-case Foo \"BAR\" |BAZ| #\\A #\\SPACE #!no-fold-case Qux)",
        "(foo \"BAR\" BAZ #\\A #\\space Qux)")
      val () = expectWrite ("r7rs fold-case German sharp s", r7,
        "#!fold-case Fu\195\159", "fuss")
      val () = expectWrite ("r7rs booleans", r7,
        "(#t #T #f #F #true #TRUE #false #FALSE)",
        "(#t #t #f #f #t #t #f #f)")
      val () = expectWrite ("r7rs #u8", r7, "#u8(0 127 255)", "#u8(0 127 255)")
      val () = expectReadErr ("r7rs rejects #vu8", r7, "#vu8(1)")
      val () = expectReadErr ("r7rs rejects [...]", r7, "[1 2]")
      val () = expectReadErr ("r7rs rejects #!r6rs", r7, "#!r6rs 1")
      val () = expectReadErr ("r7rs rejects #'", r7, "#'a")
      val () = expectReadErr ("r7rs rejects #\\nul", r7, "#\\nul")
      val () = expectReadErr ("r7rs rejects #\\esc", r7, "#\\esc")
      val () = expectReadErr ("r7rs rejects \\v in string", r7, "\"\\v\"")
      val () = expectReadErr ("r7rs rejects \\x in bare ident", r7, "a\\x41;b")
      val () = expectDatumEq ("r7rs #\\null #\\escape",
        readOneD r7 "(#\\null #\\escape #\\alarm #\\backspace #\\delete #\\return #\\tab)",
        Da.DPair (Da.DChar 0,
          Da.DPair (Da.DChar 27,
            Da.DPair (Da.DChar 7,
              Da.DPair (Da.DChar 8,
                Da.DPair (Da.DChar 127,
                  Da.DPair (Da.DChar 13,
                    Da.DPair (Da.DChar 9, Da.DNull))))))))
      val () = expectDatumEq ("r7rs |...| escapes",
        readOneD r7 "|a b\\|c\\\\\\x3bb;|",
        Da.DSym "a b|c\\\206\187")
      val () = expectWrite ("r7rs peculiar idents", r7,
        "(+ - ... .. .foo +.foo -.bar +inffoo)",
        "(+ - ... .. .foo +.foo -.bar +inffoo)")
      val () = expectReadErr ("r7rs bare dot error", r7, "(.)")
      val () = expectReadErr ("r7rs leading dot error", r7, "(. a)")
      val () = expectReadErr ("r7rs missing tail after dot", r7, "(a .)")
      val () = expectReadErr ("r7rs extra item after dot", r7, "(a . b c)")
      val () = expectReadErr ("r7rs unterminated string", r7, "\"abc")
      val () = expectReadErr ("r7rs unterminated |...|", r7, "|abc")
      val () = expectReadErr ("r7rs unterminated #|", r7, "#| outer #| inner |#")
      val () = expectReadErr ("r7rs trailing #;", r7, "#;")
      val () = expectReadErr ("r7rs #; before )", r7, "(1 #;)")

      (* Datum labels *)
      val () = expectWrite ("r7rs cyclic pair", r7, "#0=(1 . #0#)", "#0=(1 . #0#)")
      val () = expectWrite ("r7rs cyclic tail", r7, "(a . #5=(b . #5#))", "(a . #0=(b . #0#))")
      val () = expectWrite ("r7rs nested cyclic", r7, "#0=(a . #1=(b . #0#))", "#0=(a b . #0#)")
      val () = expectWrite ("r7rs cyclic vector", r7, "#0=#(1 #0#)", "#0=#(1 #0#)")
      val () =
        let val d = readOneD r7 "((#5=(a b) #5#))" in
          Expect.eq (fn s => s) ("Write unrolls shared DAG", "(((a b) (a b)))", fn () => P.formatDatum P.Write d);
          Expect.eq (fn s => s) ("WriteShared preserves shared DAG", "((#0=(a b) #0#))", fn () => P.formatDatum P.WriteShared d);
          Expect.eq (fn s => s) ("WriteSimple unrolls shared DAG", "(((a b) (a b)))", fn () => P.formatDatum P.WriteSimple d)
        end
      val () =
        let val d = readOneD r7 "(#0=(a b) . #0#)" in
          Expect.eq (fn s => s) ("Write unrolls shared tail", "((a b) a b)", fn () => P.formatDatum P.Write d);
          Expect.eq (fn s => s) ("WriteShared preserves shared tail", "(#0=(a b) . #0#)", fn () => P.formatDatum P.WriteShared d)
        end
      val () =
        let val d = readOneD r7 "#9=(1 2)" in
          Expect.eq (fn s => s) ("Write strips unused label", "(1 2)", fn () => P.formatDatum P.Write d);
          Expect.eq (fn s => s) ("WriteShared strips unused label", "(1 2)", fn () => P.formatDatum P.WriteShared d)
        end
      val () =
        let val d = readOneD r7 "#0=(1 . #0#)" in
          Expect.eq (fn s => s) ("WriteSimple terminates on cycle", "(1 . #<cycle>)", fn () => P.formatDatum P.WriteSimple d)
        end
      val () = expectReadErr ("r7rs forward label ref", r7, "(#0# #0=(1))")
      val () = expectReadErr ("r7rs undefined label ref", r7, "#9#")
      val () = expectReadErr ("r7rs duplicate label def", r7, "(#0=1 #0=2)")
      val () = expectReadErr ("r7rs self label ref", r7, "#0=#0#")
      val () = expectReadErr ("r7rs chained self label ref", r7, "#0=#1=#0#")
      val () = expectReadErr ("r7rs label scope across top-level datums", r7, "#0=(1) #0#")
      val () = expectReadErr ("r7rs label inside #; does not leak", r7, "#;#0=(1) #0#")
      val () = expectWrite ("r7rs #; inside #0= sees outer label", r7, "#0=(1 #;#0# 2)", "(1 2)")
      val () =
        expectLexErr ("invalid UTF-8 raises LexError", r7, "(\255)")
    in
      ()
    end

  (* ---- 5. Numeric tower & Clinger (1990) accuracy ---- *)

  fun testNumbers () =
    let
      fun num (src, want) = expectDatumEq ("num " ^ src, readOneD r7 src, Da.DNum want)
      val () = num ("0", Da.LitReal (Da.LitExact (Da.ExInt (z 0))))
      val () = num ("-42", Da.LitReal (Da.LitExact (Da.ExInt (z ~42))))
      val () = num ("#b1011", Da.LitReal (Da.LitExact (Da.ExInt (z 11))))
      val () = num ("#o755", Da.LitReal (Da.LitExact (Da.ExInt (z 493))))
      val deadbeef = valOf (StringCvt.scanString (IntInf.scan StringCvt.HEX) "deadbeef")
      val () = num ("#xDEADbeef", Da.LitReal (Da.LitExact (Da.ExInt deadbeef)))
      (* 50,000 digits: a reader that makes a product for each takes a minute *)
      val long = "1" ^ CharVector.tabulate (49998, fn _ => #"0") ^ "7"
      val longValue = IntInf.+ (IntInf.pow (IntInf.fromInt 10, 49999), IntInf.fromInt 7)
      fun reads (label, src, v) = check (label, Da.equal (readOneD r7 src, Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt v)))))
      val () = reads ("a long integer", "-" ^ long, IntInf.~ longValue)
      val () = reads ("a long integer in hexadecimal", "#x1" ^ CharVector.tabulate (40000, fn _ => #"0"), IntInf.pow (z 16, 40000))
      val () = num ("#e#x10", Da.LitReal (Da.LitExact (Da.ExInt (z 16))))
      val () = num ("#x#e-10/4", Da.LitReal (Da.LitExact (Da.ExInt (z ~4))))
      val () = num ("-6/4", Da.LitReal (Da.LitExact (Da.ExRat (z ~3, z 2))))
      val () = num ("4/2", Da.LitReal (Da.LitExact (Da.ExInt (z 2))))
      val () = num ("#e0.1", Da.LitReal (Da.LitExact (Da.ExRat (z 1, z 10))))
      val () = num ("#e1.25e-2", Da.LitReal (Da.LitExact (Da.ExRat (z 1, z 80))))
      val () = num ("#i1/2", Da.LitReal (Da.LitInexact 0.5))
      val () = num ("1s2", Da.LitReal (Da.LitInexact 100.0))
      val () = num ("1f2", Da.LitReal (Da.LitInexact 100.0))
      val () = num ("1d2", Da.LitReal (Da.LitInexact 100.0))
      val () = num ("1l2", Da.LitReal (Da.LitInexact 100.0))
      val () = num ("-0.0", Da.LitReal (Da.LitInexact (Real.~ 0.0)))
      val () = num ("+inf.0", Da.LitReal (Da.LitInexact Real.posInf))
      val () = num ("-inf.0", Da.LitReal (Da.LitInexact Real.negInf))
      val () =
        case readOneD r7 "+nan.0" of
          Da.DNum (Da.LitReal (Da.LitInexact x)) =>
            check ("+nan.0 isNan", Real.isNan x andalso not (Real.signBit x))
        | _ => Expect.fail "expected +nan.0"
      val () =
        case readOneD r7 "-nan.0" of
          Da.DNum (Da.LitReal (Da.LitInexact x)) =>
            check ("-nan.0 isNan with signBit", Real.isNan x andalso Real.signBit x)
        | _ => Expect.fail "expected -nan.0"

      (* Complex numbers *)
      val () = num ("1+2i", Da.LitComp (Da.LitExact (Da.ExInt (z 1)), Da.LitExact (Da.ExInt (z 2))))
      val () = num ("1-2i", Da.LitComp (Da.LitExact (Da.ExInt (z 1)), Da.LitExact (Da.ExInt (z ~2))))
      val () = num ("+i", Da.LitComp (Da.LitExact (Da.ExInt (z 0)), Da.LitExact (Da.ExInt (z 1))))
      val () = num ("-i", Da.LitComp (Da.LitExact (Da.ExInt (z 0)), Da.LitExact (Da.ExInt (z ~1))))
      val () = num ("1+i", Da.LitComp (Da.LitExact (Da.ExInt (z 1)), Da.LitExact (Da.ExInt (z 1))))
      val () = num ("1-i", Da.LitComp (Da.LitExact (Da.ExInt (z 1)), Da.LitExact (Da.ExInt (z ~1))))
      val () = num ("1+0i", Da.LitReal (Da.LitExact (Da.ExInt (z 1))))
      val () = num ("1+0.0i", Da.LitComp (Da.LitExact (Da.ExInt (z 1)), Da.LitInexact 0.0))
      val () = num ("1+inf.0i", Da.LitComp (Da.LitExact (Da.ExInt (z 1)), Da.LitInexact Real.posInf))
      val () = num ("+inf.0i", Da.LitComp (Da.LitExact (Da.ExInt (z 0)), Da.LitInexact Real.posInf))
      val () = num ("1@0", Da.LitReal (Da.LitExact (Da.ExInt (z 1))))
      val () = num ("0@1", Da.LitReal (Da.LitExact (Da.ExInt (z 0))))
      val () = num ("#e1@0", Da.LitReal (Da.LitExact (Da.ExInt (z 1))))
      val () =
        case readOneD r7 "2@1.0" of
          Da.DNum (Da.LitComp (Da.LitInexact re, Da.LitInexact im)) =>
            check ("polar 2@1.0",
              Real.abs (re - 2.0 * Math.cos 1.0) < 1e~14 andalso
              Real.abs (im - 2.0 * Math.sin 1.0) < 1e~14)
        | _ => Expect.fail "expected polar complex"

      (* Invalid numbers *)
      val () = expectReadErr ("div by zero 1/0", r7, "1/0")
      val () = expectReadErr ("#e+inf.0 invalid", r7, "#e+inf.0")
      val () = expectReadErr ("#e+nan.0 invalid", r7, "#e+nan.0")
      val () = expectReadErr ("bare 1i invalid", r7, "1i")
      val () = expectReadErr ("#b102 invalid", r7, "#b102")
      val () = expectReadErr ("#b1.5 invalid", r7, "#b1.5")
      val () = expectReadErr ("#e#e1 invalid", r7, "#e#e1")
      val () = expectReadErr ("#d#x1 invalid", r7, "#d#x1")

      (* Hard Clinger (1990) binary64 boundary cases *)
      fun clingerCheck (label, s, expectedReal) =
        case readOneD r7 s of
          Da.DNum (Da.LitReal (Da.LitInexact got)) =>
            check ("Clinger " ^ label ^ " (" ^ s ^ ")",
              Real.== (got, expectedReal) andalso Real.signBit got = Real.signBit expectedReal)
        | _ => Expect.fail ("expected inexact real for " ^ s)

      val two53 = 9007199254740992.0
      val () = clingerCheck ("2^53", "9007199254740992.0", two53)
      val () = clingerCheck ("2^53+1 tie to even", "9007199254740993.0", two53)
      val () = clingerCheck ("2^53+2", "9007199254740994.0", two53 + 2.0)
      val () = clingerCheck ("2^53+3 tie to even", "9007199254740995.0", two53 + 4.0)
      val () = clingerCheck ("maxFinite", "1.7976931348623157e308", Real.maxFinite)
      val () = clingerCheck ("overflow to +inf.0", "1.7976931348623159e308", Real.posInf)
      val () = clingerCheck ("huge exp overflow", "1e1000000", Real.posInf)
      val () = clingerCheck ("huge neg exp underflow", "1e-1000000", 0.0)
      val () = clingerCheck ("huge neg exp neg underflow", "-1e-1000000", Real.~ 0.0)
      val () = clingerCheck ("minNormalPos", "2.2250738585072014e-308", Real.minNormalPos)
      val () = clingerCheck ("minPos", "5e-324", Real.minPos)
      val () = clingerCheck ("above half minPos", "2.4703282292062328e-324", Real.minPos)
      val () = clingerCheck ("below half minPos", "2.4703282292062327e-324", 0.0)
      val () = clingerCheck ("just below 2^-1075 with 850 trailing digits",
        "0." ^ String.implode (List.tabulate (323, fn _ => #"0")) ^
        "24703282292062323" ^ String.implode (List.tabulate (850, fn _ => #"9")),
        0.0)
      val () = clingerCheck ("above 2^-1075 with 850 trailing digits",
        "0." ^ String.implode (List.tabulate (323, fn _ => #"0")) ^
        "24703282292062328" ^ String.implode (List.tabulate (850, fn _ => #"0")) ^ "1",
        Real.minPos)
    in
      ()
    end

  (* ---- 6. Printer & Streaming ---- *)

  fun testPrintAndStream () =
    let
      val () =
        Expect.eq (fn s => s)
          ("Display exact",
           "(hello\n a b x y)",
           fn () =>
             P.formatDatum P.Display
               (Da.DPair (Da.DStr "hello\n",
                 Da.DPair (Da.DChar 97,
                   Da.DPair (Da.DSym "b",
                     Da.DPair (Da.DSym "x y", Da.DNull))))))
      val () =
        Expect.eq (fn s => s)
          ("R6rs dialect formatting",
           "(#vu8(1 2) #\\nul #\\esc a\\x20;b)",
           fn () =>
             P.formatDatumFor D.R6rs P.Write
               (Da.DPair (Da.DBytevec (Word8Vector.fromList [Word8.fromInt 1, Word8.fromInt 2]),
                 Da.DPair (Da.DChar 0,
                   Da.DPair (Da.DChar 27,
                     Da.DPair (Da.DSym "a b", Da.DNull))))))
      val () =
        Expect.eq (fn s => s)
          ("Write escapes empty symbol & digit symbol",
           "(|| |123| |a b| |+i| .foo ...)",
           fn () =>
             P.formatDatum P.Write
               (Da.DPair (Da.DSym "",
                 Da.DPair (Da.DSym "123",
                   Da.DPair (Da.DSym "a b",
                     Da.DPair (Da.DSym "+i",
                       Da.DPair (Da.DSym ".foo",
                         Da.DPair (Da.DSym "...", Da.DNull))))))))
      val () =
        Expect.eq (fn s => s)
          ("Write negative numbers use - not ~",
           "(-5 -3/2 -0.0 -1-2i)",
           fn () =>
             P.formatDatum P.Write
               (Da.DPair (Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt (z ~5)))),
                 Da.DPair (Da.DNum (Da.LitReal (Da.LitExact (Da.ExRat (z ~3, z 2)))),
                   Da.DPair (Da.DNum (Da.LitReal (Da.LitInexact (Real.~ 0.0))),
                     Da.DPair (Da.DNum (Da.LitComp (Da.LitExact (Da.ExInt (z ~1)), Da.LitExact (Da.ExInt (z ~2)))),
                       Da.DNull))))))

      (* Streaming reader preserves #!fold-case across readOne calls *)
      val s0 = R.openString (r7, "<stream>", "Foo #!fold-case Bar Baz #!no-fold-case Qux")
      val (d1, s1) = R.readOne s0
      val (d2, s2) = R.readOne s1
      val (d3, s3) = R.readOne s2
      val (d4, s4) = R.readOne s3
      val (d5, _) = R.readOne s4
      fun optEq (opt, want) =
        case opt of
          SOME (d, _) => Da.equal (d, want)
        | NONE => false
      val () = check ("stream 1", optEq (d1, Da.DSym "Foo"))
      val () = check ("stream 2", optEq (d2, Da.DSym "bar"))
      val () = check ("stream 3", optEq (d3, Da.DSym "baz"))
      val () = check ("stream 4", optEq (d4, Da.DSym "Qux"))
      val () = check ("stream eof", not (Option.isSome d5))
    in
      ()
    end

  (* ---- 7. QuickCheck round-trip properties ---- *)

  val genScalar : int Gen.gen =
    Gen.frequency
      [(3, Gen.intRange (0, 127)),
       (2, Gen.filter Utf8.isScalar (Gen.code 0x10FFFF))]

  val genUtf8String : string Gen.gen =
    Gen.map Utf8.implode (Gen.list genScalar)

  val genRealLit : Da.real_lit Gen.gen =
    Gen.frequency
      [(3, Gen.map (Da.LitExact o Da.ExInt) Gen.intInf),
       (2, Gen.map2
             (fn (p, q0) =>
               let
                 val q = if IntInf.compare (q0, z0) = EQUAL then z1 else q0
                 val r = Rational.make (p, q)
               in
                 if Rational.isInt r then Da.LitExact (Da.ExInt (Rational.num r))
                 else Da.LitExact (Da.ExRat (Rational.num r, Rational.den r))
               end)
             (Gen.intInf, Gen.intInf)),
       (3, Gen.map Da.LitInexact Gen.real)]

  val genNumLit : Da.num_lit Gen.gen =
    Gen.frequency
      [(4, Gen.map Da.LitReal genRealLit),
       (1, Gen.map2
             (fn (re, im) =>
               case im of
                 Da.LitExact (Da.ExInt n) =>
                   if IntInf.compare (n, z0) = EQUAL then Da.LitReal re
                   else Da.LitComp (re, im)
               | _ => Da.LitComp (re, im))
             (genRealLit, genRealLit))]

  val genDatum : Da.datum Gen.gen =
    Gen.fix (fn self =>
      let
        val atom =
          Gen.frequency
            [(1, Gen.return Da.DNull),
             (1, Gen.map Da.DBool Gen.bool),
             (2, Gen.map Da.DChar genScalar),
             (2, Gen.map Da.DStr genUtf8String),
             (2, Gen.map Da.DSym genUtf8String),
             (3, Gen.map Da.DNum genNumLit),
             (1, Gen.map (Da.DBytevec o Word8Vector.fromList o List.map Word8.fromInt) (Gen.list (Gen.intRange (0, 255))))]
      in
        Gen.sized (fn sz =>
          if sz <= 1 then atom
          else
            let val sub = Gen.resize (sz div 2) self in
              Gen.frequency
                [(4, atom),
                 (3, Gen.map2 Da.DPair (sub, sub)),
                 (2, Gen.map Da.DVec (Gen.vector sub))]
            end)
      end)

  fun propFloatRoundTrip () =
    Prop.forAllGen (Gen.real, Real.toString) (fn x =>
      let
        val d = Da.DNum (Da.LitReal (Da.LitInexact x))
        val s = P.formatDatum P.Write d
        val back = readOneD r7 s
      in
        Prop.holds (Da.equal (d, back))
      end)

  fun propDatumRoundTripR7rs () =
    Prop.forAllGen (genDatum, P.formatDatum P.Write) (fn d =>
      let
        val s = P.formatDatum P.Write d
        val back = readOneD r7 s
      in
        Prop.holds (Da.equal (d, back))
      end)

  fun propGraphRoundTripR7rs () =
    let
      val genPair3 =
        Gen.pair (Gen.resize 3 genDatum, Gen.pair (Gen.resize 3 genDatum, Gen.bool))
      val genGraph =
        Gen.map
          (fn (a, (b, isCyclic)) =>
            if isCyclic then
              Da.DLabelDef (0, Da.DPair (a, Da.DPair (b, Da.DLabelRef 0)))
            else
              Da.DPair (Da.DLabelDef (0, Da.DPair (a, b)), Da.DLabelRef 0))
          genPair3
    in
      Prop.forAllGen (genGraph, P.formatDatum P.WriteShared) (fn g =>
        let
          val s1 = P.formatDatum P.WriteShared g
          val g2 = readOneD r7 s1
          val s2 = P.formatDatum P.WriteShared g2
        in
          Prop.holds (s1 = s2)
        end)
    end

  fun propClingerDecimal () =
    let
      val genCase = Gen.pair (Gen.intInf, Gen.intRange (~300, 300))
      fun show (m, e) = IntInf.toString m ^ "*10^" ^ Int.toString e
    in
      Prop.forAllGen (genCase, show) (fn (m, e) =>
        let
          val isNeg = IntInf.< (m, z0)
          val am = IntInf.abs m
          val s = (if isNeg then "-" else "") ^ IntInf.toString am ^ ".0e" ^
                  (if e < 0 then "-" ^ Int.toString (~e) else Int.toString e)
          val expected =
            if IntInf.compare (am, z0) = EQUAL then
              if isNeg then Real.~ 0.0 else 0.0
            else
              let
                fun pow10 k =
                  if k <= 0 then z1
                  else
                    let
                      val h = pow10 (k div 2)
                      val sq = IntInf.* (h, h)
                    in
                      if k mod 2 = 1 then IntInf.* (sq, IntInf.fromInt 10) else sq
                    end
                val rat =
                  if e >= 0 then Rational.fromIntInf (IntInf.* (m, pow10 e))
                  else Rational.make (m, pow10 (~e))
                val r = Rational.toReal rat
              in
                if Real.== (r, 0.0) andalso isNeg then Real.~ 0.0 else r
              end
        in
          case readOneD r7 s of
            Da.DNum (Da.LitReal (Da.LitInexact got)) =>
              Prop.holds (Real.== (got, expected) andalso Real.signBit got = Real.signBit expected)
          | _ => Prop.holds false
        end)
    end

  val tests =
    Test.describe "scm/unit/syntax"
      [Test.it "source-and-dialect" testSourceAndDialect,
       Test.it "legacy-dialects" testLegacyDialects,
       Test.it "r6rs-dialect" testR6rsDialect,
       Test.it "r7rs-dialect-and-labels" testR7rsDialect,
       Test.it "numbers-and-clinger" testNumbers,
       Test.it "print-and-stream" testPrintAndStream,
       Test.property "float-roundtrip" propFloatRoundTrip,
       Test.property "datum-roundtrip-r7rs" propDatumRoundTripR7rs,
       Test.property "graph-roundtrip-r7rs" propGraphRoundTripR7rs,
       Test.property "clinger-decimal-exact" propClingerDecimal]
end

structure ScmSyntaxMain = Main (struct val name = "scm/unit/syntax" val tests = ScmSyntaxTest.tests end)
val () = ScmSyntaxMain.main ()

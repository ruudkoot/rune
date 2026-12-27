(* libraries: test/unit collections unicode binary rational math/float *)
(* Unit tests for Milestone M4: ClSource, ClReadtable, ClReader, and ClPrint
   (docs/plans/language/lisp.md). *)
structure ClSyntaxTest =
struct
  structure Src = ClSource
  structure Rt = ClReadtable
  structure R = ClReader
  structure P = ClPrint
  structure Pkg = ClPackage
  structure Sym = ClSym

  val check = Expect.that
  fun z n = IntInf.fromInt n

  fun isReadErr (R.ReadError _) = true
    | isReadErr _ = false

  fun isRtErr (Rt.ReadtableError _) = true
    | isRtErr _ = false

  fun isPrintNotReadable (P.PrintNotReadable _) = true
    | isPrintNotReadable _ = false

  fun readOne cfg src =
    case R.readAllPlain (cfg, "<test>", src) of
      [d] => d
    | ds => Expect.fail ("expected 1 datum for '" ^ src ^ "', got " ^ Int.toString (List.length ds))

  fun expectReadErr (label, cfg, src) =
    Expect.raises (label, isReadErr, fn () => ignore (R.readAll (cfg, "<test>", src)))

  fun expectDatumEq (label, cfg, got, want) =
    let
      val pcfg = P.defaultConfig (SOME (#pkgReg cfg), SOME (!(#package cfg)))
    in
      Expect.equal (R.equal, P.writeToString pcfg) (label, want, fn () => got)
    end

  fun mkFresh () =
    let
      val reg = Pkg.newRegistry ()
      val cfg = R.defaultConfig reg
    in
      (reg, cfg)
    end

  (* ---- 1. Source spans and diagnostics ---- *)

  fun testSourceSpans () =
    let
      val (_, cfg) = mkFresh ()
      val src = "caf\195\169\n(\206\187\r\n  x)"
      val ds = R.readAll (cfg, "a.lisp", src)
      val () = check ("read 2 spanned forms", List.length ds = 2)
      val sp0 = R.spanOf (List.nth (ds, 0))
      val sp1 = R.spanOf (List.nth (ds, 1))
      val () = check ("sp0 start line=1 col=1", #line sp0 = 1 andalso #col sp0 = 1)
      val () = check ("sp0 end line=1 col=5", #endLine sp0 = 1 andalso #endCol sp0 = 5)
      val () = check ("sp1 start line=2 col=1", #line sp1 = 2 andalso #col sp1 = 1)
      val () = check ("sp1 end line=3 col=5", #endLine sp1 = 3 andalso #endCol sp1 = 5)
      val () = check ("formatSpan", Src.formatSpan sp0 = "a.lisp:1:1")
      val () = check ("formatRange sp0", Src.formatRange sp0 = "a.lisp:1:1-5")
      val () = check ("formatRange sp1", Src.formatRange sp1 = "a.lisp:2:1-3:5")
      val () = check ("noSpan", Src.isNoSpan Src.noSpan andalso Src.formatSpan Src.noSpan = "<unknown>")
      val () = check ("join noSpan", Src.join (Src.noSpan, sp0) = sp0 andalso Src.join (sp0, Src.noSpan) = sp0)
      val () = check ("formatDiagnostic",
        Src.formatDiagnostic (sp0, "read error", "bad") = "a.lisp:1:1: read error: bad")
      val coreSp = Src.toCoreSpan sp1
      val () = check ("toCoreSpan", #file coreSp = "a.lisp" andalso #line coreSp = 2 andalso #col coreSp = 1)
    in
      ()
    end

  (* ---- 2. Readtable-case, escapes, and packages ---- *)

  fun symNameOf (R.DAtom R.ANil) = "NIL"
    | symNameOf (R.DAtom R.AT) = "T"
    | symNameOf (R.DAtom (R.ASym s)) = Sym.name s
    | symNameOf _ = Expect.fail "expected symbol datum"

  fun testReadtableCaseAndEscapes () =
    let
      val (reg, cfg) = mkFresh ()
      val rt = !(#readtable cfg)
      val () = check ("default readtable-case is Upcase", Rt.readtableCase rt = Rt.Upcase)
      val () = check ("Upcase: foo -> FOO", symNameOf (readOne cfg "foo") = "FOO")
      val () = check ("Upcase: |Foo| -> Foo", symNameOf (readOne cfg "|Foo|") = "Foo")
      val () = check ("Upcase: \\f\\oO -> foO", symNameOf (readOne cfg "\\f\\oO") = "foO")
      val () = check ("Upcase: |a\\|b\\\\c| -> a|b\\c", symNameOf (readOne cfg "|a\\|b\\\\c|") = "a|b\\c")
      val () = check ("Upcase: || -> empty name", symNameOf (readOne cfg "||") = "")
      val () = check ("Upcase: |.| -> .", symNameOf (readOne cfg "|.|") = ".")
      val () = check ("Upcase: foo#bar -> FOO#BAR", symNameOf (readOne cfg "foo#bar") = "FOO#BAR")

      val rtDown = Rt.copyReadtable (SOME rt)
      val () = Rt.setReadtableCase (rtDown, Rt.Downcase)
      val () = #readtable cfg := rtDown
      val () = check ("original rt still Upcase", Rt.readtableCase rt = Rt.Upcase)
      val () = check ("Downcase: Foo -> foo", symNameOf (readOne cfg "Foo") = "foo")
      val () = check ("Downcase: |Foo| -> Foo", symNameOf (readOne cfg "|Foo|") = "Foo")

      val rtPres = Rt.copyReadtable (SOME rt)
      val () = Rt.setReadtableCase (rtPres, Rt.Preserve)
      val () = #readtable cfg := rtPres
      val () = check ("Preserve: Foo -> Foo", symNameOf (readOne cfg "Foo") = "Foo")

      val rtInv = Rt.copyReadtable (SOME rt)
      val () = Rt.setReadtableCase (rtInv, Rt.Invert)
      val () = #readtable cfg := rtInv
      val () = check ("Invert: foo -> FOO", symNameOf (readOne cfg "foo") = "FOO")
      val () = check ("Invert: FOO -> foo", symNameOf (readOne cfg "FOO") = "foo")
      val () = check ("Invert: Foo -> Foo (mixed unchanged)", symNameOf (readOne cfg "Foo") = "Foo")
      val () = check ("Invert: |a|B -> ab", symNameOf (readOne cfg "|a|B") = "ab")
      val () = check ("Invert: |a|b -> aB", symNameOf (readOne cfg "|a|b") = "aB")

      (* Reset to standard *)
      val () = #readtable cfg := Rt.standardReadtable ()

      (* Package markers & visibility *)
      val myPkg = Pkg.makePackage (reg, {name = "MY-PKG", nicknames = ["MP"], use = []})
      val (extSym, _) = Pkg.intern (reg, "PUB", myPkg)
      val () = Pkg.export (reg, [extSym], myPkg)
      val (intSym, _) = Pkg.intern (reg, "PRIV", myPkg)

      val () =
        case readOne cfg "mp:pub" of
          R.DAtom (R.ASym s) => check ("mp:pub resolves external", Sym.equal (s, extSym))
        | _ => Expect.fail "expected mp:pub symbol"
      val () =
        case readOne cfg "my-pkg::priv" of
          R.DAtom (R.ASym s) => check ("my-pkg::priv resolves internal", Sym.equal (s, intSym))
        | _ => Expect.fail "expected my-pkg::priv symbol"
      val () = expectReadErr ("mp:priv visibility error", cfg, "mp:priv")
      val () = expectReadErr ("mp:missing error", cfg, "mp:missing")
      val () = expectReadErr ("unknown-pkg:x error", cfg, "no-such-pkg:x")
      val () = expectReadErr ("too many colons a:b:c", cfg, "a:b:c")
      val () = expectReadErr ("too many colons a:::b", cfg, "a:::b")
      val () = expectReadErr ("trailing colon foo:", cfg, "foo:")
      val () = expectReadErr ("leading double colon ::foo", cfg, "::foo")
      val () = check ("my-pkg::|| empty symbol", symNameOf (readOne cfg "my-pkg::||") = "")

      (* Keyword & uninterned *)
      val () =
        case readOne cfg ":alpha" of
          R.DAtom (R.ASym s) => check (":alpha is keyword", Sym.isKeyword s andalso Sym.name s = "ALPHA")
        | _ => Expect.fail "expected keyword"
      val () =
        case (readOne cfg "#:foo", readOne cfg "#:foo") of
          (R.DAtom (R.ASym s1), R.DAtom (R.ASym s2)) =>
            check ("#:foo creates fresh uninterned symbols",
              Sym.name s1 = "FOO" andalso Sym.homePkgId s1 = NONE andalso not (Sym.equal (s1, s2)))
        | _ => Expect.fail "expected uninterned symbols"
      val () =
        case readOne cfg "#:nil" of
          R.DAtom (R.ASym s) => check ("#:nil is not CL:NIL", Sym.name s = "NIL" andalso not (Sym.isNil s))
        | _ => Expect.fail "expected uninterned #:nil"
      val () = check ("#:123 is symbol", symNameOf (readOne cfg "#:123") = "123")
      val () = expectReadErr ("#:pkg:foo error", cfg, "#:cl:car")

      (* CL:NIL duality *)
      val () = check ("NIL reads as ANil", R.equal (readOne cfg "nil", R.DAtom R.ANil))
      val () = check ("() reads as ANil", R.equal (readOne cfg "(   )", R.DAtom R.ANil))
      val () = check ("T reads as AT", R.equal (readOne cfg "t", R.DAtom R.AT))
    in
      ()
    end

  (* ---- 3. Numeric literals: IntInf, bases, ratios, s/f/d/l/e floats ---- *)

  fun testNumericLiterals () =
    let
      val (_, cfg) = mkFresh ()

      (* Integers & trailing dot *)
      val () = check ("42", R.equal (readOne cfg "42", R.DAtom (R.ANum (R.NumInt (z 42)))))
      val () = check ("-99", R.equal (readOne cfg "-99", R.DAtom (R.ANum (R.NumInt (z ~99)))))
      val () = check ("bignum",
        R.equal (readOne cfg "123456789012345678901234567890",
                 R.DAtom (R.ANum (R.NumInt (Option.valOf (IntInf.fromString "123456789012345678901234567890"))))))
      (* 50,000 digits: a reader that makes a product for each takes a minute *)
      val long = "1" ^ CharVector.tabulate (49998, fn _ => #"0") ^ "7"
      val longValue = IntInf.+ (IntInf.pow (IntInf.fromInt 10, 49999), IntInf.fromInt 7)
      val () = check ("a long integer", R.equal (readOne cfg ("-" ^ long), R.DAtom (R.ANum (R.NumInt (IntInf.~ longValue)))))
      val () = check ("a long integer of radix 36",
        R.equal (readOne cfg ("#36rZ" ^ CharVector.tabulate (30000, fn _ => #"0") ^ "z"),
                 R.DAtom (R.ANum (R.NumInt (IntInf.+ (IntInf.* (z 35, IntInf.pow (z 36, 30001)), z 35))))))
      val () = check ("4/2 reduces to 2", R.equal (readOne cfg "4/2", R.DAtom (R.ANum (R.NumInt (z 2)))))
      val () = check ("-6/8 reduces to -3/4", R.equal (readOne cfg "-6/8", R.DAtom (R.ANum (R.NumRat (z ~3, z 4)))))
      val () = expectReadErr ("1/0 ratio error", cfg, "1/0")

      (* *read-base* *)
      val () = #readBase cfg := 16
      val () = check ("base16 FF = 255", R.equal (readOne cfg "ff", R.DAtom (R.ANum (R.NumInt (z 255)))))
      val () = check ("base16 1e2 = 482 (integer, not float)",
        R.equal (readOne cfg "1e2", R.DAtom (R.ANum (R.NumInt (z 482)))))
      val () = check ("base16 123. = 123 (trailing dot base-10)",
        R.equal (readOne cfg "123.", R.DAtom (R.ANum (R.NumInt (z 123)))))
      val () =
        case readOne cfg "1.0e2" of
          R.DAtom (R.ANum (R.NumSFloat r)) => check ("base16 1.0e2 = 100.0f0", Real.== (r, 100.0))
        | _ => Expect.fail "expected NumSFloat for 1.0e2 in base 16"
      val () = #readBase cfg := 10

      (* #B #O #X #R *)
      val () = check ("#b10101 = 21", R.equal (readOne cfg "#b10101", R.DAtom (R.ANum (R.NumInt (z 21)))))
      val () = check ("#B-101/10 = -5/2", R.equal (readOne cfg "#B-101/10", R.DAtom (R.ANum (R.NumRat (z ~5, z 2)))))
      val () = check ("#o755 = 493", R.equal (readOne cfg "#o755", R.DAtom (R.ANum (R.NumInt (z 493)))))
      val () = check ("#xCAFE = 51966", R.equal (readOne cfg "#xCAFE", R.DAtom (R.ANum (R.NumInt (z 51966)))))
      val () = check ("#36rZZ = 1295", R.equal (readOne cfg "#36rZZ", R.DAtom (R.ANum (R.NumInt (z 1295)))))
      val () = expectReadErr ("#1r0 invalid radix", cfg, "#1r0")
      val () = expectReadErr ("#37r0 invalid radix", cfg, "#37r0")

      (* Float exponent markers & *read-default-float-format* *)
      val () =
        case (readOne cfg "0.1f0", readOne cfg "0.1d0") of
          (R.DAtom (R.ANum (R.NumSFloat sf)), R.DAtom (R.ANum (R.NumDFloat df))) =>
            (check ("0.1f0 vs 0.1d0 distinct binary32 vs binary64", not (Real.== (sf, df)));
             check ("0.1f0 binary32 bytes = 0x3dcccccd",
               BinaryFloat.encodeF32 (Binary.BigEndian, sf) =
               Word8Vector.fromList [0wx3d, 0wxcc, 0wxcc, 0wxcd]))
        | _ => Expect.fail "expected NumSFloat and NumDFloat"

      val () =
        case (readOne cfg "1.5s0", readOne cfg "1.5f0", readOne cfg "1.5d0", readOne cfg "1.5l0", readOne cfg "1.5e0") of
          (R.DAtom (R.ANum (R.NumSFloat s)),
           R.DAtom (R.ANum (R.NumSFloat f)),
           R.DAtom (R.ANum (R.NumDFloat d)),
           R.DAtom (R.ANum (R.NumDFloat l)),
           R.DAtom (R.ANum (R.NumSFloat e))) =>
            check ("s/f -> Single, d/l -> Double, default e -> Single",
              Real.== (s, 1.5) andalso Real.== (f, 1.5) andalso Real.== (d, 1.5) andalso Real.== (l, 1.5) andalso Real.== (e, 1.5))
        | _ => Expect.fail "unexpected float formats"

      val () = #defaultFloatFormat cfg := R.DoubleFloat
      val () =
        case readOne cfg "2.25" of
          R.DAtom (R.ANum (R.NumDFloat r)) => check ("default DoubleFloat produces NumDFloat", Real.== (r, 2.25))
        | _ => Expect.fail "expected NumDFloat under DoubleFloat default"
      val () = #defaultFloatFormat cfg := R.SingleFloat

      (* Full 53-bit binary64 precision vs Real.fromString *)
      val () =
        List.app
          (fn (clStr, smlStr) =>
            case (readOne cfg clStr, Real.fromString smlStr) of
              (R.DAtom (R.ANum (R.NumDFloat r)), SOME expected) =>
                check ("binary64 exact bits for " ^ clStr,
                  BinaryFloat.encodeF64 (Binary.BigEndian, r) =
                  BinaryFloat.encodeF64 (Binary.BigEndian, expected))
            | _ => Expect.fail ("expected NumDFloat for " ^ clStr))
          [
            ("1.4142135623730951d0", "1.4142135623730951"),
            ("3.141592653589793d0", "3.141592653589793"),
            ("1.7976931348623157d308", "1.7976931348623157e308"),
            ("4.9406564584124654d-324", "4.9406564584124654e-324")
          ]

      (* Negative zero and overflow *)
      val () =
        case readOne cfg "-0.0" of
          R.DAtom (R.ANum (R.NumSFloat r)) => check ("-0.0 preserves negative sign bit", Real.== (r, 0.0) andalso Real.signBit r)
        | _ => Expect.fail "expected -0.0"
      val () = expectReadErr ("single-float overflow 1f40", cfg, "1f40")
      val () = expectReadErr ("double-float overflow 1d400", cfg, "1d400")
    in
      ()
    end

  (* ---- 4. Standard macros & # dispatch macros ---- *)

  fun testStandardAndSharpMacros () =
    let
      val (reg, cfg) = mkFresh ()
      val qSym = #1 (Pkg.intern (reg, "QUOTE", Pkg.clPackage reg))
      val fnSym = #1 (Pkg.intern (reg, "FUNCTION", Pkg.clPackage reg))
      fun sym s = R.DAtom (R.ASym (#1 (Pkg.intern (reg, s, Pkg.clUserPackage reg))))
      fun listD xs = List.foldr R.DCons (R.DAtom R.ANil) xs

      (* Quote, function, backquote, comma *)
      val () = expectDatumEq ("'x", cfg, readOne cfg "'x", listD [R.DAtom (R.ASym qSym), sym "X"])
      val () = expectDatumEq ("#'car", cfg, readOne cfg "#'car",
        listD [R.DAtom (R.ASym fnSym), R.DAtom (R.ASym (#1 (Pkg.intern (reg, "CAR", Pkg.clPackage reg))))])
      val () = expectDatumEq ("`(a ,b ,@c ,.d)", cfg, readOne cfg "`(a ,b ,@c ,.d)",
        listD [
          R.DAtom (R.ASym R.quasiquoteSym),
          listD [
            sym "A",
            listD [R.DAtom (R.ASym R.unquoteSym), sym "B"],
            listD [R.DAtom (R.ASym R.unquoteSplicingSym), sym "C"],
            listD [R.DAtom (R.ASym R.unquoteNsplicingSym), sym "D"]
          ]
        ])
      val () = expectDatumEq ("nested backquote `(a `(b ,x ,,y))", cfg, readOne cfg "`(a `(b ,x ,,y))",
        listD [
          R.DAtom (R.ASym R.quasiquoteSym),
          listD [
            sym "A",
            listD [
              R.DAtom (R.ASym R.quasiquoteSym),
              listD [
                sym "B",
                listD [R.DAtom (R.ASym R.unquoteSym), sym "X"],
                listD [R.DAtom (R.ASym R.unquoteSym), listD [R.DAtom (R.ASym R.unquoteSym), sym "Y"]]
              ]
            ]
          ]
        ])
      val () = expectReadErr ("comma outside backquote", cfg, ",x")
      val () = expectReadErr ("double comma in single backquote", cfg, "`(,,x)")

      (* Dotted pairs *)
      val () = expectDatumEq ("(a . b)", cfg, readOne cfg "(a . b)", R.DCons (sym "A", sym "B"))
      val () = expectDatumEq ("(a ;comment\n . b)", cfg, readOne cfg "(a ;comment\n . b)", R.DCons (sym "A", sym "B"))
      val () = expectReadErr ("(. a)", cfg, "(. a)")
      val () = expectReadErr ("(a . b c)", cfg, "(a . b c)")
      val () = expectReadErr ("..", cfg, "..")

      (* Vectors & Bit-vectors *)
      val () = expectDatumEq ("#(1 2 3)", cfg, readOne cfg "#(1 2 3)",
        R.DVec (Vector.fromList [R.DAtom (R.ANum (R.NumInt (z 1))),
                                 R.DAtom (R.ANum (R.NumInt (z 2))),
                                 R.DAtom (R.ANum (R.NumInt (z 3)))]))
      val () = expectDatumEq ("#5(1 2)", cfg, readOne cfg "#5(1 2)",
        R.DVec (Vector.fromList [R.DAtom (R.ANum (R.NumInt (z 1))),
                                 R.DAtom (R.ANum (R.NumInt (z 2))),
                                 R.DAtom (R.ANum (R.NumInt (z 2))),
                                 R.DAtom (R.ANum (R.NumInt (z 2))),
                                 R.DAtom (R.ANum (R.NumInt (z 2)))]))
      val () = expectReadErr ("#3() error", cfg, "#3()")
      val () = expectReadErr ("#2(1 2 3) error", cfg, "#2(1 2 3)")

      val () = expectDatumEq ("#*101", cfg, readOne cfg "#*101",
        R.DBitVec (Vector.fromList [true, false, true]))
      val () = expectDatumEq ("#5*10", cfg, readOne cfg "#5*10",
        R.DBitVec (Vector.fromList [true, false, false, false, false]))
      val () = expectDatumEq ("#*", cfg, readOne cfg "#*", R.DBitVec (Vector.fromList []))
      val () = expectReadErr ("#*102 error", cfg, "#*102")

      (* #C complex *)
      val () = expectDatumEq ("#C(1 2)", cfg, readOne cfg "#C(1 2)",
        R.DAtom (R.ANum (R.NumComp (R.NumInt (z 1), R.NumInt (z 2)))))
      val () = expectDatumEq ("#C(3 0) collapses to 3", cfg, readOne cfg "#C(3 0)",
        R.DAtom (R.ANum (R.NumInt (z 3))))
      val () = expectDatumEq ("#C(1.0s0 0) promotes 0 to sfloat", cfg, readOne cfg "#C(1.0s0 0)",
        R.DAtom (R.ANum (R.NumComp (R.NumSFloat 1.0, R.NumSFloat 0.0))))
      val () = expectDatumEq ("#C(1.0s0 2.0d0) promotes to dfloat", cfg, readOne cfg "#C(1.0s0 2.0d0)",
        R.DAtom (R.ANum (R.NumComp (R.NumDFloat 1.0, R.NumDFloat 2.0))))

      (* #A arrays *)
      val () = expectDatumEq ("#0A42", cfg, readOne cfg "#0A42",
        R.DArray {rank = 0, dims = [], elems = Vector.fromList [R.DAtom (R.ANum (R.NumInt (z 42)))]})
      val () = expectDatumEq ("#2A((1 2 3) (4 5 6))", cfg, readOne cfg "#2A((1 2 3) (4 5 6))",
        R.DArray {
          rank = 2,
          dims = [2, 3],
          elems = Vector.fromList (List.map (fn n => R.DAtom (R.ANum (R.NumInt (z n)))) [1, 2, 3, 4, 5, 6])
        })
      val () = expectDatumEq ("#2A(() ())", cfg, readOne cfg "#2A(() ())",
        R.DArray {rank = 2, dims = [2, 0], elems = Vector.fromList []})
      val () = expectReadErr ("#2A((1 2) (3)) ragged", cfg, "#2A((1 2) (3))")

      (* #S struct and #P pathname *)
      val kwPkg = Pkg.keywordPackage reg
      val kwX = #1 (Pkg.intern (reg, "X", kwPkg))
      val kwY = #1 (Pkg.intern (reg, "Y", kwPkg))
      val ptSym = #1 (Pkg.intern (reg, "POINT", Pkg.clUserPackage reg))
      val () = expectDatumEq ("#S(point x 1 :y 2)", cfg, readOne cfg "#S(point x 1 :y 2)",
        R.DStruct {
          typeName = ptSym,
          slots = [(kwX, R.DAtom (R.ANum (R.NumInt (z 1)))),
                   (kwY, R.DAtom (R.ANum (R.NumInt (z 2))))]
        })
      val () = expectDatumEq ("#P\"/tmp/a.lisp\"", cfg, readOne cfg "#P\"/tmp/a.lisp\"", R.DPath "/tmp/a.lisp")

      (* #= / ## cycles and sharing *)
      val () = expectDatumEq ("#1=(a . #1#)", cfg, readOne cfg "#1=(a . #1#)",
        R.DLabelDef (1, R.DCons (sym "A", R.DLabelRef 1)))
      val () = expectReadErr ("duplicate #1=", cfg, "(#1=a #1=b)")
      val () = expectReadErr ("undefined #99#", cfg, "#99#")
      val () = expectReadErr ("self-ref #1=#1#", cfg, "#1=#1#")
      val () = expectReadErr ("label not shared across top-level read calls", cfg, "#1=a #1#")

      (* #+ / #- feature expressions *)
      val () = expectDatumEq ("#+ansi-cl yes #-ansi-cl no", cfg,
        readOne cfg "(#+ansi-cl yes #-ansi-cl no)", listD [sym "YES"])
      val () = expectDatumEq ("#+(and common-lisp (not bogus)) ok", cfg,
        readOne cfg "#+(and common-lisp (not bogus)) ok", sym "OK")
      val () = expectDatumEq ("#+(or bogus rlisp) ok", cfg,
        readOne cfg "#+(or bogus rlisp) ok", sym "OK")
      val () = expectDatumEq ("nested #+nil #+bogus skip", cfg,
        readOne cfg "(a #+nil #+bogus nonpkg:foo b)", listD [sym "A", sym "B"])

      (* #| ... |# nested block comments *)
      val () = expectDatumEq ("nested #| #| |# |#", cfg,
        readOne cfg "#| outer #| inner |# outer |# 7", R.DAtom (R.ANum (R.NumInt (z 7))))
      val () = expectReadErr ("unterminated #|", cfg, "#| a #| b |#")

      (* #\Char *)
      val () = check ("#\\a", R.equal (readOne cfg "#\\a", R.DAtom (R.AChar 97)))
      val () = check ("#\\A", R.equal (readOne cfg "#\\A", R.DAtom (R.AChar 65)))
      val () = check ("#\\(", R.equal (readOne cfg "#\\(", R.DAtom (R.AChar 40)))
      val () = check ("#\\Space", R.equal (readOne cfg "#\\space", R.DAtom (R.AChar 32)))
      val () = check ("#\\Newline", R.equal (readOne cfg "#\\NEWLINE", R.DAtom (R.AChar 10)))
      val () = check ("#\\U+03BB", R.equal (readOne cfg "#\\U+03BB", R.DAtom (R.AChar 0x03BB)))
      val () = expectReadErr ("#\\NoSuchChar", cfg, "#\\NoSuchChar")

      (* #. *read-eval* *)
      val () = #evalHook cfg := SOME (fn sp =>
        R.Spanned (R.SAtom (R.ANum (R.NumInt (z 999))), R.spanOf sp))
      val () = check ("#. invokes evalHook",
        R.equal (readOne cfg "#.(+ 1 2)", R.DAtom (R.ANum (R.NumInt (z 999)))))
      val () = #readEval cfg := false
      val () = expectReadErr ("#. fails when *read-eval* is false", cfg, "#.(+ 1 2)")
      val () = #readSuppress cfg := true
      val () = check ("#. suppressed when *read-suppress* is true",
        R.equal (readOne cfg "#.(+ 1 2)", R.DAtom R.ANil))
      val () = #readSuppress cfg := false
      val () = #readEval cfg := true
    in
      ()
    end

  (* ---- 5. Programmable readtables, read-preserving-whitespace, *read-suppress* ---- *)

  fun testProgrammableReadtablesAndStreams () =
    let
      val (reg, cfg) = mkFresh ()
      val rt = Rt.standardReadtable ()
      val () = #readtable cfg := rt

      (* Custom terminating macro '[' ... ']' via readDelimitedList *)
      val () = Rt.setMacroCharacter (rt, Char.ord #"[",
        Rt.UserMacro (fn (ops, _) =>
          let
            val elems = #readDelimitedList ops (Char.ord #"]", true)
            val sp = #span ops ()
          in
            Rt.MacroValue (R.Spanned (R.SVec (Vector.fromList elems), sp))
          end),
        false)
      val () = Rt.setSyntaxFromChar (rt, Char.ord #"]", rt, Char.ord #")")

      val () = expectDatumEq ("[1 2 3] custom macro", cfg, readOne cfg "[1 2 3]",
        R.DVec (Vector.fromList [R.DAtom (R.ANum (R.NumInt (z 1))),
                                 R.DAtom (R.ANum (R.NumInt (z 2))),
                                 R.DAtom (R.ANum (R.NumInt (z 3)))]))

      (* Custom dispatch macro #$ with optional infix arg *)
      val () = Rt.makeDispatchMacroCharacter (rt, Char.ord #"$", false)
      val () = Rt.setDispatchMacroCharacter (rt, Char.ord #"$", Char.ord #"v",
        SOME (Rt.UserDispatch (fn (ops, _, argOpt) =>
          let
            val d = #read ops ()
            val n = case argOpt of SOME k => IntInf.toInt k | NONE => 1
          in
            Rt.MacroValue (R.Spanned (R.SVec (Vector.tabulate (n, fn _ => d)), #span ops ()))
          end)))
      val () = expectDatumEq ("$3v99 custom dispatch", cfg, readOne cfg "$3v99",
        R.DVec (Vector.fromList (List.tabulate (3, fn _ => R.DAtom (R.ANum (R.NumInt (z 99)))))))
      val () = Expect.raises ("digit dispatch subchar raises ReadtableError",
        isRtErr, fn () => Rt.setDispatchMacroCharacter (rt, Char.ord #"#", Char.ord #"5", NONE))
      val () = Expect.raises ("non-dispatch char raises ReadtableError",
        isRtErr, fn () => ignore (Rt.getDispatchMacroCharacter (rt, Char.ord #"x", Char.ord #"a")))

      (* read-preserving-whitespace vs read *)
      val st1 = R.openString (cfg, "<ws>", "foo bar")
      val _ = R.read st1
      val () = check ("read consumes terminating whitespace",
        #offset (R.streamPos st1) = 4)

      val st2 = R.openString (cfg, "<ws>", "foo bar")
      val _ = R.readPreservingWhitespace st2
      val () = check ("readPreservingWhitespace keeps terminating space",
        #offset (R.streamPos st2) = 3)

      (* readFromStringRange *)
      val (opt1, pos1) = R.readFromStringRange (cfg, "10 20 30", 3, NONE, true)
      val () = check ("readFromStringRange reads 20 at offset 3",
        case opt1 of
          SOME sp => R.equal (R.toPlain sp, R.DAtom (R.ANum (R.NumInt (z 20)))) andalso pos1 = 5
        | NONE => false)

      (* *read-suppress* *)
      val () = #readSuppress cfg := true
      val () = check ("*read-suppress* skips unknown pkg and bad number",
        R.equal (readOne cfg "(no-pkg:foo 1/0 #:bar #99#)", R.DAtom R.ANil))
      val () = #readSuppress cfg := false
    in
      ()
    end

  (* ---- 6. Printer: *print-circle*, *print-case*, *print-radix*, escaping ---- *)

  fun testPrinterAndRoundTrip () =
    let
      val (reg, cfg) = mkFresh ()
      val curPkg = !(#package cfg)
      val baseCfg = P.defaultConfig (SOME reg, SOME curPkg)

      (* *print-circle* round-trip *)
      val cyc = readOne cfg "#1=(a b . #1#)"
      val circCfg = {
        escape = true, readably = false, printCase = P.CaseUpcase, printBase = 10,
        radix = false, circle = true, level = NONE, length = NONE, array = true,
        gensym = true, pkgReg = SOME reg, currentPkg = SOME curPkg,
        readtableCase = Rt.Upcase, defaultFloatFormat = R.SingleFloat
      }
      val cycStr = P.writeToString circCfg cyc
      val () = check ("*print-circle* cyclic list prints #1=(A B . #1#)", cycStr = "#1=(A B . #1#)")
      val () = expectDatumEq ("*print-circle* round-trips", cfg, readOne cfg cycStr, cyc)

      val cyc2 = readOne cfg "(1 . #1=(2 . #1#))"
      val cyc2Str = P.writeToString circCfg cyc2
      val () = check ("*print-circle* tail cycle prints (1 . #1=(2 . #1#))", cyc2Str = "(1 . #1=(2 . #1#))")
      val () = expectDatumEq ("*print-circle* tail cycle round-trips", cfg, readOne cfg cyc2Str, cyc2)

      val shared = readOne cfg "(#1=(x y) #1#)"
      val sharedStr = P.writeToString circCfg shared
      val () = check ("*print-circle* shared prints (#1=(X Y) #1#)", sharedStr = "(#1=(X Y) #1#)")
      val () = check ("circle=false breaks cycle safely", P.writeToString baseCfg cyc = "(A B . #<cycle>)")

      (* *print-base* and *print-radix* *)
      val rad16Cfg = {
        escape = true, readably = false, printCase = P.CaseUpcase, printBase = 16,
        radix = true, circle = false, level = NONE, length = NONE, array = true,
        gensym = true, pkgReg = SOME reg, currentPkg = SOME curPkg,
        readtableCase = Rt.Upcase, defaultFloatFormat = R.SingleFloat
      }
      val () = check ("#x-2A", P.writeToString rad16Cfg (R.DAtom (R.ANum (R.NumInt (z ~42)))) = "#x-2A")
      val () = check ("#x-3/4", P.writeToString rad16Cfg (R.DAtom (R.ANum (R.NumRat (z ~3, z 4)))) = "#x-3/4")
      val () = check ("symbol DEADBEEF escaped in base 16",
        P.writeToString rad16Cfg (readOne cfg "deadbeef") = "|DEADBEEF|")

      val rad10Cfg = {
        escape = true, readably = false, printCase = P.CaseUpcase, printBase = 10,
        radix = true, circle = false, level = NONE, length = NONE, array = true,
        gensym = true, pkgReg = SOME reg, currentPkg = SOME curPkg,
        readtableCase = Rt.Upcase, defaultFloatFormat = R.SingleFloat
      }
      val () = check ("base 10 radix int -42.", P.writeToString rad10Cfg (R.DAtom (R.ANum (R.NumInt (z ~42)))) = "-42.")
      val () = check ("base 10 radix ratio #10r-3/4",
        P.writeToString rad10Cfg (R.DAtom (R.ANum (R.NumRat (z ~3, z 4)))) = "#10r-3/4")

      (* *print-case* *)
      val symFooBar = readOne cfg "foo-bar"
      val symMixed = readOne cfg "|Foo|"
      val downCfg = {
        escape = true, readably = false, printCase = P.CaseDowncase, printBase = 10,
        radix = false, circle = false, level = NONE, length = NONE, array = true,
        gensym = true, pkgReg = SOME reg, currentPkg = SOME curPkg,
        readtableCase = Rt.Upcase, defaultFloatFormat = R.SingleFloat
      }
      val capCfg = {
        escape = true, readably = false, printCase = P.CaseCapitalize, printBase = 10,
        radix = false, circle = false, level = NONE, length = NONE, array = true,
        gensym = true, pkgReg = SOME reg, currentPkg = SOME curPkg,
        readtableCase = Rt.Upcase, defaultFloatFormat = R.SingleFloat
      }
      val () = check ("*print-case* :downcase", P.writeToString downCfg symFooBar = "foo-bar")
      val () = check ("*print-case* :capitalize", P.writeToString capCfg symFooBar = "Foo-Bar")
      val () = check ("mixed symbol escaped in :downcase", P.writeToString downCfg symMixed = "|Foo|")
      val () = check ("princ mixed symbol in :downcase",
        P.writeToString {
          escape = false, readably = false, printCase = P.CaseDowncase, printBase = 10,
          radix = false, circle = false, level = NONE, length = NONE, array = true,
          gensym = true, pkgReg = SOME reg, currentPkg = SOME curPkg,
          readtableCase = Rt.Upcase, defaultFloatFormat = R.SingleFloat
        } symMixed = "foo")

      (* *print-level*, *print-length*, *print-array*, *print-gensym*, *print-readably* *)
      val tree = readOne cfg "(a (b (c d)) e f)"
      val lvlLenCfg = {
        escape = true, readably = false, printCase = P.CaseUpcase, printBase = 10,
        radix = false, circle = false, level = SOME 2, length = SOME 2, array = true,
        gensym = true, pkgReg = SOME reg, currentPkg = SOME curPkg,
        readtableCase = Rt.Upcase, defaultFloatFormat = R.SingleFloat
      }
      val () = check ("*print-level*=2 *print-length*=2", P.writeToString lvlLenCfg tree = "(A (B #) ...)")

      val noArrCfg = {
        escape = true, readably = false, printCase = P.CaseUpcase, printBase = 10,
        radix = false, circle = false, level = NONE, length = NONE, array = false,
        gensym = false, pkgReg = SOME reg, currentPkg = SOME curPkg,
        readtableCase = Rt.Upcase, defaultFloatFormat = R.SingleFloat
      }
      val () = check ("*print-array*=nil vector", P.writeToString noArrCfg (readOne cfg "#(1 2)") = "#<VECTOR 2>")
      val () = check ("*print-array*=nil string still prints", P.writeToString noArrCfg (readOne cfg "\"hi\"") = "\"hi\"")
      val () = check ("*print-gensym*=nil", P.writeToString noArrCfg (readOne cfg "#:g1") = "G1")

      val readablyCfg = {
        escape = false, readably = true, printCase = P.CaseUpcase, printBase = 10,
        radix = false, circle = false, level = SOME 1, length = SOME 1, array = false,
        gensym = false, pkgReg = SOME reg, currentPkg = SOME curPkg,
        readtableCase = Rt.Upcase, defaultFloatFormat = R.SingleFloat
      }
      val () = check ("*print-readably* overrides escape/array/gensym/level/length",
        P.writeToString readablyCfg (readOne cfg "(#(1 2) #:g1)") = "(#(1 2) #:G1)")
      val () = Expect.raises ("*print-readably* rejects NaN",
        isPrintNotReadable, fn () => ignore (P.writeToString readablyCfg (R.DAtom (R.ANum (R.NumDFloat (0.0 / 0.0))))))

      (* Float & special symbol round-trips *)
      val () = check ("0.1f0 prints shortest 0.1", P.writeToString baseCfg (readOne cfg "0.1f0") = "0.1")
      val () = check ("1.5d0 prints 1.5d0", P.writeToString baseCfg (readOne cfg "1.5d0") = "1.5d0")
      val () = check ("1.4142135623730951d0 prints full precision",
        P.writeToString baseCfg (readOne cfg "1.4142135623730951d0") = "1.4142135623730951d0")
      val () = expectDatumEq ("round-trip binary64 1.4142135623730951d0", cfg,
        readOne cfg (P.writeToString baseCfg (readOne cfg "1.4142135623730951d0")),
        readOne cfg "1.4142135623730951d0")
      val () = expectDatumEq ("round-trip complex #C(1.0s0 2.5d0)", cfg,
        readOne cfg (P.writeToString baseCfg (readOne cfg "#C(1.0s0 2.5d0)")),
        readOne cfg "#C(1.0s0 2.5d0)")
      val () = expectDatumEq ("round-trip special symbol |123|", cfg,
        readOne cfg (P.writeToString baseCfg (readOne cfg "|123|")),
        readOne cfg "|123|")
      val () = expectDatumEq ("round-trip special symbol |a:b|", cfg,
        readOne cfg (P.writeToString baseCfg (readOne cfg "|a:b|")),
        readOne cfg "|a:b|")
      val () = expectDatumEq ("round-trip array #2A((1 2) (3 4))", cfg,
        readOne cfg (P.writeToString baseCfg (readOne cfg "#2A((1 2) (3 4))")),
        readOne cfg "#2A((1 2) (3 4))")
    in
      ()
    end

  (* ---- 7. Interactive REPL completeness helper ---- *)

  fun testIsComplete () =
    let
      val (_, cfg) = mkFresh ()
      val () = check ("empty complete", R.isComplete (cfg, ""))
      val () = check ("comment only complete", R.isComplete (cfg, "  ; hello\n"))
      val () = check ("balanced form complete", R.isComplete (cfg, "(defun f (x) (+ x 1))"))
      val () = check ("unclosed list incomplete", not (R.isComplete (cfg, "(defun f (x)")))
      val () = check ("unclosed string incomplete", not (R.isComplete (cfg, "(print \"hello")))
      val () = check ("unclosed |sym incomplete", not (R.isComplete (cfg, "(quote |abc")))
      val () = check ("unclosed nested #| incomplete", not (R.isComplete (cfg, "#| outer #| inner |#")))
      val () = check ("closed nested #| complete", R.isComplete (cfg, "#| outer #| inner |# |# 1"))
      val () = check ("trailing quote incomplete", not (R.isComplete (cfg, "'")))
      val () = check ("trailing backslash incomplete", not (R.isComplete (cfg, "foo\\")))
      val () = check ("trailing #\\ incomplete", not (R.isComplete (cfg, "#\\")))
      val () = check ("trailing dot in list incomplete", not (R.isComplete (cfg, "(a .")))
      val () = check ("extra close paren submits (Invalid)", R.isComplete (cfg, "(+ 1 2))"))
      val () = check ("completeness classifies Invalid",
        case R.completeness (cfg, "(+ 1 2))") of R.Invalid _ => true | _ => false)

      (* Custom readtable macro awareness in isComplete *)
      val rt = Rt.copyReadtable (SOME (!(#readtable cfg)))
      val () = Rt.setMacroCharacter (rt, Char.ord #"[",
        Rt.UserMacro (fn (ops, _) =>
          Rt.MacroValue (R.Spanned (R.SVec (Vector.fromList (#readDelimitedList ops (Char.ord #"]", true))), #span ops ()))),
        false)
      val () = Rt.setSyntaxFromChar (rt, Char.ord #"]", rt, Char.ord #")")
      val () = #readtable cfg := rt
      val () = check ("custom [ incomplete", not (R.isComplete (cfg, "[1 2")))
      val () = check ("custom [ complete", R.isComplete (cfg, "[1 2]"))

      (* Unexpected exception inside completeness restores *read-suppress* and *read-eval* *)
      val () = Rt.setMacroCharacter (rt, Char.ord #"{",
        Rt.UserMacro (fn _ => raise Fail "boom-in-reader"), false)
      val () = #readSuppress cfg := false
      val () = #readEval cfg := true
      val exCaught = (ignore (R.completeness (cfg, "{")); false) handle Fail "boom-in-reader" => true
      val () = check ("completeness restores flags on unexpected exn",
        exCaught andalso not (!(#readSuppress cfg)) andalso !(#readEval cfg))
    in
      ()
    end

  (* ---- 8. M6 buffered standard-readtable fast path vs custom fallback ---- *)

  fun testM6BufferedReaderFastPath () =
    let
      val (reg, cfg) = mkFresh ()
      val stdRt = !(#readtable cfg)
      val () = check ("initial readtable isStandard = true", Rt.isStandard stdRt)

      val copyRt = Rt.copyReadtable (SOME stdRt)
      val () = check ("copyReadtable preserves isStandard = true", Rt.isStandard copyRt)
      val () = Rt.setReadtableCase (copyRt, Rt.Invert)
      val () = check ("setReadtableCase(Invert) clears isStandard", not (Rt.isStandard copyRt))
      val () = ignore (Rt.copyReadtableInto (NONE, copyRt))
      val () = check ("copyReadtableInto(NONE) restores isStandard", Rt.isStandard copyRt)
      val () = Rt.setMacroCharacter (copyRt, Char.ord #"[",
        Rt.UserMacro (fn (_, _) => Rt.MacroValue (R.Spanned (R.SAtom R.AT, Src.noSpan))), false)
      val () = check ("setMacroCharacter clears isStandard", not (Rt.isStandard copyRt))

      val sample =
        "(a b c d e f g h)\n" ^
        "(foo-123 -42 0 17 +9 (nested (x y cl:car)) :kw \"str\" '(q . r))\n" ^
        "; trailing comment\n" ^
        "(alpha beta-gamma)\n"

      (* Simulate chunked 5-byte refills in R.SrcBytes with trackSpans = false *)
      fun makeChunkedSrc (txt : string, chunkSz : int) =
        let
          val bytes = Byte.stringToBytes txt
          val total = Word8Vector.length bytes
          val cursor = ref 0
          val buf = ref (Word8Vector.fromList [])
          val pos = ref 0
          val unread = ref ([] : int list)
          fun refill () =
            let val cur = !cursor in
              if cur >= total then false
              else
                let
                  val take = Int.min (chunkSz, total - cur)
                  val vec = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, cur, SOME take))
                in
                  cursor := cur + take;
                  buf := vec;
                  pos := 0;
                  true
                end
            end
          fun readSlow () =
            case !unread of
              c :: rest => (unread := rest; SOME c)
            | [] =>
                if !pos < Word8Vector.length (!buf) then
                  let val b = Word8.toInt (Word8Vector.sub (!buf, !pos)) in
                    pos := !pos + 1;
                    SOME b
                  end
                else if refill () then readSlow ()
                else NONE
          fun unreadSlow cp = unread := cp :: (!unread)
        in
          R.SrcBytes {
            buf = buf,
            pos = pos,
            unread = unread,
            latin1 = false,
            refill = refill,
            readSlow = readSlow,
            unreadSlow = unreadSlow
          }
        end

      val expected = R.readAll (cfg, "<expected>", sample)
      val rSt = R.openInputSource (cfg, "<stream>", makeChunkedSrc (sample, 5), false)
      fun readAllSrc acc =
        case R.read rSt of
          NONE => List.rev acc
        | SOME d => readAllSrc (d :: acc)
      val gotFast = readAllSrc []
      val () = check ("chunked SrcBytes datum count matches readAll",
        List.length gotFast = List.length expected)
      val () = ListPair.app (fn (g, e) =>
        expectDatumEq ("SrcBytes matches readAll", cfg, R.toPlain g, R.toPlain e)) (gotFast, expected)

      (* Custom readtable (Invert) via SrcBytes must NOT use Upcase fast path *)
      val (_, cfgInv) = mkFresh ()
      val rtInv = Rt.copyReadtable (SOME (!(#readtable cfgInv)))
      val () = Rt.setReadtableCase (rtInv, Rt.Invert)
      val () = #readtable cfgInv := rtInv
      val invSrc = "(Abc def GHI)"
      val invExp = R.readAll (cfgInv, "<inv>", invSrc)
      val invSt = R.openInputSource (cfgInv, "<inv-stream>", makeChunkedSrc (invSrc, 3), false)
      val invGot = case R.read invSt of SOME d => d | NONE => raise Fail "expected datum"
      val () = expectDatumEq ("SrcBytes respects custom Invert readtable", cfgInv,
        R.toPlain invGot, R.toPlain (hd invExp))
      val _ = reg
    in
      ()
    end

  val tests =
    Test.describe "cl/unit/syntax"
      [Test.it "source-spans-and-diagnostics" testSourceSpans,
       Test.it "readtable-case-escapes-and-packages" testReadtableCaseAndEscapes,
       Test.it "numeric-literals-and-float-formats" testNumericLiterals,
       Test.it "standard-and-sharp-macros" testStandardAndSharpMacros,
       Test.it "programmable-readtables-and-streams" testProgrammableReadtablesAndStreams,
       Test.it "printer-and-roundtrip" testPrinterAndRoundTrip,
       Test.it "interactive-is-complete" testIsComplete,
       Test.it "m6-buffered-reader-fast-path" testM6BufferedReaderFastPath]
end

structure ClSyntaxMain = Main (struct val name = "cl/unit/syntax" val tests = ClSyntaxTest.tests end)
val () = ClSyntaxMain.main ()

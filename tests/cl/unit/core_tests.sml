(* libraries: test/unit collections unicode rational math/float binary random io sexpr *)
(* Unit tests for Milestone M6: ClCore, ClCoreText, ClCoreLint, ClFasl,
   and direct-style ClInterp (docs/plans/language/lisp.md). *)
structure ClCoreTest =
struct
  structure C = ClCore
  structure T = ClCoreText
  structure L = ClCoreLint
  structure F = ClFasl
  structure I = ClInterp

  val check = Expect.that

  val sp0 = C.noSpan
  val sp1 : C.span = {file = "test.lisp", line = 10, col = 4}
  val sp2 : C.span = {file = "/abs/other/path.lisp", line = 99, col = 17}

  fun z n = IntInf.fromInt n
  fun cl s : C.sym_ref = {pkg = SOME "COMMON-LISP", name = s}
  fun kw s : C.sym_ref = {pkg = SOME "KEYWORD", name = s}
  fun usr s : C.sym_ref = {pkg = SOME "CL-USER", name = s}
  fun progOf (e : C.cl_exp) : C.program = {package = SOME "CL-USER", decls = [], init = e}
  fun prim (nm, args) = C.PrimOp (nm, args, sp0)
  fun fixLit n = C.Lit (C.CFix (z n))
  fun symLit s = C.Lit (C.CSym s)
  fun lamSimple (id, ps, body) =
    C.Lam {id = id, name = NONE, spec = C.simpleLambdaSpec ps, body = body, span = sp0}

  fun roundTripCheck (label : string, prog : C.program) : C.program =
    let
      val () = L.check prog
      val txt1 = T.toString prog
      val prog2 = T.fromString txt1
      val txt2 = T.toString prog2
      val () = check (label ^ " round-trip text identical", txt1 = txt2)
      val () = L.check prog2
    in
      prog2
    end

  fun runExpectFix (label : string, prog : C.program, expected : int) : unit =
    case I.runProgram (prog, I.defaultConfig) of
      I.Done [I.VFix k] =>
        check (label ^ " = " ^ Int.toString expected, k = z expected)
    | I.Done vs =>
        Expect.fail (label ^ ": expected [VFix " ^ Int.toString expected ^ "], got [" ^
                     String.concatWith ", " (List.map I.valueToString vs) ^ "]")
    | I.Uncaught cond =>
        Expect.fail (label ^ ": uncaught condition " ^ I.valueToString cond)
    | I.StepLimit =>
        Expect.fail (label ^ ": unexpected StepLimit")

  fun runExpectMV (label : string, prog : C.program, expectedStrs : string list) : unit =
    case I.runProgram (prog, I.defaultConfig) of
      I.Done vs =>
        let val got = List.map I.valueToString vs in
          check (label ^ " MV=" ^ String.concatWith "," got, got = expectedStrs)
        end
    | I.Uncaught cond =>
        Expect.fail (label ^ ": uncaught condition " ^ I.valueToString cond)
    | I.StepLimit =>
        Expect.fail (label ^ ": unexpected StepLimit")

  fun runExpectUncaughtType (label : string, prog : C.program, expectedCondName : string) : unit =
    case I.runProgram (prog, I.defaultConfig) of
      I.Uncaught (I.VCondition {condType, ...}) =>
        check (label ^ " signaled " ^ #name condType, #name condType = expectedCondName)
    | I.Uncaught other =>
        Expect.fail (label ^ ": expected condition " ^ expectedCondName ^ ", got " ^ I.valueToString other)
    | I.Done vs =>
        Expect.fail (label ^ ": expected Uncaught " ^ expectedCondName ^ ", got Done [" ^
                     String.concatWith ", " (List.map I.valueToString vs) ^ "]")
    | I.StepLimit =>
        Expect.fail (label ^ ": unexpected StepLimit")

  (* ---- 1. ClCore & ClCoreText round-trip & stripSpans tests ---- *)

  fun testCoreAndTextRoundTrip () =
    let
      val () = check ("symRefEq", C.symRefEq (cl "CAR", cl "CAR") andalso not (C.symRefEq (cl "CAR", usr "CAR")))
      val () = check ("funNameToString", C.funNameToString (C.FunSetf (cl "CAR")) = "(SETF COMMON-LISP:CAR)")
      val () = check ("formatSpan", C.formatSpan sp0 = "<unknown>" andalso C.formatSpan sp1 = "test.lisp:10:4")
      val () = check ("primOpAccepts =", C.primOpAccepts ("=", 1) andalso C.primOpAccepts ("=", 4) andalso not (C.primOpAccepts ("=", 0)))
      val () = check ("primOpAccepts floor", C.primOpAccepts ("floor", 1) andalso C.primOpAccepts ("floor", 2) andalso not (C.primOpAccepts ("floor", 3)))

      val spec1 : C.lambda_spec = {
        req = [1, 2],
        opt = [{var = 3, init = fixLit 10, suppliedP = SOME 4}],
        rest = SOME 5,
        key = [{key = kw "SCALE", var = 6, init = fixLit 1, suppliedP = SOME 7}],
        allowOtherKeys = true,
        aux = [{var = 8, init = prim ("+", [C.LexRef 1, C.LexRef 6])}]
      }
      val () = check ("lambdaMinArity", C.lambdaMinArity spec1 = 2)
      val () = check ("lambdaMaxArity", C.lambdaMaxArity spec1 = NONE)
      val () = check ("lambdaMaxArity fixed+opt",
        C.lambdaMaxArity {
          req = [1], opt = [{var = 2, init = C.Lit C.CNil, suppliedP = NONE}],
          rest = NONE, key = [], allowOtherKeys = false, aux = []
        } = SOME 2)

      val cycGraph = C.CGraph {
        root = 0,
        nodes = Vector.fromList [
          C.GCons (1, 0),
          C.GAtom (C.CFix (z 42))
        ]
      }
      val bv = Vector.fromList [true, false, true, true, false]
      val bigInt = IntInf.pow (z 2, 90) + z 777
      val allConsts : C.const_datum list = [
        C.CNil,
        C.CT,
        C.CChar 0x03BB,
        C.CStr "caf\195\169\n\"esc\"\t\001",
        C.CSym (cl "CONS"),
        C.CSym {pkg = NONE, name = "UNINTERNED"},
        C.CSym (kw "TEST"),
        C.CFix (z ~99),
        C.CFix bigInt,
        C.CRat (z ~7, z 3),
        C.CSFloat 1.5,
        C.CSFloat ~0.0,
        C.CDFloat 0.0,
        C.CDFloat ~0.0,
        C.CDFloat (1.0 / 3.0),
        C.CDFloat Real.posInf,
        C.CDFloat Real.negInf,
        C.CDFloat (Real.posInf - Real.posInf),
        C.CComp (C.CRat (z 1, z 2), C.CFix (z ~3)),
        C.CComp (C.CSFloat 1.25, C.CSFloat ~0.5),
        C.CCons (C.CSym (usr "A"), C.CNil),
        C.CVec (Vector.fromList [C.CFix (z 1), C.CT]),
        C.CBitVec bv
      ]

      val richExp : C.cl_exp =
        C.Progn [
          C.Lit cycGraph,
          C.Lit (C.CVec (Vector.fromList allConsts)),
          C.LoadTimeValue {id = 1, form = prim ("+", [fixLit 20, fixLit 22]), readOnly = true, span = sp1},
          C.Let ([(10, fixLit 5)],
            C.Progn [
              C.LexSet (10, prim ("+", [C.LexRef 10, fixLit 1])),
              C.SpecBind ([(usr "*X*", fixLit 7)],
                C.SpecSet (usr "*X*", prim ("+", [C.SpecRef (usr "*X*"), fixLit 1]))),
              C.Progv (C.Lit (C.CCons (C.CSym (usr "*Y*"), C.CNil)),
                       C.Lit (C.CCons (C.CFix (z 99), C.CNil)),
                       C.SpecRef (usr "*Y*")),
              C.Labels ([(11, {
                id = 2,
                name = SOME (C.FunSym (usr "REC")),
                spec = C.simpleLambdaSpec [12],
                body = C.If (prim ("=", [C.LexRef 12, fixLit 0]),
                             C.LexRef 10,
                             C.App (C.LexRef 11, [prim ("-", [C.LexRef 12, fixLit 1])], sp1)),
                span = sp1
              })],
                C.Block {
                  id = 1,
                  name = usr "OUT",
                  escapes = false,
                  span = sp1,
                  body = C.Catch (symLit (kw "TAG"),
                    C.UnwindProtect (
                      C.MVProg1 (
                        C.MVCall (
                          C.Lam {id = 3, name = NONE, spec = spec1, body = C.LexRef 8, span = sp1},
                          [C.Values [fixLit 1, fixLit 2, fixLit 3], C.Values [symLit (kw "SCALE"), fixLit 4]],
                          sp1),
                        [C.Tagbody {
                          id = 2,
                          escapes = false,
                          span = sp1,
                          entry = C.Go {tagbodyId = 2, segId = 20, span = sp1},
                          segments = [
                            (10, C.TagInt (z 0), fixLit 0),
                            (20, C.TagSym (usr "DONE"), C.Lit C.CNil)
                          ]
                        }]),
                      C.If (C.Lit C.CNil,
                            C.ReturnFrom {id = 1, value = fixLit 0, span = sp1},
                            C.Lit C.CT),
                      sp1),
                    sp1)
                }),
              C.If (C.Lit C.CNil,
                    C.Throw (symLit (kw "TAG"), fixLit 123, sp1),
                    C.If (C.Lit C.CNil, C.FunRef (C.FunSetf (cl "CAR")), C.FunRef (C.FunSym (cl "CAR"))))
            ])
        ]
      val prog : C.program = {package = SOME "CL-USER", decls = [usr "*X*"], init = richExp}
      val prog2 = roundTripCheck ("rich-program", prog)

      (* Span stripping yields identical text across differing file/line/col spans *)
      val progOtherSpan : C.program = {
        package = SOME "CL-USER",
        decls = [usr "*X*"],
        init = C.App (
          C.Lam {id = 9, name = NONE, spec = C.simpleLambdaSpec [1], body = C.LexRef 1, span = sp2},
          [fixLit 7],
          sp2)
      }
      val progSpan1 : C.program = {
        package = SOME "CL-USER",
        decls = [usr "*X*"],
        init = C.App (
          C.Lam {id = 9, name = NONE, spec = C.simpleLambdaSpec [1], body = C.LexRef 1, span = sp1},
          [fixLit 7],
          sp1)
      }
      val () = check ("stripSpans path-independent",
        T.toString (T.stripSpans progOtherSpan) = T.toString (T.stripSpans progSpan1))
      val () = check ("maxStampProg", C.maxStampProg prog2 = 12)
      val () = check ("maxLamIdProg", C.maxLamIdProg prog2 >= 3)
      val () = check ("freeVars",
        IntSet.member (C.freeVars (C.Let ([(1, C.LexRef 9)], C.LexRef 1)), 9) andalso
        not (IntSet.member (C.freeVars (C.Let ([(1, C.LexRef 9)], C.LexRef 1)), 1)))
      val () = check ("assignedVars",
        IntSet.toList (C.assignedVars (#init prog2)) = [10])

      val parseErrOk =
        (ignore (T.fromString "(cl-program #f () (unknown-form))"); false)
        handle T.ParseError _ => true
      val () = check ("ClCoreText rejects unknown form", parseErrOk)

      val trailingErrOk =
        (ignore (T.expFromString "(lit nil) (lit t)"); false)
        handle T.ParseError _ => true
      val () = check ("ClCoreText rejects trailing tokens", trailingErrOk)
    in
      ()
    end

  (* ---- 2. ClCoreLint fault-injection mutant tests ---- *)

  fun expectLintFail (label : string, e : C.cl_exp) : unit =
    let
      val failed =
        (L.checkExp e; false)
        handle L.LintError _ => true
    in
      check ("lint rejects: " ^ label, failed)
    end

  fun expectPostLowerFail (label : string, e : C.cl_exp) : unit =
    let
      val rawOk = (L.checkExp e; true) handle L.LintError _ => false
      val postFailed =
        (L.checkExpPhase L.PostLower e; false)
        handle L.LintError _ => true
    in
      check ("lint Raw accepts & PostLower rejects: " ^ label, rawOk andalso postFailed)
    end

  fun testLintMutants () =
    let
      val () = expectLintFail ("unbound LexRef", C.LexRef 99)
      val () = expectLintFail ("unbound LexSet", C.LexSet (99, fixLit 1))
      val () = expectLintFail ("duplicate Let binders", C.Let ([(1, fixLit 1), (1, fixLit 2)], C.LexRef 1))
      val () = expectLintFail ("negative Let binder", C.Let ([ (~1, fixLit 1) ], fixLit 0))
      val () = expectLintFail ("duplicate Lam req params", lamSimple (1, [1, 1], C.LexRef 1))
      val () = expectLintFail ("duplicate Lam opt supplied-p stamp",
        C.Lam {
          id = 1, name = NONE,
          spec = {
            req = [1],
            opt = [{var = 2, init = fixLit 0, suppliedP = SOME 1}],
            rest = NONE, key = [], allowOtherKeys = false, aux = []
          },
          body = C.LexRef 1, span = sp0
        })
      val () = expectLintFail ("lambda_spec out-of-order init ref",
        C.Lam {
          id = 1, name = NONE,
          spec = {
            req = [],
            opt = [{var = 1, init = C.LexRef 2, suppliedP = NONE}, {var = 2, init = fixLit 0, suppliedP = NONE}],
            rest = NONE, key = [], allowOtherKeys = false, aux = []
          },
          body = C.LexRef 1, span = sp0
        })
      val () = expectLintFail ("empty Labels", C.Labels ([], fixLit 1))
      val () = expectLintFail ("duplicate Labels binding stamps",
        C.Labels ([
          (1, {id = 1, name = NONE, spec = C.simpleLambdaSpec [], body = fixLit 1, span = sp0}),
          (1, {id = 2, name = NONE, spec = C.simpleLambdaSpec [], body = fixLit 2, span = sp0})
        ], fixLit 0))
      val () = expectLintFail ("duplicate Labels lambda ids",
        C.Labels ([
          (1, {id = 5, name = NONE, spec = C.simpleLambdaSpec [], body = fixLit 1, span = sp0}),
          (2, {id = 5, name = NONE, spec = C.simpleLambdaSpec [], body = fixLit 2, span = sp0})
        ], fixLit 0))
      val () = expectLintFail ("unbound ReturnFrom block id",
        C.ReturnFrom {id = 42, value = fixLit 1, span = sp0})
      val () = expectLintFail ("duplicate nested Block id",
        C.Block {
          id = 1, name = usr "B", escapes = false, span = sp0,
          body = C.Block {id = 1, name = usr "B", escapes = false, span = sp0, body = fixLit 1}
        })
      val () = expectLintFail ("unbound Go tagbody id",
        C.Go {tagbodyId = 7, segId = 1, span = sp0})
      val () = expectLintFail ("wrong Go segment id",
        C.Tagbody {
          id = 1, escapes = false, span = sp0,
          entry = C.Go {tagbodyId = 1, segId = 999, span = sp0},
          segments = [(10, C.TagSym (usr "L"), fixLit 1)]
        })
      val () = expectLintFail ("duplicate Tagbody segment ids",
        C.Tagbody {
          id = 1, escapes = false, span = sp0,
          entry = fixLit 0,
          segments = [
            (10, C.TagSym (usr "A"), fixLit 1),
            (10, C.TagSym (usr "B"), fixLit 2)
          ]
        })
      val () = expectLintFail ("LoadTimeValue captures lexical var",
        C.Let ([(1, fixLit 5)],
          C.LoadTimeValue {id = 1, form = C.LexRef 1, readOnly = true, span = sp0}))
      val () = expectLintFail ("unknown PrimOp", prim ("no-such-prim", [fixLit 1]))
      val () = expectLintFail ("invalid PrimOp arity", prim ("cons", [fixLit 1]))
      val () = expectLintFail ("Values exceeds multipleValuesLimit",
        C.Values (List.tabulate (C.multipleValuesLimit + 1, fn _ => fixLit 0)))
      val () = expectLintFail ("surrogate CChar", C.Lit (C.CChar 0xD800))
      val () = expectLintFail ("non-positive CRat denom", C.Lit (C.CRat (z 1, z 0)))
      val () = expectLintFail ("non-real CComp part", C.Lit (C.CComp (C.CStr "x", C.CFix (z 1))))
      val () = expectLintFail ("CGraph empty nodes", C.Lit (C.CGraph {root = 0, nodes = Vector.fromList []}))
      val () = expectLintFail ("CGraph out-of-bounds idx",
        C.Lit (C.CGraph {root = 0, nodes = Vector.fromList [C.GCons (0, 5)]}))
      val () = expectLintFail ("nested CGraph inside CVec",
        C.Lit (C.CVec (Vector.fromList [C.CGraph {root = 0, nodes = Vector.fromList [C.GAtom C.CNil]}])))

      (* PostLower check: ReturnFrom inside closure with escapes=false *)
      val () = expectPostLowerFail ("ReturnFrom crosses Lam with escapes=false",
        C.Block {
          id = 1, name = usr "B", escapes = false, span = sp0,
          body = C.App (lamSimple (1, [], C.ReturnFrom {id = 1, value = fixLit 9, span = sp0}), [], sp0)
        })
      val () = expectPostLowerFail ("Go crosses UnwindProtect with escapes=false",
        C.Tagbody {
          id = 1, escapes = false, span = sp0,
          entry = C.UnwindProtect (C.Go {tagbodyId = 1, segId = 2, span = sp0}, C.Lit C.CNil, sp0),
          segments = [(2, C.TagSym (usr "DONE"), C.Lit C.CNil)]
        })
    in
      ()
    end

  (* ---- 3. ClFasl encode/decode tests ---- *)

  fun testFasl () =
    let
      val cyc = C.CGraph {root = 0, nodes = Vector.fromList [C.GCons (1, 0), C.GAtom (C.CFix (z 7))]}
      val prog : C.program = {
        package = SOME "CL-USER",
        decls = [usr "*G*"],
        init = C.Progn [
          C.LoadTimeValue {id = 10, form = prim ("+", [fixLit 40, fixLit 2]), readOnly = true, span = sp1},
          prim ("+", [fixLit 1, fixLit 2])
        ]
      }
      val faslBytes = F.encodeProgram prog
      val decodedProg = F.decodeProgram faslBytes
      val () = check ("ClFasl program round-trip", T.toString prog = T.toString decodedProg)
      val () = runExpectFix ("ClFasl decoded program executes", decodedProg, 3)
      (* integers of an odd and an even number of hexadecimal digits, and one of 20,000 bytes *)
      val ints = List.map (fn e => IntInf.+ (IntInf.pow (z 2, e), z 5)) [7, 8, 9, 12, 16, 61, 62, 63, 64, 65, 128, 160001]
      val ints = z 0 :: z 1 :: z 15 :: z 16 :: z 255 :: z 256 :: ints @ List.map IntInf.~ ints
      val intProg : C.program = {package = NONE, decls = [], init = C.Progn (List.map (fn i => C.Lit (C.CFix i)) ints)}
      val () = check ("ClFasl integers round-trip", T.toString intProg = T.toString (F.decodeProgram (F.encodeProgram intProg)))

      val macLam : C.cl_lam = {
        id = 1, name = SOME (C.FunSym (usr "MY-MAC")),
        spec = C.simpleLambdaSpec [1], body = C.LexRef 1, span = sp0
      }
      val unit1 : F.fasl_unit = {
        version = F.formatVersion,
        sourceFile = "foo.lisp",
        package = SOME "CL-USER",
        symbols = [usr "FOO", kw "BAR", {pkg = NONE, name = "UN"}],
        literals = [cyc, C.CBitVec (Vector.fromList [true, false]), C.CSFloat 3.25, C.CDFloat ~0.0, C.CRat (z 3, z 4)],
        loadTimeValues = [{id = 10, form = prim ("+", [fixLit 40, fixLit 2]), readOnly = true}],
        macros = [{name = usr "MY-MAC", core = macLam}],
        payload = F.CoreTextPayload (T.toString (T.stripSpans prog))
      }
      val bytes1 = F.encode unit1
      val dec1 = F.decode bytes1
      val () = check ("ClFasl magic header",
        Word8Vector.sub (bytes1, 0) = Word8.fromInt (Char.ord #"R") andalso
        Word8Vector.sub (bytes1, 1) = Word8.fromInt (Char.ord #"L") andalso
        Word8Vector.sub (bytes1, 2) = Word8.fromInt (Char.ord #"F") andalso
        Word8Vector.sub (bytes1, 3) = Word8.fromInt (Char.ord #"1"))
      val () = check ("ClFasl sourceFile & macros",
        #sourceFile dec1 = "foo.lisp" andalso List.length (#macros dec1) = 1 andalso List.length (#literals dec1) = 5)

      val tmpPath = OS.FileSys.tmpName ()
      val () = F.writeFile (tmpPath, unit1)
      val decFromFile = F.readFile tmpPath
      val () = OS.FileSys.remove tmpPath handle _ => ()
      val () = check ("ClFasl file round-trip", #sourceFile decFromFile = "foo.lisp")

      val badMagic = (ignore (F.decode (Word8Vector.fromList [0w65, 0w66, 0w67, 0w68, 0w0, 0w0, 0w0, 0w1])); false)
        handle F.FaslError _ => true
      val () = check ("ClFasl rejects bad magic", badMagic)

      val truncated = (ignore (F.decode (Word8Vector.tabulate (12, fn i => Word8Vector.sub (bytes1, i)))); false)
        handle F.FaslError _ => true
      val () = check ("ClFasl rejects truncated stream", truncated)

      val trailing = (ignore (F.decode (Word8Vector.concat [bytes1, Word8Vector.fromList [0w0]])); false)
        handle F.FaslError _ => true
      val () = check ("ClFasl rejects trailing bytes", trailing)

      (* B9: implausible rList / CBitVec lengths bounded against remaining bytes *)
      val hugeListFasl = Word8Vector.fromList [
        0wx52, 0wx4C, 0wx46, 0wx31, (* RLF1 *)
        0wx00, 0wx00, 0wx00, 0wx01, (* version 1 *)
        0wx00, 0wx00, 0wx00, 0wx00, (* sourceFile "" *)
        0wx00,                      (* package NONE *)
        0wx00, 0wx0F, 0wx42, 0wx40  (* symbols list len = 1,000,000 with 0 bytes left *)
      ]
      val hugeListRejected =
        (ignore (F.decode hugeListFasl); false) handle F.FaslError _ => true
      val () = check ("B9 ClFasl rejects implausible rList length", hugeListRejected)

      val hugeBitVecFasl = Word8Vector.fromList [
        0wx52, 0wx4C, 0wx46, 0wx31, (* RLF1 *)
        0wx00, 0wx00, 0wx00, 0wx01, (* version 1 *)
        0wx00, 0wx00, 0wx00, 0wx00, (* sourceFile "" *)
        0wx00,                      (* package NONE *)
        0wx00, 0wx00, 0wx00, 0wx00, (* 0 symbols *)
        0wx00, 0wx00, 0wx00, 0wx01, (* 1 literal *)
        0wx0C,                      (* tag 12 = CBitVec *)
        0wx7F, 0wxFF, 0wxFF, 0wxFF  (* len = 0x7FFFFFFF with 0 bytes left *)
      ]
      val hugeBitVecRejected =
        (ignore (F.decode hugeBitVecFasl); false) handle F.FaslError _ => true
      val () = check ("B9 ClFasl rejects implausible CBitVec length", hugeBitVecRejected)
    in
      ()
    end

  (* ---- 4. ClInterp: NIL duality, lambda-lists, BLOCK, TAGBODY, CATCH, UNWIND-PROTECT, SPECIAL/PROGV ---- *)

  fun testInterpControlAndDynamic () =
    let
      (* NIL duality *)
      val nilDuality = progOf (prim ("list", [
        prim ("symbolp", [C.Lit C.CNil]),
        prim ("listp", [C.Lit C.CNil]),
        prim ("null", [C.Lit C.CNil]),
        prim ("car", [C.Lit C.CNil]),
        prim ("cdr", [C.Lit C.CNil]),
        prim ("eq", [C.Lit C.CNil, symLit (cl "NIL")]),
        C.SpecRef (cl "NIL")
      ]))
      val () = runExpectMV ("NIL duality", nilDuality, ["(T T T NIL NIL T NIL)"])

      (* Full lambda_spec: &optional + supplied-p, &rest, &key + supplied-p + &allow-other-keys, &aux *)
      val fullSpec : C.lambda_spec = {
        req = [1],
        opt = [{var = 2, init = prim ("+", [C.LexRef 1, fixLit 10]), suppliedP = SOME 3}],
        rest = SOME 4,
        key = [{key = kw "K", var = 5, init = fixLit 100, suppliedP = SOME 6}],
        allowOtherKeys = false,
        aux = [{var = 7, init = prim ("+", [C.LexRef 1, prim ("+", [C.LexRef 2, C.LexRef 5])])}]
      }
      val lamFn = C.Lam {
        id = 1, name = SOME (C.FunSym (usr "KW-FN")), spec = fullSpec,
        body = prim ("list", [C.LexRef 1, C.LexRef 2, C.LexRef 3, C.LexRef 4, C.LexRef 5, C.LexRef 6, C.LexRef 7]),
        span = sp0
      }
      val () = runExpectMV ("lambda_spec defaults",
        progOf (C.App (lamFn, [fixLit 5], sp0)),
        ["(5 15 NIL NIL 100 NIL 120)"])
      val () = runExpectMV ("lambda_spec with :k & :allow-other-keys",
        progOf (C.App (lamFn, [fixLit 5, fixLit 20, symLit (kw "K"), fixLit 30, symLit (kw "EXTRA"), fixLit 9, symLit (kw "ALLOW-OTHER-KEYS"), C.Lit C.CT], sp0)),
        ["(5 20 T (:K 30 :EXTRA 9 :ALLOW-OTHER-KEYS T) 30 T 55)"])
      val () = runExpectUncaughtType ("lambda_spec unknown keyword -> PROGRAM-ERROR",
        progOf (C.App (lamFn, [fixLit 5, fixLit 20, symLit (kw "BOGUS"), fixLit 1], sp0)),
        "PROGRAM-ERROR")

      (* Local BLOCK / RETURN-FROM *)
      val localBlock = progOf (C.Block {
        id = 1, name = usr "B", escapes = false, span = sp0,
        body = C.Progn [
          C.ReturnFrom {id = 1, value = fixLit 42, span = sp0},
          fixLit 999
        ]
      })
      val () = runExpectFix ("local BLOCK/RETURN-FROM", localBlock, 42)

      (* Escaping BLOCK / RETURN-FROM while active *)
      val escapingBlock = progOf (C.Block {
        id = 1, name = usr "ESC", escapes = true, span = sp0,
        body = C.App (
          lamSimple (1, [10], C.App (C.LexRef 10, [], sp0)),
          [lamSimple (2, [], C.ReturnFrom {id = 1, value = fixLit 77, span = sp0})],
          sp0)
      })
      val () = runExpectFix ("escaping BLOCK/RETURN-FROM", escapingBlock, 77)

      (* Expired BLOCK extent -> CONTROL-ERROR caught by HANDLER-BIND *)
      val expiredBlock = progOf (C.Let ([(1, C.Lit C.CNil)],
        C.Progn [
          C.Block {
            id = 1, name = usr "DEAD", escapes = true, span = sp0,
            body = C.LexSet (1, lamSimple (1, [], C.ReturnFrom {id = 1, value = fixLit 1, span = sp0}))
          },
          C.Block {
            id = 2, name = usr "OUT", escapes = true, span = sp0,
            body = prim ("$handler-bind", [
              prim ("list", [
                prim ("cons", [symLit (cl "CONTROL-ERROR"),
                  lamSimple (2, [2], C.ReturnFrom {id = 2, value = fixLit 888, span = sp0})])
              ]),
              lamSimple (3, [], C.App (C.LexRef 1, [], sp0))
            ])
          }
        ]))
      val () = runExpectFix ("expired BLOCK extent signals CONTROL-ERROR", expiredBlock, 888)

      (* TAGBODY / GO: 25,000-iteration O(1) stack loop *)
      val deepTagbody = progOf (C.Let ([(1, fixLit 25000), (2, fixLit 0)],
        C.Progn [
          C.Tagbody {
            id = 1, escapes = false, span = sp0,
            entry = C.Go {tagbodyId = 1, segId = 10, span = sp0},
            segments = [
              (10, C.TagSym (usr "LOOP"),
                C.If (prim ("=", [C.LexRef 1, fixLit 0]),
                      C.Go {tagbodyId = 1, segId = 20, span = sp0},
                      C.Progn [
                        C.LexSet (2, prim ("+", [C.LexRef 2, fixLit 1])),
                        C.LexSet (1, prim ("-", [C.LexRef 1, fixLit 1])),
                        C.Go {tagbodyId = 1, segId = 10, span = sp0}
                      ])),
              (20, C.TagSym (usr "DONE"), C.Lit C.CNil)
            ]
          },
          C.LexRef 2
        ]))
      val () = runExpectFix ("TAGBODY/GO 25000 iterations", deepTagbody, 25000)

      (* Expired TAGBODY extent -> CONTROL-ERROR *)
      val expiredTagbody = progOf (C.Let ([(1, C.Lit C.CNil)],
        C.Progn [
          C.Tagbody {
            id = 1, escapes = true, span = sp0,
            entry = C.LexSet (1, lamSimple (1, [], C.Go {tagbodyId = 1, segId = 10, span = sp0})),
            segments = [(10, C.TagSym (usr "L"), C.Lit C.CNil)]
          },
          C.App (C.LexRef 1, [], sp0)
        ]))
      val () = runExpectUncaughtType ("expired TAGBODY extent -> CONTROL-ERROR", expiredTagbody, "CONTROL-ERROR")

      (* CATCH / THROW: nested same tag + MV preservation + missing tag CONTROL-ERROR *)
      val nestedCatch = progOf (C.Catch (symLit (kw "K"),
        prim ("+", [
          fixLit 10,
          C.Catch (symLit (kw "K"),
            C.Throw (symLit (kw "K"), fixLit 5, sp0),
            sp0)
        ]),
        sp0))
      val () = runExpectFix ("nested CATCH/THROW innermost wins", nestedCatch, 15)

      val missingCatch = progOf (C.Throw (symLit (kw "NO-SUCH"), fixLit 1, sp0))
      val () = runExpectUncaughtType ("missing CATCH tag -> CONTROL-ERROR", missingCatch, "CONTROL-ERROR")

      (* UNWIND-PROTECT preserves MV on normal exit and runs cleanup *)
      val unwindMV = progOf (C.Let ([(1, fixLit 0)],
        C.MVCall (
          lamSimple (1, [10, 11, 12], prim ("list", [C.LexRef 1, C.LexRef 10, C.LexRef 11, C.LexRef 12])),
          [C.UnwindProtect (
             C.Values [fixLit 1, fixLit 2, fixLit 3],
             C.LexSet (1, fixLit 99),
             sp0)],
          sp0)))
      val () = runExpectMV ("UNWIND-PROTECT preserves MV", unwindMV, ["(99 1 2 3)"])

      (* CLHS §5.2: cleanup non-local exit overrides pending THROW *)
      val clhs52Override = progOf (C.Block {
        id = 1, name = usr "B", escapes = true, span = sp0,
        body = C.Catch (symLit (kw "T"),
          C.UnwindProtect (
            C.Throw (symLit (kw "T"), fixLit 111, sp0),
            C.ReturnFrom {id = 1, value = fixLit 222, span = sp0},
            sp0),
          sp0)
      })
      val () = runExpectFix ("CLHS 5.2 UNWIND-PROTECT cleanup overrides THROW", clhs52Override, 222)

      (* SPECIAL shallow binding & PROGV unwinding *)
      val specBindAndProgv = progOf (C.Progn [
        C.SpecSet (usr "*D*", fixLit 10),
        C.Let ([(1, fixLit 0)],
          C.Progn [
            C.Catch (symLit (kw "OUT"),
              C.SpecBind ([(usr "*D*", fixLit 20), (usr "*D2*", prim ("+", [C.SpecRef (usr "*D*"), fixLit 5]))],
                C.Progn [
                  C.LexSet (1, prim ("+", [C.SpecRef (usr "*D*"), C.SpecRef (usr "*D2*")])),
                  C.Throw (symLit (kw "OUT"), C.Lit C.CNil, sp0)
                ]),
              sp0),
            C.Progv (
              prim ("list", [symLit (usr "*D*"), symLit (usr "*UNB*")]),
              prim ("list", [fixLit 50]),
              prim ("list", [
                C.LexRef 1,
                C.SpecRef (usr "*D*"),
                prim ("$boundp", [symLit (usr "*UNB*")])
              ]))
          ])
      ])
      val () = runExpectMV ("SpecBind outer-eval + unwind + Progv unbound",
        specBindAndProgv, ["(35 50 NIL)"])

      (* Verify *D* restored after Progv *)
      val vm = I.create (progOf (C.Lit C.CNil), I.defaultConfig)
      val _ = I.evalExp (vm, #init specBindAndProgv)
      val () = check ("*D* restored to 10 after unwind",
        (case I.getSpecial (vm, usr "*D*") of SOME (I.VFix k) => k = z 10 | _ => false))
      val () = check ("*UNB* remains unbound after Progv",
        not (Option.isSome (I.getSpecial (vm, usr "*UNB*"))))

      (* Cyclic CGraph materialization, EQ, and cycle-safe EQUAL *)
      val cyc2 = C.CGraph {root = 0, nodes = Vector.fromList [C.GCons (1, 0), C.GAtom (C.CFix (z 42))]}
      val cycProg = progOf (C.Let ([(1, C.Lit cyc2), (2, C.Lit cyc2)],
        prim ("list", [
          prim ("car", [C.LexRef 1]),
          prim ("eq", [C.LexRef 1, prim ("cdr", [C.LexRef 1])]),
          prim ("equal", [C.LexRef 1, C.LexRef 2])
        ])))
      val () = runExpectMV ("CGraph cyclic eq and equal", cycProg, ["(42 T T)"])

      (* Labels mutual recursion even/odd *)
      val mutualRec = progOf (C.Labels ([
        (1, {
          id = 1, name = SOME (C.FunSym (usr "MY-EVEN")), spec = C.simpleLambdaSpec [10],
          body = C.If (prim ("=", [C.LexRef 10, fixLit 0]),
                       C.Lit C.CT,
                       C.App (C.LexRef 2, [prim ("-", [C.LexRef 10, fixLit 1])], sp0)),
          span = sp0
        }),
        (2, {
          id = 2, name = SOME (C.FunSym (usr "MY-ODD")), spec = C.simpleLambdaSpec [11],
          body = C.If (prim ("=", [C.LexRef 11, fixLit 0]),
                       C.Lit C.CNil,
                       C.App (C.LexRef 1, [prim ("-", [C.LexRef 11, fixLit 1])], sp0)),
          span = sp0
        })
      ], C.App (C.LexRef 1, [fixLit 10], sp0)))
      val () = runExpectMV ("Labels mutual recursion even(10)", mutualRec, ["T"])

      (* Escaping TAGBODY/GO while active & fall-through returning NIL *)
      val escapingTagbody = progOf (C.Let ([(1, fixLit 0)],
        C.Progn [
          C.Tagbody {
            id = 1, escapes = true, span = sp0,
            entry = C.App (
              lamSimple (1, [10], C.App (C.LexRef 10, [], sp0)),
              [lamSimple (2, [], C.Go {tagbodyId = 1, segId = 20, span = sp0})],
              sp0),
            segments = [
              (10, C.TagInt (z 1), C.LexSet (1, fixLit 999)),
              (20, C.TagInt (z 2), C.LexSet (1, prim ("+", [C.LexRef 1, fixLit 5])))
            ]
          },
          C.LexRef 1
        ]))
      val () = runExpectFix ("escaping TAGBODY/GO while active", escapingTagbody, 5)
    in
      ()
    end

  (* ---- 5. Multiple values, LoadTimeValue, Conditions/Restarts, and Debug/REPL hooks ---- *)

  fun testInterpMVConditionsAndDebug () =
    let
      (* LoadTimeValue evaluated once inside loop in null lexical env *)
      val ltvProg = progOf (C.Let ([(1, fixLit 0), (2, fixLit 0)],
        C.Progn [
          C.SpecSet (usr "*LTV-CNT*", fixLit 0),
          C.Tagbody {
            id = 1, escapes = false, span = sp0,
            entry = C.Lit C.CNil,
            segments = [
              (10, C.TagSym (usr "L"),
                C.If (prim ("=", [C.LexRef 1, fixLit 5]),
                      C.Lit C.CNil,
                      C.Progn [
                        C.LexSet (2, prim ("+", [C.LexRef 2,
                          C.LoadTimeValue {
                            id = 77,
                            readOnly = true,
                            span = sp0,
                            form = C.Progn [
                              C.SpecSet (usr "*LTV-CNT*", prim ("+", [C.SpecRef (usr "*LTV-CNT*"), fixLit 1])),
                              fixLit 10
                            ]
                          }])),
                        C.LexSet (1, prim ("+", [C.LexRef 1, fixLit 1])),
                        C.Go {tagbodyId = 1, segId = 10, span = sp0}
                      ]))
            ]
          },
          prim ("list", [C.LexRef 2, C.SpecRef (usr "*LTV-CNT*")])
        ]))
      val () = runExpectMV ("LoadTimeValue memoized across loop", ltvProg, ["(50 1)"])

      (* Non-unwinding HANDLER-BIND + RESTART-BIND + SIGNAL/ERROR *)
      val condProg = progOf (C.Block {
        id = 1, name = usr "TOP", escapes = true, span = sp0,
        body = prim ("$restart-bind", [
          prim ("list", [
            prim ("list", [
              symLit (usr "USE-VAL"),
              lamSimple (1, [10], C.ReturnFrom {id = 1, value = prim ("+", [C.LexRef 10, fixLit 100]), span = sp0})
            ])
          ]),
          lamSimple (2, [],
            prim ("$handler-bind", [
              prim ("list", [
                prim ("cons", [
                  symLit (cl "DIVISION-BY-ZERO"),
                  lamSimple (3, [11],
                    prim ("$invoke-restart", [symLit (usr "USE-VAL"), fixLit 23]))
                ])
              ]),
              lamSimple (4, [], prim ("/", [fixLit 1, fixLit 0]))
            ]))
        ])
      })
      val () = runExpectFix ("HANDLER-BIND invokes RESTART-BIND on DIVISION-BY-ZERO", condProg, 123)

      (* Trace, frame stack backtrace, evalInFrame, and stepper *)
      val vm = I.create (progOf (C.Lit C.CNil), I.defaultConfig)
      val traceLines : string list ref = ref []
      val () = I.setTraceOutputHook (vm, SOME (fn ln => traceLines := ln :: !traceLines))
      val () = I.traceFun (vm, C.FunSym (usr "ADD1"))

      val btCaptured : I.frame_info list ref = ref []
      val frameEvalResult : string ref = ref ""
      val vmWithExtra = I.create (progOf (C.Lit C.CNil), {
        steps = NONE,
        debug = I.defaultDebugHooks,
        extraPrims = [
          ("snap-bt", fn _ =>
            I.PrimMV [I.VFix (z (List.length (!btCaptured)))])
        ],
        applyOpaque = NONE
      })
      val () = I.setTraceOutputHook (vmWithExtra, SOME (fn ln => traceLines := ln :: !traceLines))
      val () = I.traceFun (vmWithExtra, C.FunSym (usr "ADD1"))
      val () = I.setDebugHooks (vmWithExtra, {
        onCall = NONE,
        onReturn = NONE,
        onStep = NONE,
        onSignal = SOME (fn (_, _) =>
          let val frames = I.backtrace vmWithExtra in
            btCaptured := frames;
            case frames of
              f :: _ =>
                (case I.evalInFrame (vmWithExtra, f, prim ("+", [C.LexRef 20, fixLit 5])) of
                   I.Done [v] => frameEvalResult := I.valueToString v
                 | _ => ())
            | [] => ()
          end)
      })
      val dbgProg = C.Labels ([
        (1, {
          id = 1,
          name = SOME (C.FunSym (usr "ADD1")),
          spec = C.simpleLambdaSpec [20],
          body = C.Progn [
            prim ("$signal", [C.Lit (C.CStr "probe")]),
            prim ("+", [C.LexRef 20, fixLit 1])
          ],
          span = sp1
        })
      ], C.App (C.LexRef 1, [fixLit 41], sp1))
      val () =
        case I.evalExp (vmWithExtra, dbgProg) of
          I.Done [I.VFix k] => check ("traced ADD1 returns 42", k = z 42)
        | _ => Expect.fail "traced ADD1 failed"
      val () = check ("trace logged entry & return", List.length (!traceLines) = 2)
      val () = check ("backtrace captured ADD1 frame", not (List.null (!btCaptured)))
      val () = check ("evalInFrame saw local x=41 -> 46", !frameEvalResult = "46")

      (* Stepper test with StepInto + StepContinue *)
      val stepsSeen = ref 0
      val () = I.setStepHook (vm, SOME (fn (_, _) => (
        stepsSeen := !stepsSeen + 1;
        if !stepsSeen >= 3 then I.StepContinue else I.StepInto
      )))
      val () =
        case I.evalExp (vm, prim ("+", [fixLit 2, prim ("*", [fixLit 3, fixLit 4])])) of
          I.Done [I.VFix k] => check ("stepper continues to 14", k = z 14)
        | _ => Expect.fail "stepper eval failed"
      val () = check ("stepper fired 3 times", !stepsSeen = 3)

      (* Multiple values: 0 values, floor 2 values, MVCall, MVProg1 *)
      val () = runExpectMV ("Values 0 values", progOf (C.Values []), [])
      val () = runExpectMV ("floor 2 values", progOf (prim ("floor", [fixLit 17, fixLit 5])), ["3", "2"])
      val () = runExpectMV ("MVProg1 preserves multiple values",
        progOf (C.MVProg1 (C.Values [fixLit 7, fixLit 8], [fixLit 99])),
        ["7", "8"])

      (* Debugger hook recovery *)
      val vmDbg = I.create (progOf (C.Lit C.CNil), I.defaultConfig)
      val () = I.setDebuggerHook (vmDbg, SOME (fn (_, _, _) => SOME [I.VFix (z 777)]))
      val () =
        case I.evalExp (vmDbg, prim ("$error", [C.Lit (C.CStr "boom")])) of
          I.Done [I.VFix k] => check ("debuggerHook recovered 777", k = z 777)
        | _ => Expect.fail "debuggerHook recovery failed"

      (* (SETF sym) function names in $defun, $set-fdefinition, $fdefinition, $fboundp, $fmakunbound *)
      val setfNameLit = C.Lit (C.CCons (C.CSym (cl "SETF"), C.CCons (C.CSym (usr "BOX-VAL"), C.CNil)))
      val setfProg = progOf (C.Progn [
        prim ("$defun", [
          setfNameLit,
          lamSimple (1, [1, 2], prim ("+", [C.LexRef 1, C.LexRef 2]))
        ]),
        C.Let ([
          (10, prim ("$fboundp", [setfNameLit])),
          (11, C.App (prim ("$fdefinition", [setfNameLit]), [fixLit 10, fixLit 5], sp0)),
          (12, C.App (C.FunRef (C.FunSetf (usr "BOX-VAL")), [fixLit 20, fixLit 3], sp0))
        ],
          C.Progn [
            prim ("$set-fdefinition", [
              setfNameLit,
              lamSimple (2, [3, 4], prim ("*", [C.LexRef 3, C.LexRef 4]))
            ]),
            C.Let ([
              (13, C.App (C.FunRef (C.FunSetf (usr "BOX-VAL")), [fixLit 6, fixLit 7], sp0))
            ],
              C.Progn [
                prim ("$fmakunbound", [setfNameLit]),
                prim ("list", [
                  C.LexRef 10,
                  C.LexRef 11,
                  C.LexRef 12,
                  C.LexRef 13,
                  prim ("$fboundp", [setfNameLit])
                ])
              ])
          ])
      ])
      val () = runExpectMV ("(SETF sym) fdefinition & FunRef", setfProg, ["(T 15 23 42 NIL)"])

      (* Newly added M14 numeric, character, and string primops *)
      val m14NumericProg = progOf (prim ("list", [
        prim ("gcd", [fixLit 12, fixLit 18, fixLit 30]),
        prim ("lcm", [fixLit 4, fixLit 6, fixLit 10]),
        prim ("logbitp", [fixLit 2, fixLit 5]),
        prim ("logbitp", [fixLit 1, fixLit 5]),
        prim ("integer-length", [fixLit 15]),
        prim ("realpart", [prim ("complex", [fixLit 3, fixLit 4])]),
        prim ("imagpart", [prim ("complex", [fixLit 3, fixLit 4])]),
        prim ("abs", [prim ("complex", [fixLit 3, fixLit 4])]),
        prim ("single-float-p", [prim ("abs", [prim ("complex", [fixLit 3, fixLit 4])])]),
        prim ("floatp", [prim ("max", [fixLit 1, C.Lit (C.CDFloat 2.0)])]),
        prim ("double-float-p", [prim ("float", [fixLit 5, C.Lit (C.CDFloat 1.0)])]),
        prim ("numerator", [prim ("rational", [C.Lit (C.CDFloat 0.5)])]),
        prim ("denominator", [prim ("rationalize", [C.Lit (C.CSFloat 0.25)])]),
        prim ("sqrt", [fixLit 81]),
        prim ("expt", [fixLit 2, fixLit 10]),
        prim ("=", [prim ("exp", [fixLit 0]), C.Lit (C.CSFloat 1.0)]),
        prim ("=", [prim ("log", [fixLit 8, fixLit 2]), C.Lit (C.CSFloat 3.0)]),
        prim ("=", [prim ("sin", [fixLit 0]), C.Lit (C.CSFloat 0.0)]),
        prim ("=", [prim ("cos", [fixLit 0]), C.Lit (C.CSFloat 1.0)]),
        prim ("=", [prim ("tan", [fixLit 0]), C.Lit (C.CSFloat 0.0)])
      ]))
      val () = runExpectMV ("M14 numeric primops",
        m14NumericProg,
        ["(6 60 T NIL 4 3 4 5 T T T 1 4 9 1024 T T T T T)"])

      val m14StrProg = progOf (C.Let ([(1, prim ("make-string", [fixLit 3, C.Lit (C.CChar (Char.ord #"a"))]))],
        C.Progn [
          prim ("set-char", [C.LexRef 1, fixLit 1, C.Lit (C.CChar (Char.ord #"B"))]),
          prim ("set-svref", [C.LexRef 1, fixLit 2, C.Lit (C.CChar (Char.ord #"c"))]),
          prim ("list", [
            prim ("eq", [C.LexRef 1, C.LexRef 1]),
            prim ("char=", [C.Lit (C.CChar (Char.ord #"A")), prim ("char-upcase", [C.Lit (C.CChar (Char.ord #"a"))])]),
            prim ("char<", [C.Lit (C.CChar (Char.ord #"a")), C.Lit (C.CChar (Char.ord #"b"))]),
            prim ("char-downcase", [C.Lit (C.CChar (Char.ord #"Z"))]),
            prim ("string=", [C.LexRef 1, C.Lit (C.CStr "aBc")]),
            prim ("string-equal", [C.LexRef 1, C.Lit (C.CStr "AbC")]),
            prim ("string-upcase", [C.LexRef 1]),
            prim ("string-downcase", [C.LexRef 1])
          ])
        ]))
      val () = runExpectMV ("M14 char & string primops + VStr eq",
        m14StrProg,
        ["(T T T #\\z T T \"ABC\" \"abc\")"])

      (* ClInterp symbol function designators in applyVal (funcall/apply) *)
      val symFuncallProg = progOf (C.Progn [
        prim ("$defun", [symLit (usr "CI-SYM-ADD"),
          lamSimple (201, [1, 2], prim ("+", [C.LexRef 1, C.LexRef 2]))]),
        prim ("list", [
          prim ("funcall", [symLit (usr "CI-SYM-ADD"), fixLit 19, fixLit 23]),
          prim ("apply", [symLit (usr "CI-SYM-ADD"), prim ("list", [fixLit 10, fixLit 32])])
        ])
      ])
      val () = runExpectMV ("ClInterp funcall/apply symbol designator", symFuncallProg, ["(42 42)"])

      val undefFuncallProg = progOf (prim ("funcall", [symLit (usr "CI-MISSING-FN"), fixLit 1]))
      val undefRes =
        case I.runProgram (undefFuncallProg, I.defaultConfig) of
          I.Uncaught (I.VCondition {condType, ...}) => #name condType = "UNDEFINED-FUNCTION"
        | _ => false
      val () = check ("ClInterp funcall unbound symbol signals UNDEFINED-FUNCTION", undefRes)

      (* ClInterp %eval-load without eval raises FILE-ERROR with non-NIL PATHNAME *)
      val noEvalLoadProg = progOf (prim ("%eval-load", [C.PrimOp ("vector", [C.Lit (C.CPath "/tmp/nope.lisp"), C.Lit C.CNil, C.Lit C.CNil], sp0)]))
      val noEvalLoadErr =
        case I.runProgram (noEvalLoadProg, I.defaultConfig) of
          I.Uncaught (I.VCondition {condType, slots, ...}) =>
            #name condType = "FILE-ERROR" andalso
            (case List.find (fn (k, _) => k = "PATHNAME") slots of
               SOME (_, I.VPath "/tmp/nope.lisp") => true
             | _ => false)
        | _ => false
      val () = check ("ClInterp %eval-load without eval preserves PATHNAME on FILE-ERROR", noEvalLoadErr)

      (* ClInterp %eval-load WITH eval loads forms and restores *PACKAGE* *)
      val tmpLoadPath = "/tmp/cl_core_test_load_" ^ (SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())) handle _ => "0") ^ ".lisp"
      val () =
        let
          val os = TextIO.openOut tmpLoadPath
          val () = TextIO.output (os, "(in-package \"KEYWORD\")\n:FIRST\n42\n")
          val () = TextIO.closeOut os
        in
          ()
        end
      val seenForms : I.value list ref = ref []
      val evalHookCfg : I.config = {
        steps = NONE,
        debug = I.defaultDebugHooks,
        extraPrims = [("eval", fn [v] => (seenForms := v :: !seenForms; I.PrimMV [I.VFix (z 99)])
                              | _ => I.PrimMV [I.VNil])],
        applyOpaque = NONE
      }
      val loadWithEvalProg = progOf (
        C.SpecBind ([(cl "*PACKAGE*", C.Lit (C.CStr "COMMON-LISP-USER"))],
          prim ("list", [
            prim ("%eval-load", [C.PrimOp ("vector", [C.Lit (C.CPath tmpLoadPath), C.Lit C.CNil, C.Lit C.CNil], sp0)]),
            C.SpecRef (cl "*PACKAGE*")
          ])))
      val loadWithEvalOk =
        (case I.runProgram (loadWithEvalProg, evalHookCfg) of
           I.Done [I.VCons {car = ref loadRet, cdr = ref (I.VCons {car = ref pkgAfter, ...}), ...}] =>
             I.valueToString loadRet = "T" andalso
             I.valueToString pkgAfter = "\"COMMON-LISP-USER\"" andalso
             List.length (!seenForms) = 3
         | _ => false)
        handle _ => false
      val () = (OS.FileSys.remove tmpLoadPath handle _ => ())
      val () = check ("ClInterp %eval-load with eval evaluates 3 forms & restores *PACKAGE*", loadWithEvalOk)

      (* Nested runWithContext (evalExp/evalWithEnv/loadProgram) unwinds outer active BLOCK instead of turning into CONTROL-ERROR *)
      val unwindVmRef : I.vm option ref = ref NONE
      val unwindProg = progOf (C.Block {
        id = 777, name = usr "OUTER-BLK", escapes = true, span = sp0,
        body = prim ("unwind-inner", [lamSimple (301, [], C.ReturnFrom {id = 777, value = fixLit 42, span = sp0})])
      })
      val unwindCfg : I.config = {
        steps = NONE,
        debug = I.defaultDebugHooks,
        extraPrims = [("unwind-inner", fn [fnV] =>
          (case !unwindVmRef of
             SOME v =>
               (case I.evalWithEnv (v, [(900, fnV)], C.App (C.LexRef 900, [], sp0)) of
                  I.Done vs => I.PrimMV vs
                | I.Uncaught c => I.PrimSignal c
                | I.StepLimit => I.PrimMV [I.VNil])
           | NONE => I.PrimMV [I.VNil])
          | _ => I.PrimMV [I.VNil])],
        applyOpaque = NONE
      }
      val unwindVm = I.create (unwindProg, unwindCfg)
      val () = unwindVmRef := SOME unwindVm
      val unwindOk =
        case I.run unwindVm of
          I.Done [I.VFix k] => k = z 42
        | _ => false
      val () = check ("ClInterp nested evalExp unwinds outer BLOCK cleanly", unwindOk)

      (* ClInterp read-from-string deep cycle preserves #1= self-reference EQ *)
      val prefixStr = String.concat (List.tabulate (75, fn i => Int.toString i ^ " "))
      val deepCycleSrc = "(" ^ prefixStr ^ ". #1=(A B C . #1#))"
      val deepProg = progOf (
        C.Let ([(401, prim ("read-from-string", [C.Lit (C.CStr deepCycleSrc)]))],
          let
            fun nthCdr 0 e = e
              | nthCdr k e = prim ("cdr", [nthCdr (k - 1) e])
            val n75 = nthCdr 75 (C.LexRef 401)
            val n78 = nthCdr 78 (C.LexRef 401)
          in
            prim ("list", [
              prim ("eq", [n75, n78]),
              prim ("car", [n75]),
              prim ("car", [prim ("cdr", [n75])]),
              prim ("car", [prim ("cdr", [prim ("cdr", [n75])])])
            ])
          end))
      val () = runExpectMV ("ClInterp read-from-string deep #1= cycle EQ",
        deepProg, ["(T COMMON-LISP-USER::A COMMON-LISP-USER::B COMMON-LISP-USER::C)"])

      (* B2: ClInterp iReadCharFd rejects overlong UTF-8, surrogates, >U+10FFFF *)
      val b2Path = OS.FileSys.tmpName ()
      val () =
        let
          val os = BinIO.openOut b2Path
          val badBytes = Word8Vector.fromList
            [0wxC0, 0wxAF, 0wxED, 0wxA0, 0wx80, 0wxF4, 0wx90, 0wx80, 0wx80, 0wxE2, 0wx41]
        in
          (BinIO.output (os, badBytes); BinIO.closeOut os)
          handle e => (BinIO.closeOut os handle _ => (); raise e)
        end
      val b2Prog = progOf (C.Let ([(410,
        prim ("$stream-open", [
          C.Lit (C.CStr b2Path),
          symLit (kw "INPUT"),
          fixLit 8,
          C.Lit C.CNil,
          C.Lit C.CT,
          symLit (kw "ERROR"),
          symLit (kw "ERROR"),
          symLit (kw "UTF-8")
        ]))],
        let
          fun loopExp () = C.Tagbody {
            id = 411, escapes = false, span = sp0,
            entry = C.Progn [],
            segments = [(1, C.TagSym (usr "RD"),
              C.Let ([(412, prim ("$stream-read-char", [C.LexRef 410, C.Lit C.CNil, C.Lit C.CNil, C.Lit C.CNil]))],
                C.If (C.LexRef 412,
                  C.Progn [
                    C.LexSet (413, prim ("cons", [prim ("char-code", [C.LexRef 412]), C.LexRef 413])),
                    C.Go {tagbodyId = 411, segId = 1, span = sp0}
                  ],
                  C.Lit C.CNil)))]
          }
        in
          C.Let ([(413, C.Lit C.CNil)],
            C.Progn [
              loopExp (),
              prim ("$stream-close", [C.LexRef 410, C.Lit C.CNil]),
              prim ("reverse", [C.LexRef 413])
            ])
        end))
      val b2Ok =
        (case I.runProgram (b2Prog, I.defaultConfig) of
           I.Done [v] =>
             let
               fun toInts I.VNil = []
                 | toInts (I.VCons {car = ref (I.VFix n), cdr, ...}) = IntInf.toInt n :: toInts (!cdr)
                 | toInts _ = [~1]
               val xs = toInts v
             in
               not (List.null xs)
               andalso List.last xs = 65
               andalso List.all (fn c => c = Utf8.replacement) (List.take (xs, List.length xs - 1))
             end
         | _ => false)
        handle _ => false
      val () = (OS.FileSys.remove b2Path handle _ => ())
      val () = check ("B2 ClInterp read-char rejects invalid UTF-8 and preserves trailing ASCII", b2Ok)

      (* B12: DIRECTORY ** glob ignores symlink directory cycles *)
      val b12Root = OS.FileSys.tmpName () ^ "_b12_dir"
      val () = (OS.FileSys.remove b12Root handle _ => ())
      val () = OS.FileSys.mkDir b12Root
      val b12Sub = OS.Path.joinDirFile {dir = b12Root, file = "sub"}
      val () = OS.FileSys.mkDir b12Sub
      val b12File = OS.Path.joinDirFile {dir = b12Sub, file = "ok.lisp"}
      val () =
        let val os = TextIO.openOut b12File in
          (TextIO.output (os, "42\n"); TextIO.closeOut os)
          handle e => (TextIO.closeOut os handle _ => (); raise e)
        end
      val b12Link = OS.Path.joinDirFile {dir = b12Sub, file = "cycle"}
      val () = Posix.FileSys.symlink {old = "..", new = b12Link}
      val b12Prog = progOf (prim ("directory", [C.Lit (C.CPath (b12Root ^ "/**/*.lisp"))]))
      val b12Ok =
        (case I.runProgram (b12Prog, I.defaultConfig) of
           I.Done [I.VCons {car = ref (I.VPath p), cdr = ref I.VNil, ...}] =>
             String.isSuffix "/sub/ok.lisp" p
         | _ => false)
        handle _ => false
      val () = (OS.FileSys.remove b12Link handle _ => ())
      val () = (OS.FileSys.remove b12File handle _ => ())
      val () = (OS.FileSys.rmDir b12Sub handle _ => ())
      val () = (OS.FileSys.rmDir b12Root handle _ => ())
      val () = check ("B12 ClInterp DIRECTORY ** skips symlink cycles", b12Ok)
    in
      ()
    end

  val tests =
    Test.describe "cl/unit/core" [
      Test.it "core-and-text-roundtrip" testCoreAndTextRoundTrip,
      Test.it "core-lint-fault-injection" testLintMutants,
      Test.it "fasl-rlf1-roundtrip" testFasl,
      Test.it "interp-control-dynamic-lambda-lists" testInterpControlAndDynamic,
      Test.it "interp-mv-ltv-conditions-debug" testInterpMVConditionsAndDebug
    ]
end

structure ClCoreMain = Main (struct val name = "cl/unit/core" val tests = ClCoreTest.tests end)
val () = ClCoreMain.main ()

(* libraries: test/unit collections unicode rational math/float random *)
(* Unit tests for Milestone M6: ScmCore, ScmLetrec, ScmAssignConv,
   ScmCoreText, ScmCoreLint, and ScmInterp (docs/plans/language/scheme.md). *)
structure ScmCoreTest =
struct
  structure C = ScmCore
  structure L = ScmLetrec
  structure A = ScmAssignConv
  structure T = ScmCoreText
  structure V = ScmCoreLint
  structure I = ScmInterp

  val check = Expect.that

  val sp0 = C.noSpan
  val sp1 : C.span = {file = "test.scm", line = 12, col = 4}
  val libUser : C.lib_ref = {libPath = ["user"], name = "main"}
  val libBase : C.lib_ref = {libPath = ["scheme", "base"], name = "+"}

  fun z n = IntInf.fromInt n

  fun progOf (e : C.core_exp) : C.program = {globals = [], init = e}

  fun roundTripCheck (label : string, prog : C.program) : C.program =
    let
      val () = V.check prog
      val txt1 = T.show prog
      val prog2 = T.parse txt1
      val txt2 = T.show prog2
      val () = check (label ^ " round-trip text identical", txt1 = txt2)
      val () = V.check prog2
    in
      prog2
    end

  fun runExpectInt (label : string, prog : C.program, expected : int) : unit =
    case I.runProgram (prog, I.defaultConfig) of
      I.Done (I.VInt k) =>
        check (label ^ " = " ^ Int.toString expected, k = z expected)
    | I.Done other =>
        Expect.fail (label ^ ": expected int " ^ Int.toString expected ^ ", got " ^ I.valueToString other)
    | I.Uncaught ex =>
        Expect.fail (label ^ ": uncaught exception " ^ I.valueToString ex)
    | I.StepLimit =>
        Expect.fail (label ^ ": unexpected StepLimit")

  fun runExpectBool (label : string, prog : C.program, expected : bool) : unit =
    case I.runProgram (prog, I.defaultConfig) of
      I.Done (I.VBool b) => check (label, b = expected)
    | other =>
        Expect.fail (label ^ ": expected bool, got " ^
                     (case other of I.Done v => I.valueToString v
                                  | I.Uncaught e => "Uncaught " ^ I.valueToString e
                                  | I.StepLimit => "StepLimit"))

  fun runExpectStr (label : string, prog : C.program, expected : string) : unit =
    case I.runProgram (prog, I.defaultConfig) of
      I.Done (v as I.VStr (arr, _)) =>
        let val got = Utf8.implode (Array.foldr op:: [] arr) in
          check (label ^ " (" ^ got ^ " = " ^ expected ^ ")", got = expected)
        end
    | other =>
        Expect.fail (label ^ ": expected string " ^ expected ^ ", got " ^
                     (case other of I.Done v => I.valueToString v
                                  | I.Uncaught e => "Uncaught " ^ I.valueToString e
                                  | I.StepLimit => "StepLimit"))

  (* ---- 1. ScmCore & ScmCoreText round-trips ---- *)

  fun testCoreAndTextRoundTrip () =
    let
      val () = check ("arityAccepts Fixed", C.arityAccepts (C.Fixed 2, 2) andalso not (C.arityAccepts (C.Fixed 2, 3)))
      val () = check ("arityAccepts AtLeast", C.arityAccepts (C.AtLeast 1, 1) andalso C.arityAccepts (C.AtLeast 1, 5) andalso not (C.arityAccepts (C.AtLeast 1, 0)))
      val () = check ("arityParamCount", C.arityParamCount (C.Fixed 2) = 2 andalso C.arityParamCount (C.AtLeast 2) = 3)
      val () = check ("formatSpan", C.formatSpan sp0 = "<unknown>" andalso C.formatSpan sp1 = "test.scm:12:4")
      val () = check ("primOpAccepts", C.primOpAccepts ("cons", 2) andalso not (C.primOpAccepts ("cons", 1)))

      (* Cyclic datum graph #0=(1 . #0#) and shared vector *)
      val cycGraph = C.CGraph {
        root = 0,
        nodes = Vector.fromList [
          C.GPair (1, 0),
          C.GAtom (C.CInt (z 1))
        ]
      }
      val bv = Word8Vector.fromList [0w0, 0w127, 0w255]
      val bigInt = IntInf.pow (z 2, 80) + z 12345
      val allConsts : C.const_datum list = [
        C.CNull,
        C.CBool true,
        C.CBool false,
        C.CVoid,
        C.CEof,
        C.CChar 0x03BB, (* Greek lambda *)
        C.CSym "foo-bar\n\"baz\"",
        C.CStr "caf\195\169\t\001",
        C.CBytes bv,
        C.CInt (z ~42),
        C.CInt bigInt,
        C.CRat (z ~7, z 3),
        C.CFlo 0.0,
        C.CFlo ~0.0,
        C.CFlo (1.0 / 3.0),
        C.CFlo Real.posInf,
        C.CFlo Real.negInf,
        C.CFlo (Real.posInf - Real.posInf),
        C.CComp (C.CRat (z 1, z 2), C.CInt (z ~3)),
        C.CComp (C.CFlo 1.5, C.CFlo ~0.0),
        C.CPair (C.CSym "a", C.CNull),
        C.CVec (Vector.fromList [C.CInt (z 1), C.CBool true])
      ]

      val richExp : C.core_exp =
        C.Begin [
          C.Lit cycGraph,
          C.SetGlobal (libUser, 0, C.Lit (C.CVec (Vector.fromList allConsts))),
          C.Let ([(1, C.Lit (C.CInt (z 10)))],
            C.Begin [
              C.SetVar (1, C.PrimOp ("+", [C.Var 1, C.Lit (C.CInt (z 5))], sp1)),
              C.LetrecStar ([(2, C.Lam {
                id = 1,
                name = SOME "f",
                span = sp1,
                clauses = [
                  (C.Fixed 1, [3], C.If (C.PrimOp ("=", [C.Var 3, C.Lit (C.CInt (z 0))], sp0),
                                         C.Var 1,
                                         C.App (C.Var 2, [C.PrimOp ("-", [C.Var 3, C.Lit (C.CInt (z 1))], sp0)], sp1))),
                  (C.AtLeast 1, [4, 5], C.App (C.Global (libBase, 0), [C.Var 4, C.PrimOp ("length", [C.Var 5], sp0)], sp0))
                ]
              })],
                C.Begin [
                  C.CallCC (C.Lam {id = 2, name = NONE, span = sp0, clauses = [(C.Fixed 1, [6], C.App (C.Var 6, [C.Lit (C.CInt (z 7))], sp0))]}, sp1),
                  C.CallWithValues (
                    C.Lam {id = 3, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.Values [C.Lit (C.CInt (z 1)), C.Lit (C.CInt (z 2))])]},
                    C.Lam {id = 4, name = NONE, span = sp0, clauses = [(C.Fixed 2, [7, 8], C.PrimOp ("+", [C.Var 7, C.Var 8], sp0))]},
                    sp1),
                  C.DynamicWind (
                    C.Lam {id = 5, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.Lit C.CVoid)]},
                    C.Lam {id = 6, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.Global (libUser, 0))]},
                    C.Lam {id = 7, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.Lit C.CVoid)]},
                    sp1),
                  C.WithExnHandler (
                    C.Lam {id = 8, name = NONE, span = sp0, clauses = [(C.Fixed 1, [9], C.Var 9)]},
                    C.Lam {id = 9, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.RaiseContinuable (C.Lit (C.CSym "ok"), sp0))]},
                    sp1),
                  C.If (C.Lit (C.CBool false),
                        C.Raise (C.Lit (C.CSym "err"), sp1),
                        C.App (C.Var 2, [C.Lit (C.CInt (z 3))], sp1))
                ])
            ])
        ]

      val richProg : C.program = {
        globals = [(libUser, 0, "consts"), (libBase, 0, "+")],
        init = richExp
      }
      val parsed = roundTripCheck ("rich program", richProg)

      (* Verify special float invariants survived show -> parse *)
      val negZeroParsed = T.parseConst (T.showConst (C.CFlo ~0.0))
      val () =
        case negZeroParsed of
          C.CFlo r => check ("-0.0 preserves signBit", Real.== (r, 0.0) andalso Real.signBit r)
        | _ => Expect.fail "expected CFlo for -0.0"

      val nanParsed = T.parseConst (T.showConst (C.CFlo (Real.posInf - Real.posInf)))
      val () =
        case nanParsed of
          C.CFlo r => check ("+nan.0 preserves isNan", Real.isNan r)
        | _ => Expect.fail "expected CFlo for +nan.0"

      val thirdOrig = 1.0 / 3.0
      val thirdParsed = T.parseConst (T.showConst (C.CFlo thirdOrig))
      val () =
        case thirdParsed of
          C.CFlo r => check ("1/3 exact float bit-roundtrip", Real.== (r, thirdOrig))
        | _ => Expect.fail "expected CFlo for 1/3"

      (* ParseError checks *)
      fun expectParseErr (lbl, s) =
        Expect.raises (lbl, fn T.ParseError _ => true | _ => false, fn () => T.parse s)
      val () = expectParseErr ("empty input", "   ; comment\n")
      val () = expectParseErr ("unterminated list", "(program () (lit 1")
      val () = expectParseErr ("unterminated string", "(program () (lit (str \"abc)))")
      val () = expectParseErr ("trailing tokens", "(program () (lit null)) extra")
      val () = expectParseErr ("bad core form", "(program () (unknown-op 1))")
      val () = expectParseErr ("bad byte", "(program () (lit (bytes 256)))")
      val () = ignore parsed
    in
      ()
    end

  (* ---- 2. ScmCoreLint & fault-injection mutants ---- *)

  fun testLintFaults () =
    let
      fun expectLint (lbl : string, ph : V.phase, p : C.program) : unit =
        Expect.raises ("lint rejects " ^ lbl, fn V.LintError _ => true | _ => false,
                       fn () => V.checkPhase ph p)

      (* 1. Unbound Var *)
      val () = expectLint ("unbound Var", V.Raw, progOf (C.Var 99))
      (* 2. Unbound SetVar *)
      val () = expectLint ("unbound SetVar", V.Raw, progOf (C.SetVar (99, C.Lit C.CNull)))
      (* 3. Duplicate Lam parameter stamp *)
      val () = expectLint ("duplicate Lam param", V.Raw,
        progOf (C.Lam {id = 0, name = NONE, span = sp0,
                       clauses = [(C.Fixed 2, [1, 1], C.Var 1)]}))
      (* 4. Lam arity/param mismatch *)
      val () = expectLint ("Lam Fixed mismatch", V.Raw,
        progOf (C.Lam {id = 0, name = NONE, span = sp0,
                       clauses = [(C.Fixed 2, [1], C.Var 1)]}))
      val () = expectLint ("Lam AtLeast mismatch", V.Raw,
        progOf (C.Lam {id = 0, name = NONE, span = sp0,
                       clauses = [(C.AtLeast 1, [1], C.Var 1)]}))
      (* 5. Negative Lam id *)
      val () = expectLint ("negative Lam id", V.Raw,
        progOf (C.Lam {id = ~1, name = NONE, span = sp0,
                       clauses = [(C.Fixed 0, [], C.Lit C.CVoid)]}))
      (* 6. Unknown PrimOp *)
      val () = expectLint ("unknown PrimOp", V.Raw,
        progOf (C.PrimOp ("not-a-real-prim", [], sp0)))
      (* 7. Invalid PrimOp arity *)
      val () = expectLint ("PrimOp wrong arity", V.Raw,
        progOf (C.PrimOp ("cons", [C.Lit C.CNull], sp0)))
      (* 8. Undeclared Global / SetGlobal *)
      val () = expectLint ("undeclared Global", V.Raw,
        progOf (C.Global (libUser, 0)))
      val () = expectLint ("undeclared SetGlobal", V.Raw,
        progOf (C.SetGlobal (libUser, 0, C.Lit C.CVoid)))
      (* 9. Duplicate global slot *)
      val () = expectLint ("duplicate global slot", V.Raw,
        {globals = [(libUser, 0, "a"), (libUser, 0, "b")], init = C.Lit C.CVoid})
      (* 10. Invalid CChar surrogate *)
      val () = expectLint ("surrogate CChar", V.Raw,
        progOf (C.Lit (C.CChar 0xD800)))
      (* 11. Invalid CRat zero denominator *)
      val () = expectLint ("zero CRat denom", V.Raw,
        progOf (C.Lit (C.CRat (z 1, z 0))))
      (* 12. Out-of-bounds CGraph *)
      val () = expectLint ("CGraph out of bounds", V.Raw,
        progOf (C.Lit (C.CGraph {root = 0, nodes = Vector.fromList [C.GPair (0, 5)]})))
      (* 13. Duplicate Let binder *)
      val () = expectLint ("Let duplicate binder", V.Raw,
        progOf (C.Let ([(1, C.Lit (C.CInt (z 1))), (1, C.Lit (C.CInt (z 2)))], C.Var 1)))
      (* 14. PostLetrec rejects non-Lam in LetrecStar *)
      val () = expectLint ("PostLetrec non-Lam", V.PostLetrec,
        progOf (C.LetrecStar ([(1, C.Lit (C.CInt (z 1)))], C.Var 1)))
      (* 15. PostAssignConv rejects SetVar *)
      val () = expectLint ("PostAssignConv SetVar", V.PostAssignConv,
        progOf (C.Let ([(1, C.Lit (C.CInt (z 1)))], C.SetVar (1, C.Lit (C.CInt (z 2))))))
    in
      ()
    end

  (* ---- 3. ScmLetrec (Waddell-Sarkar-Dybvig 2005) ---- *)

  fun testLetrecFixer () =
    let
      (* Mixed letrec*:
         1 = pure unreferenced
         2 = simple constant 10
         3 = simple (+ v2 5) -> 15
         4 = mutually recursive even? (Lambda)
         5 = mutually recursive odd? (Lambda)
         6 = mutated counter (Complex via SetVar)
         body: (begin (set! 6 (+ 6 1)) (+ 3 (if (even? 6) 100 0))) *)
      val mixedBindings : (int * C.core_exp) list = [
        (1, C.PrimOp ("+", [C.Lit (C.CInt (z 1)), C.Lit (C.CInt (z 2))], sp0)),
        (2, C.Lit (C.CInt (z 10))),
        (3, C.PrimOp ("+", [C.Var 2, C.Lit (C.CInt (z 5))], sp0)),
        (4, C.Lam {id = 1, name = SOME "even?", span = sp0,
                   clauses = [(C.Fixed 1, [10],
                     C.If (C.PrimOp ("=", [C.Var 10, C.Lit (C.CInt (z 0))], sp0),
                           C.Lit (C.CBool true),
                           C.App (C.Var 5, [C.PrimOp ("-", [C.Var 10, C.Lit (C.CInt (z 1))], sp0)], sp0)))]}),
        (5, C.Lam {id = 2, name = SOME "odd?", span = sp0,
                   clauses = [(C.Fixed 1, [11],
                     C.If (C.PrimOp ("=", [C.Var 11, C.Lit (C.CInt (z 0))], sp0),
                           C.Lit (C.CBool false),
                           C.App (C.Var 4, [C.PrimOp ("-", [C.Var 11, C.Lit (C.CInt (z 1))], sp0)], sp0)))]}),
        (6, C.Lit (C.CInt (z 3)))
      ]
      val mixedBody =
        C.Begin [
          C.SetVar (6, C.PrimOp ("+", [C.Var 6, C.Lit (C.CInt (z 1))], sp0)),
          C.PrimOp ("+", [
            C.Var 3,
            C.If (C.App (C.Var 4, [C.Var 6], sp0),
                  C.Lit (C.CInt (z 100)),
                  C.Lit (C.CInt (z 0)))
          ], sp0)
        ]
      val cls = L.classify (mixedBindings, mixedBody)
      val () = check ("classify v1 Unreferenced", cls = [
        (1, L.Unreferenced), (2, L.Simple), (3, L.Simple),
        (4, L.Lambda), (5, L.Lambda), (6, L.Complex)
      ])

      val rawProg = progOf (C.LetrecStar (mixedBindings, mixedBody))
      val fixedProg = L.fixProgram rawProg
      val () = V.checkPhase V.PostLetrec fixedProg
      val convProg = A.convertProgram fixedProg
      val () = V.checkPhase V.PostLower convProg
      val _ = roundTripCheck ("post-lower fixed program", convProg)

      (* 15 + 100 = 115 across all three stages *)
      val () = runExpectInt ("letrec* raw", rawProg, 115)
      val () = runExpectInt ("letrec* fixed", fixedProg, 115)
      val () = runExpectInt ("letrec* converted", convProg, 115)

      (* Forward reference before init must raise <uninitialized> *)
      val fwdProg = progOf (
        C.LetrecStar ([
          (1, C.PrimOp ("+", [C.Var 2, C.Lit (C.CInt (z 1))], sp0)),
          (2, C.Lit (C.CInt (z 5)))
        ], C.Var 1)
      )
      val fwdCls = L.classify ([(1, C.PrimOp ("+", [C.Var 2, C.Lit (C.CInt (z 1))], sp0)), (2, C.Lit (C.CInt (z 5)))], C.Var 1)
      val () = check ("forward ref promotes target to Complex",
                      fwdCls = [(1, L.Unreferenced), (2, L.Complex)] orelse
                      fwdCls = [(1, L.Simple), (2, L.Complex)])
      val fwdConv = A.convertProgram (L.fixProgram fwdProg)
      val () = V.checkPhase V.PostLower fwdConv
      val () =
        case I.runProgram (fwdConv, I.defaultConfig) of
          I.Uncaught _ => ()
        | other => Expect.fail ("expected Uncaught uninitialized error, got " ^
                                (case other of I.Done v => I.valueToString v | _ => "StepLimit"))

      (* Cyclic Lambda + non-Lam pair: (letrec* ((f (lambda () y)) (y (cons f '()))) ((car y))) *)
      val cycLamProg = progOf (
        C.LetrecStar ([
          (1, C.Lam {id = 10, name = NONE, span = sp0,
                     clauses = [(C.Fixed 0, [], C.Var 2)]}),
          (2, C.PrimOp ("cons", [C.Var 1, C.Lit C.CNull], sp0))
        ], C.PrimOp ("pair?", [C.App (C.PrimOp ("car", [C.Var 2], sp0), [], sp0)], sp0))
      )
      val cycConv = A.convertProgram (L.fixProgram cycLamProg)
      val () = V.checkPhase V.PostLower cycConv
      val () = runExpectBool ("cyclic lambda + non-lam", cycConv, true)

      (* Impure unreferenced binding must preserve side effect *)
      val effProg : C.program = {
        globals = [(libUser, 0, "g")],
        init = C.Begin [
          C.SetGlobal (libUser, 0, C.Lit (C.CInt (z 0))),
          C.LetrecStar ([
            (1, C.SetGlobal (libUser, 0, C.Lit (C.CInt (z 77))))
          ], C.Global (libUser, 0))
        ]
      }
      val effFixed = A.convertProgram (L.fixProgram effProg)
      val () = V.checkPhase V.PostLower effFixed
      val () = runExpectInt ("impure unreferenced effect preserved", effFixed, 77)
    in
      ()
    end

  (* ---- 4. ScmAssignConv ---- *)

  fun testAssignConv () =
    let
      (* Counter closure mutating formal parameter x=1 while keeping y=2 immutable:
         (let ((y 10))
           (let ((make-ctr (lambda (x) (lambda () (begin (set! x (+ x 1)) (+ x y))))))
             (let ((c (make-ctr 5)))
               (+ (c) (c)))))  -> (6+10) + (7+10) = 33 *)
      val exp =
        C.Let ([(2, C.Lit (C.CInt (z 10)))],
          C.Let ([(3, C.Lam {id = 1, name = SOME "make-ctr", span = sp0,
                             clauses = [(C.Fixed 1, [1],
                               C.Lam {id = 2, name = SOME "inc", span = sp0,
                                      clauses = [(C.Fixed 0, [],
                                        C.Begin [
                                          C.SetVar (1, C.PrimOp ("+", [C.Var 1, C.Lit (C.CInt (z 1))], sp0)),
                                          C.PrimOp ("+", [C.Var 1, C.Var 2], sp0)
                                        ])]})]})],
            C.Let ([(4, C.App (C.Var 3, [C.Lit (C.CInt (z 5))], sp0))],
              C.PrimOp ("+", [C.App (C.Var 4, [], sp0), C.App (C.Var 4, [], sp0)], sp0))))

      val av = A.assignedVars exp
      val () = check ("only x=1 is assigned", IntSet.toList av = [1])
      val conv = A.convertExp exp
      val () = V.checkExpPhase V.PostAssignConv conv
      val txt = T.showExp conv
      val () = check ("no SetVar left", IntSet.isEmpty (A.assignedVars conv))
      (* y=2 should not be boxed: only one $box in text *)
      val () = check ("$box present for x", String.isSubstring "$box" txt)
      val () = runExpectInt ("raw counter closure", progOf exp, 33)
      val () = runExpectInt ("assign-conv counter closure", progOf conv, 33)
    in
      ()
    end

  (* ---- 5. ScmInterp: tak, TCO 100k, call/cc yin-yang, dynamic-wind, values, exceptions, budget, ring ---- *)

  fun testInterpTakAndTco () =
    let
      (* (letrec* ((tak (lambda (x y z) (if (< y x) (tak (tak (- x 1) y z) (tak (- y 1) z x) (tak (- z 1) x y)) z)))) (tak 18 12 6)) => 7 *)
      val takProg = progOf (
        C.LetrecStar ([
          (1, C.Lam {
            id = 1, name = SOME "tak", span = sp0,
            clauses = [(C.Fixed 3, [2, 3, 4],
              C.If (C.PrimOp ("<", [C.Var 3, C.Var 2], sp0),
                    C.App (C.Var 1, [
                      C.App (C.Var 1, [C.PrimOp ("-", [C.Var 2, C.Lit (C.CInt (z 1))], sp0), C.Var 3, C.Var 4], sp0),
                      C.App (C.Var 1, [C.PrimOp ("-", [C.Var 3, C.Lit (C.CInt (z 1))], sp0), C.Var 4, C.Var 2], sp0),
                      C.App (C.Var 1, [C.PrimOp ("-", [C.Var 4, C.Lit (C.CInt (z 1))], sp0), C.Var 2, C.Var 3], sp0)
                    ], sp0),
                    C.Var 4))]
          })
        ], C.App (C.Var 1, [C.Lit (C.CInt (z 18)), C.Lit (C.CInt (z 12)), C.Lit (C.CInt (z 6))], sp0))
      )
      val takConv = A.convertProgram (L.fixProgram takProg)
      val () = V.checkPhase V.PostLower takConv
      val () = runExpectInt ("tak(18, 12, 6)", takConv, 7)

      (* 100,000-iteration tail-recursive sum loop: (loop 100000 0) = 5000050000 *)
      val tcoProg = progOf (
        C.LetrecStar ([
          (1, C.Lam {
            id = 1, name = SOME "loop", span = sp1,
            clauses = [(C.Fixed 2, [2, 3],
              C.If (C.PrimOp ("=", [C.Var 2, C.Lit (C.CInt (z 0))], sp0),
                    C.Var 3,
                    C.App (C.Var 1, [
                      C.PrimOp ("-", [C.Var 2, C.Lit (C.CInt (z 1))], sp0),
                      C.PrimOp ("+", [C.Var 3, C.Var 2], sp0)
                    ], sp1)))]
          })
        ], C.App (C.Var 1, [C.Lit (C.CInt (z 100000)), C.Lit (C.CInt (z 0))], sp1))
      )
      val tcoConv = A.convertProgram (L.fixProgram tcoProg)
      val vm = I.create (tcoConv, I.defaultConfig)
      val () =
        case I.run vm of
          I.Done (I.VInt k) =>
            check ("100k TCO loop sum = 5000050000", k = IntInf.fromLarge 5000050000)
        | _ => Expect.fail "100k TCO loop failed"
      val ring = I.tailTrace vm
      val () = check ("tail-call ring capped at 64", List.length ring = 64)
      val () = check ("tail-call ring records loop name",
                      List.all (fn e => #name e = "loop" andalso #argc e = 2) ring)
    in
      ()
    end

  fun testInterpYinYangAndDynamicWind () =
    let
      (* Bounded multi-shot yin-yang puzzle:
         Record emitted characters into log string; escape after 10 chars!
         Classic yin-yang outputs: @*@**@***@ *)
      val log = ref ""
      fun emitPrim [I.VStr (arr, _)] =
            let val s = Utf8.implode (Array.foldr op:: [] arr) in
              log := !log ^ s;
              I.PrimVal (I.VInt (z (String.size (!log))))
            end
        | emitPrim _ = I.PrimVal I.VVoid

      (* Wait: to call a custom prim via PrimOp without lint failure OR via Global closure:
         Pass `emit` as a PPrim inside evalWithEnv! That way ScmCoreLint passes 100% too! *)
      val emitProc = I.VProc (I.PPrim (9001, "emit-log"))
      val cfg : I.config = {
        steps = NONE,
        debug = I.defaultDebugHooks,
        extraPrims = [("emit-log", emitPrim)],
        applyOpaque = NONE
      }

      (* (call/cc (lambda (exit)
           (let* ((yin ((lambda (cc) (if (>= (emit "@") 10) (exit log) cc)) (call/cc (lambda (c) c))))
                  (yang ((lambda (cc) (emit "*") cc) (call/cc (lambda (c) c)))))
             (yin yang)))) *)
      (* Variables: 1=exit, 2=emit, 3=yin, 4=cc, 5=c, 6=yang, 7=cc2, 8=c2 *)
      val yinYangExp =
        C.CallCC (
          C.Lam {id = 1, name = SOME "with-exit", span = sp0, clauses = [(C.Fixed 1, [1],
            C.Let ([(3, C.App (
                          C.Lam {id = 2, name = NONE, span = sp0, clauses = [(C.Fixed 1, [4],
                            C.If (C.PrimOp (">=", [C.App (C.Var 2, [C.Lit (C.CStr "@")], sp0), C.Lit (C.CInt (z 10))], sp0),
                                  C.App (C.Var 1, [C.Lit (C.CBool true)], sp0),
                                  C.Var 4))]},
                          [C.CallCC (C.Lam {id = 3, name = NONE, span = sp0, clauses = [(C.Fixed 1, [5], C.Var 5)]}, sp0)],
                          sp0))],
              C.Let ([(6, C.App (
                            C.Lam {id = 4, name = NONE, span = sp0, clauses = [(C.Fixed 1, [7],
                              C.Begin [
                                C.App (C.Var 2, [C.Lit (C.CStr "*")], sp0),
                                C.Var 7
                              ])]},
                            [C.CallCC (C.Lam {id = 5, name = NONE, span = sp0, clauses = [(C.Fixed 1, [8], C.Var 8)]}, sp0)],
                            sp0))],
                C.App (C.Var 3, [C.Var 6], sp0))))]},
          sp0)

      val vmYY = I.create (progOf (C.Lit C.CVoid), cfg)
      val () =
        case I.evalWithEnv (vmYY, [(2, emitProc)], yinYangExp) of
          I.Done (I.VBool true) =>
            check ("yin-yang output prefix", !log = "@*@**@***@")
        | other => Expect.fail ("yin-yang failed: " ^ (case other of I.Done v => I.valueToString v | _ => "err"))

      (* Dynamic-wind re-entry + re-entrant call/cc inside before/after *)
      val dwLog = ref ""
      fun dwEmit [I.VStr (arr, _)] = (
            dwLog := !dwLog ^ Utf8.implode (Array.foldr op:: [] arr);
            I.PrimVal I.VVoid
          )
        | dwEmit _ = I.PrimVal I.VVoid
      val dwProc = I.VProc (I.PPrim (9002, "dw-emit"))
      val cfgDw : I.config = {
        steps = NONE,
        debug = I.defaultDebugHooks,
        extraPrims = [("dw-emit", dwEmit)],
        applyOpaque = NONE
      }

      (* Multi-shot call/cc inside dynamic-wind:
         (let ((k #f) (n 0))
           (dynamic-wind
             (lambda () (dw-emit "B"))
             (lambda ()
               (dw-emit "T")
               (call/cc (lambda (c) (set! k c)))
               (set! n (+ n 1))
               (dw-emit "E"))
             (lambda () (dw-emit "A")))
           (if (< n 2) (k 'again) n))
         Expected trace:
           1st pass: B T E A
           jump back into k: B E A
           returns n = 2 *)
      val dwExp =
        C.Let ([(1, C.Lit (C.CBool false)), (2, C.Lit (C.CInt (z 0)))],
          C.Begin [
            C.DynamicWind (
              C.Lam {id = 1, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.App (C.Var 99, [C.Lit (C.CStr "B")], sp0))]},
              C.Lam {id = 2, name = NONE, span = sp0, clauses = [(C.Fixed 0, [],
                C.Begin [
                  C.App (C.Var 99, [C.Lit (C.CStr "T")], sp0),
                  C.CallCC (C.Lam {id = 3, name = NONE, span = sp0, clauses = [(C.Fixed 1, [3], C.SetVar (1, C.Var 3))]}, sp0),
                  C.SetVar (2, C.PrimOp ("+", [C.Var 2, C.Lit (C.CInt (z 1))], sp0)),
                  C.App (C.Var 99, [C.Lit (C.CStr "E")], sp0)
                ])]},
              C.Lam {id = 4, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.App (C.Var 99, [C.Lit (C.CStr "A")], sp0))]},
              sp0),
            C.If (C.PrimOp ("<", [C.Var 2, C.Lit (C.CInt (z 2))], sp0),
                  C.App (C.Var 1, [C.Lit C.CVoid], sp0),
                  C.Var 2)
          ])
      val dwFixed = A.convertExp (L.fixExp dwExp)
      val vmDw = I.create (progOf (C.Lit C.CVoid), cfgDw)
      val () =
        case I.evalWithEnv (vmDw, [(99, dwProc)], dwFixed) of
          I.Done (I.VInt k) => (
            check ("dw re-entry n = 2", k = z 2);
            check ("dw re-entry trace BTEABEA", !dwLog = "BTEABEA")
          )
        | _ => Expect.fail "dynamic-wind re-entry failed"

      (* Re-entrant call/cc inside `after` thunk:
         Outer dw1 ("B1"/"A1") wraps dw2 ("B2"/"A2"); jumping out from dw2's body
         triggers A2, which captures k_after and jumps to exit; then invoking k_after
         must resume rewinding at A1! *)
      val () = dwLog := ""
      val reentExp =
        C.Let ([(1, C.Lit (C.CBool false))], (* 1 = k_after *)
          C.Begin [
            C.CallCC (C.Lam {id = 1, name = NONE, span = sp0, clauses = [(C.Fixed 1, [2], (* 2 = out *)
              C.DynamicWind (
                C.Lam {id = 2, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.App (C.Var 99, [C.Lit (C.CStr "B1")], sp0))]},
                C.Lam {id = 3, name = NONE, span = sp0, clauses = [(C.Fixed 0, [],
                  C.DynamicWind (
                    C.Lam {id = 4, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.App (C.Var 99, [C.Lit (C.CStr "B2")], sp0))]},
                    C.Lam {id = 5, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.App (C.Var 2, [C.Lit C.CVoid], sp0))]},
                    C.Lam {id = 6, name = NONE, span = sp0, clauses = [(C.Fixed 0, [],
                      C.Begin [
                        C.App (C.Var 99, [C.Lit (C.CStr "A2")], sp0),
                        C.CallCC (C.Lam {id = 7, name = NONE, span = sp0, clauses = [(C.Fixed 1, [3],
                          C.If (C.PrimOp ("not", [C.Var 1], sp0),
                                C.Begin [C.SetVar (1, C.Var 3), C.App (C.Var 2, [C.Lit C.CVoid], sp0)],
                                C.Lit C.CVoid))]}, sp0)
                      ])]},
                    sp0))]},
                C.Lam {id = 8, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.App (C.Var 99, [C.Lit (C.CStr "A1")], sp0))]},
                sp0))]}, sp0),
            C.If (C.Var 1,
                  C.Let ([(4, C.Var 1)], C.Begin [C.SetVar (1, C.Lit (C.CBool false)), C.App (C.Var 4, [C.Lit C.CVoid], sp0)]),
                  C.Lit (C.CInt (z 99)))
          ])
      val reentFixed = A.convertExp (L.fixExp reentExp)
      val vmRe = I.create (progOf (C.Lit C.CVoid), cfgDw)
      val () =
        case I.evalWithEnv (vmRe, [(99, dwProc)], reentFixed) of
          I.Done (I.VInt k) => (
            check ("re-entrant after call/cc returns 99", k = z 99);
            (* B1, B2, jump out -> A2 captures k_after and jumps out (A1 runs on way to out);
               then invoke k_after -> re-enters B1 -> finishes A1 -> returns to out -> 99! *)
            check ("re-entrant after trace B1B2A2A1B1A1", !dwLog = "B1B2A2A1B1A1")
          )
        | _ => Expect.fail "re-entrant after call/cc failed"
    in
      ()
    end

  fun testInterpValuesExceptionsHooks () =
    let
      (* values / call-with-values *)
      val valProg = progOf (
        C.CallWithValues (
          C.Lam {id = 1, name = NONE, span = sp0,
                 clauses = [(C.Fixed 0, [], C.Values [C.Lit (C.CInt (z 10)), C.Lit (C.CInt (z 20)), C.Lit (C.CInt (z 12))])]},
          C.Lam {id = 2, name = NONE, span = sp0,
                 clauses = [(C.Fixed 3, [1, 2, 3],
                   C.PrimOp ("+", [C.Var 1, C.PrimOp ("+", [C.Var 2, C.Var 3], sp0)], sp0))]},
          sp0)
      )
      val () = runExpectInt ("values/call-with-values 3 vals", valProg, 42)

      (* 0 values *)
      val val0Prog = progOf (
        C.CallWithValues (
          C.Lam {id = 1, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.Values [])]},
          C.Lam {id = 2, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.Lit (C.CInt (z 7)))]},
          sp0)
      )
      val () = runExpectInt ("values/call-with-values 0 vals", val0Prog, 7)

      (* raise-continuable resumes with handler's return value *)
      val rcProg = progOf (
        C.WithExnHandler (
          C.Lam {id = 1, name = NONE, span = sp0,
                 clauses = [(C.Fixed 1, [1], C.PrimOp ("+", [C.Var 1, C.Lit (C.CInt (z 100))], sp0))]},
          C.Lam {id = 2, name = NONE, span = sp0,
                 clauses = [(C.Fixed 0, [],
                   C.PrimOp ("+", [C.RaiseContinuable (C.Lit (C.CInt (z 23)), sp0), C.Lit (C.CInt (z 1))], sp0))]},
          sp0)
      )
      val () = runExpectInt ("raise-continuable resumes", rcProg, 124)

      (* Non-continuable raise where inner handler returns raises secondary
         exception, caught by outer handler escaping via call/cc *)
      val rncProg = progOf (
        C.CallCC (
          C.Lam {id = 10, name = NONE, span = sp0, clauses = [(C.Fixed 1, [10],
            C.WithExnHandler (
              C.Lam {id = 1, name = NONE, span = sp0, clauses = [(C.Fixed 1, [1],
                C.App (C.Var 10, [C.Lit (C.CSym "outer-caught")], sp0))]},
              C.Lam {id = 2, name = NONE, span = sp0,
                     clauses = [(C.Fixed 0, [],
                       C.WithExnHandler (
                         C.Lam {id = 3, name = NONE, span = sp0, clauses = [(C.Fixed 1, [2], C.Var 2)]},
                         C.Lam {id = 4, name = NONE, span = sp0, clauses = [(C.Fixed 0, [], C.Raise (C.Lit (C.CInt (z 5)), sp0))]},
                         sp0))]},
              sp0))]},
          sp0)
      )
      val () =
        case I.runProgram (rncProg, I.defaultConfig) of
          I.Done (I.VSym "outer-caught") => ()
        | _ => Expect.fail "non-continuable handler return did not raise secondary exception"

      (* PrimOp division by zero caught by with-exception-handler + call/cc *)
      val div0Prog = progOf (
        C.CallCC (
          C.Lam {id = 1, name = NONE, span = sp0, clauses = [(C.Fixed 1, [1],
            C.WithExnHandler (
              C.Lam {id = 2, name = NONE, span = sp0, clauses = [(C.Fixed 1, [2],
                C.App (C.Var 1, [C.Lit (C.CInt (z ~1))], sp0))]},
              C.Lam {id = 3, name = NONE, span = sp0, clauses = [(C.Fixed 0, [],
                C.PrimOp ("/", [C.Lit (C.CInt (z 1)), C.Lit (C.CInt (z 0))], sp0))]},
              sp0))]},
          sp0)
      )
      val () = runExpectInt ("(/ 1 0) caught by with-exception-handler", div0Prog, ~1)

      (* Cyclic CGraph equal? (#0=(1 . #0#) == #1=(1 1 . #1#)) *)
      val g1 = C.CGraph {root = 0, nodes = Vector.fromList [C.GPair (1, 0), C.GAtom (C.CInt (z 1))]}
      val g2 = C.CGraph {root = 0, nodes = Vector.fromList [C.GPair (2, 1), C.GPair (2, 0), C.GAtom (C.CInt (z 1))]}
      val cycEqProg = progOf (C.PrimOp ("equal?", [C.Lit g1, C.Lit g2], sp0))
      val () = runExpectBool ("cyclic equal? terminates and returns #t", cycEqProg, true)

      (* Step budget stops infinite loop *)
      val infProg = progOf (
        C.LetrecStar ([
          (1, C.Lam {id = 1, name = SOME "inf", span = sp0,
                     clauses = [(C.Fixed 0, [], C.App (C.Var 1, [], sp0))]})
        ], C.App (C.Var 1, [], sp0))
      )
      val infConv = A.convertProgram (L.fixProgram infProg)
      val vmBudget = I.create (infConv, {
        steps = SOME 500,
        debug = I.defaultDebugHooks,
        extraPrims = [],
        applyOpaque = NONE
      })
      val () =
        case I.run vmBudget of
          I.StepLimit => check ("step budget stopped at <= 501", I.stepsUsed vmBudget = 501)
        | _ => Expect.fail "infinite loop did not hit StepLimit"

      (* Debug hooks fire when enabled *)
      val calls = ref 0
      val returns = ref 0
      val tails = ref 0
      val raises = ref 0
      val steps = ref 0
      val dbgHooks : I.debug_hooks = {
        onCall = SOME (fn _ => calls := !calls + 1),
        onReturn = SOME (fn _ => returns := !returns + 1),
        onTailCall = SOME (fn _ => tails := !tails + 1),
        onRaise = SOME (fn _ => raises := !raises + 1),
        onStep = SOME (fn _ => steps := !steps + 1)
      }
      val dbgProg = progOf (
        C.Let ([(1, C.Lam {id = 1, name = SOME "add1", span = sp0,
                           clauses = [(C.Fixed 1, [2], C.PrimOp ("+", [C.Var 2, C.Lit (C.CInt (z 1))], sp0))]})],
          C.App (C.Var 1, [C.Lit (C.CInt (z 41))], sp0))
      )
      val vmDbg = I.create (dbgProg, {
        steps = NONE,
        debug = dbgHooks,
        extraPrims = [],
        applyOpaque = NONE
      })
      val () =
        case I.run vmDbg of
          I.Done (I.VInt k) => check ("dbg run = 42", k = z 42)
        | _ => Expect.fail "dbg run failed"
      val () = check ("onTailCall fired", !tails >= 1)
      val () = check ("onStep fired", !steps >= 1)

      (* Custom runtime_hooks binding *)
      val customWinders = ref ([] : I.winder_frame list)
      val customHandlers = ref ([] : I.value list)
      val customParams = ref ([] : (int * I.value) list)
      val customReifyCount = ref 0
      val baseHooks = I.defaultRuntimeHooks ()
      val hooks : I.runtime_hooks = {
        getWinders = fn () => !customWinders,
        setWinders = fn ws => customWinders := ws,
        getHandlers = fn () => !customHandlers,
        setHandlers = fn hs => customHandlers := hs,
        getParams = fn () => !customParams,
        setParams = fn ps => customParams := ps,
        reifyCont = fn r => (customReifyCount := !customReifyCount + 1; #reifyCont baseHooks r),
        invokeCont = #invokeCont baseHooks,
        liftCont = #liftCont baseHooks
      }
      val vmHooks = I.createWithHooks (div0Prog, I.defaultConfig, hooks)
      val () =
        case I.run vmHooks of
          I.Done (I.VInt k) => (
            check ("custom runtime_hooks ran div0Prog", k = z ~1);
            check ("custom runtime_hooks reifyCont called", !customReifyCount = 1);
            check ("custom runtime_hooks handlers cleaned up", null (!customHandlers))
          )
        | _ => Expect.fail "custom runtime_hooks failed"
      val () = ignore (calls, returns, raises)
    in
      ()
    end

  (* ---- 6. Real collapse, string<->number, and IEEE/R4RS/R5RS port I/O ---- *)

  fun testRealCollapseStringNumAndIo () =
    let
      fun prim (nm, args) = C.PrimOp (nm, args, sp0)
      fun flo r = C.Lit (C.CFlo r)
      fun intLit k = C.Lit (C.CInt (z k))
      fun strLit s = C.Lit (C.CStr s)

      (* Real preservation across *, +, -, /, sqrt, expt *)
      val () = runExpectBool ("real? (* 2.0 0.5)", progOf (prim ("real?", [prim ("*", [flo 2.0, flo 0.5])])), true)
      val () = runExpectBool ("real? (+ 2.0 0.5)", progOf (prim ("real?", [prim ("+", [flo 2.0, flo 0.5])])), true)
      val () = runExpectBool ("real? (- 2.0 0.5)", progOf (prim ("real?", [prim ("-", [flo 2.0, flo 0.5])])), true)
      val () = runExpectBool ("real? (/ 2.0 0.5)", progOf (prim ("real?", [prim ("/", [flo 2.0, flo 0.5])])), true)
      val () = runExpectBool ("real? (- 0.0)", progOf (prim ("real?", [prim ("-", [flo 0.0])])), true)
      val () = runExpectBool ("real? (sqrt 2)", progOf (prim ("real?", [prim ("sqrt", [intLit 2])])), true)
      val () = runExpectBool ("real? (expt 2.0 0.5)", progOf (prim ("real?", [prim ("expt", [flo 2.0, flo 0.5])])), true)
      val () = runExpectBool ("complex? (sqrt -1)", progOf (prim ("complex?", [prim ("sqrt", [intLit ~1])])), true)
      val () = runExpectBool ("(= (sqrt -4) 0+2i)", progOf (prim ("=", [prim ("sqrt", [intLit ~4]), C.Lit (C.CComp (C.CInt (z 0), C.CInt (z 2)))])), true)
      val () = runExpectBool ("(= (* 2.0 0.5) 1.0)", progOf (prim ("=", [prim ("*", [flo 2.0, flo 0.5]), flo 1.0])), true)

      (* Negative zero preservation across +, *, -, / and number->string *)
      val negZeroProg = progOf (
        C.Let ([(1, flo (~0.0))],
          prim ("list", [
            prim ("+", [C.Var 1, C.Var 1]),
            prim ("+", [C.Var 1]),
            prim ("*", [C.Var 1, flo 1.0]),
            prim ("-", [flo 0.0]),
            prim ("number->string", [prim ("+", [C.Var 1, C.Var 1])]),
            prim ("/", [flo 1.0, prim ("+", [C.Var 1, C.Var 1])])
          ]))
      )
      val () = V.check negZeroProg
      val () =
        case I.runProgram (negZeroProg, I.defaultConfig) of
          I.Done v =>
            check ("-0.0 preservation across +/*/-//: " ^ I.valueToString v,
                   I.valueToString v = "(-0.0 -0.0 -0.0 -0.0 \"-0.0\" -inf.0)")
        | other => Expect.fail ("negZeroProg failed: " ^
                                (case other of I.Uncaught e => I.valueToString e | _ => "StepLimit"))

      (* number->string lowercase hex and exact ratios *)
      val () = runExpectStr ("number->string 255 16 = ff", progOf (prim ("number->string", [intLit 255, intLit 16])), "ff")
      val () = runExpectStr ("number->string -3/4 16 = -3/4", progOf (prim ("number->string", [C.Lit (C.CRat (z ~3, z 4)), intLit 16])), "-3/4")
      val () = runExpectStr ("number->string 10 2 = 1010", progOf (prim ("number->string", [intLit 10, intLit 2])), "1010")

      (* string->number 1-arg and 2-arg, ratios, complex, polar, prefixes, inf/nan *)
      val () = runExpectBool ("string->number 3/4", progOf (prim ("=", [prim ("string->number", [strLit "3/4"]), C.Lit (C.CRat (z 3, z 4))])), true)
      val () = runExpectBool ("string->number ff 16", progOf (prim ("=", [prim ("string->number", [strLit "ff", intLit 16]), intLit 255])), true)
      val () = runExpectBool ("string->number #x1f", progOf (prim ("=", [prim ("string->number", [strLit "#x1f"]), intLit 31])), true)
      val () = runExpectBool ("string->number #b1010", progOf (prim ("=", [prim ("string->number", [strLit "#b1010"]), intLit 10])), true)
      val () = runExpectBool ("string->number #o77", progOf (prim ("=", [prim ("string->number", [strLit "#o77"]), intLit 63])), true)
      val () = runExpectBool ("string->number #e0.25 exact", progOf (
        C.Let ([(1, prim ("string->number", [strLit "#e0.25"]))],
          prim ("boolean=?", [
            prim ("exact?", [C.Var 1]),
            prim ("=", [C.Var 1, C.Lit (C.CRat (z 1, z 4))])
          ]))), true)
      val () = runExpectBool ("string->number 1+2i", progOf (
        prim ("=", [prim ("string->number", [strLit "1+2i"]), C.Lit (C.CComp (C.CInt (z 1), C.CInt (z 2)))])), true)
      val () = runExpectBool ("string->number 1@0", progOf (
        prim ("=", [prim ("string->number", [strLit "1@0"]), intLit 1])), true)
      val () = runExpectBool ("string->number +inf.0", progOf (
        prim ("=", [prim ("string->number", [strLit "+inf.0"]), flo Real.posInf])), true)
      val () = runExpectBool ("string->number invalid -> #f", progOf (
        prim ("not", [prim ("string->number", [strLit "not-a-num"])])), true)

      (* String port I/O + display/write/read/peek-char/read-char/char-ready?/eof-object? *)
      val strIoProg2 = progOf (
        C.Let ([(1, prim ("open-output-string", []))],
          C.Begin [
            prim ("write", [C.Lit (C.CPair (C.CSym "a", C.CPair (C.CInt (z 42), C.CNull))), C.Var 1]),
            prim ("write-char", [C.Lit (C.CChar 32), C.Var 1]),
            prim ("display", [strLit "hi", C.Var 1]),
            prim ("newline", [C.Var 1]),
            C.Let ([(2, prim ("get-output-string", [C.Var 1]))],
              C.Let ([(3, prim ("open-input-string", [C.Var 2]))],
                C.Let ([(4, prim ("read", [C.Var 3])),
                        (5, prim ("peek-char", [C.Var 3])),
                        (6, prim ("read-char", [C.Var 3])),
                        (7, prim ("read", [C.Var 3])),
                        (8, prim ("read-char", [C.Var 3])),
                        (9, prim ("read", [C.Var 3]))],
                  prim ("list", [
                    prim ("input-port?", [C.Var 3]),
                    prim ("output-port?", [C.Var 1]),
                    prim ("char-ready?", [C.Var 3]),
                    prim ("equal?", [C.Var 4, C.Lit (C.CPair (C.CSym "a", C.CPair (C.CInt (z 42), C.CNull)))]),
                    prim ("char=?", [C.Var 5, C.Var 6, C.Lit (C.CChar 32)]),
                    prim ("eq?", [C.Var 7, C.Lit (C.CSym "hi")]),
                    prim ("char=?", [C.Var 8, C.Lit (C.CChar 10)]),
                    prim ("eof-object?", [C.Var 9])
                  ]))))
          ])
      )
      val () = V.check strIoProg2
      val () =
        case I.runProgram (strIoProg2, I.defaultConfig) of
          I.Done v =>
            check ("string port write/display/read/peek/eof all #t: " ^ I.valueToString v,
                   I.valueToString v = "(#t #t #t #t #t #t #t #t)")
        | other => Expect.fail ("string port I/O failed: " ^
                                (case other of I.Uncaught e => I.valueToString e | _ => "StepLimit"))

      (* File port I/O + %set-current-input-port! / %set-current-output-port! *)
      val tmpPath = "/tmp/rscheme_m6_io_test.scm"
      val fileIoProg = progOf (
        C.Let ([(1, prim ("open-output-file", [strLit tmpPath])),
                (2, prim ("current-output-port", []))],
          C.Begin [
            prim ("%set-current-output-port!", [C.Var 1]),
            prim ("write", [C.Lit (C.CInt (z 123))]),
            prim ("newline", []),
            prim ("display", [strLit "hello"]),
            prim ("%set-current-output-port!", [C.Var 2]),
            prim ("close-output-port", [C.Var 1]),
            C.Let ([(3, prim ("open-input-file", [strLit tmpPath])),
                    (4, prim ("current-input-port", []))],
              C.Begin [
                prim ("%set-current-input-port!", [C.Var 3]),
                C.Let ([(5, prim ("read", [])),
                        (6, prim ("read", [])),
                        (7, prim ("read", []))],
                  C.Begin [
                    prim ("%set-current-input-port!", [C.Var 4]),
                    prim ("close-input-port", [C.Var 3]),
                    prim ("list", [C.Var 5, C.Var 6, prim ("eof-object?", [C.Var 7])])
                  ])
              ])
          ])
      )
      val () = V.check fileIoProg
      val () =
        case I.runProgram (fileIoProg, I.defaultConfig) of
          I.Done v =>
            check ("file port + current-port redirect: " ^ I.valueToString v,
                   I.valueToString v = "(123 hello #t)")
        | other => Expect.fail ("file port I/O failed: " ^
                                (case other of I.Uncaught e => I.valueToString e | _ => "StepLimit"))
      val () = (OS.FileSys.remove tmpPath handle OS.SysErr _ => ())
    in
      ()
    end

  fun testSystemFileBinaryPortsAndEnv () =
    let
      fun prim (nm, args) = C.PrimOp (nm, args, sp0)
      fun strLit s = C.Lit (C.CStr s)
      val () = check ("exit primTable 0/1/2",
                      C.primOpAccepts ("exit", 0)
                      andalso C.primOpAccepts ("exit", 1)
                      andalso not (C.primOpAccepts ("exit", 2)))
      val () = check ("emergency-exit primTable 0/1/2",
                      C.primOpAccepts ("emergency-exit", 0)
                      andalso C.primOpAccepts ("emergency-exit", 1)
                      andalso not (C.primOpAccepts ("emergency-exit", 2)))
      val exitLintProg = progOf (C.If (C.Lit (C.CBool false),
                                       prim ("exit", [C.Lit (C.CInt (z 0))]),
                                       prim ("emergency-exit", [])))
      val () = V.check exitLintProg

      val binPath = "/tmp/rscheme_m6_bin_test.dat"
      val () = (OS.FileSys.remove binPath handle OS.SysErr _ => ())
      val sysProg = progOf (
        C.Let ([
          (10, prim ("jiffies-per-second", [])),
          (11, prim ("current-jiffy", [])),
          (12, prim ("current-second", [])),
          (13, prim ("command-line", [])),
          (14, prim ("get-environment-variable", [strLit "PATH"])),
          (15, prim ("get-environment-variable", [strLit "RUNE_NONEXISTENT_M6_VAR_999"])),
          (16, prim ("get-environment-variables", []))
        ],
          C.Begin [
            C.Let ([(20, prim ("open-binary-output-file", [strLit binPath]))],
              C.Begin [
                prim ("write-u8", [C.Lit (C.CInt (z 65)), C.Var 20]),
                prim ("write-u8", [C.Lit (C.CInt (z 255)), C.Var 20]),
                prim ("flush-output-port", [C.Var 20]),
                prim ("close-output-port", [C.Var 20]),
                C.Let ([
                  (21, prim ("file-exists?", [strLit binPath])),
                  (22, prim ("binary-port?", [C.Var 20])),
                  (23, prim ("textual-port?", [C.Var 20])),
                  (24, prim ("textual-port?", [prim ("current-input-port", [])])),
                  (25, prim ("open-binary-input-file", [strLit binPath]))
                ],
                  C.Let ([
                    (26, prim ("u8-ready?", [C.Var 25])),
                    (27, prim ("peek-u8", [C.Var 25])),
                    (28, prim ("read-u8", [C.Var 25])),
                    (29, prim ("read-u8", [C.Var 25])),
                    (30, prim ("read-u8", [C.Var 25]))
                  ],
                    C.Begin [
                      prim ("close-input-port", [C.Var 25]),
                      C.Let ([(31, prim ("file-exists?", [strLit binPath])),
                              (32, prim ("output-port-open?", [C.Var 20])),
                              (33, prim ("input-port-open?", [C.Var 25]))],
                        C.Begin [
                          prim ("delete-file", [strLit binPath]),
                          C.Let ([(34, prim ("file-exists?", [strLit binPath]))],
                            prim ("list", [
                              prim ("exact?", [C.Var 10]),
                              prim (">", [C.Var 10, C.Lit (C.CInt (z 0))]),
                              prim ("exact?", [C.Var 11]),
                              prim ("inexact?", [C.Var 12]),
                              prim (">", [C.Var 12, C.Lit (C.CInt (z 0))]),
                              prim ("pair?", [C.Var 13]),
                              prim ("string?", [prim ("car", [C.Var 13])]),
                              prim ("not", [prim ("not", [C.Var 14])]),
                              C.Var 15,
                              prim ("list?", [C.Var 16]),
                              C.Var 21,
                              C.Var 22,
                              C.Var 23,
                              C.Var 24,
                              C.Var 26,
                              C.Var 27,
                              C.Var 28,
                              C.Var 29,
                              prim ("eof-object?", [C.Var 30]),
                              C.Var 31,
                              C.Var 32,
                              C.Var 33,
                              C.Var 34,
                              prim ("input-port-open?", [prim ("current-input-port", [])]),
                              prim ("output-port-open?", [prim ("current-output-port", [])]),
                              prim ("input-port-open?", [prim ("current-output-port", [])])
                            ]))
                        ])
                    ]))
              ])
          ])
      )
      val () = V.check sysProg
      val () =
        case I.runProgram (sysProg, I.defaultConfig) of
          I.Done v =>
            check ("system/time/env/binary-port/open?: " ^ I.valueToString v,
                   I.valueToString v = "(#t #t #t #t #t #t #t #t #f #t #t #t #f #t #t 65 65 255 #t #t #f #f #f #t #t #f)")
        | other => Expect.fail ("sysProg failed: " ^
                                (case other of I.Uncaught e => I.valueToString e | _ => "StepLimit"))
      val () = (OS.FileSys.remove binPath handle OS.SysErr _ => ())
      val () =
        case I.runProgram (progOf (prim ("input-port-open?", [C.Lit (C.CInt (z 42))])), I.defaultConfig) of
          I.Uncaught _ => check ("input-port-open? non-port raises", true)
        | _ => Expect.fail "input-port-open? non-port should raise"
      val () =
        case I.runProgram (progOf (prim ("output-port-open?", [strLit "not-a-port"])), I.defaultConfig) of
          I.Uncaught _ => check ("output-port-open? non-port raises", true)
        | _ => Expect.fail "output-port-open? non-port should raise"
    in
      ()
    end

  exception EInterpEvalProc of int
  exception EInterpEvalEnv of int
  exception ECustomProc of int

  fun testOpaqueProcedurePredicate () =
    let
      fun prim (nm, args) = C.PrimOp (nm, args, sp0)
      val cfgWithApply : I.config = {
        steps = NONE,
        debug = I.defaultDebugHooks,
        extraPrims = [],
        applyOpaque = SOME (fn _ => NONE)
      }
      val vm = I.create (progOf (C.Lit C.CVoid), cfgWithApply)
      val evalProc = I.VOpaque (EInterpEvalProc 1)
      val evalEnv = I.VOpaque (EInterpEvalEnv 1)
      val customProc = I.VOpaque (ECustomProc 1)
      val procCheckExp =
        prim ("list", [
          prim ("procedure?", [C.Var 1]),
          prim ("procedure?", [C.Var 2]),
          prim ("procedure?", [C.Var 3]),
          prim ("procedure?", [prim ("current-input-port", [])])
        ])
      val () =
        case I.evalWithEnv (vm, [(1, evalProc), (2, evalEnv), (3, customProc)], procCheckExp) of
          I.Done v =>
            check ("procedure? EInterpEvalProc default with applyOpaque: " ^ I.valueToString v,
                   I.valueToString v = "(#t #f #f #f)")
        | _ => Expect.fail "evalWithEnv procCheckExp failed"
      val () = I.setOpaqueProcHook (vm, SOME (fn ECustomProc _ => true | EInterpEvalProc _ => true | _ => false))
      val () =
        case I.evalWithEnv (vm, [(1, evalProc), (2, evalEnv), (3, customProc)], procCheckExp) of
          I.Done v =>
            check ("procedure? with setOpaqueProcHook: " ^ I.valueToString v,
                   I.valueToString v = "(#t #f #t #f)")
        | _ => Expect.fail "evalWithEnv procCheckExp with hook failed"
    in
      ()
    end

  fun testVectorApplyArbitraryArity () =
    let
      fun prim (nm, args) = C.PrimOp (nm, args, sp0)
      fun intLit k = C.Lit (C.CInt (z k))
      fun mkListLit xs =
        List.foldr (fn (x, acc) => C.CPair (C.CInt (z x), acc)) C.CNull xs
      val vecPrimProc = I.VProc (I.PPrim (9100, "vector"))
      val directProg = progOf (prim ("vector", List.tabulate (8, fn i => intLit (i + 1))))
      val () = V.check directProg
      val () =
        case I.runProgram (directProg, I.defaultConfig) of
          I.Done v => check ("direct (vector 1..8): " ^ I.valueToString v,
                             I.valueToString v = "#(1 2 3 4 5 6 7 8)")
        | _ => Expect.fail "direct vector 8 args failed"
      val vm = I.create (progOf (C.Lit C.CVoid), I.defaultConfig)
      val applyExp =
        prim ("list", [
          prim ("apply", [C.Var 1, C.Lit (mkListLit [])]),
          prim ("apply", [C.Var 1, C.Lit (mkListLit [1, 2, 3, 4, 5, 6])]),
          prim ("apply", [C.Var 1, intLit 1, intLit 2, C.Lit (mkListLit [3, 4, 5, 6, 7, 8])])
        ])
      val () =
        case I.evalWithEnv (vm, [(1, vecPrimProc)], applyExp) of
          I.Done v =>
            check ("apply vector 0/6/8 args: " ^ I.valueToString v,
                   I.valueToString v = "(#() #(1 2 3 4 5 6) #(1 2 3 4 5 6 7 8))")
        | _ => Expect.fail "apply vector failed"
    in
      ()
    end

  fun testExitStatus () =
    let
      fun prim (nm, args) = C.PrimOp (nm, args, sp0)
      fun runExitChild (label : string, exp : C.core_exp, expected : Posix.Process.exit_status) =
        let
          val () = TextIO.flushOut TextIO.stdOut
        in
          case Posix.Process.fork () of
            NONE =>
              ((ignore (I.runProgram (progOf exp, I.defaultConfig));
                Posix.Process.exit 0w99)
               handle _ => Posix.Process.exit 0w98)
          | SOME pid =>
              let val (_, st) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, []) in
                check (label, st = expected)
              end
        end
    in
      runExitChild ("(exit 42) -> 42", prim ("exit", [C.Lit (C.CInt (z 42))]), Posix.Process.W_EXITSTATUS 0w42);
      runExitChild ("(exit 0) -> 0", prim ("exit", [C.Lit (C.CInt (z 0))]), Posix.Process.W_EXITED);
      runExitChild ("(exit #f) -> 1", prim ("exit", [C.Lit (C.CBool false)]), Posix.Process.W_EXITSTATUS 0w1);
      runExitChild ("(emergency-exit 42) -> 42", prim ("emergency-exit", [C.Lit (C.CInt (z 42))]), Posix.Process.W_EXITSTATUS 0w42)
    end

  val tests =
    Test.describe "scm/unit/core" [
      Test.it "core-and-text-roundtrip" testCoreAndTextRoundTrip,
      Test.it "core-lint-fault-injection" testLintFaults,
      Test.it "letrec-star-fixer" testLetrecFixer,
      Test.it "assign-conv" testAssignConv,
      Test.it "interp-tak-and-tco" testInterpTakAndTco,
      Test.it "interp-yin-yang-and-dynamic-wind" testInterpYinYangAndDynamicWind,
      Test.it "interp-values-exceptions-hooks" testInterpValuesExceptionsHooks,
      Test.it "interp-real-collapse-strnum-and-io" testRealCollapseStringNumAndIo,
      Test.it "interp-system-file-binport-and-env" testSystemFileBinaryPortsAndEnv,
      Test.it "interp-opaque-procedure-predicate" testOpaqueProcedurePredicate,
      Test.it "interp-vector-apply-arbitrary-arity" testVectorApplyArbitraryArity,
      Test.it "interp-exit-status" testExitStatus
    ]
end

structure ScmCoreMain = Main (struct val name = "scm/unit/core" val tests = ScmCoreTest.tests end)
val () = ScmCoreMain.main ()

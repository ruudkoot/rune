(* libraries: collections binary unicode digest rational math/float random json test/unit *)
(* Unit and multi-backend verification tests for Milestone M8:
   `ScmOpt` and `ScmToMid` (docs/plans/language/scheme.md, D19-D22, M8). *)
structure ScmLowerTest =
struct
  structure C = ScmCore
  structure O = ScmOpt
  structure M2M = ScmToMid
  structure I = ScmInterp
  structure L = ScmCoreLint

  val check = Expect.that
  val sp = C.noSpan
  val libUser : C.lib_ref = {libPath = ["user"], name = "main"}
  val libMath : C.lib_ref = {libPath = ["test", "libmath"], name = "math"}

  val vmHeapLimitFlag = "--heap-limit 536870912"

  local
    val nextVar = ref 100
    val nextLam = ref 100
  in
    fun nv () = (nextVar := !nextVar + 1; !nextVar)
    fun nl () = (nextLam := !nextLam + 1; !nextLam)
  end

  fun zi (n : int) : IntInf.int = IntInf.fromInt n
  fun litInt n = C.Lit (C.CInt (zi n))
  fun litBool b = C.Lit (C.CBool b)
  fun litChar c = C.Lit (C.CChar (Char.ord c))
  fun litSym s = C.Lit (C.CSym s)
  fun litStr s = C.Lit (C.CStr s)
  val litNull = C.Lit C.CNull
  val litVoid = C.Lit C.CVoid

  fun prim (nm, args) = C.PrimOp (nm, args, sp)
  fun app (f, args) = C.App (f, args, sp)

  fun lam (ps, body) =
    C.Lam {id = nl (), name = NONE, clauses = [(C.Fixed (List.length ps), ps, body)], span = sp}

  fun namedLam (nm, ps, body) =
    C.Lam {id = nl (), name = SOME nm, clauses = [(C.Fixed (List.length ps), ps, body)], span = sp}

  fun varLam (fixedPs, restP, body) =
    C.Lam {id = nl (), name = NONE, clauses = [(C.AtLeast (List.length fixedPs), fixedPs @ [restP], body)], span = sp}

  fun caseLam (nmOpt, clauses) =
    C.Lam {id = nl (), name = nmOpt, clauses = clauses, span = sp}

  fun glob (lib, slot) = C.Global (lib, slot)
  fun setGlob (lib, slot, e) = C.SetGlobal (lib, slot, e)

  (* the functions made of a procedure say where it is written, where its source is registered (MidBuilder.placeAt) *)
  fun testPlaces () : unit =
    let
      val x = nv ()
      val twice = C.Lam {id = nl (), name = SOME "twice", clauses = [(C.Fixed 1, [x], prim ("+", [C.Var x, C.Var x]))],
                         span = {file = "twice.scm", line = 2, col = 3}}
      fun placed () =
        String.isSubstring "(from \"twice.scm\" 16 16)"
                           (MidText.showAll (#mid (M2M.lower (M2M.defaultOptions, {globals = [], init = prim ("cons", [twice, litNull])}))))
    in
      check ("no place in a source not registered", not (placed ()));
      Source.register (Source.fromString ("twice.scm", "(define twice\n  (lambda (x) (+ x x)))\n"));
      check ("the place of its line and column", placed ());
      Source.unregister "twice.scm"
    end

  (* ---- Shell & temp-dir helpers (mirrors tests/scm/abi/support_abi.sml) ---- *)

  val tempDirs : string list ref = ref []

  fun cleanupTempDirs () : unit =
    List.app (fn dir =>
      let
        fun rmrf path =
          if OS.FileSys.isDir path handle OS.SysErr _ => false then
            let val ds = OS.FileSys.openDir path in
              (let
                 fun loop () =
                   case OS.FileSys.readDir ds of
                     NONE => ()
                   | SOME "." => loop ()
                   | SOME ".." => loop ()
                   | SOME name => (rmrf (path ^ "/" ^ name); loop ())
               in
                 loop ()
               end
               handle e => (OS.FileSys.closeDir ds; raise e));
              OS.FileSys.closeDir ds;
              OS.FileSys.remove path handle OS.SysErr _ => ()
            end
          else
            OS.FileSys.remove path handle OS.SysErr _ => ()
      in
        rmrf dir
      end) (!tempDirs)

  fun mkTempDir (prefix : string) : string =
    let
      val base =
        case OS.Process.getEnv "TMPDIR" of
          SOME d => d
        | NONE => "/tmp"
      val ms = LargeInt.toString (Time.toMilliseconds (Time.now ()))
      fun tryMk n =
        let val dir = base ^ "/" ^ prefix ^ "_" ^ ms ^ "_" ^ Int.toString (Stamp.fresh ()) ^ "_" ^ Int.toString n in
          if OS.FileSys.access (dir, []) then tryMk (n + 1)
          else (OS.FileSys.mkDir dir; dir)
               handle e as OS.SysErr _ => if OS.FileSys.access (dir, []) then tryMk (n + 1) else raise e   (* made meanwhile *)
        end
      val dir = tryMk 0
    in
      tempDirs := dir :: !tempDirs;
      dir
    end

  fun shellQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun runCapture (cmd : string) : OS.Process.status * string =
    let
      val outFile = mkTempDir "scm_lower_cmd" ^ "/out.txt"
      val st = OS.Process.system (cmd ^ " >" ^ shellQuote outFile ^ " 2>&1")
      val content =
        let
          val ins = TextIO.openIn outFile
          val text = TextIO.inputAll ins
        in
          TextIO.closeIn ins;
          text
        end handle IO.Io _ => ""
    in
      (st, content)
    end

  fun needCmd (label : string, cmd : string) : string =
    let val (st, out) = runCapture cmd in
      if OS.Process.isSuccess st then out
      else Expect.fail (label ^ " failed (" ^ cmd ^ "): " ^ out)
    end

  (* ---- ScmOpt Unit Tests ---- *)

  fun testScmOpt () : unit =
    let
      (* 1. Constant folding + dead branch elimination + prim specialization *)
      val x = nv ()
      val foldProg : C.program = {
        globals = [],
        init =
          app (lam ([x],
            C.If (prim ("char=?", [litChar #"a", litChar #"a"]),
              prim ("+", [prim ("*", [litInt 3, litInt 4]), litInt 2, C.Var x, C.Var x]),
              prim ("raise", [litStr "dead"]))), [litInt 10])
      }
      val foldProgNoBeta : C.program = {
        globals = [],
        init =
          lam ([x],
            C.If (prim ("char=?", [litChar #"a", litChar #"a"]),
              prim ("+", [prim ("*", [litInt 3, litInt 4]), litInt 2, C.Var x, C.Var x]),
              prim ("raise", [litStr "dead"])))
      }
      val foldRes = O.optimize (O.defaultOptions, foldProg)
      val foldResNoBeta = O.optimize (O.defaultOptions, foldProgNoBeta)
      val () = L.check (#program foldRes)
      val () = check ("foldProg contFree", #progContFree foldRes)
      (* Verify exact arithmetic on x preserves 34 *)
      val () =
        case I.runProgram (#program foldRes, I.defaultConfig) of
          I.Done (I.VInt k) => check ("folded result = 34", k = zi 34)
        | _ => Expect.fail "foldProg expected 34"
      (* Verify binary + specialization split multi-arg + into nested binary PrimOps *)
      val txtFold = ScmCoreText.show (#program foldResNoBeta)
      val () = check ("specialize + splits multi-arg into binary",
                      case #init (#program foldResNoBeta) of
                        C.Lam {clauses = [(_, _, C.PrimOp ("+", [C.PrimOp ("+", _, _), _], _))], ...} => true
                      | _ => false)
      val () = check ("constant If eliminated dead branch", not (String.isSubstring "dead" txtFold))

      (* 2. call-with-values fusion (multi-arg, 0-arg, rest-arg) *)
      val a = nv () val b = nv () val c = nv ()
      val cwvProg : C.program = {
        globals = [],
        init =
          C.CallWithValues (
            lam ([], C.Values [litInt 10, litInt 20, litInt 30]),
            lam ([a, b, c], prim ("+", [C.Var a, C.Var b, C.Var c])),
            sp)
      }
      val cwvRes = O.optimize (O.defaultOptions, cwvProg)
      val () = L.check (#program cwvRes)
      val () = check ("cwv fused contFree", #progContFree cwvRes)
      val txtCwv = ScmCoreText.show (#program cwvRes)
      val () = check ("cwv fusion removes CallWithValues", not (String.isSubstring "call-with-values" txtCwv))
      val () =
        case I.runProgram (#program cwvRes, I.defaultConfig) of
          I.Done (I.VInt k) => check ("cwv fused = 60", k = zi 60)
        | _ => Expect.fail "cwvProg expected 60"

      (* 3. Letrec* fix + AssignConv + Case-lambda known-call resolution *)
      val cellV = nv () val fnInc = nv () val y = nv ()
      val fnMulti = nv () val p0 = nv () val p1 = nv () val p2 = nv ()
      val complexOptProg : C.program = {
        globals = [],
        init =
          C.LetrecStar ([
            (cellV, litInt 5),
            (fnInc, lam ([y],
              C.Begin [
                C.SetVar (cellV, prim ("+", [C.Var cellV, C.Var y])),
                C.Var cellV
              ])),
            (fnMulti, caseLam (SOME "cm", [
              (C.Fixed 1, [p0], prim ("+", [C.Var p0, litInt 100])),
              (C.Fixed 2, [p1, p2], prim ("+", [C.Var p1, C.Var p2]))
            ]))
          ],
            prim ("+", [app (C.Var fnInc, [litInt 4]), app (C.Var fnMulti, [litInt 3, litInt 7])]))
      }
      val cRes = O.optimize (O.defaultOptions, complexOptProg)
      val () = L.check (#program cRes)
      val () = check ("assigned letrec + case-lambda = 19",
        case I.runProgram (#program cRes, I.defaultConfig) of
          I.Done (I.VInt k) => k = zi 19
        | _ => false)

      (* 4. ContFree analysis accuracy: total leaf vs fallible vs call/cc vs dynamic-wind vs transitive *)
      val leafId = nl () val fallId = nl () val ccId = nl () val callerOfCcId = nl ()
      val u1 = nv () val u2 = nv () val u3 = nv () val u4 = nv ()
      val cfProg : C.program = {
        globals = [],
        init =
          C.Let ([
            (u1, C.Lam {id = leafId, name = SOME "leaf", clauses = [(C.Fixed 1, [nv ()], litInt 1)], span = sp}),
            (u2, let val p = nv () in
                   C.Lam {id = fallId, name = SOME "fallible", clauses = [(C.Fixed 1, [p], prim ("car", [C.Var p]))], span = sp}
                 end),
            (u3, let val k = nv () in
                   C.Lam {id = ccId, name = SOME "uses_cc",
                          clauses = [(C.Fixed 0, [], C.CallCC (lam ([k], app (C.Var k, [litInt 9])), sp))],
                          span = sp}
                 end)
          ],
            let val d = nv () in
              C.Let ([
                (u4, C.Lam {id = callerOfCcId, name = SOME "calls_cc",
                            clauses = [(C.Fixed 1, [d], app (C.Var u3, []))], span = sp})
              ],
                prim ("+", [app (C.Var u1, [litInt 0]), app (C.Var u4, [litInt 0])]))
            end)
      }
      val cfRes = O.optimize (O.defaultOptions, cfProg)
      val cfNoBeta = O.optimize ({fixLetrec = true, assignConv = true, foldConstants = false,
                                   fuseCallWithValues = false, specializePrims = false,
                                   betaReduce = false, analyzeContFree = true, knownGlobals = []}, cfProg)
      (* Find lams by name in #lamInfo *)
      fun findLamByName (res : O.opt_result, nm : string) =
        List.find (fn (inf : O.lam_info) => #name inf = SOME nm) (IntMap.values (#lamInfo res))
      val () = check ("one-site leaf inlined when betaReduce=true",
        not (Option.isSome (findLamByName (cfRes, "leaf"))))
      val () = check ("unused fallible pruned when betaReduce=true",
        not (Option.isSome (findLamByName (cfRes, "fallible"))))
      val () = check ("cfRes remains non-contFree after call/cc inlining",
        not (#progContFree cfRes))
      val () =
        case findLamByName (cfNoBeta, "leaf") of
          SOME inf => check ("leaf contFree & total & canDirect", #contFree inf andalso #total inf andalso #canDirect inf)
        | NONE => Expect.fail "missing leaf lamInfo"
      val () =
        case findLamByName (cfNoBeta, "fallible") of
          SOME inf => check ("fallible contFree & non-total & canDirect",
                             #contFree inf andalso not (#total inf) andalso #canDirect inf)
        | NONE => Expect.fail "missing fallible lamInfo"
      val () =
        case findLamByName (cfNoBeta, "uses_cc") of
          SOME inf => check ("uses_cc not contFree & not canDirect",
                             not (#contFree inf) andalso not (#canDirect inf))
        | NONE => Expect.fail "missing uses_cc lamInfo"
      val () =
        case findLamByName (cfNoBeta, "calls_cc") of
          SOME inf => check ("calls_cc transitively not contFree",
                             not (#contFree inf) andalso not (#canDirect inf))
        | NONE => Expect.fail "missing calls_cc lamInfo"

      (* 6. A procedure every return of which gives two values, and a loop
         that ends in `values`, feed consumers of two through their twins;
         `values` called through a global set once to the libraries'
         definition becomes the core form (mid-proposals M7) *)
      val dm = nv () val lp = nv () val q = nv () val r = nv ()
      val i = nv () val s1 = nv () val s2 = nv ()
      fun consumer2 () = let val c1 = nv () val c2 = nv () in lam ([c1, c2], prim ("*", [C.Var c1, C.Var c2])) end
      val resProg : C.program = {
        globals = [],
        init =
          C.LetrecStar ([
            (dm, C.Lam {id = nl (), name = SOME "dm",
                        clauses = [(C.Fixed 2, [q, r], C.Values [prim ("+", [C.Var q, C.Var r]),
                                                                 prim ("-", [C.Var q, C.Var r])])],
                        span = sp}),
            (lp, C.Lam {id = nl (), name = SOME "lp",
                        clauses = [(C.Fixed 3, [i, s1, s2],
                          C.If (prim ("<", [C.Var i, litInt 1]),
                            C.Values [C.Var s1, C.Var s2],
                            app (C.Var lp, [prim ("-", [C.Var i, litInt 1]),
                                            prim ("+", [C.Var s1, C.Var i]),
                                            prim ("+", [C.Var s2, litInt 1])])))],
                        span = sp})
          ],
            prim ("+", [
              C.CallWithValues (lam ([], app (C.Var dm, [litInt 7, litInt 3])), consumer2 (), sp),
              C.CallWithValues (lam ([], app (C.Var dm, [litInt 5, litInt 1])), consumer2 (), sp),
              C.CallWithValues (lam ([], app (C.Var lp, [litInt 10, litInt 0, litInt 0])), consumer2 (), sp)
            ]))
      }
      val resRes = O.optimize (O.defaultOptions, resProg)
      val () = L.check (#program resRes)
      (* lambdas are renumbered: found by name *)
      fun resultsOfLam (res : O.opt_result, nm : string) =
        Option.mapPartial #results
          (List.find (fn (inf : O.lam_info) => #name inf = SOME nm) (IntMap.values (#lamInfo res)))
      val () = check ("procedure of two values has results 2", resultsOfLam (resRes, "dm") = SOME 2)
      val () = check ("loop ending in values has results 2", resultsOfLam (resRes, "lp") = SOME 2)
      val () = check ("fused call-with-values leaves the program contFree", #progContFree resRes)
      val () = check ("procedure-fed call-with-values kept for its twin",
                      String.isSubstring "call-with-values" (ScmCoreText.show (#program resRes)))
      val () =
        case I.runProgram (#program resRes, I.defaultConfig) of
          I.Done (I.VInt k) => check ("twin-fed cwv = 40 + 24 + 550", k = zi 614)
        | _ => Expect.fail "resProg expected 614"
      val noFuse = O.optimize ({fixLetrec = true, assignConv = true, foldConstants = true,
                                fuseCallWithValues = false, specializePrims = true, betaReduce = true,
                                analyzeContFree = true, knownGlobals = []}, resProg)
      val () = check ("no fusion without fuseCallWithValues",
                      resultsOfLam (noFuse, "dm") = NONE
                      andalso not (#fusesValues noFuse)
                      andalso not (#progContFree noFuse))

      val valuesLib = {libPath = ["scheme", "base"], name = "values"}
      val va = nv () val vb = nv () val vr = nv ()
      val vx = nv () val vy = nv ()
      val valuesProg : C.program = {
        globals = [(valuesLib, 0, "values")],
        init =
          C.Begin [
            setGlob (valuesLib, 0, caseLam (SOME "values", [
              (C.Fixed 1, [va], C.Var va),
              (C.Fixed 2, [va, vb], C.Values [C.Var va, C.Var vb]),
              (C.AtLeast 0, [vr], prim ("apply", [glob (valuesLib, 0), C.Var vr]))
            ])),
            C.CallWithValues (lam ([], app (glob (valuesLib, 0), [litInt 6, litInt 7])),
                              lam ([vx, vy], prim ("*", [C.Var vx, C.Var vy])), sp)
          ]
      }
      val valuesRes = O.optimize (O.defaultOptions, valuesProg)
      val () = L.check (#program valuesRes)
      val () =
        case I.runProgram (#program valuesRes, I.defaultConfig) of
          I.Done (I.VInt k) => check ("values through its global fused = 42", k = zi 42)
        | _ => Expect.fail "valuesProg expected 42"
      val () = check ("values through its global becomes the core form",
                      not (String.isSubstring "call-with-values" (ScmCoreText.show (#program valuesRes))))

      (* 5. isEvalReachable detection *)
      val evalRefProg : C.program = {
        globals = [({libPath = ["scheme", "eval"], name = "eval"}, 0, "eval")],
        init = glob ({libPath = ["scheme", "eval"], name = "eval"}, 0)
      }
      val () = check ("non-eval program evalReachable=false", not (O.isEvalReachable cfProg))
      val () = check ("eval reference evalReachable=true", O.isEvalReachable evalRefProg)
    in
      ()
    end

  (* ---- Whole-program benchmark & semantics suite ---- *)

  (* 1. tak(18, 12, 6) = 7 (ContFree total recursion) *)
  fun progTak () : C.program =
    let
      val fTak = nv () val x = nv () val y = nv () val z = nv ()
    in
      {
        globals = [],
        init =
          C.LetrecStar ([
            (fTak, namedLam ("tak", [x, y, z],
              C.If (prim ("<", [C.Var y, C.Var x]),
                app (C.Var fTak, [
                  app (C.Var fTak, [prim ("-", [C.Var x, litInt 1]), C.Var y, C.Var z]),
                  app (C.Var fTak, [prim ("-", [C.Var y, litInt 1]), C.Var z, C.Var x]),
                  app (C.Var fTak, [prim ("-", [C.Var z, litInt 1]), C.Var x, C.Var y])
                ]),
                C.Var z)))
          ], app (C.Var fTak, [litInt 18, litInt 12, litInt 6]))
      }
    end

  (* 2. fib(22) = 17711 (fast enough across ScmInterp and all VMs, substantial Tier 1/2 JIT hotness) *)
  fun progFib () : C.program =
    let
      val fFib = nv () val n = nv ()
    in
      {
        globals = [],
        init =
          C.LetrecStar ([
            (fFib, namedLam ("fib", [n],
              C.If (prim ("<", [C.Var n, litInt 2]),
                C.Var n,
                prim ("+", [
                  app (C.Var fFib, [prim ("-", [C.Var n, litInt 1])]),
                  app (C.Var fFib, [prim ("-", [C.Var n, litInt 2])])
                ]))))
          ], app (C.Var fFib, [litInt 22]))
      }
    end

  (* A procedure of 17 parameters, one more than a direct entry takes,
     that calls itself inside an addition, called by one that calls itself:
     big (17, ..., 1) = 1 + big (1, ..., 17) = 1 + (1 + 17), and one more *)
  fun progManyParams () : C.program =
    let
      val fBig = nv () val f = nv () val k = nv ()
      val ps = List.tabulate (17, fn _ => nv ())
      val first = C.Var (List.hd ps)
      val last = C.Var (List.last ps)
    in
      {
        globals = [],
        init =
          C.LetrecStar ([
            (fBig, namedLam ("big", ps,
              C.If (prim (">", [first, last]),
                prim ("+", [litInt 1, app (C.Var fBig, List.rev (List.map C.Var ps))]),
                prim ("+", [first, last])))),
            (f, namedLam ("f", [k],
              C.If (prim ("=", [C.Var k, litInt 0]),
                prim ("+", [litInt 1, app (C.Var fBig, List.tabulate (17, fn i => litInt (17 - i)))]),
                app (C.Var f, [prim ("-", [C.Var k, litInt 1])]))))
          ], app (C.Var f, [litInt 3]))
      }
    end

  (* 3. Deep tail recursion: 100,000 iterations in CPS & direct-style *)
  fun progDeepTail () : C.program =
    let
      val fLoop = nv () val i = nv () val acc = nv ()
      val fCpsLoop = nv () val j = nv () val acc2 = nv ()
      val kIgnore = nv ()
    in
      {
        globals = [],
        init =
          C.LetrecStar ([
            (fLoop, namedLam ("dir_loop", [i, acc],
              C.If (prim ("=", [C.Var i, litInt 0]),
                C.Var acc,
                app (C.Var fLoop, [prim ("-", [C.Var i, litInt 1]), prim ("+", [C.Var acc, litInt 1])])))),
            (* Forces CPS via benign escape-style call/cc once at entry of tail chain *)
            (fCpsLoop, namedLam ("cps_loop", [j, acc2],
              C.If (prim ("=", [C.Var j, litInt 0]),
                C.Var acc2,
                C.If (prim ("=", [C.Var j, litInt 100001]),
                  C.CallCC (lam ([kIgnore], app (C.Var kIgnore, [litInt 0])), sp),
                  app (C.Var fCpsLoop, [prim ("-", [C.Var j, litInt 1]), prim ("+", [C.Var acc2, litInt 2])])))))
          ],
            prim ("+", [
              app (C.Var fLoop, [litInt 100000, litInt 0]),
              app (C.Var fCpsLoop, [litInt 100000, litInt 0])
            ]))
      }
    end

  (* 4. ctak(12, 8, 4) = 5 (call/cc-based tak) *)
  fun progCtak () : C.program =
    let
      val fCtak = nv () val fAux = nv ()
      val x = nv () val y = nv () val z = nv ()
      val k = nv () val ax = nv () val ay = nv () val az = nv ()
      val kTop = nv () val kx = nv () val ky = nv () val kz = nv ()
    in
      {
        globals = [],
        init =
          C.LetrecStar ([
            (fAux, namedLam ("ctak_aux", [k, ax, ay, az],
              C.If (prim ("<", [C.Var ay, C.Var ax]),
                C.CallCC (lam ([kTop],
                  app (C.Var fAux, [
                    C.Var k,
                    C.CallCC (lam ([kx],
                      app (C.Var fAux, [C.Var kx, prim ("-", [C.Var ax, litInt 1]), C.Var ay, C.Var az])), sp),
                    C.CallCC (lam ([ky],
                      app (C.Var fAux, [C.Var ky, prim ("-", [C.Var ay, litInt 1]), C.Var az, C.Var ax])), sp),
                    C.CallCC (lam ([kz],
                      app (C.Var fAux, [C.Var kz, prim ("-", [C.Var az, litInt 1]), C.Var ax, C.Var ay])), sp)
                  ])), sp),
                app (C.Var k, [C.Var az])))),
            (fCtak, namedLam ("ctak", [x, y, z],
              C.CallCC (lam ([k], app (C.Var fAux, [C.Var k, C.Var x, C.Var y, C.Var z])), sp)))
          ],
            app (C.Var fCtak, [litInt 10, litInt 6, litInt 2]))
      }
    end

  (* 5. Bounded yin-yang: 18 steps recording symbols ("at" / "star") via mutable state and outer escape cont *)
  fun progYinYang () : C.program =
    let
      val count = nv () val trace = nv () val kDone = nv ()
      val emit = nv () val sym = nv ()
      val yin = nv () val yang = nv ()
      val cc1 = nv () val cc2 = nv () val k1 = nv () val k2 = nv ()
    in
      {
        globals = [],
        init =
          C.CallCC (lam ([kDone],
            C.Let ([
              (count, litInt 0),
              (trace, litNull)
            ],
              C.Let ([
                (emit, lam ([sym],
                  C.Begin [
                    C.SetVar (trace, prim ("cons", [C.Var sym, C.Var trace])),
                    C.SetVar (count, prim ("+", [C.Var count, litInt 1])),
                    C.If (prim (">=", [C.Var count, litInt 15]),
                      app (C.Var kDone, [prim ("reverse", [C.Var trace])]),
                      litVoid)
                  ]))
              ],
                C.Let ([
                  (yin,
                    let val r = C.CallCC (lam ([k1], C.Var k1), sp) in
                      C.Let ([(cc1, r)],
                        C.Begin [
                          app (C.Var emit, [litSym "at"]),
                          C.Var cc1
                        ])
                    end)
                ],
                  C.Let ([
                    (yang,
                      let val r = C.CallCC (lam ([k2], C.Var k2), sp) in
                        C.Let ([(cc2, r)],
                          C.Begin [
                            app (C.Var emit, [litSym "star"]),
                            C.Var cc2
                          ])
                      end)
                  ],
                    app (C.Var yin, [C.Var yang])))))), sp)
      }
    end

  (* 6. dynamic-wind re-entry *)
  fun progDynWind () : C.program =
    let
      val log = nv () val savedK = nv () val addEv = nv () val s = nv ()
      val run = nv () val k = nv () val d = nv ()
      val r = nv ()
    in
      {
        globals = [],
        init =
          C.Let ([
            (log, litNull),
            (savedK, litBool false)
          ],
            C.Let ([
              (addEv, lam ([s], C.SetVar (log, prim ("cons", [C.Var s, C.Var log]))))
            ],
              C.Let ([
                (r, C.DynamicWind (
                  lam ([], app (C.Var addEv, [litSym "b1"])),
                  lam ([],
                    C.Begin [
                      app (C.Var addEv, [litSym "in1"]),
                      C.Let ([
                        (run, C.DynamicWind (
                          lam ([], app (C.Var addEv, [litSym "b2"])),
                          lam ([],
                            C.Begin [
                              app (C.Var addEv, [litSym "in2"]),
                              C.CallCC (lam ([k],
                                C.If (C.Var savedK,
                                  litSym "reentered",
                                  C.Begin [
                                    C.SetVar (savedK, C.Var k),
                                    litSym "first"
                                  ])), sp)
                            ]),
                          lam ([], app (C.Var addEv, [litSym "a2"])),
                          sp))
                      ],
                        C.Begin [
                          app (C.Var addEv, [C.Var run]),
                          C.Var run
                        ])
                    ]),
                  lam ([], app (C.Var addEv, [litSym "a1"])),
                  sp))
              ],
                C.Begin [
                  C.If (C.If (prim ("eq?", [C.Var r, litSym "first"]), C.Var savedK, litBool false),
                    let val d2 = nv () in
                      C.Let ([(d2, C.Var savedK)],
                        C.Begin [
                          C.SetVar (savedK, litBool true),
                          app (C.Var d2, [litSym "ignored"])
                        ])
                    end,
                    litVoid),
                  prim ("reverse", [C.Var log])
                ])))
      }
    end

  (* 7. values / call-with-values (fused & dynamic unfused, 0 values, rest args) *)
  fun progValues () : C.program =
    let
      val mkDyn = nv () val n = nv ()
      val a = nv () val b = nv () val c = nv ()
      val x = nv () val xs = nv ()
      val v1 = nv () val v2 = nv () val v3 = nv ()
      val r0 = nv ()
    in
      {
        globals = [],
        init =
          C.Let ([
            (mkDyn, lam ([n],
              C.If (prim ("=", [C.Var n, litInt 0]),
                lam ([], C.Values []),
                C.If (prim ("=", [C.Var n, litInt 1]),
                  lam ([], C.Values [litInt 7]),
                  lam ([], C.Values [litInt 10, litInt 20, litInt 30])))))
          ],
            C.Let ([
              (v1, C.CallWithValues (
                lam ([], C.Values [litInt 1, litInt 2, litInt 3]),
                lam ([a, b, c], prim ("+", [C.Var a, C.Var b, C.Var c])),
                sp)),
              (r0, app (C.Var mkDyn, [litInt 0])),
              (v3, C.CallWithValues (
                app (C.Var mkDyn, [litInt 3]),
                varLam ([x], xs, prim ("+", [C.Var x, prim ("car", [C.Var xs]), prim ("car", [prim ("cdr", [C.Var xs])])])),
                sp))
            ],
              C.Let ([
                (v2, C.CallWithValues (C.Var r0, lam ([], litInt 5), sp))
              ],
                prim ("list", [C.Var v1, C.Var v2, C.Var v3]))))
      }
    end

  (* 8. raise-continuable & with-exception-handler across direct-style & CPS frames *)
  fun progExceptions () : C.program =
    let
      val dirSafe = nv () val dirFallible = nv ()
      val cpsRaiseCont = nv () val x1 = nv () val x2 = nv () val p = nv ()
      val e1 = nv () val e2 = nv () val ex1 = nv () val ex2 = nv ()
      val r1 = nv () val r2 = nv () val r3 = nv ()
      val kEsc1 = nv () val kEsc2 = nv ()
    in
      {
        globals = [],
        init =
          C.LetrecStar ([
            (dirFallible, namedLam ("dir_fall", [p], prim ("car", [C.Var p]))),
            (dirSafe, namedLam ("dir_safe", [x1],
              prim ("+", [C.Var x1, app (C.Var dirFallible, [C.Var x1])]))),
            (cpsRaiseCont, namedLam ("cps_rc", [x2],
              prim ("+", [C.Var x2, C.RaiseContinuable (prim ("+", [C.Var x2, litInt 1]), sp)])))
          ],
            C.Let ([
              (* 1. Error in direct-style frame caught via error-flag bailout by CPS with-exception-handler *)
              (r1, C.CallCC (lam ([kEsc1],
                C.WithExnHandler (
                  lam ([e1], app (C.Var kEsc1, [litInt 999])),
                  lam ([], app (C.Var dirSafe, [litInt 42])),
                  sp)), sp)),
              (* 2. RaiseContinuable returning into live continuation *)
              (r2, C.WithExnHandler (
                lam ([e2], prim ("*", [C.Var e2, litInt 10])),
                lam ([], app (C.Var cpsRaiseCont, [litInt 3])),
                sp)),
              (* 3. Nested non-continuable raise escaping outer handler *)
              (r3, C.CallCC (lam ([kEsc2],
                C.WithExnHandler (
                  lam ([ex1], app (C.Var kEsc2, [prim ("+", [C.Var ex1, litInt 100])])),
                  lam ([],
                    C.WithExnHandler (
                      lam ([ex2], C.Raise (prim ("+", [C.Var ex2, litInt 20]), sp)),
                      lam ([], C.Raise (litInt 7, sp)),
                      sp)),
                  sp)), sp))
            ],
              prim ("list", [C.Var r1, C.Var r2, C.Var r3])))
      }
    end

  (* 9. Cyclic literal CGraph + case-lambda + globals *)
  fun progCyclicCaseGlobals () : C.program =
    let
      val cycPair =
        C.Lit (C.CGraph {
          root = 0,
          nodes = Vector.fromList [
            C.GPair (1, 0),
            C.GAtom (C.CInt (zi 77))
          ]
        })
      val cycVec =
        C.Lit (C.CGraph {
          root = 0,
          nodes = Vector.fromList [
            C.GVec (Vector.fromList [1, 0]),
            C.GAtom (C.CInt (zi 88))
          ]
        })
      val cm = nv () val p = nv () val v = nv () val a0 = nv () val a = nv () val b = nv () val rest = nv ()
    in
      {
        globals = [(libUser, 0, "x"), (libUser, 1, "poly")],
        init =
          C.Begin [
            setGlob (libUser, 0, litInt 10),
            setGlob (libUser, 1,
              caseLam (SOME "poly", [
                (C.Fixed 0, [], glob (libUser, 0)),
                (C.Fixed 1, [a0], prim ("+", [C.Var a0, glob (libUser, 0)])),
                (C.AtLeast 2, [a, b, rest],
                  prim ("+", [C.Var a, C.Var b, prim ("length", [C.Var rest])]))
              ])),
            C.Let ([(p, cycPair), (v, cycVec)],
              prim ("list", [
                prim ("car", [C.Var p]),
                prim ("eq?", [C.Var p, prim ("cdr", [C.Var p])]),
                prim ("vector-ref", [C.Var v, litInt 0]),
                prim ("eq?", [C.Var v, prim ("vector-ref", [C.Var v, litInt 1])]),
                app (glob (libUser, 1), []),
                app (glob (libUser, 1), [litInt 5]),
                app (glob (libUser, 1), [litInt 1, litInt 2, litInt 3, litInt 4])
              ]))
          ]
      }
    end

  (* 9b. Regression for multi-clause case-lambda with AtLeast 0 matched by Proc0 slot *)
  fun progCaseLamAtLeast0 () : C.program =
    let
      val a = nv () val b = nv () val rest1 = nv () val k = nv ()
      val x = nv () val rest2 = nv ()
    in
      {
        globals = [(libUser, 0, "cmCps"), (libUser, 1, "cmDir")],
        init =
          C.Begin [
            setGlob (libUser, 0,
              caseLam (SOME "cm_cps", [
                (C.Fixed 2, [a, b], prim ("+", [prim ("*", [C.Var a, litInt 10]), C.Var b])),
                (C.AtLeast 0, [rest1],
                  C.CallCC (lam ([k],
                    app (C.Var k, [prim ("+", [litInt 100, prim ("length", [C.Var rest1])])])), sp))
              ])),
            setGlob (libUser, 1,
              caseLam (SOME "cm_dir", [
                (C.Fixed 1, [x], prim ("+", [C.Var x, litInt 10])),
                (C.AtLeast 0, [rest2], prim ("length", [C.Var rest2]))
              ])),
            prim ("list", [
              app (glob (libUser, 0), []),
              app (glob (libUser, 0), [litInt 7]),
              app (glob (libUser, 0), [litInt 3, litInt 4]),
              app (glob (libUser, 0), [litInt 1, litInt 2, litInt 3]),
              app (glob (libUser, 0), [litInt 1, litInt 2, litInt 3, litInt 4, litInt 5]),
              app (glob (libUser, 1), []),
              app (glob (libUser, 1), [litInt 5]),
              app (glob (libUser, 1), [litInt 5, litInt 6])
            ])
          ]
      }
    end

  (* 9d. Flonum arithmetic and comparisons, two flonums inline, a fixnum and a
     flonum through the slow path, NaN and -0.0 (mid-proposals M7) *)
  fun progFlo () : C.program =
    let
      val fsum = nv () val i = nv () val acc = nv ()
      val x = nv () val nan = nv () val nz = nv ()
      fun flo r = C.Lit (C.CFlo r)
      fun via e = app (C.Var fsum, [litInt 0, e])
    in
      {
        globals = [],
        init =
          C.LetrecStar ([
            (fsum, namedLam ("fsum", [i, acc],
              C.If (prim ("<", [C.Var i, litInt 1]),
                C.Var acc,
                app (C.Var fsum, [prim ("-", [C.Var i, litInt 1]), prim ("+", [C.Var acc, flo 0.5])]))))
          ],
            C.Let ([
              (x, app (C.Var fsum, [litInt 10, flo 0.0])),
              (nan, prim ("-", [via (flo Real.posInf), via (flo Real.posInf)])),
              (nz, prim ("*", [via (flo ~1.0), via (flo 0.0)]))
            ],
              prim ("list", [
                prim ("=", [C.Var x, flo 5.0]),
                prim ("=", [prim ("*", [C.Var x, flo 2.5]), flo 12.5]),
                prim ("=", [prim ("-", [C.Var x, flo 7.25]), flo ~2.25]),
                prim ("<", [C.Var x, flo 6.0]),
                prim (">", [C.Var x, flo 6.0]),
                prim ("<=", [C.Var x, flo 5.0]),
                prim (">=", [C.Var x, flo 5.5]),
                prim ("=", [C.Var nan, C.Var nan]),
                prim ("<", [C.Var nan, flo 1.0]),
                prim (">=", [C.Var nan, flo 1.0]),
                prim ("=", [C.Var nz, flo 0.0]),
                prim ("<", [C.Var nz, flo 0.0]),
                prim ("=", [prim ("+", [C.Var x, litInt 1]), flo 6.0]),
                prim ("<", [litInt 1, C.Var x]),
                prim ("=", [litInt 5, C.Var x]),
                prim ("+", [via (litInt 1), litInt 2]),
                prim ("fx+", [via (litInt 3), litInt 4])
              ])))
      }
    end

  (* 9e. call-with-values fed by procedures every return of which gives the
     consumer's n values: a known procedure, a loop that ends in `values`, a
     thunk bound to a variable, an error in the producer caught by a handler,
     and a consumer known only at run time; and a procedure that makes a
     lambda, which gets no twin (mid-proposals M7) *)
  fun progValuesTwins () : C.program =
    let
      val dm = nv () val q = nv () val r = nv ()
      val lp = nv () val i = nv () val s1 = nv () val s2 = nv ()
      val bad = nv () val p = nv ()
      val th = nv () val f = nv () val k = nv () val e = nv ()
      val mk = nv () val x = nv () val g = nv () val y = nv ()
      val r1 = nv () val r2 = nv () val r3 = nv () val r4 = nv () val r5 = nv () val r6 = nv () val r7 = nv ()
      fun two (mk : C.core_exp * C.core_exp -> C.core_exp) =
        let val a = nv () val b = nv () in lam ([a, b], mk (C.Var a, C.Var b)) end
    in
      {
        globals = [],
        init =
          C.LetrecStar ([
            (dm, namedLam ("dm", [q, r], C.Values [prim ("+", [C.Var q, C.Var r]), prim ("-", [C.Var q, C.Var r])])),
            (lp, namedLam ("lp", [i, s1, s2],
              C.If (prim ("<", [C.Var i, litInt 1]),
                C.Values [C.Var s1, C.Var s2],
                app (C.Var lp, [prim ("-", [C.Var i, litInt 1]),
                                prim ("+", [C.Var s1, C.Var i]),
                                prim ("+", [C.Var s2, litInt 1])])))),
            (bad, namedLam ("bad", [p], C.Values [prim ("car", [C.Var p]), litInt 1])),
            (th, namedLam ("th", [], app (C.Var dm, [litInt 5, litInt 1]))),
            (mk, namedLam ("mk", [x],
              C.Let ([(g, lam ([y], prim ("+", [C.Var x, C.Var y])))],
                C.Values [app (C.Var g, [litInt 1]), app (C.Var g, [litInt 2])])))
          ],
            C.Let ([
              (r1, C.CallWithValues (lam ([], app (C.Var dm, [litInt 7, litInt 3])),
                                     two (fn (a, b) => prim ("list", [a, b])), sp)),
              (r2, C.CallWithValues (lam ([], app (C.Var lp, [litInt 100000, litInt 0, litInt 0])),
                                     two (fn (a, b) => prim ("+", [a, b])), sp)),
              (r3, C.CallWithValues (C.Var th, two (fn (a, b) => prim ("-", [a, b])), sp)),
              (r4, C.CallCC (lam ([k],
                     C.WithExnHandler (
                       lam ([e], app (C.Var k, [litInt 999])),
                       lam ([], C.CallWithValues (lam ([], app (C.Var bad, [litInt 5])),
                                                  two (fn (a, b) => prim ("+", [a, b])), sp)),
                       sp)), sp)),
              (r5, C.CallWithValues (lam ([], app (C.Var bad, [prim ("cons", [litInt 8, litNull])])),
                                     two (fn (a, b) => prim ("+", [a, b])), sp))
            ],
              C.Let ([
                (f, C.If (prim ("pair?", [C.Var r1]),
                          two (fn (a, b) => prim ("*", [a, b])),
                          two (fn (a, _) => a)))
              ],
                C.Let ([
                  (r6, C.CallWithValues (lam ([], app (C.Var dm, [litInt 7, litInt 3])), C.Var f, sp)),
                (r7, C.CallWithValues (lam ([], app (C.Var mk, [litInt 10])),
                                       two (fn (a, b) => prim ("list", [a, b])), sp))
                ],
                  prim ("list", [C.Var r1, C.Var r2, C.Var r3, C.Var r4, C.Var r5, C.Var r6, C.Var r7])))))
      }
    end

  (* Format an ScmInterp value in Scheme write syntax matching ScmSupport.rt_write_val *)
  fun interpValToStr (v : I.value) : string =
    case v of
      I.VVoid => ""
    | I.VBool true => "#t"
    | I.VBool false => "#f"
    | I.VNull => "()"
    | I.VInt z =>
        if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
        else IntInf.toString z
    | I.VSym s => s
    | I.VPair (ra, rd, _) =>
        let
          fun loop (cur, acc) =
            case cur of
              I.VNull => "(" ^ String.concatWith " " (List.rev acc) ^ ")"
            | I.VPair (ca, cd, _) => loop (!cd, interpValToStr (!ca) :: acc)
            | other => "(" ^ String.concatWith " " (List.rev acc) ^ " . " ^ interpValToStr other ^ ")"
        in
          loop (!rd, [interpValToStr (!ra)])
        end
    | _ => I.valueToString v

  (* 9c. Regression for -O0 aliasing (let ((f proc)) (f ...)) without betaReduce/copyProp *)
  fun progO0Aliasing () : C.program =
    let
      val pDir = nv () val x1 = nv () val f1 = nv ()
      val pCps = nv () val x2 = nv () val k2 = nv () val f2 = nv () val g2 = nv ()
      val recFn = nv () val n = nv () val fRec = nv ()
      val callccFn = nv () val cb = nv () val f3 = nv () val exit = nv ()
    in
      {
        globals = [],
        init =
          C.Let ([
            (pDir, lam ([x1], prim ("+", [C.Var x1, litInt 1]))),
            (pCps, lam ([x2], C.CallCC (lam ([k2], app (C.Var k2, [prim ("+", [C.Var x2, litInt 10])])), sp))),
            (callccFn, lam ([cb], C.CallCC (C.Var cb, sp)))
          ],
            C.Let ([
              (f1, C.Var pDir),
              (f2, C.Var pCps),
              (f3, C.Var callccFn)
            ],
              C.Let ([(g2, C.Var f2)],
                C.LetrecStar ([
                  (recFn, namedLam ("fact", [n],
                    C.If (prim ("=", [C.Var n, litInt 0]),
                      litInt 1,
                      prim ("*", [C.Var n, app (C.Var recFn, [prim ("-", [C.Var n, litInt 1])])]))))
                ],
                  C.Let ([(fRec, C.Var recFn)],
                    prim ("list", [
                      app (C.Var f1, [litInt 41]),
                      app (C.Var g2, [litInt 32]),
                      app (C.Var fRec, [litInt 5]),
                      app (C.Var f3, [lam ([exit], app (C.Var exit, [litInt 99]))])
                    ]))))))
      }
    end

  fun testO0Aliasing () : unit =
    let
      val prog = progO0Aliasing ()
      val expected = "(42 42 120 99)"
      val () = L.check prog
      val () =
        case I.runProgram (prog, I.defaultConfig) of
          I.Done v => Expect.eq (fn s => s) ("o0-alias ScmInterp", expected, fn () => interpValToStr v)
        | I.Uncaught ex => Expect.fail ("o0-alias ScmInterp uncaught: " ^ I.valueToString ex)
        | I.StepLimit => Expect.fail "o0-alias ScmInterp StepLimit"
      val o0Opts : O.options = {
        fixLetrec = true,
        assignConv = true,
        foldConstants = false,
        fuseCallWithValues = false,
        specializePrims = false,
        betaReduce = false,
        analyzeContFree = true,
        knownGlobals = []
      }
      val optResO0 = O.optimize (o0Opts, prog)
      val () = L.check (#program optResO0)
      fun compileWithOpts (tgt : string, level : int, optOpts : O.options, outPath : string) =
        let
          val savedTarget = !CompilerSettings.target
          val savedLevel = !Pass.level
          val savedLint = !Pass.lintGiven
          fun restore () =
            (CompilerSettings.target := savedTarget;
             Pass.level := savedLevel;
             Pass.lintGiven := savedLint)
          val opts : M2M.options = {
            support = NONE,
            evalSupport = NONE,
            optOptions = optOpts,
            importedProcs = [],
            importedGlobals = [],
            entry = M2M.EntryPrint,
            initRuntime = true
          }
        in
          (CompilerSettings.target := tgt;
           Pass.level := level;
           Pass.lintGiven := SOME 2;
           M2M.compileAndLinkWhole (opts, prog, outPath);
           restore ())
          handle e => (restore (); raise e)
        end
      val dir = mkTempDir "scm_lower_o0_alias"
      val regO0 = dir ^ "/a_reg_o0.rbc"
      val regO2 = dir ^ "/a_reg_o2.rbc"
      val stkO0 = dir ^ "/a_stk_o0.rbc"
      val stkO2 = dir ^ "/a_stk_o2.rbc"
    in
      compileWithOpts ("registers", 0, o0Opts, regO0);
      compileWithOpts ("registers", 2, O.defaultOptions, regO2);
      compileWithOpts ("stack", 0, o0Opts, stkO0);
      compileWithOpts ("stack", 2, O.defaultOptions, stkO2);
      Expect.eq (fn s => s) ("o0-alias runevm -O0", expected, fn () =>
        needCmd ("o0-alias runevm -O0", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=all " ^ shellQuote regO0));
      Expect.eq (fn s => s) ("o0-alias runevm -O2", expected, fn () =>
        needCmd ("o0-alias runevm -O2", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=all " ^ shellQuote regO2));
      Expect.eq (fn s => s) ("o0-alias stack -O0", expected, fn () =>
        needCmd ("o0-alias stk -O0", "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkO0));
      Expect.eq (fn s => s) ("o0-alias stack -O2", expected, fn () =>
        needCmd ("o0-alias stk -O2", "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkO2))
    end
    handle Error.Bug msg => raise Fail ("o0-alias Error.Bug: " ^ msg)
         | M2M.LowerError msg => raise Fail ("o0-alias LowerError: " ^ msg)

  (* way: a target's bytecode, or native code, an executable *)
  fun compileLowerProgram (way : string, level : int, prog : C.program, outPath : string) : unit =
    let
      val native = way = "native"
      val tgt = if native then "registers" else way
      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val savedLint = !Pass.lintGiven
      fun restore () =
        (CompilerSettings.target := savedTarget;
         CompilerSettings.native := false;
         Pass.level := savedLevel;
         Pass.lintGiven := savedLint)
      val opts : M2M.options = {
        support = NONE,
        evalSupport = NONE,
        optOptions = O.defaultOptions,
        importedProcs = [],
        importedGlobals = [],
        entry = M2M.EntryPrint,
        initRuntime = true
      }
    in
      (CompilerSettings.target := tgt;
       CompilerSettings.native := native;
       Pass.level := level;
       Pass.lintGiven := SOME level;
       M2M.compileAndLinkWhole (opts, prog, outPath);
       MidNative.write (outPath, Fail);
       restore ())
      handle e => (restore (); raise e)
    end

  fun verifyAcrossAllBackends (name : string, prog : C.program, expectedOpt : string option) : unit =
    let
      val dir = mkTempDir ("scm_lower_" ^ name)
      val regO2 = dir ^ "/p_reg_o2.rbc"
      val regO0 = dir ^ "/p_reg_o0.rbc"
      val stkO2 = dir ^ "/p_stk_o2.rbc"
      val stkO0 = dir ^ "/p_stk_o0.rbc"
      val exe = dir ^ "/p_native"

      val () = L.check prog
      val expected =
        case I.runProgram (prog, I.defaultConfig) of
          I.Done v => interpValToStr v
        | I.Uncaught ex => Expect.fail (name ^ " ScmInterp uncaught: " ^ I.valueToString ex)
        | I.StepLimit => Expect.fail (name ^ " ScmInterp StepLimit")
      val () =
        case expectedOpt of
          SOME exp => Expect.eq (fn s => s) (name ^ " ScmInterp expected", exp, fn () => expected)
        | NONE => ()
    in
      compileLowerProgram ("registers", 2, prog, regO2);
      compileLowerProgram ("registers", 0, prog, regO0);
      compileLowerProgram ("stack", 2, prog, stkO2);
      compileLowerProgram ("stack", 0, prog, stkO0);
      compileLowerProgram ("native", 2, prog, exe);
      Expect.eq (fn s => s) (name ^ " runevm -O2 jit=off", expected, fn () =>
        needCmd (name ^ " jit=off", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=off " ^ shellQuote regO2));
      Expect.eq (fn s => s) (name ^ " runevm -O2 jit=baseline", expected, fn () =>
        needCmd (name ^ " jit=baseline", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=baseline --jit-calls=1 " ^ shellQuote regO2));
      Expect.eq (fn s => s) (name ^ " runevm -O2 jit=all", expected, fn () =>
        needCmd (name ^ " jit=all", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=all " ^ shellQuote regO2));
      Expect.eq (fn s => s) (name ^ " runevm -O2 jit=opt(default)", expected, fn () =>
        needCmd (name ^ " jit=opt", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote regO2));
      Expect.eq (fn s => s) (name ^ " runevm -O2 jit-stress", expected, fn () =>
        needCmd (name ^ " jit-stress", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit-stress=1 " ^ shellQuote regO2));
      Expect.eq (fn s => s) (name ^ " runevm -O2 deopt-stress", expected, fn () =>
        needCmd (name ^ " deopt-stress", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --deopt-stress=1 " ^ shellQuote regO2));
      Expect.eq (fn s => s) (name ^ " runevm -O0 jit=all", expected, fn () =>
        needCmd (name ^ " reg -O0", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=all " ^ shellQuote regO0));
      Expect.eq (fn s => s) (name ^ " runevm-stack -O2", expected, fn () =>
        needCmd (name ^ " stk -O2", "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkO2));
      Expect.eq (fn s => s) (name ^ " runevm-stack -O0", expected, fn () =>
        needCmd (name ^ " stk -O0", "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkO0));
      Expect.eq (fn s => s) (name ^ " native code", expected, fn () =>
        needCmd (name ^ " native", "timeout 60 " ^ shellQuote exe))
    end
    handle Error.Bug msg => raise Fail (name ^ " Error.Bug: " ^ msg)
         | M2M.LowerError msg => raise Fail (name ^ " LowerError: " ^ msg)

  (* ---- Separate Compilation Multi-Unit Test ---- *)

  fun testSeparateUnits () : unit =
    let
      (* Unit A (library): exports closed contFree `mul_add(a, b, c) = a*b + c` at slot 0,
         and mutable global counter at slot 1 initialized to 100. *)
      val a = nv () val b = nv () val c = nv ()
      val libProg : C.program = {
        globals = [(libMath, 0, "mul_add"), (libMath, 1, "counter")],
        init =
          C.Begin [
            setGlob (libMath, 1, litInt 100),
            setGlob (libMath, 0, namedLam ("mul_add", [a, b, c],
              prim ("+", [prim ("*", [C.Var a, C.Var b]), C.Var c])))
          ]
      }
      (* Unit B (main): imports mul_add (slot 0) and counter (slot 1), returns mul_add(3, 4, counter) = 112 *)
      val mainProg : C.program = {
        globals = [(libMath, 0, "mul_add"), (libMath, 1, "counter")],
        init = app (glob (libMath, 0), [litInt 3, litInt 4, glob (libMath, 1)])
      }

      val dir = mkTempDir "scm_lower_sep"
      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val savedLint = !Pass.lintGiven
      fun restore () =
        (CompilerSettings.target := savedTarget;
         CompilerSettings.native := false;
         Pass.level := savedLevel;
         Pass.lintGiven := savedLint)

      (* way: a target's bytecode, or native code of both units, an executable *)
      fun buildAndRun (way : string, out : string) : unit =
        let
          val native = way = "native"
          val tgt = if native then "registers" else way
          val layer = ScmSupportAbi.loadDir ("bin/rscheme.support.layer/" ^ tgt)
          val () = CompilerSettings.target := tgt
          val () = CompilerSettings.native := native
          val () = Pass.level := 2
          val () = Pass.lintGiven := SOME 2
          val libRes = M2M.compileUnit ({
            identity = "test_libmath",
            lower = {
              support = SOME layer,
              evalSupport = NONE,
              optOptions = O.defaultOptions,
              importedProcs = [],
              importedGlobals = [],
              entry = M2M.EntryLibrary,
              initRuntime = true
            }
          }, libProg)
          val () = check ("libmath exported proc mul_add", not (null (#procs libRes)))
          val () = check ("libmath exported globals = 2", List.length (#globals libRes) = 2)
          val () = check ("mul_add directKey exported", isSome (#directKey (hd (#procs libRes))))
          val mainRes = M2M.compileUnit ({
            identity = "test_main",
            lower = {
              support = SOME layer,
              evalSupport = NONE,
              optOptions = O.defaultOptions,
              importedProcs = #procs libRes,
              importedGlobals = #globals libRes,
              entry = M2M.EntryPrint,
              initRuntime = false
            }
          }, mainProg)
          val () = restore ()
          val () = CompilerSettings.native := native
        in
          ScmSupportAbi.linkWithSupport {
            supportUnits = ScmSupportAbi.units layer,
            evalUnits = [],
            schemeUnits = [#unit libRes, #unit mainRes],
            target = tgt,
            out = out
          };
          MidNative.write (out, Fail);
          restore ()
        end
        handle e => (restore (); raise e)

      val regRbc = dir ^ "/sep_reg.rbc"
      val stkRbc = dir ^ "/sep_stk.rbc"
      val exe = dir ^ "/sep_native"
    in
      buildAndRun ("registers", regRbc);
      buildAndRun ("stack", stkRbc);
      buildAndRun ("native", exe);
      Expect.eq (fn s => s) ("sep runevm jit=all", "112", fn () =>
        needCmd ("sep runevm", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=all " ^ shellQuote regRbc));
      Expect.eq (fn s => s) ("sep runevm-stack", "112", fn () =>
        needCmd ("sep stk", "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkRbc));
      Expect.eq (fn s => s) ("sep native code", "112", fn () =>
        needCmd ("sep native", "timeout 60 " ^ shellQuote exe))
    end
    handle Error.Bug msg => raise Fail ("sep Error.Bug: " ^ msg)
         | M2M.LowerError msg => raise Fail ("sep LowerError: " ^ msg)

  fun testM7OptAndMid () : unit =
    let
      (* 1. ScmOpt small-function + one-site inlining + recursion guard *)
      val fSmall = nv () val x1 = nv () val fRec = nv () val n = nv () val y1 = nv ()
      val inlProg : C.program = {
        globals = [],
        init =
          C.Let ([
            (fSmall, namedLam ("inc1", [x1], prim ("+", [C.Var x1, litInt 1])))
          ],
            C.LetrecStar ([
              (fRec, namedLam ("cnt", [n],
                C.If (prim ("=", [C.Var n, litInt 0]),
                  litInt 0,
                  app (C.Var fRec, [prim ("-", [C.Var n, litInt 1])]))))
            ],
              C.Let ([(y1, app (C.Var fSmall, [litInt 10]))],
                prim ("+", [app (C.Var fSmall, [C.Var y1]), app (C.Var fRec, [litInt 5])]))))
      }
      val inlRes = O.optimize (O.defaultOptions, inlProg)
      val () = L.check (#program inlRes)
      val () = check ("ScmOpt inlProg = 12",
        case I.runProgram (#program inlRes, I.defaultConfig) of
          I.Done (I.VInt k) => k = zi 12
        | _ => false)
      (* Small helper inc1 was inlined; recursive cnt was preserved cleanly *)
      val () = check ("ScmOpt small helper inlined away",
        not (List.exists (fn (inf : O.lam_info) => #name inf = SOME "inc1") (IntMap.values (#lamInfo inlRes))))

      (* 2. ScmOpt intra-procedural tag/type-flow + R7RS top-level $uninit + SetVar unboxing & CWV fusion *)
      val p = nv () val cns = nv ()
      val tagFlowProg : C.program = {
        globals = [],
        init =
          C.Let ([(p, prim ("cons", [litInt 42, litInt 99]))],
            C.If (prim ("pair?", [C.Var p]),
              prim ("car", [C.Var p]),
              litInt 0))
      }
      val tagRes = O.optimize (O.defaultOptions, tagFlowProg)
      val () = L.check (#program tagRes)
      val () = check ("ScmOpt tag flow eliminated pair? branch = 42",
        not (String.isSubstring "pair?" (ScmCoreText.show (#program tagRes)))
        andalso
        (case I.runProgram (#program tagRes, I.defaultConfig) of
           I.Done (I.VInt k) => k = zi 42
         | _ => false))

      val vBoxedTop = nv () val a1 = nv () val a2 = nv ()
      val r7rsBoxedCwv : C.program = {
        globals = [],
        init =
          C.LetrecStar ([
            (vBoxedTop, prim ("$uninit", []))
          ],
            C.Begin [
              C.SetVar (vBoxedTop, namedLam ("top_prod", [], C.Values [litInt 3, litInt 4])),
              C.CallWithValues (C.Var vBoxedTop, lam ([a1, a2], prim ("+", [C.Var a1, C.Var a2])), sp)
            ])
      }
      val r7rsRes = O.optimize (O.defaultOptions, r7rsBoxedCwv)
      val () = L.check (#program r7rsRes)
      val r7rsTxt = ScmCoreText.show (#program r7rsRes)
      val () = check ("R7RS top-level SetVar unboxed (no $box)",
        not (String.isSubstring "$box" r7rsTxt))
      val () = check ("R7RS top-level CWV fused contFree", #progContFree r7rsRes)
      val () = check ("R7RS top-level CWV result = 7",
        case I.runProgram (#program r7rsRes, I.defaultConfig) of
          I.Done (I.VInt k) => k = zi 7
        | _ => false)

      (* 3. Mid IR inspections: errFlag elision, predicate-in-if fusion, tag-flow in ScmToMid, JoinRec *)
      val savedTgt = !CompilerSettings.target
      val () = CompilerSettings.target := "registers"
      fun lowerDirectMid (prog : C.program) =
        M2M.lower ({
          support = NONE,
          evalSupport = NONE,
          optOptions = O.defaultOptions,
          importedProcs = [],
          importedGlobals = [],
          entry = M2M.EntryPrint,
          initRuntime = true
        }, prog)

      fun walkMidExp (onExp : Mid.exp -> unit) (e : Mid.exp) : unit =
        (onExp e;
         case e of
           Mid.Let (_, _, _, body) => walkMidExp onExp body
         | Mid.Fun (defs, body) =>
             (List.app (fn d => walkMidExp onExp (#body d)) defs; walkMidExp onExp body)
         | Mid.Join (_, _, jb, body) => (walkMidExp onExp jb; walkMidExp onExp body)
         | Mid.JoinRec (_, _, jb, body) => (walkMidExp onExp jb; walkMidExp onExp body)
         | Mid.If (_, t, f) => (walkMidExp onExp t; walkMidExp onExp f)
         | Mid.Handle (b, _, h) => (walkMidExp onExp b; walkMidExp onExp h)
         | Mid.Mark (_, body) => walkMidExp onExp body
         | Mid.Case (_, arms, def) =>
             (List.app (fn (_, ae) => walkMidExp onExp ae) arms;
              Option.app (walkMidExp onExp) def)
         | Mid.Jump _ => ()
         | Mid.Raise _ => ()
         | Mid.Return _ => ())

      fun walkMidProg (onExp : Mid.exp -> unit) (defs : Mid.program) : unit =
        List.app (fn d =>
          case d of
            Mid.Val (_, _, e) => walkMidExp onExp e
          | Mid.Funs fs => List.app (fn f => walkMidExp onExp (#body f)) fs
          | Mid.Do (_, e) => walkMidExp onExp e) defs

      fun tySame (a : Ty.ty, b : Ty.ty) : bool =
        case (Ty.view a, Ty.view b) of
          (Ty.Con (s1, _, args1), Ty.Con (s2, _, args2)) =>
            s1 = s2 andalso List.length args1 = List.length args2
            andalso ListPair.all tySame (args1, args2)
        | _ => false

      (* Total leaf call program should have ZERO rt_err_flag_ref Val cell *)
      val fTot = nv () val pTot = nv ()
      val totalProg : C.program = {
        globals = [],
        init =
          C.Let ([
            (fTot, namedLam ("tot_pair", [pTot],
              C.If (prim ("pair?", [C.Var pTot]),
                litBool true,
                prim ("eq?", [C.Var pTot, litInt 1]))))
          ],
            app (C.Var fTot, [prim ("cons", [litInt 1, litInt 2])]))
      }
      val lowTot = lowerDirectMid totalProg
      val hasErrFlagCell =
        List.exists (fn d =>
          case d of
            Mid.Val (_, (_, ty), _) => tySame (ty, Ty.refTy Ty.bool)
          | _ => false) (#mid lowTot)
      val () = check ("M7 errFlag elided on total calls & prims", not hasErrFlagCell)

      (* Nested predicate-in-if fusion + tag propagation in ScmToMid:
         unknown x tested with pair?; inside true branch second pair? / car elides tag check *)
      val unk = nv () val fPred = nv ()
      val predProg : C.program = {
        globals = [],
        init =
          C.Let ([
            (fPred, namedLam ("pred_fn", [unk],
              C.If (prim ("pair?", [C.Var unk]),
                C.If (prim ("pair?", [C.Var unk]),
                  litInt 1,
                  litInt 2),
                litInt 3)))
          ],
            app (C.Var fPred, [prim ("cons", [litInt 5, litInt 6])]))
      }
      val lowPred = lowerDirectMid predProg
      val predCaseCount = ref 0
      val () = walkMidProg (fn e => case e of Mid.Case _ => predCaseCount := !predCaseCount + 1 | _ => ()) (#mid lowPred)
      (* Only EntryPrint res check + at most 1 pair? Case on unk; never 2! *)
      val () = check ("M7 intra-proc tag flow + predicate fusion <= 2 Case nodes", !predCaseCount <= 2)

      (* Variant 7A JoinRec unboxed int + real accumulators *)
      val lpInt = nv () val ii = nv () val accI = nv ()
      val lpReal = nv () val ir = nv () val accR = nv ()
      val joinRecProg : C.program = {
        globals = [],
        init =
          C.LetrecStar ([
            (lpInt, namedLam ("sum_int", [ii, accI],
              C.If (prim ("=", [C.Var ii, litInt 0]),
                C.Var accI,
                app (C.Var lpInt, [prim ("-", [C.Var ii, litInt 1]),
                                   prim ("+", [C.Var accI, C.Var ii])])))),
            (lpReal, namedLam ("sum_real", [ir, accR],
              C.If (prim ("=", [C.Var ir, litInt 0]),
                C.Var accR,
                app (C.Var lpReal, [prim ("-", [C.Var ir, litInt 1]),
                                    prim ("*", [C.Var accR, C.Lit (C.CFlo 1.5)])]))))
          ],
            prim ("+", [
              app (C.Var lpInt, [litInt 10, litInt 0]),
              app (C.Var lpReal, [litInt 3, C.Lit (C.CFlo 2.0)])
            ]))
      }
      val savedJR = !M2M.joinRecLoops
      val () = M2M.joinRecLoops := true
      val lowJR = lowerDirectMid joinRecProg
      val jrIntCount = ref 0
      val jrRealCount = ref 0
      val () = walkMidProg (fn e =>
        case e of
          Mid.JoinRec (_, ps, _, _) =>
            (if List.exists (fn (_, t) => tySame (t, Ty.int)) ps then jrIntCount := !jrIntCount + 1 else ();
             if List.exists (fn (_, t) => tySame (t, MidBuilder.realTy)) ps then jrRealCount := !jrRealCount + 1 else ())
        | _ => ()) (#mid lowJR)
      val () = check ("M7 JoinRec emitted with unboxed Ty.int accumulators", !jrIntCount >= 1)
      val () = check ("M7 JoinRec emitted with unboxed Ty.real accumulator", !jrRealCount >= 1)
      val () = M2M.joinRecLoops := false
      val lowNoJR = lowerDirectMid joinRecProg
      val jrOffCount = ref 0
      val () = walkMidProg (fn e => case e of Mid.JoinRec _ => jrOffCount := !jrOffCount + 1 | _ => ()) (#mid lowNoJR)
      val () = check ("M7 joinRecLoops=false disables JoinRec", !jrOffCount = 0)
      val () = M2M.joinRecLoops := savedJR
      val () = CompilerSettings.target := savedTgt
    in
      ()
    end

  fun progM7JoinRecAndMv () : C.program =
    let
      val lpSum = nv () val i = nv () val acc = nv ()
      val lpFlo = nv () val n = nv () val x = nv ()
      val k = nv () val c1 = nv () val c2 = nv () val c3 = nv ()
      val topV = nv () val t1 = nv () val t2 = nv ()
      val vPred = nv () val vRes = nv ()
    in
      {
        globals = [],
        init =
          C.Let ([(topV, litVoid)],
            C.LetrecStar ([
              (lpSum, namedLam ("jr_sum", [i, acc],
                C.If (prim ("=", [C.Var i, litInt 0]),
                  C.Var acc,
                  app (C.Var lpSum, [prim ("-", [C.Var i, litInt 1]),
                                     prim ("+", [C.Var acc, C.Var i])])))),
              (lpFlo, namedLam ("jr_flo", [n, x],
                C.If (prim ("fx<=?", [C.Var n, litInt 0]),
                  C.Var x,
                  app (C.Var lpFlo, [prim ("fx-", [C.Var n, litInt 1]),
                                     prim ("+", [C.Var x, C.Lit (C.CFlo 0.5)])]))))
            ],
              C.Begin [
                C.SetVar (topV, namedLam ("top_mv", [], C.Values [litInt 10, litInt 20])),
                C.Let ([
                  (vPred,
                   C.Let ([(vRes, prim ("cons", [litInt 7, litInt 8]))],
                     C.If (prim ("not", [prim ("pair?", [C.Var vRes])]),
                       litInt 0,
                       C.If (prim ("positive?", [prim ("car", [C.Var vRes])]),
                         litInt 1,
                         litInt 2))))
                ],
                  prim ("list", [
                    app (C.Var lpSum, [litInt 100, litInt 0]),
                    app (C.Var lpFlo, [litInt 4, C.Lit (C.CFlo 1.0)]),
                    C.CallWithValues (C.Var topV, lam ([t1, t2], prim ("+", [C.Var t1, C.Var t2])), sp),
                    C.CallWithValues (
                      lam ([], C.CallCC (lam ([k],
                        C.DynamicWind (
                          lam ([], litVoid),
                          lam ([], app (C.Var k, [litInt 3, litInt 4, litInt 5])),
                          lam ([], C.Values [litInt 99, litInt 100]),
                          sp)), sp)),
                      lam ([c1, c2, c3], prim ("+", [C.Var c1, C.Var c2, C.Var c3])),
                      sp),
                    C.Var vPred
                  ]))
              ]))
      }
    end

  fun testFixnumTargetBounds () : unit =
    let
      val savedBits = !Target.intBits
      val two30 = IntInf.pow (IntInf.fromInt 2, 30)
      val two30m1 = IntInf.- (two30, IntInf.fromInt 1)
    in
      (Target.intBits := 31;
       check ("B46 31-bit fitsFixnum (2^30 - 1) is true", MidBuilder.fitsFixnum two30m1);
       check ("B46 31-bit fitsFixnum (2^30) is false", not (MidBuilder.fitsFixnum two30));
       Target.intBits := 63;
       check ("B46 63-bit fitsFixnum (2^30) is true", MidBuilder.fitsFixnum two30);
       Target.intBits := savedBits)
      handle e => (Target.intBits := savedBits; raise e)
    end
end

structure ScmLowerTestMain = Main (struct
  val name = "scm-lower"
  val tests = Test.describe "scm-lower" [
    Test.it "scm-opt" ScmLowerTest.testScmOpt,
    Test.it "tak" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("tak", ScmLowerTest.progTak (), SOME "7");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "fib" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("fib", ScmLowerTest.progFib (), SOME "17711");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "many-parameters" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("many_params", ScmLowerTest.progManyParams (), SOME "20");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "deep-tail-100k" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("deep_tail", ScmLowerTest.progDeepTail (), SOME "300000");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "ctak" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("ctak", ScmLowerTest.progCtak (), SOME "3");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "yin-yang" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("yin_yang", ScmLowerTest.progYinYang (), NONE);
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "dynamic-wind" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("dyn_wind", ScmLowerTest.progDynWind (), NONE);
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "values-cwv" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("values", ScmLowerTest.progValues (), SOME "(6 5 60)");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "exceptions-continuable" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("exceptions", ScmLowerTest.progExceptions (), SOME "(999 43 127)");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "cyclic-case-lambda-globals" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("cyclic", ScmLowerTest.progCyclicCaseGlobals (), SOME "(77 #t 88 #t 10 15 5)");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "case-lambda-atleast0" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("case_atleast0", ScmLowerTest.progCaseLamAtLeast0 (), SOME "(100 101 34 103 105 0 15 2)");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "flonum-fast-path" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("flo", ScmLowerTest.progFlo (),
         SOME "(#t #t #t #t #f #t #f #f #f #f #t #f #t #t #t 3 7)");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "values-twins" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("values_twins", ScmLowerTest.progValuesTwins (),
         SOME "((10 4) 5000150000 2 999 9 40 (11 12))");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "o0-aliasing" (fn () =>
      (ScmLowerTest.testO0Aliasing ();
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "separate-units" (fn () =>
      (ScmLowerTest.testSeparateUnits ();
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "m7-opt-and-mid" ScmLowerTest.testM7OptAndMid,
    Test.it "m7-joinrec-and-mv" (fn () =>
      (ScmLowerTest.verifyAcrossAllBackends ("m7_joinrec_mv", ScmLowerTest.progM7JoinRecAndMv (),
         SOME "(5050 3.0 30 12 1)");
       ScmLowerTest.cleanupTempDirs ())
      handle e => (ScmLowerTest.cleanupTempDirs (); raise e)),
    Test.it "fixnum-target-bounds" ScmLowerTest.testFixnumTargetBounds,
    Test.it "places" ScmLowerTest.testPlaces
  ]
end)
val () = ScmLowerTestMain.main ()

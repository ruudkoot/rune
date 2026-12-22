(* libraries: collections binary unicode digest rational math random bdd json io sexpr test/unit *)
(* Unit and multi-backend verification tests for Milestone M8:
   `ClOpt`, 100% direct-style `ClToMid`, and per-unit `.rbu` compilation
   (docs/plans/language/lisp.md, D19-D22, M8). *)
structure ClLowerTest =
struct
  structure C = ClCore
  structure L = ClCoreLint
  structure I = ClInterp
  structure O = ClOpt
  structure M2M = ClToMid
  structure Abi = ClSupportAbi

  val check = Expect.that
  val sp = C.noSpan
  val vmHeapLimitFlag = "--heap-limit 536870912"

  local
    val nextId = ref 1000
  in
    fun freshId () = (nextId := !nextId + 1; !nextId)
  end

  fun clSym nm : C.sym_ref = {pkg = SOME "COMMON-LISP", name = nm}
  fun usrSym nm : C.sym_ref = {pkg = SOME "COMMON-LISP-USER", name = nm}
  fun kwSym nm : C.sym_ref = {pkg = SOME "KEYWORD", name = nm}

  fun litFix (n : int) = C.Lit (C.CFix (IntInf.fromInt n))
  fun litSym sr = C.Lit (C.CSym sr)
  val litNil = C.Lit C.CNil
  val litT = C.Lit C.CT
  fun litStr s = C.Lit (C.CStr s)
  fun litChar c = C.Lit (C.CChar (Char.ord c))

  fun simpleSpec (ps : int list) : C.lambda_spec = {
    req = ps,
    opt = [],
    rest = NONE,
    key = [],
    allowOtherKeys = false,
    aux = []
  }

  fun mkLam (nameOpt : C.fun_name option, ps : int list, body : C.cl_exp) : C.cl_lam = {
    id = freshId (),
    name = nameOpt,
    spec = simpleSpec ps,
    body = body,
    span = sp
  }

  fun mkComplexLam (nameOpt : C.fun_name option, spec : C.lambda_spec, body : C.cl_exp) : C.cl_lam = {
    id = freshId (),
    name = nameOpt,
    spec = spec,
    body = body,
    span = sp
  }

  fun defunExp (sr : C.sym_ref, ps : int list, body : C.cl_exp) : C.cl_exp =
    C.PrimOp ("$defun", [litSym sr, C.Lam (mkLam (SOME (C.FunSym sr), ps, body))], sp)

  fun defunComplexExp (sr : C.sym_ref, spec : C.lambda_spec, body : C.cl_exp) : C.cl_exp =
    C.PrimOp ("$defun", [litSym sr, C.Lam (mkComplexLam (SOME (C.FunSym sr), spec, body))], sp)

  fun appFun (sr : C.sym_ref, args : C.cl_exp list) =
    C.App (C.FunRef (C.FunSym sr), args, sp)

  fun prim (nm : string, args : C.cl_exp list) =
    C.PrimOp (nm, args, sp)

  fun mkProg (e : C.cl_exp) : C.program = {
    package = SOME "COMMON-LISP-USER",
    decls = [],
    init = e
  }

  fun shellQuote (s : string) : string =
    let
      fun esc #"\"" = "\\\""
        | esc #"\\" = "\\\\"
        | esc #"$" = "\\$"
        | esc #"`" = "\\`"
        | esc c = String.str c
    in
      "\"" ^ String.translate esc s ^ "\""
    end

  fun trimStr (s : string) : string =
    let
      fun isWs c = c = #" " orelse c = #"\n" orelse c = #"\r" orelse c = #"\t"
      val n = String.size s
      fun left i = if i < n andalso isWs (String.sub (s, i)) then left (i + 1) else i
      fun right i = if i > 0 andalso isWs (String.sub (s, i - 1)) then right (i - 1) else i
      val l = left 0
      val r = right n
    in
      if l >= r then "" else String.substring (s, l, r - l)
    end

  fun normalizeLines (s : string) : string =
    let
      val lines = String.fields (fn c => c = #"\n") s
      val clean = List.map trimStr lines
      val nonEmpty = List.filter (fn l => l <> "") clean
    in
      String.concatWith "\n" nonEmpty
    end

  fun runCmd (cmd : string) : OS.Process.status * string =
    let
      val outFile = OS.FileSys.tmpName ()
      val fullCmd = cmd ^ " > " ^ shellQuote outFile ^ " 2>&1"
      val st = OS.Process.system fullCmd
      val text =
        let
          val ins = TextIO.openIn outFile
          val s = TextIO.inputAll ins
        in
          TextIO.closeIn ins;
          s
        end handle _ => ""
      val () = OS.FileSys.remove outFile handle _ => ()
    in
      (st, text)
    end

  fun needCmd (label : string, cmd : string) : string =
    let val (st, out) = runCmd cmd in
      if OS.Process.isSuccess st then normalizeLines out
      else raise Fail (label ^ " failed (" ^ cmd ^ "):\n" ^ out)
    end

  fun mkTempDir (prefix : string) : string =
    let
      val base = OS.FileSys.tmpName ()
      val dir = base ^ "_" ^ prefix
    in
      OS.FileSys.mkDir dir;
      dir
    end

  fun interpOutcomeToStr (name : string, prog : C.program) : string =
    case I.runProgram (prog, I.defaultConfig) of
      I.Done vs => normalizeLines (String.concatWith "\n" (List.map I.valueToString vs))
    | I.Uncaught v => Expect.fail (name ^ " ClInterp uncaught: " ^ I.valueToString v)
    | I.StepLimit => Expect.fail (name ^ " ClInterp StepLimit")

  (* way: a target's bytecode, or native code, an executable *)
  fun compileLowerProgram (way : string, level : int, optOpts : O.options, prog : C.program, outPath : string) : unit =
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
        optOptions = optOpts,
        importedFuns = [],
        entry = M2M.EntryPrint,
        initRuntime = true
      }
    in
      (CompilerSettings.target := tgt;
       CompilerSettings.native := native;
       Pass.level := level;
       Pass.lintGiven := SOME 2;
       M2M.compileAndLinkWhole (opts, prog, outPath);
       MidNative.write (outPath, Fail);
       restore ())
      handle e => (restore (); raise e)
    end

  val o0OptOptions : O.options = {
    assignConv = false,
    foldConstants = false,
    fuseMV = false,
    specializePrims = false,
    betaReduce = false,
    pruneDeadCont = false,
    analyzeEscapes = true,
    analyzeMV = true
  }

  fun verifyAcrossAllBackends (name : string, prog : C.program, expectedOpt : string option) : unit =
    let
      val () = L.check prog
      val expected = interpOutcomeToStr (name, prog)
      val () =
        case expectedOpt of
          SOME exp => Expect.eq (fn s => s) (name ^ " ClInterp expected", normalizeLines exp, fn () => expected)
        | NONE => ()

      (* Check MidLint & MidText.roundTrip directly on lowered program *)
      val lowered = M2M.lower (M2M.defaultOptions, prog)
      val savedWhole = !Pass.whole
      val savedImp = !MidLint.importedScheme
      val impSchemes =
        List.foldl (fn ((st, _, sc, _), m) => IntMap.insert (m, st, sc))
                   IntMap.empty (#imports lowered)
      val () =
        (Pass.whole := false;
         MidLint.importedScheme := (fn g => IntMap.find (impSchemes, g));
         MidLint.check (#mid lowered);
         MidText.roundTrip (#mid lowered);
         Pass.whole := savedWhole;
         MidLint.importedScheme := savedImp)
        handle e => (Pass.whole := savedWhole; MidLint.importedScheme := savedImp; raise e)

      val dir = mkTempDir ("cl_lower_" ^ name)
      val regO2 = dir ^ "/p_reg_o2.rbc"
      val regO0 = dir ^ "/p_reg_o0.rbc"
      val stkO2 = dir ^ "/p_stk_o2.rbc"
      val stkO0 = dir ^ "/p_stk_o0.rbc"
      val exe = dir ^ "/p_native"
    in
      compileLowerProgram ("registers", 2, O.defaultOptions, prog, regO2);
      compileLowerProgram ("registers", 0, o0OptOptions, prog, regO0);
      compileLowerProgram ("stack", 2, O.defaultOptions, prog, stkO2);
      compileLowerProgram ("stack", 0, o0OptOptions, prog, stkO0);
      compileLowerProgram ("native", 2, O.defaultOptions, prog, exe);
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

  (* ---- ClOpt unit tests ---- *)

  fun testClOpt () : unit =
    let
      (* 1. Local vs escaping Block & Tagbody rules *)
      val bLoc = freshId ()
      val bUwp = freshId ()
      val bTb = freshId ()
      val bClos = freshId ()
      val tbLoc = freshId ()
      val tbEsc = freshId ()
      val tag1 = freshId ()
      val tag2 = freshId ()

      val escProg = mkProg (C.Progn [
        (* Local block *)
        C.Block {id = bLoc, name = usrSym "B-LOC", escapes = true, span = sp,
                 body = C.ReturnFrom {id = bLoc, value = litFix 1, span = sp}},
        (* Block crossed by UnwindProtect -> escapes *)
        C.Block {id = bUwp, name = usrSym "B-UWP", escapes = false, span = sp,
                 body = C.UnwindProtect (
                   C.ReturnFrom {id = bUwp, value = litFix 2, span = sp},
                   litNil, sp)},
        (* Block crossed by Tagbody boundary -> escapes *)
        C.Block {id = bTb, name = usrSym "B-TB", escapes = false, span = sp,
                 body = C.Tagbody {
                   id = tbLoc, escapes = true, span = sp,
                   entry = litNil,
                   segments = [(tag1, C.TagSym (usrSym "T1"),
                                C.ReturnFrom {id = bTb, value = litFix 3, span = sp})]}},
        (* Block captured in closure -> escapes *)
        C.Block {id = bClos, name = usrSym "B-CLOS", escapes = false, span = sp,
                 body = C.Lam (mkLam (NONE, [], C.ReturnFrom {id = bClos, value = litFix 4, span = sp}))},
        (* Tagbody crossed by SpecBind -> escapes *)
        C.Tagbody {
          id = tbEsc, escapes = false, span = sp,
          entry = C.Go {tagbodyId = tbEsc, segId = tag2, span = sp},
          segments = [(tag2, C.TagSym (usrSym "T2"),
                       C.SpecBind ([(usrSym "*X*", litFix 1)],
                         C.Go {tagbodyId = tbEsc, segId = tag2, span = sp}))]}
      ])

      val marked = O.markEscapes escProg
      fun findEscBlocks (e : C.cl_exp, acc) =
        case e of
          C.Block {id, escapes, body, ...} => findEscBlocks (body, (id, escapes) :: acc)
        | C.Progn es => List.foldl findEscBlocks acc es
        | _ => acc
      val bEscs = findEscBlocks (#init marked, [])
      fun blockEscOf target =
        case List.find (fn (i, _) => i = target) bEscs of
          SOME (_, b) => b
        | NONE => raise Fail ("missing block " ^ Int.toString target)
      val () = check ("bLoc becomes local", not (blockEscOf bLoc))
      val () = check ("bUwp marked escaping", blockEscOf bUwp)
      val () = check ("bTb across tagbody marked escaping", blockEscOf bTb)
      val () = check ("bClos across Lam marked escaping", blockEscOf bClos)

      fun findTagEsc (target, e : C.cl_exp) =
        case e of
          C.Tagbody {id, escapes, entry, segments, ...} =>
            if id = target then SOME escapes
            else
              (case findTagEsc (target, entry) of
                 SOME r => SOME r
               | NONE => List.foldl (fn ((_, _, b), NONE) => findTagEsc (target, b) | (_, r) => r) NONE segments)
        | C.Block {body, ...} => findTagEsc (target, body)
        | C.Progn es => List.foldl (fn (x, NONE) => findTagEsc (target, x) | (_, r) => r) NONE es
        | _ => NONE
      val () = check ("tbLoc local", findTagEsc (tbLoc, #init marked) = SOME false)
      val () = check ("tbEsc across SpecBind escaping", findTagEsc (tbEsc, #init marked) = SOME true)

      (* 2. Constant folding, dead-cont pruning, MV fusion, touchesMV, evalReachable *)
      val x = freshId ()
      val a = freshId ()
      val b = freshId ()
      val lamId = freshId ()
      val foldProg = mkProg (
        C.Let ([(x, C.If (litNil, litFix 999, prim ("+", [litFix 1, litFix 2, litFix 3])))],
          C.MVCall (
            C.Lam {
              id = lamId, name = NONE,
              spec = {
                req = [],
                opt = [{var = a, init = litNil, suppliedP = NONE},
                       {var = b, init = litNil, suppliedP = NONE}],
                rest = NONE, key = [], allowOtherKeys = false, aux = []
              },
              body = prim ("+", [C.LexRef x, prim ("+", [C.LexRef a, C.LexRef b])]),
              span = sp
            },
            [C.Values [litFix 10, litFix 20]],
            sp)))
      val res = O.optimize (O.defaultOptions, foldProg)
      val () = L.checkPhase L.PostLower (#program res)
      val () = check ("MV fusion produces 36",
        case I.runProgram (#program res, I.defaultConfig) of
          I.Done [I.VFix z] => z = IntInf.fromInt 36
        | _ => false)
      val () = check ("not evalReachable for foldProg", not (#evalReachable res))

      val evalProg = mkProg (prim ("eval", [litFix 1]))
      val () = check ("evalReachable true when eval used", O.isEvalReachable evalProg)

      (* 3. touchesMV analysis on pure fixnum recursion *)
      val takSym = usrSym "TAK"
      val tx = freshId () val ty = freshId () val tz = freshId ()
      val takLam = mkLam (SOME (C.FunSym takSym), [tx, ty, tz],
        C.If (prim ("<", [C.LexRef ty, C.LexRef tx]),
          appFun (takSym, [
            appFun (takSym, [prim ("1-", [C.LexRef tx]), C.LexRef ty, C.LexRef tz]),
            appFun (takSym, [prim ("1-", [C.LexRef ty]), C.LexRef tz, C.LexRef tx]),
            appFun (takSym, [prim ("1-", [C.LexRef tz]), C.LexRef tx, C.LexRef ty])
          ]),
          C.LexRef tz))
      val takRecLamId = #id takLam
      val fVar = freshId ()
      val pureRecProg = mkProg (
        C.Labels ([(fVar, {id = takRecLamId, name = NONE, spec = simpleSpec [tx, ty, tz],
                           body = C.If (prim ("<", [C.LexRef ty, C.LexRef tx]),
                             C.App (C.LexRef fVar, [
                               C.App (C.LexRef fVar, [prim ("1-", [C.LexRef tx]), C.LexRef ty, C.LexRef tz], sp),
                               C.App (C.LexRef fVar, [prim ("1-", [C.LexRef ty]), C.LexRef tz, C.LexRef tx], sp),
                               C.App (C.LexRef fVar, [prim ("1-", [C.LexRef tz]), C.LexRef tx, C.LexRef ty], sp)
                             ], sp),
                             C.LexRef tz),
                           span = sp})],
          C.App (C.LexRef fVar, [litFix 12, litFix 6, litFix 2], sp)))
      val pureRes = O.optimize (O.defaultOptions, pureRecProg)
      val () = check ("pure labels tak does not touch MV", not (#progTouchesMV pureRes))
    in
      ()
    end

  (* ---- Multi-backend execution tests ---- *)

  fun testTak () : unit =
    let
      val takSym = usrSym "TAK"
      val x = freshId () val y = freshId () val z = freshId ()
      val prog = mkProg (C.Progn [
        defunExp (takSym, [x, y, z],
          C.If (prim ("<", [C.LexRef y, C.LexRef x]),
            appFun (takSym, [
              appFun (takSym, [prim ("1-", [C.LexRef x]), C.LexRef y, C.LexRef z]),
              appFun (takSym, [prim ("1-", [C.LexRef y]), C.LexRef z, C.LexRef x]),
              appFun (takSym, [prim ("1-", [C.LexRef z]), C.LexRef x, C.LexRef y])
            ]),
            C.LexRef z)),
        appFun (takSym, [litFix 18, litFix 12, litFix 6])
      ])
    in
      verifyAcrossAllBackends ("tak", prog, SOME "7")
    end

  fun testStak () : unit =
    let
      val sx = usrSym "*SX*" val sy = usrSym "*SY*" val sz = usrSym "*SZ*"
      val stakSym = usrSym "STAK-AUX"
      val prog = mkProg (C.Progn [
        defunExp (stakSym, [],
          C.If (prim ("not", [prim ("<", [C.SpecRef sy, C.SpecRef sx])]),
            C.SpecRef sz,
            let
              val v1 =
                C.SpecBind ([(sx, prim ("1-", [C.SpecRef sx]))], appFun (stakSym, []))
              val v2 =
                C.SpecBind ([(sx, prim ("1-", [C.SpecRef sy])),
                             (sy, C.SpecRef sz),
                             (sz, C.SpecRef sx)],
                            appFun (stakSym, []))
              val v3 =
                C.SpecBind ([(sx, prim ("1-", [C.SpecRef sz])),
                             (sy, C.SpecRef sx),
                             (sz, C.SpecRef sy)],
                            appFun (stakSym, []))
            in
              C.SpecBind ([(sx, v1), (sy, v2), (sz, v3)], appFun (stakSym, []))
            end)),
        C.SpecBind ([(sx, litFix 18), (sy, litFix 12), (sz, litFix 6)],
          appFun (stakSym, []))
      ])
    in
      verifyAcrossAllBackends ("stak", prog, SOME "7")
    end

  fun testBlocksAndExits () : unit =
    let
      (* Local non-tail return-from + escaping across unwind-protect + escaping across tagbody
         + expired extent CONTROL-ERROR caught via $handler-bind *)
      val b1 = freshId ()
      val b2 = freshId ()
      val b3 = freshId ()
      val b4 = freshId ()
      val bOuter = freshId ()
      val tb1 = freshId ()
      val t1 = freshId ()
      val f = freshId ()
      val log = freshId ()
      val c = freshId ()
      val blk1 =
        C.Block {id = b1, name = usrSym "B1", escapes = false, span = sp,
                 body = prim ("+", [litFix 1, C.ReturnFrom {id = b1, value = litFix 41, span = sp}])}
      val blk2 =
        C.Let ([(log, litFix 0)],
          C.Progn [
            C.Let ([(c,
              C.Block {id = b2, name = usrSym "B2", escapes = false, span = sp,
                       body = C.UnwindProtect (
                         C.ReturnFrom {id = b2, value = litFix 10, span = sp},
                         C.LexSet (log, prim ("+", [C.LexRef log, litFix 5])),
                         sp)})],
              prim ("+", [C.LexRef c, C.LexRef log]))
          ])
      val blk3 =
        C.Block {id = b3, name = usrSym "B3", escapes = false, span = sp,
                 body = C.Tagbody {
                   id = tb1, escapes = false, span = sp,
                   entry = C.Go {tagbodyId = tb1, segId = t1, span = sp},
                   segments = [(t1, C.TagSym (usrSym "T1"),
                                C.ReturnFrom {id = b3, value = litFix 22, span = sp})]}}
      val expiredCheck =
        C.Let ([(f, litNil)],
          C.Progn [
            C.Block {id = b4, name = usrSym "DEAD-BLK", escapes = false, span = sp,
                     body = C.LexSet (f, C.Lam (mkLam (NONE, [],
                              C.ReturnFrom {id = b4, value = litFix 99, span = sp})))},
            C.Block {id = bOuter, name = usrSym "CAUGHT", escapes = false, span = sp,
                     body = prim ("$handler-bind", [
                       prim ("list", [
                         prim ("cons", [
                           litSym (clSym "CONTROL-ERROR"),
                           C.Lam (mkLam (NONE, [c], C.ReturnFrom {id = bOuter, value = litFix 777, span = sp}))
                         ])
                       ]),
                       C.Lam (mkLam (NONE, [], C.App (C.LexRef f, [], sp)))
                     ])}
          ])
      val prog = mkProg (prim ("list", [blk1, blk2, blk3, expiredCheck]))
    in
      verifyAcrossAllBackends ("blocks_and_exits", prog, SOME "(41 15 22 777)")
    end

  fun testTagbodyLoops () : unit =
    let
      val tb1 = freshId () val tLoop1 = freshId () val tDone1 = freshId ()
      val i1 = freshId () val s1 = freshId ()
      val localLoop =
        C.Let ([(i1, litFix 1), (s1, litFix 0)],
          C.Progn [
            C.Tagbody {
              id = tb1, escapes = false, span = sp,
              entry = litNil,
              segments = [
                (tLoop1, C.TagSym (usrSym "LOOP"),
                 C.If (prim (">", [C.LexRef i1, litFix 100]),
                   prim ("+", [litFix 1, C.Go {tagbodyId = tb1, segId = tDone1, span = sp}]),
                   C.Progn [
                     C.LexSet (s1, prim ("+", [C.LexRef s1, C.LexRef i1])),
                     C.LexSet (i1, prim ("1+", [C.LexRef i1])),
                     C.Go {tagbodyId = tb1, segId = tLoop1, span = sp}
                   ])),
                (tDone1, C.TagSym (usrSym "DONE"), litNil)
              ]},
            C.LexRef s1
          ])

      (* Escaping tagbody: Go across UnwindProtect + closure *)
      val tb2 = freshId () val tStep = freshId () val tEnd = freshId ()
      val acc = freshId () val n = freshId ()
      val escLoop =
        C.Let ([(acc, litFix 0), (n, litFix 0)],
          C.Progn [
            C.Tagbody {
              id = tb2, escapes = false, span = sp,
              entry = C.Go {tagbodyId = tb2, segId = tStep, span = sp},
              segments = [
                (tStep, C.TagSym (usrSym "STEP"),
                 C.If (prim (">=", [C.LexRef n, litFix 4]),
                   C.Go {tagbodyId = tb2, segId = tEnd, span = sp},
                   C.UnwindProtect (
                     C.Progn [
                       C.LexSet (n, prim ("1+", [C.LexRef n])),
                       C.App (C.Lam (mkLam (NONE, [], C.Go {tagbodyId = tb2, segId = tStep, span = sp})), [], sp)
                     ],
                     C.LexSet (acc, prim ("+", [C.LexRef acc, litFix 10])),
                     sp))),
                (tEnd, C.TagSym (usrSym "END"), litNil)
              ]},
            C.LexRef acc
          ])
    in
      verifyAcrossAllBackends ("tagbody_loops", mkProg (prim ("list", [localLoop, escLoop])), SOME "(5050 40)")
    end

  fun testCatchThrowAndUnwindMV () : unit =
    let
      val log = freshId ()
      val x = freshId () val y = freshId () val z = freshId ()
      val x2 = freshId () val y2 = freshId () val z2 = freshId ()
      val q = freshId () val r = freshId ()
      val mvBindSpec = fn vs => {
        req = [],
        opt = List.map (fn v => {var = v, init = litNil, suppliedP = NONE}) vs,
        rest = NONE, key = [], allowOtherKeys = false, aux = []
      }
      (* (catch 'k (unwind-protect (throw 'k (values 10 20 30)) (setq log 99) (values 1 2))) *)
      val caughtMV =
        C.Let ([(log, litFix 0)],
          C.MVCall (
            C.Lam (mkComplexLam (NONE, mvBindSpec [x, y, z],
              prim ("list", [C.LexRef x, C.LexRef y, C.LexRef z, C.LexRef log]))),
            [C.Catch (litSym (usrSym "K"),
               C.UnwindProtect (
                 C.Throw (litSym (usrSym "K"), C.Values [litFix 10, litFix 20, litFix 30], sp),
                 C.Progn [C.LexSet (log, litFix 99), C.Values [litFix 1, litFix 2]],
                 sp),
               sp)],
            sp))

      (* Fused MVB over floor + MVProg1 over 3 values + non-local cleanup override *)
      val bOv = freshId ()
      val prog = mkProg (prim ("list", [
        caughtMV,
        C.MVCall (
          C.Lam (mkComplexLam (NONE, mvBindSpec [q, r],
            prim ("list", [C.LexRef q, C.LexRef r]))),
          [prim ("floor", [litFix 17, litFix 5])],
          sp),
        C.MVCall (
          C.Lam (mkComplexLam (NONE, mvBindSpec [x2, y2, z2],
            prim ("+", [C.LexRef x2, C.LexRef y2, C.LexRef z2]))),
          [C.MVProg1 (C.Values [litFix 100, litFix 200, litFix 300],
                      [C.Values [litFix 1, litFix 2]])],
          sp),
        C.Block {id = bOv, name = usrSym "OV", escapes = false, span = sp,
                 body = C.Catch (litSym (usrSym "OUTER"),
                   C.UnwindProtect (
                     C.Throw (litSym (usrSym "OUTER"), litFix 111, sp),
                     C.ReturnFrom {id = bOv, value = litFix 222, span = sp},
                     sp),
                   sp)}
      ]))
    in
      verifyAcrossAllBackends ("catch_throw_mv", prog, SOME "((10 20 30 99) (3 2) 600 222)")
    end

  fun testProgvAndNonUnwindingConditions () : unit =
    let
      val sx = usrSym "*PROGV-X*"
      val sy = usrSym "*PROGV-Y*"
      val cVar1 = freshId ()
      val cVar2 = freshId ()
      val cVar3 = freshId ()
      val bH = freshId ()
      val bR = freshId ()
      val prog = mkProg (prim ("list", [
        C.Progv (prim ("list", [litSym sx, litSym sy]),
                 prim ("list", [litFix 30]),
                 prim ("list", [C.SpecRef sx, prim ("$boundp", [litSym sy])])),
        (* Non-unwinding handler returning normally from signal *)
        C.Block {id = bH, name = usrSym "BH", escapes = false, span = sp,
                 body = prim ("$handler-bind", [
                   prim ("list", [
                     prim ("cons", [
                       litSym (clSym "CONDITION"),
                       C.Lam (mkLam (NONE, [cVar1], litFix 5))
                     ])
                   ]),
                   C.Lam (mkLam (NONE, [],
                     C.Progn [
                       prim ("$signal", [litStr "soft warning"]),
                       litFix 88
                     ]))
                 ])},
        (* Restart invoked by non-unwinding handler (restart-case style block return) *)
        C.Block {id = bR, name = usrSym "BR", escapes = false, span = sp,
                 body = prim ("$restart-bind", [
                   prim ("list", [
                     prim ("list", [
                       litSym (clSym "USE-VALUE"),
                       C.Lam (mkLam (NONE, [cVar2],
                         C.ReturnFrom {id = bR, value = C.LexRef cVar2, span = sp}))
                     ])
                   ]),
                   C.Lam (mkLam (NONE, [],
                     prim ("$handler-bind", [
                       prim ("list", [
                         prim ("cons", [
                           litSym (clSym "SIMPLE-ERROR"),
                           C.Lam (mkLam (NONE, [cVar3],
                             prim ("$invoke-restart", [litSym (clSym "USE-VALUE"), litFix 42])))
                         ])
                       ]),
                       C.Lam (mkLam (NONE, [], prim ("$error", [litStr "recoverable"])))
                     ])))
                 ])}
      ]))
    in
      verifyAcrossAllBackends ("progv_conds", prog, SOME "((30 NIL) 88 42)")
    end

  fun testLtvSetfComplexLambdaAndCycle () : unit =
    let
      val fnSym = usrSym "GET-CELL"
      val boxSym = usrSym "BOX-VAL"
      val kFn = usrSym "KW-TEST"
      val v1 = freshId () val v2 = freshId ()
      val v1b = freshId ()
      val pA = freshId () val pB = freshId () val pSupB = freshId ()
      val pRest = freshId () val pK = freshId () val pAux = freshId ()
      val ltvId1 = freshId ()
      val ltvId2 = freshId ()

      val cycGraph = C.CGraph {
        root = 0,
        nodes = Vector.fromList [
          C.GCons (1, 0),
          C.GAtom (C.CFix (IntInf.fromInt 7))
        ]
      }
      val cycV = freshId ()

      val prog = mkProg (C.Progn [
        (* LoadTimeValue evaluated once across repeated calls + nested LTV *)
        defunExp (fnSym, [],
          C.LoadTimeValue {
            id = ltvId2,
            form = prim ("cons", [
              C.LoadTimeValue {id = ltvId1, form = prim ("+", [litFix 10, litFix 20]), readOnly = true, span = sp},
              litFix 99
            ]),
            readOnly = false,
            span = sp
          }),
        (* (setf box-val) *)
        C.PrimOp ("$defun", [
          C.Lit (C.CCons (C.CSym (clSym "SETF"), C.CCons (C.CSym boxSym, C.CNil))),
          C.Lam (mkLam (SOME (C.FunSetf boxSym), [v1, v2],
            prim ("car", [prim ("rplaca", [C.LexRef v2, C.LexRef v1])])))
        ], sp),
        (* Complex lambda list: req + opt(supplied) + rest + key + allow-other-keys + aux *)
        defunComplexExp (kFn, {
          req = [pA],
          opt = [{var = pB, init = litFix 5, suppliedP = SOME pSupB}],
          rest = SOME pRest,
          key = [{key = kwSym "MULT", var = pK, init = litFix 2, suppliedP = NONE}],
          allowOtherKeys = true,
          aux = [{var = pAux, init = prim ("+", [C.LexRef pA, C.LexRef pB])}]
        }, prim ("list", [C.LexRef pAux, C.LexRef pSupB, C.LexRef pK, C.LexRef pRest])),
        C.Let ([(v1, prim ("cons", [litFix 1, litFix 2])),
                (cycV, C.Lit cycGraph)],
          C.Progn [
            C.App (C.FunRef (C.FunSetf boxSym), [litFix 55, C.LexRef v1], sp),
            prim ("list", [
              prim ("eq", [appFun (fnSym, []), appFun (fnSym, [])]),
              prim ("car", [appFun (fnSym, [])]),
              prim ("$fdefinition", [C.Lit (C.CCons (C.CSym (clSym "SETF"), C.CCons (C.CSym boxSym, C.CNil)))]),
              prim ("car", [C.LexRef v1]),
              appFun (kFn, [litFix 3, litFix 4, litSym (kwSym "MULT"), litFix 10, litSym (kwSym "EXTRA"), litFix 9]),
              prim ("eq", [C.LexRef cycV, prim ("cdr", [C.LexRef cycV])])
            ])
          ])
      ])
      (* Replace $fdefinition check with call using funcall since closure print names vary across hosts?
         Wait: FunSetf prints #<FUNCTION (SETF COMMON-LISP-USER::BOX-VAL)> identically in ClInterp & ClSupport!
         Wait: check ClInterp vs ClSupport function print format before asserting exact string. *)
      val progNoFunPrint = mkProg (C.Progn [
        defunExp (fnSym, [],
          C.LoadTimeValue {
            id = ltvId2,
            form = prim ("cons", [
              C.LoadTimeValue {id = ltvId1, form = prim ("+", [litFix 10, litFix 20]), readOnly = true, span = sp},
              litFix 99
            ]),
            readOnly = false,
            span = sp
          }),
        C.PrimOp ("$defun", [
          C.Lit (C.CCons (C.CSym (clSym "SETF"), C.CCons (C.CSym boxSym, C.CNil))),
          C.Lam (mkLam (SOME (C.FunSetf boxSym), [v1, v2],
            prim ("car", [prim ("rplaca", [C.LexRef v2, C.LexRef v1])])))
        ], sp),
        defunComplexExp (kFn, {
          req = [pA],
          opt = [{var = pB, init = litFix 5, suppliedP = SOME pSupB}],
          rest = SOME pRest,
          key = [{key = kwSym "MULT", var = pK, init = litFix 2, suppliedP = NONE}],
          allowOtherKeys = true,
          aux = [{var = pAux, init = prim ("+", [C.LexRef pA, C.LexRef pB])}]
        }, prim ("list", [C.LexRef pAux, C.LexRef pSupB, C.LexRef pK, C.LexRef pRest])),
        C.Let ([(v1b, prim ("cons", [litFix 1, litFix 2])),
                (cycV, C.Lit cycGraph)],
          C.Progn [
            C.App (C.FunRef (C.FunSetf boxSym), [litFix 55, C.LexRef v1b], sp),
            prim ("funcall", [
              prim ("$fdefinition", [C.Lit (C.CCons (C.CSym (clSym "SETF"), C.CCons (C.CSym boxSym, C.CNil)))]),
              litFix 66,
              C.LexRef v1b
            ]),
            prim ("list", [
              prim ("eq", [appFun (fnSym, []), appFun (fnSym, [])]),
              prim ("car", [appFun (fnSym, [])]),
              prim ("car", [C.LexRef v1b]),
              appFun (kFn, [litFix 3, litFix 4, litSym (kwSym "MULT"), litFix 10, litSym (kwSym "EXTRA"), litFix 9]),
              prim ("eq", [C.LexRef cycV, prim ("cdr", [C.LexRef cycV])])
            ])
          ])
      ])
      val _ = prog
    in
      verifyAcrossAllBackends ("ltv_setf_complex_cycle", progNoFunPrint,
        SOME "(T 30 66 (7 T 10 (:MULT 10 :EXTRA 9)) T)")
    end

  fun testRealPrecision () : unit =
    let
      val sqrt2 = 1.4142135623730951
      val trunc12 = 1.41421356237
      val sflo = 1.4142135
      val prog = mkProg (prim ("list", [
        prim ("=", [C.Lit (C.CDFloat sqrt2), prim ("sqrt", [C.Lit (C.CDFloat 2.0)])]),
        prim ("=", [C.Lit (C.CDFloat (~sqrt2)), prim ("-", [prim ("sqrt", [C.Lit (C.CDFloat 2.0)])])]),
        prim ("not", [prim ("=", [C.Lit (C.CDFloat sqrt2), C.Lit (C.CDFloat trunc12)])]),
        prim ("single-float-p", [C.Lit (C.CSFloat sflo)])
      ]))
      val printProg = mkProg (C.Lit (C.CDFloat sqrt2))
      val dir = mkTempDir "cl_lower_real_exact"
      val regOut = dir ^ "/real_reg.rbc"
      val stkOut = dir ^ "/real_stk.rbc"
    in
      verifyAcrossAllBackends ("real_precision", prog, SOME "(T T T T)");
      compileLowerProgram ("registers", 2, O.defaultOptions, printProg, regOut);
      compileLowerProgram ("stack", 2, O.defaultOptions, printProg, stkOut);
      Expect.eq (fn s => s) ("real_precision exact print runevm", "1.4142135623730951d0", fn () =>
        needCmd ("real_precision reg", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote regOut));
      Expect.eq (fn s => s) ("real_precision exact print stack", "1.4142135623730951d0", fn () =>
        needCmd ("real_precision stk", "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkOut))
    end

  (* ---- Separate Multi-Unit `.rbu` Compilation Test ---- *)

  fun testSeparateUnits () : unit =
    let
      val mulAddSym = usrSym "UNIT-MUL-ADD"
      val spVar = usrSym "*UNIT-OFFSET*"
      val a = freshId () val b = freshId () val c = freshId ()

      val unitAProg = mkProg (C.Progn [
        defunExp (mulAddSym, [a, b, c],
          prim ("+", [prim ("*", [C.LexRef a, C.LexRef b]), C.LexRef c])),
        C.SpecSet (spVar, litFix 100)
      ])

      val unitBProg = mkProg (
        prim ("+", [
          appFun (mulAddSym, [litFix 6, litFix 7, C.SpecRef spVar]),
          prim ("funcall", [C.FunRef (C.FunSym mulAddSym), litFix 2, litFix 3, litFix 4])
        ]))

      (* way: a target's bytecode, or native code of both units, an executable *)
      fun runForTarget (way : string, runner : string -> unit) : unit =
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
        in
          (CompilerSettings.target := tgt;
           CompilerSettings.native := native;
           Pass.level := 2;
           Pass.lintGiven := SOME 2;
           let
             val sup = Abi.loadDir ("bin/rlisp.support.layer/" ^ tgt)
             val optsA : M2M.options = {
               support = SOME sup,
               evalSupport = NONE,
               optOptions = O.defaultOptions,
               importedFuns = [],
               entry = M2M.EntryLibrary,
               initRuntime = true
             }
             val resA = M2M.compileUnit ({identity = "cl_unit_a", lower = optsA}, unitAProg)
             val impFuns =
               List.map (fn ef => {
                 name = #name ef,
                 key = #key ef,
                 arity = #arity ef,
                 touchesMV = #touchesMV ef
               }) (#funs resA)
             val optsB : M2M.options = {
               support = SOME sup,
               evalSupport = NONE,
               optOptions = O.defaultOptions,
               importedFuns = impFuns,
               entry = M2M.EntryPrint,
               initRuntime = false
             }
             val loweredB = M2M.lower (optsB, unitBProg)
             val resB = M2M.compileMidUnit {identity = "cl_unit_b", lower = optsB, lowered = loweredB}
             val dir = mkTempDir ("cl_units_" ^ way)
             val outPath = dir ^ (if native then "/multi" else "/multi.rbc")
             val () = Abi.linkWithSupport {
               supportUnits = Abi.units sup,
               evalUnits = [],
               stdlibUnits = [],
               lispUnits = [#unit resA, #unit resB],
               target = tgt,
               out = outPath
             }
             val () = MidNative.write (outPath, Fail)
           in
             restore ();
             runner outPath
           end)
          handle Error.Bug msg => (restore (); raise Fail ("separate-units (" ^ tgt ^ ") Error.Bug: " ^ msg))
               | M2M.LowerError msg => (restore (); raise Fail ("separate-units (" ^ tgt ^ ") LowerError: " ^ msg))
               | e => (restore (); raise e)
        end
    in
      runForTarget ("registers", fn rbcPath =>
        (Expect.eq (fn s => s) ("multi-unit runevm jit=all", "152", fn () =>
           needCmd ("multi runevm jit=all", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=all " ^ shellQuote rbcPath));
         Expect.eq (fn s => s) ("multi-unit runevm default", "152", fn () =>
           needCmd ("multi runevm default", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote rbcPath))));
      runForTarget ("stack", fn rbcPath =>
        Expect.eq (fn s => s) ("multi-unit runevm-stack", "152", fn () =>
          needCmd ("multi stack", "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote rbcPath)));
      runForTarget ("native", fn exe =>
        Expect.eq (fn s => s) ("multi-unit native code", "152", fn () =>
          needCmd ("multi native", "timeout 60 " ^ shellQuote exe)))
    end
end

structure ClLowerTestMain = Main (struct
  val name = "cl-lower"
  val tests = Test.describe "cl-lower" [
    Test.it "cl-opt" ClLowerTest.testClOpt,
    Test.it "tak" ClLowerTest.testTak,
    Test.it "stak" ClLowerTest.testStak,
    Test.it "blocks-and-exits" ClLowerTest.testBlocksAndExits,
    Test.it "tagbody-loops" ClLowerTest.testTagbodyLoops,
    Test.it "catch-throw-mv" ClLowerTest.testCatchThrowAndUnwindMV,
    Test.it "progv-and-conditions" ClLowerTest.testProgvAndNonUnwindingConditions,
    Test.it "ltv-setf-complex-cycle" ClLowerTest.testLtvSetfComplexLambdaAndCycle,
    Test.it "real-precision" ClLowerTest.testRealPrecision,
    Test.it "separate-units" ClLowerTest.testSeparateUnits
  ]
end)
val () = ClLowerTestMain.main ()

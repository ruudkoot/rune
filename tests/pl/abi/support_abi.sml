(* End-to-end ABI, Mid lowering, delimited control, and frozen SML support-layer
   tests for `WamToMid` and `SupportAbi` (docs/plans/language/prolog.md,
   M8, M9b, M18). *)
structure SupportAbiTest =
struct
  structure W = Wam
  structure PT = PlTerm
  structure WI = WamInterp

  (* ---- Subprocess and temporary-file helpers ---- *)

  val tmpCounter = ref 0
  val tempDirs : string list ref = ref []

  fun readAllFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle e => (TextIO.closeIn ins; raise e)
      val () = TextIO.closeIn ins
    in
      s
    end

  fun writeAllFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = TextIO.output (outs, content) handle e => (TextIO.closeOut outs; raise e)
      val () = TextIO.closeOut outs
    in
      ()
    end

  fun shellQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun runCmd (cmd : string) : bool * string =
    let
      val idx = !tmpCounter
      val () = tmpCounter := idx + 1
      val outPath = "/tmp/rune_pl_abi_cmd_" ^ Int.toString idx ^ ".out"
      val status = OS.Process.system (cmd ^ " > " ^ shellQuote outPath ^ " 2>&1")
      val out = (readAllFile outPath) handle _ => ""
      val () = (OS.FileSys.remove outPath) handle _ => ()
    in
      (OS.Process.isSuccess status, out)
    end

  fun mkTempDir (tag : string) : string =
    let
      val idx = !tmpCounter
      val () = tmpCounter := idx + 1
      val dir = "/tmp/rune_pl_abi_" ^ tag ^ "_" ^ Int.toString idx
      val (ok, out) = runCmd ("rm -rf " ^ shellQuote dir ^ " && mkdir -p " ^ shellQuote dir)
      val () = if ok then () else raise Fail ("mkdir failed: " ^ out)
      val () = tempDirs := dir :: !tempDirs
    in
      dir
    end

  fun cleanupTempDirs () : unit =
    let
      fun rm d = ignore (OS.Process.system ("rm -rf " ^ shellQuote d))
    in
      List.app rm (!tempDirs);
      tempDirs := []
    end

  val vmHeapLimitFlag = "--heap-limit 536870912"

  fun runevmCmd (flags : string, rbc : string) : string =
    "timeout 60 bin/runevm " ^ vmHeapLimitFlag
    ^ (if flags = "" then "" else " " ^ flags) ^ " " ^ shellQuote rbc

  fun runevmStackCmd (rbc : string) : string =
    "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote rbc

  fun checkMidSize (name : string, opts : WamToMid.options, prog : W.program, limit : int) : int =
    let
      val lowered = WamToMid.lower (opts, prog)
      val sz = Mid.size (#mid lowered)
      val () =
        Expect.that (name ^ " Mid.size (" ^ Int.toString sz ^ ") < " ^ Int.toString limit, sz < limit)
    in
      sz
    end

  fun needCmd (desc : string, cmd : string) : string =
    let val (ok, out) = runCmd cmd
    in
      if ok then out
      else raise Fail (desc ^ " failed:\n  cmd: " ^ cmd ^ "\n  output:\n" ^ out)
    end

  (* ---- Mini WAM program builder ---- *)

  fun mkPi (name : string, arity : int) : W.pi =
    {module = "user", name = name, arity = arity}

  fun mkProc (pi : W.pi, det : W.det, shiftFree : bool, blocks : (int * W.instr list) list) : W.proc =
    let
      val maxReg = ref (#arity pi)
      fun touch r = if r + 1 > !maxReg then maxReg := r + 1 else ()
      fun touchIns ins =
        case ins of
          W.GetVar (d, s) => (touch d; touch s)
        | W.GetVal (a, b) => (touch a; touch b)
        | W.GetAtom (_, r) => touch r
        | W.GetInt (_, r) => touch r
        | W.GetFloat (_, r) => touch r
        | W.GetString (_, r) => touch r
        | W.GetRat (_, _, r) => touch r
        | W.GetList (s, h, t) => (touch s; touch h; touch t)
        | W.GetStr (_, _, s, rs) => (touch s; List.app touch rs)
        | W.PutVar d => touch d
        | W.PutAtom (d, _) => touch d
        | W.PutInt (d, _) => touch d
        | W.PutFloat (d, _) => touch d
        | W.PutString (d, _) => touch d
        | W.PutRat (d, _, _) => touch d
        | W.PutList (d, h, t) => (touch d; touch h; touch t)
        | W.PutStr (d, _, rs) => (touch d; List.app touch rs)
        | W.PutDict (d, tg, kvs) => (touch d; touch tg; List.app (touch o #2) kvs)
        | W.SwitchOnTerm {arg, ...} => touch arg
        | W.SwitchOnConst {arg, ...} => touch arg
        | W.SwitchOnStruct {arg, ...} => touch arg
        | W.GetLevel d => touch d
        | W.Cut r => touch r
        | W.Call (_, rs, _) => List.app touch rs
        | W.Execute (_, rs) => List.app touch rs
        | W.DirectCall (_, rs, dOpt) => (List.app touch rs; Option.app touch dOpt)
        | W.BranchBool (r, _, _) => touch r
        | W.Catch (_, b, _) => touch b
        | W.Throw r => touch r
        | W.Reset (_, b, c, _) => (touch b; touch c)
        | W.Shift r => touch r
        | W.Builtin (_, rs, dOpt) => (List.app touch rs; Option.app touch dOpt)
        | _ => ()
      val () = List.app (fn (_, is) => List.app touchIns is) blocks
      val entryLbl = case blocks of (l, _) :: _ => l | [] => 0
    in
      {pi = pi, arity = #arity pi, det = det, shift_free = shiftFree,
       dynamic = false, nregs = !maxReg, entry = entryLbl,
       blocks = List.map (fn (l, is) => {label = l, instrs = is}) blocks}
    end

  fun mkProg (atoms : PT.atom_table, functors : PT.functor_table,
              procs : W.proc list, init : W.pi list) : W.program =
    {atoms = PT.atomTableToVector atoms,
     functors = PT.functorTableToVector functors,
     procs = procs,
     init = init}

  (* ---- Reference WamInterp runner capturing output identically to standalone Mid ---- *)

  fun formatTermStandalone (st : PT.state, t0 : PT.term) : string =
    let
      val atoms = PT.atoms st
      val functors = PT.functors st
      fun go t =
        case PT.deref t of
          PT.Atom aid => PT.atomName (atoms, aid)
        | PT.Fix n =>
            let val z = IntInf.fromInt n in
              if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
              else IntInf.toString z
            end
        | PT.Int z =>
            if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
            else IntInf.toString z
        | PT.Float r => Real.toString r
        | PT.String s => s
        | PT.Var r =>
            (case !r of
               PT.Unbound (vid, _, _) => "_" ^ Int.toString vid
             | PT.Bound _ => "_?")
        | PT.List (h, tl) => "[" ^ go h ^ "|" ^ go tl ^ "]"
        | PT.Str1 (fid, a1) =>
            let val (aid, _) = PT.functorInfo (functors, fid)
            in PT.atomName (atoms, aid) ^ "(" ^ go a1 ^ ")" end
        | PT.Str2 (fid, a1, a2) =>
            let val (aid, _) = PT.functorInfo (functors, fid)
            in PT.atomName (atoms, aid) ^ "(" ^ go a1 ^ "," ^ go a2 ^ ")" end
        | PT.Str3 (fid, a1, a2, a3) =>
            let val (aid, _) = PT.functorInfo (functors, fid)
            in PT.atomName (atoms, aid) ^ "(" ^ go a1 ^ "," ^ go a2 ^ "," ^ go a3 ^ ")" end
        | PT.Str (fid, vec) =>
            let
              val (aid, _) = PT.functorInfo (functors, fid)
              val parts = List.tabulate (Vector.length vec, fn i => go (Vector.sub (vec, i)))
            in
              PT.atomName (atoms, aid) ^ "(" ^ String.concatWith "," parts ^ ")"
            end
        | _ => "<term>"
    in
      go t0
    end

  fun runWamInterpRef (prog : W.program, wakeupPiOpt : W.pi option, entry : WamToMid.entry_mode) : string =
    let
      val outBuf : string list ref = ref []
      fun emit s = outBuf := s :: !outBuf
      val extraBuiltins : (string * WI.builtin_fn) list = [
        ("print_term", fn (st, [a]) => (emit (formatTermStandalone (st, a)); WI.BuiltinOk NONE)
                        | _ => WI.BuiltinFail),
        ("print_string", fn (st, [a]) =>
            (case PT.deref a of
               PT.String s => emit s
             | PT.Atom aid => emit (PT.atomName (PT.atoms st, aid))
             | d => emit (formatTermStandalone (st, d));
             WI.BuiltinOk NONE)
          | _ => WI.BuiltinFail),
        ("nl", fn (_, []) => (emit "\n"; WI.BuiltinOk NONE) | _ => WI.BuiltinFail)
      ]
      val vmRef : WI.vm option ref = ref NONE
      val wakeupOpt : WI.wakeup_hook option =
        case wakeupPiOpt of
          NONE => NONE
        | SOME hookPi =>
            SOME (fn (st, ws, sk, fk) =>
              let
                fun runAttrs (PT.AttrNil, _, rest, curFk) = runWs (rest, curFk)
                  | runAttrs (PT.AttrEntry (mid, aval, more), bval, rest, curFk) =
                      (case !vmRef of
                         NONE => curFk ()
                       | SOME vm =>
                           (case WI.runFirst (vm, hookPi, [PT.Atom mid, aval, bval]) of
                              WI.Success _ => runAttrs (more, bval, rest, curFk)
                            | _ => curFk ()))
                and runWs ([], curFk) = sk curFk
                  | runWs ((_, attrs, bval) :: rest, curFk) = runAttrs (attrs, bval, rest, curFk)
              in
                runWs (ws, fk)
              end)
      val cfg : WI.config = {
        steps = NONE,
        occurs_check = PT.OccursFalse,
        builtins = extraBuiltins,
        wakeup = wakeupOpt,
        dynamic = NONE
      }
      val vm = WI.create (prog, cfg)
      val () = vmRef := SOME vm
      val () =
        case entry of
          WamToMid.EntryInit =>
            (case WI.runInit vm of
               WI.Success _ => emit "SUCCESS\n"
             | WI.Failure => emit "FAILURE\n"
             | WI.Uncaught _ => emit "UNCAUGHT\n"
             | WI.StepLimit => emit "STEPLIMIT\n")
        | WamToMid.EntryFirst pi =>
            (case WI.runFirst (vm, pi, []) of
               WI.Success _ => emit "SUCCESS\n"
             | WI.Failure => emit "FAILURE\n"
             | WI.Uncaught _ => emit "UNCAUGHT\n"
             | WI.StepLimit => emit "STEPLIMIT\n")
        | WamToMid.EntryAll (pi, lim) =>
            (case WI.runAll (vm, pi, [], lim) of
               WI.Solutions _ => emit "SUCCESS\n"
             | WI.AllUncaught _ => emit "UNCAUGHT\n"
             | WI.AllStepLimit _ => emit "STEPLIMIT\n")
        | WamToMid.EntryNone => ()
    in
      String.concat (List.rev (!outBuf))
    end

  (* ---- Compile & execute a standalone Wam.program across targets, opt levels, and VMs ---- *)

  fun compileAndCheckWhole (name : string, prog : W.program, opts : WamToMid.options,
                            checkRoundTrip : bool, expected : string) : unit =
    let
      val () = WamLint.check prog
      val _ = checkMidSize (name, opts, prog, 50000)
      val dir = mkTempDir ("whole_" ^ name)
      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val savedLint = !Pass.lintGiven
      fun restore () =
        (CompilerSettings.target := savedTarget;
         CompilerSettings.native := false;
         Pass.level := savedLevel;
         Pass.lintGiven := savedLint)

      fun compileOne (target : string, level : int, lintLvl : int, tag : string) : string =
        let
          val () = CompilerSettings.target := target
          val () = Pass.level := level
          val () = Pass.lintGiven := SOME lintLvl
          val code = WamToMid.compileWhole (opts, prog)
          val outPath = dir ^ "/" ^ name ^ "_" ^ tag ^ (if !CompilerSettings.native then "" else ".rbc")
          val fp = if target = "registers" then RegCodes.fingerprint else Opcodes.fingerprint
          val () = Emit.writeFileAs (fp, outPath, code)
          val () = MidNative.write (outPath, Fail)
        in
          outPath
        end
    in
      (let
         val lintRegO2 = if checkRoundTrip then 3 else 2
         val regO2 = compileOne ("registers", 2, lintRegO2, "reg_O2")
         val regO0 = compileOne ("registers", 0, 2, "reg_O0")
         val stkO2 = compileOne ("stack", 2, 2, "stk_O2")
         val stkO0 = compileOne ("stack", 0, 2, "stk_O0")
         val () = CompilerSettings.native := true
         val nativeBin = compileOne ("registers", 2, 2, "native")
         val () = restore ()

         val outRegT0 = needCmd (name ^ " reg-O2 tier0", runevmCmd ("--jit=off", regO2))
         val outRegT1 = needCmd (name ^ " reg-O2 tier1", runevmCmd ("--jit=baseline --jit-calls=1", regO2))
         val outRegT2 = needCmd (name ^ " reg-O2 tier2", runevmCmd ("--jit=all", regO2))
         val outRegO0 = needCmd (name ^ " reg-O0 tier2", runevmCmd ("--jit=all", regO0))
         val outStkO2 = needCmd (name ^ " stk-O2", runevmStackCmd stkO2)
         val outStkO0 = needCmd (name ^ " stk-O0", runevmStackCmd stkO0)

         val outNative = needCmd (name ^ " native run", "timeout 60 " ^ shellQuote nativeBin)
       in
         Expect.eq (fn s => s) (name ^ " reg-O2 tier0", expected, fn () => outRegT0);
         Expect.eq (fn s => s) (name ^ " reg-O2 tier1", expected, fn () => outRegT1);
         Expect.eq (fn s => s) (name ^ " reg-O2 tier2", expected, fn () => outRegT2);
         Expect.eq (fn s => s) (name ^ " reg-O0 tier2", expected, fn () => outRegO0);
         Expect.eq (fn s => s) (name ^ " stk-O2", expected, fn () => outStkO2);
         Expect.eq (fn s => s) (name ^ " stk-O0", expected, fn () => outStkO0);
         Expect.eq (fn s => s) (name ^ " native code", expected, fn () => outNative)
       end)
      handle e => (restore (); raise e)
    end

  (* ---- Suite 1 Test Programs ---- *)

  (* 1a. append/3: deterministic concat AND nondeterministic split *)
  fun buildAppendProg () : W.program =
    let
      val atoms = PT.newAtomTable ()
      val functors = PT.newFunctorTable ()
      val idNil = PT.atomNil
      val piAppend = mkPi ("append", 3)
      val piMain = mkPi ("main", 0)
      val pAppend = mkProc (piAppend, W.Nondet, true, [
        (0, [W.SwitchOnTerm {arg = 0, l_var = SOME 1, l_atom = SOME 2, l_int = NONE,
                             l_float = NONE, l_list = SOME 3, l_str = NONE, l_other = NONE}]),
        (1, [W.Try (2, 4)]),
        (4, [W.Trust 3]),
        (2, [W.GetAtom (idNil, 0), W.GetVal (1, 2), W.Proceed]),
        (3, [W.GetList (0, 3, 4), W.GetList (2, 5, 6), W.GetVal (3, 5),
             W.Execute (piAppend, [4, 1, 6])])
      ])
      (* main: builds [1,2,3], splits append(X, Y, [1,2,3]) printing X & Y for each split *)
      val pMain = mkProc (piMain, W.Nondet, true, [
        (0, [W.PutAtom (10, idNil),
             W.PutInt (11, IntInf.fromInt 3), W.PutList (12, 11, 10),
             W.PutInt (13, IntInf.fromInt 2), W.PutList (14, 13, 12),
             W.PutInt (15, IntInf.fromInt 1), W.PutList (16, 15, 14),
             W.PutVar 17, W.PutVar 18,
             W.Call (piAppend, [17, 18, 16], 1)]),
        (1, [W.Builtin ("print_term", [17], NONE),
             W.PutString (19, " + "), W.Builtin ("print_string", [19], NONE),
             W.Builtin ("print_term", [18], NONE),
             W.Builtin ("nl", [], NONE),
             W.Proceed])
      ])
    in
      mkProg (atoms, functors, [pAppend, pMain], [piMain])
    end

  (* 1b. nrev/2 with DirectCall + shift-free Semidet direct-style twins + Span *)
  fun buildNrevDirectProg () : W.program =
    let
      val atoms = PT.newAtomTable ()
      val functors = PT.newFunctorTable ()
      val idNil = PT.atomNil
      val piAppDet = mkPi ("app_det", 3)
      val piNrev = mkPi ("nrev", 2)
      val piMain = mkPi ("main", 0)
      (* Deterministic append on ground first arg *)
      val pAppDet = mkProc (piAppDet, W.Semidet, true, [
        (0, [W.Span ("nrev.pl", 1, 1),
             W.SwitchOnTerm {arg = 0, l_var = NONE, l_atom = SOME 1, l_int = NONE,
                             l_float = NONE, l_list = SOME 2, l_str = NONE, l_other = NONE}]),
        (1, [W.GetAtom (idNil, 0), W.GetVal (1, 2), W.Proceed]),
        (2, [W.GetList (0, 3, 4), W.GetList (2, 5, 6), W.GetVal (3, 5),
             W.Execute (piAppDet, [4, 1, 6])])
      ])
      val pNrev = mkProc (piNrev, W.Semidet, true, [
        (0, [W.Span ("nrev.pl", 5, 1),
             W.SwitchOnTerm {arg = 0, l_var = NONE, l_atom = SOME 1, l_int = NONE,
                             l_float = NONE, l_list = SOME 2, l_str = NONE, l_other = NONE}]),
        (1, [W.GetAtom (idNil, 0), W.GetAtom (idNil, 1), W.Proceed]),
        (2, [W.GetList (0, 2, 3),
             W.PutVar 4,
             W.DirectCall (piNrev, [3, 4], NONE),
             W.PutAtom (5, idNil),
             W.PutList (6, 2, 5),
             W.Execute (piAppDet, [4, 6, 1])])
      ])
      val pMain = mkProc (piMain, W.Det, true, [
        (0, [W.PutAtom (0, idNil),
             W.PutInt (1, IntInf.fromInt 5), W.PutList (2, 1, 0),
             W.PutInt (3, IntInf.fromInt 4), W.PutList (4, 3, 2),
             W.PutInt (5, IntInf.fromInt 3), W.PutList (6, 5, 4),
             W.PutInt (7, IntInf.fromInt 2), W.PutList (8, 7, 6),
             W.PutInt (9, IntInf.fromInt 1), W.PutList (10, 9, 8),
             W.PutVar 11,
             W.DirectCall (piNrev, [10, 11], SOME 12),
             W.BranchBool (12, 1, 2)]),
        (1, [W.Builtin ("print_term", [11], NONE),
             W.Builtin ("nl", [], NONE),
             W.Proceed]),
        (2, [W.Fail])
      ])
    in
      mkProg (atoms, functors, [pAppDet, pNrev, pMain], [piMain])
    end

  (* 1c. 4-Queens backtracking search (Try/Retry/Trust + int arithmetic) *)
  fun buildQueensProg () : W.program =
    let
      val atoms = PT.newAtomTable ()
      val functors = PT.newFunctorTable ()
      val idNil = PT.atomNil
      val piBetween = mkPi ("pick", 1)
      val piSafe = mkPi ("safe", 3)
      val piPlace = mkPi ("place", 3)
      val piMain = mkPi ("main", 0)
      (* pick(Q): Q in 1..4 via Try/Retry/Retry/Trust *)
      val pBetween = mkProc (piBetween, W.Multi, true, [
        (0, [W.Try (1, 10)]),
        (10, [W.Retry (2, 11)]),
        (11, [W.Retry (3, 12)]),
        (12, [W.Trust 4]),
        (1, [W.GetInt (IntInf.fromInt 1, 0), W.Proceed]),
        (2, [W.GetInt (IntInf.fromInt 2, 0), W.Proceed]),
        (3, [W.GetInt (IntInf.fromInt 3, 0), W.Proceed]),
        (4, [W.GetInt (IntInf.fromInt 4, 0), W.Proceed])
      ])
      (* safe(Q, Placed, Dist) *)
      val pSafe = mkProc (piSafe, W.Semidet, true, [
        (0, [W.SwitchOnTerm {arg = 1, l_var = NONE, l_atom = SOME 1, l_int = NONE,
                             l_float = NONE, l_list = SOME 2, l_str = NONE, l_other = NONE}]),
        (1, [W.GetAtom (idNil, 1), W.Proceed]),
        (2, [W.GetList (1, 3, 4),
             W.Builtin ("int_neq", [0, 3], NONE),
             W.Builtin ("int_sub", [0, 3], SOME 5),
             W.Builtin ("int_abs", [5], SOME 6),
             W.Builtin ("int_neq", [6, 2], NONE),
             W.PutInt (7, IntInf.fromInt 1),
             W.Builtin ("int_add", [2, 7], SOME 8),
             W.Execute (piSafe, [0, 4, 8])])
      ])
      (* place(N, Acc, Sol) *)
      val pPlace = mkProc (piPlace, W.Nondet, true, [
        (0, [W.SwitchOnConst {arg = 0, atoms = [], ints = [(IntInf.fromInt 0, 1)], default = SOME 2}]),
        (1, [W.GetVal (1, 2), W.Proceed]),
        (2, [W.PutVar 3,
             W.Call (piBetween, [3], 3)]),
        (3, [W.PutInt (4, IntInf.fromInt 1),
             W.DirectCall (piSafe, [3, 1, 4], NONE),
             W.PutList (5, 3, 1),
             W.PutInt (6, IntInf.fromInt 1),
             W.Builtin ("int_sub", [0, 6], SOME 7),
             W.Execute (piPlace, [7, 5, 2])])
      ])
      val pMain = mkProc (piMain, W.Nondet, true, [
        (0, [W.PutInt (0, IntInf.fromInt 4),
             W.PutAtom (1, idNil),
             W.PutVar 2,
             W.Call (piPlace, [0, 1, 2], 1)]),
        (1, [W.Builtin ("print_term", [2], NONE),
             W.Builtin ("nl", [], NONE),
             W.Proceed])
      ])
    in
      mkProg (atoms, functors, [pBetween, pSafe, pPlace, pMain], [piMain])
    end

  (* 1d. Cut (GetLevel/Cut + NeckCut + tidyTrail) *)
  fun buildCutProg () : W.program =
    let
      val atoms = PT.newAtomTable ()
      val functors = PT.newFunctorTable ()
      val idA = PT.internAtom (atoms, "a")
      val idB = PT.internAtom (atoms, "b")
      val idC = PT.internAtom (atoms, "c")
      val piChoice = mkPi ("choice", 1)
      val piCutDeep = mkPi ("cut_deep", 1)
      val piNeck = mkPi ("neck_cut", 1)
      val piMain = mkPi ("main", 0)
      val pChoice = mkProc (piChoice, W.Multi, true, [
        (0, [W.Try (1, 10)]),
        (10, [W.Retry (2, 11)]),
        (11, [W.Trust 3]),
        (1, [W.GetAtom (idA, 0), W.Proceed]),
        (2, [W.GetAtom (idB, 0), W.Proceed]),
        (3, [W.GetAtom (idC, 0), W.Proceed])
      ])
      (* cut_deep(X) :- GetLevel L, choice(X), Cut L. (plus fallback clause that must be cut!) *)
      val pCutDeep = mkProc (piCutDeep, W.Nondet, true, [
        (0, [W.GetLevel 1, W.Try (1, 10)]),
        (10, [W.Trust 3]),
        (1, [W.Call (piChoice, [0], 2)]),
        (2, [W.Cut 1, W.Proceed]),
        (3, [W.GetAtom (idC, 0), W.Proceed])
      ])
      (* neck_cut(X) :- X = b, NeckCut ; X = c. *)
      val pNeck = mkProc (piNeck, W.Semidet, true, [
        (0, [W.Try (1, 10)]),
        (10, [W.Trust 2]),
        (1, [W.GetAtom (idB, 0), W.NeckCut, W.Proceed]),
        (2, [W.GetAtom (idC, 0), W.Proceed])
      ])
      val pMain = mkProc (piMain, W.Nondet, true, [
        (0, [W.PutVar 0, W.Call (piCutDeep, [0], 1)]),
        (1, [W.Builtin ("print_term", [0], NONE), W.PutString (1, ","), W.Builtin ("print_string", [1], NONE),
             W.PutVar 2, W.Call (piNeck, [2], 2)]),
        (2, [W.Builtin ("print_term", [2], NONE), W.Builtin ("nl", [], NONE), W.Proceed])
      ])
    in
      mkProg (atoms, functors, [pChoice, pCutDeep, pNeck, pMain], [piMain])
    end

  (* 1e. Catch/Throw: nested catch, trail unwind + ball copy, throw through DirectCall *)
  fun buildCatchThrowProg () : W.program =
    let
      val atoms = PT.newAtomTable ()
      val functors = PT.newFunctorTable ()
      val idOuter = PT.internAtom (atoms, "outer_ball")
      val idBound = PT.internAtom (atoms, "bound_val")
      val idOk = PT.internAtom (atoms, "unwound_ok")
      val fidWrap = PT.internFunctor (functors, PT.internAtom (atoms, "wrap"), 1)
      val piDirectThrow = mkPi ("direct_throw", 1)
      val piInner = mkPi ("inner", 1)
      val piMain = mkPi ("main", 0)
      (* direct_throw(X): shift-free Det procedure that binds X = bound_val then throws wrap(X) *)
      val pDirectThrow = mkProc (piDirectThrow, W.Det, true, [
        (0, [W.GetAtom (idBound, 0),
             W.PutStr (1, fidWrap, [0]),
             W.Throw 1])
      ])
      (* inner(X): Catch around DirectCall(direct_throw(X)) — inner handler prints ball and rethrows outer_ball *)
      val pInner = mkProc (piInner, W.Det, true, [
        (0, [W.Catch (1, 2, 2)]),
        (1, [W.DirectCall (piDirectThrow, [0], NONE), W.Proceed]),
        (2, [W.Builtin ("print_term", [2], NONE), W.Builtin ("nl", [], NONE),
             W.PutAtom (3, idOuter), W.Throw 3])
      ])
      (* main: X is fresh var; outer Catch catches outer_ball; after unwind, X must be unbound again! *)
      val pMain = mkProc (piMain, W.Det, true, [
        (0, [W.PutVar 0, W.Catch (1, 1, 2)]),
        (1, [W.Call (piInner, [0], 3)]),
        (3, [W.Proceed]),
        (2, [W.Builtin ("print_term", [1], NONE), W.Builtin ("nl", [], NONE),
             W.Builtin ("var", [0], NONE),
             W.PutAtom (2, idOk),
             W.Builtin ("print_term", [2], NONE), W.Builtin ("nl", [], NONE),
             W.Proceed])
      ])
    in
      mkProg (atoms, functors, [pDirectThrow, pInner, pMain], [piMain])
    end

  (* 1f. M18 Reset/Shift/call_continuation: normal, single shift, multi-shot replay with forward trail, nested reset, shift inside backtracking *)
  fun buildResetShiftProg () : W.program =
    let
      val atoms = PT.newAtomTable ()
      val functors = PT.newFunctorTable ()
      val idDone = PT.internAtom (atoms, "done")
      val idPing = PT.internAtom (atoms, "ping")
      val idPre = PT.internAtom (atoms, "pre_bind")
      val idOuter = PT.internAtom (atoms, "outer_shift")
      val idB1 = PT.internAtom (atoms, "b1")
      val idB2 = PT.internAtom (atoms, "b2")
      val piWorker = mkPi ("worker", 1)
      val piNested = mkPi ("nested_body", 0)
      val piBtShift = mkPi ("bt_shift", 0)
      val piMain = mkPi ("main", 0)
      (* worker(X): binds X = pre_bind, shifts ping, then prints X and binds done *)
      val pWorker = mkProc (piWorker, W.Nondet, false, [
        (0, [W.GetAtom (idPre, 0),
             W.PutAtom (1, idPing),
             W.Shift 1,
             W.Builtin ("print_term", [0], NONE),
             W.PutString (2, ":resumed\n"), W.Builtin ("print_string", [2], NONE),
             W.Proceed])
      ])
      (* nested_body: inner reset completes normally (Cont=0), then shifts outer_shift *)
      val pNested = mkProc (piNested, W.Nondet, false, [
        (0, [W.Reset (1, 0, 1, 2)]),
        (1, [W.PutString (2, "inner_normal\n"), W.Builtin ("print_string", [2], NONE), W.Proceed]),
        (2, [W.GetInt (IntInf.fromInt 0, 1),
             W.PutAtom (3, idOuter),
             W.Shift 3,
             W.PutAtom (4, idDone),
             W.Builtin ("print_term", [4], NONE), W.Builtin ("nl", [], NONE),
             W.Proceed])
      ])
      (* bt_shift: shift inside backtracking choice point *)
      val pBtShift = mkProc (piBtShift, W.Nondet, false, [
        (0, [W.Try (1, 10)]),
        (10, [W.Trust 2]),
        (1, [W.PutAtom (0, idB1), W.Shift 0,
             W.PutString (1, "r1\n"), W.Builtin ("print_string", [1], NONE), W.Proceed]),
        (2, [W.PutAtom (0, idB2), W.Shift 0,
             W.PutString (1, "r2\n"), W.Builtin ("print_string", [1], NONE), W.Proceed])
      ])
      (* main:
         1. reset(worker(X), Ball1, Cont1): prints Ball1, invokes call_continuation(Cont1) TWICE (multi-shot + forward trail replay!)
         2. reset(nested_body, Ball2, Cont2): prints Ball2, invokes call_continuation(Cont2)
         3. reset(bt_shift, Ball3, Cont3): prints Ball3, resumes Cont3, backtracks on b1 to reach b2! *)
      val pMain = mkProc (piMain, W.Nondet, false, [
        (0, [W.PutVar 0, W.Reset (1, 1, 2, 2)]),
        (1, [W.Execute (piWorker, [0])]),
        (2, [W.Builtin ("print_term", [1], NONE), W.Builtin ("nl", [], NONE),
             W.Builtin ("call_continuation", [2], NONE),
             W.Builtin ("call_continuation", [2], NONE),
             W.Reset (3, 3, 4, 4)]),
        (3, [W.Execute (piNested, [])]),
        (4, [W.Builtin ("print_term", [3], NONE), W.Builtin ("nl", [], NONE),
             W.Builtin ("call_continuation", [4], NONE),
             W.Reset (5, 5, 6, 6)]),
        (5, [W.Execute (piBtShift, [])]),
        (6, [W.Builtin ("print_term", [5], NONE), W.Builtin ("nl", [], NONE),
             W.Builtin ("call_continuation", [6], NONE),
             W.GetAtom (idB2, 5),
             W.Proceed])
      ])
    in
      mkProg (atoms, functors, [pWorker, pNested, pBtShift, pMain], [piMain])
    end

  (* 1g. SwitchOnConst (dense SwitchInt + sparse binary halving + big IntInf + atoms)
         and SwitchOnStruct (flat Str1/Str2/Str3, Str arity 0 & 4, List, PutDict) *)
  fun buildSwitchesStructsProg () : W.program =
    let
      val atoms = PT.newAtomTable ()
      val functors = PT.newFunctorTable ()
      val idA = PT.internAtom (atoms, "alpha")
      val idB = PT.internAtom (atoms, "beta")
      val idTag = PT.internAtom (atoms, "point")
      val idKx = PT.internAtom (atoms, "x")
      val idKy = PT.internAtom (atoms, "y")
      val fid0 = PT.internFunctor (functors, PT.internAtom (atoms, "f0"), 0)
      val fid1 = PT.internFunctor (functors, PT.internAtom (atoms, "f1"), 1)
      val fid2 = PT.internFunctor (functors, PT.internAtom (atoms, "f2"), 2)
      val fid3 = PT.internFunctor (functors, PT.internAtom (atoms, "f3"), 3)
      val fid4 = PT.internFunctor (functors, PT.internAtom (atoms, "f4"), 4)
      val bigZ = valOf (IntInf.fromString "10000000000000000000000000")
      val piDense = mkPi ("sw_dense", 2)
      val piSparse = mkPi ("sw_sparse", 2)
      val piStruct = mkPi ("sw_struct", 2)
      val piMain = mkPi ("main", 0)
      val pDense = mkProc (piDense, W.Semidet, true, [
        (0, [W.SwitchOnConst {
               arg = 0,
               atoms = [(idA, 10), (idB, 11)],
               ints = [(IntInf.fromInt 0, 1), (IntInf.fromInt 1, 2),
                       (IntInf.fromInt 2, 3), (IntInf.fromInt 3, 4),
                       (IntInf.fromInt 4, 5), (IntInf.fromInt 5, 6)],
               default = SOME 9}]),
        (1, [W.GetInt (IntInf.fromInt 100, 1), W.Proceed]),
        (2, [W.GetInt (IntInf.fromInt 101, 1), W.Proceed]),
        (3, [W.GetInt (IntInf.fromInt 102, 1), W.Proceed]),
        (4, [W.GetInt (IntInf.fromInt 103, 1), W.Proceed]),
        (5, [W.GetInt (IntInf.fromInt 104, 1), W.Proceed]),
        (6, [W.GetInt (IntInf.fromInt 105, 1), W.Proceed]),
        (10, [W.GetInt (IntInf.fromInt 200, 1), W.Proceed]),
        (11, [W.GetInt (IntInf.fromInt 201, 1), W.Proceed]),
        (9, [W.GetInt (IntInf.fromInt ~1, 1), W.Proceed])
      ])
      val pSparse = mkProc (piSparse, W.Semidet, true, [
        (0, [W.SwitchOnConst {
               arg = 0,
               atoms = [],
               ints = [(IntInf.fromInt 10, 1), (IntInf.fromInt 500, 2),
                       (IntInf.fromInt 9000, 3), (IntInf.fromInt 80000, 4),
                       (IntInf.fromInt 700000, 5), (bigZ, 6)],
               default = SOME 7}]),
        (1, [W.GetInt (IntInf.fromInt 1, 1), W.Proceed]),
        (2, [W.GetInt (IntInf.fromInt 2, 1), W.Proceed]),
        (3, [W.GetInt (IntInf.fromInt 3, 1), W.Proceed]),
        (4, [W.GetInt (IntInf.fromInt 4, 1), W.Proceed]),
        (5, [W.GetInt (IntInf.fromInt 5, 1), W.Proceed]),
        (6, [W.GetInt (IntInf.fromInt 6, 1), W.Proceed]),
        (7, [W.GetInt (IntInf.fromInt 0, 1), W.Proceed])
      ])
      val pStruct = mkProc (piStruct, W.Semidet, true, [
        (0, [W.SwitchOnStruct {
               arg = 0,
               table = [(fid0, 1), (fid1, 2), (fid2, 3), (fid3, 4), (fid4, 5)],
               default = SOME 6}]),
        (1, [W.GetStr (fid0, 0, 0, []), W.GetInt (IntInf.fromInt 0, 1), W.Proceed]),
        (2, [W.GetStr (fid1, 1, 0, [2]), W.GetVal (2, 1), W.Proceed]),
        (3, [W.GetStr (fid2, 2, 0, [2, 3]), W.Builtin ("int_add", [2, 3], SOME 4), W.GetVal (4, 1), W.Proceed]),
        (4, [W.GetStr (fid3, 3, 0, [2, 3, 4]),
             W.Builtin ("int_add", [2, 3], SOME 5), W.Builtin ("int_add", [5, 4], SOME 6),
             W.GetVal (6, 1), W.Proceed]),
        (5, [W.GetStr (fid4, 4, 0, [2, 3, 4, 5]),
             W.Builtin ("int_add", [2, 3], SOME 6), W.Builtin ("int_add", [4, 5], SOME 7),
             W.Builtin ("int_add", [6, 7], SOME 8), W.GetVal (8, 1), W.Proceed]),
        (6, [W.GetInt (IntInf.fromInt ~9, 1), W.Proceed])
      ])
      val pMain = mkProc (piMain, W.Semidet, true, [
        (0, [W.PutInt (0, IntInf.fromInt 4), W.PutVar 1, W.DirectCall (piDense, [0, 1], NONE),
             W.Builtin ("print_term", [1], NONE), W.PutString (2, ","), W.Builtin ("print_string", [2], NONE),
             W.PutAtom (3, idB), W.PutVar 4, W.DirectCall (piDense, [3, 4], NONE),
             W.Builtin ("print_term", [4], NONE), W.Builtin ("print_string", [2], NONE),
             W.PutInt (5, IntInf.fromInt 80000), W.PutVar 6, W.DirectCall (piSparse, [5, 6], NONE),
             W.Builtin ("print_term", [6], NONE), W.Builtin ("print_string", [2], NONE),
             W.PutInt (7, bigZ), W.PutVar 8, W.DirectCall (piSparse, [7, 8], NONE),
             W.Builtin ("print_term", [8], NONE), W.Builtin ("nl", [], NONE),
             (* Str0, Str1, Str2, Str3, Str4 *)
             W.PutStr (10, fid0, []), W.PutVar 11, W.DirectCall (piStruct, [10, 11], NONE),
             W.Builtin ("print_term", [11], NONE), W.Builtin ("print_string", [2], NONE),
             W.PutInt (12, IntInf.fromInt 7), W.PutStr (13, fid1, [12]), W.PutVar 14,
             W.DirectCall (piStruct, [13, 14], NONE),
             W.Builtin ("print_term", [14], NONE), W.Builtin ("print_string", [2], NONE),
             W.PutInt (15, IntInf.fromInt 10), W.PutInt (16, IntInf.fromInt 20),
             W.PutStr (17, fid2, [15, 16]), W.PutVar 18, W.DirectCall (piStruct, [17, 18], NONE),
             W.Builtin ("print_term", [18], NONE), W.Builtin ("print_string", [2], NONE),
             W.PutInt (19, IntInf.fromInt 1), W.PutInt (20, IntInf.fromInt 2), W.PutInt (21, IntInf.fromInt 3),
             W.PutStr (22, fid3, [19, 20, 21]), W.PutVar 23, W.DirectCall (piStruct, [22, 23], NONE),
             W.Builtin ("print_term", [23], NONE), W.Builtin ("print_string", [2], NONE),
             W.PutInt (24, IntInf.fromInt 4),
             W.PutStr (25, fid4, [19, 20, 21, 24]), W.PutVar 26, W.DirectCall (piStruct, [25, 26], NONE),
             W.Builtin ("print_term", [26], NONE), W.Builtin ("nl", [], NONE),
             (* Dict creation & unification *)
             W.PutAtom (27, idTag),
             W.PutDict (28, 27, [(idKy, 20), (idKx, 19)]),
             W.PutDict (29, 27, [(idKx, 19), (idKy, 20)]),
             W.GetVal (28, 29),
             W.Proceed])
      ])
    in
      mkProg (atoms, functors, [pDense, pSparse, pStruct, pMain], [piMain])
    end

  (* 1h. Attributed variables + wakeup hook *)
  fun buildAttvarProg () : W.program * W.pi =
    let
      val atoms = PT.newAtomTable ()
      val functors = PT.newFunctorTable ()
      val idMod = PT.internAtom (atoms, "dom")
      val piHook = mkPi ("wakeup_hook", 3)
      val piMain = mkPi ("main", 0)
      (* wakeup_hook(Mod, Attr, Val): prints Mod:Attr=Val and succeeds if Val == Attr *)
      val pHook = mkProc (piHook, W.Semidet, true, [
        (0, [W.Builtin ("print_term", [0], NONE),
             W.PutString (3, ":"), W.Builtin ("print_string", [3], NONE),
             W.Builtin ("print_term", [1], NONE),
             W.PutString (4, "="), W.Builtin ("print_string", [4], NONE),
             W.Builtin ("print_term", [2], NONE),
             W.Builtin ("nl", [], NONE),
             W.Builtin ("int_eq", [1, 2], NONE),
             W.Proceed])
      ])
      (* main: X has attr dom -> 42; verify get_attr, try binding X=99 (wakeup fails -> backtracks!), then bind X=42 (succeeds!) *)
      val pMain = mkProc (piMain, W.Nondet, true, [
        (0, [W.PutVar 0,
             W.PutAtom (1, idMod),
             W.PutInt (2, IntInf.fromInt 42),
             W.Builtin ("put_attr", [0, 1, 2], NONE),
             W.Builtin ("get_attr", [0, 1], SOME 3),
             W.Builtin ("print_term", [3], NONE), W.Builtin ("nl", [], NONE),
             W.Try (1, 10)]),
        (10, [W.Trust 2]),
        (1, [W.GetInt (IntInf.fromInt 99, 0), W.Proceed]),
        (2, [W.GetInt (IntInf.fromInt 42, 0), W.Proceed])
      ])
    in
      (mkProg (atoms, functors, [pHook, pMain], [piMain]), piHook)
    end

  (* 1i. Linear Mid AST scaling regression checks:
         - 25 sequential CPS Builtins (`print_string`, `print_term`, `nl`) with and without wakeupHook
         - 20 chained BranchBool instructions
         - SwitchOnStruct with `.`/2 (`consFid`) pointing to a non-shared block *)
  fun checkLinearMidScaling () : unit =
    let
      val atoms = PT.newAtomTable ()
      val functors = PT.newFunctorTable ()
      val fidCons = PT.internFunctor (functors, PT.atomCons, 2)
      val piHook = mkPi ("hook", 3)
      val piSeq = mkPi ("seq25", 0)
      val piBranch = mkPi ("branch20", 1)
      val piConsSw = mkPi ("cons_sw", 1)
      val pHook = mkProc (piHook, W.Semidet, true, [(0, [W.Proceed])])
      val seqInstrs =
        W.PutString (0, "x")
        :: List.concat (List.tabulate (25, fn _ => [W.Builtin ("print_string", [0], NONE)]))
        @ [W.Proceed]
      val pSeq = mkProc (piSeq, W.Nondet, false, [(0, seqInstrs)])
      val branchBlocks =
        List.tabulate (20, fn i => (i, [W.BranchBool (0, i + 1, 99)]))
        @ [(20, [W.Proceed]), (99, [W.Fail])]
      val pBranch = mkProc (piBranch, W.Nondet, false, branchBlocks)
      val pConsSw = mkProc (piConsSw, W.Nondet, false, [
        (0, [W.SwitchOnStruct {arg = 0, table = [(fidCons, 1)], default = SOME 2}]),
        (1, [W.PutString (1, "cons"), W.Builtin ("print_string", [1], NONE), W.Proceed]),
        (2, [W.Fail])
      ])
      val prog = mkProg (atoms, functors, [pHook, pSeq, pBranch, pConsSw], [piSeq])
      val () = WamLint.check prog
      val optsNoHook : WamToMid.options = {
        standalone = true, support = NONE, builtins = [], importedProcs = [],
        occursCheck = PT.OccursFalse, swiMode = false,
        entry = WamToMid.EntryInit, reportOutcome = true, wakeupHook = NONE
      }
      val optsWithHook : WamToMid.options = {
        standalone = true, support = NONE, builtins = [], importedProcs = [],
        occursCheck = PT.OccursFalse, swiMode = false,
        entry = WamToMid.EntryInit, reportOutcome = true, wakeupHook = SOME piHook
      }
      val _ = checkMidSize ("linear_scaling_no_hook", optsNoHook, prog, 20000)
      val _ = checkMidSize ("linear_scaling_with_hook", optsWithHook, prog, 20000)
      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val savedLint = !Pass.lintGiven
      fun restore () =
        (CompilerSettings.target := savedTarget;
         Pass.level := savedLevel;
         Pass.lintGiven := savedLint)
      val () =
        (CompilerSettings.target := "registers";
         Pass.level := 2;
         Pass.lintGiven := SOME 2;
         ignore (WamToMid.compileWhole (optsWithHook, prog));
         restore ())
        handle e => (restore (); raise e)
    in
      ()
    end

  fun testStandaloneSuite () =
    let
      fun runCase (name, prog, entry, wakeupOpt, roundTrip) =
        let
          val opts : WamToMid.options = {
            standalone = true,
            support = NONE,
            builtins = [],
            importedProcs = [],
            occursCheck = PT.OccursFalse,
            swiMode = false,
            entry = entry,
            reportOutcome = true,
            wakeupHook = wakeupOpt
          }
          val expected = runWamInterpRef (prog, wakeupOpt, entry)
        in
          compileAndCheckWhole (name, prog, opts, roundTrip, expected)
        end
      val (attProg, attHook) = buildAttvarProg ()
    in
      runCase ("append", buildAppendProg (), WamToMid.EntryAll (mkPi ("main", 0), NONE), NONE, true);
      runCase ("nrev_direct", buildNrevDirectProg (), WamToMid.EntryInit, NONE, false);
      runCase ("queens4", buildQueensProg (), WamToMid.EntryAll (mkPi ("main", 0), NONE), NONE, false);
      runCase ("cut", buildCutProg (), WamToMid.EntryAll (mkPi ("main", 0), NONE), NONE, false);
      runCase ("catch_throw", buildCatchThrowProg (), WamToMid.EntryInit, NONE, false);
      runCase ("reset_shift", buildResetShiftProg (), WamToMid.EntryInit, NONE, true);
      runCase ("switches_structs", buildSwitchesStructsProg (), WamToMid.EntryInit, NONE, false);
      runCase ("attvars", attProg, WamToMid.EntryInit, SOME attHook, false);
      checkLinearMidScaling ()
    end

  (* ---- Suite 2: SML <-> Mid 13-constructor PlTerm.term ABI round-trip via SupportAbi ---- *)

  val abiProbeSml : string = String.concat [
    "structure AbiProbe =\n",
    "struct\n",
    "  structure T = PlTerm\n",
    "  val bigNum : IntInf.int = valOf (IntInf.fromString \"123456789012345678901234567890\")\n",
    "  val bigDen : IntInf.int = valOf (IntInf.fromString \"98765432109876543210987654321\")\n",
    "  fun make_atom () = T.Atom 7\n",
    "  fun make_blob () = T.Blob (3, 99)\n",
    "  fun make_dict () = T.Dict (T.Atom 5, ref (Vector.fromList [(2, T.Fix 20), (4, T.Atom 6)]))\n",
    "  fun make_float () = T.Float 3.5\n",
    "  fun make_int_small () = T.Fix ~42\n",
    "  fun make_int_big () = T.Int bigNum\n",
    "  fun make_list () = T.List (T.Atom 7, T.Atom 0)\n",
    "  fun make_rat () = T.Rat (bigNum, bigDen)\n",
    "  fun make_str0 () = T.Str (0, Vector.fromList [])\n",
    "  fun make_str4 () = T.Str (4, Vector.fromList [T.Fix 1, T.Fix 2, T.Fix 3, T.Fix 4])\n",
    "  fun make_str1 () = T.Str1 (1, T.Atom 7)\n",
    "  fun make_str2 () = T.Str2 (2, T.Atom 7, T.Fix 8)\n",
    "  fun make_str3 () = T.Str3 (3, T.Atom 7, T.Fix 8, T.String \"ok\")\n",
    "  fun make_string () = T.String \"hello-abi\"\n",
    "  fun make_var_attr () = T.Var (ref (T.Unbound (55, 0, T.AttrEntry (9, T.Fix 77, T.AttrNil))))\n",
    "  fun make_var_bound () = T.Var (ref (T.Bound (T.Atom 7)))\n",
    "  fun check_atom t = case t of T.Atom 7 => true | _ => false\n",
    "  fun check_blob t = case t of T.Blob (3, 99) => true | _ => false\n",
    "  fun check_dict t =\n",
    "    case t of\n",
    "      T.Dict (T.Atom 5, vr) =>\n",
    "        let val v = !vr in\n",
    "        Vector.length v = 2 andalso\n",
    "        (case (Vector.sub (v, 0), Vector.sub (v, 1)) of\n",
    "           ((2, T.Fix 20), (4, T.Atom 6)) => true\n",
    "         | _ => false)\n",
    "        end\n",
    "    | _ => false\n",
    "  fun check_float t = case t of T.Float r => Real.== (r, 3.5) | _ => false\n",
    "  fun check_int_small t = case t of T.Fix ~42 => true | _ => false\n",
    "  fun check_int_big t = case t of T.Int z => z = bigNum | _ => false\n",
    "  fun check_list t = case t of T.List (T.Atom 7, T.Atom 0) => true | _ => false\n",
    "  fun check_rat t = case t of T.Rat (p, q) => p = bigNum andalso q = bigDen | _ => false\n",
    "  fun check_str0 t = case t of T.Str (0, v) => Vector.length v = 0 | _ => false\n",
    "  fun check_str4 t =\n",
    "    case t of\n",
    "      T.Str (4, v) =>\n",
    "        Vector.length v = 4 andalso\n",
    "        (case (Vector.sub (v, 0), Vector.sub (v, 3)) of\n",
    "           (T.Fix 1, T.Fix 4) => true\n",
    "         | _ => false)\n",
    "    | _ => false\n",
    "  fun check_str1 t = case t of T.Str1 (1, T.Atom 7) => true | _ => false\n",
    "  fun check_str2 t = case t of T.Str2 (2, T.Atom 7, T.Fix 8) => true | _ => false\n",
    "  fun check_str3 t = case t of T.Str3 (3, T.Atom 7, T.Fix 8, T.String \"ok\") => true | _ => false\n",
    "  fun check_string t = case t of T.String \"hello-abi\" => true | _ => false\n",
    "  fun check_var_attr t =\n",
    "    case t of\n",
    "      T.Var r =>\n",
    "        (case !r of\n",
    "           T.Unbound (_, _, T.AttrEntry (9, T.Fix 77, T.AttrNil)) => true\n",
    "         | _ => false)\n",
    "    | _ => false\n",
    "  fun check_var_bound t =\n",
    "    case t of\n",
    "      T.Var r => (case !r of T.Bound (T.Atom 7) => true | _ => false)\n",
    "    | _ => false\n",
    "end\n"
  ]

  fun testAll13ConstructorsRoundTrip () =
    let
      val dir = mkTempDir "abi13"
      val probeSml = dir ^ "/abi_probe.sml"
      val probeBuild = dir ^ "/abi_probe.build"
      val () = writeAllFile (probeSml, abiProbeSml)
      val () = writeAllFile (probeBuild, String.concat [
        "libraries language/prolog end\n",
        "files\n",
        "  ", probeSml, "\n",
        "end\n"
      ])

      val atoms = PT.newAtomTable ()
      (* Ensure atoms up to id 9 exist *)
      val _ = List.tabulate (12, fn i => PT.internAtom (atoms, "a" ^ Int.toString i))
      val functors = PT.newFunctorTable ()
      val fid0 = PT.internFunctor (functors, 1, 0)
      val fid1 = PT.internFunctor (functors, 2, 1)
      val fid2 = PT.internFunctor (functors, 3, 2)
      val fid3 = PT.internFunctor (functors, 4, 3)
      val fid4 = PT.internFunctor (functors, 5, 4)
      val bigNum = valOf (IntInf.fromString "123456789012345678901234567890")
      val bigDen = valOf (IntInf.fromString "98765432109876543210987654321")

      val piMain = mkPi ("main", 0)
      val pMain = mkProc (piMain, W.Semidet, true, [
        (0, [
          (* Direction 1: Mid -> SML for every constructor *)
          W.PutAtom (0, 7), W.Builtin ("check_atom", [0], NONE),
          W.PutAtom (1, 5), W.PutInt (2, IntInf.fromInt 20), W.PutAtom (3, 6),
          W.PutDict (4, 1, [(4, 3), (2, 2)]), W.Builtin ("check_dict", [4], NONE),
          W.PutFloat (5, 3.5), W.Builtin ("check_float", [5], NONE),
          W.PutInt (6, IntInf.fromInt ~42), W.Builtin ("check_int_small", [6], NONE),
          W.PutInt (7, bigNum), W.Builtin ("check_int_big", [7], NONE),
          W.PutAtom (8, 0), W.PutList (9, 0, 8), W.Builtin ("check_list", [9], NONE),
          W.PutRat (10, bigNum, bigDen), W.Builtin ("check_rat", [10], NONE),
          W.PutStr (11, fid0, []), W.Builtin ("check_str0", [11], NONE),
          W.PutInt (12, IntInf.fromInt 1), W.PutInt (13, IntInf.fromInt 2),
          W.PutInt (14, IntInf.fromInt 3), W.PutInt (15, IntInf.fromInt 4),
          W.PutStr (16, fid4, [12, 13, 14, 15]), W.Builtin ("check_str4", [16], NONE),
          W.PutStr (17, fid1, [0]), W.Builtin ("check_str1", [17], NONE),
          W.PutInt (18, IntInf.fromInt 8), W.PutStr (19, fid2, [0, 18]), W.Builtin ("check_str2", [19], NONE),
          W.PutString (20, "ok"), W.PutStr (21, fid3, [0, 18, 20]), W.Builtin ("check_str3", [21], NONE),
          W.PutString (22, "hello-abi"), W.Builtin ("check_string", [22], NONE),
          W.PutVar 23, W.PutAtom (24, 9), W.PutInt (25, IntInf.fromInt 77),
          W.Builtin ("put_attr", [23, 24, 25], NONE), W.Builtin ("check_var_attr", [23], NONE),
          W.PutVar 26, W.GetAtom (7, 26), W.Builtin ("check_var_bound", [26], NONE),

          (* Direction 2: SML -> Mid (including Blob!) and verify in Mid + round-trip back to SML! *)
          W.Builtin ("make_atom", [], SOME 30), W.GetAtom (7, 30),
          W.Builtin ("make_blob", [], SOME 31), W.Builtin ("check_blob", [31], NONE),
          W.Builtin ("make_dict", [], SOME 32), W.GetVal (32, 4),
          W.Builtin ("make_float", [], SOME 33), W.GetFloat (3.5, 33),
          W.Builtin ("make_int_small", [], SOME 34), W.GetInt (IntInf.fromInt ~42, 34),
          W.Builtin ("make_int_big", [], SOME 35), W.GetInt (bigNum, 35),
          W.Builtin ("make_list", [], SOME 36), W.GetList (36, 37, 38), W.GetAtom (7, 37), W.GetAtom (0, 38),
          W.Builtin ("make_rat", [], SOME 39), W.GetRat (bigNum, bigDen, 39),
          W.Builtin ("make_str0", [], SOME 40), W.GetStr (fid0, 0, 40, []),
          W.Builtin ("make_str4", [], SOME 41), W.GetStr (fid4, 4, 41, [42, 43, 44, 45]),
          W.GetInt (IntInf.fromInt 1, 42), W.GetInt (IntInf.fromInt 4, 45),
          W.Builtin ("make_str1", [], SOME 46), W.GetStr (fid1, 1, 46, [47]), W.GetAtom (7, 47),
          W.Builtin ("make_str2", [], SOME 48), W.GetStr (fid2, 2, 48, [49, 50]), W.GetAtom (7, 49), W.GetInt (IntInf.fromInt 8, 50),
          W.Builtin ("make_str3", [], SOME 51), W.GetStr (fid3, 3, 51, [52, 53, 54]),
          W.GetAtom (7, 52), W.GetInt (IntInf.fromInt 8, 53), W.GetString ("ok", 54),
          W.Builtin ("make_string", [], SOME 55), W.GetString ("hello-abi", 55),
          W.Builtin ("make_var_attr", [], SOME 56), W.Builtin ("get_attr", [56, 24], SOME 57),
          W.GetInt (IntInf.fromInt 77, 57),
          W.Builtin ("make_var_bound", [], SOME 58), W.GetAtom (7, 58),
          W.PutString (59, "ALL13_OK\n"), W.Builtin ("print_string", [59], NONE),
          W.Proceed
        ])
      ])
      val prog = mkProg (atoms, functors, [pMain], [piMain])
      val () = WamLint.check prog

      fun mkBindings () : WamToMid.builtin_binding list =
        let
          val ctors = ["atom", "blob", "dict", "float", "int_small", "int_big",
                       "list", "rat", "str0", "str4", "str1", "str2", "str3",
                       "string", "var_attr", "var_bound"]
        in
          List.concat (List.map (fn c => [
            {builtin = "make_" ^ c, symbol = "AbiProbe.make_" ^ c, conv = WamToMid.ConvUnitToTerm},
            {builtin = "check_" ^ c, symbol = "AbiProbe.check_" ^ c, conv = WamToMid.ConvTermToBool}
          ]) ctors)
        end

      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val savedLint = !Pass.lintGiven
      fun restore () =
        (CompilerSettings.target := savedTarget;
         Pass.level := savedLevel;
         Pass.lintGiven := savedLint)

      fun runTarget (target : string) =
        let
          val cacheDir = dir ^ "/cache"
          val uDir = dir ^ "/units_" ^ target
          val outRbc = dir ^ "/probe_" ^ target ^ ".rbc"
          val _ = needCmd ("emit abi_probe units " ^ target,
            "timeout 120 bin/rune --lib lib --units --cache-dir " ^ shellQuote cacheDir ^ " -j 1 --target=" ^ target
            ^ " --emit-units " ^ shellQuote uDir
            ^ " --build " ^ shellQuote probeBuild
            ^ " -o " ^ shellQuote (dir ^ "/probe_dummy_" ^ target ^ ".rbc"))
          val layer = SupportAbi.loadDir uDir
          val () = Expect.that ("AbiProbe.make_atom found (" ^ target ^ ")",
                                isSome (SupportAbi.find (layer, "AbiProbe.make_atom")))
          val () = Expect.that ("AbiProbe.check_var_attr found (" ^ target ^ ")",
                                isSome (SupportAbi.find (layer, "AbiProbe.check_var_attr")))
          val () = Expect.that ("manifest non-empty", String.size (SupportAbi.formatManifest layer) > 0)
          val () = CompilerSettings.target := target
          val () = Pass.level := 2
          val () = Pass.lintGiven := SOME 2
          val opts : WamToMid.options = {
            standalone = false,
            support = SOME layer,
            builtins = mkBindings (),
            importedProcs = [],
            occursCheck = PT.OccursFalse,
            swiMode = false,
            entry = WamToMid.EntryInit,
            reportOutcome = true,
            wakeupHook = NONE
          }
          val _ = checkMidSize ("abi13_" ^ target, opts, prog, 50000)
          val (prologUnit, _) = WamToMid.compileUnit ({identity = "abi13_caller", lower = opts}, prog)
          val () = restore ()
          val () = SupportAbi.linkWithSupport {
            supportUnits = SupportAbi.units layer,
            prologUnits = [prologUnit],
            target = target,
            out = outRbc
          }
          val expected = "ALL13_OK\nSUCCESS\n"
        in
          if target = "registers" then
            (Expect.eq (fn s => s) ("abi13 reg tier0", expected, fn () =>
               needCmd ("abi13 reg tier0", runevmCmd ("--jit=off", outRbc)));
             Expect.eq (fn s => s) ("abi13 reg tier1", expected, fn () =>
               needCmd ("abi13 reg tier1", runevmCmd ("--jit=baseline --jit-calls=1", outRbc)));
             Expect.eq (fn s => s) ("abi13 reg tier2", expected, fn () =>
               needCmd ("abi13 reg tier2", runevmCmd ("--jit=all", outRbc))))
          else
            Expect.eq (fn s => s) ("abi13 stack", expected, fn () =>
              needCmd ("abi13 stack", runevmStackCmd outRbc))
        end
    in
      (runTarget "registers"; runTarget "stack")
      handle e => (restore (); raise e)
    end

  (* ---- Suite 3: Real Frozen `PlSupport` SML Support Layer Test ---- *)

  fun testRealPlSupportLayer () =
    let
      val dir = mkTempDir "pl_support"
      val supEntry = dir ^ "/pl_sup_entry.sml"
      val supBuild = dir ^ "/pl_support_test.build"
      val () = writeAllFile (supEntry, String.concat [
        "structure PlSupportTestEntry =\n",
        "struct\n",
        "  val init : unit -> unit = PlSupport.rt_init\n",
        "  val initSwi : unit -> unit = PlSupport.rt_init_swi\n",
        "end\n"
      ])
      val () = writeAllFile (supBuild, String.concat [
        "libraries language/prolog end\n",
        "files\n",
        "  ", supEntry, "\n",
        "end\n"
      ])

      (* Build a WAM program exercising PlSupport:
         - ISO `is` arithmetic: R is 6 * 7 + 1
         - `write` + `nl` through PlIo
         - `put_attr` / `get_attr` + wakeup hook via PlSupport.rt_has_wakeups / rt_take_wakeups
         - CLP(FD) `$clpfd_new_var` + `$clpfd_linear` inside Try/Trust verifying solver_mark / solver_restore
         - `reset`/`shift`/`call_continuation` via PlSupport prompt/slice hooks *)
      val atoms = PT.newAtomTable ()
      val functors = PT.newFunctorTable ()
      val idPlus = PT.internAtom (atoms, "+")
      val idMul = PT.internAtom (atoms, "*")
      val idDom = PT.internAtom (atoms, "dom")
      val idRange = PT.internAtom (atoms, "..")
      val idEq = PT.internAtom (atoms, "#=")
      val idSh = PT.internAtom (atoms, "shifted_ok")
      val fidPlus = PT.internFunctor (functors, idPlus, 2)
      val fidMul = PT.internFunctor (functors, idMul, 2)
      val fidRange = PT.internFunctor (functors, idRange, 2)
      val fidPair = PT.internFunctor (functors, idMul, 2)
      val piHook = mkPi ("wakeup_hook", 3)
      val piBody = mkPi ("shift_body", 0)
      val piMain = mkPi ("main", 0)

      val pHook = mkProc (piHook, W.Semidet, true, [
        (0, [W.Builtin ("write", [0], NONE),
             W.PutString (3, ":"), W.Builtin ("print_string", [3], NONE),
             W.Builtin ("write", [2], NONE),
             W.Builtin ("nl", [], NONE),
             W.Builtin ("int_eq", [1, 2], NONE),
             W.Proceed])
      ])
      val pBody = mkProc (piBody, W.Nondet, false, [
        (0, [W.PutAtom (0, idSh), W.Shift 0,
             W.PutString (1, "resumed_sup\n"), W.Builtin ("print_string", [1], NONE),
             W.Proceed])
      ])
      val pMain = mkProc (piMain, W.Nondet, false, [
        (0, [(* 1. R is 6 * 7 + 1 *)
             W.PutInt (0, IntInf.fromInt 6), W.PutInt (1, IntInf.fromInt 7),
             W.PutStr (2, fidMul, [0, 1]),
             W.PutInt (3, IntInf.fromInt 1),
             W.PutStr (4, fidPlus, [2, 3]),
             W.PutVar 5,
             W.Builtin ("is", [5, 4], NONE),
             W.Builtin ("write", [5], NONE), W.Builtin ("nl", [], NONE),
             (* 2. Attributed variable wakeup through PlSupport *)
             W.PutVar 6, W.PutAtom (7, idDom), W.PutInt (8, IntInf.fromInt 99),
             W.Builtin ("put_attr", [6, 7, 8], NONE),
             W.Try (1, 10)]),
        (10, [W.Trust 2]),
        (1, [W.GetInt (IntInf.fromInt 11, 6), W.Proceed]),
        (2, [W.GetInt (IntInf.fromInt 99, 6),
             (* 3. CLP(FD) solver checkpoint + rollback on backtracking! *)
             W.PutInt (10, IntInf.fromInt 1), W.PutInt (11, IntInf.fromInt 5),
             W.PutStr (12, fidRange, [10, 11]),
             W.PutVar 13,
             W.Builtin ("$clpfd_new_var", [12, 13], NONE),
             (* Branch 1 constrains V #= 10 (unsat? or V #= 2 then fail!) -> must restore V's domain to 1..5 *)
             W.Try (3, 11)]),
        (11, [W.Trust 4]),
        (3, [W.PutInt (14, IntInf.fromInt 1), W.PutStr (15, fidPair, [14, 13]),
             W.PutAtom (16, PT.atomNil), W.PutList (17, 15, 16),
             W.PutAtom (18, idEq), W.PutInt (19, IntInf.fromInt 2),
             W.Builtin ("$clpfd_linear", [17, 18, 19], NONE),
             W.Fail]),
        (4, [(* After rollback, V #= 4 must succeed! *)
             W.PutInt (14, IntInf.fromInt 1), W.PutStr (15, fidPair, [14, 13]),
             W.PutAtom (16, PT.atomNil), W.PutList (17, 15, 16),
             W.PutAtom (18, idEq), W.PutInt (19, IntInf.fromInt 4),
             W.Builtin ("$clpfd_linear", [17, 18, 19], NONE),
             W.PutString (20, "fd_rollback_ok\n"), W.Builtin ("print_string", [20], NONE),
             (* 4. Reset/Shift through PlSupport prompt/trail_slice hooks *)
             W.Reset (5, 21, 22, 6)]),
        (5, [W.Execute (piBody, [])]),
        (6, [W.Builtin ("write", [21], NONE), W.Builtin ("nl", [], NONE),
             W.Builtin ("call_continuation", [22], NONE),
             W.Proceed])
      ])
      val prog = mkProg (atoms, functors, [pHook, pBody, pMain], [piMain])
      val () = WamLint.check prog

      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val savedLint = !Pass.lintGiven
      fun restore () =
        (CompilerSettings.target := savedTarget;
         Pass.level := savedLevel;
         Pass.lintGiven := savedLint)

      val expected = "43\ndom:11\ndom:99\nfd_rollback_ok\nshifted_ok\nresumed_sup\nSUCCESS\n"

      fun runTarget (target : string) =
        let
          val cacheDir = dir ^ "/cache"
          val uDir = dir ^ "/sup_" ^ target
          val outRbc = dir ^ "/pl_sup_prog_" ^ target ^ ".rbc"
          val _ = needCmd ("emit PlSupport layer " ^ target,
            "timeout 120 bin/rune --lib lib --units --cache-dir " ^ shellQuote cacheDir ^ " -j 1 --target=" ^ target
            ^ " --emit-units " ^ shellQuote uDir
            ^ " --build " ^ shellQuote supBuild
            ^ " -o " ^ shellQuote (dir ^ "/sup_dummy_" ^ target ^ ".rbc"))
          val layer = SupportAbi.loadDir uDir
          val () = Expect.that ("PlSupport.rt_builtin_vec exported (" ^ target ^ ")",
                                isSome (SupportAbi.findWithArity (layer, "PlSupport.rt_builtin_vec", 1)))
          val () = Expect.that ("PlSupport.rt_solver_mark exported (" ^ target ^ ")",
                                isSome (SupportAbi.findWithArity (layer, "PlSupport.rt_solver_mark", 1)))
          val () = CompilerSettings.target := target
          val () = Pass.level := 2
          val () = Pass.lintGiven := SOME 2
          val opts : WamToMid.options = {
            standalone = false,
            support = SOME layer,
            builtins = [],
            importedProcs = [],
            occursCheck = PT.OccursFalse,
            swiMode = false,
            entry = WamToMid.EntryInit,
            reportOutcome = true,
            wakeupHook = SOME piHook
          }
          val _ = checkMidSize ("plSupport_" ^ target, opts, prog, 50000)
          val (prologUnit, _) = WamToMid.compileUnit ({identity = "pl_sup_user", lower = opts}, prog)
          val () = restore ()
          val () = SupportAbi.linkWithSupport {
            supportUnits = SupportAbi.units layer,
            prologUnits = [prologUnit],
            target = target,
            out = outRbc
          }
        in
          if target = "registers" then
            (Expect.eq (fn s => s) ("plSupport reg tier0", expected, fn () =>
               needCmd ("plSupport reg tier0", runevmCmd ("--jit=off", outRbc)));
             Expect.eq (fn s => s) ("plSupport reg tier2", expected, fn () =>
               needCmd ("plSupport reg tier2", runevmCmd ("--jit=all", outRbc))))
          else
            Expect.eq (fn s => s) ("plSupport stack", expected, fn () =>
              needCmd ("plSupport stack", runevmStackCmd outRbc))
        end
    in
      (runTarget "registers"; runTarget "stack")
      handle e => (restore (); raise e)
    end

  (* ---- Suite 4: Multi-unit Prolog-to-Prolog separate compilation ---- *)

  fun testMultiUnitProlog () =
    let
      val dir = mkTempDir "multi_unit"
      val atoms = PT.newAtomTable ()
      val functors = PT.newFunctorTable ()
      val idNil = PT.atomNil
      val piAppend = mkPi ("append", 3)
      val piDouble = mkPi ("double_int", 2)
      val piMain = mkPi ("main", 0)

      (* Unit A: exports append/3 (CPS) and double_int/2 (direct Semidet twin!) *)
      val pAppend = mkProc (piAppend, W.Nondet, true, [
        (0, [W.SwitchOnTerm {arg = 0, l_var = SOME 1, l_atom = SOME 2, l_int = NONE,
                             l_float = NONE, l_list = SOME 3, l_str = NONE, l_other = NONE}]),
        (1, [W.Try (2, 4)]),
        (4, [W.Trust 3]),
        (2, [W.GetAtom (idNil, 0), W.GetVal (1, 2), W.Proceed]),
        (3, [W.GetList (0, 3, 4), W.GetList (2, 5, 6), W.GetVal (3, 5),
             W.Execute (piAppend, [4, 1, 6])])
      ])
      val pDouble = mkProc (piDouble, W.Semidet, true, [
        (0, [W.Builtin ("int_add", [0, 0], SOME 2), W.GetVal (1, 2), W.Proceed])
      ])
      val progA = mkProg (atoms, functors, [pAppend, pDouble], [])

      (* Unit B: calls Unit A's append/3 via Call AND double_int/2 via DirectCall *)
      val pMain = mkProc (piMain, W.Semidet, true, [
        (0, [W.PutAtom (0, idNil),
             W.PutInt (1, IntInf.fromInt 10), W.PutList (2, 1, 0),
             W.PutInt (3, IntInf.fromInt 20), W.PutList (4, 3, 0),
             W.PutVar 5,
             W.Call (piAppend, [2, 4, 5], 1)]),
        (1, [W.Builtin ("print_term", [5], NONE), W.PutString (6, ":"), W.Builtin ("print_string", [6], NONE),
             W.PutInt (7, IntInf.fromInt 21), W.PutVar 8,
             W.DirectCall (piDouble, [7, 8], NONE),
             W.Builtin ("print_term", [8], NONE), W.Builtin ("nl", [], NONE),
             W.Proceed])
      ])
      val progB = mkProg (atoms, functors, [pMain], [piMain])

      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val savedLint = !Pass.lintGiven
      fun restore () =
        (CompilerSettings.target := savedTarget;
         Pass.level := savedLevel;
         Pass.lintGiven := savedLint)

      fun runTarget (target : string) =
        let
          val () = CompilerSettings.target := target
          val () = Pass.level := 2
          val () = Pass.lintGiven := SOME 2
          val optsA : WamToMid.options = {
            standalone = true, support = NONE, builtins = [], importedProcs = [],
            occursCheck = PT.OccursFalse, swiMode = false,
            entry = WamToMid.EntryNone, reportOutcome = false, wakeupHook = NONE
          }
          val _ = checkMidSize ("multi_unit_a_" ^ target, optsA, progA, 50000)
          val (unitA, exportsA) = WamToMid.compileUnit ({identity = "pl_unit_a", lower = optsA}, progA)
          val importedForB : WamToMid.imported_proc list =
            List.map (fn e => {pi = #pi e, cpsKey = #cpsKey e, directKey = #directKey e, det = #det e}) exportsA
          val optsB : WamToMid.options = {
            standalone = true, support = NONE, builtins = [], importedProcs = importedForB,
            occursCheck = PT.OccursFalse, swiMode = false,
            entry = WamToMid.EntryInit, reportOutcome = true, wakeupHook = NONE
          }
          val _ = checkMidSize ("multi_unit_b_" ^ target, optsB, progB, 50000)
          val (unitB, _) = WamToMid.compileUnit ({identity = "pl_unit_b", lower = optsB}, progB)
          val () = restore ()
          val outRbc = dir ^ "/multi_" ^ target ^ ".rbc"
          val () = SupportAbi.linkWithSupport {
            supportUnits = [],
            prologUnits = [unitA, unitB],
            target = target,
            out = outRbc
          }
          val expected = "[10|[20|[]]]:42\nSUCCESS\n"
        in
          if target = "registers" then
            Expect.eq (fn s => s) ("multi-unit reg", expected, fn () =>
              needCmd ("multi-unit reg", runevmCmd ("--jit=all", outRbc)))
          else
            Expect.eq (fn s => s) ("multi-unit stack", expected, fn () =>
              needCmd ("multi-unit stack", runevmStackCmd outRbc))
        end
    in
      (runTarget "registers"; runTarget "stack")
      handle e => (restore (); raise e)
    end

  (* a predicate says where its first clause is, where its source is registered (MidBuilder.placeAt) *)
  fun testPlaces () : unit =
    let
      fun placed () = String.isSubstring "(from \"nrev.pl\" 8 8)" (MidText.showAll (#mid (WamToMid.lower (WamToMid.defaultOptions, buildNrevDirectProg ()))))
    in
      Expect.that ("no place in a source not registered", not (placed ()));
      Source.register (Source.fromString ("nrev.pl", "a.\nb.\n\n\nnrev.\n"));
      Expect.that ("the place of its line and column", placed ());
      Source.unregister "nrev.pl"
    end
end

structure SupportAbiTestMain = Main (struct
  val name = "pl-support-abi"
  val tests = Test.describe "pl-support-abi" [
    Test.it "standalone-wam-to-mid-vs-interp" (fn () =>
      (SupportAbiTest.testStandaloneSuite (); SupportAbiTest.cleanupTempDirs ())
      handle e => (SupportAbiTest.cleanupTempDirs (); raise e)),
    Test.it "sml-mid-13-ctors-roundtrip" (fn () =>
      (SupportAbiTest.testAll13ConstructorsRoundTrip (); SupportAbiTest.cleanupTempDirs ())
      handle e => (SupportAbiTest.cleanupTempDirs (); raise e)),
    Test.it "real-pl-support-layer" (fn () =>
      (SupportAbiTest.testRealPlSupportLayer (); SupportAbiTest.cleanupTempDirs ())
      handle e => (SupportAbiTest.cleanupTempDirs (); raise e)),
    Test.it "multi-unit-prolog-link" (fn () =>
      (SupportAbiTest.testMultiUnitProlog (); SupportAbiTest.cleanupTempDirs ())
      handle e => (SupportAbiTest.cleanupTempDirs (); raise e)),
    Test.it "places" SupportAbiTest.testPlaces
  ]
end)
val () = SupportAbiTestMain.main ()

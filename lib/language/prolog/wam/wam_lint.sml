(* Structural and semantic validator for WAM-lite programs (wam_lint_sig.sml).

   Implements: WAM_LINT *)
structure WamLint : WAM_LINT =
struct
  exception LintError of string

  val rules : (string * string) list =
    [("functors", "functor table entries reference valid atom ids with non-negative arities"),
     ("dup-proc", "procedure PIs are unique with consistent arity and nregs >= arity"),
     ("init", "initialization goals refer to defined 0-arity procedures"),
     ("dup-block", "block labels within a procedure are non-negative and unique"),
     ("entry", "procedure entry label exists in its blocks"),
     ("empty-block", "every basic block contains at least one instruction"),
     ("terminator", "every block ends with a terminator and has no interior terminators"),
     ("label", "every jump, switch, choice-point, call, catch, or reset target label exists"),
     ("reg", "every register index lies within 0..nregs-1"),
     ("atom", "every referenced atom id lies within the program atom table"),
     ("functor", "every referenced functor id is valid and matches its arity and argument count"),
     ("rat", "rational literals have positive denominators"),
     ("switch", "switch dispatch tables contain no duplicate keys"),
     ("callee", "every Call, Execute, and DirectCall targets a defined procedure with matching arity"),
     ("direct-call", "every DirectCall targets a shift-free Det or Semidet procedure"),
     ("shift-free", "shift-free procedures contain no unenclosed Shift or non-shift-free calls")]

  fun fail (rule : string, ctx : string, msg : string) : 'a =
    raise LintError ("[" ^ rule ^ "] " ^ ctx ^ ": " ^ msg)

  fun findDupInt (xs : int list) : int option =
    let
      fun go ([], _) = NONE
        | go (x :: rest, seen) =
            if List.exists (fn y => y = x) seen then SOME x
            else go (rest, x :: seen)
    in
      go (xs, [])
    end

  fun findDupIntInf (xs : IntInf.int list) : IntInf.int option =
    let
      fun go ([], _) = NONE
        | go (x :: rest, seen) =
            if List.exists (fn y => y = x) seen then SOME x
            else go (rest, x :: seen)
    in
      go (xs, [])
    end

  fun check (prog : Wam.program) : unit =
    let
      val nAtoms = Vector.length (#atoms prog)
      val functors = #functors prog
      val nFunctors = Vector.length functors
      val procs = #procs prog

      (* 1. Validate functor table *)
      val () =
        let
          fun go i =
            if i >= nFunctors then ()
            else
              let val (aid, ar) = Vector.sub (functors, i)
              in
                if aid < 0 orelse aid >= nAtoms then
                  fail ("functors", "functor " ^ Int.toString i,
                        "atom id " ^ Int.toString aid ^ " out of range 0.." ^ Int.toString (nAtoms - 1))
                else if ar < 0 then
                  fail ("functors", "functor " ^ Int.toString i,
                        "negative arity " ^ Int.toString ar)
                else go (i + 1)
              end
        in
          go 0
        end

      (* 2. Check unique procedure PIs and basic proc header invariants *)
      val () =
        let
          fun checkProcs ([], _) = ()
            | checkProcs (p :: rest, seen) =
                let
                  val pi = #pi p
                  val pname = Wam.piToString pi
                in
                  if List.exists (fn q => Wam.piEq (q, pi)) seen then
                    fail ("dup-proc", pname, "duplicate procedure definition")
                  else if #arity p < 0 then
                    fail ("dup-proc", pname, "negative arity " ^ Int.toString (#arity p))
                  else if #arity pi <> #arity p then
                    fail ("dup-proc", pname,
                          "PI arity " ^ Int.toString (#arity pi)
                          ^ " does not match proc arity " ^ Int.toString (#arity p))
                  else if #nregs p < #arity p then
                    fail ("dup-proc", pname,
                          "nregs " ^ Int.toString (#nregs p)
                          ^ " is smaller than arity " ^ Int.toString (#arity p))
                  else checkProcs (rest, pi :: seen)
                end
        in
          checkProcs (procs, [])
        end

      fun lookupProc (pi : Wam.pi) : Wam.proc option =
        Wam.findProc (prog, pi)

      (* 3. Validate init goals *)
      val () =
        List.app (fn pi =>
          let val pname = Wam.piToString pi
          in
            case lookupProc pi of
              NONE => fail ("init", pname, "undefined initialization procedure")
            | SOME p =>
                if #arity p <> 0 then
                  fail ("init", pname, "initialization procedure must have arity 0")
                else ()
          end) (#init prog)

      fun checkAtomId (ctx, aid) =
        if aid < 0 orelse aid >= nAtoms then
          fail ("atom", ctx,
                "atom id " ^ Int.toString aid ^ " out of range 0.." ^ Int.toString (nAtoms - 1))
        else ()

      fun checkFunctorId (ctx, fid) =
        if fid < 0 orelse fid >= nFunctors then
          fail ("functor", ctx,
                "functor id " ^ Int.toString fid ^ " out of range 0.." ^ Int.toString (nFunctors - 1))
        else Vector.sub (functors, fid)

      fun checkCallee (ctx, pi, args) =
        case lookupProc pi of
          NONE => fail ("callee", ctx, "undefined callee " ^ Wam.piToString pi)
        | SOME target =>
            if List.length args <> #arity pi then
              fail ("callee", ctx,
                    "call to " ^ Wam.piToString pi ^ " passes "
                    ^ Int.toString (List.length args) ^ " arguments, expected "
                    ^ Int.toString (#arity pi))
            else target

      (* 4. Validate each procedure *)
      fun checkProc (p : Wam.proc) : unit =
        let
          val pname = Wam.piToString (#pi p)
          val nregs = #nregs p
          val blocks = #blocks p

          (* 4a. Unique non-negative block labels *)
          val blockLabels =
            let
              fun go ([], seen) = seen
                | go (b :: rest, seen) =
                    let val l = #label b
                    in
                      if l < 0 then
                        fail ("dup-block", pname, "negative block label " ^ Int.toString l)
                      else if List.exists (fn x => x = l) seen then
                        fail ("dup-block", pname, "duplicate block label " ^ Int.toString l)
                      else go (rest, l :: seen)
                    end
            in
              go (blocks, [])
            end

          fun hasLabel l = List.exists (fn x => x = l) blockLabels

          (* 4b. Entry label exists *)
          val () =
            if hasLabel (#entry p) then ()
            else fail ("entry", pname, "entry label " ^ Int.toString (#entry p) ^ " does not exist")

          fun checkReg (ctx, r) =
            if r < 0 orelse r >= nregs then
              fail ("reg", ctx,
                    "register " ^ Int.toString r ^ " out of range 0.." ^ Int.toString (nregs - 1))
            else ()

          fun checkLabel (ctx, l) =
            if hasLabel l then ()
            else fail ("label", ctx, "target label " ^ Int.toString l ^ " does not exist")

          fun checkInstr (ctx, ins) =
            let
              val () = List.app (fn r => checkReg (ctx, r)) (Wam.usedRegs ins)
              val () = List.app (fn l => checkLabel (ctx, l)) (Wam.targetLabels ins)
            in
              case ins of
                Wam.GetAtom (aid, _) => checkAtomId (ctx, aid)
              | Wam.PutAtom (_, aid) => checkAtomId (ctx, aid)
              | Wam.GetRat (_, q, _) =>
                  if IntInf.<= (q, IntInf.fromInt 0) then
                    fail ("rat", ctx, "rational denominator must be positive")
                  else ()
              | Wam.PutRat (_, _, q) =>
                  if IntInf.<= (q, IntInf.fromInt 0) then
                    fail ("rat", ctx, "rational denominator must be positive")
                  else ()
              | Wam.GetStr (fid, ar, _, args) =>
                  let val (_, far) = checkFunctorId (ctx, fid)
                  in
                    if ar <> far then
                      fail ("functor", ctx,
                            "get-str arity " ^ Int.toString ar
                            ^ " does not match functor arity " ^ Int.toString far)
                    else if List.length args <> ar then
                      fail ("functor", ctx,
                            "get-str arg list length " ^ Int.toString (List.length args)
                            ^ " does not match arity " ^ Int.toString ar)
                    else ()
                  end
              | Wam.PutStr (_, fid, args) =>
                  let val (_, far) = checkFunctorId (ctx, fid)
                  in
                    if List.length args <> far then
                      fail ("functor", ctx,
                            "put-str arg list length " ^ Int.toString (List.length args)
                            ^ " does not match functor arity " ^ Int.toString far)
                    else ()
                  end
              | Wam.PutDict (_, _, kvs) =>
                  List.app (fn (k, _) => checkAtomId (ctx, k)) kvs
              | Wam.SwitchOnConst {atoms, ints, ...} =>
                  (List.app (fn (a, _) => checkAtomId (ctx, a)) atoms;
                   (case findDupInt (List.map #1 atoms) of
                      SOME a => fail ("switch", ctx, "duplicate atom id " ^ Int.toString a ^ " in switch-on-const")
                    | NONE => ());
                   (case findDupIntInf (List.map #1 ints) of
                      SOME z => fail ("switch", ctx, "duplicate integer " ^ IntInf.toString z ^ " in switch-on-const")
                    | NONE => ()))
              | Wam.SwitchOnStruct {table, ...} =>
                  (List.app (fn (fid, _) => ignore (checkFunctorId (ctx, fid))) table;
                   case findDupInt (List.map #1 table) of
                     SOME fid => fail ("switch", ctx, "duplicate functor id " ^ Int.toString fid ^ " in switch-on-struct")
                   | NONE => ())
              | Wam.Call (pi, args, _) => ignore (checkCallee (ctx, pi, args))
              | Wam.Execute (pi, args) => ignore (checkCallee (ctx, pi, args))
              | Wam.DirectCall (pi, args, _) =>
                  let val target = checkCallee (ctx, pi, args)
                  in
                    if not (#shift_free target) then
                      fail ("direct-call", ctx,
                            "direct-call target " ^ Wam.piToString pi ^ " is not shift-free")
                    else
                      case #det target of
                        Wam.Det => ()
                      | Wam.Semidet => ()
                      | _ =>
                          fail ("direct-call", ctx,
                                "direct-call target " ^ Wam.piToString pi
                                ^ " must be Det or Semidet")
                  end
              | _ => ()
            end

          (* 4c. Validate each block *)
          fun checkBlock (b : Wam.block) : unit =
            let
              val ctx = "in " ^ pname ^ " block " ^ Int.toString (#label b)
              fun walk [] = fail ("empty-block", ctx, "basic block has no instructions")
                | walk [last] =
                    (checkInstr (ctx, last);
                     if Wam.isTerminator last then ()
                     else fail ("terminator", ctx, "block does not end with a terminator"))
                | walk (ins :: rest) =
                    if Wam.isTerminator ins then
                      fail ("terminator", ctx, "terminator instruction appears before end of block")
                    else
                      (checkInstr (ctx, ins);
                       walk rest)
            in
              walk (#instrs b)
            end

          val () = List.app checkBlock blocks

          (* 4d. Check shift-freedom for shift_free = true procedures *)
          val () =
            if not (#shift_free p) then ()
            else
              let
                fun dfs ([], _) = ()
                  | dfs (lbl :: stack, visited) =
                      if List.exists (fn x => x = lbl) visited then dfs (stack, visited)
                      else
                        case Wam.findBlock (p, lbl) of
                          NONE => dfs (stack, lbl :: visited)
                        | SOME b =>
                            let
                              val ctx = "in " ^ pname ^ " block " ^ Int.toString lbl
                              fun scan ([], nexts) = nexts
                                | scan (ins :: rest, nexts) =
                                    case ins of
                                      Wam.Shift _ =>
                                        fail ("shift-free", ctx,
                                              "shift-free procedure executes Shift outside Reset")
                                    | Wam.Call (pi, _, cont) =>
                                        (case lookupProc pi of
                                           SOME target =>
                                             if not (#shift_free target) then
                                               fail ("shift-free", ctx,
                                                     "shift-free procedure calls non-shift-free "
                                                     ^ Wam.piToString pi ^ " outside Reset")
                                             else scan (rest, cont :: nexts)
                                         | NONE => scan (rest, cont :: nexts))
                                    | Wam.Execute (pi, _) =>
                                        (case lookupProc pi of
                                           SOME target =>
                                             if not (#shift_free target) then
                                               fail ("shift-free", ctx,
                                                     "shift-free procedure executes non-shift-free "
                                                     ^ Wam.piToString pi ^ " outside Reset")
                                             else scan (rest, nexts)
                                         | NONE => scan (rest, nexts))
                                    | Wam.Reset (_, _, _, after) =>
                                        (* Reset delimits shifts inside body; only traverse after. *)
                                        scan (rest, after :: nexts)
                                    | _ =>
                                        scan (rest, Wam.targetLabels ins @ nexts)
                              val nexts = scan (#instrs b, [])
                            in
                              dfs (nexts @ stack, lbl :: visited)
                            end
              in
                dfs ([#entry p], [])
              end
        in
          ()
        end
    in
      List.app checkProc procs
    end
end

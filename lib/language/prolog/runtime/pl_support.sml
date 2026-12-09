(* Flat global-state runtime support ABI for compiled Prolog bytecode units
   (pl_support_sig.sml).

   Implements: PL_SUPPORT *)
structure PlSupport : PL_SUPPORT =
struct
  type prompt_frame = {
    id : int,
    payload : PlTerm.term
  }

  type catcher_frame = {
    id : int,
    payload : PlTerm.term,
    trailMark : int,
    solverMark : int,
    promptStack : prompt_frame list
  }

  type solver_snapshot = {
    solver : PlSolvers.mark,
    dictMark : int
  }

  val globalEnv : PlBuiltins.runtime_env ref = ref (PlBuiltins.createEnv ())
  val lastResult : PlTerm.term ref = ref (PlTerm.Atom PlTerm.atomNil)

  val promptStack : prompt_frame list ref = ref []
  val nextPromptId : int ref = ref 1

  val catcherStack : catcher_frame list ref = ref []
  val nextCatcherId : int ref = ref 1

  val slices : PlTerm.forward_trail option array ref = ref (Array.array (32, NONE))
  val nextSliceId : int ref = ref 1

  val solverSnaps : solver_snapshot option array ref = ref (Array.array (32, NONE))
  val solverSnapCount : int ref = ref 0

  fun growOptArray (arrRef : 'a option array ref, needed : int) : unit =
    let
      val old = !arrRef
      val n = Array.length old
    in
      if needed < n then ()
      else
        let
          fun nextCap c = if needed < c then c else nextCap (c * 2)
          val sz = nextCap (if n < 32 then 32 else n)
          val next = Array.array (sz, NONE)
          fun cp i =
            if i >= n then ()
            else (Array.update (next, i, Array.sub (old, i)); cp (i + 1))
        in
          cp 0;
          arrRef := next
        end
    end

  fun resetStacks () : unit =
    (lastResult := PlTerm.Atom PlTerm.atomNil;
     promptStack := [];
     nextPromptId := 1;
     catcherStack := [];
     nextCatcherId := 1;
     slices := Array.array (32, NONE);
     nextSliceId := 1;
     solverSnaps := Array.array (32, NONE);
     solverSnapCount := 0)

  fun rt_init () : unit =
    (globalEnv := PlBuiltins.createEnv ();
     resetStacks ())

  fun rt_init_swi () : unit =
    (globalEnv := PlBuiltins.createSwiEnv ();
     resetStacks ())

  fun rt_env () : PlBuiltins.runtime_env = !globalEnv

  fun rt_set_atoms (names : string vector) : unit =
    let
      val env = !globalEnv
      val oldSt = #term env
      val newAtoms = PlTerm.atomTableFromVector names
      val newSt = PlTerm.newStateWith {
        atoms = newAtoms,
        functors = PlTerm.functors oldSt,
        occurs_check = PlTerm.occursCheck oldSt
      }
      val swiMode = not (!(#strictIso env))
    in
      globalEnv := PlBuiltins.createEnvWithTerm (newSt, swiMode);
      resetStacks ()
    end

  fun rt_set_functors (specs : (int * int) vector) : unit =
    let
      val env = !globalEnv
      val oldSt = #term env
      val newFunctors = PlTerm.functorTableFromVector specs
      val newSt = PlTerm.newStateWith {
        atoms = PlTerm.atoms oldSt,
        functors = newFunctors,
        occurs_check = PlTerm.occursCheck oldSt
      }
      val swiMode = not (!(#strictIso env))
    in
      globalEnv := PlBuiltins.createEnvWithTerm (newSt, swiMode);
      resetStacks ()
    end

  fun rt_intern_atom (name : string) : int =
    PlTerm.internAtom (PlTerm.atoms (#term (!globalEnv)), name)

  fun rt_atom_name (id : int) : string =
    PlTerm.atomName (PlTerm.atoms (#term (!globalEnv)), id)

  fun rt_intern_functor (pair : PlTerm.term) : int =
    case PlTerm.deref pair of
      PlTerm.List (aT, arT) =>
        (case (PlTerm.deref aT, PlTerm.deref arT) of
           (PlTerm.Int aid, PlTerm.Int ar) =>
             PlTerm.internFunctor (PlTerm.functors (#term (!globalEnv)), IntInf.toInt aid, IntInf.toInt ar)
         | _ => ~1)
    | _ => ~1

  (* ---- Term and unification ---- *)

  fun rt_fresh_var () : PlTerm.term =
    PlTerm.freshVar (#term (!globalEnv))

  fun rt_deref (t : PlTerm.term) : PlTerm.term =
    PlTerm.deref t

  fun unifyResultCode PlTerm.UnifyFail = 0
    | unifyResultCode PlTerm.UnifyOk = 1
    | unifyResultCode PlTerm.UnifyOccursError = 2

  fun rt_unify (pair : PlTerm.term) : int =
    case PlTerm.deref pair of
      PlTerm.List (a, b) => unifyResultCode (PlTerm.unify (#term (!globalEnv)) (a, b))
    | _ => 0

  fun rt_unify_oc (pair : PlTerm.term) : int =
    case PlTerm.deref pair of
      PlTerm.List (a, b) => unifyResultCode (PlTerm.unifyWithOccursCheck (#term (!globalEnv)) (a, b))
    | _ => 0

  fun rt_copy_term (t : PlTerm.term) : PlTerm.term =
    PlTerm.copyTerm (#term (!globalEnv)) t

  fun rt_term_eq (pair : PlTerm.term) : bool =
    case PlTerm.deref pair of
      PlTerm.List (a, b) => PlTerm.termEq (a, b)
    | _ => false

  fun rt_term_compare (pair : PlTerm.term) : int =
    case PlTerm.deref pair of
      PlTerm.List (a, b) =>
        (case PlTerm.termCompare (#term (!globalEnv)) (a, b) of
           LESS => ~1
         | EQUAL => 0
         | GREATER => 1)
    | _ => 0

  (* ---- Trail and solver checkpoints ---- *)

  fun rt_trail_mark () : int =
    PlTerm.trailMark (#term (!globalEnv))

  fun rt_trail_undo (mark : int) : unit =
    PlTerm.trailUndo (#term (!globalEnv)) mark

  fun rt_cp_gen () : int =
    PlTerm.cpGen (#term (!globalEnv))

  fun rt_bump_cp_gen () : int =
    PlTerm.bumpCpGen (#term (!globalEnv))

  fun rt_set_cp_gen (gen : int) : unit =
    let
      val st = #term (!globalEnv)
      fun bumpUntil () =
        if PlTerm.cpGen st >= gen then ()
        else (ignore (PlTerm.bumpCpGen st); bumpUntil ())
    in
      bumpUntil ()
    end

  fun rt_tidy_trail (pair : PlTerm.term) : unit =
    case PlTerm.deref pair of
      PlTerm.List (mT, gT) =>
        (case (PlTerm.deref mT, PlTerm.deref gT) of
           (PlTerm.Int m, PlTerm.Int g) =>
             PlTerm.tidyTrail (#term (!globalEnv), IntInf.toInt m, IntInf.toInt g)
         | _ => ())
    | _ => ()

  fun rt_solver_mark () : int =
    let
      val env = !globalEnv
      val snap : solver_snapshot = {
        solver = PlSolvers.checkpointAll (#solvers env),
        dictMark = PlBuiltins.dictTrailMark env
      }
      val id = !solverSnapCount
      val () = solverSnapCount := id + 1
      val () = growOptArray (solverSnaps, id)
    in
      Array.update (!solverSnaps, id, SOME snap);
      id
    end

  fun rt_solver_restore (id : int) : unit =
    let
      val arr = !solverSnaps
    in
      if id < 0 orelse id >= !solverSnapCount then ()
      else
        case Array.sub (arr, id) of
          SOME snap =>
            let val env = !globalEnv in
              PlSolvers.restoreAll (#solvers env, #solver snap);
              PlBuiltins.dictTrailUndo (env, #dictMark snap);
              solverSnapCount := id
            end
        | NONE => ()
    end

  (* ---- Delimited control ---- *)

  fun rt_prompt_push (payload : PlTerm.term) : int =
    let
      val id = !nextPromptId
      val () = nextPromptId := id + 1
      val st = #term (!globalEnv)
    in
      promptStack := {id = id, payload = payload} :: !promptStack;
      PlTerm.enterPrompt st;
      id
    end

  fun rt_prompt_pop () : PlTerm.term =
    let
      val st = #term (!globalEnv)
    in
      case !promptStack of
        [] => PlTerm.Atom PlTerm.atomNil
      | top :: rest =>
          (promptStack := rest;
           PlTerm.leavePrompt st;
           #payload top)
    end

  fun rt_prompt_depth () : int =
    PlTerm.promptDepth (#term (!globalEnv))

  fun rt_trail_slice (mark : int) : int =
    let
      val st = #term (!globalEnv)
      val sl = PlTerm.trailSlice st mark
      val id = !nextSliceId
      val () = nextSliceId := id + 1
      val () = growOptArray (slices, id)
    in
      Array.update (!slices, id, SOME sl);
      id
    end

  fun rt_trail_replay (handleId : int) : unit =
    let
      val arr = !slices
    in
      if handleId < 0 orelse handleId >= Array.length arr then ()
      else
        case Array.sub (arr, handleId) of
          SOME sl => PlTerm.trailReplay (#term (!globalEnv)) sl
        | NONE => ()
    end

  (* ---- Exception catcher stack ---- *)

  fun rt_catch_push (payload : PlTerm.term) : int =
    let
      val id = !nextCatcherId
      val () = nextCatcherId := id + 1
      val tm = rt_trail_mark ()
      val sm = rt_solver_mark ()
      val frame : catcher_frame = {
        id = id,
        payload = payload,
        trailMark = tm,
        solverMark = sm,
        promptStack = !promptStack
      }
    in
      catcherStack := frame :: !catcherStack;
      id
    end

  fun rt_catch_pop () : unit =
    case !catcherStack of
      [] => ()
    | _ :: rest => catcherStack := rest

  fun rt_catch_throw (ball : PlTerm.term) : PlTerm.term =
    let
      val st = #term (!globalEnv)
      val ballCopy = PlTerm.copyTerm st ball
    in
      case !catcherStack of
        [] => PlTerm.Atom PlTerm.atomNil
      | top :: rest =>
          (catcherStack := rest;
           PlTerm.trailUndo st (#trailMark top);
           rt_solver_restore (#solverMark top);
           PlTerm.clearWakeups st;
           promptStack := #promptStack top;
           PlTerm.setPromptDepth (st, List.length (!promptStack));
           PlTerm.List (#payload top, ballCopy))
    end

  (* ---- Attributed variable wakeups ---- *)

  fun rt_has_wakeups () : bool =
    PlTerm.hasWakeups (#term (!globalEnv))

  fun rt_take_wakeups () : PlTerm.term =
    let
      val st = #term (!globalEnv)
      val ws = PlTerm.takeWakeups st
      val aid = PlTerm.internAtom (PlTerm.atoms st, "$wakeup")
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 4)
      fun flattenOne ((cell, attrs, boundVal), acc) =
        let
          fun go (PlTerm.AttrNil, a) = a
            | go (PlTerm.AttrEntry (mid, aval, rest), a) =
                let
                  val item = PlTerm.Str (fid, Vector.fromList [
                    PlTerm.Var cell, PlTerm.Atom mid, aval, boundVal
                  ])
                in
                  go (rest, item :: a)
                end
        in
          go (attrs, acc)
        end
      val items = List.rev (List.foldl flattenOne [] ws)
    in
      PlTerm.makeList items
    end

  fun rt_clear_wakeups () : unit =
    PlTerm.clearWakeups (#term (!globalEnv))

  (* ---- Built-in dispatch and output ---- *)

  fun termToName (st : PlTerm.state, nameTerm : PlTerm.term) : string option =
    case PlTerm.deref nameTerm of
      PlTerm.String s => SOME s
    | PlTerm.Atom aid => SOME (PlTerm.atomName (PlTerm.atoms st, aid))
    | _ => NONE

  fun listToArgs (t : PlTerm.term) : PlTerm.term list =
    let
      fun go (cur, acc) =
        case PlTerm.deref cur of
          PlTerm.List (h, tl) => go (tl, h :: acc)
        | _ => List.rev acc
    in
      go (t, [])
    end

  fun finishBuiltin (res : WamInterp.builtin_result) : int =
    case res of
      WamInterp.BuiltinFail =>
        (lastResult := PlTerm.Atom PlTerm.atomNil; 0)
    | WamInterp.BuiltinOk NONE =>
        (lastResult := PlTerm.Atom PlTerm.atomTrue; 1)
    | WamInterp.BuiltinOk (SOME t) =>
        (lastResult := t; 1)
    | WamInterp.BuiltinThrow ball =>
        (lastResult := ball; 2)

  fun rt_builtin (req : PlTerm.term) : int =
    let
      val env = !globalEnv
      val st = #term env
    in
      case PlTerm.deref req of
        PlTerm.List (nameT, argsList) =>
          (case termToName (st, nameT) of
             SOME nm => finishBuiltin (PlBuiltins.dispatch (env, nm, listToArgs argsList))
           | NONE => 0)
      | _ => 0
    end

  fun rt_builtin_vec (vec : PlTerm.term vector) : int =
    let
      val env = !globalEnv
      val st = #term env
      val n = Vector.length vec
    in
      if n = 0 then 0
      else
        case termToName (st, Vector.sub (vec, 0)) of
          SOME nm =>
            let val args = List.tabulate (n - 1, fn i => Vector.sub (vec, i + 1)) in
              finishBuiltin (PlBuiltins.dispatch (env, nm, args))
            end
        | NONE => 0
    end

  fun rt_last_result () : PlTerm.term = !lastResult

  fun rt_write_string (s : string) : unit =
    let val env = !globalEnv in
      PlIo.putString (#term env, #io env, PlIo.currentOutput (#io env), s)
    end

  fun rt_print_binding (pair : PlTerm.term) : unit =
    let
      val env = !globalEnv
      val st = #term env
      val io = #io env
    in
      case PlTerm.deref pair of
        PlTerm.List (nmT, valT) =>
          let
            val nm =
              case PlTerm.deref nmT of
                PlTerm.String s => s
              | PlTerm.Atom aid => PlTerm.atomName (PlTerm.atoms st, aid)
              | _ => "_"
            val wopts : PlIo.write_opts = {
              quoted = true,
              ignoreOps = false,
              numbervars = true,
              maxDepth = NONE,
              variableNames = [],
              opTable = !(#ops env)
            }
            val formatted = PlIo.formatTerm (st, valT, wopts)
          in
            PlIo.putString (st, io, PlIo.currentOutput io, nm ^ " = " ^ formatted)
          end
      | _ => ()
    end

  fun rt_halt (code : int) : unit =
    let
      val env = !globalEnv
      val _ = PlBuiltins.dispatch (env, "halt", [PlTerm.Int (IntInf.fromInt code)])
    in
      ()
    end
end

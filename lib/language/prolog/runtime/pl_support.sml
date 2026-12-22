(* Flat global-state runtime support ABI for compiled Prolog bytecode units
   (pl_support_sig.sml).

   Implements: PL_SUPPORT *)
structure PlSupport : PL_SUPPORT =
struct
  exception RtUncaught of PlTerm.term
  exception RtDirectFail
  exception RtDirectSucceeded
  exception RtDirectEscape of int * (PlTerm.term -> unit) * PlTerm.term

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

  type cps_delim_entry = {
    pid : int,
    retSk : (unit -> unit) -> unit
  }

  datatype cps_catcher_frame = CpsCatcher of {
    id : int,
    trailMark : int,
    solverMark : int,
    directDepth : int,
    savedCatchers : cps_catcher_frame list,
    savedPrompts : cps_delim_prompt list,
    savedDelims : cps_delim_entry list,
    hFk : unit -> unit,
    isReanchored : bool,
    invoke : (PlTerm.term -> unit) ref
  }

  and cps_delim_prompt = CpsPrompt of {
    pid : int,
    trailBase : int,
    solverBase : int,
    baseCatchers : cps_catcher_frame list,
    onNormal : (unit -> unit) -> unit,
    onShift : (PlTerm.term -> unit) ref
  }

  type cps_cont_entry = {
    pid : int,
    runCont : (unit -> unit) -> unit,
    sliceId : int,
    savedDelims : cps_delim_entry list,
    savedCatchers : cps_catcher_frame list
  }

  type cps_cut_entry = {
    fk : unit -> unit,
    mark : int,
    gen : int
  }

  type pred_entry = {
    exported : bool,
    bootIso : bool,
    autoExt : bool,
    priv : bool,
    fnRef : (PlTerm.term -> unit) ref
  }

  type alias_entry = {
    tgtMod : string,
    tgtName : string,
    exported : bool
  }

  type solver_snapshot = {
    solver : PlSolvers.mark,
    dictMark : int
  }

  val noopFk : unit -> unit = fn () => ()
  val noopSk : (unit -> unit) -> unit = fn fk => fk ()
  val noopInv : PlTerm.term -> unit = fn _ => ()

  val globalEnv : PlBuiltins.runtime_env ref = ref (PlBuiltins.createEnv ())
  val lastResult : PlTerm.term ref = ref (PlTerm.Atom PlTerm.atomNil)
  val quintusModeRef : bool ref = ref false
  val entryModuleRef : string ref = ref "user"

  val promptStack : prompt_frame list ref = ref []
  val nextPromptId : int ref = ref 1

  val catcherStack : catcher_frame list ref = ref []
  val nextCatcherId : int ref = ref 1

  val cpsPromptStack : cps_delim_prompt list ref = ref []
  val cpsDelimStack : cps_delim_entry list ref = ref []
  val cpsCatcherStack : cps_catcher_frame list ref = ref []
  val nextCpsId : int ref = ref 1
  val directDepthRef : int ref = ref 0

  val cpsCuts : cps_cut_entry DynArray.t =
    DynArray.new (32, {fk = noopFk, mark = 0, gen = 0})
  val cpsConts : cps_cont_entry DynArray.t =
    DynArray.new (32, {pid = 0, runCont = noopSk, sliceId = 0, savedDelims = [], savedCatchers = []})

  val lastThrownHFk : (unit -> unit) ref = ref noopFk
  val lastThrownReanc : bool ref = ref false

  val lastResetRestore : (unit -> unit) ref = ref noopFk
  val lastShiftSnap : (cps_delim_prompt list * cps_delim_entry list * cps_catcher_frame list *
                       int * int * cps_delim_entry list * cps_delim_entry list *
                       cps_catcher_frame list * cps_delim_prompt list * (PlTerm.term -> unit)) ref =
    ref ([], [], [], 0, 0, [], [], [], [], noopInv)
  val lastShiftCont : PlTerm.term ref = ref (PlTerm.Atom PlTerm.atomNil)
  val lastShiftFk : (unit -> unit) ref = ref noopFk

  val lastContCid : int ref = ref 0
  val lastContMark : int ref = ref 0
  val lastContSmark : int ref = ref 0
  val lastContRestore : (unit -> unit) ref = ref noopFk
  val lastContSk : ((unit -> unit) -> unit) ref = ref noopSk

  val predRegistry : pred_entry StringMap.map ref = ref StringMap.empty
  val aliasRegistry : alias_entry StringMap.map ref = ref StringMap.empty
  val pendingPredMeta : (string * pred_entry) option ref = ref NONE
  val foundPredRef : (PlTerm.term -> unit) ref = ref noopInv
  val metaSkRef : ((unit -> unit) -> unit) ref = ref noopSk
  val metaFkRef : (unit -> unit) ref = ref noopFk

  val wakeupHookRef : (PlTerm.term -> unit) option ref = ref NONE
  val wakeupSkRef : ((unit -> unit) -> unit) ref = ref noopSk
  val wakeupFkRef : (unit -> unit) ref = ref noopFk

  val slices : PlTerm.forward_trail DynArray.t = DynArray.new (32, Vector.fromList [])

  val solverSnaps : solver_snapshot option DynArray.t = DynArray.new (32, NONE)

  fun resetStacks () : unit =
    (lastResult := PlTerm.Atom PlTerm.atomNil;
     quintusModeRef := false;
     entryModuleRef := "user";
     promptStack := [];
     nextPromptId := 1;
     catcherStack := [];
     nextCatcherId := 1;
     cpsPromptStack := [];
     cpsDelimStack := [];
     cpsCatcherStack := [];
     nextCpsId := 1;
     directDepthRef := 0;
     DynArray.clear cpsCuts;
     DynArray.clear cpsConts;
     lastThrownHFk := noopFk;
     lastThrownReanc := false;
     lastResetRestore := noopFk;
     lastShiftCont := PlTerm.Atom PlTerm.atomNil;
     lastShiftFk := noopFk;
     lastContCid := 0;
     lastContMark := 0;
     lastContSmark := 0;
     lastContRestore := noopFk;
     lastContSk := noopSk;
     predRegistry := StringMap.empty;
     aliasRegistry := StringMap.empty;
     pendingPredMeta := NONE;
     foundPredRef := noopInv;
     metaSkRef := noopSk;
     metaFkRef := noopFk;
     wakeupHookRef := NONE;
     wakeupSkRef := noopSk;
     wakeupFkRef := noopFk;
     DynArray.clear slices;
     DynArray.clear solverSnaps)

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
        (case (PlTerm.toIntInf (PlTerm.deref aT), PlTerm.toIntInf (PlTerm.deref arT)) of
           (SOME aid, SOME ar) =>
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
        (case (PlTerm.toIntInf (PlTerm.deref mT), PlTerm.toIntInf (PlTerm.deref gT)) of
           (SOME m, SOME g) =>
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
      val id = DynArray.length solverSnaps
    in
      DynArray.push (solverSnaps, SOME snap);
      id
    end

  fun rt_solver_restore (id : int) : unit =
    if id < 0 orelse id >= DynArray.length solverSnaps then ()
    else
      case DynArray.sub (solverSnaps, id) of
        SOME snap =>
          let val env = !globalEnv in
            PlSolvers.restoreAll (#solvers env, #solver snap);
            PlBuiltins.dictTrailUndo (env, #dictMark snap);
            DynArray.truncate (solverSnaps, id)
          end
      | NONE => ()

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
    in
      DynArray.push (slices, sl);
      DynArray.length slices
    end

  fun rt_trail_replay (handleId : int) : unit =
    let
      val idx = handleId - 1
    in
      if idx < 0 orelse idx >= DynArray.length slices then ()
      else PlTerm.trailReplay (#term (!globalEnv)) (DynArray.sub (slices, idx))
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
      val _ = PlBuiltins.dispatch (env, "halt", [PlTerm.fromInt code])
    in
      ()
    end

  (* ---- Non-destructive configuration and functor lookup ---- *)

  fun termToAtomOrStr (st : PlTerm.state, t : PlTerm.term) : string option =
    case PlTerm.deref t of
      PlTerm.Atom aid => SOME (PlTerm.atomName (PlTerm.atoms st, aid))
    | PlTerm.String s => SOME s
    | _ => NONE

  fun rt_configure (spec : PlTerm.term) : unit =
    let
      val env = !globalEnv
      val st = #term env
      val swiAll = [
        "attvar", "chr", "clpb", "clpfd", "clpq", "clpr",
        "delimited", "rationals", "swi-dicts", "swi-strings", "tabling"
      ]
      fun applyItems (flags : int, entryMod : string, unk : string, oc : string, extsT : PlTerm.term) =
        let
          val swiMode = (flags mod 2) = 1
          val qMode = ((flags div 2) mod 2) = 1
        in
          quintusModeRef := qMode;
          entryModuleRef := entryMod;
          #unknown env := unk;
          (case oc of
             "true" => PlTerm.setOccursCheck (st, PlTerm.OccursTrue)
           | "error" => PlTerm.setOccursCheck (st, PlTerm.OccursError)
           | _ => PlTerm.setOccursCheck (st, PlTerm.OccursFalse));
          if swiMode then
            (#strictIso env := false;
             #ops env := PlOp.merge (!(#ops env),
               PlOp.merge (PlOp.merge (PlOp.merge (PlOp.merge (PlOp.swiExt, PlOp.clpfdExt),
                 PlOp.rationalExt), PlOp.dictExt), PlOp.chrExt));
             List.app (fn e => PlBuiltins.enableExtension (env, e)) swiAll)
          else
            #strictIso env := true;
          let
            fun walkExts cur =
              case PlTerm.deref cur of
                PlTerm.List (h, tl) =>
                  (case termToAtomOrStr (st, h) of
                     SOME ext => PlBuiltins.enableExtension (env, ext)
                   | NONE => ();
                   walkExts tl)
              | _ => ()
          in
            walkExts extsT
          end
        end
    in
      case PlTerm.deref spec of
        PlTerm.List (flagsT, rest1) =>
          (case PlTerm.deref rest1 of
             PlTerm.List (entryT, rest2) =>
               (case PlTerm.deref rest2 of
                  PlTerm.List (unkT, rest3) =>
                    (case PlTerm.deref rest3 of
                       PlTerm.List (ocT, extsT) =>
                         let
                           val flags = case PlTerm.toIntInf (PlTerm.deref flagsT) of SOME z => IntInf.toInt z | NONE => 0
                           val entryMod = getOpt (termToAtomOrStr (st, entryT), "user")
                           val unk = getOpt (termToAtomOrStr (st, unkT), "error")
                           val oc = getOpt (termToAtomOrStr (st, ocT), "false")
                         in
                           applyItems (flags, entryMod, unk, oc, extsT)
                         end
                     | _ => ())
                | _ => ())
           | _ => ())
      | _ => ()
    end

  fun rt_mode_flags () : int =
    let
      val env = !globalEnv
      val swiBit = if not (!(#strictIso env)) then 1 else 0
      val qBit = if !quintusModeRef then 2 else 0
      val unkBit =
        let val u = !(#unknown env) in
          if u = "fail" orelse u = "warning" then 4 else 0
        end
      val delimBit = if PlBuiltins.hasExtension (env, "delimited") then 8 else 0
      val occBits =
        case PlTerm.occursCheck (#term env) of
          PlTerm.OccursFalse => 0
        | PlTerm.OccursTrue => 16
        | PlTerm.OccursError => 32
    in
      swiBit + qBit + unkBit + delimBit + occBits
    end

  fun rt_entry_module () : string = !entryModuleRef

  fun rt_unknown_is_fail () : bool =
    let val u = !(#unknown (!globalEnv)) in
      u = "fail" orelse u = "warning"
    end

  fun rt_functor_atom (fid : int) : int =
    #1 (PlTerm.functorInfo (PlTerm.functors (#term (!globalEnv)), fid))
    handle Subscript => 0

  fun rt_functor_arity (fid : int) : int =
    #2 (PlTerm.functorInfo (PlTerm.functors (#term (!globalEnv)), fid))
    handle Subscript => 0

  (* ---- Shared cross-unit runtime exceptions ---- *)

  fun rt_raise_uncaught (ball : PlTerm.term) : unit =
    raise RtUncaught ball

  fun rt_raise_direct_fail () : unit =
    raise RtDirectFail

  fun rt_raise_direct_succeeded () : unit =
    raise RtDirectSucceeded

  fun rt_exn_kind (e : exn) : int =
    case e of
      RtUncaught _ => 1
    | RtDirectFail => 2
    | RtDirectSucceeded => 3
    | RtDirectEscape _ => 4
    | _ => 0

  fun rt_uncaught_ball (e : exn) : PlTerm.term =
    case e of
      RtUncaught b => b
    | _ => PlTerm.Atom PlTerm.atomNil

  fun rt_escape_cdd (e : exn) : int =
    case e of
      RtDirectEscape (cdd, _, _) => cdd
    | _ => 0

  fun rt_escape_invoke (e : exn) : PlTerm.term -> unit =
    case e of
      RtDirectEscape (_, inv, _) => inv
    | _ => noopInv

  fun rt_escape_ball (e : exn) : PlTerm.term =
    case e of
      RtDirectEscape (_, _, ball) => ball
    | _ => PlTerm.Atom PlTerm.atomNil

  (* ---- Shared cross-unit CPS control state ---- *)

  fun syncCpsPromptDepth () : unit =
    PlTerm.setPromptDepth (#term (!globalEnv), List.length (!cpsPromptStack) + List.length (!promptStack))

  val emptyCtrlRestore : unit -> unit =
    fn () =>
      (cpsPromptStack := [];
       cpsDelimStack := [];
       cpsCatcherStack := [];
       syncCpsPromptDepth ())

  fun rt_save_ctrl () : unit -> unit =
    let
      val ps = !cpsPromptStack
      val ds = !cpsDelimStack
      val cs = !cpsCatcherStack
    in
      if null ps andalso null ds andalso null cs then emptyCtrlRestore
      else
        fn () =>
          (cpsPromptStack := ps;
           cpsDelimStack := ds;
           cpsCatcherStack := cs;
           syncCpsPromptDepth ())
    end

  fun rt_direct_depth () : int = !directDepthRef
  fun rt_set_direct_depth (d : int) : unit = directDepthRef := d

  fun rt_alloc_cut (fk : unit -> unit) : int =
    let val id = DynArray.length cpsCuts in
      DynArray.push (cpsCuts, {fk = fk, mark = 0, gen = 0});
      id
    end

  fun rt_set_cut_meta (spec : PlTerm.term) : unit =
    case PlTerm.deref spec of
      PlTerm.List (cT, rest) =>
        (case PlTerm.deref rest of
           PlTerm.List (mT, gT) =>
             (case (PlTerm.toIntInf (PlTerm.deref cT), PlTerm.toIntInf (PlTerm.deref mT), PlTerm.toIntInf (PlTerm.deref gT)) of
                (SOME cz, SOME mz, SOME gz) =>
                  let val cid = IntInf.toInt cz in
                    if cid >= 0 andalso cid < DynArray.length cpsCuts then
                      let val old = DynArray.sub (cpsCuts, cid) in
                        DynArray.update (cpsCuts, cid, {
                          fk = #fk old,
                          mark = IntInf.toInt mz,
                          gen = IntInf.toInt gz
                        })
                      end
                    else ()
                  end
              | _ => ())
         | _ => ())
    | _ => ()

  fun rt_cut_count () : int = DynArray.length cpsCuts

  fun rt_cut_fk (cid : int) : unit -> unit =
    if cid >= 0 andalso cid < DynArray.length cpsCuts then #fk (DynArray.sub (cpsCuts, cid))
    else noopFk

  fun rt_cut_mark (cid : int) : int =
    if cid >= 0 andalso cid < DynArray.length cpsCuts then #mark (DynArray.sub (cpsCuts, cid))
    else 0

  fun rt_cut_gen (cid : int) : int =
    if cid >= 0 andalso cid < DynArray.length cpsCuts then #gen (DynArray.sub (cpsCuts, cid))
    else 0

  fun removeCpsCatcher (cid : int, [] : cps_catcher_frame list) : cps_catcher_frame list = []
    | removeCpsCatcher (cid, (ce as CpsCatcher r) :: rest) =
        if #id r = cid then rest else ce :: removeCpsCatcher (cid, rest)

  fun splitCpsCatchers (base : cps_catcher_frame list, cur : cps_catcher_frame list) : cps_catcher_frame list =
    let
      val baseId = case base of [] => ~1 | CpsCatcher r :: _ => #id r
      fun go [] = []
        | go ((ce as CpsCatcher r) :: rest) = if #id r = baseId then [] else ce :: go rest
    in
      go cur
    end

  fun popCpsDelim (pid : int, [] : cps_delim_entry list)
      : bool * ((unit -> unit) -> unit) * cps_delim_entry list * cps_delim_entry list =
        (false, noopSk, [], [])
    | popCpsDelim (pid, d :: rest) =
        if #pid d = pid then (true, #retSk d, [], rest)
        else
          let val (ok, rsk, above, below) = popCpsDelim (pid, rest) in
            (ok, rsk, d :: above, below)
          end

  fun reanchorCpsCatchers
      ([], baseC : cps_catcher_frame list, _ : cps_delim_prompt list,
       _ : cps_delim_entry list, _ : int, _ : int, _ : int, _ : unit -> unit)
      : cps_catcher_frame list = baseC
    | reanchorCpsCatchers (CpsCatcher ce :: rest, baseC, liveP, liveD, mark, smark, curDD, rFk) =
        let
          val tail = reanchorCpsCatchers (rest, baseC, liveP, liveD, mark, smark, curDD, rFk)
          val ce' = CpsCatcher {
            id = #id ce,
            trailMark = mark,
            solverMark = smark,
            directDepth = curDD,
            savedCatchers = tail,
            savedPrompts = liveP,
            savedDelims = liveD,
            hFk = rFk,
            isReanchored = true,
            invoke = #invoke ce
          }
        in
          ce' :: tail
        end

  fun rt_catch_cps_push (fk : unit -> unit) : int =
    let
      val cid = !nextCpsId
      val () = nextCpsId := cid + 1
      val st = #term (!globalEnv)
      val tm = PlTerm.trailMark st
      val sm = rt_solver_mark ()
      val _ = PlTerm.bumpCpGen st
      val prevC = !cpsCatcherStack
      val ce = CpsCatcher {
        id = cid,
        trailMark = tm,
        solverMark = sm,
        directDepth = !directDepthRef,
        savedCatchers = prevC,
        savedPrompts = !cpsPromptStack,
        savedDelims = !cpsDelimStack,
        hFk = fk,
        isReanchored = false,
        invoke = ref noopInv
      }
    in
      cpsCatcherStack := ce :: prevC;
      cid
    end

  fun rt_catch_set_invoke (invFn : PlTerm.term -> unit) : unit =
    case !cpsCatcherStack of
      CpsCatcher ce :: _ => #invoke ce := invFn
    | [] => ()

  fun rt_catch_remove (cid : int) : unit =
    cpsCatcherStack := removeCpsCatcher (cid, !cpsCatcherStack)

  fun rt_catch_save_and_remove (cid : int) : unit -> unit =
    let
      val saved = !cpsCatcherStack
      val () = cpsCatcherStack := removeCpsCatcher (cid, saved)
    in
      fn () => cpsCatcherStack := saved
    end

  fun rt_catch_hfk () : unit -> unit = !lastThrownHFk
  fun rt_catch_reanc () : bool = !lastThrownReanc

  fun rt_throw (ball : PlTerm.term) : unit =
    let
      val st = #term (!globalEnv)
      val ballCopy = PlTerm.copyTerm st ball
    in
      case !cpsCatcherStack of
        [] => raise RtUncaught ballCopy
      | CpsCatcher ce :: _ =>
          (PlTerm.trailUndo st (#trailMark ce);
           rt_solver_restore (#solverMark ce);
           PlTerm.clearWakeups st;
           cpsCatcherStack := #savedCatchers ce;
           cpsPromptStack := #savedPrompts ce;
           syncCpsPromptDepth ();
           cpsDelimStack := #savedDelims ce;
           lastThrownHFk := #hFk ce;
           lastThrownReanc := #isReanchored ce;
           let val inv = !(#invoke ce) in
             if !directDepthRef > #directDepth ce then
               raise RtDirectEscape (#directDepth ce, inv, ballCopy)
             else
               inv ballCopy
           end)
    end

  fun rt_reset_begin (onNormal : (unit -> unit) -> unit) : int =
    let
      val pid = !nextCpsId
      val () = nextCpsId := pid + 1
      val st = #term (!globalEnv)
      val tm = PlTerm.trailMark st
      val sm = rt_solver_mark ()
      val _ = PlTerm.bumpCpGen st
      val pr = CpsPrompt {
        pid = pid,
        trailBase = tm,
        solverBase = sm,
        baseCatchers = !cpsCatcherStack,
        onNormal = onNormal,
        onShift = ref noopInv
      }
      val de : cps_delim_entry = {pid = pid, retSk = onNormal}
    in
      cpsPromptStack := pr :: !cpsPromptStack;
      cpsDelimStack := de :: !cpsDelimStack;
      syncCpsPromptDepth ();
      pid
    end

  fun rt_reset_set_shift (onShift : PlTerm.term -> unit) : unit =
    case !cpsPromptStack of
      CpsPrompt p :: _ => #onShift p := onShift
    | [] => ()

  fun rt_reset_end (pid : int) : (unit -> unit) -> unit =
    let
      val prevP = !cpsPromptStack
      val prevD = !cpsDelimStack
      val () =
        case prevP of
          CpsPrompt p :: ps => if #pid p = pid then (cpsPromptStack := ps; syncCpsPromptDepth ()) else ()
        | [] => ()
      val (_, retSk, above, below) = popCpsDelim (pid, prevD)
      val () = cpsDelimStack := above @ below
      val () =
        lastResetRestore :=
          (fn () =>
             (cpsPromptStack := prevP;
              syncCpsPromptDepth ();
              cpsDelimStack := prevD))
    in
      retSk
    end

  fun rt_reset_restore_fn () : unit -> unit = !lastResetRestore

  fun rt_reset_fail (pid : int) : unit =
    let
      val curP = !cpsPromptStack
      val curD = !cpsDelimStack
      val () =
        case curP of
          CpsPrompt p :: ps => if #pid p = pid then (cpsPromptStack := ps; syncCpsPromptDepth ()) else ()
        | [] => ()
      val (found, _, above, below) = popCpsDelim (pid, curD)
    in
      if found then cpsDelimStack := above @ below else ()
    end

  fun rt_shift_begin () : bool =
    case !cpsPromptStack of
      [] => false
    | CpsPrompt pTop :: outerP =>
        let
          val prevP = CpsPrompt pTop :: outerP
          val prevD = !cpsDelimStack
          val prevC = !cpsCatcherStack
          val pid = #pid pTop
          val sliceId = rt_trail_slice (#trailBase pTop)
          val (found, _, capD0, belD0) = popCpsDelim (pid, prevD)
          val (capD, belD) = if found then (capD0, belD0) else ([], prevD)
        in
          lastShiftSnap := (prevP, prevD, prevC, pid, sliceId, capD, belD, #baseCatchers pTop, outerP, !(#onShift pTop));
          true
        end

  fun rt_shift_commit (runCont : (unit -> unit) -> unit) : int =
    let
      val (_, _, prevC, pid, sliceId, capD, _, baseC, _, _) = !lastShiftSnap
      val cid = DynArray.length cpsConts
      val capC = splitCpsCatchers (baseC, prevC)
      val entry : cps_cont_entry = {
        pid = pid,
        runCont = runCont,
        sliceId = sliceId,
        savedDelims = capD,
        savedCatchers = capC
      }
    in
      DynArray.push (cpsConts, entry);
      lastShiftCont := PlTerm.Blob (PlTerm.blobCont, cid);
      cid
    end

  fun rt_shift_finish (fk : unit -> unit) : PlTerm.term -> unit =
    let
      val (prevP, prevD, prevC, _, _, _, belD, baseC, outerP, onShift) = !lastShiftSnap
      val () =
        lastShiftFk :=
          (fn () =>
             (cpsPromptStack := prevP;
              syncCpsPromptDepth ();
              cpsDelimStack := prevD;
              cpsCatcherStack := prevC;
              fk ()))
    in
      cpsPromptStack := outerP;
      syncCpsPromptDepth ();
      cpsDelimStack := belD;
      cpsCatcherStack := baseC;
      onShift
    end

  fun rt_shift_cont () : PlTerm.term = !lastShiftCont
  fun rt_shift_fk () : unit -> unit = !lastShiftFk

  fun rt_cont_valid (cid : int) : bool =
    cid >= 0 andalso cid < DynArray.length cpsConts

  fun rt_cont_slice (cid : int) : int =
    if cid >= 0 andalso cid < DynArray.length cpsConts then #sliceId (DynArray.sub (cpsConts, cid))
    else 0

  fun rt_cont_begin (spec : PlTerm.term) : unit =
    let
      val st = #term (!globalEnv)
      val prevP = !cpsPromptStack
      val prevD = !cpsDelimStack
      val prevC = !cpsCatcherStack
      val (cid, mark, smark) =
        case PlTerm.deref spec of
          PlTerm.List (cT, r1) =>
            (case PlTerm.deref r1 of
               PlTerm.List (mT, sT) =>
                 (case (PlTerm.toIntInf (PlTerm.deref cT), PlTerm.toIntInf (PlTerm.deref mT), PlTerm.toIntInf (PlTerm.deref sT)) of
                    (SOME c, SOME m, SOME s) =>
                      (IntInf.toInt c, IntInf.toInt m, IntInf.toInt s)
                  | _ => (0, 0, 0))
             | _ => (0, 0, 0))
        | _ => (0, 0, 0)
    in
      lastContCid := cid;
      lastContMark := mark;
      lastContSmark := smark;
      lastContRestore :=
        (fn () =>
           (PlTerm.trailUndo st mark;
            rt_solver_restore smark;
            PlTerm.clearWakeups st;
            cpsPromptStack := prevP;
            syncCpsPromptDepth ();
            cpsDelimStack := prevD;
            cpsCatcherStack := prevC))
    end

  fun rt_cont_restore_fn () : unit -> unit = !lastContRestore

  fun rt_cont_set_sk (sk : (unit -> unit) -> unit) : unit =
    lastContSk := sk

  fun rt_cont_commit (resumeFk : unit -> unit) : (unit -> unit) -> unit =
    let
      val cid = !lastContCid
      val entry = DynArray.sub (cpsConts, cid)
      val prevP = !cpsPromptStack
      val prevD = !cpsDelimStack
      val prevC = !cpsCatcherStack
      val midD = {pid = #pid entry, retSk = !lastContSk} :: prevD
      val newD = #savedDelims entry @ midD
      val newC = reanchorCpsCatchers (#savedCatchers entry, prevC, prevP, newD,
                                      !lastContMark, !lastContSmark, !directDepthRef, resumeFk)
    in
      cpsDelimStack := newD;
      cpsCatcherStack := newC;
      #runCont entry
    end

  (* ---- Cross-unit meta-call predicate registry, built-ins, and wakeup hooks ---- *)

  fun predKey (m : string, nm : string, ar : int) : string =
    m ^ "\000" ^ nm ^ "/" ^ Int.toString ar

  fun rt_register_pred_meta (spec : PlTerm.term) : unit =
    let val st = #term (!globalEnv) in
      case PlTerm.deref spec of
        PlTerm.List (mT, r1) =>
          (case PlTerm.deref r1 of
             PlTerm.List (nT, r2) =>
               (case PlTerm.deref r2 of
                  PlTerm.List (aT, fT) =>
                    let
                      val m = getOpt (termToAtomOrStr (st, mT), "user")
                      val nm = getOpt (termToAtomOrStr (st, nT), "")
                      val ar = case PlTerm.toIntInf (PlTerm.deref aT) of SOME z => IntInf.toInt z | NONE => 0
                      val flags = case PlTerm.toIntInf (PlTerm.deref fT) of SOME z => IntInf.toInt z | NONE => 0
                      val entry : pred_entry = {
                        exported = (flags mod 2) = 1,
                        bootIso = ((flags div 2) mod 2) = 1,
                        autoExt = ((flags div 4) mod 2) = 1,
                        priv = ((flags div 8) mod 2) = 1,
                        fnRef = ref noopInv
                      }
                    in
                      pendingPredMeta := SOME (predKey (m, nm, ar), entry)
                    end
                | _ => ())
           | _ => ())
      | _ => ()
    end

  fun rt_register_pred_fn (f : PlTerm.term -> unit) : unit =
    case !pendingPredMeta of
      SOME (k, entry) =>
        (#fnRef entry := f;
         predRegistry := StringMap.insert (!predRegistry, k, entry);
         pendingPredMeta := NONE)
    | NONE => ()

  fun rt_register_alias (spec : PlTerm.term) : unit =
    let val st = #term (!globalEnv) in
      case PlTerm.deref spec of
        PlTerm.List (amT, r1) =>
          (case PlTerm.deref r1 of
             PlTerm.List (anT, r2) =>
               (case PlTerm.deref r2 of
                  PlTerm.List (arT, r3) =>
                    (case PlTerm.deref r3 of
                       PlTerm.List (tmT, r4) =>
                         (case PlTerm.deref r4 of
                            PlTerm.List (tnT, expT) =>
                              let
                                val am = getOpt (termToAtomOrStr (st, amT), "user")
                                val an = getOpt (termToAtomOrStr (st, anT), "")
                                val ar = case PlTerm.toIntInf (PlTerm.deref arT) of SOME z => IntInf.toInt z | NONE => 0
                                val tm = getOpt (termToAtomOrStr (st, tmT), "user")
                                val tn = getOpt (termToAtomOrStr (st, tnT), "")
                                val exp = case PlTerm.toIntInf (PlTerm.deref expT) of SOME z => IntInf.toInt z <> 0 | NONE => false
                                val k = predKey (am, an, ar)
                                val ae : alias_entry = {tgtMod = tm, tgtName = tn, exported = exp}
                              in
                                aliasRegistry := StringMap.insert (!aliasRegistry, k, ae)
                              end
                          | _ => ())
                     | _ => ())
                | _ => ())
           | _ => ())
      | _ => ()
    end

  fun goalToPi (st : PlTerm.state, goal : PlTerm.term) : (string * int) option =
    case PlTerm.deref goal of
      PlTerm.Atom aid => SOME (PlTerm.atomName (PlTerm.atoms st, aid), 0)
    | PlTerm.List _ => SOME (".", 2)
    | PlTerm.Str (fid, _) =>
        let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (PlTerm.atomName (PlTerm.atoms st, aid), ar)
        end
    | PlTerm.Str1 (fid, _) =>
        let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (PlTerm.atomName (PlTerm.atoms st, aid), ar)
        end
    | PlTerm.Str2 (fid, _, _) =>
        let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (PlTerm.atomName (PlTerm.atoms st, aid), ar)
        end
    | PlTerm.Str3 (fid, _, _, _) =>
        let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (PlTerm.atomName (PlTerm.atoms st, aid), ar)
        end
    | _ => NONE

  fun swiExtExportAllowed (env : PlBuiltins.runtime_env, nm : string, ar : int) : bool =
    case (nm, ar) of
      ("select_dict", 2) => PlBuiltins.hasExtension (env, "swi-dicts")
    | ("dict_keys", 2) => PlBuiltins.hasExtension (env, "swi-dicts")
    | (">:<", 2) => PlBuiltins.hasExtension (env, "swi-dicts")
    | (":<", 2) => PlBuiltins.hasExtension (env, "swi-dicts")
    | ("$dict_eval", 3) => PlBuiltins.hasExtension (env, "swi-dicts")
    | ("rational", 3) => PlBuiltins.hasExtension (env, "rationals")
    | ("divmod", 4) => PlBuiltins.hasExtension (env, "rationals")
    | _ =>
        PlBuiltins.hasExtension (env, "swi-strings")
        orelse PlBuiltins.hasExtension (env, "swi-dicts")
        orelse PlBuiltins.hasExtension (env, "rationals")

  fun envNeedsAttvar (env : PlBuiltins.runtime_env) : bool =
    List.exists (fn e => PlBuiltins.hasExtension (env, e))
      ["attvar", "clpb", "clpq", "clpr", "clpfd", "chr", "tabling"]

  fun extModPermits (env : PlBuiltins.runtime_env, modName : string, nm : string, ar : int) : bool =
    if !(#strictIso env) then false
    else if modName = "swi" then swiExtExportAllowed (env, nm, ar)
    else if modName = "attvar" orelse modName = "coroutining" then envNeedsAttvar env
    else if modName = "tabling" then PlBuiltins.hasExtension (env, "tabling")
    else if modName = "chr" then PlBuiltins.hasExtension (env, "chr")
    else modName = "dcg"

  fun lookupPredAccessible (env : PlBuiltins.runtime_env, modName : string, nm : string, ar : int, expOnly : bool)
      : {denied : bool, fnOpt : (PlTerm.term -> unit) option} =
    let
      val k = predKey (modName, nm, ar)
      val reg = !predRegistry
      val isSpecialHook =
        (envNeedsAttvar env
         andalso ((nm = "attr_unify_hook" andalso ar = 2)
                  orelse (nm = "attribute_goals" andalso ar = 3)
                  orelse (nm = "project_attributes" andalso ar = 2)))
        orelse (PlBuiltins.hasExtension (env, "tabling") andalso String.isPrefix "$tabled_worker$" nm)
        orelse (PlBuiltins.hasExtension (env, "chr") andalso String.isPrefix "$chr_" nm)
    in
      case StringMap.find (reg, k) of
        SOME pe =>
          if expOnly andalso (not (#exported pe)) andalso (not isSpecialHook) then
            {denied = not (#priv pe), fnOpt = NONE}
          else
            {denied = false, fnOpt = SOME (!(#fnRef pe))}
      | NONE =>
          (case StringMap.find (!aliasRegistry, k) of
             SOME ae =>
               if expOnly andalso (not (#exported ae)) andalso (not isSpecialHook) then
                 {denied = true, fnOpt = NONE}
               else
                 (case StringMap.find (reg, predKey (#tgtMod ae, #tgtName ae, ar)) of
                    SOME pe => {denied = false, fnOpt = SOME (!(#fnRef pe))}
                  | NONE => {denied = false, fnOpt = NONE})
           | NONE => {denied = false, fnOpt = NONE})
    end

  fun rt_find_pred (req : PlTerm.term) : int =
    let
      val env = !globalEnv
      val st = #term env
      val autoExtMods = ["swi", "attvar", "coroutining", "tabling", "chr", "dcg"]
      val isModuleHook =
        case goalToPi (st, case PlTerm.deref req of PlTerm.List (_, r) => (case PlTerm.deref r of PlTerm.List (g, _) => g | _ => req) | _ => req) of
          SOME (nm, ar) =>
            (nm = "attribute_goals" andalso ar = 3)
            orelse (nm = "project_attributes" andalso ar = 2)
            orelse (nm = "attr_unify_hook" andalso ar = 2)
        | NONE => false
    in
      case PlTerm.deref req of
        PlTerm.List (modT, rest) =>
          (case PlTerm.deref rest of
             PlTerm.List (goal, expT) =>
               (case (termToAtomOrStr (st, modT), goalToPi (st, goal)) of
                  (SOME modName, SOME (nm, ar)) =>
                    let
                      val expReq = case PlTerm.toIntInf (PlTerm.deref expT) of SOME z => IntInf.toInt z <> 0 | NONE => false
                      val expOnly = expReq andalso (not (!quintusModeRef)) andalso modName <> "user"
                      val {denied, fnOpt} = lookupPredAccessible (env, modName, nm, ar, expOnly)
                    in
                      if denied then 2
                      else
                        case fnOpt of
                          SOME f => (foundPredRef := f; 1)
                        | NONE =>
                            let
                              fun tryFallback [] = 0
                                | tryFallback (m :: ms) =
                                    if isModuleHook orelse not (extModPermits (env, m, nm, ar)) then tryFallback ms
                                    else
                                      case StringMap.find (!predRegistry, predKey (m, nm, ar)) of
                                        SOME pe =>
                                          if #exported pe then (foundPredRef := !(#fnRef pe); 1)
                                          else tryFallback ms
                                      | NONE => tryFallback ms
                              val bootOpt =
                                if modName = "user" then NONE
                                else if modName = "chr" andalso nm = "$chr_activate" andalso ar = 3 then
                                  (case StringMap.find (!predRegistry, predKey ("user", "$chr_activate", 3)) of
                                     SOME pe => SOME (!(#fnRef pe))
                                   | NONE => NONE)
                                else
                                  case StringMap.find (!predRegistry, predKey ("user", nm, ar)) of
                                    SOME pe =>
                                      if #bootIso pe orelse (!quintusModeRef) then SOME (!(#fnRef pe))
                                      else NONE
                                  | NONE => NONE
                            in
                              case bootOpt of
                                SOME f => (foundPredRef := f; 1)
                              | NONE => if expOnly then 0 else tryFallback autoExtMods
                            end
                    end
                | _ => 0)
           | _ => 0)
      | _ => 0
    end

  fun rt_found_pred () : PlTerm.term -> unit = !foundPredRef
  fun rt_meta_set_sk (sk : (unit -> unit) -> unit) : unit = metaSkRef := sk
  fun rt_meta_get_sk () : (unit -> unit) -> unit = !metaSkRef
  fun rt_meta_set_fk (fk : unit -> unit) : unit = metaFkRef := fk
  fun rt_meta_get_fk () : unit -> unit = !metaFkRef

  fun metaBuiltinMapping (env : PlBuiltins.runtime_env, nm : string, ar : int)
      : {wName : string, resLast : bool} option =
    case (nm, ar) of
      ("halt", 0) => SOME {wName = "halt", resLast = false}
    | ("nl", 0) => SOME {wName = "nl", resLast = false}
    | ("flush_output", 0) => SOME {wName = "flush_output", resLast = false}
    | ("at_end_of_stream", 0) => SOME {wName = "at_end_of_stream", resLast = false}
    | ("unify_with_occurs_check", 2) => SOME {wName = "unify_with_occurs_check", resLast = false}
    | ("var", 1) => SOME {wName = "var", resLast = false}
    | ("nonvar", 1) => SOME {wName = "nonvar", resLast = false}
    | ("atom", 1) => SOME {wName = "atom", resLast = false}
    | ("integer", 1) => SOME {wName = "integer", resLast = false}
    | ("float", 1) => SOME {wName = "float", resLast = false}
    | ("number", 1) => SOME {wName = "number", resLast = false}
    | ("atomic", 1) => SOME {wName = "atomic", resLast = false}
    | ("compound", 1) => SOME {wName = "compound", resLast = false}
    | ("callable", 1) => SOME {wName = "callable", resLast = false}
    | ("ground", 1) => SOME {wName = "ground", resLast = false}
    | ("acyclic_term", 1) => SOME {wName = "acyclic_term", resLast = false}
    | ("==", 2) => SOME {wName = "term_eq", resLast = false}
    | ("\\==", 2) => SOME {wName = "term_neq", resLast = false}
    | ("@<", 2) => SOME {wName = "term_lt", resLast = false}
    | ("@=<", 2) => SOME {wName = "term_le", resLast = false}
    | ("@>", 2) => SOME {wName = "term_gt", resLast = false}
    | ("@>=", 2) => SOME {wName = "term_ge", resLast = false}
    | ("compare", 3) => SOME {wName = "compare", resLast = false}
    | ("sort", 2) => SOME {wName = "sort", resLast = false}
    | ("keysort", 2) => SOME {wName = "keysort", resLast = false}
    | ("functor", 3) => SOME {wName = "functor", resLast = false}
    | ("arg", 3) => SOME {wName = "arg", resLast = false}
    | ("=..", 2) => SOME {wName = "univ", resLast = false}
    | ("subsumes_term", 2) => SOME {wName = "subsumes_term", resLast = false}
    | ("term_variables", 2) => SOME {wName = "term_variables", resLast = false}
    | ("is", 2) => SOME {wName = "is", resLast = false}
    | ("=:=", 2) => SOME {wName = "arith_eq", resLast = false}
    | ("=\\=", 2) => SOME {wName = "arith_neq", resLast = false}
    | ("<", 2) => SOME {wName = "arith_lt", resLast = false}
    | ("=<", 2) => SOME {wName = "arith_le", resLast = false}
    | (">", 2) => SOME {wName = "arith_gt", resLast = false}
    | (">=", 2) => SOME {wName = "arith_ge", resLast = false}
    | ("atom_length", 2) => SOME {wName = "atom_length", resLast = false}
    | ("atom_concat", 3) => SOME {wName = "atom_concat", resLast = false}
    | ("sub_atom", 5) => SOME {wName = "sub_atom", resLast = false}
    | ("atom_chars", 2) => SOME {wName = "atom_chars", resLast = false}
    | ("atom_codes", 2) => SOME {wName = "atom_codes", resLast = false}
    | ("char_code", 2) => SOME {wName = "char_code", resLast = false}
    | ("number_chars", 2) => SOME {wName = "number_chars", resLast = false}
    | ("number_codes", 2) => SOME {wName = "number_codes", resLast = false}
    | ("set_prolog_flag", 2) => SOME {wName = "set_prolog_flag", resLast = false}
    | ("current_prolog_flag", 2) => SOME {wName = "current_prolog_flag", resLast = false}
    | ("op", 3) => SOME {wName = "op", resLast = false}
    | ("current_op", 3) => SOME {wName = "current_op", resLast = false}
    | ("char_conversion", 2) => SOME {wName = "char_conversion", resLast = false}
    | ("current_char_conversion", 2) => SOME {wName = "current_char_conversion", resLast = false}
    | ("halt", 1) => SOME {wName = "halt", resLast = false}
    | ("current_input", 1) => SOME {wName = "current_input", resLast = false}
    | ("current_output", 1) => SOME {wName = "current_output", resLast = false}
    | ("set_input", 1) => SOME {wName = "set_input", resLast = false}
    | ("set_output", 1) => SOME {wName = "set_output", resLast = false}
    | ("open", 3) => SOME {wName = "open", resLast = false}
    | ("open", 4) => SOME {wName = "open", resLast = false}
    | ("close", 1) => SOME {wName = "close", resLast = false}
    | ("close", 2) => SOME {wName = "close", resLast = false}
    | ("flush_output", 1) => SOME {wName = "flush_output", resLast = false}
    | ("at_end_of_stream", 1) => SOME {wName = "at_end_of_stream", resLast = false}
    | ("set_stream_position", 2) => SOME {wName = "set_stream_position", resLast = false}
    | ("stream_property", 2) => SOME {wName = "stream_property", resLast = false}
    | ("get_char", 1) => SOME {wName = "get_char", resLast = false}
    | ("get_char", 2) => SOME {wName = "get_char", resLast = false}
    | ("get_code", 1) => SOME {wName = "get_code", resLast = false}
    | ("get_code", 2) => SOME {wName = "get_code", resLast = false}
    | ("peek_char", 1) => SOME {wName = "peek_char", resLast = false}
    | ("peek_char", 2) => SOME {wName = "peek_char", resLast = false}
    | ("peek_code", 1) => SOME {wName = "peek_code", resLast = false}
    | ("peek_code", 2) => SOME {wName = "peek_code", resLast = false}
    | ("put_char", 1) => SOME {wName = "put_char", resLast = false}
    | ("put_char", 2) => SOME {wName = "put_char", resLast = false}
    | ("put_code", 1) => SOME {wName = "put_code", resLast = false}
    | ("put_code", 2) => SOME {wName = "put_code", resLast = false}
    | ("nl", 1) => SOME {wName = "nl", resLast = false}
    | ("get_byte", 1) => SOME {wName = "get_byte", resLast = false}
    | ("get_byte", 2) => SOME {wName = "get_byte", resLast = false}
    | ("peek_byte", 1) => SOME {wName = "peek_byte", resLast = false}
    | ("peek_byte", 2) => SOME {wName = "peek_byte", resLast = false}
    | ("put_byte", 1) => SOME {wName = "put_byte", resLast = false}
    | ("put_byte", 2) => SOME {wName = "put_byte", resLast = false}
    | ("read", 1) => SOME {wName = "read", resLast = false}
    | ("read", 2) => SOME {wName = "read", resLast = false}
    | ("read_term", 2) => SOME {wName = "read_term", resLast = false}
    | ("read_term", 3) => SOME {wName = "read_term", resLast = false}
    | ("write", 1) => SOME {wName = "write", resLast = false}
    | ("write", 2) => SOME {wName = "write", resLast = false}
    | ("writeq", 1) => SOME {wName = "writeq", resLast = false}
    | ("writeq", 2) => SOME {wName = "writeq", resLast = false}
    | ("write_canonical", 1) => SOME {wName = "write_canonical", resLast = false}
    | ("write_canonical", 2) => SOME {wName = "write_canonical", resLast = false}
    | ("write_term", 2) => SOME {wName = "write_term", resLast = false}
    | ("write_term", 3) => SOME {wName = "write_term", resLast = false}
    | ("asserta", 1) => SOME {wName = "asserta", resLast = false}
    | ("assertz", 1) => SOME {wName = "assertz", resLast = false}
    | ("retract", 1) => SOME {wName = "retract", resLast = false}
    | ("retractall", 1) => SOME {wName = "retractall", resLast = false}
    | ("abolish", 1) => SOME {wName = "abolish", resLast = false}
    | ("copy_term", 2) => SOME {wName = "copy_term", resLast = true}
    | ("attvar", 1) => if envNeedsAttvar env then SOME {wName = "attvar", resLast = false} else NONE
    | ("put_attr", 3) => if envNeedsAttvar env then SOME {wName = "put_attr", resLast = false} else NONE
    | ("del_attr", 2) => if envNeedsAttvar env then SOME {wName = "del_attr", resLast = false} else NONE
    | ("get_attrs", 2) => if envNeedsAttvar env then SOME {wName = "get_attrs", resLast = false} else NONE
    | ("put_attrs", 2) => if envNeedsAttvar env then SOME {wName = "put_attrs", resLast = false} else NONE
    | ("del_attrs", 1) => if envNeedsAttvar env then SOME {wName = "del_attrs", resLast = false} else NONE
    | ("copy_term_3", 3) => if envNeedsAttvar env then SOME {wName = "copy_term_3", resLast = false} else NONE
    | ("get_attr", 3) => if envNeedsAttvar env then SOME {wName = "get_attr", resLast = true} else NONE
    | ("rational", 1) => if PlBuiltins.hasExtension (env, "rationals") then SOME {wName = "rational", resLast = false} else NONE
    | ("string", 1) => if PlBuiltins.hasExtension (env, "swi-strings") then SOME {wName = "string", resLast = false} else NONE
    | ("string_length", 2) => if PlBuiltins.hasExtension (env, "swi-strings") then SOME {wName = "string_length", resLast = false} else NONE
    | ("string_codes", 2) => if PlBuiltins.hasExtension (env, "swi-strings") then SOME {wName = "string_codes", resLast = false} else NONE
    | ("string_chars", 2) => if PlBuiltins.hasExtension (env, "swi-strings") then SOME {wName = "string_chars", resLast = false} else NONE
    | ("split_string", 4) => if PlBuiltins.hasExtension (env, "swi-strings") then SOME {wName = "split_string", resLast = false} else NONE
    | ("atom_string", 2) => if PlBuiltins.hasExtension (env, "swi-strings") then SOME {wName = "atom_string", resLast = false} else NONE
    | ("number_string", 2) => if PlBuiltins.hasExtension (env, "swi-strings") then SOME {wName = "number_string", resLast = false} else NONE
    | ("term_string", 2) => if PlBuiltins.hasExtension (env, "swi-strings") then SOME {wName = "term_string", resLast = false} else NONE
    | ("term_string", 3) => if PlBuiltins.hasExtension (env, "swi-strings") then SOME {wName = "term_string", resLast = false} else NONE
    | ("string_lower", 2) => if PlBuiltins.hasExtension (env, "swi-strings") then SOME {wName = "string_lower", resLast = false} else NONE
    | ("string_upper", 2) => if PlBuiltins.hasExtension (env, "swi-strings") then SOME {wName = "string_upper", resLast = false} else NONE
    | ("is_dict", 1) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "is_dict", resLast = false} else NONE
    | ("is_dict", 2) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "is_dict", resLast = false} else NONE
    | ("dict_create", 3) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "dict_create", resLast = false} else NONE
    | ("dict_pairs", 3) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "dict_pairs", resLast = false} else NONE
    | ("get_dict", 5) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "get_dict", resLast = false} else NONE
    | ("put_dict", 3) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "put_dict", resLast = false} else NONE
    | ("put_dict", 4) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "put_dict", resLast = false} else NONE
    | ("del_dict", 4) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "del_dict", resLast = false} else NONE
    | ("select_dict", 3) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "select_dict", resLast = false} else NONE
    | (">:<", 2) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "dict_unify_partial", resLast = false} else NONE
    | (":<", 2) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "dict_subsumes", resLast = false} else NONE
    | ("b_set_dict", 3) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "b_set_dict", resLast = false} else NONE
    | ("nb_set_dict", 3) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "nb_set_dict", resLast = false} else NONE
    | ("nb_link_dict", 3) => if PlBuiltins.hasExtension (env, "swi-dicts") then SOME {wName = "nb_link_dict", resLast = false} else NONE
    | _ => NONE

  fun rt_builtin_meta (goal : PlTerm.term) : int =
    let
      val env = !globalEnv
      val st = #term env
      val (nm, ar, args) =
        case PlTerm.deref goal of
          PlTerm.Atom aid => (PlTerm.atomName (PlTerm.atoms st, aid), 0, [])
        | PlTerm.Str (fid, vec) =>
            let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid) in
              (PlTerm.atomName (PlTerm.atoms st, aid), ar, Vector.foldr (op ::) [] vec)
            end
        | PlTerm.Str1 (fid, a1) =>
            let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid) in
              (PlTerm.atomName (PlTerm.atoms st, aid), ar, [a1])
            end
        | PlTerm.Str2 (fid, a1, a2) =>
            let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid) in
              (PlTerm.atomName (PlTerm.atoms st, aid), ar, [a1, a2])
            end
        | PlTerm.Str3 (fid, a1, a2, a3) =>
            let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid) in
              (PlTerm.atomName (PlTerm.atoms st, aid), ar, [a1, a2, a3])
            end
        | _ => ("", ~1, [])
    in
      if ar < 0 then 0
      else
        case metaBuiltinMapping (env, nm, ar) of
          NONE => 0
        | SOME {wName, resLast} =>
            let
              val callArgs =
                if resLast then List.take (args, ar - 1) else args
              val res = PlBuiltins.dispatch (env, wName, callArgs)
            in
              case res of
                WamInterp.BuiltinFail => (lastResult := PlTerm.Atom PlTerm.atomNil; 3)
              | WamInterp.BuiltinThrow ball => (lastResult := ball; 2)
              | WamInterp.BuiltinOk NONE => 1
              | WamInterp.BuiltinOk (SOME t) =>
                  if not resLast then 1
                  else
                    let val target = List.last args in
                      case PlTerm.unify st (t, target) of
                        PlTerm.UnifyOk => 1
                      | PlTerm.UnifyFail => 3
                      | PlTerm.UnifyOccursError =>
                          let
                            val aidErr = PlTerm.internAtom (PlTerm.atoms st, "error")
                            val aidRep = PlTerm.internAtom (PlTerm.atoms st, "representation_error")
                            val aidTerm = PlTerm.internAtom (PlTerm.atoms st, "term")
                            val aidUni = PlTerm.internAtom (PlTerm.atoms st, "unify")
                            val fidErr2 = PlTerm.internFunctor (PlTerm.functors st, aidErr, 2)
                            val fidRep1 = PlTerm.internFunctor (PlTerm.functors st, aidRep, 1)
                          in
                            lastResult := PlTerm.Str2 (fidErr2,
                              PlTerm.Str1 (fidRep1, PlTerm.Atom aidTerm),
                              PlTerm.Atom aidUni);
                            2
                          end
                    end
            end
    end

  fun rt_is_dynamic_pred (req : PlTerm.term) : bool =
    let
      val env = !globalEnv
      val st = #term env
      val db = #db env
    in
      case PlTerm.deref req of
        PlTerm.List (modT, goal) =>
          (case (termToAtomOrStr (st, modT), goalToPi (st, goal)) of
             (SOME m, SOME (nm, ar)) =>
               PlDb.hasProp (db, {module = m, name = nm, arity = ar}, PlDb.PropDynamic)
           | _ => false)
      | _ => false
    end

  fun rt_find_call_dynamic () : bool =
    case StringMap.find (!predRegistry, predKey ("user", "$call_dynamic", 2)) of
      SOME pe => (foundPredRef := !(#fnRef pe); true)
    | NONE => false

  fun rt_set_wakeup_hook (f : PlTerm.term -> unit) : unit =
    wakeupHookRef := SOME f

  fun rt_has_wakeup_hook () : bool =
    Option.isSome (!wakeupHookRef)

  fun rt_wakeup_set_sk (sk : (unit -> unit) -> unit) : unit = wakeupSkRef := sk
  fun rt_wakeup_get_sk () : (unit -> unit) -> unit = !wakeupSkRef
  fun rt_wakeup_set_fk (fk : unit -> unit) : unit = wakeupFkRef := fk
  fun rt_wakeup_get_fk () : unit -> unit = !wakeupFkRef

  fun rt_wakeup_call (item : PlTerm.term) : unit =
    case !wakeupHookRef of
      SOME f => f item
    | NONE => (!wakeupSkRef) (!wakeupFkRef)
end

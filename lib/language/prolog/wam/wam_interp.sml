(* Reference CPS/backtracking interpreter for WAM-lite programs
   (wam_interp_sig.sml).

   Implements: WAM_INTERP *)
structure WamInterp : WAM_INTERP =
struct
  datatype builtin_result =
      BuiltinOk of PlTerm.term option
    | BuiltinFail
    | BuiltinThrow of PlTerm.term

  type builtin_fn = PlTerm.state * PlTerm.term list -> builtin_result

  type wakeup_hook =
    PlTerm.state * PlTerm.wakeup list * ((unit -> unit) -> unit) * (unit -> unit) -> unit

  type dynamic_hook =
    PlTerm.state * Wam.pi * PlTerm.term list * ((unit -> unit) -> unit) * (unit -> unit) -> unit

  type solver_trail = {
    mark : unit -> int,
    restore : int -> unit
  }

  type config = {
    steps : int option,
    occurs_check : PlTerm.occurs_check,
    builtins : (string * builtin_fn) list,
    wakeup : wakeup_hook option,
    dynamic : dynamic_hook option
  }

  val defaultConfig : config =
    {steps = NONE,
     occurs_check = PlTerm.OccursFalse,
     builtins = [],
     wakeup = NONE,
     dynamic = NONE}

  datatype outcome =
      Success of PlTerm.term list
    | Failure
    | Uncaught of PlTerm.term
    | StepLimit

  datatype all_outcome =
      Solutions of PlTerm.term list list
    | AllUncaught of PlTerm.term * PlTerm.term list list
    | AllStepLimit of PlTerm.term list list

  datatype sol_action =
      SolStop
    | SolRedo
    | SolTraceRedo

  datatype interactive_outcome =
      InterDone
    | InterFailure
    | InterUncaught of PlTerm.term
    | InterStepLimit
    | InterAborted
    | InterExit of int

  datatype interrupt_action =
      IntContinue
    | IntAbort
    | IntTrace
    | IntDebug
    | IntBreak
    | IntExit

  datatype debug_port =
      PortCall
    | PortExit
    | PortRedo
    | PortFail
    | PortUnify
    | PortException

  type debug_frame = {
    inv : int,
    depth : int,
    pi : Wam.pi,
    goal : PlTerm.term,
    clauseIdx : int option,
    trailMark : int,
    solverMark : int,
    hasAlt : bool
  }

  datatype debug_cmd =
      DbgCreep
    | DbgSkip
    | DbgLeap
    | DbgUp
    | DbgFail
    | DbgRetry of int option
    | DbgAbort
    | DbgNodebug
    | DbgExit

  exception Stuck of string

  (* ---- Compiled procedure table (O(1) mutable hash table) ---- *)

  datatype block_map =
      DenseBlocks of Wam.instr list option vector
    | SparseBlocks of (int * Wam.instr list) list

  type compiled_proc = {
    proc : Wam.proc,
    blocks : block_map
  }

  type proc_table = {
    buckets : (string * compiled_proc) list array ref,
    count : int ref
  }

  fun hashString (s : string) : word =
    let
      val n = String.size s
      fun loop (i, h) =
        if i >= n then h
        else
          let
            val c = Word.fromInt (Char.ord (String.sub (s, i)))
            val h1 = Word.xorb (h, c)
            val h2 = Word.* (h1, 0w16777619)
          in
            loop (i + 1, h2)
          end
    in
      loop (0, 0w2166136261)
    end

  fun bucketIndex (h : word, len : int) : int =
    Word.toInt (Word.mod (h, Word.fromInt len))

  fun newProcTable (cap : int) : proc_table =
    let val c = if cap < 16 then 16 else cap
    in {buckets = ref (Array.array (c, [])), count = ref 0} end

  fun procTableResize (tbl : proc_table) : unit =
    let
      val old = !(#buckets tbl)
      val oldLen = Array.length old
      val newLen = oldLen * 2
      val next = Array.array (newLen, [])
      fun insertBucket [] = ()
        | insertBucket ((k, v) :: rest) =
            let val idx = bucketIndex (hashString k, newLen)
            in
              Array.update (next, idx, (k, v) :: Array.sub (next, idx));
              insertBucket rest
            end
      fun loop i =
        if i >= oldLen then ()
        else (insertBucket (Array.sub (old, i)); loop (i + 1))
    in
      loop 0;
      #buckets tbl := next
    end

  fun procTablePut (tbl : proc_table, key : string, cp : compiled_proc) : unit =
    let
      val arr = !(#buckets tbl)
      val idx = bucketIndex (hashString key, Array.length arr)
      fun replace ([], acc) = (false, (key, cp) :: List.rev acc)
        | replace ((e as (k, _)) :: rest, acc) =
            if k = key then (true, List.rev acc @ ((key, cp) :: rest))
            else replace (rest, e :: acc)
      val (existed, bucket') = replace (Array.sub (arr, idx), [])
    in
      Array.update (arr, idx, bucket');
      if not existed then
        let val n = !(#count tbl) + 1 in
          #count tbl := n;
          if n > Array.length arr * 2 then procTableResize tbl else ()
        end
      else ()
    end

  fun procTableFind (tbl : proc_table, key : string) : compiled_proc option =
    let
      val arr = !(#buckets tbl)
      val idx = bucketIndex (hashString key, Array.length arr)
      fun find [] = NONE
        | find ((k, cp) :: rest) = if k = key then SOME cp else find rest
    in
      find (Array.sub (arr, idx))
    end

  fun procTableRemove (tbl : proc_table, key : string) : unit =
    let
      val arr = !(#buckets tbl)
      val idx = bucketIndex (hashString key, Array.length arr)
      fun del ([], acc) = (false, List.rev acc)
        | del ((e as (k, _)) :: rest, acc) =
            if k = key then (true, List.rev acc @ rest)
            else del (rest, e :: acc)
      val (removed, bucket') = del (Array.sub (arr, idx), [])
    in
      if removed then
        (Array.update (arr, idx, bucket');
         #count tbl := !(#count tbl) - 1)
      else ()
    end

  fun sortPis (pis : Wam.pi list) : Wam.pi list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            case Wam.piCompare (x, y) of
              GREATER => y :: merge (x :: xs, ys)
            | _ => x :: merge (xs, y :: ys)
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (x :: y :: rest) =
            let val (a, b) = split rest in (x :: a, y :: b) end
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let val (a, b) = split ls in merge (msort a, msort b) end
    in
      msort pis
    end

  fun procTableAllPis (tbl : proc_table) : Wam.pi list =
    let
      val arr = !(#buckets tbl)
      val len = Array.length arr
      fun collect (i, acc) =
        if i >= len then acc
        else
          let
            val acc' = List.foldl (fn ((_, cp), a) => #pi (#proc cp) :: a) acc (Array.sub (arr, i))
          in
            collect (i + 1, acc')
          end
    in
      sortPis (collect (0, []))
    end

  fun compileBlocks (bs : Wam.block list) : block_map =
    let
      val maxLbl = List.foldl (fn (b, m) => if #label b > m then #label b else m) ~1 bs
    in
      if maxLbl >= 0 andalso maxLbl < 4096 then
        let
          val arr = Array.array (maxLbl + 1, NONE)
          val () = List.app (fn b => Array.update (arr, #label b, SOME (#instrs b))) bs
        in
          DenseBlocks (Array.vector arr)
        end
      else
        SparseBlocks (List.map (fn b => (#label b, #instrs b)) bs)
    end

  fun lookupBlock (cp : compiled_proc, lbl : int) : Wam.instr list =
    case #blocks cp of
      DenseBlocks v =>
        if lbl >= 0 andalso lbl < Vector.length v then
          (case Vector.sub (v, lbl) of
             SOME is => is
           | NONE => raise Stuck ("missing block " ^ Int.toString lbl
                                  ^ " in " ^ Wam.piToString (#pi (#proc cp))))
        else
          raise Stuck ("block label out of range " ^ Int.toString lbl
                       ^ " in " ^ Wam.piToString (#pi (#proc cp)))
    | SparseBlocks ls =>
        (case List.find (fn (l, _) => l = lbl) ls of
           SOME (_, is) => is
         | NONE => raise Stuck ("missing block " ^ Int.toString lbl
                                ^ " in " ^ Wam.piToString (#pi (#proc cp))))

  (* ---- Control stacks and handle tables ---- *)

  type fk_t = unit -> unit
  type cp_info = int * Wam.pi
  type cut_point = {
    fk : fk_t,
    mark : int,
    cut_gen : int,
    cp_id : int,
    cp_stack : cp_info list
  }
  type sk_t = cut_point -> unit
  type delim_entry = int * sk_t

  type unify_tracker = {
    inv : int,
    clause : int ref,
    fired : bool ref,
    emit : int option -> bool
  }

  datatype catcher_entry = Catcher of {
    id : int,
    trail_mark : int,
    solver_mark : int,
    direct_depth : int,
    saved_catchers : catcher_entry list,
    saved_prompts : prompt_entry list,
    saved_delims : delim_entry list,
    saved_debug_stack : debug_frame list,
    saved_debug_unify : unify_tracker option,
    handler_cp : cut_point,
    reanchored : bool,
    invoke : PlTerm.term * cut_point * bool -> unit
  }
  and prompt_entry = Prompt of {
    pid : int,
    trail_base : int,
    base_catchers : catcher_entry list,
    on_normal : cut_point -> unit,
    on_shift : PlTerm.term * PlTerm.term * cut_point -> unit
  }

  type captured_cont = {
    pid : int,
    run : cut_point -> unit,
    forward_trail : PlTerm.forward_trail,
    saved_delims : delim_entry list,
    saved_catchers : catcher_entry list
  }

  type vm = {
    program : Wam.program,
    state : PlTerm.state,
    config : config,
    solver_trail : solver_trail option ref,
    procs : proc_table,
    has_attr_wakeup : bool ref,
    steps : int ref,
    inferences : int ref,
    catcher_stack : catcher_entry list ref,
    prompt_stack : prompt_entry list ref,
    delim_stack : delim_entry list ref,
    cp_stack : cp_info list ref,
    next_id : int ref,
    direct_depth : int ref,
    cuts : cut_point option array ref,
    cut_count : int ref,
    conts : captured_cont option array ref,
    cont_count : int ref,
    interrupt_pending : bool ref,
    interrupt_hook : (unit -> interrupt_action) option ref,
    debug_active : bool ref,
    debug_hook : (debug_port * debug_frame * debug_frame list -> debug_cmd) option ref,
    debug_stack : debug_frame list ref,
    debug_inv : int ref,
    debug_skip_inv : int option ref,
    debug_unify : unify_tracker option ref,
    last_exception : PlTerm.term option ref,
    id_true : int,
    id_false : int,
    id_fail : int,
    id_error : int,
    id_rep_error : int,
    id_eval_error : int,
    id_type_error : int,
    id_exist_error : int,
    id_zero_div : int,
    id_term : int,
    id_reset : int,
    id_shift : int,
    id_cons : int,
    fid_error2 : int,
    fid_rep1 : int,
    fid_eval1 : int,
    fid_type2 : int,
    fid_exist2 : int
  }

  (* ---- Internal control exceptions ---- *)

  exception AbortStepLimit
  exception AbortUncaught of PlTerm.term
  exception AbortFirstFound of PlTerm.term list
  exception AbortDone
  exception StopQuery
  exception AbortQuery
  exception ExitRepl of int
  exception RetryFrame of int
  exception DirectSucceeded
  exception DirectEscape of catcher_entry * PlTerm.term

  fun allocId (vm : vm) : int =
    let val id = !(#next_id vm)
    in #next_id vm := id + 1; id end

  fun allocDebugInv (vm : vm) : int =
    let val id = !(#debug_inv vm) + 1
    in #debug_inv vm := id; id end

  fun syncPromptDepth (vm : vm) : unit =
    PlTerm.setPromptDepth (#state vm, List.length (!(#prompt_stack vm)))

  fun allocCut (vm : vm, cp : cut_point) : int =
    let
      val id = !(#cut_count vm)
      val arr = !(#cuts vm)
      val arr' =
        if id < Array.length arr then arr
        else
          let
            val n = Array.length arr
            val next = Array.array (n * 2, NONE)
            fun copy i = if i >= n then () else (Array.update (next, i, Array.sub (arr, i)); copy (i + 1))
          in copy 0; #cuts vm := next; next end
    in
      Array.update (arr', id, SOME cp);
      #cut_count vm := id + 1;
      id
    end

  fun lookupCut (vm : vm, id : int) : cut_point =
    if id < 0 orelse id >= !(#cut_count vm) then
      raise Stuck ("invalid cut handle " ^ Int.toString id)
    else
      case Array.sub (!(#cuts vm), id) of
        SOME cp => cp
      | NONE => raise Stuck ("empty cut handle " ^ Int.toString id)

  fun allocCont (vm : vm, k : captured_cont) : int =
    let
      val id = !(#cont_count vm)
      val arr = !(#conts vm)
      val arr' =
        if id < Array.length arr then arr
        else
          let
            val n = Array.length arr
            val next = Array.array (n * 2, NONE)
            fun cp i = if i >= n then () else (Array.update (next, i, Array.sub (arr, i)); cp (i + 1))
          in cp 0; #conts vm := next; next end
    in
      Array.update (arr', id, SOME k);
      #cont_count vm := id + 1;
      id
    end

  fun lookupCont (vm : vm, id : int) : captured_cont option =
    if id < 0 orelse id >= !(#cont_count vm) then NONE
    else Array.sub (!(#conts vm), id)

  val piAttrWakeup : Wam.pi = {module = "attvar", name = "$run_attr_wakeup", arity = 3}

  fun markSolver (vm : vm) : int =
    case !(#solver_trail vm) of
      SOME t => (#mark t) ()
    | NONE => 0

  fun restoreSolver (vm : vm, m : int) : unit =
    case !(#solver_trail vm) of
      SOME t => (#restore t) m
    | NONE => ()

  fun create (prog : Wam.program, cfg : config) : vm =
    let
      val atoms = PlTerm.atomTableFromVector (#atoms prog)
      val functors = PlTerm.functorTableFromVector (#functors prog)
      val st = PlTerm.newStateWith {
        atoms = atoms,
        functors = functors,
        occurs_check = #occurs_check cfg
      }
      val idTrue = PlTerm.internAtom (atoms, "true")
      val idFalse = PlTerm.internAtom (atoms, "false")
      val idFail = PlTerm.internAtom (atoms, "fail")
      val idError = PlTerm.internAtom (atoms, "error")
      val idRepError = PlTerm.internAtom (atoms, "representation_error")
      val idEvalError = PlTerm.internAtom (atoms, "evaluation_error")
      val idTypeError = PlTerm.internAtom (atoms, "type_error")
      val idExistError = PlTerm.internAtom (atoms, "existence_error")
      val idZeroDiv = PlTerm.internAtom (atoms, "zero_divisor")
      val idTerm = PlTerm.internAtom (atoms, "term")
      val idReset = PlTerm.internAtom (atoms, "reset")
      val idShift = PlTerm.internAtom (atoms, "shift")
      val idCons = PlTerm.internAtom (atoms, ".")
      val fidError2 = PlTerm.internFunctor (functors, idError, 2)
      val fidRep1 = PlTerm.internFunctor (functors, idRepError, 1)
      val fidEval1 = PlTerm.internFunctor (functors, idEvalError, 1)
      val fidType2 = PlTerm.internFunctor (functors, idTypeError, 2)
      val fidExist2 = PlTerm.internFunctor (functors, idExistError, 2)
      val nProcs = List.length (#procs prog)
      val procTbl = newProcTable (if nProcs * 2 < 64 then 64 else nProcs * 2)
      val hasAttrWakeup = ref false
      val () =
        List.app (fn p =>
          let val cp : compiled_proc = {proc = p, blocks = compileBlocks (#blocks p)}
          in
            procTablePut (procTbl, Wam.piToString (#pi p), cp);
            if Wam.piEq (#pi p, piAttrWakeup) then hasAttrWakeup := true else ()
          end) (#procs prog)
    in
      {program = prog,
       state = st,
       config = cfg,
       solver_trail = ref NONE,
       procs = procTbl,
       has_attr_wakeup = hasAttrWakeup,
       steps = ref 0,
       inferences = ref 0,
       catcher_stack = ref [],
       prompt_stack = ref [],
       delim_stack = ref [],
       cp_stack = ref [],
       next_id = ref 1,
       direct_depth = ref 0,
       cuts = ref (Array.array (32, NONE)),
       cut_count = ref 0,
       conts = ref (Array.array (32, NONE)),
       cont_count = ref 0,
       interrupt_pending = ref false,
       interrupt_hook = ref NONE,
       debug_active = ref false,
       debug_hook = ref NONE,
       debug_stack = ref [],
       debug_inv = ref 0,
       debug_skip_inv = ref NONE,
       debug_unify = ref NONE,
       last_exception = ref NONE,
       id_true = idTrue,
       id_false = idFalse,
       id_fail = idFail,
       id_error = idError,
       id_rep_error = idRepError,
       id_eval_error = idEvalError,
       id_type_error = idTypeError,
       id_exist_error = idExistError,
       id_zero_div = idZeroDiv,
       id_term = idTerm,
       id_reset = idReset,
       id_shift = idShift,
       id_cons = idCons,
       fid_error2 = fidError2,
       fid_rep1 = fidRep1,
       fid_eval1 = fidEval1,
       fid_type2 = fidType2,
       fid_exist2 = fidExist2}
    end

  fun setSolverTrail (vm : vm, trailOpt : solver_trail option) : unit =
    #solver_trail vm := trailOpt

  fun createWithSolverTrail (prog : Wam.program, cfg : config, trail : solver_trail) : vm =
    let val vm = create (prog, cfg)
    in setSolverTrail (vm, SOME trail); vm end

  fun state (vm : vm) : PlTerm.state = #state vm
  fun stepsUsed (vm : vm) : int = !(#steps vm)
  fun inferences (vm : vm) : int = !(#inferences vm)
  fun resetInferences (vm : vm) : unit = #inferences vm := 0

  fun findCompiledProcOpt (vm : vm, pi : Wam.pi) : compiled_proc option =
    procTableFind (#procs vm, Wam.piToString pi)

  fun findCompiledProc (vm : vm, pi : Wam.pi) : compiled_proc =
    case findCompiledProcOpt (vm, pi) of
      SOME cp => cp
    | NONE => raise Stuck ("undefined procedure " ^ Wam.piToString pi)

  fun loadProcedures (vm : vm, unitProg : Wam.program) : unit =
    let
      val st = #state vm
      val atomTbl = PlTerm.atoms st
      val funcTbl = PlTerm.functors st
      val atomRemap =
        Vector.map (fn nm => PlTerm.internAtom (atomTbl, nm)) (#atoms unitProg)
      fun mapAtom aid =
        if aid >= 0 andalso aid < Vector.length atomRemap then Vector.sub (atomRemap, aid)
        else raise Stuck ("loadProcedures: atom id out of range: " ^ Int.toString aid)
      val functorRemap =
        Vector.map (fn (aid, ar) => PlTerm.internFunctor (funcTbl, mapAtom aid, ar)) (#functors unitProg)
      fun mapFunctor fid =
        if fid >= 0 andalso fid < Vector.length functorRemap then Vector.sub (functorRemap, fid)
        else raise Stuck ("loadProcedures: functor id out of range: " ^ Int.toString fid)
      fun remapInstr ins =
        case ins of
          Wam.GetAtom (aid, r) => Wam.GetAtom (mapAtom aid, r)
        | Wam.GetStr (fid, ar, src, args) => Wam.GetStr (mapFunctor fid, ar, src, args)
        | Wam.PutAtom (dst, aid) => Wam.PutAtom (dst, mapAtom aid)
        | Wam.PutStr (dst, fid, args) => Wam.PutStr (dst, mapFunctor fid, args)
        | Wam.PutDict (dst, tagR, kvs) =>
            Wam.PutDict (dst, tagR, List.map (fn (k, r) => (mapAtom k, r)) kvs)
        | Wam.SwitchOnConst {arg, atoms, ints, default} =>
            Wam.SwitchOnConst {
              arg = arg,
              atoms = List.map (fn (a, l) => (mapAtom a, l)) atoms,
              ints = ints,
              default = default
            }
        | Wam.SwitchOnStruct {arg, table, default} =>
            Wam.SwitchOnStruct {
              arg = arg,
              table = List.map (fn (f, l) => (mapFunctor f, l)) table,
              default = default
            }
        | other => other
      fun remapBlock (b : Wam.block) : Wam.block =
        {label = #label b, instrs = List.map remapInstr (#instrs b)}
      fun remapProc (p : Wam.proc) : Wam.proc =
        {pi = #pi p,
         det = #det p,
         shift_free = #shift_free p,
         dynamic = #dynamic p,
         arity = #arity p,
         nregs = #nregs p,
         entry = #entry p,
         blocks = List.map remapBlock (#blocks p)}
    in
      List.app (fn p =>
        let
          val p' = remapProc p
          val cp : compiled_proc = {proc = p', blocks = compileBlocks (#blocks p')}
        in
          procTablePut (#procs vm, Wam.piToString (#pi p'), cp);
          if Wam.piEq (#pi p', piAttrWakeup) then #has_attr_wakeup vm := true else ()
        end) (#procs unitProg)
    end

  fun abolishProcedure (vm : vm, pi : Wam.pi) : unit =
    (procTableRemove (#procs vm, Wam.piToString pi);
     if Wam.piEq (pi, piAttrWakeup) then #has_attr_wakeup vm := false else ())

  fun hasProcedure (vm : vm, pi : Wam.pi) : bool =
    Option.isSome (findCompiledProcOpt (vm, pi))

  fun allProcedures (vm : vm) : Wam.pi list =
    procTableAllPis (#procs vm)

  fun lookupProcedure (vm : vm, pi : Wam.pi) : Wam.proc option =
    Option.map #proc (findCompiledProcOpt (vm, pi))

  fun requestInterrupt (vm : vm) : unit = #interrupt_pending vm := true
  fun clearInterrupt (vm : vm) : unit = #interrupt_pending vm := false
  fun setInterruptHook (vm : vm, hookOpt : (unit -> interrupt_action) option) : unit =
    #interrupt_hook vm := hookOpt
  fun requestAbort (_ : vm) : 'a = raise AbortQuery
  fun requestExit (_ : vm, code : int) : 'a = raise ExitRepl code
  fun activeChoicepoints (vm : vm) : (int * Wam.pi) list = !(#cp_stack vm)

  fun setDebugHook (vm : vm, hookOpt : (debug_port * debug_frame * debug_frame list -> debug_cmd) option) : unit =
    #debug_hook vm := hookOpt
  fun setDebugActive (vm : vm, active : bool) : unit =
    (#debug_active vm := active;
     if not active then (#debug_skip_inv vm := NONE; #debug_unify vm := NONE) else ())
  fun isDebugActive (vm : vm) : bool = !(#debug_active vm)
  fun debugStack (vm : vm) : debug_frame list = !(#debug_stack vm)
  fun lastException (vm : vm) : PlTerm.term option = !(#last_exception vm)

  fun cloneRegs (regs : PlTerm.term array) : PlTerm.term array =
    Array.tabulate (Array.length regs, fn i => Array.sub (regs, i))

  fun snapshotRegs (regs : PlTerm.term array) : PlTerm.term vector =
    Array.vector regs

  fun thawRegs (v : PlTerm.term vector) : PlTerm.term array =
    Array.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  (* ---- ISO error term builders ---- *)

  fun makeOccursError (vm : vm) : PlTerm.term =
    let
      val inner = PlTerm.Str1 (#fid_rep1 vm, PlTerm.Atom (#id_term vm))
      val ctx = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms (#state vm), "unify"))
    in
      PlTerm.Str2 (#fid_error2 vm, inner, ctx)
    end

  fun makeZeroDivError (vm : vm, opName : string) : PlTerm.term =
    let
      val inner = PlTerm.Str1 (#fid_eval1 vm, PlTerm.Atom (#id_zero_div vm))
      val ctx = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms (#state vm), opName))
    in
      PlTerm.Str2 (#fid_error2 vm, inner, ctx)
    end

  fun makeTypeError (vm : vm, expected : string, culprit : PlTerm.term, opName : string) : PlTerm.term =
    let
      val expAtom = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms (#state vm), expected))
      val inner = PlTerm.Str2 (#fid_type2 vm, expAtom, culprit)
      val ctx = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms (#state vm), opName))
    in
      PlTerm.Str2 (#fid_error2 vm, inner, ctx)
    end

  fun makeShiftError (vm : vm, ball : PlTerm.term) : PlTerm.term =
    let
      val inner = PlTerm.Str2 (#fid_exist2 vm, PlTerm.Atom (#id_reset vm), ball)
      val ctx = PlTerm.Atom (#id_shift vm)
    in
      PlTerm.Str2 (#fid_error2 vm, inner, ctx)
    end

  (* ---- Stack helpers for Catch / Reset / Shift ---- *)

  fun popDelim (pid : int, ds : delim_entry list) : (sk_t * delim_entry list * delim_entry list) option =
    let
      fun go ([], _) = NONE
        | go ((p, sk) :: rest, above) =
            if p = pid then SOME (sk, List.rev above, rest)
            else go (rest, (p, sk) :: above)
    in
      go (ds, [])
    end

  fun splitCatchers (base : catcher_entry list, cur : catcher_entry list) : catcher_entry list =
    let
      val baseTopId =
        case base of
          [] => ~1
        | Catcher c :: _ => #id c
      fun go ([], acc) = List.rev acc
        | go ((ce as Catcher c) :: rest, acc) =
            if #id c = baseTopId then List.rev acc
            else go (rest, ce :: acc)
    in
      go (cur, [])
    end

  (* ---- Built-in operations ---- *)

  fun floatEq (a : real, b : real) : bool =
    if Real.isNan a then Real.isNan b
    else if Real.isNan b then false
    else if Real.== (a, b) then
      if Real.== (a, 0.0) then Real.signBit a = Real.signBit b
      else true
    else false

  fun sortDictEntries (kvs : (int * PlTerm.term) list) : (int * PlTerm.term) vector =
    let
      fun insert (kv as (k, _), []) = [kv]
        | insert (kv as (k, _), (x as (kx, _)) :: rest) =
            if k < kx then kv :: x :: rest
            else if k = kx then kv :: rest
            else x :: insert (kv, rest)
      val sorted = List.foldl (fn (kv, acc) => insert (kv, acc)) [] kvs
    in
      Vector.fromList sorted
    end

  fun defaultBuiltin (vm : vm, name : string, args : PlTerm.term list) : builtin_result option =
    let
      val st = #state vm
      val tTrue = PlTerm.Atom (#id_true vm)
      fun okNone () = SOME (BuiltinOk NONE)
      fun okTerm t = SOME (BuiltinOk (SOME t))
      fun expectInt (t, opName) =
        case PlTerm.deref t of
          PlTerm.Int z => SOME z
        | other => NONE before ignore (opName, other)
      fun binInt (a, b, f) =
        case (PlTerm.deref a, PlTerm.deref b) of
          (PlTerm.Int x, PlTerm.Int y) => okTerm (PlTerm.Int (f (x, y)))
        | (PlTerm.Int _, other) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name)))
        | (other, _) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name)))
      fun cmpInt (a, b, pred) =
        case (PlTerm.deref a, PlTerm.deref b) of
          (PlTerm.Int x, PlTerm.Int y) =>
            if pred (x, y) then okTerm tTrue else SOME BuiltinFail
        | (PlTerm.Int _, other) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name)))
        | (other, _) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name)))
      val _ = expectInt
    in
      case (name, args) of
        ("unify", [a, b]) =>
          (case PlTerm.unify st (a, b) of
             PlTerm.UnifyOk => okNone ()
           | PlTerm.UnifyFail => SOME BuiltinFail
           | PlTerm.UnifyOccursError => SOME (BuiltinThrow (makeOccursError vm)))
      | ("unify_with_occurs_check", [a, b]) =>
          (case PlTerm.unifyWithOccursCheck st (a, b) of
             PlTerm.UnifyOk => okNone ()
           | PlTerm.UnifyFail => SOME BuiltinFail
           | PlTerm.UnifyOccursError => SOME (BuiltinThrow (makeOccursError vm)))
      | ("not_unify", [a, b]) =>
          let
            val m = PlTerm.trailMark st
            val sm = markSolver vm
            val _ = PlTerm.bumpCpGen st
            val res = PlTerm.unify st (a, b)
            val () = PlTerm.trailUndo st m
            val () = restoreSolver (vm, sm)
            val () = PlTerm.clearWakeups st
          in
            case res of
              PlTerm.UnifyFail => okNone ()
            | PlTerm.UnifyOk => SOME BuiltinFail
            | PlTerm.UnifyOccursError => SOME (BuiltinThrow (makeOccursError vm))
          end
      | ("term_eq", [a, b]) => if PlTerm.termEq (a, b) then okTerm tTrue else SOME BuiltinFail
      | ("term_neq", [a, b]) => if PlTerm.termEq (a, b) then SOME BuiltinFail else okTerm tTrue
      | ("term_lt", [a, b]) =>
          if PlTerm.termCompare st (a, b) = LESS then okTerm tTrue else SOME BuiltinFail
      | ("term_le", [a, b]) =>
          if PlTerm.termCompare st (a, b) <> GREATER then okTerm tTrue else SOME BuiltinFail
      | ("term_gt", [a, b]) =>
          if PlTerm.termCompare st (a, b) = GREATER then okTerm tTrue else SOME BuiltinFail
      | ("term_ge", [a, b]) =>
          if PlTerm.termCompare st (a, b) <> LESS then okTerm tTrue else SOME BuiltinFail
      | ("var", [a]) =>
          (case PlTerm.deref a of PlTerm.Var _ => okTerm tTrue | _ => SOME BuiltinFail)
      | ("nonvar", [a]) =>
          (case PlTerm.deref a of PlTerm.Var _ => SOME BuiltinFail | _ => okTerm tTrue)
      | ("atom", [a]) =>
          (case PlTerm.deref a of PlTerm.Atom _ => okTerm tTrue | _ => SOME BuiltinFail)
      | ("integer", [a]) =>
          (case PlTerm.deref a of PlTerm.Int _ => okTerm tTrue | _ => SOME BuiltinFail)
      | ("float", [a]) =>
          (case PlTerm.deref a of PlTerm.Float _ => okTerm tTrue | _ => SOME BuiltinFail)
      | ("number", [a]) =>
          (case PlTerm.deref a of
             PlTerm.Int _ => okTerm tTrue
           | PlTerm.Float _ => okTerm tTrue
           | PlTerm.Rat _ => okTerm tTrue
           | _ => SOME BuiltinFail)
      | ("atomic", [a]) =>
          (case PlTerm.deref a of
             PlTerm.Atom _ => okTerm tTrue
           | PlTerm.Int _ => okTerm tTrue
           | PlTerm.Float _ => okTerm tTrue
           | PlTerm.Rat _ => okTerm tTrue
           | PlTerm.String _ => okTerm tTrue
           | PlTerm.Blob _ => okTerm tTrue
           | _ => SOME BuiltinFail)
      | ("compound", [a]) =>
          (case PlTerm.deref a of
             PlTerm.List _ => okTerm tTrue
           | PlTerm.Str _ => okTerm tTrue
           | PlTerm.Str1 _ => okTerm tTrue
           | PlTerm.Str2 _ => okTerm tTrue
           | PlTerm.Str3 _ => okTerm tTrue
           | _ => SOME BuiltinFail)
      | ("ground", [a]) => if PlTerm.ground a then okTerm tTrue else SOME BuiltinFail
      | ("acyclic_term", [a]) => if PlTerm.acyclicTerm a then okTerm tTrue else SOME BuiltinFail
      | ("int_add", [a, b]) => binInt (a, b, IntInf.+)
      | ("int_sub", [a, b]) => binInt (a, b, IntInf.-)
      | ("int_mul", [a, b]) => binInt (a, b, IntInf.*)
      | ("int_div", [a, b]) =>
          (case (PlTerm.deref a, PlTerm.deref b) of
             (PlTerm.Int x, PlTerm.Int y) =>
               if y = IntInf.fromInt 0 then SOME (BuiltinThrow (makeZeroDivError (vm, name)))
               else okTerm (PlTerm.Int (IntInf.div (x, y)))
           | (PlTerm.Int _, other) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name)))
           | (other, _) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name))))
      | ("int_mod", [a, b]) =>
          (case (PlTerm.deref a, PlTerm.deref b) of
             (PlTerm.Int x, PlTerm.Int y) =>
               if y = IntInf.fromInt 0 then SOME (BuiltinThrow (makeZeroDivError (vm, name)))
               else okTerm (PlTerm.Int (IntInf.mod (x, y)))
           | (PlTerm.Int _, other) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name)))
           | (other, _) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name))))
      | ("int_quot", [a, b]) =>
          (case (PlTerm.deref a, PlTerm.deref b) of
             (PlTerm.Int x, PlTerm.Int y) =>
               if y = IntInf.fromInt 0 then SOME (BuiltinThrow (makeZeroDivError (vm, name)))
               else okTerm (PlTerm.Int (IntInf.quot (x, y)))
           | (PlTerm.Int _, other) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name)))
           | (other, _) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name))))
      | ("int_rem", [a, b]) =>
          (case (PlTerm.deref a, PlTerm.deref b) of
             (PlTerm.Int x, PlTerm.Int y) =>
               if y = IntInf.fromInt 0 then SOME (BuiltinThrow (makeZeroDivError (vm, name)))
               else okTerm (PlTerm.Int (IntInf.rem (x, y)))
           | (PlTerm.Int _, other) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name)))
           | (other, _) => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name))))
      | ("int_neg", [a]) =>
          (case PlTerm.deref a of
             PlTerm.Int x => okTerm (PlTerm.Int (IntInf.~ x))
           | other => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name))))
      | ("int_abs", [a]) =>
          (case PlTerm.deref a of
             PlTerm.Int x => okTerm (PlTerm.Int (IntInf.abs x))
           | other => SOME (BuiltinThrow (makeTypeError (vm, "integer", other, name))))
      | ("int_eq", [a, b]) => cmpInt (a, b, fn (x, y) => x = y)
      | ("int_neq", [a, b]) => cmpInt (a, b, fn (x, y) => x <> y)
      | ("int_lt", [a, b]) => cmpInt (a, b, IntInf.<)
      | ("int_le", [a, b]) => cmpInt (a, b, IntInf.<=)
      | ("int_gt", [a, b]) => cmpInt (a, b, IntInf.>)
      | ("int_ge", [a, b]) => cmpInt (a, b, IntInf.>=)
      | ("copy_term", [a]) => okTerm (PlTerm.copyTerm st a)
      | ("put_attr", [v, m, aval]) =>
          (case PlTerm.deref m of
             PlTerm.Atom mid =>
               if PlTerm.putAttr st (v, mid, aval) then okNone () else SOME BuiltinFail
           | other => SOME (BuiltinThrow (makeTypeError (vm, "atom", other, name))))
      | ("get_attr", [v, m]) =>
          (case PlTerm.deref m of
             PlTerm.Atom mid =>
               (case PlTerm.getAttr (v, mid) of
                  SOME aval => okTerm aval
                | NONE => SOME BuiltinFail)
           | other => SOME (BuiltinThrow (makeTypeError (vm, "atom", other, name))))
      | ("del_attr", [v, m]) =>
          (case PlTerm.deref m of
             PlTerm.Atom mid => (PlTerm.delAttr st (v, mid); okNone ())
           | other => SOME (BuiltinThrow (makeTypeError (vm, "atom", other, name))))
      | _ => NONE
    end

  fun dispatchBuiltin (vm : vm, name : string, args : PlTerm.term list) : builtin_result =
    case List.find (fn (n, _) => n = name) (#builtins (#config vm)) of
      SOME (_, f) => f (#state vm, args)
    | NONE =>
        (case defaultBuiltin (vm, name, args) of
           SOME res => res
         | NONE => raise Stuck ("unknown builtin: " ^ name))

  (* ---- Core execution engine ---- *)

  datatype direct_res =
      DirTrue
    | DirFalse
    | DirEscaped of catcher_entry * PlTerm.term

  fun handleInterrupt (vm : vm) : unit =
    (#interrupt_pending vm := false;
     case !(#interrupt_hook vm) of
       NONE => raise AbortQuery
     | SOME hook =>
         (case hook () of
            IntContinue => ()
          | IntAbort => raise AbortQuery
          | IntTrace => (#debug_active vm := true; #debug_skip_inv vm := NONE)
          | IntDebug => (#debug_active vm := true; #debug_skip_inv vm := NONE)
          | IntBreak => ()
          | IntExit => raise ExitRepl 0))

  fun pollInterrupt (vm : vm) : unit =
    if !(#interrupt_pending vm) then handleInterrupt vm else ()

  fun tick (vm : vm) : unit =
    let val s = !(#steps vm) + 1
    in
      #steps vm := s;
      if Word.andb (Word.fromInt s, 0w255) = 0w0 andalso !(#interrupt_pending vm) then
        handleInterrupt vm
      else ();
      case #steps (#config vm) of
        SOME lim => if s > lim then raise AbortStepLimit else ()
      | NONE => ()
    end

  fun isInternalHelper (pi : Wam.pi) : bool =
    let val nm = #name pi in
      String.size nm > 0 andalso String.sub (nm, 0) = #"$"
    end

  fun canRetry (targetInv : int, curInv : int, ancestors : debug_frame list) : bool =
    targetInv = curInv orelse List.exists (fn f => #inv f = targetInv) ancestors

  fun fireUnifySlow (vm : vm) : bool =
    case !(#debug_unify vm) of
      NONE => true
    | SOME u =>
        if !(#fired u) then true
        else
          (#fired u := true;
           (#emit u) (SOME (!(#clause u))))

  fun fireUnify (vm : vm) : bool =
    if not (!(#debug_active vm)) then true
    else fireUnifySlow vm

  fun doThrow (vm : vm, ball : PlTerm.term) : unit =
    let
      val st = #state vm
      val ballCopy = PlTerm.copyTerm st ball
      val () =
        if !(#debug_active vm) then
          let
            val () = #last_exception vm := SOME ballCopy
            val () = #debug_skip_inv vm := NONE
            val (exFrame, ancestors) =
              case !(#debug_stack vm) of
                top :: rest =>
                  ({inv = #inv top,
                    depth = #depth top,
                    pi = #pi top,
                    goal = #goal top,
                    clauseIdx = #clauseIdx top,
                    trailMark = #trailMark top,
                    solverMark = #solverMark top,
                    hasAlt = false}, rest)
              | [] =>
                  ({inv = 0,
                    depth = 0,
                    pi = {module = "user", name = "throw", arity = 1},
                    goal = ballCopy,
                    clauseIdx = NONE,
                    trailMark = PlTerm.trailMark st,
                    solverMark = markSolver vm,
                    hasAlt = false}, [])
            val cmd =
              case !(#debug_hook vm) of
                NONE => DbgCreep
              | SOME hook => hook (PortException, exFrame, ancestors)
          in
            case cmd of
              DbgRetry opt =>
                let val target = getOpt (opt, #inv exFrame) in
                  if target > 0 andalso canRetry (target, #inv exFrame, ancestors) then
                    raise RetryFrame target
                  else ()
                end
            | DbgAbort => raise AbortQuery
            | DbgNodebug => (#debug_active vm := false; #debug_skip_inv vm := NONE; #debug_unify vm := NONE)
            | DbgExit => raise ExitRepl 0
            | _ => ()
          end
        else ()
    in
      case !(#catcher_stack vm) of
        [] => raise AbortUncaught ballCopy
      | (ce as Catcher c) :: _ =>
          (PlTerm.trailUndo st (#trail_mark c);
           restoreSolver (vm, #solver_mark c);
           PlTerm.clearWakeups st;
           #catcher_stack vm := #saved_catchers c;
           #prompt_stack vm := #saved_prompts c;
           syncPromptDepth vm;
           #delim_stack vm := #saved_delims c;
           #debug_stack vm := #saved_debug_stack c;
           #debug_unify vm := #saved_debug_unify c;
           #cp_stack vm := #cp_stack (#handler_cp c);
           if !(#direct_depth vm) > #direct_depth c then
             raise DirectEscape (ce, ballCopy)
           else
             (#invoke c) (ballCopy, #handler_cp c, #reanchored c))
    end

  fun flattenWakeups (ws : PlTerm.wakeup list) : (PlTerm.binding ref * int * PlTerm.term * PlTerm.term) list =
    let
      fun expandAttrs (_, PlTerm.AttrNil, _, acc) = acc
        | expandAttrs (cell, PlTerm.AttrEntry (mid, aval, more), bval, acc) =
            expandAttrs (cell, more, bval, (cell, mid, aval, bval) :: acc)
      fun go ([], acc) = List.rev acc
        | go ((cell, attrs, bval) :: rest, acc) =
            go (rest, expandAttrs (cell, attrs, bval, acc))
    in
      go (ws, [])
    end

  fun flushWakeups (vm : vm, sk : sk_t, fkCp : cut_point) : unit =
    let val st = #state vm
    in
      if not (PlTerm.hasWakeups st) then sk fkCp
      else
        let
          val ws = PlTerm.takeWakeups st
          val items = flattenWakeups ws
          fun hasHookFor (_, mid, _, _) =
            let
              val modName = PlTerm.atomName (PlTerm.atoms st, mid)
              val hookPi : Wam.pi = {module = modName, name = "attr_unify_hook", arity = 2}
            in
              Option.isSome (findCompiledProcOpt (vm, hookPi))
            end
            handle Subscript => false
          val useInPlace = !(#has_attr_wakeup vm) orelse List.exists hasHookFor items
        in
          if not useInPlace then
            case #wakeup (#config vm) of
              NONE => sk fkCp
            | SOME hook =>
                hook (st, ws,
                  fn fk' => flushWakeups (vm, sk, {
                    fk = fk', mark = #mark fkCp, cut_gen = #cut_gen fkCp,
                    cp_id = #cp_id fkCp, cp_stack = #cp_stack fkCp
                  }),
                  #fk fkCp)
          else
            let
              fun runItems ([], curCp) = flushWakeups (vm, sk, curCp)
                | runItems ((cell, mid, aval, bval) :: more, curCp) =
                    let
                      val bvalDeref = PlTerm.deref bval
                      fun nextSk curCp' =
                        flushWakeups (vm, fn curCp'' => runItems (more, curCp''), curCp')
                    in
                      if !(#has_attr_wakeup vm) then
                        callProc (vm, piAttrWakeup, [PlTerm.Atom mid, aval, bvalDeref], nextSk, curCp)
                      else
                        let
                          val modName =
                            PlTerm.atomName (PlTerm.atoms st, mid)
                            handle Subscript => ""
                          val hookPi : Wam.pi = {module = modName, name = "attr_unify_hook", arity = 2}
                        in
                          case findCompiledProcOpt (vm, hookPi) of
                            SOME _ => callProc (vm, hookPi, [aval, bvalDeref], nextSk, curCp)
                          | NONE =>
                              (case #wakeup (#config vm) of
                                 SOME hook =>
                                   hook (st, [(cell, PlTerm.AttrEntry (mid, aval, PlTerm.AttrNil), bvalDeref)],
                                     fn fk' => nextSk {
                                       fk = fk', mark = #mark curCp, cut_gen = #cut_gen curCp,
                                       cp_id = #cp_id curCp, cp_stack = #cp_stack curCp
                                     },
                                     #fk curCp)
                               | NONE => nextSk curCp)
                        end
                    end
            in
              runItems (items, fkCp)
            end
        end
    end

  and callProc (vm : vm, pi : Wam.pi, args : PlTerm.term list, sk : sk_t, fkCp : cut_point) : unit =
    let
      val cp = findCompiledProc (vm, pi)
      val proc = #proc cp
    in
      if List.length args <> #arity proc then
        raise Stuck ("arity mismatch calling " ^ Wam.piToString pi)
      else if #dynamic proc then
        (case #dynamic (#config vm) of
           SOME hook =>
             (#inferences vm := !(#inferences vm) + 1;
              pollInterrupt vm;
              hook (#state vm, pi, args,
                fn fk' => sk {
                  fk = fk', mark = #mark fkCp, cut_gen = #cut_gen fkCp,
                  cp_id = #cp_id fkCp, cp_stack = #cp_stack fkCp
                },
                #fk fkCp))
         | NONE => enterProc (vm, cp, args, sk, fkCp))
      else
        enterProc (vm, cp, args, sk, fkCp)
    end

  and enterProc (vm : vm, cp : compiled_proc, args : PlTerm.term list, sk : sk_t, fkCp : cut_point) : unit =
    let
      val () = #inferences vm := !(#inferences vm) + 1
      val () = pollInterrupt vm
      val proc = #proc cp
    in
      if not (!(#debug_active vm)) orelse isInternalHelper (#pi proc) then
        let
          val st = #state vm
          val regs = Array.array (#nregs proc, PlTerm.Atom 0)
          fun loadArgs ([], _) = ()
            | loadArgs (a :: rest, i) = (Array.update (regs, i, a); loadArgs (rest, i + 1))
          val b0 : cut_point = {
            fk = #fk fkCp,
            mark = PlTerm.trailMark st,
            cut_gen = PlTerm.cpGen st,
            cp_id = #cp_id fkCp,
            cp_stack = #cp_stack fkCp
          }
        in
          loadArgs (args, 0);
          execBlock (vm, cp, #entry proc, regs, sk, fkCp, b0)
        end
      else
        enterProcTraced (vm, cp, args, sk, fkCp)
    end

  and enterProcTraced (vm : vm, cp : compiled_proc, args : PlTerm.term list, sk : sk_t, fkCp : cut_point) : unit =
    let
      val st = #state vm
      val proc = #proc cp
      val pi = #pi proc
      val inv = allocDebugInv vm
      val savedStack = !(#debug_stack vm)
      val savedUnify = !(#debug_unify vm)
      val depth = List.length savedStack + 1
      val callTrailMark = PlTerm.trailMark st
      val callSolverMark = markSolver vm
      (* Bump cp_gen so any pre-existing variable bound inside this traced call
         is unconditionally trailed and cleanly restored by `DbgRetry`. *)
      val callGen = PlTerm.bumpCpGen st
      val savedCatchers = !(#catcher_stack vm)
      val savedPrompts = !(#prompt_stack vm)
      val savedDelims = !(#delim_stack vm)
      val savedDirectDepth = !(#direct_depth vm)

      fun makeGoalTerm () : PlTerm.term =
        let
          val aid = PlTerm.internAtom (PlTerm.atoms st, #name pi)
        in
          if #arity proc = 0 then PlTerm.Atom aid
          else
            let
              val fid = PlTerm.internFunctor (PlTerm.functors st, aid, #arity proc)
              val derefArgs = Vector.fromList (List.map PlTerm.deref args)
            in
              PlTerm.makeStr st (fid, derefArgs)
            end
        end

      fun makeFrame (clauseOpt : int option, curCp : cut_point, hasAltFlag : bool) : debug_frame =
        {inv = inv,
         depth = depth,
         pi = pi,
         goal = makeGoalTerm (),
         clauseIdx = clauseOpt,
         trailMark = callTrailMark,
         solverMark = callSolverMark,
         hasAlt = hasAltFlag}

      fun setSkipParent () : unit =
        case savedStack of
          parent :: _ => #debug_skip_inv vm := SOME (#inv parent)
        | [] => ()

      fun emitPort (port : debug_port, frame : debug_frame) : debug_cmd =
        if not (!(#debug_active vm)) then DbgCreep
        else
          let
            val shouldEmit =
              case !(#debug_skip_inv vm) of
                NONE => true
              | SOME skipInv =>
                  if skipInv = #inv frame andalso
                     (port = PortExit orelse port = PortFail orelse port = PortException)
                  then (#debug_skip_inv vm := NONE; true)
                  else if port = PortException then (#debug_skip_inv vm := NONE; true)
                  else false
          in
            if not shouldEmit then DbgCreep
            else
              case !(#debug_hook vm) of
                NONE => DbgCreep
              | SOME hook => hook (port, frame, savedStack)
          end

      fun attempt () : unit =
        let
          fun runFailPort () : unit =
            let
              val () = PlTerm.trailUndo st callTrailMark
              val () = restoreSolver (vm, callSolverMark)
              val () = PlTerm.clearWakeups st
              val () = #catcher_stack vm := savedCatchers
              val () = #prompt_stack vm := savedPrompts
              val () = syncPromptDepth vm
              val () = #delim_stack vm := savedDelims
              val () = #cp_stack vm := #cp_stack fkCp
              val failFrame = makeFrame (NONE, fkCp, false)
              val () = #debug_stack vm := failFrame :: savedStack
              val () = #debug_unify vm := savedUnify
              val cmd = emitPort (PortFail, failFrame)
              val () = #debug_stack vm := savedStack
            in
              case cmd of
                DbgRetry opt =>
                  let val target = getOpt (opt, inv) in
                    if canRetry (target, inv, savedStack) then raise RetryFrame target
                    else (#fk fkCp) ()
                  end
              | DbgAbort => raise AbortQuery
              | DbgNodebug => (#debug_active vm := false; #debug_skip_inv vm := NONE; #debug_unify vm := NONE; (#fk fkCp) ())
              | DbgExit => raise ExitRepl 0
              | DbgUp => (setSkipParent (); (#fk fkCp) ())
              | _ => (#fk fkCp) ()
            end

          val failCp : cut_point = {
            fk = runFailPort,
            mark = callTrailMark,
            cut_gen = callGen,
            cp_id = #cp_id fkCp,
            cp_stack = #cp_stack fkCp
          }

          fun emitUnify (clauseOpt : int option) : bool =
            let
              val uFrame = makeFrame (clauseOpt, failCp, false)
              val () = #debug_stack vm := uFrame :: savedStack
              val cmd = emitPort (PortUnify, uFrame)
            in
              case cmd of
                DbgFail => (runFailPort (); false)
              | DbgRetry opt =>
                  let val target = getOpt (opt, inv) in
                    if canRetry (target, inv, savedStack) then raise RetryFrame target
                    else true
                  end
              | DbgAbort => raise AbortQuery
              | DbgNodebug => (#debug_active vm := false; #debug_skip_inv vm := NONE; #debug_unify vm := NONE; true)
              | DbgExit => raise ExitRepl 0
              | DbgSkip => (#debug_skip_inv vm := SOME inv; true)
              | DbgUp => (setSkipParent (); true)
              | _ => true
            end

          val myUnify : unify_tracker = {
            inv = inv,
            clause = ref 1,
            fired = ref false,
            emit = emitUnify
          }

          fun tracedSk (fkEndCp : cut_point) : unit =
            let
              val () = #cp_stack vm := #cp_stack fkEndCp
              val hasAlt = #cp_id fkEndCp <> #cp_id fkCp
              val exitFrame = makeFrame (NONE, fkEndCp, hasAlt)
              val () = #debug_stack vm := exitFrame :: savedStack
              val cmd = emitPort (PortExit, exitFrame)
              val () = #debug_stack vm := savedStack
              val () = #debug_unify vm := savedUnify
              fun redoFk () : unit =
                let
                  val () = #cp_stack vm := #cp_stack fkEndCp
                  val redoFrame = makeFrame (NONE, fkEndCp, hasAlt)
                  val () = #debug_stack vm := redoFrame :: savedStack
                  val () = #debug_unify vm := SOME myUnify
                  val rcmd = emitPort (PortRedo, redoFrame)
                in
                  case rcmd of
                    DbgFail => runFailPort ()
                  | DbgRetry opt =>
                      let val target = getOpt (opt, inv) in
                        if canRetry (target, inv, savedStack) then raise RetryFrame target
                        else (#fk fkEndCp) ()
                      end
                  | DbgAbort => raise AbortQuery
                  | DbgNodebug => (#debug_active vm := false; #debug_skip_inv vm := NONE; #debug_unify vm := NONE; (#fk fkEndCp) ())
                  | DbgExit => raise ExitRepl 0
                  | DbgSkip => (#debug_skip_inv vm := SOME inv; (#fk fkEndCp) ())
                  | DbgUp => (setSkipParent (); (#fk fkEndCp) ())
                  | _ => (#fk fkEndCp) ()
                end
              val exitCp : cut_point = {
                fk = redoFk,
                mark = #mark fkEndCp,
                cut_gen = #cut_gen fkEndCp,
                cp_id = #cp_id fkEndCp,
                cp_stack = #cp_stack fkEndCp
              }
            in
              case cmd of
                DbgFail => (#fk fkEndCp) ()
              | DbgRetry opt =>
                  let val target = getOpt (opt, inv) in
                    if canRetry (target, inv, savedStack) then raise RetryFrame target
                    else sk exitCp
                  end
              | DbgAbort => raise AbortQuery
              | DbgNodebug => (#debug_active vm := false; #debug_skip_inv vm := NONE; #debug_unify vm := NONE; sk fkEndCp)
              | DbgExit => raise ExitRepl 0
              | DbgUp => (setSkipParent (); sk exitCp)
              | _ => sk exitCp
            end

          fun runBody () : unit =
            let
              val regs = Array.array (#nregs proc, PlTerm.Atom 0)
              fun loadArgs ([], _) = ()
                | loadArgs (a :: rest, i) = (Array.update (regs, i, a); loadArgs (rest, i + 1))
            in
              loadArgs (args, 0);
              #debug_unify vm := SOME myUnify;
              execBlock (vm, cp, #entry proc, regs, tracedSk, failCp, failCp)
            end

          fun runBodyUntraced () : unit =
            let
              val regs = Array.array (#nregs proc, PlTerm.Atom 0)
              fun loadArgs ([], _) = ()
                | loadArgs (a :: rest, i) = (Array.update (regs, i, a); loadArgs (rest, i + 1))
              val b0 : cut_point = {
                fk = #fk fkCp,
                mark = callTrailMark,
                cut_gen = callGen,
                cp_id = #cp_id fkCp,
                cp_stack = #cp_stack fkCp
              }
            in
              loadArgs (args, 0);
              #debug_stack vm := savedStack;
              #debug_unify vm := NONE;
              execBlock (vm, cp, #entry proc, regs, sk, fkCp, b0)
            end

          val () = #cp_stack vm := #cp_stack fkCp
          val callFrame = makeFrame (NONE, fkCp, false)
          val () = #debug_stack vm := callFrame :: savedStack
          val callCmd = emitPort (PortCall, callFrame)
        in
          case callCmd of
            DbgFail => runFailPort ()
          | DbgRetry opt =>
              let val target = getOpt (opt, inv) in
                if canRetry (target, inv, savedStack) then raise RetryFrame target
                else runBody ()
              end
          | DbgAbort => raise AbortQuery
          | DbgNodebug => (#debug_active vm := false; #debug_skip_inv vm := NONE; runBodyUntraced ())
          | DbgExit => raise ExitRepl 0
          | DbgSkip => (#debug_skip_inv vm := SOME inv; runBody ())
          | DbgUp => (setSkipParent (); runBody ())
          | _ => runBody ()
        end

      fun runWithRetry () : unit =
        attempt ()
        handle RetryFrame targetInv =>
          if targetInv = inv then
            (PlTerm.trailUndo st callTrailMark;
             restoreSolver (vm, callSolverMark);
             PlTerm.clearWakeups st;
             #catcher_stack vm := savedCatchers;
             #prompt_stack vm := savedPrompts;
             syncPromptDepth vm;
             #delim_stack vm := savedDelims;
             #direct_depth vm := savedDirectDepth;
             #debug_stack vm := savedStack;
             #debug_unify vm := savedUnify;
             #debug_skip_inv vm := NONE;
             #cp_stack vm := #cp_stack fkCp;
             runWithRetry ())
          else
            raise RetryFrame targetInv
    in
      runWithRetry ()
    end

  and execBlock (vm : vm, cp : compiled_proc, lbl : int,
                 regs : PlTerm.term array, sk : sk_t, fkCp : cut_point, b0 : cut_point) : unit =
    execInstrs (vm, cp, lookupBlock (cp, lbl), regs, sk, fkCp, b0)

  and execInstrs (vm : vm, cp : compiled_proc, instrs : Wam.instr list,
                  regs : PlTerm.term array, sk : sk_t, fkCp : cut_point, b0 : cut_point) : unit =
    case instrs of
      [] => raise Stuck ("block ended without terminator in " ^ Wam.piToString (#pi (#proc cp)))
    | ins :: rest =>
        let
          val () = tick vm
          val st = #state vm
          fun getR r = Array.sub (regs, r)
          fun setR (r, v) = Array.update (regs, r, v)
          fun fail () = (#fk fkCp) ()
        in
          case ins of
            Wam.Span _ =>
              execInstrs (vm, cp, rest, regs, sk, fkCp, b0)

          | Wam.GetVar (dst, src) =>
              (setR (dst, getR src);
               execInstrs (vm, cp, rest, regs, sk, fkCp, b0))

          | Wam.GetVal (r1, r2) =>
              (case PlTerm.unify st (getR r1, getR r2) of
                 PlTerm.UnifyOk => execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
               | PlTerm.UnifyFail => fail ()
               | PlTerm.UnifyOccursError => doThrow (vm, makeOccursError vm))

          | Wam.GetAtom (aid, r) =>
              (case PlTerm.deref (getR r) of
                 PlTerm.Var cell =>
                   (PlTerm.bind st (cell, PlTerm.Atom aid);
                    execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
               | PlTerm.Atom a' =>
                   if a' = aid then execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                   else fail ()
               | _ => fail ())

          | Wam.GetInt (z, r) =>
              (case PlTerm.deref (getR r) of
                 PlTerm.Var cell =>
                   (PlTerm.bind st (cell, PlTerm.Int z);
                    execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
               | PlTerm.Int z' =>
                   if z' = z then execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                   else fail ()
               | _ => fail ())

          | Wam.GetFloat (f, r) =>
              (case PlTerm.deref (getR r) of
                 PlTerm.Var cell =>
                   (PlTerm.bind st (cell, PlTerm.Float f);
                    execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
               | PlTerm.Float f' =>
                   if floatEq (f', f) then execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                   else fail ()
               | _ => fail ())

          | Wam.GetString (s, r) =>
              (case PlTerm.deref (getR r) of
                 PlTerm.Var cell =>
                   (PlTerm.bind st (cell, PlTerm.String s);
                    execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
               | PlTerm.String s' =>
                   if s' = s then execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                   else fail ()
               | _ => fail ())

          | Wam.GetRat (p, q, r) =>
              (case PlTerm.deref (getR r) of
                 PlTerm.Var cell =>
                   (PlTerm.bind st (cell, PlTerm.Rat (p, q));
                    execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
               | PlTerm.Rat (p', q') =>
                   if p' = p andalso q' = q then
                     execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                   else fail ()
               | _ => fail ())

          | Wam.GetList (src, rh, rt) =>
              (case PlTerm.deref (getR src) of
                 PlTerm.List (h, tl) =>
                   (setR (rh, h); setR (rt, tl);
                    execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
               | PlTerm.Str2 (fid, h, tl) =>
                   let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid)
                   in
                     if aid = #id_cons vm andalso ar = 2 then
                       (setR (rh, h); setR (rt, tl);
                        execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
                     else fail ()
                   end
               | PlTerm.Str (fid, args) =>
                   let val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid)
                   in
                     if aid = #id_cons vm andalso ar = 2 andalso Vector.length args = 2 then
                       (setR (rh, Vector.sub (args, 0));
                        setR (rt, Vector.sub (args, 1));
                        execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
                     else fail ()
                   end
               | PlTerm.Var cell =>
                   let
                     val vh = PlTerm.freshVar st
                     val vt = PlTerm.freshVar st
                   in
                     PlTerm.bind st (cell, PlTerm.List (vh, vt));
                     setR (rh, vh);
                     setR (rt, vt);
                     execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                   end
               | _ => fail ())

          | Wam.GetStr (fid, arity, src, argRegs) =>
              (case PlTerm.deref (getR src) of
                 PlTerm.Str1 (fid', a1) =>
                   if fid' = fid andalso arity = 1 then
                     (case argRegs of
                        [r1] => (setR (r1, a1); execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
                      | _ => fail ())
                   else fail ()
               | PlTerm.Str2 (fid', a1, a2) =>
                   if fid' = fid andalso arity = 2 then
                     (case argRegs of
                        [r1, r2] =>
                          (setR (r1, a1); setR (r2, a2);
                           execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
                      | _ => fail ())
                   else fail ()
               | PlTerm.Str3 (fid', a1, a2, a3) =>
                   if fid' = fid andalso arity = 3 then
                     (case argRegs of
                        [r1, r2, r3] =>
                          (setR (r1, a1); setR (r2, a2); setR (r3, a3);
                           execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
                      | _ => fail ())
                   else fail ()
               | PlTerm.Str (fid', args) =>
                   if fid' = fid andalso Vector.length args = arity then
                     let
                       fun load ([], _) = ()
                         | load (r :: rs, i) = (setR (r, Vector.sub (args, i)); load (rs, i + 1))
                     in
                       load (argRegs, 0);
                       execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                     end
                   else fail ()
               | PlTerm.List (h, tl) =>
                   let val (aid, far) = PlTerm.functorInfo (PlTerm.functors st, fid)
                   in
                     if aid = #id_cons vm andalso far = 2 then
                       (case argRegs of
                          [rh, rt] =>
                            (setR (rh, h); setR (rt, tl);
                             execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
                        | _ => fail ())
                     else fail ()
                   end
               | PlTerm.Var cell =>
                   (case argRegs of
                      [r1] =>
                        let val v1 = PlTerm.freshVar st
                        in
                          PlTerm.bind st (cell, PlTerm.Str1 (fid, v1));
                          setR (r1, v1);
                          execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                        end
                    | [r1, r2] =>
                        let
                          val v1 = PlTerm.freshVar st
                          val v2 = PlTerm.freshVar st
                          val (aid, far) = PlTerm.functorInfo (PlTerm.functors st, fid)
                          val built =
                            if aid = #id_cons vm andalso far = 2 then PlTerm.List (v1, v2)
                            else PlTerm.Str2 (fid, v1, v2)
                        in
                          PlTerm.bind st (cell, built);
                          setR (r1, v1);
                          setR (r2, v2);
                          execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                        end
                    | [r1, r2, r3] =>
                        let
                          val v1 = PlTerm.freshVar st
                          val v2 = PlTerm.freshVar st
                          val v3 = PlTerm.freshVar st
                        in
                          PlTerm.bind st (cell, PlTerm.Str3 (fid, v1, v2, v3));
                          setR (r1, v1);
                          setR (r2, v2);
                          setR (r3, v3);
                          execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                        end
                    | _ =>
                        let
                          val fresh = List.map (fn r => (r, PlTerm.freshVar st)) argRegs
                          val argVec = Vector.fromList (List.map #2 fresh)
                          val built = PlTerm.makeStr st (fid, argVec)
                        in
                          PlTerm.bind st (cell, built);
                          List.app (fn (r, v) => setR (r, v)) fresh;
                          execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                        end)
               | _ => fail ())

          | Wam.PutVar dst =>
              (setR (dst, PlTerm.freshVar st);
               execInstrs (vm, cp, rest, regs, sk, fkCp, b0))

          | Wam.PutAtom (dst, aid) =>
              (setR (dst, PlTerm.Atom aid);
               execInstrs (vm, cp, rest, regs, sk, fkCp, b0))

          | Wam.PutInt (dst, z) =>
              (setR (dst, PlTerm.Int z);
               execInstrs (vm, cp, rest, regs, sk, fkCp, b0))

          | Wam.PutFloat (dst, f) =>
              (setR (dst, PlTerm.Float f);
               execInstrs (vm, cp, rest, regs, sk, fkCp, b0))

          | Wam.PutString (dst, s) =>
              (setR (dst, PlTerm.String s);
               execInstrs (vm, cp, rest, regs, sk, fkCp, b0))

          | Wam.PutRat (dst, p, q) =>
              (setR (dst, PlTerm.Rat (p, q));
               execInstrs (vm, cp, rest, regs, sk, fkCp, b0))

          | Wam.PutList (dst, rh, rt) =>
              (setR (dst, PlTerm.List (getR rh, getR rt));
               execInstrs (vm, cp, rest, regs, sk, fkCp, b0))

          | Wam.PutStr (dst, fid, argRegs) =>
              (case argRegs of
                 [r1] =>
                   (setR (dst, PlTerm.Str1 (fid, getR r1));
                    execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
               | [r1, r2] =>
                   let
                     val (aid, far) = PlTerm.functorInfo (PlTerm.functors st, fid)
                     val built =
                       if aid = #id_cons vm andalso far = 2 then PlTerm.List (getR r1, getR r2)
                       else PlTerm.Str2 (fid, getR r1, getR r2)
                   in
                     setR (dst, built);
                     execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                   end
               | [r1, r2, r3] =>
                   (setR (dst, PlTerm.Str3 (fid, getR r1, getR r2, getR r3));
                    execInstrs (vm, cp, rest, regs, sk, fkCp, b0))
               | _ =>
                   let val vec = Vector.fromList (List.map getR argRegs)
                   in
                     setR (dst, PlTerm.makeStr st (fid, vec));
                     execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
                   end)

          | Wam.PutDict (dst, tagReg, kvs) =>
              let
                val tag = getR tagReg
                val pairs = List.map (fn (k, r) => (k, getR r)) kvs
              in
                setR (dst, PlTerm.Dict (tag, ref (sortDictEntries pairs)));
                execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
              end

          | Wam.SwitchOnTerm {arg, l_var, l_atom, l_int, l_float, l_list, l_str, l_other} =>
              flushWakeups (vm, fn fkCp' =>
                let
                  fun jOpt (SOME l) = execBlock (vm, cp, l, regs, sk, fkCp', b0)
                    | jOpt NONE = (#fk fkCp') ()
                in
                  case PlTerm.deref (getR arg) of
                    PlTerm.Var _ => jOpt l_var
                  | PlTerm.Atom _ => jOpt l_atom
                  | PlTerm.Int _ => jOpt l_int
                  | PlTerm.Float _ => jOpt l_float
                  | PlTerm.List _ => jOpt l_list
                  | PlTerm.Str _ => jOpt l_str
                  | PlTerm.Str1 _ => jOpt l_str
                  | PlTerm.Str2 _ => jOpt l_str
                  | PlTerm.Str3 _ => jOpt l_str
                  | PlTerm.String _ => jOpt l_other
                  | PlTerm.Rat _ => jOpt l_other
                  | PlTerm.Blob _ => jOpt l_other
                  | PlTerm.Dict _ => jOpt l_other
                end, fkCp)

          | Wam.SwitchOnConst {arg, atoms, ints, default} =>
              flushWakeups (vm, fn fkCp' =>
                let
                  fun jOpt (SOME l) = execBlock (vm, cp, l, regs, sk, fkCp', b0)
                    | jOpt NONE = (#fk fkCp') ()
                in
                  case PlTerm.deref (getR arg) of
                    PlTerm.Atom a =>
                      (case List.find (fn (k, _) => k = a) atoms of
                         SOME (_, l) => execBlock (vm, cp, l, regs, sk, fkCp', b0)
                       | NONE => jOpt default)
                  | PlTerm.Int z =>
                      (case List.find (fn (k, _) => k = z) ints of
                         SOME (_, l) => execBlock (vm, cp, l, regs, sk, fkCp', b0)
                       | NONE => jOpt default)
                  | _ => jOpt default
                end, fkCp)

          | Wam.SwitchOnStruct {arg, table, default} =>
              flushWakeups (vm, fn fkCp' =>
                let
                  fun jOpt (SOME l) = execBlock (vm, cp, l, regs, sk, fkCp', b0)
                    | jOpt NONE = (#fk fkCp') ()
                  fun dispatchFid fid =
                    case List.find (fn (k, _) => k = fid) table of
                      SOME (_, l) => execBlock (vm, cp, l, regs, sk, fkCp', b0)
                    | NONE => jOpt default
                in
                  case PlTerm.deref (getR arg) of
                    PlTerm.Str (fid, _) => dispatchFid fid
                  | PlTerm.Str1 (fid, _) => dispatchFid fid
                  | PlTerm.Str2 (fid, _, _) => dispatchFid fid
                  | PlTerm.Str3 (fid, _, _, _) => dispatchFid fid
                  | PlTerm.List _ =>
                      (case PlTerm.lookupFunctor (PlTerm.functors st, #id_cons vm, 2) of
                         SOME fid => dispatchFid fid
                       | NONE => jOpt default)
                  | _ => jOpt default
                end, fkCp)

          | Wam.Try (bodyLbl, altLbl) =>
              flushWakeups (vm, fn fkCp' =>
                execChoice (vm, cp, bodyLbl, altLbl, regs, sk, fkCp', b0), fkCp)

          | Wam.Retry (bodyLbl, altLbl) =>
              flushWakeups (vm, fn fkCp' =>
                execChoice (vm, cp, bodyLbl, altLbl, regs, sk, fkCp', b0), fkCp)

          | Wam.Trust bodyLbl =>
              execBlock (vm, cp, bodyLbl, regs, sk, fkCp, b0)

          | Wam.Jump lbl =>
              execBlock (vm, cp, lbl, regs, sk, fkCp, b0)

          | Wam.GetLevel dst =>
              let val cid = allocCut (vm, b0)
              in
                setR (dst, PlTerm.Blob (PlTerm.blobCut, cid));
                execInstrs (vm, cp, rest, regs, sk, fkCp, b0)
              end

          | Wam.Cut r =>
              if not (fireUnify vm) then ()
              else
                flushWakeups (vm, fn _ =>
                  case PlTerm.deref (getR r) of
                    PlTerm.Blob (k, cid) =>
                      if k = PlTerm.blobCut then
                        let val targetCp = lookupCut (vm, cid)
                        in
                          PlTerm.tidyTrail (st, #mark targetCp, #cut_gen targetCp);
                          #cp_stack vm := #cp_stack targetCp;
                          execInstrs (vm, cp, rest, regs, sk, targetCp, b0)
                        end
                      else raise Stuck "Cut register does not hold a cut handle"
                  | _ => raise Stuck "Cut register does not hold a cut handle", fkCp)

          | Wam.NeckCut =>
              if not (fireUnify vm) then ()
              else
                flushWakeups (vm, fn _ =>
                  (PlTerm.tidyTrail (st, #mark b0, #cut_gen b0);
                   #cp_stack vm := #cp_stack b0;
                   execInstrs (vm, cp, rest, regs, sk, b0, b0)), fkCp)

          | Wam.Call (callee, argRegs, contLbl) =>
              if not (fireUnify vm) then ()
              else
                let
                  val callArgs = List.map getR argRegs
                  val savedRegs = snapshotRegs regs
                  fun contSk fkCp' =
                    execBlock (vm, cp, contLbl, thawRegs savedRegs, sk, fkCp', b0)
                in
                  flushWakeups (vm, fn fkCp' => callProc (vm, callee, callArgs, contSk, fkCp'), fkCp)
                end

          | Wam.Execute (callee, argRegs) =>
              if not (fireUnify vm) then ()
              else
                let val callArgs = List.map getR argRegs
                in
                  flushWakeups (vm, fn fkCp' => callProc (vm, callee, callArgs, sk, fkCp'), fkCp)
                end

          | Wam.Proceed =>
              if not (fireUnify vm) then ()
              else flushWakeups (vm, sk, fkCp)

          | Wam.Fail =>
              fail ()

          | Wam.DirectCall (callee, argRegs, dstOpt) =>
              if not (fireUnify vm) then ()
              else
                let val callArgs = List.map getR argRegs
                in
                  flushWakeups (vm, fn fkCp' =>
                    let
                      val mark = PlTerm.trailMark st
                      val smark = markSolver vm
                      val dirGen = PlTerm.bumpCpGen st
                      val dirCp : cut_point = {
                        fk = fn () => (), mark = mark, cut_gen = dirGen,
                        cp_id = 0, cp_stack = []
                      }
                      val () = #direct_depth vm := !(#direct_depth vm) + 1
                      val res =
                        (callProc (vm, callee, callArgs, fn _ => raise DirectSucceeded, dirCp);
                         #direct_depth vm := !(#direct_depth vm) - 1;
                         DirFalse)
                        handle
                          DirectSucceeded =>
                            (#direct_depth vm := !(#direct_depth vm) - 1;
                             DirTrue)
                        | DirectEscape (ce as Catcher c, ball) =>
                            (#direct_depth vm := !(#direct_depth vm) - 1;
                             if !(#direct_depth vm) > #direct_depth c then
                               raise DirectEscape (ce, ball)
                             else DirEscaped (ce, ball))
                        | e =>
                            (#direct_depth vm := !(#direct_depth vm) - 1;
                             raise e)
                    in
                      case res of
                        DirEscaped (Catcher c, ball) => (#invoke c) (ball, #handler_cp c, #reanchored c)
                      | DirTrue =>
                          (case dstOpt of
                             SOME dst => setR (dst, PlTerm.Atom (#id_true vm))
                           | NONE => ();
                           execInstrs (vm, cp, rest, regs, sk, fkCp', b0))
                      | DirFalse =>
                          (PlTerm.trailUndo st mark;
                           restoreSolver (vm, smark);
                           PlTerm.clearWakeups st;
                           case dstOpt of
                             SOME dst =>
                               (setR (dst, PlTerm.Atom (#id_false vm));
                                execInstrs (vm, cp, rest, regs, sk, fkCp', b0))
                           | NONE => (#fk fkCp') ())
                    end, fkCp)
                end

          | Wam.BranchBool (r, lTrue, lFalse) =>
              (case PlTerm.deref (getR r) of
                 PlTerm.Atom a =>
                   if a = #id_true vm then execBlock (vm, cp, lTrue, regs, sk, fkCp, b0)
                   else if a = #id_false vm orelse a = #id_fail vm then
                     execBlock (vm, cp, lFalse, regs, sk, fkCp, b0)
                   else raise Stuck "BranchBool expected true/false atom"
               | PlTerm.Int z =>
                   if z = IntInf.fromInt 0 then
                     execBlock (vm, cp, lFalse, regs, sk, fkCp, b0)
                   else execBlock (vm, cp, lTrue, regs, sk, fkCp, b0)
               | _ => raise Stuck "BranchBool expected boolean value")

          | Wam.Catch (bodyLbl, ballReg, handlerLbl) =>
              if not (fireUnify vm) then ()
              else
                flushWakeups (vm, fn fkCp' =>
                  let
                    val savedRegs = snapshotRegs regs
                    val prevCatchers = !(#catcher_stack vm)
                    val prevPrompts = !(#prompt_stack vm)
                    val prevDelims = !(#delim_stack vm)
                    val prevDebugStack = !(#debug_stack vm)
                    val prevDebugUnify = !(#debug_unify vm)
                    val mark = PlTerm.trailMark st
                    val smark = markSolver vm
                    val catchGen = PlTerm.bumpCpGen st
                    val cid = allocId vm
                    val dd = !(#direct_depth vm)
                    fun invokeHandler (ball, hCp, isReanchored) =
                      let
                        val hRegs = thawRegs savedRegs
                        val hB0 =
                          if isReanchored then
                            {fk = #fk hCp, mark = PlTerm.trailMark st, cut_gen = PlTerm.cpGen st,
                             cp_id = #cp_id hCp, cp_stack = #cp_stack hCp}
                          else b0
                      in
                        Array.update (hRegs, ballReg, ball);
                        execBlock (vm, cp, handlerLbl, hRegs, sk, hCp, hB0)
                      end
                    val entry : catcher_entry = Catcher {
                      id = cid,
                      trail_mark = mark,
                      solver_mark = smark,
                      direct_depth = dd,
                      saved_catchers = prevCatchers,
                      saved_prompts = prevPrompts,
                      saved_delims = prevDelims,
                      saved_debug_stack = prevDebugStack,
                      saved_debug_unify = prevDebugUnify,
                      handler_cp = fkCp',
                      reanchored = false,
                      invoke = invokeHandler
                    }
                    fun removeCatcher (id, []) = []
                      | removeCatcher (id, (ce as Catcher c) :: cs) =
                          if #id c = id then cs else ce :: removeCatcher (id, cs)
                    fun bodySk fkEndCp =
                      let val beforePop = !(#catcher_stack vm)
                      in
                        #catcher_stack vm := removeCatcher (cid, beforePop);
                        sk {
                          fk = fn () => (#catcher_stack vm := beforePop; (#fk fkEndCp) ()),
                          mark = #mark fkEndCp,
                          cut_gen = #cut_gen fkEndCp,
                          cp_id = #cp_id fkEndCp,
                          cp_stack = #cp_stack fkEndCp
                        }
                      end
                    fun bodyFk () =
                      (#catcher_stack vm := removeCatcher (cid, !(#catcher_stack vm));
                       (#fk fkCp') ())
                    val bodyCp : cut_point = {
                      fk = bodyFk, mark = mark, cut_gen = catchGen,
                      cp_id = #cp_id fkCp', cp_stack = #cp_stack fkCp'
                    }
                  in
                    #catcher_stack vm := entry :: prevCatchers;
                    execBlock (vm, cp, bodyLbl, thawRegs savedRegs, bodySk, bodyCp, bodyCp)
                  end, fkCp)

          | Wam.Throw r =>
              if not (fireUnify vm) then ()
              else
                let val ball = getR r
                in flushWakeups (vm, fn _ => doThrow (vm, ball), fkCp) end

          | Wam.Reset (bodyLbl, ballReg, contReg, afterLbl) =>
              if not (fireUnify vm) then ()
              else
                flushWakeups (vm, fn fkCp' =>
                  let
                    val savedRegs = snapshotRegs regs
                    val pid = allocId vm
                    val trailBase = PlTerm.trailMark st
                    val solverBase = markSolver vm
                    val baseCatchers = !(#catcher_stack vm)
                    fun onNormal fkEndCp =
                      let val aRegs = thawRegs savedRegs
                      in
                        Array.update (aRegs, ballReg, PlTerm.freshVar st);
                        Array.update (aRegs, contReg, PlTerm.Int (IntInf.fromInt 0));
                        execBlock (vm, cp, afterLbl, aRegs, sk, fkEndCp, b0)
                      end
                    fun onShift (ballVal, contVal, fkShiftCp) =
                      let val aRegs = thawRegs savedRegs
                      in
                        Array.update (aRegs, ballReg, ballVal);
                        Array.update (aRegs, contReg, contVal);
                        execBlock (vm, cp, afterLbl, aRegs, sk, fkShiftCp, b0)
                      end
                    val prompt : prompt_entry = Prompt {
                      pid = pid,
                      trail_base = trailBase,
                      base_catchers = baseCatchers,
                      on_normal = onNormal,
                      on_shift = onShift
                    }
                    fun innerSk fkEndCp =
                      let
                        val prevPrompts = !(#prompt_stack vm)
                        val prevDelims = !(#delim_stack vm)
                        val () =
                          case prevPrompts of
                            Prompt p :: ps =>
                              if #pid p = pid then (#prompt_stack vm := ps; syncPromptDepth vm)
                              else ()
                          | [] => ()
                      in
                        case popDelim (pid, prevDelims) of
                          SOME (retSk, above, below) =>
                            (#delim_stack vm := above @ below;
                             retSk {
                               fk = fn () =>
                                 (#prompt_stack vm := prevPrompts;
                                  syncPromptDepth vm;
                                  #delim_stack vm := prevDelims;
                                  (#fk fkEndCp) ()),
                               mark = #mark fkEndCp,
                               cut_gen = #cut_gen fkEndCp,
                               cp_id = #cp_id fkEndCp,
                               cp_stack = #cp_stack fkEndCp
                             })
                        | NONE =>
                            raise Stuck ("missing delimiter for prompt " ^ Int.toString pid)
                      end
                    fun innerFk () =
                      let
                        val () =
                          case !(#prompt_stack vm) of
                            Prompt p :: ps =>
                              if #pid p = pid then (#prompt_stack vm := ps; syncPromptDepth vm)
                              else ()
                          | [] => ()
                        val () =
                          case popDelim (pid, !(#delim_stack vm)) of
                            SOME (_, above, below) => #delim_stack vm := above @ below
                          | NONE => ()
                      in
                        PlTerm.trailUndo st trailBase;
                        restoreSolver (vm, solverBase);
                        (#fk fkCp') ()
                      end
                    val innerCp : cut_point = {
                      fk = innerFk, mark = trailBase, cut_gen = PlTerm.cpGen st,
                      cp_id = #cp_id fkCp', cp_stack = #cp_stack fkCp'
                    }
                  in
                    #prompt_stack vm := prompt :: !(#prompt_stack vm);
                    syncPromptDepth vm;
                    #delim_stack vm := (pid, onNormal) :: !(#delim_stack vm);
                    execBlock (vm, cp, bodyLbl, thawRegs savedRegs, innerSk, innerCp, innerCp)
                  end, fkCp)

          | Wam.Shift rBall =>
              if not (fireUnify vm) then ()
              else
                let val ballVal = PlTerm.deref (getR rBall)
                in
                  flushWakeups (vm, fn fkCp' =>
                    case !(#prompt_stack vm) of
                      [] => doThrow (vm, makeShiftError (vm, ballVal))
                    | Prompt prompt :: outerPrompts =>
                        let
                          val pid = #pid prompt
                          val prevPrompts = !(#prompt_stack vm)
                          val prevDelims = !(#delim_stack vm)
                          val prevCatchers = !(#catcher_stack vm)
                          val delta = PlTerm.trailSlice st (#trail_base prompt)
                          val (capturedDelims, belowDelims) =
                            case popDelim (pid, prevDelims) of
                              SOME (_, above, below) => (above, below)
                            | NONE => ([], prevDelims)
                          val capturedCatchers = splitCatchers (#base_catchers prompt, prevCatchers)
                          val savedRegs = snapshotRegs regs
                          fun runCont resumeCp =
                            execInstrs (vm, cp, rest, thawRegs savedRegs, sk, resumeCp, resumeCp)
                          val cid = allocCont (vm, {
                            pid = pid,
                            run = runCont,
                            forward_trail = delta,
                            saved_delims = capturedDelims,
                            saved_catchers = capturedCatchers
                          })
                          val contBlob = PlTerm.Blob (PlTerm.blobCont, cid)
                          val fkAfterCp : cut_point = {
                            fk = fn () =>
                              (#prompt_stack vm := prevPrompts;
                               syncPromptDepth vm;
                               #delim_stack vm := prevDelims;
                               #catcher_stack vm := prevCatchers;
                               (#fk fkCp') ()),
                            mark = PlTerm.trailMark st,
                            cut_gen = PlTerm.cpGen st,
                            cp_id = #cp_id fkCp',
                            cp_stack = #cp_stack fkCp'
                          }
                        in
                          #prompt_stack vm := outerPrompts;
                          syncPromptDepth vm;
                          #delim_stack vm := belowDelims;
                          #catcher_stack vm := #base_catchers prompt;
                          (#on_shift prompt) (ballVal, contBlob, fkAfterCp)
                        end, fkCp)
                end

          | Wam.Builtin ("call_continuation", [rCont], dstOpt) =>
              if not (fireUnify vm) then ()
              else
                flushWakeups (vm, fn fkCp' =>
                  case PlTerm.deref (getR rCont) of
                    PlTerm.Blob (k, cid) =>
                      if k <> PlTerm.blobCont then (#fk fkCp') ()
                      else
                        (case lookupCont (vm, cid) of
                           NONE => (#fk fkCp') ()
                         | SOME cont =>
                             let
                               val savedRegs = snapshotRegs regs
                               val prevPrompts = !(#prompt_stack vm)
                               val prevDelims = !(#delim_stack vm)
                               val prevCatchers = !(#catcher_stack vm)
                               val prevDebugStack = !(#debug_stack vm)
                               val prevDebugUnify = !(#debug_unify vm)
                               val curDD = !(#direct_depth vm)
                               val mark = PlTerm.trailMark st
                               val smark = markSolver vm
                               val resumeGen = PlTerm.bumpCpGen st
                               val () = PlTerm.trailReplay st (#forward_trail cont)
                               fun resumeSk fkDoneCp =
                                 let
                                   val nextRegs = thawRegs savedRegs
                                   val () =
                                     case dstOpt of
                                       SOME dst => Array.update (nextRegs, dst, PlTerm.Atom (#id_true vm))
                                     | NONE => ()
                                 in
                                   execInstrs (vm, cp, rest, nextRegs, sk, fkDoneCp, b0)
                                 end
                               fun resumeFk () =
                                 (PlTerm.trailUndo st mark;
                                  restoreSolver (vm, smark);
                                  PlTerm.clearWakeups st;
                                  #prompt_stack vm := prevPrompts;
                                  syncPromptDepth vm;
                                  #delim_stack vm := prevDelims;
                                  #catcher_stack vm := prevCatchers;
                                  (#fk fkCp') ())
                               val resumeCp : cut_point = {
                                 fk = resumeFk, mark = mark, cut_gen = resumeGen,
                                 cp_id = #cp_id fkCp', cp_stack = #cp_stack fkCp'
                               }
                               val newDelims = (#saved_delims cont) @ ((#pid cont, resumeSk) :: prevDelims)
                               fun reanchorCatchers [] = prevCatchers
                                 | reanchorCatchers (Catcher c :: more) =
                                     let
                                       val tail = reanchorCatchers more
                                       val c' = Catcher {
                                         id = #id c,
                                         trail_mark = mark,
                                         solver_mark = smark,
                                         direct_depth = curDD,
                                         saved_catchers = tail,
                                         saved_prompts = prevPrompts,
                                         saved_delims = newDelims,
                                         saved_debug_stack = prevDebugStack,
                                         saved_debug_unify = prevDebugUnify,
                                         handler_cp = resumeCp,
                                         reanchored = true,
                                         invoke = #invoke c
                                       }
                                     in
                                       c' :: tail
                                     end
                             in
                               #delim_stack vm := newDelims;
                               #catcher_stack vm := reanchorCatchers (#saved_catchers cont);
                               (#run cont) resumeCp
                             end)
                  | _ => (#fk fkCp') (), fkCp)

          | Wam.Builtin (name, argRegs, dstOpt) =>
              if not (fireUnify vm) then ()
              else
                let val argTerms = List.map getR argRegs
                in
                  flushWakeups (vm, fn fkCp' =>
                    case dispatchBuiltin (vm, name, argTerms) of
                      BuiltinOk resOpt =>
                        (case (dstOpt, resOpt) of
                           (SOME dst, SOME v) => setR (dst, v)
                         | (SOME dst, NONE) => setR (dst, PlTerm.Atom (#id_true vm))
                         | (NONE, _) => ();
                         flushWakeups (vm, fn fkCp'' =>
                           execInstrs (vm, cp, rest, regs, sk, fkCp'', b0), fkCp'))
                    | BuiltinFail => (#fk fkCp') ()
                    | BuiltinThrow ball => doThrow (vm, ball), fkCp)
                end
        end

  and execChoice (vm : vm, cp : compiled_proc, bodyLbl : int, altLbl : int,
                  regs : PlTerm.term array, sk : sk_t, fkCp : cut_point, b0 : cut_point) : unit =
    let
      val st = #state vm
      val mark = PlTerm.trailMark st
      val smark = markSolver vm
      val newGen = PlTerm.bumpCpGen st
      val cid = allocId vm
      val savedRegs = snapshotRegs regs
      val savedPrompts = !(#prompt_stack vm)
      val savedDelims = !(#delim_stack vm)
      val savedCatchers = !(#catcher_stack vm)
      val savedDebugStack = !(#debug_stack vm)
      val savedUnifySnap =
        case !(#debug_unify vm) of
          SOME u => SOME (u, !(#clause u), !(#fired u))
        | NONE => NONE
      val altStack = (cid, #pi (#proc cp)) :: #cp_stack fkCp
      fun altFk () =
        (PlTerm.trailUndo st mark;
         restoreSolver (vm, smark);
         PlTerm.clearWakeups st;
         #prompt_stack vm := savedPrompts;
         syncPromptDepth vm;
         #delim_stack vm := savedDelims;
         #catcher_stack vm := savedCatchers;
         #debug_stack vm := savedDebugStack;
         (case savedUnifySnap of
            NONE => #debug_unify vm := NONE
          | SOME (u, oldClause, oldFired) =>
              (#debug_unify vm := SOME u;
               if not oldFired then
                 (#clause u := oldClause + 1; #fired u := false)
               else
                 (#clause u := oldClause; #fired u := true)));
         #cp_stack vm := #cp_stack fkCp;
         execBlock (vm, cp, altLbl, thawRegs savedRegs, sk, fkCp, b0))
      val altCp : cut_point = {
        fk = altFk, mark = mark, cut_gen = newGen,
        cp_id = cid, cp_stack = altStack
      }
    in
      #cp_stack vm := altStack;
      execBlock (vm, cp, bodyLbl, regs, sk, altCp, b0)
    end

  (* ---- Public entry points ---- *)

  fun withSavedControl (vm : vm, body : cut_point -> 'a) : 'a =
    let
      val st = #state vm
      val mark = PlTerm.trailMark st
      val smark = markSolver vm
      val topGen = PlTerm.bumpCpGen st
      val savedCatchers = !(#catcher_stack vm)
      val savedPrompts = !(#prompt_stack vm)
      val savedDelims = !(#delim_stack vm)
      val savedDirectDepth = !(#direct_depth vm)
      val savedDebugStack = !(#debug_stack vm)
      val savedDebugUnify = !(#debug_unify vm)
      val savedDebugSkip = !(#debug_skip_inv vm)
      val savedCpStack = !(#cp_stack vm)
      fun restore () =
        (PlTerm.trailUndo st mark;
         restoreSolver (vm, smark);
         PlTerm.clearWakeups st;
         #catcher_stack vm := savedCatchers;
         #prompt_stack vm := savedPrompts;
         syncPromptDepth vm;
         #delim_stack vm := savedDelims;
         #direct_depth vm := savedDirectDepth;
         #debug_stack vm := savedDebugStack;
         #debug_unify vm := savedDebugUnify;
         #debug_skip_inv vm := savedDebugSkip;
         #cp_stack vm := savedCpStack)
      val topCp : cut_point = {
        fk = fn () => (),
        mark = mark,
        cut_gen = topGen,
        cp_id = 0,
        cp_stack = []
      }
      val () = #steps vm := 0
      val () = #catcher_stack vm := []
      val () = #prompt_stack vm := []
      val () = syncPromptDepth vm
      val () = #delim_stack vm := []
      val () = #direct_depth vm := 0
      val () = #debug_stack vm := []
      val () = #debug_unify vm := NONE
      val () = #debug_skip_inv vm := NONE
      val () = #cp_stack vm := []
      val res = body topCp handle ex => (restore (); raise ex)
    in
      restore ();
      res
    end

  fun runFirst (vm : vm, pi : Wam.pi, args : PlTerm.term list) : outcome =
    withSavedControl (vm, fn topCp =>
      let val st = #state vm in
        (callProc (vm, pi, args,
           fn _ => raise AbortFirstFound (PlTerm.copyTerms st args),
           topCp);
         Failure)
        handle
          AbortFirstFound sol => Success sol
        | AbortUncaught ball => Uncaught ball
        | AbortStepLimit => StepLimit
      end)

  fun runAll (vm : vm, pi : Wam.pi, args : PlTerm.term list, limit : int option) : all_outcome =
    withSavedControl (vm, fn topCp =>
      let
        val st = #state vm
        val sols : PlTerm.term list list ref = ref []
        val count : int ref = ref 0
        fun topSk fkCp =
          let
            val snap = PlTerm.copyTerms st args
            val c = !count + 1
          in
            sols := snap :: !sols;
            count := c;
            case limit of
              SOME maxS => if c >= maxS then raise AbortDone else (#fk fkCp) ()
            | NONE => (#fk fkCp) ()
          end
      in
        (case limit of
           SOME 0 => Solutions []
         | _ =>
             (callProc (vm, pi, args, topSk, topCp);
              Solutions (List.rev (!sols))))
        handle
          AbortDone => Solutions (List.rev (!sols))
        | AbortUncaught ball => AllUncaught (ball, List.rev (!sols))
        | AbortStepLimit => AllStepLimit (List.rev (!sols))
      end)

  fun runInteractive (vm : vm, pi : Wam.pi, args : PlTerm.term list,
                      onSolution : {args : PlTerm.term list, hasMore : bool, choiceDepth : int} -> sol_action)
                     : interactive_outcome =
    withSavedControl (vm, fn topCp =>
      let
        fun topSk (fkEndCp : cut_point) : unit =
          let
            val () = #cp_stack vm := #cp_stack fkEndCp
            val hasMore = #cp_id fkEndCp <> 0
            val choiceDepth = List.length (#cp_stack fkEndCp)
            val liveArgs = List.map PlTerm.deref args
          in
            case onSolution {args = liveArgs, hasMore = hasMore, choiceDepth = choiceDepth} of
              SolStop => raise StopQuery
            | SolRedo => (#fk fkEndCp) ()
            | SolTraceRedo =>
                (#debug_active vm := true;
                 #debug_skip_inv vm := NONE;
                 (#fk fkEndCp) ())
          end
      in
        (callProc (vm, pi, args, topSk, topCp);
         InterFailure)
        handle
          StopQuery => InterDone
        | AbortUncaught ball => InterUncaught ball
        | AbortStepLimit => InterStepLimit
        | AbortQuery => InterAborted
        | ExitRepl code => InterExit code
      end)

  fun runInit (vm : vm) : outcome =
    let
      val () = #steps vm := 0
      fun go [] = Success []
        | go (pi :: rest) =
            let
              val res = runFirst (vm, pi, [])
            in
              case res of
                Success _ => go rest
              | other => other
            end
    in
      go (#init (#program vm))
    end

  fun runProgram (prog : Wam.program, cfg : config) : outcome =
    runInit (create (prog, cfg))
end

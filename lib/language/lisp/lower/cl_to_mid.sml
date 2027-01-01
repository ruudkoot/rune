(* Direct-style `ClCore` to Rune `Mid.program` lowering (cl_to_mid_sig.sml).

   Implements: CL_TO_MID *)
structure ClToMid :> CL_TO_MID =
struct
  structure C = ClCore
  structure O = ClOpt
  structure M = Mid
  structure Abi = ClSupportAbi

  exception LowerError of string

  type cl_types = Abi.cl_types

  type imported_fun = {
    name : C.fun_name,
    key : Link.key,
    arity : int option,
    touchesMV : bool
  }

  type exported_fun = {
    name : C.fun_name,
    key : Link.key,
    arity : int option,
    touchesMV : bool
  }

  datatype entry_mode =
      EntryRun
    | EntryPrint
    | EntryLibrary

  type options = {
    support : Abi.layer option,
    evalSupport : Abi.layer option,
    optOptions : O.options,
    importedFuns : imported_fun list,
    entry : entry_mode,
    initRuntime : bool
  }

  val defaultOptions : options = {
    support = NONE,
    evalSupport = NONE,
    optOptions = O.defaultOptions,
    importedFuns = [],
    entry = EntryRun,
    initRuntime = true
  }

  type fun_export_raw = {
    name : C.fun_name,
    exportName : string,
    arity : int option,
    touchesMV : bool,
    stamp : int
  }

  type lowered = {
    mid : Mid.program,
    imports : (int * Link.key * Mid.scheme * bool) list,
    exports : (int * string) list,
    funExports : {
      name : C.fun_name,
      exportName : string,
      arity : int option,
      touchesMV : bool
    } list,
    evalReachable : bool,
    clTypes : cl_types
  }

  type unit_options = {
    identity : string,
    lower : options
  }

  val joinRecLoops : bool ref = ref true

  (* ---- Built-in Mid types and target integer bounds (via MidBuilder) ---- *)

  val realTy = MidBuilder.realTy
  val intinfTy = MidBuilder.intinfTy
  val arrayTy = MidBuilder.arrayTy
  val vectorTy = MidBuilder.vectorTy
  val wordTy = Ty.con (#stamp Types.wordTycon, #name Types.wordTycon, [])
  val charTy = Ty.con (#stamp Types.charTycon, #name Types.charTycon, [])
  val dimsTy = Ty.list Ty.int
  val fixMin = MidBuilder.fixMin
  val fixMax = MidBuilder.fixMax
  val addSafeMin = MidBuilder.addSafeMin
  val addSafeMax = MidBuilder.addSafeMax
  val mulSafeMin = MidBuilder.mulSafeMin
  val mulSafeMax = MidBuilder.mulSafeMax
  val fitsFixnum = MidBuilder.fitsFixnum
  val exportNumber = MidBuilder.exportNumber

  (* ---- Mid AST builder helpers (via MidBuilder) ---- *)

  val fresh = MidBuilder.fresh
  val aVar = MidBuilder.aVar
  val aGlob = MidBuilder.aGlob
  val cInt = MidBuilder.cInt
  val cIntInf = MidBuilder.cIntInf
  val cBool = MidBuilder.cBool
  val cStr = MidBuilder.cStr
  val let1 = MidBuilder.let1
  val letU = MidBuilder.letU
  val prim1 = MidBuilder.prim1
  val prim2 = MidBuilder.prim2
  val prim3 = MidBuilder.prim3
  val emitVector = MidBuilder.emitVector
  val formatFiniteReal = MidBuilder.formatFiniteRealExact
  fun emitReal (r : real, k : M.atom -> M.exp) : M.exp =
    MidBuilder.emitRealWith MidBuilder.formatFiniteRealExact (r, k)

  (* ---- Lowering environment and context ---- *)

  datatype loop_kind =
      LKVal
    | LKInt
    | LKReal

  type loop_var_spec = {
    clVar : int,
    cell : M.atom,
    kind : loop_kind,
    cur : M.atom
  }

  type active_loop = {
    tbId : int,
    depth : int,
    jLoop : int,
    nSegs : int,
    vars : loop_var_spec list
  }

  datatype block_target =
      LocalBlock of {
        joinLabel : int,
        wantsMV : bool,
        loopDepth : int,
        enclosingLoops : active_loop list
      }
    | EscapingBlock of {
        tokenVar : int,
        aliveVar : int,
        name : string,
        wantsMV : bool
      }

  datatype tagbody_target =
      LocalTagbody of {
        segFuns : int Vector.vector,
        wantsReturn : int option,
        joinRec : {
          jLoop : int,
          depth : int
        } option
      }
    | EscapingTagbody of {
        tokenVar : int,
        aliveVar : int,
        segIndex : int IntMap.map
      }

  datatype var_binding =
      VBAtom of M.atom
    | VBCell of M.atom
    | VBLoopCell of {
        cell : M.atom,
        kind : loop_kind,
        cur : M.atom
      }
    | VBKnownFun of {
        stamp : int,
        arity : int option,
        isComplex : bool,
        touchesMV : bool,
        isGlobal : bool,
        funBox : M.atom option,
        funCell : M.atom option
      }

  datatype let_rhs =
      LeftAtom of M.atom
    | LeftLam of C.cl_lam

  type env = {
    vars : var_binding IntMap.map,
    blocks : block_target IntMap.map,
    tagbodies : tagbody_target IntMap.map,
    goTargets : (int * int) IntMap.map,
    knownTags : int IntMap.map,
    inHandleDepth : int,
    insideFun : bool,
    activeLoops : active_loop list
  }

  val emptyEnv : env = {
    vars = IntMap.empty,
    blocks = IntMap.empty,
    tagbodies = IntMap.empty,
    goTargets = IntMap.empty,
    knownTags = IntMap.empty,
    inHandleDepth = 0,
    insideFun = false,
    activeLoops = []
  }

  fun bindVar (e : env, v : int, b : var_binding) : env =
    {vars = IntMap.insert (#vars e, v, b),
     blocks = #blocks e,
     tagbodies = #tagbodies e,
     goTargets = #goTargets e,
     knownTags = #knownTags e,
     inHandleDepth = #inHandleDepth e,
     insideFun = #insideFun e,
     activeLoops = #activeLoops e}

  fun bindBlock (e : env, id : int, bt : block_target) : env =
    {vars = #vars e,
     blocks = IntMap.insert (#blocks e, id, bt),
     tagbodies = #tagbodies e,
     goTargets = #goTargets e,
     knownTags = #knownTags e,
     inHandleDepth = #inHandleDepth e,
     insideFun = #insideFun e,
     activeLoops = #activeLoops e}

  fun bindTagbody (e : env, tbId : int, tt : tagbody_target, tags : (int * int) list) : env =
    let
      val gm' =
        List.foldl (fn ((tagId, segIdx), m) =>
          IntMap.insert (m, tagId, (tbId, segIdx))) (#goTargets e) tags
    in
      {vars = #vars e,
       blocks = #blocks e,
       tagbodies = IntMap.insert (#tagbodies e, tbId, tt),
       goTargets = gm',
       knownTags = #knownTags e,
       inHandleDepth = #inHandleDepth e,
       insideFun = #insideFun e,
       activeLoops = #activeLoops e}
    end

  fun noteTag (e : env, a : M.atom, tag : int) : env =
    case a of
      M.Var (v, _) =>
        {vars = #vars e,
         blocks = #blocks e,
         tagbodies = #tagbodies e,
         goTargets = #goTargets e,
         knownTags = IntMap.insert (#knownTags e, v, tag),
         inHandleDepth = #inHandleDepth e,
         insideFun = #insideFun e,
         activeLoops = #activeLoops e}
    | _ => e

  fun clearKnownTags (e : env) : env =
    {vars = #vars e,
     blocks = #blocks e,
     tagbodies = #tagbodies e,
     goTargets = #goTargets e,
     knownTags = IntMap.empty,
     inHandleDepth = #inHandleDepth e,
     insideFun = #insideFun e,
     activeLoops = #activeLoops e}

  fun incHandleDepth (e : env) : env =
    {vars = #vars e,
     blocks = #blocks e,
     tagbodies = #tagbodies e,
     goTargets = #goTargets e,
     knownTags = #knownTags e,
     inHandleDepth = #inHandleDepth e + 1,
     insideFun = #insideFun e,
     activeLoops = #activeLoops e}

  fun enterFunEnv (e : env) : env =
    {vars = IntMap.map (fn VBLoopCell {cell, ...} => VBCell cell | b => b) (#vars e),
     blocks = #blocks e,
     tagbodies = #tagbodies e,
     goTargets = #goTargets e,
     knownTags = IntMap.empty,
     inHandleDepth = 0,
     insideFun = true,
     activeLoops = []}

  type imported_fun_entry = {
    stamp : int,
    arity : int option,
    touchesMV : bool
  }

  type ctx = {
    st : cl_types,
    arrSt : Abi.cl_array_types,
    support : Abi.layer,
    impReg : MidBuilder.import_registry,
    valDefs : M.def list ref,
    symCache : int StringMap.map ref,
    strCache : int StringMap.map ref,
    symValRefCache : int StringMap.map ref,
    funGuardCache : int StringMap.map ref,
    fixCache : int StringMap.map ref,
    gNil : int,
    gUnbound : int,
    gT : int,
    gSetfSym : int,
    gStructMarker : int,
    mvCountRefGlobal : int option ref,
    mvBufGlobal : int option ref,
    ltvGlobals : int IntMap.map,
    optRes : O.opt_result,
    capturedVars : IntSet.set,
    evalReachable : bool,
    topFuns : M.fundef list ref,
    topFunExports : fun_export_raw list ref,
    exportedNames : StringSet.set ref,
    importedFuns : imported_fun_entry StringMap.map,
    sameUnitFuns : (imported_fun_entry * int) StringMap.map,
    sameUnitDefined : StringSet.set ref
  }

  fun knownTagOf (cx : ctx, env : env, a : M.atom) : int option =
    case a of
      M.Var (v, _) => IntMap.find (#knownTags env, v)
    | M.Global (g, _) =>
        if g = #gNil cx then SOME Abi.tagValNil
        else NONE
    | _ => NONE

  fun emitCase (cx : ctx, env : env, scrut : M.atom, arms : (int * M.exp) list, defOpt : M.exp option) : M.exp =
    case knownTagOf (cx, env, scrut) of
      SOME t =>
        (case List.find (fn (tag, _) => tag = t) arms of
           SOME (_, e) => e
         | NONE =>
             (case defOpt of
                SOME d => d
              | NONE => M.Case (scrut, arms, defOpt)))
    | NONE => M.Case (scrut, arms, defOpt)

  fun funNameKey (C.FunSym sr) = "sym:" ^ C.symRefToString sr
    | funNameKey (C.FunSetf sr) = "setf:" ^ C.symRefToString sr

  fun registerImport (cx : ctx, key : Link.key, paramTys : Ty.ty list, resTy : Ty.ty, isFun : bool) : int =
    MidBuilder.registerImport (#impReg cx, key, paramTys, resTy, isFun)

  fun supportSym (cx : ctx, name : string, argTy : Ty.ty, resTy : Ty.ty) : int =
    MidBuilder.supportSym {
      reg = #impReg cx,
      layer = #support cx,
      name = name,
      argTy = argTy,
      resTy = resTy,
      isFun = false,
      onMissing = fn msg => LowerError msg
    }

  (* ClSupport imports *)
  fun rtInit cx = supportSym (cx, "ClSupport.rt_init", Ty.unit, Ty.unit)
  fun rtMvCountRef cx = supportSym (cx, "ClSupport.rt_mv_count_ref", Ty.unit, Ty.refTy Ty.int)
  fun rtMvBuf cx = supportSym (cx, "ClSupport.rt_mv_buf", Ty.unit, arrayTy (#clTy (#st cx)))
  fun rtValuesVec cx = supportSym (cx, "ClSupport.rt_values_vec", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtMvCapture cx = supportSym (cx, "ClSupport.rt_mv_capture", #clTy (#st cx), #clTy (#st cx))
  fun rtMvSave cx = supportSym (cx, "ClSupport.rt_mv_save", #clTy (#st cx), #clTy (#st cx))
  fun rtMvRestore cx = supportSym (cx, "ClSupport.rt_mv_restore", #clTy (#st cx), #clTy (#st cx))
  fun rtInternCl cx = supportSym (cx, "ClSupport.rt_intern_cl", Ty.string, #clTy (#st cx))
  fun rtInternKw cx = supportSym (cx, "ClSupport.rt_intern_kw", Ty.string, #clTy (#st cx))
  fun rtInternIn cx = supportSym (cx, "ClSupport.rt_intern_in", vectorTy Ty.string, #clTy (#st cx))
  fun rtMakeUninterned cx = supportSym (cx, "ClSupport.rt_make_uninterned", Ty.string, #clTy (#st cx))
  fun rtSymValRef cx = supportSym (cx, "ClSupport.rt_sym_val_ref", #clTy (#st cx), Ty.refTy (#clTy (#st cx)))
  fun rtSymVal cx = supportSym (cx, "ClSupport.rt_sym_val", #clTy (#st cx), #clTy (#st cx))
  fun rtSetSymVal cx = supportSym (cx, "ClSupport.rt_set_sym_val", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtSymFun cx = supportSym (cx, "ClSupport.rt_sym_fun", #clTy (#st cx), #clTy (#st cx))
  fun rtSetSymFun cx = supportSym (cx, "ClSupport.rt_set_sym_fun", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtSymSetfFun cx = supportSym (cx, "ClSupport.rt_sym_setf_fun", #clTy (#st cx), #clTy (#st cx))
  fun rtSetSymSetfFun cx = supportSym (cx, "ClSupport.rt_set_sym_setf_fun", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtFunGuardRef cx = supportSym (cx, "ClSupport.rt_fun_guard_ref", #clTy (#st cx), Ty.refTy Ty.bool)
  fun rtSetfFunGuardRef cx = supportSym (cx, "ClSupport.rt_setf_fun_guard_ref", #clTy (#st cx), Ty.refTy Ty.bool)
  fun rtSpecMark cx = supportSym (cx, "ClSupport.rt_spec_mark", Ty.unit, Ty.int)
  fun rtSpecPush cx = supportSym (cx, "ClSupport.rt_spec_push", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtSpecUnwind cx = supportSym (cx, "ClSupport.rt_spec_unwind", Ty.int, Ty.unit)
  fun rtProgv cx = supportSym (cx, "ClSupport.rt_progv", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtFreshToken cx = supportSym (cx, "ClSupport.rt_fresh_token", Ty.unit, Ty.int)
  fun rtMakeExitExn cx = supportSym (cx, "ClSupport.rt_make_exit_exn", vectorTy (#clTy (#st cx)), Ty.exn)
  fun rtExnIsExit cx = supportSym (cx, "ClSupport.rt_exn_is_exit", Ty.exn, Ty.int)
  fun rtExnExitVal cx = supportSym (cx, "ClSupport.rt_exn_exit_val", Ty.exn, #clTy (#st cx))
  fun rtRaiseExpiredExit cx = supportSym (cx, "ClSupport.rt_raise_expired_exit", Ty.string, #clTy (#st cx))
  fun rtCatchPush cx = supportSym (cx, "ClSupport.rt_catch_push", #clTy (#st cx), Ty.int)
  fun rtCatchPop cx = supportSym (cx, "ClSupport.rt_catch_pop", Ty.int, Ty.unit)
  fun rtMakeThrowExn cx = supportSym (cx, "ClSupport.rt_make_throw_exn", vectorTy (#clTy (#st cx)), Ty.exn)
  fun rtExnIsThrow cx = supportSym (cx, "ClSupport.rt_exn_is_throw", Ty.exn, Ty.int)
  fun rtExnThrowVal cx = supportSym (cx, "ClSupport.rt_exn_throw_val", Ty.exn, #clTy (#st cx))
  fun rtHandlerBind cx = supportSym (cx, "ClSupport.rt_handler_bind", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtRestartBind cx = supportSym (cx, "ClSupport.rt_restart_bind", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtFuncall cx = supportSym (cx, "ClSupport.rt_funcall", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtApply cx = supportSym (cx, "ClSupport.rt_apply", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtPrimCall cx = supportSym (cx, "ClSupport.rt_prim_call", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtMakeBignum cx = supportSym (cx, "ClSupport.rt_make_bignum", Ty.string, #clTy (#st cx))
  fun rtMakeRat cx = supportSym (cx, "ClSupport.rt_make_rat", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtMakeComplex cx = supportSym (cx, "ClSupport.rt_make_complex", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtMakeString cx = supportSym (cx, "ClSupport.rt_make_string", Ty.string, #clTy (#st cx))
  fun rtMakeBitvec cx = supportSym (cx, "ClSupport.rt_make_bitvec", vectorTy Ty.bool, #clTy (#st cx))
  fun rtParseNamestring cx = supportSym (cx, "ClSupport.rt_parse_namestring", Ty.string, #clTy (#st cx))
  fun rtEq cx = supportSym (cx, "ClSupport.rt_eq", vectorTy (#clTy (#st cx)), Ty.bool)
  fun rtEql cx = supportSym (cx, "ClSupport.rt_eql", vectorTy (#clTy (#st cx)), Ty.bool)
  fun rtEqual cx = supportSym (cx, "ClSupport.rt_equal", vectorTy (#clTy (#st cx)), Ty.bool)
  fun rtEqualp cx = supportSym (cx, "ClSupport.rt_equalp", vectorTy (#clTy (#st cx)), Ty.bool)
  fun rtNumAdd cx = supportSym (cx, "ClSupport.rt_num_add", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtNumSub cx = supportSym (cx, "ClSupport.rt_num_sub", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtNumMul cx = supportSym (cx, "ClSupport.rt_num_mul", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtNumDiv cx = supportSym (cx, "ClSupport.rt_num_div", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtNumEq cx = supportSym (cx, "ClSupport.rt_num_eq", vectorTy (#clTy (#st cx)), Ty.bool)
  fun rtNumLt cx = supportSym (cx, "ClSupport.rt_num_lt", vectorTy (#clTy (#st cx)), Ty.bool)
  fun rtNumGt cx = supportSym (cx, "ClSupport.rt_num_gt", vectorTy (#clTy (#st cx)), Ty.bool)
  fun rtNumLe cx = supportSym (cx, "ClSupport.rt_num_le", vectorTy (#clTy (#st cx)), Ty.bool)
  fun rtNumGe cx = supportSym (cx, "ClSupport.rt_num_ge", vectorTy (#clTy (#st cx)), Ty.bool)
  fun rtPrintVal cx = supportSym (cx, "ClSupport.rt_print_val", #clTy (#st cx), #clTy (#st cx))
  fun rtFlushStreams cx = supportSym (cx, "ClSupport.rt_flush_streams", Ty.unit, Ty.unit)
  fun rtRegisterSubsys cx = supportSym (cx, "ClSupport.rt_register_subsys", vectorTy (#clTy (#st cx)), #clTy (#st cx))
  fun rtEnsureSubsystems cx = supportSym (cx, "ClSupport.rt_ensure_subsystems", Ty.int, Ty.unit)
  fun rtEnsureAllSubsystems cx = supportSym (cx, "ClSupport.rt_ensure_all_subsystems", Ty.unit, Ty.unit)
  fun rtClosPicIdRef cx = supportSym (cx, "ClSupport.rt_clos_pic_id_ref", Ty.unit, Ty.refTy Ty.int)
  fun rtClosArg1Ref cx = supportSym (cx, "ClSupport.rt_clos_arg1_ref", Ty.unit, Ty.refTy (#clTy (#st cx)))
  fun rtClosPic4_1 cx = supportSym (cx, "ClSupport.rt_clos_pic4_1", #clTy (#st cx), #clTy (#st cx))
  fun rtClosPic4_2 cx = supportSym (cx, "ClSupport.rt_clos_pic4_2", #clTy (#st cx), #clTy (#st cx))
  fun rtClosSlots cx = supportSym (cx, "ClSupport.rt_clos_slots", #clTy (#st cx), arrayTy (#clTy (#st cx)))
  fun rtClosEnsureCurrent cx = supportSym (cx, "ClSupport.rt_clos_ensure_current", #clTy (#st cx), Ty.int)
  fun rtClosInstanceClass cx = supportSym (cx, "ClSupport.rt_clos_instance_class", #clTy (#st cx), #clTy (#st cx))
  fun rtClosFuncallableFn cx = supportSym (cx, "ClSupport.rt_clos_funcallable_fn", #clTy (#st cx), #clTy (#st cx))

  fun computeStaticSubsysMask (prog : C.program) : int =
    let
      val maskRef = ref 0w0
      fun setBit b = maskRef := Word.orb (!maskRef, Word.<< (0w1, Word.fromInt b))
      fun checkSym ({pkg, name} : C.sym_ref) : unit =
        case pkg of
          SOME "RLISP-CLOS" => setBit 2
        | SOME "RLISP-CONDITIONS" => setBit 3
        | SOME "XP" => setBit 4
        | SOME "RLISP-MOP" => setBit 6
        | SOME "MOP" => setBit 6
        | SOME "CLOSER-MOP" => setBit 6
        | SOME "SB-MOP" => setBit 6
        | SOME "RLISP-GRAY" => setBit 7
        | SOME "GRAY-STREAMS" => setBit 7
        | SOME "GRAY" => setBit 7
        | SOME "TRIVIAL-GRAY-STREAMS" => setBit 7
        | SOME "RLISP-SEQUENCE" => setBit 8
        | SOME "RLISP-SEQUENCE-IMPL" => setBit 8
        | SOME "SEQUENCE" => setBit 8
        | SOME "TRIVIAL-EXTENSIBLE-SEQUENCES" => setBit 8
        | SOME "ORG.SHIRAKUMO.TRIVIAL-EXTENSIBLE-SEQUENCES" => setBit 8
        | SOME "COMMON-LISP" =>
            (case name of
               "GET-SETF-EXPANSION" => setBit 0 | "GET-SETF-METHOD" => setBit 0
             | "DEFINE-SETF-EXPANDER" => setBit 0 | "DEFSETF" => setBit 0
             | "PATHNAME" => setBit 1 | "PARSE-NAMESTRING" => setBit 1
             | "MERGE-PATHNAMES" => setBit 1 | "MAKE-PATHNAME" => setBit 1
             | "NAMESTRING" => setBit 1 | "FILE-NAMESTRING" => setBit 1
             | "DIRECTORY-NAMESTRING" => setBit 1 | "HOST-NAMESTRING" => setBit 1
             | "ENOUGH-NAMESTRING" => setBit 1 | "TRUENAME" => setBit 1
             | "PROBE-FILE" => setBit 1 | "DIRECTORY" => setBit 1
             | "ENSURE-DIRECTORIES-EXIST" => setBit 1 | "USER-HOMEDIR-PATHNAME" => setBit 1
             | "WILD-PATHNAME-P" => setBit 1 | "PATHNAME-MATCH-P" => setBit 1
             | "TRANSLATE-PATHNAME" => setBit 1 | "LOGICAL-PATHNAME" => setBit 1
             | "LOGICAL-PATHNAME-TRANSLATIONS" => setBit 1 | "TRANSLATE-LOGICAL-PATHNAME" => setBit 1
             | "LOAD-LOGICAL-PATHNAME-TRANSLATIONS" => setBit 1
             | "*DEFAULT-PATHNAME-DEFAULTS*" => setBit 1
             | "OPEN" => setBit 1 | "WITH-OPEN-FILE" => setBit 1
             | "DELETE-FILE" => setBit 1 | "RENAME-FILE" => setBit 1
             | "FILE-AUTHOR" => setBit 1 | "FILE-WRITE-DATE" => setBit 1
             | "DEFCLASS" => setBit 2 | "DEFGENERIC" => setBit 2 | "DEFMETHOD" => setBit 2
             | "MAKE-INSTANCE" => setBit 2 | "FIND-CLASS" => setBit 2
             | "CLASS-OF" => setBit 2 | "CLASS-NAME" => setBit 2
             | "ALLOCATE-INSTANCE" => setBit 2 | "INITIALIZE-INSTANCE" => setBit 2
             | "REINITIALIZE-INSTANCE" => setBit 2 | "SHARED-INITIALIZE" => setBit 2
             | "CHANGE-CLASS" => setBit 2 | "SLOT-VALUE" => setBit 2
             | "SLOT-BOUNDP" => setBit 2 | "SLOT-MAKUNBOUND" => setBit 2
             | "SLOT-EXISTS-P" => setBit 2 | "SLOT-MISSING" => setBit 2
             | "SLOT-UNBOUND" => setBit 2 | "ENSURE-GENERIC-FUNCTION" => setBit 2
             | "ADD-METHOD" => setBit 2 | "REMOVE-METHOD" => setBit 2
             | "FIND-METHOD" => setBit 2 | "COMPUTE-APPLICABLE-METHODS" => setBit 2
             | "METHOD-QUALIFIERS" => setBit 2 | "FUNCTION-KEYWORDS" => setBit 2
             | "MAKE-INSTANCES-OBSOLETE" => setBit 2
             | "UPDATE-INSTANCE-FOR-REDEFINED-CLASS" => setBit 2
             | "UPDATE-INSTANCE-FOR-DIFFERENT-CLASS" => setBit 2
             | "MAKE-LOAD-FORM" => setBit 2 | "MAKE-LOAD-FORM-SAVING-SLOTS" => setBit 2
             | "PRINT-OBJECT" => setBit 2 | "DESCRIBE-OBJECT" => setBit 2
             | "NO-APPLICABLE-METHOD" => setBit 2 | "NO-NEXT-METHOD" => setBit 2
             | "NEXT-METHOD-P" => setBit 2 | "CALL-NEXT-METHOD" => setBit 2
             | "DEFINE-METHOD-COMBINATION" => setBit 2 | "STANDARD-CLASS" => setBit 2
             | "STANDARD-OBJECT" => setBit 2 | "STANDARD-GENERIC-FUNCTION" => setBit 2
             | "STANDARD-METHOD" => setBit 2 | "STRUCTURE-CLASS" => setBit 2
             | "BUILT-IN-CLASS" => setBit 2
             | "ERROR" => setBit 3 | "CERROR" => setBit 3 | "SIGNAL" => setBit 3
             | "WARN" => setBit 3 | "BREAK" => setBit 3 | "INVOKE-DEBUGGER" => setBit 3
             | "MAKE-CONDITION" => setBit 3 | "DEFINE-CONDITION" => setBit 3
             | "HANDLER-BIND" => setBit 3 | "HANDLER-CASE" => setBit 3
             | "IGNORE-ERRORS" => setBit 3 | "RESTART-BIND" => setBit 3
             | "RESTART-CASE" => setBit 3 | "WITH-SIMPLE-RESTART" => setBit 3
             | "WITH-CONDITION-RESTARTS" => setBit 3 | "FIND-RESTART" => setBit 3
             | "COMPUTE-RESTARTS" => setBit 3 | "INVOKE-RESTART" => setBit 3
             | "INVOKE-RESTART-INTERACTIVELY" => setBit 3 | "RESTART-NAME" => setBit 3
             | "ABORT" => setBit 3 | "CONTINUE" => setBit 3 | "MUFFLE-WARNING" => setBit 3
             | "STORE-VALUE" => setBit 3 | "USE-VALUE" => setBit 3
             | "CONDITION" => setBit 3 | "SIMPLE-CONDITION" => setBit 3
             | "SERIOUS-CONDITION" => setBit 3 | "WARNING" => setBit 3
             | "STYLE-WARNING" => setBit 3 | "SIMPLE-WARNING" => setBit 3
             | "SIMPLE-ERROR" => setBit 3 | "TYPE-ERROR" => setBit 3
             | "PROGRAM-ERROR" => setBit 3 | "CONTROL-ERROR" => setBit 3
             | "CELL-ERROR" => setBit 3 | "UNBOUND-VARIABLE" => setBit 3
             | "UNDEFINED-FUNCTION" => setBit 3 | "UNBOUND-SLOT" => setBit 3
             | "PACKAGE-ERROR" => setBit 3 | "STREAM-ERROR" => setBit 3
             | "END-OF-FILE" => setBit 3 | "FILE-ERROR" => setBit 3
             | "PARSE-ERROR" => setBit 3 | "READER-ERROR" => setBit 3
             | "ARITHMETIC-ERROR" => setBit 3 | "DIVISION-BY-ZERO" => setBit 3
             | "FLOATING-POINT-OVERFLOW" => setBit 3 | "FLOATING-POINT-UNDERFLOW" => setBit 3
             | "FLOATING-POINT-INEXACT" => setBit 3 | "FLOATING-POINT-INVALID-OPERATION" => setBit 3
             | "STORAGE-CONDITION" => setBit 3 | "PRINT-NOT-READABLE" => setBit 3
             | "SIMPLE-CONDITION-FORMAT-CONTROL" => setBit 3
             | "SIMPLE-CONDITION-FORMAT-ARGUMENTS" => setBit 3
             | "TYPE-ERROR-DATUM" => setBit 3 | "TYPE-ERROR-EXPECTED-TYPE" => setBit 3
             | "CELL-ERROR-NAME" => setBit 3 | "PACKAGE-ERROR-PACKAGE" => setBit 3
             | "STREAM-ERROR-STREAM" => setBit 3 | "FILE-ERROR-PATHNAME" => setBit 3
             | "ARITHMETIC-ERROR-OPERATION" => setBit 3 | "ARITHMETIC-ERROR-OPERANDS" => setBit 3
             | "PRINT-NOT-READABLE-OBJECT" => setBit 3 | "UNBOUND-SLOT-INSTANCE" => setBit 3
             | "PPRINT" => setBit 4 | "PPRINT-LOGICAL-BLOCK" => setBit 4
             | "PPRINT-NEWLINE" => setBit 4 | "PPRINT-INDENT" => setBit 4
             | "PPRINT-TAB" => setBit 4 | "PPRINT-FILL" => setBit 4
             | "PPRINT-LINEAR" => setBit 4 | "PPRINT-TABULAR" => setBit 4
             | "PPRINT-POP" => setBit 4 | "PPRINT-EXIT-IF-LIST-EXHAUSTED" => setBit 4
             | "COPY-PPRINT-DISPATCH" => setBit 4 | "SET-PPRINT-DISPATCH" => setBit 4
             | "PPRINT-DISPATCH" => setBit 4 | "*PRINT-PPRINT-DISPATCH*" => setBit 4
             | "*PRINT-PRETTY*" => setBit 4 | "*PRINT-RIGHT-MARGIN*" => setBit 4
             | "*PRINT-MISER-WIDTH*" => setBit 4 | "WRITE" => setBit 4
             | "WRITE-TO-STRING" => setBit 4
             | "FORMAT" => setBit 5 | "FORMATTER" => setBit 5
             | "%FMT-ENGLISH-INT" => setBit 5 | "%FMT-RUN-OPS" => setBit 5
             | "%FMT-PARSE-CACHED" => setBit 5
             | _ => ())
        | _ => ()
      fun checkFunName (C.FunSym sr) = checkSym sr
        | checkFunName (C.FunSetf sr) = checkSym sr
      fun goDatum (d : C.const_datum) : unit =
        case d of
          C.CSym sr => checkSym sr
        | C.CCons (a, b) => (goDatum a; goDatum b)
        | C.CComp (a, b) => (goDatum a; goDatum b)
        | C.CVec v => Vector.app goDatum v
        | C.CPath _ => setBit 1
        | C.CGraph {nodes, ...} =>
            Vector.app (fn C.GAtom d' => goDatum d' | _ => ()) nodes
        | _ => ()
      fun goLam ({spec, body, ...} : C.cl_lam) : unit = (
        List.app (fn {init, ...} => go init) (#opt spec);
        List.app (fn {init, ...} => go init) (#key spec);
        List.app (fn {init, ...} => go init) (#aux spec);
        go body
      )
      and go (exp : C.cl_exp) : unit =
        case exp of
          C.Lit d => goDatum d
        | C.LexRef _ => ()
        | C.LexSet (_, r) => go r
        | C.SpecRef sr => checkSym sr
        | C.SpecSet (sr, r) => (checkSym sr; go r)
        | C.SpecBind (bs, b) => (List.app (fn (sr, r) => (checkSym sr; go r)) bs; go b)
        | C.Progv (s, v, b) => (go s; go v; go b)
        | C.FunRef fnm => checkFunName fnm
        | C.Lam lam => goLam lam
        | C.App (f, args, _) => (go f; List.app go args)
        | C.MVCall (f, args, _) => (go f; List.app go args)
        | C.MVProg1 (fst, rest) => (go fst; List.app go rest)
        | C.Values es => List.app go es
        | C.If (c, t, f) => (go c; go t; go f)
        | C.Progn es => List.app go es
        | C.Let (bs, b) => (List.app (go o #2) bs; go b)
        | C.Labels (bs, b) => (List.app (goLam o #2) bs; go b)
        | C.Block {body, ...} => go body
        | C.ReturnFrom {value, ...} => go value
        | C.Tagbody {entry, segments, ...} => (go entry; List.app (go o #3) segments)
        | C.Go _ => ()
        | C.Catch (t, b, _) => (go t; go b)
        | C.Throw (t, v, _) => (go t; go v)
        | C.UnwindProtect (p, c, _) => (go p; go c)
        | C.LoadTimeValue {form, ...} => go form
        | C.PrimOp (nm, args, _) => (
            (case nm of
               "$handler-bind" => setBit 3
             | "$restart-bind" => setBit 3
             | "$with-condition-restarts" => setBit 3
             | "$compute-restarts" => setBit 3
             | "$find-restart" => setBit 3
             | "$invoke-restart" => setBit 3
             | "$invoke-debugger" => setBit 3
             | "$make-condition" => setBit 3
             | "format" => setBit 5
             | _ => ());
            List.app go args
          )
      val () = go (#init prog)
      val w0 = !maskRef
      val w1 = if Word.andb (w0, 0w8) <> 0w0 then Word.orb (w0, 0w4) else w0
      val w2 = if Word.andb (w1, 0w64) <> 0w0 then Word.orb (w1, 0w12) else w1
      val w3 = if Word.andb (w2, 0w128) <> 0w0 then Word.orb (w2, 0w92) else w2
      val w4 = if Word.andb (w3, 0w256) <> 0w0 then Word.orb (w3, 0w76) else w3
    in
      Word.toInt w4
    end

  fun addValDef (cx : ctx, ty : Ty.ty, exp : M.exp) : int =
    let val g = fresh () in
      #valDefs cx := M.Val (g, ([], ty), exp) :: !(#valDefs cx);
      g
    end

  fun getMvCountRef (cx : ctx) : int =
    case !(#mvCountRefGlobal cx) of
      SOME g => g
    | NONE =>
        let val g = fresh () in
          #mvCountRefGlobal cx := SOME g;
          g
        end

  fun getMvBuf (cx : ctx) : int =
    case !(#mvBufGlobal cx) of
      SOME g => g
    | NONE =>
        let val g = fresh () in
          #mvBufGlobal cx := SOME g;
          g
        end

  fun emitSetMvCount1 (cx : ctx, rest : M.exp) : M.exp =
    let val gRef = getMvCountRef cx in
      letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob gRef, cInt 1), rest)
    end

  fun immStrAtom (cx : ctx, s : string) : M.atom =
    case StringMap.find (!(#strCache cx), s) of
      SOME g => aGlob g
    | NONE =>
        let
          val fnStr = rtMakeString cx
          val g = addValDef (cx, #clTy (#st cx), M.Return (M.App (aGlob fnStr, [cStr s])))
        in
          #strCache cx := StringMap.insert (!(#strCache cx), s, g);
          aGlob g
        end

  fun symRefKey ({pkg, name} : C.sym_ref) : string option =
    case pkg of
      NONE => NONE
    | SOME p => SOME (p ^ "\000" ^ name)

  fun internSymRef (cx : ctx, {pkg, name} : C.sym_ref) : M.atom =
    case pkg of
      SOME "COMMON-LISP" =>
        if name = "NIL" then aGlob (#gNil cx)
        else
          let val key = "COMMON-LISP\000" ^ name in
            case StringMap.find (!(#symCache cx), key) of
              SOME g => aGlob g
            | NONE =>
                let
                  val fnSym = rtInternCl cx
                  val g = addValDef (cx, #clTy (#st cx), M.Return (M.App (aGlob fnSym, [cStr name])))
                in
                  #symCache cx := StringMap.insert (!(#symCache cx), key, g);
                  aGlob g
                end
          end
    | SOME "KEYWORD" =>
        let val key = "KEYWORD\000" ^ name in
          case StringMap.find (!(#symCache cx), key) of
            SOME g => aGlob g
          | NONE =>
              let
                val fnSym = rtInternKw cx
                val g = addValDef (cx, #clTy (#st cx), M.Return (M.App (aGlob fnSym, [cStr name])))
              in
                #symCache cx := StringMap.insert (!(#symCache cx), key, g);
                aGlob g
              end
        end
    | SOME p =>
        let val key = p ^ "\000" ^ name in
          case StringMap.find (!(#symCache cx), key) of
            SOME g => aGlob g
          | NONE =>
              let
                val fnSym = rtInternIn cx
                val g = addValDef (cx, #clTy (#st cx),
                  emitVector (Ty.string, cStr "", [cStr p, cStr name], fn vec =>
                    M.Return (M.App (aGlob fnSym, [vec]))))
              in
                #symCache cx := StringMap.insert (!(#symCache cx), key, g);
                aGlob g
              end
        end
    | NONE =>
        let
          val fnSym = rtMakeUninterned cx
          val g = addValDef (cx, #clTy (#st cx), M.Return (M.App (aGlob fnSym, [cStr name])))
        in
          aGlob g
        end

  fun symValRefGlobal (cx : ctx, sr : C.sym_ref) : int =
    case symRefKey sr of
      SOME key =>
        (case StringMap.find (!(#symValRefCache cx), key) of
           SOME g => g
         | NONE =>
             let
               val symAtom = internSymRef (cx, sr)
               val fnRef = rtSymValRef cx
               val g = addValDef (cx, Ty.refTy (#clTy (#st cx)),
                 M.Return (M.App (aGlob fnRef, [symAtom])))
             in
               #symValRefCache cx := StringMap.insert (!(#symValRefCache cx), key, g);
               g
             end)
    | NONE =>
        let
          val symAtom = internSymRef (cx, sr)
          val fnRef = rtSymValRef cx
        in
          addValDef (cx, Ty.refTy (#clTy (#st cx)), M.Return (M.App (aGlob fnRef, [symAtom])))
        end

  fun funNameIsInterned (C.FunSym {pkg = SOME _, ...}) = true
    | funNameIsInterned (C.FunSetf {pkg = SOME _, ...}) = true
    | funNameIsInterned _ = false

  fun funGuardGlobal (cx : ctx, fnName : C.fun_name) : int =
    let val key = funNameKey fnName in
      case StringMap.find (!(#funGuardCache cx), key) of
        SOME g => g
      | NONE =>
          let
            val (sr, fnRef) =
              case fnName of
                C.FunSym s => (s, rtFunGuardRef cx)
              | C.FunSetf s => (s, rtSetfFunGuardRef cx)
            val symAtom = internSymRef (cx, sr)
            val g = addValDef (cx, Ty.refTy Ty.bool, M.Return (M.App (aGlob fnRef, [symAtom])))
          in
            #funGuardCache cx := StringMap.insert (!(#funGuardCache cx), key, g);
            g
          end
    end

  fun hoistFixAtom (cx : ctx, z : IntInf.int) : M.atom =
    if fitsFixnum z then
      let val ks = IntInf.toString z in
        case StringMap.find (!(#fixCache cx), ks) of
          SOME g => aGlob g
        | NONE =>
            let
              val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
              val g = addValDef (cx, clTy, M.Return (M.Con (Abi.tagValFixnum, clTy, cIntInf z)))
            in
              #fixCache cx := StringMap.insert (!(#fixCache cx), ks, g);
              aGlob g
            end
      end
    else
      let
        val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
        val g = addValDef (cx, clTy,
          M.Return (M.App (aGlob (rtMakeBignum cx), [cStr (IntInf.toString z)])))
      in
        aGlob g
      end

  fun hoistConstAtom (cx : ctx, d : C.const_datum) : M.atom =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val refClTy = Ty.refTy clTy
      val tupleRefTy = Ty.tuple [refClTy, refClTy]

      fun emitConsStep (ca : M.atom, cd : M.atom, k : M.atom -> M.exp) : M.exp =
        let1 (refClTy, prim1 ("ref_new", clTy, refClTy, ca), fn ra =>
          let1 (refClTy, prim1 ("ref_new", clTy, refClTy, cd), fn rd =>
            let1 (tupleRefTy, M.Tuple [ra, rd], fn tup =>
              let1 (clTy, M.Con (Abi.tagValCons, clTy, tup), k))))

      fun buildDatum (d' : C.const_datum) : M.atom =
        case d' of
          C.CNil => aGlob (#gNil cx)
        | C.CT => aGlob (#gT cx)
        | C.CFix z => hoistFixAtom (cx, z)
        | C.CRat (n, den) =>
            let
              val gN = hoistFixAtom (cx, n)
              val gD = hoistFixAtom (cx, den)
              val g = addValDef (cx, clTy,
                emitVector (clTy, aGlob (#gNil cx), [gN, gD], fn vec =>
                  M.Return (M.App (aGlob (rtMakeRat cx), [vec]))))
            in aGlob g end
        | C.CSFloat r =>
            let
              val g = addValDef (cx, clTy,
                emitReal (r, fn rv => M.Return (M.Con (Abi.tagValSFloat, clTy, rv))))
            in aGlob g end
        | C.CDFloat r =>
            let
              val g = addValDef (cx, clTy,
                emitReal (r, fn rv => M.Return (M.Con (Abi.tagValDFloat, clTy, rv))))
            in aGlob g end
        | C.CComp (re, im) =>
            let
              val gRe = buildDatum re
              val gIm = buildDatum im
              val g = addValDef (cx, clTy,
                emitVector (clTy, aGlob (#gNil cx), [gRe, gIm], fn vec =>
                  M.Return (M.App (aGlob (rtMakeComplex cx), [vec]))))
            in aGlob g end
        | C.CChar c =>
            let
              val g = addValDef (cx, clTy, M.Return (M.Con (Abi.tagValChar, clTy, cInt c)))
            in aGlob g end
        | C.CStr s =>
            let
              val g = addValDef (cx, clTy,
                M.Return (M.App (aGlob (rtMakeString cx), [cStr s])))
            in aGlob g end
        | C.CSym sr => internSymRef (cx, sr)
        | C.CCons (ca, cd) =>
            let
              val gA = buildDatum ca
              val gD = buildDatum cd
              val g = addValDef (cx, clTy, emitConsStep (gA, gD, fn c => M.Return (M.Atom c)))
            in aGlob g end
        | C.CVec elems =>
            let
              val gElems = List.map buildDatum (Vector.foldr op:: [] elems)
              val g = addValDef (cx, clTy,
                emitVector (clTy, aGlob (#gNil cx), immStrAtom (cx, "vector") :: gElems, fn vec =>
                  M.Return (M.App (aGlob (rtPrimCall cx), [vec]))))
            in aGlob g end
        | C.CBitVec bits =>
            let
              val bAtoms = Vector.foldr (fn (b, acc) => cBool b :: acc) [] bits
              val g = addValDef (cx, clTy,
                emitVector (Ty.bool, cBool false, bAtoms, fn vec =>
                  M.Return (M.App (aGlob (rtMakeBitvec cx), [vec]))))
            in aGlob g end
        | C.CPath s =>
            let
              val g = addValDef (cx, clTy,
                M.Return (M.App (aGlob (rtParseNamestring cx), [cStr s])))
            in aGlob g end
        | C.CGraph {root, nodes} =>
            buildGraph (root, nodes)

      and buildGraph (root : int, nodes : C.graph_node vector) : M.atom =
        let
          val n = Vector.length nodes
          val nodeGlobals =
            Vector.tabulate (n, fn i =>
              case Vector.sub (nodes, i) of
                C.GAtom d' => buildDatum d'
              | C.GCons _ =>
                  aGlob (addValDef (cx, clTy,
                    emitConsStep (aGlob (#gNil cx), aGlob (#gNil cx), fn c => M.Return (M.Atom c))))
              | C.GVec kids =>
                  let
                    val lenAtom = hoistFixAtom (cx, IntInf.fromInt (Vector.length kids))
                    val g = addValDef (cx, clTy,
                      emitVector (clTy, aGlob (#gNil cx), [immStrAtom (cx, "make-array"), lenAtom], fn vec =>
                        M.Return (M.App (aGlob (rtPrimCall cx), [vec]))))
                  in aGlob g end)
          fun patch (i : int, cont : M.exp) : M.exp =
            if i >= n then cont
            else
              let val cellAtom = Vector.sub (nodeGlobals, i) in
                case Vector.sub (nodes, i) of
                  C.GAtom _ => patch (i + 1, cont)
                | C.GCons (ca, cd) =>
                    let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, cellAtom), fn tup =>
                      let1 (refClTy, M.Select (0, tup), fn ra =>
                        let1 (refClTy, M.Select (1, tup), fn rd =>
                          letU (prim2 ("ref_set", refClTy, clTy, Ty.unit, ra, Vector.sub (nodeGlobals, ca)),
                            letU (prim2 ("ref_set", refClTy, clTy, Ty.unit, rd, Vector.sub (nodeGlobals, cd)),
                              patch (i + 1, cont))))))
                | C.GVec kids =>
                    let
                      val m = Vector.length kids
                      fun fill (j : int) : M.exp =
                        if j >= m then patch (i + 1, cont)
                        else
                          let
                            val idxAtom = hoistFixAtom (cx, IntInf.fromInt j)
                            val kidAtom = Vector.sub (nodeGlobals, Vector.sub (kids, j))
                          in
                            emitVector (clTy, aGlob (#gNil cx),
                              [immStrAtom (cx, "set-svref"), cellAtom, idxAtom, kidAtom],
                              fn vec =>
                                let1 (clTy, M.App (aGlob (rtPrimCall cx), [vec]), fn _ => fill (j + 1)))
                          end
                    in
                      fill 0
                    end
              end
          val gOut = addValDef (cx, clTy, patch (0, M.Return (M.Atom (Vector.sub (nodeGlobals, root)))))
        in
          aGlob gOut
        end
    in
      buildDatum d
    end

  (* ---- Post-order LoadTimeValue collection ---- *)

  fun collectLtvPostOrder (e : C.cl_exp) : (int * C.cl_exp * bool) list =
    let
      val seen : IntSet.set ref = ref IntSet.empty
      val acc : (int * C.cl_exp * bool) list ref = ref []
      fun goLam ({spec, body, ...} : C.cl_lam) : unit = (
        List.app (fn {init, ...} => go init) (#opt spec);
        List.app (fn {init, ...} => go init) (#key spec);
        List.app (fn {init, ...} => go init) (#aux spec);
        go body
      )
      and go (exp : C.cl_exp) : unit =
        case exp of
          C.Lit _ => ()
        | C.LexRef _ => ()
        | C.LexSet (_, r) => go r
        | C.SpecRef _ => ()
        | C.SpecSet (_, r) => go r
        | C.SpecBind (bs, b) => (List.app (go o #2) bs; go b)
        | C.Progv (s, v, b) => (go s; go v; go b)
        | C.FunRef _ => ()
        | C.Lam lam => goLam lam
        | C.App (f, args, _) => (go f; List.app go args)
        | C.MVCall (f, args, _) => (go f; List.app go args)
        | C.MVProg1 (fst, rest) => (go fst; List.app go rest)
        | C.Values es => List.app go es
        | C.If (c, t, f) => (go c; go t; go f)
        | C.Progn es => List.app go es
        | C.Let (bs, b) => (List.app (go o #2) bs; go b)
        | C.Labels (bs, b) => (List.app (goLam o #2) bs; go b)
        | C.Block {body, ...} => go body
        | C.ReturnFrom {value, ...} => go value
        | C.Tagbody {entry, segments, ...} => (go entry; List.app (go o #3) segments)
        | C.Go _ => ()
        | C.Catch (t, b, _) => (go t; go b)
        | C.Throw (t, v, _) => (go t; go v)
        | C.UnwindProtect (p, c, _) => (go p; go c)
        | C.LoadTimeValue {id, form, readOnly, ...} =>
            if IntSet.member (!seen, id) then ()
            else (
              seen := IntSet.add (!seen, id);
              go form;
              acc := (id, form, readOnly) :: !acc
            )
        | C.PrimOp (_, args, _) => List.app go args
    in
      go e;
      List.rev (!acc)
    end

  (* ---- Lambda & expression queries ---- *)

  fun isSimpleFixedSpec ({opt, rest, key, allowOtherKeys, aux, ...} : C.lambda_spec) : bool =
    List.null opt andalso not (Option.isSome rest)
    andalso List.null key andalso not allowOtherKeys andalso List.null aux

  fun getLamInfo (cx : ctx, id : int) : O.lam_info =
    case IntMap.find (#lamInfo (#optRes cx), id) of
      SOME info => info
    | NONE => raise LowerError ("missing ClOpt info for lambda " ^ Int.toString id)

  fun isAssignedVar (cx : ctx, v : int) : bool =
    IntSet.member (#assignedVars (#optRes cx), v)

  fun isSingleValuePrim (nm : string) : bool =
    not (List.exists (fn p => p = nm)
           ["values", "values-list", "$values-list", "floor", "truncate", "ceiling", "round",
            "ffloor", "ftruncate", "fceiling", "fround", "gethash", "intern",
            "find-symbol", "macroexpand", "macroexpand-1", "eval", "%eval-eval",
            "%eval-compile", "%eval-compile-file", "%env-local-tz", "%clos-pic4-dispatch",
            "read", "read-from-string", "read-preserving-whitespace", "subtypep", "%prim-subtypep",
            "get-macro-character", "get-dispatch-macro-character",
            "parse-namestring", "ensure-directories-exist", "rename-file", "array-displacement",
            "decode-float", "integer-decode-float", "decode-universal-time",
            "get-decoded-time", "funcall", "$funcall", "apply", "$apply",
            "$handler-bind", "$restart-bind", "$with-condition-restarts",
            "$cerror", "$warn", "$invoke-restart", "$find-restart"])

  fun expIsSingleValue (cx : ctx, e : C.cl_exp) : bool =
    case e of
      C.Lit _ => true
    | C.LexRef _ => true
    | C.LexSet (_, r) => expIsSingleValue (cx, r)
    | C.SpecRef _ => true
    | C.SpecSet (_, r) => expIsSingleValue (cx, r)
    | C.FunRef _ => true
    | C.Lam _ => true
    | C.Tagbody _ => true
    | C.LoadTimeValue _ => true
    | C.Values [x] => expIsSingleValue (cx, x)
    | C.If (_, t, f) => expIsSingleValue (cx, t) andalso expIsSingleValue (cx, f)
    | C.Progn [] => true
    | C.Progn [x] => expIsSingleValue (cx, x)
    | C.Progn (_ :: rest) => expIsSingleValue (cx, C.Progn rest)
    | C.Let (_, b) => expIsSingleValue (cx, b)
    | C.Labels (_, b) => expIsSingleValue (cx, b)
    | C.SpecBind (_, b) => expIsSingleValue (cx, b)
    | C.App (C.LexRef v, _, _) =>
        (case IntMap.find (#varToLam (#optRes cx), v) of
           SOME lid => not (#touchesMV (getLamInfo (cx, lid)))
         | NONE => false)
    | C.App (C.Lam {id, ...}, _, _) => not (#touchesMV (getLamInfo (cx, id)))
    | C.PrimOp (nm, _, _) => isSingleValuePrim nm
    | _ => false

  fun extractStaticFunName (e : C.cl_exp) : C.fun_name option =
    case e of
      C.Lit (C.CSym sr) => SOME (C.FunSym sr)
    | C.Lit C.CT => SOME (C.FunSym {pkg = SOME "COMMON-LISP", name = "T"})
    | C.Lit (C.CCons (C.CSym {pkg = SOME "COMMON-LISP", name = "SETF"},
                      C.CCons (C.CSym sr, C.CNil))) => SOME (C.FunSetf sr)
    | C.Lit (C.CCons (C.CSym {pkg = SOME "COMMON-LISP", name = "SETF"},
                      C.CCons (C.CT, C.CNil))) =>
        SOME (C.FunSetf {pkg = SOME "COMMON-LISP", name = "T"})
    | _ => NONE

  fun freshTopExportName (cx : ctx, nm : C.fun_name) : string =
    let
      val base = "cl$fn$" ^ funNameKey nm
      fun findUnique i =
        let val cand = if i = 0 then base else base ^ "$" ^ Int.toString i in
          if StringSet.member (!(#exportedNames cx), cand) then findUnique (i + 1)
          else (
            #exportedNames cx := StringSet.add (!(#exportedNames cx), cand);
            cand
          )
        end
    in
      findUnique 0
    end

  (* ---- Direct-style Mid lowering ---- *)

  fun lowerListE (cx : ctx) (env : env) (allowLift : bool)
                 (exps : C.cl_exp list) (k : env -> M.atom list -> M.exp) : M.exp =
    case exps of
      [] => k env []
    | e :: rest =>
        lowerExpE cx env allowLift false e (fn env1 => fn a =>
          lowerListE cx env1 allowLift rest (fn env2 => fn restAtoms => k env2 (a :: restAtoms)))

  and lowerList (cx : ctx) (env : env) (allowLift : bool)
                (exps : C.cl_exp list) (k : M.atom list -> M.exp) : M.exp =
    lowerListE cx env allowLift exps (fn _ => k)

  and withBindLex (cx : ctx, e : env, v : int, a : M.atom, cont : env -> M.exp) : M.exp =
    let val clTy = #clTy (#st cx) in
      if isAssignedVar (cx, v) then
        let1 (Ty.refTy clTy, prim1 ("ref_new", clTy, Ty.refTy clTy, a), fn cell =>
          cont (bindVar (e, v, VBCell cell)))
      else
        cont (bindVar (e, v, VBAtom a))
    end

  and emitWrapClFun (cx : ctx, nameOpt : C.fun_name option, arityOpt : int option,
                     isComplex : bool, isGlobal : bool, fnAtom : M.atom,
                     k : M.atom -> M.exp) : M.exp =
    let
      val st = #st cx
      val clTy = #clTy st
      val fnTy = #clFunTy st
      val vecTy = vectorTy clTy
      val isTupleArg =
        (not isGlobal) andalso (case arityOpt of SOME n => n >= 2 | NONE => false)

      fun wrapNamed (innerFn : M.atom, kOut : M.atom -> M.exp) : M.exp =
        case nameOpt of
          NONE => let1 (clTy, M.Con (Abi.tagValFun, clTy, innerFn), kOut)
        | SOME fnm =>
            let1 (Ty.tuple [Ty.string, fnTy], M.Tuple [cStr (C.funNameToString fnm), innerFn], fn tup =>
              let1 (fnTy, M.Con (Abi.tagFunNamed, fnTy, tup), fn named =>
                let1 (clTy, M.Con (Abi.tagValFun, clTy, named), kOut)))

      fun mkTupleWrapper (tag : int, arity : int) : M.exp =
        let
          val wrapId = fresh ()
          val tupVar = fresh ()
          val tupTy = Ty.tuple (List.tabulate (arity, fn _ => clTy))
          fun sels (i, acc) =
            if i >= arity then
              M.Return (M.App (fnAtom, List.rev acc))
            else
              let1 (clTy, M.Select (i, aVar tupVar), fn si => sels (i + 1, si :: acc))
          val wrapDef : M.fundef = {
            name = wrapId,
            label = SOME "cl$wrap_tup", place = NONE,
            tyvars = [],
            params = [(tupVar, tupTy)],
            result = clTy,
            body = sels (0, [])
          }
        in
          M.Fun ([wrapDef],
            let1 (fnTy, M.Con (tag, fnTy, aVar wrapId), fn f => wrapNamed (f, k)))
        end

      fun mkVecWrapper (arity : int) : M.exp =
        let
          val wrapId = fresh ()
          val vecVar = fresh ()
          fun buildArgs (i, acc) =
            if i >= arity then
              if isTupleArg then
                let1 (Ty.tuple (List.tabulate (arity, fn _ => clTy)), M.Tuple (List.rev acc), fn tup =>
                  M.Return (M.App (fnAtom, [tup])))
              else
                M.Return (M.App (fnAtom, List.rev acc))
            else
              let1 (clTy, prim2 ("vector_sub", vecTy, Ty.int, clTy, aVar vecVar, cInt i), fn ai =>
                buildArgs (i + 1, ai :: acc))
          val lenOkBody =
            let1 (Ty.int, prim1 ("vector_length", vecTy, Ty.int, aVar vecVar), fn n =>
              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, n, cInt arity), fn ok =>
                M.If (ok, buildArgs (0, []),
                  emitVector (clTy, aGlob (#gNil cx),
                    [immStrAtom (cx, "$error"),
                     internSymRef (cx, {pkg = SOME "COMMON-LISP", name = "PROGRAM-ERROR"})],
                    fn ev => M.Return (M.App (aGlob (rtPrimCall cx), [ev]))))))
          val wrapDef : M.fundef = {
            name = wrapId,
            label = SOME "cl$wrap_vec", place = NONE,
            tyvars = [],
            params = [(vecVar, vecTy)],
            result = clTy,
            body = lenOkBody
          }
        in
          M.Fun ([wrapDef],
            let1 (fnTy, M.Con (Abi.tagFunN, fnTy, aVar wrapId), fn f => wrapNamed (f, k)))
        end
    in
      if isComplex then
        let1 (fnTy, M.Con (Abi.tagFunN, fnTy, fnAtom), fn f => wrapNamed (f, k))
      else
        case arityOpt of
          SOME 0 => let1 (fnTy, M.Con (Abi.tagFun0, fnTy, fnAtom), fn f => wrapNamed (f, k))
        | SOME 1 => let1 (fnTy, M.Con (Abi.tagFun1, fnTy, fnAtom), fn f => wrapNamed (f, k))
        | SOME 2 =>
            if isTupleArg then let1 (fnTy, M.Con (Abi.tagFun2, fnTy, fnAtom), fn f => wrapNamed (f, k))
            else mkTupleWrapper (Abi.tagFun2, 2)
        | SOME 3 =>
            if isTupleArg then let1 (fnTy, M.Con (Abi.tagFun3, fnTy, fnAtom), fn f => wrapNamed (f, k))
            else mkTupleWrapper (Abi.tagFun3, 3)
        | SOME 4 =>
            if isTupleArg then let1 (fnTy, M.Con (Abi.tagFun4, fnTy, fnAtom), fn f => wrapNamed (f, k))
            else mkTupleWrapper (Abi.tagFun4, 4)
        | SOME n => mkVecWrapper n
        | NONE => let1 (fnTy, M.Con (Abi.tagFunN, fnTy, fnAtom), fn f => wrapNamed (f, k))
    end

  and compileFundef (cx : ctx, env : env, allowLift : bool, lam as {id, name, spec, body, span} : C.cl_lam,
                     stamp : int, isGlobal : bool) : M.fundef * int option * bool =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val vecTy = vectorTy clTy
      val info = getLamInfo (cx, id)
      val touchesMV = #touchesMV info
      val isSimple = isSimpleFixedSpec spec
      val labelStr =
        case name of
          SOME nm => SOME ("cl$fn$" ^ C.funNameToString nm)
        | NONE => SOME ("cl$lam$" ^ Int.toString id)
      val place = MidBuilder.placeAt span

      fun compileSimple () : M.fundef * int option * bool =
        let
          val reqVars = #req spec
          val arity = List.length reqVars
          val paramStamps = List.map (fn v => (v, fresh ())) reqVars
          val useTuple = (not isGlobal) andalso arity >= 2
          fun bindParams ([], curEnv, kBody) = kBody curEnv
            | bindParams ((v, mp) :: rest, curEnv, kBody) =
                withBindLex (cx, curEnv, v, aVar mp, fn e' => bindParams (rest, e', kBody))
        in
          if useTuple then
            let
              val tupVar = fresh ()
              val tupTy = Ty.tuple (List.tabulate (arity, fn _ => clTy))
              fun bindTupleParams (_, [], curEnv, kBody) = kBody curEnv
                | bindTupleParams (i, (v, _) :: rest, curEnv, kBody) =
                    let1 (clTy, M.Select (i, aVar tupVar), fn si =>
                      withBindLex (cx, curEnv, v, si, fn e' =>
                        bindTupleParams (i + 1, rest, e', kBody)))
              val b =
                bindTupleParams (0, paramStamps, enterFunEnv env, fn bodyEnv =>
                  lowerExp cx bodyEnv allowLift touchesMV body (fn res => M.Return (M.Atom res)))
            in
              ({name = stamp, label = labelStr, place = place, tyvars = [], params = [(tupVar, tupTy)], result = clTy, body = b},
               SOME arity, false)
            end
          else
            let
              val mpList =
                if arity = 0 then [(fresh (), Ty.unit)]
                else List.map (fn (_, mp) => (mp, clTy)) paramStamps
              val b =
                bindParams (paramStamps, enterFunEnv env, fn bodyEnv =>
                  lowerExp cx bodyEnv allowLift touchesMV body (fn res => M.Return (M.Atom res)))
            in
              ({name = stamp, label = labelStr, place = place, tyvars = [], params = mpList, result = clTy, body = b},
               SOME arity, false)
            end
        end

      fun compileComplex () : M.fundef * int option * bool =
        let
          val argVecVar = fresh ()
          val argVecAtom = aVar argVecVar
          val nReq = List.length (#req spec)
          val nOpt = List.length (#opt spec)
          val minArgs = nReq
          val maxArgsOpt =
            if isSome (#rest spec) orelse not (null (#key spec)) orelse #allowOtherKeys spec then NONE
            else SOME (nReq + nOpt)

          val findKwFun = fresh ()
          val findKwIdxVar = fresh ()
          val findKwSymVar = fresh ()

          fun raiseProgErr (_ : string) : M.exp =
            emitVector (clTy, aGlob (#gNil cx),
              [immStrAtom (cx, "$error"),
               internSymRef (cx, {pkg = SOME "COMMON-LISP", name = "PROGRAM-ERROR"})],
              fn ev => M.Return (M.App (aGlob (rtPrimCall cx), [ev])))

          fun raiseProgErrUnit (_ : string) : M.exp =
            emitVector (clTy, aGlob (#gNil cx),
              [immStrAtom (cx, "$error"),
               internSymRef (cx, {pkg = SOME "COMMON-LISP", name = "PROGRAM-ERROR"})],
              fn ev => let1 (clTy, M.App (aGlob (rtPrimCall cx), [ev]), fn _ => M.Return (M.Atom M.Unit)))

          fun bindReq (i : int, [], curEnv, cont) = cont curEnv
            | bindReq (i, v :: rest, curEnv, cont) =
                let1 (clTy, prim2 ("vector_sub", vecTy, Ty.int, clTy, argVecAtom, cInt i), fn ai =>
                  withBindLex (cx, curEnv, v, ai, fn e' => bindReq (i + 1, rest, e', cont)))

          fun bindOptClean (i : int, [], curEnv, nArgsAtom : M.atom, cont) = cont curEnv
            | bindOptClean (i, {var, init, suppliedP} :: rest, curEnv, nArgsAtom, cont) =
                let
                  val jOpt = fresh ()
                  val valOut = fresh ()
                  val supOut = fresh ()
                  val scopeExp =
                    withBindLex (cx, curEnv, var, aVar valOut, fn e1 =>
                      case suppliedP of
                        NONE => bindOptClean (i + 1, rest, e1, nArgsAtom, cont)
                      | SOME sv => withBindLex (cx, e1, sv, aVar supOut, fn e2 =>
                          bindOptClean (i + 1, rest, e2, nArgsAtom, cont)))
                in
                  M.Join (jOpt, [(valOut, clTy), (supOut, clTy)], scopeExp,
                    let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, cInt i, nArgsAtom), fn avail =>
                      M.If (avail,
                        let1 (clTy, prim2 ("vector_sub", vecTy, Ty.int, clTy, argVecAtom, cInt i), fn ai =>
                          M.Jump (jOpt, [ai, aGlob (#gT cx)])),
                        lowerExp cx curEnv allowLift false init (fn iv =>
                          M.Jump (jOpt, [iv, aGlob (#gNil cx)])))))
                end

          fun buildListFrom (startIdx : int, nArgsAtom : M.atom, k : M.atom -> M.exp) : M.exp =
            let
              val loopF = fresh ()
              val idxV = fresh ()
              val accV = fresh ()
              val refClTy = Ty.refTy clTy
              val tupRefTy = Ty.tuple [refClTy, refClTy]
              val loopDef : M.fundef = {
                name = loopF,
                label = SOME "cl$rest_list", place = NONE,
                tyvars = [],
                params = [(idxV, Ty.int), (accV, clTy)],
                result = clTy,
                body =
                  let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, aVar idxV, cInt startIdx), fn done =>
                    M.If (done,
                      M.Return (M.Atom (aVar accV)),
                      let1 (clTy, prim2 ("vector_sub", vecTy, Ty.int, clTy, argVecAtom, aVar idxV), fn el =>
                        let1 (refClTy, prim1 ("ref_new", clTy, refClTy, el), fn ra =>
                          let1 (refClTy, prim1 ("ref_new", clTy, refClTy, aVar accV), fn rd =>
                            let1 (tupRefTy, M.Tuple [ra, rd], fn tup =>
                              let1 (clTy, M.Con (Abi.tagValCons, clTy, tup), fn pair =>
                                let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, aVar idxV, cInt 1), fn idx1 =>
                                  M.Return (M.App (aVar loopF, [idx1, pair]))))))))))
              }
            in
              M.Fun ([loopDef],
                let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, nArgsAtom, cInt 1), fn lastIdx =>
                  let1 (clTy, M.App (aVar loopF, [lastIdx, aGlob (#gNil cx)]), k)))
            end

          val kwStart = nReq + nOpt
          val allowOtherKwAtom = internSymRef (cx, {pkg = SOME "KEYWORD", name = "ALLOW-OTHER-KEYS"})
          val knownKwAtoms =
            List.map (fn {key, ...} => internSymRef (cx, key)) (#key spec)

          fun buildFindKwFun (nArgsAtom : M.atom) : M.fundef =
            {
              name = findKwFun,
              label = SOME "cl$find_kw", place = NONE,
              tyvars = [],
              params = [(findKwIdxVar, Ty.int), (findKwSymVar, clTy)],
              result = Ty.int,
              body =
                let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar findKwIdxVar, cInt 1), fn valIdx =>
                  let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, valIdx, nArgsAtom), fn inBounds =>
                    M.If (inBounds,
                      let1 (clTy, prim2 ("vector_sub", vecTy, Ty.int, clTy, argVecAtom, aVar findKwIdxVar), fn candKw =>
                        emitVector (clTy, aGlob (#gNil cx), [candKw, aVar findKwSymVar], fn vec =>
                          let1 (Ty.bool, M.App (aGlob (rtEq cx), [vec]), fn matched =>
                            M.If (matched,
                              M.Return (M.Atom valIdx),
                              let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar findKwIdxVar, cInt 2), fn nextIdx =>
                                M.Return (M.App (aVar findKwFun, [nextIdx, aVar findKwSymVar]))))))),
                      M.Return (M.Atom (cInt ~1)))))
            }

          fun checkUnknownKeywords (nArgsAtom : M.atom, cont : unit -> M.exp) : M.exp =
            if #allowOtherKeys spec then cont ()
            else
              let
                fun checkKwAt (idxAtom : M.atom, kws : M.atom list, candAtom : M.atom, jOk : int) : M.exp =
                  case kws of
                    [] => raiseProgErrUnit "Unknown keyword argument"
                  | kwAtom :: restKws =>
                      emitVector (clTy, aGlob (#gNil cx), [candAtom, kwAtom], fn vec =>
                        let1 (Ty.bool, M.App (aGlob (rtEq cx), [vec]), fn eqOk =>
                          M.If (eqOk, M.Jump (jOk, []), checkKwAt (idxAtom, restKws, candAtom, jOk))))

                val chkFun = fresh ()
                val chkIdx = fresh ()
                val jChk = fresh ()
                val jStep = fresh ()
                val allKws = allowOtherKwAtom :: knownKwAtoms
                val chkDef : M.fundef = {
                  name = chkFun,
                  label = SOME "cl$check_kws", place = NONE,
                  tyvars = [],
                  params = [(chkIdx, Ty.int)],
                  result = Ty.unit,
                  body =
                    let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, aVar chkIdx, nArgsAtom), fn more =>
                      M.If (more,
                        let1 (clTy, prim2 ("vector_sub", vecTy, Ty.int, clTy, argVecAtom, aVar chkIdx), fn cand =>
                          M.Join (jStep, [],
                            let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar chkIdx, cInt 2), fn nextIdx =>
                              M.Return (M.App (aVar chkFun, [nextIdx]))),
                            checkKwAt (aVar chkIdx, allKws, cand, jStep))),
                        M.Return (M.Atom M.Unit)))
                }
              in
                M.Fun ([chkDef],
                  M.Join (jChk, [], cont (),
                    let1 (Ty.int, M.App (aVar findKwFun, [cInt kwStart, allowOtherKwAtom]), fn aokIdx =>
                      let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, aokIdx, cInt 0), fn hasAok =>
                        M.If (hasAok,
                          let1 (clTy, prim2 ("vector_sub", vecTy, Ty.int, clTy, argVecAtom, aokIdx), fn aokVal =>
                            M.Case (aokVal,
                              [(Abi.tagValNil, letU (M.App (aVar chkFun, [cInt kwStart]), M.Jump (jChk, [])))],
                              SOME (M.Jump (jChk, [])))),
                          letU (M.App (aVar chkFun, [cInt kwStart]), M.Jump (jChk, [])))))))
              end

          fun bindKeys ([], curEnv, cont) = cont curEnv
            | bindKeys ({key, var, init, suppliedP} :: rest, curEnv, cont) =
                let
                  val kwAtom = internSymRef (cx, key)
                  val jKw = fresh ()
                  val valOut = fresh ()
                  val supOut = fresh ()
                  val scopeExp =
                    withBindLex (cx, curEnv, var, aVar valOut, fn e1 =>
                      case suppliedP of
                        NONE => bindKeys (rest, e1, cont)
                      | SOME sv => withBindLex (cx, e1, sv, aVar supOut, fn e2 => bindKeys (rest, e2, cont)))
                in
                  M.Join (jKw, [(valOut, clTy), (supOut, clTy)], scopeExp,
                    let1 (Ty.int, M.App (aVar findKwFun, [cInt kwStart, kwAtom]), fn vIdx =>
                      let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, vIdx, cInt 0), fn found =>
                        M.If (found,
                          let1 (clTy, prim2 ("vector_sub", vecTy, Ty.int, clTy, argVecAtom, vIdx), fn kv =>
                            M.Jump (jKw, [kv, aGlob (#gT cx)])),
                          lowerExp cx curEnv allowLift false init (fn iv =>
                            M.Jump (jKw, [iv, aGlob (#gNil cx)]))))))
                end

          fun bindAux ([], curEnv, cont) = cont curEnv
            | bindAux ({var, init} :: rest, curEnv, cont) =
                lowerExp cx curEnv allowLift false init (fn iv =>
                  withBindLex (cx, curEnv, var, iv, fn e' => bindAux (rest, e', cont)))

          val funBody =
            let1 (Ty.int, prim1 ("vector_length", vecTy, Ty.int, argVecAtom), fn nArgsAtom =>
              let
                fun checkMax kNext =
                  case maxArgsOpt of
                    NONE => kNext ()
                  | SOME maxA =>
                      let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, nArgsAtom, cInt maxA), fn okMax =>
                        M.If (okMax, kNext (), raiseProgErr "Too many arguments"))

                fun checkKwParity jOk =
                  if null (#key spec) then M.Jump (jOk, [])
                  else
                    let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, nArgsAtom, cInt kwStart), fn hasKws =>
                      M.If (hasKws,
                        let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, nArgsAtom, cInt kwStart), fn kwCnt =>
                          let1 (Ty.int, prim2 ("int_mod", Ty.int, Ty.int, Ty.int, kwCnt, cInt 2), fn rem =>
                            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, rem, cInt 0), fn even =>
                              M.If (even, M.Jump (jOk, []), raiseProgErr "Odd number of keyword arguments")))),
                        M.Jump (jOk, [])))

                fun afterArityChecks () =
                  bindReq (0, #req spec, enterFunEnv env, fn eReq =>
                    bindOptClean (nReq, #opt spec, eReq, nArgsAtom, fn eOpt =>
                      let
                        fun afterRest eRest =
                          if null (#key spec) then
                            bindAux (#aux spec, eRest, fn eAux =>
                              lowerExp cx eAux allowLift touchesMV body (fn res => M.Return (M.Atom res)))
                          else
                            M.Fun ([buildFindKwFun nArgsAtom],
                              checkUnknownKeywords (nArgsAtom, fn () =>
                                bindKeys (#key spec, eRest, fn eKey =>
                                  bindAux (#aux spec, eKey, fn eAux =>
                                    lowerExp cx eAux allowLift touchesMV body (fn res => M.Return (M.Atom res))))))
                      in
                        case #rest spec of
                          NONE => afterRest eOpt
                        | SOME rVar =>
                            buildListFrom (kwStart, nArgsAtom, fn restList =>
                              withBindLex (cx, eOpt, rVar, restList, afterRest))
                      end))

                val jArityOk = fresh ()
              in
                M.Join (jArityOk, [], afterArityChecks (),
                  let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, nArgsAtom, cInt minArgs), fn okMin =>
                    M.If (okMin, checkMax (fn () => checkKwParity jArityOk), raiseProgErr "Too few arguments")))
              end)
        in
          ({name = stamp, label = labelStr, place = place, tyvars = [], params = [(argVecVar, vecTy)], result = clTy, body = funBody},
           NONE, true)
        end
    in
      if isSimple then compileSimple () else compileComplex ()
    end

  and lowerLamWithStamp (cx : ctx, env : env, allowLift : bool, lam as {id, name, ...} : C.cl_lam,
                         exportFunOpt : C.fun_name option, preStampOpt : int option, k : M.atom -> M.exp) : M.exp =
    let
      val info = getLamInfo (cx, id)
      val fStamp = case preStampOpt of SOME s => s | NONE => fresh ()
      val isTop = allowLift andalso #isClosed info
      val (fdef, arityOpt, isComplex) = compileFundef (cx, env, allowLift, lam, fStamp, isTop)
    in
      if isTop then
        (#topFuns cx := fdef :: !(#topFuns cx);
         (case exportFunOpt of
            SOME fnName =>
              let val expName = freshTopExportName (cx, fnName) in
                #topFunExports cx := {
                  name = fnName,
                  exportName = expName,
                  arity = arityOpt,
                  touchesMV = #touchesMV info,
                  stamp = fStamp
                } :: !(#topFunExports cx)
              end
          | NONE => ());
         emitWrapClFun (cx, name, arityOpt, isComplex, true, aGlob fStamp, k))
      else
        M.Fun ([fdef],
          emitWrapClFun (cx, name, arityOpt, isComplex, false, aVar fStamp, k))
    end

  and lowerLam (cx : ctx, env : env, allowLift : bool, lam : C.cl_lam,
                exportFunOpt : C.fun_name option, k : M.atom -> M.exp) : M.exp =
    lowerLamWithStamp (cx, env, allowLift, lam, exportFunOpt, NONE, k)

  and emitSetfFunDispatch (cx : ctx, opKind : string, nmAtom : M.atom, fnAtomOpt : M.atom option,
                           k : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val refClTy = Ty.refTy clTy
      val tupleRefTy = Ty.tuple [refClTy, refClTy]
      val j = fresh ()
      val rv = fresh ()

      fun fallback () =
        let val args = case fnAtomOpt of NONE => [nmAtom] | SOME fnA => [nmAtom, fnA] in
          emitVector (clTy, aGlob (#gNil cx), immStrAtom (cx, opKind) :: args, fn vec =>
            let1 (clTy, M.App (aGlob (rtPrimCall cx), [vec]), fn r => M.Jump (j, [r])))
        end

      fun onSym (isSetf : bool, targetSym : M.atom) =
        case (opKind, isSetf, fnAtomOpt) of
          ("$defun", false, SOME fnA) =>
            emitVector (clTy, aGlob (#gNil cx), [targetSym, fnA], fn vec =>
              let1 (clTy, M.App (aGlob (rtSetSymFun cx), [vec]), fn _ => M.Jump (j, [nmAtom])))
        | ("$defun", true, SOME fnA) =>
            emitVector (clTy, aGlob (#gNil cx), [targetSym, fnA], fn vec =>
              let1 (clTy, M.App (aGlob (rtSetSymSetfFun cx), [vec]), fn _ => M.Jump (j, [nmAtom])))
        | ("$fdefinition", true, NONE) =>
            let1 (clTy, M.App (aGlob (rtSymSetfFun cx), [targetSym]), fn r => M.Jump (j, [r]))
        | _ => fallback ()
    in
      M.Join (j, [(rv, clTy)], k (aVar rv),
        M.Case (nmAtom, [
          (Abi.tagValSym, onSym (false, nmAtom)),
          (Abi.tagValNil, onSym (false, nmAtom)),
          (Abi.tagValCons,
           let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, nmAtom), fn tup1 =>
             let1 (refClTy, M.Select (0, tup1), fn caRef1 =>
               let1 (refClTy, M.Select (1, tup1), fn cdRef1 =>
                 let1 (clTy, prim1 ("ref_get", refClTy, clTy, caRef1), fn ca1 =>
                   emitVector (clTy, aGlob (#gNil cx), [ca1, aGlob (#gSetfSym cx)], fn eqVec =>
                     let1 (Ty.bool, M.App (aGlob (rtEq cx), [eqVec]), fn isSetfSym =>
                       M.If (isSetfSym,
                         let1 (clTy, prim1 ("ref_get", refClTy, clTy, cdRef1), fn cd1 =>
                           M.Case (cd1, [
                             (Abi.tagValCons,
                              let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, cd1), fn tup2 =>
                                let1 (refClTy, M.Select (0, tup2), fn caRef2 =>
                                  let1 (refClTy, M.Select (1, tup2), fn cdRef2 =>
                                    let1 (clTy, prim1 ("ref_get", refClTy, clTy, cdRef2), fn cd2 =>
                                      M.Case (cd2, [
                                        (Abi.tagValNil,
                                         let1 (clTy, prim1 ("ref_get", refClTy, clTy, caRef2), fn innerSym =>
                                           onSym (true, innerSym)))
                                      ], SOME (fallback ())))))))
                           ], SOME (fallback ()))),
                         fallback ()))))))))
        ], SOME (fallback ())))
    end

  and emitCallClFun (cx : ctx, mvOut : bool, fnAtom : M.atom, args : M.atom list, k : M.atom -> M.exp) : M.exp =
    let
      val st = #st cx
      val clTy = #clTy st
      val fnTy = #clFunTy st
      val argc = List.length args
      val j = fresh ()
      val jSlow = fresh ()
      val rv = fresh ()
      val _ = mvOut

      fun slowCall () =
        emitVector (clTy, aGlob (#gNil cx), fnAtom :: args, fn vec =>
          let1 (clTy, M.App (aGlob (rtFuncall cx), [vec]), fn r => M.Jump (j, [r])))
      fun slow () = M.Jump (jSlow, [])

      fun dispatchFun (fv : M.atom) : M.exp =
        let
          fun applyUnwrapped (uf : M.atom) : M.exp =
            case argc of
              0 =>
                M.Case (uf, [
                  (Abi.tagFun0,
                   let1 (Ty.arrow (Ty.unit, clTy), M.Decon (Abi.tagFun0, fnTy, uf), fn f0 =>
                     let1 (clTy, M.App (f0, [M.Unit]), fn r => M.Jump (j, [r]))))
                ], SOME (slow ()))
            | 1 =>
                M.Case (uf, [
                  (Abi.tagFun1,
                   let1 (Ty.arrow (clTy, clTy), M.Decon (Abi.tagFun1, fnTy, uf), fn f1 =>
                     let1 (clTy, M.App (f1, [hd args]), fn r => M.Jump (j, [r]))))
                ], SOME (slow ()))
            | 2 =>
                M.Case (uf, [
                  (Abi.tagFun2,
                   let1 (Ty.arrow (Ty.tuple [clTy, clTy], clTy), M.Decon (Abi.tagFun2, fnTy, uf), fn f2 =>
                     let1 (Ty.tuple [clTy, clTy], M.Tuple args, fn tup =>
                       let1 (clTy, M.App (f2, [tup]), fn r => M.Jump (j, [r])))))
                ], SOME (slow ()))
            | 3 =>
                M.Case (uf, [
                  (Abi.tagFun3,
                   let1 (Ty.arrow (Ty.tuple [clTy, clTy, clTy], clTy), M.Decon (Abi.tagFun3, fnTy, uf), fn f3 =>
                     let1 (Ty.tuple [clTy, clTy, clTy], M.Tuple args, fn tup =>
                       let1 (clTy, M.App (f3, [tup]), fn r => M.Jump (j, [r])))))
                ], SOME (slow ()))
            | 4 =>
                M.Case (uf, [
                  (Abi.tagFun4,
                   let1 (Ty.arrow (Ty.tuple [clTy, clTy, clTy, clTy], clTy), M.Decon (Abi.tagFun4, fnTy, uf), fn f4 =>
                     let1 (Ty.tuple [clTy, clTy, clTy, clTy], M.Tuple args, fn tup =>
                       let1 (clTy, M.App (f4, [tup]), fn r => M.Jump (j, [r])))))
                ], SOME (slow ()))
            | _ => slow ()
        in
          M.Case (fv, [
            (Abi.tagFunNamed,
             let1 (Ty.tuple [Ty.string, fnTy], M.Decon (Abi.tagFunNamed, fnTy, fv), fn pair =>
               let1 (fnTy, M.Select (1, pair), fn innerF =>
                 applyUnwrapped innerF)))
          ], SOME (applyUnwrapped fv))
        end
    in
      let
        val body =
          if argc <= 4 then
            M.Join (j, [(rv, clTy)], k (aVar rv),
              M.Join (jSlow, [], slowCall (),
                M.Case (fnAtom, [
                  (Abi.tagValFun,
                   let1 (fnTy, M.Decon (Abi.tagValFun, clTy, fnAtom), fn fv =>
                     dispatchFun fv)),
                  (Abi.tagValClos,
                   let1 (clTy, M.App (aGlob (rtClosFuncallableFn cx), [fnAtom]), fn fnVal =>
                     M.Case (fnVal, [
                       (Abi.tagValFun,
                        let1 (fnTy, M.Decon (Abi.tagValFun, clTy, fnVal), fn fv =>
                          dispatchFun fv))
                     ], SOME (slow ()))))
                ], SOME (slow ()))))
          else
            emitVector (clTy, aGlob (#gNil cx), fnAtom :: args, fn vec =>
              let1 (clTy, M.App (aGlob (rtFuncall cx), [vec]), k))
      in
        if mvOut then emitSetMvCount1 (cx, body) else body
      end
    end

  and emitBoolToCl (cx : ctx, emitBool : (M.atom -> M.exp) -> M.exp, k : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val j = fresh ()
      val rv = fresh ()
    in
      M.Join (j, [(rv, clTy)], k (aVar rv),
        emitBool (fn b =>
          M.If (b, M.Jump (j, [aGlob (#gT cx)]), M.Jump (j, [aGlob (#gNil cx)]))))
    end

  and emitEqBool (cx : ctx, env : env, isEql : bool, a : M.atom, b : M.atom,
                  kBool : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val refClTy = Ty.refTy clTy
      val tupleRefTy = Ty.tuple [refClTy, refClTy]
      val fnTy = #clFunTy (#st cx)
      val j = fresh ()
      val jSlow = fresh ()
      val bv = fresh ()
      val fallbackG = if isEql then rtEql cx else rtEq cx

      fun slowReal () =
        emitVector (clTy, aGlob (#gNil cx), [a, b], fn vec =>
          let1 (Ty.bool, M.App (aGlob fallbackG, [vec]), fn r => M.Jump (j, [r])))
      fun slow () = M.Jump (jSlow, [])

      fun checkSameFloat (af : M.atom, bf : M.atom) : M.exp =
        let1 (Ty.bool, prim2 ("real_eq", realTy, realTy, Ty.bool, af, bf), fn eqv =>
          M.If (eqv,
            let1 (Ty.bool, prim1 ("real_sign_bit", realTy, Ty.bool, af), fn sa =>
              let1 (Ty.bool, prim1 ("real_sign_bit", realTy, Ty.bool, bf), fn sb =>
                M.If (sa,
                  M.Jump (j, [sb]),
                  M.If (sb, M.Jump (j, [cBool false]), M.Jump (j, [cBool true]))))),
            M.Jump (j, [cBool false])))
    in
      if knownTagOf (cx, env, a) = SOME Abi.tagValNil then
        M.Join (j, [(bv, Ty.bool)], kBool (aVar bv),
          emitCase (cx, env, b, [
            (Abi.tagValNil, M.Jump (j, [cBool true]))
          ], SOME (M.Jump (j, [cBool false]))))
      else if knownTagOf (cx, env, b) = SOME Abi.tagValNil then
        M.Join (j, [(bv, Ty.bool)], kBool (aVar bv),
          emitCase (cx, env, a, [
            (Abi.tagValNil, M.Jump (j, [cBool true]))
          ], SOME (M.Jump (j, [cBool false]))))
      else
        M.Join (j, [(bv, Ty.bool)], kBool (aVar bv),
          M.Join (jSlow, [], slowReal (),
            let1 (Ty.bool, prim2 ("ptr_eq", clTy, clTy, Ty.bool, a, b), fn samePtr =>
              M.If (samePtr,
                M.Jump (j, [cBool true]),
                emitCase (cx, env, a, [
                (Abi.tagValNil,
                 emitCase (cx, env, b, [
                   (Abi.tagValNil, M.Jump (j, [cBool true]))
                 ], SOME (M.Jump (j, [cBool false])))),
                (Abi.tagValFixnum,
                 let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                   emitCase (cx, env, b, [
                     (Abi.tagValFixnum,
                      let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, b), fn bi =>
                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ai, bi), fn r => M.Jump (j, [r]))))
                   ], SOME (M.Jump (j, [cBool false]))))),
                (Abi.tagValChar,
                 let1 (Ty.int, M.Decon (Abi.tagValChar, clTy, a), fn ac =>
                   emitCase (cx, env, b, [
                     (Abi.tagValChar,
                      let1 (Ty.int, M.Decon (Abi.tagValChar, clTy, b), fn bc =>
                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ac, bc), fn r => M.Jump (j, [r]))))
                   ], SOME (M.Jump (j, [cBool false]))))),
                (Abi.tagValDFloat,
                 let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, a), fn af =>
                   emitCase (cx, env, b, [
                     (Abi.tagValDFloat,
                      let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, b), fn bf =>
                        checkSameFloat (af, bf)))
                   ], SOME (M.Jump (j, [cBool false]))))),
                (Abi.tagValSFloat,
                 let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, a), fn af =>
                   emitCase (cx, env, b, [
                     (Abi.tagValSFloat,
                      let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, b), fn bf =>
                        checkSameFloat (af, bf)))
                   ], SOME (M.Jump (j, [cBool false]))))),
                (Abi.tagValCons,
                 let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, a), fn ta =>
                   let1 (refClTy, M.Select (0, ta), fn ra =>
                     emitCase (cx, env, b, [
                       (Abi.tagValCons,
                        let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, b), fn tb =>
                          let1 (refClTy, M.Select (0, tb), fn rb =>
                            let1 (Ty.bool, prim2 ("ptr_eq", refClTy, refClTy, Ty.bool, ra, rb), fn r => M.Jump (j, [r])))))
                     ], SOME (M.Jump (j, [cBool false])))))),
                (Abi.tagValFun,
                 let1 (fnTy, M.Decon (Abi.tagValFun, clTy, a), fn fa =>
                   emitCase (cx, env, b, [
                     (Abi.tagValFun,
                      let1 (fnTy, M.Decon (Abi.tagValFun, clTy, b), fn fb =>
                        let1 (Ty.bool, prim2 ("ptr_eq", fnTy, fnTy, Ty.bool, fa, fb), fn r => M.Jump (j, [r]))))
                   ], SOME (M.Jump (j, [cBool false]))))),
                (Abi.tagValSym,
                 let1 (opaqueTy, M.Decon (Abi.tagValSym, clTy, a), fn oa =>
                   emitCase (cx, env, b, [
                     (Abi.tagValSym,
                      let1 (opaqueTy, M.Decon (Abi.tagValSym, clTy, b), fn ob =>
                        let1 (Ty.bool, prim2 ("ptr_eq", opaqueTy, opaqueTy, Ty.bool, oa, ob), fn r =>
                          M.Jump (j, [r]))))
                   ], SOME (M.Jump (j, [cBool false])))))
              ], SOME (slow ()))))))
    end

  and emitNumCmpBool (cx : ctx, env : env, fixOp : string, realOp : string,
                      invert : bool, a : M.atom, b : M.atom, fallbackG : int,
                      kBool : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val j = fresh ()
      val jSlow = fresh ()
      val bv = fresh ()
      val exactMin = IntInf.~ (IntInf.pow (IntInf.fromInt 2, 53))
      val exactMax = IntInf.pow (IntInf.fromInt 2, 53)

      fun finishB (r : M.atom) : M.exp =
        if invert then M.If (r, M.Jump (j, [cBool false]), M.Jump (j, [cBool true]))
        else M.Jump (j, [r])

      fun slowReal () =
        emitVector (clTy, aGlob (#gNil cx), [a, b], fn vec =>
          let1 (Ty.bool, M.App (aGlob fallbackG, [vec]), finishB))
      fun slow () = M.Jump (jSlow, [])

      fun checkExactDoubleInt (xi : M.atom, cont : M.atom -> M.exp) : M.exp =
        let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, xi, cIntInf exactMin), fn ok1 =>
          M.If (ok1,
            let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, xi, cIntInf exactMax), fn ok2 =>
              M.If (ok2,
                let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, xi), cont),
                slow ())),
            slow ()))

      fun cmpReals (ar : M.atom, br : M.atom) : M.exp =
        let1 (Ty.bool, prim2 (realOp, realTy, realTy, Ty.bool, ar, br), finishB)
    in
      M.Join (j, [(bv, Ty.bool)], kBool (aVar bv),
        M.Join (jSlow, [], slowReal (),
          emitCase (cx, env, a, [
            (Abi.tagValFixnum,
             let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
               emitCase (cx, env, b, [
                 (Abi.tagValFixnum,
                  let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, b), fn bi =>
                    let1 (Ty.bool, prim2 (fixOp, Ty.int, Ty.int, Ty.bool, ai, bi), finishB))),
                 (Abi.tagValDFloat,
                  let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, b), fn bf =>
                    checkExactDoubleInt (ai, fn ar => cmpReals (ar, bf)))),
                 (Abi.tagValSFloat,
                  let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, b), fn bf =>
                    checkExactDoubleInt (ai, fn ar => cmpReals (ar, bf))))
               ], SOME (slow ())))),
            (Abi.tagValDFloat,
             let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, a), fn af =>
               emitCase (cx, env, b, [
                 (Abi.tagValDFloat,
                  let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, b), fn bf => cmpReals (af, bf))),
                 (Abi.tagValSFloat,
                  let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, b), fn bf => cmpReals (af, bf))),
                 (Abi.tagValFixnum,
                  let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, b), fn bi =>
                    checkExactDoubleInt (bi, fn br => cmpReals (af, br))))
               ], SOME (slow ())))),
            (Abi.tagValSFloat,
             let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, a), fn af =>
               emitCase (cx, env, b, [
                 (Abi.tagValDFloat,
                  let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, b), fn bf => cmpReals (af, bf))),
                 (Abi.tagValSFloat,
                  let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, b), fn bf => cmpReals (af, bf))),
                 (Abi.tagValFixnum,
                  let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, b), fn bi =>
                    checkExactDoubleInt (bi, fn br => cmpReals (af, br))))
               ], SOME (slow ()))))
          ], SOME (slow ()))))
    end

  and emitUnaryNumPredBool (cx : ctx, env : env, predName : string, a : M.atom,
                            kBool : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val j = fresh ()
      val bv = fresh ()

      fun slow () =
        emitVector (clTy, aGlob (#gNil cx), [immStrAtom (cx, predName), a], fn vec =>
          let1 (clTy, M.App (aGlob (rtPrimCall cx), [vec]), fn res =>
            M.Case (res, [(Abi.tagValNil, M.Jump (j, [cBool false]))], SOME (M.Jump (j, [cBool true])))))
    in
      M.Join (j, [(bv, Ty.bool)], kBool (aVar bv),
        case predName of
          "evenp" =>
            emitCase (cx, env, a, [
              (Abi.tagValFixnum,
               let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                 let1 (Ty.int, prim2 ("int_rem", Ty.int, Ty.int, Ty.int, ai, cInt 2), fn rem =>
                   let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, rem, cInt 0), fn b =>
                     M.Jump (j, [b])))))
            ], SOME (slow ()))
        | "oddp" =>
            emitCase (cx, env, a, [
              (Abi.tagValFixnum,
               let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                 let1 (Ty.int, prim2 ("int_rem", Ty.int, Ty.int, Ty.int, ai, cInt 2), fn rem =>
                   let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, rem, cInt 0), fn isEv =>
                     M.If (isEv, M.Jump (j, [cBool false]), M.Jump (j, [cBool true]))))))
            ], SOME (slow ()))
        | _ =>
            let
              val (fixCmp, realCmp) =
                case predName of
                  "zerop" => ("imm_eq", "real_eq")
                | "plusp" => ("int_gt", "real_gt")
                | "minusp" => ("int_lt", "real_lt")
                | _ => raise LowerError ("unknown unary num pred " ^ predName)
              fun doReal (r : M.atom) =
                emitReal (0.0, fn z =>
                  let1 (Ty.bool, prim2 (realCmp, realTy, realTy, Ty.bool, r, z), fn b => M.Jump (j, [b])))
            in
              emitCase (cx, env, a, [
                (Abi.tagValFixnum,
                 let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                   let1 (Ty.bool, prim2 (fixCmp, Ty.int, Ty.int, Ty.bool, ai, cInt 0), fn b =>
                     M.Jump (j, [b])))),
                (Abi.tagValDFloat,
                 let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, a), fn af => doReal af)),
                (Abi.tagValSFloat,
                 let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, a), fn af => doReal af))
              ], SOME (slow ()))
            end)
    end

  and emitSymEqBool (cx : ctx, env : env, a : M.atom, b : M.atom,
                    kBool : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val j = fresh ()
      val bv = fresh ()
    in
      M.Join (j, [(bv, Ty.bool)], kBool (aVar bv),
        let1 (Ty.bool, prim2 ("ptr_eq", clTy, clTy, Ty.bool, a, b), fn samePtr =>
          M.If (samePtr,
            M.Jump (j, [cBool true]),
            emitCase (cx, env, a, [
              (Abi.tagValSym,
               let1 (opaqueTy, M.Decon (Abi.tagValSym, clTy, a), fn oa =>
                 emitCase (cx, env, b, [
                   (Abi.tagValSym,
                    let1 (opaqueTy, M.Decon (Abi.tagValSym, clTy, b), fn ob =>
                      let1 (Ty.bool, prim2 ("ptr_eq", opaqueTy, opaqueTy, Ty.bool, oa, ob), fn r =>
                        M.Jump (j, [r]))))
                 ], SOME (M.Jump (j, [cBool false])))))
            ], SOME (M.Jump (j, [cBool false]))))))
    end

  and emitStructInstancePBool (cx : ctx, env : env, obj : M.atom, kBool : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val arrSt = #arrSt cx
      val arrTy = #arrTy arrSt
      val arrDataTy = #arrDataTy arrSt
      val arrElemTy = #arrElemTy arrSt
      val intOptTy = #intOptTy arrSt
      val arrOptTy = #arrOptTy arrSt
      val fieldsTy = Ty.tuple [Ty.bool, Ty.refTy arrDataTy, Ty.refTy dimsTy, Ty.refTy Ty.int,
                               Ty.refTy arrOptTy, arrElemTy, Ty.refTy intOptTy, Ty.int, Ty.refTy Ty.int]
      val j = fresh ()
      val bv = fresh ()
    in
      M.Join (j, [(bv, Ty.bool)], kBool (aVar bv),
        emitCase (cx, env, obj, [
          (Abi.tagValArr,
           let1 (arrTy, M.Decon (Abi.tagValArr, clTy, obj), fn arrObj =>
             let1 (fieldsTy, M.Decon (0, arrTy, arrObj), fn flds =>
               let1 (Ty.refTy arrOptTy, M.Select (4, flds), fn dispRef =>
                 let1 (arrOptTy, prim1 ("ref_get", Ty.refTy arrOptTy, arrOptTy, dispRef), fn disp =>
                   M.Case (disp, [
                     (0,
                      let1 (Ty.refTy dimsTy, M.Select (2, flds), fn dimsRef =>
                        let1 (dimsTy, prim1 ("ref_get", Ty.refTy dimsTy, dimsTy, dimsRef), fn ds =>
                          M.Case (ds, [
                            (Types.consTag (),
                             let1 (Ty.tuple [Ty.int, dimsTy], M.Decon (Types.consTag (), dimsTy, ds), fn pair =>
                               let1 (dimsTy, M.Select (1, pair), fn tl =>
                                 M.Case (tl, [
                                   (Types.nilTag (),
                                    let1 (Ty.refTy arrDataTy, M.Select (1, flds), fn dRef =>
                                      let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, dRef), fn dVal =>
                                        M.Case (dVal, [
                                          (Abi.tagArrDataT,
                                           let1 (arrayTy clTy, M.Decon (Abi.tagArrDataT, arrDataTy, dVal), fn vec =>
                                             let1 (Ty.int, prim1 ("array_length", arrayTy clTy, Ty.int, vec), fn len =>
                                               let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, len, cInt 3), fn len3 =>
                                                 M.If (len3,
                                                   let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, vec, cInt 0), fn el0 =>
                                                     emitSymEqBool (cx, env, el0, aGlob (#gStructMarker cx), fn isM =>
                                                       M.Jump (j, [isM]))),
                                                   M.Jump (j, [cBool false]))))))
                                        ], SOME (M.Jump (j, [cBool false]))))))
                                 ], SOME (M.Jump (j, [cBool false]))))))
                          ], SOME (M.Jump (j, [cBool false]))))))
                   ], SOME (M.Jump (j, [cBool false]))))))))
        ], SOME (M.Jump (j, [cBool false]))))
    end

  and callFunByNameSlow (cx : ctx, env : env, fnName : C.fun_name, argAtoms : M.atom list,
                         k : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val getSymFn = case fnName of C.FunSym _ => rtSymFun cx | C.FunSetf _ => rtSymSetfFun cx
      val sr = case fnName of C.FunSym s => s | C.FunSetf s => s
    in
      let1 (clTy, M.App (aGlob getSymFn, [internSymRef (cx, sr)]), fn fv =>
        emitCallClFun (cx, false, fv, argAtoms, k))
    end

  and emitStructSubtypePBool (cx : ctx, env : env, obj : M.atom, typeSymAtom : M.atom,
                              kBool : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val arrSt = #arrSt cx
      val arrTy = #arrTy arrSt
      val arrDataTy = #arrDataTy arrSt
      val arrElemTy = #arrElemTy arrSt
      val intOptTy = #intOptTy arrSt
      val arrOptTy = #arrOptTy arrSt
      val fieldsTy = Ty.tuple [Ty.bool, Ty.refTy arrDataTy, Ty.refTy dimsTy, Ty.refTy Ty.int,
                               Ty.refTy arrOptTy, arrElemTy, Ty.refTy intOptTy, Ty.int, Ty.refTy Ty.int]
      val j = fresh ()
      val jSlow = fresh ()
      val bv = fresh ()
      val fnRef = C.FunSym {pkg = SOME "COMMON-LISP", name = "%STRUCT-SUBTYPE-P"}
      fun slowSubtypeReal () =
        callFunByNameSlow (cx, env, fnRef, [obj, typeSymAtom], fn r =>
          M.Case (r, [(Abi.tagValNil, M.Jump (j, [cBool false]))], SOME (M.Jump (j, [cBool true]))))
      fun slowSubtype () = M.Jump (jSlow, [])
    in
      M.Join (j, [(bv, Ty.bool)], kBool (aVar bv),
        M.Join (jSlow, [], slowSubtypeReal (),
          emitCase (cx, env, obj, [
          (Abi.tagValArr,
           let1 (arrTy, M.Decon (Abi.tagValArr, clTy, obj), fn arrObj =>
             let1 (fieldsTy, M.Decon (0, arrTy, arrObj), fn flds =>
               let1 (Ty.refTy arrOptTy, M.Select (4, flds), fn dispRef =>
                 let1 (arrOptTy, prim1 ("ref_get", Ty.refTy arrOptTy, arrOptTy, dispRef), fn disp =>
                   M.Case (disp, [
                     (0,
                      let1 (Ty.refTy dimsTy, M.Select (2, flds), fn dimsRef =>
                        let1 (dimsTy, prim1 ("ref_get", Ty.refTy dimsTy, dimsTy, dimsRef), fn ds =>
                          M.Case (ds, [
                            (Types.consTag (),
                             let1 (Ty.tuple [Ty.int, dimsTy], M.Decon (Types.consTag (), dimsTy, ds), fn pair =>
                               let1 (dimsTy, M.Select (1, pair), fn tl =>
                                 M.Case (tl, [
                                   (Types.nilTag (),
                                    let1 (Ty.refTy arrDataTy, M.Select (1, flds), fn dRef =>
                                      let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, dRef), fn dVal =>
                                        M.Case (dVal, [
                                          (Abi.tagArrDataT,
                                           let1 (arrayTy clTy, M.Decon (Abi.tagArrDataT, arrDataTy, dVal), fn vec =>
                                             let1 (Ty.int, prim1 ("array_length", arrayTy clTy, Ty.int, vec), fn len =>
                                               let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, len, cInt 3), fn len3 =>
                                                 M.If (len3,
                                                   let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, vec, cInt 0), fn el0 =>
                                                     emitSymEqBool (cx, env, el0, aGlob (#gStructMarker cx), fn isM =>
                                                       M.If (isM,
                                                         let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, vec, cInt 1), fn el1 =>
                                                           emitSymEqBool (cx, env, el1, typeSymAtom, fn exact =>
                                                             M.If (exact, M.Jump (j, [cBool true]), slowSubtype ()))),
                                                         M.Jump (j, [cBool false])))),
                                                   M.Jump (j, [cBool false]))))))
                                        ], SOME (M.Jump (j, [cBool false]))))))
                                 ], SOME (M.Jump (j, [cBool false]))))))
                          ], SOME (M.Jump (j, [cBool false]))))))
                   ], SOME (slowSubtype ())))))))
        ], SOME (M.Jump (j, [cBool false])))))
    end

  and emitStructSlotAccess (cx : ctx, env : env, isSet : bool, obj : M.atom, typeSymAtom : M.atom,
                            slotIdx : int, valAtomOpt : M.atom option, k : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val arrSt = #arrSt cx
      val arrTy = #arrTy arrSt
      val arrDataTy = #arrDataTy arrSt
      val arrElemTy = #arrElemTy arrSt
      val intOptTy = #intOptTy arrSt
      val arrOptTy = #arrOptTy arrSt
      val fieldsTy = Ty.tuple [Ty.bool, Ty.refTy arrDataTy, Ty.refTy dimsTy, Ty.refTy Ty.int,
                               Ty.refTy arrOptTy, arrElemTy, Ty.refTy intOptTy, Ty.int, Ty.refTy Ty.int]
      val j = fresh ()
      val jSlow = fresh ()
      val rv = fresh ()
      val slotFixAtom = hoistFixAtom (cx, IntInf.fromInt slotIdx)
      fun slowReal () =
        if isSet then
          callFunByNameSlow (cx, env, C.FunSym {pkg = SOME "COMMON-LISP", name = "%STRUCT-SLOT-SET"},
            [obj, typeSymAtom, slotFixAtom, valOf valAtomOpt], fn r => M.Jump (j, [r]))
        else
          callFunByNameSlow (cx, env, C.FunSym {pkg = SOME "COMMON-LISP", name = "%STRUCT-SLOT-REF"},
            [obj, typeSymAtom, slotFixAtom], fn r => M.Jump (j, [r]))
      fun slow () = M.Jump (jSlow, [])
    in
      if slotIdx < 0 then
        if isSet then
          callFunByNameSlow (cx, env, C.FunSym {pkg = SOME "COMMON-LISP", name = "%STRUCT-SLOT-SET"},
            [obj, typeSymAtom, slotFixAtom, valOf valAtomOpt], k)
        else
          callFunByNameSlow (cx, env, C.FunSym {pkg = SOME "COMMON-LISP", name = "%STRUCT-SLOT-REF"},
            [obj, typeSymAtom, slotFixAtom], k)
      else
        M.Join (j, [(rv, clTy)], k (aVar rv),
          M.Join (jSlow, [], slowReal (),
            emitCase (cx, env, obj, [
            (Abi.tagValArr,
             let1 (arrTy, M.Decon (Abi.tagValArr, clTy, obj), fn arrObj =>
               let1 (fieldsTy, M.Decon (0, arrTy, arrObj), fn flds =>
                 let1 (Ty.refTy arrOptTy, M.Select (4, flds), fn dispRef =>
                   let1 (arrOptTy, prim1 ("ref_get", Ty.refTy arrOptTy, arrOptTy, dispRef), fn disp =>
                     M.Case (disp, [
                       (0,
                        let1 (Ty.refTy arrDataTy, M.Select (1, flds), fn dRef =>
                          let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, dRef), fn dVal =>
                            M.Case (dVal, [
                              (Abi.tagArrDataT,
                               let1 (arrayTy clTy, M.Decon (Abi.tagArrDataT, arrDataTy, dVal), fn vec =>
                                 let1 (Ty.int, prim1 ("array_length", arrayTy clTy, Ty.int, vec), fn len =>
                                   let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, len, cInt 3), fn len3 =>
                                     M.If (len3,
                                       let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, vec, cInt 0), fn el0 =>
                                         emitSymEqBool (cx, env, el0, aGlob (#gStructMarker cx), fn isM =>
                                           M.If (isM,
                                             let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, vec, cInt 1), fn el1 =>
                                               emitSymEqBool (cx, env, el1, typeSymAtom, fn exact =>
                                                 M.If (exact,
                                                   let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, vec, cInt 2), fn slotsVal =>
                                                     M.Case (slotsVal, [
                                                       (Abi.tagValArr,
                                                        let1 (arrTy, M.Decon (Abi.tagValArr, clTy, slotsVal), fn sArrObj =>
                                                          let1 (fieldsTy, M.Decon (0, arrTy, sArrObj), fn sFlds =>
                                                            let1 (Ty.refTy arrOptTy, M.Select (4, sFlds), fn sDispRef =>
                                                              let1 (arrOptTy, prim1 ("ref_get", Ty.refTy arrOptTy, arrOptTy, sDispRef), fn sDisp =>
                                                                M.Case (sDisp, [
                                                                  (0,
                                                                   let1 (Ty.refTy arrDataTy, M.Select (1, sFlds), fn sDRef =>
                                                                     let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, sDRef), fn sDVal =>
                                                                       M.Case (sDVal, [
                                                                         (Abi.tagArrDataT,
                                                                          let1 (arrayTy clTy, M.Decon (Abi.tagArrDataT, arrDataTy, sDVal), fn sVec =>
                                                                            let1 (Ty.int, prim1 ("array_length", arrayTy clTy, Ty.int, sVec), fn sLen =>
                                                                              let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, cInt slotIdx, sLen), fn inB =>
                                                                                M.If (inB,
                                                                                  if isSet then
                                                                                    let val vA = valOf valAtomOpt in
                                                                                      letU (prim3 ("array_update", arrayTy clTy, Ty.int, clTy, Ty.unit, sVec, cInt slotIdx, vA),
                                                                                        M.Jump (j, [vA]))
                                                                                    end
                                                                                  else
                                                                                    let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, sVec, cInt slotIdx), fn r =>
                                                                                      M.Jump (j, [r])),
                                                                                  slow ())))))
                                                                       ], SOME (slow ())))))
                                                                ], SOME (slow ())))))))
                                                       ], SOME (slow ()))),
                                                   slow ()))),
                                             slow ()))),
                                       slow ())))))
                            ], SOME (slow ())))))
                     ], SOME (slow ())))))))
          ], SOME (slow ()))))
    end

  and emitArrayOp (cx : ctx, env : env, opName : string, isSet : bool, arrAtom : M.atom,
                   subAtoms : M.atom list, valAtomOpt : M.atom option, slowExp : (M.atom -> M.exp) -> M.exp,
                   k : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val arrSt = #arrSt cx
      val arrTy = #arrTy arrSt
      val arrDataTy = #arrDataTy arrSt
      val arrElemTy = #arrElemTy arrSt
      val intOptTy = #intOptTy arrSt
      val arrOptTy = #arrOptTy arrSt
      val realsTy = #realsTy arrSt
      val bytesTy = MidBuilder.bytesTy
      val fieldsTy = Ty.tuple [Ty.bool, Ty.refTy arrDataTy, Ty.refTy dimsTy, Ty.refTy Ty.int,
                               Ty.refTy arrOptTy, arrElemTy, Ty.refTy intOptTy, Ty.int, Ty.refTy Ty.int]
      val j = fresh ()
      val jSlow = fresh ()
      val rv = fresh ()
      fun slow () = M.Jump (jSlow, [])

      fun withFixSub (a : M.atom, cont : M.atom -> M.exp) : M.exp =
        emitCase (cx, env, a, [
          (Abi.tagValFixnum, let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), cont))
        ], SOME (slow ()))

      fun withBounds (idx : M.atom, limit : M.atom, cont : unit -> M.exp) : M.exp =
        let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, idx, cInt 0), fn ok1 =>
          M.If (ok1,
            let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, idx, limit), fn ok2 =>
              M.If (ok2, cont (), slow ())),
            slow ()))

      fun guardNotStructT (vec : M.atom, checkLen3 : bool, cont : unit -> M.exp) : M.exp =
        if not checkLen3 then cont ()
        else
          let1 (Ty.int, prim1 ("array_length", arrayTy clTy, Ty.int, vec), fn ln =>
            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ln, cInt 3), fn is3 =>
              M.If (is3,
                let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, vec, cInt 0), fn el0 =>
                  emitSymEqBool (cx, env, el0, aGlob (#gStructMarker cx), fn isM =>
                    M.If (isM, slow (), cont ()))),
                cont ())))

      fun readBitAt (bvec : M.atom, rm : M.atom) : M.exp =
        let1 (wordTy, prim1 ("word_from_int", Ty.int, wordTy, rm), fn wIdx =>
          let1 (wordTy, prim1 ("word_from_int", Ty.int, wordTy, cInt 3), fn w3 =>
            let1 (wordTy, prim1 ("word_from_int", Ty.int, wordTy, cInt 7), fn w7 =>
              let1 (wordTy, prim1 ("word_from_int", Ty.int, wordTy, cInt 1), fn w1 =>
                let1 (wordTy, prim2 ("word_lsr", wordTy, wordTy, wordTy, wIdx, w3), fn wBi =>
                  let1 (Ty.int, prim1 ("word_to_int", wordTy, Ty.int, wBi), fn bi =>
                    let1 (wordTy, prim2 ("word_andb", wordTy, wordTy, wordTy, wIdx, w7), fn sh =>
                      let1 (charTy, prim2 ("bytes_sub", bytesTy, Ty.int, charTy, bvec, bi), fn ch =>
                        let1 (Ty.int, prim1 ("char_ord", charTy, Ty.int, ch), fn bInt =>
                          let1 (wordTy, prim1 ("word_from_int", Ty.int, wordTy, bInt), fn bw =>
                            let1 (wordTy, prim2 ("word_lsr", wordTy, wordTy, wordTy, bw, sh), fn shifted =>
                              let1 (wordTy, prim2 ("word_andb", wordTy, wordTy, wordTy, shifted, w1), fn bitW =>
                                let1 (Ty.int, prim1 ("word_to_int", wordTy, Ty.int, bitW), fn bit =>
                                  let1 (clTy, M.Con (Abi.tagValFixnum, clTy, bit), fn res => M.Jump (j, [res])))))))))))))))

      fun writeBitAt (bvec : M.atom, rm : M.atom, vA : M.atom) : M.exp =
        emitCase (cx, env, vA, [
          (Abi.tagValFixnum,
           let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, vA), fn vi =>
             let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, vi, cInt 0), fn ge0 =>
               M.If (ge0,
                 let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, vi, cInt 1), fn le1 =>
                   M.If (le1,
                     let1 (wordTy, prim1 ("word_from_int", Ty.int, wordTy, rm), fn wIdx =>
                       let1 (wordTy, prim1 ("word_from_int", Ty.int, wordTy, cInt 3), fn w3 =>
                         let1 (wordTy, prim1 ("word_from_int", Ty.int, wordTy, cInt 7), fn w7 =>
                           let1 (wordTy, prim1 ("word_from_int", Ty.int, wordTy, cInt 1), fn w1 =>
                             let1 (wordTy, prim2 ("word_lsr", wordTy, wordTy, wordTy, wIdx, w3), fn wBi =>
                               let1 (Ty.int, prim1 ("word_to_int", wordTy, Ty.int, wBi), fn bi =>
                                 let1 (wordTy, prim2 ("word_andb", wordTy, wordTy, wordTy, wIdx, w7), fn sh =>
                                   let1 (charTy, prim2 ("bytes_sub", bytesTy, Ty.int, charTy, bvec, bi), fn ch =>
                                     let1 (Ty.int, prim1 ("char_ord", charTy, Ty.int, ch), fn bInt =>
                                       let1 (wordTy, prim1 ("word_from_int", Ty.int, wordTy, bInt), fn bw =>
                                         let1 (wordTy, prim2 ("word_lsl", wordTy, wordTy, wordTy, w1, sh), fn mask =>
                                           let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, vi, cInt 0), fn isZero =>
                                             M.If (isZero,
                                               let1 (wordTy, prim1 ("word_notb", wordTy, wordTy, mask), fn nmask =>
                                                 let1 (wordTy, prim2 ("word_andb", wordTy, wordTy, wordTy, bw, nmask), fn nw =>
                                                   let1 (Ty.int, prim1 ("word_to_int", wordTy, Ty.int, nw), fn nwi =>
                                                     let1 (charTy, prim1 ("int_to_char", Ty.int, charTy, nwi), fn nch =>
                                                       letU (prim3 ("bytes_update", bytesTy, Ty.int, charTy, Ty.unit, bvec, bi, nch), M.Jump (j, [vA])))))),
                                               let1 (wordTy, prim2 ("word_orb", wordTy, wordTy, wordTy, bw, mask), fn nw =>
                                                 let1 (Ty.int, prim1 ("word_to_int", wordTy, Ty.int, nw), fn nwi =>
                                                   let1 (charTy, prim1 ("int_to_char", Ty.int, charTy, nwi), fn nch =>
                                                     letU (prim3 ("bytes_update", bytesTy, Ty.int, charTy, Ty.unit, bvec, bi, nch), M.Jump (j, [vA])))))))))))))))))),
                     slow ())),
                 slow ()))))
        ], SOME (slow ()))

      fun accessAnyData (dRef : M.atom, rm : M.atom, guardStruct : bool) : M.exp =
        let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, dRef), fn dVal =>
          M.Case (dVal, [
            (Abi.tagArrDataT,
             let1 (arrayTy clTy, M.Decon (Abi.tagArrDataT, arrDataTy, dVal), fn vec =>
               guardNotStructT (vec, guardStruct, fn () =>
                 if isSet then
                   let val vA = valOf valAtomOpt in
                     letU (prim3 ("array_update", arrayTy clTy, Ty.int, clTy, Ty.unit, vec, rm, vA),
                       M.Jump (j, [vA]))
                   end
                 else
                   let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, vec, rm), fn r =>
                     M.Jump (j, [r]))))),
            (Abi.tagArrDataDFloat,
             let1 (realsTy, M.Decon (Abi.tagArrDataDFloat, arrDataTy, dVal), fn rvec =>
               if isSet then
                 let val vA = valOf valAtomOpt in
                   emitCase (cx, env, vA, [
                     (Abi.tagValDFloat,
                      let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, vA), fn rf =>
                        letU (prim3 ("reals_update", realsTy, Ty.int, realTy, Ty.unit, rvec, rm, rf),
                          M.Jump (j, [vA]))))
                   ], SOME (slow ()))
                 end
               else
                 let1 (realTy, prim2 ("reals_sub", realsTy, Ty.int, realTy, rvec, rm), fn rf =>
                   let1 (clTy, M.Con (Abi.tagValDFloat, clTy, rf), fn r => M.Jump (j, [r]))))),
            (Abi.tagArrDataChar,
             let1 (arrayTy Ty.int, M.Decon (Abi.tagArrDataChar, arrDataTy, dVal), fn ivec =>
               if isSet then
                 let val vA = valOf valAtomOpt in
                   emitCase (cx, env, vA, [
                     (Abi.tagValChar,
                      let1 (Ty.int, M.Decon (Abi.tagValChar, clTy, vA), fn ci =>
                        letU (prim3 ("array_update", arrayTy Ty.int, Ty.int, Ty.int, Ty.unit, ivec, rm, ci),
                          M.Jump (j, [vA]))))
                   ], SOME (slow ()))
                 end
               else
                 let1 (Ty.int, prim2 ("array_sub", arrayTy Ty.int, Ty.int, Ty.int, ivec, rm), fn ci =>
                   let1 (clTy, M.Con (Abi.tagValChar, clTy, ci), fn r => M.Jump (j, [r]))))),
            (Abi.tagArrDataU8,
             let1 (bytesTy, M.Decon (Abi.tagArrDataU8, arrDataTy, dVal), fn bvec =>
               if isSet then
                 let val vA = valOf valAtomOpt in
                   emitCase (cx, env, vA, [
                     (Abi.tagValFixnum,
                      let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, vA), fn vi =>
                        let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, vi, cInt 0), fn ge0 =>
                          M.If (ge0,
                            let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, vi, cInt 255), fn le255 =>
                              M.If (le255,
                                let1 (charTy, prim1 ("int_to_char", Ty.int, charTy, vi), fn ch =>
                                  letU (prim3 ("bytes_update", bytesTy, Ty.int, charTy, Ty.unit, bvec, rm, ch),
                                    M.Jump (j, [vA]))),
                                slow ())),
                            slow ()))))
                   ], SOME (slow ()))
                 end
               else
                 let1 (charTy, prim2 ("bytes_sub", bytesTy, Ty.int, charTy, bvec, rm), fn ch =>
                   let1 (Ty.int, prim1 ("char_ord", charTy, Ty.int, ch), fn ui =>
                     let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ui), fn r => M.Jump (j, [r])))))),
            (Abi.tagArrDataBit,
             let1 (bytesTy, M.Decon (Abi.tagArrDataBit, arrDataTy, dVal), fn bvec =>
               if isSet then writeBitAt (bvec, rm, valOf valAtomOpt)
               else readBitAt (bvec, rm)))
          ], SOME (slow ())))

      val requireSimple =
        opName = "svref" orelse opName = "set-svref"
        orelse opName = "schar" orelse opName = "set-schar"
        orelse opName = "sbit" orelse opName = "set-sbit"
    in
      M.Join (j, [(rv, clTy)], k (aVar rv),
        M.Join (jSlow, [], slowExp (fn r => M.Jump (j, [r])),
          emitCase (cx, env, arrAtom, [
          (Abi.tagValArr,
           let1 (arrTy, M.Decon (Abi.tagValArr, clTy, arrAtom), fn arrObj =>
             let1 (fieldsTy, M.Decon (0, arrTy, arrObj), fn flds =>
               let1 (Ty.refTy arrOptTy, M.Select (4, flds), fn dispRef =>
                 let1 (arrOptTy, prim1 ("ref_get", Ty.refTy arrOptTy, arrOptTy, dispRef), fn disp =>
                   M.Case (disp, [
                     (0,
                      let
                        fun checkSimple cont =
                          if not requireSimple then cont ()
                          else
                            let1 (Ty.bool, M.Select (0, flds), fn adj =>
                              M.If (adj, slow (),
                                let1 (Ty.refTy intOptTy, M.Select (6, flds), fn fpRef =>
                                  let1 (intOptTy, prim1 ("ref_get", Ty.refTy intOptTy, intOptTy, fpRef), fn fp =>
                                    M.Case (fp, [(0, cont ())], SOME (slow ()))))))
                        val dRef = let val x = () in ignore x; () end
                      in
                        checkSimple (fn () =>
                          let1 (Ty.refTy arrDataTy, M.Select (1, flds), fn dataRef =>
                            if opName = "row-major-aref" orelse opName = "set-row-major-aref" then
                              case subAtoms of
                                [s0] =>
                                  withFixSub (s0, fn rm =>
                                    let1 (Ty.refTy Ty.int, M.Select (8, flds), fn tsRef =>
                                      let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, tsRef), fn ts =>
                                        withBounds (rm, ts, fn () =>
                                          let
                                            val jAcc = fresh ()
                                            fun check1DStruct (cont : unit -> M.exp) : M.exp =
                                              let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, dataRef), fn dVal =>
                                                M.Case (dVal, [
                                                  (Abi.tagArrDataT,
                                                   let1 (arrayTy clTy, M.Decon (Abi.tagArrDataT, arrDataTy, dVal), fn vec =>
                                                     guardNotStructT (vec, true, cont)))
                                                ], SOME (cont ())))
                                          in
                                            M.Join (jAcc, [], accessAnyData (dataRef, rm, false),
                                              let1 (Ty.refTy dimsTy, M.Select (2, flds), fn dimsRef =>
                                                let1 (dimsTy, prim1 ("ref_get", Ty.refTy dimsTy, dimsTy, dimsRef), fn ds =>
                                                  M.Case (ds, [
                                                    (Types.consTag (),
                                                     let1 (Ty.tuple [Ty.int, dimsTy], M.Decon (Types.consTag (), dimsTy, ds), fn pair =>
                                                       let1 (dimsTy, M.Select (1, pair), fn tl =>
                                                         M.Case (tl, [
                                                           (Types.nilTag (), check1DStruct (fn () => M.Jump (jAcc, [])))
                                                         ], SOME (M.Jump (jAcc, []))))))
                                                  ], SOME (M.Jump (jAcc, []))))))
                                          end))))
                              | _ => slow ()
                            else
                              let1 (Ty.refTy dimsTy, M.Select (2, flds), fn dimsRef =>
                                let1 (dimsTy, prim1 ("ref_get", Ty.refTy dimsTy, dimsTy, dimsRef), fn ds =>
                                  case subAtoms of
                                    [s0] =>
                                      M.Case (ds, [
                                        (Types.consTag (),
                                         let1 (Ty.tuple [Ty.int, dimsTy], M.Decon (Types.consTag (), dimsTy, ds), fn pair =>
                                           let1 (Ty.int, M.Select (0, pair), fn d0 =>
                                             let1 (dimsTy, M.Select (1, pair), fn tl =>
                                               M.Case (tl, [
                                                 (Types.nilTag (),
                                                  withFixSub (s0, fn i0 =>
                                                    withBounds (i0, d0, fn () =>
                                                      if opName = "svref" orelse opName = "set-svref" then
                                                        let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, dataRef), fn dVal =>
                                                          M.Case (dVal, [
                                                            (Abi.tagArrDataT,
                                                             let1 (arrayTy clTy, M.Decon (Abi.tagArrDataT, arrDataTy, dVal), fn vec =>
                                                               guardNotStructT (vec, true, fn () =>
                                                                 if isSet then
                                                                   let val vA = valOf valAtomOpt in
                                                                     letU (prim3 ("array_update", arrayTy clTy, Ty.int, clTy, Ty.unit, vec, i0, vA),
                                                                       M.Jump (j, [vA]))
                                                                   end
                                                                 else
                                                                   let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, vec, i0), fn r =>
                                                                     M.Jump (j, [r])))))
                                                          ], SOME (slow ())))
                                                      else if opName = "char" orelse opName = "set-char"
                                                              orelse opName = "schar" orelse opName = "set-schar" then
                                                        let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, dataRef), fn dVal =>
                                                          M.Case (dVal, [
                                                            (Abi.tagArrDataChar,
                                                             let1 (arrayTy Ty.int, M.Decon (Abi.tagArrDataChar, arrDataTy, dVal), fn ivec =>
                                                               if isSet then
                                                                 let val vA = valOf valAtomOpt in
                                                                   emitCase (cx, env, vA, [
                                                                     (Abi.tagValChar,
                                                                      let1 (Ty.int, M.Decon (Abi.tagValChar, clTy, vA), fn ci =>
                                                                        letU (prim3 ("array_update", arrayTy Ty.int, Ty.int, Ty.int, Ty.unit, ivec, i0, ci),
                                                                          M.Jump (j, [vA]))))
                                                                   ], SOME (slow ()))
                                                                 end
                                                               else
                                                                 let1 (Ty.int, prim2 ("array_sub", arrayTy Ty.int, Ty.int, Ty.int, ivec, i0), fn ci =>
                                                                   let1 (clTy, M.Con (Abi.tagValChar, clTy, ci), fn r => M.Jump (j, [r])))))
                                                          ], SOME (slow ())))
                                                      else if opName = "bit" orelse opName = "set-bit"
                                                              orelse opName = "sbit" orelse opName = "set-sbit" then
                                                        let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, dataRef), fn dVal =>
                                                          M.Case (dVal, [
                                                            (Abi.tagArrDataBit,
                                                             let1 (bytesTy, M.Decon (Abi.tagArrDataBit, arrDataTy, dVal), fn bvec =>
                                                               if isSet then writeBitAt (bvec, i0, valOf valAtomOpt)
                                                               else readBitAt (bvec, i0)))
                                                          ], SOME (slow ())))
                                                      else
                                                        accessAnyData (dataRef, i0, true))))
                                               ], SOME (slow ()))))))
                                      ], SOME (slow ()))
                                  | [s0, s1] =>
                                      M.Case (ds, [
                                        (Types.consTag (),
                                         let1 (Ty.tuple [Ty.int, dimsTy], M.Decon (Types.consTag (), dimsTy, ds), fn pair0 =>
                                           let1 (Ty.int, M.Select (0, pair0), fn d0 =>
                                             let1 (dimsTy, M.Select (1, pair0), fn tl0 =>
                                               M.Case (tl0, [
                                                 (Types.consTag (),
                                                  let1 (Ty.tuple [Ty.int, dimsTy], M.Decon (Types.consTag (), dimsTy, tl0), fn pair1 =>
                                                    let1 (Ty.int, M.Select (0, pair1), fn d1 =>
                                                      let1 (dimsTy, M.Select (1, pair1), fn tl1 =>
                                                        M.Case (tl1, [
                                                          (Types.nilTag (),
                                                           withFixSub (s0, fn i0 =>
                                                             withFixSub (s1, fn i1 =>
                                                               withBounds (i0, d0, fn () =>
                                                                 withBounds (i1, d1, fn () =>
                                                                   let1 (Ty.int, prim2 ("int_mul", Ty.int, Ty.int, Ty.int, i0, d1), fn base =>
                                                                     let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, base, i1), fn rm =>
                                                                       if opName = "bit" orelse opName = "set-bit"
                                                                          orelse opName = "sbit" orelse opName = "set-sbit" then
                                                                         let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, dataRef), fn dVal =>
                                                                           M.Case (dVal, [
                                                                             (Abi.tagArrDataBit,
                                                                              let1 (bytesTy, M.Decon (Abi.tagArrDataBit, arrDataTy, dVal), fn bvec =>
                                                                                if isSet then writeBitAt (bvec, rm, valOf valAtomOpt)
                                                                                else readBitAt (bvec, rm)))
                                                                           ], SOME (slow ())))
                                                                       else
                                                                         accessAnyData (dataRef, rm, false))))))))
                                                        ], SOME (slow ()))))))
                                               ], SOME (slow ()))))))
                                      ], SOME (slow ()))
                                  | _ => slow ()))))
                      end)
                   ], SOME (slow ())))))))
        ], SOME (slow ()))))
    end

  and emitPrimOp (cx : ctx, env : env, nm : string, args : M.atom list, mvOut : bool,
                  k : M.atom -> M.exp) : M.exp =
    let
      val st = #st cx
      val clTy = #clTy st
      val refClTy = Ty.refTy clTy
      val tupleRefTy = Ty.tuple [refClTy, refClTy]

      fun withMvSingle (cont : M.atom -> M.exp) (a : M.atom) : M.exp =
        if mvOut then emitSetMvCount1 (cx, cont a) else cont a

      val finishSingle = withMvSingle k

      fun withJoin (mkBody : (M.atom -> M.exp) -> M.exp) : M.exp =
        let
          val j = fresh ()
          val rv = fresh ()
        in
          M.Join (j, [(rv, clTy)], finishSingle (aVar rv),
            mkBody (fn a => M.Jump (j, [a])))
        end

      fun slowCall (fnG : int, vecElems : M.atom list, isBool : bool, cont : M.atom -> M.exp) : M.exp =
        emitVector (clTy, aGlob (#gNil cx), vecElems, fn vec =>
          if isBool then
            let1 (Ty.bool, M.App (aGlob fnG, [vec]), fn b =>
              M.If (b, cont (aGlob (#gT cx)), cont (aGlob (#gNil cx))))
          else
            let1 (clTy, M.App (aGlob fnG, [vec]), cont))

      fun slowBoolCall (fnG : int, vecElems : M.atom list) : M.exp =
        withJoin (fn j => slowCall (fnG, vecElems, true, j))

      fun slowPrim (cont : M.atom -> M.exp) : M.exp =
        slowCall (rtPrimCall cx, immStrAtom (cx, nm) :: args, false, cont)

      fun emitTagPred (tags : int list, a : M.atom) : M.exp =
        withJoin (fn j =>
          emitCase (cx, env, a, List.map (fn t => (t, j (aGlob (#gT cx)))) tags,
            SOME (j (aGlob (#gNil cx)))))

      fun emitFloatArith2 (realOp : string, a : M.atom, b : M.atom, isDiv : bool, fallbackG : int) : M.exp =
        let val sfixMax = IntInf.fromInt 16777216 in
          withJoin (fn j =>
            let
              val jSlow = fresh ()
              fun slowReal () = slowCall (fallbackG, [a, b], false, j)
              fun slow () = M.Jump (jSlow, [])
              fun divGuard (bv : M.atom, cont : unit -> M.exp) : M.exp =
                if not isDiv then cont ()
                else
                  emitReal (0.0, fn z =>
                    let1 (Ty.bool, prim2 ("real_eq", realTy, realTy, Ty.bool, bv, z), fn isZ =>
                      M.If (isZ, slow (), cont ())))
              fun doDF (ar : M.atom, br : M.atom) : M.exp =
                divGuard (br, fn () =>
                  let1 (realTy, prim2 (realOp, realTy, realTy, realTy, ar, br), fn rf =>
                    let1 (clTy, M.Con (Abi.tagValDFloat, clTy, rf), j)))
              fun doSF (ar : M.atom, br : M.atom) : M.exp =
                divGuard (br, fn () =>
                  let1 (realTy, prim2 (realOp, realTy, realTy, realTy, ar, br), fn rf =>
                    let1 (realTy, prim1 ("real_to_single", realTy, realTy, rf), fn sf =>
                      let1 (clTy, M.Con (Abi.tagValSFloat, clTy, sf), j))))
              fun fixForSF (xi : M.atom, cont : M.atom -> M.exp) : M.exp =
                let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, xi, cIntInf (IntInf.~ sfixMax)), fn ok1 =>
                  M.If (ok1,
                    let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, xi, cIntInf sfixMax), fn ok2 =>
                      M.If (ok2,
                        let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, xi), fn dr =>
                          let1 (realTy, prim1 ("real_to_single", realTy, realTy, dr), cont)),
                        slow ())),
                    slow ()))
              fun fixArith () =
                if isDiv then slow ()
                else
                  let
                    val (lo, hi) = if realOp = "real_mul" then (mulSafeMin (), mulSafeMax ()) else (addSafeMin (), addSafeMax ())
                    val intOp = if realOp = "real_add" then "int_add" else if realOp = "real_sub" then "int_sub" else "int_mul"
                    fun inRange (x : M.atom, cont : unit -> M.exp) =
                      let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, x, cIntInf lo), fn ok1 =>
                        M.If (ok1,
                          let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, x, cIntInf hi), fn ok2 =>
                            M.If (ok2, cont (), slow ())),
                          slow ()))
                  in
                    let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                      let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, b), fn bi =>
                        inRange (ai, fn () =>
                          inRange (bi, fn () =>
                            let1 (Ty.int, prim2 (intOp, Ty.int, Ty.int, Ty.int, ai, bi), fn ri =>
                              let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ri), j))))))
                  end
            in
              M.Join (jSlow, [], slowReal (),
                emitCase (cx, env, a, [
                  (Abi.tagValFixnum,
                   emitCase (cx, env, b, [
                     (Abi.tagValFixnum, fixArith ()),
                     (Abi.tagValDFloat,
                      let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                        let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, ai), fn ar =>
                          let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, b), fn bf => doDF (ar, bf))))),
                     (Abi.tagValSFloat,
                      let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                        fixForSF (ai, fn ar =>
                          let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, b), fn bf => doSF (ar, bf)))))
                   ], SOME (slow ()))),
                  (Abi.tagValDFloat,
                   let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, a), fn af =>
                     emitCase (cx, env, b, [
                       (Abi.tagValDFloat, let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, b), fn bf => doDF (af, bf))),
                       (Abi.tagValSFloat, let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, b), fn bf => doDF (af, bf))),
                       (Abi.tagValFixnum,
                        let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, b), fn bi =>
                          let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, bi), fn br => doDF (af, br))))
                     ], SOME (slow ())))),
                  (Abi.tagValSFloat,
                   let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, a), fn af =>
                     emitCase (cx, env, b, [
                       (Abi.tagValDFloat, let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, b), fn bf => doDF (af, bf))),
                       (Abi.tagValSFloat, let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, b), fn bf => doSF (af, bf))),
                       (Abi.tagValFixnum,
                        let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, b), fn bi =>
                          fixForSF (bi, fn br => doSF (af, br))))
                     ], SOME (slow ()))))
                ], SOME (slow ())))
            end)
        end

      fun emitConsAtom (a : M.atom, b : M.atom, cont : M.atom -> M.exp) : M.exp =
        let1 (refClTy, prim1 ("ref_new", clTy, refClTy, a), fn ra =>
          let1 (refClTy, prim1 ("ref_new", clTy, refClTy, b), fn rd =>
            let1 (tupleRefTy, M.Tuple [ra, rd], fn tup =>
              let1 (clTy, M.Con (Abi.tagValCons, clTy, tup), cont))))

      fun emitListAtoms ([], acc, cont) = cont acc
        | emitListAtoms (x :: rest, acc, cont) =
            emitListAtoms (rest, acc, fn tail => emitConsAtom (x, tail, cont))
    in
      case (nm, args) of
        ("$box", [v]) =>
          emitConsAtom (v, aGlob (#gNil cx), finishSingle)
      | ("$box-ref", [b]) =>
          withJoin (fn j =>
            emitCase (cx, env, b, [
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, b), fn tup =>
                 let1 (refClTy, M.Select (0, tup), fn ra =>
                   let1 (clTy, prim1 ("ref_get", refClTy, clTy, ra), j))))
            ], SOME (slowPrim j)))
      | ("$box-set", [b, v]) =>
          withJoin (fn j =>
            emitCase (cx, env, b, [
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, b), fn tup =>
                 let1 (refClTy, M.Select (0, tup), fn ra =>
                   letU (prim2 ("ref_set", refClTy, clTy, Ty.unit, ra, v), j v))))
            ], SOME (slowPrim j)))
      | ("cons", [a, b]) => emitConsAtom (a, b, finishSingle)
      | ("$cons", [a, b]) => emitConsAtom (a, b, finishSingle)
      | ("car", [x]) =>
          withJoin (fn j =>
            emitCase (cx, env, x, [
              (Abi.tagValNil, j (aGlob (#gNil cx))),
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, x), fn tup =>
                 let1 (refClTy, M.Select (0, tup), fn ra =>
                   let1 (clTy, prim1 ("ref_get", refClTy, clTy, ra), j))))
            ], SOME (slowPrim j)))
      | ("$car", [x]) =>
          withJoin (fn j =>
            emitCase (cx, env, x, [
              (Abi.tagValNil, j (aGlob (#gNil cx))),
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, x), fn tup =>
                 let1 (refClTy, M.Select (0, tup), fn ra =>
                   let1 (clTy, prim1 ("ref_get", refClTy, clTy, ra), j))))
            ], SOME (slowPrim j)))
      | ("cdr", [x]) =>
          withJoin (fn j =>
            emitCase (cx, env, x, [
              (Abi.tagValNil, j (aGlob (#gNil cx))),
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, x), fn tup =>
                 let1 (refClTy, M.Select (1, tup), fn rd =>
                   let1 (clTy, prim1 ("ref_get", refClTy, clTy, rd), j))))
            ], SOME (slowPrim j)))
      | ("$cdr", [x]) =>
          withJoin (fn j =>
            emitCase (cx, env, x, [
              (Abi.tagValNil, j (aGlob (#gNil cx))),
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, x), fn tup =>
                 let1 (refClTy, M.Select (1, tup), fn rd =>
                   let1 (clTy, prim1 ("ref_get", refClTy, clTy, rd), j))))
            ], SOME (slowPrim j)))
      | ("rplaca", [x, v]) =>
          withJoin (fn j =>
            emitCase (cx, env, x, [
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, x), fn tup =>
                 let1 (refClTy, M.Select (0, tup), fn ra =>
                   letU (prim2 ("ref_set", refClTy, clTy, Ty.unit, ra, v), j x))))
            ], SOME (slowPrim j)))
      | ("rplacd", [x, v]) =>
          withJoin (fn j =>
            emitCase (cx, env, x, [
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, x), fn tup =>
                 let1 (refClTy, M.Select (1, tup), fn rd =>
                   letU (prim2 ("ref_set", refClTy, clTy, Ty.unit, rd, v), j x))))
            ], SOME (slowPrim j)))
      | ("list", xs) =>
          emitListAtoms (xs, aGlob (#gNil cx), finishSingle)
      | ("list*", []) => finishSingle (aGlob (#gNil cx))
      | ("list*", xs) =>
          let
            val revXs = List.rev xs
            val lastAtom = hd revXs
            val frontAtoms = List.rev (tl revXs)
          in
            emitListAtoms (frontAtoms, lastAtom, finishSingle)
          end
      | ("null", [x]) => emitTagPred ([Abi.tagValNil], x)
      | ("not", [x]) => emitTagPred ([Abi.tagValNil], x)
      | ("consp", [x]) => emitTagPred ([Abi.tagValCons], x)
      | ("atom", [x]) =>
          withJoin (fn j =>
            emitCase (cx, env, x, [(Abi.tagValCons, j (aGlob (#gNil cx)))],
              SOME (j (aGlob (#gT cx)))))
      | ("listp", [x]) => emitTagPred ([Abi.tagValCons, Abi.tagValNil], x)
      | ("symbolp", [x]) => emitTagPred ([Abi.tagValSym, Abi.tagValNil], x)
      | ("fixnump", [x]) => emitTagPred ([Abi.tagValFixnum], x)
      | ("integerp", [x]) => emitTagPred ([Abi.tagValFixnum, Abi.tagValBignum], x)
      | ("numberp", [x]) =>
          emitTagPred ([Abi.tagValFixnum, Abi.tagValBignum, Abi.tagValRat,
                        Abi.tagValSFloat, Abi.tagValDFloat, Abi.tagValComplex], x)
      | ("characterp", [x]) => emitTagPred ([Abi.tagValChar], x)
      | ("compiled-function-p", [x]) => emitTagPred ([Abi.tagValFun], x)
      | ("functionp", [x]) =>
          withJoin (fn j =>
            emitCase (cx, env, x, [
              (Abi.tagValFun, j (aGlob (#gT cx))),
              (Abi.tagValClos, slowPrim j)
            ], SOME (j (aGlob (#gNil cx)))))
      | ("$struct-instance-p", [x]) =>
          emitBoolToCl (cx, fn kb => emitStructInstancePBool (cx, env, x, kb), finishSingle)
      | ("$raw-svref", [x, idxA]) =>
          let
            val arrSt = #arrSt cx
            val arrTy = #arrTy arrSt
            val arrDataTy = #arrDataTy arrSt
            val arrElemTy = #arrElemTy arrSt
            val intOptTy = #intOptTy arrSt
            val arrOptTy = #arrOptTy arrSt
            val fieldsTy = Ty.tuple [Ty.bool, Ty.refTy arrDataTy, Ty.refTy dimsTy, Ty.refTy Ty.int,
                                     Ty.refTy arrOptTy, arrElemTy, Ty.refTy intOptTy, Ty.int, Ty.refTy Ty.int]
          in
            withJoin (fn j =>
              let
                val jSlow = fresh ()
                fun slowJump () = M.Jump (jSlow, [])
              in
                M.Join (jSlow, [], slowPrim j,
                  emitCase (cx, env, x, [
                    (Abi.tagValArr,
                     emitCase (cx, env, idxA, [
                       (Abi.tagValFixnum,
                        let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, idxA), fn i =>
                          let1 (arrTy, M.Decon (Abi.tagValArr, clTy, x), fn arrObj =>
                            let1 (fieldsTy, M.Decon (0, arrTy, arrObj), fn flds =>
                              let1 (Ty.refTy arrOptTy, M.Select (4, flds), fn dispRef =>
                                let1 (arrOptTy, prim1 ("ref_get", Ty.refTy arrOptTy, arrOptTy, dispRef), fn disp =>
                                  M.Case (disp, [
                                    (0,
                                     let1 (Ty.refTy arrDataTy, M.Select (1, flds), fn dRef =>
                                       let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, dRef), fn dVal =>
                                         M.Case (dVal, [
                                           (Abi.tagArrDataT,
                                            let1 (arrayTy clTy, M.Decon (Abi.tagArrDataT, arrDataTy, dVal), fn vec =>
                                              let1 (Ty.int, prim1 ("array_length", arrayTy clTy, Ty.int, vec), fn len =>
                                                let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, i, cInt 0), fn ge0 =>
                                                  M.If (ge0,
                                                    let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, i, len), fn lt =>
                                                      M.If (lt,
                                                        let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, vec, i), j),
                                                        slowJump ())),
                                                    slowJump ())))))
                                         ], SOME (slowJump ())))))
                                  ], SOME (slowJump ()))))))))
                     ], SOME (slowJump ())))
                  ], SOME (slowJump ())))
              end)
          end
      | ("aref", a :: subs) =>
          if List.length subs = 1 orelse List.length subs = 2 then
            emitArrayOp (cx, env, "aref", false, a, subs, NONE, slowPrim, finishSingle)
          else slowPrim finishSingle
      | ("set-aref", a :: restArgs) =>
          if List.length restArgs = 2 orelse List.length restArgs = 3 then
            let
              val rev = List.rev restArgs
              val v = hd rev
              val subs = List.rev (tl rev)
            in
              emitArrayOp (cx, env, "set-aref", true, a, subs, SOME v, slowPrim, finishSingle)
            end
          else slowPrim finishSingle
      | ("svref", [a, idx]) =>
          emitArrayOp (cx, env, "svref", false, a, [idx], NONE, slowPrim, finishSingle)
      | ("set-svref", [a, idx, v]) =>
          emitArrayOp (cx, env, "set-svref", true, a, [idx], SOME v, slowPrim, finishSingle)
      | ("char", [a, idx]) =>
          emitArrayOp (cx, env, "char", false, a, [idx], NONE, slowPrim, finishSingle)
      | ("set-char", [a, idx, v]) =>
          emitArrayOp (cx, env, "set-char", true, a, [idx], SOME v, slowPrim, finishSingle)
      | ("schar", [a, idx]) =>
          emitArrayOp (cx, env, "schar", false, a, [idx], NONE, slowPrim, finishSingle)
      | ("bit", a :: subs) =>
          if List.length subs = 1 orelse List.length subs = 2 then
            emitArrayOp (cx, env, "bit", false, a, subs, NONE, slowPrim, finishSingle)
          else slowPrim finishSingle
      | ("set-bit", a :: restArgs) =>
          if List.length restArgs = 2 orelse List.length restArgs = 3 then
            let
              val rev = List.rev restArgs
              val v = hd rev
              val subs = List.rev (tl rev)
            in
              emitArrayOp (cx, env, "set-bit", true, a, subs, SOME v, slowPrim, finishSingle)
            end
          else slowPrim finishSingle
      | ("sbit", a :: subs) =>
          if List.length subs = 1 orelse List.length subs = 2 then
            emitArrayOp (cx, env, "sbit", false, a, subs, NONE, slowPrim, finishSingle)
          else slowPrim finishSingle
      | ("row-major-aref", [a, idx]) =>
          emitArrayOp (cx, env, "row-major-aref", false, a, [idx], NONE, slowPrim, finishSingle)
      | ("set-row-major-aref", [a, idx, v]) =>
          emitArrayOp (cx, env, "set-row-major-aref", true, a, [idx], SOME v, slowPrim, finishSingle)
      | ("length", [x]) =>
          let
            val arrSt = #arrSt cx
            val arrTy = #arrTy arrSt
            val arrDataTy = #arrDataTy arrSt
            val arrElemTy = #arrElemTy arrSt
            val intOptTy = #intOptTy arrSt
            val arrOptTy = #arrOptTy arrSt
            val fieldsTy = Ty.tuple [Ty.bool, Ty.refTy arrDataTy, Ty.refTy dimsTy, Ty.refTy Ty.int,
                                     Ty.refTy arrOptTy, arrElemTy, Ty.refTy intOptTy, Ty.int, Ty.refTy Ty.int]
            fun slowRet () =
              emitVector (clTy, aGlob (#gNil cx), [immStrAtom (cx, "length"), x], fn vec =>
                M.Return (M.App (aGlob (rtPrimCall cx), [vec])))
          in
            withJoin (fn j =>
              let
                val jSlow = fresh ()
                fun goSlow () = M.Jump (jSlow, [])
              in
                M.Join (jSlow, [], slowPrim j,
                  emitCase (cx, env, x, [
                    (Abi.tagValNil, j (hoistFixAtom (cx, IntInf.fromInt 0))),
                    (Abi.tagValArr,
                     let1 (arrTy, M.Decon (Abi.tagValArr, clTy, x), fn arrObj =>
                       let1 (fieldsTy, M.Decon (0, arrTy, arrObj), fn flds =>
                         let1 (Ty.refTy dimsTy, M.Select (2, flds), fn dimsRef =>
                           let1 (dimsTy, prim1 ("ref_get", Ty.refTy dimsTy, dimsTy, dimsRef), fn ds =>
                             M.Case (ds, [
                               (Types.consTag (),
                                let1 (Ty.tuple [Ty.int, dimsTy], M.Decon (Types.consTag (), dimsTy, ds), fn pair =>
                                  let1 (Ty.int, M.Select (0, pair), fn d0 =>
                                    let1 (dimsTy, M.Select (1, pair), fn tl =>
                                      M.Case (tl, [
                                        (Types.nilTag (),
                                         let1 (Ty.refTy intOptTy, M.Select (6, flds), fn fpRef =>
                                           let1 (intOptTy, prim1 ("ref_get", Ty.refTy intOptTy, intOptTy, fpRef), fn fp =>
                                             M.Case (fp, [
                                               (0,
                                                let1 (Ty.refTy arrOptTy, M.Select (4, flds), fn dispRef =>
                                                  let1 (arrOptTy, prim1 ("ref_get", Ty.refTy arrOptTy, arrOptTy, dispRef), fn disp =>
                                                    M.Case (disp, [
                                                      (0,
                                                       let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, d0, cInt 3), fn is3 =>
                                                         M.If (is3,
                                                           let1 (Ty.refTy arrDataTy, M.Select (1, flds), fn dRef =>
                                                             let1 (arrDataTy, prim1 ("ref_get", Ty.refTy arrDataTy, arrDataTy, dRef), fn dVal =>
                                                               M.Case (dVal, [
                                                                 (Abi.tagArrDataT,
                                                                  let1 (arrayTy clTy, M.Decon (Abi.tagArrDataT, arrDataTy, dVal), fn vec =>
                                                                    let1 (Ty.int, prim1 ("array_length", arrayTy clTy, Ty.int, vec), fn vlen =>
                                                                      let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, vlen, cInt 3), fn vlen3 =>
                                                                        M.If (vlen3,
                                                                          let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, vec, cInt 0), fn el0 =>
                                                                            emitSymEqBool (cx, env, el0, aGlob (#gStructMarker cx), fn isM =>
                                                                              M.If (isM, goSlow (),
                                                                                let1 (clTy, M.Con (Abi.tagValFixnum, clTy, d0), j)))),
                                                                          goSlow ())))))
                                                               ], SOME (let1 (clTy, M.Con (Abi.tagValFixnum, clTy, d0), j))))),
                                                           let1 (clTy, M.Con (Abi.tagValFixnum, clTy, d0), j))))
                                                    ], SOME (goSlow ()))))),
                                               (1,
                                                let1 (Ty.int, M.Decon (1, intOptTy, fp), fn fpv =>
                                                  let1 (clTy, M.Con (Abi.tagValFixnum, clTy, fpv), j)))
                                             ], NONE))))
                                      ], SOME (goSlow ()))))))
                             ], SOME (goSlow ())))))))
                    , (Abi.tagValCons,
                       let
                         val loopF = fresh ()
                         val curV = fresh ()
                         val cntV = fresh ()
                         val loopDef : M.fundef = {
                           name = loopF,
                           label = SOME "cl$fast_length", place = NONE,
                           tyvars = [],
                           params = [(curV, clTy), (cntV, Ty.int)],
                           result = clTy,
                           body =
                             M.Case (aVar curV, [
                               (Abi.tagValNil,
                                M.Return (M.Con (Abi.tagValFixnum, clTy, aVar cntV))),
                               (Abi.tagValCons,
                                let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, aVar cntV, cInt 1024), fn ok =>
                                  M.If (ok,
                                    let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, aVar curV), fn tup =>
                                      let1 (refClTy, M.Select (1, tup), fn rd =>
                                        let1 (clTy, prim1 ("ref_get", refClTy, clTy, rd), fn next =>
                                          let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar cntV, cInt 1), fn cnt1 =>
                                            M.Return (M.App (aVar loopF, [next, cnt1])))))),
                                    slowRet ())))
                             ], SOME (slowRet ()))
                         }
                       in
                         M.Fun ([loopDef],
                           let1 (clTy, M.App (aVar loopF, [x, cInt 0]), j))
                       end)
                  ], SOME (goSlow ())))
              end)
          end
      | ("char-code", [x]) =>
          withJoin (fn j =>
            emitCase (cx, env, x, [
              (Abi.tagValChar,
               let1 (Ty.int, M.Decon (Abi.tagValChar, clTy, x), fn ci =>
                 let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ci), j)))
            ], SOME (slowPrim j)))
      | ("identity", [x]) => finishSingle x
      | ("eq", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitEqBool (cx, env, false, a, b, kb), finishSingle)
      | ("eql", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitEqBool (cx, env, true, a, b, kb), finishSingle)
      | ("equal", [a, b]) => slowBoolCall (rtEqual cx, [a, b])
      | ("equalp", [a, b]) => slowBoolCall (rtEqualp cx, [a, b])
      | ("zerop", [a]) =>
          emitBoolToCl (cx, fn kb => emitUnaryNumPredBool (cx, env, "zerop", a, kb), finishSingle)
      | ("plusp", [a]) =>
          emitBoolToCl (cx, fn kb => emitUnaryNumPredBool (cx, env, "plusp", a, kb), finishSingle)
      | ("minusp", [a]) =>
          emitBoolToCl (cx, fn kb => emitUnaryNumPredBool (cx, env, "minusp", a, kb), finishSingle)
      | ("evenp", [a]) =>
          emitBoolToCl (cx, fn kb => emitUnaryNumPredBool (cx, env, "evenp", a, kb), finishSingle)
      | ("oddp", [a]) =>
          emitBoolToCl (cx, fn kb => emitUnaryNumPredBool (cx, env, "oddp", a, kb), finishSingle)
      | ("1+", [a]) =>
          let val one = hoistFixAtom (cx, IntInf.fromInt 1) in
            withJoin (fn j =>
              let fun slow () = slowCall (rtNumAdd cx, [a, one], false, j) in
                emitCase (cx, env, a, [
                  (Abi.tagValFixnum,
                   let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                     let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, ai, cIntInf (fixMax ())), fn ok =>
                       M.If (ok,
                         let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, ai, cInt 1), fn ri =>
                           let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ri), j)),
                         slow ())))),
                  (Abi.tagValDFloat,
                   let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, a), fn af =>
                     emitReal (1.0, fn r1 =>
                       let1 (realTy, prim2 ("real_add", realTy, realTy, realTy, af, r1), fn rr =>
                         let1 (clTy, M.Con (Abi.tagValDFloat, clTy, rr), j))))),
                  (Abi.tagValSFloat,
                   let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, a), fn af =>
                     emitReal (1.0, fn r1 =>
                       let1 (realTy, prim2 ("real_add", realTy, realTy, realTy, af, r1), fn rr =>
                         let1 (realTy, prim1 ("real_to_single", realTy, realTy, rr), fn sf =>
                           let1 (clTy, M.Con (Abi.tagValSFloat, clTy, sf), j))))))
                ], SOME (slow ()))
              end)
          end
      | ("1-", [a]) =>
          let val one = hoistFixAtom (cx, IntInf.fromInt 1) in
            withJoin (fn j =>
              let fun slow () = slowCall (rtNumSub cx, [a, one], false, j) in
                emitCase (cx, env, a, [
                  (Abi.tagValFixnum,
                   let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                     let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, ai, cIntInf (fixMin ())), fn ok =>
                       M.If (ok,
                         let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, ai, cInt 1), fn ri =>
                           let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ri), j)),
                         slow ())))),
                  (Abi.tagValDFloat,
                   let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, a), fn af =>
                     emitReal (1.0, fn r1 =>
                       let1 (realTy, prim2 ("real_sub", realTy, realTy, realTy, af, r1), fn rr =>
                         let1 (clTy, M.Con (Abi.tagValDFloat, clTy, rr), j))))),
                  (Abi.tagValSFloat,
                   let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, a), fn af =>
                     emitReal (1.0, fn r1 =>
                       let1 (realTy, prim2 ("real_sub", realTy, realTy, realTy, af, r1), fn rr =>
                         let1 (realTy, prim1 ("real_to_single", realTy, realTy, rr), fn sf =>
                           let1 (clTy, M.Con (Abi.tagValSFloat, clTy, sf), j))))))
                ], SOME (slow ()))
              end)
          end
      | ("+", [a, b]) => emitFloatArith2 ("real_add", a, b, false, rtNumAdd cx)
      | ("$+", [a, b]) => emitFloatArith2 ("real_add", a, b, false, rtNumAdd cx)
      | ("-", [a, b]) => emitFloatArith2 ("real_sub", a, b, false, rtNumSub cx)
      | ("$-", [a, b]) => emitFloatArith2 ("real_sub", a, b, false, rtNumSub cx)
      | ("-", [a]) =>
          withJoin (fn j =>
            let fun slow () = slowCall (rtNumSub cx, [a], false, j) in
              emitCase (cx, env, a, [
                (Abi.tagValFixnum,
                 let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                   let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, ai, cIntInf (fixMin ())), fn ok =>
                     M.If (ok,
                       let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, cInt 0, ai), fn ri =>
                         let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ri), j)),
                       slow ())))),
                (Abi.tagValDFloat,
                 let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, a), fn af =>
                   let1 (realTy, prim1 ("real_neg", realTy, realTy, af), fn rf =>
                     let1 (clTy, M.Con (Abi.tagValDFloat, clTy, rf), j)))),
                (Abi.tagValSFloat,
                 let1 (realTy, M.Decon (Abi.tagValSFloat, clTy, a), fn af =>
                   let1 (realTy, prim1 ("real_neg", realTy, realTy, af), fn rf =>
                     let1 (clTy, M.Con (Abi.tagValSFloat, clTy, rf), j))))
              ], SOME (slow ()))
            end)
      | ("*", [a, b]) => emitFloatArith2 ("real_mul", a, b, false, rtNumMul cx)
      | ("$*", [a, b]) => emitFloatArith2 ("real_mul", a, b, false, rtNumMul cx)
      | ("/", [a, b]) => emitFloatArith2 ("real_div", a, b, true, rtNumDiv cx)
      | ("+", []) => finishSingle (hoistFixAtom (cx, IntInf.fromInt 0))
      | ("*", []) => finishSingle (hoistFixAtom (cx, IntInf.fromInt 1))
      | ("+", _) => slowCall (rtNumAdd cx, args, false, finishSingle)
      | ("-", _) => slowCall (rtNumSub cx, args, false, finishSingle)
      | ("*", _) => slowCall (rtNumMul cx, args, false, finishSingle)
      | ("/", _ :: _) => slowCall (rtNumDiv cx, args, false, finishSingle)
      | ("=", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitNumCmpBool (cx, env, "imm_eq", "real_eq", false, a, b, rtNumEq cx, kb), finishSingle)
      | ("$=", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitNumCmpBool (cx, env, "imm_eq", "real_eq", false, a, b, rtNumEq cx, kb), finishSingle)
      | ("/=", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitNumCmpBool (cx, env, "imm_eq", "real_eq", true, a, b, rtNumEq cx, kb), finishSingle)
      | ("<", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitNumCmpBool (cx, env, "int_lt", "real_lt", false, a, b, rtNumLt cx, kb), finishSingle)
      | ("$<", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitNumCmpBool (cx, env, "int_lt", "real_lt", false, a, b, rtNumLt cx, kb), finishSingle)
      | (">", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitNumCmpBool (cx, env, "int_gt", "real_gt", false, a, b, rtNumGt cx, kb), finishSingle)
      | ("$>", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitNumCmpBool (cx, env, "int_gt", "real_gt", false, a, b, rtNumGt cx, kb), finishSingle)
      | ("<=", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitNumCmpBool (cx, env, "int_le", "real_le", false, a, b, rtNumLe cx, kb), finishSingle)
      | ("$<=", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitNumCmpBool (cx, env, "int_le", "real_le", false, a, b, rtNumLe cx, kb), finishSingle)
      | (">=", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitNumCmpBool (cx, env, "int_ge", "real_ge", false, a, b, rtNumGe cx, kb), finishSingle)
      | ("$>=", [a, b]) =>
          emitBoolToCl (cx, fn kb => emitNumCmpBool (cx, env, "int_ge", "real_ge", false, a, b, rtNumGe cx, kb), finishSingle)
      | ("=", _) => slowBoolCall (rtNumEq cx, args)
      | ("<", _) => slowBoolCall (rtNumLt cx, args)
      | (">", _) => slowBoolCall (rtNumGt cx, args)
      | ("<=", _) => slowBoolCall (rtNumLe cx, args)
      | (">=", _) => slowBoolCall (rtNumGe cx, args)
      | ("$handler-bind", [pairs, thunk]) =>
          emitVector (clTy, aGlob (#gNil cx), [pairs, thunk], fn vec =>
            let1 (clTy, M.App (aGlob (rtHandlerBind cx), [vec]), k))
      | ("$restart-bind", [pairs, thunk]) =>
          emitVector (clTy, aGlob (#gNil cx), [pairs, thunk], fn vec =>
            let1 (clTy, M.App (aGlob (rtRestartBind cx), [vec]), k))
      | ("apply", fnA :: restArgs) =>
          let
            fun buildApplyList ([], acc) = acc
              | buildApplyList ([lastArg], _) = lastArg
              | buildApplyList (x :: xs, _) = x
            fun emitApplyList ([], cont) = cont (aGlob (#gNil cx))
              | emitApplyList ([lastArg], cont) = cont lastArg
              | emitApplyList (x :: xs, cont) =
                  emitApplyList (xs, fn tail => emitConsAtom (x, tail, cont))
            val _ = buildApplyList
          in
            emitApplyList (restArgs, fn argListAtom =>
              emitVector (clTy, aGlob (#gNil cx), [fnA, argListAtom], fn vec =>
                let1 (clTy, M.App (aGlob (rtApply cx), [vec]), k)))
          end
      | ("$apply", [fnA, argListAtom]) =>
          emitVector (clTy, aGlob (#gNil cx), [fnA, argListAtom], fn vec =>
            let1 (clTy, M.App (aGlob (rtApply cx), [vec]), k))
      | ("funcall", fnA :: restArgs) => emitCallClFun (cx, mvOut, fnA, restArgs, k)
      | ("$funcall", fnA :: restArgs) => emitCallClFun (cx, mvOut, fnA, restArgs, k)
      | ("$defun", [nmAtom, fnAtom]) => emitSetfFunDispatch (cx, "$defun", nmAtom, SOME fnAtom, finishSingle)
      | ("$set-fdefinition", [nmAtom, fnAtom]) =>
          emitSetfFunDispatch (cx, "$set-fdefinition", nmAtom, SOME fnAtom, finishSingle)
      | ("$fdefinition", [nmAtom]) => emitSetfFunDispatch (cx, "$fdefinition", nmAtom, NONE, finishSingle)
      | ("%clos-instance-p", [x]) => emitTagPred ([Abi.tagValClos], x)
      | ("%clos-ensure-current", [inst]) =>
          withJoin (fn j =>
            emitCase (cx, env, inst, [
              (Abi.tagValClos,
               let1 (Ty.int, M.App (aGlob (rtClosEnsureCurrent cx), [inst]), fn wid =>
                 let1 (clTy, M.Con (Abi.tagValFixnum, clTy, wid), fn r => j r)))
            ], SOME (slowPrim j)))
      | ("%clos-instance-class", [inst]) =>
          withJoin (fn j =>
            emitCase (cx, env, inst, [
              (Abi.tagValClos,
               let1 (clTy, M.App (aGlob (rtClosInstanceClass cx), [inst]), fn cls => j cls))
            ], SOME (slowPrim j)))
      | ("%clos-pic4-dispatch", [picIdV, a0]) =>
          let
            val j = fresh ()
            val rv = fresh ()
          in
            M.Join (j, [(rv, clTy)], k (aVar rv),
              emitCase (cx, env, picIdV, [
                (Abi.tagValFixnum,
                 let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, picIdV), fn pidInt =>
                   let1 (Ty.refTy Ty.int, M.App (aGlob (rtClosPicIdRef cx), [M.Unit]), fn pidRef =>
                     letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, pidRef, pidInt),
                       let1 (clTy, M.App (aGlob (rtClosPic4_1 cx), [a0]), fn r => M.Jump (j, [r]))))))
              ], SOME (slowPrim (fn r => M.Jump (j, [r])))))
          end
      | ("%clos-pic4-dispatch", [picIdV, a0, a1]) =>
          let
            val j = fresh ()
            val rv = fresh ()
          in
            M.Join (j, [(rv, clTy)], k (aVar rv),
              emitCase (cx, env, picIdV, [
                (Abi.tagValFixnum,
                 let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, picIdV), fn pidInt =>
                   let1 (Ty.refTy Ty.int, M.App (aGlob (rtClosPicIdRef cx), [M.Unit]), fn pidRef =>
                     letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, pidRef, pidInt),
                       let1 (Ty.refTy clTy, M.App (aGlob (rtClosArg1Ref cx), [M.Unit]), fn arg1Ref =>
                         letU (prim2 ("ref_set", Ty.refTy clTy, clTy, Ty.unit, arg1Ref, a0),
                           let1 (clTy, M.App (aGlob (rtClosPic4_2 cx), [a1]), fn r => M.Jump (j, [r]))))))))
              ], SOME (slowPrim (fn r => M.Jump (j, [r])))))
          end
      | ("%clos-slot-ref-or", [inst, idxV, fallback]) =>
          withJoin (fn j =>
            let
              val jSlow = fresh ()
              fun slow () = M.Jump (jSlow, [])
            in
              M.Join (jSlow, [], slowPrim j,
                emitCase (cx, env, inst, [
                  (Abi.tagValClos,
                   emitCase (cx, env, idxV, [
                     (Abi.tagValFixnum,
                      let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, idxV), fn idxI =>
                        let1 (arrayTy clTy, M.App (aGlob (rtClosSlots cx), [inst]), fn slots =>
                          let1 (Ty.int, prim1 ("array_length", arrayTy clTy, Ty.int, slots), fn len =>
                            let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, idxI, cInt 0), fn ge0 =>
                              M.If (ge0,
                                let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, idxI, len), fn lt =>
                                  M.If (lt,
                                    let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, slots, idxI), fn sv =>
                                      M.Case (sv, [
                                        (Abi.tagValUnbound, j fallback)
                                      ], SOME (j sv))),
                                    slow ())),
                                slow ()))))))
                   ], SOME (slow ())))
                ], SOME (slow ())))
            end)
      | ("%clos-slot-set-at", [inst, idxV, newVal]) =>
          withJoin (fn j =>
            let
              val jSlow = fresh ()
              fun slow () = M.Jump (jSlow, [])
            in
              M.Join (jSlow, [], slowPrim j,
                emitCase (cx, env, inst, [
                  (Abi.tagValClos,
                   emitCase (cx, env, idxV, [
                     (Abi.tagValFixnum,
                      let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, idxV), fn idxI =>
                        let1 (arrayTy clTy, M.App (aGlob (rtClosSlots cx), [inst]), fn slots =>
                          let1 (Ty.int, prim1 ("array_length", arrayTy clTy, Ty.int, slots), fn len =>
                            let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, idxI, cInt 0), fn ge0 =>
                              M.If (ge0,
                                let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, idxI, len), fn lt =>
                                  M.If (lt,
                                    letU (prim3 ("array_update", arrayTy clTy, Ty.int, clTy, Ty.unit, slots, idxI, newVal),
                                      j newVal),
                                    slow ())),
                                slow ()))))))
                   ], SOME (slow ())))
                ], SOME (slow ())))
            end)
      | ("%clos-slot-boundp-at", [inst, idxV]) =>
          withJoin (fn j =>
            let
              val jSlow = fresh ()
              fun slow () = M.Jump (jSlow, [])
            in
              M.Join (jSlow, [], slowPrim j,
                emitCase (cx, env, inst, [
                  (Abi.tagValClos,
                   emitCase (cx, env, idxV, [
                     (Abi.tagValFixnum,
                      let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, idxV), fn idxI =>
                        let1 (arrayTy clTy, M.App (aGlob (rtClosSlots cx), [inst]), fn slots =>
                          let1 (Ty.int, prim1 ("array_length", arrayTy clTy, Ty.int, slots), fn len =>
                            let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, idxI, cInt 0), fn ge0 =>
                              M.If (ge0,
                                let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, idxI, len), fn lt =>
                                  M.If (lt,
                                    let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, slots, idxI), fn sv =>
                                      M.Case (sv, [
                                        (Abi.tagValUnbound, j (aGlob (#gNil cx)))
                                      ], SOME (j (aGlob (#gT cx))))),
                                    slow ())),
                                slow ()))))))
                   ], SOME (slow ())))
                ], SOME (slow ())))
            end)
      | _ =>
          if isSingleValuePrim nm andalso mvOut then slowPrim finishSingle
          else slowPrim k
    end

  and loopVarTy (LKVal : loop_kind) (clTy : Ty.ty) : Ty.ty = clTy
    | loopVarTy LKInt _ = Ty.int
    | loopVarTy LKReal _ = realTy

  and updateLoopVarInEnv (env : env, clVar : int, newCur : M.atom) : env =
    let
      val vars' =
        case IntMap.find (#vars env, clVar) of
          SOME (VBLoopCell {cell, kind, ...}) =>
            IntMap.insert (#vars env, clVar, VBLoopCell {cell = cell, kind = kind, cur = newCur})
        | _ => #vars env
      val loops' =
        List.map (fn lp =>
          {tbId = #tbId lp,
           depth = #depth lp,
           jLoop = #jLoop lp,
           nSegs = #nSegs lp,
           vars = List.map (fn lv =>
             if #clVar lv = clVar then
               {clVar = #clVar lv, cell = #cell lv, kind = #kind lv, cur = newCur}
             else lv) (#vars lp)}) (#activeLoops env)
    in
      {vars = vars',
       blocks = #blocks env,
       tagbodies = #tagbodies env,
       goTargets = #goTargets env,
       knownTags = #knownTags env,
       inHandleDepth = #inHandleDepth env,
       insideFun = #insideFun env,
       activeLoops = loops'}
    end

  and curLoopAtom (env : env, clVar : int, fallback : M.atom) : M.atom =
    case IntMap.find (#vars env, clVar) of
      SOME (VBLoopCell {cur, ...}) => cur
    | _ => fallback

  and loopJoinSpecs (clTy : Ty.ty, loops : active_loop list) : (int * int * Ty.ty) list =
    List.concat (List.map (fn lp =>
      List.map (fn lv => (#clVar lv, fresh (), loopVarTy (#kind lv) clTy)) (#vars lp)) loops)

  and loopJoinCurAtoms (env : env, loops : active_loop list) : M.atom list =
    List.concat (List.map (fn lp =>
      List.map (fn lv => curLoopAtom (env, #clVar lv, #cur lv)) (#vars lp)) loops)

  and flushLoopsToCells (cx : ctx, env : env, minDepth : int, cont : M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      val refClTy = Ty.refTy clTy
      fun writeOne ({clVar, cell, kind, cur} : loop_var_spec, rest : M.exp) : M.exp =
        let val c = curLoopAtom (env, clVar, cur) in
          case kind of
            LKVal => letU (prim2 ("ref_set", refClTy, clTy, Ty.unit, cell, c), rest)
          | LKInt =>
              let1 (clTy, M.Con (Abi.tagValFixnum, clTy, c), fn boxed =>
                letU (prim2 ("ref_set", refClTy, clTy, Ty.unit, cell, boxed), rest))
          | LKReal =>
              let1 (clTy, M.Con (Abi.tagValDFloat, clTy, c), fn boxed =>
                letU (prim2 ("ref_set", refClTy, clTy, Ty.unit, cell, boxed), rest))
        end
      val toFlush =
        List.concat (List.map #vars
          (List.filter (fn lp => #depth lp >= minDepth) (#activeLoops env)))
    in
      List.foldr writeOne cont toFlush
    end

  and expHasGoTo (tbId : int, e : C.cl_exp) : bool =
    case e of
      C.Lit _ => false
    | C.LexRef _ => false
    | C.LexSet (_, r) => expHasGoTo (tbId, r)
    | C.SpecRef _ => false
    | C.SpecSet (_, r) => expHasGoTo (tbId, r)
    | C.SpecBind (bs, b) => List.exists (fn (_, r) => expHasGoTo (tbId, r)) bs orelse expHasGoTo (tbId, b)
    | C.Progv (a, b, c) => expHasGoTo (tbId, a) orelse expHasGoTo (tbId, b) orelse expHasGoTo (tbId, c)
    | C.FunRef _ => false
    | C.Lam _ => false
    | C.App (f, args, _) => expHasGoTo (tbId, f) orelse List.exists (fn a => expHasGoTo (tbId, a)) args
    | C.MVCall (f, args, _) => expHasGoTo (tbId, f) orelse List.exists (fn a => expHasGoTo (tbId, a)) args
    | C.MVProg1 (f, rest) => expHasGoTo (tbId, f) orelse List.exists (fn a => expHasGoTo (tbId, a)) rest
    | C.Values es => List.exists (fn a => expHasGoTo (tbId, a)) es
    | C.If (c, t, f) => expHasGoTo (tbId, c) orelse expHasGoTo (tbId, t) orelse expHasGoTo (tbId, f)
    | C.Progn es => List.exists (fn a => expHasGoTo (tbId, a)) es
    | C.Let (bs, b) => List.exists (fn (_, r) => expHasGoTo (tbId, r)) bs orelse expHasGoTo (tbId, b)
    | C.Labels (_, b) => expHasGoTo (tbId, b)
    | C.Block {body, ...} => expHasGoTo (tbId, body)
    | C.ReturnFrom {value, ...} => expHasGoTo (tbId, value)
    | C.Tagbody {entry, segments, ...} =>
        expHasGoTo (tbId, entry) orelse List.exists (fn (_, _, b) => expHasGoTo (tbId, b)) segments
    | C.Go {tagbodyId, ...} => tagbodyId = tbId
    | C.Catch (t, b, _) => expHasGoTo (tbId, t) orelse expHasGoTo (tbId, b)
    | C.Throw (t, v, _) => expHasGoTo (tbId, t) orelse expHasGoTo (tbId, v)
    | C.UnwindProtect (p, c, _) => expHasGoTo (tbId, p) orelse expHasGoTo (tbId, c)
    | C.LoadTimeValue _ => false
    | C.PrimOp (_, args, _) => List.exists (fn a => expHasGoTo (tbId, a)) args

  and collectVarsMentioned (e : C.cl_exp, s : IntSet.set ref) : unit =
    case e of
      C.Lit _ => ()
    | C.LexRef v => s := IntSet.add (!s, v)
    | C.LexSet (v, r) => (s := IntSet.add (!s, v); collectVarsMentioned (r, s))
    | C.SpecRef _ => ()
    | C.SpecSet (_, r) => collectVarsMentioned (r, s)
    | C.SpecBind (bs, b) => (List.app (fn (_, r) => collectVarsMentioned (r, s)) bs; collectVarsMentioned (b, s))
    | C.Progv (a, b, c) => (collectVarsMentioned (a, s); collectVarsMentioned (b, s); collectVarsMentioned (c, s))
    | C.FunRef _ => ()
    | C.Lam _ => ()
    | C.App (f, args, _) => (collectVarsMentioned (f, s); List.app (fn a => collectVarsMentioned (a, s)) args)
    | C.MVCall (f, args, _) => (collectVarsMentioned (f, s); List.app (fn a => collectVarsMentioned (a, s)) args)
    | C.MVProg1 (f, rest) => (collectVarsMentioned (f, s); List.app (fn a => collectVarsMentioned (a, s)) rest)
    | C.Values es => List.app (fn a => collectVarsMentioned (a, s)) es
    | C.If (c, t, f) => (collectVarsMentioned (c, s); collectVarsMentioned (t, s); collectVarsMentioned (f, s))
    | C.Progn es => List.app (fn a => collectVarsMentioned (a, s)) es
    | C.Let (bs, b) => (List.app (fn (_, r) => collectVarsMentioned (r, s)) bs; collectVarsMentioned (b, s))
    | C.Labels (bs, b) => (List.app (fn (_, {body, ...}) => collectVarsMentioned (body, s)) bs; collectVarsMentioned (b, s))
    | C.Block {body, ...} => collectVarsMentioned (body, s)
    | C.ReturnFrom {value, ...} => collectVarsMentioned (value, s)
    | C.Tagbody {entry, segments, ...} =>
        (collectVarsMentioned (entry, s); List.app (fn (_, _, b) => collectVarsMentioned (b, s)) segments)
    | C.Go _ => ()
    | C.Catch (t, b, _) => (collectVarsMentioned (t, s); collectVarsMentioned (b, s))
    | C.Throw (t, v, _) => (collectVarsMentioned (t, s); collectVarsMentioned (v, s))
    | C.UnwindProtect (p, c, _) => (collectVarsMentioned (p, s); collectVarsMentioned (c, s))
    | C.LoadTimeValue _ => ()
    | C.PrimOp (_, args, _) => List.app (fn a => collectVarsMentioned (a, s)) args

  and lowerCond (cx : ctx) (env : env) (allowLift : bool) (condExp : C.cl_exp)
                (onTrue : env -> M.exp) (onFalse : env -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
      val opaqueTy = #clOpaqueTy (#st cx)
      fun tryIntAtom (e : env, x : C.cl_exp) : M.atom option =
        case x of
          C.Lit (C.CFix z) => if fitsFixnum z then SOME (cIntInf z) else NONE
        | C.LexRef v =>
            (case IntMap.find (#vars e, v) of
               SOME (VBLoopCell {kind = LKInt, cur, ...}) => SOME cur
             | _ => NONE)
        | _ => NONE
      fun tryRealAtom (e : env, x : C.cl_exp) : M.atom option =
        case x of
          C.LexRef v =>
            (case IntMap.find (#vars e, v) of
               SOME (VBLoopCell {kind = LKReal, cur, ...}) => SOME cur
             | _ => NONE)
        | _ => NONE
      fun emitTagSetBool (x : M.atom, tags : int list, kB : M.atom -> M.exp) : M.exp =
        let
          val j = fresh ()
          val bv = fresh ()
        in
          M.Join (j, [(bv, Ty.bool)], kB (aVar bv),
            emitCase (cx, env, x, List.map (fn t => (t, M.Jump (j, [cBool true]))) tags,
              SOME (M.Jump (j, [cBool false]))))
        end
      fun condTagCheck (xExp : C.cl_exp, tag : int, invert : bool) =
        lowerExpE cx env allowLift false xExp (fn env1 => fn xA =>
          if invert then
            emitCase (cx, env1, xA, [(tag, onFalse (noteTag (env1, xA, tag)))], SOME (onTrue env1))
          else
            emitCase (cx, env1, xA, [(tag, onTrue (noteTag (env1, xA, tag)))], SOME (onFalse env1)))
      fun cmpAux (fixOp, realOp, invert, fallbackG, aExp, bExp) =
        case (tryIntAtom (env, aExp), tryIntAtom (env, bExp)) of
          (SOME ai, SOME bi) =>
            let1 (Ty.bool, prim2 (fixOp, Ty.int, Ty.int, Ty.bool, ai, bi), fn b =>
              if invert then M.If (b, onFalse env, onTrue env)
              else M.If (b, onTrue env, onFalse env))
        | (SOME ai, NONE) =>
            lowerExpE cx env allowLift false bExp (fn env1 => fn bA =>
              let
                val jRes = fresh ()
                val bv = fresh ()
              in
                M.Join (jRes, [(bv, Ty.bool)], M.If (aVar bv, onTrue env1, onFalse env1),
                  emitCase (cx, env1, bA, [
                    (Abi.tagValFixnum,
                     let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, bA), fn bi =>
                       let1 (Ty.bool, prim2 (fixOp, Ty.int, Ty.int, Ty.bool, ai, bi), fn res =>
                         if invert then M.If (res, M.Jump (jRes, [cBool false]), M.Jump (jRes, [cBool true]))
                         else M.Jump (jRes, [res]))))
                  ], SOME (let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ai), fn aBox =>
                            emitNumCmpBool (cx, env1, fixOp, realOp, invert, aBox, bA, fallbackG, fn res =>
                              M.Jump (jRes, [res]))))))
              end)
        | (NONE, SOME bi) =>
            lowerExpE cx env allowLift false aExp (fn env1 => fn aA =>
              let
                val jRes = fresh ()
                val bv = fresh ()
              in
                M.Join (jRes, [(bv, Ty.bool)], M.If (aVar bv, onTrue env1, onFalse env1),
                  emitCase (cx, env1, aA, [
                    (Abi.tagValFixnum,
                     let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, aA), fn ai =>
                       let1 (Ty.bool, prim2 (fixOp, Ty.int, Ty.int, Ty.bool, ai, bi), fn res =>
                         if invert then M.If (res, M.Jump (jRes, [cBool false]), M.Jump (jRes, [cBool true]))
                         else M.Jump (jRes, [res]))))
                  ], SOME (let1 (clTy, M.Con (Abi.tagValFixnum, clTy, bi), fn bBox =>
                            emitNumCmpBool (cx, env1, fixOp, realOp, invert, aA, bBox, fallbackG, fn res =>
                              M.Jump (jRes, [res]))))))
              end)
        | (NONE, NONE) =>
            (case (tryRealAtom (env, aExp), tryRealAtom (env, bExp)) of
               (SOME ar, SOME br) =>
                 let1 (Ty.bool, prim2 (realOp, realTy, realTy, Ty.bool, ar, br), fn res =>
                   if invert then M.If (res, onFalse env, onTrue env)
                   else M.If (res, onTrue env, onFalse env))
             | _ =>
                 lowerListE cx env allowLift [aExp, bExp] (fn env1 => fn [aA, bA] =>
                   emitNumCmpBool (cx, env1, fixOp, realOp, invert, aA, bA, fallbackG, fn res =>
                     M.If (res, onTrue env1, onFalse env1))
                   | _ => raise LowerError "unreachable"))
    in
      case condExp of
        C.PrimOp ("null", [x], _) => lowerCond cx env allowLift x onFalse onTrue
      | C.PrimOp ("not", [x], _) => lowerCond cx env allowLift x onFalse onTrue
      | C.PrimOp ("consp", [x], _) => condTagCheck (x, Abi.tagValCons, false)
      | C.PrimOp ("atom", [x], _) => condTagCheck (x, Abi.tagValCons, true)
      | C.PrimOp ("fixnump", [x], _) => condTagCheck (x, Abi.tagValFixnum, false)
      | C.PrimOp ("characterp", [x], _) => condTagCheck (x, Abi.tagValChar, false)
      | C.PrimOp ("compiled-function-p", [x], _) => condTagCheck (x, Abi.tagValFun, false)
      | C.PrimOp ("%clos-instance-p", [x], _) => condTagCheck (x, Abi.tagValClos, false)
      | C.App (C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "COMPILED-FUNCTION-P"}), [x], _) =>
          condTagCheck (x, Abi.tagValFun, false)
      | C.PrimOp ("listp", [x], _) =>
          lowerExpE cx env allowLift false x (fn env1 => fn xA =>
            emitTagSetBool (xA, [Abi.tagValCons, Abi.tagValNil], fn b => M.If (b, onTrue env1, onFalse env1)))
      | C.PrimOp ("symbolp", [x], _) =>
          lowerExpE cx env allowLift false x (fn env1 => fn xA =>
            emitTagSetBool (xA, [Abi.tagValSym, Abi.tagValNil], fn b => M.If (b, onTrue env1, onFalse env1)))
      | C.PrimOp ("integerp", [x], _) =>
          lowerExpE cx env allowLift false x (fn env1 => fn xA =>
            emitTagSetBool (xA, [Abi.tagValFixnum, Abi.tagValBignum], fn b => M.If (b, onTrue env1, onFalse env1)))
      | C.PrimOp ("numberp", [x], _) =>
          lowerExpE cx env allowLift false x (fn env1 => fn xA =>
            emitTagSetBool (xA, [Abi.tagValFixnum, Abi.tagValBignum, Abi.tagValRat,
                                 Abi.tagValSFloat, Abi.tagValDFloat, Abi.tagValComplex],
              fn b => M.If (b, onTrue env1, onFalse env1)))
      | C.PrimOp ("$struct-instance-p", [x], _) =>
          lowerExpE cx env allowLift false x (fn env1 => fn xA =>
            emitStructInstancePBool (cx, env1, xA, fn b => M.If (b, onTrue env1, onFalse env1)))
      | C.App (C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "%STRUCT-SUBTYPE-P"}), [objExp, C.Lit (C.CSym sr)], _) =>
          lowerExpE cx env allowLift false objExp (fn env1 => fn objA =>
            emitStructSubtypePBool (cx, env1, objA, internSymRef (cx, sr), fn b => M.If (b, onTrue env1, onFalse env1)))
      | C.PrimOp ("=", [a, b], _) => cmpAux ("imm_eq", "real_eq", false, rtNumEq cx, a, b)
      | C.PrimOp ("$=", [a, b], _) => cmpAux ("imm_eq", "real_eq", false, rtNumEq cx, a, b)
      | C.PrimOp ("/=", [a, b], _) => cmpAux ("imm_eq", "real_eq", true, rtNumEq cx, a, b)
      | C.PrimOp ("<", [a, b], _) => cmpAux ("int_lt", "real_lt", false, rtNumLt cx, a, b)
      | C.PrimOp ("$<", [a, b], _) => cmpAux ("int_lt", "real_lt", false, rtNumLt cx, a, b)
      | C.PrimOp (">", [a, b], _) => cmpAux ("int_gt", "real_gt", false, rtNumGt cx, a, b)
      | C.PrimOp ("$>", [a, b], _) => cmpAux ("int_gt", "real_gt", false, rtNumGt cx, a, b)
      | C.PrimOp ("<=", [a, b], _) => cmpAux ("int_le", "real_le", false, rtNumLe cx, a, b)
      | C.PrimOp ("$<=", [a, b], _) => cmpAux ("int_le", "real_le", false, rtNumLe cx, a, b)
      | C.PrimOp (">=", [a, b], _) => cmpAux ("int_ge", "real_ge", false, rtNumGe cx, a, b)
      | C.PrimOp ("$>=", [a, b], _) => cmpAux ("int_ge", "real_ge", false, rtNumGe cx, a, b)
      | C.PrimOp ("eq", [a, b], _) =>
          lowerListE cx env allowLift [a, b] (fn env1 => fn [aA, bA] =>
            emitEqBool (cx, env1, false, aA, bA, fn res => M.If (res, onTrue env1, onFalse env1))
            | _ => raise LowerError "unreachable")
      | C.PrimOp ("eql", [a, b], _) =>
          lowerListE cx env allowLift [a, b] (fn env1 => fn [aA, bA] =>
            emitEqBool (cx, env1, true, aA, bA, fn res => M.If (res, onTrue env1, onFalse env1))
            | _ => raise LowerError "unreachable")
      | C.App (C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "EQ"}), [a, b], _) =>
          lowerListE cx env allowLift [a, b] (fn env1 => fn [aA, bA] =>
            emitEqBool (cx, env1, false, aA, bA, fn res => M.If (res, onTrue env1, onFalse env1))
            | _ => raise LowerError "unreachable")
      | C.App (C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "EQL"}), [a, b], _) =>
          lowerListE cx env allowLift [a, b] (fn env1 => fn [aA, bA] =>
            emitEqBool (cx, env1, true, aA, bA, fn res => M.If (res, onTrue env1, onFalse env1))
            | _ => raise LowerError "unreachable")
      | C.PrimOp ("zerop", [a], _) =>
          (case tryIntAtom (env, a) of
             SOME ai => let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ai, cInt 0), fn res =>
                          M.If (res, onTrue env, onFalse env))
           | NONE =>
               lowerExpE cx env allowLift false a (fn env1 => fn aA =>
                 emitUnaryNumPredBool (cx, env1, "zerop", aA, fn res => M.If (res, onTrue env1, onFalse env1))))
      | C.PrimOp ("plusp", [a], _) =>
          (case tryIntAtom (env, a) of
             SOME ai => let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, ai, cInt 0), fn res =>
                          M.If (res, onTrue env, onFalse env))
           | NONE =>
               lowerExpE cx env allowLift false a (fn env1 => fn aA =>
                 emitUnaryNumPredBool (cx, env1, "plusp", aA, fn res => M.If (res, onTrue env1, onFalse env1))))
      | C.PrimOp ("minusp", [a], _) =>
          (case tryIntAtom (env, a) of
             SOME ai => let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, ai, cInt 0), fn res =>
                          M.If (res, onTrue env, onFalse env))
           | NONE =>
               lowerExpE cx env allowLift false a (fn env1 => fn aA =>
                 emitUnaryNumPredBool (cx, env1, "minusp", aA, fn res => M.If (res, onTrue env1, onFalse env1))))
      | C.PrimOp ("evenp", [a], _) =>
          (case tryIntAtom (env, a) of
             SOME ai =>
               let1 (Ty.int, prim2 ("int_rem", Ty.int, Ty.int, Ty.int, ai, cInt 2), fn rem =>
                 let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, rem, cInt 0), fn res =>
                   M.If (res, onTrue env, onFalse env)))
           | NONE =>
               lowerExpE cx env allowLift false a (fn env1 => fn aA =>
                 emitUnaryNumPredBool (cx, env1, "evenp", aA, fn res => M.If (res, onTrue env1, onFalse env1))))
      | C.PrimOp ("oddp", [a], _) =>
          (case tryIntAtom (env, a) of
             SOME ai =>
               let1 (Ty.int, prim2 ("int_rem", Ty.int, Ty.int, Ty.int, ai, cInt 2), fn rem =>
                 let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, rem, cInt 0), fn res =>
                   M.If (res, onFalse env, onTrue env)))
           | NONE =>
               lowerExpE cx env allowLift false a (fn env1 => fn aA =>
                 emitUnaryNumPredBool (cx, env1, "oddp", aA, fn res => M.If (res, onTrue env1, onFalse env1))))
      | _ =>
          lowerExpE cx env allowLift false condExp (fn env1 => fn condAtom =>
            emitCase (cx, env1, condAtom, [
              (Abi.tagValNil, onFalse (noteTag (env1, condAtom, Abi.tagValNil)))
            ], SOME (onTrue env1)))
    end

  and lowerExp (cx : ctx) (env : env) (allowLift : bool) (mvOut : bool)
               (exp : C.cl_exp) (k : M.atom -> M.exp) : M.exp =
    lowerExpE cx env allowLift mvOut exp (fn _ => k)

  and lowerExpE (cx : ctx) (env : env) (allowLift : bool) (mvOut : bool)
                (exp : C.cl_exp) (k : env -> M.atom -> M.exp) : M.exp =
    let
      val st = #st cx
      val clTy = #clTy st

      fun finishSingleE (e : env) (a : M.atom) : M.exp =
        if mvOut then emitSetMvCount1 (cx, k e a) else k e a

      fun finishSingle (a : M.atom) : M.exp = finishSingleE env a
    in
      case exp of
        C.Lit d =>
          let
            val a = hoistConstAtom (cx, d)
            val env' =
              case d of
                C.CNil => noteTag (env, a, Abi.tagValNil)
              | C.CT => noteTag (env, a, Abi.tagValSym)
              | C.CSym _ => noteTag (env, a, Abi.tagValSym)
              | C.CFix z => if fitsFixnum z then noteTag (env, a, Abi.tagValFixnum) else env
              | C.CDFloat _ => noteTag (env, a, Abi.tagValDFloat)
              | C.CSFloat _ => noteTag (env, a, Abi.tagValSFloat)
              | C.CChar _ => noteTag (env, a, Abi.tagValChar)
              | C.CCons _ => noteTag (env, a, Abi.tagValCons)
              | C.CVec _ => noteTag (env, a, Abi.tagValArr)
              | C.CStr _ => noteTag (env, a, Abi.tagValArr)
              | _ => env
          in
            finishSingleE env' a
          end

      | C.LexRef v =>
          (case IntMap.find (#vars env, v) of
             SOME (VBAtom a) => finishSingle a
           | SOME (VBCell cell) =>
               let1 (clTy, prim1 ("ref_get", Ty.refTy clTy, clTy, cell), finishSingle)
           | SOME (VBLoopCell {kind, cur, ...}) =>
               (case kind of
                  LKVal => finishSingle cur
                | LKInt =>
                    let1 (clTy, M.Con (Abi.tagValFixnum, clTy, cur), fn boxed =>
                      finishSingleE (noteTag (env, boxed, Abi.tagValFixnum)) boxed)
                | LKReal =>
                    let1 (clTy, M.Con (Abi.tagValDFloat, clTy, cur), fn boxed =>
                      finishSingleE (noteTag (env, boxed, Abi.tagValDFloat)) boxed))
           | SOME (VBKnownFun {funBox = SOME a, ...}) => finishSingle a
           | SOME (VBKnownFun {funCell = SOME cell, ...}) =>
               let1 (clTy, prim1 ("ref_get", Ty.refTy clTy, clTy, cell), finishSingle)
           | SOME (VBKnownFun _) =>
               raise LowerError ("escaping reference to unboxed local function v" ^ Int.toString v)
           | NONE => raise LowerError ("unbound lexical variable v" ^ Int.toString v))

      | C.LexSet (v, rhs) =>
          lowerExpE cx env allowLift false rhs (fn env1 => fn valAtom =>
            case IntMap.find (#vars env1, v) of
              SOME (VBCell cell) =>
                letU (prim2 ("ref_set", Ty.refTy clTy, clTy, Ty.unit, cell, valAtom),
                  finishSingleE env1 valAtom)
            | SOME (VBLoopCell {kind = LKVal, ...}) =>
                finishSingleE (updateLoopVarInEnv (env1, v, valAtom)) valAtom
            | SOME (VBLoopCell {cell, ...}) =>
                letU (prim2 ("ref_set", Ty.refTy clTy, clTy, Ty.unit, cell, valAtom),
                  finishSingleE env1 valAtom)
            | SOME _ => raise LowerError ("LexSet on immutable variable v" ^ Int.toString v)
            | NONE => raise LowerError ("unbound LexSet variable v" ^ Int.toString v))

      | C.SpecRef sref =>
          let
            val symAtom = internSymRef (cx, sref)
            val gCell = symValRefGlobal (cx, sref)
            val j = fresh ()
            val rv = fresh ()
          in
            M.Join (j, [(rv, clTy)], finishSingle (aVar rv),
              let1 (clTy, prim1 ("ref_get", Ty.refTy clTy, clTy, aGlob gCell), fn cur =>
                M.Case (cur, [
                  (Abi.tagValUnbound,
                   let1 (clTy, M.App (aGlob (rtSymVal cx), [symAtom]), fn v => M.Jump (j, [v])))
                ], SOME (M.Jump (j, [cur])))))
          end

      | C.SpecSet (sref, rhs) =>
          let val symAtom = internSymRef (cx, sref) in
            lowerExpE cx env allowLift false rhs (fn env1 => fn valAtom =>
              emitVector (clTy, aGlob (#gNil cx), [symAtom, valAtom], fn vec =>
                let1 (clTy, M.App (aGlob (rtSetSymVal cx), [vec]), finishSingleE env1)))
          end

      | C.SpecBind (bindings, body) =>
          let
            fun evalVals ([], curE, acc, cont) = cont (curE, List.rev acc)
              | evalVals ((sr, rhs) :: rest, curE, acc, cont) =
                  lowerExpE cx curE allowLift false rhs (fn e' => fn a =>
                    evalVals (rest, e', (internSymRef (cx, sr), a) :: acc, cont))
          in
            evalVals (bindings, env, [], fn (env1, symValPairs) =>
              let1 (Ty.int, M.App (aGlob (rtSpecMark cx), [M.Unit]), fn markAtom =>
                let
                  fun pushAll ([], inner) = inner
                    | pushAll ((symA, valA) :: rest, inner) =
                        emitVector (clTy, aGlob (#gNil cx), [symA, valA], fn vec =>
                          let1 (clTy, M.App (aGlob (rtSpecPush cx), [vec]), fn _ => pushAll (rest, inner)))

                  val j = fresh ()
                  val rv = fresh ()
                  val exVar = fresh ()
                  val tryExp =
                    lowerExp cx env1 allowLift mvOut body (fn res =>
                      letU (M.App (aGlob (rtSpecUnwind cx), [markAtom]),
                        M.Jump (j, [res])))
                  val handlerExp =
                    letU (M.App (aGlob (rtSpecUnwind cx), [markAtom]),
                      M.Raise (aVar exVar))
                in
                  pushAll (symValPairs,
                    M.Join (j, [(rv, clTy)], k env1 (aVar rv),
                      M.Handle (tryExp, exVar, handlerExp)))
                end))
          end

      | C.Progv (symsExp, valsExp, body) =>
          lowerExpE cx env allowLift false symsExp (fn env1 => fn symsAtom =>
            lowerExpE cx env1 allowLift false valsExp (fn env2 => fn valsAtom =>
              let
                val thunkId = fresh ()
                val dummyArg = fresh ()
                val fnTy = #clFunTy st
                val thunkDef : M.fundef = {
                  name = thunkId,
                  label = SOME "cl$progv_body", place = NONE,
                  tyvars = [],
                  params = [(dummyArg, Ty.unit)],
                  result = clTy,
                  body = lowerExp cx (enterFunEnv env2) allowLift mvOut body (fn res => M.Return (M.Atom res))
                }
              in
                M.Fun ([thunkDef],
                  let1 (fnTy, M.Con (Abi.tagFun0, fnTy, aVar thunkId), fn f0 =>
                    let1 (clTy, M.Con (Abi.tagValFun, clTy, f0), fn thunkVal =>
                      emitVector (clTy, aGlob (#gNil cx), [symsAtom, valsAtom, thunkVal], fn vec =>
                        let1 (clTy, M.App (aGlob (rtProgv cx), [vec]), k env2)))))
              end))

      | C.FunRef (C.FunSym sr) =>
          let1 (clTy, M.App (aGlob (rtSymFun cx), [internSymRef (cx, sr)]), finishSingle)

      | C.FunRef (C.FunSetf sr) =>
          let1 (clTy, M.App (aGlob (rtSymSetfFun cx), [internSymRef (cx, sr)]), finishSingle)

      | C.Lam lam => lowerLam (cx, enterFunEnv env, allowLift, lam, NONE, finishSingle)

      | C.App (fnExp, args, _) =>
          let
            fun isClPkg (SOME "COMMON-LISP") = true
              | isClPkg (SOME "CL") = true
              | isClPkg _ = false

            fun extractSymRefLit (C.Lit (C.CSym sr)) = SOME sr
              | extractSymRefLit (C.Lit C.CT) = SOME {pkg = SOME "COMMON-LISP", name = "T"}
              | extractSymRefLit _ = NONE

            fun directFunRefDispatch (fnName : C.fun_name) =
              let
                fun callEntry ({stamp, arity, touchesMV = calleeMV} : imported_fun_entry) =
                  lowerListE cx env allowLift args (fn env1 => fn argAtoms =>
                    let
                      val j = fresh ()
                      val rv = fresh ()
                      val gGuard = funGuardGlobal (cx, fnName)
                      fun afterCall (res : M.atom) : M.exp =
                        if mvOut andalso not calleeMV then emitSetMvCount1 (cx, M.Jump (j, [res]))
                        else M.Jump (j, [res])
                      fun slowCall () : M.exp =
                        let
                          val getSymFn =
                            case fnName of C.FunSym _ => rtSymFun cx | C.FunSetf _ => rtSymSetfFun cx
                          val sr = case fnName of C.FunSym s => s | C.FunSetf s => s
                        in
                          let1 (clTy, M.App (aGlob getSymFn, [internSymRef (cx, sr)]), fn fv =>
                            emitCallClFun (cx, mvOut, fv, argAtoms, fn r => M.Jump (j, [r])))
                        end
                      fun fastCall () : M.exp =
                        case arity of
                          SOME expected =>
                            if List.length argAtoms <> expected then
                              emitVector (clTy, aGlob (#gNil cx),
                                [immStrAtom (cx, "error"),
                                 internSymRef (cx, {pkg = SOME "COMMON-LISP", name = "PROGRAM-ERROR"}),
                                 immStrAtom (cx, "Wrong number of arguments")],
                                fn ev => let1 (clTy, M.App (aGlob (rtPrimCall cx), [ev]), afterCall))
                            else if expected = 0 then
                              let1 (clTy, M.App (aGlob stamp, [M.Unit]), afterCall)
                            else
                              let1 (clTy, M.App (aGlob stamp, argAtoms), afterCall)
                        | NONE =>
                            emitVector (clTy, aGlob (#gNil cx), argAtoms, fn vec =>
                              let1 (clTy, M.App (aGlob stamp, [vec]), afterCall))
                    in
                      M.Join (j, [(rv, clTy)], k env1 (aVar rv),
                        let1 (Ty.bool, prim1 ("ref_get", Ty.refTy Ty.bool, Ty.bool, aGlob gGuard), fn ok =>
                          M.If (ok, fastCall (), slowCall ())))
                    end)
                val key = funNameKey fnName
              in
                if not (funNameIsInterned fnName) then
                  lowerExpE cx env allowLift false fnExp (fn env1 => fn fnAtom =>
                    lowerListE cx env1 allowLift args (fn env2 => fn argAtoms =>
                      emitCallClFun (cx, mvOut, fnAtom, argAtoms, k env2)))
                else
                  case StringMap.find (#sameUnitFuns cx, key) of
                    SOME (entry, _) =>
                      if #insideFun env orelse StringSet.member (!(#sameUnitDefined cx), key) then
                        callEntry entry
                      else
                        (case StringMap.find (#importedFuns cx, key) of
                           SOME impEntry => callEntry impEntry
                         | NONE =>
                             lowerExpE cx env allowLift false fnExp (fn env1 => fn fnAtom =>
                               lowerListE cx env1 allowLift args (fn env2 => fn argAtoms =>
                                 emitCallClFun (cx, mvOut, fnAtom, argAtoms, k env2))))
                  | NONE =>
                      (case StringMap.find (#importedFuns cx, key) of
                         SOME impEntry => callEntry impEntry
                       | NONE =>
                           lowerExpE cx env allowLift false fnExp (fn env1 => fn fnAtom =>
                             lowerListE cx env1 allowLift args (fn env2 => fn argAtoms =>
                               emitCallClFun (cx, mvOut, fnAtom, argAtoms, k env2))))
              end
          in
            case fnExp of
              C.Lam lam =>
                let val spec = #spec lam in
                  if isSimpleFixedSpec spec andalso List.length args = List.length (#req spec) then
                    lowerListE cx env allowLift args (fn env1 => fn argAtoms =>
                      let
                        fun bindArgs ([], [], curEnv) =
                              lowerExpE cx curEnv allowLift mvOut (#body lam) k
                          | bindArgs (p :: ps, a :: ats, curEnv) =
                              withBindLex (cx, curEnv, p, a, fn e' => bindArgs (ps, ats, e'))
                          | bindArgs _ = raise LowerError "direct lambda arity mismatch"
                      in
                        bindArgs (#req spec, argAtoms, env1)
                      end)
                  else
                    lowerExpE cx env allowLift false fnExp (fn env1 => fn fnAtom =>
                      lowerListE cx env1 allowLift args (fn env2 => fn argAtoms =>
                        emitCallClFun (cx, mvOut, fnAtom, argAtoms, k env2)))
                end
            | C.LexRef v =>
                (case IntMap.find (#vars env, v) of
                   SOME (VBKnownFun {stamp, arity, isComplex, touchesMV = calleeMV, isGlobal, ...}) =>
                     lowerListE cx env allowLift args (fn env1 => fn argAtoms =>
                       let
                         val targetAtom = if isGlobal then aGlob stamp else aVar stamp
                         fun afterCall (res : M.atom) : M.exp =
                           if mvOut andalso not calleeMV then emitSetMvCount1 (cx, k env1 res)
                           else k env1 res
                       in
                         if isComplex then
                           emitVector (clTy, aGlob (#gNil cx), argAtoms, fn vec =>
                             let1 (clTy, M.App (targetAtom, [vec]), afterCall))
                         else
                           case arity of
                             SOME expected =>
                               if List.length argAtoms <> expected then
                                 emitVector (clTy, aGlob (#gNil cx),
                                   [immStrAtom (cx, "error"),
                                    internSymRef (cx, {pkg = SOME "COMMON-LISP", name = "PROGRAM-ERROR"}),
                                    immStrAtom (cx, "Wrong number of arguments")],
                                   fn ev => let1 (clTy, M.App (aGlob (rtPrimCall cx), [ev]), afterCall))
                               else if expected = 0 then
                                 let1 (clTy, M.App (targetAtom, [M.Unit]), afterCall)
                               else if not isGlobal andalso expected >= 2 then
                                 let1 (Ty.tuple (List.tabulate (expected, fn _ => clTy)), M.Tuple argAtoms, fn tup =>
                                   let1 (clTy, M.App (targetAtom, [tup]), afterCall))
                               else
                                 let1 (clTy, M.App (targetAtom, argAtoms), afterCall)
                           | NONE =>
                               emitVector (clTy, aGlob (#gNil cx), argAtoms, fn vec =>
                                 let1 (clTy, M.App (targetAtom, [vec]), afterCall))
                       end)
                 | _ =>
                     lowerExpE cx env allowLift false fnExp (fn env1 => fn fnAtom =>
                       lowerListE cx env1 allowLift args (fn env2 => fn argAtoms =>
                         emitCallClFun (cx, mvOut, fnAtom, argAtoms, k env2))))
            | C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "%REGISTER-SUBSYS"}) =>
                if List.length args = 2 then
                  lowerListE cx env allowLift args (fn env1 => fn argAtoms =>
                    emitVector (clTy, aGlob (#gNil cx), argAtoms, fn vec =>
                      let1 (clTy, M.App (aGlob (rtRegisterSubsys cx), [vec]), finishSingleE env1)))
                else directFunRefDispatch (C.FunSym {pkg = SOME "COMMON-LISP", name = "%REGISTER-SUBSYS"})
            | C.FunRef (fnName as C.FunSym {pkg = SOME "COMMON-LISP", name = "%ENSURE-SUBSYS"}) =>
                (case args of
                   [C.Lit (C.CFix kFix)] =>
                     if kFix = IntInf.fromInt ~1 then
                       letU (M.App (aGlob (rtEnsureAllSubsystems cx), [M.Unit]),
                         finishSingleE env (aGlob (#gNil cx)))
                     else if IntInf.<= (kFix, IntInf.fromInt ~2) then
                       let val m = IntInf.toInt (IntInf.- (IntInf.fromInt ~2, kFix)) in
                         if m = 0 then finishSingleE env (aGlob (#gNil cx))
                         else letU (M.App (aGlob (rtEnsureSubsystems cx), [cInt m]),
                                finishSingleE env (aGlob (#gNil cx)))
                       end
                     else directFunRefDispatch fnName
                 | _ => directFunRefDispatch fnName)
            | C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "COMPILED-FUNCTION-P"}) =>
                if List.length args = 1 then
                  lowerListE cx env allowLift args (fn env1 => fn [a] =>
                    let
                      val j = fresh ()
                      val rv = fresh ()
                    in
                      M.Join (j, [(rv, clTy)], finishSingleE env1 (aVar rv),
                        emitCase (cx, env1, a, [(Abi.tagValFun, M.Jump (j, [aGlob (#gT cx)]))],
                          SOME (M.Jump (j, [aGlob (#gNil cx)]))))
                    end
                    | _ => raise LowerError "unreachable")
                else directFunRefDispatch (C.FunSym {pkg = SOME "COMMON-LISP", name = "COMPILED-FUNCTION-P"})
            | C.FunRef (fnName as C.FunSym {pkg, name}) =>
                if isClPkg pkg andalso name = "EQ" andalso List.length args = 2 then
                  lowerListE cx env allowLift args (fn env1 => fn [a, b] =>
                    emitBoolToCl (cx, fn kb => emitEqBool (cx, env1, false, a, b, kb), finishSingleE env1)
                    | _ => raise LowerError "unreachable")
                else if isClPkg pkg andalso name = "EQL" andalso List.length args = 2 then
                  lowerListE cx env allowLift args (fn env1 => fn [a, b] =>
                    emitBoolToCl (cx, fn kb => emitEqBool (cx, env1, true, a, b, kb), finishSingleE env1)
                    | _ => raise LowerError "unreachable")
                else if isClPkg pkg andalso name = "%STRUCT-SLOT-REF" andalso List.length args = 3 then
                  (case args of
                     [objExp, typeExp, C.Lit (C.CFix idxZ)] =>
                       (case extractSymRefLit typeExp of
                          SOME sr =>
                            if fitsFixnum idxZ andalso IntInf.>= (idxZ, IntInf.fromInt 0) then
                              lowerExpE cx env allowLift false objExp (fn env1 => fn objA =>
                                emitStructSlotAccess (cx, env1, false, objA, internSymRef (cx, sr),
                                  IntInf.toInt idxZ, NONE, finishSingleE env1))
                            else directFunRefDispatch fnName
                        | NONE => directFunRefDispatch fnName)
                   | _ => directFunRefDispatch fnName)
                else if isClPkg pkg andalso name = "%STRUCT-SLOT-SET" andalso List.length args = 4 then
                  (case args of
                     [objExp, typeExp, C.Lit (C.CFix idxZ), valExp] =>
                       (case extractSymRefLit typeExp of
                          SOME sr =>
                            if fitsFixnum idxZ andalso IntInf.>= (idxZ, IntInf.fromInt 0) then
                              lowerExpE cx env allowLift false objExp (fn env1 => fn objA =>
                                lowerExpE cx env1 allowLift false valExp (fn env2 => fn valA =>
                                  emitStructSlotAccess (cx, env2, true, objA, internSymRef (cx, sr),
                                    IntInf.toInt idxZ, SOME valA, finishSingleE env2)))
                            else directFunRefDispatch fnName
                        | NONE => directFunRefDispatch fnName)
                   | _ => directFunRefDispatch fnName)
                else if isClPkg pkg andalso name = "%STRUCT-SUBTYPE-P" andalso List.length args = 2 then
                  (case args of
                     [objExp, typeExp] =>
                       (case extractSymRefLit typeExp of
                          SOME sr =>
                            lowerExpE cx env allowLift false objExp (fn env1 => fn objA =>
                              emitBoolToCl (cx,
                                fn kb => emitStructSubtypePBool (cx, env1, objA, internSymRef (cx, sr), kb),
                                finishSingleE env1))
                        | NONE => directFunRefDispatch fnName)
                   | _ => directFunRefDispatch fnName)
                else directFunRefDispatch fnName
            | C.FunRef (fnName as C.FunSetf {pkg, name}) =>
                let
                  fun setfSet (setOp : string) =
                    case args of
                      vExp :: arrExp :: subExps =>
                        lowerListE cx env allowLift (vExp :: arrExp :: subExps) (fn env1 => fn allAtoms =>
                          let
                            val vA = hd allAtoms
                            val rest = tl allAtoms
                            val arrA = hd rest
                            val subs = tl rest
                            fun slowSetf cont = callFunByNameSlow (cx, env1, fnName, allAtoms, cont)
                          in
                            emitArrayOp (cx, env1, setOp, true, arrA, subs, SOME vA, slowSetf, finishSingleE env1)
                          end)
                    | _ => directFunRefDispatch fnName
                in
                  if isClPkg pkg andalso name = "AREF" andalso (List.length args = 3 orelse List.length args = 4) then
                    setfSet "set-aref"
                  else if isClPkg pkg andalso name = "SVREF" andalso List.length args = 3 then
                    setfSet "set-svref"
                  else if isClPkg pkg andalso name = "CHAR" andalso List.length args = 3 then
                    setfSet "set-char"
                  else if isClPkg pkg andalso name = "SCHAR" andalso List.length args = 3 then
                    setfSet "set-schar"
                  else if isClPkg pkg andalso name = "BIT" andalso (List.length args = 3 orelse List.length args = 4) then
                    setfSet "set-bit"
                  else if isClPkg pkg andalso name = "SBIT" andalso (List.length args = 3 orelse List.length args = 4) then
                    setfSet "set-sbit"
                  else if isClPkg pkg andalso name = "ROW-MAJOR-AREF" andalso List.length args = 3 then
                    setfSet "set-row-major-aref"
                  else directFunRefDispatch fnName
                end
            | _ =>
                lowerExpE cx env allowLift false fnExp (fn env1 => fn fnAtom =>
                  lowerListE cx env1 allowLift args (fn env2 => fn argAtoms =>
                    emitCallClFun (cx, mvOut, fnAtom, argAtoms, k env2)))
          end

      | C.MVCall (fnExp, [producer], _) =>
          (case fnExp of
             C.Lam {spec = {req = [], opt, rest, key = [], allowOtherKeys = false, aux = []}, body, ...} =>
               let
                 fun allSimpleOpt [] = true
                   | allSimpleOpt ({init = C.Lit C.CNil, suppliedP = NONE, ...} :: rs) = allSimpleOpt rs
                   | allSimpleOpt _ = false
                 val restUnused =
                   case rest of
                     NONE => true
                   | SOME rv => not (IntSet.member (C.freeVars body, rv)) andalso not (isAssignedVar (cx, rv))
               in
                 if allSimpleOpt opt andalso restUnused andalso List.length opt <= 256 then
                   let
                     val gCntRef = getMvCountRef cx
                     val gBuf = getMvBuf cx
                   in
                     emitSetMvCount1 (cx,
                       lowerExpE cx env allowLift true producer (fn env1 => fn primVal =>
                         let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob gCntRef), fn cntAtom =>
                           let
                             fun bindMvbVars (_, [], curEnv) =
                                   emitSetMvCount1 (cx, lowerExpE cx curEnv allowLift mvOut body k)
                               | bindMvbVars (idx, {var, ...} :: more, curEnv) =
                                   let
                                     val jV = fresh ()
                                     val outV = fresh ()
                                     val cond =
                                       if idx = 0 then prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, cntAtom, cInt 1)
                                       else prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, cInt idx, cntAtom)
                                     val thenExp =
                                       if idx = 0 then M.Jump (jV, [primVal])
                                       else
                                         let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, aGlob gBuf, cInt idx), fn el =>
                                           M.Jump (jV, [el]))
                                   in
                                     M.Join (jV, [(outV, clTy)],
                                       withBindLex (cx, curEnv, var, aVar outV, fn e' =>
                                         bindMvbVars (idx + 1, more, e')),
                                       let1 (Ty.bool, cond, fn hasV =>
                                         M.If (hasV, thenExp, M.Jump (jV, [aGlob (#gNil cx)]))))
                                   end
                           in
                             bindMvbVars (0, opt, env1)
                           end)))
                   end
                 else
                   lowerGeneralMVCall cx env allowLift mvOut fnExp [producer] (k env)
               end
           | _ => lowerGeneralMVCall cx env allowLift mvOut fnExp [producer] (k env))

      | C.MVCall (fnExp, argExps, _) =>
          lowerGeneralMVCall cx env allowLift mvOut fnExp argExps (k env)

      | C.MVProg1 (firstExp, restExps) =>
          if not mvOut then
            lowerExpE cx env allowLift false firstExp (fn env1 => fn res =>
              let
                fun seqRest curE [] = finishSingleE curE res
                  | seqRest curE (e :: es) = lowerExpE cx curE allowLift false e (fn e' => fn _ => seqRest e' es)
              in
                seqRest env1 restExps
              end)
          else
            emitSetMvCount1 (cx,
              lowerExpE cx env allowLift true firstExp (fn env1 => fn primVal =>
                if null restExps then k env1 primVal
                else
                  let1 (clTy, M.App (aGlob (rtMvSave cx), [primVal]), fn carrier =>
                    let
                      fun seqRest curE [] =
                            let1 (clTy, M.App (aGlob (rtMvRestore cx), [carrier]), k curE)
                        | seqRest curE (e :: es) =
                            lowerExpE cx curE allowLift false e (fn e' => fn _ => seqRest e' es)
                    in
                      seqRest env1 restExps
                    end)))

      | C.Values [] =>
          if mvOut then
            let val gCntRef = getMvCountRef cx in
              letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob gCntRef, cInt 0),
                k env (aGlob (#gNil cx)))
            end
          else
            k env (aGlob (#gNil cx))

      | C.Values [e] =>
          lowerExpE cx env allowLift false e (fn env1 => fn res =>
            if mvOut then emitSetMvCount1 (cx, k env1 res) else k env1 res)

      | C.Values es =>
          lowerListE cx env allowLift es (fn env1 => fn atoms =>
            if not mvOut then k env1 (hd atoms)
            else
              let val n = List.length atoms in
                if n <= 256 then
                  let
                    val gCntRef = getMvCountRef cx
                    val gBuf = getMvBuf cx
                    fun storeAll (_, []) =
                          letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob gCntRef, cInt n),
                            k env1 (hd atoms))
                      | storeAll (i, a :: rest) =
                          letU (prim3 ("array_update", arrayTy clTy, Ty.int, clTy, Ty.unit, aGlob gBuf, cInt i, a),
                            storeAll (i + 1, rest))
                  in
                    storeAll (0, atoms)
                  end
                else
                  emitVector (clTy, aGlob (#gNil cx), atoms, fn vec =>
                    let1 (clTy, M.App (aGlob (rtValuesVec cx), [vec]), k env1))
              end)

      | C.If (condExp, thenExp, elseExp) =>
          let
            val j = fresh ()
            val rv = fresh ()
            val loops = #activeLoops env
            val joinSpecs = loopJoinSpecs (clTy, loops)
            val joinParams = (rv, clTy) :: List.map (fn (_, p, ty) => (p, ty)) joinSpecs
            val joinEnvBase =
              List.foldl (fn ((clV, p, _), e) => updateLoopVarInEnv (e, clV, aVar p)) env joinSpecs
            fun jumpBranch (branchEnv : env) (res : M.atom) : M.exp =
              M.Jump (j, res :: loopJoinCurAtoms (branchEnv, loops))
          in
            M.Join (j, joinParams, k joinEnvBase (aVar rv),
              lowerCond cx env allowLift condExp
                (fn tEnv => lowerExpE cx tEnv allowLift mvOut thenExp (fn tE2 => jumpBranch tE2))
                (fn fEnv => lowerExpE cx fEnv allowLift mvOut elseExp (fn fE2 => jumpBranch fE2)))
          end

      | C.Progn [] => finishSingle (aGlob (#gNil cx))
      | C.Progn [e] => lowerExpE cx env allowLift mvOut e k
      | C.Progn (e :: rest) =>
          lowerExpE cx env allowLift false e (fn env1 => fn _ =>
            lowerExpE cx env1 allowLift mvOut (C.Progn rest) k)

      | C.Let (bindings, body) =>
          let
            fun evalAll ([], curE, acc, cont) = cont (curE, List.rev acc)
              | evalAll ((v, C.Lam lam) :: rest, curE, acc, cont) =
                  if not (isAssignedVar (cx, v)) then
                    evalAll (rest, curE, (v, LeftLam lam) :: acc, cont)
                  else
                    lowerExpE cx curE allowLift false (C.Lam lam) (fn e' => fn a =>
                      evalAll (rest, e', (v, LeftAtom a) :: acc, cont))
              | evalAll ((v, rhs) :: rest, curE, acc, cont) =
                  lowerExpE cx curE allowLift false rhs (fn e' => fn a =>
                    evalAll (rest, e', (v, LeftAtom a) :: acc, cont))

            and bindAll ([], curEnv, cont) = cont curEnv
              | bindAll ((v, LeftAtom a) :: rest, curEnv, cont) =
                  withBindLex (cx, curEnv, v, a, fn e' => bindAll (rest, e', cont))
              | bindAll ((v, LeftLam (lam as {id, name, ...})) :: rest, curEnv, cont) =
                  let
                    val info = getLamInfo (cx, id)
                    val fStamp = fresh ()
                    val isEsc = #escaping info
                    val mv = #touchesMV info
                    val isClosed = #isClosed info andalso allowLift
                    val (fdef, arityOpt, isComplex) = compileFundef (cx, env, allowLift, lam, fStamp, isClosed)
                    fun withFunBox fnAtom kNext =
                      if isEsc then
                        emitWrapClFun (cx, name, arityOpt, isComplex, isClosed, fnAtom, fn boxAtom =>
                          kNext (SOME boxAtom))
                      else kNext NONE
                  in
                    if isClosed then
                      (#topFuns cx := fdef :: !(#topFuns cx);
                       withFunBox (aGlob fStamp) (fn boxOpt =>
                         bindAll (rest,
                           bindVar (curEnv, v,
                             VBKnownFun {stamp = fStamp, arity = arityOpt, isComplex = isComplex,
                                         touchesMV = mv, isGlobal = true, funBox = boxOpt, funCell = NONE}),
                           cont)))
                    else
                      M.Fun ([fdef],
                        withFunBox (aVar fStamp) (fn boxOpt =>
                          bindAll (rest,
                            bindVar (curEnv, v,
                              VBKnownFun {stamp = fStamp, arity = arityOpt, isComplex = isComplex,
                                          touchesMV = mv, isGlobal = false, funBox = boxOpt, funCell = NONE}),
                            cont)))
                  end
          in
            evalAll (bindings, env, [], fn (env1, evaluated) =>
              bindAll (evaluated, env1, fn bodyEnv =>
                lowerExpE cx bodyEnv allowLift mvOut body k))
          end

      | C.Labels (bindings, body) =>
          if null bindings then lowerExpE cx env allowLift mvOut body k
          else
            let
              val entries =
                List.map (fn (v, lam as {id, ...}) =>
                  let val info = getLamInfo (cx, id) in
                    (v, lam, fresh (), info,
                     if #escaping info then SOME (fresh ()) else NONE)
                  end) bindings

              fun makeCells ([], cellEnv, cont) = cont cellEnv
                | makeCells ((v, lam, fStamp, info, cellOpt) :: rest, cellEnv, cont) =
                    let
                      val isComplex = not (isSimpleFixedSpec (#spec lam))
                      val arityOpt = if isComplex then NONE else SOME (List.length (#req (#spec lam)))
                    in
                      case cellOpt of
                        NONE =>
                          makeCells (rest,
                            bindVar (cellEnv, v,
                              VBKnownFun {stamp = fStamp, arity = arityOpt, isComplex = isComplex,
                                          touchesMV = #touchesMV info, isGlobal = false,
                                          funBox = NONE, funCell = NONE}),
                            cont)
                      | SOME _ =>
                          let1 (Ty.refTy clTy, prim1 ("ref_new", clTy, Ty.refTy clTy, aGlob (#gNil cx)), fn cellA =>
                            makeCells (rest,
                              bindVar (cellEnv, v,
                                VBKnownFun {stamp = fStamp, arity = arityOpt, isComplex = isComplex,
                                            touchesMV = #touchesMV info, isGlobal = false,
                                            funBox = NONE, funCell = SOME cellA}),
                              cont))
                    end
            in
              makeCells (entries, env, fn recEnv =>
                let
                  val compiled =
                    List.map (fn (v, lam, fStamp, info, _) =>
                      let val (fdef, arityOpt, isComplex) = compileFundef (cx, recEnv, allowLift, lam, fStamp, false) in
                        (v, lam, fStamp, info, fdef, arityOpt, isComplex)
                      end) entries
                  val fdefs = List.map #5 compiled

                  fun fillCells ([], bodyEnv) =
                        lowerExpE cx bodyEnv allowLift mvOut body k
                    | fillCells ((v, lam, fStamp, info, _, arityOpt, isComplex) :: rest, bodyEnv) =
                        if not (#escaping info) then
                          fillCells (rest, bodyEnv)
                        else
                          let
                            val cellA =
                              case IntMap.find (#vars recEnv, v) of
                                SOME (VBKnownFun {funCell = SOME ca, ...}) => ca
                              | _ => raise LowerError "missing Labels cell"
                          in
                            emitWrapClFun (cx, #name lam, arityOpt, isComplex, false, aVar fStamp, fn boxAtom =>
                              letU (prim2 ("ref_set", Ty.refTy clTy, clTy, Ty.unit, cellA, boxAtom),
                                fillCells (rest,
                                  bindVar (bodyEnv, v,
                                    VBKnownFun {stamp = fStamp, arity = arityOpt, isComplex = isComplex,
                                                touchesMV = #touchesMV info, isGlobal = false,
                                                funBox = SOME boxAtom, funCell = SOME cellA}))))
                          end
                in
                  M.Fun (fdefs, fillCells (compiled, recEnv))
                end)
            end

      | C.Block {id, name, body, escapes, ...} =>
          if not escapes then
            let
              val j = fresh ()
              val rv = fresh ()
              val loops = #activeLoops env
              val loopDepth = List.length loops
              val joinSpecs = loopJoinSpecs (clTy, loops)
              val joinParams = (rv, clTy) :: List.map (fn (_, p, ty) => (p, ty)) joinSpecs
              val joinEnvAfter =
                List.foldl (fn ((clV, p, _), e) => updateLoopVarInEnv (e, clV, aVar p)) env joinSpecs
              val bEnv = bindBlock (env, id, LocalBlock {
                joinLabel = j, wantsMV = mvOut, loopDepth = loopDepth, enclosingLoops = loops
              })
            in
              M.Join (j, joinParams, k joinEnvAfter (aVar rv),
                lowerExpE cx bEnv allowLift mvOut body (fn bE2 => fn v =>
                  M.Jump (j, v :: loopJoinCurAtoms (bE2, loops))))
            end
          else
            let
              val j = fresh ()
              val rv = fresh ()
              val exVar = fresh ()
              val refBoolTy = Ty.refTy Ty.bool
            in
              let1 (Ty.int, M.App (aGlob (rtFreshToken cx), [M.Unit]), fn tokAtom =>
                let1 (refBoolTy, prim1 ("ref_new", Ty.bool, refBoolTy, cBool true), fn aliveAtom =>
                  let
                    val tokV = case tokAtom of M.Var (tv, _) => tv | _ => raise LowerError "tok not var"
                    val aliveV = case aliveAtom of M.Var (av, _) => av | _ => raise LowerError "alive not var"
                    val bEnv =
                      incHandleDepth (bindBlock (env, id, EscapingBlock {
                        tokenVar = tokV, aliveVar = aliveV,
                        name = C.symRefToString name, wantsMV = mvOut
                      }))
                    val tryExp =
                      lowerExp cx bEnv allowLift mvOut body (fn v =>
                        letU (prim2 ("ref_set", refBoolTy, Ty.bool, Ty.unit, aliveAtom, cBool false),
                          M.Jump (j, [v])))
                    val handlerExp =
                      let1 (Ty.int, M.App (aGlob (rtExnIsExit cx), [aVar exVar]), fn gotTok =>
                        let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, gotTok, tokAtom), fn mine =>
                          M.If (mine,
                            let1 (clTy, M.App (aGlob (rtExnExitVal cx), [aVar exVar]), fn exVal =>
                              letU (prim2 ("ref_set", refBoolTy, Ty.bool, Ty.unit, aliveAtom, cBool false),
                                M.Jump (j, [exVal]))),
                            letU (prim2 ("ref_set", refBoolTy, Ty.bool, Ty.unit, aliveAtom, cBool false),
                              M.Raise (aVar exVar)))))
                  in
                    M.Join (j, [(rv, clTy)], k env (aVar rv),
                      M.Handle (tryExp, exVar, handlerExp))
                  end))
            end

      | C.ReturnFrom {id, value, ...} =>
          (case IntMap.find (#blocks env, id) of
             SOME (LocalBlock {joinLabel, wantsMV, loopDepth, enclosingLoops}) =>
               lowerExpE cx env allowLift wantsMV value (fn env1 => fn v =>
                 flushLoopsToCells (cx, env1, loopDepth + 1,
                   M.Jump (joinLabel, v :: loopJoinCurAtoms (env1, enclosingLoops))))
           | SOME (EscapingBlock {tokenVar, aliveVar, name, wantsMV}) =>
               lowerExpE cx env allowLift wantsMV value (fn env1 => fn v =>
                 flushLoopsToCells (cx, env1, 0,
                   let1 (Ty.bool, prim1 ("ref_get", Ty.refTy Ty.bool, Ty.bool, aVar aliveVar), fn alive =>
                     M.If (alive,
                       let1 (clTy, M.Con (Abi.tagValFixnum, clTy, aVar tokenVar), fn tokCl =>
                         emitVector (clTy, aGlob (#gNil cx), [tokCl, v], fn vec =>
                           let1 (Ty.exn, M.App (aGlob (rtMakeExitExn cx), [vec]), fn ex =>
                             M.Raise ex))),
                       let1 (clTy, M.App (aGlob (rtRaiseExpiredExit cx), [cStr ("Block " ^ name ^ " no longer exists")]),
                         fn _ =>
                           let1 (Ty.exnCon, M.BuiltinExn 0, fn ec =>
                             let1 (Ty.exn, M.MkExn (ec, M.Unit), fn ex =>
                               M.Raise ex)))))))
           | NONE => raise LowerError ("unbound ReturnFrom block b" ^ Int.toString id))

      | C.Tagbody {id, entry, segments, escapes, ...} =>
          if null segments then
            lowerExpE cx env allowLift false entry (fn env1 => fn _ => finishSingleE env1 (aGlob (#gNil cx)))
          else if not escapes then
            let
              val nSegs = List.length segments
              val segStamps = Vector.tabulate (nSegs, fn _ => fresh ())
              val tagIndexPairs =
                List.rev (#2 (List.foldl (fn ((tagId, _, _), (i, acc)) => (i + 1, (tagId, i) :: acc))
                                         (0, []) segments))
              val tagIndexMap =
                List.foldl (fn ((tid, idx), m) => IntMap.insert (m, tid, idx)) IntMap.empty tagIndexPairs
              val jAfter = fresh ()
              val resV = fresh ()
              val depth = List.length (#activeLoops env)

              fun expNodes (limit : int, e : C.cl_exp) : int =
                let
                  val cnt = ref 0
                  fun walk e =
                    if !cnt > limit then ()
                    else
                      (cnt := !cnt + 1;
                       case e of
                         C.LexSet (_, r) => walk r
                       | C.SpecSet (_, r) => walk r
                       | C.SpecBind (bs, b) => (List.app (walk o #2) bs; walk b)
                       | C.Progv (a, b, c) => (walk a; walk b; walk c)
                       | C.Lam l => walk (#body l)
                       | C.App (f, args, _) => (walk f; List.app walk args)
                       | C.MVCall (f, args, _) => (walk f; List.app walk args)
                       | C.MVProg1 (f, rest) => (walk f; List.app walk rest)
                       | C.Values es => List.app walk es
                       | C.If (c, t, f) => (walk c; walk t; walk f)
                       | C.Progn es => List.app walk es
                       | C.Let (bs, b) => (List.app (walk o #2) bs; walk b)
                       | C.Labels (bs, b) => (List.app (walk o #body o #2) bs; walk b)
                       | C.Block {body, ...} => walk body
                       | C.ReturnFrom {value, ...} => walk value
                       | C.Tagbody {entry, segments, ...} =>
                           (walk entry; List.app (walk o #3) segments)
                       | C.Catch (t, b, _) => (walk t; walk b)
                       | C.Throw (t, v, _) => (walk t; walk v)
                       | C.UnwindProtect (p, c, _) => (walk p; walk c)
                       | C.PrimOp (_, args, _) => List.app walk args
                       | _ => ())
                in
                  walk e; !cnt
                end

              fun hasNestedTb (e : C.cl_exp) : bool =
                case e of
                  C.Tagbody _ => true
                | C.Labels _ => true
                | C.Lam _ => true
                | C.Catch _ => true
                | C.Throw _ => true
                | C.UnwindProtect _ => true
                | C.Progv _ => true
                | C.Block {escapes = true, ...} => true
                | C.LexSet (_, r) => hasNestedTb r
                | C.SpecSet (_, r) => hasNestedTb r
                | C.SpecBind (bs, b) => List.exists (hasNestedTb o #2) bs orelse hasNestedTb b
                | C.App (f, args, _) => hasNestedTb f orelse List.exists hasNestedTb args
                | C.MVCall (f, args, _) => hasNestedTb f orelse List.exists hasNestedTb args
                | C.MVProg1 (f, rest) => hasNestedTb f orelse List.exists hasNestedTb rest
                | C.Values es => List.exists hasNestedTb es
                | C.If (c, t, f) => hasNestedTb c orelse hasNestedTb t orelse hasNestedTb f
                | C.Progn es => List.exists hasNestedTb es
                | C.Let (bs, b) => List.exists (hasNestedTb o #2) bs orelse hasNestedTb b
                | C.Block {body, ...} => hasNestedTb body
                | C.ReturnFrom {value, ...} => hasNestedTb value
                | C.PrimOp (_, args, _) => List.exists hasNestedTb args
                | _ => false

              val segTotalNodes =
                List.foldl (fn ((_, _, b), acc) => acc + expNodes (400, b)) 0 segments
              val nestedTb = hasNestedTb entry orelse List.exists (hasNestedTb o #3) segments

              val startSegOpt =
                case entry of
                  C.Go {tagbodyId = gid, segId, ...} =>
                    if gid = id then IntMap.find (tagIndexMap, segId) else NONE
                | _ => if not (expHasGoTo (id, entry)) then SOME 0 else NONE

              val useJoinRecFlag =
                !joinRecLoops andalso OS.Process.getEnv "RLISP_NO_JOINREC" <> SOME "1"

              val canUseJoinRec =
                useJoinRecFlag andalso nSegs <= 8 andalso isSome startSegOpt
                andalso List.null (#activeLoops env) andalso #inHandleDepth env = 0
                andalso not nestedTb andalso segTotalNodes <= 350

              val slowEnvBase =
                {vars = IntMap.map (fn VBLoopCell {cell, ...} => VBCell cell | b => b) (#vars env),
                 blocks = #blocks env,
                 tagbodies = #tagbodies env,
                 goTargets = #goTargets env,
                 knownTags = IntMap.empty,
                 inHandleDepth = #inHandleDepth env,
                 insideFun = #insideFun env,
                 activeLoops = []}

              val slowSegEnv = bindTagbody (slowEnvBase, id,
                LocalTagbody {segFuns = segStamps, wantsReturn = NONE, joinRec = NONE}, tagIndexPairs)
              val slowEntryEnv = bindTagbody (slowEnvBase, id,
                LocalTagbody {segFuns = segStamps, wantsReturn = SOME jAfter, joinRec = NONE}, tagIndexPairs)

              fun buildSegFdefs () =
                List.rev (#2 (List.foldl (fn ((_, _, segBody), (i, acc)) =>
                  let
                    val sf = Vector.sub (segStamps, i)
                    val dummyP = fresh ()
                    fun mkNextExp () =
                      if i + 1 < nSegs then
                        M.Return (M.App (aVar (Vector.sub (segStamps, i + 1)), [M.Unit]))
                      else
                        M.Return (M.Atom (aGlob (#gNil cx)))
                    val sBody = lowerExp cx slowSegEnv allowLift false segBody (fn _ => mkNextExp ())
                    val fdef : M.fundef = {
                      name = sf,
                      label = SOME ("cl$tb_seg$" ^ Int.toString i), place = NONE,
                      tyvars = [],
                      params = [(dummyP, Ty.unit)],
                      result = clTy,
                      body = sBody
                    }
                  in
                    (i + 1, fdef :: acc)
                  end) (0, []) segments))
            in
              if not canUseJoinRec then
                M.Fun (buildSegFdefs (),
                  M.Join (jAfter, [(resV, clTy)], finishSingleE env (aVar resV),
                    flushLoopsToCells (cx, env, 0,
                      lowerExp cx slowEntryEnv allowLift false entry (fn _ =>
                        let1 (clTy, M.App (aVar (Vector.sub (segStamps, 0)), [M.Unit]), fn r =>
                          M.Jump (jAfter, [r]))))))
              else
                let
                  val startSeg = valOf startSegOpt
                  val jSlow = fresh ()
                  val slowSegVar = fresh ()
                  val jLoop = fresh ()
                  val segVar = fresh ()
                  val allowUnboxedAccum = (not nestedTb) andalso segTotalNodes <= 200

                  (* Classify candidate variables & segment tails *)
                  val mentioned = ref IntSet.empty
                  val () = List.app (fn (_, _, b) => collectVarsMentioned (b, mentioned)) segments

                  fun isPureTailVarSet (v : int) : bool = IntSet.member (!mentioned, v)

                  fun splitProgn (C.Progn es) = List.concat (List.map splitProgn es)
                    | splitProgn e = [e]

                  fun splitSegTail (e : C.cl_exp) : C.cl_exp list * (int * C.cl_exp) list * int option =
                    let
                      val stmts = splitProgn e
                      val (stmtsNoGo, goSegOpt) =
                        case List.rev stmts of
                          C.Go {tagbodyId, segId, ...} :: revInit =>
                            if tagbodyId = id then (List.rev revInit, IntMap.find (tagIndexMap, segId))
                            else (stmts, NONE)
                        | _ => (stmts, NONE)
                      fun collectTailRev ([], accTail) = ([], accTail)
                        | collectTailRev (stmt :: restRev, accTail) =
                            (case stmt of
                               C.LexSet (v, rhs) =>
                                 if isPureTailVarSet v then
                                   collectTailRev (restRev, (v, rhs) :: accTail)
                                 else (List.rev (stmt :: restRev), accTail)
                             | _ => (List.rev (stmt :: restRev), accTail))
                      val (prefix, tailSets) = collectTailRev (List.rev stmtsNoGo, [])
                    in
                      (prefix, tailSets, goSegOpt)
                    end

                  val parsedSegs =
                    let
                      fun loop (_, []) = []
                        | loop (i, (_, _, b) :: rest) = (i, splitSegTail b) :: loop (i + 1, rest)
                    in
                      loop (0, segments)
                    end

                  val nonTailAssigned = ref IntSet.empty
                  val tailAssignRhss : C.cl_exp list IntMap.map ref = ref IntMap.empty
                  val () =
                    List.app (fn (_, (prefix, tailSets, _)) =>
                      (List.app (fn p =>
                         nonTailAssigned := IntSet.union (!nonTailAssigned, C.assignedVars p)) prefix;
                       List.app (fn (v, rhs) =>
                         (nonTailAssigned := IntSet.union (!nonTailAssigned, C.assignedVars rhs);
                          tailAssignRhss := IntMap.insert (!tailAssignRhss, v,
                            rhs :: getOpt (IntMap.find (!tailAssignRhss, v), [])))) tailSets)) parsedSegs

                  val candidates =
                    IntMap.foldli (fn (v, binding, acc) =>
                      case binding of
                        VBCell cell =>
                          if IntSet.member (!mentioned, v)
                             andalso not (IntSet.member (#capturedVars cx, v))
                          then (v, cell) :: acc
                          else acc
                      | _ => acc) [] (#vars env)
                  val cappedCands =
                    if List.length candidates > 8 then List.take (candidates, 8) else candidates

                  fun isIntArithExpr (intSet : IntSet.set) (e : C.cl_exp) : bool =
                    case e of
                      C.Lit (C.CFix z) => fitsFixnum z
                    | C.LexRef u => IntSet.member (intSet, u)
                    | C.PrimOp ("1+", [x], _) => isIntArithExpr intSet x
                    | C.PrimOp ("1-", [x], _) => isIntArithExpr intSet x
                    | C.PrimOp ("-", [x], _) => isIntArithExpr intSet x
                    | C.PrimOp ("+", [a, b], _) => isIntArithExpr intSet a andalso isIntArithExpr intSet b
                    | C.PrimOp ("$+", [a, b], _) => isIntArithExpr intSet a andalso isIntArithExpr intSet b
                    | C.PrimOp ("-", [a, b], _) => isIntArithExpr intSet a andalso isIntArithExpr intSet b
                    | C.PrimOp ("$-", [a, b], _) => isIntArithExpr intSet a andalso isIntArithExpr intSet b
                    | C.PrimOp ("*", [a, b], _) => isIntArithExpr intSet a andalso isIntArithExpr intSet b
                    | C.PrimOp ("$*", [a, b], _) => isIntArithExpr intSet a andalso isIntArithExpr intSet b
                    | _ => false

                  fun hasDFloatLit (e : C.cl_exp) : bool =
                    case e of
                      C.Lit (C.CDFloat r) => Real.isFinite r
                    | C.PrimOp (_, args, _) => List.exists hasDFloatLit args
                    | _ => false

                  fun isRealArithExpr (realSet : IntSet.set, intSet : IntSet.set) (e : C.cl_exp) : bool =
                    case e of
                      C.Lit (C.CDFloat r) => Real.isFinite r
                    | C.Lit (C.CFix z) => fitsFixnum z
                    | C.LexRef u => IntSet.member (realSet, u) orelse IntSet.member (intSet, u)
                    | C.PrimOp ("1+", [x], _) => isRealArithExpr (realSet, intSet) x
                    | C.PrimOp ("1-", [x], _) => isRealArithExpr (realSet, intSet) x
                    | C.PrimOp ("-", [x], _) => isRealArithExpr (realSet, intSet) x
                    | C.PrimOp ("+", [a, b], _) => isRealArithExpr (realSet, intSet) a andalso isRealArithExpr (realSet, intSet) b
                    | C.PrimOp ("-", [a, b], _) => isRealArithExpr (realSet, intSet) a andalso isRealArithExpr (realSet, intSet) b
                    | C.PrimOp ("*", [a, b], _) => isRealArithExpr (realSet, intSet) a andalso isRealArithExpr (realSet, intSet) b
                    | C.PrimOp ("/", [a, b], _) => isRealArithExpr (realSet, intSet) a andalso isRealArithExpr (realSet, intSet) b
                    | _ => false

                  val tailVarSet0 =
                    if not allowUnboxedAccum then IntSet.empty
                    else
                      List.foldl (fn ((v, _), s) =>
                        if not (IntSet.member (!nonTailAssigned, v))
                           andalso isSome (IntMap.find (!tailAssignRhss, v))
                        then IntSet.add (s, v) else s) IntSet.empty cappedCands

                  (* Fixpoint for LKInt *)
                  fun computeIntSet (cur : IntSet.set) : IntSet.set =
                    let
                      val next =
                        IntSet.filter (fn v =>
                          let val rhss = getOpt (IntMap.find (!tailAssignRhss, v), []) in
                            List.all (isIntArithExpr cur) rhss
                          end) cur
                    in
                      if IntSet.isEmpty (IntSet.difference (cur, next)) then cur else computeIntSet next
                    end
                  val intVarSet =
                    if allowUnboxedAccum then computeIntSet tailVarSet0 else IntSet.empty

                  val remTailForReal = IntSet.difference (tailVarSet0, intVarSet)
                  fun computeRealSet (cur : IntSet.set) : IntSet.set =
                    let
                      val next =
                        IntSet.filter (fn v =>
                          let val rhss = getOpt (IntMap.find (!tailAssignRhss, v), []) in
                            List.all (fn r =>
                              isRealArithExpr (cur, intVarSet) r
                              andalso (hasDFloatLit r orelse
                                       case r of
                                         C.LexRef u => IntSet.member (cur, u)
                                       | C.PrimOp (_, args, _) =>
                                           List.exists (fn C.LexRef u => IntSet.member (cur, u) | _ => false) args
                                       | _ => false)) rhss
                          end) cur
                    in
                      if IntSet.isEmpty (IntSet.difference (cur, next)) then cur else computeRealSet next
                    end
                  val realVarSet =
                    if allowUnboxedAccum then computeRealSet remTailForReal else IntSet.empty
                  val needsSlowFallback =
                    not (IntSet.isEmpty intVarSet andalso IntSet.isEmpty realVarSet)

                  val promotedList : (int * M.atom * loop_kind * int) list =
                    List.map (fn (v, cell) =>
                      let
                        val kind =
                          if IntSet.member (intVarSet, v) then LKInt
                          else if IntSet.member (realVarSet, v) then LKReal
                          else LKVal
                      in
                        (v, cell, kind, fresh ())
                      end) cappedCands

                  val activeLp : active_loop = {
                    tbId = id,
                    depth = depth,
                    jLoop = jLoop,
                    nSegs = nSegs,
                    vars = List.map (fn (v, cell, kind, pStamp) =>
                      {clVar = v, cell = cell, kind = kind, cur = aVar pStamp}) promotedList
                  }

                  val loopParamPairs : (int * Ty.ty) list =
                    (if nSegs >= 2 then [(segVar, Ty.int)] else if null promotedList then [(segVar, Ty.unit)] else [])
                    @ List.map (fn (_, _, kind, pStamp) => (pStamp, loopVarTy kind clTy)) promotedList

                  fun mkLoopEnv () : env =
                    let
                      val baseEnv = bindTagbody (env, id,
                        LocalTagbody {segFuns = segStamps, wantsReturn = NONE,
                                      joinRec = SOME {jLoop = jLoop, depth = depth}},
                        tagIndexPairs)
                      val vars' =
                        List.foldl (fn ((v, cell, kind, pStamp), vm) =>
                          IntMap.insert (vm, v, VBLoopCell {cell = cell, kind = kind, cur = aVar pStamp}))
                          (#vars baseEnv) promotedList
                    in
                      {vars = vars',
                       blocks = #blocks baseEnv,
                       tagbodies = #tagbodies baseEnv,
                       goTargets = #goTargets baseEnv,
                       knownTags = #knownTags baseEnv,
                       inHandleDepth = #inHandleDepth baseEnv,
                       insideFun = #insideFun baseEnv,
                       activeLoops = activeLp :: #activeLoops baseEnv}
                    end

                  val bodyLoopEnv = mkLoopEnv ()

                  fun jumpLoop (curE : env, targetSeg : int) : M.exp =
                    let
                      val varAtoms =
                        List.map (fn (v, _, _, pStamp) => curLoopAtom (curE, v, aVar pStamp)) promotedList
                      val args =
                        if nSegs >= 2 then cInt targetSeg :: varAtoms
                        else if null promotedList then [M.Unit]
                        else varAtoms
                    in
                      M.Jump (jLoop, args)
                    end

                  fun lowerIntArith (curE : env, e : C.cl_exp,
                                     kOk : M.atom -> M.exp, kFail : M.atom -> M.exp) : M.exp =
                    case e of
                      C.Lit (C.CFix z) => kOk (cIntInf z)
                    | C.LexRef u => kOk (curLoopAtom (curE, u, aGlob (#gNil cx)))
                    | C.PrimOp ("1+", [x], _) =>
                        lowerIntArith (curE, x, fn xi =>
                          let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, xi, cIntInf (fixMax ())), fn ok =>
                            M.If (ok,
                              let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, xi, cInt 1), kOk),
                              let1 (clTy, M.Con (Abi.tagValFixnum, clTy, xi), fn xBox =>
                                emitVector (clTy, aGlob (#gNil cx), [xBox, hoistFixAtom (cx, IntInf.fromInt 1)], fn vec =>
                                  let1 (clTy, M.App (aGlob (rtNumAdd cx), [vec]), kFail))))),
                          fn xBox =>
                            emitVector (clTy, aGlob (#gNil cx), [xBox, hoistFixAtom (cx, IntInf.fromInt 1)], fn vec =>
                              let1 (clTy, M.App (aGlob (rtNumAdd cx), [vec]), kFail)))
                    | C.PrimOp ("1-", [x], _) =>
                        lowerIntArith (curE, x, fn xi =>
                          let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, xi, cIntInf (fixMin ())), fn ok =>
                            M.If (ok,
                              let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, xi, cInt 1), kOk),
                              let1 (clTy, M.Con (Abi.tagValFixnum, clTy, xi), fn xBox =>
                                emitVector (clTy, aGlob (#gNil cx), [xBox, hoistFixAtom (cx, IntInf.fromInt 1)], fn vec =>
                                  let1 (clTy, M.App (aGlob (rtNumSub cx), [vec]), kFail))))),
                          fn xBox =>
                            emitVector (clTy, aGlob (#gNil cx), [xBox, hoistFixAtom (cx, IntInf.fromInt 1)], fn vec =>
                              let1 (clTy, M.App (aGlob (rtNumSub cx), [vec]), kFail)))
                    | C.PrimOp ("-", [x], _) =>
                        lowerIntArith (curE, x, fn xi =>
                          let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, xi, cIntInf (fixMin ())), fn ok =>
                            M.If (ok,
                              let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, cInt 0, xi), kOk),
                              let1 (clTy, M.Con (Abi.tagValFixnum, clTy, xi), fn xBox =>
                                emitVector (clTy, aGlob (#gNil cx), [xBox], fn vec =>
                                  let1 (clTy, M.App (aGlob (rtNumSub cx), [vec]), kFail))))),
                          fn xBox =>
                            emitVector (clTy, aGlob (#gNil cx), [xBox], fn vec =>
                              let1 (clTy, M.App (aGlob (rtNumSub cx), [vec]), kFail)))
                    | C.PrimOp (opStr, [a, b], _) =>
                        let
                          val (intOp, lo, hi, fbG) =
                            if opStr = "+" orelse opStr = "$+" then ("int_add", addSafeMin (), addSafeMax (), rtNumAdd cx)
                            else if opStr = "-" orelse opStr = "$-" then ("int_sub", addSafeMin (), addSafeMax (), rtNumSub cx)
                            else ("int_mul", mulSafeMin (), mulSafeMax (), rtNumMul cx)
                          fun boxAndOp (aCl : M.atom, bCl : M.atom) =
                            emitVector (clTy, aGlob (#gNil cx), [aCl, bCl], fn vec =>
                              let1 (clTy, M.App (aGlob fbG, [vec]), kFail))
                          fun inR (xi, cont, onOvf) =
                            let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, xi, cIntInf lo), fn ok1 =>
                              M.If (ok1,
                                let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, xi, cIntInf hi), fn ok2 =>
                                  M.If (ok2, cont (), onOvf ())),
                                onOvf ()))
                        in
                          lowerIntArith (curE, a, fn ai =>
                            lowerIntArith (curE, b, fn bi =>
                              inR (ai, fn () => inR (bi, fn () =>
                                let1 (Ty.int, prim2 (intOp, Ty.int, Ty.int, Ty.int, ai, bi), kOk),
                                fn () =>
                                  let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ai), fn aBox =>
                                    let1 (clTy, M.Con (Abi.tagValFixnum, clTy, bi), fn bBox =>
                                      boxAndOp (aBox, bBox)))),
                                fn () =>
                                  let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ai), fn aBox =>
                                    let1 (clTy, M.Con (Abi.tagValFixnum, clTy, bi), fn bBox =>
                                      boxAndOp (aBox, bBox)))),
                              fn bBox =>
                                let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ai), fn aBox =>
                                  boxAndOp (aBox, bBox))),
                            fn aBox => lowerExp cx curE allowLift false b (fn bBox => boxAndOp (aBox, bBox)))
                        end
                    | _ => lowerExp cx curE allowLift false e kFail

                  fun lowerRealArith (curE : env, e : C.cl_exp,
                                      kOk : M.atom -> M.exp, kFail : M.atom -> M.exp) : M.exp =
                    case e of
                      C.Lit (C.CDFloat r) => emitReal (r, kOk)
                    | C.Lit (C.CFix z) =>
                        let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, cIntInf z), kOk)
                    | C.LexRef u =>
                        let val cur = curLoopAtom (curE, u, aGlob (#gNil cx)) in
                          case IntMap.find (#vars curE, u) of
                            SOME (VBLoopCell {kind = LKInt, ...}) =>
                              let1 (realTy, prim1 ("int_to_real", Ty.int, realTy, cur), kOk)
                          | _ => kOk cur
                        end
                    | C.PrimOp ("1+", [x], _) =>
                        lowerRealArith (curE, x, fn xr =>
                          emitReal (1.0, fn r1 =>
                            let1 (realTy, prim2 ("real_add", realTy, realTy, realTy, xr, r1), kOk)),
                          fn xBox =>
                            emitVector (clTy, aGlob (#gNil cx), [xBox, hoistFixAtom (cx, IntInf.fromInt 1)], fn vec =>
                              let1 (clTy, M.App (aGlob (rtNumAdd cx), [vec]), kFail)))
                    | C.PrimOp ("1-", [x], _) =>
                        lowerRealArith (curE, x, fn xr =>
                          emitReal (1.0, fn r1 =>
                            let1 (realTy, prim2 ("real_sub", realTy, realTy, realTy, xr, r1), kOk)),
                          fn xBox =>
                            emitVector (clTy, aGlob (#gNil cx), [xBox, hoistFixAtom (cx, IntInf.fromInt 1)], fn vec =>
                              let1 (clTy, M.App (aGlob (rtNumSub cx), [vec]), kFail)))
                    | C.PrimOp ("-", [x], _) =>
                        lowerRealArith (curE, x, fn xr =>
                          let1 (realTy, prim1 ("real_neg", realTy, realTy, xr), kOk),
                          fn xBox =>
                            emitVector (clTy, aGlob (#gNil cx), [xBox], fn vec =>
                              let1 (clTy, M.App (aGlob (rtNumSub cx), [vec]), kFail)))
                    | C.PrimOp (opStr, [a, b], _) =>
                        let
                          val (realOp, isDiv, fbG) =
                            if opStr = "+" then ("real_add", false, rtNumAdd cx)
                            else if opStr = "-" then ("real_sub", false, rtNumSub cx)
                            else if opStr = "*" then ("real_mul", false, rtNumMul cx)
                            else ("real_div", true, rtNumDiv cx)
                          fun boxAndOp (aCl, bCl) =
                            emitVector (clTy, aGlob (#gNil cx), [aCl, bCl], fn vec =>
                              let1 (clTy, M.App (aGlob fbG, [vec]), kFail))
                        in
                          lowerRealArith (curE, a, fn ar =>
                            lowerRealArith (curE, b, fn br =>
                              if not isDiv then
                                let1 (realTy, prim2 (realOp, realTy, realTy, realTy, ar, br), kOk)
                              else
                                emitReal (0.0, fn z =>
                                  let1 (Ty.bool, prim2 ("real_eq", realTy, realTy, Ty.bool, br, z), fn isZ =>
                                    M.If (isZ,
                                      let1 (clTy, M.Con (Abi.tagValDFloat, clTy, ar), fn aBox =>
                                        let1 (clTy, M.Con (Abi.tagValDFloat, clTy, br), fn bBox =>
                                          boxAndOp (aBox, bBox))),
                                      let1 (realTy, prim2 (realOp, realTy, realTy, realTy, ar, br), kOk)))),
                              fn bBox =>
                                let1 (clTy, M.Con (Abi.tagValDFloat, clTy, ar), fn aBox =>
                                  boxAndOp (aBox, bBox))),
                            fn aBox => lowerExp cx curE allowLift false b (fn bBox => boxAndOp (aBox, bBox)))
                        end
                    | _ => lowerExp cx curE allowLift false e kFail

                  fun runTailInSlow (curE : env, vCur : int, vSlowAtom : M.atom,
                                     remTail : (int * C.cl_exp) list, nextSegOpt : int option) : M.exp =
                    flushLoopsToCells (cx, curE, 0,
                      let
                        val cellOfV =
                          case IntMap.find (#vars curE, vCur) of
                            SOME (VBLoopCell {cell, ...}) => cell
                          | _ => raise LowerError "missing loop cell"
                        fun stepSlow [] =
                              (case nextSegOpt of
                                 SOME nextSeg => M.Jump (jSlow, [cInt nextSeg])
                               | NONE => M.Jump (jAfter, [aGlob (#gNil cx)]))
                          | stepSlow ((w, r) :: rs) =
                              lowerExp cx slowSegEnv allowLift false (C.LexSet (w, r)) (fn _ => stepSlow rs)
                      in
                        letU (prim2 ("ref_set", Ty.refTy clTy, clTy, Ty.unit, cellOfV, vSlowAtom),
                          stepSlow remTail)
                      end)

                  fun lowerSeg (i : int, (prefix : C.cl_exp list, tailSets : (int * C.cl_exp) list, goSegOpt : int option)) : M.exp =
                    let
                      val nextSegOpt =
                        case goSegOpt of
                          SOME g => SOME g
                        | NONE => if i + 1 < nSegs then SOME (i + 1) else NONE

                      fun finishSeg (curE : env) : M.exp =
                        case nextSegOpt of
                          SOME tgt => jumpLoop (curE, tgt)
                        | NONE => flushLoopsToCells (cx, curE, 0, M.Jump (jAfter, [aGlob (#gNil cx)]))

                      fun lowerTail (curE : env, []) : M.exp = finishSeg curE
                        | lowerTail (curE, (v, rhs) :: restTail) =
                            case IntMap.find (#vars curE, v) of
                              SOME (VBLoopCell {kind = LKInt, ...}) =>
                                lowerIntArith (curE, rhs,
                                  fn newI => lowerTail (updateLoopVarInEnv (curE, v, newI), restTail),
                                  fn slowBox => runTailInSlow (curE, v, slowBox, restTail, nextSegOpt))
                            | SOME (VBLoopCell {kind = LKReal, ...}) =>
                                lowerRealArith (curE, rhs,
                                  fn newR => lowerTail (updateLoopVarInEnv (curE, v, newR), restTail),
                                  fn slowBox => runTailInSlow (curE, v, slowBox, restTail, nextSegOpt))
                            | _ =>
                                lowerExpE cx curE allowLift false (C.LexSet (v, rhs)) (fn curE2 => fn _ =>
                                  lowerTail (curE2, restTail))

                      fun lowerPrefix (curE : env, []) = lowerTail (curE, tailSets)
                        | lowerPrefix (curE, p :: ps) =
                            lowerExpE cx curE allowLift false p (fn curE2 => fn _ =>
                              lowerPrefix (curE2, ps))
                    in
                      lowerPrefix (bodyLoopEnv, prefix)
                    end

                  val loopBodyExp =
                    case parsedSegs of
                      [(0, seg0)] => lowerSeg (0, seg0)
                    | _ =>
                        M.Case (aVar segVar,
                          List.map (fn (i, seg) => (i, lowerSeg (i, seg))) parsedSegs,
                          SOME (flushLoopsToCells (cx, bodyLoopEnv, 0, M.Jump (jAfter, [aGlob (#gNil cx)]))))

                  fun unboxInitArgs ([], acc) =
                        let
                          val atoms = List.rev acc
                          val initArgs =
                            if nSegs >= 2 then cInt startSeg :: atoms
                            else if null promotedList then [M.Unit]
                            else atoms
                        in
                          M.Jump (jLoop, initArgs)
                        end
                    | unboxInitArgs ((_, cell, kind, _) :: rest, acc) =
                        let1 (clTy, prim1 ("ref_get", Ty.refTy clTy, clTy, cell), fn cv =>
                          case kind of
                            LKVal => unboxInitArgs (rest, cv :: acc)
                          | LKInt =>
                              M.Case (cv, [
                                (Abi.tagValFixnum,
                                 let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, cv), fn iv =>
                                   unboxInitArgs (rest, iv :: acc)))
                              ], SOME (M.Jump (jSlow, [cInt startSeg])))
                          | LKReal =>
                              M.Case (cv, [
                                (Abi.tagValDFloat,
                                 let1 (realTy, M.Decon (Abi.tagValDFloat, clTy, cv), fn rv' =>
                                   unboxInitArgs (rest, rv' :: acc)))
                              ], SOME (M.Jump (jSlow, [cInt startSeg]))))

                  val slowDispatchExp =
                    M.Case (aVar slowSegVar,
                      List.tabulate (nSegs, fn i =>
                        (i, let1 (clTy, M.App (aVar (Vector.sub (segStamps, i)), [M.Unit]), fn r =>
                              M.Jump (jAfter, [r])))),
                      SOME (M.Jump (jAfter, [aGlob (#gNil cx)])))

                  val enterLoopExp =
                    case entry of
                      C.Go {tagbodyId = gid, ...} =>
                        if gid = id then unboxInitArgs (promotedList, [])
                        else lowerExp cx slowEntryEnv allowLift false entry (fn _ =>
                               unboxInitArgs (promotedList, []))
                    | _ =>
                        lowerExp cx slowEntryEnv allowLift false entry (fn _ =>
                          unboxInitArgs (promotedList, []))
                in
                  if needsSlowFallback then
                    M.Fun (buildSegFdefs (),
                      M.Join (jAfter, [(resV, clTy)], finishSingleE env (aVar resV),
                        M.Join (jSlow, [(slowSegVar, Ty.int)], slowDispatchExp,
                          M.JoinRec (jLoop, loopParamPairs, loopBodyExp, enterLoopExp))))
                  else
                    M.Join (jAfter, [(resV, clTy)], finishSingleE env (aVar resV),
                      M.JoinRec (jLoop, loopParamPairs, loopBodyExp, enterLoopExp))
                end
            end
          else
            let
              val nSegs = List.length segments
              val tagIndexPairs =
                List.rev (#2 (List.foldl (fn ((tagId, _, _), (i, acc)) => (i + 1, (tagId, i) :: acc))
                                         (0, []) segments))
              val segIdxMap =
                List.foldl (fn ((tid, i), m) => IntMap.insert (m, tid, i)) IntMap.empty tagIndexPairs
              val refBoolTy = Ty.refTy Ty.bool
            in
              let1 (Ty.int, M.App (aGlob (rtFreshToken cx), [M.Unit]), fn tokAtom =>
                let1 (refBoolTy, prim1 ("ref_new", Ty.bool, refBoolTy, cBool true), fn aliveAtom =>
                  let
                    val tokV = case tokAtom of M.Var (tv, _) => tv | _ => raise LowerError "tok not var"
                    val aliveV = case aliveAtom of M.Var (av, _) => av | _ => raise LowerError "alive not var"
                    val tbEnv = incHandleDepth (clearKnownTags (bindTagbody (env, id,
                      EscapingTagbody {tokenVar = tokV, aliveVar = aliveV, segIndex = segIdxMap},
                      tagIndexPairs)))
                    val segStamps = Vector.tabulate (nSegs, fn _ => fresh ())
                    val driverF = fresh ()
                    val startIdxV = fresh ()
                    val runFromF = fresh ()
                    val runIdxV = fresh ()
                    val exVar = fresh ()

                    val segFdefs =
                      List.rev (#2 (List.foldl (fn ((_, _, segBody), (i, acc)) =>
                        let
                          val sf = Vector.sub (segStamps, i)
                          val dummyP = fresh ()
                          fun mkNextExp () =
                            if i + 1 < nSegs then
                              M.Return (M.App (aVar (Vector.sub (segStamps, i + 1)), [M.Unit]))
                            else
                              letU (prim2 ("ref_set", refBoolTy, Ty.bool, Ty.unit, aliveAtom, cBool false),
                                M.Return (M.Atom (aGlob (#gNil cx))))
                          val sBody = lowerExp cx tbEnv allowLift false segBody (fn _ => mkNextExp ())
                          val fdef : M.fundef = {
                            name = sf,
                            label = SOME ("cl$tb_eseg$" ^ Int.toString i), place = NONE,
                            tyvars = [],
                            params = [(dummyP, Ty.unit)],
                            result = clTy,
                            body = sBody
                          }
                        in
                          (i + 1, fdef :: acc)
                        end) (0, []) segments))

                    val runFromDef : M.fundef = {
                      name = runFromF,
                      label = SOME "cl$tb_runfrom", place = NONE,
                      tyvars = [],
                      params = [(runIdxV, Ty.int)],
                      result = clTy,
                      body =
                        M.Case (aVar runIdxV,
                          (~1, lowerExp cx tbEnv allowLift false entry (fn _ =>
                                 M.Return (M.App (aVar (Vector.sub (segStamps, 0)), [M.Unit]))))
                          :: List.tabulate (nSegs, fn i =>
                               (i, M.Return (M.App (aVar (Vector.sub (segStamps, i)), [M.Unit])))),
                          SOME (letU (prim2 ("ref_set", refBoolTy, Ty.bool, Ty.unit, aliveAtom, cBool false),
                                  M.Return (M.Atom (aGlob (#gNil cx))))))
                    }

                    val driverDef : M.fundef = {
                      name = driverF,
                      label = SOME "cl$tb_driver", place = NONE,
                      tyvars = [],
                      params = [(startIdxV, Ty.int)],
                      result = clTy,
                      body =
                        M.Handle (
                          M.Return (M.App (aVar runFromF, [aVar startIdxV])),
                          exVar,
                          let1 (Ty.int, M.App (aGlob (rtExnIsExit cx), [aVar exVar]), fn gotTok =>
                            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, gotTok, tokAtom), fn mine =>
                              M.If (mine,
                                let1 (clTy, M.App (aGlob (rtExnExitVal cx), [aVar exVar]), fn segVal =>
                                  M.Case (segVal, [
                                    (Abi.tagValFixnum,
                                     let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, segVal), fn segIdx =>
                                       M.Return (M.App (aVar driverF, [segIdx]))))
                                  ], SOME (
                                    letU (prim2 ("ref_set", refBoolTy, Ty.bool, Ty.unit, aliveAtom, cBool false),
                                      M.Return (M.Atom (aGlob (#gNil cx))))))),
                                letU (prim2 ("ref_set", refBoolTy, Ty.bool, Ty.unit, aliveAtom, cBool false),
                                  M.Raise (aVar exVar))))))
                    }
                  in
                    M.Fun (segFdefs @ [runFromDef, driverDef],
                      let1 (clTy, M.App (aVar driverF, [cInt ~1]), finishSingle))
                  end))
            end

      | C.Go {tagbodyId, segId, ...} =>
          (case IntMap.find (#tagbodies env, tagbodyId) of
             SOME (LocalTagbody {segFuns, wantsReturn, joinRec}) =>
               (case IntMap.find (#goTargets env, segId) of
                  SOME (_, segIdx) =>
                    (case joinRec of
                       SOME {jLoop, depth} =>
                         flushLoopsToCells (cx, env, depth + 1,
                           let
                             val lp =
                               case List.find (fn l => #tbId l = tagbodyId) (#activeLoops env) of
                                 SOME l => l
                               | NONE => raise LowerError "missing active loop for Go"
                             val varAtoms =
                               List.map (fn lv => curLoopAtom (env, #clVar lv, #cur lv)) (#vars lp)
                             val args =
                               if #nSegs lp >= 2 then cInt segIdx :: varAtoms
                               else if null varAtoms then [M.Unit]
                               else varAtoms
                           in
                             M.Jump (jLoop, args)
                           end)
                     | NONE =>
                         flushLoopsToCells (cx, env, 0,
                           let val sf = Vector.sub (segFuns, segIdx) in
                             case wantsReturn of
                               NONE => M.Return (M.App (aVar sf, [M.Unit]))
                             | SOME jAfter =>
                                 let1 (clTy, M.App (aVar sf, [M.Unit]), fn r => M.Jump (jAfter, [r]))
                           end))
                | NONE => raise LowerError ("unknown Go segId " ^ Int.toString segId))
           | SOME (EscapingTagbody {tokenVar, aliveVar, segIndex}) =>
               (case IntMap.find (segIndex, segId) of
                  SOME segIdx =>
                    flushLoopsToCells (cx, env, 0,
                      let1 (Ty.bool, prim1 ("ref_get", Ty.refTy Ty.bool, Ty.bool, aVar aliveVar), fn alive =>
                        M.If (alive,
                          let1 (clTy, M.Con (Abi.tagValFixnum, clTy, aVar tokenVar), fn tokCl =>
                            let val segFix = hoistFixAtom (cx, IntInf.fromInt segIdx) in
                              emitVector (clTy, aGlob (#gNil cx), [tokCl, segFix], fn vec =>
                                let1 (Ty.exn, M.App (aGlob (rtMakeExitExn cx), [vec]), fn ex =>
                                  M.Raise ex))
                            end),
                          let1 (clTy, M.App (aGlob (rtRaiseExpiredExit cx), [cStr "GO target tagbody no longer exists"]),
                            fn _ =>
                              let1 (Ty.exnCon, M.BuiltinExn 0, fn ec =>
                                let1 (Ty.exn, M.MkExn (ec, M.Unit), fn ex =>
                                  M.Raise ex))))))
                | NONE => raise LowerError ("unknown escaping Go segId " ^ Int.toString segId))
           | NONE => raise LowerError ("unbound Go tagbody tb" ^ Int.toString tagbodyId))

      | C.Catch (tagExp, bodyExp, _) =>
          lowerExpE cx env allowLift false tagExp (fn env1 => fn tagAtom =>
            let1 (Ty.int, M.App (aGlob (rtCatchPush cx), [tagAtom]), fn tokAtom =>
              let
                val j = fresh ()
                val rv = fresh ()
                val exVar = fresh ()
                val tryExp =
                  lowerExp cx (incHandleDepth env1) allowLift mvOut bodyExp (fn v =>
                    letU (M.App (aGlob (rtCatchPop cx), [tokAtom]),
                      M.Jump (j, [v])))
                val handlerExp =
                  let1 (Ty.int, M.App (aGlob (rtExnIsThrow cx), [aVar exVar]), fn gotTok =>
                    let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, gotTok, tokAtom), fn mine =>
                      M.If (mine,
                        let1 (clTy, M.App (aGlob (rtExnThrowVal cx), [aVar exVar]), fn tv =>
                          letU (M.App (aGlob (rtCatchPop cx), [tokAtom]),
                            M.Jump (j, [tv]))),
                        letU (M.App (aGlob (rtCatchPop cx), [tokAtom]),
                          M.Raise (aVar exVar)))))
              in
                M.Join (j, [(rv, clTy)], k env1 (aVar rv),
                  M.Handle (tryExp, exVar, handlerExp))
              end))

      | C.Throw (tagExp, valExp, _) =>
          lowerExpE cx env allowLift false tagExp (fn env1 => fn tagAtom =>
            lowerExpE cx env1 allowLift true valExp (fn env2 => fn valAtom =>
              flushLoopsToCells (cx, env2, 0,
                emitVector (clTy, aGlob (#gNil cx), [tagAtom, valAtom], fn vec =>
                  let1 (Ty.exn, M.App (aGlob (rtMakeThrowExn cx), [vec]), fn ex =>
                    M.Raise ex)))))

      | C.UnwindProtect (protExp, cleanupExp, _) =>
          let
            val j = fresh ()
            val rv = fresh ()
            val exVar = fresh ()
            val cleanFun = fresh ()
            val dummyP = fresh ()
            val cleanDef : M.fundef = {
              name = cleanFun,
              label = SOME "cl$cleanup", place = NONE,
              tyvars = [],
              params = [(dummyP, Ty.unit)],
              result = Ty.unit,
              body = lowerExp cx (enterFunEnv env) allowLift false cleanupExp (fn _ => M.Return (M.Atom M.Unit))
            }
            val tryExp =
              lowerExp cx (incHandleDepth env) allowLift mvOut protExp (fn protRes =>
                let1 (clTy, M.App (aGlob (rtMvSave cx), [protRes]), fn carrier =>
                  letU (M.App (aVar cleanFun, [M.Unit]),
                    let1 (clTy, M.App (aGlob (rtMvRestore cx), [carrier]), fn restored =>
                      M.Jump (j, [restored])))))
            val handlerExp =
              let1 (clTy, M.App (aGlob (rtMvSave cx), [aGlob (#gNil cx)]), fn carrier =>
                letU (M.App (aVar cleanFun, [M.Unit]),
                  let1 (clTy, M.App (aGlob (rtMvRestore cx), [carrier]), fn _ =>
                    M.Raise (aVar exVar))))
          in
            M.Fun ([cleanDef],
              M.Join (j, [(rv, clTy)], k env (aVar rv),
                M.Handle (tryExp, exVar, handlerExp)))
          end

      | C.LoadTimeValue {id, ...} =>
          (case IntMap.find (#ltvGlobals cx, id) of
             (* (a step: a function sets it, where there are many of them) *)
             SOME gLtv => let1 (clTy, prim1 ("global_read", clTy, clTy, aGlob gLtv), finishSingle)
           | NONE => raise LowerError ("missing LoadTimeValue global ltv" ^ Int.toString id))

      | C.PrimOp ("$defun", [nmExp, C.Lam lam], _) =>
          let
            val exportFunOpt = if allowLift then extractStaticFunName nmExp else NONE
            val (preStampOpt, defKeyOpt) =
              case exportFunOpt of
                SOME fnName =>
                  let val key = funNameKey fnName in
                    case StringMap.find (#sameUnitFuns cx, key) of
                      SOME ({stamp, ...}, lamId) =>
                        if allowLift andalso #id lam = lamId then (SOME stamp, SOME key)
                        else (NONE, NONE)
                    | NONE => (NONE, NONE)
                  end
              | NONE => (NONE, NONE)
          in
            lowerExpE cx env allowLift false nmExp (fn env1 => fn nmAtom =>
              lowerLamWithStamp (cx, enterFunEnv env1, allowLift, lam, exportFunOpt, preStampOpt, fn fnAtom =>
                emitSetfFunDispatch (cx, "$defun", nmAtom, SOME fnAtom, fn res =>
                  ((case defKeyOpt of
                      SOME dk => #sameUnitDefined cx := StringSet.add (!(#sameUnitDefined cx), dk)
                    | NONE => ());
                   finishSingleE env1 res))))
          end

      | C.PrimOp (nm, args, _) =>
          lowerListE cx env allowLift args (fn env1 => fn argAtoms =>
            emitPrimOp (cx, env1, nm, argAtoms, mvOut, k env1))
    end

  and lowerGeneralMVCall (cx : ctx) (env : env) (allowLift : bool) (mvOut : bool)
                         (fnExp : C.cl_exp) (argExps : C.cl_exp list)
                         (k : M.atom -> M.exp) : M.exp =
    let
      val st = #st cx
      val clTy = #clTy st
      val refClTy = Ty.refTy clTy
      val tupleRefTy = Ty.tuple [refClTy, refClTy]
      val _ = mvOut

      fun emitCons (ca : M.atom, cd : M.atom, cont : M.atom -> M.exp) : M.exp =
        let1 (refClTy, prim1 ("ref_new", clTy, refClTy, ca), fn ra =>
          let1 (refClTy, prim1 ("ref_new", clTy, refClTy, cd), fn rd =>
            let1 (tupleRefTy, M.Tuple [ra, rd], fn tup =>
              let1 (clTy, M.Con (Abi.tagValCons, clTy, tup), cont))))

      fun evalArgs ([], accLists, cont) =
            let val revLists = List.rev accLists in
              case revLists of
                [] => cont (aGlob (#gNil cx))
              | [singleList] => cont singleList
              | manyLists =>
                  emitVector (clTy, aGlob (#gNil cx), immStrAtom (cx, "append") :: manyLists, fn vec =>
                    let1 (clTy, M.App (aGlob (rtPrimCall cx), [vec]), cont))
            end
        | evalArgs (a :: rest, accLists, cont) =
            if expIsSingleValue (cx, a) then
              lowerExp cx env allowLift false a (fn v =>
                emitCons (v, aGlob (#gNil cx), fn lst1 =>
                  evalArgs (rest, lst1 :: accLists, cont)))
            else
              emitSetMvCount1 (cx,
                lowerExp cx env allowLift true a (fn primVal =>
                  let1 (clTy, M.App (aGlob (rtMvCapture cx), [primVal]), fn valList =>
                    evalArgs (rest, valList :: accLists, cont))))
    in
      lowerExp cx env allowLift false fnExp (fn fnAtom =>
        evalArgs (argExps, [], fn allArgsList =>
          emitSetMvCount1 (cx,
            emitVector (clTy, aGlob (#gNil cx), [fnAtom, allArgsList], fn vec =>
              let1 (clTy, M.App (aGlob (rtApply cx), [vec]), k)))))
    end

  (* ---- Entry point: ClCore.program -> Mid.program ---- *)

  fun lowerWithOptRes (opts : options, support : Abi.layer, optRes : O.opt_result,
                       skipOuterSubsysEnsure : bool) : lowered =
    let
      val prog = #program optRes
      val st = Abi.registerClTypes ()
      val arrSt = Abi.arrayTypesOf st
      val clTy = #clTy st
      val captured = O.capturedVars prog
      val evalReach = #evalReachable optRes

      val sameUnitMap =
        let
          val counts = ref StringMap.empty
          val disq = ref StringSet.empty
          val defs = ref StringMap.empty
          fun inc k = counts := StringMap.insert (!counts, k, getOpt (StringMap.find (!counts, k), 0) + 1)
          fun disqOpt NONE = () | disqOpt (SOME fnm) = disq := StringSet.add (!disq, funNameKey fnm)
          fun scan (isTopSpine, e) =
            case e of
              C.Progn es => List.app (fn a => scan (isTopSpine, a)) es
            | C.PrimOp ("$defun", [nmExp, C.Lam lam], _) =>
                (case extractStaticFunName nmExp of
                   SOME fnm =>
                     let val k = funNameKey fnm in
                       if isTopSpine then
                         (inc k;
                          if StringMap.find (!counts, k) = SOME 1 then defs := StringMap.insert (!defs, k, lam)
                          else disq := StringSet.add (!disq, k))
                       else disq := StringSet.add (!disq, k)
                     end
                 | NONE => ())
            | C.PrimOp ("$set-fdefinition", [nmExp, rhs], _) =>
                (disqOpt (extractStaticFunName nmExp); scan (false, rhs))
            | C.PrimOp ("$fmakunbound", [nmExp], _) =>
                disqOpt (extractStaticFunName nmExp)
            | C.PrimOp (_, args, _) => List.app (fn a => scan (false, a)) args
            | C.Let (bs, b) => (List.app (fn (_, r) => scan (false, r)) bs; scan (false, b))
            | C.Labels (bs, b) => (List.app (fn (_, l) => scan (false, #body l)) bs; scan (false, b))
            | C.Lam l => scan (false, #body l)
            | C.App (f, args, _) => (scan (false, f); List.app (fn a => scan (false, a)) args)
            | C.If (c, t, f) => (scan (false, c); scan (false, t); scan (false, f))
            | C.Block {body, ...} => scan (false, body)
            | C.ReturnFrom {value, ...} => scan (false, value)
            | C.Tagbody {entry, segments, ...} =>
                (scan (false, entry); List.app (fn (_, _, b) => scan (false, b)) segments)
            | _ => ()
          val () = scan (true, #init prog)
        in
          StringMap.foldli (fn (k, lam as {id, spec, ...}, acc) =>
            if StringMap.find (!counts, k) = SOME 1 andalso not (StringSet.member (!disq, k)) then
              case IntMap.find (#lamInfo optRes, id) of
                SOME info =>
                  if #isClosed info then
                    let
                      val arityOpt =
                        if isSimpleFixedSpec spec then SOME (List.length (#req spec)) else NONE
                    in
                      StringMap.insert (acc, k,
                        ({stamp = fresh (), arity = arityOpt, touchesMV = #touchesMV info}, id))
                    end
                  else acc
              | NONE => acc
            else acc) StringMap.empty (!defs)
        end

      val impReg = MidBuilder.newImportRegistry ()
      val valDefs : M.def list ref = ref []
      val symCache : int StringMap.map ref = ref StringMap.empty
      val strCache : int StringMap.map ref = ref StringMap.empty
      val symValRefCache : int StringMap.map ref = ref StringMap.empty
      val funGuardCache : int StringMap.map ref = ref StringMap.empty
      val fixCache : int StringMap.map ref = ref StringMap.empty

      val gNil = fresh ()
      val gUnbound = fresh ()
      val () = valDefs := M.Val (gUnbound, ([], clTy), M.Return (M.Atom (M.Con0 (Abi.tagValUnbound, clTy))))
                           :: M.Val (gNil, ([], clTy), M.Return (M.Atom (M.Con0 (Abi.tagValNil, clTy))))
                           :: !valDefs

      fun registerImpFun (imp as {name, key, arity, touchesMV} : imported_fun, m) =
        let
          val paramTys =
            case arity of
              NONE => [vectorTy clTy]
            | SOME 0 => [Ty.unit]
            | SOME n => List.tabulate (n, fn _ => clTy)
          val impSt = MidBuilder.registerImport (impReg, key, paramTys, clTy, true)
        in
          StringMap.insert (m, funNameKey name, {stamp = impSt, arity = arity, touchesMV = touchesMV})
        end

      val importedFunMap =
        List.foldl registerImpFun StringMap.empty (#importedFuns opts)

      (* Reserve LoadTimeValue globals in post-order *)
      val ltvEntries = collectLtvPostOrder (#init prog)
      val (ltvList, ltvGlobals) =
        List.foldl (fn ((id, form, _), (lst, m)) =>
          let val g = fresh () in
            ((id, g, form) :: lst, IntMap.insert (m, id, g))
          end) ([], IntMap.empty) ltvEntries
      val ltvOrdered = List.rev ltvList

      val cx0 : ctx = {
        st = st,
        arrSt = arrSt,
        support = support,
        impReg = impReg,
        valDefs = valDefs,
        symCache = symCache,
        strCache = strCache,
        symValRefCache = symValRefCache,
        funGuardCache = funGuardCache,
        fixCache = fixCache,
        gNil = gNil,
        gUnbound = gUnbound,
        gT = fresh (),
        gSetfSym = fresh (),
        gStructMarker = fresh (),
        mvCountRefGlobal = ref NONE,
        mvBufGlobal = ref NONE,
        ltvGlobals = ltvGlobals,
        optRes = optRes,
        capturedVars = captured,
        evalReachable = evalReach,
        topFuns = ref [],
        topFunExports = ref [],
        exportedNames = ref StringSet.empty,
        importedFuns = importedFunMap,
        sameUnitFuns = sameUnitMap,
        sameUnitDefined = ref StringSet.empty
      }

      (* Populate real gT, gSetfSym, and gStructMarker into valDefs *)
      val tSymKey = rtInternCl cx0
      val gT = addValDef (cx0, clTy, M.Return (M.App (aGlob tSymKey, [cStr "T"])))
      val gSetfSym = addValDef (cx0, clTy, M.Return (M.App (aGlob tSymKey, [cStr "SETF"])))
      val gStructMarker = addValDef (cx0, clTy, M.Return (M.App (aGlob tSymKey, [cStr "%__RLISP-STRUCT-INSTANCE__"])))
      val () = #symCache cx0 := StringMap.insert (!(#symCache cx0), "COMMON-LISP\000T", gT)
      val () = #symCache cx0 := StringMap.insert (!(#symCache cx0), "COMMON-LISP\000SETF", gSetfSym)
      val () = #symCache cx0 := StringMap.insert (!(#symCache cx0), "COMMON-LISP\000%__RLISP-STRUCT-INSTANCE__", gStructMarker)

      val cx : ctx = {
        st = #st cx0,
        arrSt = #arrSt cx0,
        support = #support cx0,
        impReg = impReg,
        valDefs = #valDefs cx0,
        symCache = #symCache cx0,
        strCache = #strCache cx0,
        symValRefCache = #symValRefCache cx0,
        funGuardCache = #funGuardCache cx0,
        fixCache = #fixCache cx0,
        gNil = gNil,
        gUnbound = gUnbound,
        gT = gT,
        gSetfSym = gSetfSym,
        gStructMarker = gStructMarker,
        mvCountRefGlobal = #mvCountRefGlobal cx0,
        mvBufGlobal = #mvBufGlobal cx0,
        ltvGlobals = #ltvGlobals cx0,
        optRes = #optRes cx0,
        capturedVars = #capturedVars cx0,
        evalReachable = #evalReachable cx0,
        topFuns = #topFuns cx0,
        topFunExports = #topFunExports cx0,
        exportedNames = #exportedNames cx0,
        importedFuns = #importedFuns cx0,
        sameUnitFuns = #sameUnitFuns cx0,
        sameUnitDefined = #sameUnitDefined cx0
      }

      val printMV =
        case #entry opts of
          EntryPrint => #progTouchesMV optRes
        | _ => false

      fun finishWithResult (res : M.atom) : M.exp =
        case #entry opts of
          EntryLibrary => M.Return (M.Atom M.Unit)
        | EntryRun =>
            letU (M.App (aGlob (rtFlushStreams cx), [M.Unit]), M.Return (M.Atom M.Unit))
        | EntryPrint =>
            if not printMV then
              let1 (clTy, M.App (aGlob (rtPrintVal cx), [res]), fn _ =>
                letU (M.App (aGlob (rtFlushStreams cx), [M.Unit]),
                  M.Return (M.Atom M.Unit)))
            else
              let
                val gCntRef = getMvCountRef cx
                val gBuf = getMvBuf cx
              in
                let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob gCntRef), fn cnt =>
                  let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, cnt, cInt 1), fn hasOne =>
                    M.If (hasOne,
                      let
                        val loopF = fresh ()
                        val idxV = fresh ()
                        val cntV = fresh ()
                        val loopDef : M.fundef = {
                          name = loopF,
                          label = SOME "cl$print_mv", place = NONE,
                          tyvars = [],
                          params = [(idxV, Ty.int), (cntV, Ty.int)],
                          result = Ty.unit,
                          body =
                            let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, aVar idxV, aVar cntV), fn more =>
                              M.If (more,
                                let1 (clTy, prim2 ("array_sub", arrayTy clTy, Ty.int, clTy, aGlob gBuf, aVar idxV), fn el =>
                                  let1 (clTy, M.App (aGlob (rtPrintVal cx), [el]), fn _ =>
                                    let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar idxV, cInt 1), fn nextI =>
                                      M.Return (M.App (aVar loopF, [nextI, aVar cntV]))))),
                                M.Return (M.Atom M.Unit)))
                        }
                      in
                        let1 (clTy, M.App (aGlob (rtPrintVal cx), [res]), fn _ =>
                          M.Fun ([loopDef],
                            letU (M.App (aVar loopF, [cInt 1, cnt]),
                              letU (M.App (aGlob (rtFlushStreams cx), [M.Unit]),
                                M.Return (M.Atom M.Unit)))))
                      end,
                      letU (M.App (aGlob (rtFlushStreams cx), [M.Unit]),
                        M.Return (M.Atom M.Unit)))))
              end

      (* Lower main program init; chunk long top-level Progn spines into local M.Fun
         helpers so linear-scan register allocation never processes one huge Do block. *)
      val entryInitBody =
        let
          fun flattenProgn (C.Progn xs, acc) = List.foldl flattenProgn acc xs
            | flattenProgn (x, acc) = x :: acc
          val flat = List.rev (flattenProgn (#init prog, []))
        in
          if List.length flat <= 32 then
            lowerExp cx emptyEnv true printMV (#init prog) finishWithResult
          else
            let
              val n = List.length flat
              val initPrefix = List.take (flat, n - 1)
              val lastExp = List.nth (flat, n - 1)
              fun splitChunks (_, []) = []
                | splitChunks (k, xs) =
                    if List.length xs <= k then [xs]
                    else List.take (xs, k) :: splitChunks (k, List.drop (xs, k))
              val chunks = splitChunks (32, initPrefix)
              val (_, defsRev, callFunsRev) =
                List.foldl (fn (chunk, (idx, defsAcc, callsAcc)) =>
                  let
                    val fnId = fresh ()
                    val argP = fresh ()
                    fun lowerChunk [] = M.Return (M.Atom M.Unit)
                      | lowerChunk (x :: xs) =
                          lowerExp cx emptyEnv true false x (fn _ => lowerChunk xs)
                    val fdef : M.fundef = {
                      name = fnId,
                      label = SOME ("cl$init_chunk$" ^ Int.toString idx), place = NONE,
                      tyvars = [],
                      params = [(argP, Ty.unit)],
                      result = Ty.unit,
                      body = lowerChunk chunk
                    }
                  in
                    (idx + 1, fdef :: defsAcc, fnId :: callsAcc)
                  end) (0, [], []) chunks
              val defs = List.rev defsRev
              val callFuns = List.rev callFunsRev
              val tail = lowerExp cx emptyEnv true printMV lastExp finishWithResult
              val calls =
                List.foldr (fn (fnId, acc) => letU (M.App (aVar fnId, [M.Unit]), acc))
                  tail callFuns
            in
              M.Fun (defs, calls)
            end
        end

      val entryBody =
        if printMV then emitSetMvCount1 (cx, entryInitBody) else entryInitBody

      (* Lower LoadTimeValue cells (evaluated post-order inside first Do after rt_init).
         Chunk into small local M.Fun helpers when there are many LTVs so linear-scan
         backends never see a single multi-hundred-thousand-line Do block. *)
      fun buildLtvInits (ltvs : (int * int * C.cl_exp) list, tailExp : M.exp) : M.exp =
        let
          fun buildSeq ([], contExp) = contExp
            | buildSeq ((_, gLtv, ltvForm) :: rest, contExp) =
                lowerExp cx emptyEnv false false ltvForm (fn v =>
                  letU (M.SetGlobal (gLtv, v), buildSeq (rest, contExp)))
          fun splitChunks (_, []) = []
            | splitChunks (n, xs) =
                if List.length xs <= n then [xs]
                else List.take (xs, n) :: splitChunks (n, List.drop (xs, n))
        in
          if List.length ltvs <= 32 then buildSeq (ltvs, tailExp)
          else
            let
              val chunks = splitChunks (32, ltvs)
              val (_, defsRev, callFunsRev) =
                List.foldl (fn (chunk, (idx, defsAcc, callsAcc)) =>
                  let
                    val fnId = fresh ()
                    val argP = fresh ()
                    val fdef : M.fundef = {
                      name = fnId,
                      label = SOME ("cl$ltv_chunk$" ^ Int.toString idx), place = NONE,
                      tyvars = [],
                      params = [(argP, Ty.unit)],
                      result = Ty.unit,
                      body = buildSeq (chunk, M.Return (M.Atom M.Unit))
                    }
                  in
                    (idx + 1, fdef :: defsAcc, fnId :: callsAcc)
                  end) (0, [], []) chunks
              val defs = List.rev defsRev
              val callFuns = List.rev callFunsRev
              val calls =
                List.foldr (fn (fnId, acc) => letU (M.App (aVar fnId, [M.Unit]), acc))
                  tailExp callFuns
            in
              M.Fun (defs, calls)
            end
        end

      val mvCountRefGlobalOpt = !(#mvCountRefGlobal cx)
      val mvBufGlobalOpt = !(#mvBufGlobal cx)

      val doBindGlobals : (int * M.scheme) list =
        (case mvCountRefGlobalOpt of SOME g => [(g, ([], Ty.refTy Ty.int))] | NONE => [])
        @ (case mvBufGlobalOpt of SOME g => [(g, ([], arrayTy clTy))] | NONE => [])
        @ List.map (fn (_, gLtv, _) => (gLtv, ([], clTy))) ltvOrdered

      fun wrapMvGlobals (bodyExp : M.exp) : M.exp =
        let
          val b1 =
            case mvBufGlobalOpt of
              SOME g =>
                let1 (arrayTy clTy, M.App (aGlob (rtMvBuf cx), [M.Unit]), fn bufA =>
                  letU (M.SetGlobal (g, bufA), bodyExp))
            | NONE => bodyExp
          val b2 =
            case mvCountRefGlobalOpt of
              SOME g =>
                let1 (Ty.refTy Ty.int, M.App (aGlob (rtMvCountRef cx), [M.Unit]), fn refA =>
                  letU (M.SetGlobal (g, refA), b1))
            | NONE => b1
        in
          b2
        end

      fun wrapRtInit (bodyExp : M.exp) : M.exp =
        if #initRuntime opts then
          letU (M.App (aGlob (rtInit cx), [M.Unit]), bodyExp)
        else
          bodyExp

      fun wrapSubsysEnsure (bodyExp : M.exp) : M.exp =
        if skipOuterSubsysEnsure then bodyExp
        else
          case #entry opts of
            EntryLibrary => bodyExp
          | _ =>
              if #evalReachable optRes then
                letU (M.App (aGlob (rtEnsureAllSubsystems cx), [M.Unit]), bodyExp)
              else
                let val mask = computeStaticSubsysMask (#program optRes) in
                  if mask = 0 then bodyExp
                  else letU (M.App (aGlob (rtEnsureSubsystems cx), [cInt mask]), bodyExp)
                end

      val topFunDefs = List.rev (!(#topFuns cx))
      val rawExports = List.rev (!(#topFunExports cx))
      val midExports = List.map (fn e => (#stamp e, #exportName e)) rawExports
      val funExports =
        List.map (fn e => {
          name = #name e,
          exportName = #exportName e,
          arity = #arity e,
          touchesMV = #touchesMV e
        }) rawExports

      val midProg : M.program =
        if null doBindGlobals andalso not (#initRuntime opts) andalso null topFunDefs then
          List.rev (!(#valDefs cx)) @ [M.Do ([], entryBody)]
        else if null topFunDefs then
          let
            val initAndEntry =
              wrapRtInit (
                wrapMvGlobals (
                  wrapSubsysEnsure (
                    buildLtvInits (ltvOrdered, entryBody))))
          in
            List.rev (!(#valDefs cx)) @ [M.Do (doBindGlobals, initAndEntry)]
          end
        else
          let
            val doInitExp =
              wrapRtInit (
                wrapMvGlobals (
                  wrapSubsysEnsure (
                    buildLtvInits (ltvOrdered, M.Return (M.Atom M.Unit)))))
          in
            List.rev (!(#valDefs cx))
            @ [M.Do (doBindGlobals, doInitExp),
               M.Funs topFunDefs,
               M.Do ([], entryBody)]
          end
    in
      {
        mid = midProg,
        imports = MidBuilder.importEntries impReg,
        exports = midExports,
        funExports = funExports,
        evalReachable = #evalReachable optRes,
        clTypes = st
      }
    end

  fun compileMidUnit ({identity, lower = opts, lowered} : {identity : string, lower : options, lowered : lowered}) =
    let
      val _ = opts
      (* taken apart, so that nothing here keeps the unit's Mid while its
         passes make it anew *)
      val {mid, imports, exports, funExports, evalReachable, ...} = lowered
      val u = MidBuilder.compileMidUnit {
        identity = identity,
        mid = mid,
        imports = imports,
        exports = exports,
        onError = LowerError
      }
      val fExports : exported_fun list =
        List.map (fn fe => {
          name = #name fe,
          key = {unit = identity, number = exportNumber (#exportName fe)},
          arity = #arity fe,
          touchesMV = #touchesMV fe
        }) funExports
    in
      {unit = u, funs = fExports, evalReachable = evalReachable}
    end

  fun lower (opts : options, prog0 : C.program) : lowered =
    let
      val tgt = !CompilerSettings.target
      val support =
        case #support opts of
          SOME l => l
        | NONE =>
            Abi.loadDir ("bin/rlisp.support.layer/" ^ tgt)
            handle Abi.SupportError msg => raise LowerError msg
      val optRes = O.optimize (#optOptions opts, prog0)
    in
      lowerWithOptRes (opts, support, optRes, false)
    end

  fun lowerWhole ({lower = opts, stdlib, user} : {lower : options, stdlib : C.program, user : C.program}) : lowered =
    let
      val tgt = !CompilerSettings.target
      val support =
        case #support opts of
          SOME l => l
        | NONE =>
            Abi.loadDir ("bin/rlisp.support.layer/" ^ tgt)
            handle Abi.SupportError msg => raise LowerError msg
      val userEvalReach = O.isWholeEvalReachable user
      val userMask = computeStaticSubsysMask user
      val boundaryArg =
        if userEvalReach then IntInf.fromInt ~1
        else IntInf.fromInt (~2 - userMask)
      val barrier =
        C.App (C.FunRef (C.FunSym {pkg = SOME "COMMON-LISP", name = "%ENSURE-SUBSYS"}),
          [C.Lit (C.CFix boundaryArg)],
          C.noSpan)
      val userWithBarrier : C.program = {
        package = #package user,
        decls = #decls user,
        init = C.Progn [barrier, #init user]
      }
      val optRes = O.optimizeWholeMerged {
        opts = #optOptions opts,
        stdlib = stdlib,
        user = userWithBarrier
      }
    in
      lowerWithOptRes (opts, support, optRes, true)
    end

  fun compileUnit ({identity, lower = opts} : unit_options, prog0 : C.program) =
    let
      val lowered = lower (opts, prog0)
    in
      compileMidUnit {identity = identity, lower = opts, lowered = lowered}
    end

  fun flushMidCaches () : unit =
    let
      val savedStats = !Pass.stats
      val savedBefore = !Pass.dumpBefore
      val savedAfter = !Pass.dumpAfter
      val savedLintGiven = !Pass.lintGiven
      val savedLintDef = !Pass.lintDefault
      fun restore () =
        (Pass.stats := savedStats;
         Pass.dumpBefore := savedBefore;
         Pass.dumpAfter := savedAfter;
         Pass.lintGiven := savedLintGiven;
         Pass.lintDefault := savedLintDef)
    in
      Pass.stats := false;
      Pass.dumpBefore := [];
      Pass.dumpAfter := [];
      Pass.lintGiven := SOME Pass.off;
      Pass.lintDefault := Pass.off;
      (ignore (MidBuilder.compileMidUnit {
         identity = "__rlisp_flush",
         mid = [M.Do ([], M.Return (M.Atom M.Unit))],
         imports = [],
         exports = [],
         onError = LowerError
       });
       restore ())
      handle e => (restore (); raise e)
    end

  fun compileWholeUnit ({identity, lower = opts, stdlib, user} : {
        identity : string, lower : options, stdlib : C.program, user : C.program}) =
    let
      val res =
        let
          val lowered = lowerWhole {lower = opts, stdlib = stdlib, user = user}
        in
          compileMidUnit {identity = identity, lower = opts, lowered = lowered}
        end
    in
      flushMidCaches ();
      res
    end

  fun compileAndLinkWhole (opts : options, prog : C.program, outPath : string) : unit =
    let
      val tgt = !CompilerSettings.target
      val support =
        case #support opts of
          SOME l => l
        | NONE =>
            Abi.loadDir ("bin/rlisp.support.layer/" ^ tgt)
            handle Abi.SupportError msg => raise LowerError msg
      val optsWithSup : options = {
        support = SOME support,
        evalSupport = #evalSupport opts,
        optOptions = #optOptions opts,
        importedFuns = #importedFuns opts,
        entry = #entry opts,
        initRuntime = #initRuntime opts
      }
      val {unit, evalReachable, ...} = compileUnit ({identity = "cl_main", lower = optsWithSup}, prog)
      val evalUnits =
        if not evalReachable then []
        else
          case #evalSupport opts of
            SOME el => Abi.units el
          | NONE =>
              let val evalDir = "bin/rlisp.eval.layer/" ^ tgt in
                if OS.FileSys.access (evalDir ^ "/units", []) then
                  Abi.units (Abi.loadDir evalDir)
                else
                  raise LowerError ("program references eval/compile but eval support layer not found at " ^ evalDir)
              end
    in
      Abi.linkWithSupport {
        supportUnits = Abi.units support,
        evalUnits = evalUnits,
        stdlibUnits = [],
        lispUnits = [unit],
        target = tgt,
        out = outPath
      }
    end
end

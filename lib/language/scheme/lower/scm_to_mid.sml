(* Direct ScmCore to Rune Mid.program lowering (scm_to_mid_sig.sml).

   Implements: SCM_TO_MID *)
structure ScmToMid :> SCM_TO_MID =
struct
  structure C = ScmCore
  structure O = ScmOpt
  structure M = Mid
  structure MB = MidBuilder

  exception LowerError of string

  type scm_types = {
    realNumTy : Ty.ty,
    scmTy : Ty.ty,
    procTy : Ty.ty,
    winderTy : Ty.ty,
    contTy : Ty.ty,
    promiseTy : Ty.ty,
    opaqueTy : Ty.ty,
    kTy : Ty.ty
  }

  type imported_proc = {
    lib : C.lib_ref,
    slot : int,
    cpsKey : Link.key,
    directKey : Link.key option,
    arity : C.arity,
    contFree : bool,
    total : bool
  }

  type exported_proc = {
    lib : C.lib_ref,
    slot : int,
    cpsKey : Link.key,
    directKey : Link.key option,
    arity : C.arity,
    contFree : bool,
    total : bool
  }

  type imported_global = {
    lib : C.lib_ref,
    slot : int,
    key : Link.key
  }

  type exported_global = {
    lib : C.lib_ref,
    slot : int,
    key : Link.key
  }

  datatype entry_mode =
      EntryRun
    | EntryPrint
    | EntryLibrary

  type options = {
    support : ScmSupportAbi.layer option,
    evalSupport : ScmSupportAbi.layer option,
    optOptions : O.options,
    importedProcs : imported_proc list,
    importedGlobals : imported_global list,
    entry : entry_mode,
    initRuntime : bool
  }

  val defaultOptions : options = {
    support = NONE,
    evalSupport = NONE,
    optOptions = O.defaultOptions,
    importedProcs = [],
    importedGlobals = [],
    entry = EntryRun,
    initRuntime = true
  }

  val joinRecLoops : bool ref = ref true

  type lowered = {
    mid : Mid.program,
    imports : (int * Link.key * Mid.scheme * bool) list,
    exports : (int * string) list,
    procExports : {
      lib : C.lib_ref,
      slot : int,
      cpsName : string,
      directName : string option,
      arity : C.arity,
      contFree : bool,
      total : bool
    } list,
    globalExports : (C.lib_ref * int * int) list,
    evalReachable : bool,
    scmTypes : scm_types
  }

  type unit_options = {
    identity : string,
    lower : options
  }

  (* ---- Built-in Mid types & exact ScmVal alphabetical constructor tags ---- *)

  val realTy = MB.realTy
  val intinfTy = MB.intinfTy
  val bytesTy = MB.bytesTy
  val arrayTy = MB.arrayTy
  val vectorTy = MB.vectorTy

  val tagRealRBig = 0
  val tagRealRFix = 1
  val tagRealRFlo = 2
  val tagRealRRat = 3

  val tagBig = 0
  val tagBool = 1
  val tagBox = 2
  val tagBytevec = 3
  val tagChar = 4
  val tagComp = 5
  val tagCond = 6
  val tagCont = 7
  val tagEnumSet = 8
  val tagEnv = 9
  val tagEof = 10
  val tagFix = 11
  val tagFlo = 12
  val tagHashtab = 13
  val tagMultiVal = 14
  val tagNil = 15
  val tagPair = 16
  val tagParam = 17
  val tagPort = 18
  val tagProc = 19
  val tagPromise = 20
  val tagRat = 21
  val tagRecord = 22
  val tagStr = 23
  val tagSym = 24
  val tagSyntax = 25
  val tagUninit = 26
  val tagVec = 27
  val tagVoid = 28

  val tagCaseLam = 0
  val tagProc0 = 1
  val tagProc1 = 2
  val tagProc2 = 3
  val tagProc3 = 4
  val tagProc4 = 5
  val tagProcN = 6

  val fitsFixnum = MB.fitsFixnum

  fun registerScmTypes () : scm_types =
    let
      val rnTc = Types.freshTycon ("real_num", 0, false)
      val scmTc = Types.freshTycon ("scm_val", 0, false)
      val procTc = Types.freshTycon ("proc_val", 0, false)
      val winTc = Types.freshTycon ("winder", 0, false)
      val contTc = Types.freshTycon ("cont_val", 0, false)
      val promTc = Types.freshTycon ("promise_state", 0, false)
      val opaqueTc = Types.freshTycon ("scm_opaque", 0, false)

      val rnTy = Ty.con (#stamp rnTc, "real_num", [])
      val scmTy = Ty.con (#stamp scmTc, "scm_val", [])
      val procTy = Ty.con (#stamp procTc, "proc_val", [])
      val winTy = Ty.con (#stamp winTc, "winder", [])
      val contTy = Ty.con (#stamp contTc, "cont_val", [])
      val promTy = Ty.con (#stamp promTc, "promise_state", [])
      val opqTy = Ty.con (#stamp opaqueTc, "scm_opaque", [])
      val kTy = Ty.arrow (scmTy, Ty.unit)

      val () =
        Ty.bindDatatypeDirect (#stamp opaqueTc, {
          params = [],
          cons = [(0, "ScmOpaque", SOME Ty.int)]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp rnTc, {
          params = [],
          cons = [
            (tagRealRBig, "RBig", SOME intinfTy),
            (tagRealRFix, "RFix", SOME Ty.int),
            (tagRealRFlo, "RFlo", SOME realTy),
            (tagRealRRat, "RRat", SOME opqTy)
          ]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp procTc, {
          params = [],
          cons = [
            (tagCaseLam, "CaseLam", SOME (Ty.tuple [procTy, procTy, procTy, procTy, procTy, procTy])),
            (tagProc0, "Proc0", SOME (Ty.arrow (kTy, Ty.unit))),
            (tagProc1, "Proc1", SOME (Ty.arrow (Ty.tuple [kTy, scmTy], Ty.unit))),
            (tagProc2, "Proc2", SOME (Ty.arrow (Ty.tuple [kTy, scmTy, scmTy], Ty.unit))),
            (tagProc3, "Proc3", SOME (Ty.arrow (Ty.tuple [kTy, scmTy, scmTy, scmTy], Ty.unit))),
            (tagProc4, "Proc4", SOME (Ty.arrow (Ty.tuple [kTy, scmTy, scmTy, scmTy, scmTy], Ty.unit))),
            (tagProcN, "ProcN", SOME (Ty.arrow (Ty.tuple [kTy, vectorTy scmTy], Ty.unit)))
          ]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp winTc, {
          params = [],
          cons = [(0, "Winder", SOME (Ty.tuple [Ty.int, procTy, procTy]))]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp contTc, {
          params = [],
          cons = [(0, "ContVal", SOME (Ty.tuple [kTy, Ty.list winTy, Ty.list procTy,
                                                 Ty.list (Ty.tuple [Ty.int, Ty.refTy scmTy])]))]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp promTc, {
          params = [],
          cons = [
            (0, "PromiseDone", SOME scmTy),
            (1, "PromiseLazy", SOME procTy)
          ]
        })
      val () =
        Ty.bindDatatypeDirect (#stamp scmTc, {
          params = [],
          cons = [
            (tagBig, "Big", SOME intinfTy),
            (tagBool, "Bool", SOME Ty.bool),
            (tagBox, "Box", SOME (Ty.refTy scmTy)),
            (tagBytevec, "Bytevec", SOME (Ty.tuple [bytesTy, Ty.bool])),
            (tagChar, "Char", SOME Ty.int),
            (tagComp, "Comp", SOME (Ty.tuple [rnTy, rnTy])),
            (tagCond, "Cond", SOME (vectorTy scmTy)),
            (tagCont, "Cont", SOME contTy),
            (tagEnumSet, "EnumSet", SOME (Ty.tuple [opqTy, vectorTy Ty.bool])),
            (tagEnv, "Env", SOME Ty.exn),
            (tagEof, "Eof", NONE),
            (tagFix, "Fix", SOME Ty.int),
            (tagFlo, "Flo", SOME realTy),
            (tagHashtab, "Hashtab", SOME opqTy),
            (tagMultiVal, "MultiVal", SOME (vectorTy scmTy)),
            (tagNil, "Nil", NONE),
            (tagPair, "Pair", SOME (Ty.tuple [Ty.refTy scmTy, Ty.refTy scmTy, Ty.bool])),
            (tagParam, "Param", SOME (Ty.tuple [Ty.int, Ty.refTy scmTy, opqTy])),
            (tagPort, "Port", SOME opqTy),
            (tagProc, "Proc", SOME procTy),
            (tagPromise, "Promise", SOME (Ty.refTy promTy)),
            (tagRat, "Rat", SOME opqTy),
            (tagRecord, "Record", SOME (Ty.tuple [opqTy, arrayTy scmTy])),
            (tagStr, "Str", SOME (Ty.tuple [arrayTy Ty.int, Ty.bool])),
            (tagSym, "Sym", SOME (Ty.tuple [Ty.int, Ty.string])),
            (tagSyntax, "Syntax", SOME Ty.exn),
            (tagUninit, "Uninit", NONE),
            (tagVec, "Vec", SOME (Ty.tuple [arrayTy scmTy, Ty.bool])),
            (tagVoid, "Void", NONE)
          ]
        })
    in
      {
        realNumTy = rnTy,
        scmTy = scmTy,
        procTy = procTy,
        winderTy = winTy,
        contTy = contTy,
        promiseTy = promTy,
        opaqueTy = opqTy,
        kTy = kTy
      }
    end

  (* ---- Small Mid AST builder helpers ---- *)

  val exportNumber = MB.exportNumber
  val fresh = MB.fresh
  val aVar = MB.aVar
  val aGlob = MB.aGlob
  val cInt = MB.cInt
  val cIntInf = MB.cIntInf
  val cBool = MB.cBool
  val cStr = MB.cStr
  val let1 = MB.let1
  val withBool = MB.withBool
  val letU = MB.letU
  val prim1 = MB.prim1
  val prim2 = MB.prim2
  val prim3 = MB.prim3
  val prim5 = MB.prim5
  val mkConN = MB.mkConN
  val emitVector = MB.emitVector
  val emitIntInf = MB.emitIntInf
  val formatFiniteReal = MB.formatFiniteReal
  val emitReal = MB.emitReal

  (* ---- Context & support ABI import registry ---- *)

  fun globalKey (lib : C.lib_ref, slot : int) : string =
    C.libRefToString lib ^ "#" ^ Int.toString slot

  type clause_entry = {
    arity : C.arity,
    params : int list,
    dirStamp : int option,
    cpsStamp : int option
  }

  type lam_lowering = {
    info : O.lam_info,
    clauses : clause_entry list,
    procCell : int option,  (* ref scm_val cell if escaping inside sibling body *)
    isGlobal : bool,        (* true iff emitted in top-level Mid.Funs for EntryLibrary *)
    twin : int option       (* its direct twin that returns its `results` values as a tuple *)
  }

  type imported_proc_entry = {
    arity : C.arity,
    cpsStamp : int,
    directStamp : int option,
    contFree : bool,
    total : bool
  }

  datatype loop_kind = LKInt | LKReal | LKVal

  type active_loop = {
    lamId : int,
    selfGlob : (C.lib_ref * int) option,
    jLoop : int,
    params : loop_kind list,
    dSlow : M.atom option
  }

  type ctx = {
    st : scm_types,
    support : ScmSupportAbi.layer,
    importReg : MB.import_registry,
    valDefs : M.def list ref,
    symCache : int StringMap.map ref,
    strCache : int StringMap.map ref,
    globalTags : int IntMap.map ref,
    gNil : int,
    gVoid : int,
    gEof : int,
    gUninit : int,
    gTrue : int,
    gFalse : int,
    gEmptyVec : int,
    gEmptyMulti : int,
    schemeGlobals : (int * bool) StringMap.map, (* (midGlobalStamp, isImported) *)
    importedProcs : imported_proc_entry StringMap.map,
    optRes : O.opt_result,
    lamTable : lam_lowering IntMap.map,
    topFuns : M.fundef list ref,
    errRef : int option ref,     (* the global holding the support layer's `errFlag` cell *)
    mvCountRef : int option ref, (* the global holding the support layer's `mvCount` cell *)
    mvBufRef : int option ref,   (* the global holding the support layer's `mvBuf` array *)
    activeLoop : active_loop option,
    joinRecDepth : int,
    funEpochRef : int ref,
    bail : unit -> M.exp         (* what direct code does on an error: return a value of the function's type *)
  }

  (* `withBail (cx, b)` is `cx` for the body of a function that bails out by `b` *)
  fun withBail (cx : ctx, b : unit -> M.exp) : ctx =
    {st = #st cx, support = #support cx, importReg = #importReg cx,
     valDefs = #valDefs cx, symCache = #symCache cx,
     strCache = #strCache cx, globalTags = #globalTags cx,
     gNil = #gNil cx, gVoid = #gVoid cx, gEof = #gEof cx,
     gUninit = #gUninit cx, gTrue = #gTrue cx, gFalse = #gFalse cx, gEmptyVec = #gEmptyVec cx,
     gEmptyMulti = #gEmptyMulti cx, schemeGlobals = #schemeGlobals cx,
     importedProcs = #importedProcs cx, optRes = #optRes cx, lamTable = #lamTable cx,
     topFuns = #topFuns cx, errRef = #errRef cx, mvCountRef = #mvCountRef cx, mvBufRef = #mvBufRef cx,
     activeLoop = #activeLoop cx, joinRecDepth = #joinRecDepth cx,
     funEpochRef = #funEpochRef cx, bail = b}

  fun clearActiveLoop (cx : ctx) : ctx =
    {st = #st cx, support = #support cx, importReg = #importReg cx,
     valDefs = #valDefs cx, symCache = #symCache cx,
     strCache = #strCache cx, globalTags = #globalTags cx,
     gNil = #gNil cx, gVoid = #gVoid cx, gEof = #gEof cx,
     gUninit = #gUninit cx, gTrue = #gTrue cx, gFalse = #gFalse cx, gEmptyVec = #gEmptyVec cx,
     gEmptyMulti = #gEmptyMulti cx, schemeGlobals = #schemeGlobals cx,
     importedProcs = #importedProcs cx, optRes = #optRes cx, lamTable = #lamTable cx,
     topFuns = #topFuns cx, errRef = #errRef cx, mvCountRef = #mvCountRef cx, mvBufRef = #mvBufRef cx,
     activeLoop = NONE, joinRecDepth = #joinRecDepth cx,
     funEpochRef = #funEpochRef cx, bail = #bail cx}

  fun withActiveLoop (cx : ctx, lp : active_loop) : ctx =
    {st = #st cx, support = #support cx, importReg = #importReg cx,
     valDefs = #valDefs cx, symCache = #symCache cx,
     strCache = #strCache cx, globalTags = #globalTags cx,
     gNil = #gNil cx, gVoid = #gVoid cx, gEof = #gEof cx,
     gUninit = #gUninit cx, gTrue = #gTrue cx, gFalse = #gFalse cx, gEmptyVec = #gEmptyVec cx,
     gEmptyMulti = #gEmptyMulti cx, schemeGlobals = #schemeGlobals cx,
     importedProcs = #importedProcs cx, optRes = #optRes cx, lamTable = #lamTable cx,
     topFuns = #topFuns cx, errRef = #errRef cx, mvCountRef = #mvCountRef cx, mvBufRef = #mvBufRef cx,
     activeLoop = SOME lp, joinRecDepth = #joinRecDepth cx + 1,
     funEpochRef = #funEpochRef cx, bail = #bail cx}

  fun withNoJoinRec (cx : ctx) : ctx =
    {st = #st cx, support = #support cx, importReg = #importReg cx,
     valDefs = #valDefs cx, symCache = #symCache cx,
     strCache = #strCache cx, globalTags = #globalTags cx,
     gNil = #gNil cx, gVoid = #gVoid cx, gEof = #gEof cx,
     gUninit = #gUninit cx, gTrue = #gTrue cx, gFalse = #gFalse cx, gEmptyVec = #gEmptyVec cx,
     gEmptyMulti = #gEmptyMulti cx, schemeGlobals = #schemeGlobals cx,
     importedProcs = #importedProcs cx, optRes = #optRes cx, lamTable = #lamTable cx,
     topFuns = #topFuns cx, errRef = #errRef cx, mvCountRef = #mvCountRef cx, mvBufRef = #mvBufRef cx,
     activeLoop = NONE, joinRecDepth = 99,
     funEpochRef = #funEpochRef cx, bail = #bail cx}

  fun withNewFunEpoch (cx : ctx, f : unit -> 'a) : 'a =
    let
      val er = #funEpochRef cx
      val saved = !er
      val () = er := fresh ()
      val res = f ()
    in
      er := saved;
      res
    end

  (* The bail of a function that returns a Scheme value *)
  fun valueBail (cx : ctx) () : M.exp = M.Return (M.Atom (aGlob (#gVoid cx)))

  (* The tuple of `n` values a twin or a fused producer gives back *)
  fun resultsTy (cx : ctx, n : int) : Ty.ty = Ty.tuple (List.tabulate (n, fn _ => #scmTy (#st cx)))

  fun supportSym (cx : ctx, name : string, argTy : Ty.ty, resTy : Ty.ty) : int =
    MB.supportSym {
      reg = #importReg cx,
      layer = #support cx,
      name = name,
      argTy = argTy,
      resTy = resTy,
      isFun = true,
      onMissing = fn n => LowerError ("missing support symbol: " ^ n)
    }

  fun rtInit (cx : ctx) = supportSym (cx, "ScmSupport.rt_init", Ty.unit, Ty.unit)
  fun rtErrFlagRef (cx : ctx) = supportSym (cx, "ScmSupport.rt_err_flag_ref", Ty.unit, Ty.refTy Ty.bool)
  fun rtErrVal (cx : ctx) = supportSym (cx, "ScmSupport.rt_err_val", Ty.unit, #scmTy (#st cx))
  fun rtClearErr (cx : ctx) = supportSym (cx, "ScmSupport.rt_clear_err", Ty.unit, Ty.unit)
  fun rtRaiseErr (cx : ctx) = supportSym (cx, "ScmSupport.rt_raise_err", Ty.string, Ty.unit)
  fun rtMvCountRef (cx : ctx) = supportSym (cx, "ScmSupport.rt_mv_count_ref", Ty.unit, Ty.refTy Ty.int)
  fun rtMvBuf (cx : ctx) = supportSym (cx, "ScmSupport.rt_mv_buf", Ty.unit, arrayTy (#scmTy (#st cx)))
  fun rtValuesVec (cx : ctx) = supportSym (cx, "ScmSupport.rt_values_vec", vectorTy (#scmTy (#st cx)), #scmTy (#st cx))
  fun rtInternSym (cx : ctx) = supportSym (cx, "ScmSupport.rt_intern_sym", Ty.string, #scmTy (#st cx))
  fun rtMakeImmStr (cx : ctx) = supportSym (cx, "ScmSupport.rt_make_imm_str", Ty.string, #scmTy (#st cx))
  fun rtMakeRat (cx : ctx) = supportSym (cx, "ScmSupport.rt_make_rat", vectorTy (#scmTy (#st cx)), #scmTy (#st cx))
  fun rtMakeComp (cx : ctx) = supportSym (cx, "ScmSupport.rt_make_comp", vectorTy (#scmTy (#st cx)), #scmTy (#st cx))
  fun rtEqv (cx : ctx) = supportSym (cx, "ScmSupport.rt_eqv", vectorTy (#scmTy (#st cx)), Ty.bool)
  fun rtEqual (cx : ctx) = supportSym (cx, "ScmSupport.rt_equal", vectorTy (#scmTy (#st cx)), Ty.bool)
  fun rtNumAdd (cx : ctx) = supportSym (cx, "ScmSupport.rt_num_add", vectorTy (#scmTy (#st cx)), #scmTy (#st cx))
  fun rtNumSub (cx : ctx) = supportSym (cx, "ScmSupport.rt_num_sub", vectorTy (#scmTy (#st cx)), #scmTy (#st cx))
  fun rtNumMul (cx : ctx) = supportSym (cx, "ScmSupport.rt_num_mul", vectorTy (#scmTy (#st cx)), #scmTy (#st cx))
  fun rtNumDiv (cx : ctx) = supportSym (cx, "ScmSupport.rt_num_div", vectorTy (#scmTy (#st cx)), #scmTy (#st cx))
  fun rtNumEq (cx : ctx) = supportSym (cx, "ScmSupport.rt_num_eq", vectorTy (#scmTy (#st cx)), Ty.bool)
  fun rtNumLt (cx : ctx) = supportSym (cx, "ScmSupport.rt_num_lt", vectorTy (#scmTy (#st cx)), Ty.bool)
  fun rtNumGt (cx : ctx) = supportSym (cx, "ScmSupport.rt_num_gt", vectorTy (#scmTy (#st cx)), Ty.bool)
  fun rtNumLe (cx : ctx) = supportSym (cx, "ScmSupport.rt_num_le", vectorTy (#scmTy (#st cx)), Ty.bool)
  fun rtNumGe (cx : ctx) = supportSym (cx, "ScmSupport.rt_num_ge", vectorTy (#scmTy (#st cx)), Ty.bool)
  fun rtReifyCont (cx : ctx) = supportSym (cx, "ScmSupport.rt_reify_cont", #kTy (#st cx), #scmTy (#st cx))
  fun rtInvokeCont (cx : ctx) = supportSym (cx, "ScmSupport.rt_invoke_cont", vectorTy (#scmTy (#st cx)), Ty.unit)
  fun rtDynWind (cx : ctx) = supportSym (cx, "ScmSupport.rt_dynamic_wind", vectorTy (#scmTy (#st cx)), Ty.unit)
  fun rtWithExn (cx : ctx) = supportSym (cx, "ScmSupport.rt_with_exn_handler", vectorTy (#scmTy (#st cx)), Ty.unit)
  fun rtRaise (cx : ctx) = supportSym (cx, "ScmSupport.rt_raise", vectorTy (#scmTy (#st cx)), Ty.unit)
  fun rtRaiseCont (cx : ctx) = supportSym (cx, "ScmSupport.rt_raise_continuable", vectorTy (#scmTy (#st cx)), Ty.unit)
  fun rtApplyCps (cx : ctx) = supportSym (cx, "ScmSupport.rt_apply_cps", vectorTy (#scmTy (#st cx)), Ty.unit)
  fun rtPrimCall (cx : ctx) = supportSym (cx, "ScmSupport.rt_prim_call", vectorTy (#scmTy (#st cx)), #scmTy (#st cx))
  fun rtWriteVal (cx : ctx) = supportSym (cx, "ScmSupport.rt_write_val", #scmTy (#st cx), Ty.unit)
  fun rtFlushPorts (cx : ctx) = supportSym (cx, "ScmSupport.rt_flush_ports", Ty.unit, Ty.unit)

  fun addValDef (cx : ctx, ty : Ty.ty, exp : M.exp) : int =
    let val g = fresh () in
      #valDefs cx := M.Val (g, ([], ty), exp) :: !(#valDefs cx);
      g
    end

  (* `emitErrFlag (cx, k)` polls the direct-style error flag: a read of the
     support layer's cell, which a global of the unit takes once *)
  fun emitErrFlag (cx : ctx, k : M.atom -> M.exp) : M.exp =
    let
      val cellTy = Ty.refTy Ty.bool
      val g =
        case !(#errRef cx) of
          SOME g => g
        | NONE =>
            let val g = addValDef (cx, cellTy, M.Return (M.App (aGlob (rtErrFlagRef cx), [M.Unit]))) in
              #errRef cx := SOME g;
              g
            end
    in
      let1 (Ty.bool, prim1 ("ref_get", cellTy, Ty.bool, aGlob g), k)
    end

  fun getMvCountCell (cx : ctx) : int =
    case !(#mvCountRef cx) of
      SOME g => g
    | NONE =>
        let
          val cellTy = Ty.refTy Ty.int
          val g = addValDef (cx, cellTy, M.Return (M.App (aGlob (rtMvCountRef cx), [M.Unit])))
        in
          #mvCountRef cx := SOME g;
          g
        end

  (* The value of a Scheme global of this program at this place: it is
     uninitialized till its definition has run, so it is read where the
     program reads it, not named as the constant that it is not. One of a
     library before has its last value by now. *)
  fun readGlobal (cx : ctx, (g, imported) : int * bool, k : M.atom -> M.exp) : M.exp =
    let val scmTy = #scmTy (#st cx)
    in if imported then k (aGlob g) else let1 (scmTy, prim1 ("global_read", scmTy, scmTy, aGlob g), k) end

  fun getMvBufGlobal (cx : ctx) : int =
    case !(#mvBufRef cx) of
      SOME g => g
    | NONE =>
        let
          val arrTy = arrayTy (#scmTy (#st cx))
          val g = addValDef (cx, arrTy, M.Return (M.App (aGlob (rtMvBuf cx), [M.Unit])))
        in
          #mvBufRef cx := SOME g;
          g
        end

  fun emitMvCountGet (cx : ctx, k : M.atom -> M.exp) : M.exp =
    let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob (getMvCountCell cx)), k)

  fun emitMvCountSet (cx : ctx, nAtom : M.atom, body : M.exp) : M.exp =
    letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob (getMvCountCell cx), nAtom), body)

  fun emitMvBufSub (cx : ctx, idxAtom : M.atom, k : M.atom -> M.exp) : M.exp =
    let val scmTy = #scmTy (#st cx) in
      let1 (scmTy, prim2 ("array_sub", arrayTy scmTy, Ty.int, scmTy, aGlob (getMvBufGlobal cx), idxAtom), k)
    end

  fun emitMvBufUpdate (cx : ctx, idxAtom : M.atom, valAtom : M.atom, body : M.exp) : M.exp =
    let val scmTy = #scmTy (#st cx) in
      letU (prim3 ("array_update", arrayTy scmTy, Ty.int, scmTy, Ty.unit, aGlob (getMvBufGlobal cx), idxAtom, valAtom), body)
    end

  fun emitVectorFromMvBuf (cx : ctx, primary : M.atom, cntAtom : M.atom, k : M.atom -> M.exp) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      val arrScmTy = arrayTy scmTy
      val vecScmTy = vectorTy scmTy
      val mvArr = aGlob (getMvBufGlobal cx)
      val fillF = fresh ()
      val arrV = fresh ()
      val idxV = fresh ()
    in
      let1 (arrScmTy, prim2 ("array_new", Ty.int, scmTy, arrScmTy, cntAtom, primary), fn arr =>
        M.Fun ([{
          name = fillF,
          label = SOME "mv_fill", place = NONE,
          tyvars = [],
          params = [(arrV, arrScmTy), (idxV, Ty.int)],
          result = vecScmTy,
          body =
            let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, aVar idxV, cntAtom), fn contFill =>
              M.If (contFill,
                let1 (scmTy, prim2 ("array_sub", arrScmTy, Ty.int, scmTy, mvArr, aVar idxV), fn el =>
                  letU (prim3 ("array_update", arrScmTy, Ty.int, scmTy, Ty.unit, aVar arrV, aVar idxV, el),
                    let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, aVar idxV, cInt 1), fn idx1 =>
                      M.Return (M.App (aVar fillF, [aVar arrV, idx1]))))),
                let1 (vecScmTy, prim1 ("array_to_vector", arrScmTy, vecScmTy, aVar arrV), fn vec =>
                  M.Return (M.Atom vec))))
        }],
        let1 (vecScmTy, M.App (aVar fillF, [arr, cInt 1]), k)))
    end

  fun internSymAtom (cx : ctx, s : string) : M.atom =
    case StringMap.find (!(#symCache cx), s) of
      SOME g => aGlob g
    | NONE =>
        let
          val fnSym = rtInternSym cx
          val g = addValDef (cx, #scmTy (#st cx), M.Return (M.App (aGlob fnSym, [cStr s])))
        in
          #symCache cx := StringMap.insert (!(#symCache cx), s, g);
          #globalTags cx := IntMap.insert (!(#globalTags cx), g, tagSym);
          aGlob g
        end

  fun immStrAtom (cx : ctx, s : string) : M.atom =
    case StringMap.find (!(#strCache cx), s) of
      SOME g => aGlob g
    | NONE =>
        let
          val fnStr = rtMakeImmStr cx
          val g = addValDef (cx, #scmTy (#st cx), M.Return (M.App (aGlob fnStr, [cStr s])))
        in
          #strCache cx := StringMap.insert (!(#strCache cx), s, g);
          #globalTags cx := IntMap.insert (!(#globalTags cx), g, tagStr);
          aGlob g
        end

  (* Materialize a ScmCore.const_datum inside a top-level Mid.Val global
     (preserving eq? identity for quoted pairs/vectors/strings/symbols/graphs). *)
  fun buildConstExp (cx : ctx, d : C.const_datum) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      val refScmTy = Ty.refTy scmTy
      val arrScmTy = arrayTy scmTy
      val vecScmTy = vectorTy scmTy
    in
      case d of
        C.CNull => M.Return (M.Atom (aGlob (#gNil cx)))
      | C.CBool true => M.Return (M.Atom (aGlob (#gTrue cx)))
      | C.CBool false => M.Return (M.Atom (aGlob (#gFalse cx)))
      | C.CVoid => M.Return (M.Atom (aGlob (#gVoid cx)))
      | C.CEof => M.Return (M.Atom (aGlob (#gEof cx)))
      | C.CChar c => M.Return (M.Con (tagChar, scmTy, cInt c))
      | C.CSym s => M.Return (M.Atom (internSymAtom (cx, s)))
      | C.CStr s => M.Return (M.Atom (immStrAtom (cx, s)))
      | C.CBytes bv =>
          let
            val n = Word8Vector.length bv
            val raw = Byte.bytesToString bv
          in
            let1 (bytesTy, prim2 ("bytes_new", Ty.int, Ty.int, bytesTy, cInt n, cInt 0), fn arr =>
              let
                val finish =
                  withBool (false, fn bFalse =>
                    mkConN (tagBytevec, scmTy, [bytesTy, Ty.bool], [arr, bFalse], fn v =>
                      M.Return (M.Atom v)))
              in
                if n = 0 then finish
                else letU (prim5 ("bytes_blit_string", Ty.string, Ty.int, bytesTy, Ty.int, Ty.int, Ty.unit,
                                  cStr raw, cInt 0, arr, cInt 0, cInt n),
                           finish)
              end)
          end
      | C.CInt z =>
          if fitsFixnum z then
            M.Return (M.Con (tagFix, scmTy, cIntInf z))
          else
            emitIntInf (z, fn iv => M.Return (M.Con (tagBig, scmTy, iv)))
      | C.CRat (num, den) =>
          let
            val gNum = hoistConstAtom (cx, C.CInt num)
            val gDen = hoistConstAtom (cx, C.CInt den)
          in
            emitVector (scmTy, aGlob (#gVoid cx), [gNum, gDen], fn vec =>
              M.Return (M.App (aGlob (rtMakeRat cx), [vec])))
          end
      | C.CFlo r =>
          emitReal (r, fn ra => M.Return (M.Con (tagFlo, scmTy, ra)))
      | C.CComp (re, im) =>
          let
            val gRe = hoistConstAtom (cx, re)
            val gIm = hoistConstAtom (cx, im)
          in
            emitVector (scmTy, aGlob (#gVoid cx), [gRe, gIm], fn vec =>
              M.Return (M.App (aGlob (rtMakeComp cx), [vec])))
          end
      | C.CPair (a, b) =>
          let
            val ga = hoistConstAtom (cx, a)
            val gb = hoistConstAtom (cx, b)
          in
            let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, ga), fn ra =>
              let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, gb), fn rb =>
                withBool (false, fn bFalse =>
                  mkConN (tagPair, scmTy, [refScmTy, refScmTy, Ty.bool], [ra, rb, bFalse], fn v =>
                    M.Return (M.Atom v)))))
          end
      | C.CVec v =>
          let
            val n = Vector.length v
            val elemAtoms = List.tabulate (n, fn i => hoistConstAtom (cx, Vector.sub (v, i)))
          in
            let1 (arrScmTy, prim2 ("array_new", Ty.int, scmTy, arrScmTy, cInt n, aGlob (#gVoid cx)), fn arr =>
              let
                fun fill (_, []) =
                      withBool (false, fn bFalse =>
                        mkConN (tagVec, scmTy, [arrScmTy, Ty.bool], [arr, bFalse], fn vecV =>
                          M.Return (M.Atom vecV)))
                  | fill (i, a :: rest) =
                      letU (prim3 ("array_update", arrScmTy, Ty.int, scmTy, Ty.unit, arr, cInt i, a),
                            fill (i + 1, rest))
              in
                fill (0, elemAtoms)
              end)
          end
      | C.CGraph {root, nodes} =>
          let
            val n = Vector.length nodes
            val nodeList = List.tabulate (n, fn i => (i, Vector.sub (nodes, i)))
            (* Pre-hoist all GAtom constants before emitting the graph Val *)
            val preAtoms =
              Vector.tabulate (n, fn i =>
                case Vector.sub (nodes, i) of
                  C.GAtom a => SOME (hoistConstAtom (cx, a))
                | _ => NONE)
            fun allocNodes ([], envNodes, bodyK) = bodyK envNodes
              | allocNodes ((i, gn) :: rest, envNodes, bodyK) =
                  case gn of
                    C.GAtom _ =>
                      let val a = Option.valOf (Vector.sub (preAtoms, i)) in
                        allocNodes (rest, IntMap.insert (envNodes, i, (a, NONE)), bodyK)
                      end
                  | C.GPair _ =>
                      let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, aGlob (#gNil cx)), fn ra =>
                        let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, aGlob (#gNil cx)), fn rb =>
                          withBool (false, fn bFalse =>
                            mkConN (tagPair, scmTy, [refScmTy, refScmTy, Ty.bool], [ra, rb, bFalse], fn pv =>
                              allocNodes (rest, IntMap.insert (envNodes, i, (pv, SOME (ra, rb, NONE))), bodyK)))))
                  | C.GVec vec =>
                      let val len = Vector.length vec in
                        let1 (arrScmTy, prim2 ("array_new", Ty.int, scmTy, arrScmTy, cInt len, aGlob (#gNil cx)), fn arr =>
                          withBool (false, fn bFalse =>
                            mkConN (tagVec, scmTy, [arrScmTy, Ty.bool], [arr, bFalse], fn vv =>
                              allocNodes (rest, IntMap.insert (envNodes, i, (vv, SOME (arr, arr, SOME arr))), bodyK))))
                      end
            fun patchNodes ([], envNodes) =
                  M.Return (M.Atom (#1 (Option.valOf (IntMap.find (envNodes, root)))))
              | patchNodes ((i, gn) :: rest, envNodes) =
                  case gn of
                    C.GAtom _ => patchNodes (rest, envNodes)
                  | C.GPair (ia, ib) =>
                      let
                        val (_, infoOpt) = Option.valOf (IntMap.find (envNodes, i))
                        val (ra, rb, _) = Option.valOf infoOpt
                        val va = #1 (Option.valOf (IntMap.find (envNodes, ia)))
                        val vb = #1 (Option.valOf (IntMap.find (envNodes, ib)))
                      in
                        letU (prim2 ("ref_set", refScmTy, scmTy, Ty.unit, ra, va),
                          letU (prim2 ("ref_set", refScmTy, scmTy, Ty.unit, rb, vb),
                            patchNodes (rest, envNodes)))
                      end
                  | C.GVec vec =>
                      let
                        val (_, infoOpt) = Option.valOf (IntMap.find (envNodes, i))
                        val (_, _, arrOpt) = Option.valOf infoOpt
                        val arr = Option.valOf arrOpt
                        val len = Vector.length vec
                        fun fillK k =
                          if k >= len then patchNodes (rest, envNodes)
                          else
                            let val vk = #1 (Option.valOf (IntMap.find (envNodes, Vector.sub (vec, k)))) in
                              letU (prim3 ("array_update", arrScmTy, Ty.int, scmTy, Ty.unit, arr, cInt k, vk),
                                fillK (k + 1))
                            end
                      in
                        fillK 0
                      end
          in
            allocNodes (nodeList, IntMap.empty, fn envNodes => patchNodes (nodeList, envNodes))
          end
    end

  and hoistConstAtom (cx : ctx, d : C.const_datum) : M.atom =
    case d of
      C.CNull => aGlob (#gNil cx)
    | C.CBool true => aGlob (#gTrue cx)
    | C.CBool false => aGlob (#gFalse cx)
    | C.CVoid => aGlob (#gVoid cx)
    | C.CEof => aGlob (#gEof cx)
    | C.CSym s => internSymAtom (cx, s)
    | C.CStr s => immStrAtom (cx, s)
    | _ =>
        let
          val g = addValDef (cx, #scmTy (#st cx), buildConstExp (cx, d))
          val tagOpt =
            case d of
              C.CChar _ => SOME tagChar
            | C.CBytes _ => SOME tagBytevec
            | C.CInt z => SOME (if fitsFixnum z then tagFix else tagBig)
            | C.CFlo _ => SOME tagFlo
            | C.CPair _ => SOME tagPair
            | C.CVec _ => SOME tagVec
            | C.CGraph {root, nodes} =>
                (case Vector.sub (nodes, root) of
                   C.GPair _ => SOME tagPair
                 | C.GVec _ => SOME tagVec
                 | _ => NONE)
            | _ => NONE
        in
          Option.app (fn t => #globalTags cx := IntMap.insert (!(#globalTags cx), g, t)) tagOpt;
          aGlob g
        end

  datatype val_binding =
      VBAtom of M.atom
    | VBCell of M.atom       (* ref scm_val cell for self-escaping recursive Lam *)
    | VBLoopInt of M.atom    (* unboxed Ty.int JoinRec accumulator *)
    | VBLoopReal of M.atom   (* unboxed Ty.real JoinRec accumulator *)

  type lex_env = {
    vars : val_binding IntMap.map,
    knownTags : (int * int) IntMap.map
  }

  val emptyEnv : lex_env = {vars = IntMap.empty, knownTags = IntMap.empty}

  fun bindVar (e : lex_env, v : int, b : val_binding) : lex_env =
    {vars = IntMap.insert (#vars e, v, b), knownTags = #knownTags e}

  fun noteTag (cx : ctx, e : lex_env, a : M.atom, tag : int) : lex_env =
    case a of
      M.Var (v, _) =>
        {vars = #vars e, knownTags = IntMap.insert (#knownTags e, v, (tag, !(#funEpochRef cx)))}
    | _ => e

  fun knownTagOf (cx : ctx, e : lex_env, a : M.atom) : int option =
    case a of
      M.Var (v, _) =>
        (case IntMap.find (#knownTags e, v) of
           SOME (t, ep) => if ep = !(#funEpochRef cx) then SOME t else NONE
         | NONE => NONE)
    | _ => NONE

  fun knownPredTagOf (cx : ctx, e : lex_env, a : M.atom) : int option =
    case knownTagOf (cx, e, a) of
      SOME t => SOME t
    | NONE =>
        (case a of
           M.Global (g, _) => IntMap.find (!(#globalTags cx), g)
         | _ => NONE)

  fun emitCase (cx : ctx, env : lex_env, scrut : M.atom,
                arms : (int * M.exp) list, defOpt : M.exp option) : M.exp =
    case knownTagOf (cx, env, scrut) of
      SOME t =>
        (case List.find (fn (tag, _) => tag = t) arms of
           SOME (_, armExp) => armExp
         | NONE =>
             (case defOpt of
                SOME d => d
              | NONE => M.Case (scrut, arms, defOpt)))
    | NONE => M.Case (scrut, arms, defOpt)

  fun emitLitE (cx : ctx, env : lex_env, d : C.const_datum, cont : lex_env -> M.atom -> M.exp) : M.exp =
    let val scmTy = #scmTy (#st cx) in
      case d of
        C.CNull => cont env (aGlob (#gNil cx))
      | C.CBool true => cont env (aGlob (#gTrue cx))
      | C.CBool false => cont env (aGlob (#gFalse cx))
      | C.CVoid => cont env (aGlob (#gVoid cx))
      | C.CEof => cont env (aGlob (#gEof cx))
      | C.CChar c =>
          let1 (scmTy, M.Con (tagChar, scmTy, cInt c), fn a =>
            cont (noteTag (cx, env, a, tagChar)) a)
      | C.CInt z =>
          if fitsFixnum z then
            let1 (scmTy, M.Con (tagFix, scmTy, cIntInf z), fn a =>
              cont (noteTag (cx, env, a, tagFix)) a)
          else
            cont env (hoistConstAtom (cx, d))
      | _ => cont env (hoistConstAtom (cx, d))
    end

  fun emitLit (cx : ctx, d : C.const_datum, cont : M.atom -> M.exp) : M.exp =
    emitLitE (cx, emptyEnv, d, fn _ => cont)

  (* ---- Control & continuation helpers ---- *)

  fun mkKProc (cx : ctx, fBody : M.atom -> M.exp, cont : M.atom -> M.exp) : M.exp =
    let
      val st = #st cx
      val scmTy = #scmTy st
      val procTy = #procTy st
      val kTy = #kTy st
      val f = fresh ()
      val tup = fresh ()
      val tupTy = Ty.tuple [kTy, scmTy]
    in
      M.Fun ([{
        name = f,
        label = SOME "kproc", place = NONE,
        tyvars = [],
        params = [(tup, tupTy)],
        result = Ty.unit,
        body = let1 (scmTy, M.Select (1, aVar tup), fBody)
      }],
      let1 (procTy, M.Con (tagProc1, procTy, aVar f), fn pv =>
        let1 (scmTy, M.Con (tagProc, scmTy, pv), cont)))
    end

  fun isTruthyJoin (cx : ctx, env : lex_env, v : M.atom,
                    tBranch : lex_env -> M.exp, fBranch : lex_env -> M.exp) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
    in
      case knownTagOf (cx, env, v) of
        SOME t =>
          if t <> tagBool then tBranch env
          else
            let1 (Ty.bool, M.Decon (tagBool, scmTy, v), fn b =>
              M.If (b, tBranch env, fBranch env))
      | NONE =>
          (case knownPredTagOf (cx, env, v) of
             SOME t =>
               if t <> tagBool then tBranch env
               else
                 let val jTrue = fresh () in
                   M.Join (jTrue, [], tBranch env,
                     M.Case (v, [
                       (tagBool,
                        let1 (Ty.bool, M.Decon (tagBool, scmTy, v), fn b =>
                          M.If (b, M.Jump (jTrue, []), fBranch (noteTag (cx, env, v, tagBool)))))
                     ], SOME (M.Jump (jTrue, []))))
                 end
           | NONE =>
               let val jTrue = fresh () in
                 M.Join (jTrue, [], tBranch env,
                   M.Case (v, [
                     (tagBool,
                      let1 (Ty.bool, M.Decon (tagBool, scmTy, v), fn b =>
                        M.If (b, M.Jump (jTrue, []), fBranch (noteTag (cx, env, v, tagBool)))))
                   ], SOME (M.Jump (jTrue, []))))
               end)
    end

  fun emitCons (cx : ctx, a : M.atom, d : M.atom, cont : M.atom -> M.exp) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      val refScmTy = Ty.refTy scmTy
    in
      let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, a), fn ra =>
        let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, d), fn rd =>
          withBool (true, fn bTrue =>
            mkConN (tagPair, scmTy, [refScmTy, refScmTy, Ty.bool], [ra, rd, bTrue], cont))))
    end

  fun emitSmlList (cx : ctx, elems : M.atom list, cont : M.atom -> M.exp) : M.exp =
    let
      fun loop ([], acc) = cont acc
        | loop (x :: rest, acc) = emitCons (cx, x, acc, fn p => loop (rest, p))
    in
      loop (List.rev elems, aGlob (#gNil cx))
    end

  fun emitVecFromListRev (cx : ctx, vec : M.atom, startIdx : int, cont : M.atom -> M.exp) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      val vecScmTy = vectorTy scmTy
      val loopF = fresh ()
      val idxV = fresh ()
      val accV = fresh ()
    in
      M.Fun ([{
        name = loopF,
        label = SOME "rest_list", place = NONE,
        tyvars = [],
        params = [(idxV, Ty.int), (accV, scmTy)],
        result = scmTy,
        body =
          let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, aVar idxV, cInt startIdx), fn done =>
            M.If (done,
              M.Return (M.Atom (aVar accV)),
              let1 (scmTy, prim2 ("vector_sub", vecScmTy, Ty.int, scmTy, vec, aVar idxV), fn el =>
                emitCons (cx, el, aVar accV, fn p =>
                  let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, aVar idxV, cInt 1), fn idx1 =>
                    M.Return (M.App (aVar loopF, [idx1, p])))))))
      }],
      let1 (Ty.int, prim1 ("vector_length", vecScmTy, Ty.int, vec), fn len =>
        let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, len, cInt 1), fn lastIdx =>
          let1 (scmTy, M.App (aVar loopF, [lastIdx, aGlob (#gNil cx)]), cont))))
    end

  (* ---- Error-flag bailout & exception raising ---- *)

  fun emitCpsRaisePendingErr (cx : ctx, kAtom : M.atom) : M.exp =
    let val scmTy = #scmTy (#st cx) in
      let1 (scmTy, M.App (aGlob (rtErrVal cx), [M.Unit]), fn ev =>
        letU (M.App (aGlob (rtClearErr cx), [M.Unit]),
          mkKProc (cx, fn x => M.Return (M.App (kAtom, [x])), fn kProc =>
            emitVector (scmTy, aGlob (#gVoid cx), [kProc, ev], fn vec =>
              M.Return (M.App (aGlob (rtRaise cx), [vec]))))))
    end

  fun emitPrimSlowCall (cx : ctx, modeIsCps : M.atom option, primName : string,
                        args : M.atom list, cont : M.atom -> M.exp) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      val symAtom = internSymAtom (cx, primName)
      val isProvablyTotal =
        C.isTotalPrimOp primName andalso C.primOpAccepts (primName, List.length args)
      fun callViaSupport (fnG : int, vecElems : M.atom list, isBool : bool) =
        emitVector (scmTy, aGlob (#gVoid cx), vecElems, fn vec =>
          let
            fun handleRes resAtom =
              if isProvablyTotal then cont resAtom
              else
                emitErrFlag (cx, fn hasErr =>
                  M.If (hasErr,
                    (case modeIsCps of
                       SOME kAtom => emitCpsRaisePendingErr (cx, kAtom)
                     | NONE => #bail cx ()),
                    cont resAtom))
          in
            if isBool then
              let1 (Ty.bool, M.App (aGlob fnG, [vec]), fn b =>
                let1 (scmTy, M.Con (tagBool, scmTy, b), handleRes))
            else
              let1 (scmTy, M.App (aGlob fnG, [vec]), handleRes)
          end)
    in
      case primName of
        "+" => callViaSupport (rtNumAdd cx, args, false)
      | "-" => callViaSupport (rtNumSub cx, args, false)
      | "*" => callViaSupport (rtNumMul cx, args, false)
      | "/" => callViaSupport (rtNumDiv cx, args, false)
      | "=" => callViaSupport (rtNumEq cx, args, true)
      | "<" => callViaSupport (rtNumLt cx, args, true)
      | ">" => callViaSupport (rtNumGt cx, args, true)
      | "<=" => callViaSupport (rtNumLe cx, args, true)
      | ">=" => callViaSupport (rtNumGe cx, args, true)
      | "eqv?" => callViaSupport (rtEqv cx, args, true)
      | "equal?" =>
          emitVector (scmTy, aGlob (#gVoid cx), args, fn vec =>
            let1 (Ty.bool, M.App (aGlob (rtEqual cx), [vec]), fn b =>
              let1 (scmTy, M.Con (tagBool, scmTy, b), cont)))
      | _ => callViaSupport (rtPrimCall cx, symAtom :: args, false)
    end

  fun emitPrimSlowCallBool (cx : ctx, modeIsCps : M.atom option, primName : string,
                            args : M.atom list, cont : M.atom -> M.exp) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      val symAtom = internSymAtom (cx, primName)
      val isProvablyTotal =
        C.isTotalPrimOp primName andalso C.primOpAccepts (primName, List.length args)
      fun callBool (fnG : int, vecElems : M.atom list) =
        emitVector (scmTy, aGlob (#gVoid cx), vecElems, fn vec =>
          let1 (Ty.bool, M.App (aGlob fnG, [vec]), fn b =>
            if isProvablyTotal then cont b
            else
              emitErrFlag (cx, fn hasErr =>
                M.If (hasErr,
                  (case modeIsCps of
                     SOME kAtom => emitCpsRaisePendingErr (cx, kAtom)
                   | NONE => #bail cx ()),
                  cont b))))
    in
      case primName of
        "=" => callBool (rtNumEq cx, args)
      | "<" => callBool (rtNumLt cx, args)
      | ">" => callBool (rtNumGt cx, args)
      | "<=" => callBool (rtNumLe cx, args)
      | ">=" => callBool (rtNumGe cx, args)
      | "eqv?" => callBool (rtEqv cx, args)
      | _ =>
          emitVector (scmTy, aGlob (#gVoid cx), symAtom :: args, fn vec =>
            let1 (scmTy, M.App (aGlob (rtPrimCall cx), [vec]), fn resAtom =>
              let
                fun extractBool () =
                  M.Case (resAtom, [
                    (tagBool, let1 (Ty.bool, M.Decon (tagBool, scmTy, resAtom), cont))
                  ], SOME (cont (cBool true)))
              in
                if isProvablyTotal then extractBool ()
                else
                  emitErrFlag (cx, fn hasErr =>
                    M.If (hasErr,
                      (case modeIsCps of
                         SOME kAtom => emitCpsRaisePendingErr (cx, kAtom)
                       | NONE => #bail cx ()),
                      extractBool ()))
              end))
    end

  (* ---- Inline fast paths for core Scheme PrimOps ---- *)

  fun emitPrimOpE (cx : ctx, env : lex_env, modeIsCps : M.atom option, nm : string,
                   args : M.atom list, cont : lex_env -> M.atom -> M.exp) : M.exp =
    let
      val st = #st cx
      val scmTy = #scmTy st
      val refScmTy = Ty.refTy scmTy
      val arrScmTy = arrayTy scmTy
      val arrIntTy = arrayTy Ty.int

      fun withJoin (mkBody : (M.atom -> M.exp) -> M.exp) : M.exp =
        let
          val j = fresh ()
          val rv = fresh ()
        in
          M.Join (j, [(rv, scmTy)], cont env (aVar rv),
            mkBody (fn a => M.Jump (j, [a])))
        end

      fun withJoinTag (_ : int option, mkBody : (M.atom -> M.exp) -> M.exp) : M.exp =
        withJoin mkBody

      fun emitTagPred (tags : int list, a : M.atom) =
        case knownPredTagOf (cx, env, a) of
          SOME t =>
            let val res = if List.exists (fn x => x = t) tags then aGlob (#gTrue cx) else aGlob (#gFalse cx) in
              cont env res
            end
        | NONE =>
            withJoin (fn j =>
              M.Case (a, List.map (fn t => (t, j (aGlob (#gTrue cx)))) tags,
                      SOME (j (aGlob (#gFalse cx)))))

      (* The `Flo` fast path (mid-proposals M7): two flonums go to the real
         primitive of the fixnum one, inline; an `fx` operation takes fixnums
         only, and a mix of the two goes to the slow path *)
      val floFast = not (String.isPrefix "fx" nm)

      fun realOf (opName : string) : string =
        case opName of
          "int_add" => "real_add"
        | "int_sub" => "real_sub"
        | "int_mul" => "real_mul"
        | "int_lt" => "real_lt"
        | "int_gt" => "real_gt"
        | "int_le" => "real_le"
        | "int_ge" => "real_ge"
        | "imm_eq" => "real_eq"
        | _ => raise LowerError ("no real primitive of " ^ opName)

      (* `floArm (a, b, slow, k)`: the arm of `a`'s case for a `Flo`, which
         hands `k` the two reals when `b` is one too *)
      fun floArm (a : M.atom, b : M.atom, slow : unit -> M.exp, k : M.atom * M.atom -> M.exp) =
        if floFast then
          [(tagFlo,
            let1 (realTy, M.Decon (tagFlo, scmTy, a), fn ar =>
              emitCase (cx, env, b, [
                (tagFlo, let1 (realTy, M.Decon (tagFlo, scmTy, b), fn br => k (ar, br)))
              ], SOME (slow ()))))]
        else []

      fun emitFixArith2 (opName : string, a : M.atom, b : M.atom, lo : IntInf.int, hi : IntInf.int) =
        let
          val bothFlo =
            floFast andalso knownTagOf (cx, env, a) = SOME tagFlo
                    andalso knownTagOf (cx, env, b) = SOME tagFlo
          val resTagOpt = if bothFlo then SOME tagFlo else NONE
        in
          withJoinTag (resTagOpt, fn j =>
            let
              fun slow () = emitPrimSlowCall (cx, modeIsCps, nm, [a, b], j)
              fun inRange (x : M.atom, k : unit -> M.exp) =
                let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, x, cIntInf lo), fn ok1 =>
                  M.If (ok1,
                    let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, x, cIntInf hi), fn ok2 =>
                      M.If (ok2, k (), slow ())),
                    slow ()))
            in
              emitCase (cx, env, a,
                (tagFix,
                 let1 (Ty.int, M.Decon (tagFix, scmTy, a), fn ai =>
                   emitCase (cx, env, b, [
                     (tagFix,
                      let1 (Ty.int, M.Decon (tagFix, scmTy, b), fn bi =>
                        inRange (ai, fn () =>
                          inRange (bi, fn () =>
                            let1 (Ty.int, prim2 (opName, Ty.int, Ty.int, Ty.int, ai, bi), fn ri =>
                              let1 (scmTy, M.Con (tagFix, scmTy, ri), j))))))
                   ], SOME (slow ()))))
                :: floArm (a, b, slow, fn (ar, br) =>
                     let1 (realTy, prim2 (realOf opName, realTy, realTy, realTy, ar, br), fn rr =>
                       let1 (scmTy, M.Con (tagFlo, scmTy, rr), j))),
                SOME (slow ()))
            end)
        end

      fun emitFixCmp2 (cmpOp : string, a : M.atom, b : M.atom) =
        withJoinTag (SOME tagBool, fn j =>
          let fun slow () = emitPrimSlowCall (cx, modeIsCps, nm, [a, b], j) in
            emitCase (cx, env, a,
              (tagFix,
               let1 (Ty.int, M.Decon (tagFix, scmTy, a), fn ai =>
                 emitCase (cx, env, b, [
                   (tagFix,
                    let1 (Ty.int, M.Decon (tagFix, scmTy, b), fn bi =>
                      let1 (Ty.bool, prim2 (cmpOp, Ty.int, Ty.int, Ty.bool, ai, bi), fn res =>
                        M.If (res, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx))))))
                 ], SOME (slow ()))))
              :: floArm (a, b, slow, fn (ar, br) =>
                   let1 (Ty.bool, prim2 (realOf cmpOp, realTy, realTy, Ty.bool, ar, br), fn res =>
                     M.If (res, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx))))),
              SOME (slow ()))
          end)

      fun emitSignCmp (cmpInt : string, cmpReal : string, a : M.atom) =
        withJoinTag (SOME tagBool, fn j =>
          let fun slow () = emitPrimSlowCall (cx, modeIsCps, nm, [a], j) in
            emitCase (cx, env, a, [
              (tagFix,
               let1 (Ty.int, M.Decon (tagFix, scmTy, a), fn ai =>
                 let1 (Ty.bool, prim2 (cmpInt, Ty.int, Ty.int, Ty.bool, ai, cInt 0), fn res =>
                   M.If (res, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))),
              (tagFlo,
               let1 (realTy, M.Decon (tagFlo, scmTy, a), fn ar =>
                 emitReal (0.0, fn zReal =>
                   let1 (Ty.bool, prim2 (cmpReal, realTy, realTy, Ty.bool, ar, zReal), fn res =>
                     M.If (res, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))
            ], SOME (slow ()))
          end)
    in
      case (nm, args) of
        ("$uninit", []) => cont env (aGlob (#gUninit cx))
      | ("void", []) => cont env (aGlob (#gVoid cx))
      | ("eof-object", []) => cont env (aGlob (#gEof cx))
      | ("$box", [v]) =>
          let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, v), fn r =>
            let1 (scmTy, M.Con (tagBox, scmTy, r), fn b =>
              cont (noteTag (cx, env, b, tagBox)) b))
      | ("box", [v]) =>
          let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, v), fn r =>
            let1 (scmTy, M.Con (tagBox, scmTy, r), fn b =>
              cont (noteTag (cx, env, b, tagBox)) b))
      | ("$box-ref", [v]) =>
          withJoin (fn j =>
            emitCase (cx, env, v, [
              (tagBox,
               let1 (refScmTy, M.Decon (tagBox, scmTy, v), fn r =>
                 let1 (scmTy, prim1 ("ref_get", refScmTy, scmTy, r), j)))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, nm, [v], j))))
      | ("unbox", [v]) =>
          withJoin (fn j =>
            emitCase (cx, env, v, [
              (tagBox,
               let1 (refScmTy, M.Decon (tagBox, scmTy, v), fn r =>
                 let1 (scmTy, prim1 ("ref_get", refScmTy, scmTy, r), j)))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, nm, [v], j))))
      | ("$box-set!", [b, v]) =>
          withJoinTag (SOME tagVoid, fn j =>
            emitCase (cx, env, b, [
              (tagBox,
               let1 (refScmTy, M.Decon (tagBox, scmTy, b), fn r =>
                 letU (prim2 ("ref_set", refScmTy, scmTy, Ty.unit, r, v),
                   j (aGlob (#gVoid cx)))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, nm, [b, v], j))))
      | ("set-box!", [b, v]) =>
          withJoinTag (SOME tagVoid, fn j =>
            emitCase (cx, env, b, [
              (tagBox,
               let1 (refScmTy, M.Decon (tagBox, scmTy, b), fn r =>
                 letU (prim2 ("ref_set", refScmTy, scmTy, Ty.unit, r, v),
                   j (aGlob (#gVoid cx)))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, nm, [b, v], j))))
      | ("$check-init", [v, sym]) =>
          withJoin (fn j =>
            emitCase (cx, env, v, [
              (tagUninit, emitPrimSlowCall (cx, modeIsCps, "$check-init", [v, sym], j))
            ], SOME (j v)))
      | ("null?", [v]) => emitTagPred ([tagNil], v)
      | ("pair?", [v]) => emitTagPred ([tagPair], v)
      | ("boolean?", [v]) => emitTagPred ([tagBool], v)
      | ("char?", [v]) => emitTagPred ([tagChar], v)
      | ("symbol?", [v]) => emitTagPred ([tagSym], v)
      | ("string?", [v]) => emitTagPred ([tagStr], v)
      | ("vector?", [v]) => emitTagPred ([tagVec], v)
      | ("bytevector?", [v]) => emitTagPred ([tagBytevec], v)
      | ("procedure?", [v]) => emitTagPred ([tagProc, tagCont], v)
      | ("fixnum?", [v]) => emitTagPred ([tagFix], v)
      | ("eof-object?", [v]) => emitTagPred ([tagEof], v)
      | ("void?", [v]) => emitTagPred ([tagVoid], v)
      | ("number?", [v]) => emitTagPred ([tagFix, tagBig, tagRat, tagFlo, tagComp], v)
      | ("complex?", [v]) => emitTagPred ([tagFix, tagBig, tagRat, tagFlo, tagComp], v)
      | ("not", [v]) =>
          withJoinTag (SOME tagBool, fn j =>
            emitCase (cx, env, v, [
              (tagBool,
               let1 (Ty.bool, M.Decon (tagBool, scmTy, v), fn b =>
                 M.If (b, j (aGlob (#gFalse cx)), j (aGlob (#gTrue cx)))))
            ], SOME (j (aGlob (#gFalse cx)))))
      | ("cons", [a, b]) => emitCons (cx, a, b, fn p => cont (noteTag (cx, env, p, tagPair)) p)
      | ("car", [p]) =>
          withJoin (fn j =>
            emitCase (cx, env, p, [
              (tagPair,
               let1 (Ty.tuple [refScmTy, refScmTy, Ty.bool], M.Decon (tagPair, scmTy, p), fn tup =>
                 let1 (refScmTy, M.Select (0, tup), fn ra =>
                   let1 (scmTy, prim1 ("ref_get", refScmTy, scmTy, ra), j))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "car", [p], j))))
      | ("cdr", [p]) =>
          withJoin (fn j =>
            emitCase (cx, env, p, [
              (tagPair,
               let1 (Ty.tuple [refScmTy, refScmTy, Ty.bool], M.Decon (tagPair, scmTy, p), fn tup =>
                 let1 (refScmTy, M.Select (1, tup), fn rd =>
                   let1 (scmTy, prim1 ("ref_get", refScmTy, scmTy, rd), j))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "cdr", [p], j))))
      | ("set-car!", [p, v]) =>
          withJoinTag (SOME tagVoid, fn j =>
            let fun slow () = emitPrimSlowCall (cx, modeIsCps, "set-car!", [p, v], j) in
              emitCase (cx, env, p, [
                (tagPair,
                 let1 (Ty.tuple [refScmTy, refScmTy, Ty.bool], M.Decon (tagPair, scmTy, p), fn tup =>
                   let1 (Ty.bool, M.Select (2, tup), fn isMut =>
                     M.If (isMut,
                       let1 (refScmTy, M.Select (0, tup), fn ra =>
                         letU (prim2 ("ref_set", refScmTy, scmTy, Ty.unit, ra, v),
                           j (aGlob (#gVoid cx)))),
                       slow ()))))
              ], SOME (slow ()))
            end)
      | ("set-cdr!", [p, v]) =>
          withJoinTag (SOME tagVoid, fn j =>
            let fun slow () = emitPrimSlowCall (cx, modeIsCps, "set-cdr!", [p, v], j) in
              emitCase (cx, env, p, [
                (tagPair,
                 let1 (Ty.tuple [refScmTy, refScmTy, Ty.bool], M.Decon (tagPair, scmTy, p), fn tup =>
                   let1 (Ty.bool, M.Select (2, tup), fn isMut =>
                     M.If (isMut,
                       let1 (refScmTy, M.Select (1, tup), fn rd =>
                         letU (prim2 ("ref_set", refScmTy, scmTy, Ty.unit, rd, v),
                           j (aGlob (#gVoid cx)))),
                       slow ()))))
              ], SOME (slow ()))
            end)
      | ("list", xs) =>
          emitSmlList (cx, xs, fn lst =>
            cont (if null xs then env else noteTag (cx, env, lst, tagPair)) lst)
      | ("vector", xs) =>
          let val n = List.length xs in
            let1 (arrScmTy, prim2 ("array_new", Ty.int, scmTy, arrScmTy, cInt n, aGlob (#gVoid cx)), fn arr =>
              let
                fun fill (_, []) =
                      withBool (true, fn bTrue =>
                        mkConN (tagVec, scmTy, [arrScmTy, Ty.bool], [arr, bTrue], fn vec =>
                          cont (noteTag (cx, env, vec, tagVec)) vec))
                  | fill (i, a :: rest) =
                      letU (prim3 ("array_update", arrScmTy, Ty.int, scmTy, Ty.unit, arr, cInt i, a),
                            fill (i + 1, rest))
              in
                fill (0, xs)
              end)
          end
      | ("vector-length", [v]) =>
          withJoinTag (SOME tagFix, fn j =>
            emitCase (cx, env, v, [
              (tagVec,
               let1 (Ty.tuple [arrScmTy, Ty.bool], M.Decon (tagVec, scmTy, v), fn tup =>
                 let1 (arrScmTy, M.Select (0, tup), fn arr =>
                   let1 (Ty.int, prim1 ("array_length", arrScmTy, Ty.int, arr), fn len =>
                     let1 (scmTy, M.Con (tagFix, scmTy, len), j)))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "vector-length", [v], j))))
      | ("vector-ref", [v, idx]) =>
          withJoin (fn j =>
            let fun slow () = emitPrimSlowCall (cx, modeIsCps, "vector-ref", [v, idx], j) in
              emitCase (cx, env, v, [
                (tagVec,
                 let1 (Ty.tuple [arrScmTy, Ty.bool], M.Decon (tagVec, scmTy, v), fn tup =>
                   let1 (arrScmTy, M.Select (0, tup), fn arr =>
                     emitCase (cx, env, idx, [
                       (tagFix,
                        let1 (Ty.int, M.Decon (tagFix, scmTy, idx), fn i =>
                          let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, i, cInt 0), fn ge0 =>
                            M.If (ge0,
                              let1 (Ty.int, prim1 ("array_length", arrScmTy, Ty.int, arr), fn len =>
                                let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, i, len), fn ltLen =>
                                  M.If (ltLen,
                                    let1 (scmTy, prim2 ("array_sub", arrScmTy, Ty.int, scmTy, arr, i), j),
                                    slow ()))),
                              slow ()))))
                     ], SOME (slow ())))))
              ], SOME (slow ()))
            end)
      | ("bytevector-length", [bv]) =>
          withJoinTag (SOME tagFix, fn j =>
            emitCase (cx, env, bv, [
              (tagBytevec,
               let1 (Ty.tuple [bytesTy, Ty.bool], M.Decon (tagBytevec, scmTy, bv), fn tup =>
                 let1 (bytesTy, M.Select (0, tup), fn arr =>
                   let1 (Ty.int, prim1 ("bytes_length", bytesTy, Ty.int, arr), fn len =>
                     let1 (scmTy, M.Con (tagFix, scmTy, len), j)))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "bytevector-length", [bv], j))))
      | ("bytevector-u8-ref", [bv, idx]) =>
          withJoinTag (SOME tagFix, fn j =>
            let fun slow () = emitPrimSlowCall (cx, modeIsCps, "bytevector-u8-ref", [bv, idx], j) in
              emitCase (cx, env, bv, [
                (tagBytevec,
                 let1 (Ty.tuple [bytesTy, Ty.bool], M.Decon (tagBytevec, scmTy, bv), fn tup =>
                   let1 (bytesTy, M.Select (0, tup), fn arr =>
                     emitCase (cx, env, idx, [
                       (tagFix,
                        let1 (Ty.int, M.Decon (tagFix, scmTy, idx), fn i =>
                          let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, i, cInt 0), fn ge0 =>
                            M.If (ge0,
                              let1 (Ty.int, prim1 ("bytes_length", bytesTy, Ty.int, arr), fn len =>
                                let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, i, len), fn ltLen =>
                                  M.If (ltLen,
                                    let1 (Ty.con (#stamp Types.charTycon, "char", []),
                                          prim2 ("bytes_sub", bytesTy, Ty.int,
                                                 Ty.con (#stamp Types.charTycon, "char", []), arr, i),
                                          fn ch =>
                                            let1 (Ty.int, prim1 ("char_ord", Ty.con (#stamp Types.charTycon, "char", []), Ty.int, ch), fn bi =>
                                              let1 (scmTy, M.Con (tagFix, scmTy, bi), j))),
                                    slow ()))),
                              slow ()))))
                     ], SOME (slow ())))))
              ], SOME (slow ()))
            end)
      | ("string-length", [s]) =>
          withJoinTag (SOME tagFix, fn j =>
            emitCase (cx, env, s, [
              (tagStr,
               let1 (Ty.tuple [arrIntTy, Ty.bool], M.Decon (tagStr, scmTy, s), fn tup =>
                 let1 (arrIntTy, M.Select (0, tup), fn arr =>
                   let1 (Ty.int, prim1 ("array_length", arrIntTy, Ty.int, arr), fn len =>
                     let1 (scmTy, M.Con (tagFix, scmTy, len), j)))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "string-length", [s], j))))
      | ("char->integer", [c]) =>
          withJoinTag (SOME tagFix, fn j =>
            emitCase (cx, env, c, [
              (tagChar,
               let1 (Ty.int, M.Decon (tagChar, scmTy, c), fn ci =>
                 let1 (scmTy, M.Con (tagFix, scmTy, ci), j)))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "char->integer", [c], j))))
      | ("eq?", [a, b]) =>
          withJoinTag (SOME tagBool, fn j =>
            let1 (Ty.bool, prim2 ("ptr_eq", scmTy, scmTy, Ty.bool, a, b), fn same =>
              M.If (same, j (aGlob (#gTrue cx)),
                emitCase (cx, env, a, [
                  (tagFix,
                   emitCase (cx, env, b, [
                     (tagFix,
                      let1 (Ty.int, M.Decon (tagFix, scmTy, a), fn ai =>
                        let1 (Ty.int, M.Decon (tagFix, scmTy, b), fn bi =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ai, bi), fn eq =>
                            M.If (eq, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))
                   ], SOME (j (aGlob (#gFalse cx))))),
                  (tagBool,
                   emitCase (cx, env, b, [
                     (tagBool,
                      let1 (Ty.bool, M.Decon (tagBool, scmTy, a), fn ab =>
                        let1 (Ty.bool, M.Decon (tagBool, scmTy, b), fn bb =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.bool, Ty.bool, Ty.bool, ab, bb), fn eq =>
                            M.If (eq, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))
                   ], SOME (j (aGlob (#gFalse cx))))),
                  (tagChar,
                   emitCase (cx, env, b, [
                     (tagChar,
                      let1 (Ty.int, M.Decon (tagChar, scmTy, a), fn ac =>
                        let1 (Ty.int, M.Decon (tagChar, scmTy, b), fn bc =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ac, bc), fn eq =>
                            M.If (eq, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))
                   ], SOME (j (aGlob (#gFalse cx))))),
                  (tagSym,
                   emitCase (cx, env, b, [
                     (tagSym,
                      let1 (Ty.tuple [Ty.int, Ty.string], M.Decon (tagSym, scmTy, a), fn ta =>
                        let1 (Ty.tuple [Ty.int, Ty.string], M.Decon (tagSym, scmTy, b), fn tb =>
                          let1 (Ty.int, M.Select (0, ta), fn ia =>
                            let1 (Ty.int, M.Select (0, tb), fn ib =>
                              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ia, ib), fn eq =>
                                M.If (eq, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))))
                   ], SOME (j (aGlob (#gFalse cx))))),
                  (tagBig, emitPrimSlowCall (cx, modeIsCps, "eq?", [a, b], j)),
                  (tagPort, emitPrimSlowCall (cx, modeIsCps, "eq?", [a, b], j)),
                  (tagHashtab, emitPrimSlowCall (cx, modeIsCps, "eq?", [a, b], j)),
                  (tagParam, emitPrimSlowCall (cx, modeIsCps, "eq?", [a, b], j))
                ], SOME (j (aGlob (#gFalse cx)))))))
      | ("eqv?", [a, b]) =>
          withJoinTag (SOME tagBool, fn j =>
            let1 (Ty.bool, prim2 ("ptr_eq", scmTy, scmTy, Ty.bool, a, b), fn same =>
              M.If (same, j (aGlob (#gTrue cx)),
                emitCase (cx, env, a, [
                  (tagFix,
                   emitCase (cx, env, b, [
                     (tagFix,
                      let1 (Ty.int, M.Decon (tagFix, scmTy, a), fn ai =>
                        let1 (Ty.int, M.Decon (tagFix, scmTy, b), fn bi =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ai, bi), fn eq =>
                            M.If (eq, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))
                   ], SOME (j (aGlob (#gFalse cx))))),
                  (tagBool,
                   emitCase (cx, env, b, [
                     (tagBool,
                      let1 (Ty.bool, M.Decon (tagBool, scmTy, a), fn ab =>
                        let1 (Ty.bool, M.Decon (tagBool, scmTy, b), fn bb =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.bool, Ty.bool, Ty.bool, ab, bb), fn eq =>
                            M.If (eq, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))
                   ], SOME (j (aGlob (#gFalse cx))))),
                  (tagChar,
                   emitCase (cx, env, b, [
                     (tagChar,
                      let1 (Ty.int, M.Decon (tagChar, scmTy, a), fn ac =>
                        let1 (Ty.int, M.Decon (tagChar, scmTy, b), fn bc =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ac, bc), fn eq =>
                            M.If (eq, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))
                   ], SOME (j (aGlob (#gFalse cx))))),
                  (tagSym,
                   emitCase (cx, env, b, [
                     (tagSym,
                      let1 (Ty.tuple [Ty.int, Ty.string], M.Decon (tagSym, scmTy, a), fn ta =>
                        let1 (Ty.tuple [Ty.int, Ty.string], M.Decon (tagSym, scmTy, b), fn tb =>
                          let1 (Ty.int, M.Select (0, ta), fn ia =>
                            let1 (Ty.int, M.Select (0, tb), fn ib =>
                              let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ia, ib), fn eq =>
                                M.If (eq, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))))
                   ], SOME (j (aGlob (#gFalse cx))))),
                  (tagFlo, emitPrimSlowCall (cx, modeIsCps, "eqv?", [a, b], j)),
                  (tagBig, emitPrimSlowCall (cx, modeIsCps, "eqv?", [a, b], j)),
                  (tagRat, emitPrimSlowCall (cx, modeIsCps, "eqv?", [a, b], j)),
                  (tagComp, emitPrimSlowCall (cx, modeIsCps, "eqv?", [a, b], j)),
                  (tagPort, emitPrimSlowCall (cx, modeIsCps, "eqv?", [a, b], j)),
                  (tagHashtab, emitPrimSlowCall (cx, modeIsCps, "eqv?", [a, b], j)),
                  (tagParam, emitPrimSlowCall (cx, modeIsCps, "eqv?", [a, b], j))
                ], SOME (j (aGlob (#gFalse cx)))))))
      | ("zero?", [a]) => emitSignCmp ("imm_eq", "real_eq", a)
      | ("positive?", [a]) => emitSignCmp ("int_gt", "real_gt", a)
      | ("negative?", [a]) => emitSignCmp ("int_lt", "real_lt", a)
      | ("+", [a, b]) => emitFixArith2 ("int_add", a, b, MB.addSafeMin (), MB.addSafeMax ())
      | ("-", [a, b]) => emitFixArith2 ("int_sub", a, b, MB.addSafeMin (), MB.addSafeMax ())
      | ("*", [a, b]) => emitFixArith2 ("int_mul", a, b, MB.mulSafeMin (), MB.mulSafeMax ())
      | ("fx+", [a, b]) => emitFixArith2 ("int_add", a, b, MB.addSafeMin (), MB.addSafeMax ())
      | ("fx-", [a, b]) => emitFixArith2 ("int_sub", a, b, MB.addSafeMin (), MB.addSafeMax ())
      | ("fx*", [a, b]) => emitFixArith2 ("int_mul", a, b, MB.mulSafeMin (), MB.mulSafeMax ())
      | ("<", [a, b]) => emitFixCmp2 ("int_lt", a, b)
      | (">", [a, b]) => emitFixCmp2 ("int_gt", a, b)
      | ("<=", [a, b]) => emitFixCmp2 ("int_le", a, b)
      | (">=", [a, b]) => emitFixCmp2 ("int_ge", a, b)
      | ("=", [a, b]) => emitFixCmp2 ("imm_eq", a, b)
      | ("fx<?", [a, b]) => emitFixCmp2 ("int_lt", a, b)
      | ("fx>?", [a, b]) => emitFixCmp2 ("int_gt", a, b)
      | ("fx<=?", [a, b]) => emitFixCmp2 ("int_le", a, b)
      | ("fx>=?", [a, b]) => emitFixCmp2 ("int_ge", a, b)
      | ("fx=?", [a, b]) => emitFixCmp2 ("imm_eq", a, b)
      | _ =>
          emitPrimSlowCall (cx, modeIsCps, nm, args, fn r => cont env r)
    end

  and emitPrimOp (cx : ctx, modeIsCps : M.atom option, nm : string,
                  args : M.atom list, cont : M.atom -> M.exp) : M.exp =
    emitPrimOpE (cx, emptyEnv, modeIsCps, nm, args, fn _ => cont)

  (* ---- Dynamic CPS call dispatch (D22: Proc0..4 + ProcN + CaseLam + Cont) ---- *)

  fun emitDynamicCall (cx : ctx, fVal : M.atom, args : M.atom list, kAtom : M.atom) : M.exp =
    let
      val st = #st cx
      val scmTy = #scmTy st
      val procTy = #procTy st
      val kTy = #kTy st
      val argc = List.length args

      fun slowFallback () =
        mkKProc (cx, fn x => M.Return (M.App (kAtom, [x])), fn kProc =>
          emitSmlList (cx, args, fn argList =>
            emitVector (scmTy, aGlob (#gVoid cx), [kProc, fVal, argList], fn vec =>
              M.Return (M.App (aGlob (rtApplyCps cx), [vec])))))

      fun callCont () =
        if argc = 0 then
          emitMvCountSet (cx, cInt 0,
            emitVector (scmTy, aGlob (#gVoid cx), [fVal, aGlob (#gVoid cx)], fn vec =>
              M.Return (M.App (aGlob (rtInvokeCont cx), [vec]))))
        else if argc = 1 then
          emitMvCountSet (cx, cInt 1,
            emitVector (scmTy, aGlob (#gVoid cx), [fVal, List.hd args], fn vec =>
              M.Return (M.App (aGlob (rtInvokeCont cx), [vec]))))
        else
          let
            val v0 = List.hd args
            val rest = List.tl args
            fun storeRest (_, [], k) = emitMvCountSet (cx, cInt argc, k)
              | storeRest (i, x :: xs, k) =
                  emitMvBufUpdate (cx, cInt i, x, storeRest (i + 1, xs, k))
          in
            if argc <= 256 then
              storeRest (1, rest,
                emitVector (scmTy, aGlob (#gVoid cx), [fVal, v0], fn vec =>
                  M.Return (M.App (aGlob (rtInvokeCont cx), [vec]))))
            else
              emitVector (scmTy, aGlob (#gVoid cx), args, fn mvVec =>
                let1 (scmTy, M.Con (tagMultiVal, scmTy, mvVec), fn mv =>
                  emitVector (scmTy, aGlob (#gVoid cx), [fVal, mv], fn vec =>
                    M.Return (M.App (aGlob (rtInvokeCont cx), [vec])))))
          end

      fun dispatchProc (pAtom : M.atom, allowCase : bool) : M.exp =
        let
          fun caseArm0 () =
            (tagProc0,
             let1 (Ty.arrow (kTy, Ty.unit), M.Decon (tagProc0, procTy, pAtom), fn fn0 =>
               M.Return (M.App (fn0, [kAtom]))))
          fun caseArm1 [a0] =
            (tagProc1,
             let1 (Ty.arrow (Ty.tuple [kTy, scmTy], Ty.unit), M.Decon (tagProc1, procTy, pAtom), fn fn1 =>
               let1 (Ty.tuple [kTy, scmTy], M.Tuple [kAtom, a0], fn tup =>
                 M.Return (M.App (fn1, [tup])))))
            | caseArm1 _ = raise LowerError "caseArm1"
          fun caseArm2 [a0, a1] =
            (tagProc2,
             let1 (Ty.arrow (Ty.tuple [kTy, scmTy, scmTy], Ty.unit), M.Decon (tagProc2, procTy, pAtom), fn fn2 =>
               let1 (Ty.tuple [kTy, scmTy, scmTy], M.Tuple [kAtom, a0, a1], fn tup =>
                 M.Return (M.App (fn2, [tup])))))
            | caseArm2 _ = raise LowerError "caseArm2"
          fun caseArm3 [a0, a1, a2] =
            (tagProc3,
             let1 (Ty.arrow (Ty.tuple [kTy, scmTy, scmTy, scmTy], Ty.unit), M.Decon (tagProc3, procTy, pAtom), fn fn3 =>
               let1 (Ty.tuple [kTy, scmTy, scmTy, scmTy], M.Tuple [kAtom, a0, a1, a2], fn tup =>
                 M.Return (M.App (fn3, [tup])))))
            | caseArm3 _ = raise LowerError "caseArm3"
          fun caseArm4 [a0, a1, a2, a3] =
            (tagProc4,
             let1 (Ty.arrow (Ty.tuple [kTy, scmTy, scmTy, scmTy, scmTy], Ty.unit), M.Decon (tagProc4, procTy, pAtom), fn fn4 =>
               let1 (Ty.tuple [kTy, scmTy, scmTy, scmTy, scmTy], M.Tuple [kAtom, a0, a1, a2, a3], fn tup =>
                 M.Return (M.App (fn4, [tup])))))
            | caseArm4 _ = raise LowerError "caseArm4"
          val armN =
            (tagProcN,
             let1 (Ty.arrow (Ty.tuple [kTy, vectorTy scmTy], Ty.unit), M.Decon (tagProcN, procTy, pAtom), fn fnN =>
               emitVector (scmTy, aGlob (#gVoid cx), args, fn vec =>
                 let1 (Ty.tuple [kTy, vectorTy scmTy], M.Tuple [kAtom, vec], fn tup =>
                   M.Return (M.App (fnN, [tup]))))))
          val fixedArms =
            case argc of
              0 => [caseArm0 (), armN]
            | 1 => [caseArm1 args, armN]
            | 2 => [caseArm2 args, armN]
            | 3 => [caseArm3 args, armN]
            | 4 => [caseArm4 args, armN]
            | _ => [armN]
          val allArms =
            if allowCase then
              let
                val slotIdx = Int.min (argc, 5)
                val clArm =
                  (tagCaseLam,
                   let1 (Ty.tuple [procTy, procTy, procTy, procTy, procTy, procTy],
                         M.Decon (tagCaseLam, procTy, pAtom), fn ctup =>
                     let1 (procTy, M.Select (slotIdx, ctup), fn pSlot =>
                       dispatchProc (pSlot, false))))
              in
                clArm :: fixedArms
              end
            else fixedArms
        in
          M.Case (pAtom, allArms, SOME (slowFallback ()))
        end
    in
      M.Case (fVal, [
        (tagProc,
         let1 (procTy, M.Decon (tagProc, scmTy, fVal), fn p =>
           dispatchProc (p, true))),
        (tagCont, callCont ())
      ], SOME (slowFallback ()))
    end

  fun emitDynamicCallVec (cx : ctx, fVal : M.atom, vec : M.atom, kAtom : M.atom) : M.exp =
    let
      val st = #st cx
      val scmTy = #scmTy st
      val procTy = #procTy st
      val kTy = #kTy st
      val vecScmTy = vectorTy scmTy
      fun slowFallback () =
        mkKProc (cx, fn x => M.Return (M.App (kAtom, [x])), fn kProc =>
          emitVecFromListRev (cx, vec, 0, fn argList =>
            emitVector (scmTy, aGlob (#gVoid cx), [kProc, fVal, argList], fn aVec =>
              M.Return (M.App (aGlob (rtApplyCps cx), [aVec])))))
      fun dispatchProcN (pAtom : M.atom, allowCase : bool) : M.exp =
        let
          val armN =
            (tagProcN,
             let1 (Ty.arrow (Ty.tuple [kTy, vecScmTy], Ty.unit), M.Decon (tagProcN, procTy, pAtom), fn fnN =>
               let1 (Ty.tuple [kTy, vecScmTy], M.Tuple [kAtom, vec], fn tup =>
                 M.Return (M.App (fnN, [tup])))))
          val arms =
            if allowCase then
              (tagCaseLam,
               let1 (Ty.tuple [procTy, procTy, procTy, procTy, procTy, procTy],
                     M.Decon (tagCaseLam, procTy, pAtom), fn ctup =>
                 let1 (procTy, M.Select (5, ctup), fn p5 =>
                   dispatchProcN (p5, false)))) :: [armN]
            else [armN]
        in
          M.Case (pAtom, arms, SOME (slowFallback ()))
        end
    in
      M.Case (fVal, [
        (tagProc, let1 (procTy, M.Decon (tagProc, scmTy, fVal), fn p => dispatchProcN (p, true))),
        (tagCont,
         let1 (scmTy, M.Con (tagMultiVal, scmTy, vec), fn mv =>
           emitMvCountSet (cx, cInt 1,
             emitVector (scmTy, aGlob (#gVoid cx), [fVal, mv], fn aVec =>
               M.Return (M.App (aGlob (rtInvokeCont cx), [aVec]))))))
      ], SOME (slowFallback ()))
    end

  (* ---- Escaping / var analysis within ScmCore ---- *)

  fun collectVarEscapesInLams (optRes : O.opt_result, bs : (int * C.core_exp) list) : IntSet.set =
    let
      val escVars = ref IntSet.empty
      val varToLam = #varToLam optRes
      val targets = List.foldl (fn ((v, _), s) => IntSet.add (s, v)) IntSet.empty bs
      fun walk e =
        case e of
          C.Lit _ => ()
        | C.Var v => if IntSet.member (targets, v) then escVars := IntSet.add (!escVars, v) else ()
        | C.Global _ => ()
        | C.SetVar (v, r) => (if IntSet.member (targets, v) then escVars := IntSet.add (!escVars, v) else (); walk r)
        | C.SetGlobal (_, _, r) => walk r
        | C.Lam {clauses, ...} => List.app (fn (_, _, b) => walk b) clauses
        | C.App (f, args, _) => (
            List.app walk args;
            case f of
              C.Var v => if IntSet.member (targets, v) andalso IntMap.member (varToLam, v) then () else walk f
            | _ => walk f
          )
        | C.If (c, t, f) => (walk c; walk t; walk f)
        | C.Begin es => List.app walk es
        | C.Let (lbs, body) => (List.app (walk o #2) lbs; walk body)
        | C.LetrecStar (lbs, body) => (List.app (walk o #2) lbs; walk body)
        | C.PrimOp (_, args, _) => List.app walk args
        | C.CallCC (f, _) => walk f
        | C.Values es => List.app walk es
        | C.CallWithValues (p, c, _) =>
            (walk p;
             case (O.fusedResults (optRes, p, c), c) of
               (SOME _, C.Var v) =>
                 if IntSet.member (targets, v) andalso IntMap.member (varToLam, v) then () else walk c
             | _ => walk c)
        | C.DynamicWind (b, t, a, _) => (walk b; walk t; walk a)
        | C.WithExnHandler (h, t, _) => (walk h; walk t)
        | C.Raise (ex, _) => walk ex
        | C.RaiseContinuable (ex, _) => walk ex
    in
      List.app (fn (_, rhs) => walk rhs) bs;
      !escVars
    end

  fun readVarBindingE (cx : ctx, env : lex_env, v : int, cont : lex_env -> M.atom -> M.exp) : M.exp =
    case IntMap.find (#vars env, v) of
      SOME (VBAtom a) => cont env a
    | SOME (VBCell cell) =>
        let val refScmTy = Ty.refTy (#scmTy (#st cx)) in
          let1 (#scmTy (#st cx), prim1 ("ref_get", refScmTy, #scmTy (#st cx), cell), cont env)
        end
    | SOME (VBLoopInt a) =>
        let val scmTy = #scmTy (#st cx) in
          let1 (scmTy, M.Con (tagFix, scmTy, a), fn sv =>
            cont (noteTag (cx, env, sv, tagFix)) sv)
        end
    | SOME (VBLoopReal a) =>
        let val scmTy = #scmTy (#st cx) in
          let1 (scmTy, M.Con (tagFlo, scmTy, a), fn sv =>
            cont (noteTag (cx, env, sv, tagFlo)) sv)
        end
    | NONE => raise LowerError ("unbound lexical variable v" ^ Int.toString v)

  fun readVarBinding (cx : ctx, env : lex_env, v : int, cont : M.atom -> M.exp) : M.exp =
    readVarBindingE (cx, env, v, fn _ => cont)

  (* ---- Lowering expressions (Direct-style & CPS) ---- *)

  fun expIsContFree (cx : ctx, e : C.core_exp) : bool =
    case e of
      C.Lit _ => true
    | C.Var _ => true
    | C.Global _ => true
    | C.SetVar (_, rhs) => expIsContFree (cx, rhs)
    | C.SetGlobal (_, _, rhs) => expIsContFree (cx, rhs)
    | C.Lam _ => true
    | C.If (c, t, f) => expIsContFree (cx, c) andalso expIsContFree (cx, t) andalso expIsContFree (cx, f)
    | C.Begin es => List.all (fn x => expIsContFree (cx, x)) es
    | C.Let (bs, body) =>
        List.all (fn (_, r) => expIsContFree (cx, r)) bs andalso expIsContFree (cx, body)
    | C.LetrecStar (bs, body) =>
        List.all (fn (_, r) => expIsContFree (cx, r)) bs andalso expIsContFree (cx, body)
    | C.Values es => List.all (fn x => expIsContFree (cx, x)) es
    | C.CallCC _ => false
    | C.DynamicWind _ => false
    | C.WithExnHandler _ => false
    | C.Raise _ => false
    | C.RaiseContinuable _ => false
    | C.CallWithValues (p, c, _) =>
        isSome (fusedProducer (cx, p, c))
        andalso (case c of
                   C.Lam {id, ...} =>
                     (case IntMap.find (#lamTable cx, id) of
                        SOME ll => #canDirect (#info ll)
                      | NONE => false)
                 | C.Var v =>
                     (case IntMap.find (#varToLam (#optRes cx), v) of
                        SOME lid =>
                          (case IntMap.find (#lamTable cx, lid) of
                             SOME ll => #canDirect (#info ll)
                           | NONE => false)
                      | NONE => false)
                 | _ => false)
    | C.PrimOp (nm, args, _) =>
        nm <> "apply" andalso nm <> "$apply" andalso List.all (fn x => expIsContFree (cx, x)) args
    | C.App (f, args, _) =>
        let
          val argc = List.length args
          val argsOk = List.all (fn x => expIsContFree (cx, x)) args
        in
          if not argsOk then false
          else
            case f of
              C.Lam {id, ...} =>
                (case IntMap.find (#lamTable cx, id) of
                   SOME ll => #canDirect (#info ll) andalso isSome (O.findMatchingClause (
                     List.map (fn (ar, ps) => (ar, ps, C.Lit C.CVoid)) (#clauses (#info ll)), argc))
                 | NONE => false)
            | C.Var v =>
                (case IntMap.find (#varToLam (#optRes cx), v) of
                   SOME lid =>
                     (case IntMap.find (#lamTable cx, lid) of
                        SOME ll => #canDirect (#info ll) andalso isSome (O.findMatchingClause (
                          List.map (fn (ar, ps) => (ar, ps, C.Lit C.CVoid)) (#clauses (#info ll)), argc))
                      | NONE => false)
                 | NONE => false)
            | C.Global (lib, slot) =>
                (case StringMap.find (#importedProcs cx, globalKey (lib, slot)) of
                   SOME ip => #contFree ip andalso isSome (#directStamp ip) andalso C.arityAccepts (#arity ip, argc)
                 | NONE => false)
            | _ => false
        end

  (* `fusedProducer (cx, p, c)` is `SOME n` when `(call-with-values p c)`
     takes its `n` values from a tuple: `p` runs as a direct function that
     gives them (`lowerResults`), each call in its tails being of a
     procedure's twin (mid-proposals M7) *)
  and fusedProducer (cx : ctx, p : C.core_exp, c : C.core_exp) : int option =
    case O.fusedResults (#optRes cx, p, c) of
      SOME n =>
        let
          val direct =
            case p of
              C.Lam {clauses = [(_, _, body)], ...} => expIsContFree (cx, body)
            | _ => expIsContFree (cx, C.App (p, [], C.noSpan))
        in
          if direct then SOME n else NONE
        end
    | NONE => NONE

  fun expIsTotal (cx : ctx, e : C.core_exp) : bool =
    case e of
      C.Lit _ => true
    | C.Var _ => true
    | C.Global _ => false
    | C.SetVar (_, r) => expIsTotal (cx, r)
    | C.SetGlobal (_, _, r) => expIsTotal (cx, r)
    | C.Lam _ => true
    | C.If (c, t, f) => expIsTotal (cx, c) andalso expIsTotal (cx, t) andalso expIsTotal (cx, f)
    | C.Begin es => List.all (fn x => expIsTotal (cx, x)) es
    | C.Let (bs, b) => List.all (fn (_, r) => expIsTotal (cx, r)) bs andalso expIsTotal (cx, b)
    | C.LetrecStar (bs, b) => List.all (fn (_, r) => expIsTotal (cx, r)) bs andalso expIsTotal (cx, b)
    | C.Values es => List.all (fn x => expIsTotal (cx, x)) es
    | C.CallCC _ => false
    | C.DynamicWind _ => false
    | C.WithExnHandler _ => false
    | C.Raise _ => false
    | C.RaiseContinuable _ => false
    | C.CallWithValues _ => false
    | C.PrimOp (nm, args, _) =>
        C.isTotalPrimOp nm andalso C.primOpAccepts (nm, List.length args)
        andalso List.all (fn x => expIsTotal (cx, x)) args
    | C.App (f, args, _) =>
        List.all (fn x => expIsTotal (cx, x)) args
        andalso
        (case f of
           C.Lam {id, clauses, ...} =>
             (case IntMap.find (#lamTable cx, id) of
                SOME ll =>
                  #total (#info ll) andalso isSome (O.findMatchingClause (clauses, List.length args))
              | NONE => false)
         | C.Var v =>
             (case IntMap.find (#varToLam (#optRes cx), v) of
                SOME lid =>
                  (case IntMap.find (#lamTable cx, lid) of
                     SOME ll =>
                       #total (#info ll)
                       andalso isSome (O.findMatchingClause (
                         List.map (fn (ar, ps) => (ar, ps, C.Lit C.CVoid)) (#clauses (#info ll)),
                         List.length args))
                   | NONE => false)
              | NONE => false)
         | C.Global (lib, slot) =>
             (case StringMap.find (#importedProcs cx, globalKey (lib, slot)) of
                SOME ip => #total ip andalso C.arityAccepts (#arity ip, List.length args)
              | NONE => false)
         | _ => false)

  fun isSingleValuePrimOp (nm : string) : bool =
    nm <> "values"
    andalso nm <> "div-and-mod"
    andalso nm <> "div0-and-mod0"
    andalso nm <> "floor/"
    andalso nm <> "truncate/"
    andalso nm <> "exact-integer-sqrt"
    andalso nm <> "hashtable-entries"
    andalso nm <> "apply"
    andalso nm <> "$apply"

  fun expIsSingleValue (cx : ctx, e : C.core_exp) : bool =
    case e of
      C.Lit _ => true
    | C.Var _ => true
    | C.Global _ => true
    | C.SetVar (_, r) => expIsSingleValue (cx, r)
    | C.SetGlobal (_, _, r) => expIsSingleValue (cx, r)
    | C.Lam _ => true
    | C.If (c, t, f) =>
        expIsSingleValue (cx, c) andalso expIsSingleValue (cx, t) andalso expIsSingleValue (cx, f)
    | C.Begin es => List.all (fn x => expIsSingleValue (cx, x)) es
    | C.Let (bs, b) =>
        List.all (fn (_, r) => expIsSingleValue (cx, r)) bs andalso expIsSingleValue (cx, b)
    | C.LetrecStar (bs, b) =>
        List.all (fn (_, r) => expIsSingleValue (cx, r)) bs andalso expIsSingleValue (cx, b)
    | C.PrimOp (nm, args, _) =>
        isSingleValuePrimOp nm andalso List.all (fn x => expIsSingleValue (cx, x)) args
    | _ => false

  fun coreExpSize (e : C.core_exp) : int =
    case e of
      C.Lit _ => 1
    | C.Var _ => 1
    | C.Global _ => 1
    | C.SetVar (_, r) => 1 + coreExpSize r
    | C.SetGlobal (_, _, r) => 1 + coreExpSize r
    | C.Lam {clauses, ...} =>
        1 + List.foldl (fn ((_, _, b), s) => s + coreExpSize b) 0 clauses
    | C.App (f, args, _) =>
        1 + coreExpSize f + List.foldl (fn (a, s) => s + coreExpSize a) 0 args
    | C.If (c, t, f) => 1 + coreExpSize c + coreExpSize t + coreExpSize f
    | C.Begin es => List.foldl (fn (x, s) => s + coreExpSize x) 1 es
    | C.Let (bs, b) =>
        1 + coreExpSize b + List.foldl (fn ((_, r), s) => s + coreExpSize r) 0 bs
    | C.LetrecStar (bs, b) =>
        1 + coreExpSize b + List.foldl (fn ((_, r), s) => s + coreExpSize r) 0 bs
    | C.PrimOp (_, args, _) => 1 + List.foldl (fn (a, s) => s + coreExpSize a) 0 args
    | C.CallCC (f, _) => 2 + coreExpSize f
    | C.Values es => 1 + List.foldl (fn (a, s) => s + coreExpSize a) 0 es
    | C.CallWithValues (p, c, _) => 2 + coreExpSize p + coreExpSize c
    | C.DynamicWind (b, t, a, _) => 2 + coreExpSize b + coreExpSize t + coreExpSize a
    | C.WithExnHandler (h, t, _) => 2 + coreExpSize h + coreExpSize t
    | C.Raise (ex, _) => 1 + coreExpSize ex
    | C.RaiseContinuable (ex, _) => 1 + coreExpSize ex

  fun isFusableCond (e : C.core_exp) : bool =
    case e of
      C.Lit _ => true
    | C.PrimOp ("not", [x], _) => true
    | C.PrimOp (nm, [_], _) =>
        (case nm of
           "null?" => true | "pair?" => true | "boolean?" => true
         | "char?" => true | "symbol?" => true | "string?" => true
         | "vector?" => true | "bytevector?" => true | "procedure?" => true
         | "fixnum?" => true | "eof-object?" => true | "void?" => true
         | "number?" => true | "complex?" => true
         | "zero?" => true | "positive?" => true | "negative?" => true
         | _ => false)
    | C.PrimOp (nm, [_, _], _) =>
        (case nm of
           "eq?" => true | "eqv?" => true
         | "<" => true | ">" => true | "<=" => true | ">=" => true | "=" => true
         | "fx<?" => true | "fx>?" => true | "fx<=?" => true | "fx>=?" => true | "fx=?" => true
         | _ => false)
    | _ => false

  fun isPureIntLoopExpr (env : lex_env, e : C.core_exp) : bool =
    case e of
      C.Lit (C.CInt z) => fitsFixnum z
    | C.Var v =>
        (case IntMap.find (#vars env, v) of
           SOME (VBLoopInt _) => true
         | _ => false)
    | C.PrimOp (nm, [a, b], _) =>
        (case nm of
           "+" => true | "-" => true | "*" => true
         | "fx+" => true | "fx-" => true | "fx*" => true
         | _ => false)
        andalso isPureIntLoopExpr (env, a) andalso isPureIntLoopExpr (env, b)
    | _ => false

  fun isPureRealLoopExpr (env : lex_env, e : C.core_exp) : bool =
    case e of
      C.Lit (C.CFlo _) => true
    | C.Var v =>
        (case IntMap.find (#vars env, v) of
           SOME (VBLoopReal _) => true
         | _ => false)
    | C.PrimOp (nm, [a, b], _) =>
        (case nm of
           "+" => true | "-" => true | "*" => true | "/" => true
         | _ => false)
        andalso isPureRealLoopExpr (env, a) andalso isPureRealLoopExpr (env, b)
    | _ => false

  fun evalSimpleUnboxedInt (env : lex_env, e : C.core_exp) : M.atom option =
    case e of
      C.Lit (C.CInt z) => if fitsFixnum z then SOME (cIntInf z) else NONE
    | C.Var v =>
        (case IntMap.find (#vars env, v) of
           SOME (VBLoopInt a) => SOME a
         | _ => NONE)
    | _ => NONE

  fun evalSimpleUnboxedReal (env : lex_env, e : C.core_exp,
                             k : M.atom -> M.exp) : M.exp option =
    case e of
      C.Lit (C.CFlo r) => SOME (emitReal (r, k))
    | C.Var v =>
        (case IntMap.find (#vars env, v) of
           SOME (VBLoopReal a) => SOME (k a)
         | _ => NONE)
    | _ => NONE

  fun evalUnboxedIntArith (cx : ctx, env : lex_env, e : C.core_exp,
                           onFail : unit -> M.exp, k : M.atom -> M.exp) : M.exp =
    case e of
      C.Lit (C.CInt z) =>
        if fitsFixnum z then k (cIntInf z) else onFail ()
    | C.Var v =>
        (case IntMap.find (#vars env, v) of
           SOME (VBLoopInt a) => k a
         | _ => onFail ())
    | C.PrimOp (nm, [a, b], _) =>
        let
          val (opName, lo, hi) =
            case nm of
              "+" => ("int_add", MB.addSafeMin (), MB.addSafeMax ())
            | "fx+" => ("int_add", MB.addSafeMin (), MB.addSafeMax ())
            | "-" => ("int_sub", MB.addSafeMin (), MB.addSafeMax ())
            | "fx-" => ("int_sub", MB.addSafeMin (), MB.addSafeMax ())
            | "*" => ("int_mul", MB.mulSafeMin (), MB.mulSafeMax ())
            | "fx*" => ("int_mul", MB.mulSafeMin (), MB.mulSafeMax ())
            | _ => ("", IntInf.fromInt 0, IntInf.fromInt 0)
          fun constInRange (C.Lit (C.CInt z)) =
                IntInf.>= (z, lo) andalso IntInf.<= (z, hi)
            | constInRange _ = false
          fun checkRange (expr, x : M.atom, ok : unit -> M.exp) =
            if constInRange expr then ok ()
            else
              let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, x, cIntInf lo), fn ok1 =>
                M.If (ok1,
                  let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, x, cIntInf hi), fn ok2 =>
                    M.If (ok2, ok (), onFail ())),
                  onFail ()))
        in
          if opName = "" then onFail ()
          else
            evalUnboxedIntArith (cx, env, a, onFail, fn ai =>
              evalUnboxedIntArith (cx, env, b, onFail, fn bi =>
                checkRange (a, ai, fn () =>
                  checkRange (b, bi, fn () =>
                    let1 (Ty.int, prim2 (opName, Ty.int, Ty.int, Ty.int, ai, bi), k)))))
        end
    | _ => onFail ()

  fun evalUnboxedRealArith (cx : ctx, env : lex_env, e : C.core_exp, k : M.atom -> M.exp) : M.exp =
    case e of
      C.Lit (C.CFlo r) => emitReal (r, k)
    | C.Var v =>
        (case IntMap.find (#vars env, v) of
           SOME (VBLoopReal a) => k a
         | _ => raise LowerError "evalUnboxedRealArith: expected VBLoopReal")
    | C.PrimOp (nm, [a, b], _) =>
        let
          val opName =
            case nm of
              "+" => "real_add"
            | "-" => "real_sub"
            | "*" => "real_mul"
            | "/" => "real_div"
            | _ => raise LowerError ("evalUnboxedRealArith: bad op " ^ nm)
        in
          evalUnboxedRealArith (cx, env, a, fn ar =>
            evalUnboxedRealArith (cx, env, b, fn br =>
              let1 (realTy, prim2 (opName, realTy, realTy, realTy, ar, br), k)))
        end
    | _ => raise LowerError "evalUnboxedRealArith: unexpected expr"

  fun expHasNoLam (e : C.core_exp) : bool =
    case e of
      C.Lit _ => true
    | C.Var _ => true
    | C.Global _ => true
    | C.SetVar (_, r) => expHasNoLam r
    | C.SetGlobal (_, _, r) => expHasNoLam r
    | C.Lam _ => false
    | C.App (f, args, _) => expHasNoLam f andalso List.all expHasNoLam args
    | C.If (c, t, f) => expHasNoLam c andalso expHasNoLam t andalso expHasNoLam f
    | C.Begin es => List.all expHasNoLam es
    | C.Let (bs, b) => List.all (expHasNoLam o #2) bs andalso expHasNoLam b
    | C.LetrecStar (bs, b) => List.all (expHasNoLam o #2) bs andalso expHasNoLam b
    | C.PrimOp (_, args, _) => List.all expHasNoLam args
    | C.CallCC (f, _) => expHasNoLam f
    | C.Values es => List.all expHasNoLam es
    | C.CallWithValues (p, c, _) => expHasNoLam p andalso expHasNoLam c
    | C.DynamicWind (b, t, a, _) => expHasNoLam b andalso expHasNoLam t andalso expHasNoLam a
    | C.WithExnHandler (h, t, _) => expHasNoLam h andalso expHasNoLam t
    | C.Raise (ex, _) => expHasNoLam ex
    | C.RaiseContinuable (ex, _) => expHasNoLam ex

  fun inferLoopPlan (cx : ctx, lamId : int, selfGlob : (C.lib_ref * int) option,
                     ps : int list, body : C.core_exp) : loop_kind list option =
    if #joinRecDepth cx >= 2 then NONE
    else
      let
        val argc = List.length ps
        fun isSelf f =
          case f of
            C.Var v => IntMap.find (#varToLam (#optRes cx), v) = SOME lamId
          | C.Global (lib, slot) =>
              (case selfGlob of
                 SOME (sl, ss) => sl = lib andalso ss = slot
               | NONE => false)
          | _ => false
        val tailArgLists : C.core_exp list list ref = ref []
        fun collectTails (inTail : bool, e : C.core_exp) : unit =
          case e of
            C.If (c, t, f) =>
              (collectTails (false, c); collectTails (inTail, t); collectTails (inTail, f))
          | C.Begin [] => ()
          | C.Begin [x] => collectTails (inTail, x)
          | C.Begin (x :: xs) => (collectTails (false, x); collectTails (inTail, C.Begin xs))
          | C.Let (bs, b) =>
              (List.app (fn (_, r) => collectTails (false, r)) bs; collectTails (inTail, b))
          | C.LetrecStar (bs, b) =>
              (List.app (fn (_, r) => collectTails (false, r)) bs; collectTails (inTail, b))
          | C.App (f, args, _) =>
              (List.app (fn a => collectTails (false, a)) args;
               if inTail andalso isSelf f andalso List.length args = argc then
                 tailArgLists := args :: !tailArgLists
               else ())
          | C.Lam _ => ()
          | C.PrimOp (_, args, _) => List.app (fn a => collectTails (false, a)) args
          | C.Values es => List.app (fn a => collectTails (false, a)) es
          | C.CallWithValues (p, c, _) => (collectTails (false, p); collectTails (false, c))
          | C.SetVar (_, r) => collectTails (false, r)
          | C.SetGlobal (_, _, r) => collectTails (false, r)
          | C.CallCC (f, _) => collectTails (false, f)
          | C.DynamicWind (b, t, a, _) => (collectTails (false, b); collectTails (false, t); collectTails (false, a))
          | C.WithExnHandler (h, t, _) => (collectTails (false, h); collectTails (false, t))
          | C.Raise (ex, _) => collectTails (false, ex)
          | C.RaiseContinuable (ex, _) => collectTails (false, ex)
          | _ => ()
        val () = collectTails (true, body)
        val tails = !tailArgLists
      in
        if null tails then NONE
        else
          let
            val bSize = coreExpSize body
            val limit = if #joinRecDepth cx = 0 then 260 else 120
          in
            if bSize > limit then NONE
            else
              let
                val usedInt = ref IntSet.empty
                val usedReal = ref IntSet.empty
                fun markIntVar (C.Var v) = usedInt := IntSet.add (!usedInt, v)
                  | markIntVar _ = ()
                fun markRealVar (C.Var v) = usedReal := IntSet.add (!usedReal, v)
                  | markRealVar _ = ()
                fun scanUses e =
                  case e of
                    C.PrimOp (nm, [a, b], _) =>
                      (scanUses a; scanUses b;
                       case nm of
                         "fx+" => (markIntVar a; markIntVar b)
                       | "fx-" => (markIntVar a; markIntVar b)
                       | "fx*" => (markIntVar a; markIntVar b)
                       | "fx<?" => (markIntVar a; markIntVar b)
                       | "fx<=?" => (markIntVar a; markIntVar b)
                       | "fx>?" => (markIntVar a; markIntVar b)
                       | "fx>=?" => (markIntVar a; markIntVar b)
                       | "fx=?" => (markIntVar a; markIntVar b)
                       | "vector-ref" => markIntVar b
                       | "bytevector-u8-ref" => markIntVar b
                       | "string-ref" => markIntVar b
                       | "/" =>
                           (case (a, b) of
                              (C.Lit (C.CFlo _), _) => markRealVar b
                            | (_, C.Lit (C.CFlo _)) => markRealVar a
                            | _ => ())
                       | _ =>
                           if nm = "+" orelse nm = "-" orelse nm = "*" orelse nm = "<"
                              orelse nm = "<=" orelse nm = ">" orelse nm = ">=" orelse nm = "=" then
                             (case (a, b) of
                                (C.Lit (C.CInt _), _) => markIntVar b
                              | (_, C.Lit (C.CInt _)) => markIntVar a
                              | (C.Lit (C.CFlo _), _) => markRealVar b
                              | (_, C.Lit (C.CFlo _)) => markRealVar a
                              | _ => ())
                           else ())
                  | C.Lam _ => ()
                  | C.App (f, args, _) => (scanUses f; List.app scanUses args)
                  | C.If (c, t, f) => (scanUses c; scanUses t; scanUses f)
                  | C.Begin es => List.app scanUses es
                  | C.Let (bs, b) => (List.app (scanUses o #2) bs; scanUses b)
                  | C.LetrecStar (bs, b) => (List.app (scanUses o #2) bs; scanUses b)
                  | C.PrimOp (_, args, _) => List.app scanUses args
                  | C.Values es => List.app scanUses es
                  | C.CallWithValues (p, c, _) => (scanUses p; scanUses c)
                  | C.SetVar (_, r) => scanUses r
                  | C.SetGlobal (_, _, r) => scanUses r
                  | _ => ()
                val () = scanUses body

                fun isIntExpr (candSet : IntSet.set, e : C.core_exp) : bool =
                  case e of
                    C.Lit (C.CInt z) => fitsFixnum z
                  | C.Var v => IntSet.member (candSet, v)
                  | C.PrimOp (nm, [a, b], _) =>
                      (nm = "+" orelse nm = "-" orelse nm = "*"
                       orelse nm = "fx+" orelse nm = "fx-" orelse nm = "fx*")
                      andalso isIntExpr (candSet, a) andalso isIntExpr (candSet, b)
                  | _ => false

                fun isRealExpr (candSet : IntSet.set, e : C.core_exp) : bool =
                  case e of
                    C.Lit (C.CFlo _) => true
                  | C.Var v => IntSet.member (candSet, v)
                  | C.PrimOp (nm, [a, b], _) =>
                      (nm = "+" orelse nm = "-" orelse nm = "*" orelse nm = "/")
                      andalso isRealExpr (candSet, a) andalso isRealExpr (candSet, b)
                  | _ => false

                val indexedPs = ListPair.zip (ps, List.tabulate (argc, fn i => i))
                val initInts = List.foldl (fn (p, s) => IntSet.add (s, p)) IntSet.empty ps
                fun fixInt (cand : IntSet.set, candSz : int) : IntSet.set =
                  let
                    val (next, nextSz) =
                      List.foldl (fn ((p, idx), (s, n)) =>
                        if not (IntSet.member (cand, p)) then (s, n)
                        else
                          let
                            val allOk = List.all (fn args => isIntExpr (cand, List.nth (args, idx))) tails
                            val changedOrUsed =
                              IntSet.member (!usedInt, p)
                              orelse List.exists (fn args =>
                                case List.nth (args, idx) of
                                  C.Var v => v <> p
                                | _ => true) tails
                          in
                            if allOk andalso changedOrUsed then (IntSet.add (s, p), n + 1) else (s, n)
                          end) (IntSet.empty, 0) indexedPs
                  in
                    if nextSz = candSz then cand else fixInt (next, nextSz)
                  end
                val finalInts = fixInt (initInts, argc)

                val (initReals, initRealSz) =
                  List.foldl (fn (p, (s, n)) =>
                    if IntSet.member (finalInts, p) then (s, n) else (IntSet.add (s, p), n + 1))
                    (IntSet.empty, 0) ps
                fun fixReal (cand : IntSet.set, candSz : int) : IntSet.set =
                  let
                    val (next, nextSz) =
                      List.foldl (fn ((p, idx), (s, n)) =>
                        if not (IntSet.member (cand, p)) then (s, n)
                        else
                          let
                            val allOk = List.all (fn args => isRealExpr (cand, List.nth (args, idx))) tails
                            val changedOrUsed =
                              IntSet.member (!usedReal, p)
                              orelse List.exists (fn args =>
                                case List.nth (args, idx) of
                                  C.Var v => v <> p
                                | _ => true) tails
                          in
                            if allOk andalso changedOrUsed then (IntSet.add (s, p), n + 1) else (s, n)
                          end) (IntSet.empty, 0) indexedPs
                  in
                    if nextSz = candSz then cand else fixReal (next, nextSz)
                  end
                val finalReals = fixReal (initReals, initRealSz)

                val rawKinds =
                  List.map (fn p =>
                    if IntSet.member (finalInts, p) then LKInt
                    else if IntSet.member (finalReals, p) then LKReal
                    else LKVal) ps
                val hasUnboxed = List.exists (fn k => k <> LKVal) rawKinds
                val finalKinds =
                  if hasUnboxed andalso (bSize > 160 orelse not (expHasNoLam body)) then
                    List.map (fn _ => LKVal) ps
                  else rawKinds
              in
                SOME finalKinds
              end
          end
      end

  fun buildLamFunsAndWrapper (cx : ctx, env : lex_env, lamId : int,
                              rawClauses : (C.arity * int list * C.core_exp) list)
      : M.fundef list * (lex_env -> (M.atom -> M.exp) -> M.exp) =
    let
      (* its bodies are functions of their own, which bail out with a value *)
      val cx = clearActiveLoop (withBail (cx, valueBail cx))
      val st = #st cx
      val scmTy = #scmTy st
      val procTy = #procTy st
      val kTy = #kTy st
      val vecScmTy = vectorTy scmTy
      val ll =
        case IntMap.find (#lamTable cx, lamId) of
          SOME x => x
        | NONE => raise LowerError ("missing lam info for #" ^ Int.toString lamId)
      val info = #info ll
      val canDir = #canDirect info
      val isTot = #total info
      val isEsc = #escaping info
      val baseLabel = case #name info of SOME nm => nm | NONE => "lam" ^ Int.toString lamId
      val clList = #clauses ll
      val place = MidBuilder.placeAt (#span info)

      fun aFun (st : int) = if #isGlobal ll then aGlob st else aVar st

      fun clauseFundef (idx : int, ce : clause_entry, (_, ps, body)) : M.fundef list =
        let
          val ar = #arity ce
          val ps' = List.map (fn p => (p, fresh ())) ps
          val env' = List.foldl (fn ((p, mp), m) => bindVar (m, p, VBAtom (aVar mp))) env ps'
        in
          case (#dirStamp ce, #cpsStamp ce) of
            (SOME dSt, NONE) =>
              let
                val midParams =
                  case (ar, ps') of
                    (C.Fixed 0, []) => [(fresh (), Ty.unit)]
                  | _ => List.map (fn (_, mp) => (mp, scmTy)) ps'
                val mBody = withNewFunEpoch (cx, fn () => buildDirectBody (cx, env', lamId, NONE, aFun dSt, ar, ps', body))
              in
                [{name = dSt, label = SOME (baseLabel ^ "$d" ^ Int.toString idx), place = place,
                  tyvars = [], params = midParams, result = scmTy, body = mBody}]
              end
          | (NONE, SOME cSt) =>
              let
                val kVar = fresh ()
                val midParams = (kVar, kTy) :: List.map (fn (_, mp) => (mp, scmTy)) ps'
                val mBody = withNewFunEpoch (cx, fn () => lowerCps (cx, env', body, aVar kVar))
              in
                [{name = cSt, label = SOME (baseLabel ^ "$c" ^ Int.toString idx), place = place,
                  tyvars = [], params = midParams, result = Ty.unit, body = mBody}]
              end
          | (SOME dSt, SOME cSt) =>
              let
                val midDirParams =
                  case (ar, ps') of
                    (C.Fixed 0, []) => [(fresh (), Ty.unit)]
                  | _ => List.map (fn (_, mp) => (mp, scmTy)) ps'
                val dirBody = withNewFunEpoch (cx, fn () => buildDirectBody (cx, env', lamId, NONE, aFun dSt, ar, ps', body))
                val dirDef = {
                  name = dSt, label = SOME (baseLabel ^ "$d" ^ Int.toString idx), place = place,
                  tyvars = [], params = midDirParams, result = scmTy, body = dirBody
                }
                val kVar = fresh ()
                val cpsArgPs = List.map (fn (_, mp) => (fresh (), scmTy)) ps'
                val dCallArgs =
                  case (ar, cpsArgPs) of
                    (C.Fixed 0, []) => [M.Unit]
                  | _ => List.map (fn (v, _) => aVar v) cpsArgPs
                val dCallAtom = if #isGlobal ll then aGlob dSt else aVar dSt
                val cpsBody =
                  withNewFunEpoch (cx, fn () =>
                    let1 (scmTy, M.App (dCallAtom, dCallArgs), fn res =>
                      if isTot then M.Return (M.App (aVar kVar, [res]))
                      else
                        emitErrFlag (cx, fn hasErr =>
                          M.If (hasErr,
                            emitCpsRaisePendingErr (cx, aVar kVar),
                            M.Return (M.App (aVar kVar, [res]))))))
                val cpsDef = {
                  name = cSt, label = SOME (baseLabel ^ "$c" ^ Int.toString idx), place = place,
                  tyvars = [], params = (kVar, kTy) :: cpsArgPs, result = Ty.unit, body = cpsBody
                }
              in
                [dirDef, cpsDef]
              end
          | (NONE, NONE) => raise LowerError ("invalid stamp assignment for lam #" ^ Int.toString lamId)
        end

      (* its twin, which gives its `results` values as a tuple *)
      val twinDefs =
        case (#twin ll, #results info, clList, rawClauses) of
          (SOME tSt, SOME n, [ce], [(_, ps, body)]) =>
            let
              val ps' = List.map (fn p => (p, fresh ())) ps
              val env' = List.foldl (fn ((p, mp), m) => bindVar (m, p, VBAtom (aVar mp))) env ps'
              val midParams =
                case (#arity ce, ps') of
                  (C.Fixed 0, []) => [(fresh (), Ty.unit)]
                | _ => List.map (fn (_, mp) => (mp, scmTy)) ps'
            in
              [{name = tSt, label = SOME (baseLabel ^ "$t"), place = place, tyvars = [], params = midParams,
                result = resultsTy (cx, n),
                body = withNewFunEpoch (cx, fn () => lowerResults (cx, env', body, n))}]
            end
        | _ => []

      val rawDefs =
        if #isGlobal ll then []
        else
          List.concat (ListPair.map (fn ((i, ce), rc) => clauseFundef (i, ce, rc))
                                    (ListPair.zip (List.tabulate (List.length clList, fn i => i), clList), rawClauses))
          @ twinDefs

      fun emitInvokeClause (ce : clause_entry, kAtom : M.atom, argAtoms : M.atom list) : M.exp =
        let
          val callArgs =
            case #arity ce of
              C.Fixed 0 => if canDir andalso not (isSome (#cpsStamp ce)) then [M.Unit] else []
            | C.Fixed _ => argAtoms
            | C.AtLeast n =>
                let
                  val fixed = List.take (argAtoms, n)
                  val rest = List.drop (argAtoms, n)
                in
                  fixed @ rest
                end
          fun doCall (finalArgs : M.atom list) : M.exp =
            case (#cpsStamp ce, #dirStamp ce) of
              (SOME cSt, _) =>
                M.Return (M.App (aFun cSt, kAtom :: finalArgs))
            | (NONE, SOME dSt) =>
                let1 (scmTy, M.App (aFun dSt, finalArgs), fn res =>
                  if isTot then M.Return (M.App (kAtom, [res]))
                  else
                    emitErrFlag (cx, fn hasErr =>
                      M.If (hasErr,
                        emitCpsRaisePendingErr (cx, kAtom),
                        M.Return (M.App (kAtom, [res])))))
            | _ => raise LowerError "missing clause stamp"
        in
          case #arity ce of
            C.AtLeast n =>
              emitSmlList (cx, List.drop (argAtoms, n), fn restList =>
                doCall (List.take (argAtoms, n) @ [restList]))
          | _ => doCall callArgs
        end

      fun emitInvokeClauseFromVec (ce : clause_entry, kAtom : M.atom, vec : M.atom) : M.exp =
        let
          fun extractFixed (i, n, acc, k) =
            if i >= n then k (List.rev acc)
            else
              let1 (scmTy, prim2 ("vector_sub", vecScmTy, Ty.int, scmTy, vec, cInt i), fn ai =>
                extractFixed (i + 1, n, ai :: acc, k))
          fun doCall finalArgs =
            case (#cpsStamp ce, #dirStamp ce) of
              (SOME cSt, _) =>
                M.Return (M.App (aFun cSt, kAtom :: finalArgs))
            | (NONE, SOME dSt) =>
                let
                  val dArgs = case (#arity ce, finalArgs) of (C.Fixed 0, []) => [M.Unit] | _ => finalArgs
                in
                  let1 (scmTy, M.App (aFun dSt, dArgs), fn res =>
                    if isTot then M.Return (M.App (kAtom, [res]))
                    else
                      emitErrFlag (cx, fn hasErr =>
                        M.If (hasErr,
                          emitCpsRaisePendingErr (cx, kAtom),
                          M.Return (M.App (kAtom, [res])))))
                end
            | _ => raise LowerError "missing clause stamp"
        in
          case #arity ce of
            C.Fixed n => extractFixed (0, n, [], doCall)
          | C.AtLeast n =>
              extractFixed (0, n, [], fn fixed =>
                emitVecFromListRev (cx, vec, n, fn restList =>
                  doCall (fixed @ [restList])))
        end

      fun mkErrProcN (cont : M.atom -> M.exp) : M.exp =
        let
          val fErr = fresh ()
          val tup = fresh ()
          val tupTy = Ty.tuple [kTy, vecScmTy]
          val body =
            let1 (kTy, M.Select (0, aVar tup), fn kv =>
              emitPrimSlowCall (cx, SOME kv, "$case-lambda-error", [], fn r =>
                M.Return (M.App (kv, [r]))))
        in
          M.Fun ([{name = fErr, label = SOME (baseLabel ^ "$err"), place = place, tyvars = [],
                   params = [(tup, tupTy)], result = Ty.unit, body = body}],
                 let1 (procTy, M.Con (tagProcN, procTy, aVar fErr), cont))
        end

      fun mkProcForFixedArity (argc : int, ce : clause_entry, cont : M.atom -> M.exp) : M.exp =
        case argc of
          0 =>
            (case (#arity ce, #cpsStamp ce) of
               (C.Fixed 0, SOME cSt) =>
                 (* Proc0 matches (kTy -> unit) directly only for Fixed 0! *)
                 let1 (procTy, M.Con (tagProc0, procTy, aFun cSt), cont)
             | _ =>
                 let
                   val wf = fresh ()
                   val kv = fresh ()
                 in
                   M.Fun ([{name = wf, label = SOME (baseLabel ^ "$p0"), place = place, tyvars = [],
                            params = [(kv, kTy)], result = Ty.unit,
                            body = emitInvokeClause (ce, aVar kv, [])}],
                          let1 (procTy, M.Con (tagProc0, procTy, aVar wf), cont))
                 end)
        | _ =>
            let
              val wf = fresh ()
              val tup = fresh ()
              val elemTys = kTy :: List.tabulate (argc, fn _ => scmTy)
              val tupTy = Ty.tuple elemTys
              val tag =
                case argc of
                  1 => tagProc1
                | 2 => tagProc2
                | 3 => tagProc3
                | 4 => tagProc4
                | _ => raise LowerError "mkProcForFixedArity > 4"
              fun selArgs (i, acc, k) =
                if i > argc then k (List.rev acc)
                else let1 (scmTy, M.Select (i, aVar tup), fn ai => selArgs (i + 1, ai :: acc, k))
              val wBody =
                let1 (kTy, M.Select (0, aVar tup), fn kv =>
                  selArgs (1, [], fn aList => emitInvokeClause (ce, kv, aList)))
            in
              M.Fun ([{name = wf, label = SOME (baseLabel ^ "$p" ^ Int.toString argc), place = place, tyvars = [],
                       params = [(tup, tupTy)], result = Ty.unit, body = wBody}],
                     let1 (procTy, M.Con (tag, procTy, aVar wf), cont))
            end

      fun mkProcNDispatcher (clausesList : clause_entry list, cont : M.atom -> M.exp) : M.exp =
        let
          val wf = fresh ()
          val tup = fresh ()
          val tupTy = Ty.tuple [kTy, vecScmTy]
          fun dispatch (kv, vec, len, []) =
                emitPrimSlowCall (cx, SOME kv, "$case-lambda-error", [], fn r =>
                  M.Return (M.App (kv, [r])))
            | dispatch (kv, vec, len, ce :: rest) =
                let
                  val cond =
                    case #arity ce of
                      C.Fixed n => prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, len, cInt n)
                    | C.AtLeast n => prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, len, cInt n)
                in
                  let1 (Ty.bool, cond, fn ok =>
                    M.If (ok,
                      emitInvokeClauseFromVec (ce, kv, vec),
                      dispatch (kv, vec, len, rest)))
                end
          val wBody =
            let1 (kTy, M.Select (0, aVar tup), fn kv =>
              let1 (vecScmTy, M.Select (1, aVar tup), fn vec =>
                let1 (Ty.int, prim1 ("vector_length", vecScmTy, Ty.int, vec), fn len =>
                  dispatch (kv, vec, len, clausesList))))
        in
          M.Fun ([{name = wf, label = SOME (baseLabel ^ "$pN"), place = place, tyvars = [],
                   params = [(tup, tupTy)], result = Ty.unit, body = wBody}],
                 let1 (procTy, M.Con (tagProcN, procTy, aVar wf), cont))
        end

      fun buildProcVal (_ : lex_env) (cont : M.atom -> M.exp) : M.exp =
        let
          fun wrapProc (pv : M.atom) = let1 (scmTy, M.Con (tagProc, scmTy, pv), cont)
        in
          case clList of
            [] => mkErrProcN wrapProc
          | [ce] =>
              (case #arity ce of
                 C.Fixed n =>
                   if n >= 0 andalso n <= 4 then mkProcForFixedArity (n, ce, wrapProc)
                   else mkProcNDispatcher ([ce], wrapProc)
               | C.AtLeast _ => mkProcNDispatcher ([ce], wrapProc))
          | _ =>
              let
                fun slotProc (argc : int, k : M.atom -> M.exp) : M.exp =
                  case List.find (fn ce => C.arityAccepts (#arity ce, argc)) clList of
                    SOME ce => mkProcForFixedArity (argc, ce, k)
                  | NONE => mkErrProcN k
              in
                slotProc (0, fn p0 =>
                  slotProc (1, fn p1 =>
                    slotProc (2, fn p2 =>
                      slotProc (3, fn p3 =>
                        slotProc (4, fn p4 =>
                          mkProcNDispatcher (clList, fn pN =>
                            mkConN (tagCaseLam, procTy,
                                    [procTy, procTy, procTy, procTy, procTy, procTy],
                                    [p0, p1, p2, p3, p4, pN], wrapProc)))))))
              end
        end
    in
      if isEsc then (rawDefs, buildProcVal)
      else (rawDefs, fn _ => fn cont => cont (aGlob (#gVoid cx)))
    end

  and buildDirectBody (cx : ctx, env : lex_env, lamId : int, selfGlob : (C.lib_ref * int) option,
                       dFunAtom : M.atom, ar : C.arity, ps' : (int * int) list,
                       body : C.core_exp) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      fun kindToTy LKInt = Ty.int
        | kindToTy LKReal = realTy
        | kindToTy LKVal = scmTy
      fun defaultBody () = lowerDirect (cx, env, body, true, fn res => M.Return (M.Atom res))
    in
      case ar of
        C.Fixed _ =>
          (case inferLoopPlan (cx, lamId, selfGlob, List.map #1 ps', body) of
             NONE => defaultBody ()
           | SOME kinds =>
               let
                 val jLoop = fresh ()
                 val loopParams =
                   List.map (fn ((p, _), k) => (p, fresh (), k)) (ListPair.zip (ps', kinds))
                 val midLoopParams =
                   List.map (fn (_, lv, k) => (lv, kindToTy k)) loopParams
                 val loopEnv =
                   List.foldl (fn ((p, lv, k), m) =>
                     let
                       val vb =
                         case k of
                           LKInt => VBLoopInt (aVar lv)
                         | LKReal => VBLoopReal (aVar lv)
                         | LKVal => VBAtom (aVar lv)
                     in
                       bindVar (m, p, vb)
                     end) env loopParams
                 val lp : active_loop = {
                   lamId = lamId,
                   selfGlob = selfGlob,
                   jLoop = jLoop,
                   params = kinds,
                   dSlow = SOME dFunAtom
                 }
                 val fastBody =
                   lowerDirect (withActiveLoop (cx, lp), loopEnv, body, true,
                     fn res => M.Return (M.Atom res))
                 val hasUnboxed = List.exists (fn k => k <> LKVal) kinds
               in
                 if not hasUnboxed then
                   M.JoinRec (jLoop, midLoopParams, fastBody,
                     M.Jump (jLoop, List.map (fn (_, mp) => aVar mp) ps'))
                 else
                   let
                     val jSlow = fresh ()
                     val slowBody =
                       lowerDirect (withNoJoinRec cx, env, body, true,
                         fn res => M.Return (M.Atom res))
                     fun checkAndUnbox ([], acc) =
                           M.JoinRec (jLoop, midLoopParams, fastBody,
                             M.Jump (jLoop, List.rev acc))
                       | checkAndUnbox (((_, mp), k) :: rest, acc) =
                           (case k of
                              LKVal => checkAndUnbox (rest, aVar mp :: acc)
                            | LKInt =>
                                emitCase (cx, env, aVar mp, [
                                  (tagFix,
                                   let1 (Ty.int, M.Decon (tagFix, scmTy, aVar mp), fn ai =>
                                     checkAndUnbox (rest, ai :: acc)))
                                ], SOME (M.Jump (jSlow, [])))
                            | LKReal =>
                                emitCase (cx, env, aVar mp, [
                                  (tagFlo,
                                   let1 (realTy, M.Decon (tagFlo, scmTy, aVar mp), fn ar =>
                                     checkAndUnbox (rest, ar :: acc)))
                                ], SOME (M.Jump (jSlow, []))))
                   in
                     M.Join (jSlow, [], slowBody,
                       checkAndUnbox (ListPair.zip (ps', kinds), []))
                   end
               end)
      | C.AtLeast _ => defaultBody ()
    end

  and lowerBindings (cx : ctx, env : lex_env, bs : (int * C.core_exp) list,
                     isRec : bool, bodyK : lex_env -> M.exp) : M.exp =
    let
      val lamTable = #lamTable cx
      val refScmTy = Ty.refTy (#scmTy (#st cx))
    in
      if not isRec then
        let
          fun evalSeq ([], accEnv) = bodyK accEnv
            | evalSeq ((v, C.Lam {id, clauses, ...}) :: rest, accEnv) =
                let
                  val (funs, buildVal) = buildLamFunsAndWrapper (cx, env, id, clauses)
                  val isEsc = case IntMap.find (lamTable, id) of SOME ll => #escaping (#info ll) | NONE => true
                in
                  M.Fun (funs,
                    if isEsc then
                      buildVal env (fn pv =>
                        evalSeq (rest, bindVar (accEnv, v, VBAtom pv)))
                    else
                      evalSeq (rest, bindVar (accEnv, v, VBAtom (aGlob (#gVoid cx)))))
                end
            | evalSeq ((v, rhs) :: rest, accEnv) =
                (* Evaluate RHS in outer env! *)
                lowerDirectE (cx, env, rhs, false, fn (rhsEnv, rv) =>
                  let
                    val accEnv' =
                      case knownTagOf (cx, rhsEnv, rv) of
                        SOME t => noteTag (cx, bindVar (accEnv, v, VBAtom rv), rv, t)
                      | NONE => bindVar (accEnv, v, VBAtom rv)
                    fun next () = evalSeq (rest, accEnv')
                  in
                    if expIsSingleValue (cx, rhs) then next ()
                    else emitMvCountSet (cx, cInt 1, next ())
                  end)
        in
          if List.all (fn (_, r) => case r of C.Lam _ => true | _ => expIsContFree (cx, r)) bs then
            evalSeq (bs, env)
          else
            (* General CPS binding sequence in outer env *)
            raise LowerError "internal: non-contFree Let should be lowered via lowerCps"
        end
      else
        (* Recursive LetrecStar of Lams (after ScmLetrec.fix) *)
        let
          val escInside = collectVarEscapesInLams (#optRes cx, bs)
          fun prepCells ([], accEnv, cells, k) = k (accEnv, List.rev cells)
            | prepCells ((v, C.Lam {id, ...}) :: rest, accEnv, cells, k) =
                let
                  val isEsc = case IntMap.find (lamTable, id) of SOME ll => #escaping (#info ll) | NONE => true
                in
                  if isEsc andalso IntSet.member (escInside, v) then
                    let1 (refScmTy, prim1 ("ref_new", #scmTy (#st cx), refScmTy, aGlob (#gVoid cx)), fn cell =>
                      prepCells (rest, bindVar (accEnv, v, VBCell cell), (v, id, cell) :: cells, k))
                  else if not isEsc then
                    prepCells (rest, bindVar (accEnv, v, VBAtom (aGlob (#gVoid cx))), cells, k)
                  else
                    prepCells (rest, accEnv, cells, k)
                end
            | prepCells ((v, _) :: _, _, _, _) =
                raise LowerError ("non-Lam binding v" ^ Int.toString v ^ " in LetrecStar after fix")
        in
          prepCells (bs, env, [], fn (recEnv, cells) =>
            let
              val pairs =
                List.map (fn (v, C.Lam {id, clauses, ...}) =>
                  let val (funs, buildVal) = buildLamFunsAndWrapper (cx, recEnv, id, clauses)
                  in (v, id, funs, buildVal) end
                  | _ => raise LowerError "non-Lam in LetrecStar") bs
              val allFuns = List.concat (List.map #3 pairs)
              fun initVals ([], accEnv) =
                    let
                      fun patchCells ([], finalEnv) = bodyK finalEnv
                        | patchCells ((v, _, cell) :: rest, finalEnv) =
                            (case IntMap.find (#vars finalEnv, v) of
                               SOME (VBAtom pv) =>
                                 letU (prim2 ("ref_set", refScmTy, #scmTy (#st cx), Ty.unit, cell, pv),
                                   patchCells (rest, finalEnv))
                             | _ => raise LowerError ("expected VBAtom for v" ^ Int.toString v))
                    in
                      patchCells (cells, accEnv)
                    end
                | initVals ((v, id, _, buildVal) :: rest, accEnv) =
                    let
                      val isEsc = case IntMap.find (lamTable, id) of SOME ll => #escaping (#info ll) | NONE => true
                    in
                      if isEsc then
                        buildVal accEnv (fn pv =>
                          initVals (rest, bindVar (accEnv, v, VBAtom pv)))
                      else
                        initVals (rest, bindVar (accEnv, v, VBAtom (aGlob (#gVoid cx))))
                    end
            in
              M.Fun (allFuns, initVals (pairs, recEnv))
            end)
        end
    end

  and emitKnownDirectCall (cx : ctx, lamId : int, argAtoms : M.atom list,
                           inTailPos : bool, callerIsTotal : bool, cont : M.atom -> M.exp) : M.exp =
    let
      val ll = Option.valOf (IntMap.find (#lamTable cx, lamId))
      val info = #info ll
      val argc = List.length argAtoms
      val paired = ListPair.zip (List.tabulate (List.length (#clauses ll), fn i => i), #clauses ll)
      val matchOpt =
        List.find (fn (_, ce) => C.arityAccepts (#arity ce, argc)) paired
    in
      case matchOpt of
        NONE => emitPrimSlowCall (cx, NONE, "$case-lambda-error", [], cont)
      | SOME (_, ce) =>
          let
            val dSt = Option.valOf (#dirStamp ce)
            val dFunAtom = if #isGlobal ll then aGlob dSt else aVar dSt
            fun invoke (finalArgs : M.atom list) : M.exp =
              if inTailPos then
                M.Return (M.App (dFunAtom, finalArgs))
              else
                let1 (#scmTy (#st cx), M.App (dFunAtom, finalArgs), fn res =>
                  if #total info orelse callerIsTotal then cont res
                  else
                    emitErrFlag (cx, fn hasErr =>
                      M.If (hasErr,
                        #bail cx (),
                        cont res)))
          in
            case #arity ce of
              C.Fixed 0 => invoke [M.Unit]
            | C.Fixed _ => invoke argAtoms
            | C.AtLeast n =>
                emitSmlList (cx, List.drop (argAtoms, n), fn restList =>
                  invoke (List.take (argAtoms, n) @ [restList]))
          end
    end

  and lowerCond (cx0 : ctx, env : lex_env, modeIsCps : M.atom option, cond : C.core_exp,
                 onTrue : lex_env -> M.exp, onFalse : lex_env -> M.exp) : M.exp =
    let
      val cx =
        case modeIsCps of
          SOME kAtom => withBail (cx0, fn () => emitCpsRaisePendingErr (cx0, kAtom))
        | NONE => cx0
      val st = #st cx
      val scmTy = #scmTy st
      val floFast = true

      fun eval1 (e : C.core_exp, k : lex_env * M.atom -> M.exp) : M.exp =
        lowerDirectE (cx, env, e, false, fn (env', a) =>
          if expIsSingleValue (cx, e) then k (env', a)
          else emitMvCountSet (cx, cInt 1, k (env', a)))

      fun eval2 (e1 : C.core_exp, e2 : C.core_exp, k : lex_env * M.atom * M.atom -> M.exp) : M.exp =
        eval1 (e1, fn (env1, a1) =>
          lowerDirectE (cx, env1, e2, false, fn (env2, a2) =>
            if expIsSingleValue (cx, e2) then k (env2, a1, a2)
            else emitMvCountSet (cx, cInt 1, k (env2, a1, a2))))

      fun withTwoJoins (envJ : lex_env, mk : ((unit -> M.exp) * (unit -> M.exp)) -> M.exp) : M.exp =
        let
          val jT = fresh ()
          val jF = fresh ()
        in
          M.Join (jT, [], onTrue envJ,
            M.Join (jF, [], onFalse envJ,
              mk (fn () => M.Jump (jT, []), fn () => M.Jump (jF, []))))
        end

      fun tagPredCond (tags : int list, e : C.core_exp) : M.exp =
        eval1 (e, fn (env', a) =>
          case knownPredTagOf (cx, env', a) of
            SOME t =>
              if List.exists (fn x => x = t) tags then onTrue env' else onFalse env'
          | NONE =>
              (case tags of
                 [singleTag] =>
                   M.Case (a, [(singleTag, onTrue (noteTag (cx, env', a, singleTag)))],
                           SOME (onFalse env'))
               | _ =>
                   withTwoJoins (env', fn (goT, goF) =>
                     M.Case (a, List.map (fn t => (t, goT ())) tags, SOME (goF ())))))

      fun cmpCond (nm : string, cmpInt : string, cmpReal : string, e1 : C.core_exp, e2 : C.core_exp) : M.exp =
        case (evalSimpleUnboxedInt (env, e1), evalSimpleUnboxedInt (env, e2)) of
          (SOME i1, SOME i2) =>
            let1 (Ty.bool, prim2 (cmpInt, Ty.int, Ty.int, Ty.bool, i1, i2), fn b =>
              M.If (b, onTrue env, onFalse env))
        | _ =>
            (case (isPureRealLoopExpr (env, e1), isPureRealLoopExpr (env, e2)) of
               (true, true) =>
                 evalUnboxedRealArith (cx, env, e1, fn r1 =>
                   evalUnboxedRealArith (cx, env, e2, fn r2 =>
                     let1 (Ty.bool, prim2 (cmpReal, realTy, realTy, Ty.bool, r1, r2), fn b =>
                       M.If (b, onTrue env, onFalse env))))
             | _ =>
                 eval2 (e1, e2, fn (env', a, b) =>
                   withTwoJoins (env', fn (goT, goF) =>
                     let
                       fun slow () =
                         emitPrimSlowCallBool (cx, modeIsCps, nm, [a, b], fn res =>
                           M.If (res, goT (), goF ()))
                       val floArms =
                         if not (String.isPrefix "fx" nm) andalso floFast then
                           [(tagFlo,
                             let1 (realTy, M.Decon (tagFlo, scmTy, a), fn ar =>
                               emitCase (cx, env', b, [
                                 (tagFlo,
                                  let1 (realTy, M.Decon (tagFlo, scmTy, b), fn br =>
                                    let1 (Ty.bool, prim2 (cmpReal, realTy, realTy, Ty.bool, ar, br), fn res =>
                                      M.If (res, goT (), goF ()))))
                               ], SOME (slow ()))))]
                         else []
                     in
                       emitCase (cx, env', a,
                         (tagFix,
                          let1 (Ty.int, M.Decon (tagFix, scmTy, a), fn ai =>
                            emitCase (cx, env', b, [
                              (tagFix,
                               let1 (Ty.int, M.Decon (tagFix, scmTy, b), fn bi =>
                                 let1 (Ty.bool, prim2 (cmpInt, Ty.int, Ty.int, Ty.bool, ai, bi), fn res =>
                                   M.If (res, goT (), goF ()))))
                            ], SOME (slow ())))) :: floArms,
                         SOME (slow ()))
                     end)))

      fun signCond (nm : string, cmpInt : string, cmpReal : string, e : C.core_exp) : M.exp =
        case evalSimpleUnboxedInt (env, e) of
          SOME i1 =>
            let1 (Ty.bool, prim2 (cmpInt, Ty.int, Ty.int, Ty.bool, i1, cInt 0), fn b =>
              M.If (b, onTrue env, onFalse env))
        | NONE =>
            if isPureRealLoopExpr (env, e) then
              evalUnboxedRealArith (cx, env, e, fn r1 =>
                emitReal (0.0, fn zReal =>
                  let1 (Ty.bool, prim2 (cmpReal, realTy, realTy, Ty.bool, r1, zReal), fn b =>
                    M.If (b, onTrue env, onFalse env))))
            else
              eval1 (e, fn (env', a) =>
                withTwoJoins (env', fn (goT, goF) =>
                  let
                    fun slow () =
                      emitPrimSlowCallBool (cx, modeIsCps, nm, [a], fn res =>
                        M.If (res, goT (), goF ()))
                  in
                    emitCase (cx, env', a, [
                      (tagFix,
                       let1 (Ty.int, M.Decon (tagFix, scmTy, a), fn ai =>
                         let1 (Ty.bool, prim2 (cmpInt, Ty.int, Ty.int, Ty.bool, ai, cInt 0), fn res =>
                           M.If (res, goT (), goF ())))),
                      (tagFlo,
                       let1 (realTy, M.Decon (tagFlo, scmTy, a), fn ar =>
                         emitReal (0.0, fn zReal =>
                           let1 (Ty.bool, prim2 (cmpReal, realTy, realTy, Ty.bool, ar, zReal), fn res =>
                             M.If (res, goT (), goF ())))))
                    ], SOME (slow ()))
                  end))

      fun eqCond (isEqv : bool, e1 : C.core_exp, e2 : C.core_exp) : M.exp =
        case (evalSimpleUnboxedInt (env, e1), evalSimpleUnboxedInt (env, e2)) of
          (SOME i1, SOME i2) =>
            let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, i1, i2), fn b =>
              M.If (b, onTrue env, onFalse env))
        | _ =>
            eval2 (e1, e2, fn (env', a, b) =>
              withTwoJoins (env', fn (goT, goF) =>
                let
                  val slowNm = if isEqv then "eqv?" else "eq?"
                  fun slow () =
                    emitPrimSlowCallBool (cx, modeIsCps, slowNm, [a, b], fn res =>
                      M.If (res, goT (), goF ()))
                  val floArms = if isEqv then [(tagFlo, slow ())] else []
                  val numArms = if isEqv then [(tagRat, slow ()), (tagComp, slow ())] else []
                in
                  let1 (Ty.bool, prim2 ("ptr_eq", scmTy, scmTy, Ty.bool, a, b), fn same =>
                    M.If (same, goT (),
                      emitCase (cx, env', a, [
                        (tagFix,
                         emitCase (cx, env', b, [
                           (tagFix,
                            let1 (Ty.int, M.Decon (tagFix, scmTy, a), fn ai =>
                              let1 (Ty.int, M.Decon (tagFix, scmTy, b), fn bi =>
                                let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ai, bi), fn eq =>
                                  M.If (eq, goT (), goF ())))))
                         ], SOME (goF ()))),
                        (tagBool,
                         emitCase (cx, env', b, [
                           (tagBool,
                            let1 (Ty.bool, M.Decon (tagBool, scmTy, a), fn ab =>
                              let1 (Ty.bool, M.Decon (tagBool, scmTy, b), fn bb =>
                                let1 (Ty.bool, prim2 ("imm_eq", Ty.bool, Ty.bool, Ty.bool, ab, bb), fn eq =>
                                  M.If (eq, goT (), goF ())))))
                         ], SOME (goF ()))),
                        (tagChar,
                         emitCase (cx, env', b, [
                           (tagChar,
                            let1 (Ty.int, M.Decon (tagChar, scmTy, a), fn ac =>
                              let1 (Ty.int, M.Decon (tagChar, scmTy, b), fn bc =>
                                let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ac, bc), fn eq =>
                                  M.If (eq, goT (), goF ())))))
                         ], SOME (goF ()))),
                        (tagSym,
                         emitCase (cx, env', b, [
                           (tagSym,
                            let1 (Ty.tuple [Ty.int, Ty.string], M.Decon (tagSym, scmTy, a), fn ta =>
                              let1 (Ty.tuple [Ty.int, Ty.string], M.Decon (tagSym, scmTy, b), fn tb =>
                                let1 (Ty.int, M.Select (0, ta), fn ia =>
                                  let1 (Ty.int, M.Select (0, tb), fn ib =>
                                    let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ia, ib), fn eq =>
                                      M.If (eq, goT (), goF ())))))))
                         ], SOME (goF ()))),
                        (tagBig, slow ()),
                        (tagPort, slow ()),
                        (tagHashtab, slow ()),
                        (tagParam, slow ())
                      ] @ floArms @ numArms, SOME (goF ()))))
                end))
    in
      case cond of
        C.Lit (C.CBool false) => onFalse env
      | C.Lit _ => onTrue env
      | C.PrimOp ("not", [x], _) => lowerCond (cx, env, modeIsCps, x, onFalse, onTrue)
      | C.PrimOp ("null?", [e], _) => tagPredCond ([tagNil], e)
      | C.PrimOp ("pair?", [e], _) => tagPredCond ([tagPair], e)
      | C.PrimOp ("boolean?", [e], _) => tagPredCond ([tagBool], e)
      | C.PrimOp ("char?", [e], _) => tagPredCond ([tagChar], e)
      | C.PrimOp ("symbol?", [e], _) => tagPredCond ([tagSym], e)
      | C.PrimOp ("string?", [e], _) => tagPredCond ([tagStr], e)
      | C.PrimOp ("vector?", [e], _) => tagPredCond ([tagVec], e)
      | C.PrimOp ("bytevector?", [e], _) => tagPredCond ([tagBytevec], e)
      | C.PrimOp ("procedure?", [e], _) => tagPredCond ([tagProc, tagCont], e)
      | C.PrimOp ("fixnum?", [e], _) => tagPredCond ([tagFix], e)
      | C.PrimOp ("eof-object?", [e], _) => tagPredCond ([tagEof], e)
      | C.PrimOp ("void?", [e], _) => tagPredCond ([tagVoid], e)
      | C.PrimOp ("number?", [e], _) => tagPredCond ([tagFix, tagBig, tagRat, tagFlo, tagComp], e)
      | C.PrimOp ("complex?", [e], _) => tagPredCond ([tagFix, tagBig, tagRat, tagFlo, tagComp], e)
      | C.PrimOp ("zero?", [e], _) => signCond ("zero?", "imm_eq", "real_eq", e)
      | C.PrimOp ("positive?", [e], _) => signCond ("positive?", "int_gt", "real_gt", e)
      | C.PrimOp ("negative?", [e], _) => signCond ("negative?", "int_lt", "real_lt", e)
      | C.PrimOp ("eq?", [e1, e2], _) => eqCond (false, e1, e2)
      | C.PrimOp ("eqv?", [e1, e2], _) => eqCond (true, e1, e2)
      | C.PrimOp ("<", [e1, e2], _) => cmpCond ("<", "int_lt", "real_lt", e1, e2)
      | (C.PrimOp (">", [e1, e2], _)) => cmpCond (">", "int_gt", "real_gt", e1, e2)
      | (C.PrimOp ("<=", [e1, e2], _)) => cmpCond ("<=", "int_le", "real_le", e1, e2)
      | (C.PrimOp (">=", [e1, e2], _)) => cmpCond (">=", "int_ge", "real_ge", e1, e2)
      | (C.PrimOp ("=", [e1, e2], _)) => cmpCond ("=", "imm_eq", "real_eq", e1, e2)
      | (C.PrimOp ("fx<?", [e1, e2], _)) => cmpCond ("fx<?", "int_lt", "real_lt", e1, e2)
      | (C.PrimOp ("fx>?", [e1, e2], _)) => cmpCond ("fx>?", "int_gt", "real_gt", e1, e2)
      | (C.PrimOp ("fx<=?", [e1, e2], _)) => cmpCond ("fx<=?", "int_le", "real_le", e1, e2)
      | (C.PrimOp ("fx>=?", [e1, e2], _)) => cmpCond ("fx>=?", "int_ge", "real_ge", e1, e2)
      | (C.PrimOp ("fx=?", [e1, e2], _)) => cmpCond ("fx=?", "imm_eq", "real_eq", e1, e2)
      | _ =>
          eval1 (cond, fn (env', cv) =>
            isTruthyJoin (cx, env', cv, onTrue, onFalse))
    end

  (* `lowerResults (cx, env, body, n)`: the body of a direct function that
     gives back the `n` values of every return of `body` as a tuple (a twin,
     or a fused producer): a `values` makes the tuple, and a call in a tail
     goes to the callee's twin; anything else is evaluated directly. Its bail
     gives back a tuple too, with the error flag set. *)
  and lowerResults (cx0 : ctx, env : lex_env, body : C.core_exp, n : int) : M.exp =
    let
      fun giveBack (atoms : M.atom list) : M.exp =
        let1 (resultsTy (cx0, n), M.Tuple atoms, fn t => M.Return (M.Atom t))
      val cx = withBail (cx0, fn () => giveBack (List.tabulate (n, fn _ => aGlob (#gVoid cx0))))
      fun evalList (_, [], acc, k) = k (List.rev acc)
        | evalList (env, e :: rest, acc, k) =
            lowerDirectE (cx, env, e, false, fn (env', a) =>
              if expIsSingleValue (cx, e) then evalList (env', rest, a :: acc, k)
              else emitMvCountSet (cx, cInt 1, evalList (env', rest, a :: acc, k)))
      fun go (env : lex_env, e : C.core_exp) : M.exp =
        case e of
          C.Values es =>
            if List.length es = n then evalList (env, es, [], giveBack)
            else raise LowerError "values of another count in a tail of a twin"
        | C.App (C.Var v, args, _) =>
            let
              val twin =
                case IntMap.find (#varToLam (#optRes cx), v) of
                  SOME lid =>
                    (case IntMap.find (#lamTable cx, lid) of
                       SOME ll => #twin ll
                     | NONE => NONE)
                | NONE => NONE
            in
              case twin of
                SOME tSt =>
                  evalList (env, args, [], fn argAtoms =>
                    M.Return (M.App (aVar tSt, if null argAtoms then [M.Unit] else argAtoms)))
              | NONE => raise LowerError "call of a procedure without a twin in a tail of a twin"
            end
        | C.If (c, t, f) =>
            lowerCond (cx, env, NONE, c, fn env' => go (env', t), fn env' => go (env', f))
        | C.Begin [e] => go (env, e)
        | C.Begin (e :: rest) =>
            lowerDirectE (cx, env, e, false, fn (env', _) =>
              if expIsSingleValue (cx, e) then go (env', C.Begin rest)
              else emitMvCountSet (cx, cInt 1, go (env', C.Begin rest)))
        | C.Let (bs, b) => lowerBindings (cx, env, bs, false, fn env' => go (env', b))
        | C.LetrecStar (bs, b) => lowerBindings (cx, env, bs, true, fn env' => go (env', b))
        | _ => raise LowerError "a tail of a twin that gives no values"
    in
      go (env, body)
    end

  (* `emitFusedProducer (cx, env, p, n, onErr, k)` runs the producer `p` of a
     fused `call-with-values` and hands `k` its `n` values; on an error it
     does `onErr` *)
  and emitFusedProducer (cx : ctx, env : lex_env, p : C.core_exp, n : int,
                         onErr : unit -> M.exp, k : M.atom list -> M.exp) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      val tupTy = resultsTy (cx, n)
      fun take (t : M.atom) : M.exp =
        let
          fun sel (i, acc) =
            if i >= n then k (List.rev acc)
            else let1 (scmTy, M.Select (i, t), fn a => sel (i + 1, a :: acc))
        in
          sel (0, [])
        end
      (* a total producer sets no error flag *)
      fun callAndTake (f : M.atom, total : bool) : M.exp =
        let1 (tupTy, M.App (f, [M.Unit]), fn t =>
          if total then take t
          else emitErrFlag (cx, fn hasErr => M.If (hasErr, onErr (), take t)))
      fun isTotal (lid : int) : bool =
        case IntMap.find (#lamTable cx, lid) of
          SOME ll => #total (#info ll)
        | NONE => false
    in
      case p of
        C.Lam {id, clauses = [(_, _, body)], ...} =>
          let
            val f = fresh ()
            val u = fresh ()
          in
            M.Fun ([{name = f, label = SOME "cwv_producer", place = NONE, tyvars = [], params = [(u, Ty.unit)],
                     result = tupTy,
                     body = withNewFunEpoch (cx, fn () => lowerResults (clearActiveLoop cx, env, body, n))}],
                   callAndTake (aVar f, isTotal id))
          end
      | C.Var v =>
          (case IntMap.find (#varToLam (#optRes cx), v) of
             SOME lid =>
               (case IntMap.find (#lamTable cx, lid) of
                  SOME {twin = SOME tSt, ...} => callAndTake (aVar tSt, isTotal lid)
                | _ => raise LowerError "fused producer without a twin")
           | NONE => raise LowerError "fused producer without a twin")
      | _ => raise LowerError "fused producer neither a thunk nor bound to one"
    end

  and expIsEffectFree (e : C.core_exp) : bool =
    case e of
      C.Lit _ => true
    | C.Var _ => true
    | C.Global _ => true
    | C.Lam _ => true
    | C.If (c, t, f) =>
        expIsEffectFree c andalso expIsEffectFree t andalso expIsEffectFree f
    | C.Begin es => List.all expIsEffectFree es
    | C.Let (bs, b) =>
        List.all (fn (_, r) => expIsEffectFree r) bs andalso expIsEffectFree b
    | C.LetrecStar (bs, b) =>
        List.all (fn (_, r) => expIsEffectFree r) bs andalso expIsEffectFree b
    | C.PrimOp (nm, args, _) =>
        nm <> "set-car!" andalso nm <> "set-cdr!"
        andalso nm <> "vector-set!" andalso nm <> "vector-fill!"
        andalso nm <> "string-set!" andalso nm <> "string-fill!"
        andalso nm <> "bytevector-u8-set!" andalso nm <> "bytevector-copy!"
        andalso nm <> "bytevector-fill!"
        andalso nm <> "$box-set!" andalso nm <> "set-box!"
        andalso nm <> "hashtable-set!" andalso nm <> "hashtable-delete!"
        andalso nm <> "hashtable-clear!" andalso nm <> "hashtable-update!"
        andalso nm <> "apply" andalso nm <> "$apply"
        andalso List.all expIsEffectFree args
    | _ => false

  and lowerDirectE (cx : ctx, env : lex_env, exp : C.core_exp, inTail : bool,
                    cont : lex_env * M.atom -> M.exp) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      fun evalSingle (env0 : lex_env, e : C.core_exp, k : lex_env * M.atom -> M.exp) : M.exp =
        lowerDirectE (cx, env0, e, false, fn (env1, a) =>
          if expIsSingleValue (cx, e) then k (env1, a)
          else emitMvCountSet (cx, cInt 1, k (env1, a)))
      fun evalList (_, [], acc, k) = k (env, List.rev acc)
        | evalList (env0, e :: rest, acc, k) =
            let
              fun step (env1, a) =
                if null rest then
                  if expIsSingleValue (cx, e) then k (env1, List.rev (a :: acc))
                  else emitMvCountSet (cx, cInt 1, k (env1, List.rev (a :: acc)))
                else
                  if expIsSingleValue (cx, e) then
                    evalListLoop (env1, rest, a :: acc, k)
                  else
                    emitMvCountSet (cx, cInt 1, evalListLoop (env1, rest, a :: acc, k))
            in
              lowerDirectE (cx, env0, e, false, step)
            end
      and evalListLoop (env0, [], acc, k) = k (env0, List.rev acc)
        | evalListLoop (env0, e :: rest, acc, k) =
            evalSingle (env0, e, fn (env1, a) => evalListLoop (env1, rest, a :: acc, k))

      fun hasUnboxedIntVar (C.Var v) =
            (case IntMap.find (#vars env, v) of SOME (VBLoopInt _) => true | _ => false)
        | hasUnboxedIntVar (C.PrimOp (_, [a, b], _)) =
            hasUnboxedIntVar a orelse hasUnboxedIntVar b
        | hasUnboxedIntVar _ = false

      fun hasUnboxedRealVar (C.Var v) =
            (case IntMap.find (#vars env, v) of SOME (VBLoopReal _) => true | _ => false)
        | hasUnboxedRealVar (C.PrimOp (_, [a, b], _)) =
            hasUnboxedRealVar a orelse hasUnboxedRealVar b
        | hasUnboxedRealVar _ = false

      fun matchesLoop (lp : active_loop, f : C.core_exp) : bool =
        case f of
          C.Var v => IntMap.find (#varToLam (#optRes cx), v) = SOME (#lamId lp)
        | C.Global (lib, slot) =>
            (case #selfGlob lp of
               SOME (sl, ss) => sl = lib andalso ss = slot
             | NONE => false)
        | _ => false
    in
      case exp of
        C.Lit d => emitLitE (cx, env, d, fn env' => fn a => cont (env', a))
      | C.Var v => readVarBindingE (cx, env, v, fn env' => fn a => cont (env', a))
      | C.Global (lib, slot) =>
          let
            val gk = globalKey (lib, slot)
            val global =
              case StringMap.find (#schemeGlobals cx, gk) of
                SOME x => x
              | NONE => raise LowerError ("undeclared global " ^ gk)
            val j = fresh ()
            val rv = fresh ()
          in
            M.Join (j, [(rv, scmTy)], cont (env, aVar rv),
              readGlobal (cx, global, fn v =>
                M.Case (v, [
                  (tagUninit,
                   letU (M.App (aGlob (rtRaiseErr cx), [cStr ("uninitialized global " ^ C.libRefToString lib)]),
                     #bail cx ()))
                ], SOME (M.Jump (j, [v])))))
          end
      | C.SetGlobal (lib, slot, rhs) =>
          let
            val gk = globalKey (lib, slot)
            val (gStamp, isImp) =
              case StringMap.find (#schemeGlobals cx, gk) of
                SOME x => x
              | NONE => raise LowerError ("undeclared set-global " ^ gk)
          in
            if isImp then raise LowerError ("cannot set-global imported slot " ^ gk)
            else
              evalSingle (env, rhs, fn (env', rv) =>
                letU (M.SetGlobal (gStamp, rv), cont (env', aGlob (#gVoid cx))))
          end
      | C.Lam {id, clauses, ...} =>
          let
            val (funs, buildVal) = buildLamFunsAndWrapper (cx, env, id, clauses)
          in
            M.Fun (funs, buildVal env (fn pv => cont (env, pv)))
          end
      | C.If (c, t, f) =>
          if inTail then
            lowerCond (cx, env, NONE, c,
              fn env' => lowerDirectE (cx, env', t, true, cont),
              fn env' => lowerDirectE (cx, env', f, true, cont))
          else
            let
              val j = fresh ()
              val rv = fresh ()
              fun jumpV (_, v) = M.Jump (j, [v])
            in
              M.Join (j, [(rv, scmTy)], cont (env, aVar rv),
                lowerCond (cx, env, NONE, c,
                  fn env' => lowerDirectE (cx, env', t, false, jumpV),
                  fn env' => lowerDirectE (cx, env', f, false, jumpV)))
            end
      | C.Begin [] => cont (env, aGlob (#gVoid cx))
      | C.Begin [e] => lowerDirectE (cx, env, e, inTail, cont)
      | C.Begin (e :: rest) =>
          evalSingle (env, e, fn (env', _) =>
            lowerDirectE (cx, env', C.Begin rest, inTail, cont))
      | C.Let (bs, body) =>
          lowerBindings (cx, env, bs, false, fn env' =>
            lowerDirectE (cx, env', body, inTail, cont))
      | C.LetrecStar (bs, body) =>
          lowerBindings (cx, env, bs, true, fn env' =>
            lowerDirectE (cx, env', body, inTail, cont))
      | C.Values [] =>
          cont (env, aGlob (#gEmptyMulti cx))
      | C.Values [e] => lowerDirectE (cx, env, e, inTail, cont)
      | C.Values es =>
          evalList (env, es, [], fn (env', vs) =>
            emitVector (scmTy, aGlob (#gVoid cx), vs, fn vec =>
              let1 (scmTy, M.Con (tagMultiVal, scmTy, vec), fn mv =>
                cont (env', mv))))
      | C.CallWithValues (p, c, _) =>
          (* fused, its consumer a known direct procedure (expIsContFree) *)
          (case fusedProducer (cx, p, c) of
             SOME n =>
               let
                 fun consume (lid : int) (atoms : M.atom list) : M.exp =
                   emitKnownDirectCall (cx, lid, atoms, inTail, false, fn r => cont (env, r))
               in
                 case c of
                   C.Lam {id, clauses, ...} =>
                     let val (funs, _) = buildLamFunsAndWrapper (cx, env, id, clauses) in
                       M.Fun (funs, emitFusedProducer (cx, env, p, n, #bail cx, consume id))
                     end
                 | C.Var v =>
                     (case IntMap.find (#varToLam (#optRes cx), v) of
                        SOME lid => emitFusedProducer (cx, env, p, n, #bail cx, consume lid)
                      | NONE => raise LowerError "unknown consumer of a direct call-with-values")
                 | _ => raise LowerError "unknown consumer of a direct call-with-values"
               end
           | NONE => raise LowerError "unfused call-with-values in lowerDirect")
      | C.PrimOp (nm, args, _) =>
          (case (nm, args) of
             (opNm, [a, b]) =>
               if (opNm = "+" orelse opNm = "-" orelse opNm = "*"
                   orelse opNm = "fx+" orelse opNm = "fx-" orelse opNm = "fx*")
                  andalso isPureIntLoopExpr (env, exp)
                  andalso hasUnboxedIntVar exp then
                 let
                   val jSlow = fresh ()
                   val jDone = fresh ()
                   val rv = fresh ()
                 in
                   M.Join (jDone, [(rv, scmTy)], cont (env, aVar rv),
                     M.Join (jSlow, [],
                       evalList (env, args, [], fn (env', argAtoms) =>
                         emitPrimOpE (cx, env', NONE, nm, argAtoms, fn _ => fn res => M.Jump (jDone, [res]))),
                       evalUnboxedIntArith (cx, env, exp, fn () => M.Jump (jSlow, []), fn resInt =>
                         let1 (scmTy, M.Con (tagFix, scmTy, resInt), fn sv => M.Jump (jDone, [sv])))))
                 end
               else if (opNm = "+" orelse opNm = "-" orelse opNm = "*" orelse opNm = "/")
                       andalso isPureRealLoopExpr (env, exp)
                       andalso hasUnboxedRealVar exp then
                 evalUnboxedRealArith (cx, env, exp, fn rr =>
                   let1 (scmTy, M.Con (tagFlo, scmTy, rr), fn sv =>
                     cont (noteTag (cx, env, sv, tagFlo), sv)))
               else if opNm = "vector-ref" andalso isSome (evalSimpleUnboxedInt (env, b)) then
                 let
                   val iAtom = Option.valOf (evalSimpleUnboxedInt (env, b))
                   val arrScmTy = arrayTy scmTy
                   val jDone = fresh ()
                   val rv = fresh ()
                 in
                   M.Join (jDone, [(rv, scmTy)], cont (env, aVar rv),
                     evalSingle (env, a, fn (env', va) =>
                       let
                         fun slow () =
                           let1 (scmTy, M.Con (tagFix, scmTy, iAtom), fn iv =>
                             emitPrimSlowCall (cx, NONE, "vector-ref", [va, iv], fn res => M.Jump (jDone, [res])))
                       in
                         emitCase (cx, env', va, [
                           (tagVec,
                            let1 (Ty.tuple [arrScmTy, Ty.bool], M.Decon (tagVec, scmTy, va), fn tup =>
                              let1 (arrScmTy, M.Select (0, tup), fn arr =>
                                let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, iAtom, cInt 0), fn ge0 =>
                                  M.If (ge0,
                                    let1 (Ty.int, prim1 ("array_length", arrScmTy, Ty.int, arr), fn len =>
                                      let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, iAtom, len), fn ltLen =>
                                        M.If (ltLen,
                                          let1 (scmTy, prim2 ("array_sub", arrScmTy, Ty.int, scmTy, arr, iAtom), fn res =>
                                            M.Jump (jDone, [res])),
                                          slow ()))),
                                    slow ())))))
                         ], SOME (slow ()))
                       end))
                 end
               else if opNm = "bytevector-u8-ref" andalso isSome (evalSimpleUnboxedInt (env, b)) then
                 let
                   val iAtom = Option.valOf (evalSimpleUnboxedInt (env, b))
                   val jDone = fresh ()
                   val rv = fresh ()
                 in
                   M.Join (jDone, [(rv, scmTy)], cont (env, aVar rv),
                     evalSingle (env, a, fn (env', bva) =>
                       let
                         fun slow () =
                           let1 (scmTy, M.Con (tagFix, scmTy, iAtom), fn iv =>
                             emitPrimSlowCall (cx, NONE, "bytevector-u8-ref", [bva, iv], fn res => M.Jump (jDone, [res])))
                       in
                         emitCase (cx, env', bva, [
                           (tagBytevec,
                            let1 (Ty.tuple [bytesTy, Ty.bool], M.Decon (tagBytevec, scmTy, bva), fn tup =>
                              let1 (bytesTy, M.Select (0, tup), fn arr =>
                                let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, iAtom, cInt 0), fn ge0 =>
                                  M.If (ge0,
                                    let1 (Ty.int, prim1 ("bytes_length", bytesTy, Ty.int, arr), fn len =>
                                      let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, iAtom, len), fn ltLen =>
                                        M.If (ltLen,
                                          let1 (Ty.con (#stamp Types.charTycon, "char", []),
                                                prim2 ("bytes_sub", bytesTy, Ty.int,
                                                       Ty.con (#stamp Types.charTycon, "char", []), arr, iAtom),
                                                fn ch =>
                                                  let1 (Ty.int, prim1 ("char_ord", Ty.con (#stamp Types.charTycon, "char", []), Ty.int, ch), fn bi =>
                                                    let1 (scmTy, M.Con (tagFix, scmTy, bi), fn res =>
                                                      M.Jump (jDone, [res])))),
                                          slow ()))),
                                    slow ())))))
                         ], SOME (slow ()))
                       end))
                 end
               else
                 evalList (env, args, [], fn (env', argAtoms) =>
                   emitPrimOpE (cx, env', NONE, nm, argAtoms, fn env'' => fn res => cont (env'', res)))
           | _ =>
               evalList (env, args, [], fn (env', argAtoms) =>
                 emitPrimOpE (cx, env', NONE, nm, argAtoms, fn env'' => fn res => cont (env'', res))))
      | C.App (f, args, _) =>
          let
            val normalCall = fn () =>
              evalList (env, args, [], fn (env', argAtoms) =>
                let val argc = List.length argAtoms in
                  case f of
                    C.Lam {id, clauses, ...} =>
                      let val (funs, _) = buildLamFunsAndWrapper (cx, env', id, clauses) in
                        M.Fun (funs, emitKnownDirectCall (cx, id, argAtoms, inTail, false, fn res => cont (env', res)))
                      end
                  | C.Var v =>
                      (case IntMap.find (#varToLam (#optRes cx), v) of
                         SOME lid => emitKnownDirectCall (cx, lid, argAtoms, inTail, false, fn res => cont (env', res))
                       | NONE => raise LowerError "unexpected non-direct Var call in lowerDirect")
                  | C.Global (lib, slot) =>
                      (case StringMap.find (#importedProcs cx, globalKey (lib, slot)) of
                         SOME ip =>
                           (case #directStamp ip of
                              SOME dSt =>
                                let
                                  fun callImp (finalArgs : M.atom list) =
                                    if inTail then M.Return (M.App (aGlob dSt, finalArgs))
                                    else
                                      let1 (scmTy, M.App (aGlob dSt, finalArgs), fn res =>
                                        if #total ip then cont (env', res)
                                        else
                                          emitErrFlag (cx, fn hasErr =>
                                            M.If (hasErr, #bail cx (), cont (env', res))))
                                in
                                  case #arity ip of
                                    C.Fixed 0 => callImp [M.Unit]
                                  | C.Fixed _ => callImp argAtoms
                                  | C.AtLeast n =>
                                      emitSmlList (cx, List.drop (argAtoms, n), fn restList =>
                                        callImp (List.take (argAtoms, n) @ [restList]))
                                end
                            | NONE => raise LowerError "imported proc lacks directStamp in lowerDirect")
                       | NONE => raise LowerError "non-imported Global call in lowerDirect")
                  | _ => raise LowerError ("non-direct App in lowerDirect (argc=" ^ Int.toString argc ^ ")")
                end)
          in
            case (#activeLoop cx, inTail) of
              (SOME lp, true) =>
                if matchesLoop (lp, f) andalso List.length args = List.length (#params lp) then
                  let
                    val pairs = ListPair.zip (#params lp, args)
                    val allPureForIntFail =
                      not (List.exists (fn (k, _) => k = LKInt) pairs)
                      orelse (List.all expIsEffectFree args andalso List.all expHasNoLam args)
                  in
                    if not allPureForIntFail then normalCall ()
                    else
                      let
                        val jFail = fresh ()
                        fun evalLoopArgs ([], acc) = M.Jump (#jLoop lp, List.rev acc)
                          | evalLoopArgs ((LKInt, a) :: rest, acc) =
                              evalUnboxedIntArith (cx, env, a, fn () => M.Jump (jFail, []), fn ai =>
                                evalLoopArgs (rest, ai :: acc))
                          | evalLoopArgs ((LKReal, a) :: rest, acc) =
                              evalUnboxedRealArith (cx, env, a, fn ar =>
                                evalLoopArgs (rest, ar :: acc))
                          | evalLoopArgs ((LKVal, a) :: rest, acc) =
                              evalSingle (env, a, fn (_, av) => evalLoopArgs (rest, av :: acc))
                        val needFail = List.exists (fn (k, _) => k = LKInt) pairs
                      in
                        if needFail then
                          M.Join (jFail, [],
                            lowerDirectE (clearActiveLoop cx, env, exp, true, cont),
                            evalLoopArgs (pairs, []))
                        else
                          evalLoopArgs (pairs, [])
                      end
                  end
                else normalCall ()
            | _ => normalCall ()
          end
      | _ => raise LowerError "non-contFree expression encountered in lowerDirect"
    end

  and lowerDirect (cx : ctx, env : lex_env, exp : C.core_exp, inTail : bool,
                   cont : M.atom -> M.exp) : M.exp =
    lowerDirectE (cx, env, exp, inTail, fn (_, a) => cont a)

  (* ---- CPS Lowering ---- *)

  and runDirectInUnit (cx : ctx, env : lex_env, e : C.core_exp, kAtom : M.atom,
                       isTot : bool, cont : M.atom -> M.exp) : M.exp =
    let
      val fDir = fresh ()
      val uArg = fresh ()
      val scmTy = #scmTy (#st cx)
    in
      M.Fun ([{name = fDir, label = SOME "dir_eval", place = NONE, tyvars = [],
               params = [(uArg, Ty.unit)], result = scmTy,
               body = withNewFunEpoch (cx, fn () =>
                 lowerDirect (clearActiveLoop (withBail (cx, valueBail cx)), env, e, false, fn res => M.Return (M.Atom res)))}],
        let1 (scmTy, M.App (aVar fDir, [M.Unit]), fn res =>
          if isTot then cont res
          else
            emitErrFlag (cx, fn hasErr =>
              M.If (hasErr,
                emitCpsRaisePendingErr (cx, kAtom),
                cont res))))
    end

  and evalNonTail (cx : ctx, env : lex_env, e : C.core_exp, cont : M.atom -> M.exp) : M.exp =
    if expIsContFree (cx, e) then
      let
        val kVar = fresh ()
        val scmTy = #scmTy (#st cx)
        val argV = fresh ()
        val isTot = expIsTotal (cx, e)
        val isSing = expIsSingleValue (cx, e)
      in
        case e of
          C.Lit d => emitLit (cx, d, cont)
        | C.Var v => readVarBinding (cx, env, v, cont)
        | C.Lam {id, clauses, ...} =>
            let val (funs, buildVal) = buildLamFunsAndWrapper (cx, env, id, clauses) in
              M.Fun (funs, buildVal env cont)
            end
        | _ =>
            if isTot andalso isSing then
              lowerDirect (withBail (clearActiveLoop cx, fn () => M.Return (M.Atom M.Unit)), env, e, false, cont)
            else
              let
                val kBody =
                  withNewFunEpoch (cx, fn () =>
                    if isSing then cont (aVar argV)
                    else emitMvCountSet (cx, cInt 1, cont (aVar argV)))
              in
                M.Fun ([{name = kVar, label = SOME "k_dir", place = NONE, tyvars = [],
                         params = [(argV, scmTy)], result = Ty.unit, body = kBody}],
                       runDirectInUnit (cx, env, e, aVar kVar, isTot, fn res =>
                         M.Return (M.App (aVar kVar, [res]))))
              end
      end
    else
      let
        val kVar = fresh ()
        val argV = fresh ()
        val scmTy = #scmTy (#st cx)
      in
        M.Fun ([{name = kVar, label = SOME "k_cont", place = NONE, tyvars = [],
                 params = [(argV, scmTy)], result = Ty.unit,
                 body = withNewFunEpoch (cx, fn () => emitMvCountSet (cx, cInt 1, cont (aVar argV)))}],
               lowerCps (cx, env, e, aVar kVar))
      end

  and evalNonTailList (cx : ctx, env : lex_env, es : C.core_exp list, cont : M.atom list -> M.exp) : M.exp =
    let
      fun go ([], acc) = cont (List.rev acc)
        | go (e :: rest, acc) = evalNonTail (cx, env, e, fn a => go (rest, a :: acc))
    in
      go (es, [])
    end

  (* `emitKnownCpsCall (cx, lamId, argAtoms, kAtom)` calls the procedure
     `lamId` with `argAtoms`, its result to `kAtom` *)
  and emitKnownCpsCall (cx : ctx, lamId : int, argAtoms : M.atom list, kAtom : M.atom) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      val argc = List.length argAtoms
      fun retK (v : M.atom) : M.exp = M.Return (M.App (kAtom, [v]))
      val ll = Option.valOf (IntMap.find (#lamTable cx, lamId))
      val info = #info ll
      val paired = ListPair.zip (List.tabulate (List.length (#clauses ll), fn i => i), #clauses ll)
    in
      case List.find (fn (_, ce) => C.arityAccepts (#arity ce, argc)) paired of
        NONE => emitPrimSlowCall (cx, SOME kAtom, "$case-lambda-error", [], retK)
      | SOME (_, ce) =>
          let
            fun callWith (finalArgs : M.atom list) =
              let fun aFn st = if #isGlobal ll then aGlob st else aVar st in
                case (#cpsStamp ce, #dirStamp ce) of
                  (SOME cSt, _) =>
                    M.Return (M.App (aFn cSt, kAtom :: finalArgs))
                | (NONE, SOME dSt) =>
                    let
                      val dArgs = case (#arity ce, finalArgs) of (C.Fixed 0, []) => [M.Unit] | _ => finalArgs
                    in
                      let1 (scmTy, M.App (aFn dSt, dArgs), fn res =>
                        if #total info then M.Return (M.App (kAtom, [res]))
                        else
                          emitErrFlag (cx, fn hasErr =>
                            M.If (hasErr,
                              emitCpsRaisePendingErr (cx, kAtom),
                              M.Return (M.App (kAtom, [res])))))
                    end
                | _ => raise LowerError "missing clause stamp in CPS call"
              end
          in
            case #arity ce of
              C.AtLeast n =>
                emitSmlList (cx, List.drop (argAtoms, n), fn restList =>
                  callWith (List.take (argAtoms, n) @ [restList]))
            | _ => callWith argAtoms
          end
    end

  and lowerCps (cx : ctx, env : lex_env, exp : C.core_exp, kAtom : M.atom) : M.exp =
    let
      val st = #st cx
      val scmTy = #scmTy st
      val kTy = #kTy st
      fun retK (v : M.atom) : M.exp = M.Return (M.App (kAtom, [v]))
    in
      case exp of
        C.Lit d => emitLit (cx, d, retK)
      | C.Var v => readVarBinding (cx, env, v, retK)
      | C.SetVar (v, _) => raise LowerError ("unconverted SetVar v" ^ Int.toString v)
      | C.Global (lib, slot) =>
          let
            val gk = globalKey (lib, slot)
            val global =
              case StringMap.find (#schemeGlobals cx, gk) of
                SOME x => x
              | NONE => raise LowerError ("undeclared global " ^ gk)
          in
            readGlobal (cx, global, fn v =>
              M.Case (v, [
                (tagUninit,
                 letU (M.App (aGlob (rtRaiseErr cx), [cStr ("uninitialized global " ^ C.libRefToString lib)]),
                   emitCpsRaisePendingErr (cx, kAtom)))
              ], SOME (retK v)))
          end
      | C.SetGlobal (lib, slot, rhs) =>
          let
            val gk = globalKey (lib, slot)
            val (gStamp, isImp) =
              case StringMap.find (#schemeGlobals cx, gk) of
                SOME x => x
              | NONE => raise LowerError ("undeclared set-global " ^ gk)
          in
            if isImp then raise LowerError ("cannot set-global imported slot " ^ gk)
            else
              evalNonTail (cx, env, rhs, fn rv =>
                letU (M.SetGlobal (gStamp, rv), retK (aGlob (#gVoid cx))))
          end
      | C.Lam {id, clauses, ...} =>
          let val (funs, buildVal) = buildLamFunsAndWrapper (cx, env, id, clauses) in
            M.Fun (funs, buildVal env retK)
          end
      | C.If (c, t, f) =>
          if expIsContFree (cx, c) andalso isFusableCond c then
            lowerCond (cx, env, SOME kAtom, c,
              fn env' => lowerCps (cx, env', t, kAtom),
              fn env' => lowerCps (cx, env', f, kAtom))
          else
            evalNonTail (cx, env, c, fn cv =>
              isTruthyJoin (cx, env, cv,
                fn env' => lowerCps (cx, env', t, kAtom),
                fn env' => lowerCps (cx, env', f, kAtom)))
      | C.Begin [] => retK (aGlob (#gVoid cx))
      | C.Begin [e] => lowerCps (cx, env, e, kAtom)
      | C.Begin (e :: rest) =>
          evalNonTail (cx, env, e, fn _ =>
            lowerCps (cx, env, C.Begin rest, kAtom))
      | C.Let (bs, body) =>
          let
            fun evalParallel ([], accEnv) = lowerCps (cx, accEnv, body, kAtom)
              | evalParallel ((v, C.Lam {id, clauses, ...}) :: rest, accEnv) =
                  let
                    val (funs, buildVal) = buildLamFunsAndWrapper (cx, env, id, clauses)
                    val isEsc = case IntMap.find (#lamTable cx, id) of SOME ll => #escaping (#info ll) | NONE => true
                  in
                    M.Fun (funs,
                      if isEsc then
                        buildVal env (fn pv =>
                          evalParallel (rest, bindVar (accEnv, v, VBAtom pv)))
                      else
                        evalParallel (rest, bindVar (accEnv, v, VBAtom (aGlob (#gVoid cx)))))
                  end
              | evalParallel ((v, rhs) :: rest, accEnv) =
                  evalNonTail (cx, env, rhs, fn rv =>
                    evalParallel (rest, bindVar (accEnv, v, VBAtom rv)))
          in
            evalParallel (bs, env)
          end
      | C.LetrecStar (bs, body) =>
          lowerBindings (cx, env, bs, true, fn env' =>
            lowerCps (cx, env', body, kAtom))
      | C.PrimOp (nm, args, _) =>
          evalNonTailList (cx, env, args, fn argAtoms =>
            if nm = "apply" orelse nm = "$apply" then
              mkKProc (cx, fn x => M.Return (M.App (kAtom, [x])), fn kProc =>
                emitVector (scmTy, aGlob (#gVoid cx), kProc :: argAtoms, fn vec =>
                  M.Return (M.App (aGlob (rtApplyCps cx), [vec]))))
            else
              emitPrimOpE (cx, env, SOME kAtom, nm, argAtoms, fn _ => fn res => retK res))
      | C.Values [] =>
          emitMvCountSet (cx, cInt 0, retK (aGlob (#gVoid cx)))
      | C.Values [e] => lowerCps (cx, env, e, kAtom)
      | C.Values es =>
          evalNonTailList (cx, env, es, fn vs =>
            let val n = List.length vs in
              if n <= 256 then
                let
                  val v0 = List.hd vs
                  val rest = List.tl vs
                  fun storeRest (_, [], k) = emitMvCountSet (cx, cInt n, k)
                    | storeRest (i, x :: xs, k) =
                        emitMvBufUpdate (cx, cInt i, x, storeRest (i + 1, xs, k))
                in
                  storeRest (1, rest, retK v0)
                end
              else
                emitVector (scmTy, aGlob (#gVoid cx), vs, fn vec =>
                  emitMvCountSet (cx, cInt 1,
                    let1 (scmTy, M.Con (tagMultiVal, scmTy, vec), retK)))
            end)
      | C.CallCC (fExp, _) =>
          evalNonTail (cx, env, fExp, fn fVal =>
            let1 (scmTy, M.App (aGlob (rtReifyCont cx), [kAtom]), fn kObj =>
              emitDynamicCall (cx, fVal, [kObj], kAtom)))
      | C.DynamicWind (bExp, tExp, aExp, _) =>
          evalNonTail (cx, env, bExp, fn bVal =>
            evalNonTail (cx, env, tExp, fn tVal =>
              evalNonTail (cx, env, aExp, fn aVal =>
                mkKProc (cx, fn x => M.Return (M.App (kAtom, [x])), fn kProc =>
                  emitVector (scmTy, aGlob (#gVoid cx), [kProc, bVal, tVal, aVal], fn vec =>
                    M.Return (M.App (aGlob (rtDynWind cx), [vec])))))))
      | C.WithExnHandler (hExp, tExp, _) =>
          evalNonTail (cx, env, hExp, fn hVal =>
            evalNonTail (cx, env, tExp, fn tVal =>
              mkKProc (cx, fn x => M.Return (M.App (kAtom, [x])), fn kProc =>
                emitVector (scmTy, aGlob (#gVoid cx), [kProc, hVal, tVal], fn vec =>
                  M.Return (M.App (aGlob (rtWithExn cx), [vec]))))))
      | C.Raise (exExp, _) =>
          evalNonTail (cx, env, exExp, fn exVal =>
            mkKProc (cx, fn x => M.Return (M.App (kAtom, [x])), fn kProc =>
              emitVector (scmTy, aGlob (#gVoid cx), [kProc, exVal], fn vec =>
                M.Return (M.App (aGlob (rtRaise cx), [vec])))))
      | C.RaiseContinuable (exExp, _) =>
          evalNonTail (cx, env, exExp, fn exVal =>
            mkKProc (cx, fn x => M.Return (M.App (kAtom, [x])), fn kProc =>
              emitVector (scmTy, aGlob (#gVoid cx), [kProc, exVal], fn vec =>
                M.Return (M.App (aGlob (rtRaiseCont cx), [vec])))))
      | C.CallWithValues (prodExp, consExp, _) =>
          (case fusedProducer (cx, prodExp, consExp) of
             SOME n =>
               (* the consumer's value as unfused, then the producer called direct *)
               let
                 fun produce (k : M.atom list -> M.exp) : M.exp =
                   emitFusedProducer (cx, env, prodExp, n, fn () => emitCpsRaisePendingErr (cx, kAtom), k)
               in
                 case consExp of
                   C.Lam {id, clauses, ...} =>
                     let val (funs, _) = buildLamFunsAndWrapper (cx, env, id, clauses) in
                       M.Fun (funs, produce (fn atoms => emitKnownCpsCall (cx, id, atoms, kAtom)))
                     end
                 | C.Var v =>
                     (case IntMap.find (#varToLam (#optRes cx), v) of
                        SOME lid => produce (fn atoms => emitKnownCpsCall (cx, lid, atoms, kAtom))
                      | NONE =>
                          readVarBinding (cx, env, v, fn cVal =>
                            produce (fn atoms => emitDynamicCall (cx, cVal, atoms, kAtom))))
                 | _ =>
                     evalNonTail (cx, env, consExp, fn cVal =>
                       produce (fn atoms => emitDynamicCall (cx, cVal, atoms, kAtom)))
               end
           | NONE =>
               evalNonTail (cx, env, prodExp, fn pVal =>
                 evalNonTail (cx, env, consExp, fn cVal =>
                   let
                     val kCwv = fresh ()
                     val resV = fresh ()
                     val vecScmTy = vectorTy scmTy
                     fun dispatchMulti (vec : M.atom) : M.exp =
                       let1 (Ty.int, prim1 ("vector_length", vecScmTy, Ty.int, vec), fn len =>
                         let
                           fun byCount 0 = emitDynamicCall (cx, cVal, [], kAtom)
                             | byCount n =
                                 let
                                   fun pull (i, acc) =
                                     if i >= n then emitDynamicCall (cx, cVal, List.rev acc, kAtom)
                                     else
                                       let1 (scmTy, prim2 ("vector_sub", vecScmTy, Ty.int, scmTy, vec, cInt i), fn ai =>
                                         pull (i + 1, ai :: acc))
                                 in
                                   pull (0, [])
                                 end
                         in
                           M.Case (len, [
                             (0, byCount 0),
                             (1, byCount 1),
                             (2, byCount 2),
                             (3, byCount 3),
                             (4, byCount 4)
                           ], SOME (emitDynamicCallVec (cx, cVal, vec, kAtom)))
                         end)
                     fun pullFromBuf (n : int) : M.exp =
                       let
                         fun loop (i, acc) =
                           if i >= n then
                             emitMvCountSet (cx, cInt 1, emitDynamicCall (cx, cVal, aVar resV :: List.rev acc, kAtom))
                           else
                             emitMvBufSub (cx, cInt i, fn ai => loop (i + 1, ai :: acc))
                       in
                         loop (1, [])
                       end
                     val cwvBody =
                       withNewFunEpoch (cx, fn () =>
                         emitMvCountGet (cx, fn cnt =>
                           M.Case (cnt, [
                             (0, emitMvCountSet (cx, cInt 1, emitDynamicCall (cx, cVal, [], kAtom))),
                             (1,
                              M.Case (aVar resV, [
                                (tagMultiVal,
                                 let1 (vecScmTy, M.Decon (tagMultiVal, scmTy, aVar resV), dispatchMulti))
                              ], SOME (emitDynamicCall (cx, cVal, [aVar resV], kAtom)))),
                             (2, pullFromBuf 2),
                             (3, pullFromBuf 3),
                             (4, pullFromBuf 4)
                           ], SOME (
                             emitVectorFromMvBuf (cx, aVar resV, cnt, fn vec =>
                               emitMvCountSet (cx, cInt 1, emitDynamicCallVec (cx, cVal, vec, kAtom)))))))
                   in
                     M.Fun ([{name = kCwv, label = SOME "k_cwv", place = NONE, tyvars = [],
                              params = [(resV, scmTy)], result = Ty.unit, body = cwvBody}],
                            emitMvCountSet (cx, cInt 1, emitDynamicCall (cx, pVal, [], aVar kCwv)))
                   end)))
      | C.App (f, args, _) =>
          let
            val argc = List.length args
          in
            case f of
              C.Lam {id, clauses, ...} =>
                evalNonTailList (cx, env, args, fn argAtoms =>
                  let val (funs, _) = buildLamFunsAndWrapper (cx, env, id, clauses) in
                    M.Fun (funs, emitKnownCpsCall (cx, id, argAtoms, kAtom))
                  end)
            | C.Var v =>
                (case IntMap.find (#varToLam (#optRes cx), v) of
                   SOME lid =>
                     evalNonTailList (cx, env, args, fn argAtoms =>
                       emitKnownCpsCall (cx, lid, argAtoms, kAtom))
                 | NONE =>
                     evalNonTail (cx, env, f, fn fVal =>
                       evalNonTailList (cx, env, args, fn argAtoms =>
                         emitDynamicCall (cx, fVal, argAtoms, kAtom))))
            | C.Global (lib, slot) =>
                (case StringMap.find (#importedProcs cx, globalKey (lib, slot)) of
                   SOME ip =>
                     if C.arityAccepts (#arity ip, argc) then
                       evalNonTailList (cx, env, args, fn argAtoms =>
                         let
                           fun callImp (finalArgs : M.atom list) =
                             case (#contFree ip, #directStamp ip) of
                               (true, SOME dSt) =>
                                 let
                                   val dArgs = case (#arity ip, finalArgs) of (C.Fixed 0, []) => [M.Unit] | _ => finalArgs
                                 in
                                   let1 (scmTy, M.App (aGlob dSt, dArgs), fn res =>
                                     if #total ip then M.Return (M.App (kAtom, [res]))
                                     else
                                       emitErrFlag (cx, fn hasErr =>
                                         M.If (hasErr,
                                           emitCpsRaisePendingErr (cx, kAtom),
                                           M.Return (M.App (kAtom, [res])))))
                                 end
                             | _ =>
                                 M.Return (M.App (aGlob (#cpsStamp ip), kAtom :: finalArgs))
                         in
                           case #arity ip of
                             C.AtLeast n =>
                               emitSmlList (cx, List.drop (argAtoms, n), fn restList =>
                                 callImp (List.take (argAtoms, n) @ [restList]))
                           | _ => callImp argAtoms
                         end)
                     else
                       evalNonTail (cx, env, f, fn fVal =>
                         evalNonTailList (cx, env, args, fn argAtoms =>
                           emitDynamicCall (cx, fVal, argAtoms, kAtom)))
                 | NONE =>
                     evalNonTail (cx, env, f, fn fVal =>
                       evalNonTailList (cx, env, args, fn argAtoms =>
                         emitDynamicCall (cx, fVal, argAtoms, kAtom))))
            | _ =>
                evalNonTail (cx, env, f, fn fVal =>
                  evalNonTailList (cx, env, args, fn argAtoms =>
                    emitDynamicCall (cx, fVal, argAtoms, kAtom)))
          end
    end

  (* ---- Top-level lowering ---- *)

  fun lower (opts : options, prog0 : C.program) : lowered =
    let
      val tgt = !CompilerSettings.target
      val support =
        case #support opts of
          SOME l => l
        | NONE =>
            ScmSupportAbi.loadDir ("bin/rscheme.support.layer/" ^ tgt)
            handle ScmSupportAbi.SupportError msg => raise LowerError msg

      val st = registerScmTypes ()
      val scmTy = #scmTy st
      val kTy = #kTy st

      val knownGlobalsFromProcs =
        List.map (fn (ip : imported_proc) =>
          {lib = #lib ip, slot = #slot ip, contFree = #contFree ip, total = #total ip})
          (#importedProcs opts)
      val optOpts0 = #optOptions opts
      val optOpts : O.options = {
        fixLetrec = #fixLetrec optOpts0,
        assignConv = #assignConv optOpts0,
        foldConstants = #foldConstants optOpts0,
        fuseCallWithValues = #fuseCallWithValues optOpts0,
        specializePrims = #specializePrims optOpts0,
        betaReduce = #betaReduce optOpts0,
        analyzeContFree = #analyzeContFree optOpts0,
        knownGlobals = knownGlobalsFromProcs @ #knownGlobals optOpts0
      }

      val useWholeOpt =
        (!Pass.level >= 2)
        andalso (#entry opts <> EntryLibrary)
        andalso (#foldConstants optOpts0)
        andalso (#betaReduce optOpts0)

      val optRes =
        if useWholeOpt then O.optimizeWhole (optOpts, prog0)
        else O.optimize (optOpts, prog0)
      val prog = #program optRes

      val usedGlobalKeys : StringSet.set =
        let
          val ks = ref StringSet.empty
          fun addKey (lib, slot) =
            ks := StringSet.add (!ks, globalKey (lib, slot))
          fun scanExp (e : C.core_exp) =
            case e of
              C.Lit _ => ()
            | C.Var _ => ()
            | C.Global (lib, slot) => addKey (lib, slot)
            | C.SetVar (_, r) => scanExp r
            | C.SetGlobal (lib, slot, r) => (addKey (lib, slot); scanExp r)
            | C.Lam {clauses, ...} => List.app (fn (_, _, b) => scanExp b) clauses
            | C.App (f, args, _) => (scanExp f; List.app scanExp args)
            | C.If (c, t, f) => (scanExp c; scanExp t; scanExp f)
            | C.Begin es => List.app scanExp es
            | C.Let (bs, b) => (List.app (scanExp o #2) bs; scanExp b)
            | C.LetrecStar (bs, b) => (List.app (scanExp o #2) bs; scanExp b)
            | C.PrimOp (_, args, _) => List.app scanExp args
            | C.CallCC (f, _) => scanExp f
            | C.Values es => List.app scanExp es
            | C.CallWithValues (p, c, _) => (scanExp p; scanExp c)
            | C.DynamicWind (b, t, a, _) => (scanExp b; scanExp t; scanExp a)
            | C.WithExnHandler (h, t, _) => (scanExp h; scanExp t)
            | C.Raise (ex, _) => scanExp ex
            | C.RaiseContinuable (ex, _) => scanExp ex
        in
          List.app (fn (lib, slot, _) => addKey (lib, slot)) (#globals prog);
          scanExp (#init prog);
          !ks
        end

      val usedImpGlobals =
        List.filter (fn (ig : imported_global) =>
          StringSet.member (usedGlobalKeys, globalKey (#lib ig, #slot ig)))
          (#importedGlobals opts)
      val usedImpProcs =
        List.filter (fn (ip : imported_proc) =>
          StringSet.member (usedGlobalKeys, globalKey (#lib ip, #slot ip)))
          (#importedProcs opts)

      (* Allocate stamps only for Scheme globals referenced by this unit *)
      val importReg = MB.newImportRegistry ()
      val importedGlobMap : (int * bool) StringMap.map =
        List.foldl (fn (ig : imported_global, m) =>
          let val gst = MB.registerImport (importReg, #key ig, [], scmTy, false) in
            StringMap.insert (m, globalKey (#lib ig, #slot ig), (gst, true))
          end)
          StringMap.empty usedImpGlobals

      val (schemeGlobals, ownGlobalDefs, globalExports) =
        List.foldl (fn ((lib, slot, _), (m, owned, exps)) =>
          let val gk = globalKey (lib, slot) in
            case StringMap.find (m, gk) of
              SOME _ => (m, owned, exps)
            | NONE =>
                let val gst = fresh () in
                  (StringMap.insert (m, gk, (gst, false)),
                   gst :: owned,
                   (lib, slot, gst) :: exps)
                end
          end) (importedGlobMap, [], []) (#globals prog)

      (* Build initial Mid.Val global constants *)
      val valDefs : M.def list ref = ref []

      (* Register only imported procedures referenced by this unit *)
      val importedProcs : imported_proc_entry StringMap.map =
        List.foldl (fn (ip : imported_proc, m) =>
          let
            val argParamTys =
              case #arity ip of
                C.Fixed n => List.tabulate (n, fn _ => scmTy)
              | C.AtLeast n => List.tabulate (n + 1, fn _ => scmTy)
            val cpsParamTys = kTy :: argParamTys
            val dirParamTys =
              case #arity ip of
                C.Fixed 0 => [Ty.unit]
              | _ => argParamTys
            val directOnlySameKey =
              case #directKey ip of
                SOME dk => #contFree ip andalso dk = #cpsKey ip
              | NONE => false
            val (cpsSt, dirStOpt) =
              if directOnlySameKey then
                let
                  val dk = Option.valOf (#directKey ip)
                  val dSt = MB.registerImport (importReg, dk, dirParamTys, scmTy, true)
                in
                  (dSt, SOME dSt)
                end
              else
                let
                  val cSt = MB.registerImport (importReg, #cpsKey ip, cpsParamTys, Ty.unit, true)
                  val dStOpt =
                    case #directKey ip of
                      NONE => NONE
                    | SOME dk => SOME (MB.registerImport (importReg, dk, dirParamTys, scmTy, true))
                in
                  (cSt, dStOpt)
                end
          in
            StringMap.insert (m, globalKey (#lib ip, #slot ip), {
              arity = #arity ip,
              cpsStamp = cpsSt,
              directStamp = dirStOpt,
              contFree = #contFree ip,
              total = #total ip
            })
          end) StringMap.empty usedImpProcs

      fun mkInitVal (exp : M.exp) : int =
        let val g = fresh () in
          valDefs := M.Val (g, ([], scmTy), exp) :: !valDefs;
          g
        end
      val gNil = mkInitVal (M.Return (M.Atom (M.Con0 (tagNil, scmTy))))
      val gVoid = mkInitVal (M.Return (M.Atom (M.Con0 (tagVoid, scmTy))))
      val gEof = mkInitVal (M.Return (M.Atom (M.Con0 (tagEof, scmTy))))
      val gUninit = mkInitVal (M.Return (M.Atom (M.Con0 (tagUninit, scmTy))))
      val gTrue = mkInitVal (M.Return (M.Con (tagBool, scmTy, cBool true)))
      val gFalse = mkInitVal (M.Return (M.Con (tagBool, scmTy, cBool false)))
      val gEmptyVec =
        let val g = fresh () in
          valDefs := M.Val (g, ([], vectorTy scmTy),
                            emitVector (scmTy, aGlob gVoid, [], fn v => M.Return (M.Atom v))) :: !valDefs;
          g
        end
      val gEmptyMulti = mkInitVal (M.Return (M.Con (tagMultiVal, scmTy, aGlob gEmptyVec)))
      val globalTags = ref (List.foldl (fn ((g, t), m) => IntMap.insert (m, g, t)) IntMap.empty [
        (gNil, tagNil), (gVoid, tagVoid), (gEof, tagEof), (gUninit, tagUninit),
        (gTrue, tagBool), (gFalse, tagBool), (gEmptyMulti, tagMultiVal)
      ])

      fun isClosedExp (bound : IntSet.set, e : C.core_exp) : bool =
        case e of
          C.Lit _ => true
        | C.Var v => IntSet.member (bound, v)
        | C.Global _ => true
        | C.SetVar (v, r) => IntSet.member (bound, v) andalso isClosedExp (bound, r)
        | C.SetGlobal (_, _, r) => isClosedExp (bound, r)
        | C.Lam {clauses, ...} =>
            List.all (fn (_, ps, b) =>
              isClosedExp (List.foldl (fn (p, s) => IntSet.add (s, p)) bound ps, b)) clauses
        | C.App (f, args, _) => isClosedExp (bound, f) andalso List.all (fn a => isClosedExp (bound, a)) args
        | C.If (c, t, f) => isClosedExp (bound, c) andalso isClosedExp (bound, t) andalso isClosedExp (bound, f)
        | C.Begin es => List.all (fn a => isClosedExp (bound, a)) es
        | C.Let (bs, body) =>
            List.all (fn (_, rhs) => isClosedExp (bound, rhs)) bs
            andalso isClosedExp (List.foldl (fn ((v, _), s) => IntSet.add (s, v)) bound bs, body)
        | C.LetrecStar (bs, body) =>
            let val bound' = List.foldl (fn ((v, _), s) => IntSet.add (s, v)) bound bs in
              List.all (fn (_, rhs) => isClosedExp (bound', rhs)) bs andalso isClosedExp (bound', body)
            end
        | C.PrimOp (_, args, _) => List.all (fn a => isClosedExp (bound, a)) args
        | C.CallCC (f, _) => isClosedExp (bound, f)
        | C.Values es => List.all (fn a => isClosedExp (bound, a)) es
        | C.CallWithValues (p, c, _) => isClosedExp (bound, p) andalso isClosedExp (bound, c)
        | C.DynamicWind (b, t, a, _) => isClosedExp (bound, b) andalso isClosedExp (bound, t) andalso isClosedExp (bound, a)
        | C.WithExnHandler (h, t, _) => isClosedExp (bound, h) andalso isClosedExp (bound, t)
        | C.Raise (ex, _) => isClosedExp (bound, ex)
        | C.RaiseContinuable (ex, _) => isClosedExp (bound, ex)

      (* Identify single-assignment closed top-level SetGlobal (lib, slot, Lam ...) exports
         for separate compilation metadata *)
      fun collectTopExportLams (initExp : C.core_exp) =
        let
          val setCounts = ref StringMap.empty
          fun countSets e =
            case e of
              C.SetGlobal (lib, slot, _) =>
                let val k = globalKey (lib, slot)
                    val c = getOpt (StringMap.find (!setCounts, k), 0)
                in setCounts := StringMap.insert (!setCounts, k, c + 1) end
            | C.Lam {clauses, ...} => List.app (fn (_, _, b) => countSets b) clauses
            | C.App (f, args, _) => (countSets f; List.app countSets args)
            | C.If (c, t, f) => (countSets c; countSets t; countSets f)
            | C.Begin es => List.app countSets es
            | C.Let (bs, b) => (List.app (countSets o #2) bs; countSets b)
            | C.LetrecStar (bs, b) => (List.app (countSets o #2) bs; countSets b)
            | C.PrimOp (_, args, _) => List.app countSets args
            | C.CallCC (f, _) => countSets f
            | C.Values es => List.app countSets es
            | C.CallWithValues (p, c, _) => (countSets p; countSets c)
            | C.DynamicWind (b, t, a, _) => (countSets b; countSets t; countSets a)
            | C.WithExnHandler (h, t, _) => (countSets h; countSets t)
            | C.Raise (ex, _) => countSets ex
            | C.RaiseContinuable (ex, _) => countSets ex
            | _ => ()
          val () = countSets initExp
          fun scanTop (C.Begin es, acc) = List.foldl scanTop acc es
            | scanTop (C.Let (_, body), acc) = scanTop (body, acc)
            | scanTop (C.LetrecStar (_, body), acc) = scanTop (body, acc)
            | scanTop (C.SetGlobal (lib, slot, C.Lam {id, clauses = [(ar, ps, body)], ...}), acc) =
                let val k = globalKey (lib, slot) in
                  case StringMap.find (schemeGlobals, k) of
                    SOME (_, false) =>
                      if getOpt (StringMap.find (!setCounts, k), 0) = 1
                         andalso isClosedExp (IntSet.fromList ps, body) then
                        (lib, slot, id, ar, ps, body) :: acc
                      else acc
                  | _ => acc
                end
            | scanTop (_, acc) = acc
        in
          List.rev (scanTop (initExp, []))
        end

      val topExports =
        case #entry opts of
          EntryLibrary => collectTopExportLams (#init prog)
        | _ => []

      val topExportIdMap : (C.lib_ref * int * C.arity * int list * C.core_exp) IntMap.map =
        List.foldl (fn ((lib, slot, id, ar, ps, body), m) =>
          IntMap.insert (m, id, (lib, slot, ar, ps, body))) IntMap.empty topExports

      (* Build lamTable with Mid stamps per clause *)
      val lamTable : lam_lowering IntMap.map =
        IntMap.mapi (fn (lamId, info : O.lam_info) =>
          let
            val isGlob = IntMap.member (topExportIdMap, lamId)
            val clEntries =
              List.map (fn (ar, ps) =>
                if isGlob then
                  {arity = ar, params = ps,
                   dirStamp = if #canDirect info then SOME (fresh ()) else NONE,
                   cpsStamp = SOME (fresh ())}
                else if #canDirect info then
                  {arity = ar, params = ps, dirStamp = SOME (fresh ()), cpsStamp = NONE}
                else
                  {arity = ar, params = ps, dirStamp = NONE, cpsStamp = SOME (fresh ())}
              ) (#clauses info)
            val twin =
              if isSome (#results info) andalso #canDirect info andalso not isGlob then SOME (fresh ())
              else NONE
          in
            {info = info, clauses = clEntries, procCell = NONE, isGlobal = isGlob, twin = twin}
          end
        ) (#lamInfo optRes)

      val joinRecEnabled =
        !joinRecLoops andalso not (
          case OS.Process.getEnv "RSCHEME_NO_JOINREC" of
            SOME "1" => true
          | SOME "true" => true
          | _ => false)

      val cx : ctx = {
        st = st,
        support = support,
        importReg = importReg,
        valDefs = valDefs,
        symCache = ref StringMap.empty,
        strCache = ref StringMap.empty,
        globalTags = globalTags,
        gNil = gNil,
        gVoid = gVoid,
        gEof = gEof,
        gUninit = gUninit,
        gTrue = gTrue,
        gFalse = gFalse,
        gEmptyVec = gEmptyVec,
        gEmptyMulti = gEmptyMulti,
        schemeGlobals = schemeGlobals,
        importedProcs = importedProcs,
        optRes = optRes,
        lamTable = lamTable,
        topFuns = ref [],
        errRef = ref NONE,
        mvCountRef = ref NONE,
        mvBufRef = ref NONE,
        activeLoop = NONE,
        joinRecDepth = if joinRecEnabled then 0 else 99,
        funEpochRef = ref 0,
        bail = fn () => M.Return (M.Atom (aGlob gVoid))
      }

      (* Emit top-level Mid.Funs for exported closed library procedures *)
      val (topFunDefs, midExports, midProcExports) =
        List.foldr (fn ((lib, slot, id, ar, ps, body), (defsAcc, expsAcc, pExpsAcc)) =>
          let
            val ll = Option.valOf (IntMap.find (lamTable, id))
            val info = #info ll
            val ce = hd (#clauses ll)
            val gk = globalKey (lib, slot)
            val cpsName = "scm$proc_cps$" ^ gk
            val cSt = Option.valOf (#cpsStamp ce)
            val dStOpt = #dirStamp ce
            val (dirNameOpt, exps') =
              case dStOpt of
                SOME dSt =>
                  let val dn = "scm$proc_dir$" ^ gk in
                    (SOME dn, (cSt, cpsName) :: (dSt, dn) :: expsAcc)
                  end
              | NONE => (NONE, (cSt, cpsName) :: expsAcc)
            val pExp : {lib : C.lib_ref, slot : int, cpsName : string, directName : string option,
                        arity : C.arity, contFree : bool, total : bool} = {
              lib = lib,
              slot = slot,
              cpsName = cpsName,
              directName = dirNameOpt,
              arity = ar,
              contFree = #contFree info,
              total = #total info
            }
            val ps' = List.map (fn p => (p, fresh ())) ps
            val env' = List.foldl (fn ((p, mp), m) => bindVar (m, p, VBAtom (aVar mp))) emptyEnv ps'
            val baseLabel = case #name info of SOME nm => nm | NONE => "exp" ^ Int.toString id
            val place = MidBuilder.placeAt (#span info)
            val funDefs =
              case dStOpt of
                SOME dSt =>
                  let
                    val midDirParams =
                      case (ar, ps') of
                        (C.Fixed 0, []) => [(fresh (), Ty.unit)]
                      | _ => List.map (fn (_, mp) => (mp, scmTy)) ps'
                    val dirBody =
                      withNewFunEpoch (cx, fn () =>
                        buildDirectBody (cx, env', id, SOME (lib, slot), aGlob dSt, ar, ps', body))
                    val dirDef : M.fundef = {
                      name = dSt, label = SOME (baseLabel ^ "$d0"), place = place,
                      tyvars = [], params = midDirParams, result = scmTy, body = dirBody
                    }
                    val kVar = fresh ()
                    val cpsArgPs = List.map (fn (_, mp) => (fresh (), scmTy)) ps'
                    val dCallArgs =
                      case (ar, cpsArgPs) of
                        (C.Fixed 0, []) => [M.Unit]
                      | _ => List.map (fn (v, _) => aVar v) cpsArgPs
                    val cpsBody =
                      withNewFunEpoch (cx, fn () =>
                        let1 (scmTy, M.App (aGlob dSt, dCallArgs), fn res =>
                          if #total info then M.Return (M.App (aVar kVar, [res]))
                          else
                            emitErrFlag (cx, fn hasErr =>
                              M.If (hasErr,
                                emitCpsRaisePendingErr (cx, aVar kVar),
                                M.Return (M.App (aVar kVar, [res]))))))
                    val cpsDef : M.fundef = {
                      name = cSt, label = SOME (baseLabel ^ "$c0"), place = place,
                      tyvars = [], params = (kVar, kTy) :: cpsArgPs, result = Ty.unit, body = cpsBody
                    }
                  in
                    [dirDef, cpsDef]
                  end
              | NONE =>
                  let
                    val kVar = fresh ()
                    val midParams = (kVar, kTy) :: List.map (fn (_, mp) => (mp, scmTy)) ps'
                    val cpsBody = withNewFunEpoch (cx, fn () => lowerCps (cx, env', body, aVar kVar))
                  in
                    [{name = cSt, label = SOME (baseLabel ^ "$c0"), place = place,
                      tyvars = [], params = midParams, result = Ty.unit, body = cpsBody}]
                  end
          in
            (funDefs @ defsAcc, exps', pExp :: pExpsAcc)
          end
        ) ([], [], []) topExports

      (* Emit entry body in Mid.Do *)
      val doBindGlobals = List.map (fn g => (g, ([], scmTy))) (List.rev ownGlobalDefs)

      fun initOwnGlobals (bodyExp : M.exp) : M.exp =
        List.foldl (fn (g, acc) =>
          letU (M.SetGlobal (g, aGlob gUninit), acc))
          bodyExp ownGlobalDefs

      fun wrapRtInit (bodyExp : M.exp) : M.exp =
        if #initRuntime opts then
          letU (M.App (aGlob (rtInit cx), [M.Unit]), bodyExp)
        else bodyExp

      fun finishWithResult (res : M.atom) : M.exp =
        case #entry opts of
          EntryRun =>
            letU (M.App (aGlob (rtFlushPorts cx), [M.Unit]), M.Return (M.Atom M.Unit))
        | EntryLibrary => M.Return (M.Atom M.Unit)
        | EntryPrint =>
            M.Case (res, [
              (tagVoid,
               letU (M.App (aGlob (rtFlushPorts cx), [M.Unit]), M.Return (M.Atom M.Unit)))
            ], SOME (
              letU (M.App (aGlob (rtWriteVal cx), [res]),
                letU (M.App (aGlob (rtFlushPorts cx), [M.Unit]),
                  M.Return (M.Atom M.Unit)))))

      val kTopFun = fresh ()
      val kTopArg = fresh ()
      val kTopDef : M.fundef = {
        name = kTopFun,
        label = SOME "scm$top_k", place = NONE,
        tyvars = [],
        params = [(kTopArg, scmTy)],
        result = Ty.unit,
        body = finishWithResult (aVar kTopArg)
      }

      val entryBody =
        if #progContFree optRes then
          runDirectInUnit (cx, emptyEnv, #init prog, aVar kTopFun, #progTotal optRes, finishWithResult)
        else
          lowerCps (cx, emptyEnv, #init prog, aVar kTopFun)

      val midProg : M.program =
        if null topFunDefs then
          let
            val doExp =
              wrapRtInit (
                initOwnGlobals (
                  M.Fun (kTopDef :: !(#topFuns cx), entryBody)))
          in
            List.rev (!(#valDefs cx)) @ [M.Do (doBindGlobals, doExp)]
          end
        else
          let
            val doInitExp =
              wrapRtInit (
                initOwnGlobals (M.Return (M.Atom M.Unit)))
            val doEntryExp = M.Fun (kTopDef :: !(#topFuns cx), entryBody)
          in
            List.rev (!(#valDefs cx)) @
            [M.Do (doBindGlobals, doInitExp),
             M.Funs topFunDefs,
             M.Do ([], doEntryExp)]
          end
    in
      {
        mid = midProg,
        imports = MB.importEntries importReg,
        exports = midExports,
        procExports = midProcExports,
        globalExports = List.rev globalExports,
        evalReachable = #evalReachable optRes,
        scmTypes = st
      }
    end

  (* Separate compilation into Link.unitCode, supporting both procedure and
     global exports across Scheme units. *)
  fun compileUnit ({identity, lower = opts} : unit_options, prog0 : C.program) =
    let
      (* taken apart, so that nothing here keeps the unit's Mid while its
         passes make it anew *)
      val {mid, imports, exports, procExports, globalExports, evalReachable, ...} = lower (opts, prog0)
      val allExports =
        exports @
        List.map (fn (lib, slot, st) => (st, "scm$glob$" ^ globalKey (lib, slot)))
          globalExports
      val u = MB.compileMidUnit {
        identity = identity,
        mid = mid,
        imports = imports,
        exports = allExports,
        onError = LowerError
      }
      val gExports : exported_global list =
        List.map (fn (lib, slot, _) =>
          {lib = lib, slot = slot, key = {unit = identity, number = exportNumber ("scm$glob$" ^ globalKey (lib, slot))}})
          globalExports
      val pExports : exported_proc list =
        List.map (fn pe =>
          {lib = #lib pe,
           slot = #slot pe,
           cpsKey = {unit = identity, number = exportNumber (#cpsName pe)},
           directKey = Option.map (fn dn => {unit = identity, number = exportNumber dn}) (#directName pe),
           arity = #arity pe,
           contFree = #contFree pe,
           total = #total pe})
          procExports
    in
      {unit = u, procs = pExports, globals = gExports, evalReachable = evalReachable}
    end

  fun compileAndLinkWhole (opts : options, prog : C.program, outPath : string) : unit =
    let
      val tgt = !CompilerSettings.target
      val support =
        case #support opts of
          SOME l => l
        | NONE =>
            ScmSupportAbi.loadDir ("bin/rscheme.support.layer/" ^ tgt)
            handle ScmSupportAbi.SupportError msg => raise LowerError msg
      val optsWithSup : options = {
        support = SOME support,
        evalSupport = #evalSupport opts,
        optOptions = #optOptions opts,
        importedProcs = #importedProcs opts,
        importedGlobals = #importedGlobals opts,
        entry = #entry opts,
        initRuntime = #initRuntime opts
      }
      val {unit, evalReachable, ...} = compileUnit ({identity = "scm_main", lower = optsWithSup}, prog)
      val evalUnits =
        if not evalReachable then []
        else
          case #evalSupport opts of
            SOME el => ScmSupportAbi.units el
          | NONE =>
              let val evalDir = "bin/rscheme.eval.layer/" ^ tgt in
                if OS.FileSys.access (evalDir ^ "/units", []) then
                  ScmSupportAbi.units (ScmSupportAbi.loadDir evalDir)
                else
                  raise LowerError ("program references eval/load but eval support layer not found at " ^ evalDir)
              end
    in
      ScmSupportAbi.linkWithSupport {
        supportUnits = ScmSupportAbi.units support,
        evalUnits = evalUnits,
        schemeUnits = [unit],
        target = tgt,
        out = outPath
      }
    end
end

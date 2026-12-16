(* Direct ScmCore to Rune Mid.program lowering (scm_to_mid_sig.sml).

   Implements: SCM_TO_MID *)
structure ScmToMid :> SCM_TO_MID =
struct
  structure C = ScmCore
  structure O = ScmOpt
  structure M = Mid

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

  val realTy : Ty.ty = Ty.con (#stamp Types.realTycon, #name Types.realTycon, [])
  val intinfTy : Ty.ty = Ty.con (#stamp Types.intinfTycon, #name Types.intinfTycon, [])
  val bytesTy : Ty.ty = Ty.con (#stamp Types.bytearrayTycon, #name Types.bytearrayTycon, [])
  fun arrayTy t = Ty.con (#stamp Types.arrayTycon, #name Types.arrayTycon, [t])
  fun vectorTy t = Ty.con (#stamp Types.vectorTycon, #name Types.vectorTycon, [t])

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

  (* Safe integer bounds for inline Fix fast paths *)
  val fixMin : IntInf.int = IntInf.~ (IntInf.pow (IntInf.fromInt 2, 62))
  val fixMax : IntInf.int = IntInf.- (IntInf.pow (IntInf.fromInt 2, 62), IntInf.fromInt 1)
  val addSafeMin : IntInf.int = IntInf.~ (IntInf.pow (IntInf.fromInt 2, 61))
  val addSafeMax : IntInf.int = IntInf.- (IntInf.pow (IntInf.fromInt 2, 61), IntInf.fromInt 1)
  val mulSafeMin : IntInf.int = IntInf.~ (IntInf.pow (IntInf.fromInt 2, 30))
  val mulSafeMax : IntInf.int = IntInf.- (IntInf.pow (IntInf.fromInt 2, 30), IntInf.fromInt 1)

  fun fitsFixnum (z : IntInf.int) : bool =
    IntInf.>= (z, fixMin) andalso IntInf.<= (z, fixMax)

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

  fun exportNumber (name : string) : int =
    65536 + valOf (StringCvt.scanString (Int.scan StringCvt.HEX) (String.substring (Pickle.hash name, 0, 6)))

  (* ---- Small Mid AST builder helpers ---- *)

  fun fresh () : int = Stamp.fresh ()
  fun aVar v = M.Var (v, [])
  fun aGlob g = M.Global (g, [])
  fun cInt (n : int) = M.Const (Literal.CInt (IntInf.fromInt n), Ty.int)
  fun cIntInf (z : IntInf.int) = M.Const (Literal.CInt z, Ty.int)
  fun cBool (b : bool) = M.Con0 (if b then 1 else 0, Ty.bool)
  fun cStr (s : string) = M.Const (Literal.CString s, Ty.string)

  fun let1 (ty : Ty.ty, r : M.rhs, k : M.atom -> M.exp) : M.exp =
    let val v = fresh () in M.Let (v, ([], ty), r, k (aVar v)) end
  fun withBool (b : bool, k : M.atom -> M.exp) : M.exp = k (cBool b)

  fun letU (r : M.rhs, b : M.exp) : M.exp =
    M.Let (fresh (), ([], Ty.unit), r, b)

  fun prim1 (name, t1, res, a) = M.Prim (name, Ty.arrow (t1, res), [a])
  fun prim2 (name, t1, t2, res, a, b) = M.Prim (name, Ty.arrow (Ty.tuple [t1, t2], res), [a, b])
  fun prim3 (name, t1, t2, t3, res, a, b, c) = M.Prim (name, Ty.arrow (Ty.tuple [t1, t2, t3], res), [a, b, c])
  fun prim5 (name, t1, t2, t3, t4, t5, res, a, b, c, d, e) =
    M.Prim (name, Ty.arrow (Ty.tuple [t1, t2, t3, t4, t5], res), [a, b, c, d, e])

  fun mkConN (tag, dtTy, elemTys, elems, k) =
    let1 (Ty.tuple elemTys, M.Tuple elems, fn tup =>
      let1 (dtTy, M.Con (tag, dtTy, tup), k))

  fun emitVector (elemTy : Ty.ty, defaultAtom : M.atom, elems : M.atom list, k : M.atom -> M.exp) : M.exp =
    let val n = List.length elems in
      let1 (arrayTy elemTy, prim2 ("array_new", Ty.int, elemTy, arrayTy elemTy, cInt n, defaultAtom), fn arr =>
        let
          fun fill (_, []) =
                let1 (vectorTy elemTy, prim1 ("array_to_vector", arrayTy elemTy, vectorTy elemTy, arr), k)
            | fill (i, a :: rest) =
                letU (prim3 ("array_update", arrayTy elemTy, Ty.int, elemTy, Ty.unit, arr, cInt i, a),
                      fill (i + 1, rest))
        in
          fill (0, elems)
        end)
    end

  val smallMin : IntInf.int = IntInf.fromInt ~1073741824
  val smallMax : IntInf.int = IntInf.fromInt 1073741823
  val base30 : IntInf.int = IntInf.fromInt 1073741824

  fun emitIntInf (z : IntInf.int, k : M.atom -> M.exp) : M.exp =
    if IntInf.>= (z, smallMin) andalso IntInf.<= (z, smallMax) then
      let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, cIntInf z), k)
    else if IntInf.< (z, IntInf.fromInt 0) then
      emitIntInf (IntInf.~ z, fn pos =>
        let1 (intinfTy, prim1 ("intinf_neg", intinfTy, intinfTy, pos), k))
    else
      let
        val q = IntInf.quot (z, base30)
        val r = IntInf.rem (z, base30)
      in
        emitIntInf (q, fn qv =>
          let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, cIntInf base30), fn bv =>
            let1 (intinfTy, prim2 ("intinf_mul", intinfTy, intinfTy, intinfTy, qv, bv), fn prod =>
              if r = IntInf.fromInt 0 then k prod
              else
                let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, cIntInf r), fn rv =>
                  let1 (intinfTy, prim2 ("intinf_add", intinfTy, intinfTy, intinfTy, prod, rv), k)))))
      end

  fun formatFiniteReal (r : real) : string =
    let
      val raw = Real.fmt (StringCvt.GEN (SOME 17)) r
      val cleaned =
        String.translate (fn #"-" => "~" | #"+" => "" | c => String.str c) raw
      val hasDotOrExp =
        CharVector.exists (fn c => c = #"." orelse c = #"E" orelse c = #"e") cleaned
    in
      if hasDotOrExp then cleaned else cleaned ^ ".0"
    end

  fun emitReal (r : real, k : M.atom -> M.exp) : M.exp =
    if Real.isNan r then
      let1 (realTy, prim2 ("real_div", realTy, realTy, realTy,
                           M.Const (Literal.CReal "0.0", realTy),
                           M.Const (Literal.CReal "0.0", realTy)), k)
    else if not (Real.isFinite r) then
      let val num = if Real.> (r, 0.0) then "1.0" else "~1.0" in
        let1 (realTy, prim2 ("real_div", realTy, realTy, realTy,
                             M.Const (Literal.CReal num, realTy),
                             M.Const (Literal.CReal "0.0", realTy)), k)
      end
    else if Real.== (r, 0.0) then
      let val s = if Real.signBit r then "~0.0" else "0.0" in
        k (M.Const (Literal.CReal s, realTy))
      end
    else
      k (M.Const (Literal.CReal (formatFiniteReal r), realTy))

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

  type ctx = {
    st : scm_types,
    support : ScmSupportAbi.layer,
    imports : (int * Link.key * M.scheme * bool) list ref,
    importByKey : int StringMap.map ref,
    supportSyms : int StringMap.map ref,
    valDefs : M.def list ref,
    symCache : int StringMap.map ref,
    strCache : int StringMap.map ref,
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
    errRef : int option ref,  (* the global holding the support layer's `errFlag` cell *)
    bail : unit -> M.exp      (* what direct code does on an error: return a value of the function's type *)
  }

  (* `withBail (cx, b)` is `cx` for the body of a function that bails out by `b` *)
  fun withBail (cx : ctx, b : unit -> M.exp) : ctx =
    {st = #st cx, support = #support cx, imports = #imports cx, importByKey = #importByKey cx,
     supportSyms = #supportSyms cx, valDefs = #valDefs cx, symCache = #symCache cx,
     strCache = #strCache cx, gNil = #gNil cx, gVoid = #gVoid cx, gEof = #gEof cx,
     gUninit = #gUninit cx, gTrue = #gTrue cx, gFalse = #gFalse cx, gEmptyVec = #gEmptyVec cx,
     gEmptyMulti = #gEmptyMulti cx, schemeGlobals = #schemeGlobals cx,
     importedProcs = #importedProcs cx, optRes = #optRes cx, lamTable = #lamTable cx,
     topFuns = #topFuns cx, errRef = #errRef cx, bail = b}

  (* The bail of a function that returns a Scheme value *)
  fun valueBail (cx : ctx) () : M.exp = M.Return (M.Atom (aGlob (#gVoid cx)))

  (* The tuple of `n` values a twin or a fused producer gives back *)
  fun resultsTy (cx : ctx, n : int) : Ty.ty = Ty.tuple (List.tabulate (n, fn _ => #scmTy (#st cx)))

  fun keyStr ({unit, number} : Link.key) : string =
    unit ^ "\000" ^ Int.toString number

  fun registerImport (cx : ctx, key : Link.key, paramTys : Ty.ty list, resTy : Ty.ty, isFun : bool) : int =
    let
      val ks = keyStr key
    in
      case StringMap.find (!(#importByKey cx), ks) of
        SOME st => st
      | NONE =>
          let
            val st = fresh ()
            val ty =
              case paramTys of
                [] => resTy
              | [t1] => Ty.arrow (t1, resTy)
              | ts => List.foldr Ty.arrow resTy ts
            val sc : M.scheme = ([], ty)
          in
            #importByKey cx := StringMap.insert (!(#importByKey cx), ks, st);
            #imports cx := (st, key, sc, isFun) :: !(#imports cx);
            st
          end
    end

  fun supportSym (cx : ctx, name : string, argTy : Ty.ty, resTy : Ty.ty) : int =
    case StringMap.find (!(#supportSyms cx), name) of
      SOME st => st
    | NONE =>
        (case ScmSupportAbi.find (#support cx, name) of
           SOME s =>
             let val st = registerImport (cx, #key s, [argTy], resTy, not O.midBaseline) in
               #supportSyms cx := StringMap.insert (!(#supportSyms cx), name, st);
               st
             end
         | NONE => raise LowerError ("missing support symbol: " ^ name))

  fun rtInit (cx : ctx) = supportSym (cx, "ScmSupport.rt_init", Ty.unit, Ty.unit)
  fun rtErrFlag (cx : ctx) = supportSym (cx, "ScmSupport.rt_err_flag", Ty.unit, Ty.bool)
  fun rtErrFlagRef (cx : ctx) = supportSym (cx, "ScmSupport.rt_err_flag_ref", Ty.unit, Ty.refTy Ty.bool)
  fun rtErrVal (cx : ctx) = supportSym (cx, "ScmSupport.rt_err_val", Ty.unit, #scmTy (#st cx))
  fun rtClearErr (cx : ctx) = supportSym (cx, "ScmSupport.rt_clear_err", Ty.unit, Ty.unit)
  fun rtRaiseErr (cx : ctx) = supportSym (cx, "ScmSupport.rt_raise_err", Ty.string, Ty.unit)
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
    if O.midBaseline then
      let1 (Ty.bool, M.App (aGlob (rtErrFlag cx), [M.Unit]), k)
    else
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

  fun internSymAtom (cx : ctx, s : string) : M.atom =
    case StringMap.find (!(#symCache cx), s) of
      SOME g => aGlob g
    | NONE =>
        let
          val fnSym = rtInternSym cx
          val g = addValDef (cx, #scmTy (#st cx), M.Return (M.App (aGlob fnSym, [cStr s])))
        in
          #symCache cx := StringMap.insert (!(#symCache cx), s, g);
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
    | _ => aGlob (addValDef (cx, #scmTy (#st cx), buildConstExp (cx, d)))

  fun emitLit (cx : ctx, d : C.const_datum, cont : M.atom -> M.exp) : M.exp =
    let val scmTy = #scmTy (#st cx) in
      case d of
        C.CNull => cont (aGlob (#gNil cx))
      | C.CBool true => cont (aGlob (#gTrue cx))
      | C.CBool false => cont (aGlob (#gFalse cx))
      | C.CVoid => cont (aGlob (#gVoid cx))
      | C.CEof => cont (aGlob (#gEof cx))
      | C.CChar c => let1 (scmTy, M.Con (tagChar, scmTy, cInt c), cont)
      | C.CInt z =>
          if fitsFixnum z then
            let1 (scmTy, M.Con (tagFix, scmTy, cIntInf z), cont)
          else
            cont (hoistConstAtom (cx, d))
      | _ => cont (hoistConstAtom (cx, d))
    end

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
        label = SOME "kproc",
        tyvars = [],
        params = [(tup, tupTy)],
        result = Ty.unit,
        body = let1 (scmTy, M.Select (1, aVar tup), fBody)
      }],
      let1 (procTy, M.Con (tagProc1, procTy, aVar f), fn pv =>
        let1 (scmTy, M.Con (tagProc, scmTy, pv), cont)))
    end

  fun isTruthyJoin (cx : ctx, v : M.atom, tBranch : unit -> M.exp, fBranch : unit -> M.exp) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      val jTrue = fresh ()
    in
      M.Join (jTrue, [], tBranch (),
        M.Case (v, [
          (tagBool,
           let1 (Ty.bool, M.Decon (tagBool, scmTy, v), fn b =>
             M.If (b, M.Jump (jTrue, []), fBranch ())))
        ], SOME (M.Jump (jTrue, []))))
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
        label = SOME "rest_list",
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
      fun callViaSupport (fnG : int, vecElems : M.atom list, isBool : bool) =
        emitVector (scmTy, aGlob (#gVoid cx), vecElems, fn vec =>
          let
            fun handleRes resAtom =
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

  (* ---- Inline fast paths for core Scheme PrimOps ---- *)

  fun emitPrimOp (cx : ctx, modeIsCps : M.atom option, nm : string,
                  args : M.atom list, cont : M.atom -> M.exp) : M.exp =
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
          M.Join (j, [(rv, scmTy)], cont (aVar rv),
            mkBody (fn a => M.Jump (j, [a])))
        end

      fun emitTagPred (tags : int list, a : M.atom) =
        withJoin (fn j =>
          M.Case (a, List.map (fn t => (t, j (aGlob (#gTrue cx)))) tags,
                  SOME (j (aGlob (#gFalse cx)))))

      (* The `Flo` fast path (mid-proposals M7): two flonums go to the real
         primitive of the fixnum one, inline; an `fx` operation takes fixnums
         only, and a mix of the two goes to the slow path *)
      val floFast = not O.midBaseline andalso not (String.isPrefix "fx" nm)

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
              M.Case (b, [
                (tagFlo, let1 (realTy, M.Decon (tagFlo, scmTy, b), fn br => k (ar, br)))
              ], SOME (slow ()))))]
        else []

      fun emitFixArith2 (opName : string, a : M.atom, b : M.atom, lo : IntInf.int, hi : IntInf.int) =
        withJoin (fn j =>
          let
            fun slow () = emitPrimSlowCall (cx, modeIsCps, nm, [a, b], j)
            fun inRange (x : M.atom, k : unit -> M.exp) =
              let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, x, cIntInf lo), fn ok1 =>
                M.If (ok1,
                  let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, x, cIntInf hi), fn ok2 =>
                    M.If (ok2, k (), slow ())),
                  slow ()))
          in
            M.Case (a,
              (tagFix,
               let1 (Ty.int, M.Decon (tagFix, scmTy, a), fn ai =>
                 M.Case (b, [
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

      fun emitFixCmp2 (cmpOp : string, a : M.atom, b : M.atom) =
        withJoin (fn j =>
          let fun slow () = emitPrimSlowCall (cx, modeIsCps, nm, [a, b], j) in
            M.Case (a,
              (tagFix,
               let1 (Ty.int, M.Decon (tagFix, scmTy, a), fn ai =>
                 M.Case (b, [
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
    in
      case (nm, args) of
        ("$uninit", []) => cont (aGlob (#gUninit cx))
      | ("void", []) => cont (aGlob (#gVoid cx))
      | ("eof-object", []) => cont (aGlob (#gEof cx))
      | ("$box", [v]) =>
          let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, v), fn r =>
            let1 (scmTy, M.Con (tagBox, scmTy, r), cont))
      | ("box", [v]) =>
          let1 (refScmTy, prim1 ("ref_new", scmTy, refScmTy, v), fn r =>
            let1 (scmTy, M.Con (tagBox, scmTy, r), cont))
      | ("$box-ref", [v]) =>
          withJoin (fn j =>
            M.Case (v, [
              (tagBox,
               let1 (refScmTy, M.Decon (tagBox, scmTy, v), fn r =>
                 let1 (scmTy, prim1 ("ref_get", refScmTy, scmTy, r), j)))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, nm, [v], j))))
      | ("unbox", [v]) =>
          withJoin (fn j =>
            M.Case (v, [
              (tagBox,
               let1 (refScmTy, M.Decon (tagBox, scmTy, v), fn r =>
                 let1 (scmTy, prim1 ("ref_get", refScmTy, scmTy, r), j)))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, nm, [v], j))))
      | ("$box-set!", [b, v]) =>
          withJoin (fn j =>
            M.Case (b, [
              (tagBox,
               let1 (refScmTy, M.Decon (tagBox, scmTy, b), fn r =>
                 letU (prim2 ("ref_set", refScmTy, scmTy, Ty.unit, r, v),
                   j (aGlob (#gVoid cx)))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, nm, [b, v], j))))
      | ("set-box!", [b, v]) =>
          withJoin (fn j =>
            M.Case (b, [
              (tagBox,
               let1 (refScmTy, M.Decon (tagBox, scmTy, b), fn r =>
                 letU (prim2 ("ref_set", refScmTy, scmTy, Ty.unit, r, v),
                   j (aGlob (#gVoid cx)))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, nm, [b, v], j))))
      | ("$check-init", [v, sym]) =>
          withJoin (fn j =>
            M.Case (v, [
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
          withJoin (fn j =>
            M.Case (v, [
              (tagBool,
               let1 (Ty.bool, M.Decon (tagBool, scmTy, v), fn b =>
                 M.If (b, j (aGlob (#gFalse cx)), j (aGlob (#gTrue cx)))))
            ], SOME (j (aGlob (#gFalse cx)))))
      | ("cons", [a, b]) => emitCons (cx, a, b, cont)
      | ("car", [p]) =>
          withJoin (fn j =>
            M.Case (p, [
              (tagPair,
               let1 (Ty.tuple [refScmTy, refScmTy, Ty.bool], M.Decon (tagPair, scmTy, p), fn tup =>
                 let1 (refScmTy, M.Select (0, tup), fn ra =>
                   let1 (scmTy, prim1 ("ref_get", refScmTy, scmTy, ra), j))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "car", [p], j))))
      | ("cdr", [p]) =>
          withJoin (fn j =>
            M.Case (p, [
              (tagPair,
               let1 (Ty.tuple [refScmTy, refScmTy, Ty.bool], M.Decon (tagPair, scmTy, p), fn tup =>
                 let1 (refScmTy, M.Select (1, tup), fn rd =>
                   let1 (scmTy, prim1 ("ref_get", refScmTy, scmTy, rd), j))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "cdr", [p], j))))
      | ("set-car!", [p, v]) =>
          withJoin (fn j =>
            let fun slow () = emitPrimSlowCall (cx, modeIsCps, "set-car!", [p, v], j) in
              M.Case (p, [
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
          withJoin (fn j =>
            let fun slow () = emitPrimSlowCall (cx, modeIsCps, "set-cdr!", [p, v], j) in
              M.Case (p, [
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
      | ("list", xs) => emitSmlList (cx, xs, cont)
      | ("vector", xs) =>
          let val n = List.length xs in
            let1 (arrScmTy, prim2 ("array_new", Ty.int, scmTy, arrScmTy, cInt n, aGlob (#gVoid cx)), fn arr =>
              let
                fun fill (_, []) =
                      withBool (true, fn bTrue =>
                        mkConN (tagVec, scmTy, [arrScmTy, Ty.bool], [arr, bTrue], cont))
                  | fill (i, a :: rest) =
                      letU (prim3 ("array_update", arrScmTy, Ty.int, scmTy, Ty.unit, arr, cInt i, a),
                            fill (i + 1, rest))
              in
                fill (0, xs)
              end)
          end
      | ("vector-length", [v]) =>
          withJoin (fn j =>
            M.Case (v, [
              (tagVec,
               let1 (Ty.tuple [arrScmTy, Ty.bool], M.Decon (tagVec, scmTy, v), fn tup =>
                 let1 (arrScmTy, M.Select (0, tup), fn arr =>
                   let1 (Ty.int, prim1 ("array_length", arrScmTy, Ty.int, arr), fn len =>
                     let1 (scmTy, M.Con (tagFix, scmTy, len), j)))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "vector-length", [v], j))))
      | ("vector-ref", [v, idx]) =>
          withJoin (fn j =>
            let fun slow () = emitPrimSlowCall (cx, modeIsCps, "vector-ref", [v, idx], j) in
              M.Case (v, [
                (tagVec,
                 let1 (Ty.tuple [arrScmTy, Ty.bool], M.Decon (tagVec, scmTy, v), fn tup =>
                   let1 (arrScmTy, M.Select (0, tup), fn arr =>
                     M.Case (idx, [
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
          withJoin (fn j =>
            M.Case (bv, [
              (tagBytevec,
               let1 (Ty.tuple [bytesTy, Ty.bool], M.Decon (tagBytevec, scmTy, bv), fn tup =>
                 let1 (bytesTy, M.Select (0, tup), fn arr =>
                   let1 (Ty.int, prim1 ("bytes_length", bytesTy, Ty.int, arr), fn len =>
                     let1 (scmTy, M.Con (tagFix, scmTy, len), j)))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "bytevector-length", [bv], j))))
      | ("bytevector-u8-ref", [bv, idx]) =>
          withJoin (fn j =>
            let fun slow () = emitPrimSlowCall (cx, modeIsCps, "bytevector-u8-ref", [bv, idx], j) in
              M.Case (bv, [
                (tagBytevec,
                 let1 (Ty.tuple [bytesTy, Ty.bool], M.Decon (tagBytevec, scmTy, bv), fn tup =>
                   let1 (bytesTy, M.Select (0, tup), fn arr =>
                     M.Case (idx, [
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
          withJoin (fn j =>
            M.Case (s, [
              (tagStr,
               let1 (Ty.tuple [arrIntTy, Ty.bool], M.Decon (tagStr, scmTy, s), fn tup =>
                 let1 (arrIntTy, M.Select (0, tup), fn arr =>
                   let1 (Ty.int, prim1 ("array_length", arrIntTy, Ty.int, arr), fn len =>
                     let1 (scmTy, M.Con (tagFix, scmTy, len), j)))))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "string-length", [s], j))))
      | ("char->integer", [c]) =>
          withJoin (fn j =>
            M.Case (c, [
              (tagChar,
               let1 (Ty.int, M.Decon (tagChar, scmTy, c), fn ci =>
                 let1 (scmTy, M.Con (tagFix, scmTy, ci), j)))
            ], SOME (emitPrimSlowCall (cx, modeIsCps, "char->integer", [c], j))))
      | ("eq?", [a, b]) =>
          withJoin (fn j =>
            let1 (Ty.bool, prim2 ("ptr_eq", scmTy, scmTy, Ty.bool, a, b), fn same =>
              M.If (same, j (aGlob (#gTrue cx)),
                M.Case (a, [
                  (tagFix,
                   M.Case (b, [
                     (tagFix,
                      let1 (Ty.int, M.Decon (tagFix, scmTy, a), fn ai =>
                        let1 (Ty.int, M.Decon (tagFix, scmTy, b), fn bi =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ai, bi), fn eq =>
                            M.If (eq, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))
                   ], SOME (j (aGlob (#gFalse cx))))),
                  (tagBool,
                   M.Case (b, [
                     (tagBool,
                      let1 (Ty.bool, M.Decon (tagBool, scmTy, a), fn ab =>
                        let1 (Ty.bool, M.Decon (tagBool, scmTy, b), fn bb =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.bool, Ty.bool, Ty.bool, ab, bb), fn eq =>
                            M.If (eq, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))
                   ], SOME (j (aGlob (#gFalse cx))))),
                  (tagChar,
                   M.Case (b, [
                     (tagChar,
                      let1 (Ty.int, M.Decon (tagChar, scmTy, a), fn ac =>
                        let1 (Ty.int, M.Decon (tagChar, scmTy, b), fn bc =>
                          let1 (Ty.bool, prim2 ("imm_eq", Ty.int, Ty.int, Ty.bool, ac, bc), fn eq =>
                            M.If (eq, j (aGlob (#gTrue cx)), j (aGlob (#gFalse cx)))))))
                   ], SOME (j (aGlob (#gFalse cx))))),
                  (tagSym,
                   M.Case (b, [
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
      | ("+", [a, b]) => emitFixArith2 ("int_add", a, b, addSafeMin, addSafeMax)
      | ("-", [a, b]) => emitFixArith2 ("int_sub", a, b, addSafeMin, addSafeMax)
      | ("*", [a, b]) => emitFixArith2 ("int_mul", a, b, mulSafeMin, mulSafeMax)
      | ("fx+", [a, b]) => emitFixArith2 ("int_add", a, b, addSafeMin, addSafeMax)
      | ("fx-", [a, b]) => emitFixArith2 ("int_sub", a, b, addSafeMin, addSafeMax)
      | ("fx*", [a, b]) => emitFixArith2 ("int_mul", a, b, mulSafeMin, mulSafeMax)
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
      | _ => emitPrimSlowCall (cx, modeIsCps, nm, args, cont)
    end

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
        if argc = 1 then
          emitVector (scmTy, aGlob (#gVoid cx), [fVal, List.hd args], fn vec =>
            M.Return (M.App (aGlob (rtInvokeCont cx), [vec])))
        else
          emitVector (scmTy, aGlob (#gVoid cx), args, fn mvVec =>
            let1 (scmTy, M.Con (tagMultiVal, scmTy, mvVec), fn mv =>
              emitVector (scmTy, aGlob (#gVoid cx), [fVal, mv], fn vec =>
                M.Return (M.App (aGlob (rtInvokeCont cx), [vec])))))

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
           emitVector (scmTy, aGlob (#gVoid cx), [fVal, mv], fn aVec =>
             M.Return (M.App (aGlob (rtInvokeCont cx), [aVec])))))
      ], SOME (slowFallback ()))
    end

  (* ---- Escaping / var analysis within ScmCore ---- *)

  fun collectVarEscapesInLams (bs : (int * C.core_exp) list, varToLam : int IntMap.map) : IntSet.set =
    let
      val escVars = ref IntSet.empty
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
        | C.CallWithValues (p, c, _) => (walk p; walk c)
        | C.DynamicWind (b, t, a, _) => (walk b; walk t; walk a)
        | C.WithExnHandler (h, t, _) => (walk h; walk t)
        | C.Raise (ex, _) => walk ex
        | C.RaiseContinuable (ex, _) => walk ex
    in
      List.app (fn (_, rhs) => walk rhs) bs;
      !escVars
    end

  (* ---- Environment entries for Scheme lexical variables ---- *)

  datatype val_binding =
      VBAtom of M.atom
    | VBCell of M.atom  (* ref scm_val cell for self-escaping recursive Lam *)

  type lex_env = val_binding IntMap.map

  fun readVarBinding (cx : ctx, env : lex_env, v : int, cont : M.atom -> M.exp) : M.exp =
    case IntMap.find (env, v) of
      SOME (VBAtom a) => cont a
    | SOME (VBCell cell) =>
        let val refScmTy = Ty.refTy (#scmTy (#st cx)) in
          let1 (#scmTy (#st cx), prim1 ("ref_get", refScmTy, #scmTy (#st cx), cell), cont)
        end
    | NONE => raise LowerError ("unbound lexical variable v" ^ Int.toString v)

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

  fun buildLamFunsAndWrapper (cx : ctx, env : lex_env, lamId : int,
                              rawClauses : (C.arity * int list * C.core_exp) list)
      : M.fundef list * (lex_env -> (M.atom -> M.exp) -> M.exp) =
    let
      (* its bodies are functions of their own, which bail out with a value *)
      val cx = withBail (cx, valueBail cx)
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

      fun aFun (st : int) = if #isGlobal ll then aGlob st else aVar st

      fun clauseFundef (idx : int, ce : clause_entry, (_, ps, body)) : M.fundef list =
        let
          val ar = #arity ce
          val ps' = List.map (fn p => (p, fresh ())) ps
          val env' = List.foldl (fn ((p, mp), m) => IntMap.insert (m, p, VBAtom (aVar mp))) env ps'
        in
          case (#dirStamp ce, #cpsStamp ce) of
            (SOME dSt, NONE) =>
              let
                val midParams =
                  case (ar, ps') of
                    (C.Fixed 0, []) => [(fresh (), Ty.unit)]
                  | _ => List.map (fn (_, mp) => (mp, scmTy)) ps'
                val mBody = lowerDirect (cx, env', body, true, fn res => M.Return (M.Atom res))
              in
                [{name = dSt, label = SOME (baseLabel ^ "$d" ^ Int.toString idx),
                  tyvars = [], params = midParams, result = scmTy, body = mBody}]
              end
          | (NONE, SOME cSt) =>
              let
                val kVar = fresh ()
                val midParams = (kVar, kTy) :: List.map (fn (_, mp) => (mp, scmTy)) ps'
                val mBody = lowerCps (cx, env', body, aVar kVar)
              in
                [{name = cSt, label = SOME (baseLabel ^ "$c" ^ Int.toString idx),
                  tyvars = [], params = midParams, result = Ty.unit, body = mBody}]
              end
          | (SOME dSt, SOME cSt) =>
              let
                val midDirParams =
                  case (ar, ps') of
                    (C.Fixed 0, []) => [(fresh (), Ty.unit)]
                  | _ => List.map (fn (_, mp) => (mp, scmTy)) ps'
                val dirBody = lowerDirect (cx, env', body, true, fn res => M.Return (M.Atom res))
                val dirDef = {
                  name = dSt, label = SOME (baseLabel ^ "$d" ^ Int.toString idx),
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
                  let1 (scmTy, M.App (dCallAtom, dCallArgs), fn res =>
                    if isTot then M.Return (M.App (aVar kVar, [res]))
                    else
                      emitErrFlag (cx, fn hasErr =>
                        M.If (hasErr,
                          emitCpsRaisePendingErr (cx, aVar kVar),
                          M.Return (M.App (aVar kVar, [res])))))
                val cpsDef = {
                  name = cSt, label = SOME (baseLabel ^ "$c" ^ Int.toString idx),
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
              val env' = List.foldl (fn ((p, mp), m) => IntMap.insert (m, p, VBAtom (aVar mp))) env ps'
              val midParams =
                case (#arity ce, ps') of
                  (C.Fixed 0, []) => [(fresh (), Ty.unit)]
                | _ => List.map (fn (_, mp) => (mp, scmTy)) ps'
            in
              [{name = tSt, label = SOME (baseLabel ^ "$t"), tyvars = [], params = midParams,
                result = resultsTy (cx, n), body = lowerResults (cx, env', body, n)}]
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
          M.Fun ([{name = fErr, label = SOME (baseLabel ^ "$err"), tyvars = [],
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
                   M.Fun ([{name = wf, label = SOME (baseLabel ^ "$p0"), tyvars = [],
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
              M.Fun ([{name = wf, label = SOME (baseLabel ^ "$p" ^ Int.toString argc), tyvars = [],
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
          M.Fun ([{name = wf, label = SOME (baseLabel ^ "$pN"), tyvars = [],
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

  and lowerBindings (cx : ctx, env : lex_env, bs : (int * C.core_exp) list,
                     isRec : bool, bodyK : lex_env -> M.exp) : M.exp =
    let
      val varToLam = #varToLam (#optRes cx)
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
                        evalSeq (rest, IntMap.insert (accEnv, v, VBAtom pv)))
                    else
                      evalSeq (rest, accEnv))
                end
            | evalSeq ((v, rhs) :: rest, accEnv) =
                (* Evaluate RHS in outer env! *)
                lowerDirect (cx, env, rhs, false, fn rv =>
                  evalSeq (rest, IntMap.insert (accEnv, v, VBAtom rv)))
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
          val escInside = collectVarEscapesInLams (bs, varToLam)
          fun prepCells ([], accEnv, cells, k) = k (accEnv, List.rev cells)
            | prepCells ((v, C.Lam {id, ...}) :: rest, accEnv, cells, k) =
                let
                  val isEsc = case IntMap.find (lamTable, id) of SOME ll => #escaping (#info ll) | NONE => true
                in
                  if isEsc andalso IntSet.member (escInside, v) then
                    let1 (refScmTy, prim1 ("ref_new", #scmTy (#st cx), refScmTy, aGlob (#gVoid cx)), fn cell =>
                      prepCells (rest, IntMap.insert (accEnv, v, VBCell cell), (v, id, cell) :: cells, k))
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
                            (case IntMap.find (finalEnv, v) of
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
                          initVals (rest, IntMap.insert (accEnv, v, VBAtom pv)))
                      else
                        initVals (rest, accEnv)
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
            lowerDirect (cx, env, e, false, fn a => evalList (env, rest, a :: acc, k))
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
            lowerDirect (cx, env, c, false, fn cv =>
              isTruthyJoin (cx, cv, fn () => go (env, t), fn () => go (env, f)))
        | C.Begin [e] => go (env, e)
        | C.Begin (e :: rest) =>
            lowerDirect (cx, env, e, false, fn _ => go (env, C.Begin rest))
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
            M.Fun ([{name = f, label = SOME "cwv_producer", tyvars = [], params = [(u, Ty.unit)],
                     result = tupTy, body = lowerResults (cx, env, body, n)}],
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

  and lowerDirect (cx : ctx, env : lex_env, exp : C.core_exp, inTail : bool,
                   cont : M.atom -> M.exp) : M.exp =
    let
      val scmTy = #scmTy (#st cx)
      fun evalList ([], acc, k) = k (List.rev acc)
        | evalList (e :: rest, acc, k) =
            lowerDirect (cx, env, e, false, fn a => evalList (rest, a :: acc, k))
    in
      case exp of
        C.Lit d => emitLit (cx, d, cont)
      | C.Var v => readVarBinding (cx, env, v, cont)
      | C.Global (lib, slot) =>
          let
            val gk = globalKey (lib, slot)
            val (gStamp, _) =
              case StringMap.find (#schemeGlobals cx, gk) of
                SOME x => x
              | NONE => raise LowerError ("undeclared global " ^ gk)
            val j = fresh ()
            val rv = fresh ()
          in
            M.Join (j, [(rv, scmTy)], cont (aVar rv),
              M.Case (aGlob gStamp, [
                (tagUninit,
                 letU (M.App (aGlob (rtRaiseErr cx), [cStr ("uninitialized global " ^ C.libRefToString lib)]),
                   #bail cx ()))
              ], SOME (M.Jump (j, [aGlob gStamp]))))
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
              lowerDirect (cx, env, rhs, false, fn rv =>
                letU (M.SetGlobal (gStamp, rv), cont (aGlob (#gVoid cx))))
          end
      | C.Lam {id, clauses, ...} =>
          let
            val (funs, buildVal) = buildLamFunsAndWrapper (cx, env, id, clauses)
          in
            M.Fun (funs, buildVal env cont)
          end
      | C.If (c, t, f) =>
          if inTail then
            lowerDirect (cx, env, c, false, fn cv =>
              isTruthyJoin (cx, cv,
                fn () => lowerDirect (cx, env, t, true, cont),
                fn () => lowerDirect (cx, env, f, true, cont)))
          else
            let
              val j = fresh ()
              val rv = fresh ()
              fun jumpV v = M.Jump (j, [v])
            in
              M.Join (j, [(rv, scmTy)], cont (aVar rv),
                lowerDirect (cx, env, c, false, fn cv =>
                  isTruthyJoin (cx, cv,
                    fn () => lowerDirect (cx, env, t, false, jumpV),
                    fn () => lowerDirect (cx, env, f, false, jumpV))))
            end
      | C.Begin [] => cont (aGlob (#gVoid cx))
      | C.Begin [e] => lowerDirect (cx, env, e, inTail, cont)
      | C.Begin (e :: rest) =>
          lowerDirect (cx, env, e, false, fn _ =>
            lowerDirect (cx, env, C.Begin rest, inTail, cont))
      | C.Let (bs, body) =>
          lowerBindings (cx, env, bs, false, fn env' =>
            lowerDirect (cx, env', body, inTail, cont))
      | C.LetrecStar (bs, body) =>
          lowerBindings (cx, env, bs, true, fn env' =>
            lowerDirect (cx, env', body, inTail, cont))
      | C.Values [] =>
          let1 (scmTy, M.Con (tagMultiVal, scmTy, aGlob (#gEmptyVec cx)), cont)
      | C.Values [e] => lowerDirect (cx, env, e, inTail, cont)
      | C.Values es =>
          evalList (es, [], fn vs =>
            emitVector (scmTy, aGlob (#gVoid cx), vs, fn vec =>
              let1 (scmTy, M.Con (tagMultiVal, scmTy, vec), cont)))
      | C.CallWithValues (p, c, _) =>
          (* fused, its consumer a known direct procedure (expIsContFree) *)
          (case fusedProducer (cx, p, c) of
             SOME n =>
               let
                 fun consume (lid : int) (atoms : M.atom list) : M.exp =
                   emitKnownDirectCall (cx, lid, atoms, inTail, false, cont)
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
          evalList (args, [], fn argAtoms =>
            emitPrimOp (cx, NONE, nm, argAtoms, cont))
      | C.App (f, args, _) =>
          evalList (args, [], fn argAtoms =>
            let val argc = List.length argAtoms in
              case f of
                C.Lam {id, clauses, ...} =>
                  let val (funs, _) = buildLamFunsAndWrapper (cx, env, id, clauses) in
                    M.Fun (funs, emitKnownDirectCall (cx, id, argAtoms, inTail, false, cont))
                  end
              | C.Var v =>
                  (case IntMap.find (#varToLam (#optRes cx), v) of
                     SOME lid => emitKnownDirectCall (cx, lid, argAtoms, inTail, false, cont)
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
                                    if #total ip then cont res
                                    else
                                      emitErrFlag (cx, fn hasErr =>
                                        M.If (hasErr, #bail cx (), cont res)))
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
      | _ => raise LowerError "non-contFree expression encountered in lowerDirect"
    end

  (* ---- CPS Lowering ---- *)

  and runDirectInUnit (cx : ctx, env : lex_env, e : C.core_exp, kAtom : M.atom,
                       isTot : bool, cont : M.atom -> M.exp) : M.exp =
    let
      val fDir = fresh ()
      val uArg = fresh ()
      val scmTy = #scmTy (#st cx)
    in
      M.Fun ([{name = fDir, label = SOME "dir_eval", tyvars = [],
               params = [(uArg, Ty.unit)], result = scmTy,
               body = lowerDirect (withBail (cx, valueBail cx), env, e, false, fn res => M.Return (M.Atom res))}],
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
      (* Direct-style evaluation inside CPS, checking errFlag on completion! *)
      let
        val kVar = fresh ()
        val scmTy = #scmTy (#st cx)
        val argV = fresh ()
      in
        case e of
          C.Lit d => emitLit (cx, d, cont)
        | C.Var v => readVarBinding (cx, env, v, cont)
        | C.Lam {id, clauses, ...} =>
            let val (funs, buildVal) = buildLamFunsAndWrapper (cx, env, id, clauses) in
              M.Fun (funs, buildVal env cont)
            end
        | _ =>
            M.Fun ([{name = kVar, label = SOME "k_dir", tyvars = [],
                     params = [(argV, scmTy)], result = Ty.unit, body = cont (aVar argV)}],
                   runDirectInUnit (cx, env, e, aVar kVar, false, fn res =>
                     M.Return (M.App (aVar kVar, [res]))))
      end
    else
      let
        val kVar = fresh ()
        val argV = fresh ()
        val scmTy = #scmTy (#st cx)
      in
        M.Fun ([{name = kVar, label = SOME "k_cont", tyvars = [],
                 params = [(argV, scmTy)], result = Ty.unit, body = cont (aVar argV)}],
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
            val (gStamp, _) =
              case StringMap.find (#schemeGlobals cx, gk) of
                SOME x => x
              | NONE => raise LowerError ("undeclared global " ^ gk)
          in
            M.Case (aGlob gStamp, [
              (tagUninit,
               letU (M.App (aGlob (rtRaiseErr cx), [cStr ("uninitialized global " ^ C.libRefToString lib)]),
                 emitCpsRaisePendingErr (cx, kAtom)))
            ], SOME (retK (aGlob gStamp)))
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
          evalNonTail (cx, env, c, fn cv =>
            isTruthyJoin (cx, cv,
              fn () => lowerCps (cx, env, t, kAtom),
              fn () => lowerCps (cx, env, f, kAtom)))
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
                          evalParallel (rest, IntMap.insert (accEnv, v, VBAtom pv)))
                      else
                        evalParallel (rest, accEnv))
                  end
              | evalParallel ((v, rhs) :: rest, accEnv) =
                  evalNonTail (cx, env, rhs, fn rv =>
                    evalParallel (rest, IntMap.insert (accEnv, v, VBAtom rv)))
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
              emitPrimOp (cx, SOME kAtom, nm, argAtoms, retK))
      | C.Values [] => retK (aGlob (#gEmptyMulti cx))
      | C.Values [e] => lowerCps (cx, env, e, kAtom)
      | C.Values es =>
          evalNonTailList (cx, env, es, fn vs =>
            emitVector (scmTy, aGlob (#gVoid cx), vs, fn vec =>
              let1 (scmTy, M.Con (tagMultiVal, scmTy, vec), retK)))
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
                     val cwvBody =
                       M.Case (aVar resV, [
                         (tagMultiVal,
                          let1 (vecScmTy, M.Decon (tagMultiVal, scmTy, aVar resV), dispatchMulti))
                       ], SOME (emitDynamicCall (cx, cVal, [aVar resV], kAtom)))
                   in
                     M.Fun ([{name = kCwv, label = SOME "k_cwv", tyvars = [],
                              params = [(resV, scmTy)], result = Ty.unit, body = cwvBody}],
                            emitDynamicCall (cx, pVal, [], aVar kCwv))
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

      val optRes = O.optimize (optOpts, prog0)
      val prog = #program optRes

      (* Allocate stamps for all Scheme globals *)
      val importedGlobMap : (int * bool) StringMap.map =
        List.foldl (fn (ig : imported_global, m) =>
          StringMap.insert (m, globalKey (#lib ig, #slot ig), (fresh (), true)))
          StringMap.empty (#importedGlobals opts)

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
      val imports : (int * Link.key * M.scheme * bool) list ref = ref []
      val importByKey : int StringMap.map ref = ref StringMap.empty

      (* Register imported globals in import list *)
      val () =
        List.app (fn (ig : imported_global) =>
          let
            val gk = globalKey (#lib ig, #slot ig)
            val (gst, _) = Option.valOf (StringMap.find (schemeGlobals, gk))
          in
            importByKey := StringMap.insert (!importByKey, keyStr (#key ig), gst);
            imports := (gst, #key ig, ([], scmTy), false) :: !imports
          end) (#importedGlobals opts)

      (* Register imported procedures *)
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
            val cpsSt = fresh ()
            val cpsTy = List.foldr Ty.arrow Ty.unit cpsParamTys
            val () =
              (importByKey := StringMap.insert (!importByKey, keyStr (#cpsKey ip), cpsSt);
               imports := (cpsSt, #cpsKey ip, ([], cpsTy), true) :: !imports)
            val dirStOpt =
              case #directKey ip of
                NONE => NONE
              | SOME dk =>
                  let
                    val dSt = fresh ()
                    val dTy = List.foldr Ty.arrow scmTy dirParamTys
                  in
                    importByKey := StringMap.insert (!importByKey, keyStr dk, dSt);
                    imports := (dSt, dk, ([], dTy), true) :: !imports;
                    SOME dSt
                  end
          in
            StringMap.insert (m, globalKey (#lib ip, #slot ip), {
              arity = #arity ip,
              cpsStamp = cpsSt,
              directStamp = dirStOpt,
              contFree = #contFree ip,
              total = #total ip
            })
          end) StringMap.empty (#importedProcs opts)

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

      val cx : ctx = {
        st = st,
        support = support,
        imports = imports,
        importByKey = importByKey,
        supportSyms = ref StringMap.empty,
        valDefs = valDefs,
        symCache = ref StringMap.empty,
        strCache = ref StringMap.empty,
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
            val env' = List.foldl (fn ((p, mp), m) => IntMap.insert (m, p, VBAtom (aVar mp))) IntMap.empty ps'
            val baseLabel = case #name info of SOME nm => nm | NONE => "exp" ^ Int.toString id
            val funDefs =
              case dStOpt of
                SOME dSt =>
                  let
                    val midDirParams =
                      case (ar, ps') of
                        (C.Fixed 0, []) => [(fresh (), Ty.unit)]
                      | _ => List.map (fn (_, mp) => (mp, scmTy)) ps'
                    val dirBody = lowerDirect (cx, env', body, true, fn res => M.Return (M.Atom res))
                    val dirDef : M.fundef = {
                      name = dSt, label = SOME (baseLabel ^ "$d0"),
                      tyvars = [], params = midDirParams, result = scmTy, body = dirBody
                    }
                    val kVar = fresh ()
                    val cpsArgPs = List.map (fn (_, mp) => (fresh (), scmTy)) ps'
                    val dCallArgs =
                      case (ar, cpsArgPs) of
                        (C.Fixed 0, []) => [M.Unit]
                      | _ => List.map (fn (v, _) => aVar v) cpsArgPs
                    val cpsBody =
                      let1 (scmTy, M.App (aGlob dSt, dCallArgs), fn res =>
                        if #total info then M.Return (M.App (aVar kVar, [res]))
                        else
                          emitErrFlag (cx, fn hasErr =>
                            M.If (hasErr,
                              emitCpsRaisePendingErr (cx, aVar kVar),
                              M.Return (M.App (aVar kVar, [res])))))
                    val cpsDef : M.fundef = {
                      name = cSt, label = SOME (baseLabel ^ "$c0"),
                      tyvars = [], params = (kVar, kTy) :: cpsArgPs, result = Ty.unit, body = cpsBody
                    }
                  in
                    [dirDef, cpsDef]
                  end
              | NONE =>
                  let
                    val kVar = fresh ()
                    val midParams = (kVar, kTy) :: List.map (fn (_, mp) => (mp, scmTy)) ps'
                    val cpsBody = lowerCps (cx, env', body, aVar kVar)
                  in
                    [{name = cSt, label = SOME (baseLabel ^ "$c0"),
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
        label = SOME "scm$top_k",
        tyvars = [],
        params = [(kTopArg, scmTy)],
        result = Ty.unit,
        body = finishWithResult (aVar kTopArg)
      }

      val entryBody =
        if #progContFree optRes then
          runDirectInUnit (cx, IntMap.empty, #init prog, aVar kTopFun, #progTotal optRes, finishWithResult)
        else
          lowerCps (cx, IntMap.empty, #init prog, aVar kTopFun)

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
        imports = List.rev (!(#imports cx)),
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
      val () = if identity = "" then raise LowerError "unit identity must be non-empty" else ()
      val savedWhole = !Pass.whole
      val savedImp = !MidLint.importedScheme
      val savedKnown = !Lower.knownBefore
      fun restore () =
        (Pass.whole := savedWhole;
         MidLint.importedScheme := savedImp;
         Lower.knownBefore := savedKnown)
    in
      (let
         val lowered = lower (opts, prog0)
         val scmTy = #scmTy (#scmTypes lowered)
         val kTy = #kTy (#scmTypes lowered)
         val impSchemes =
           List.foldl (fn ((st, _, sc, _), m) => IntMap.insert (m, st, sc))
                      IntMap.empty (#imports lowered)
         val impKeys =
           List.foldl (fn ((st, k, _, _), m) => IntMap.insert (m, st, k))
                      IntMap.empty (#imports lowered)
         val known =
           List.foldl (fn ((st, _, _, isFun), m) => if isFun then IntMap.insert (m, st, ()) else m)
                      IntMap.empty (#imports lowered)
         val expNames =
           List.foldl (fn ((st, nm), m) => IntMap.insert (m, st, nm))
                      IntMap.empty (#exports lowered)
         val globNames =
           List.foldl (fn ((lib, slot, st), m) =>
                         IntMap.insert (m, st, "scm$glob$" ^ globalKey (lib, slot)))
                      IntMap.empty (#globalExports lowered)
         val () = Pass.whole := false
         val () = MidLint.importedScheme := (fn g => IntMap.find (impSchemes, g))
         val () = Lower.knownBefore := known
         val mid = MidPipeline.midStage NONE (fn m => m) (#mid lowered)
         val low = MidPipeline.lowOfMid MidPipeline.standardPasses mid
         val code = MidPipeline.targetStage low
         val sc : Link.sessionCode = {
           code = code,
           globals = IntMap.listItemsi (!Code.globals),
           defines = Link.defines low,
           imports = List.map (fn (s, i) => (i, s)) (IntMap.listItemsi (!Lower.imported)),
           exports = IntMap.listItemsi (!Lower.globalFids)
         }
         val privates : int IntMap.map ref = ref IntMap.empty
         fun keyOf (s : int) : Link.key =
           if s = Link.next then Link.nextKey
           else
             case IntMap.find (impKeys, s) of
               SOME k => k
             | NONE =>
                 case IntMap.find (expNames, s) of
                   SOME nm => {unit = identity, number = exportNumber nm}
                 | NONE =>
                     case IntMap.find (globNames, s) of
                       SOME nm => {unit = identity, number = exportNumber nm}
                     | NONE =>
                         {unit = identity,
                          number =
                            case IntMap.find (!privates, s) of
                              SOME n => n
                            | NONE =>
                                let val n = IntMap.numItems (!privates)
                                in privates := IntMap.insert (!privates, s, n); n end}
         fun byPlace (place : 'a -> int) (l : 'a list) : 'a list =
           IntMap.listItems (List.foldl (fn (x, m) => IntMap.insert (m, place x, x)) IntMap.empty l)
         val u : Link.unitCode = {
           code = #code sc,
           identity = identity,
           provenance = NONE,
           globals = byPlace #2 (List.map (fn (s, ix) => (keyOf s, ix)) (#globals sc)),
           imports = byPlace #1 (List.map (fn (ix, s) => (ix, keyOf s)) (#imports sc)),
           exports = byPlace #1 (List.map (fn (s, ix) => (#number (keyOf s), ix)) (#exports sc))
         }
         val gExports : exported_global list =
           List.map (fn (lib, slot, st) =>
             {lib = lib, slot = slot, key = keyOf st})
             (#globalExports lowered)
         val pExports : exported_proc list =
           List.map (fn pe =>
             {lib = #lib pe,
              slot = #slot pe,
              cpsKey = {unit = identity, number = exportNumber (#cpsName pe)},
              directKey = Option.map (fn dn => {unit = identity, number = exportNumber dn}) (#directName pe),
              arity = #arity pe,
              contFree = #contFree pe,
              total = #total pe})
             (#procExports lowered)
         val _ = (scmTy, kTy)
       in
         restore ();
         {unit = u, procs = pExports, globals = gExports, evalReachable = #evalReachable lowered}
       end)
      handle e => (restore (); raise e)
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

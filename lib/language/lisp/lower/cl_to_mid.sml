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

  (* ---- Built-in Mid types and target integer bounds ---- *)

  val realTy : Ty.ty = Ty.con (#stamp Types.realTycon, #name Types.realTycon, [])
  val intinfTy : Ty.ty = Ty.con (#stamp Types.intinfTycon, #name Types.intinfTycon, [])
  fun arrayTy t = Ty.con (#stamp Types.arrayTycon, #name Types.arrayTycon, [t])
  fun vectorTy t = Ty.con (#stamp Types.vectorTycon, #name Types.vectorTycon, [t])

  fun fixMin () : IntInf.int =
    IntInf.~ (IntInf.pow (IntInf.fromInt 2, !Target.intBits - 1))
  fun fixMax () : IntInf.int =
    IntInf.- (IntInf.pow (IntInf.fromInt 2, !Target.intBits - 1), IntInf.fromInt 1)
  fun addSafeMin () : IntInf.int =
    IntInf.~ (IntInf.pow (IntInf.fromInt 2, !Target.intBits - 2))
  fun addSafeMax () : IntInf.int =
    IntInf.- (IntInf.pow (IntInf.fromInt 2, !Target.intBits - 2), IntInf.fromInt 1)
  fun mulSafeMin () : IntInf.int =
    IntInf.~ (IntInf.pow (IntInf.fromInt 2, (!Target.intBits - 1) div 2 - 1))
  fun mulSafeMax () : IntInf.int =
    IntInf.- (IntInf.pow (IntInf.fromInt 2, (!Target.intBits - 1) div 2 - 1), IntInf.fromInt 1)

  fun fitsFixnum (z : IntInf.int) : bool =
    IntInf.>= (z, fixMin ()) andalso IntInf.<= (z, fixMax ())

  fun exportNumber (name : string) : int =
    65536 + valOf (StringCvt.scanString (Int.scan StringCvt.HEX) (String.substring (Pickle.hash name, 0, 6)))

  (* ---- Mid AST builder helpers ---- *)

  fun fresh () : int = Stamp.fresh ()
  fun aVar v = M.Var (v, [])
  fun aGlob g = M.Global (g, [])
  fun cInt (n : int) = M.Const (Literal.CInt (IntInf.fromInt n), Ty.int)
  fun cIntInf (z : IntInf.int) = M.Const (Literal.CInt z, Ty.int)
  fun cBool (b : bool) = M.Con0 (if b then 1 else 0, Ty.bool)
  fun cStr (s : string) = M.Const (Literal.CString s, Ty.string)

  fun let1 (ty : Ty.ty, r : M.rhs, k : M.atom -> M.exp) : M.exp =
    let val v = fresh () in M.Let (v, ([], ty), r, k (aVar v)) end

  fun letU (r : M.rhs, b : M.exp) : M.exp =
    M.Let (fresh (), ([], Ty.unit), r, b)

  fun prim1 (name, t1, res, a) =
    M.Prim (name, Ty.arrow (t1, res), [a])
  fun prim2 (name, t1, t2, res, a, b) =
    M.Prim (name, Ty.arrow (Ty.tuple [t1, t2], res), [a, b])
  fun prim3 (name, t1, t2, t3, res, a, b, c) =
    M.Prim (name, Ty.arrow (Ty.tuple [t1, t2, t3], res), [a, b, c])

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

  fun formatFiniteReal (r : real) : string =
    let
      val raw = Real.fmt StringCvt.EXACT r
      val cleaned = String.translate (fn #"-" => "~" | #"+" => "" | c => String.str c) raw
      val hasDotOrExp = CharVector.exists (fn c => c = #"." orelse c = #"E" orelse c = #"e") cleaned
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

  (* ---- Lowering environment and context ---- *)

  datatype block_target =
      LocalBlock of {
        joinLabel : int,
        wantsMV : bool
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
        wantsReturn : int option
      }
    | EscapingTagbody of {
        tokenVar : int,
        aliveVar : int,
        segIndex : int IntMap.map
      }

  datatype var_binding =
      VBAtom of M.atom
    | VBCell of M.atom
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
    goTargets : (int * int) IntMap.map
  }

  val emptyEnv : env = {
    vars = IntMap.empty,
    blocks = IntMap.empty,
    tagbodies = IntMap.empty,
    goTargets = IntMap.empty
  }

  fun bindVar (e : env, v : int, b : var_binding) : env =
    {vars = IntMap.insert (#vars e, v, b),
     blocks = #blocks e,
     tagbodies = #tagbodies e,
     goTargets = #goTargets e}

  fun bindBlock (e : env, id : int, bt : block_target) : env =
    {vars = #vars e,
     blocks = IntMap.insert (#blocks e, id, bt),
     tagbodies = #tagbodies e,
     goTargets = #goTargets e}

  fun bindTagbody (e : env, tbId : int, tt : tagbody_target, tags : (int * int) list) : env =
    let
      val gm' =
        List.foldl (fn ((tagId, segIdx), m) =>
          IntMap.insert (m, tagId, (tbId, segIdx))) (#goTargets e) tags
    in
      {vars = #vars e,
       blocks = #blocks e,
       tagbodies = IntMap.insert (#tagbodies e, tbId, tt),
       goTargets = gm'}
    end

  type imported_fun_entry = {
    stamp : int,
    arity : int option,
    touchesMV : bool
  }

  type ctx = {
    st : cl_types,
    support : Abi.layer,
    imports : (int * Link.key * M.scheme * bool) list ref,
    importByKey : int StringMap.map ref,
    supportSyms : int StringMap.map ref,
    valDefs : M.def list ref,
    symCache : int StringMap.map ref,
    strCache : int StringMap.map ref,
    symValRefCache : int StringMap.map ref,
    fixCache : int StringMap.map ref,
    gNil : int,
    gUnbound : int,
    gT : int,
    gSetfSym : int,
    mvCountRefGlobal : int option ref,
    mvBufGlobal : int option ref,
    ltvGlobals : int IntMap.map,
    optRes : O.opt_result,
    topFuns : M.fundef list ref,
    topFunExports : fun_export_raw list ref,
    exportedNames : StringSet.set ref,
    importedFuns : imported_fun_entry StringMap.map
  }

  fun funNameKey (C.FunSym sr) = "sym:" ^ C.symRefToString sr
    | funNameKey (C.FunSetf sr) = "setf:" ^ C.symRefToString sr

  fun keyStr ({unit, number} : Link.key) : string =
    unit ^ "\000" ^ Int.toString number

  fun registerImport (cx : ctx, key : Link.key, paramTys : Ty.ty list, resTy : Ty.ty, isFun : bool) : int =
    let val ks = keyStr key in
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
        (case Abi.find (#support cx, name) of
           SOME s =>
             let val st = registerImport (cx, #key s, [argTy], resTy, false) in
               #supportSyms cx := StringMap.insert (!(#supportSyms cx), name, st);
               st
             end
         | NONE => raise LowerError ("missing support symbol: " ^ name))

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

  fun hoistFixAtom (cx : ctx, z : IntInf.int) : M.atom =
    if fitsFixnum z then
      let val ks = IntInf.toString z in
        case StringMap.find (!(#fixCache cx), ks) of
          SOME g => aGlob g
        | NONE =>
            let
              val clTy = #clTy (#st cx)
              val g = addValDef (cx, clTy, M.Return (M.Con (Abi.tagValFixnum, clTy, cIntInf z)))
            in
              #fixCache cx := StringMap.insert (!(#fixCache cx), ks, g);
              aGlob g
            end
      end
    else
      let
        val clTy = #clTy (#st cx)
        val g = addValDef (cx, clTy,
          M.Return (M.App (aGlob (rtMakeBignum cx), [cStr (IntInf.toString z)])))
      in
        aGlob g
      end

  fun hoistConstAtom (cx : ctx, d : C.const_datum) : M.atom =
    let
      val clTy = #clTy (#st cx)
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

  fun lowerList (cx : ctx) (env : env) (allowLift : bool)
                (exps : C.cl_exp list) (k : M.atom list -> M.exp) : M.exp =
    case exps of
      [] => k []
    | e :: rest =>
        lowerExp cx env allowLift false e (fn a =>
          lowerList cx env allowLift rest (fn restAtoms => k (a :: restAtoms)))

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
      val isTupleArg = not isGlobal andalso not isComplex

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
            label = SOME "cl$wrap_tup",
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
            label = SOME "cl$wrap_vec",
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

  and compileFundef (cx : ctx, env : env, allowLift : bool, lam as {id, name, spec, body, ...} : C.cl_lam,
                     stamp : int, isGlobal : bool) : M.fundef * int option * bool =
    let
      val clTy = #clTy (#st cx)
      val vecTy = vectorTy clTy
      val info = getLamInfo (cx, id)
      val touchesMV = #touchesMV info
      val isSimple = isSimpleFixedSpec spec
      val labelStr =
        case name of
          SOME nm => SOME ("cl$fn$" ^ C.funNameToString nm)
        | NONE => SOME ("cl$lam$" ^ Int.toString id)

      fun compileSimple () : M.fundef * int option * bool =
        let
          val reqVars = #req spec
          val arity = List.length reqVars
          val useTupleParam = (not isGlobal) andalso (arity >= 2)
          val (midParams, funBody) =
            if useTupleParam then
              let
                val tupVar = fresh ()
                val tupTy = Ty.tuple (List.tabulate (arity, fn _ => clTy))
                fun bindTupleParams (_, [], curEnv, kBody) = kBody curEnv
                  | bindTupleParams (i, v :: rest, curEnv, kBody) =
                      let1 (clTy, M.Select (i, aVar tupVar), fn si =>
                        withBindLex (cx, curEnv, v, si, fn e' => bindTupleParams (i + 1, rest, e', kBody)))
                val b =
                  bindTupleParams (0, reqVars, env, fn bodyEnv =>
                    lowerExp cx bodyEnv allowLift touchesMV body (fn res => M.Return (M.Atom res)))
              in
                ([(tupVar, tupTy)], b)
              end
            else
              let
                val paramStamps = List.map (fn v => (v, fresh ())) reqVars
                val mpList =
                  if arity = 0 then [(fresh (), Ty.unit)]
                  else List.map (fn (_, mp) => (mp, clTy)) paramStamps
                fun bindParams ([], curEnv, kBody) = kBody curEnv
                  | bindParams ((v, mp) :: rest, curEnv, kBody) =
                      withBindLex (cx, curEnv, v, aVar mp, fn e' => bindParams (rest, e', kBody))
                val b =
                  bindParams (paramStamps, env, fn bodyEnv =>
                    lowerExp cx bodyEnv allowLift touchesMV body (fn res => M.Return (M.Atom res)))
              in
                (mpList, b)
              end
        in
          ({name = stamp, label = labelStr, tyvars = [], params = midParams, result = clTy, body = funBody},
           SOME arity, false)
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
                label = SOME "cl$rest_list",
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
              label = SOME "cl$find_kw",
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
                  label = SOME "cl$check_kws",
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
                  bindReq (0, #req spec, env, fn eReq =>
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
          ({name = stamp, label = labelStr, tyvars = [], params = [(argVecVar, vecTy)], result = clTy, body = funBody},
           NONE, true)
        end
    in
      if isSimple then compileSimple () else compileComplex ()
    end

  and lowerLam (cx : ctx, env : env, allowLift : bool, lam as {id, name, ...} : C.cl_lam,
                exportFunOpt : C.fun_name option, k : M.atom -> M.exp) : M.exp =
    let
      val info = getLamInfo (cx, id)
      val fStamp = fresh ()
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

  and emitSetfFunDispatch (cx : ctx, opKind : string, nmAtom : M.atom, fnAtomOpt : M.atom option,
                           k : M.atom -> M.exp) : M.exp =
    let
      val clTy = #clTy (#st cx)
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
        | ("$set-fdefinition", false, SOME fnA) =>
            emitVector (clTy, aGlob (#gNil cx), [targetSym, fnA], fn vec =>
              let1 (clTy, M.App (aGlob (rtSetSymFun cx), [vec]), fn r => M.Jump (j, [r])))
        | ("$set-fdefinition", true, SOME fnA) =>
            emitVector (clTy, aGlob (#gNil cx), [targetSym, fnA], fn vec =>
              let1 (clTy, M.App (aGlob (rtSetSymSetfFun cx), [vec]), fn r => M.Jump (j, [r])))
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
      val rv = fresh ()
      val _ = mvOut

      fun slow () =
        emitVector (clTy, aGlob (#gNil cx), fnAtom :: args, fn vec =>
          let1 (clTy, M.App (aGlob (rtFuncall cx), [vec]), fn r => M.Jump (j, [r])))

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
              M.Case (fnAtom, [
                (Abi.tagValFun,
                 let1 (fnTy, M.Decon (Abi.tagValFun, clTy, fnAtom), fn fv =>
                   dispatchFun fv))
              ], SOME (slow ())))
          else
            emitVector (clTy, aGlob (#gNil cx), fnAtom :: args, fn vec =>
              let1 (clTy, M.App (aGlob (rtFuncall cx), [vec]), k))
      in
        if mvOut then emitSetMvCount1 (cx, body) else body
      end
    end

  and emitPrimOp (cx : ctx, nm : string, args : M.atom list, mvOut : bool,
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
          M.Case (a, List.map (fn t => (t, j (aGlob (#gT cx)))) tags,
            SOME (j (aGlob (#gNil cx)))))

      fun emitFixArith2 (opName : string, a : M.atom, b : M.atom,
                         lo : IntInf.int, hi : IntInf.int, fallbackG : int) : M.exp =
        withJoin (fn j =>
          let
            fun slow () = slowCall (fallbackG, [a, b], false, j)
            fun inRange (x : M.atom, cont : unit -> M.exp) =
              let1 (Ty.bool, prim2 ("int_ge", Ty.int, Ty.int, Ty.bool, x, cIntInf lo), fn ok1 =>
                M.If (ok1,
                  let1 (Ty.bool, prim2 ("int_le", Ty.int, Ty.int, Ty.bool, x, cIntInf hi), fn ok2 =>
                    M.If (ok2, cont (), slow ())),
                  slow ()))
          in
            M.Case (a, [
              (Abi.tagValFixnum,
               let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                 M.Case (b, [
                   (Abi.tagValFixnum,
                    let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, b), fn bi =>
                      inRange (ai, fn () =>
                        inRange (bi, fn () =>
                          let1 (Ty.int, prim2 (opName, Ty.int, Ty.int, Ty.int, ai, bi), fn ri =>
                            let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ri), j))))))
                 ], SOME (slow ()))))
            ], SOME (slow ()))
          end)

      fun emitFixCmp2 (cmpOp : string, a : M.atom, b : M.atom, fallbackG : int, invert : bool) : M.exp =
        withJoin (fn j =>
          let
            fun slow () =
              if invert then
                emitVector (clTy, aGlob (#gNil cx), [a, b], fn vec =>
                  let1 (Ty.bool, M.App (aGlob fallbackG, [vec]), fn eq =>
                    M.If (eq, j (aGlob (#gNil cx)), j (aGlob (#gT cx)))))
              else
                slowCall (fallbackG, [a, b], true, j)
          in
            M.Case (a, [
              (Abi.tagValFixnum,
               let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                 M.Case (b, [
                   (Abi.tagValFixnum,
                    let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, b), fn bi =>
                      let1 (Ty.bool, prim2 (cmpOp, Ty.int, Ty.int, Ty.bool, ai, bi), fn res =>
                        if invert then
                          M.If (res, j (aGlob (#gNil cx)), j (aGlob (#gT cx)))
                        else
                          M.If (res, j (aGlob (#gT cx)), j (aGlob (#gNil cx))))))
                 ], SOME (slow ()))))
            ], SOME (slow ()))
          end)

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
            M.Case (b, [
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, b), fn tup =>
                 let1 (refClTy, M.Select (0, tup), fn ra =>
                   let1 (clTy, prim1 ("ref_get", refClTy, clTy, ra), j))))
            ], SOME (slowPrim j)))
      | ("$box-set", [b, v]) =>
          withJoin (fn j =>
            M.Case (b, [
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, b), fn tup =>
                 let1 (refClTy, M.Select (0, tup), fn ra =>
                   letU (prim2 ("ref_set", refClTy, clTy, Ty.unit, ra, v), j v))))
            ], SOME (slowPrim j)))
      | ("cons", [a, b]) => emitConsAtom (a, b, finishSingle)
      | ("$cons", [a, b]) => emitConsAtom (a, b, finishSingle)
      | ("car", [x]) =>
          withJoin (fn j =>
            M.Case (x, [
              (Abi.tagValNil, j (aGlob (#gNil cx))),
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, x), fn tup =>
                 let1 (refClTy, M.Select (0, tup), fn ra =>
                   let1 (clTy, prim1 ("ref_get", refClTy, clTy, ra), j))))
            ], SOME (slowPrim j)))
      | ("$car", [x]) =>
          withJoin (fn j =>
            M.Case (x, [
              (Abi.tagValNil, j (aGlob (#gNil cx))),
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, x), fn tup =>
                 let1 (refClTy, M.Select (0, tup), fn ra =>
                   let1 (clTy, prim1 ("ref_get", refClTy, clTy, ra), j))))
            ], SOME (slowPrim j)))
      | ("cdr", [x]) =>
          withJoin (fn j =>
            M.Case (x, [
              (Abi.tagValNil, j (aGlob (#gNil cx))),
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, x), fn tup =>
                 let1 (refClTy, M.Select (1, tup), fn rd =>
                   let1 (clTy, prim1 ("ref_get", refClTy, clTy, rd), j))))
            ], SOME (slowPrim j)))
      | ("$cdr", [x]) =>
          withJoin (fn j =>
            M.Case (x, [
              (Abi.tagValNil, j (aGlob (#gNil cx))),
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, x), fn tup =>
                 let1 (refClTy, M.Select (1, tup), fn rd =>
                   let1 (clTy, prim1 ("ref_get", refClTy, clTy, rd), j))))
            ], SOME (slowPrim j)))
      | ("rplaca", [x, v]) =>
          withJoin (fn j =>
            M.Case (x, [
              (Abi.tagValCons,
               let1 (tupleRefTy, M.Decon (Abi.tagValCons, clTy, x), fn tup =>
                 let1 (refClTy, M.Select (0, tup), fn ra =>
                   letU (prim2 ("ref_set", refClTy, clTy, Ty.unit, ra, v), j x))))
            ], SOME (slowPrim j)))
      | ("rplacd", [x, v]) =>
          withJoin (fn j =>
            M.Case (x, [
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
            M.Case (x, [(Abi.tagValCons, j (aGlob (#gNil cx)))],
              SOME (j (aGlob (#gT cx)))))
      | ("listp", [x]) => emitTagPred ([Abi.tagValCons, Abi.tagValNil], x)
      | ("symbolp", [x]) => emitTagPred ([Abi.tagValSym, Abi.tagValNil], x)
      | ("fixnump", [x]) => emitTagPred ([Abi.tagValFixnum], x)
      | ("integerp", [x]) => emitTagPred ([Abi.tagValFixnum, Abi.tagValBignum], x)
      | ("numberp", [x]) =>
          emitTagPred ([Abi.tagValFixnum, Abi.tagValBignum, Abi.tagValRat,
                        Abi.tagValSFloat, Abi.tagValDFloat, Abi.tagValComplex], x)
      | ("characterp", [x]) => emitTagPred ([Abi.tagValChar], x)
      | ("functionp", [x]) =>
          withJoin (fn j =>
            M.Case (x, [
              (Abi.tagValFun, j (aGlob (#gT cx))),
              (Abi.tagValClos, slowPrim j)
            ], SOME (j (aGlob (#gNil cx)))))
      | ("char-code", [x]) =>
          withJoin (fn j =>
            M.Case (x, [
              (Abi.tagValChar,
               let1 (Ty.int, M.Decon (Abi.tagValChar, clTy, x), fn ci =>
                 let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ci), j)))
            ], SOME (slowPrim j)))
      | ("identity", [x]) => finishSingle x
      | ("eq", [a, b]) => slowBoolCall (rtEq cx, [a, b])
      | ("eql", [a, b]) => slowBoolCall (rtEql cx, [a, b])
      | ("equal", [a, b]) => slowBoolCall (rtEqual cx, [a, b])
      | ("equalp", [a, b]) => slowBoolCall (rtEqualp cx, [a, b])
      | ("1+", [a]) =>
          let val one = hoistFixAtom (cx, IntInf.fromInt 1) in
            withJoin (fn j =>
              let fun slow () = slowCall (rtNumAdd cx, [a, one], false, j) in
                M.Case (a, [
                  (Abi.tagValFixnum,
                   let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                     let1 (Ty.bool, prim2 ("int_lt", Ty.int, Ty.int, Ty.bool, ai, cIntInf (fixMax ())), fn ok =>
                       M.If (ok,
                         let1 (Ty.int, prim2 ("int_add", Ty.int, Ty.int, Ty.int, ai, cInt 1), fn ri =>
                           let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ri), j)),
                         slow ()))))
                ], SOME (slow ()))
              end)
          end
      | ("1-", [a]) =>
          let val one = hoistFixAtom (cx, IntInf.fromInt 1) in
            withJoin (fn j =>
              let fun slow () = slowCall (rtNumSub cx, [a, one], false, j) in
                M.Case (a, [
                  (Abi.tagValFixnum,
                   let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                     let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, ai, cIntInf (fixMin ())), fn ok =>
                       M.If (ok,
                         let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, ai, cInt 1), fn ri =>
                           let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ri), j)),
                         slow ()))))
                ], SOME (slow ()))
              end)
          end
      | ("+", [a, b]) =>
          emitFixArith2 ("int_add", a, b, addSafeMin (), addSafeMax (), rtNumAdd cx)
      | ("$+", [a, b]) =>
          emitFixArith2 ("int_add", a, b, addSafeMin (), addSafeMax (), rtNumAdd cx)
      | ("-", [a, b]) =>
          emitFixArith2 ("int_sub", a, b, addSafeMin (), addSafeMax (), rtNumSub cx)
      | ("$-", [a, b]) =>
          emitFixArith2 ("int_sub", a, b, addSafeMin (), addSafeMax (), rtNumSub cx)
      | ("-", [a]) =>
          withJoin (fn j =>
            let fun slow () = slowCall (rtNumSub cx, [a], false, j) in
              M.Case (a, [
                (Abi.tagValFixnum,
                 let1 (Ty.int, M.Decon (Abi.tagValFixnum, clTy, a), fn ai =>
                   let1 (Ty.bool, prim2 ("int_gt", Ty.int, Ty.int, Ty.bool, ai, cIntInf (fixMin ())), fn ok =>
                     M.If (ok,
                       let1 (Ty.int, prim2 ("int_sub", Ty.int, Ty.int, Ty.int, cInt 0, ai), fn ri =>
                         let1 (clTy, M.Con (Abi.tagValFixnum, clTy, ri), j)),
                       slow ()))))
              ], SOME (slow ()))
            end)
      | ("*", [a, b]) =>
          emitFixArith2 ("int_mul", a, b, mulSafeMin (), mulSafeMax (), rtNumMul cx)
      | ("$*", [a, b]) =>
          emitFixArith2 ("int_mul", a, b, mulSafeMin (), mulSafeMax (), rtNumMul cx)
      | ("+", []) => finishSingle (hoistFixAtom (cx, IntInf.fromInt 0))
      | ("*", []) => finishSingle (hoistFixAtom (cx, IntInf.fromInt 1))
      | ("+", _) => slowCall (rtNumAdd cx, args, false, finishSingle)
      | ("-", _) => slowCall (rtNumSub cx, args, false, finishSingle)
      | ("*", _) => slowCall (rtNumMul cx, args, false, finishSingle)
      | ("/", _ :: _) => slowCall (rtNumDiv cx, args, false, finishSingle)
      | ("=", [a, b]) => emitFixCmp2 ("imm_eq", a, b, rtNumEq cx, false)
      | ("$=", [a, b]) => emitFixCmp2 ("imm_eq", a, b, rtNumEq cx, false)
      | ("/=", [a, b]) => emitFixCmp2 ("imm_eq", a, b, rtNumEq cx, true)
      | ("<", [a, b]) => emitFixCmp2 ("int_lt", a, b, rtNumLt cx, false)
      | ("$<", [a, b]) => emitFixCmp2 ("int_lt", a, b, rtNumLt cx, false)
      | (">", [a, b]) => emitFixCmp2 ("int_gt", a, b, rtNumGt cx, false)
      | ("$>", [a, b]) => emitFixCmp2 ("int_gt", a, b, rtNumGt cx, false)
      | ("<=", [a, b]) => emitFixCmp2 ("int_le", a, b, rtNumLe cx, false)
      | ("$<=", [a, b]) => emitFixCmp2 ("int_le", a, b, rtNumLe cx, false)
      | (">=", [a, b]) => emitFixCmp2 ("int_ge", a, b, rtNumGe cx, false)
      | ("$>=", [a, b]) => emitFixCmp2 ("int_ge", a, b, rtNumGe cx, false)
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
      | _ =>
          if isSingleValuePrim nm andalso mvOut then slowPrim finishSingle
          else slowPrim k
    end

  and lowerExp (cx : ctx) (env : env) (allowLift : bool) (mvOut : bool)
               (exp : C.cl_exp) (k : M.atom -> M.exp) : M.exp =
    let
      val st = #st cx
      val clTy = #clTy st

      fun finishSingle (a : M.atom) : M.exp =
        if mvOut then emitSetMvCount1 (cx, k a) else k a
    in
      case exp of
        C.Lit d => finishSingle (hoistConstAtom (cx, d))

      | C.LexRef v =>
          (case IntMap.find (#vars env, v) of
             SOME (VBAtom a) => finishSingle a
           | SOME (VBCell cell) =>
               let1 (clTy, prim1 ("ref_get", Ty.refTy clTy, clTy, cell), finishSingle)
           | SOME (VBKnownFun {funBox = SOME a, ...}) => finishSingle a
           | SOME (VBKnownFun {funCell = SOME cell, ...}) =>
               let1 (clTy, prim1 ("ref_get", Ty.refTy clTy, clTy, cell), finishSingle)
           | SOME (VBKnownFun _) =>
               raise LowerError ("escaping reference to unboxed local function v" ^ Int.toString v)
           | NONE => raise LowerError ("unbound lexical variable v" ^ Int.toString v))

      | C.LexSet (v, rhs) =>
          lowerExp cx env allowLift false rhs (fn valAtom =>
            case IntMap.find (#vars env, v) of
              SOME (VBCell cell) =>
                letU (prim2 ("ref_set", Ty.refTy clTy, clTy, Ty.unit, cell, valAtom),
                  finishSingle valAtom)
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
            lowerExp cx env allowLift false rhs (fn valAtom =>
              emitVector (clTy, aGlob (#gNil cx), [symAtom, valAtom], fn vec =>
                let1 (clTy, M.App (aGlob (rtSetSymVal cx), [vec]), finishSingle)))
          end

      | C.SpecBind (bindings, body) =>
          let
            fun evalVals ([], acc, cont) = cont (List.rev acc)
              | evalVals ((sr, rhs) :: rest, acc, cont) =
                  lowerExp cx env allowLift false rhs (fn a =>
                    evalVals (rest, (internSymRef (cx, sr), a) :: acc, cont))
          in
            evalVals (bindings, [], fn symValPairs =>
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
                    lowerExp cx env allowLift mvOut body (fn res =>
                      letU (M.App (aGlob (rtSpecUnwind cx), [markAtom]),
                        M.Jump (j, [res])))
                  val handlerExp =
                    letU (M.App (aGlob (rtSpecUnwind cx), [markAtom]),
                      M.Raise (aVar exVar))
                in
                  pushAll (symValPairs,
                    M.Join (j, [(rv, clTy)], k (aVar rv),
                      M.Handle (tryExp, exVar, handlerExp)))
                end))
          end

      | C.Progv (symsExp, valsExp, body) =>
          lowerExp cx env allowLift false symsExp (fn symsAtom =>
            lowerExp cx env allowLift false valsExp (fn valsAtom =>
              let
                val thunkId = fresh ()
                val dummyArg = fresh ()
                val fnTy = #clFunTy st
                val thunkDef : M.fundef = {
                  name = thunkId,
                  label = SOME "cl$progv_body",
                  tyvars = [],
                  params = [(dummyArg, Ty.unit)],
                  result = clTy,
                  body = lowerExp cx env allowLift mvOut body (fn res => M.Return (M.Atom res))
                }
              in
                M.Fun ([thunkDef],
                  let1 (fnTy, M.Con (Abi.tagFun0, fnTy, aVar thunkId), fn f0 =>
                    let1 (clTy, M.Con (Abi.tagValFun, clTy, f0), fn thunkVal =>
                      emitVector (clTy, aGlob (#gNil cx), [symsAtom, valsAtom, thunkVal], fn vec =>
                        let1 (clTy, M.App (aGlob (rtProgv cx), [vec]), k)))))
              end))

      | C.FunRef (C.FunSym sr) =>
          let1 (clTy, M.App (aGlob (rtSymFun cx), [internSymRef (cx, sr)]), finishSingle)

      | C.FunRef (C.FunSetf sr) =>
          let1 (clTy, M.App (aGlob (rtSymSetfFun cx), [internSymRef (cx, sr)]), finishSingle)

      | C.Lam lam => lowerLam (cx, env, allowLift, lam, NONE, finishSingle)

      | C.App (fnExp, args, _) =>
          (case fnExp of
             C.Lam lam =>
               let val spec = #spec lam in
                 if isSimpleFixedSpec spec andalso List.length args = List.length (#req spec) then
                   lowerList cx env allowLift args (fn argAtoms =>
                     let
                       fun bindArgs ([], [], curEnv) =
                             lowerExp cx curEnv allowLift mvOut (#body lam) k
                         | bindArgs (p :: ps, a :: ats, curEnv) =
                             withBindLex (cx, curEnv, p, a, fn e' => bindArgs (ps, ats, e'))
                         | bindArgs _ = raise LowerError "direct lambda arity mismatch"
                     in
                       bindArgs (#req spec, argAtoms, env)
                     end)
                 else
                   lowerExp cx env allowLift false fnExp (fn fnAtom =>
                     lowerList cx env allowLift args (fn argAtoms =>
                       emitCallClFun (cx, mvOut, fnAtom, argAtoms, k)))
               end
           | C.LexRef v =>
               (case IntMap.find (#vars env, v) of
                  SOME (VBKnownFun {stamp, arity, isComplex, touchesMV = calleeMV, isGlobal, ...}) =>
                    lowerList cx env allowLift args (fn argAtoms =>
                      let
                        val targetAtom = if isGlobal then aGlob stamp else aVar stamp
                        fun afterCall (res : M.atom) : M.exp =
                          if mvOut andalso not calleeMV then emitSetMvCount1 (cx, k res)
                          else k res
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
                    lowerExp cx env allowLift false fnExp (fn fnAtom =>
                      lowerList cx env allowLift args (fn argAtoms =>
                        emitCallClFun (cx, mvOut, fnAtom, argAtoms, k))))
           | C.FunRef fnName =>
               (case StringMap.find (#importedFuns cx, funNameKey fnName) of
                  SOME {stamp, arity, touchesMV = calleeMV} =>
                    lowerList cx env allowLift args (fn argAtoms =>
                      let
                        fun afterCall (res : M.atom) : M.exp =
                          if mvOut andalso not calleeMV then emitSetMvCount1 (cx, k res)
                          else k res
                      in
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
                      end)
                | NONE =>
                    lowerExp cx env allowLift false fnExp (fn fnAtom =>
                      lowerList cx env allowLift args (fn argAtoms =>
                        emitCallClFun (cx, mvOut, fnAtom, argAtoms, k))))
           | _ =>
               lowerExp cx env allowLift false fnExp (fn fnAtom =>
                 lowerList cx env allowLift args (fn argAtoms =>
                   emitCallClFun (cx, mvOut, fnAtom, argAtoms, k))))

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
                 if allSimpleOpt opt andalso restUnused then
                   let
                     val gCntRef = getMvCountRef cx
                     val gBuf = getMvBuf cx
                   in
                     emitSetMvCount1 (cx,
                       lowerExp cx env allowLift true producer (fn primVal =>
                         let1 (Ty.int, prim1 ("ref_get", Ty.refTy Ty.int, Ty.int, aGlob gCntRef), fn cntAtom =>
                           let
                             fun bindMvbVars (_, [], curEnv) =
                                   emitSetMvCount1 (cx, lowerExp cx curEnv allowLift mvOut body k)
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
                             bindMvbVars (0, opt, env)
                           end)))
                   end
                 else
                   lowerGeneralMVCall cx env allowLift mvOut fnExp [producer] k
               end
           | _ => lowerGeneralMVCall cx env allowLift mvOut fnExp [producer] k)

      | C.MVCall (fnExp, argExps, _) =>
          lowerGeneralMVCall cx env allowLift mvOut fnExp argExps k

      | C.MVProg1 (firstExp, restExps) =>
          if not mvOut then
            lowerExp cx env allowLift false firstExp (fn res =>
              let
                fun seqRest [] = finishSingle res
                  | seqRest (e :: es) = lowerExp cx env allowLift false e (fn _ => seqRest es)
              in
                seqRest restExps
              end)
          else
            emitSetMvCount1 (cx,
              lowerExp cx env allowLift true firstExp (fn primVal =>
                if null restExps then k primVal
                else
                  let1 (clTy, M.App (aGlob (rtMvSave cx), [primVal]), fn carrier =>
                    let
                      fun seqRest [] =
                            let1 (clTy, M.App (aGlob (rtMvRestore cx), [carrier]), k)
                        | seqRest (e :: es) =
                            lowerExp cx env allowLift false e (fn _ => seqRest es)
                    in
                      seqRest restExps
                    end)))

      | C.Values [] =>
          if mvOut then
            let val gCntRef = getMvCountRef cx in
              letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob gCntRef, cInt 0),
                k (aGlob (#gNil cx)))
            end
          else
            k (aGlob (#gNil cx))

      | C.Values [e] =>
          lowerExp cx env allowLift false e (fn res =>
            if mvOut then emitSetMvCount1 (cx, k res) else k res)

      | C.Values es =>
          lowerList cx env allowLift es (fn atoms =>
            if not mvOut then k (hd atoms)
            else
              let val n = List.length atoms in
                if n <= 256 then
                  let
                    val gCntRef = getMvCountRef cx
                    val gBuf = getMvBuf cx
                    fun storeAll (_, []) =
                          letU (prim2 ("ref_set", Ty.refTy Ty.int, Ty.int, Ty.unit, aGlob gCntRef, cInt n),
                            k (hd atoms))
                      | storeAll (i, a :: rest) =
                          letU (prim3 ("array_update", arrayTy clTy, Ty.int, clTy, Ty.unit, aGlob gBuf, cInt i, a),
                            storeAll (i + 1, rest))
                  in
                    storeAll (0, atoms)
                  end
                else
                  emitVector (clTy, aGlob (#gNil cx), atoms, fn vec =>
                    let1 (clTy, M.App (aGlob (rtValuesVec cx), [vec]), k))
              end)

      | C.If (condExp, thenExp, elseExp) =>
          let
            val j = fresh ()
            val rv = fresh ()
          in
            M.Join (j, [(rv, clTy)], k (aVar rv),
              lowerExp cx env allowLift false condExp (fn condAtom =>
                M.Case (condAtom, [
                  (Abi.tagValNil, lowerExp cx env allowLift mvOut elseExp (fn r => M.Jump (j, [r])))
                ], SOME (lowerExp cx env allowLift mvOut thenExp (fn r => M.Jump (j, [r]))))))
          end

      | C.Progn [] => finishSingle (aGlob (#gNil cx))
      | C.Progn [e] => lowerExp cx env allowLift mvOut e k
      | C.Progn (e :: rest) =>
          lowerExp cx env allowLift false e (fn _ => lowerExp cx env allowLift mvOut (C.Progn rest) k)

      | C.Let (bindings, body) =>
          let
            fun evalAll ([], acc, cont) = cont (List.rev acc)
              | evalAll ((v, C.Lam lam) :: rest, acc, cont) =
                  if not (isAssignedVar (cx, v)) then
                    evalAll (rest, (v, LeftLam lam) :: acc, cont)
                  else
                    lowerExp cx env allowLift false (C.Lam lam) (fn a =>
                      evalAll (rest, (v, LeftAtom a) :: acc, cont))
              | evalAll ((v, rhs) :: rest, acc, cont) =
                  lowerExp cx env allowLift false rhs (fn a =>
                    evalAll (rest, (v, LeftAtom a) :: acc, cont))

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
            evalAll (bindings, [], fn evaluated =>
              bindAll (evaluated, env, fn bodyEnv =>
                lowerExp cx bodyEnv allowLift mvOut body k))
          end

      | C.Labels (bindings, body) =>
          if null bindings then lowerExp cx env allowLift mvOut body k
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
                        lowerExp cx bodyEnv allowLift mvOut body k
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
              val bEnv = bindBlock (env, id, LocalBlock {joinLabel = j, wantsMV = mvOut})
            in
              M.Join (j, [(rv, clTy)], k (aVar rv),
                lowerExp cx bEnv allowLift mvOut body (fn v => M.Jump (j, [v])))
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
                      bindBlock (env, id, EscapingBlock {
                        tokenVar = tokV, aliveVar = aliveV,
                        name = C.symRefToString name, wantsMV = mvOut
                      })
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
                    M.Join (j, [(rv, clTy)], k (aVar rv),
                      M.Handle (tryExp, exVar, handlerExp))
                  end))
            end

      | C.ReturnFrom {id, value, ...} =>
          (case IntMap.find (#blocks env, id) of
             SOME (LocalBlock {joinLabel, wantsMV}) =>
               lowerExp cx env allowLift wantsMV value (fn v => M.Jump (joinLabel, [v]))
           | SOME (EscapingBlock {tokenVar, aliveVar, name, wantsMV}) =>
               lowerExp cx env allowLift wantsMV value (fn v =>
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
                             M.Raise ex))))))
           | NONE => raise LowerError ("unbound ReturnFrom block b" ^ Int.toString id))

      | C.Tagbody {id, entry, segments, escapes, ...} =>
          if null segments then
            lowerExp cx env allowLift false entry (fn _ => finishSingle (aGlob (#gNil cx)))
          else if not escapes then
            let
              val nSegs = List.length segments
              val segStamps = Vector.tabulate (nSegs, fn _ => fresh ())
              val tagIndexPairs =
                List.rev (#2 (List.foldl (fn ((tagId, _, _), (i, acc)) => (i + 1, (tagId, i) :: acc))
                                         (0, []) segments))
              val jAfter = fresh ()
              val resV = fresh ()
              val segEnv = bindTagbody (env, id,
                LocalTagbody {segFuns = segStamps, wantsReturn = NONE}, tagIndexPairs)
              val entryEnv = bindTagbody (env, id,
                LocalTagbody {segFuns = segStamps, wantsReturn = SOME jAfter}, tagIndexPairs)
              val segFdefs =
                List.rev (#2 (List.foldl (fn ((_, _, segBody), (i, acc)) =>
                  let
                    val sf = Vector.sub (segStamps, i)
                    val dummyP = fresh ()
                    fun mkNextExp () =
                      if i + 1 < nSegs then
                        M.Return (M.App (aVar (Vector.sub (segStamps, i + 1)), [M.Unit]))
                      else
                        M.Return (M.Atom (aGlob (#gNil cx)))
                    val sBody = lowerExp cx segEnv allowLift false segBody (fn _ => mkNextExp ())
                    val fdef : M.fundef = {
                      name = sf,
                      label = SOME ("cl$tb_seg$" ^ Int.toString i),
                      tyvars = [],
                      params = [(dummyP, Ty.unit)],
                      result = clTy,
                      body = sBody
                    }
                  in
                    (i + 1, fdef :: acc)
                  end) (0, []) segments))
            in
              M.Fun (segFdefs,
                M.Join (jAfter, [(resV, clTy)], finishSingle (aVar resV),
                  lowerExp cx entryEnv allowLift false entry (fn _ =>
                    let1 (clTy, M.App (aVar (Vector.sub (segStamps, 0)), [M.Unit]), fn r =>
                      M.Jump (jAfter, [r])))))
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
                    val tbEnv = bindTagbody (env, id,
                      EscapingTagbody {tokenVar = tokV, aliveVar = aliveV, segIndex = segIdxMap},
                      tagIndexPairs)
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
                            label = SOME ("cl$tb_eseg$" ^ Int.toString i),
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
                      label = SOME "cl$tb_runfrom",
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
                      label = SOME "cl$tb_driver",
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
             SOME (LocalTagbody {segFuns, wantsReturn}) =>
               (case IntMap.find (#goTargets env, segId) of
                  SOME (_, segIdx) =>
                    let val sf = Vector.sub (segFuns, segIdx) in
                      case wantsReturn of
                        NONE => M.Return (M.App (aVar sf, [M.Unit]))
                      | SOME jAfter =>
                          let1 (clTy, M.App (aVar sf, [M.Unit]), fn r => M.Jump (jAfter, [r]))
                    end
                | NONE => raise LowerError ("unknown Go segId " ^ Int.toString segId))
           | SOME (EscapingTagbody {tokenVar, aliveVar, segIndex}) =>
               (case IntMap.find (segIndex, segId) of
                  SOME segIdx =>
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
                                M.Raise ex)))))
                | NONE => raise LowerError ("unknown escaping Go segId " ^ Int.toString segId))
           | NONE => raise LowerError ("unbound Go tagbody tb" ^ Int.toString tagbodyId))

      | C.Catch (tagExp, bodyExp, _) =>
          lowerExp cx env allowLift false tagExp (fn tagAtom =>
            let1 (Ty.int, M.App (aGlob (rtCatchPush cx), [tagAtom]), fn tokAtom =>
              let
                val j = fresh ()
                val rv = fresh ()
                val exVar = fresh ()
                val tryExp =
                  lowerExp cx env allowLift mvOut bodyExp (fn v =>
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
                M.Join (j, [(rv, clTy)], k (aVar rv),
                  M.Handle (tryExp, exVar, handlerExp))
              end))

      | C.Throw (tagExp, valExp, _) =>
          lowerExp cx env allowLift false tagExp (fn tagAtom =>
            lowerExp cx env allowLift true valExp (fn valAtom =>
              emitVector (clTy, aGlob (#gNil cx), [tagAtom, valAtom], fn vec =>
                let1 (Ty.exn, M.App (aGlob (rtMakeThrowExn cx), [vec]), fn ex =>
                  M.Raise ex))))

      | C.UnwindProtect (protExp, cleanupExp, _) =>
          let
            val j = fresh ()
            val rv = fresh ()
            val exVar = fresh ()
            val cleanFun = fresh ()
            val dummyP = fresh ()
            val cleanDef : M.fundef = {
              name = cleanFun,
              label = SOME "cl$cleanup",
              tyvars = [],
              params = [(dummyP, Ty.unit)],
              result = Ty.unit,
              body = lowerExp cx env allowLift false cleanupExp (fn _ => M.Return (M.Atom M.Unit))
            }
            val tryExp =
              lowerExp cx env allowLift mvOut protExp (fn protRes =>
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
              M.Join (j, [(rv, clTy)], k (aVar rv),
                M.Handle (tryExp, exVar, handlerExp)))
          end

      | C.LoadTimeValue {id, ...} =>
          (case IntMap.find (#ltvGlobals cx, id) of
             SOME gLtv => finishSingle (aGlob gLtv)
           | NONE => raise LowerError ("missing LoadTimeValue global ltv" ^ Int.toString id))

      | C.PrimOp ("$defun", [nmExp, C.Lam lam], _) =>
          let val exportFunOpt = if allowLift then extractStaticFunName nmExp else NONE in
            lowerExp cx env allowLift false nmExp (fn nmAtom =>
              lowerLam (cx, env, allowLift, lam, exportFunOpt, fn fnAtom =>
                emitSetfFunDispatch (cx, "$defun", nmAtom, SOME fnAtom, finishSingle)))
          end

      | C.PrimOp (nm, args, _) =>
          lowerList cx env allowLift args (fn argAtoms =>
            emitPrimOp (cx, nm, argAtoms, mvOut, k))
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
      val prog = #program optRes
      val st = Abi.registerClTypes ()
      val clTy = #clTy st

      val imports : (int * Link.key * M.scheme * bool) list ref = ref []
      val importByKey : int StringMap.map ref = ref StringMap.empty
      val supportSyms : int StringMap.map ref = ref StringMap.empty
      val valDefs : M.def list ref = ref []
      val symCache : int StringMap.map ref = ref StringMap.empty
      val strCache : int StringMap.map ref = ref StringMap.empty
      val symValRefCache : int StringMap.map ref = ref StringMap.empty
      val fixCache : int StringMap.map ref = ref StringMap.empty

      val gNil = fresh ()
      val gUnbound = fresh ()
      val () = valDefs := M.Val (gUnbound, ([], clTy), M.Return (M.Atom (M.Con0 (Abi.tagValUnbound, clTy))))
                           :: M.Val (gNil, ([], clTy), M.Return (M.Atom (M.Con0 (Abi.tagValNil, clTy))))
                           :: !valDefs

      fun registerImpFun (imp as {name, key, arity, touchesMV} : imported_fun, m) =
        let
          val ks = keyStr key
          val paramTys =
            case arity of
              NONE => [vectorTy clTy]
            | SOME 0 => [Ty.unit]
            | SOME n => List.tabulate (n, fn _ => clTy)
          val fnTy =
            case paramTys of
              [t1] => Ty.arrow (t1, clTy)
            | ts => List.foldr Ty.arrow clTy ts
          val impSt =
            case StringMap.find (!importByKey, ks) of
              SOME s => s
            | NONE =>
                let val s = fresh () in
                  importByKey := StringMap.insert (!importByKey, ks, s);
                  imports := (s, key, ([], fnTy), true) :: !imports;
                  s
                end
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
        support = support,
        imports = imports,
        importByKey = importByKey,
        supportSyms = supportSyms,
        valDefs = valDefs,
        symCache = symCache,
        strCache = strCache,
        symValRefCache = symValRefCache,
        fixCache = fixCache,
        gNil = gNil,
        gUnbound = gUnbound,
        gT = fresh (),
        gSetfSym = fresh (),
        mvCountRefGlobal = ref NONE,
        mvBufGlobal = ref NONE,
        ltvGlobals = ltvGlobals,
        optRes = optRes,
        topFuns = ref [],
        topFunExports = ref [],
        exportedNames = ref StringSet.empty,
        importedFuns = importedFunMap
      }

      (* Populate real gT and gSetfSym into valDefs *)
      val tSymKey = rtInternCl cx0
      val gT = addValDef (cx0, clTy, M.Return (M.App (aGlob tSymKey, [cStr "T"])))
      val gSetfSym = addValDef (cx0, clTy, M.Return (M.App (aGlob tSymKey, [cStr "SETF"])))
      val () = #symCache cx0 := StringMap.insert (!(#symCache cx0), "COMMON-LISP\000T", gT)
      val () = #symCache cx0 := StringMap.insert (!(#symCache cx0), "COMMON-LISP\000SETF", gSetfSym)

      val cx : ctx = {
        st = #st cx0,
        support = #support cx0,
        imports = #imports cx0,
        importByKey = #importByKey cx0,
        supportSyms = #supportSyms cx0,
        valDefs = #valDefs cx0,
        symCache = #symCache cx0,
        strCache = #strCache cx0,
        symValRefCache = #symValRefCache cx0,
        fixCache = #fixCache cx0,
        gNil = gNil,
        gUnbound = gUnbound,
        gT = gT,
        gSetfSym = gSetfSym,
        mvCountRefGlobal = #mvCountRefGlobal cx0,
        mvBufGlobal = #mvBufGlobal cx0,
        ltvGlobals = #ltvGlobals cx0,
        optRes = #optRes cx0,
        topFuns = #topFuns cx0,
        topFunExports = #topFunExports cx0,
        exportedNames = #exportedNames cx0,
        importedFuns = #importedFuns cx0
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
                          label = SOME "cl$print_mv",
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

      (* Lower main program init *)
      val entryInitBody =
        lowerExp cx emptyEnv true printMV (#init prog) finishWithResult

      val entryBody =
        if printMV then emitSetMvCount1 (cx, entryInitBody) else entryInitBody

      (* Lower LoadTimeValue cells (evaluated post-order inside first Do after rt_init) *)
      fun buildLtvInits ([], tailExp) = tailExp
        | buildLtvInits ((_, gLtv, ltvForm) :: rest, tailExp) =
            lowerExp cx emptyEnv false false ltvForm (fn v =>
              letU (M.SetGlobal (gLtv, v), buildLtvInits (rest, tailExp)))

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
                  buildLtvInits (ltvOrdered, entryBody)))
          in
            List.rev (!(#valDefs cx)) @ [M.Do (doBindGlobals, initAndEntry)]
          end
        else
          let
            val doInitExp =
              wrapRtInit (
                wrapMvGlobals (
                  buildLtvInits (ltvOrdered, M.Return (M.Atom M.Unit))))
          in
            List.rev (!(#valDefs cx))
            @ [M.Do (doBindGlobals, doInitExp),
               M.Funs topFunDefs,
               M.Do ([], entryBody)]
          end
    in
      {
        mid = midProg,
        imports = List.rev (!imports),
        exports = midExports,
        funExports = funExports,
        evalReachable = #evalReachable optRes,
        clTypes = st
      }
    end

  fun compileMidUnit ({identity, lower = opts, lowered} : {identity : string, lower : options, lowered : lowered}) =
    let
      val () = if identity = "" then raise LowerError "unit identity must be non-empty" else ()
      val _ = opts
      val savedWhole = !Pass.whole
      val savedImp = !MidLint.importedScheme
      val savedKnown = !Lower.knownBefore
      fun restore () =
        (Pass.whole := savedWhole;
         MidLint.importedScheme := savedImp;
         Lower.knownBefore := savedKnown)
    in
      (let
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
                     {unit = identity,
                      number =
                        case IntMap.find (!privates, s) of
                          SOME n => n
                        | NONE =>
                            let val n = IntMap.numItems (!privates) in
                              privates := IntMap.insert (!privates, s, n); n
                            end}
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
         val fExports : exported_fun list =
           List.map (fn fe => {
             name = #name fe,
             key = {unit = identity, number = exportNumber (#exportName fe)},
             arity = #arity fe,
             touchesMV = #touchesMV fe
           }) (#funExports lowered)
       in
         restore ();
         {unit = u, funs = fExports, evalReachable = #evalReachable lowered}
       end)
      handle e => (restore (); raise e)
    end

  fun compileUnit ({identity, lower = opts} : unit_options, prog0 : C.program) =
    let
      val lowered = lower (opts, prog0)
    in
      compileMidUnit {identity = identity, lower = opts, lowered = lowered}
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

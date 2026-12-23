(* Full ANSI Common Lisp macroexpander and compile-time evaluator.

   Implements: CL_EXPAND *)
structure ClExpand :> CL_EXPAND =
struct
  structure S = ClSource
  structure P = ClPackage
  structure R = ClReader
  structure C = ClCore
  structure CL = ClCoreLint
  structure I = ClInterp
  structure LL = ClLambdaList

  exception ExpandError of S.span * string

  fun formatError (sp : S.span, msg : string) : string =
    S.formatDiagnostic (sp, "expand error", msg)

  fun fail (sp : S.span, msg : string) : 'a =
    raise ExpandError (sp, msg)

  datatype processing_mode =
      EvalLoad
    | CompileFileCTT
    | CompileFileNCT

  datatype eval_when_action =
      ActionCTT
    | ActionNCT
    | ActionEvaluate
    | ActionDiscard

  type eval_when_situations = {
    compileToplevel : bool,
    loadToplevel : bool,
    execute : bool
  }

  datatype inline_status =
      InlineDefault
    | InlineYes
    | InlineNo

  type optimize_settings = {
    speed : int,
    safety : int,
    space : int,
    debug : int,
    compilationSpeed : int
  }

  type exported_macro = {
    name : C.sym_ref,
    core : C.cl_lam
  }

  val defaultOptimize : optimize_settings = {
    speed = 1,
    safety = 1,
    space = 1,
    debug = 1,
    compilationSpeed = 1
  }

  datatype var_binding =
      VarLex of int
    | VarSpecial
    | VarSymMacro of R.spanned

  datatype fun_binding =
      FunLex of int
    | FunMacro of I.value

  datatype cross_path_step = StepCar | StepCdr | StepVec of int

  datatype ctx = Ctx of {
    pkgReg : P.registry,
    readerCfg : R.config option,
    curPkg : P.package ref,
    vm : I.vm,
    vmRef : I.vm option ref,
    activeEnvRef : env option ref,
    stampGen : int ref,
    lamIdGen : int ref,
    blockIdGen : int ref,
    tagbodyIdGen : int ref,
    segIdGen : int ref,
    ltvIdGen : int ref,
    consIdGen : int ref,
    uninternedBySymId : int IntMap.map ref,
    symByValId : ClSym.sym IntMap.map ref,
    globalMacros : I.value IntMap.map ref,
    lazyMacros : (unit -> I.value) IntMap.map ref,
    stdlibMacroIds : IntSet.set ref,
    beforeVmHook : (unit -> unit) ref,
    suppressBeforeVmHook : bool ref,
    exportedMacros : exported_macro list ref,
    globalSymMacros : R.spanned IntMap.map ref,
    globalCompilerMacros : I.value StringMap.map ref,
    globalInlines : inline_status StringMap.map ref,
    globalFtypes : R.spanned StringMap.map ref,
    globalVarTypes : R.spanned IntMap.map ref,
    globalConstants : I.value IntMap.map ref,
    customDecls : StringSet.set ref,
    globalOptimize : optimize_settings ref,
    preserveUninternedQuote : bool ref,
    sharedLabelVars : int IntMap.map ref,
    warnings : string list ref
  }

  and env = Env of {
    ctx : ctx,
    vars : var_binding IntMap.map,
    funs : fun_binding StringMap.map,
    blocks : int IntMap.map,
    tags : (int * int) StringMap.map,
    inlines : inline_status StringMap.map,
    ftypes : R.spanned StringMap.map,
    varTypes : R.spanned IntMap.map,
    ignored : IntSet.set,
    ignoredFuns : StringSet.set,
    dynExtent : IntSet.set,
    dynExtentFuns : StringSet.set,
    optimize : optimize_settings option,
    macroDepth : int
  }

  (* Opaque carriers inside ClInterp.VOpaque *)
  exception EMacroEnv of env
  exception EHostFn of I.value list -> I.value list

  type expand_result = {
    program : C.program,
    macros : exported_macro list,
    env : env,
    maxStamp : int,
    maxLamId : int,
    warnings : string list
  }

  fun unCtx (Ctx r) = r
  fun unEnv (Env r) = r

  val externalMacroHook : (ClSym.sym -> I.value option) ref = ref (fn _ => NONE)
  val externalInlineHook : (C.fun_name -> inline_status option) ref = ref (fn _ => NONE)
  val externalOpaqueStrHook : (ClSym.sym -> string option) ref = ref (fn _ => NONE)
  val externalOpaqueValHook : (ClSym.sym -> I.value option) ref = ref (fn _ => NONE)
  val externalEvalHooks : {
    evalExp : C.cl_exp -> I.outcome,
    apply : I.value * I.value list -> I.outcome,
    getMacroexpandHook : unit -> I.value option,
    getFun : C.fun_name -> I.value option,
    opaqueToSpanned : exn * S.span -> R.spanned option,
    resolveUninternedSym : int -> ClSym.sym option
  } option ref = ref NONE

  fun lookupUninternedSymById (e : env, sid : int) : (int * ClSym.sym) option =
    let val r = unCtx (#ctx (unEnv e)) in
      case IntMap.find (!(#uninternedBySymId r), sid) of
        SOME vid =>
          (case IntMap.find (!(#symByValId r), vid) of
             SOME s => SOME (vid, s)
           | NONE => NONE)
      | NONE => NONE
    end

  fun extractMacroEnv (v : I.value) : env option =
    case v of
      I.VOpaque (EMacroEnv e) => SOME e
    | _ => NONE

  fun wrapMacroEnv (e : env) : I.value =
    I.VOpaque (EMacroEnv e)

  fun setExternalMacroHook (f : ClSym.sym -> I.value option) : unit =
    externalMacroHook := f

  fun setExternalInlineHook (f : C.fun_name -> inline_status option) : unit =
    externalInlineHook := f

  fun setExternalOpaqueStrHook (f : ClSym.sym -> string option) : unit =
    externalOpaqueStrHook := f

  fun setExternalOpaqueValHook (f : ClSym.sym -> I.value option) : unit =
    externalOpaqueValHook := f

  fun datumStrOpt (form : R.spanned) : string option =
    case R.nodeOf form of
      R.SStr s => SOME s
    | R.SAtom (R.ASym sym) => (!externalOpaqueStrHook) sym
    | _ => NONE

  fun setGlobalInlineKey (e : env, fnKey : string, status : inline_status) : unit =
    let val c = unCtx (#ctx (unEnv e)) in
      #globalInlines c := StringMap.insert (!(#globalInlines c), fnKey, status)
    end

  fun funNameKey (C.FunSym sr) : string =
        "F:" ^ (case #pkg sr of NONE => "\001" | SOME p => p ^ "\000") ^ #name sr
    | funNameKey (C.FunSetf sr) : string =
        "S:" ^ (case #pkg sr of NONE => "\001" | SOME p => p ^ "\000") ^ #name sr

  fun setInlineStatus (e : env, fnName : C.fun_name, isInline : bool) : unit =
    let val c = unCtx (#ctx (unEnv e)) in
      #globalInlines c := StringMap.insert (!(#globalInlines c), funNameKey fnName,
                                             if isInline then InlineYes else InlineNo)
    end

  fun installLazyMacro (e : env, sym : ClSym.sym, thunk : unit -> I.value) : unit =
    let
      val c = unCtx (#ctx (unEnv e))
      val sid = ClSym.id sym
    in
      ClSym.setMacro (sym, true);
      #globalMacros c := IntMap.remove (!(#globalMacros c), sid);
      #lazyMacros c := IntMap.insert (!(#lazyMacros c), sid, thunk);
      #stdlibMacroIds c := IntSet.add (!(#stdlibMacroIds c), sid)
    end

  fun setBeforeVmHook (e : env, hook : unit -> unit) : unit =
    let val c = unCtx (#ctx (unEnv e)) in
      #beforeVmHook c := hook;
      I.setMissingSymbolHook (#vm c, SOME (fn () =>
        if !(#suppressBeforeVmHook c) then () else hook ()))
    end

  fun runBeforeVmHook (c : ctx) : unit =
    if !(#suppressBeforeVmHook (unCtx c)) then ()
    else (!(#beforeVmHook (unCtx c))) ()

  fun setExternalEvalHooks h =
    externalEvalHooks := h

  fun vmEvalExp (c : ctx, exp : C.cl_exp) : I.outcome =
    case !externalEvalHooks of
      SOME {evalExp, ...} => evalExp exp
    | NONE => I.evalExp (#vm (unCtx c), exp)

  fun vmApply (c : ctx, fnVal : I.value, args : I.value list) : I.outcome =
    case !externalEvalHooks of
      SOME {apply, ...} => apply (fnVal, args)
    | NONE => I.apply (#vm (unCtx c), fnVal, args)

  fun vmGetFun (c : ctx, fnm : C.fun_name) : I.value option =
    (runBeforeVmHook c;
     case !externalEvalHooks of
       SOME {getFun, ...} =>
         (case getFun fnm of
            SOME v => SOME v
          | NONE => I.getFun (#vm (unCtx c), fnm))
     | NONE => I.getFun (#vm (unCtx c), fnm))

  fun isCoreBuiltinClMacro (sym : ClSym.sym) : bool =
    ClSym.homePkgId sym = SOME ClSym.clPkgId andalso
    (case ClSym.name sym of
       "LAMBDA" => true
     | "DEFUN" => true
     | "DEFMACRO" => true
     | "DEFINE-SYMBOL-MACRO" => true
     | "DEFINE-COMPILER-MACRO" => true
     | "DECLAIM" => true
     | "DEFVAR" => true
     | "DEFPARAMETER" => true
     | "DEFCONSTANT" => true
     | "IN-PACKAGE" => true
     | "DEFPACKAGE" => true
     | "PSETQ" => true
     | _ => false)

  fun isSetfFamilyMacro (sym : ClSym.sym) : bool =
    ClSym.homePkgId sym = SOME ClSym.clPkgId andalso
    (case ClSym.name sym of
       "SETF" => true
     | "PSETF" => true
     | "SHIFTF" => true
     | "ROTATEF" => true
     | "INCF" => true
     | "DECF" => true
     | "PUSH" => true
     | "PUSHNEW" => true
     | "POP" => true
     | "REMF" => true
     | "ASSERT" => true
     | "CHECK-TYPE" => true
     | "CCASE" => true
     | "CTYPECASE" => true
     | _ => false)

  fun globalMacroFn (c : ctx, sym : ClSym.sym) : I.value option =
    let
      val r = unCtx c
      val sid = ClSym.id sym
    in
      case IntMap.find (!(#globalMacros r), sid) of
        SOME v => SOME v
      | NONE =>
          (case IntMap.find (!(#lazyMacros r), sid) of
             SOME thunk =>
               let
                 val () = if isSetfFamilyMacro sym then runBeforeVmHook c else ()
                 val () = #lazyMacros r := IntMap.remove (!(#lazyMacros r), sid)
                 val v = thunk ()
               in
                 #globalMacros r := IntMap.insert (!(#globalMacros r), sid, v);
                 SOME v
               end
           | NONE => (!externalMacroHook) sym)
    end

  fun freshFrom (r : int ref) : int =
    let val v = !r in
      r := v + 1;
      v
    end

  fun freshDown (r : int ref) : int =
    let val v = !r in
      r := v - 1;
      v
    end

  fun freshStamp (c : ctx) = freshFrom (#stampGen (unCtx c))
  fun freshLamId (c : ctx) = freshFrom (#lamIdGen (unCtx c))
  fun freshBlockId (c : ctx) = freshFrom (#blockIdGen (unCtx c))
  fun freshTagbodyId (c : ctx) = freshFrom (#tagbodyIdGen (unCtx c))
  fun freshSegId (c : ctx) = freshFrom (#segIdGen (unCtx c))
  fun freshLtvId (c : ctx) = freshFrom (#ltvIdGen (unCtx c))
  fun freshConsId (c : ctx) = freshDown (#consIdGen (unCtx c))

  (* ---- Package & symbol helpers ---- *)

  fun pkgNameOfId (reg : P.registry, pid : int) : string option =
    if pid = ClSym.clPkgId then SOME "COMMON-LISP"
    else if pid = ClSym.clUserPkgId then SOME "COMMON-LISP-USER"
    else if pid = ClSym.keywordPkgId then SOME "KEYWORD"
    else
      case List.find (fn p => P.packageId p = pid) (P.listAllPackages reg) of
        SOME p => P.packageName p
      | NONE => NONE

  fun symToRef (reg : P.registry, s : ClSym.sym) : C.sym_ref =
    if ClSym.isNil s then {pkg = SOME "COMMON-LISP", name = "NIL"}
    else if ClSym.isT s then {pkg = SOME "COMMON-LISP", name = "T"}
    else
      case ClSym.homePkgId s of
        NONE => {pkg = NONE, name = ClSym.name s}
      | SOME pid => {pkg = pkgNameOfId (reg, pid), name = ClSym.name s}

  fun clSymRef (name : string) : C.sym_ref =
    {pkg = SOME "COMMON-LISP", name = name}

  fun clIntern (reg : P.registry, name : string) : ClSym.sym =
    #1 (P.intern (reg, name, P.clPackage reg))

  fun kwIntern (reg : P.registry, name : string) : ClSym.sym =
    #1 (P.intern (reg, name, P.keywordPackage reg))

  fun isClSym (s : ClSym.sym, name : string) : bool =
    ClSym.homePkgId s = SOME ClSym.clPkgId andalso ClSym.name s = name

  fun tagKeySym (s : ClSym.sym) : string =
    "S:" ^ Int.toString (ClSym.id s)

  fun tagKeyInt (z : IntInf.int) : string =
    "I:" ^ IntInf.toString z

  fun datumSymOpt (R.Spanned (n, _)) : ClSym.sym option =
    case n of
      R.SAtom R.ANil => SOME ClSym.nilSym
    | R.SAtom R.AT => SOME ClSym.tSym
    | R.SAtom (R.ASym s) => SOME s
    | _ => NONE

  fun isNilDatum (R.Spanned (n, _)) : bool =
    case n of
      R.SAtom R.ANil => true
    | R.SAtom (R.ASym s) => ClSym.isNil s
    | _ => false

  fun unpackList (form : R.spanned) : R.spanned list * R.spanned option =
    let
      fun loop (cur as R.Spanned (n, _), acc) =
        case n of
          R.SAtom R.ANil => (List.rev acc, NONE)
        | R.SAtom (R.ASym s) =>
            if ClSym.isNil s then (List.rev acc, NONE)
            else (List.rev acc, SOME cur)
        | R.SCons (a, d) => loop (d, a :: acc)
        | _ => (List.rev acc, SOME cur)
    in
      loop (form, [])
    end

  fun unpackProperList (sp : S.span, what : string, form : R.spanned) : R.spanned list =
    case unpackList form of
      (xs, NONE) => xs
    | (_, SOME _) => fail (sp, what ^ " must be a proper list")

  fun mkSp (sp : S.span, node : R.spanned_node) : R.spanned =
    R.Spanned (node, sp)

  fun mkCons (sp : S.span, a : R.spanned, d : R.spanned) : R.spanned =
    mkSp (sp, R.SCons (a, d))

  fun mkNil (sp : S.span) : R.spanned =
    mkSp (sp, R.SAtom R.ANil)

  fun mkList (sp : S.span, xs : R.spanned list) : R.spanned =
    List.foldr (fn (a, acc) => mkCons (sp, a, acc)) (mkNil sp) xs

  fun mkSym (sp : S.span, s : ClSym.sym) : R.spanned =
    if ClSym.isNil s then mkSp (sp, R.SAtom R.ANil)
    else if ClSym.isT s then mkSp (sp, R.SAtom R.AT)
    else mkSp (sp, R.SAtom (R.ASym s))

  fun parseFunName (reg : P.registry, form : R.spanned) : C.fun_name * ClSym.sym * S.span =
    let val sp = R.spanOf form in
      case datumSymOpt form of
        SOME s => (C.FunSym (symToRef (reg, s)), s, sp)
      | NONE =>
          case unpackProperList (sp, "function name", form) of
            [h, arg] =>
              (case (datumSymOpt h, datumSymOpt arg) of
                 (SOME hs, SOME target) =>
                   if isClSym (hs, "SETF") then
                     (C.FunSetf (symToRef (reg, target)), target, sp)
                   else
                     fail (sp, "Invalid function name; expected symbol or (SETF symbol)")
               | _ => fail (sp, "Invalid function name; expected symbol or (SETF symbol)"))
          | _ => fail (sp, "Invalid function name; expected symbol or (SETF symbol)")
    end

  fun specialOperatorP (s : ClSym.sym) : bool =
    ClSym.isSpecialOp s

  fun checkBindableVar (sp : S.span, s : ClSym.sym) : unit =
    if ClSym.isNil s orelse ClSym.isT s orelse ClSym.isKeyword s orelse ClSym.isConstant s then
      fail (sp, "Cannot bind or assign constant symbol " ^ ClSym.name s)
    else ()

  fun checkNotSpecialOp (sp : S.span, s : ClSym.sym, what : string) : unit =
    if specialOperatorP s then
      fail (sp, "Cannot " ^ what ^ " special operator " ^ ClSym.name s)
    else ()

  (* ---- Datum <-> ClCore.const_datum ---- *)

  fun numLitToConst (n : R.num_lit) : C.const_datum =
    case n of
      R.NumInt z => C.CFix z
    | R.NumRat (p, q) => C.CRat (p, q)
    | R.NumSFloat r => C.CSFloat r
    | R.NumDFloat r => C.CDFloat r
    | R.NumComp (re, im) => C.CComp (numLitToConst re, numLitToConst im)

  fun hasLabels (R.Spanned (n, _)) : bool =
    case n of
      R.SLabelDef _ => true
    | R.SLabelRef _ => true
    | R.SCons (a, d) => hasLabels a orelse hasLabels d
    | R.SVec v =>
        let
          val len = Vector.length v
          fun lp i = i < len andalso (hasLabels (Vector.sub (v, i)) orelse lp (i + 1))
        in
          lp 0
        end
    | R.SArray {elems, ...} => Vector.exists hasLabels elems
    | R.SStruct {slots, ...} => List.exists (fn (_, f) => hasLabels f) slots
    | _ => false

  fun usesSharedLabel (sharedVars : int IntMap.map, R.Spanned (n, _)) : bool =
    not (IntMap.isEmpty sharedVars) andalso
    (case n of
       R.SLabelDef (id, b) =>
         Option.isSome (IntMap.find (sharedVars, id)) orelse usesSharedLabel (sharedVars, b)
     | R.SLabelRef id =>
         Option.isSome (IntMap.find (sharedVars, id))
     | R.SCons (a, d) => usesSharedLabel (sharedVars, a) orelse usesSharedLabel (sharedVars, d)
     | R.SVec v => Vector.exists (fn el => usesSharedLabel (sharedVars, el)) v
     | R.SArray {elems, ...} => Vector.exists (fn el => usesSharedLabel (sharedVars, el)) elems
     | R.SStruct {slots, ...} => List.exists (fn (_, f) => usesSharedLabel (sharedVars, f)) slots
     | _ => false)

  fun spannedToConst (reg : P.registry, sp : S.span, form : R.spanned) : C.const_datum =
    let
      fun simple (R.Spanned (n, fsp)) : C.const_datum =
        case n of
          R.SAtom R.ANil => C.CNil
        | R.SAtom R.AT => C.CT
        | R.SAtom (R.ASym s) =>
            if ClSym.isNil s then C.CNil
            else if ClSym.isT s then C.CT
            else C.CSym (symToRef (reg, s))
        | R.SAtom (R.AChar c) => C.CChar c
        | R.SAtom (R.ANum nl) => numLitToConst nl
        | R.SStr s => C.CStr s
        | R.SCons (a, d) => C.CCons (simple a, simple d)
        | R.SVec v => C.CVec (Vector.map simple v)
        | R.SBitVec bv => C.CBitVec bv
        | R.SArray {rank = 1, elems, ...} => C.CVec (Vector.map simple elems)
        | R.SArray _ => fail (fsp, "Quoted multi-dimensional #A array requires runtime support (M15)")
        | R.SPath s => C.CPath s
        | R.SStruct _ => fail (fsp, "Quoted #S structure literal requires runtime support (M16)")
        | R.SLabelDef _ => fail (fsp, "Unexpected #= label in simple constant")
        | R.SLabelRef _ => fail (fsp, "Unexpected ## label ref in simple constant")
    in
      if not (hasLabels form) then simple form
      else
        let
          val nodes : C.graph_node DynArray.t = DynArray.new (16, C.GAtom C.CNil)
          val labelMap : int IntMap.map ref = ref IntMap.empty

          fun allocNode gn =
            let val idx = DynArray.length nodes in
              DynArray.push (nodes, gn);
              idx
            end

          fun build (R.Spanned (n, fsp)) : int =
            case n of
              R.SLabelDef (id, body) =>
                let
                  val slot = allocNode (C.GAtom C.CNil)
                  val () = labelMap := IntMap.insert (!labelMap, id, slot)
                  val bodyIdx = build body
                  val bodyNode = DynArray.sub (nodes, bodyIdx)
                in
                  DynArray.update (nodes, slot, bodyNode);
                  slot
                end
            | R.SLabelRef id =>
                (case IntMap.find (!labelMap, id) of
                   SOME idx => idx
                 | NONE => fail (fsp, "Unresolved #" ^ Int.toString id ^ "# datum label"))
            | R.SCons (a, d) =>
                let
                  val slot = allocNode (C.GAtom C.CNil)
                  val aIdx = build a
                  val dIdx = build d
                in
                  DynArray.update (nodes, slot, C.GCons (aIdx, dIdx));
                  slot
                end
            | R.SVec v =>
                let
                  val slot = allocNode (C.GAtom C.CNil)
                  val idxs = Vector.map build v
                in
                  DynArray.update (nodes, slot, C.GVec idxs);
                  slot
                end
            | _ => allocNode (C.GAtom (simple (R.Spanned (n, fsp))))

          val root = build form
        in
          C.CGraph {root = root, nodes = DynArray.toVector nodes}
        end
    end

  (* ---- Spanned <-> ClInterp.value conversion ---- *)

  fun numLitToRealVal (R.NumInt z) = I.RInt z
    | numLitToRealVal (R.NumRat (p, q)) = I.RRat (Rational.make (p, q))
    | numLitToRealVal (R.NumSFloat r) = I.RSFlo r
    | numLitToRealVal (R.NumDFloat r) = I.RDFlo r
    | numLitToRealVal (R.NumComp _) = I.RInt 0

  fun realValToNumLit (I.RInt z) = R.NumInt z
    | realValToNumLit (I.RRat q) = R.NumRat (Rational.num q, Rational.den q)
    | realValToNumLit (I.RSFlo r) = R.NumSFloat r
    | realValToNumLit (I.RDFlo r) = R.NumDFloat r

  fun symToValue (c : ctx, s : ClSym.sym) : I.value =
    if ClSym.isNil s then I.VNil
    else if ClSym.isT s then I.VT
    else
      case ClSym.homePkgId s of
        SOME pid =>
          I.internSym (#vm (unCtx c), {pkg = pkgNameOfId (#pkgReg (unCtx c), pid), name = ClSym.name s})
      | NONE =>
          let
            val sid = ClSym.id s
            val r = unCtx c
          in
            case IntMap.find (!(#uninternedBySymId r), sid) of
              SOME vid => I.VSym {id = vid, pkg = NONE, name = ClSym.name s, uninterned = true}
            | NONE =>
                let val vid = ~1000000 - sid in
                  #uninternedBySymId r := IntMap.insert (!(#uninternedBySymId r), sid, vid);
                  #symByValId r := IntMap.insert (!(#symByValId r), vid, s);
                  I.VSym {id = vid, pkg = NONE, name = ClSym.name s, uninterned = true}
                end
          end

  fun valueToSym (c : ctx, sp : S.span, v : I.value) : ClSym.sym =
    let val r = unCtx c in
      case v of
        I.VNil => ClSym.nilSym
      | I.VT => ClSym.tSym
      | I.VSym {id, pkg, name, uninterned} =>
          if uninterned orelse not (Option.isSome pkg) then
            (case IntMap.find (!(#symByValId r), id) of
               SOME s => s
             | NONE =>
                 let
                   val s =
                     case !externalEvalHooks of
                       SOME {resolveUninternedSym, ...} =>
                         (case resolveUninternedSym id of
                            SOME existing => existing
                          | NONE => ClSym.makeSymbol name)
                     | NONE => ClSym.makeSymbol name
                 in
                   #symByValId r := IntMap.insert (!(#symByValId r), id, s);
                   #uninternedBySymId r := IntMap.insert (!(#uninternedBySymId r), ClSym.id s, id);
                   s
                 end)
          else
            (case pkg of
               SOME pName =>
                 (case P.findPackage (#pkgReg r, pName) of
                    SOME p => #1 (P.intern (#pkgReg r, name, p))
                  | NONE => ClSym.makeSymbol name)
             | NONE => ClSym.makeSymbol name)
      | _ => fail (sp, "Expected symbol from macro expansion, got " ^ I.valueToString v)
    end

  fun spannedToValue (c : ctx, form : R.spanned) : I.value =
    let
      val labels : I.value IntMap.map ref = ref IntMap.empty
      fun conv (R.Spanned (n, sp)) : I.value =
        case n of
          R.SAtom R.ANil => I.VNil
        | R.SAtom R.AT => I.VT
        | R.SAtom (R.ASym s) =>
            (case (!externalOpaqueValHook) s of
               SOME v => v
             | NONE => symToValue (c, s))
        | R.SAtom (R.AChar cp) => I.VChar cp
        | R.SAtom (R.ANum (R.NumInt z)) => I.VFix z
        | R.SAtom (R.ANum (R.NumRat (p, q))) => I.VRat (Rational.make (p, q))
        | R.SAtom (R.ANum (R.NumSFloat x)) => I.VSFloat x
        | R.SAtom (R.ANum (R.NumDFloat x)) => I.VDFloat x
        | R.SAtom (R.ANum (R.NumComp (re, im))) =>
            I.VComp (numLitToRealVal re, numLitToRealVal im)
        | R.SStr s => I.VStr (Array.fromList (Utf8.explode s), true)
        | R.SCons (a, d) =>
            let
              val cid = freshConsId c
              val carRef = ref I.VNil
              val cdrRef = ref I.VNil
              val cell = I.VCons {id = cid, car = carRef, cdr = cdrRef, host = ref NONE}
            in
              carRef := conv a;
              cdrRef := conv d;
              cell
            end
        | R.SVec v =>
            let val cid = freshConsId c in
              I.VVec {id = cid, elems = Array.tabulate (Vector.length v, fn i => conv (Vector.sub (v, i)))}
            end
        | R.SBitVec bv =>
            let val cid = freshConsId c in
              I.VBitVec {id = cid, bits = Array.tabulate (Vector.length bv, fn i => Vector.sub (bv, i))}
            end
        | R.SArray {dims, elems, ...} =>
            let val cid = freshConsId c in
              I.VArray {
                id = cid,
                dims = dims,
                data = Array.tabulate (Vector.length elems, fn i => conv (Vector.sub (elems, i))),
                fillPtr = ref NONE
              }
            end
        | R.SLabelDef (id, body) =>
            (case R.nodeOf body of
               R.SCons (a, d) =>
                 let
                   val cid = freshConsId c
                   val carRef = ref I.VNil
                   val cdrRef = ref I.VNil
                   val cell = I.VCons {id = cid, car = carRef, cdr = cdrRef, host = ref NONE}
                 in
                   labels := IntMap.insert (!labels, id, cell);
                   carRef := conv a;
                   cdrRef := conv d;
                   cell
                 end
             | R.SVec v =>
                 let
                   val cid = freshConsId c
                   val arr = Array.array (Vector.length v, I.VNil)
                   val vecVal = I.VVec {id = cid, elems = arr}
                   val () = labels := IntMap.insert (!labels, id, vecVal)
                   val () = Vector.appi (fn (i, el) => Array.update (arr, i, conv el)) v
                 in
                   vecVal
                 end
             | _ =>
                 let val v = conv body in
                   labels := IntMap.insert (!labels, id, v);
                   v
                 end)
        | R.SLabelRef id =>
            (case IntMap.find (!labels, id) of
               SOME v => v
             | NONE => fail (sp, "Unresolved #" ^ Int.toString id ^ "# label in macro input"))
        | R.SPath s => I.VPath s
        | R.SStruct {typeName, slots} =>
            let
              val sReaderRef : C.fun_name =
                case P.findPackage (#pkgReg (unCtx c), "COMMON-LISP") of
                  SOME p => C.FunSym (symToRef (#pkgReg (unCtx c), #1 (P.intern (#pkgReg (unCtx c), "%MAKE-STRUCT-FROM-S-READER", p))))
                | NONE => C.FunSym {pkg = SOME "COMMON-LISP", name = "%MAKE-STRUCT-FROM-S-READER"}
              fun buildPlist [] = I.VNil
                | buildPlist ((kw, vForm) :: rest) =
                    let
                      val cid1 = freshConsId c
                      val cid2 = freshConsId c
                    in
                      I.VCons {
                        id = cid1,
                        car = ref (symToValue (c, kw)),
                        cdr = ref (I.VCons {id = cid2, car = ref (conv vForm), cdr = ref (buildPlist rest), host = ref NONE}),
                        host = ref NONE
                      }
                    end
            in
              case vmGetFun (c, sReaderRef) of
                SOME fnVal =>
                  (case vmApply (c, fnVal, [symToValue (c, typeName), buildPlist slots]) of
                     I.Done (v :: _) => v
                   | I.Done [] => I.VNil
                   | _ => fail (sp, "Failed to construct #S(...) value for compile-time macro"))
              | NONE => fail (sp, "Cannot construct #S(...) for compile-time macro before defstruct is loaded")
            end
    in
      conv form
    end

  fun valueToSpanned (c : ctx, sp : S.span, root : I.value) : R.spanned =
    let
      val counts : int IntMap.map ref = ref IntMap.empty
      val seen : IntSet.set ref = ref IntSet.empty

      fun countCycles (v : I.value) : unit =
        case v of
          I.VCons {id, car, cdr, ...} =>
            let val cur = case IntMap.find (!counts, id) of SOME n => n | NONE => 0 in
              counts := IntMap.insert (!counts, id, cur + 1);
              if IntSet.member (!seen, id) then ()
              else (
                seen := IntSet.add (!seen, id);
                countCycles (!car);
                countCycles (!cdr)
              )
            end
        | I.VVec {id, elems} =>
            let val cur = case IntMap.find (!counts, id) of SOME n => n | NONE => 0 in
              counts := IntMap.insert (!counts, id, cur + 1);
              if IntSet.member (!seen, id) then ()
              else (
                seen := IntSet.add (!seen, id);
                Array.app countCycles elems
              )
            end
        | _ => ()

      (* Only emit #n= / #n# when an actual back-edge cycle exists *)
      val active : int IntMap.map ref = ref IntMap.empty
      val nextLbl = ref 1
      val emittedDefs : IntSet.set ref = ref IntSet.empty
      val _ = countCycles root

      fun build (v : I.value) : R.spanned =
        case v of
          I.VNil => mkSp (sp, R.SAtom R.ANil)
        | I.VT => mkSp (sp, R.SAtom R.AT)
        | I.VChar cp => mkSp (sp, R.SAtom (R.AChar cp))
        | I.VFix z => mkSp (sp, R.SAtom (R.ANum (R.NumInt z)))
        | I.VRat q => mkSp (sp, R.SAtom (R.ANum (R.NumRat (Rational.num q, Rational.den q))))
        | I.VSFloat r => mkSp (sp, R.SAtom (R.ANum (R.NumSFloat r)))
        | I.VDFloat r => mkSp (sp, R.SAtom (R.ANum (R.NumDFloat r)))
        | I.VComp (re, im) =>
            mkSp (sp, R.SAtom (R.ANum (R.NumComp (realValToNumLit re, realValToNumLit im))))
        | I.VSym _ => mkSp (sp, R.SAtom (R.ASym (valueToSym (c, sp, v))))
        | I.VStr (arr, _) => mkSp (sp, R.SStr (Utf8.implode (Array.foldr op:: [] arr)))
        | I.VBitVec {bits, ...} =>
            mkSp (sp, R.SBitVec (Vector.tabulate (Array.length bits, fn i => Array.sub (bits, i))))
        | I.VArray {dims, data, ...} =>
            mkSp (sp, R.SArray {
              rank = List.length dims,
              dims = dims,
              elems = Vector.tabulate (Array.length data, fn i => build (Array.sub (data, i)))
            })
        | I.VCons {id, car, cdr, ...} =>
            (case IntMap.find (!active, id) of
               SOME lbl =>
                 (emittedDefs := IntSet.add (!emittedDefs, lbl);
                  mkSp (sp, R.SLabelRef lbl))
             | NONE =>
                 let
                   val lbl = !nextLbl
                   val () = nextLbl := lbl + 1
                   val () = active := IntMap.insert (!active, id, lbl)
                   val node = mkSp (sp, R.SCons (build (!car), build (!cdr)))
                   val () = active := IntMap.remove (!active, id)
                 in
                   if IntSet.member (!emittedDefs, lbl) then
                     mkSp (sp, R.SLabelDef (lbl, node))
                   else
                     node
                 end)
        | I.VVec {id, elems} =>
            (case IntMap.find (!active, id) of
               SOME lbl =>
                 (emittedDefs := IntSet.add (!emittedDefs, lbl);
                  mkSp (sp, R.SLabelRef lbl))
             | NONE =>
                 let
                   val lbl = !nextLbl
                   val () = nextLbl := lbl + 1
                   val () = active := IntMap.insert (!active, id, lbl)
                   val node = mkSp (sp, R.SVec (Vector.tabulate (Array.length elems, fn i => build (Array.sub (elems, i)))))
                   val () = active := IntMap.remove (!active, id)
                 in
                   if IntSet.member (!emittedDefs, lbl) then
                     mkSp (sp, R.SLabelDef (lbl, node))
                   else
                     node
                 end)
        | I.VPath s => mkSp (sp, R.SPath s)
        | I.VOpaque ex =>
            (case !externalEvalHooks of
               SOME {opaqueToSpanned, ...} =>
                 (case opaqueToSpanned (ex, sp) of
                    SOME res => res
                  | NONE => fail (sp, "Macro returned non-datum value: " ^ I.valueToString v))
             | NONE => fail (sp, "Macro returned non-datum value: " ^ I.valueToString v))
        | _ => fail (sp, "Macro returned non-datum value: " ^ I.valueToString v)
    in
      build root
    end

  (* ---- Backquote expansion (CLHS section 2.4.6) ---- *)

  fun isReaderMarker (form : R.spanned, sym : ClSym.sym) : R.spanned option =
    case R.nodeOf form of
      R.SCons (head, tail) =>
        (case R.nodeOf head of
           R.SAtom (R.ASym s) =>
             if ClSym.equal (s, sym) orelse
                (not (Option.isSome (ClSym.homePkgId s)) andalso ClSym.name s = ClSym.name sym) then
               case unpackProperList (R.spanOf form, ClSym.name sym, tail) of
                 [arg] => SOME arg
               | _ => fail (R.spanOf form, "Malformed " ^ ClSym.name sym ^ " form")
             else NONE
         | _ => NONE)
    | _ => NONE

  fun isSimpleQuote (reg : P.registry, form : R.spanned) : R.spanned option =
    case R.nodeOf form of
      R.SCons (head, tail) =>
        (case datumSymOpt head of
           SOME s =>
             if isClSym (s, "QUOTE") then
               case unpackProperList (R.spanOf form, "QUOTE", tail) of
                 [arg] => SOME arg
               | _ => NONE
             else NONE
         | NONE => NONE)
    | _ => NONE

  fun isSelfEvalForBq (R.Spanned (n, _)) : bool =
    case n of
      R.SAtom R.ANil => true
    | R.SAtom R.AT => true
    | R.SAtom (R.AChar _) => true
    | R.SAtom (R.ANum _) => true
    | R.SAtom (R.ASym s) =>
        ClSym.isNil s orelse ClSym.isT s orelse ClSym.isKeyword s
        orelse String.isPrefix "$BRIDGE-OPAQUE-" (ClSym.name s)
        orelse String.isPrefix "$CF-OBJ-" (ClSym.name s)
    | R.SStr _ => true
    | R.SBitVec _ => true
    | _ => false

  fun expandBackquote (reg : P.registry, form : R.spanned) : R.spanned =
    let
      val sp = R.spanOf form
      val quoteSym = clIntern (reg, "QUOTE")
      val listSym = clIntern (reg, "LIST")
      val listStarSym = clIntern (reg, "LIST*")
      val appendSym = clIntern (reg, "APPEND")
      val vectorSym = clIntern (reg, "VECTOR")
      val applySym = clIntern (reg, "APPLY")
      val funcSym = clIntern (reg, "FUNCTION")

      fun mkQuote (qsp, d) =
        if isSelfEvalForBq d then d
        else mkList (qsp, [mkSym (qsp, quoteSym), d])

      fun isStaticQuoted (d : R.spanned) : R.spanned option =
        if isSelfEvalForBq d then SOME d
        else isSimpleQuote (reg, d)

      datatype seg =
          SegItem of R.spanned
        | SegSplice of R.spanned

      fun bqProcess (d : R.spanned) : R.spanned =
        let val dsp = R.spanOf d in
          case isReaderMarker (d, R.unquoteSym) of
            SOME inner => inner
          | NONE =>
              (case isReaderMarker (d, R.unquoteSplicingSym) of
                 SOME _ => fail (dsp, ",@ splicing unquote not inside a list or vector")
               | NONE =>
                   case isReaderMarker (d, R.unquoteNsplicingSym) of
                     SOME _ => fail (dsp, ",. splicing unquote not inside a list or vector")
                   | NONE =>
                       case isReaderMarker (d, R.quasiquoteSym) of
                         SOME inner => bqProcess (bqProcess inner)
                       | NONE =>
                           case R.nodeOf d of
                             R.SCons _ => bqList d
                           | R.SVec v => bqVec (dsp, v)
                           | _ => mkQuote (dsp, d))
        end

      and bqList (d : R.spanned) : R.spanned =
        let
          val dsp = R.spanOf d
          fun collect (cur as R.Spanned (n, csp), segs) =
            case isReaderMarker (cur, R.unquoteSym) of
              SOME inner => (List.rev segs, SOME inner)
            | NONE =>
                (case isReaderMarker (cur, R.unquoteSplicingSym) of
                   SOME _ => fail (csp, ",@ cannot appear in dotted cdr position")
                 | NONE =>
                     case isReaderMarker (cur, R.unquoteNsplicingSym) of
                       SOME _ => fail (csp, ",. cannot appear in dotted cdr position")
                     | NONE =>
                         case n of
                           R.SAtom R.ANil => (List.rev segs, NONE)
                         | R.SAtom (R.ASym s) =>
                             if ClSym.isNil s then (List.rev segs, NONE)
                             else (List.rev segs, SOME (mkQuote (csp, cur)))
                         | R.SCons (a, rest) =>
                             let
                               val seg =
                                 case isReaderMarker (a, R.unquoteSplicingSym) of
                                   SOME inner => SegSplice inner
                                 | NONE =>
                                     case isReaderMarker (a, R.unquoteNsplicingSym) of
                                       SOME inner => SegSplice inner
                                     | NONE => SegItem (bqProcess a)
                             in
                               collect (rest, seg :: segs)
                             end
                         | _ => (List.rev segs, SOME (mkQuote (csp, cur))))

          val (segs, tailOpt) = collect (d, [])
          val hasSplice = List.exists (fn SegSplice _ => true | _ => false) segs
        in
          if not hasSplice then
            let
              val itemExprs = List.map (fn SegItem e => e | SegSplice e => e) segs
              val allConst =
                List.all (fn e => Option.isSome (isStaticQuoted e)) itemExprs andalso
                (case tailOpt of NONE => true | SOME t => Option.isSome (isStaticQuoted t))
            in
              if allConst then
                let
                  val rawItems = List.map (fn e => Option.valOf (isStaticQuoted e)) itemExprs
                  val rawTail = case tailOpt of NONE => mkNil dsp | SOME t => Option.valOf (isStaticQuoted t)
                  val rawList = List.foldr (fn (a, acc) => mkCons (dsp, a, acc)) rawTail rawItems
                in
                  mkQuote (dsp, rawList)
                end
              else
                case tailOpt of
                  NONE =>
                    if null itemExprs then mkNil dsp
                    else mkList (dsp, mkSym (dsp, listSym) :: itemExprs)
                | SOME t =>
                    if null itemExprs then t
                    else mkList (dsp, mkSym (dsp, listStarSym) :: (itemExprs @ [t]))
            end
          else
            let
              fun groupRuns ([], accItems, accParts) =
                    let
                      val finalParts =
                        if null accItems then accParts
                        else mkList (dsp, mkSym (dsp, listSym) :: List.rev accItems) :: accParts
                    in
                      List.rev finalParts
                    end
                | groupRuns (SegItem e :: rest, accItems, accParts) =
                    groupRuns (rest, e :: accItems, accParts)
                | groupRuns (SegSplice e :: rest, accItems, accParts) =
                    let
                      val accParts' =
                        if null accItems then accParts
                        else mkList (dsp, mkSym (dsp, listSym) :: List.rev accItems) :: accParts
                    in
                      groupRuns (rest, [], e :: accParts')
                    end
              val parts = groupRuns (segs, [], [])
              val allParts =
                case tailOpt of
                  NONE => parts
                | SOME t => parts @ [t]
            in
              case allParts of
                [] => mkNil dsp
              | [single] => single
              | _ => mkList (dsp, mkSym (dsp, appendSym) :: allParts)
            end
        end

      and bqVec (vsp : S.span, v : R.spanned vector) : R.spanned =
        let
          val elems = Vector.foldr op:: [] v
          val listForm = mkList (vsp, elems)
          val expandedList = bqList listForm
          val hasSplice =
            List.exists (fn el =>
              Option.isSome (isReaderMarker (el, R.unquoteSplicingSym)) orelse
              Option.isSome (isReaderMarker (el, R.unquoteNsplicingSym))) elems
        in
          if not hasSplice then
            let
              val itemExprs = List.map bqProcess elems
              val allConst = List.all (fn e => Option.isSome (isStaticQuoted e)) itemExprs
            in
              if allConst then
                let val rawElems = Vector.fromList (List.map (fn e => Option.valOf (isStaticQuoted e)) itemExprs) in
                  mkQuote (vsp, mkSp (vsp, R.SVec rawElems))
                end
              else
                mkList (vsp, mkSym (vsp, vectorSym) :: itemExprs)
            end
          else
            mkList (vsp, [
              mkSym (vsp, applySym),
              mkList (vsp, [mkSym (vsp, funcSym), mkSym (vsp, vectorSym)]),
              expandedList
            ])
        end
    in
      case isReaderMarker (form, R.quasiquoteSym) of
        SOME inner => bqProcess inner
      | NONE => bqProcess form
    end

  (* ---- Declarations parsing and propagation ---- *)

  datatype decl_spec =
      DeclSpecial of (ClSym.sym * S.span) list
    | DeclInline of inline_status * (C.fun_name * S.span) list
    | DeclFtype of R.spanned * (C.fun_name * S.span) list
    | DeclType of R.spanned * (ClSym.sym * S.span) list
    | DeclIgnore of bool * (bool * ClSym.sym * C.fun_name option * S.span) list
    | DeclDynExtent of (bool * ClSym.sym * C.fun_name option * S.span) list
    | DeclOptimize of (string * int) list
    | DeclDeclaration of (ClSym.sym * S.span) list

  val standardTypeHeads : string list = [
    "AND", "ARRAY", "ATOM", "BASE-CHAR", "BASE-STRING", "BIGNUM", "BIT", "BIT-VECTOR",
    "BOOLEAN", "CHARACTER", "COMPILED-FUNCTION", "COMPLEX", "CONS", "DOUBLE-FLOAT",
    "EQL", "EXTENDED-CHAR", "FIXNUM", "FLOAT", "FUNCTION", "HASH-TABLE", "INTEGER",
    "KEYWORD", "LIST", "LONG-FLOAT", "MEMBER", "MOD", "NIL", "NOT", "NULL", "NUMBER",
    "OR", "PACKAGE", "PATHNAME", "RANDOM-STATE", "RATIO", "RATIONAL", "READTABLE",
    "REAL", "RESTART", "SATISFIES", "SEQUENCE", "SHORT-FLOAT", "SIGNED-BYTE",
    "SIMPLE-ARRAY", "SIMPLE-BASE-STRING", "SIMPLE-BIT-VECTOR", "SIMPLE-STRING",
    "SIMPLE-VECTOR", "SINGLE-FLOAT", "STANDARD-CHAR", "STREAM", "STRING", "SYMBOL",
    "T", "UNSIGNED-BYTE", "VALUES", "VECTOR"
  ]

  fun isStandardTypeHead (s : ClSym.sym) : bool =
    ClSym.homePkgId s = SOME ClSym.clPkgId andalso
    List.exists (fn n => n = ClSym.name s) standardTypeHeads

  fun parseIgnoreTarget (reg : P.registry, item : R.spanned) : bool * ClSym.sym * C.fun_name option * S.span =
    let val sp = R.spanOf item in
      case datumSymOpt item of
        SOME s => (false, s, NONE, sp)
      | NONE =>
          case unpackProperList (sp, "declaration target", item) of
            [h, fnForm] =>
              (case datumSymOpt h of
                 SOME hs =>
                   if isClSym (hs, "FUNCTION") then
                     let val (fnNm, s, _) = parseFunName (reg, fnForm) in
                       (true, s, SOME fnNm, sp)
                     end
                   else fail (sp, "Invalid declaration target; expected symbol or (FUNCTION name)")
               | NONE => fail (sp, "Invalid declaration target"))
          | _ => fail (sp, "Invalid declaration target")
    end

  fun parseDeclSpec (e : env, isProclaim : bool, specForm : R.spanned) : decl_spec list =
    let
      val reg = #pkgReg (unCtx (#ctx (unEnv e)))
      val sp = R.spanOf specForm
      val items = unpackProperList (sp, "declaration specifier", specForm)
    in
      case items of
        [] => fail (sp, "Empty declaration specifier")
      | head :: rest =>
          let
            fun symList () =
              List.map (fn x =>
                case datumSymOpt x of
                  SOME s => (s, R.spanOf x)
                | NONE => fail (R.spanOf x, "Expected variable symbol in declaration")) rest
            fun funList () =
              List.map (fn x =>
                let val (fnNm, _, fsp) = parseFunName (reg, x) in (fnNm, fsp) end) rest
            fun compoundTypeDeclOpt () =
              case R.nodeOf head of
                R.SCons (tHead, _) =>
                  (case datumSymOpt tHead of
                     SOME _ => SOME [DeclType (head, symList ())]
                   | NONE => NONE)
              | _ => NONE
          in
            case datumSymOpt head of
              NONE =>
                (case compoundTypeDeclOpt () of
                   SOME ds => ds
                 | NONE => fail (R.spanOf head, "Declaration identifier must be a symbol"))
            | SOME hSym =>
                let
                in
            if isClSym (hSym, "SPECIAL") then
              [DeclSpecial (symList ())]
            else if isClSym (hSym, "INLINE") then
              [DeclInline (InlineYes, funList ())]
            else if isClSym (hSym, "NOTINLINE") then
              [DeclInline (InlineNo, funList ())]
            else if isClSym (hSym, "FTYPE") then
              (case rest of
                 tySpec :: fnForms =>
                   [DeclFtype (tySpec, List.map (fn x =>
                      let val (fnNm, _, fsp) = parseFunName (reg, x) in (fnNm, fsp) end) fnForms)]
               | [] => fail (sp, "FTYPE declaration requires a type specifier"))
            else if isClSym (hSym, "TYPE") then
              (case rest of
                 tySpec :: varForms =>
                   [DeclType (tySpec, List.map (fn x =>
                      case datumSymOpt x of
                        SOME s => (s, R.spanOf x)
                      | NONE => fail (R.spanOf x, "Expected variable symbol in TYPE declaration")) varForms)]
               | [] => fail (sp, "TYPE declaration requires a type specifier"))
            else if isClSym (hSym, "IGNORE") then
              [DeclIgnore (true, List.map (fn x => parseIgnoreTarget (reg, x)) rest)]
            else if isClSym (hSym, "IGNORABLE") then
              [DeclIgnore (false, List.map (fn x => parseIgnoreTarget (reg, x)) rest)]
            else if isClSym (hSym, "DYNAMIC-EXTENT") then
              [DeclDynExtent (List.map (fn x => parseIgnoreTarget (reg, x)) rest)]
            else if isClSym (hSym, "OPTIMIZE") then
              let
                fun parseOptItem x =
                  let val xsp = R.spanOf x in
                    case datumSymOpt x of
                      SOME q =>
                        if isClSym (q, "SPEED") orelse isClSym (q, "SAFETY") orelse
                           isClSym (q, "SPACE") orelse isClSym (q, "DEBUG") orelse
                           isClSym (q, "COMPILATION-SPEED") then
                          (ClSym.name q, 3)
                        else fail (xsp, "Unknown OPTIMIZE quality " ^ ClSym.name q)
                    | NONE =>
                        case unpackProperList (xsp, "OPTIMIZE pair", x) of
                          [qForm, vForm] =>
                            let
                              val qSym =
                                case datumSymOpt qForm of
                                  SOME s => s
                                | NONE => fail (R.spanOf qForm, "OPTIMIZE quality must be a symbol")
                              val qName =
                                if isClSym (qSym, "SPEED") orelse isClSym (qSym, "SAFETY") orelse
                                   isClSym (qSym, "SPACE") orelse isClSym (qSym, "DEBUG") orelse
                                   isClSym (qSym, "COMPILATION-SPEED") then
                                  ClSym.name qSym
                                else fail (R.spanOf qForm, "Unknown OPTIMIZE quality " ^ ClSym.name qSym)
                              val qVal =
                                case R.nodeOf vForm of
                                  R.SAtom (R.ANum (R.NumInt z)) =>
                                    if z >= 0 andalso z <= 3 then IntInf.toInt z
                                    else fail (R.spanOf vForm, "OPTIMIZE level must be 0..3")
                                | _ => fail (R.spanOf vForm, "OPTIMIZE level must be integer 0..3")
                            in
                              (qName, qVal)
                            end
                        | _ => fail (xsp, "Malformed OPTIMIZE quality specification")
                  end
              in
                [DeclOptimize (List.map parseOptItem rest)]
              end
            else if isClSym (hSym, "DECLARATION") then
              if not isProclaim then
                fail (sp, "DECLARATION specifier is only valid in PROCLAIM or DECLAIM")
              else
                [DeclDeclaration (symList ())]
            else if isStandardTypeHead hSym then
              [DeclType (head, symList ())]
            else if StringSet.member (!(#customDecls (unCtx (#ctx (unEnv e)))), ClSym.name hSym) then
              []
            else
              let
                val w = #warnings (unCtx (#ctx (unEnv e)))
              in
                w := ("Unknown declaration specifier " ^ ClSym.name hSym) :: !w;
                []
              end
                end
          end
    end

  fun applyOptimize (opt : optimize_settings, pairs : (string * int) list) : optimize_settings =
    List.foldl (fn ((q, v), o0) =>
      {
        speed = if q = "SPEED" then v else #speed o0,
        safety = if q = "SAFETY" then v else #safety o0,
        space = if q = "SPACE" then v else #space o0,
        debug = if q = "DEBUG" then v else #debug o0,
        compilationSpeed = if q = "COMPILATION-SPEED" then v else #compilationSpeed o0
      }) opt pairs

  fun isDeclareForm (form : R.spanned) : bool =
    case R.nodeOf form of
      R.SCons (head, _) =>
        (case datumSymOpt head of
           SOME s => isClSym (s, "DECLARE")
         | NONE => false)
    | _ => false

  fun parseBody (e : env, allowDoc : bool, forms : R.spanned list) : {
    decls : decl_spec list,
    specialBoundSet : IntSet.set,
    doc : string option,
    body : R.spanned list
  } =
    let
      fun loop ([], docOpt, accDecls) =
            {decls = List.rev accDecls, doc = docOpt, body = []}
        | loop (f :: fs, docOpt, accDecls) =
            if isDeclareForm f then
              let
                val tail = case R.nodeOf f of R.SCons (_, t) => t | _ => mkNil (R.spanOf f)
                val specs = unpackProperList (R.spanOf f, "DECLARE", tail)
                val parsed = List.concat (List.map (fn s => parseDeclSpec (e, false, s)) specs)
              in
                loop (fs, docOpt, List.rev parsed @ accDecls)
              end
            else if allowDoc andalso not (Option.isSome docOpt) andalso not (null fs) then
              case datumStrOpt f of
                SOME s => loop (fs, SOME s, accDecls)
              | NONE => {decls = List.rev accDecls, doc = docOpt, body = f :: fs}
            else
              {decls = List.rev accDecls, doc = docOpt, body = f :: fs}
      val {decls, doc, body} = loop (forms, NONE, [])
      val specSet =
        List.foldl (fn (d, s) =>
          case d of
            DeclSpecial vs => List.foldl (fn ((sym, _), acc) => IntSet.add (acc, ClSym.id sym)) s vs
          | _ => s) IntSet.empty decls
    in
      {decls = decls, specialBoundSet = specSet, doc = doc, body = body}
    end

  fun makeEnvFromCtx (c : ctx) : env =
    Env {
      ctx = c, vars = IntMap.empty, funs = StringMap.empty,
      blocks = IntMap.empty, tags = StringMap.empty,
      inlines = StringMap.empty, ftypes = StringMap.empty, varTypes = IntMap.empty,
      ignored = IntSet.empty, ignoredFuns = StringSet.empty,
      dynExtent = IntSet.empty, dynExtentFuns = StringSet.empty,
      optimize = NONE, macroDepth = 0
    }

  fun setEnvVars (Env r, v) =
    Env {ctx = #ctx r, vars = v, funs = #funs r, blocks = #blocks r, tags = #tags r,
         inlines = #inlines r, ftypes = #ftypes r, varTypes = #varTypes r,
         ignored = #ignored r, ignoredFuns = #ignoredFuns r,
         dynExtent = #dynExtent r, dynExtentFuns = #dynExtentFuns r,
         optimize = #optimize r, macroDepth = #macroDepth r}

  fun setEnvFuns (Env r, v) =
    Env {ctx = #ctx r, vars = #vars r, funs = v, blocks = #blocks r, tags = #tags r,
         inlines = #inlines r, ftypes = #ftypes r, varTypes = #varTypes r,
         ignored = #ignored r, ignoredFuns = #ignoredFuns r,
         dynExtent = #dynExtent r, dynExtentFuns = #dynExtentFuns r,
         optimize = #optimize r, macroDepth = #macroDepth r}

  fun setEnvBlocks (Env r, v) =
    Env {ctx = #ctx r, vars = #vars r, funs = #funs r, blocks = v, tags = #tags r,
         inlines = #inlines r, ftypes = #ftypes r, varTypes = #varTypes r,
         ignored = #ignored r, ignoredFuns = #ignoredFuns r,
         dynExtent = #dynExtent r, dynExtentFuns = #dynExtentFuns r,
         optimize = #optimize r, macroDepth = #macroDepth r}

  fun setEnvTags (Env r, v) =
    Env {ctx = #ctx r, vars = #vars r, funs = #funs r, blocks = #blocks r, tags = v,
         inlines = #inlines r, ftypes = #ftypes r, varTypes = #varTypes r,
         ignored = #ignored r, ignoredFuns = #ignoredFuns r,
         dynExtent = #dynExtent r, dynExtentFuns = #dynExtentFuns r,
         optimize = #optimize r, macroDepth = #macroDepth r}

  fun setEnvInlines (Env r, v) =
    Env {ctx = #ctx r, vars = #vars r, funs = #funs r, blocks = #blocks r, tags = #tags r,
         inlines = v, ftypes = #ftypes r, varTypes = #varTypes r,
         ignored = #ignored r, ignoredFuns = #ignoredFuns r,
         dynExtent = #dynExtent r, dynExtentFuns = #dynExtentFuns r,
         optimize = #optimize r, macroDepth = #macroDepth r}

  fun setEnvFtypes (Env r, v) =
    Env {ctx = #ctx r, vars = #vars r, funs = #funs r, blocks = #blocks r, tags = #tags r,
         inlines = #inlines r, ftypes = v, varTypes = #varTypes r,
         ignored = #ignored r, ignoredFuns = #ignoredFuns r,
         dynExtent = #dynExtent r, dynExtentFuns = #dynExtentFuns r,
         optimize = #optimize r, macroDepth = #macroDepth r}

  fun setEnvVarTypes (Env r, v) =
    Env {ctx = #ctx r, vars = #vars r, funs = #funs r, blocks = #blocks r, tags = #tags r,
         inlines = #inlines r, ftypes = #ftypes r, varTypes = v,
         ignored = #ignored r, ignoredFuns = #ignoredFuns r,
         dynExtent = #dynExtent r, dynExtentFuns = #dynExtentFuns r,
         optimize = #optimize r, macroDepth = #macroDepth r}

  fun setEnvIgnored (Env r, vs, fs) =
    Env {ctx = #ctx r, vars = #vars r, funs = #funs r, blocks = #blocks r, tags = #tags r,
         inlines = #inlines r, ftypes = #ftypes r, varTypes = #varTypes r,
         ignored = vs, ignoredFuns = fs,
         dynExtent = #dynExtent r, dynExtentFuns = #dynExtentFuns r,
         optimize = #optimize r, macroDepth = #macroDepth r}

  fun setEnvDynExtent (Env r, vs, fs) =
    Env {ctx = #ctx r, vars = #vars r, funs = #funs r, blocks = #blocks r, tags = #tags r,
         inlines = #inlines r, ftypes = #ftypes r, varTypes = #varTypes r,
         ignored = #ignored r, ignoredFuns = #ignoredFuns r,
         dynExtent = vs, dynExtentFuns = fs,
         optimize = #optimize r, macroDepth = #macroDepth r}

  fun setEnvOptimize (Env r, v) =
    Env {ctx = #ctx r, vars = #vars r, funs = #funs r, blocks = #blocks r, tags = #tags r,
         inlines = #inlines r, ftypes = #ftypes r, varTypes = #varTypes r,
         ignored = #ignored r, ignoredFuns = #ignoredFuns r,
         dynExtent = #dynExtent r, dynExtentFuns = #dynExtentFuns r,
         optimize = v, macroDepth = #macroDepth r}

  fun setEnvMacroDepth (Env r, v) =
    Env {ctx = #ctx r, vars = #vars r, funs = #funs r, blocks = #blocks r, tags = #tags r,
         inlines = #inlines r, ftypes = #ftypes r, varTypes = #varTypes r,
         ignored = #ignored r, ignoredFuns = #ignoredFuns r,
         dynExtent = #dynExtent r, dynExtentFuns = #dynExtentFuns r,
         optimize = #optimize r, macroDepth = v}

  fun applyFreeDecls (e : env, boundVarIds : IntSet.set, decls : decl_spec list) : env =
    let
      val r = unEnv e
      fun step (d, curEnv as Env cur) =
        case d of
          DeclSpecial vs =>
            let
              val vars' =
                List.foldl (fn ((sym, sp), m) =>
                  if IntSet.member (boundVarIds, ClSym.id sym) then m
                  else
                    case IntMap.find (m, ClSym.id sym) of
                      SOME (VarSymMacro _) =>
                        fail (sp, "Cannot declare symbol-macro " ^ ClSym.name sym ^ " SPECIAL")
                    | _ => IntMap.insert (m, ClSym.id sym, VarSpecial))
                (#vars cur) vs
            in
              setEnvVars (curEnv, vars')
            end
        | DeclInline (status, fns) =>
            let
              val inlines' = List.foldl (fn ((fnNm, _), m) =>
                StringMap.insert (m, funNameKey fnNm, status)) (#inlines cur) fns
            in
              setEnvInlines (curEnv, inlines')
            end
        | DeclFtype (tySpec, fns) =>
            let
              val ftypes' = List.foldl (fn ((fnNm, _), m) =>
                StringMap.insert (m, funNameKey fnNm, tySpec)) (#ftypes cur) fns
            in
              setEnvFtypes (curEnv, ftypes')
            end
        | DeclType (tySpec, vs) =>
            let
              val vt' = List.foldl (fn ((sym, _), m) =>
                IntMap.insert (m, ClSym.id sym, tySpec)) (#varTypes cur) vs
            in
              setEnvVarTypes (curEnv, vt')
            end
        | DeclIgnore (_, targets) =>
            let
              val (igV', igF') =
                List.foldl (fn ((isFun, sym, fnOpt, _), (vs, fs)) =>
                  if isFun then
                    case fnOpt of
                      SOME fnNm => (vs, StringSet.add (fs, funNameKey fnNm))
                    | NONE => (vs, fs)
                  else
                    (IntSet.add (vs, ClSym.id sym), fs))
                (#ignored cur, #ignoredFuns cur) targets
            in
              setEnvIgnored (curEnv, igV', igF')
            end
        | DeclDynExtent targets =>
            let
              val (deV', deF') =
                List.foldl (fn ((isFun, sym, fnOpt, _), (vs, fs)) =>
                  if isFun then
                    case fnOpt of
                      SOME fnNm => (vs, StringSet.add (fs, funNameKey fnNm))
                    | NONE => (vs, fs)
                  else
                    (IntSet.add (vs, ClSym.id sym), fs))
                (#dynExtent cur, #dynExtentFuns cur) targets
            in
              setEnvDynExtent (curEnv, deV', deF')
            end
        | DeclOptimize pairs =>
            let
              val curOpt =
                case #optimize cur of
                  SOME o0 => o0
                | NONE => !(#globalOptimize (unCtx (#ctx cur)))
            in
              setEnvOptimize (curEnv, SOME (applyOptimize (curOpt, pairs)))
            end
        | DeclDeclaration _ => curEnv
    in
      List.foldl step e decls
    end

  fun applyGlobalDecl (e : env, d : decl_spec) : ClSym.sym list =
    let val c = unCtx (#ctx (unEnv e)) in
      case d of
        DeclSpecial vs =>
          (List.app (fn (sym, sp) => (
             if ClSym.isConstant sym then
               fail (sp, "Cannot proclaim constant symbol " ^ ClSym.name sym ^ " SPECIAL")
             else ();
             ClSym.setSpecial (sym, true)
           )) vs;
           List.map #1 vs)
      | DeclInline (status, fns) =>
          (List.app (fn (fnNm, _) =>
             #globalInlines c := StringMap.insert (!(#globalInlines c), funNameKey fnNm, status)) fns;
           [])
      | DeclFtype (tySpec, fns) =>
          (List.app (fn (fnNm, _) =>
             #globalFtypes c := StringMap.insert (!(#globalFtypes c), funNameKey fnNm, tySpec)) fns;
           [])
      | DeclType (tySpec, vs) =>
          (List.app (fn (sym, _) =>
             #globalVarTypes c := IntMap.insert (!(#globalVarTypes c), ClSym.id sym, tySpec)) vs;
           [])
      | DeclOptimize pairs =>
          (#globalOptimize c := applyOptimize (!(#globalOptimize c), pairs); [])
      | DeclDeclaration syms =>
          (List.app (fn (sym, _) =>
             #customDecls c := StringSet.add (!(#customDecls c), ClSym.name sym)) syms;
           [])
      | DeclIgnore _ => []
      | DeclDynExtent _ => []
    end

  (* ---- Environment queries ---- *)

  fun pkgRegistry (e : env) = #pkgReg (unCtx (#ctx (unEnv e)))
  fun currentPackage (e : env) = !(#curPkg (unCtx (#ctx (unEnv e))))
  fun setCurrentPackage (e : env, pkg : P.package) : env =
    let val c = unCtx (#ctx (unEnv e)) in
      #curPkg c := pkg;
      (case #readerCfg c of SOME cfg => #package cfg := pkg | NONE => ());
      e
    end
  fun interpVm (e : env) = #vm (unCtx (#ctx (unEnv e)))

  fun syncReaderConfig (e : env, srcCfg : R.config) : unit =
    let val c = unCtx (#ctx (unEnv e)) in
      #curPkg c := !(#package srcCfg);
      case #readerCfg c of
        NONE => ()
      | SOME dstCfg =>
          (#readtable dstCfg := !(#readtable srcCfg);
           #package dstCfg := !(#package srcCfg);
           #readBase dstCfg := !(#readBase srcCfg);
           #readSuppress dstCfg := !(#readSuppress srcCfg);
           #defaultFloatFormat dstCfg := !(#defaultFloatFormat srcCfg);
           #readEval dstCfg := !(#readEval srcCfg))
    end

  fun undefGlobalMacro (e : env, sym : ClSym.sym) : unit =
    let
      val c = unCtx (#ctx (unEnv e))
      val sid = ClSym.id sym
    in
      #globalMacros c := IntMap.remove (!(#globalMacros c), sid);
      #lazyMacros c := IntMap.remove (!(#lazyMacros c), sid);
      #stdlibMacroIds c := IntSet.remove (!(#stdlibMacroIds c), sid)
    end

  fun getMacroexpandHook (e : env) : I.value =
    let
      val extOpt =
        case !externalEvalHooks of
          SOME {getMacroexpandHook = f, ...} => f ()
        | NONE => NONE
    in
      case extOpt of
        SOME f => f
      | NONE =>
          (case I.getSpecial (interpVm e, clSymRef "*MACROEXPAND-HOOK*") of
             SOME f => f
           | NONE => I.VFun (I.FPrim "funcall"))
    end

  fun setMacroexpandHook (e : env, fnVal : I.value) : unit =
    I.setSpecial (interpVm e, clSymRef "*MACROEXPAND-HOOK*", fnVal)

  fun isSpecialVar (e : env, sym : ClSym.sym) : bool =
    case IntMap.find (#vars (unEnv e), ClSym.id sym) of
      SOME VarSpecial => true
    | SOME (VarLex _) => false
    | SOME (VarSymMacro _) => false
    | NONE => ClSym.isSpecial sym

  fun inlineStatus (e : env, fnName : C.fun_name) : inline_status =
    let val k = funNameKey fnName in
      case StringMap.find (#inlines (unEnv e), k) of
        SOME st => st
      | NONE =>
          case StringMap.find (!(#globalInlines (unCtx (#ctx (unEnv e)))), k) of
            SOME st => st
          | NONE =>
              case (!externalInlineHook) fnName of
                SOME st => st
              | NONE => InlineDefault
    end

  fun varTypeDecl (e : env, sym : ClSym.sym) : R.spanned option =
    case IntMap.find (#varTypes (unEnv e), ClSym.id sym) of
      SOME t => SOME t
    | NONE => IntMap.find (!(#globalVarTypes (unCtx (#ctx (unEnv e)))), ClSym.id sym)

  fun funFtypeDecl (e : env, fnName : C.fun_name) : R.spanned option =
    let val k = funNameKey fnName in
      case StringMap.find (#ftypes (unEnv e), k) of
        SOME t => SOME t
      | NONE => StringMap.find (!(#globalFtypes (unCtx (#ctx (unEnv e)))), k)
    end

  fun isIgnored (e : env, sym : ClSym.sym) : bool =
    IntSet.member (#ignored (unEnv e), ClSym.id sym)

  fun isDynamicExtent (e : env, sym : ClSym.sym) : bool =
    IntSet.member (#dynExtent (unEnv e), ClSym.id sym)

  fun optimizeSettings (e : env) : optimize_settings =
    case #optimize (unEnv e) of
      SOME opt => opt
    | NONE => !(#globalOptimize (unCtx (#ctx (unEnv e))))

  fun customDeclarations (e : env) : string list =
    StringSet.toList (!(#customDecls (unCtx (#ctx (unEnv e)))))

  (* ---- EVAL-WHEN section 3.2.3.1 matrix ---- *)

  fun evalWhenTransition (mode : processing_mode, sits : eval_when_situations) : eval_when_action =
    let
      val ct = #compileToplevel sits
      val lt = #loadToplevel sits
      val ex = #execute sits
    in
      case mode of
        EvalLoad =>
          if ex then ActionEvaluate else ActionDiscard
      | CompileFileCTT =>
          if ct andalso lt then ActionCTT
          else if ct andalso not lt then ActionEvaluate
          else if not ct andalso lt andalso ex then ActionCTT
          else if not ct andalso lt andalso not ex then ActionNCT
          else if not ct andalso not lt andalso ex then ActionEvaluate
          else ActionDiscard
      | CompileFileNCT =>
          if ct andalso lt then ActionCTT
          else if ct andalso not lt then ActionEvaluate
          else if not ct andalso lt then ActionNCT
          else ActionDiscard
    end

  (* ---- Macro & compiler-macro lookup & invocation ---- *)

  fun macroFunction (e : env, sym : ClSym.sym) : I.value option =
    let
      val reg = pkgRegistry e
      val k = funNameKey (C.FunSym (symToRef (reg, sym)))
    in
      case StringMap.find (#funs (unEnv e), k) of
        SOME (FunMacro fnVal) => SOME fnVal
      | SOME (FunLex _) => NONE
      | NONE => globalMacroFn (#ctx (unEnv e), sym)
    end

  fun compilerMacroFunction (e : env, fnName : C.fun_name) : I.value option =
    let val k = funNameKey fnName in
      case StringMap.find (#funs (unEnv e), k) of
        SOME _ => NONE (* shadowed by lexical flet/labels/macrolet *)
      | NONE => StringMap.find (!(#globalCompilerMacros (unCtx (#ctx (unEnv e)))), k)
    end

  fun invokeHookWith (e : env, sp : S.span, macroFn : I.value, formVal : I.value, isStdlib : bool) : I.value =
    let
      val c = #ctx (unEnv e)
      val _ = isStdlib
      val hookFn = getMacroexpandHook e
      val envVal = I.VOpaque (EMacroEnv e)
      val () = #activeEnvRef (unCtx c) := SOME e
    in
      case vmApply (c, hookFn, [macroFn, formVal, envVal]) of
        I.Done (res :: _) => res
      | I.Done [] => I.VNil
      | I.Uncaught cond =>
          fail (sp, "Macroexpansion error: " ^ I.valueToString cond)
      | I.StepLimit =>
          fail (sp, "Macroexpansion step limit exceeded")
    end

  fun invokeHook (e : env, sp : S.span, macroFn : I.value, formVal : I.value) : I.value =
    invokeHookWith (e, sp, macroFn, formVal, false)

  fun macroexpand1 (e : env, form : R.spanned) : R.spanned * bool =
    let
      val c = #ctx (unEnv e)
      val sp = R.spanOf form
    in
      case R.nodeOf form of
        R.SCons (head, _) =>
          (case datumSymOpt head of
             SOME hs =>
               (case macroFunction (e, hs) of
                  SOME macroFn =>
                    let
                      val isLex =
                        case StringMap.find (#funs (unEnv e), funNameKey (C.FunSym (symToRef (pkgRegistry e, hs)))) of
                          SOME (FunMacro _) => true
                        | _ => false
                      val isStd = not isLex andalso IntSet.member (!(#stdlibMacroIds (unCtx c)), ClSym.id hs)
                      val formVal = spannedToValue (c, form)
                      val resVal = invokeHookWith (e, sp, macroFn, formVal, isStd)
                    in
                      (valueToSpanned (c, sp, resVal), true)
                    end
                | NONE => (form, false))
           | NONE => (form, false))
      | _ =>
          (case datumSymOpt form of
             SOME s =>
               let
                 val expOpt =
                   case IntMap.find (#vars (unEnv e), ClSym.id s) of
                     SOME (VarSymMacro expForm) => SOME expForm
                   | SOME _ => NONE
                   | NONE => IntMap.find (!(#globalSymMacros (unCtx c)), ClSym.id s)
               in
                 case expOpt of
                   SOME expForm => (expForm, true)
                 | NONE => (form, false)
               end
           | NONE => (form, false))
    end

  fun macroexpand (e : env, form : R.spanned) : R.spanned * bool =
    let
      val maxSteps = 10000
      fun loop (cur, anyExpanded, steps) =
        if steps >= maxSteps then
          fail (R.spanOf cur, "Macroexpansion exceeded depth limit")
        else
          let val (nxt, did) = macroexpand1 (e, cur) in
            if did then loop (nxt, true, steps + 1)
            else (cur, anyExpanded)
          end
    in
      loop (form, false, 0)
    end

  fun isSameConsOrVal (I.VCons {id = a, ...}, I.VCons {id = b, ...}) : bool = a = b
    | isSameConsOrVal (I.VNil, I.VNil) = true
    | isSameConsOrVal (I.VT, I.VT) = true
    | isSameConsOrVal (I.VSym a, I.VSym b) = #id a = #id b
    | isSameConsOrVal _ = false

  fun expandCompilerMacro (e : env, form : R.spanned) : R.spanned * bool =
    let
      val c = #ctx (unEnv e)
      val reg = pkgRegistry e
      val sp = R.spanOf form
      fun tryInvoke (fnName : C.fun_name) : R.spanned * bool =
        if inlineStatus (e, fnName) = InlineNo then (form, false)
        else
          case compilerMacroFunction (e, fnName) of
            NONE => (form, false)
          | SOME cmFn =>
              let
                val formVal = spannedToValue (c, form)
                val resVal = invokeHook (e, sp, cmFn, formVal)
              in
                if isSameConsOrVal (formVal, resVal) then
                  (form, false) (* declined! *)
                else
                  (valueToSpanned (c, sp, resVal), true)
              end
    in
      case R.nodeOf form of
        R.SCons (head, tail) =>
          (case datumSymOpt head of
             SOME hs =>
               if isClSym (hs, "FUNCALL") then
                 (case unpackList tail of
                    (fnArg :: _, NONE) =>
                      (case R.nodeOf fnArg of
                         R.SCons (fh, ft) =>
                           (case datumSymOpt fh of
                              SOME fhs =>
                                if isClSym (fhs, "FUNCTION") then
                                  (case unpackProperList (R.spanOf fnArg, "FUNCTION", ft) of
                                     [nmForm] =>
                                       (case (datumSymOpt nmForm, R.nodeOf nmForm) of
                                          (SOME nm, _) => tryInvoke (C.FunSym (symToRef (reg, nm)))
                                        | (NONE, R.SCons (lh, _)) =>
                                            (case datumSymOpt lh of
                                               SOME ls =>
                                                 if isClSym (ls, "SETF") then
                                                   let val (fnNm, _, _) = parseFunName (reg, nmForm) in
                                                     tryInvoke fnNm
                                                   end
                                                 else (form, false)
                                             | NONE => (form, false))
                                        | _ => (form, false))
                                   | _ => (form, false))
                                else (form, false)
                            | NONE => (form, false))
                       | _ => (form, false))
                  | _ => (form, false))
               else if specialOperatorP hs orelse Option.isSome (macroFunction (e, hs)) then
                 (form, false)
               else
                 tryInvoke (C.FunSym (symToRef (reg, hs)))
           | NONE => (form, false))
      | _ => (form, false)
    end

  fun constantp (e : env, form : R.spanned) : bool =
    case R.nodeOf form of
      R.SAtom R.ANil => true
    | R.SAtom R.AT => true
    | R.SAtom (R.AChar _) => true
    | R.SAtom (R.ANum _) => true
    | R.SAtom (R.ASym s) =>
        (case IntMap.find (#vars (unEnv e), ClSym.id s) of
           SOME (VarSymMacro _) => false
         | _ =>
             ClSym.isNil s orelse ClSym.isT s orelse ClSym.isKeyword s orelse ClSym.isConstant s
             orelse String.isPrefix "$BRIDGE-OPAQUE-" (ClSym.name s)
             orelse String.isPrefix "$CF-OBJ-" (ClSym.name s))
    | R.SStr _ => true
    | R.SVec _ => true
    | R.SBitVec _ => true
    | R.SArray _ => true
    | R.SPath _ => true
    | R.SStruct _ => true
    | R.SCons (head, tail) =>
        (case datumSymOpt head of
           SOME hs =>
             isClSym (hs, "QUOTE") andalso
             (case unpackList tail of ([_], NONE) => true | _ => false)
         | NONE => false)
    | R.SLabelDef (_, body) => constantp (e, body)
    | R.SLabelRef _ => true

  (* ---- Built-in PrimOp mapping ---- *)

  val directPrimOps : string StringMap.map =
    List.foldl (fn ((clNm, primNm), m) => StringMap.insert (m, clNm, primNm)) StringMap.empty [
      ("NULL", "null"), ("CONSP", "consp"), ("ATOM", "atom"), ("LISTP", "listp"),
      ("SYMBOLP", "symbolp"), ("KEYWORDP", "keywordp"), ("NUMBERP", "numberp"),
      ("INTEGERP", "integerp"), ("FIXNUMP", "fixnump"), ("BIGNUMP", "bignump"),
      ("RATIOP", "ratiop"), ("RATIONALP", "rationalp"), ("REALP", "realp"),
      ("FLOATP", "floatp"), ("SHORT-FLOAT-P", "short-float-p"),
      ("SINGLE-FLOAT-P", "single-float-p"), ("DOUBLE-FLOAT-P", "double-float-p"),
      ("LONG-FLOAT-P", "long-float-p"), ("COMPLEXP", "complexp"),
      ("CHARACTERP", "characterp"), ("STRINGP", "stringp"), ("VECTORP", "vectorp"),
      ("BIT-VECTOR-P", "bit-vector-p"), ("ARRAYP", "arrayp"),
      ("FUNCTIONP", "functionp"), ("HASH-TABLE-P", "hash-table-p"),
      ("PACKAGEP", "packagep"), ("STREAMP", "streamp"), ("PATHNAMEP", "pathnamep"),
      ("READTABLEP", "readtablep"),
      ("COMPILED-FUNCTION-P", "compiled-function-p"),
      ("EQ", "eq"), ("EQL", "eql"), ("EQUAL", "equal"), ("EQUALP", "equalp"),
      ("NOT", "not"), ("IDENTITY", "identity"),
      ("CONS", "cons"), ("CAR", "car"), ("CDR", "cdr"),
      ("RPLACA", "rplaca"), ("RPLACD", "rplacd"),
      ("LIST", "list"), ("LIST*", "list*"), ("LENGTH", "length"),
      ("APPEND", "append"), ("REVERSE", "reverse"), ("NREVERSE", "nreverse"),
      ("NTH", "nth"), ("NTHCDR", "nthcdr"), ("LAST", "last"),
      ("COPY-LIST", "copy-list"), ("ENDP", "endp"),
      ("+", "+"), ("-", "-"), ("*", "*"), ("/", "/"),
      ("1+", "1+"), ("1-", "1-"), ("=", "="), ("/=", "/="),
      ("<", "<"), (">", ">"), ("<=", "<="), (">=", ">="),
      ("ZEROP", "zerop"), ("PLUSP", "plusp"), ("MINUSP", "minusp"),
      ("EVENP", "evenp"), ("ODDP", "oddp"), ("ABS", "abs"),
      ("MIN", "min"), ("MAX", "max"), ("GCD", "gcd"), ("LCM", "lcm"),
      ("FLOOR", "floor"), ("CEILING", "ceiling"), ("TRUNCATE", "truncate"), ("ROUND", "round"),
      ("MOD", "mod"), ("REM", "rem"), ("ASH", "ash"),
      ("LOGAND", "logand"), ("LOGIOR", "logior"), ("LOGXOR", "logxor"), ("LOGNOT", "lognot"),
      ("LOGBITP", "logbitp"), ("INTEGER-LENGTH", "integer-length"),
      ("NUMERATOR", "numerator"), ("DENOMINATOR", "denominator"),
      ("REALPART", "realpart"), ("IMAGPART", "imagpart"), ("COMPLEX", "complex"),
      ("FLOAT", "float"), ("RATIONAL", "rational"), ("RATIONALIZE", "rationalize"),
      ("SQRT", "sqrt"), ("EXPT", "expt"), ("EXP", "exp"), ("LOG", "log"),
      ("SIN", "sin"), ("COS", "cos"), ("TAN", "tan"),
      ("ASIN", "asin"), ("ACOS", "acos"), ("ATAN", "atan"),
      ("SINH", "sinh"), ("COSH", "cosh"), ("TANH", "tanh"),
      ("ASINH", "asinh"), ("ACOSH", "acosh"), ("ATANH", "atanh"),
      ("RANDOM", "random"), ("MAKE-RANDOM-STATE", "make-random-state"), ("RANDOM-STATE-P", "random-state-p"),
      ("CHAR-CODE", "char-code"), ("CODE-CHAR", "code-char"),
      ("CHAR=", "char="), ("CHAR<", "char<"), ("CHAR>", "char>"),
      ("CHAR<=", "char<="), ("CHAR>=", "char>="),
      ("CHAR-UPCASE", "char-upcase"), ("CHAR-DOWNCASE", "char-downcase"),
      ("CHAR", "char"), ("SCHAR", "schar"),
      ("STRING=", "string="), ("STRING-EQUAL", "string-equal"),
      ("MAKE-STRING", "make-string"), ("STRING-UPCASE", "string-upcase"),
      ("STRING-DOWNCASE", "string-downcase"),
      ("SYMBOL-NAME", "symbol-name"), ("SYMBOL-PACKAGE", "symbol-package"),
      ("MAKE-SYMBOL", "make-symbol"), ("INTERN", "intern"), ("GENSYM", "gensym"),
      ("GET", "get"), ("REMPROP", "remprop"), ("SYMBOL-PLIST", "symbol-plist"),
      ("VECTOR", "vector"), ("SVREF", "svref"), ("AREF", "aref"),
      ("MAKE-ARRAY", "make-array"),
      ("ARRAY-DIMENSION", "array-dimension"), ("ARRAY-DIMENSIONS", "array-dimensions"),
      ("ARRAY-RANK", "array-rank"), ("ARRAY-TOTAL-SIZE", "array-total-size"),
      ("ARRAY-ELEMENT-TYPE", "array-element-type"),
      ("UPGRADED-ARRAY-ELEMENT-TYPE", "upgraded-array-element-type"),
      ("ADJUSTABLE-ARRAY-P", "adjustable-array-p"),
      ("ARRAY-HAS-FILL-POINTER-P", "array-has-fill-pointer-p"),
      ("ARRAY-DISPLACEMENT", "array-displacement"),
      ("ARRAY-IN-BOUNDS-P", "array-in-bounds-p"),
      ("ARRAY-ROW-MAJOR-INDEX", "array-row-major-index"),
      ("ROW-MAJOR-AREF", "row-major-aref"),
      ("SIMPLE-VECTOR-P", "simple-vector-p"),
      ("SIMPLE-BIT-VECTOR-P", "simple-bit-vector-p"),
      ("SIMPLE-STRING-P", "simple-string-p"),
      ("%BIT-OP", "%bit-op"), ("%BIT-NOT", "%bit-not"),
      ("%ADJUST-ARRAY", "%adjust-array"),
      ("%SET-AREF", "set-aref"), ("%SET-SVREF", "set-svref"),
      ("%SET-CHAR", "set-char"), ("%SET-BIT", "set-bit"),
      ("%SET-FILL-POINTER", "set-fill-pointer"),
      ("%SET-ROW-MAJOR-AREF", "set-row-major-aref"),
      ("%SET-GETHASH", "set-gethash"),
      ("$STRUCT-INSTANCE-P", "$struct-instance-p"),
      ("$CL-INTERP-TAGGED-ARRAY-P", "$cl-interp-tagged-array-p"),
      ("$RAW-SVREF", "$raw-svref"),
      ("FILL-POINTER", "fill-pointer"), ("VECTOR-PUSH", "vector-push"),
      ("VECTOR-PUSH-EXTEND", "vector-push-extend"), ("VECTOR-POP", "vector-pop"),
      ("BIT", "bit"), ("SBIT", "sbit"),
      ("MAKE-HASH-TABLE", "make-hash-table"), ("GETHASH", "gethash"),
      ("REMHASH", "remhash"), ("CLRHASH", "clrhash"),
      ("HASH-TABLE-COUNT", "hash-table-count"), ("HASH-TABLE-TEST", "hash-table-test"),
      ("HASH-TABLE-SIZE", "hash-table-size"), ("HASH-TABLE-REHASH-SIZE", "hash-table-rehash-size"),
      ("HASH-TABLE-REHASH-THRESHOLD", "hash-table-rehash-threshold"),
      ("%HT-ENTRIES", "%ht-entries"), ("SXHASH", "sxhash"),
      ("LOGICAL-PATHNAME-P", "logical-pathname-p"),
      ("PATHNAME", "pathname"),
      ("MAKE-PATHNAME", "make-pathname"),
      ("$MAKE-PATHNAME-SPEC", "$make-pathname-spec"),
      ("PATHNAME-HOST", "pathname-host"),
      ("PATHNAME-DEVICE", "pathname-device"),
      ("PATHNAME-DIRECTORY", "pathname-directory"),
      ("PATHNAME-NAME", "pathname-name"),
      ("PATHNAME-TYPE", "pathname-type"),
      ("PATHNAME-VERSION", "pathname-version"),
      ("PARSE-NAMESTRING", "parse-namestring"),
      ("MERGE-PATHNAMES", "merge-pathnames"),
      ("NAMESTRING", "namestring"),
      ("FILE-NAMESTRING", "file-namestring"),
      ("DIRECTORY-NAMESTRING", "directory-namestring"),
      ("HOST-NAMESTRING", "host-namestring"),
      ("ENOUGH-NAMESTRING", "enough-namestring"),
      ("WILD-PATHNAME-P", "wild-pathname-p"),
      ("PATHNAME-MATCH-P", "pathname-match-p"),
      ("TRANSLATE-PATHNAME", "translate-pathname"),
      ("LOGICAL-PATHNAME", "logical-pathname"),
      ("LOGICAL-PATHNAME-TRANSLATIONS", "logical-pathname-translations"),
      ("$SET-LOGICAL-PATHNAME-TRANSLATIONS", "$set-logical-pathname-translations"),
      ("TRANSLATE-LOGICAL-PATHNAME", "translate-logical-pathname"),
      ("LOAD-LOGICAL-PATHNAME-TRANSLATIONS", "load-logical-pathname-translations"),
      ("PROBE-FILE", "probe-file"),
      ("TRUENAME", "truename"),
      ("DIRECTORY", "directory"),
      ("ENSURE-DIRECTORIES-EXIST", "ensure-directories-exist"),
      ("RENAME-FILE", "rename-file"),
      ("DELETE-FILE", "delete-file"),
      ("FILE-AUTHOR", "file-author"),
      ("FILE-WRITE-DATE", "file-write-date"),
      ("USER-HOMEDIR-PATHNAME", "user-homedir-pathname"),
      ("APPLY", "apply"), ("FUNCALL", "funcall"),
      ("VALUES", "values"), ("VALUES-LIST", "values-list"),
      ("ERROR", "error"), ("WARN", "warn"), ("BREAK", "break"),
      ("WRITE-TO-STRING", "write-to-string"),
      ("PRINC-TO-STRING", "princ-to-string"),
      ("PRIN1-TO-STRING", "prin1-to-string"),
      ("PRINT", "print"), ("PRIN1", "prin1"), ("PRINC", "princ"),
      ("TERPRI", "terpri"), ("FRESH-LINE", "fresh-line"),
      ("WRITE-CHAR", "write-char"), ("WRITE-STRING", "write-string"),
      ("WRITE-LINE", "write-line"),
      ("INPUT-STREAM-P", "input-stream-p"),
      ("OUTPUT-STREAM-P", "output-stream-p"),
      ("OPEN-STREAM-P", "open-stream-p"),
      ("INTERACTIVE-STREAM-P", "interactive-stream-p"),
      ("STREAM-ELEMENT-TYPE", "stream-element-type"),
      ("STREAM-EXTERNAL-FORMAT", "stream-external-format"),
      ("MAKE-STRING-INPUT-STREAM", "make-string-input-stream"),
      ("GET-OUTPUT-STREAM-STRING", "get-output-stream-string"),
      ("MAKE-SYNONYM-STREAM", "make-synonym-stream"),
      ("SYNONYM-STREAM-SYMBOL", "synonym-stream-symbol"),
      ("MAKE-BROADCAST-STREAM", "make-broadcast-stream"),
      ("BROADCAST-STREAM-STREAMS", "broadcast-stream-streams"),
      ("MAKE-CONCATENATED-STREAM", "make-concatenated-stream"),
      ("CONCATENATED-STREAM-STREAMS", "concatenated-stream-streams"),
      ("MAKE-TWO-WAY-STREAM", "make-two-way-stream"),
      ("TWO-WAY-STREAM-INPUT-STREAM", "two-way-stream-input-stream"),
      ("TWO-WAY-STREAM-OUTPUT-STREAM", "two-way-stream-output-stream"),
      ("MAKE-ECHO-STREAM", "make-echo-stream"),
      ("ECHO-STREAM-INPUT-STREAM", "echo-stream-input-stream"),
      ("ECHO-STREAM-OUTPUT-STREAM", "echo-stream-output-stream"),
      ("STREAM-ERROR-STREAM", "stream-error-stream"),
      ("FILE-LENGTH", "file-length"),
      ("FILE-POSITION", "file-position"),
      ("FILE-STRING-LENGTH", "file-string-length"),
      ("$STREAM-STD-VAR", "$stream-std-var"),
      ("$STREAM-CLASS-TAG", "$stream-class-tag"),
      ("$STREAM-PATHNAME-STR", "$stream-pathname-str"),
      ("$STREAM-OPEN", "$stream-open"),
      ("$STREAM-CLOSE", "$stream-close"),
      ("$STREAM-MAKE-STRING-OUTPUT", "$stream-make-string-output"),
      ("$STREAM-MAKE-BROADCAST", "$stream-make-broadcast"),
      ("$STREAM-MAKE-CONCATENATED", "$stream-make-concatenated"),
      ("$STREAM-READ-CHAR", "$stream-read-char"),
      ("$STREAM-READ-CHAR-NO-HANG", "$stream-read-char-no-hang"),
      ("$STREAM-PEEK-CHAR", "$stream-peek-char"),
      ("$STREAM-UNREAD-CHAR", "$stream-unread-char"),
      ("$STREAM-READ-LINE-PAIR", "$stream-read-line-pair"),
      ("$STREAM-LISTEN", "$stream-listen"),
      ("$STREAM-CLEAR-INPUT", "$stream-clear-input"),
      ("$STREAM-WRITE-CHAR", "$stream-write-char"),
      ("$STREAM-WRITE-STRING", "$stream-write-string"),
      ("$STREAM-WRITE-LINE", "$stream-write-line"),
      ("$STREAM-TERPRI", "$stream-terpri"),
      ("$STREAM-FRESH-LINE", "$stream-fresh-line"),
      ("$STREAM-FINISH-OUTPUT", "$stream-finish-output"),
      ("$STREAM-FORCE-OUTPUT", "$stream-force-output"),
      ("$STREAM-CLEAR-OUTPUT", "$stream-clear-output"),
      ("$STREAM-READ-BYTE", "$stream-read-byte"),
      ("$STREAM-WRITE-BYTE", "$stream-write-byte"),
      ("$STREAM-READ-SEQUENCE", "$stream-read-sequence"),
      ("$STREAM-WRITE-SEQUENCE", "$stream-write-sequence"),
      ("$STREAM-PRIN1", "$stream-prin1"),
      ("$STREAM-PRINC", "$stream-princ"),
      ("$STREAM-PRINT", "$stream-print"),
      ("GET-INTERNAL-REAL-TIME", "get-internal-real-time"),
      ("$HANDLER-BIND", "$handler-bind"),
      ("$SET-COND-HOOKS", "$set-cond-hooks"),
      ("BOUNDP", "boundp"), ("SYMBOL-VALUE", "symbol-value"), ("CONSTANTP", "constantp"),
      ("SPECIAL-OPERATOR-P", "special-operator-p"), ("GENTEMP", "gentemp"),
      ("FIND-PACKAGE", "find-package"), ("LIST-ALL-PACKAGES", "list-all-packages"),
      ("PACKAGE-NAME", "package-name"), ("PACKAGE-NICKNAMES", "package-nicknames"),
      ("PACKAGE-USE-LIST", "package-use-list"), ("PACKAGE-USED-BY-LIST", "package-used-by-list"),
      ("PACKAGE-SHADOWING-SYMBOLS", "package-shadowing-symbols"),
      ("MAKE-PACKAGE", "make-package"), ("RENAME-PACKAGE", "rename-package"),
      ("DELETE-PACKAGE", "delete-package"),
      ("FIND-SYMBOL", "find-symbol"), ("FIND-ALL-SYMBOLS", "find-all-symbols"),
      ("UNINTERN", "unintern"),
      ("EXPORT", "export"), ("UNEXPORT", "unexport"), ("IMPORT", "import"),
      ("SHADOW", "shadow"), ("SHADOWING-IMPORT", "shadowing-import"),
      ("USE-PACKAGE", "use-package"), ("UNUSE-PACKAGE", "unuse-package"),
      ("$DEFPACKAGE", "$defpackage"), ("$IN-PACKAGE", "$in-package"),
      ("$FBOUNDP", "$fboundp"), ("$FDEFINITION", "$fdefinition"), ("$SET-FDEFINITION", "$set-fdefinition"), ("$FMAKUNBOUND", "$fmakunbound"),
      ("$PROCLAIM-SPECIAL", "$proclaim-special"), ("$PROCLAIM-CONSTANT", "$proclaim-constant"),
      ("$PROCLAIM-INLINE", "$proclaim-inline"), ("$PROCLAIM-NOTINLINE", "$proclaim-notinline"),
      ("$BOUNDP", "$boundp"), ("$MAKUNBOUND", "$makunbound"),
      ("$SYMBOL-VALUE", "$symbol-value"), ("$SET-SYMBOL-VALUE", "$set-symbol-value"),
      ("$SET-SYMBOL-PLIST", "set-symbol-plist"),
      ("%CLOS-MAKE-WRAPPER", "%clos-make-wrapper"),
      ("%CLOS-WRAPPER-ID", "%clos-wrapper-id"),
      ("%CLOS-WRAPPER-OBSOLETE-P", "%clos-wrapper-obsolete-p"),
      ("%CLOS-MARK-OBSOLETE", "%clos-mark-obsolete"),
      ("%CLOS-WRAPPER-CLASS", "%clos-wrapper-class"),
      ("%CLOS-SET-WRAPPER-CLASS", "%clos-set-wrapper-class"),
      ("%CLOS-WRAPPER-CLASS-NAME", "%clos-wrapper-class-name"),
      ("%CLOS-WRAPPER-SLOT-NAMES", "%clos-wrapper-slot-names"),
      ("%CLOS-SET-WRAPPER-UPDATE-FN", "%clos-set-wrapper-update-fn"),
      ("%CLOS-MAKE-INSTANCE", "%clos-make-instance"),
      ("%CLOS-INSTANCE-P", "%clos-instance-p"),
      ("%CLOS-ENSURE-CURRENT", "%clos-ensure-current"),
      ("%CLOS-INSTANCE-WRAPPER", "%clos-instance-wrapper"),
      ("%CLOS-INSTANCE-CLASS", "%clos-instance-class"),
      ("%CLOS-INSTANCE-SLOT-COUNT", "%clos-instance-slot-count"),
      ("%CLOS-SLOT-INDEX", "%clos-slot-index"),
      ("%CLOS-SLOT-REF-OR", "%clos-slot-ref-or"),
      ("%CLOS-SLOT-SET-AT", "%clos-slot-set-at"),
      ("%CLOS-SLOT-BOUNDP-AT", "%clos-slot-boundp-at"),
      ("%CLOS-SLOT-MAKUNBOUND-AT", "%clos-slot-makunbound-at"),
      ("%CLOS-RESET-SLOTS", "%clos-reset-slots"),
      ("%CLOS-SET-FUNCALLABLE-FN", "%clos-set-funcallable-fn"),
      ("%CLOS-FUNCALLABLE-P", "%clos-funcallable-p"),
      ("%CLOS-MAKE-PIC4", "%clos-make-pic4"),
      ("%CLOS-INVALIDATE-PIC4", "%clos-invalidate-pic4"),
      ("%CLOS-PIC4-DISPATCH", "%clos-pic4-dispatch"),
      ("%EVAL-EVAL", "%eval-eval"), ("%EVAL-LOAD", "%eval-load"),
      ("%EVAL-COMPILE", "%eval-compile"), ("%EVAL-COMPILE-FILE", "%eval-compile-file"),
      ("%ENV-INTERNAL-RUN-TIME", "%env-internal-run-time"),
      ("%ENV-LOCAL-TZ", "%env-local-tz"),
      ("%ENV-SLEEP", "%env-sleep"),
      ("%ENV-CONSING-BYTES", "%env-consing-bytes"),
      ("%ENV-ROOM-STATS", "%env-room-stats"),
      ("%ENV-IMPL-VERSION", "%env-impl-version"),
      ("%ENV-MACHINE-TYPE", "%env-machine-type"),
      ("%ENV-MACHINE-VERSION", "%env-machine-version"),
      ("%ENV-MACHINE-INSTANCE", "%env-machine-instance"),
      ("%ENV-SOFTWARE-TYPE", "%env-software-type"),
      ("%ENV-SOFTWARE-VERSION", "%env-software-version"),
      ("%ENV-SHORT-SITE-NAME", "%env-short-site-name"),
      ("%ENV-LONG-SITE-NAME", "%env-long-site-name"),
      ("%ENV-PACKAGE-SYMBOLS", "%env-package-symbols"),
      ("%ENV-DISASSEMBLE", "%env-disassemble"),
      ("%ENV-ED", "%env-ed"),
      ("ALPHA-CHAR-P", "alpha-char-p"),
      ("UPPER-CASE-P", "upper-case-p"),
      ("LOWER-CASE-P", "lower-case-p"),
      ("BOTH-CASE-P", "both-case-p"),
      ("GRAPHIC-CHAR-P", "graphic-char-p"),
      ("ALPHANUMERICP", "alphanumericp"),
      ("STANDARD-CHAR-P", "standard-char-p"),
      ("CHAR-INT", "char-int"),
      ("CHAR/=", "char/="),
      ("CHAR-EQUAL", "char-equal"),
      ("CHAR-NOT-EQUAL", "char-not-equal"),
      ("CHAR-LESSP", "char-lessp"),
      ("CHAR-GREATERP", "char-greaterp"),
      ("CHAR-NOT-GREATERP", "char-not-greaterp"),
      ("CHAR-NOT-LESSP", "char-not-lessp"),
      ("%PLN-LOCAL-NICKNAMES", "%pln-local-nicknames"),
      ("%PLN-LOCALLY-NICKNAMED-BY-LIST", "%pln-locally-nicknamed-by-list"),
      ("%PLN-ADD-LOCAL-NICKNAME", "%pln-add-local-nickname"),
      ("%PLN-REMOVE-LOCAL-NICKNAME", "%pln-remove-local-nickname"),
      ("%OS-GETENV", "%os-getenv"), ("%OS-SETENV", "%os-setenv"),
      ("%OS-UNSETENV", "%os-unsetenv"), ("%OS-ENVIRON", "%os-environ"),
      ("%OS-ARGV", "%os-argv"), ("%OS-EXIT", "%os-exit"),
      ("%OS-GETCWD", "%os-getcwd"), ("%OS-CHDIR", "%os-chdir"),
      ("%OS-STAT", "%os-stat"), ("%OS-MKDIR", "%os-mkdir"),
      ("%OS-RMDIR", "%os-rmdir"), ("%OS-WAITPID", "%os-waitpid"),
      ("%OS-KILL", "%os-kill"), ("%OS-RUN-PROGRAM", "%os-run-program"),
      ("%FLOAT-SHORTEST-DIGITS", "%float-shortest-digits"),
      ("$FAST-WRITE-OBJECT", "$fast-write-object"),
      ("$FAST-WRITE-TO-STRING", "$fast-write-to-string"),
      ("$FMT-WRITE-INT", "$fmt-write-int"),
      ("$STREAM-COL", "$stream-col")
    ]

  (* ---- Core expression expansion ---- *)

  fun nullLexEnv (e : env) : env =
    let val r = unEnv e in
      setEnvMacroDepth (makeEnvFromCtx (#ctx r), #macroDepth r)
    end

  fun macroDefLexEnv (e : env) : env =
    let
      val r = unEnv e
      (* Keep macrolet, symbol-macrolet, and special declarations per CLHS section 3.8 *)
      val vars' =
        IntMap.filter (fn VarLex _ => false | _ => true) (#vars r)
      val funs' =
        StringMap.filter (fn FunLex _ => false | FunMacro _ => true) (#funs r)
    in
      Env {
        ctx = #ctx r,
        vars = vars',
        funs = funs',
        blocks = IntMap.empty,
        tags = StringMap.empty,
        inlines = #inlines r,
        ftypes = #ftypes r,
        varTypes = IntMap.empty,
        ignored = IntSet.empty,
        ignoredFuns = StringSet.empty,
        dynExtent = IntSet.empty,
        dynExtentFuns = StringSet.empty,
        optimize = #optimize r,
        macroDepth = #macroDepth r
      }
    end

  fun bindLexVar (e : env, sym : ClSym.sym, stamp : int) : env =
    setEnvVars (e, IntMap.insert (#vars (unEnv e), ClSym.id sym, VarLex stamp))

  fun bindSpecVar (e : env, sym : ClSym.sym) : env =
    setEnvVars (e, IntMap.insert (#vars (unEnv e), ClSym.id sym, VarSpecial))

  fun bindSymMacro (e : env, sym : ClSym.sym, expForm : R.spanned) : env =
    setEnvVars (e, IntMap.insert (#vars (unEnv e), ClSym.id sym, VarSymMacro expForm))

  fun bindFun (e : env, fnName : C.fun_name, binding : fun_binding) : env =
    setEnvFuns (e, StringMap.insert (#funs (unEnv e), funNameKey fnName, binding))

  fun bindBlock (e : env, sym : ClSym.sym, bid : int) : env =
    setEnvBlocks (e, IntMap.insert (#blocks (unEnv e), ClSym.id sym, bid))

  fun bindTags (e : env, tagEntries : (string * (int * int)) list) : env =
    setEnvTags (e, List.foldl (fn ((k, v), m) => StringMap.insert (m, k, v)) (#tags (unEnv e)) tagEntries)

  fun incMacroDepth (sp : S.span, e : env) : env =
    let
      val d = #macroDepth (unEnv e) + 1
    in
      if d > 10000 then fail (sp, "Symbol-macro expansion exceeded depth limit")
      else setEnvMacroDepth (e, d)
    end

  fun wrapProgn (exps : C.cl_exp list) : C.cl_exp =
    case exps of
      [] => C.Lit C.CNil
    | [x] => x
    | xs => C.Progn xs

  fun isUserUninternedSym (s : ClSym.sym) : bool =
    not (Option.isSome (ClSym.homePkgId s))
    andalso not (String.isPrefix "$BRIDGE-OPAQUE-" (ClSym.name s))
    andalso not (String.isPrefix "$CF-OBJ-" (ClSym.name s))

  fun emitSymExpr (c : ctx, reg : P.registry, s : ClSym.sym, csp : C.span) : C.cl_exp =
    if Option.isSome (!externalEvalHooks) andalso isUserUninternedSym s then (
      ignore (symToValue (c, s));
      C.PrimOp ("$expand-uninterned-sym", [C.Lit (C.CFix (IntInf.fromInt (ClSym.id s)))], csp)
    ) else
      C.Lit (C.CSym (symToRef (reg, s)))

  fun emitFunNameExpr (c : ctx, reg : P.registry, fnName : C.fun_name, blkSym : ClSym.sym, csp : C.span) : C.cl_exp =
    case fnName of
      C.FunSym _ => emitSymExpr (c, reg, blkSym, csp)
    | C.FunSetf sr =>
        if Option.isSome (!externalEvalHooks) andalso isUserUninternedSym blkSym then
          C.PrimOp ("list", [C.Lit (C.CSym (clSymRef "SETF")), emitSymExpr (c, reg, blkSym, csp)], csp)
        else
          C.Lit (C.CCons (C.CSym (clSymRef "SETF"), C.CCons (C.CSym sr, C.CNil)))

  fun emitFunRefExpr (c : ctx, reg : P.registry, fnName : C.fun_name, sym : ClSym.sym, csp : C.span) : C.cl_exp =
    if Option.isSome (!externalEvalHooks) andalso isUserUninternedSym sym then
      C.PrimOp ("$fdefinition", [emitFunNameExpr (c, reg, fnName, sym, csp)], csp)
    else
      C.FunRef fnName

  fun emitSpecRefExpr (c : ctx, reg : P.registry, s : ClSym.sym, csp : C.span) : C.cl_exp =
    if Option.isSome (!externalEvalHooks) andalso isUserUninternedSym s then
      C.PrimOp ("$symbol-value", [emitSymExpr (c, reg, s, csp)], csp)
    else
      C.SpecRef (symToRef (reg, s))

  fun emitSpecSetExpr (c : ctx, reg : P.registry, s : ClSym.sym, rhs : C.cl_exp, csp : C.span) : C.cl_exp =
    if Option.isSome (!externalEvalHooks) andalso isUserUninternedSym s then
      C.PrimOp ("$set-symbol-value", [emitSymExpr (c, reg, s, csp), rhs], csp)
    else
      C.SpecSet (symToRef (reg, s), rhs)

  fun wrapSpecBindings (c : ctx, reg : P.registry, binds : (ClSym.sym * C.cl_exp) list, body : C.cl_exp, csp : C.span) : C.cl_exp =
    if null binds then body
    else if Option.isSome (!externalEvalHooks) andalso List.exists (fn (s, _) => isUserUninternedSym s) binds then
      C.Progv (
        C.PrimOp ("list", List.map (fn (s, _) => emitSymExpr (c, reg, s, csp)) binds, csp),
        C.PrimOp ("list", List.map #2 binds, csp),
        body)
    else
      C.SpecBind (List.map (fn (s, rhs) => (symToRef (reg, s), rhs)) binds, body)

  val markEscapesLamHook : (C.cl_lam -> C.cl_lam) ref = ref (fn l => l)

  datatype fmt_param =
      FmtPInt of int
    | FmtPChar of char

  datatype fmt_op =
      FmtLit of string
    | FmtTerpri of int
    | FmtFreshLine of int
    | FmtTilde of int
    | FmtChar
    | FmtPrinc
    | FmtPrin1
    | FmtRadix of int * int * char option
    | FmtEnglishCardinal
    | FmtCondBool of fmt_op list * fmt_op list
    | FmtIter of fmt_op list
    | FmtUpward

  fun compileLambda (e : env,
                     llKind : LL.kind,
                     nameOpt : C.fun_name option,
                     blockNameOpt : ClSym.sym option,
                     llForm : R.spanned,
                     bodyForms : R.spanned list,
                     allowDoc : bool,
                     sp : S.span) : C.cl_lam =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val parsed as LL.Parsed pRec = LL.parse (llKind, reg, llForm)
      val parsedVars = LL.boundVars parsed
      val boundIds = List.foldl (fn ((s, _), acc) => IntSet.add (acc, ClSym.id s)) IntSet.empty parsedVars
      val {decls, specialBoundSet, body, ...} = parseBody (e, allowDoc, bodyForms)

      fun isSymSpecial (s : ClSym.sym) : bool =
        IntSet.member (specialBoundSet, ClSym.id s) orelse ClSym.isSpecial s

      fun symOfPat (LL.PatVar (s, _)) = s
        | symOfPat (LL.PatTree _) = fail (sp, "Unexpected nested pattern in non-destructuring lambda")

      (* Check whether any parameter before &optional/&key/&aux is special *)
      val hasSpecBeforeInit =
        List.exists (fn {pat, ...} => isSymSpecial (symOfPat pat)) (#req pRec) orelse
        List.exists (fn {pat, ...} => isSymSpecial (symOfPat pat)) (#opt pRec) orelse
        (case #rest pRec of SOME (pat, _, _) => isSymSpecial (symOfPat pat) | NONE => false) orelse
        List.exists (fn {pat, ...} => isSymSpecial (symOfPat pat)) (#key pRec)

      fun wrapBlock (bodyExp : C.cl_exp) : C.cl_exp =
        case blockNameOpt of
          NONE => bodyExp
        | SOME bSym =>
            let val bid = freshBlockId c in
              C.Block {id = bid, name = symToRef (reg, bSym), escapes = false, body = bodyExp, span = S.toCoreSpan sp}
            end

      fun envWithBlock (env0 : env) : (env * (C.cl_exp -> C.cl_exp)) =
        case blockNameOpt of
          NONE => (env0, fn x => x)
        | SOME bSym =>
            let val bid = freshBlockId c in
              (bindBlock (env0, bSym, bid),
               fn bodyExp => C.Block {id = bid, name = symToRef (reg, bSym), escapes = false, body = bodyExp, span = S.toCoreSpan sp})
            end
    in
      if not hasSpecBeforeInit andalso not (Option.isSome (#whole pRec)) andalso not (Option.isSome (#env pRec)) then
        let
          val reqStamps = List.map (fn {pat, ...} => (symOfPat pat, freshStamp c)) (#req pRec)
          val env1 = List.foldl (fn ((s, st), acc) =>
            if isSymSpecial s then bindSpecVar (acc, s) else bindLexVar (acc, s, st))
            e reqStamps

          val (env2, optSpecs) =
            List.foldl (fn (opP as {pat, suppliedP, ...}, (accEnv, accList)) =>
              let
                val s = symOfPat pat
                val initExp = expandExp (accEnv, LL.effectiveOptInit (reg, parsed, opP))
                val vSt = freshStamp c
                val spStOpt = Option.map (fn _ => freshStamp c) suppliedP
                val accEnv1 = if isSymSpecial s then bindSpecVar (accEnv, s) else bindLexVar (accEnv, s, vSt)
                val accEnv2 =
                  case (suppliedP, spStOpt) of
                    (SOME (spSym, _), SOME spSt) =>
                      if isSymSpecial spSym then bindSpecVar (accEnv1, spSym) else bindLexVar (accEnv1, spSym, spSt)
                  | _ => accEnv1
              in
                (accEnv2, accList @ [{var = vSt, init = initExp, suppliedP = spStOpt}])
              end) (env1, []) (#opt pRec)

          val (restStOpt, env3) =
            case #rest pRec of
              NONE => (NONE, env2)
            | SOME (pat, _, _) =>
                let
                  val s = symOfPat pat
                  val rSt = freshStamp c
                  val env' = if isSymSpecial s then bindSpecVar (env2, s) else bindLexVar (env2, s, rSt)
                in
                  (SOME rSt, env')
                end

          val (env4, keySpecs) =
            List.foldl (fn (kp as {key, pat, suppliedP, ...}, (accEnv, accList)) =>
              let
                val s = symOfPat pat
                val initExp = expandExp (accEnv, LL.effectiveKeyInit (reg, parsed, kp))
                val vSt = freshStamp c
                val spStOpt = Option.map (fn _ => freshStamp c) suppliedP
                val accEnv1 = if isSymSpecial s then bindSpecVar (accEnv, s) else bindLexVar (accEnv, s, vSt)
                val accEnv2 =
                  case (suppliedP, spStOpt) of
                    (SOME (spSym, _), SOME spSt) =>
                      if isSymSpecial spSym then bindSpecVar (accEnv1, spSym) else bindLexVar (accEnv1, spSym, spSt)
                  | _ => accEnv1
              in
                (accEnv2, accList @ [{key = symToRef (reg, key), var = vSt, init = initExp, suppliedP = spStOpt}])
              end) (env3, []) (#key pRec)

          val (env5, auxSpecs) =
            List.foldl (fn ({var, init, span = _}, (accEnv, accList)) =>
              let
                val initExp =
                  case init of
                    SOME ie => expandExp (accEnv, ie)
                  | NONE => C.Lit C.CNil
                val vSt = freshStamp c
                val accEnv' = if isSymSpecial var then bindSpecVar (accEnv, var) else bindLexVar (accEnv, var, vSt)
              in
                (accEnv', accList @ [{var = vSt, init = initExp}])
              end) (env4, []) (#aux pRec)

          val specBinds : (ClSym.sym * C.cl_exp) list =
            let
              fun addIfSpec (s, st, acc) =
                if isSymSpecial s then (s, C.LexRef st) :: acc else acc
              val a0 = List.foldl (fn ((s, st), acc) => addIfSpec (s, st, acc)) [] reqStamps
              val a1 = ListPair.foldl (fn ({pat, suppliedP, ...}, {var, suppliedP = spStOpt, ...}, acc) =>
                let val acc' = addIfSpec (symOfPat pat, var, acc) in
                  case (suppliedP, spStOpt) of
                    (SOME (spSym, _), SOME spSt) => addIfSpec (spSym, spSt, acc')
                  | _ => acc'
                end) a0 (#opt pRec, optSpecs)
              val a2 = case (#rest pRec, restStOpt) of (SOME (pat, _, _), SOME rSt) => addIfSpec (symOfPat pat, rSt, a1) | _ => a1
              val a3 = ListPair.foldl (fn ({pat, suppliedP, ...}, {var, suppliedP = spStOpt, ...}, acc) =>
                let val acc' = addIfSpec (symOfPat pat, var, acc) in
                  case (suppliedP, spStOpt) of
                    (SOME (spSym, _), SOME spSt) => addIfSpec (spSym, spSt, acc')
                  | _ => acc'
                end) a2 (#key pRec, keySpecs)
              val a4 = ListPair.foldl (fn ({var = vSym, ...}, {var = vSt, ...}, acc) =>
                addIfSpec (vSym, vSt, acc)) a3 (#aux pRec, auxSpecs)
            in
              List.rev a4
            end

          val (bodyEnv, wrapBlk) = envWithBlock (applyFreeDecls (env5, boundIds, decls))
          val bodyExp0 = wrapProgn (List.map (fn f => expandExp (bodyEnv, f)) body)
          val bodyExp1 = wrapBlk bodyExp0
          val bodyExp = wrapSpecBindings (c, reg, specBinds, bodyExp1, S.toCoreSpan sp)
        in
          {
            id = freshLamId c,
            name = nameOpt,
            spec = {
              req = List.map #2 reqStamps,
              opt = optSpecs,
              rest = restStOpt,
              key =
                if #hasKey pRec andalso List.null keySpecs andalso not (#allowOtherKeys pRec) then
                  [{key = {pkg = SOME "KEYWORD", name = "ALLOW-OTHER-KEYS"},
                    var = freshStamp c,
                    init = C.Lit C.CNil,
                    suppliedP = NONE}]
                else keySpecs,
              allowOtherKeys = #allowOtherKeys pRec,
              aux = auxSpecs
            },
            body = bodyExp,
            span = S.toCoreSpan sp
          }
        end
      else
        (* Special parameter precedes &optional/&key/&aux or &whole present:
           bind req params + &rest tail in lambda_spec and destructure rest in body *)
        let
          val reqStamps = List.map (fn {pat, ...} => (symOfPat pat, freshStamp c)) (#req pRec)
          val env1 = List.foldl (fn ((s, st), acc) =>
            if isSymSpecial s then bindSpecVar (acc, s) else bindLexVar (acc, s, st))
            e reqStamps
          val reqSpecBinds = List.mapPartial (fn (s, st) =>
            if isSymSpecial s then SOME (s, C.LexRef st) else NONE) reqStamps
          val restArgSt = freshStamp c
          val tailParsed = LL.Parsed {
            kind = #kind pRec,
            whole = #whole pRec,
            env = #env pRec,
            req = [],
            opt = #opt pRec,
            rest = #rest pRec,
            dottedRest = #dottedRest pRec,
            key = #key pRec,
            hasKey = #hasKey pRec,
            allowOtherKeys = #allowOtherKeys pRec,
            aux = #aux pRec,
            span = #span pRec
          }
          val hooks : env LL.compile_hooks = {
            pkgReg = reg,
            freshStamp = fn () => freshStamp c,
            compileInit = fn (ee, f) => expandExp (ee, f),
            bindSym = fn (ee, sym, st, _) =>
              if isSymSpecial sym then (bindSpecVar (ee, sym), true)
              else (bindLexVar (ee, sym, st), false),
            symRef = fn sym => symToRef (reg, sym),
            span = sp
          }
          val (bodyEnvBase, wrapBlk) = envWithBlock env1
          val bodyExp0 =
            LL.compileDestructure (
              hooks,
              tailParsed,
              {wholeExp = C.Lit C.CNil, argsExp = C.LexRef restArgSt, envExp = NONE},
              fn finalEnv =>
                let val bEnv = applyFreeDecls (finalEnv, boundIds, decls) in
                  wrapBlk (wrapProgn (List.map (fn f => expandExp (bEnv, f)) body))
                end,
              bodyEnvBase)
          val bodyExp = wrapSpecBindings (c, reg, reqSpecBinds, bodyExp0, S.toCoreSpan sp)
        in
          {
            id = freshLamId c,
            name = nameOpt,
            spec = {
              req = List.map #2 reqStamps,
              opt = [],
              rest = SOME restArgSt,
              key = [],
              allowOtherKeys = false,
              aux = []
            },
            body = bodyExp,
            span = S.toCoreSpan sp
          }
        end
    end

  and compileMacroLambda (e : env,
                          llKind : LL.kind,
                          macroSym : ClSym.sym,
                          llForm : R.spanned,
                          bodyForms : R.spanned list,
                          isCompilerMacro : bool,
                          captureLex : bool,
                          sp : S.span) : C.cl_lam * string option =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val parsed = LL.parse (llKind, reg, llForm)
      val parsedVars = LL.boundVars parsed
      val boundIds = List.foldl (fn ((s, _), acc) => IntSet.add (acc, ClSym.id s)) IntSet.empty parsedVars
      val {decls, specialBoundSet, doc, body} = parseBody (e, true, bodyForms)

      fun isSymSpecial (s : ClSym.sym) : bool =
        IntSet.member (specialBoundSet, ClSym.id s) orelse ClSym.isSpecial s

      (* Per CLHS section 3.3.4 / section 3.4.4, free SPECIAL declarations apply only to the body,
         not to &optional/&key lambda-list initforms; DEFMACRO/DEFINE-COMPILER-MACRO
         capture the enclosing lexical environment whereas MACROLET does not. *)
      val baseEnv = if captureLex then e else macroDefLexEnv e
      val formStamp = freshStamp c
      val envStamp = freshStamp c
      val bid = freshBlockId c

      val hooks : env LL.compile_hooks = {
        pkgReg = reg,
        freshStamp = fn () => freshStamp c,
        compileInit = fn (ee, f) => expandExp (ee, f),
        bindSym = fn (ee, sym, st, _) =>
          if isSymSpecial sym then (bindSpecVar (ee, sym), true)
          else (bindLexVar (ee, sym, st), false),
        symRef = fn sym => symToRef (reg, sym),
        span = sp
      }

      (* Compiler macros handle (FUNCALL #'fn ...) vs (fn ...) per CLHS section 3.2.2.1.3 *)
      val argsExp =
        if isCompilerMacro then
          let
            val funcallRef = clSymRef "FUNCALL"
            val cdrSt = freshStamp c
          in
            C.Let ([(cdrSt, C.PrimOp ("cdr", [C.LexRef formStamp], S.toCoreSpan sp))],
              C.If (
                C.PrimOp ("eq", [C.PrimOp ("car", [C.LexRef formStamp], S.toCoreSpan sp),
                                 C.Lit (C.CSym funcallRef)], S.toCoreSpan sp),
                C.PrimOp ("cdr", [C.LexRef cdrSt], S.toCoreSpan sp),
                C.LexRef cdrSt))
          end
        else
          C.PrimOp ("cdr", [C.LexRef formStamp], S.toCoreSpan sp)

      val savedShared = !(#sharedLabelVars (unCtx c))
      val () = #sharedLabelVars (unCtx c) := IntMap.empty
      val compiledBody =
        (LL.compileDestructure (
          hooks,
          parsed,
          {wholeExp = C.LexRef formStamp, argsExp = argsExp, envExp = SOME (C.LexRef envStamp)},
          fn finalEnv =>
            let val bEnv = bindBlock (applyFreeDecls (finalEnv, boundIds, decls), macroSym, bid) in
              C.Block {
                id = bid,
                name = symToRef (reg, macroSym),
                escapes = false,
                body = wrapProgn (List.map (fn f => expandExp (bEnv, f)) body),
                span = S.toCoreSpan sp
              }
            end,
          baseEnv)
         before (#sharedLabelVars (unCtx c) := savedShared))
        handle ex => (#sharedLabelVars (unCtx c) := savedShared; raise ex)
    in
      ((!markEscapesLamHook) {
         id = freshLamId c,
         name = SOME (C.FunSym (symToRef (reg, macroSym))),
         spec = C.simpleLambdaSpec [formStamp, envStamp],
         body = compiledBody,
         span = S.toCoreSpan sp
       },
       doc)
    end

  and expandSetfFallback (e : env, place : R.spanned, valForm : R.spanned, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val (placeExp, didMac) = macroexpand (e, place)
    in
      if didMac then
        expandSetfFallback (e, placeExp, valForm, sp)
      else
        case datumSymOpt placeExp of
          SOME sym =>
            expandExp (e, mkList (sp, [mkSym (sp, clIntern (reg, "SETQ")), placeExp, valForm]))
        | NONE =>
            case R.nodeOf placeExp of
              R.SCons (head, tail) =>
                (case datumSymOpt head of
                   SOME hs =>
                     let val args = unpackProperList (R.spanOf placeExp, "SETF place", tail) in
                       if isClSym (hs, "CAR") orelse isClSym (hs, "FIRST") then
                         (case args of
                            [cell] =>
                              let val vSt = freshStamp c in
                                C.Let ([(vSt, expandExp (e, valForm))],
                                  C.Progn [
                                    C.PrimOp ("rplaca", [expandExp (e, cell), C.LexRef vSt], S.toCoreSpan sp),
                                    C.LexRef vSt
                                  ])
                              end
                          | _ => fail (sp, "Malformed CAR/FIRST place in SETF"))
                       else if isClSym (hs, "CDR") orelse isClSym (hs, "REST") then
                         (case args of
                            [cell] =>
                              let val vSt = freshStamp c in
                                C.Let ([(vSt, expandExp (e, valForm))],
                                  C.Progn [
                                    C.PrimOp ("rplacd", [expandExp (e, cell), C.LexRef vSt], S.toCoreSpan sp),
                                    C.LexRef vSt
                                  ])
                              end
                          | _ => fail (sp, "Malformed CDR/REST place in SETF"))
                       else if isClSym (hs, "SYMBOL-VALUE") then
                         (case args of
                            [symF] =>
                              C.PrimOp ("$set-symbol-value", [expandExp (e, symF), expandExp (e, valForm)], S.toCoreSpan sp)
                          | _ => fail (sp, "Malformed SYMBOL-VALUE place in SETF"))
                       else if isClSym (hs, "SVREF") then
                         (case args of
                            [vecF, idxF] =>
                              C.PrimOp ("set-svref", [expandExp (e, vecF), expandExp (e, idxF), expandExp (e, valForm)], S.toCoreSpan sp)
                          | _ => fail (sp, "Malformed SVREF place in SETF"))
                       else if isClSym (hs, "GET") then
                         (case args of
                            [symF, indF] =>
                              C.PrimOp ("put", [expandExp (e, symF), expandExp (e, indF), expandExp (e, valForm)], S.toCoreSpan sp)
                          | _ => fail (sp, "Malformed GET place in SETF"))
                       else if isClSym (hs, "GETHASH") then
                         (case args of
                            [keyF, htF] =>
                              C.PrimOp ("set-gethash", [expandExp (e, keyF), expandExp (e, htF), expandExp (e, valForm)], S.toCoreSpan sp)
                          | _ => fail (sp, "Malformed GETHASH place in SETF"))
                       else
                         (* Generic (setf op) call: ((setf op) newval arg1 ...) *)
                         let
                           val setfFn = C.FunSetf (symToRef (reg, hs))
                           val fnExp =
                             case StringMap.find (#funs (unEnv e), funNameKey setfFn) of
                               SOME (FunLex st) => C.LexRef st
                             | _ => emitFunRefExpr (c, reg, setfFn, hs, S.toCoreSpan sp)
                           val vSt = freshStamp c
                           val argExps = List.map (fn a => expandExp (e, a)) args
                         in
                           C.Let ([(vSt, expandExp (e, valForm))],
                             C.App (fnExp, C.LexRef vSt :: argExps, S.toCoreSpan sp))
                         end
                     end
                 | NONE => fail (sp, "Invalid place in SETF"))
            | _ => fail (sp, "Invalid place in SETF")
    end

  (* ---- Compile-time FORMAT & FORMATTER specialization (`M6`) ---- *)

  and parseFmtCtrl (ctrl : string) : fmt_op list option =
    let
      val n = String.size ctrl
      exception BailFmt

      fun isDigit c = c >= #"0" andalso c <= #"9"

      fun parseParams (i : int, acc : fmt_param option list) : fmt_param option list * int =
        let
          fun parseOne j =
            if j >= n then raise BailFmt
            else
              let val c = String.sub (ctrl, j) in
                if c = #"'" then
                  if j + 1 >= n then raise BailFmt
                  else (SOME (FmtPChar (String.sub (ctrl, j + 1))), j + 2)
                else if isDigit c orelse c = #"+" orelse c = #"-" then
                  let
                    val (neg, k0) =
                      if c = #"-" then (true, j + 1)
                      else if c = #"+" then (false, j + 1)
                      else (false, j)
                    fun digLoop (k, v, saw) =
                      if k < n andalso isDigit (String.sub (ctrl, k)) then
                        let val d = Char.ord (String.sub (ctrl, k)) - 48 in
                          if v > 100000 then raise BailFmt
                          else digLoop (k + 1, v * 10 + d, true)
                        end
                      else if not saw then raise BailFmt
                      else (if neg then ~v else v, k)
                    val (v, k1) = digLoop (k0, 0, false)
                  in
                    (SOME (FmtPInt v), k1)
                  end
                else if c = #"," then (NONE, j)
                else raise BailFmt
              end
        in
          if i >= n then raise BailFmt
          else
            let val c = String.sub (ctrl, i) in
              if c = #"," then
                parseParams (i + 1, NONE :: acc)
              else if c = #"'" orelse isDigit c orelse c = #"+" orelse c = #"-" then
                let val (p, j) = parseOne i in
                  if j < n andalso String.sub (ctrl, j) = #"," then
                    parseParams (j + 1, p :: acc)
                  else
                    (List.rev (p :: acc), j)
                end
              else (List.rev acc, i)
            end
        end

      fun parseMods (i : int, colonP : bool, atP : bool) : bool * bool * int =
        if i >= n then raise BailFmt
        else
          case String.sub (ctrl, i) of
            #":" => if colonP then raise BailFmt else parseMods (i + 1, true, atP)
          | #"@" => if atP then raise BailFmt else parseMods (i + 1, colonP, true)
          | _ => (colonP, atP, i)

      fun opsConsumeCount (ops : fmt_op list) : int =
        List.foldl (fn (op0, acc) =>
          case op0 of
            FmtChar => acc + 1
          | FmtPrinc => acc + 1
          | FmtPrin1 => acc + 1
          | FmtRadix _ => acc + 1
          | FmtEnglishCardinal => acc + 1
          | FmtCondBool _ => acc + 1
          | FmtIter _ => acc + 1
          | _ => acc) 0 ops

      fun countParamNonneg (ps : fmt_param option list) : int =
        case ps of
          [] => 1
        | [NONE] => 1
        | [SOME (FmtPInt k)] => if k >= 0 andalso k <= 32 then k else raise BailFmt
        | _ => raise BailFmt

      fun radixParams (ps : fmt_param option list) : int * char option =
        case ps of
          [] => (0, NONE)
        | [NONE] => (0, NONE)
        | [SOME (FmtPInt w)] => if w >= 0 andalso w <= 1000 then (w, NONE) else raise BailFmt
        | [NONE, SOME (FmtPChar ch)] =>
            if Char.ord ch < 128 then (0, SOME ch) else raise BailFmt
        | [SOME (FmtPInt w), SOME (FmtPChar ch)] =>
            if w >= 0 andalso w <= 1000 andalso Char.ord ch < 128 then (w, SOME ch) else raise BailFmt
        | _ => raise BailFmt

      fun scanSeq (startIdx : int, stopMode : int) : fmt_op list * string * int =
        (* stopMode: 0 = top-level (EOF), 1 = inside ~[ (stop on ~; or ~]), 2 = inside ~{ (stop on ~}) *)
        let
          val litBuf : char list ref = ref []
          val opsAcc : fmt_op list ref = ref []
          fun flushLit () =
            case !litBuf of
              [] => ()
            | cs => (opsAcc := FmtLit (String.implode (List.rev cs)) :: (!opsAcc); litBuf := [])
          fun lp i =
            if i >= n then
              if stopMode = 0 then (flushLit (); (List.rev (!opsAcc), "", i))
              else raise BailFmt
            else
              let val c = String.sub (ctrl, i) in
                if c <> #"~" then
                  (litBuf := c :: (!litBuf); lp (i + 1))
                else
                  let
                    val () = flushLit ()
                    val (ps, i1) = parseParams (i + 1, [])
                    val (colonP, atP, i2) = parseMods (i1, false, false)
                    val _ = if i2 >= n then raise BailFmt else ()
                    val dc = Char.toUpper (String.sub (ctrl, i2))
                    val nextI = i2 + 1
                  in
                    case dc of
                      #";" =>
                        if stopMode = 1 andalso null ps andalso not colonP andalso not atP then
                          (List.rev (!opsAcc), ";", nextI)
                        else raise BailFmt
                    | #"]" =>
                        if stopMode = 1 andalso null ps andalso not colonP andalso not atP then
                          (List.rev (!opsAcc), "]", nextI)
                        else raise BailFmt
                    | #"}" =>
                        if stopMode = 2 andalso null ps andalso not colonP andalso not atP then
                          (List.rev (!opsAcc), "}", nextI)
                        else raise BailFmt
                    | #"^" =>
                        if stopMode = 2 andalso null ps andalso not colonP andalso not atP then
                          (opsAcc := FmtUpward :: (!opsAcc); lp nextI)
                        else raise BailFmt
                    | #"%" =>
                        if colonP orelse atP then raise BailFmt
                        else (opsAcc := FmtTerpri (countParamNonneg ps) :: (!opsAcc); lp nextI)
                    | #"&" =>
                        if colonP orelse atP then raise BailFmt
                        else (opsAcc := FmtFreshLine (countParamNonneg ps) :: (!opsAcc); lp nextI)
                    | #"~" =>
                        if colonP orelse atP then raise BailFmt
                        else (opsAcc := FmtTilde (countParamNonneg ps) :: (!opsAcc); lp nextI)
                    | #"C" =>
                        if colonP orelse atP orelse not (null ps) then raise BailFmt
                        else (opsAcc := FmtChar :: (!opsAcc); lp nextI)
                    | #"A" =>
                        if colonP orelse atP orelse not (null ps) then raise BailFmt
                        else (opsAcc := FmtPrinc :: (!opsAcc); lp nextI)
                    | #"S" =>
                        if colonP orelse atP orelse not (null ps) then raise BailFmt
                        else (opsAcc := FmtPrin1 :: (!opsAcc); lp nextI)
                    | #"D" =>
                        if colonP orelse atP then raise BailFmt
                        else (opsAcc := FmtRadix (10, #1 (radixParams ps), #2 (radixParams ps)) :: (!opsAcc); lp nextI)
                    | #"X" =>
                        if colonP orelse atP then raise BailFmt
                        else (opsAcc := FmtRadix (16, #1 (radixParams ps), #2 (radixParams ps)) :: (!opsAcc); lp nextI)
                    | #"O" =>
                        if colonP orelse atP then raise BailFmt
                        else (opsAcc := FmtRadix (8, #1 (radixParams ps), #2 (radixParams ps)) :: (!opsAcc); lp nextI)
                    | #"B" =>
                        if colonP orelse atP then raise BailFmt
                        else (opsAcc := FmtRadix (2, #1 (radixParams ps), #2 (radixParams ps)) :: (!opsAcc); lp nextI)
                    | #"R" =>
                        if colonP orelse atP orelse not (null ps) then raise BailFmt
                        else (opsAcc := FmtEnglishCardinal :: (!opsAcc); lp nextI)
                    | #"[" =>
                        if not colonP orelse atP orelse not (null ps) orelse stopMode <> 0 then raise BailFmt
                        else
                          let
                            val (fOps, tok1, j1) = scanSeq (nextI, 1)
                            val () = if tok1 <> ";" then raise BailFmt else ()
                            val (tOps, tok2, j2) = scanSeq (j1, 1)
                            val () = if tok2 <> "]" then raise BailFmt else ()
                          in
                            if opsConsumeCount fOps <> 0 orelse opsConsumeCount tOps <> 0 then raise BailFmt
                            else (opsAcc := FmtCondBool (fOps, tOps) :: (!opsAcc); lp j2)
                          end
                    | #"{" =>
                        if colonP orelse atP orelse not (null ps) orelse stopMode <> 0 then raise BailFmt
                        else
                          let
                            val (bOps, tok, j1) = scanSeq (nextI, 2)
                            val () = if tok <> "}" then raise BailFmt else ()
                          in
                            if opsConsumeCount bOps = 0 then raise BailFmt
                            else (opsAcc := FmtIter bOps :: (!opsAcc); lp j1)
                          end
                    | _ => raise BailFmt
                  end
              end
        in
          lp startIdx
        end
    in
      (SOME (#1 (scanSeq (0, 0)))) handle BailFmt => NONE
    end

  and fmtConsumedCount (ops : fmt_op list) : int =
    List.foldl (fn (op0, acc) =>
      case op0 of
        FmtChar => acc + 1
      | FmtPrinc => acc + 1
      | FmtPrin1 => acc + 1
      | FmtRadix _ => acc + 1
      | FmtEnglishCardinal => acc + 1
      | FmtCondBool _ => acc + 1
      | FmtIter _ => acc + 1
      | _ => acc) 0 ops

  and emitFmtBody (e : env, sp : S.span, strmSt : int, ops : fmt_op list, argStamps : int list) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val csp = S.toCoreSpan sp

      fun clCall (nm : string, args : C.cl_exp list) : C.cl_exp =
        let val s = clIntern (reg, nm) in
          C.App (emitFunRefExpr (c, reg, C.FunSym (symToRef (reg, s)), s, csp), args, csp)
        end

      fun fmtRadixCtrl (base : int, mincol : int, padOpt : char option) : string =
        let
          val dc =
            case base of 10 => "D" | 16 => "X" | 8 => "O" | 2 => "B" | _ => "D"
        in
          case (mincol, padOpt) of
            (0, NONE) => "~" ^ dc
          | (w, NONE) => "~" ^ Int.toString w ^ dc
          | (w, SOME ch) => "~" ^ Int.toString w ^ ",'" ^ String.str ch ^ dc
        end

      fun emitSeq (curOps : fmt_op list, curArgs : int list, iterInfo : (int * int * int) option)
        : C.cl_exp list * int list =
        let
          fun nextArgExp restArgs =
            case iterInfo of
              NONE =>
                (case restArgs of
                   a :: tl => (C.LexRef a, tl, NONE)
                 | [] => raise Fail "emitFmtBody: insufficient args")
            | SOME (itSt, tbId, doneSeg) =>
                let val elemSt = freshStamp c in
                  (C.LexRef elemSt, restArgs, SOME (elemSt, itSt, tbId, doneSeg))
                end

          fun errNotList (xExp : C.cl_exp) : C.cl_exp =
            let
              val kwDatum = symToRef (reg, #1 (ClPackage.intern (reg, "DATUM", ClPackage.keywordPackage reg)))
              val kwExp = symToRef (reg, #1 (ClPackage.intern (reg, "EXPECTED-TYPE", ClPackage.keywordPackage reg)))
            in
              clCall ("ERROR", [
                C.Lit (C.CSym (clSymRef "TYPE-ERROR")),
                C.Lit (C.CSym kwDatum), xExp,
                C.Lit (C.CSym kwExp), C.Lit (C.CSym (clSymRef "LIST"))
              ])
            end

          fun wrapPop (popOpt, mkBody : C.cl_exp) : C.cl_exp =
            case popOpt of
              NONE => mkBody
            | SOME (elemSt, itSt, _, _) =>
                C.If (
                  C.PrimOp ("consp", [C.LexRef itSt], csp),
                  C.Let ([(elemSt, C.PrimOp ("car", [C.LexRef itSt], csp))],
                    C.Progn [
                      C.LexSet (itSt, C.PrimOp ("cdr", [C.LexRef itSt], csp)),
                      mkBody
                    ]),
                  C.If (
                    C.PrimOp ("null", [C.LexRef itSt], csp),
                    clCall ("FORMAT", [C.LexRef strmSt, C.Lit (C.CStr "~A")]),
                    errNotList (C.LexRef itSt)))

          fun step (op0 : fmt_op, remArgs : int list) : C.cl_exp list * int list =
            case op0 of
              FmtLit s =>
                if String.size s = 0 then ([], remArgs)
                else if String.size s = 1 then
                  ([clCall ("WRITE-CHAR", [C.Lit (C.CChar (Char.ord (String.sub (s, 0)))), C.LexRef strmSt])], remArgs)
                else
                  ([clCall ("WRITE-STRING", [C.Lit (C.CStr s), C.LexRef strmSt])], remArgs)
            | FmtTerpri k =>
                (List.tabulate (k, fn _ => clCall ("TERPRI", [C.LexRef strmSt])), remArgs)
            | FmtFreshLine k =>
                if k <= 0 then ([], remArgs)
                else
                  (clCall ("FRESH-LINE", [C.LexRef strmSt]) ::
                   List.tabulate (k - 1, fn _ => clCall ("TERPRI", [C.LexRef strmSt])),
                   remArgs)
            | FmtTilde k =>
                if k <= 0 then ([], remArgs)
                else if k = 1 then
                  ([clCall ("WRITE-CHAR", [C.Lit (C.CChar (Char.ord #"~")), C.LexRef strmSt])], remArgs)
                else
                  ([clCall ("WRITE-STRING", [C.Lit (C.CStr (CharVector.tabulate (k, fn _ => #"~"))), C.LexRef strmSt])], remArgs)
            | FmtChar =>
                let val (argExp, tl, popOpt) = nextArgExp remArgs in
                  ([wrapPop (popOpt, clCall ("WRITE-CHAR", [argExp, C.LexRef strmSt]))], tl)
                end
            | FmtPrinc =>
                let val (argExp, tl, popOpt) = nextArgExp remArgs in
                  ([wrapPop (popOpt, clCall ("PRINC", [argExp, C.LexRef strmSt]))], tl)
                end
            | FmtPrin1 =>
                let val (argExp, tl, popOpt) = nextArgExp remArgs in
                  ([wrapPop (popOpt, clCall ("PRIN1", [argExp, C.LexRef strmSt]))], tl)
                end
            | FmtRadix (base, mincol, padOpt) =>
                let
                  val (argExp, tl, popOpt) = nextArgExp remArgs
                  val padLit = case padOpt of NONE => C.Lit C.CNil | SOME ch => C.Lit (C.CChar (Char.ord ch))
                  val singleCtrl = fmtRadixCtrl (base, mincol, padOpt)
                  val bodyExp =
                    C.If (
                      C.PrimOp ("$fmt-write-int", [
                        argExp,
                        C.Lit (C.CFix (IntInf.fromInt base)),
                        C.Lit (C.CFix (IntInf.fromInt mincol)),
                        padLit,
                        C.LexRef strmSt
                      ], csp),
                      C.Lit C.CNil,
                      clCall ("FORMAT", [C.LexRef strmSt, C.Lit (C.CStr singleCtrl), argExp]))
                in
                  ([wrapPop (popOpt, bodyExp)], tl)
                end
            | FmtEnglishCardinal =>
                let
                  val (argExp, tl, popOpt) = nextArgExp remArgs
                  val bodyExp =
                    C.If (
                      C.PrimOp ("integerp", [argExp], csp),
                      clCall ("WRITE-STRING", [clCall ("%FMT-ENGLISH-INT", [argExp, C.Lit C.CNil]), C.LexRef strmSt]),
                      clCall ("FORMAT", [C.LexRef strmSt, C.Lit (C.CStr "~R"), argExp]))
                in
                  ([wrapPop (popOpt, bodyExp)], tl)
                end
            | FmtCondBool (fOps, tOps) =>
                let
                  val (argExp, tl, popOpt) = nextArgExp remArgs
                  val (fExps, _) = emitSeq (fOps, [], iterInfo)
                  val (tExps, _) = emitSeq (tOps, [], iterInfo)
                  val condExp = C.If (argExp, wrapProgn tExps, wrapProgn fExps)
                in
                  ([wrapPop (popOpt, condExp)], tl)
                end
            | FmtIter bOps =>
                let
                  val (argExp, tl, popOpt) = nextArgExp remArgs
                  val itSt = freshStamp c
                  val tbId = freshTagbodyId c
                  val loopSeg = freshSegId c
                  val doneSeg = freshSegId c
                  val loopSym = clIntern (reg, "FMT-LOOP")
                  val doneSym = clIntern (reg, "FMT-DONE")
                  val (bExps, _) = emitSeq (bOps, [], SOME (itSt, tbId, doneSeg))
                  val loopBody =
                    C.If (
                      C.PrimOp ("consp", [C.LexRef itSt], csp),
                      C.Progn (bExps @ [C.Go {tagbodyId = tbId, segId = loopSeg, span = csp}]),
                      C.If (
                        C.PrimOp ("null", [C.LexRef itSt], csp),
                        C.Go {tagbodyId = tbId, segId = doneSeg, span = csp},
                        errNotList (C.LexRef itSt)))
                  val tbExp =
                    C.Let ([(itSt, argExp)],
                      C.Tagbody {
                        id = tbId,
                        escapes = false,
                        entry = C.Lit C.CNil,
                        segments = [
                          (loopSeg, C.TagSym (symToRef (reg, loopSym)), loopBody),
                          (doneSeg, C.TagSym (symToRef (reg, doneSym)), C.Lit C.CNil)
                        ],
                        span = csp
                      })
                in
                  ([wrapPop (popOpt, tbExp)], tl)
                end
            | FmtUpward =>
                (case iterInfo of
                   NONE => ([], remArgs)
                 | SOME (itSt, tbId, doneSeg) =>
                     ([C.If (
                         C.PrimOp ("consp", [C.LexRef itSt], csp),
                         C.Lit C.CNil,
                         C.If (
                           C.PrimOp ("null", [C.LexRef itSt], csp),
                           C.Go {tagbodyId = tbId, segId = doneSeg, span = csp},
                           errNotList (C.LexRef itSt)))],
                      remArgs))

          fun loop ([], remArgs, acc) = (List.concat (List.rev acc), remArgs)
            | loop (op0 :: restOps, remArgs, acc) =
                let val (es, rem') = step (op0, remArgs) in
                  loop (restOps, rem', es :: acc)
                end
        in
          loop (curOps, curArgs, [])
        end
    in
      wrapProgn (#1 (emitSeq (ops, argStamps, NONE)))
    end

  and tryExpandFormat (e : env, hs : ClSym.sym, args : R.spanned list, sp : S.span) : C.cl_exp option =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val symRef = symToRef (reg, hs)
    in
      if inlineStatus (e, C.FunSym symRef) = InlineNo then NONE
      else
        case args of
          destF :: ctrlF :: fmtArgFs =>
            (case datumStrOpt ctrlF of
               NONE => NONE
             | SOME ctrlStr =>
                 (case parseFmtCtrl ctrlStr of
                    NONE => NONE
                  | SOME ops =>
                      let val needed = fmtConsumedCount ops in
                        if needed > List.length fmtArgFs then NONE
                        else
                          let
                            val csp = S.toCoreSpan sp
                            val destSt = freshStamp c
                            val destExp = expandExp (e, destF)
                            val argPairs = List.map (fn a => (freshStamp c, expandExp (e, a))) fmtArgFs
                            val argStamps = List.map #1 argPairs
                            val strmSt = freshStamp c

                            fun makeNilDest () =
                              let val sSt = freshStamp c in
                                C.Let ([(sSt, C.PrimOp ("$stream-make-string-output",
                                               [C.Lit (C.CSym (clSymRef "CHARACTER"))], csp))],
                                  C.Progn [
                                    emitFmtBody (e, sp, sSt, ops, argStamps),
                                    C.PrimOp ("get-output-stream-string", [C.LexRef sSt], csp)
                                  ])
                              end

                            fun makeStdDest () =
                              let val sSt = freshStamp c in
                                C.Let ([(sSt, emitSpecRefExpr (c, reg, clIntern (reg, "*STANDARD-OUTPUT*"), csp))],
                                  C.Progn [
                                    emitFmtBody (e, sp, sSt, ops, argStamps),
                                    C.Lit C.CNil
                                  ])
                              end

                            fun makeDynamicDest () =
                              let
                                val formatRef = emitFunRefExpr (c, reg, C.FunSym symRef, hs, csp)
                                val fallbackCall =
                                  C.App (formatRef,
                                    C.LexRef destSt :: C.Lit (C.CStr ctrlStr) :: List.map C.LexRef argStamps, csp)
                              in
                                C.Let ([(destSt, destExp)] @ argPairs,
                                  C.If (
                                    C.PrimOp ("null", [C.LexRef destSt], csp),
                                    makeNilDest (),
                                    C.If (
                                      C.PrimOp ("eq", [C.LexRef destSt, C.Lit C.CT], csp),
                                      makeStdDest (),
                                      C.If (
                                        C.PrimOp ("streamp", [C.LexRef destSt], csp),
                                        C.Let ([(strmSt, C.LexRef destSt)],
                                          C.Progn [
                                            emitFmtBody (e, sp, strmSt, ops, argStamps),
                                            C.Lit C.CNil
                                          ]),
                                        fallbackCall))))
                              end
                          in
                            case R.nodeOf destF of
                              R.SAtom R.ANil =>
                                SOME (if null argPairs then makeNilDest () else C.Let (argPairs, makeNilDest ()))
                            | R.SAtom R.AT =>
                                SOME (if null argPairs then makeStdDest () else C.Let (argPairs, makeStdDest ()))
                            | R.SAtom (R.ASym ds) =>
                                if ClSym.isNil ds then
                                  SOME (if null argPairs then makeNilDest () else C.Let (argPairs, makeNilDest ()))
                                else if ClSym.isT ds then
                                  SOME (if null argPairs then makeStdDest () else C.Let (argPairs, makeStdDest ()))
                                else SOME (makeDynamicDest ())
                            | _ => SOME (makeDynamicDest ())
                          end
                      end))
        | _ => NONE
    end

  and tryExpandFormatter (e : env, hs : ClSym.sym, args : R.spanned list, sp : S.span) : C.cl_exp option =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val symRef = symToRef (reg, hs)
    in
      if inlineStatus (e, C.FunSym symRef) = InlineNo then NONE
      else
        case args of
          [ctrlF] =>
            (case datumStrOpt ctrlF of
               NONE => NONE
             | SOME ctrlStr =>
                 (case parseFmtCtrl ctrlStr of
                    NONE => NONE
                  | SOME ops =>
                      let
                        val csp = S.toCoreSpan sp
                        val needed = fmtConsumedCount ops
                        val strmSt = freshStamp c
                        val restSt = freshStamp c
                        val curSt = freshStamp c
                        val blkId = freshBlockId c
                        val blkSym = clIntern (reg, "FORMATTER-EXIT")
                        val fmtSym = clIntern (reg, "FORMAT")
                        val fmtRef = emitFunRefExpr (c, reg, C.FunSym (symToRef (reg, fmtSym)), fmtSym, csp)
                        val fallbackRet =
                          C.ReturnFrom {
                            id = blkId,
                            value = C.PrimOp ("apply",
                              [fmtRef, C.LexRef strmSt, C.Lit (C.CStr ctrlStr), C.LexRef restSt], csp),
                            span = csp
                          }
                        val argStamps = List.tabulate (needed, fn _ => freshStamp c)
                        fun buildPops [] body = body
                          | buildPops (aSt :: restStamps) body =
                              let val tmp = freshStamp c in
                                C.If (
                                  C.PrimOp ("consp", [C.LexRef curSt], csp),
                                  C.Let ([(tmp, C.PrimOp ("car", [C.LexRef curSt], csp))],
                                    C.Progn [
                                      C.LexSet (curSt, C.PrimOp ("cdr", [C.LexRef curSt], csp)),
                                      C.Let ([(aSt, C.LexRef tmp)], buildPops restStamps body)
                                    ]),
                                  fallbackRet)
                              end
                        val bodyExp =
                          C.Block {
                            id = blkId,
                            name = symToRef (reg, blkSym),
                            escapes = false,
                            body = C.Let ([(curSt, C.LexRef restSt)],
                              buildPops argStamps
                                (C.Progn [
                                   emitFmtBody (e, sp, strmSt, ops, argStamps),
                                   C.LexRef curSt
                                 ])),
                            span = csp
                          }
                      in
                        SOME (C.Lam {
                          id = freshLamId c,
                          name = NONE,
                          spec = {
                            req = [strmSt],
                            opt = [],
                            rest = SOME restSt,
                            key = [],
                            allowOtherKeys = false,
                            aux = []
                          },
                          body = bodyExp,
                          span = csp
                        })
                      end))
        | _ => NONE
    end

  and expandExp (e : env, form : R.spanned) : C.cl_exp =
    let
      val (crossBinds, restoreCross) = prepareCrossQuoteLabels (e, form)
      fun runBody () =
        let
          val c = #ctx (unEnv e)
          val reg = #pkgReg (unCtx c)
          val sp = R.spanOf form
          val csp = S.toCoreSpan sp
        in
          (* Backquote reader marker expansion *)
          case isReaderMarker (form, R.quasiquoteSym) of
            SOME _ => expandExp (e, expandBackquote (reg, form))
          | NONE =>
          case isReaderMarker (form, R.unquoteSym) of
            SOME _ => fail (sp, "Unquote , outside of backquote")
          | NONE =>
          case isReaderMarker (form, R.unquoteSplicingSym) of
            SOME _ => fail (sp, "Splicing unquote ,@ outside of backquote")
          | NONE =>
          case isReaderMarker (form, R.unquoteNsplicingSym) of
            SOME _ => fail (sp, "Destructive splicing unquote ,. outside of backquote")
          | NONE =>
          case R.nodeOf form of
            R.SAtom R.ANil => C.Lit C.CNil
          | R.SAtom R.AT => C.Lit C.CT
          | R.SAtom (R.AChar cp) => C.Lit (C.CChar cp)
          | R.SAtom (R.ANum nl) => C.Lit (numLitToConst nl)
          | R.SStr s => C.Lit (C.CStr s)
          | R.SBitVec bv => C.Lit (C.CBitVec bv)
          | R.SVec v => expandQuotedForm (e, sp, form)
          | R.SArray _ => expandQuotedForm (e, sp, form)
          | R.SPath s => C.Lit (C.CPath s)
          | R.SStruct _ => expandQuotedForm (e, sp, form)
          | R.SLabelDef _ => fail (sp, "Unexpected #= datum label in expression position")
          | R.SLabelRef _ => fail (sp, "Unexpected ## datum label in expression position")
          | R.SAtom (R.ASym sym) =>
          if ClSym.isNil sym then C.Lit C.CNil
          else if ClSym.isT sym then C.Lit C.CT
          else if ClSym.isKeyword sym orelse String.isPrefix "$CF-OBJ-" (ClSym.name sym) then
            C.Lit (C.CSym (symToRef (reg, sym)))
          else
            (case IntMap.find (#vars (unEnv e), ClSym.id sym) of
               SOME (VarLex st) => C.LexRef st
             | SOME VarSpecial => emitSpecRefExpr (c, reg, sym, csp)
             | SOME (VarSymMacro expForm) => expandExp (incMacroDepth (sp, e), expForm)
             | NONE =>
                 (case IntMap.find (!(#globalSymMacros (unCtx c)), ClSym.id sym) of
                    SOME expForm => expandExp (incMacroDepth (sp, e), expForm)
                  | NONE => emitSpecRefExpr (c, reg, sym, csp)))
      | R.SCons (head, tail) =>
          let val args = unpackProperList (sp, "compound form", tail) in
            case datumSymOpt head of
              NONE =>
                (* Lambda form ((lambda (...) ...) arg1 ...) *)
                (case R.nodeOf head of
                   R.SCons (lh, lt) =>
                     (case datumSymOpt lh of
                        SOME ls =>
                          if isClSym (ls, "LAMBDA") then
                            let
                              val lItems = unpackProperList (R.spanOf head, "LAMBDA", lt)
                              val lamExp =
                                case lItems of
                                  ll :: lBody => C.Lam (compileLambda (e, LL.Ordinary, NONE, NONE, ll, lBody, true, R.spanOf head))
                                | [] => fail (R.spanOf head, "Malformed LAMBDA expression")
                            in
                              C.App (lamExp, List.map (fn a => expandExp (e, a)) args, csp)
                            end
                          else fail (R.spanOf head, "Invalid operator in compound form")
                      | NONE => fail (R.spanOf head, "Invalid operator in compound form"))
                 | _ => fail (R.spanOf head, "Invalid operator in compound form"))
            | SOME hs =>
                let val fnKey = funNameKey (C.FunSym (symToRef (reg, hs))) in
                  (* 1. Lexical shadowing: flet / labels / macrolet *)
                  case StringMap.find (#funs (unEnv e), fnKey) of
                    SOME (FunMacro macroFn) =>
                      let
                        val formVal = spannedToValue (c, form)
                        val resVal = invokeHook (e, sp, macroFn, formVal)
                      in
                        expandExp (incMacroDepth (sp, e), valueToSpanned (c, sp, resVal))
                      end
                  | SOME (FunLex st) =>
                      C.App (C.LexRef st, List.map (fn a => expandExp (e, a)) args, csp)
                  | NONE =>
                      (* 2. The 25 ANSI special operators *)
                      if specialOperatorP hs then
                        expandSpecialOp (e, hs, args, sp)
                      (* 2b. Compile-time FORMAT / FORMATTER specialization *)
                      else if isClSym (hs, "FORMAT") then
                        (case tryExpandFormat (e, hs, args, sp) of
                           SOME ce => ce
                         | NONE =>
                             let val (cmForm, cmExpanded) = expandCompilerMacro (e, form) in
                               if cmExpanded then
                                 expandExp (incMacroDepth (sp, e), cmForm)
                               else
                                 let
                                   val argExps = List.map (fn a => expandExp (e, a)) args
                                   val symRef = symToRef (reg, hs)
                                 in
                                   C.App (emitFunRefExpr (c, reg, C.FunSym symRef, hs, csp), argExps, csp)
                                 end
                             end)
                      else if isClSym (hs, "FORMATTER") then
                        (case tryExpandFormatter (e, hs, args, sp) of
                           SOME ce => ce
                         | NONE =>
                             (case globalMacroFn (c, hs) of
                                SOME macroFn =>
                                  let
                                    val isStd = IntSet.member (!(#stdlibMacroIds (unCtx c)), ClSym.id hs)
                                    val formVal = spannedToValue (c, form)
                                    val resVal = invokeHookWith (e, sp, macroFn, formVal, isStd)
                                  in
                                    expandExp (incMacroDepth (sp, e), valueToSpanned (c, sp, resVal))
                                  end
                              | NONE =>
                                  let
                                    val argExps = List.map (fn a => expandExp (e, a)) args
                                    val symRef = symToRef (reg, hs)
                                  in
                                    C.App (emitFunRefExpr (c, reg, C.FunSym symRef, hs, csp), argExps, csp)
                                  end))
                      (* 3. Global macro *)
                      else
                        (case (if isCoreBuiltinClMacro hs then NONE else globalMacroFn (c, hs)) of
                           SOME macroFn =>
                             let
                               val isStd = IntSet.member (!(#stdlibMacroIds (unCtx c)), ClSym.id hs)
                               val formVal = spannedToValue (c, form)
                               val resVal = invokeHookWith (e, sp, macroFn, formVal, isStd)
                             in
                               expandExp (incMacroDepth (sp, e), valueToSpanned (c, sp, resVal))
                             end
                         | NONE =>
                             (* 4. Compiler macro (if present and not notinline) *)
                             let val (cmForm, cmExpanded) = expandCompilerMacro (e, form) in
                               if cmExpanded then
                                 expandExp (incMacroDepth (sp, e), cmForm)
                               (* 5. Defining & core bootstrap macros/forms *)
                               else if isClSym (hs, "LAMBDA") then
                            (case args of
                               ll :: body => C.Lam (compileLambda (e, LL.Ordinary, NONE, NONE, ll, body, true, sp))
                             | [] => fail (sp, "Malformed LAMBDA form"))
                          else if isClSym (hs, "DEFUN") then
                            expandDefun (e, args, sp)
                          else if isClSym (hs, "DEFMACRO") then
                            expandDefmacro (e, args, sp)
                          else if isClSym (hs, "DEFINE-SYMBOL-MACRO") then
                            expandDefineSymbolMacro (e, args, sp)
                          else if isClSym (hs, "DEFINE-COMPILER-MACRO") then
                            expandDefineCompilerMacro (e, args, sp)
                          else if isClSym (hs, "DECLAIM") then
                            expandDeclaim (e, args, sp)
                          else if isClSym (hs, "DEFVAR") then
                            expandDefvar (e, args, false, sp)
                          else if isClSym (hs, "DEFPARAMETER") then
                            expandDefvar (e, args, true, sp)
                          else if isClSym (hs, "DEFCONSTANT") then
                            expandDefconstant (e, args, sp)
                          else if isClSym (hs, "IN-PACKAGE") then
                            expandInPackage (e, args, sp)
                          else if isClSym (hs, "DEFPACKAGE") then
                            expandDefpackage (e, false, args, sp)
                          else if isClSym (hs, "DESTRUCTURING-BIND") then
                            expandDestructuringBind (e, args, sp)
                          else if isClSym (hs, "RETURN") then
                            (case args of
                               [] => expandSpecialOp (e, clIntern (reg, "RETURN-FROM"), [mkNil sp], sp)
                             | [v] => expandSpecialOp (e, clIntern (reg, "RETURN-FROM"), [mkNil sp, v], sp)
                             | _ => fail (sp, "RETURN takes 0 or 1 argument"))
                          else if isClSym (hs, "SETF") then
                            expandSetfForm (e, args, sp)
                          else if isClSym (hs, "COND") then
                            expandCond (e, args, sp)
                          else if isClSym (hs, "WHEN") then
                            (case args of
                               testF :: body => C.If (expandExp (e, testF), wrapProgn (List.map (fn f => expandExp (e, f)) body), C.Lit C.CNil)
                             | [] => fail (sp, "WHEN requires a test form"))
                          else if isClSym (hs, "UNLESS") then
                            (case args of
                               testF :: body => C.If (expandExp (e, testF), C.Lit C.CNil, wrapProgn (List.map (fn f => expandExp (e, f)) body))
                             | [] => fail (sp, "UNLESS requires a test form"))
                          else if isClSym (hs, "AND") then
                            expandAnd (e, args)
                          else if isClSym (hs, "OR") then
                            expandOr (e, args, sp)
                          else if isClSym (hs, "PROG1") then
                            (case args of
                               first :: rest =>
                                 let val st = freshStamp c in
                                   C.Let ([(st, expandExp (e, first))],
                                     C.Progn (List.map (fn f => expandExp (e, f)) rest @ [C.LexRef st]))
                                 end
                             | [] => fail (sp, "PROG1 requires at least 1 form"))
                          else if isClSym (hs, "PROG2") then
                            (case args of
                               first :: second :: rest =>
                                 let val st = freshStamp c in
                                   C.Progn [
                                     expandExp (e, first),
                                     C.Let ([(st, expandExp (e, second))],
                                       C.Progn (List.map (fn f => expandExp (e, f)) rest @ [C.LexRef st]))
                                   ]
                                 end
                             | _ => fail (sp, "PROG2 requires at least 2 forms"))
                          else if isClSym (hs, "PSETQ") then
                            expandPsetq (e, args, sp)
                          (* 6. Direct primitive or global function call *)
                          else
                            let
                              val argExps = List.map (fn a => expandExp (e, a)) args
                              val symRef = symToRef (reg, hs)
                              val directOpt =
                                if ClSym.homePkgId hs = SOME ClSym.clPkgId andalso inlineStatus (e, C.FunSym symRef) <> InlineNo then
                                  case StringMap.find (directPrimOps, ClSym.name hs) of
                                    SOME pnm =>
                                      if C.primOpAccepts (pnm, List.length argExps) then SOME pnm
                                      else NONE
                                  | NONE => NONE
                                else NONE
                            in
                              case directOpt of
                                SOME pnm => C.PrimOp (pnm, argExps, csp)
                              | NONE => C.App (emitFunRefExpr (c, reg, C.FunSym symRef, hs, csp), argExps, csp)
                            end
                        end)
                end
          end
        end
      val ce =
        (runBody () before restoreCross ())
        handle ex => (restoreCross (); raise ex)
    in
      wrapCrossLabelBinds (crossBinds, ce)
    end

  and needsRuntimeQuote (preserveUninterned : bool, form : R.spanned) : bool =
    case R.nodeOf form of
      R.SStruct _ => true
    | R.SAtom (R.ASym s) => preserveUninterned andalso isUserUninternedSym s
    | R.SCons (a, d) =>
        needsRuntimeQuote (preserveUninterned, a) orelse needsRuntimeQuote (preserveUninterned, d)
    | R.SVec v => Vector.exists (fn el => needsRuntimeQuote (preserveUninterned, el)) v
    | R.SArray {rank, elems, ...} =>
        rank <> 1 orelse Vector.exists (fn el => needsRuntimeQuote (preserveUninterned, el)) elems
    | R.SLabelDef (_, b) => needsRuntimeQuote (preserveUninterned, b)
    | _ => false

  and expandQuotedForm (e : env, sp : S.span, arg : R.spanned) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val csp = S.toCoreSpan sp
      val preserveUninterned =
        !(#preserveUninternedQuote (unCtx c)) orelse Option.isSome (!externalEvalHooks)
      val sharedVars = !(#sharedLabelVars (unCtx c))
      (* Collect labels defined directly on an uninterned symbol atom so
         `#1=#:foo ... #1#` inside a quoted datum preserves exact identity
         without falling back to `C.CGraph` or recursing on cyclic graphs. *)
      val atomicUninternedDefs : ClSym.sym IntMap.map ref = ref IntMap.empty
      val hasComplexLabel = ref false
      fun scanLabels (R.Spanned (n, _)) : unit =
        case n of
          R.SLabelDef (id, body) =>
            (case R.nodeOf body of
               R.SAtom (R.ASym s) =>
                 if preserveUninterned andalso isUserUninternedSym s then
                   atomicUninternedDefs := IntMap.insert (!atomicUninternedDefs, id, s)
                 else
                   hasComplexLabel := true
             | _ => (hasComplexLabel := true; scanLabels body))
        | R.SLabelRef id =>
            if Option.isSome (IntMap.find (!atomicUninternedDefs, id)) then ()
            else hasComplexLabel := true
        | R.SCons (a, d) => (scanLabels a; scanLabels d)
        | R.SVec v => Vector.app scanLabels v
        | R.SArray {elems, ...} => Vector.app scanLabels elems
        | R.SStruct {slots, ...} => List.app (fn (_, f) => scanLabels f) slots
        | _ => ()
      val () = if hasLabels arg then scanLabels arg else ()
      val localAtomLabels = !atomicUninternedDefs
      fun emitUninternedSym (s : ClSym.sym, fcsp : C.span) : C.cl_exp = (
        ignore (symToValue (c, s));
        C.PrimOp ("$expand-uninterned-sym", [C.Lit (C.CFix (IntInf.fromInt (ClSym.id s)))], fcsp)
      )
      fun build (form : R.spanned) : C.cl_exp =
        let
          val fsp = R.spanOf form
          val fcsp = S.toCoreSpan fsp
        in
          if not (needsRuntimeQuote (preserveUninterned, form))
             andalso not (hasLabels form)
             andalso not (usesSharedLabel (sharedVars, form)) then
            C.Lit (spannedToConst (reg, fsp, form))
          else
            case R.nodeOf form of
              R.SLabelDef (id, b) =>
                (case IntMap.find (sharedVars, id) of
                   SOME stamp => C.LexRef stamp
                 | NONE =>
                     (case IntMap.find (localAtomLabels, id) of
                        SOME s => emitUninternedSym (s, fcsp)
                      | NONE =>
                          if not (needsRuntimeQuote (preserveUninterned, form))
                             andalso not (usesSharedLabel (sharedVars, b)) then
                            C.Lit (spannedToConst (reg, fsp, form))
                          else
                            build b))
            | R.SLabelRef id =>
                (case IntMap.find (sharedVars, id) of
                   SOME stamp => C.LexRef stamp
                 | NONE =>
                     (case IntMap.find (localAtomLabels, id) of
                        SOME s => emitUninternedSym (s, fcsp)
                      | NONE => C.Lit (spannedToConst (reg, fsp, form))))
            | R.SStruct {typeName, slots} =>
                let
                  val sReaderSym =
                    case P.findPackage (reg, "COMMON-LISP") of
                      SOME p => #1 (P.intern (reg, "%MAKE-STRUCT-FROM-S-READER", p))
                    | NONE => ClSym.makeSymbol "%MAKE-STRUCT-FROM-S-READER"
                  val slotArgs =
                    List.concat (List.map (fn (kw, vForm) =>
                      [C.Lit (C.CSym (symToRef (reg, kw))), build vForm]) slots)
                in
                  C.App (C.FunRef (C.FunSym (symToRef (reg, sReaderSym))),
                         [C.Lit (C.CSym (symToRef (reg, typeName))),
                          C.PrimOp ("list", slotArgs, fcsp)],
                         fcsp)
                end
            | R.SAtom (R.ASym s) =>
                if preserveUninterned andalso isUserUninternedSym s then
                  emitUninternedSym (s, fcsp)
                else
                  C.Lit (spannedToConst (reg, fsp, form))
            | R.SCons (a, d) =>
                C.PrimOp ("cons", [build a, build d], fcsp)
            | R.SVec v =>
                C.PrimOp ("vector", Vector.foldr (fn (el, acc) => build el :: acc) [] v, fcsp)
            | R.SArray {rank = 1, elems, ...} =>
                C.PrimOp ("vector", Vector.foldr (fn (el, acc) => build el :: acc) [] elems, fcsp)
            | R.SArray {dims, elems, ...} =>
                let
                  fun mkListExp exps =
                    List.foldr (fn (x, acc) => C.PrimOp ("cons", [x, acc], fcsp)) (C.Lit C.CNil) exps
                  fun buildNested ([], idx) =
                        if idx < Vector.length elems then (build (Vector.sub (elems, idx)), idx + 1)
                        else (C.Lit C.CNil, idx)
                    | buildNested (d :: ds, idx) =
                        let
                          fun loop (0, curIdx, acc) = (mkListExp (List.rev acc), curIdx)
                            | loop (k, curIdx, acc) =
                                let val (subExp, nextIdx) = buildNested (ds, curIdx) in
                                  loop (k - 1, nextIdx, subExp :: acc)
                                end
                        in
                          loop (d, idx, [])
                        end
                  val dimsExp = mkListExp (List.map (fn d => C.Lit (C.CFix (IntInf.fromInt d))) dims)
                  val (contentsExp, _) = buildNested (dims, 0)
                  val makeArrSym =
                    case P.findPackage (reg, "COMMON-LISP") of
                      SOME p => #1 (P.intern (reg, "MAKE-ARRAY", p))
                    | NONE => ClSym.makeSymbol "MAKE-ARRAY"
                  val kwInitContents =
                    case P.findPackage (reg, "KEYWORD") of
                      SOME p => #1 (P.intern (reg, "INITIAL-CONTENTS", p))
                    | NONE => ClSym.makeSymbol "INITIAL-CONTENTS"
                in
                  C.App (C.FunRef (C.FunSym (symToRef (reg, makeArrSym))),
                         [dimsExp, C.Lit (C.CSym (symToRef (reg, kwInitContents))), contentsExp],
                         fcsp)
                end
            | _ => C.Lit (spannedToConst (reg, fsp, form))
        end
    in
      if not (usesSharedLabel (sharedVars, arg))
         andalso (not (needsRuntimeQuote (preserveUninterned, arg)) orelse !hasComplexLabel) then
        C.Lit (spannedToConst (reg, sp, arg))
      else
        build arg
    end

  and wrapCrossLabelBinds (binds : (int * C.cl_exp) list, body : C.cl_exp) : C.cl_exp =
    List.foldr (fn (b, acc) => C.Let ([b], acc)) body binds

  and prepareCrossQuoteLabels (e : env, form : R.spanned) : (int * C.cl_exp) list * (unit -> unit) =
    if not (hasLabels form) then
      ([], fn () => ())
    else
      let
        val c = #ctx (unEnv e)
        val sharedRef = #sharedLabelVars (unCtx c)
        val nextQ = ref 1
        val defs : (int * R.spanned * (int * cross_path_step list) list) IntMap.map ref = ref IntMap.empty
        val defOrder : int list ref = ref []
        val refs : (int * int) list ref = ref []

        fun isQuoteForm (R.Spanned (R.SCons (head, tail), _)) : R.spanned option =
              (case datumSymOpt head of
                 SOME hs =>
                   if isClSym (hs, "QUOTE") then
                     (case R.nodeOf tail of
                        R.SCons (arg, rest) =>
                          (case R.nodeOf rest of
                             R.SAtom R.ANil => SOME arg
                           | _ => NONE)
                      | _ => NONE)
                   else NONE
               | NONE => NONE)
          | isQuoteForm _ = NONE

        fun scan (curQ : int, ancList : (int * cross_path_step list) list, node : R.spanned) : unit =
          if curQ = 0 then
            (case isQuoteForm node of
               SOME arg =>
                 let val q = !nextQ in
                   nextQ := q + 1;
                   scan (q, [], arg)
                 end
             | NONE =>
                 case R.nodeOf node of
                   R.SCons (a, d) => (scan (0, [], a); scan (0, [], d))
                 | R.SVec _ =>
                     let val q = !nextQ in
                       nextQ := q + 1;
                       scan (q, [], node)
                     end
                 | R.SArray _ =>
                     let val q = !nextQ in
                       nextQ := q + 1;
                       scan (q, [], node)
                     end
                 | R.SStruct _ =>
                     let val q = !nextQ in
                       nextQ := q + 1;
                       scan (q, [], node)
                     end
                 | R.SLabelDef (id, body) =>
                     (if Option.isSome (IntMap.find (!defs, id)) then ()
                      else (defs := IntMap.insert (!defs, id, (0, node, []));
                            defOrder := id :: !defOrder);
                      scan (0, [], body))
                 | R.SLabelRef id => refs := (id, 0) :: !refs
                 | _ => ())
          else
            case R.nodeOf node of
              R.SLabelDef (id, body) =>
                (if Option.isSome (IntMap.find (!defs, id)) then ()
                 else (defs := IntMap.insert (!defs, id, (curQ, node, ancList));
                       defOrder := id :: !defOrder);
                 scan (curQ, (id, []) :: ancList, body))
            | R.SLabelRef id => refs := (id, curQ) :: !refs
            | R.SCons (a, d) =>
                (scan (curQ, List.map (fn (aid, p) => (aid, StepCar :: p)) ancList, a);
                 scan (curQ, List.map (fn (aid, p) => (aid, StepCdr :: p)) ancList, d))
            | R.SVec v =>
                Vector.appi (fn (i, el) =>
                  scan (curQ, List.map (fn (aid, p) => (aid, StepVec i :: p)) ancList, el)) v
            | R.SArray {elems, ...} =>
                Vector.app (fn el => scan (curQ, [], el)) elems
            | R.SStruct {slots, ...} =>
                List.app (fn (_, el) => scan (curQ, [], el)) slots
            | _ => ()

        val () = scan (0, [], form)
        val crossSet =
          List.foldl (fn ((id, refQ), acc) =>
            if Option.isSome (IntMap.find (!sharedRef, id)) then acc
            else
              case IntMap.find (!defs, id) of
                SOME (defQ, _, _) =>
                  if defQ > 0 andalso refQ <> defQ then IntSet.add (acc, id) else acc
              | NONE => acc) IntSet.empty (!refs)
      in
        if IntSet.isEmpty crossSet then
          ([], fn () => ())
        else
          let
            val savedShared = !sharedRef
            fun applyPath (baseExp, steps) =
              List.foldl (fn (st, acc) =>
                case st of
                  StepCar => C.PrimOp ("car", [acc], C.noSpan)
                | StepCdr => C.PrimOp ("cdr", [acc], C.noSpan)
                | StepVec i => C.PrimOp ("svref", [acc, C.Lit (C.CFix (IntInf.fromInt i))], C.noSpan))
                baseExp steps
            val bindsRev =
              List.foldl (fn (id, acc) =>
                if not (IntSet.member (crossSet, id)) then acc
                else
                  let
                    val (_, defNode, ancList) = IntMap.lookup (!defs, id)
                    val stamp = freshStamp c
                    val valExp =
                      case List.find (fn (aid, _) => Option.isSome (IntMap.find (!sharedRef, aid))) ancList of
                        SOME (aid, revPath) =>
                          let val aStamp = IntMap.lookup (!sharedRef, aid) in
                            applyPath (C.LexRef aStamp, List.rev revPath)
                          end
                      | NONE => expandQuotedForm (e, R.spanOf defNode, defNode)
                    val () = sharedRef := IntMap.insert (!sharedRef, id, stamp)
                  in
                    (stamp, valExp) :: acc
                  end) [] (List.rev (!defOrder))
              handle ex => (sharedRef := savedShared; raise ex)
          in
            (List.rev bindsRev, fn () => sharedRef := savedShared)
          end
      end

  and expandSpecialOp (e : env, hs : ClSym.sym, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val csp = S.toCoreSpan sp
      val nm = ClSym.name hs
    in
      if nm = "QUOTE" then
        (case args of
           [arg] => expandQuotedForm (e, sp, arg)
         | _ => fail (sp, "QUOTE requires exactly 1 argument"))
      else if nm = "IF" then
        (case args of
           [testF, thenF] => C.If (expandExp (e, testF), expandExp (e, thenF), C.Lit C.CNil)
         | [testF, thenF, elseF] => C.If (expandExp (e, testF), expandExp (e, thenF), expandExp (e, elseF))
         | _ => fail (sp, "IF requires 2 or 3 arguments"))
      else if nm = "PROGN" then
        wrapProgn (List.map (fn f => expandExp (e, f)) args)
      else if nm = "LOCALLY" then
        let
          val {decls, body, ...} = parseBody (e, false, args)
          val e' = applyFreeDecls (e, IntSet.empty, decls)
        in
          wrapProgn (List.map (fn f => expandExp (e', f)) body)
        end
      else if nm = "LET" then
        expandLet (e, args, sp)
      else if nm = "LET*" then
        expandLetStar (e, args, sp)
      else if nm = "FLET" then
        expandFlet (e, args, sp)
      else if nm = "LABELS" then
        expandLabels (e, args, sp)
      else if nm = "MACROLET" then
        expandMacrolet (e, args, sp)
      else if nm = "SYMBOL-MACROLET" then
        expandSymbolMacrolet (e, args, sp)
      else if nm = "FUNCTION" then
        (case args of
           [target] =>
             (case datumSymOpt target of
                SOME s =>
                  let
                    val fnSym = C.FunSym (symToRef (reg, s))
                    val k = funNameKey fnSym
                  in
                    case StringMap.find (#funs (unEnv e), k) of
                      SOME (FunLex st) => C.LexRef st
                    | SOME (FunMacro _) => fail (sp, "Cannot take FUNCTION of local macro " ^ ClSym.name s)
                    | NONE =>
                        if specialOperatorP s then
                          fail (sp, "Cannot take FUNCTION of special operator " ^ ClSym.name s)
                        else if Option.isSome (globalMacroFn (c, s)) then
                          fail (sp, "Cannot take FUNCTION of macro " ^ ClSym.name s)
                        else
                          emitFunRefExpr (c, reg, fnSym, s, csp)
                  end
              | NONE =>
                  case R.nodeOf target of
                    R.SCons (lh, lt) =>
                      (case datumSymOpt lh of
                         SOME ls =>
                           if isClSym (ls, "LAMBDA") then
                             case unpackProperList (R.spanOf target, "LAMBDA", lt) of
                               ll :: lBody => C.Lam (compileLambda (e, LL.Ordinary, NONE, NONE, ll, lBody, true, R.spanOf target))
                             | [] => fail (R.spanOf target, "Malformed LAMBDA in FUNCTION")
                           else if isClSym (ls, "SETF") then
                             let
                               val (fnNm, targetSym, _) = parseFunName (reg, target)
                               val k = funNameKey fnNm
                             in
                               case StringMap.find (#funs (unEnv e), k) of
                                 SOME (FunLex st) => C.LexRef st
                               | _ => emitFunRefExpr (c, reg, fnNm, targetSym, csp)
                             end
                           else fail (R.spanOf target, "Invalid argument to FUNCTION")
                       | NONE => fail (R.spanOf target, "Invalid argument to FUNCTION"))
                  | _ => fail (R.spanOf target, "Invalid argument to FUNCTION"))
         | _ => fail (sp, "FUNCTION requires exactly 1 argument"))
      else if nm = "SETQ" then
        expandSetq (e, args, sp)
      else if nm = "BLOCK" then
        (case args of
           nameF :: body =>
             let
               val bSym =
                 case datumSymOpt nameF of
                   SOME s => s
                 | NONE => fail (R.spanOf nameF, "BLOCK name must be a symbol")
               val bid = freshBlockId c
               val e' = bindBlock (e, bSym, bid)
               val bodyExp = wrapProgn (List.map (fn f => expandExp (e', f)) body)
             in
               C.Block {id = bid, name = symToRef (reg, bSym), escapes = false, body = bodyExp, span = csp}
             end
         | [] => fail (sp, "BLOCK requires a name"))
      else if nm = "RETURN-FROM" then
        (case args of
           [nameF] => expandReturnFrom (e, nameF, mkNil sp, sp)
         | [nameF, valF] => expandReturnFrom (e, nameF, valF, sp)
         | _ => fail (sp, "RETURN-FROM takes 1 or 2 arguments"))
      else if nm = "TAGBODY" then
        expandTagbody (e, args, sp)
      else if nm = "GO" then
        (case args of
           [tagF] =>
             let
               val key =
                 case datumSymOpt tagF of
                   SOME s => tagKeySym s
                 | NONE =>
                     case R.nodeOf tagF of
                       R.SAtom (R.ANum (R.NumInt z)) => tagKeyInt z
                     | _ => fail (R.spanOf tagF, "GO tag must be a symbol or integer")
             in
               case StringMap.find (#tags (unEnv e), key) of
                 SOME (tbId, segId) => C.Go {tagbodyId = tbId, segId = segId, span = csp}
               | NONE => fail (sp, "GO tag not in lexical scope")
             end
         | _ => fail (sp, "GO requires exactly 1 tag"))
      else if nm = "CATCH" then
        (case args of
           tagF :: body => C.Catch (expandExp (e, tagF), wrapProgn (List.map (fn f => expandExp (e, f)) body), csp)
         | [] => fail (sp, "CATCH requires a tag form"))
      else if nm = "THROW" then
        (case args of
           [tagF, valF] => C.Throw (expandExp (e, tagF), expandExp (e, valF), csp)
         | _ => fail (sp, "THROW requires exactly 2 arguments"))
      else if nm = "UNWIND-PROTECT" then
        (case args of
           protF :: cleanForms =>
             C.UnwindProtect (expandExp (e, protF), wrapProgn (List.map (fn f => expandExp (e, f)) cleanForms), csp)
         | [] => fail (sp, "UNWIND-PROTECT requires a protected form"))
      else if nm = "MULTIPLE-VALUE-CALL" then
        (case args of
           fnF :: argForms => C.MVCall (expandExp (e, fnF), List.map (fn f => expandExp (e, f)) argForms, csp)
         | [] => fail (sp, "MULTIPLE-VALUE-CALL requires a function form"))
      else if nm = "MULTIPLE-VALUE-PROG1" then
        (case args of
           firstF :: restForms => C.MVProg1 (expandExp (e, firstF), List.map (fn f => expandExp (e, f)) restForms)
         | [] => fail (sp, "MULTIPLE-VALUE-PROG1 requires at least 1 form"))
      else if nm = "PROGV" then
        (case args of
           symsF :: valsF :: body =>
             C.Progv (expandExp (e, symsF), expandExp (e, valsF), wrapProgn (List.map (fn f => expandExp (e, f)) body))
         | _ => fail (sp, "PROGV requires symbols, values, and body"))
      else if nm = "THE" then
        (case args of
           [_, formF] => expandExp (e, formF)
         | _ => fail (sp, "THE requires a value-type and a form"))
      else if nm = "LOAD-TIME-VALUE" then
        (case args of
           [formF] =>
             C.LoadTimeValue {id = freshLtvId c, form = expandExp (nullLexEnv e, formF), readOnly = false, span = csp}
         | [formF, roF] =>
             let
               val ro =
                 case datumSymOpt roF of
                   SOME s =>
                     if ClSym.isNil s then false
                     else if ClSym.isT s then true
                     else fail (R.spanOf roF, "LOAD-TIME-VALUE read-only-p must be T or NIL")
                 | NONE => fail (R.spanOf roF, "LOAD-TIME-VALUE read-only-p must be T or NIL")
             in
               C.LoadTimeValue {id = freshLtvId c, form = expandExp (nullLexEnv e, formF), readOnly = ro, span = csp}
             end
         | _ => fail (sp, "LOAD-TIME-VALUE requires 1 or 2 arguments"))
      else if nm = "EVAL-WHEN" then
        (case args of
           sitsF :: body =>
             let val sits = parseEvalWhenSituations (sitsF) in
               if #execute sits then wrapProgn (List.map (fn f => expandExp (e, f)) body)
               else C.Lit C.CNil
             end
         | [] => fail (sp, "EVAL-WHEN requires a situations list"))
      else
        fail (sp, "Unhandled special operator " ^ nm)
    end

  and parseEvalWhenSituations (sitsF : R.spanned) : eval_when_situations =
    let
      val sp = R.spanOf sitsF
      val items = unpackProperList (sp, "EVAL-WHEN situations", sitsF)
      val ct = ref false
      val lt = ref false
      val ex = ref false
      val () =
        List.app (fn item =>
          let val isp = R.spanOf item in
            case datumSymOpt item of
              SOME s =>
                if ClSym.isKeyword s then
                  case ClSym.name s of
                    "COMPILE-TOPLEVEL" => ct := true
                  | "LOAD-TOPLEVEL" => lt := true
                  | "EXECUTE" => ex := true
                  | kw => fail (isp, "Invalid EVAL-WHEN situation :" ^ kw)
                else if isClSym (s, "COMPILE") then
                  ct := true
                else if isClSym (s, "LOAD") then
                  lt := true
                else if isClSym (s, "EVAL") then
                  ex := true
                else
                  fail (isp, "EVAL-WHEN situation must be :COMPILE-TOPLEVEL, :LOAD-TOPLEVEL, :EXECUTE, COMPILE, LOAD, or EVAL")
            | NONE => fail (isp, "EVAL-WHEN situation must be a keyword")
          end) items
    in
      {compileToplevel = !ct, loadToplevel = !lt, execute = !ex}
    end

  and expandReturnFrom (e : env, nameF : R.spanned, valF : R.spanned, sp : S.span) : C.cl_exp =
    let
      val bSym =
        case datumSymOpt nameF of
          SOME s => s
        | NONE => fail (R.spanOf nameF, "RETURN-FROM block name must be a symbol")
    in
      case IntMap.find (#blocks (unEnv e), ClSym.id bSym) of
        SOME bid => C.ReturnFrom {id = bid, value = expandExp (e, valF), span = S.toCoreSpan sp}
      | NONE => fail (sp, "RETURN-FROM target block " ^ ClSym.name bSym ^ " not in lexical scope")
    end

  and expandLet (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val (bindForm, bodyForms) =
        case args of
          bf :: bs => (bf, bs)
        | [] => fail (sp, "LET requires a binding list")
      val bindItems = unpackProperList (R.spanOf bindForm, "LET bindings", bindForm)
      fun parseBind item =
        let val isp = R.spanOf item in
          case datumSymOpt item of
            SOME s => (checkBindableVar (isp, s); (s, mkNil isp, isp))
          | NONE =>
              case unpackProperList (isp, "LET binding", item) of
                [vF] =>
                  (case datumSymOpt vF of
                     SOME s => (checkBindableVar (R.spanOf vF, s); (s, mkNil isp, isp))
                   | NONE => fail (R.spanOf vF, "LET variable must be a symbol"))
              | [vF, initF] =>
                  (case datumSymOpt vF of
                     SOME s => (checkBindableVar (R.spanOf vF, s); (s, initF, isp))
                   | NONE => fail (R.spanOf vF, "LET variable must be a symbol"))
              | _ => fail (isp, "Malformed LET binding")
        end
      val parsedBinds = List.map parseBind bindItems
      fun checkDup ([], _) = ()
        | checkDup ((s, _, bsp) :: rest, seen) =
            if IntSet.member (seen, ClSym.id s) then
              fail (bsp, "Duplicate variable " ^ ClSym.name s ^ " in LET")
            else checkDup (rest, IntSet.add (seen, ClSym.id s))
      val () = checkDup (parsedBinds, IntSet.empty)

      val boundIds = List.foldl (fn ((s, _, _), acc) => IntSet.add (acc, ClSym.id s)) IntSet.empty parsedBinds
      val {decls, specialBoundSet, body, ...} = parseBody (e, false, bodyForms)
      val envAfterFree = applyFreeDecls (e, boundIds, decls)

      val compiled = List.map (fn (s, initF, _) =>
        let
          val rhs = expandExp (e, initF)
          val st = freshStamp c
          val isSpec = IntSet.member (specialBoundSet, ClSym.id s) orelse ClSym.isSpecial s
        in
          (s, st, rhs, isSpec)
        end) parsedBinds

      val bodyEnv =
        List.foldl (fn ((s, st, _, isSpec), acc) =>
          if isSpec then bindSpecVar (acc, s) else bindLexVar (acc, s, st))
        envAfterFree compiled

      val lexBinds = List.mapPartial (fn (_, st, rhs, isSpec) =>
        if isSpec then NONE else SOME (st, rhs)) compiled
      val specBinds = List.mapPartial (fn (s, _, rhs, isSpec) =>
        if isSpec then SOME (s, rhs) else NONE) compiled

      val csp = S.toCoreSpan sp
      val bodyExp = wrapProgn (List.map (fn f => expandExp (bodyEnv, f)) body)
      val withSpec = wrapSpecBindings (c, reg, specBinds, bodyExp, csp)
    in
      if null lexBinds then withSpec
      else if null specBinds then C.Let (lexBinds, bodyExp)
      else
        (* Evaluate all init-forms before SpecBind/Let take effect *)
        let
          val specTmps = List.map (fn (s, rhs) => (s, freshStamp c, rhs)) specBinds
          val allLetBinds = lexBinds @ List.map (fn (_, st, rhs) => (st, rhs)) specTmps
          val specBindPairs = List.map (fn (s, st, _) => (s, C.LexRef st)) specTmps
        in
          C.Let (allLetBinds, wrapSpecBindings (c, reg, specBindPairs, bodyExp, csp))
        end
    end

  and expandLetStar (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val (bindForm, bodyForms) =
        case args of
          bf :: bs => (bf, bs)
        | [] => fail (sp, "LET* requires a binding list")
      val bindItems = unpackProperList (R.spanOf bindForm, "LET* bindings", bindForm)
      fun parseBind item =
        let val isp = R.spanOf item in
          case datumSymOpt item of
            SOME s => (checkBindableVar (isp, s); (s, mkNil isp))
          | NONE =>
              case unpackProperList (isp, "LET* binding", item) of
                [vF] =>
                  (case datumSymOpt vF of
                     SOME s => (checkBindableVar (R.spanOf vF, s); (s, mkNil isp))
                   | NONE => fail (R.spanOf vF, "LET* variable must be a symbol"))
              | [vF, initF] =>
                  (case datumSymOpt vF of
                     SOME s => (checkBindableVar (R.spanOf vF, s); (s, initF))
                   | NONE => fail (R.spanOf vF, "LET* variable must be a symbol"))
              | _ => fail (isp, "Malformed LET* binding")
        end
      val parsedBinds = List.map parseBind bindItems
      val boundIds = List.foldl (fn ((s, _), acc) => IntSet.add (acc, ClSym.id s)) IntSet.empty parsedBinds
      val {decls, specialBoundSet, body, ...} = parseBody (e, false, bodyForms)

      fun build ([], curEnv) =
            let val bodyEnv = applyFreeDecls (curEnv, boundIds, decls) in
              wrapProgn (List.map (fn f => expandExp (bodyEnv, f)) body)
            end
        | build ((s, initF) :: rest, curEnv) =
            let
              val rhs = expandExp (curEnv, initF)
              val isSpec = IntSet.member (specialBoundSet, ClSym.id s) orelse ClSym.isSpecial s
            in
              if isSpec then
                wrapSpecBindings (c, reg, [(s, rhs)], build (rest, bindSpecVar (curEnv, s)), S.toCoreSpan sp)
              else
                let val st = freshStamp c in
                  C.Let ([(st, rhs)], build (rest, bindLexVar (curEnv, s, st)))
                end
            end
    in
      build (parsedBinds, e)
    end

  and expandFlet (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val (defsForm, bodyForms) =
        case args of
          df :: bs => (df, bs)
        | [] => fail (sp, "FLET requires a function list")
      val defItems = unpackProperList (R.spanOf defsForm, "FLET definitions", defsForm)
      fun compileDef item =
        let val isp = R.spanOf item in
          case unpackProperList (isp, "FLET definition", item) of
            fnF :: llF :: fBody =>
              let
                val (fnName, blkSym, fsp) = parseFunName (reg, fnF)
                val () = case fnName of C.FunSym _ => checkNotSpecialOp (fsp, blkSym, "bind with FLET") | C.FunSetf _ => ()
                val lam = compileLambda (e, LL.Ordinary, SOME fnName, SOME blkSym, llF, fBody, true, isp)
                val st = freshStamp c
              in
                (fnName, st, C.Lam lam)
              end
          | _ => fail (isp, "Malformed FLET function definition")
        end
      val compiledDefs = List.map compileDef defItems
      val {decls, body, ...} = parseBody (e, false, bodyForms)
      val e1 = List.foldl (fn ((fnName, st, _), acc) => bindFun (acc, fnName, FunLex st)) e compiledDefs
      val e2 = applyFreeDecls (e1, IntSet.empty, decls)
      val bodyExp = wrapProgn (List.map (fn f => expandExp (e2, f)) body)
    in
      if null compiledDefs then bodyExp
      else C.Let (List.map (fn (_, st, lam) => (st, lam)) compiledDefs, bodyExp)
    end

  and expandLabels (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val (defsForm, bodyForms) =
        case args of
          df :: bs => (df, bs)
        | [] => fail (sp, "LABELS requires a function list")
      val defItems = unpackProperList (R.spanOf defsForm, "LABELS definitions", defsForm)
      val headers = List.map (fn item =>
        let val isp = R.spanOf item in
          case unpackProperList (isp, "LABELS definition", item) of
            fnF :: llF :: fBody =>
              let
                val (fnName, blkSym, fsp) = parseFunName (reg, fnF)
                val () = case fnName of C.FunSym _ => checkNotSpecialOp (fsp, blkSym, "bind with LABELS") | C.FunSetf _ => ()
                val st = freshStamp c
              in
                (fnName, blkSym, st, llF, fBody, isp)
              end
          | _ => fail (isp, "Malformed LABELS function definition")
        end) defItems
      val eWithNames = List.foldl (fn ((fnName, _, st, _, _, _), acc) =>
        bindFun (acc, fnName, FunLex st)) e headers
      val {decls, body, ...} = parseBody (eWithNames, false, bodyForms)
      val eBody = applyFreeDecls (eWithNames, IntSet.empty, decls)
      val compiledPairs = List.map (fn (fnName, blkSym, st, llF, fBody, isp) =>
        (st, compileLambda (eWithNames, LL.Ordinary, SOME fnName, SOME blkSym, llF, fBody, true, isp))) headers
      val bodyExp = wrapProgn (List.map (fn f => expandExp (eBody, f)) body)
    in
      if null compiledPairs then bodyExp
      else C.Labels (compiledPairs, bodyExp)
    end

  and expandMacrolet (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val vm = #vm (unCtx c)
      val (defsForm, bodyForms) =
        case args of
          df :: bs => (df, bs)
        | [] => fail (sp, "MACROLET requires a macro list")
      val defItems = unpackProperList (R.spanOf defsForm, "MACROLET definitions", defsForm)
      fun compileDef item =
        let val isp = R.spanOf item in
          case unpackProperList (isp, "MACROLET definition", item) of
            nmF :: llF :: mBody =>
              let
                val mSym =
                  case datumSymOpt nmF of
                    SOME s => (checkNotSpecialOp (R.spanOf nmF, s, "shadow with MACROLET"); s)
                  | NONE => fail (R.spanOf nmF, "MACROLET name must be a symbol")
                val savedPres = !(#preserveUninternedQuote (unCtx c))
                val () = #preserveUninternedQuote (unCtx c) := true
                val (macLam, _) =
                  (compileMacroLambda (e, LL.Macro, mSym, llF, mBody, false, false, isp)
                   before (#preserveUninternedQuote (unCtx c) := savedPres))
                  handle ex => (#preserveUninternedQuote (unCtx c) := savedPres; raise ex)
                val fnVal =
                  case vmEvalExp (c, C.Lam macLam) of
                    I.Done [v] => v
                  | I.Uncaught cond => fail (isp, "Error compiling MACROLET " ^ ClSym.name mSym ^ ": " ^ I.valueToString cond)
                  | _ => fail (isp, "Failed to evaluate MACROLET transformer " ^ ClSym.name mSym)
              in
                (C.FunSym (symToRef (reg, mSym)), FunMacro fnVal)
              end
          | _ => fail (isp, "Malformed MACROLET definition")
        end
      val compiledMacros = List.map compileDef defItems
      val {decls, body, ...} = parseBody (e, false, bodyForms)
      val e1 = List.foldl (fn ((fnNm, b), acc) => bindFun (acc, fnNm, b)) e compiledMacros
      val e2 = applyFreeDecls (e1, IntSet.empty, decls)
    in
      wrapProgn (List.map (fn f => expandExp (e2, f)) body)
    end

  and expandSymbolMacrolet (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val (defsForm, bodyForms) =
        case args of
          df :: bs => (df, bs)
        | [] => fail (sp, "SYMBOL-MACROLET requires a binding list")
      val defItems = unpackProperList (R.spanOf defsForm, "SYMBOL-MACROLET bindings", defsForm)
      val parsedBinds = List.map (fn item =>
        let val isp = R.spanOf item in
          case unpackProperList (isp, "SYMBOL-MACROLET binding", item) of
            [vF, expF] =>
              (case datumSymOpt vF of
                 SOME s =>
                   let val () = checkBindableVar (R.spanOf vF, s) in
                     if ClSym.isSpecial s then
                       fail (R.spanOf vF, "Cannot bind globally special variable " ^ ClSym.name s ^ " in SYMBOL-MACROLET")
                     else (s, expF, R.spanOf vF)
                   end
               | NONE => fail (R.spanOf vF, "SYMBOL-MACROLET variable must be a symbol"))
          | _ => fail (isp, "Malformed SYMBOL-MACROLET binding")
        end) defItems
      val boundIds = List.foldl (fn ((s, _, _), acc) => IntSet.add (acc, ClSym.id s)) IntSet.empty parsedBinds
      val {decls, specialBoundSet, body, ...} = parseBody (e, false, bodyForms)
      val () =
        List.app (fn (s, _, vsp) =>
          if IntSet.member (specialBoundSet, ClSym.id s) then
            fail (vsp, "Cannot declare SYMBOL-MACROLET variable " ^ ClSym.name s ^ " SPECIAL")
          else ()) parsedBinds
      val e1 = List.foldl (fn ((s, expF, _), acc) => bindSymMacro (acc, s, expF)) e parsedBinds
      val e2 = applyFreeDecls (e1, boundIds, decls)
    in
      wrapProgn (List.map (fn f => expandExp (e2, f)) body)
    end

  and expandSetq (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val reg = pkgRegistry e
      val csp = S.toCoreSpan sp
      fun pairs [] = []
        | pairs [lone] = fail (R.spanOf lone, "SETQ requires an even number of arguments")
        | pairs (vF :: valF :: rest) = (vF, valF) :: pairs rest
      val ps = pairs args
      fun one (vF, valF) =
        let val vsp = R.spanOf vF in
          case datumSymOpt vF of
            NONE => fail (vsp, "SETQ target must be a symbol")
          | SOME s =>
              let val () = checkBindableVar (vsp, s) in
                case IntMap.find (#vars (unEnv e), ClSym.id s) of
                  SOME (VarSymMacro expForm) =>
                    expandExp (incMacroDepth (sp, e),
                      mkList (sp, [mkSym (sp, clIntern (reg, "SETF")), expForm, valF]))
                | SOME (VarLex st) => C.LexSet (st, expandExp (e, valF))
                | SOME VarSpecial => emitSpecSetExpr (#ctx (unEnv e), reg, s, expandExp (e, valF), csp)
                | NONE =>
                    case IntMap.find (!(#globalSymMacros (unCtx (#ctx (unEnv e)))), ClSym.id s) of
                      SOME expForm =>
                        expandExp (incMacroDepth (sp, e),
                          mkList (sp, [mkSym (sp, clIntern (reg, "SETF")), expForm, valF]))
                    | NONE => emitSpecSetExpr (#ctx (unEnv e), reg, s, expandExp (e, valF), csp)
              end
        end
    in
      wrapProgn (List.map one ps)
    end

  and expandTagbody (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = pkgRegistry e
      val tbId = freshTagbodyId c

      fun classifyTag (f : R.spanned) : (string * C.tag_label * S.span) option =
        case datumSymOpt f of
          SOME s => SOME (tagKeySym s, C.TagSym (symToRef (reg, s)), R.spanOf f)
        | NONE =>
            case R.nodeOf f of
              R.SAtom (R.ANum (R.NumInt z)) => SOME (tagKeyInt z, C.TagInt z, R.spanOf f)
            | _ => NONE

      (* Partition into entry statements and tagged segments *)
      fun split ([], curTagOpt, curForms, accEntry, accSegs, seenTags) =
            let
              val (entryForms, finalSegs) =
                case curTagOpt of
                  NONE => (List.rev curForms, List.rev accSegs)
                | SOME (key, lbl, segId) => (accEntry, List.rev ((key, lbl, segId, List.rev curForms) :: accSegs))
            in
              (entryForms, finalSegs)
            end
        | split (f :: rest, curTagOpt, curForms, accEntry, accSegs, seenTags) =
            case classifyTag f of
              SOME (key, lbl, tsp) =>
                if StringSet.member (seenTags, key) then
                  fail (tsp, "Duplicate TAGBODY tag")
                else
                  let
                    val segId = freshSegId c
                    val seen' = StringSet.add (seenTags, key)
                  in
                    case curTagOpt of
                      NONE => split (rest, SOME (key, lbl, segId), [], List.rev curForms, accSegs, seen')
                    | SOME (pk, pl, ps) =>
                        split (rest, SOME (key, lbl, segId), [], accEntry, (pk, pl, ps, List.rev curForms) :: accSegs, seen')
                  end
            | NONE =>
                (case R.nodeOf f of
                   R.SCons _ => split (rest, curTagOpt, f :: curForms, accEntry, accSegs, seenTags)
                 | _ => fail (R.spanOf f, "Invalid non-tag atomic form in TAGBODY"))

      val (entryForms, segList) = split (args, NONE, [], [], [], StringSet.empty)
      val tagEntries = List.map (fn (k, _, segId, _) => (k, (tbId, segId))) segList
      val e' = bindTags (e, tagEntries)
      val entryExp = wrapProgn (List.map (fn f => expandExp (e', f)) entryForms)
      val segsExp = List.map (fn (_, lbl, segId, forms) =>
        (segId, lbl, wrapProgn (List.map (fn f => expandExp (e', f)) forms))) segList
    in
      C.Tagbody {
        id = tbId,
        escapes = false,
        entry = entryExp,
        segments = segsExp,
        span = S.toCoreSpan sp
      }
    end

  (* ---- Defining & bootstrap forms ---- *)

  and expandDefun (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val (fnF, llF, bodyForms) =
        case args of
          fnF :: llF :: body => (fnF, llF, body)
        | _ => fail (sp, "DEFUN requires name and lambda-list")
      val (fnName, blkSym, fsp) = parseFunName (reg, fnF)
      val () = checkNotSpecialOp (fsp, blkSym, "redefine with DEFUN")
      val lam = compileLambda (e, LL.Ordinary, SOME fnName, SOME blkSym, llF, bodyForms, true, sp)
      val csp = S.toCoreSpan sp
      val nameLit = emitFunNameExpr (c, reg, fnName, blkSym, csp)
    in
      C.PrimOp ("$defun", [nameLit, C.Lam lam], csp)
    end

  and expandDefmacro (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val vm = #vm (unCtx c)
      val (nmF, llF, bodyForms) =
        case args of
          nmF :: llF :: body => (nmF, llF, body)
        | _ => fail (sp, "DEFMACRO requires name and lambda-list")
      val mSym =
        case datumSymOpt nmF of
          SOME s => (checkNotSpecialOp (R.spanOf nmF, s, "redefine with DEFMACRO"); s)
        | NONE => fail (R.spanOf nmF, "DEFMACRO name must be a symbol")
      val hasLexBindings =
        IntMap.foldl (fn (VarLex _, _) => true | (_, acc) => acc) false (#vars (unEnv e))
        orelse StringMap.foldl (fn (FunLex _, _) => true | (_, acc) => acc) false (#funs (unEnv e))
      val savedPres = !(#preserveUninternedQuote (unCtx c))
      val () = #preserveUninternedQuote (unCtx c) := false
      val (macLam, docOpt) =
        (compileMacroLambda (e, LL.Macro, mSym, llF, bodyForms, false, true, sp)
         before (#preserveUninternedQuote (unCtx c) := savedPres))
        handle ex => (#preserveUninternedQuote (unCtx c) := savedPres; raise ex)
      val () =
        (#lazyMacros (unCtx c) := IntMap.remove (!(#lazyMacros (unCtx c)), ClSym.id mSym);
         #stdlibMacroIds (unCtx c) := IntSet.remove (!(#stdlibMacroIds (unCtx c)), ClSym.id mSym);
         if hasLexBindings then
           #globalMacros (unCtx c) := IntMap.remove (!(#globalMacros (unCtx c)), ClSym.id mSym)
         else
           let
             val fnVal =
               case vmEvalExp (c, C.Lam macLam) of
                 I.Done [v] => v
               | I.Uncaught cond => fail (sp, "Error compiling DEFMACRO " ^ ClSym.name mSym ^ ": " ^ I.valueToString cond)
               | _ => fail (sp, "Failed to evaluate DEFMACRO transformer " ^ ClSym.name mSym)
           in
             #globalMacros (unCtx c) := IntMap.insert (!(#globalMacros (unCtx c)), ClSym.id mSym, fnVal)
           end)
      val mRef = symToRef (reg, mSym)
      val csp = S.toCoreSpan sp
      val symExp = emitSymExpr (c, reg, mSym, csp)
      val regExp = C.PrimOp ("$register-macro", [symExp, C.Lam macLam], csp)
    in
      ClSym.setMacro (mSym, true);
      if not hasLexBindings then
        #exportedMacros (unCtx c) := {name = mRef, core = macLam} :: !(#exportedMacros (unCtx c))
      else ();
      case docOpt of
        SOME d =>
          C.Progn [
            regExp,
            C.PrimOp ("$set-doc", [symExp, C.Lit (C.CSym (clSymRef "FUNCTION")), C.Lit (C.CStr d)], csp),
            symExp
          ]
      | NONE => regExp
    end

  and expandDefineSymbolMacro (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
    in
      case args of
        [symF, expF] =>
          (case datumSymOpt symF of
             SOME s =>
               let val () = checkBindableVar (R.spanOf symF, s) in
                 if ClSym.isSpecial s then
                   fail (R.spanOf symF, "Cannot define symbol-macro on special variable " ^ ClSym.name s)
                 else (
                   #globalSymMacros (unCtx c) := IntMap.insert (!(#globalSymMacros (unCtx c)), ClSym.id s, expF);
                   C.Lit (C.CSym (symToRef (reg, s)))
                 )
               end
           | NONE => fail (R.spanOf symF, "DEFINE-SYMBOL-MACRO name must be a symbol"))
      | _ => fail (sp, "DEFINE-SYMBOL-MACRO requires symbol and expansion")
    end

  and expandDefineCompilerMacro (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val csp = S.toCoreSpan sp
      val (fnF, llF, bodyForms) =
        case args of
          fnF :: llF :: body => (fnF, llF, body)
        | _ => fail (sp, "DEFINE-COMPILER-MACRO requires name and lambda-list")
      val (fnName, blkSym, fsp) = parseFunName (reg, fnF)
      val () = case fnName of C.FunSym _ => checkNotSpecialOp (fsp, blkSym, "define compiler macro on") | C.FunSetf _ => ()
      val hasLexBindings =
        IntMap.foldl (fn (VarLex _, _) => true | (_, acc) => acc) false (#vars (unEnv e))
        orelse StringMap.foldl (fn (FunLex _, _) => true | (_, acc) => acc) false (#funs (unEnv e))
      val (macLam, docOpt) = compileMacroLambda (e, LL.Macro, blkSym, llF, bodyForms, true, true, sp)
      val () =
        if hasLexBindings then ()
        else
          let
            val fnVal =
              case vmEvalExp (c, C.Lam macLam) of
                I.Done [v] => v
              | I.Uncaught cond => fail (sp, "Error compiling DEFINE-COMPILER-MACRO: " ^ I.valueToString cond)
              | _ => fail (sp, "Failed to evaluate DEFINE-COMPILER-MACRO transformer")
          in
            #globalCompilerMacros (unCtx c) := StringMap.insert (!(#globalCompilerMacros (unCtx c)), funNameKey fnName, fnVal)
          end
      val blkSymExp = emitSymExpr (c, reg, blkSym, csp)
      val fnNameExp =
        case fnName of
          C.FunSym _ => blkSymExp
        | C.FunSetf _ => C.PrimOp ("list", [C.Lit (C.CSym (clSymRef "SETF")), blkSymExp], csp)
      val nmSt = freshStamp c
      val regExp = C.PrimOp ("$register-compiler-macro", [C.LexRef nmSt, C.Lam macLam], csp)
      val docExps =
        case docOpt of
          SOME d => [C.PrimOp ("$set-doc", [C.LexRef nmSt, C.Lit (C.CSym (clSymRef "COMPILER-MACRO")), C.Lit (C.CStr d)], csp)]
        | NONE => []
    in
      C.Let ([(nmSt, fnNameExp)], C.Progn (regExp :: docExps @ [C.LexRef nmSt]))
    end

  and expandDeclaim (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val reg = pkgRegistry e
      val csp = S.toCoreSpan sp
      val decls = List.concat (List.map (fn s => parseDeclSpec (e, true, s)) args)
      val specSyms = List.concat (List.map (fn d => applyGlobalDecl (e, d)) decls)
      val specExps = List.map (fn s =>
        C.PrimOp ("$proclaim-special", [C.Lit (C.CSym (symToRef (reg, s)))], csp)) specSyms
      fun fnNameLit (C.FunSym sr) = C.Lit (C.CSym sr)
        | fnNameLit (C.FunSetf sr) =
            C.Lit (C.CCons (C.CSym (clSymRef "SETF"), C.CCons (C.CSym sr, C.CNil)))
      val inlineExps =
        List.concat (List.map (fn d =>
          case d of
            DeclInline (InlineYes, fns) =>
              List.map (fn (fnNm, _) => C.PrimOp ("$proclaim-inline", [fnNameLit fnNm], csp)) fns
          | DeclInline (InlineNo, fns) =>
              List.map (fn (fnNm, _) => C.PrimOp ("$proclaim-notinline", [fnNameLit fnNm], csp)) fns
          | _ => []) decls)
    in
      wrapProgn (specExps @ inlineExps @ [C.Lit C.CNil])
    end

  and expandDefvar (e : env, args : R.spanned list, forceSet : bool, sp : S.span) : C.cl_exp =
    let
      val reg = pkgRegistry e
      val csp = S.toCoreSpan sp
      val (nmF, initOpt, docOpt) =
        case args of
          [nmF] =>
            if forceSet then fail (sp, "DEFPARAMETER requires an initial value")
            else (nmF, NONE, NONE)
        | [nmF, initF] => (nmF, SOME initF, NONE)
        | [nmF, initF, docF] =>
            (case datumStrOpt docF of
               SOME d => (nmF, SOME initF, SOME d)
             | NONE => fail (R.spanOf docF, "DEFVAR/DEFPARAMETER documentation must be a string"))
        | _ => fail (sp, "Malformed DEFVAR/DEFPARAMETER form")
      val sym =
        case datumSymOpt nmF of
          SOME s => (checkBindableVar (R.spanOf nmF, s); s)
        | NONE => fail (R.spanOf nmF, "DEFVAR/DEFPARAMETER name must be a symbol")
      val c = #ctx (unEnv e)
      val () = ClSym.setSpecial (sym, true)
      val symExp = emitSymExpr (c, reg, sym, csp)
      val proclaimExp = C.PrimOp ("$proclaim-special", [symExp], csp)
      val docExps =
        case docOpt of
          SOME d => [C.PrimOp ("$set-doc", [symExp, C.Lit (C.CSym (clSymRef "VARIABLE")), C.Lit (C.CStr d)], csp)]
        | NONE => []
    in
      case initOpt of
        NONE => C.Progn (proclaimExp :: docExps @ [symExp])
      | SOME initF =>
          let val initExp = expandExp (e, initF) in
            if forceSet then
              C.Progn (proclaimExp :: emitSpecSetExpr (c, reg, sym, initExp, csp) :: docExps @ [symExp])
            else
              C.Progn (
                proclaimExp ::
                C.If (C.PrimOp ("$boundp", [symExp], csp),
                      C.Lit C.CNil,
                      emitSpecSetExpr (c, reg, sym, initExp, csp)) ::
                docExps @
                [symExp]
              )
          end
    end

  and expandDefconstant (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val csp = S.toCoreSpan sp
      val (nmF, initF, docOpt) =
        case args of
          [nmF, initF] => (nmF, initF, NONE)
        | [nmF, initF, docF] =>
            (case datumStrOpt docF of
               SOME d => (nmF, initF, SOME d)
             | NONE => fail (R.spanOf docF, "DEFCONSTANT documentation must be a string"))
        | _ => fail (sp, "Malformed DEFCONSTANT form")
      val sym =
        case datumSymOpt nmF of
          SOME s =>
            if ClSym.isNil s orelse ClSym.isT s orelse ClSym.isKeyword s then
              fail (R.spanOf nmF, "Cannot redefine standard constant " ^ ClSym.name s)
            else s
        | NONE => fail (R.spanOf nmF, "DEFCONSTANT name must be a symbol")
      val initExp = expandExp (e, initF)
      val symExp = emitSymExpr (c, reg, sym, csp)
      val () = ClSym.setConstant (sym, true)
      val docExps =
        case docOpt of
          SOME d => [C.PrimOp ("$set-doc", [symExp, C.Lit (C.CSym (clSymRef "VARIABLE")), C.Lit (C.CStr d)], csp)]
        | NONE => []
    in
      C.Progn (C.PrimOp ("$proclaim-constant", [symExp, initExp], csp) :: docExps @ [symExp])
    end

  and strDesignator (sp : S.span, form : R.spanned) : string =
    case datumStrOpt form of
      SOME s => s
    | NONE =>
        case R.nodeOf form of
          R.SAtom (R.AChar cp) => Utf8.implode [cp]
        | R.SAtom (R.ASym s) => ClSym.name s
        | R.SAtom R.ANil => "NIL"
        | R.SAtom R.AT => "T"
        | _ => fail (sp, "Expected string designator")

  and expandTopLevelInPackage (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
    in
      case args of
        [nmF] =>
          let
            val pName = strDesignator (R.spanOf nmF, nmF)
            val pkg =
              case P.findPackage (reg, pName) of
                SOME p => p
              | NONE => fail (sp, "IN-PACKAGE: no such package " ^ pName)
            val () = ignore (setCurrentPackage (e, pkg))
            val canonical = case P.packageName pkg of SOME n => n | NONE => pName
          in
            C.PrimOp ("$in-package", [C.Lit (C.CStr canonical)], S.toCoreSpan sp)
          end
      | _ => fail (sp, "IN-PACKAGE requires exactly 1 package designator")
    end

  and expandInPackage (_ : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    case args of
      [nmF] =>
        let
          val pName = strDesignator (R.spanOf nmF, nmF)
        in
          C.PrimOp ("$in-package", [C.Lit (C.CStr pName)], S.toCoreSpan sp)
        end
    | _ => fail (sp, "IN-PACKAGE requires exactly 1 package designator")

  and expandDefpackage (e : env, isTopLevel : bool, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val (nmF, clauses) =
        case args of
          nmF :: cs => (nmF, cs)
        | [] => fail (sp, "DEFPACKAGE requires a package name")
      val pkgName = strDesignator (R.spanOf nmF, nmF)
      val nicknames : string list ref = ref []
      val doc : string option ref = ref NONE
      val size : int option ref = ref NONE
      val shadows : string list ref = ref []
      val shadowImports : (string * string list) list ref = ref []
      val uses : string list option ref = ref NONE
      val imports : (string * string list) list ref = ref []
      val interns : string list ref = ref []
      val exports : string list ref = ref []
      val localNicks : (string * string) list ref = ref []

      fun parseStrList xs = List.map (fn x => strDesignator (R.spanOf x, x)) xs

      val () =
        List.app (fn clause =>
          let val csp = R.spanOf clause in
            case unpackProperList (csp, "DEFPACKAGE option", clause) of
              kwF :: rest =>
                (case datumSymOpt kwF of
                   SOME kw =>
                     if not (ClSym.isKeyword kw) then
                       fail (R.spanOf kwF, "DEFPACKAGE option must start with a keyword")
                     else
                       (case ClSym.name kw of
                          "NICKNAMES" => nicknames := !nicknames @ parseStrList rest
                        | "DOCUMENTATION" =>
                            (if Option.isSome (!doc) then
                               fail (csp, "DEFPACKAGE: duplicate :DOCUMENTATION option")
                             else ();
                             case rest of
                               [dF] =>
                                 (case datumStrOpt dF of
                                    SOME s => doc := SOME s
                                  | NONE => fail (R.spanOf dF, ":DOCUMENTATION must be a string"))
                             | _ => fail (csp, ":DOCUMENTATION takes 1 string"))
                        | "SIZE" =>
                            (if Option.isSome (!size) then
                               fail (csp, "DEFPACKAGE: duplicate :SIZE option")
                             else ();
                             case rest of
                               [sF] =>
                                 (case R.nodeOf sF of
                                    R.SAtom (R.ANum (R.NumInt z)) => size := SOME (IntInf.toInt z)
                                  | _ => fail (R.spanOf sF, ":SIZE must be an integer"))
                             | _ => fail (csp, ":SIZE takes 1 integer"))
                        | "SHADOW" => shadows := !shadows @ parseStrList rest
                        | "SHADOWING-IMPORT-FROM" =>
                            (case rest of
                               pF :: syms => shadowImports := !shadowImports @ [(strDesignator (R.spanOf pF, pF), parseStrList syms)]
                             | [] => fail (csp, ":SHADOWING-IMPORT-FROM requires package name"))
                        | "USE" =>
                            let val cur = case !uses of NONE => [] | SOME us => us in
                              uses := SOME (cur @ parseStrList rest)
                            end
                        | "IMPORT-FROM" =>
                            (case rest of
                               pF :: syms => imports := !imports @ [(strDesignator (R.spanOf pF, pF), parseStrList syms)]
                             | [] => fail (csp, ":IMPORT-FROM requires package name"))
                        | "INTERN" => interns := !interns @ parseStrList rest
                        | "EXPORT" => exports := !exports @ parseStrList rest
                        | "LOCAL-NICKNAMES" =>
                            List.app (fn pairF =>
                              case unpackProperList (R.spanOf pairF, ":LOCAL-NICKNAMES pair", pairF) of
                                [nickF, tgtF] =>
                                  localNicks := !localNicks @ [(strDesignator (R.spanOf nickF, nickF), strDesignator (R.spanOf tgtF, tgtF))]
                              | _ => fail (R.spanOf pairF, "Malformed :LOCAL-NICKNAMES entry")) rest
                        | other => fail (R.spanOf kwF, "Unknown DEFPACKAGE option :" ^ other))
                 | NONE => fail (R.spanOf kwF, "DEFPACKAGE option must start with a keyword"))
            | [] => fail (csp, "Empty DEFPACKAGE option")
          end) clauses

      (* CLHS DEFPACKAGE: names across :shadow, :shadowing-import-from, :import-from,
         and :intern must be mutually disjoint, and :export and :intern must be disjoint. *)
      val () =
        let
          fun toSet xs = List.foldl (fn (s, acc) => StringSet.add (acc, s)) StringSet.empty xs
          val shSet = toSet (!shadows)
          val shiSet = toSet (List.concat (List.map #2 (!shadowImports)))
          val impSet = toSet (List.concat (List.map #2 (!imports)))
          val intSet = toSet (!interns)
          val expSet = toSet (!exports)
          fun checkDisjoint (s1, s2, msg) =
            StringSet.app (fn nm =>
              if StringSet.member (s2, nm) then fail (sp, "DEFPACKAGE: " ^ msg ^ ": " ^ nm)
              else ()) s1
        in
          checkDisjoint (shSet, shiSet, "symbol in both :SHADOW and :SHADOWING-IMPORT-FROM");
          checkDisjoint (shSet, impSet, "symbol in both :SHADOW and :IMPORT-FROM");
          checkDisjoint (shSet, intSet, "symbol in both :SHADOW and :INTERN");
          checkDisjoint (shiSet, impSet, "symbol in both :SHADOWING-IMPORT-FROM and :IMPORT-FROM");
          checkDisjoint (shiSet, intSet, "symbol in both :SHADOWING-IMPORT-FROM and :INTERN");
          checkDisjoint (impSet, intSet, "symbol in both :IMPORT-FROM and :INTERN");
          checkDisjoint (expSet, intSet, "symbol in both :EXPORT and :INTERN")
        end

      val spec : P.defpackage_spec = {
        name = pkgName,
        nicknames = !nicknames,
        documentation = !doc,
        size = !size,
        shadows = !shadows,
        shadowingImportFrom = !shadowImports,
        use = !uses,
        importFrom = !imports,
        interns = !interns,
        exports = !exports,
        localNicknames = !localNicks
      }
      val () =
        if not (Option.isSome (!externalEvalHooks)) then
          (ignore (P.defpackage (reg, spec))
           handle P.PackageError {message, ...} => fail (sp, "DEFPACKAGE error: " ^ message))
        else if isTopLevel then
          (ignore (P.defpackage (reg, spec))
           handle P.PackageError _ => ())
        else ()
      fun strListDatum xs =
        List.foldr (fn (s, acc) => C.CCons (C.CStr s, acc)) C.CNil xs
      fun pairListDatum xs =
        List.foldr (fn ((p, ss), acc) => C.CCons (C.CCons (C.CStr p, strListDatum ss), acc)) C.CNil xs
      fun nickListDatum xs =
        List.foldr (fn ((a, b), acc) => C.CCons (C.CCons (C.CStr a, C.CStr b), acc)) C.CNil xs
      val specVec = C.CVec (Vector.fromList [
        C.CStr pkgName,
        strListDatum (!nicknames),
        case !doc of SOME d => C.CStr d | NONE => C.CNil,
        case !size of SOME n => C.CFix (IntInf.fromInt n) | NONE => C.CNil,
        strListDatum (!shadows),
        pairListDatum (!shadowImports),
        case !uses of SOME us => strListDatum us | NONE => C.CSym {pkg = SOME "KEYWORD", name = "UNSPECIFIED"},
        pairListDatum (!imports),
        strListDatum (!interns),
        strListDatum (!exports),
        nickListDatum (!localNicks)
      ])
    in
      C.PrimOp ("$defpackage", [C.Lit specVec], S.toCoreSpan sp)
    end

  and expandDestructuringBind (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = #pkgReg (unCtx c)
      val (llF, exprF, bodyForms) =
        case args of
          llF :: exprF :: bs => (llF, exprF, bs)
        | _ => fail (sp, "DESTRUCTURING-BIND requires lambda-list and expression")
      val parsed = LL.parse (LL.Destructuring, reg, llF)
      val parsedVars = LL.boundVars parsed
      val boundIds = List.foldl (fn ((s, _), acc) => IntSet.add (acc, ClSym.id s)) IntSet.empty parsedVars
      val {decls, specialBoundSet, body, ...} = parseBody (e, false, bodyForms)
      fun isSymSpecial s = IntSet.member (specialBoundSet, ClSym.id s) orelse ClSym.isSpecial s
      val envAfterFree = applyFreeDecls (e, boundIds, decls)
      val exprExp = expandExp (e, exprF)
      val valSt = freshStamp c
      val hooks : env LL.compile_hooks = {
        pkgReg = reg,
        freshStamp = fn () => freshStamp c,
        compileInit = fn (ee, f) => expandExp (ee, f),
        bindSym = fn (ee, sym, st, _) =>
          if isSymSpecial sym then (bindSpecVar (ee, sym), true)
          else (bindLexVar (ee, sym, st), false),
        symRef = fn sym => symToRef (reg, sym),
        span = sp
      }
    in
      C.Let ([(valSt, exprExp)],
        LL.compileDestructure (
          hooks,
          parsed,
          {wholeExp = C.LexRef valSt, argsExp = C.LexRef valSt, envExp = NONE},
          fn finalEnv => wrapProgn (List.map (fn f => expandExp (finalEnv, f)) body),
          envAfterFree))
    end

  and expandSetfForm (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      fun pairs [] = []
        | pairs [lone] = fail (R.spanOf lone, "SETF requires an even number of arguments")
        | pairs (p :: v :: rest) = (p, v) :: pairs rest
    in
      wrapProgn (List.map (fn (p, v) => expandSetfFallback (e, p, v, sp)) (pairs args))
    end

  and expandCond (e : env, clauses : R.spanned list, sp : S.span) : C.cl_exp =
    case clauses of
      [] => C.Lit C.CNil
    | cl :: rest =>
        let val csp = R.spanOf cl in
          case unpackProperList (csp, "COND clause", cl) of
            [] => fail (csp, "Empty COND clause")
          | [testF] =>
              let val c = #ctx (unEnv e) val tmp = freshStamp c in
                C.Let ([(tmp, expandExp (e, testF))],
                  C.If (C.LexRef tmp, C.LexRef tmp, expandCond (e, rest, sp)))
              end
          | testF :: body =>
              C.If (expandExp (e, testF),
                    wrapProgn (List.map (fn f => expandExp (e, f)) body),
                    expandCond (e, rest, sp))
        end

  and expandAnd (e : env, args : R.spanned list) : C.cl_exp =
    case args of
      [] => C.Lit C.CT
    | [x] => expandExp (e, x)
    | x :: xs => C.If (expandExp (e, x), expandAnd (e, xs), C.Lit C.CNil)

  and expandOr (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    case args of
      [] => C.Lit C.CNil
    | [x] => expandExp (e, x)
    | x :: xs =>
        let val c = #ctx (unEnv e) val tmp = freshStamp c in
          C.Let ([(tmp, expandExp (e, x))],
            C.If (C.LexRef tmp, C.LexRef tmp, expandOr (e, xs, sp)))
        end

  and expandPsetq (e : env, args : R.spanned list, sp : S.span) : C.cl_exp =
    let
      val c = #ctx (unEnv e)
      val reg = pkgRegistry e
      fun pairs [] = []
        | pairs [lone] = fail (R.spanOf lone, "PSETQ requires an even number of arguments")
        | pairs (v :: f :: rest) = (v, f) :: pairs rest
      val ps = pairs args
      fun isSymMacroTarget (s : ClSym.sym) : bool =
        case IntMap.find (#vars (unEnv e), ClSym.id s) of
          SOME (VarSymMacro _) => true
        | SOME _ => false
        | NONE => Option.isSome (IntMap.find (!(#globalSymMacros (unCtx c)), ClSym.id s))
      val syms = List.map (fn (vF, valF) =>
        case datumSymOpt vF of
          SOME s => (checkBindableVar (R.spanOf vF, s); (s, vF, valF))
        | NONE => fail (R.spanOf vF, "PSETQ target must be a symbol")) ps
      val hasSymMacro = List.exists (fn (s, _, _) => isSymMacroTarget s) syms
    in
      if hasSymMacro then
        expandExp (incMacroDepth (sp, e),
          mkList (sp, mkSym (sp, clIntern (reg, "PSETF")) :: args))
      else
        let
          val tmps = List.map (fn (s, _, valF) => (s, freshStamp c, expandExp (e, valF))) syms
          val assigns = List.map (fn (s, st, _) =>
            case IntMap.find (#vars (unEnv e), ClSym.id s) of
              SOME (VarLex lst) => C.LexSet (lst, C.LexRef st)
            | _ => C.SpecSet (symToRef (reg, s), C.LexRef st)) tmps
        in
          if null tmps then C.Lit C.CNil
          else C.Let (List.map (fn (_, st, rhs) => (st, rhs)) tmps, C.Progn (assigns @ [C.Lit C.CNil]))
        end
    end

  (* ---- Escape marking so ClCoreLint.PostLower is satisfied ---- *)

  fun markEscapesExp (e : C.cl_exp) : C.cl_exp =
    let
      val escBlocks : IntSet.set ref = ref IntSet.empty
      val escTags : IntSet.set ref = ref IntSet.empty

      (* Track depth of closures/unwind boundaries for each active block/tagbody *)
      fun scan (exp : C.cl_exp, depth : int, bDepth : int IntMap.map, tDepth : int IntMap.map) : unit =
        case exp of
          C.Lit _ => ()
        | C.LexRef _ => ()
        | C.LexSet (_, rhs) => scan (rhs, depth, bDepth, tDepth)
        | C.SpecRef _ => ()
        | C.SpecSet (_, rhs) => scan (rhs, depth, bDepth, tDepth)
        | C.SpecBind (bs, body) => (
            List.app (fn (_, r) => scan (r, depth, bDepth, tDepth)) bs;
            scan (body, depth + 1, bDepth, tDepth)
          )
        | C.Progv (s, v, body) => (
            scan (s, depth, bDepth, tDepth);
            scan (v, depth, bDepth, tDepth);
            scan (body, depth + 1, bDepth, tDepth)
          )
        | C.FunRef _ => ()
        | C.Lam lam => scanLam (lam, depth + 1, bDepth, tDepth)
        | C.App (f, args, _) => (scan (f, depth, bDepth, tDepth); List.app (fn a => scan (a, depth, bDepth, tDepth)) args)
        | C.MVCall (f, args, _) => (scan (f, depth, bDepth, tDepth); List.app (fn a => scan (a, depth, bDepth, tDepth)) args)
        | C.MVProg1 (f, rest) => (scan (f, depth, bDepth, tDepth); List.app (fn a => scan (a, depth, bDepth, tDepth)) rest)
        | C.Values es => List.app (fn a => scan (a, depth, bDepth, tDepth)) es
        | C.If (c, t, f) => (scan (c, depth, bDepth, tDepth); scan (t, depth, bDepth, tDepth); scan (f, depth, bDepth, tDepth))
        | C.Progn es => List.app (fn a => scan (a, depth, bDepth, tDepth)) es
        | C.Let (bs, body) => (
            List.app (fn (_, r) => scan (r, depth, bDepth, tDepth)) bs;
            scan (body, depth, bDepth, tDepth)
          )
        | C.Labels (bs, body) => (
            List.app (fn (_, lam) => scanLam (lam, depth + 1, bDepth, tDepth)) bs;
            scan (body, depth, bDepth, tDepth)
          )
        | C.Block {id, body, ...} =>
            scan (body, depth, IntMap.insert (bDepth, id, depth), tDepth)
        | C.ReturnFrom {id, value, ...} => (
            scan (value, depth, bDepth, tDepth);
            case IntMap.find (bDepth, id) of
              SOME d => if depth > d then escBlocks := IntSet.add (!escBlocks, id) else ()
            | NONE => ()
          )
        | C.Tagbody {id, entry, segments, ...} =>
            let val td' = IntMap.insert (tDepth, id, depth) in
              scan (entry, depth, bDepth, td');
              List.app (fn (_, _, b) => scan (b, depth, bDepth, td')) segments
            end
        | C.Go {tagbodyId, ...} =>
            (case IntMap.find (tDepth, tagbodyId) of
               SOME d => if depth > d then escTags := IntSet.add (!escTags, tagbodyId) else ()
             | NONE => ())
        | C.Catch (tag, body, _) => (
            scan (tag, depth, bDepth, tDepth);
            scan (body, depth + 1, bDepth, tDepth)
          )
        | C.Throw (tag, v, _) => (scan (tag, depth, bDepth, tDepth); scan (v, depth, bDepth, tDepth))
        | C.UnwindProtect (p, cl, _) => (
            scan (p, depth + 1, bDepth, tDepth);
            scan (cl, depth, bDepth, tDepth)
          )
        | C.LoadTimeValue {form, ...} => scan (form, depth + 1, bDepth, tDepth)
        | C.PrimOp (_, args, _) => List.app (fn a => scan (a, depth, bDepth, tDepth)) args

      and scanLam ({spec, body, ...} : C.cl_lam, depth, bDepth, tDepth) : unit = (
        List.app (fn {init, ...} => scan (init, depth, bDepth, tDepth)) (#opt spec);
        List.app (fn {init, ...} => scan (init, depth, bDepth, tDepth)) (#key spec);
        List.app (fn {init, ...} => scan (init, depth, bDepth, tDepth)) (#aux spec);
        scan (body, depth, bDepth, tDepth)
      )

      fun rewrite (exp : C.cl_exp) : C.cl_exp =
        case exp of
          C.Block {id, name, escapes = _, body, span} =>
            C.Block {
              id = id,
              name = name,
              escapes = IntSet.member (!escBlocks, id),
              body = rewrite body,
              span = span
            }
        | C.Tagbody {id, escapes = _, entry, segments, span} =>
            C.Tagbody {
              id = id,
              escapes = IntSet.member (!escTags, id),
              entry = rewrite entry,
              segments = List.map (fn (sid, lbl, b) => (sid, lbl, rewrite b)) segments,
              span = span
            }
        | other => C.mapChildren rewrite other
    in
      scan (e, 0, IntMap.empty, IntMap.empty);
      rewrite e
    end

  val () =
    markEscapesLamHook := (fn l =>
      case markEscapesExp (C.Lam l) of
        C.Lam l' => l'
      | _ => l)

  (* ---- Top-level processing & EVAL-WHEN matrix ---- *)

  fun evalInVm (e : env, sp : S.span, exp : C.cl_exp) : I.value list =
    let
      val c = #ctx (unEnv e)
      val () = runBeforeVmHook c
      val () = #activeEnvRef (unCtx c) := SOME e
    in
      case vmEvalExp (c, markEscapesExp exp) of
        I.Done vs => vs
      | I.Uncaught cond =>
          fail (sp, "Compile-time evaluation signaled condition: " ^ I.valueToString cond)
      | I.StepLimit =>
          fail (sp, "Compile-time evaluation exceeded step limit")
    end

  fun expandTopLevelForm (e : env, mode : processing_mode, form : R.spanned) : C.cl_exp list * I.value list =
    let
      val c = #ctx (unEnv e)
      val reg = pkgRegistry e
      val sp = R.spanOf form
      val (crossBinds, restoreCross) = prepareCrossQuoteLabels (e, form)
      val bindsRef = ref crossBinds
      fun consumeBinds (ce : C.cl_exp) : C.cl_exp =
        case !bindsRef of
          [] => ce
        | bs => (bindsRef := []; wrapCrossLabelBinds (bs, ce))
      val innerMode =
        if not (List.null crossBinds) andalso mode = EvalLoad then CompileFileNCT
        else mode
      fun runTL () =
      (case R.nodeOf form of
        R.SCons (head, tail) =>
          (case datumSymOpt head of
             SOME hs =>
               let val fnKey = funNameKey (C.FunSym (symToRef (reg, hs))) in
                 case StringMap.find (#funs (unEnv e), fnKey) of
                   SOME (FunMacro macroFn) =>
                     let
                       val formVal = spannedToValue (c, form)
                       val resVal = invokeHook (e, sp, macroFn, formVal)
                     in
                       expandTopLevelForm (incMacroDepth (sp, e), innerMode, valueToSpanned (c, sp, resVal))
                     end
                 | SOME (FunLex _) =>
                     let val ce = consumeBinds (expandExp (e, form)) in
                       case mode of
                         CompileFileNCT => ([ce], [])
                       | _ => ([ce], evalInVm (e, sp, ce))
                     end
                 | NONE =>
                     if isClSym (hs, "PROGN") then
                       let
                         val subForms = unpackProperList (sp, "PROGN", tail)
                       in
                         expandTopLevelSeq (e, innerMode, subForms)
                       end
                     else if isClSym (hs, "IN-PACKAGE") then
                       let
                         val args = unpackProperList (sp, "IN-PACKAGE", tail)
                         val ce = expandTopLevelInPackage (e, args, sp)
                       in
                         case mode of
                           CompileFileNCT =>
                             (ignore (vmEvalExp (c, ce));
                              ([ce], []))
                         | _ => ([ce], evalInVm (e, sp, ce))
                       end
                     else if isClSym (hs, "DEFPACKAGE") then
                       let
                         val args = unpackProperList (sp, "DEFPACKAGE", tail)
                         val doCompileTime =
                           case mode of
                             CompileFileNCT => true
                           | CompileFileCTT => true
                           | EvalLoad => not (Option.isSome (!externalEvalHooks))
                         val ce = expandDefpackage (e, doCompileTime, args, sp)
                       in
                         case mode of
                           CompileFileNCT => ([ce], [])
                         | _ => ([ce], evalInVm (e, sp, ce))
                       end
                     else if isClSym (hs, "LOCALLY") then
                       let
                         val subForms = unpackProperList (sp, "LOCALLY", tail)
                         val {decls, body, ...} = parseBody (e, false, subForms)
                         val e' = applyFreeDecls (e, IntSet.empty, decls)
                       in
                         expandTopLevelSeq (e', innerMode, body)
                       end
                     else if isClSym (hs, "MACROLET") then
                       let
                         val args = unpackProperList (sp, "MACROLET", tail)
                         val (defsForm, bodyForms) =
                           case args of
                             df :: bs => (df, bs)
                           | [] => fail (sp, "MACROLET requires a macro list")
                         val defItems = unpackProperList (R.spanOf defsForm, "MACROLET definitions", defsForm)
                         val vm = #vm (unCtx c)
                         val compiledMacros = List.map (fn item =>
                           let val isp = R.spanOf item in
                             case unpackProperList (isp, "MACROLET definition", item) of
                               nmF :: llF :: mBody =>
                                 let
                                   val mSym =
                                     case datumSymOpt nmF of
                                       SOME s => (checkNotSpecialOp (R.spanOf nmF, s, "shadow with MACROLET"); s)
                                     | NONE => fail (R.spanOf nmF, "MACROLET name must be a symbol")
                                   val savedPres = !(#preserveUninternedQuote (unCtx c))
                                   val () = #preserveUninternedQuote (unCtx c) := true
                                   val (macLam, _) =
                                     (compileMacroLambda (e, LL.Macro, mSym, llF, mBody, false, false, isp)
                                      before (#preserveUninternedQuote (unCtx c) := savedPres))
                                     handle ex => (#preserveUninternedQuote (unCtx c) := savedPres; raise ex)
                                   val fnVal =
                                     case vmEvalExp (c, C.Lam macLam) of
                                       I.Done [v] => v
                                     | _ => fail (isp, "Failed to evaluate MACROLET transformer")
                                 in
                                   (C.FunSym (symToRef (reg, mSym)), FunMacro fnVal)
                                 end
                             | _ => fail (isp, "Malformed MACROLET definition")
                           end) defItems
                         val {decls, body, ...} = parseBody (e, false, bodyForms)
                         val e1 = List.foldl (fn ((fnNm, b), acc) => bindFun (acc, fnNm, b)) e compiledMacros
                         val e2 = applyFreeDecls (e1, IntSet.empty, decls)
                       in
                         expandTopLevelSeq (e2, innerMode, body)
                       end
                     else if isClSym (hs, "SYMBOL-MACROLET") then
                       let
                         val args = unpackProperList (sp, "SYMBOL-MACROLET", tail)
                         val (defsForm, bodyForms) =
                           case args of
                             df :: bs => (df, bs)
                           | [] => fail (sp, "SYMBOL-MACROLET requires a binding list")
                         val defItems = unpackProperList (R.spanOf defsForm, "SYMBOL-MACROLET bindings", defsForm)
                         val parsedBinds = List.map (fn item =>
                           let val isp = R.spanOf item in
                             case unpackProperList (isp, "SYMBOL-MACROLET binding", item) of
                               [vF, expF] =>
                                 (case datumSymOpt vF of
                                    SOME s =>
                                      let val () = checkBindableVar (R.spanOf vF, s) in
                                        if ClSym.isSpecial s then
                                          fail (R.spanOf vF, "Cannot bind special variable in SYMBOL-MACROLET")
                                        else (s, expF, R.spanOf vF)
                                      end
                                  | NONE => fail (R.spanOf vF, "SYMBOL-MACROLET variable must be a symbol"))
                             | _ => fail (isp, "Malformed SYMBOL-MACROLET binding")
                           end) defItems
                         val boundIds = List.foldl (fn ((s, _, _), acc) => IntSet.add (acc, ClSym.id s)) IntSet.empty parsedBinds
                         val {decls, specialBoundSet, body, ...} = parseBody (e, false, bodyForms)
                         val () =
                           List.app (fn (s, _, vsp) =>
                             if IntSet.member (specialBoundSet, ClSym.id s) then
                               fail (vsp, "Cannot declare SYMBOL-MACROLET variable SPECIAL")
                             else ()) parsedBinds
                         val e1 = List.foldl (fn ((s, expF, _), acc) => bindSymMacro (acc, s, expF)) e parsedBinds
                         val e2 = applyFreeDecls (e1, boundIds, decls)
                       in
                         expandTopLevelSeq (e2, innerMode, body)
                       end
                     else if isClSym (hs, "EVAL-WHEN") then
                       let
                         val args = unpackProperList (sp, "EVAL-WHEN", tail)
                         val (sitsF, body) =
                           case args of
                             sf :: bs => (sf, bs)
                           | [] => fail (sp, "EVAL-WHEN requires situations")
                         val sits = parseEvalWhenSituations sitsF
                         val action = evalWhenTransition (mode, sits)
                       in
                         case action of
                           ActionCTT => expandTopLevelSeq (e, CompileFileCTT, body)
                         | ActionNCT => expandTopLevelSeq (e, CompileFileNCT, body)
                         | ActionEvaluate =>
                             let
                               val vals = List.foldl (fn (f, _) =>
                                 #2 (expandTopLevelForm (e, EvalLoad, f))) [I.VNil] body
                             in
                               ([], vals)
                             end
                         | ActionDiscard => ([], [I.VNil])
                       end
                     else if isCoreBuiltinClMacro hs then
                       let val ce = consumeBinds (expandExp (e, form)) in
                         case mode of
                           CompileFileNCT => ([ce], [])
                         | _ => ([ce], evalInVm (e, sp, ce))
                       end
                     else
                       (case globalMacroFn (c, hs) of
                          SOME macroFn =>
                            let
                              val isStd = IntSet.member (!(#stdlibMacroIds (unCtx c)), ClSym.id hs)
                              val formVal = spannedToValue (c, form)
                              val resVal = invokeHookWith (e, sp, macroFn, formVal, isStd)
                              val supRef = #suppressBeforeVmHook (unCtx c)
                              val savedSup = !supRef
                              val () = supRef := isStd
                            in
                              (expandTopLevelForm (incMacroDepth (sp, e), innerMode, valueToSpanned (c, sp, resVal))
                               before (supRef := savedSup))
                              handle ex => (supRef := savedSup; raise ex)
                            end
                        | NONE =>
                            let val ce = consumeBinds (expandExp (e, form)) in
                              case mode of
                                CompileFileNCT => ([ce], [])
                              | _ => ([ce], evalInVm (e, sp, ce))
                            end)
               end
           | NONE =>
               let val ce = consumeBinds (expandExp (e, form)) in
                 case mode of
                   CompileFileNCT => ([ce], [])
                 | _ => ([ce], evalInVm (e, sp, ce))
               end)
      | _ =>
          let val ce = consumeBinds (expandExp (e, form)) in
            case mode of
              CompileFileNCT => ([ce], [])
            | _ => ([ce], evalInVm (e, sp, ce))
          end)
      val (es, vs) =
        (runTL () before restoreCross ())
        handle ex => (restoreCross (); raise ex)
    in
      case !bindsRef of
        [] => (es, vs)
      | bs =>
          if List.null es then ([], vs)
          else
            let val wrapped = wrapCrossLabelBinds (bs, wrapProgn es) in
              case mode of
                CompileFileNCT => ([wrapped], vs)
              | _ => ([wrapped], evalInVm (e, sp, wrapped))
            end
    end

  and expandTopLevelSeq (e : env, mode : processing_mode, forms : R.spanned list) : C.cl_exp list * I.value list =
    let
      fun loop ([], accExps, lastVals) = (accExps, lastVals)
        | loop (f :: fs, accExps, _) =
            let val (es, vs) = expandTopLevelForm (e, mode, f) in
              loop (fs, accExps @ es, vs)
            end
    in
      loop (forms, [], [I.VNil])
    end

  (* ---- Environment initialization and host primitives in ClInterp ---- *)

  fun installHostEnv (c : ctx) : unit =
    let
      val r = unCtx c
      val reg = #pkgReg r
      val vm = #vm r
      val _ = #vmRef r := SOME vm

      fun wrapHostFn (clName : string, fnBody : I.value list -> I.value list) : I.value =
        let
          val argStamp = freshStamp c
          val fnStamp = freshStamp c
          val lamSpec : C.lambda_spec = {
            req = [], opt = [], rest = SOME argStamp,
            key = [], allowOtherKeys = false, aux = []
          }
          val envMap = IntMap.singleton (fnStamp, ref (I.VOpaque (EHostFn fnBody)))
        in
          I.VFun (I.FClosure {
            id = freshLamId c,
            uid = freshConsId c,
            name = SOME (C.FunSym (clSymRef clName)),
            spec = lamSpec,
            body = C.PrimOp ("$apply", [C.LexRef fnStamp, C.LexRef argStamp], C.noSpan),
            env = envMap,
            blockEnv = IntMap.empty,
            tagEnv = IntMap.empty,
            span = C.noSpan
          })
        end

      fun bindClHost (clName : string, fnBody : I.value list -> I.value list) : unit =
        I.setFun (vm, C.FunSym (clSymRef clName), wrapHostFn (clName, fnBody))

      fun getActiveEnv () : env =
        case !(#activeEnvRef r) of
          SOME ae => ae
        | NONE => makeEnvFromCtx c

      fun envArgOf (optEnv : I.value list) : env =
        case optEnv of
          I.VOpaque (EMacroEnv ae) :: _ => ae
        | _ => getActiveEnv ()

      fun boolVal true = I.VT
        | boolVal false = I.VNil

      (* Bind all directPrimOps as FPrim functions in vm *)
      val () =
        StringMap.appi (fn (clNm, primNm) =>
          I.setFun (vm, C.FunSym (clSymRef clNm), I.VFun (I.FPrim primNm))) directPrimOps

      (* Proclaim standard ANSI reader/control special variables so lexical LET binds dynamically *)
      val () =
        (case P.findPackage (reg, "COMMON-LISP") of
           SOME clPkg =>
             List.app (fn nm =>
               let val (s, _) = P.intern (reg, nm, clPkg) in
                 ClSym.setSpecial (s, true)
               end)
               ["*READTABLE*", "*READ-BASE*", "*READ-DEFAULT-FLOAT-FORMAT*",
                "*READ-EVAL*", "*READ-SUPPRESS*", "*GENSYM-COUNTER*",
                "*MACROEXPAND-HOOK*"]
         | NONE => ())

      (* *MACROEXPAND-HOOK* starts as #'FUNCALL *)
      val () = I.setSpecial (vm, clSymRef "*MACROEXPAND-HOOK*", I.VFun (I.FPrim "funcall"))

      (* Macro/environment inspection functions inside compile-time macros *)
      val () = bindClHost ("MACROEXPAND-1", fn args =>
        case args of
          formVal :: rest =>
            let
              val ae = envArgOf rest
              val sp = S.noSpan
              val (resForm, did) = macroexpand1 (ae, valueToSpanned (c, sp, formVal))
            in
              [spannedToValue (c, resForm), boolVal did]
            end
        | [] => raise Fail "macroexpand-1 requires at least 1 argument")

      val () = bindClHost ("MACROEXPAND", fn args =>
        case args of
          formVal :: rest =>
            let
              val ae = envArgOf rest
              val sp = S.noSpan
              val (resForm, did) = macroexpand (ae, valueToSpanned (c, sp, formVal))
            in
              [spannedToValue (c, resForm), boolVal did]
            end
        | [] => raise Fail "macroexpand requires at least 1 argument")

      val () = bindClHost ("MACRO-FUNCTION", fn args =>
        case args of
          symVal :: rest =>
            let
              val ae = envArgOf rest
              val sym = valueToSym (c, S.noSpan, symVal)
            in
              case macroFunction (ae, sym) of
                SOME f => [f]
              | NONE => [I.VNil]
            end
        | [] => raise Fail "macro-function requires at least 1 argument")

      val () = bindClHost ("COMPILER-MACRO-FUNCTION", fn args =>
        case args of
          nmVal :: rest =>
            let
              val ae = envArgOf rest
              val sp = S.noSpan
              val (fnNm, _, _) = parseFunName (reg, valueToSpanned (c, sp, nmVal))
            in
              case compilerMacroFunction (ae, fnNm) of
                SOME f => [f]
              | NONE => [I.VNil]
            end
        | [] => raise Fail "compiler-macro-function requires at least 1 argument")

      val () = bindClHost ("CONSTANTP", fn args =>
        case args of
          formVal :: rest =>
            let val ae = envArgOf rest in
              [boolVal (constantp (ae, valueToSpanned (c, S.noSpan, formVal)))]
            end
        | [] => raise Fail "constantp requires at least 1 argument")

      val () = bindClHost ("SPECIAL-OPERATOR-P", fn args =>
        case args of
          [symVal] =>
            let val sym = valueToSym (c, S.noSpan, symVal) in
              [boolVal (specialOperatorP sym)]
            end
        | _ => raise Fail "special-operator-p requires 1 argument")

      val () = bindClHost ("PROCLAIM", fn args =>
        case args of
          [specVal] =>
            let
              val ae = getActiveEnv ()
              val sp = S.noSpan
              val ds = parseDeclSpec (ae, true, valueToSpanned (c, sp, specVal))
              val _ = List.app (fn d => ignore (applyGlobalDecl (ae, d))) ds
            in
              [I.VNil]
            end
        | _ => raise Fail "proclaim requires 1 argument")

      (* Essential list/sequence helpers for compile-time macros *)
      fun carOf I.VNil = I.VNil
        | carOf (I.VCons {car, ...}) = !car
        | carOf v = raise Fail ("Expected list in car, got " ^ I.valueToString v)
      fun cdrOf I.VNil = I.VNil
        | cdrOf (I.VCons {cdr, ...}) = !cdr
        | cdrOf v = raise Fail ("Expected list in cdr, got " ^ I.valueToString v)
      fun listOfVals xs =
        List.foldr (fn (x, acc) => I.VCons {id = freshConsId c, car = ref x, cdr = ref acc, host = ref NONE}) I.VNil xs
      fun valsOfList I.VNil = []
        | valsOfList (I.VCons {car, cdr, ...}) = !car :: valsOfList (!cdr)
        | valsOfList _ = raise Fail "Expected proper list"

      fun bindCxrs () =
        let
          val ops = [
            ("FIRST", [true]), ("SECOND", [false, true]), ("THIRD", [false, false, true]),
            ("FOURTH", [false, false, false, true]), ("REST", [false]),
            ("CAAR", [true, true]), ("CADR", [true, false]),
            ("CDAR", [false, true]), ("CDDR", [false, false]),
            ("CAAAR", [true, true, true]), ("CAADR", [true, true, false]),
            ("CADAR", [true, false, true]), ("CADDR", [true, false, false]),
            ("CDAAR", [false, true, true]), ("CDADR", [false, true, false]),
            ("CDDAR", [false, false, true]), ("CDDDR", [false, false, false]),
            ("CAAAAR", [true, true, true, true]), ("CAAADR", [true, true, true, false]),
            ("CAADAR", [true, true, false, true]), ("CAADDR", [true, true, false, false]),
            ("CADAAR", [true, false, true, true]), ("CADADR", [true, false, true, false]),
            ("CADDAR", [true, false, false, true]), ("CADDDR", [true, false, false, false]),
            ("CDAAAR", [false, true, true, true]), ("CDAADR", [false, true, true, false]),
            ("CDADAR", [false, true, false, true]), ("CDADDR", [false, true, false, false]),
            ("CDDAAR", [false, false, true, true]), ("CDDADR", [false, false, true, false]),
            ("CDDDAR", [false, false, false, true]), ("CDDDDR", [false, false, false, false])
          ]
          fun applyOps ([], v) = v
            | applyOps (isCar :: rest, v) =
                applyOps (rest, if isCar then carOf v else cdrOf v)
        in
          List.app (fn (nm, path) =>
            bindClHost (nm, fn [v] => [applyOps (List.rev path, v)]
                              | _ => raise Fail (nm ^ " requires 1 argument"))) ops
        end
      val () = bindCxrs ()

      val () = bindClHost ("MAPCAR", fn args =>
        case args of
          fnVal :: lists =>
            let
              val valLists = List.map valsOfList lists
              fun step ls =
                if List.exists List.null ls then []
                else
                  let
                    val heads = List.map List.hd ls
                    val tails = List.map List.tl ls
                    val res =
                      case I.apply (vm, fnVal, heads) of
                        I.Done (v :: _) => v
                      | I.Done [] => I.VNil
                      | I.Uncaught cond => raise Fail ("mapcar error: " ^ I.valueToString cond)
                      | I.StepLimit => raise Fail "mapcar step limit"
                  in
                    res :: step tails
                  end
            in
              [listOfVals (step valLists)]
            end
        | [] => raise Fail "mapcar requires a function")
    in
      ()
    end

  fun makeCtx (reg : P.registry, cfgOpt : R.config option) : ctx =
    let
      val vmRef : I.vm option ref = ref NONE
      val ctxRef : ctx option ref = ref NONE
      val activeEnvRef : env option ref = ref NONE
      val uninternedBySymId : int IntMap.map ref = ref IntMap.empty
      val symByValId : ClSym.sym IntMap.map ref = ref IntMap.empty
      val consIdGen = ref ~1

      fun getVm () =
        case !vmRef of
          SOME vm => vm
        | NONE => raise Fail "ClExpand VM not initialized"

      fun parseSetfList (I.VCons {car, cdr, ...}) : C.sym_ref option =
            (case (!car, !cdr) of
               (I.VSym {pkg = SOME p, name = "SETF", ...},
                I.VCons {car = symCar, cdr = symCdr, ...}) =>
                 if (p = "COMMON-LISP" orelse p = "CL") andalso
                    (case !symCdr of I.VNil => true | _ => false) then
                   (case !symCar of
                      I.VSym {pkg = spkg, name = sname, ...} => SOME {pkg = spkg, name = sname}
                    | _ => NONE)
                 else NONE
             | _ => NONE)
        | parseSetfList _ = NONE

      fun extractFnName (v : I.value) : C.fun_name option =
        case v of
          I.VNil => SOME (C.FunSym (clSymRef "NIL"))
        | I.VT => SOME (C.FunSym (clSymRef "T"))
        | I.VSym {pkg, name, ...} => SOME (C.FunSym {pkg = pkg, name = name})
        | _ => Option.map C.FunSetf (parseSetfList v)

      fun symRefFromVal (I.VNil) = SOME (clSymRef "NIL")
        | symRefFromVal (I.VT) = SOME (clSymRef "T")
        | symRefFromVal (I.VSym {pkg, name, ...}) = SOME {pkg = pkg, name = name}
        | symRefFromVal _ = NONE

      fun listToVals I.VNil = SOME []
        | listToVals (I.VCons {car, cdr, ...}) =
            (case listToVals (!cdr) of SOME xs => SOME (!car :: xs) | NONE => NONE)
        | listToVals _ = NONE

      fun valsToList xs =
        List.foldr (fn (x, acc) =>
          let val cid = freshDown consIdGen in
            I.VCons {id = cid, car = ref x, cdr = ref acc, host = ref NONE}
          end) I.VNil xs

      fun primErr (nm, msg) =
        I.PrimSignal (I.VCondition {condType = clSymRef nm, message = msg, slots = []})

      val initPkg =
        case cfgOpt of
          SOME cfg => !(#package cfg)
        | NONE => P.clUserPackage reg
      val curPkg = ref initPkg

      fun extractStrVal (I.VStr (arr, _)) = SOME (Utf8.implode (Array.foldr op:: [] arr))
        | extractStrVal (v as I.VVec {elems, ...}) =
            let
              fun symIs (I.VSym {name, ...}, target) = name = target
                | symIs _ = false
              fun readChunk (I.VVec {elems = ce, ...}, idx) =
                    if Array.length ce >= 3 andalso symIs (Array.sub (ce, 0), "%CL-CHUNKED") then
                      let
                        val lvl = case Array.sub (ce, 1) of I.VFix z => IntInf.toInt z | _ => 0
                        fun walk (0, I.VVec {elems = leaf, ...}, rem) =
                              if rem >= 0 andalso rem < Array.length leaf then SOME (Array.sub (leaf, rem)) else NONE
                          | walk (l, I.VVec {elems = nd, ...}, rem) =
                              let
                                fun pow16 (0, acc) = acc | pow16 (k, acc) = pow16 (k - 1, acc * 16)
                                val step = pow16 (l, 1)
                                val q = rem div step
                              in
                                if q >= 0 andalso q < Array.length nd then
                                  walk (l - 1, Array.sub (nd, q), rem mod step)
                                else NONE
                              end
                          | walk _ = NONE
                      in
                        walk (lvl, Array.sub (ce, 2), idx)
                      end
                    else if idx >= 0 andalso idx < Array.length ce then SOME (Array.sub (ce, idx))
                    else NONE
                | readChunk (I.VStr (arr, _), idx) =
                    if idx >= 0 andalso idx < Array.length arr then SOME (I.VChar (Array.sub (arr, idx))) else NONE
                | readChunk _ = NONE
              fun readCharAt (arrVal, idx) =
                case arrVal of
                  I.VStr (arr, _) =>
                    if idx >= 0 andalso idx < Array.length arr then SOME (Array.sub (arr, idx)) else NONE
                | I.VVec {elems = ae, ...} =>
                    if Array.length ae = 8 andalso symIs (Array.sub (ae, 0), "%CL-ARRAY") then
                      (case Array.sub (ae, 6) of
                         I.VNil =>
                           (case readChunk (Array.sub (ae, 1), idx) of
                              SOME (I.VChar c) => SOME c
                            | _ => NONE)
                       | disp =>
                           let val off = case Array.sub (ae, 7) of I.VFix z => IntInf.toInt z | _ => 0 in
                             readCharAt (disp, off + idx)
                           end)
                    else NONE
                | _ => NONE
            in
              if Array.length elems = 8 andalso symIs (Array.sub (elems, 0), "%CL-ARRAY") then
                let
                  val et = Array.sub (elems, 3)
                  val isCh = symIs (et, "CHARACTER") orelse symIs (et, "BASE-CHAR")
                             orelse symIs (et, "STANDARD-CHAR") orelse symIs (et, "EXTENDED-CHAR")
                in
                  if not isCh then NONE
                  else
                    case Array.sub (elems, 2) of
                      I.VCons {car = ref (I.VFix totalZ), cdr = ref I.VNil, ...} =>
                        let
                          val fpLen =
                            case Array.sub (elems, 5) of
                              I.VCons {car = ref (I.VFix fpZ), ...} => IntInf.toInt fpZ
                            | _ => IntInf.toInt totalZ
                          val n = Int.max (0, fpLen)
                          fun build (i, acc) =
                            if i >= n then SOME (Utf8.implode (List.rev acc))
                            else
                              case readCharAt (v, i) of
                                SOME cp => build (i + 1, cp :: acc)
                              | NONE => NONE
                        in
                          build (0, [])
                        end
                    | _ => NONE
                end
              else NONE
            end
        | extractStrVal _ = NONE

      val extraPrims : (string * (I.value list -> I.prim_result)) list = [
        ("$defun", fn [nmVal, fnVal] =>
          (case extractFnName nmVal of
             SOME fnNm => (I.setFun (getVm (), fnNm, fnVal); I.PrimMV [nmVal])
           | NONE => primErr ("TYPE-ERROR", "$defun: expected function name"))
          | _ => primErr ("PROGRAM-ERROR", "$defun expects 2 arguments")),
        ("$set-fdefinition", fn [nmVal, fnVal] =>
          (case extractFnName nmVal of
             SOME fnNm => (I.setFun (getVm (), fnNm, fnVal); I.PrimMV [fnVal])
           | NONE => primErr ("TYPE-ERROR", "$set-fdefinition: expected function name"))
          | _ => primErr ("PROGRAM-ERROR", "$set-fdefinition expects 2 arguments")),
        ("$fdefinition", fn [nmVal] =>
          (case extractFnName nmVal of
             SOME fnNm =>
               (case I.getFun (getVm (), fnNm) of
                  SOME f => I.PrimMV [f]
                | NONE => primErr ("UNDEFINED-FUNCTION", "Undefined function " ^ C.funNameToString fnNm))
           | NONE => primErr ("TYPE-ERROR", "$fdefinition: expected function name"))
          | _ => primErr ("PROGRAM-ERROR", "$fdefinition expects 1 argument")),
        ("$fboundp", fn [nmVal] =>
          (case extractFnName nmVal of
             SOME fnNm => I.PrimMV [if Option.isSome (I.getFun (getVm (), fnNm)) then I.VT else I.VNil]
           | NONE => primErr ("TYPE-ERROR", "$fboundp: expected function name"))
          | _ => primErr ("PROGRAM-ERROR", "$fboundp expects 1 argument")),
        ("nth", fn [idxVal, lst] =>
          (case idxVal of
             I.VFix z =>
               let
                 fun lp (n, cur) =
                   if n <= 0 then
                     (case cur of
                        I.VNil => I.PrimMV [I.VNil]
                      | I.VCons {car, ...} => I.PrimMV [!car]
                      | _ => primErr ("TYPE-ERROR", "nth: expected list"))
                   else
                     case cur of
                       I.VNil => I.PrimMV [I.VNil]
                     | I.VCons {cdr, ...} => lp (n - 1, !cdr)
                     | _ => primErr ("TYPE-ERROR", "nth: expected list")
               in
                 if z < 0 then primErr ("TYPE-ERROR", "nth: negative index")
                 else lp (IntInf.toInt z, lst)
               end
           | _ => primErr ("TYPE-ERROR", "nth: expected integer index"))
          | _ => primErr ("PROGRAM-ERROR", "nth expects 2 arguments")),
        ("nthcdr", fn [idxVal, lst] =>
          (case idxVal of
             I.VFix z =>
               let
                 fun lp (n, cur) =
                   if n <= 0 then I.PrimMV [cur]
                   else
                     case cur of
                       I.VNil => I.PrimMV [I.VNil]
                     | I.VCons {cdr, ...} => lp (n - 1, !cdr)
                     | _ => primErr ("TYPE-ERROR", "nthcdr: expected list")
               in
                 if z < 0 then primErr ("TYPE-ERROR", "nthcdr: negative index")
                 else lp (IntInf.toInt z, lst)
               end
           | _ => primErr ("TYPE-ERROR", "nthcdr: expected integer index"))
          | _ => primErr ("PROGRAM-ERROR", "nthcdr expects 2 arguments")),
        ("last", fn args =>
          let
            val (lst, n) =
              case args of
                [l] => (l, 1)
              | [l, I.VFix z] => (l, IntInf.toInt z)
              | _ => (I.VNil, ~1)
          in
            if n < 0 then primErr ("TYPE-ERROR", "last: invalid arguments")
            else
              let
                fun collect (I.VNil, acc) = (List.rev acc, I.VNil)
                  | collect (c as I.VCons {cdr, ...}, acc) = collect (!cdr, c :: acc)
                  | collect (atom, acc) = (List.rev acc, atom)
                val (conses, tail) = collect (lst, [])
                val len = List.length conses
              in
                if n = 0 then I.PrimMV [tail]
                else if n >= len then I.PrimMV [lst]
                else I.PrimMV [List.nth (conses, len - n)]
              end
          end),
        ("copy-list", fn [lst] =>
          let
            fun cp I.VNil = I.VNil
              | cp (I.VCons {car, cdr, ...}) =
                  I.VCons {id = freshDown consIdGen, car = ref (!car), cdr = ref (cp (!cdr)), host = ref NONE}
              | cp other = other
          in
            I.PrimMV [cp lst]
          end
          | _ => primErr ("PROGRAM-ERROR", "copy-list expects 1 argument")),
        ("nreverse", fn [lst] =>
          (case listToVals lst of
             SOME xs => I.PrimMV [valsToList (List.rev xs)]
           | NONE => primErr ("TYPE-ERROR", "nreverse: expected proper list"))
          | _ => primErr ("PROGRAM-ERROR", "nreverse expects 1 argument")),
        ("make-symbol", fn [I.VStr (arr, _)] =>
          let
            val nm = Utf8.implode (Array.foldr op:: [] arr)
            val s = ClSym.makeSymbol nm
            val vid = ~1000000 - ClSym.id s
          in
            uninternedBySymId := IntMap.insert (!uninternedBySymId, ClSym.id s, vid);
            symByValId := IntMap.insert (!symByValId, vid, s);
            I.PrimMV [I.VSym {id = vid, pkg = NONE, name = nm, uninterned = true}]
          end
          | _ => primErr ("TYPE-ERROR", "make-symbol: expected string")),
        ("intern", fn args =>
          let
            val (strV, pkgOpt) =
              case args of
                [sv] => (sv, NONE)
              | [sv, pv] => (sv, SOME pv)
              | _ => (I.VNil, SOME I.VNil)
          in
            case extractStrVal strV of
              NONE => primErr ("TYPE-ERROR", "intern: expected string")
            | SOME nameStr =>
                let
                  val pkgRes =
                    case pkgOpt of
                      NONE =>
                        (case I.getSpecial (getVm (), clSymRef "*PACKAGE*") of
                           SOME I.VT => P.findPackage (reg, "COMMON-LISP")
                         | SOME (I.VSym {name, ...}) => P.findPackage (reg, name)
                         | SOME pv => (case extractStrVal pv of SOME s => P.findPackage (reg, s) | NONE => SOME (!curPkg))
                         | NONE => SOME (!curPkg))
                    | SOME I.VNil => NONE
                    | SOME I.VT => P.findPackage (reg, "COMMON-LISP")
                    | SOME (I.VChar cp) => P.findPackage (reg, Utf8.encode cp)
                    | SOME (I.VSym {name, ...}) => P.findPackage (reg, name)
                    | SOME pv =>
                        (case extractStrVal pv of
                           SOME s => P.findPackage (reg, s)
                         | NONE => NONE)
                in
                  case pkgRes of
                    NONE => primErr ("PACKAGE-ERROR", "intern: invalid or unknown package designator")
                  | SOME pkg =>
                      let
                        val (sym, stOpt) = P.intern (reg, nameStr, pkg)
                        val symVal =
                          if ClSym.isNil sym then I.VNil
                          else if ClSym.isT sym then I.VT
                          else I.internSym (getVm (), symToRef (reg, sym))
                        val stVal =
                          case stOpt of
                            NONE => I.VNil
                          | SOME P.Internal => I.internSym (getVm (), {pkg = SOME "KEYWORD", name = "INTERNAL"})
                          | SOME P.External => I.internSym (getVm (), {pkg = SOME "KEYWORD", name = "EXTERNAL"})
                          | SOME P.Inherited => I.internSym (getVm (), {pkg = SOME "KEYWORD", name = "INHERITED"})
                      in
                        I.PrimMV [symVal, stVal]
                      end
                end
          end),
        ("$expand-uninterned-sym", fn [I.VFix sidZ] =>
          let val sid = IntInf.toInt sidZ in
            case IntMap.find (!uninternedBySymId, sid) of
              SOME vid =>
                let
                  val nm =
                    case IntMap.find (!symByValId, vid) of
                      SOME s => ClSym.name s
                    | NONE => "G"
                in
                  I.PrimMV [I.VSym {id = vid, pkg = NONE, name = nm, uninterned = true}]
                end
            | NONE => primErr ("PROGRAM-ERROR", "$expand-uninterned-sym: unknown symbol id")
          end
          | _ => primErr ("PROGRAM-ERROR", "$expand-uninterned-sym expects integer id")),
        ("symbol-package", fn [v] =>
          (case symRefFromVal v of
             SOME {pkg = SOME p, ...} => I.PrimMV [I.VStr (Array.fromList (Utf8.explode p), true)]
           | SOME {pkg = NONE, ...} => I.PrimMV [I.VNil]
           | NONE => primErr ("TYPE-ERROR", "symbol-package: expected symbol"))
          | _ => primErr ("PROGRAM-ERROR", "symbol-package expects 1 argument")),
        ("eval", fn [formVal] =>
          (case (!ctxRef, !activeEnvRef) of
             (SOME c, SOME e) =>
               (let
                  val spForm = valueToSpanned (c, S.noSpan, formVal)
                  val (_, vals) = expandTopLevelForm (e, EvalLoad, spForm)
                in
                  I.PrimMV vals
                end
                handle ExpandError err => primErr ("PROGRAM-ERROR", formatError err)
                     | LL.LambdaListError err => primErr ("PROGRAM-ERROR", formatError err))
           | _ => primErr ("CONTROL-ERROR", "eval: expander environment not active"))
          | _ => primErr ("PROGRAM-ERROR", "eval: expected 1 argument")),
        ("$proclaim-special", fn [symV] =>
          let
            val symOpt =
              case symV of
                I.VNil => NONE
              | I.VT => NONE
              | I.VSym {id, uninterned = true, ...} => IntMap.find (!symByValId, id)
              | I.VSym {pkg = SOME p, name, uninterned = false, ...} =>
                  (case P.findPackage (reg, if p = "CL" then "COMMON-LISP" else if p = "USER" then "CL-USER" else p) of
                     SOME pk =>
                       (case P.findSymbol (name, pk) of
                          SOME (s, _) => SOME s
                        | NONE => SOME (#1 (P.intern (reg, name, pk))))
                   | NONE => NONE)
              | _ => NONE
          in
            case symOpt of
              SOME s =>
                if ClSym.isConstant s then
                  primErr ("PROGRAM-ERROR", "Cannot proclaim constant symbol " ^ ClSym.name s ^ " SPECIAL")
                else
                  (ClSym.setSpecial (s, true); I.PrimMV [symV])
            | NONE =>
                case symV of
                  I.VNil => primErr ("PROGRAM-ERROR", "Cannot proclaim NIL SPECIAL")
                | I.VT => primErr ("PROGRAM-ERROR", "Cannot proclaim T SPECIAL")
                | _ => primErr ("TYPE-ERROR", "$proclaim-special: expected symbol")
          end
          | _ => primErr ("PROGRAM-ERROR", "$proclaim-special: expected 1 argument")),
        ("$proclaim-inline", fn [fnV] => I.PrimMV [fnV]
          | _ => primErr ("PROGRAM-ERROR", "$proclaim-inline: expected 1 argument")),
        ("$proclaim-notinline", fn [fnV] => I.PrimMV [fnV]
          | _ => primErr ("PROGRAM-ERROR", "$proclaim-notinline: expected 1 argument")),
        ("warn", fn _ => I.PrimMV [I.VNil])
      ]

      val interpCfg : I.config = {
        steps = NONE,
        debug = I.defaultDebugHooks,
        extraPrims = extraPrims,
        applyOpaque = SOME (fn (fnVal, args, _) =>
          case fnVal of
            I.VOpaque (EHostFn f) => SOME (f args)
          | _ => NONE)
      }

      val vm = I.create ({package = P.packageName initPkg, decls = [], init = C.Lit C.CNil}, interpCfg)
      val c = Ctx {
        pkgReg = reg,
        readerCfg = cfgOpt,
        curPkg = curPkg,
        vm = vm,
        vmRef = vmRef,
        activeEnvRef = activeEnvRef,
        stampGen = ref 1,
        lamIdGen = ref 1,
        blockIdGen = ref 1,
        tagbodyIdGen = ref 1,
        segIdGen = ref 1,
        ltvIdGen = ref 1,
        consIdGen = consIdGen,
        uninternedBySymId = uninternedBySymId,
        symByValId = symByValId,
        globalMacros = ref IntMap.empty,
        lazyMacros = ref IntMap.empty,
        stdlibMacroIds = ref IntSet.empty,
        beforeVmHook = ref (fn () => ()),
        suppressBeforeVmHook = ref false,
        exportedMacros = ref [],
        globalSymMacros = ref IntMap.empty,
        globalCompilerMacros = ref StringMap.empty,
        globalInlines = ref StringMap.empty,
        globalFtypes = ref StringMap.empty,
        globalVarTypes = ref IntMap.empty,
        globalConstants = ref IntMap.empty,
        customDecls = ref StringSet.empty,
        globalOptimize = ref defaultOptimize,
        preserveUninternedQuote = ref false,
        sharedLabelVars = ref IntMap.empty,
        warnings = ref []
      }
      val () = ctxRef := SOME c
      val () = installHostEnv c
    in
      c
    end

  fun initialEnv (reg : P.registry) : env =
    makeEnvFromCtx (makeCtx (reg, NONE))

  fun initialEnvWithReader (cfg : R.config) : env =
    let
      val e = makeEnvFromCtx (makeCtx (#pkgReg cfg, SOME cfg))
      val c = #ctx (unEnv e)
      val () =
        #evalHook cfg := SOME (fn form =>
          let
            val ce = expandExp (e, form)
            val vs = evalInVm (e, R.spanOf form, ce)
            val v = case vs of x :: _ => x | [] => I.VNil
          in
            valueToSpanned (c, R.spanOf form, v)
          end)
    in
      e
    end

  (* ---- Public expansion entry points ---- *)

  fun collectSpecialDecls (reg : P.registry) : C.sym_ref list =
    let
      val pkgs = P.listAllPackages reg
      val acc : C.sym_ref list ref = ref []
      val seen : IntSet.set ref = ref IntSet.empty
    in
      List.app (fn p =>
        List.app (fn (s, _) =>
          if ClSym.isSpecial s andalso not (IntSet.member (!seen, ClSym.id s)) then (
            seen := IntSet.add (!seen, ClSym.id s);
            acc := symToRef (reg, s) :: !acc
          ) else ()) (P.presentSymbols p)) pkgs;
      List.rev (!acc)
    end

  fun expandTopLevel (e : env, mode : processing_mode, forms : R.spanned list) : expand_result =
    let
      val c = #ctx (unEnv e)
      val reg = pkgRegistry e
      val (exps, _) = expandTopLevelSeq (e, mode, forms)
      val initExp = markEscapesExp (wrapProgn exps)
      val prog : C.program = {
        package = P.packageName (currentPackage e),
        decls = collectSpecialDecls reg,
        init = initExp
      }
    in
      {
        program = prog,
        macros = List.rev (!(#exportedMacros (unCtx c))),
        env = e,
        maxStamp = Int.max (C.maxStampProg prog, !(#stampGen (unCtx c)) - 1),
        maxLamId = Int.max (C.maxLamIdProg prog, !(#lamIdGen (unCtx c)) - 1),
        warnings = List.rev (!(#warnings (unCtx c)))
      }
    end

  fun expand (e : env, forms : R.spanned list) : expand_result =
    expandTopLevel (e, EvalLoad, forms)

  fun expandCompileFile (e : env, forms : R.spanned list) : expand_result =
    expandTopLevel (e, CompileFileNCT, forms)

  fun expandOne (e : env, form : R.spanned) : C.cl_exp * env =
    (markEscapesExp (expandExp (e, form)), e)

  fun readAndExpandIncremental (e : env, mode : processing_mode, file : string, src : string) : expand_result * I.value list =
    let
      val c = #ctx (unEnv e)
      val reg = pkgRegistry e
      val rCfg =
        case #readerCfg (unCtx c) of
          SOME cfg => cfg
        | NONE =>
            let val cfg = R.defaultConfig reg in
              #package cfg := currentPackage e;
              #evalHook cfg := SOME (fn form =>
                let
                  val ce = expandExp (e, form)
                  val vs = evalInVm (e, R.spanOf form, ce)
                  val v = case vs of x :: _ => x | [] => I.VNil
                in
                  valueToSpanned (c, R.spanOf form, v)
                end);
              cfg
            end
      val strm = R.openString (rCfg, file, src)
      fun loop (accExps, lastVals) =
        case R.read strm of
          NONE => (accExps, lastVals)
        | SOME form =>
            let
              (* Keep expander currentPackage synchronized with reader *package* *)
              val () = #curPkg (unCtx c) := !(#package rCfg)
              val (es, vs) = expandTopLevelForm (e, mode, form)
              val () = #package rCfg := !(#curPkg (unCtx c))
            in
              loop (accExps @ es, vs)
            end
      val (exps, lastVals) = loop ([], [I.VNil])
      val initExp = markEscapesExp (wrapProgn exps)
      val prog : C.program = {
        package = P.packageName (currentPackage e),
        decls = collectSpecialDecls reg,
        init = initExp
      }
      val res : expand_result = {
        program = prog,
        macros = List.rev (!(#exportedMacros (unCtx c))),
        env = e,
        maxStamp = Int.max (C.maxStampProg prog, !(#stampGen (unCtx c)) - 1),
        maxLamId = Int.max (C.maxLamIdProg prog, !(#lamIdGen (unCtx c)) - 1),
        warnings = List.rev (!(#warnings (unCtx c)))
      }
    in
      (res, lastVals)
    end

  fun expandSource (e : env, file : string, src : string) : expand_result =
    #1 (readAndExpandIncremental (e, EvalLoad, file, src))

  fun expandCompileFileSource (e : env, file : string, src : string) : expand_result =
    #1 (readAndExpandIncremental (e, CompileFileNCT, file, src))

  fun expandStdlibSource (e : env, file : string, src : string) : expand_result =
    #1 (readAndExpandIncremental (e, CompileFileCTT, file, src))

  fun evalSource (e : env, file : string, src : string) : I.value list * env =
    let val (res, vals) = readAndExpandIncremental (e, EvalLoad, file, src) in
      (vals, #env res)
    end
end

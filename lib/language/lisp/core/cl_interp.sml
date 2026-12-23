(* Implements: CL_INTERP *)
structure ClInterp :> CL_INTERP =
struct
  structure C = ClCore
  structure P = ClPackage
  structure Sym = ClSym
  structure R = ClReader
  structure Rt = ClReadtable

  datatype real_val =
      RInt of IntInf.int
    | RRat of Rational.t
    | RSFlo of real
    | RDFlo of real

  datatype value =
      VNil
    | VT
    | VChar of int
    | VFix of IntInf.int
    | VRat of Rational.t
    | VSFloat of real
    | VDFloat of real
    | VComp of real_val * real_val
    | VSym of {id : int, pkg : string option, name : string, uninterned : bool}
    | VStr of int array * bool
    | VCons of {id : int, car : value ref, cdr : value ref, host : exn option ref}
    | VVec of {id : int, elems : value array}
    | VBitVec of {id : int, bits : bool array}
    | VArray of {id : int, dims : int list, data : value array, fillPtr : int option ref}
    | VHashTab of {id : int, test : string, entries : (value * value) list ref}
    | VFun of fun_rep
    | VCondition of {condType : C.sym_ref, message : string, slots : (string * value) list}
    | VPath of string
    | VOpaque of exn

  and fun_rep =
      FClosure of {
        id : int,
        uid : int,
        name : C.fun_name option,
        spec : C.lambda_spec,
        body : C.cl_exp,
        env : value ref IntMap.map,
        blockEnv : (int * bool ref) IntMap.map,
        tagEnv : (int * bool ref) IntMap.map,
        span : C.span
      }
    | FPrim of string

  type handler_frame = {
    condType : C.sym_ref,
    handler : value
  }

  type restart_frame = {
    name : C.sym_ref,
    function : value,
    interactive : value option,
    report : value option,
    test : value option,
    conditions : value list ref
  }

  datatype outcome =
      Done of value list
    | Uncaught of value
    | StepLimit

  datatype prim_result =
      PrimMV of value list
    | PrimSignal of value

  datatype step_action =
      StepContinue
    | StepInto
    | StepOver
    | StepAbort

  type debug_env = {
    lex : value ref IntMap.map,
    blocks : (int * bool ref) IntMap.map,
    tags : (int * bool ref) IntMap.map
  }

  type frame_info = {
    id : int,
    name : string,
    span : C.span,
    args : value list,
    env : debug_env
  }

  type debug_hooks = {
    onCall : (string * C.span * value list -> unit) option,
    onReturn : (string * C.span * value list -> unit) option,
    onStep : (C.cl_exp * debug_env -> step_action) option,
    onSignal : (value * C.span -> unit) option
  }

  type runtime_hooks = {
    getCatchStack : unit -> (int * value) list,
    setCatchStack : (int * value) list -> unit,
    getHandlers : unit -> handler_frame list list,
    setHandlers : handler_frame list list -> unit,
    getRestarts : unit -> restart_frame list list,
    setRestarts : restart_frame list list -> unit,
    getDynTrail : unit -> (C.sym_ref * value option) list,
    setDynTrail : (C.sym_ref * value option) list -> unit
  }

  type sym_cell = {
    id : int,
    sym : value,
    value : value option ref,
    funVal : value option ref,
    plist : value ref,
    special : bool ref,
    constant : bool ref
  }

  type config = {
    steps : int option,
    debug : debug_hooks,
    extraPrims : (string * (value list -> prim_result)) list,
    applyOpaque : (value * value list * C.span -> value list option) option
  }

  (* Internal control-flow & error exceptions for direct-style execution *)
  exception ExBlockExit of {tok : int, vals : value list}
  exception ExTagbodyGo of {tok : int, segId : int}
  exception ExCatchThrow of {tok : int, vals : value list}
  exception ExCondition of value
  exception ExStepLimit

  val nextUidCounter = ref 1
  fun allocUid () : int =
    let val u = !nextUidCounter in
      nextUidCounter := u + 1;
      u
    end

  datatype istream_dir = ISIn | ISOut | ISInOut | ISProbe

  type clos_wrapper = {
    id : int,
    classObj : value ref,
    className : value,
    slotNames : value vector,
    obsolete : bool ref,
    updateFn : value option ref
  }

  type clos_instance = {
    id : int,
    wrapper : clos_wrapper ref,
    slots : value array ref,
    funcallable : value option ref
  }

  type clos_pic4 = {
    id : int,
    arity : int,
    keys : int vector array,
    fns : value option array,
    nextSlot : int ref,
    resolve : value
  }

  exception InterpClosWrapper of clos_wrapper
  exception InterpClosInstance of clos_instance
  exception InterpClosPic4 of clos_pic4
  exception InterpUnboundSlot
  exception InterpRandomState of Random.gen ref
  exception ExInterpPkg of P.package
  exception ExInterpReadtable of int * R.spanned Rt.readtable

  val defaultInterpRandomState : Random.gen ref =
    ref (Random.fromSeed 0wx123456789ABCDEF1)

  datatype istream_backing =
      IStdIn
    | IStdOut
    | IStdErr
    | IFile of {
        path : string,
        fd : Posix.IO.file_desc option ref,
        elemBits : int,
        signedP : bool,
        elemCharP : bool,
        externalFormat : string,
        deleteOnAbort : bool,
        backupPath : string option,
        inBuf : Word8Vector.vector ref,
        inPos : int ref
      }
    | IStringIn of {codes : int array, cursor : int ref, endIdx : int}
    | IStringOut of {chunks : int list list ref, len : int ref, elemType : value}
    | ISynonym of sym_cell
    | IBroadcast of istream list
    | IConcatenated of istream list ref
    | ITwoWay of {input : istream, output : istream}
    | IEcho of {input : istream, output : istream}
    | IStreamOps of R.spanned Rt.stream_ops

  and istream = IStream of {
    id : int,
    dir : istream_dir,
    closed : bool ref,
    unreadChars : int list ref,
    echoBuf : (int * bool) list ref,
    echoByteBuf : (IntInf.int * bool) list ref,
    column : int ref,
    backing : istream_backing
  }

  exception ExInterpStream of istream

  fun makeIStream (dir : istream_dir, backing : istream_backing) : istream =
    IStream {
      id = allocUid (),
      dir = dir,
      closed = ref false,
      unreadChars = ref [],
      echoBuf = ref [],
      echoByteBuf = ref [],
      column = ref 0,
      backing = backing
    }

  val stdInIStream : istream = makeIStream (ISIn, IStdIn)
  val stdOutIStream : istream = makeIStream (ISOut, IStdOut)
  val stdErrIStream : istream = makeIStream (ISOut, IStdErr)
  val defaultTermIoIStream : istream = makeIStream (ISInOut, ITwoWay {input = stdInIStream, output = stdOutIStream})

  val defaultDebugHooks : debug_hooks = {
    onCall = NONE,
    onReturn = NONE,
    onStep = NONE,
    onSignal = NONE
  }

  fun defaultRuntimeHooks () : runtime_hooks =
    let
      val catchStack : (int * value) list ref = ref []
      val handlers : handler_frame list list ref = ref []
      val restarts : restart_frame list list ref = ref []
      val dynTrail : (C.sym_ref * value option) list ref = ref []
    in
      {
        getCatchStack = fn () => !catchStack,
        setCatchStack = fn cs => catchStack := cs,
        getHandlers = fn () => !handlers,
        setHandlers = fn hs => handlers := hs,
        getRestarts = fn () => !restarts,
        setRestarts = fn rs => restarts := rs,
        getDynTrail = fn () => !dynTrail,
        setDynTrail = fn dt => dynTrail := dt
      }
    end

  val defaultConfig : config = {
    steps = NONE,
    debug = defaultDebugHooks,
    extraPrims = [],
    applyOpaque = NONE
  }

  type raw_frame = {
    name : C.fun_name option,
    span : C.span,
    args : value list,
    lex : value ref IntMap.map,
    blocks : (int * bool ref) IntMap.map,
    tags : (int * bool ref) IntMap.map
  }

  type native_ht = {
    test : string,
    cap : int ref,
    count : int ref,
    rehashSize : value,
    rehashThreshold : value,
    rehashThreshReal : real,
    buckets : (value * value) list array ref
  }

  datatype vm = VM of {
    prog : C.program ref,
    pkgReg : P.registry,
    clSymbols : sym_cell StringTable.table,
    kwSymbols : sym_cell StringTable.table,
    pkgSymbols : sym_cell StringTable.table StringTable.table,
    lastPkgCache : (string * sym_cell StringTable.table) option ref,
    nilCell : sym_cell,
    tCell : sym_cell,
    uninternedCells : sym_cell IntMap.map ref,
    setfFuns : value StringTable.table,
    ltvCache : value list IntMap.map ref,
    nativeHts : native_ht IntMap.map ref,
    missingSymbolHook : (unit -> unit) option ref,
    stepLimit : int option,
    hasBudget : bool,
    stepsTaken : int ref,
    debug : debug_hooks ref,
    stepHook : (C.cl_exp * debug_env -> step_action) option ref,
    stepOverDepth : int option ref,
    hasDebug : bool ref,
    debuggerHook : (vm * value * restart_frame list -> value list option) option ref,
    interruptPollHook : (unit -> unit) option ref,
    hasInterruptPoll : bool ref,
    stepCheckNeeded : bool ref,
    condSubtypeHook : (value * C.sym_ref -> bool) option ref,
    condSubtypeFn : value option ref,
    makeConditionFn : value option ref,
    traceOutHook : (string -> unit) option ref,
    tracedFuns : C.fun_name list ref,
    traceDepth : int ref,
    rawFrames : raw_frame list ref,
    evalDepth : int ref,
    hooks : runtime_hooks,
    extraPrimTable : (value list -> prim_result) StringTable.table,
    hasExtraPrims : bool,
    hasFastExtraOverride : bool,
    applyOpaque : (value * value list * C.span -> value list option) option,
    gensymCounter : int ref,
    osEnvOverlay : (string * string option) list ref
  }
  fun unVM (VM r) = r

  (* ---- Package & symbol normalization ---- *)

  fun normalizePkgName (p : string) : string =
    if p = "CL" then "COMMON-LISP"
    else if p = "USER" then "CL-USER"
    else p

  fun normalizeSymRef ({pkg, name} : C.sym_ref) : C.sym_ref =
    {pkg = Option.map normalizePkgName pkg, name = name}

  fun clSym (name : string) : C.sym_ref =
    {pkg = SOME "COMMON-LISP", name = name}

  fun kwSym (name : string) : C.sym_ref =
    {pkg = SOME "KEYWORD", name = name}

  fun symTableKey ({pkg, name} : C.sym_ref) : string =
    case pkg of
      NONE => "\001" ^ name
    | SOME p => normalizePkgName p ^ "\000" ^ name

  fun funKey (C.FunSym sr) = "F:" ^ symTableKey sr
    | funKey (C.FunSetf sr) = "S:" ^ symTableKey sr

  fun makeSymCell (sr0 : C.sym_ref) : sym_cell =
    let
      val sr = normalizeSymRef sr0
      val pkg = #pkg sr
      val name = #name sr
    in
      if pkg = SOME "COMMON-LISP" andalso name = "NIL" then
        {
          id = 0,
          sym = VNil,
          value = ref (SOME VNil),
          funVal = ref NONE,
          plist = ref VNil,
          special = ref false,
          constant = ref true
        }
      else if pkg = SOME "COMMON-LISP" andalso name = "T" then
        {
          id = 1,
          sym = VT,
          value = ref (SOME VT),
          funVal = ref NONE,
          plist = ref VNil,
          special = ref false,
          constant = ref true
        }
      else
        let
          val uid = allocUid () + 10
          val isKw = (pkg = SOME "KEYWORD")
          val sym = VSym {id = uid, pkg = pkg, name = name, uninterned = not (Option.isSome pkg)}
        in
          {
            id = uid,
            sym = sym,
            value = ref (if isKw then SOME sym else NONE),
            funVal = ref NONE,
            plist = ref VNil,
            special = ref false,
            constant = ref isKw
          }
        end
    end

  fun registerSymCell (vm : vm, tbl : sym_cell StringTable.table, pkgName : string, symName : string) : sym_cell =
    let
      val c = makeSymCell {pkg = SOME pkgName, name = symName}
      val reg = #pkgReg (unVM vm)
      val pk =
        case P.findPackage (reg, pkgName) of
          SOME p => p
        | NONE => P.makePackage (reg, {name = pkgName, nicknames = [], use = []})
      val _ =
        case P.findSymbol (symName, pk) of
          SOME _ => ()
        | NONE => ignore (P.intern (reg, symName, pk))
    in
      StringTable.insert (tbl, symName, c);
      c
    end

  fun getSymCell (vm : vm, sr0 : C.sym_ref) : sym_cell =
    case (#pkg sr0, #name sr0) of
      (NONE, name) => makeSymCell {pkg = NONE, name = name}
    | (SOME p, name) =>
        let
          val pNorm = if p = "CL" then "COMMON-LISP" else if p = "USER" then "CL-USER" else p
        in
          if pNorm = "COMMON-LISP" then
            if name = "NIL" then #nilCell (unVM vm)
            else if name = "T" then #tCell (unVM vm)
            else
              let val tbl = #clSymbols (unVM vm) in
                case StringTable.find (tbl, name) of
                  SOME c => c
                | NONE => registerSymCell (vm, tbl, pNorm, name)
              end
          else if pNorm = "KEYWORD" then
            let val tbl = #kwSymbols (unVM vm) in
              case StringTable.find (tbl, name) of
                SOME c => c
              | NONE => registerSymCell (vm, tbl, pNorm, name)
            end
          else
            let
              val cacheRef = #lastPkgCache (unVM vm)
              val tbl =
                case !cacheRef of
                  SOME (cachedNm, cachedTbl) =>
                    if cachedNm = pNorm then cachedTbl
                    else
                      let
                        val pTbls = #pkgSymbols (unVM vm)
                        val t =
                          case StringTable.find (pTbls, pNorm) of
                            SOME existing => existing
                          | NONE =>
                              let val nt = StringTable.new 256 in
                                StringTable.insert (pTbls, pNorm, nt);
                                nt
                              end
                      in
                        cacheRef := SOME (pNorm, t);
                        t
                      end
                | NONE =>
                    let
                      val pTbls = #pkgSymbols (unVM vm)
                      val t =
                        case StringTable.find (pTbls, pNorm) of
                          SOME existing => existing
                        | NONE =>
                            let val nt = StringTable.new 256 in
                              StringTable.insert (pTbls, pNorm, nt);
                              nt
                            end
                    in
                      cacheRef := SOME (pNorm, t);
                      t
                    end
            in
              case StringTable.find (tbl, name) of
                SOME c => c
              | NONE => registerSymCell (vm, tbl, pNorm, name)
            end
        end
  fun internSym (vm : vm, sr : C.sym_ref) : value =
    #sym (getSymCell (vm, sr))

  fun valueToSymCell (vm : vm, v : value) : sym_cell option =
    case v of
      VNil => SOME (#nilCell (unVM vm))
    | VT => SOME (#tCell (unVM vm))
    | VSym {pkg = SOME p, name, uninterned = false, ...} =>
        SOME (getSymCell (vm, {pkg = SOME p, name = name}))
    | VSym {id, uninterned = true, ...} =>
        let val tblRef = #uninternedCells (unVM vm) in
          case IntMap.find (!tblRef, id) of
            SOME c => SOME c
          | NONE =>
              let val c = {
                id = id,
                sym = v,
                value = ref NONE,
                funVal = ref NONE,
                plist = ref VNil,
                special = ref false,
                constant = ref false
              } in
                tblRef := IntMap.insert (!tblRef, id, c);
                SOME c
              end
        end
    | _ => NONE

  fun getSpecial (vm : vm, sr : C.sym_ref) : value option =
    !(#value (getSymCell (vm, sr)))

  fun setSpecial (vm : vm, sr : C.sym_ref, v : value) : unit =
    #value (getSymCell (vm, sr)) := SOME v

  fun getFun (vm : vm, fnName : C.fun_name) : value option =
    case fnName of
      C.FunSym sr => !(#funVal (getSymCell (vm, sr)))
    | C.FunSetf sr => StringTable.find (#setfFuns (unVM vm), symTableKey sr)

  fun clearFun (vm : vm, fnName : C.fun_name) : unit =
    case fnName of
      C.FunSym sr => #funVal (getSymCell (vm, sr)) := NONE
    | C.FunSetf sr => ignore (StringTable.remove (#setfFuns (unVM vm), symTableKey sr))

  fun valueToSymRef (v : value) : C.sym_ref option =
    case v of
      VNil => SOME (clSym "NIL")
    | VT => SOME (clSym "T")
    | VSym {pkg = SOME p, name, uninterned = false, ...} =>
        SOME {pkg = SOME (normalizePkgName p), name = name}
    | _ => NONE

  fun setFun (vm : vm, fnName : C.fun_name, f : value) : unit =
    case fnName of
      C.FunSym sr => #funVal (getSymCell (vm, sr)) := SOME f
    | C.FunSetf sr => StringTable.insert (#setfFuns (unVM vm), symTableKey sr, f)

  (* ---- Debug / Trace / Condition helpers ---- *)

  fun debugEnabled (d : debug_hooks) : bool =
    Option.isSome (#onCall d)
    orelse Option.isSome (#onReturn d)
    orelse Option.isSome (#onStep d)

  fun refreshStepCheck (vm : vm) : unit =
    let val r = unVM vm in
      #stepCheckNeeded r :=
        (#hasBudget r orelse !(#hasInterruptPoll r) orelse !(#hasDebug r))
    end

  fun refreshHasDebug (vm : vm) : unit = (
    #hasDebug (unVM vm) :=
      (debugEnabled (!(#debug (unVM vm)))
       orelse Option.isSome (!(#stepHook (unVM vm)))
       orelse not (List.null (!(#tracedFuns (unVM vm)))));
    refreshStepCheck vm
  )

  fun setDebugHooks (vm : vm, d : debug_hooks) : unit = (
    #debug (unVM vm) := d;
    refreshHasDebug vm
  )

  fun setStepHook (vm : vm, h : (C.cl_exp * debug_env -> step_action) option) : unit = (
    #stepHook (unVM vm) := h;
    #stepOverDepth (unVM vm) := NONE;
    refreshHasDebug vm
  )

  fun setDebuggerHook (vm : vm, h : (vm * value * restart_frame list -> value list option) option) : unit =
    #debuggerHook (unVM vm) := h

  fun setInterruptPollHook (vm : vm, h : (unit -> unit) option) : unit = (
    #interruptPollHook (unVM vm) := h;
    #hasInterruptPoll (unVM vm) := Option.isSome h;
    refreshStepCheck vm
  )

  fun setConditionSubtypeHook (vm : vm, h : (value * C.sym_ref -> bool) option) : unit =
    #condSubtypeHook (unVM vm) := h

  fun setTraceOutputHook (vm : vm, h : (string -> unit) option) : unit =
    #traceOutHook (unVM vm) := h

  fun setMissingSymbolHook (vm : vm, h : (unit -> unit) option) : unit =
    #missingSymbolHook (unVM vm) := h

  fun tryLoadMissing (vm : vm) : bool =
    case !(#missingSymbolHook (unVM vm)) of
      NONE => false
    | SOME f => (f (); true)

  fun traceFun (vm : vm, fnm : C.fun_name) : unit =
    if List.exists (fn x => C.funNameEq (x, fnm)) (!(#tracedFuns (unVM vm))) then ()
    else (
      #tracedFuns (unVM vm) := fnm :: !(#tracedFuns (unVM vm));
      refreshHasDebug vm
    )

  fun untraceFun (vm : vm, fnm : C.fun_name) : unit = (
    #tracedFuns (unVM vm) := List.filter (fn x => not (C.funNameEq (x, fnm))) (!(#tracedFuns (unVM vm)));
    refreshHasDebug vm
  )

  fun tracedFuns (vm : vm) : C.fun_name list = !(#tracedFuns (unVM vm))

  fun backtrace (vm : vm) : frame_info list =
    List.map (fn rf => {
      id = allocUid (),
      name = case #name rf of SOME nm => C.funNameToString nm | NONE => "<lambda>",
      span = #span rf,
      args = #args rf,
      env = {lex = #lex rf, blocks = #blocks rf, tags = #tags rf}
    }) (!(#rawFrames (unVM vm)))

  fun frameLocals (f : frame_info) : (int * value) list =
    List.map (fn (k, r) => (k, !r)) (IntMap.toList (#lex (#env f)))

  fun activeRestarts (vm : vm) : restart_frame list =
    List.concat (#getRestarts (#hooks (unVM vm)) ())

  fun hasHandlers (vm : vm) : bool =
    not (List.null (#getHandlers (#hooks (unVM vm)) ()))

  fun stepsUsed (vm : vm) : int = !(#stepsTaken (unVM vm))

  fun getGensymCounter (vm : vm) : int = !(#gensymCounter (unVM vm))

  fun setGensymCounter (vm : vm, n : int) : unit = #gensymCounter (unVM vm) := n

  (* ---- Value formatting, equality, and condition construction ---- *)

  fun makeStr (s : string) : value =
    VStr (Array.fromList (Utf8.explode s), true)

  fun strToSml (arr : int array) : string =
    Utf8.implode (Array.foldr op:: [] arr)

  fun interpCharArrayOpt (v : value) : int array option =
    let
      fun symIs (VSym {name, ...}, target) = name = target
        | symIs _ = false
      fun readChunk (VVec {elems, ...}, idx) =
            if Array.length elems >= 3 andalso symIs (Array.sub (elems, 0), "%CL-CHUNKED") then
              let
                val lvl = case Array.sub (elems, 1) of VFix z => IntInf.toInt z | _ => 0
                fun walk (0, VVec {elems = leaf, ...}, rem) =
                      if rem >= 0 andalso rem < Array.length leaf then SOME (Array.sub (leaf, rem)) else NONE
                  | walk (l, VVec {elems = nd, ...}, rem) =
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
                walk (lvl, Array.sub (elems, 2), idx)
              end
            else if idx >= 0 andalso idx < Array.length elems then SOME (Array.sub (elems, idx))
            else NONE
        | readChunk (VStr (arr, _), idx) =
            if idx >= 0 andalso idx < Array.length arr then SOME (VChar (Array.sub (arr, idx))) else NONE
        | readChunk _ = NONE
      fun readCharAt (arrVal, idx) =
        case arrVal of
          VStr (arr, _) =>
            if idx >= 0 andalso idx < Array.length arr then SOME (Array.sub (arr, idx)) else NONE
        | VVec {elems, ...} =>
            if Array.length elems = 8 andalso symIs (Array.sub (elems, 0), "%CL-ARRAY") then
              (case Array.sub (elems, 6) of
                 VNil =>
                   (case readChunk (Array.sub (elems, 1), idx) of
                      SOME (VChar c) => SOME c
                    | _ => NONE)
               | disp =>
                   let
                     val off = case Array.sub (elems, 7) of VFix z => IntInf.toInt z | _ => 0
                   in
                     readCharAt (disp, off + idx)
                   end)
            else NONE
        | _ => NONE
    in
      case v of
        VStr (arr, _) => SOME arr
      | VVec {elems, ...} =>
          if Array.length elems = 8 andalso symIs (Array.sub (elems, 0), "%CL-ARRAY") then
            let
              val et = Array.sub (elems, 3)
              val isCh = symIs (et, "CHARACTER") orelse symIs (et, "BASE-CHAR")
                         orelse symIs (et, "STANDARD-CHAR") orelse symIs (et, "EXTENDED-CHAR")
            in
              if not isCh then NONE
              else
                case Array.sub (elems, 2) of
                  VCons {car = ref (VFix totalZ), cdr = ref VNil, ...} =>
                    let
                      val fpLen =
                        case Array.sub (elems, 5) of
                          VCons {car = ref (VFix fpZ), ...} => IntInf.toInt fpZ
                        | _ => IntInf.toInt totalZ
                      val n = Int.max (0, fpLen)
                      fun build (i, acc) =
                        if i >= n then SOME (Array.fromList (List.rev acc))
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
      | _ => NONE
    end

  fun interpBitArrayOpt (v : value) : bool array option =
    let
      fun symIs (VSym {name, ...}, target) = name = target
        | symIs _ = false
      fun readChunk (VVec {elems, ...}, idx) =
            if Array.length elems >= 3 andalso symIs (Array.sub (elems, 0), "%CL-CHUNKED") then
              let
                val lvl = case Array.sub (elems, 1) of VFix z => IntInf.toInt z | _ => 0
                fun walk (0, VVec {elems = leaf, ...}, rem) =
                      if rem >= 0 andalso rem < Array.length leaf then SOME (Array.sub (leaf, rem)) else NONE
                  | walk (l, VVec {elems = nd, ...}, rem) =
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
                walk (lvl, Array.sub (elems, 2), idx)
              end
            else if idx >= 0 andalso idx < Array.length elems then SOME (Array.sub (elems, idx))
            else NONE
        | readChunk (VBitVec {bits, ...}, idx) =
            if idx >= 0 andalso idx < Array.length bits then SOME (VFix (if Array.sub (bits, idx) then 1 else 0)) else NONE
        | readChunk _ = NONE
      fun readBitAt (arrVal, idx) =
        case arrVal of
          VBitVec {bits, ...} =>
            if idx >= 0 andalso idx < Array.length bits then SOME (Array.sub (bits, idx)) else NONE
        | VVec {elems, ...} =>
            if Array.length elems = 8 andalso symIs (Array.sub (elems, 0), "%CL-ARRAY") then
              (case Array.sub (elems, 6) of
                 VNil =>
                   (case readChunk (Array.sub (elems, 1), idx) of
                      SOME (VFix z) => SOME (z <> 0)
                    | _ => NONE)
               | disp =>
                   let val off = case Array.sub (elems, 7) of VFix z => IntInf.toInt z | _ => 0 in
                     readBitAt (disp, off + idx)
                   end)
            else NONE
        | _ => NONE
    in
      case v of
        VBitVec {bits, ...} => SOME bits
      | VVec {elems, ...} =>
          if Array.length elems = 8 andalso symIs (Array.sub (elems, 0), "%CL-ARRAY") then
            let val et = Array.sub (elems, 3) in
              if not (symIs (et, "BIT")) then NONE
              else
                case Array.sub (elems, 2) of
                  VCons {car = ref (VFix totalZ), cdr = ref VNil, ...} =>
                    let
                      val fpLen =
                        case Array.sub (elems, 5) of
                          VCons {car = ref (VFix fpZ), ...} => IntInf.toInt fpZ
                        | _ => IntInf.toInt totalZ
                      val n = Int.max (0, fpLen)
                      fun build (i, acc) =
                        if i >= n then SOME (Array.fromList (List.rev acc))
                        else
                          case readBitAt (v, i) of
                            SOME b => build (i + 1, b :: acc)
                          | NONE => NONE
                    in
                      build (0, [])
                    end
                | _ => NONE
            end
          else NONE
      | _ => NONE
    end

  fun isTaggedClArray (v : value) : bool =
    case v of
      VVec {elems, ...} =>
        Array.length elems = 8 andalso
        (case Array.sub (elems, 0) of
           VSym {name = "%CL-ARRAY", ...} => true
         | _ => false)
    | _ => false

  fun isInterpStructInstance (v : value) : bool =
    case v of
      VVec {elems, ...} =>
        Array.length elems = 3 andalso
        (case Array.sub (elems, 0) of
           VSym {name = "%__RLISP-STRUCT-INSTANCE__", ...} => true
         | _ => false)
    | _ => false

  fun taggedClArray1dInfo (v : value) : (int * string) option =
    case v of
      VVec {elems, ...} =>
        if Array.length elems = 8 andalso
           (case Array.sub (elems, 0) of VSym {name = "%CL-ARRAY", ...} => true | _ => false) then
          (case Array.sub (elems, 2) of
             VCons {car = ref (VFix totalZ), cdr = ref VNil, ...} =>
               let
                 val fpLen =
                   case Array.sub (elems, 5) of
                     VCons {car = ref (VFix fpZ), ...} => IntInf.toInt fpZ
                   | _ => IntInf.toInt totalZ
                 val etName =
                   case Array.sub (elems, 3) of
                     VSym {name, ...} => name
                   | _ => ""
               in
                 SOME (Int.max (0, fpLen), etName)
               end
           | _ => NONE)
        else NONE
    | _ => NONE

  fun setTaggedClCharAt (v : value, idx : int, ch : int) : bool =
    let
      fun symIs (VSym {name, ...}, target) = name = target
        | symIs _ = false
      fun writeChunk (VVec {elems, ...}, i) =
            if Array.length elems >= 3 andalso symIs (Array.sub (elems, 0), "%CL-CHUNKED") then
              let
                val lvl = case Array.sub (elems, 1) of VFix z => IntInf.toInt z | _ => 0
                fun walk (0, VVec {elems = leaf, ...}, rem) =
                      if rem >= 0 andalso rem < Array.length leaf then
                        (Array.update (leaf, rem, VChar ch); true)
                      else false
                  | walk (l, VVec {elems = nd, ...}, rem) =
                      let
                        fun pow16 (0, acc) = acc | pow16 (k, acc) = pow16 (k - 1, acc * 16)
                        val step = pow16 (l, 1)
                        val q = rem div step
                      in
                        if q >= 0 andalso q < Array.length nd then
                          walk (l - 1, Array.sub (nd, q), rem mod step)
                        else false
                      end
                  | walk _ = false
              in
                walk (lvl, Array.sub (elems, 2), i)
              end
            else if i >= 0 andalso i < Array.length elems then
              (Array.update (elems, i, VChar ch); true)
            else false
        | writeChunk (VStr (arr, _), i) =
            if i >= 0 andalso i < Array.length arr then (Array.update (arr, i, ch); true) else false
        | writeChunk _ = false
      fun writeAt (arrVal, i) =
        case arrVal of
          VStr (arr, _) =>
            if i >= 0 andalso i < Array.length arr then (Array.update (arr, i, ch); true) else false
        | VVec {elems, ...} =>
            if Array.length elems = 8 andalso symIs (Array.sub (elems, 0), "%CL-ARRAY") then
              (case Array.sub (elems, 6) of
                 VNil => writeChunk (Array.sub (elems, 1), i)
               | disp =>
                   let val off = case Array.sub (elems, 7) of VFix z => IntInf.toInt z | _ => 0 in
                     writeAt (disp, off + i)
                   end)
            else false
        | _ => false
    in
      case taggedClArray1dInfo v of
        SOME (len, etName) =>
          if (etName = "CHARACTER" orelse etName = "BASE-CHAR" orelse etName = "STANDARD-CHAR" orelse etName = "EXTENDED-CHAR")
             andalso idx >= 0 andalso idx < len then
            writeAt (v, idx)
          else false
      | NONE => false
    end

  fun interpStrOpt (v : value) : string option =
    Option.map strToSml (interpCharArrayOpt v)

  fun escapePathStr (s : string) : string =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let val c = String.sub (s, i) in
            if c = #"\\" then lp (i + 1, "\\\\" :: acc)
            else if c = #"\"" then lp (i + 1, "\\\"" :: acc)
            else lp (i + 1, String.str c :: acc)
          end
    in
      lp (0, [])
    end

  type interp_pn_key = {
    host : string option,
    dev : string option,
    dir : string list,
    name : string option,
    ptype : string option,
    ver : string option,
    logical : bool
  }

  fun pnSplitChar (sep : char, s : string) : string list =
    let
      val n = String.size s
      fun lp (i, st, acc) =
        if i >= n then List.rev (String.substring (s, st, n - st) :: acc)
        else if String.sub (s, i) = sep then lp (i + 1, i + 1, String.substring (s, st, i - st) :: acc)
        else lp (i + 1, st, acc)
    in
      lp (0, 0, [])
    end

  fun pnParseKey (raw : string) : interp_pn_key =
    let
      fun findCharIdx (ch : char, s : string) : int option =
        let
          val n = String.size s
          fun lp i = if i >= n then NONE else if String.sub (s, i) = ch then SOME i else lp (i + 1)
        in
          lp 0
        end
      val colonOpt =
        case findCharIdx (#":", raw) of
          SOME ci =>
            (case findCharIdx (#"/", raw) of
               SOME si => if ci < si then SOME ci else NONE
             | NONE => SOME ci)
        | NONE => NONE
      val hasSemi = Option.isSome (findCharIdx (#";", raw))
      fun isLogicalWord s =
        String.size s > 0 andalso
        CharVector.all (fn c => Char.isAlphaNum c orelse c = #"-") s
      val isLog =
        case colonOpt of
          SOME ci =>
            let val h = String.substring (raw, 0, ci) in
              isLogicalWord h andalso (hasSemi orelse findCharIdx (#"/", raw) = NONE)
            end
        | NONE => false
      fun parseFileExt base =
        if base = "" then (NONE, NONE)
        else
          let
            val n = String.size base
            fun findLastDot i =
              if i <= 0 then NONE
              else if String.sub (base, i) = #"." then SOME i
              else findLastDot (i - 1)
          in
            case findLastDot (n - 1) of
              NONE => (SOME (if base = "*" then ":WILD" else base), NONE)
            | SOME di =>
                let
                  val nm = String.substring (base, 0, di)
                  val tp = String.substring (base, di + 1, n - di - 1)
                in
                  (if nm = "" then NONE else SOME (if nm = "*" then ":WILD" else nm),
                   if tp = "" then SOME "" else SOME (if tp = "*" then ":WILD" else tp))
                end
          end
    in
      if isLog then
        let
          val ci = Option.valOf colonOpt
          val host = String.map Char.toUpper (String.substring (raw, 0, ci))
          val body = String.substring (raw, ci + 1, String.size raw - ci - 1)
          val leadSemi = String.size body > 0 andalso String.sub (body, 0) = #";"
          val trimmed = if leadSemi then String.substring (body, 1, String.size body - 1) else body
          val parts = if trimmed = "" then [""] else pnSplitChar (#";", trimmed)
          val rev = List.rev parts
          val filePart = List.hd rev
          val rawDirs = List.rev (List.tl rev)
          val dirItems =
            List.map (fn seg =>
              if seg = "*" then ":WILD"
              else if seg = "**" then ":WILD-INFERIORS"
              else String.map Char.toUpper seg) rawDirs
          val dir = (if leadSemi then ":REL" else ":ABS") :: dirItems
          val dots = if filePart = "" then [] else pnSplitChar (#".", filePart)
          fun up s = String.map Char.toUpper s
          val (nm, tp, ver) =
            case dots of
              [] => (NONE, NONE, NONE)
            | [a] => (SOME (if a = "*" then ":WILD" else up a), NONE, NONE)
            | [a, b] => (SOME (if a = "*" then ":WILD" else up a), SOME (if b = "*" then ":WILD" else up b), NONE)
            | a :: b :: c :: _ =>
                (SOME (if a = "*" then ":WILD" else up a),
                 SOME (if b = "*" then ":WILD" else up b),
                 SOME (let val uc = up c in if uc = "NEWEST" then ":NEWEST" else if uc = "*" then ":WILD" else uc end))
        in
          {host = SOME host, dev = SOME ":UNSPEC", dir = dir, name = nm, ptype = tp, ver = ver, logical = true}
        end
      else
        let
          val leadSlash = String.size raw > 0 andalso String.sub (raw, 0) = #"/"
          val trimmed = if leadSlash then String.substring (raw, 1, String.size raw - 1) else raw
          val parts = if trimmed = "" then [""] else pnSplitChar (#"/", trimmed)
          val rev = List.rev parts
          val filePart = List.hd rev
          val rawDirs = List.rev (List.tl rev)
          val dirItems =
            List.map (fn seg =>
              if seg = ".." then ":UP"
              else if seg = "*" then ":WILD"
              else if seg = "**" then ":WILD-INFERIORS"
              else seg) (List.filter (fn s => s <> "" andalso s <> ".") rawDirs)
          val dir =
            if leadSlash then ":ABS" :: dirItems
            else if List.null dirItems then []
            else ":REL" :: dirItems
          val (nm, tp) = parseFileExt filePart
        in
          {host = NONE, dev = NONE, dir = dir, name = nm, ptype = tp,
           ver = NONE,
           logical = false}
        end
    end

  fun pnVecKey (v : value) : interp_pn_key option =
    let
      fun symName (VNil) = NONE
        | symName (VSym {pkg = SOME "KEYWORD", name, ...}) = SOME (":" ^ name)
        | symName (VSym {name, ...}) = SOME name
        | symName _ = NONE
      fun compKey x =
        case interpStrOpt x of
          SOME s => SOME s
        | NONE => symName x
      fun listElems (VNil, acc) = SOME (List.rev acc)
        | listElems (VCons {car, cdr, ...}, acc) = listElems (!cdr, !car :: acc)
        | listElems _ = NONE
      fun dirKey d =
        case d of
          VNil => []
        | VSym {pkg = SOME "KEYWORD", name = "UNSPECIFIC", ...} => [":UNSPEC"]
        | VCons _ =>
            (case listElems (d, []) of
               SOME (hd :: tl) =>
                 let
                   val hdKey =
                     case symName hd of
                       SOME ":ABSOLUTE" => ":ABS"
                     | SOME ":RELATIVE" => ":REL"
                     | SOME k => k
                     | NONE => ""
                   val tlKeys =
                     List.map (fn item =>
                       case compKey item of
                         SOME s => s
                       | NONE => "") tl
                 in
                   hdKey :: tlKeys
                 end
             | _ => [])
        | _ => []
      fun verKey x =
        case x of
          VNil => NONE
        | VFix z => SOME (IntInf.toString z)
        | _ => symName x
    in
      case v of
        VVec {elems, ...} =>
          if Array.length elems = 8 then
            (case Array.sub (elems, 0) of
               VSym {name = "%CL-PATHNAME", ...} =>
                 let
                   val log = case Array.sub (elems, 7) of VNil => false | _ => true
                 in
                   SOME {
                     host = compKey (Array.sub (elems, 1)),
                     dev = compKey (Array.sub (elems, 2)),
                     dir = dirKey (Array.sub (elems, 3)),
                     name = compKey (Array.sub (elems, 4)),
                     ptype = compKey (Array.sub (elems, 5)),
                     ver = verKey (Array.sub (elems, 6)),
                     logical = log
                   }
                 end
             | _ => NONE)
          else NONE
      | _ => NONE
    end

  fun pnVecNamestring (v : value) : string option =
    case pnVecKey v of
      NONE => NONE
    | SOME k =>
        let
          fun dirItemStr s =
            if s = ":WILD" then "*"
            else if s = ":WILD-INFERIORS" then "**"
            else if s = ":UP" orelse s = ":BACK" then ".."
            else s
          val dirStr =
            if #logical k then
              case #dir k of
                [] => ";"
              | ":UNSPEC" :: _ => ";"
              | ":ABS" :: rest =>
                  if List.null rest then ""
                  else String.concatWith ";" (List.map dirItemStr rest) ^ ";"
              | ":REL" :: rest =>
                  if List.null rest then ";"
                  else ";" ^ String.concatWith ";" (List.map dirItemStr rest) ^ ";"
              | _ => ";"
            else
              case #dir k of
                [] => ""
              | ":UNSPEC" :: _ => ""
              | ":ABS" :: rest =>
                  if List.null rest then "/"
                  else "/" ^ String.concatWith "/" (List.map dirItemStr rest) ^ "/"
              | ":REL" :: rest =>
                  if List.null rest then ""
                  else String.concatWith "/" (List.map dirItemStr rest) ^ "/"
              | _ => ""
          val nmStr =
            case #name k of
              NONE => ""
            | SOME ":UNSPECIFIC" => ""
            | SOME ":WILD" => "*"
            | SOME s => s
          val tpStr =
            case #ptype k of
              NONE => ""
            | SOME ":UNSPECIFIC" => ""
            | SOME ":WILD" => ".*"
            | SOME s => "." ^ s
          val verStr =
            if not (#logical k) then ""
            else
              case #ver k of
                NONE => ""
              | SOME ":UNSPECIFIC" => ""
              | SOME ":NEWEST" => ".NEWEST"
              | SOME ":WILD" => ".*"
              | SOME s => "." ^ s
          val hostStr =
            if #logical k then
              case #host k of SOME h => h ^ ":" | NONE => ""
            else ""
        in
          SOME (hostStr ^ dirStr ^ nmStr ^ tpStr ^ verStr)
        end

  fun listToValues (v : value) : value list option =
    let
      fun loop (VNil, acc) = SOME (List.rev acc)
        | loop (VCons {car, cdr, ...}, acc) = loop (!cdr, !car :: acc)
        | loop _ = NONE
    in
      loop (v, [])
    end

  fun valuesToList (vs : value list) : value =
    List.foldr (fn (x, acc) => VCons {id = allocUid (), car = ref x, cdr = ref acc, host = ref NONE}) VNil vs

  fun roundF32 (r : real) : real =
    BinaryFloat.getF32BE (BinaryFloat.encodeF32 (Binary.BigEndian, r), 0)

  fun valueToString (v : value) : string =
    let
      fun showPair (seen : IntSet.set, id : int, a : value, b : value) : string =
        let
          val seen' = IntSet.add (seen, id)
          fun tail (VNil) = ""
            | tail (VCons {id = cid, car, cdr, ...}) =
                if IntSet.member (seen', cid) then " . #cycle#"
                else " " ^ show (IntSet.add (seen', cid), !car) ^ tail (!cdr)
            | tail other = " . " ^ show (seen', other)
        in
          "(" ^ show (seen', a) ^ tail b ^ ")"
        end
      and showRealVal (RInt z) = IntInf.toString z
        | showRealVal (RRat r) = Rational.toString r
        | showRealVal (RSFlo r) = Real.toString r
        | showRealVal (RDFlo r) = Real.toString r
      and show (seen : IntSet.set, x : value) : string =
        case x of
          VNil => "NIL"
        | VT => "T"
        | VChar c => "#\\" ^ (if c >= 33 andalso c <= 126 then Utf8.encode c else "U+" ^ Int.fmt StringCvt.HEX c)
        | VFix z => if z < 0 then "-" ^ IntInf.toString (IntInf.~ z) else IntInf.toString z
        | VRat r => Rational.toString r
        | VSFloat r => Real.toString r
        | VDFloat r => Real.toString r
        | VComp (re, im) => "#C(" ^ showRealVal re ^ " " ^ showRealVal im ^ ")"
        | VSym {pkg = SOME "KEYWORD", name, ...} => ":" ^ name
        | VSym {pkg = NONE, name, ...} => "#:" ^ name
        | VSym {pkg = SOME p, name, ...} => p ^ "::" ^ name
        | VStr (arr, _) => "\"" ^ strToSml arr ^ "\""
        | VCons {id, car, cdr, ...} =>
            if IntSet.member (seen, id) then "#cycle#"
            else showPair (seen, id, !car, !cdr)
        | VVec {id, elems} =>
            if IntSet.member (seen, id) then "#(#cycle#)"
            else
              let
                val seen' = IntSet.add (seen, id)
                val items = Array.foldr (fn (e, acc) => show (seen', e) :: acc) [] elems
              in
                "#(" ^ String.concatWith " " items ^ ")"
              end
        | VBitVec {bits, ...} =>
            "#*" ^ String.implode (Array.foldr (fn (b, acc) => (if b then #"1" else #"0") :: acc) [] bits)
        | VArray {dims, ...} => "#<ARRAY " ^ String.concatWith "x" (List.map Int.toString dims) ^ ">"
        | VHashTab {test, entries, ...} =>
            "#<HASH-TABLE :" ^ test ^ " (" ^ Int.toString (List.length (!entries)) ^ ")>"
        | VFun (FClosure {name = SOME nm, ...}) => "#<FUNCTION " ^ C.funNameToString nm ^ ">"
        | VFun (FClosure {name = NONE, id, ...}) => "#<FUNCTION :LAMBDA-" ^ Int.toString id ^ ">"
        | VFun (FPrim nm) => "#<PRIMITIVE " ^ nm ^ ">"
        | VCondition {condType, message, ...} =>
            "#<" ^ C.symRefToString condType ^ " \"" ^ message ^ "\">"
        | VPath s => "#P\"" ^ escapePathStr s ^ "\""
        | VOpaque (ExInterpStream _) => "#<STREAM>"
        | VOpaque (ExInterpReadtable _) => "#<READTABLE>"
        | VOpaque (ExInterpPkg p) => "#<PACKAGE \"" ^ Option.getOpt (P.packageName p, "<deleted>") ^ "\">"
        | VOpaque (InterpClosWrapper w) => "#<WRAPPER " ^ show (seen, #className w) ^ ">"
        | VOpaque (InterpClosInstance inst) =>
            if IntSet.member (seen, #id inst) then "#<CLOS-INSTANCE #cycle#>"
            else
              let
                val seen' = IntSet.add (seen, #id inst)
                val w = !(#wrapper inst)
              in
                "#<" ^ show (seen', #className w) ^ ">"
              end
        | VOpaque (InterpClosPic4 p) => "#<PIC4 " ^ Int.toString (#id p) ^ ">"
        | VOpaque (InterpRandomState _) => "#<RANDOM-STATE>"
        | VOpaque ex => "#<OPAQUE " ^ General.exnName ex ^ ">"
    in
      show (IntSet.empty, v)
    end

  val opaqueEqHookRef : (exn * exn -> bool) option ref = ref NONE

  fun setOpaqueEqHook (predOpt : (exn * exn -> bool) option) : unit =
    opaqueEqHookRef := predOpt

  fun isEq (a : value, b : value) : bool =
    case (a, b) of
      (VNil, VNil) => true
    | (VT, VT) => true
    | (VSym s1, VSym s2) => #id s1 = #id s2
    | (VStr (a1, _), VStr (a2, _)) => a1 = a2
    | (VCons c1, VCons c2) => #id c1 = #id c2
    | (VVec v1, VVec v2) => #id v1 = #id v2
    | (VBitVec b1, VBitVec b2) => #id b1 = #id b2
    | (VArray a1, VArray a2) => #id a1 = #id a2
    | (VHashTab h1, VHashTab h2) => #id h1 = #id h2
    | (VFun (FClosure c1), VFun (FClosure c2)) => #uid c1 = #uid c2
    | (VFun (FPrim p1), VFun (FPrim p2)) => p1 = p2
    | (VOpaque (ExInterpStream s1), VOpaque (ExInterpStream s2)) =>
        let val IStream r1 = s1 val IStream r2 = s2 in #id r1 = #id r2 end
    | (VOpaque (ExInterpPkg p1), VOpaque (ExInterpPkg p2)) =>
        P.packageId p1 = P.packageId p2
    | (VOpaque (ExInterpReadtable (id1, _)), VOpaque (ExInterpReadtable (id2, _))) =>
        id1 = id2
    | (VOpaque (InterpClosWrapper w1), VOpaque (InterpClosWrapper w2)) => #id w1 = #id w2
    | (VOpaque (InterpClosInstance c1), VOpaque (InterpClosInstance c2)) => #id c1 = #id c2
    | (VOpaque (InterpClosPic4 p1), VOpaque (InterpClosPic4 p2)) => #id p1 = #id p2
    | (VOpaque (InterpRandomState r1), VOpaque (InterpRandomState r2)) => r1 = r2
    | (VOpaque e1, VOpaque e2) =>
        (case !opaqueEqHookRef of
           SOME pred => pred (e1, e2)
         | NONE => false)
    | _ => false

  fun realSameBits (x : real, y : real) : bool =
    if Real.isNan x andalso Real.isNan y then true
    else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then Real.signBit x = Real.signBit y
    else Real.== (x, y)

  fun realValEql (RInt a, RInt b) = a = b
    | realValEql (RRat a, RRat b) = a = b
    | realValEql (RSFlo a, RSFlo b) = realSameBits (a, b)
    | realValEql (RDFlo a, RDFlo b) = realSameBits (a, b)
    | realValEql _ = false

  fun isEql (a : value, b : value) : bool =
    if isEq (a, b) then true
    else
      case (a, b) of
        (VChar x, VChar y) => x = y
      | (VFix x, VFix y) => x = y
      | (VRat x, VRat y) => x = y
      | (VSFloat x, VSFloat y) => realSameBits (x, y)
      | (VDFloat x, VDFloat y) => realSameBits (x, y)
      | (VComp (r1, i1), VComp (r2, i2)) => realValEql (r1, r2) andalso realValEql (i1, i2)
      | _ => false

  fun valueEq (a : value, b : value) : bool =
    let
      val visited : (int * int) list ref = ref []
      fun seenPair (id1, id2) =
        List.exists (fn (x, y) => x = id1 andalso y = id2) (!visited)
      fun eq (x : value, y : value) : bool =
        if isEql (x, y) then true
        else
          case (interpCharArrayOpt x, interpCharArrayOpt y) of
            (SOME a1, SOME a2) =>
              Array.length a1 = Array.length a2 andalso
              let
                val n = Array.length a1
                fun lp i = i >= n orelse (Array.sub (a1, i) = Array.sub (a2, i) andalso lp (i + 1))
              in
                lp 0
              end
          | (SOME _, NONE) => false
          | (NONE, SOME _) => false
          | (NONE, NONE) =>
              case (interpBitArrayOpt x, interpBitArrayOpt y) of
                (SOME x1, SOME x2) =>
                  let val n = Array.length x1 in
                    n = Array.length x2 andalso
                    let fun lp i = i >= n orelse (Array.sub (x1, i) = Array.sub (x2, i) andalso lp (i + 1)) in
                      lp 0
                    end
                  end
              | (SOME _, NONE) => false
              | (NONE, SOME _) => false
              | (NONE, NONE) =>
                  (case (x, y) of
                     (VCons c1, VCons c2) =>
                  let val k = (#id c1, #id c2) in
                    if seenPair k then true
                    else (
                      visited := k :: !visited;
                      eq (!(#car c1), !(#car c2)) andalso eq (!(#cdr c1), !(#cdr c2))
                    )
                  end
              | (VPath a, VPath b) => pnParseKey a = pnParseKey b
              | (VPath a, v as VVec _) =>
                  (case pnVecKey v of SOME k => pnParseKey a = k | NONE => false)
              | (v as VVec _, VPath b) =>
                  (case pnVecKey v of SOME k => k = pnParseKey b | NONE => false)
              | (v1 as VVec _, v2 as VVec _) =>
                  (case (pnVecKey v1, pnVecKey v2) of
                     (SOME k1, SOME k2) => k1 = k2
                   | _ => false)
              | _ => false)
    in
      eq (a, b)
    end

  fun realValEqualp (rv : real_val) : real_val = rv

  fun numEqualp (a : value, b : value) : bool =
    case (a, b) of
      (VFix x, VFix y) => x = y
    | (VRat x, VRat y) => x = y
    | (VFix x, VRat y) => Rational.fromIntInf x = y
    | (VRat x, VFix y) => x = Rational.fromIntInf y
    | (VSFloat x, VSFloat y) => Real.== (x, y)
    | (VDFloat x, VDFloat y) => Real.== (x, y)
    | (VSFloat x, VDFloat y) => Real.== (x, y)
    | (VDFloat x, VSFloat y) => Real.== (x, y)
    | (VFix x, VSFloat y) => Real.== (Real.fromLargeInt x, y)
    | (VSFloat x, VFix y) => Real.== (x, Real.fromLargeInt y)
    | (VFix x, VDFloat y) => Real.== (Real.fromLargeInt x, y)
    | (VDFloat x, VFix y) => Real.== (x, Real.fromLargeInt y)
    | (VRat x, VSFloat y) => Real.== (Rational.toReal x, y)
    | (VSFloat x, VRat y) => Real.== (x, Rational.toReal y)
    | (VRat x, VDFloat y) => Real.== (Rational.toReal x, y)
    | (VDFloat x, VRat y) => Real.== (x, Rational.toReal y)
    | _ => false

  fun isEqualp (a : value, b : value) : bool =
    if isEql (a, b) orelse numEqualp (a, b) then true
    else
      case (interpCharArrayOpt a, interpCharArrayOpt b) of
        (SOME a1, SOME a2) =>
          Array.length a1 = Array.length a2 andalso
          let
            val n = Array.length a1
            fun lp i =
              i >= n orelse
              (CaseFold.foldCodePoint (Array.sub (a1, i)) = CaseFold.foldCodePoint (Array.sub (a2, i)) andalso lp (i + 1))
          in
            lp 0
          end
      | _ =>
          case (interpBitArrayOpt a, interpBitArrayOpt b) of
            (SOME x1, SOME x2) =>
              let val n = Array.length x1 in
                n = Array.length x2 andalso
                let fun lp i = i >= n orelse (Array.sub (x1, i) = Array.sub (x2, i) andalso lp (i + 1)) in
                  lp 0
                end
              end
          | _ =>
              (case (a, b) of
                 (VChar x, VChar y) => CaseFold.foldCodePoint x = CaseFold.foldCodePoint y
               | (VCons c1, VCons c2) =>
                   isEqualp (!(#car c1), !(#car c2)) andalso isEqualp (!(#cdr c1), !(#cdr c2))
               | (VVec v1, VVec v2) =>
                   let val e1 = #elems v1 val e2 = #elems v2 val n = Array.length e1 in
                     n = Array.length e2 andalso
                     let fun lp i = i >= n orelse (isEqualp (Array.sub (e1, i), Array.sub (e2, i)) andalso lp (i + 1)) in
                       lp 0
                     end
                   end
               | (VPath a, VPath b) => pnParseKey a = pnParseKey b
               | (VPath a, v as VVec _) =>
                   (case pnVecKey v of SOME k => pnParseKey a = k | NONE => false)
               | (v as VVec _, VPath b) =>
                   (case pnVecKey v of SOME k => k = pnParseKey b | NONE => false)
               | _ => false)

  local
    val hashMask : word = 0wx3FFFFFFF
    fun mixW (h : word, x : word) : word =
      Word.andb (h * 0w131 + Word.andb (x, hashMask), hashMask)
    fun hashIntInf (z : IntInf.int) : word =
      let val m = IntInf.mod (IntInf.abs z, IntInf.fromInt 268435456) in
        Word.fromInt (IntInf.toInt m)
      end
    fun hashStrFold (s : string, foldCase : bool) : word =
      let
        val n = Int.min (String.size s, 32)
        fun lp (i, acc) =
          if i >= n then acc
          else
            let
              val c = Char.ord (String.sub (s, i))
              val c' = if foldCase andalso c >= 97 andalso c <= 122 then c - 32 else c
            in
              lp (i + 1, mixW (acc, Word.fromInt c'))
            end
      in
        lp (0, mixW (0w5381, Word.fromInt (String.size s)))
      end
    fun hashCpArr (arr : int array, foldCase : bool) : word =
      let
        val len = Array.length arr
        val n = Int.min (len, 32)
        fun lp (i, acc) =
          if i >= n then acc
          else
            let
              val cp = Array.sub (arr, i)
              val cp' = if foldCase then CaseFold.foldCodePoint cp else cp
            in
              lp (i + 1, mixW (acc, Word.fromInt cp'))
            end
      in
        lp (0, mixW (0w5381, Word.fromInt len))
      end
    fun realEqualpHash (r : real) : word =
      if Real.isFinite r then
        let val ar = Real.abs r in
          if ar <= 1.0e9 then (Word.fromInt (Real.round (ar * 256.0)) handle Overflow => 0w47)
          else (Word.fromInt (Real.trunc ar) handle Overflow => 0w47)
        end
      else 0w47
  in
    fun htHash (test : string, v : value) : word =
      case test of
        "eq" =>
          (case v of
             VNil => 0w0
           | VT => 0w1
           | VFix z => hashIntInf z
           | VChar cp => Word.fromInt (1009 + cp)
           | VSym {id, ...} => Word.fromInt id
           | VCons {id, ...} => Word.fromInt id
           | VVec {id, ...} => Word.fromInt id
           | VBitVec {id, ...} => Word.fromInt id
           | VArray {id, ...} => Word.fromInt id
           | VHashTab {id, ...} => Word.fromInt id
           | VFun (FClosure {uid, ...}) => Word.fromInt uid
           | VFun (FPrim s) => hashStrFold (s, false)
           | VOpaque (InterpClosInstance c) => Word.fromInt (#id c)
           | VOpaque (InterpClosWrapper w) => Word.fromInt (#id w)
           | VOpaque (ExInterpPkg p) => Word.fromInt (P.packageId p)
           | _ => 0w31)
      | "eql" =>
          (case v of
             VRat q => mixW (hashIntInf (Rational.num q), hashIntInf (Rational.den q))
           | VSFloat r => if Real.isFinite r then (Word.fromInt (Real.trunc r) handle Overflow => 0w41) else 0w43
           | VDFloat r => if Real.isFinite r then (Word.fromInt (Real.trunc r) handle Overflow => 0w41) else 0w43
           | VComp (re, im) =>
               let
                 fun hr (RInt z) = hashIntInf z
                   | hr (RRat q) = mixW (hashIntInf (Rational.num q), hashIntInf (Rational.den q))
                   | hr (RSFlo r) = if Real.isFinite r then (Word.fromInt (Real.trunc r) handle Overflow => 0w41) else 0w43
                   | hr (RDFlo r) = if Real.isFinite r then (Word.fromInt (Real.trunc r) handle Overflow => 0w41) else 0w43
               in
                 mixW (hr re, hr im)
               end
           | _ => htHash ("eq", v))
      | "equal" =>
          let
            fun eqHash (d : int, x : value) : word =
              if d > 8 then 0w19
              else
                case interpCharArrayOpt x of
                  SOME arr => hashCpArr (arr, false)
                | NONE =>
                    case interpBitArrayOpt x of
                      SOME bits =>
                        let
                          val len = Array.length bits
                          val n = Int.min (len, 32)
                          fun lp (i, acc) =
                            if i >= n then acc
                            else lp (i + 1, mixW (acc, if Array.sub (bits, i) then 0w1 else 0w0))
                        in
                          lp (0, mixW (0w7919, Word.fromInt len))
                        end
                    | NONE =>
                        (case x of
                           VCons {car, cdr, ...} => mixW (eqHash (d + 1, !car), eqHash (d + 1, !cdr))
                         | VPath s => hashStrFold (s, false)
                         | VSym {name, ...} => hashStrFold (name, false)
                         | _ => htHash ("eql", x))
          in
            eqHash (0, v)
          end
      | _ => (* equalp *)
          let
            fun epHash (d : int, x : value) : word =
              if d > 6 then 0w29
              else
                case interpCharArrayOpt x of
                  SOME arr => hashCpArr (arr, true)
                | NONE =>
                    (case interpBitArrayOpt x of
                       SOME bits =>
                         let
                           val len = Array.length bits
                           val n = Int.min (len, 16)
                           fun lp (i, acc) =
                             if i >= n then acc
                             else lp (i + 1, mixW (acc, if Array.sub (bits, i) then 0w1 else 0w0))
                         in
                           lp (0, mixW (0w7919, Word.fromInt len))
                         end
                     | NONE =>
                         (case x of
                            VChar cp => Word.fromInt (1009 + CaseFold.foldCodePoint cp)
                          | VFix z =>
                              let val az = IntInf.abs z in
                                if az <= 1000000000 then Word.fromInt (IntInf.toInt az * 256)
                                else hashIntInf az
                              end
                          | VRat q => realEqualpHash (Rational.toReal q)
                          | VSFloat r => realEqualpHash r
                          | VDFloat r => realEqualpHash r
                          | VCons {car, cdr, ...} => mixW (epHash (d + 1, !car), epHash (d + 1, !cdr))
                          | VVec {elems, ...} =>
                              let
                                val len = Array.length elems
                                val n = Int.min (len, 16)
                                fun lp (i, acc) =
                                  if i >= n then acc
                                  else lp (i + 1, mixW (acc, epHash (d + 1, Array.sub (elems, i))))
                              in
                                lp (0, mixW (0w8111, Word.fromInt len))
                              end
                          | VPath s => hashStrFold (s, false)
                          | VSym {name, ...} => hashStrFold (name, false)
                          | _ => htHash ("eql", x)))
          in
            epHash (0, v)
          end

    fun htMatch (test : string, a : value, b : value) : bool =
      case test of
        "eq" => isEq (a, b)
      | "eql" => isEql (a, b)
      | "equal" => valueEq (a, b)
      | _ => isEqualp (a, b)

    fun htBucketIdx (test : string, key : value, cap : int) : int =
      Word.toInt (Word.mod (Word.andb (htHash (test, key), hashMask), Word.fromInt cap))

    fun ensureNativeHt (vm : vm, id : int, test : string, entries : (value * value) list ref) : native_ht =
      let val nhts = #nativeHts (unVM vm) in
        case IntMap.find (!nhts, id) of
          SOME ht => ht
        | NONE =>
            let
              val xs = !entries
              val cap = Int.max (16, List.length xs * 2)
              val bArr = Array.array (cap, [])
              val cnt = ref 0
              val () =
                List.app (fn pair as (k, _) =>
                  let val idx = htBucketIdx (test, k, cap) in
                    Array.update (bArr, idx, pair :: Array.sub (bArr, idx));
                    cnt := !cnt + 1
                  end) xs
              val ht : native_ht = {
                test = test,
                cap = ref cap,
                count = cnt,
                rehashSize = VDFloat 1.5,
                rehashThreshold = VDFloat 0.75,
                rehashThreshReal = 0.75,
                buckets = ref bArr
              }
            in
              nhts := IntMap.insert (!nhts, id, ht);
              ht
            end
      end

    fun htRehash (ht : native_ht) : unit =
      let
        val oldCap = !(#cap ht)
        val newCap =
          case #rehashSize ht of
            VFix z => oldCap + (IntInf.toInt z handle Overflow => oldCap)
          | VSFloat r => Int.max (oldCap + 8, Real.ceil (Real.fromInt oldCap * r))
          | VDFloat r => Int.max (oldCap + 8, Real.ceil (Real.fromInt oldCap * r))
          | VRat q => Int.max (oldCap + 8, Real.ceil (Real.fromInt oldCap * Rational.toReal q))
          | _ => oldCap * 2
        val newCap' = Int.max (oldCap + 1, newCap)
        val oldBuckets = !(#buckets ht)
        val newBuckets = Array.array (newCap', [])
        val test = #test ht
        fun reinsert i =
          if i >= oldCap then ()
          else (
            List.app (fn pair as (k, _) =>
              let val idx = htBucketIdx (test, k, newCap') in
                Array.update (newBuckets, idx, pair :: Array.sub (newBuckets, idx))
              end) (Array.sub (oldBuckets, i));
            reinsert (i + 1)
          )
      in
        reinsert 0;
        #cap ht := newCap';
        #buckets ht := newBuckets
      end
  end

  fun makeCond (condType : C.sym_ref, msg : string, slots : (string * value) list) : value =
    VCondition {condType = normalizeSymRef condType, message = msg, slots = slots}

  fun builtinSubtype (sub : C.sym_ref, sup : C.sym_ref) : bool =
    let
      val sub' = normalizeSymRef sub
      val sup' = normalizeSymRef sup
      val sName = #name sub'
      val tName = #name sup'
    in
      if C.symRefEq (sub', sup') then true
      else if tName = "T" orelse tName = "CONDITION" then true
      else if tName = "SERIOUS-CONDITION" then
        sName = "SERIOUS-CONDITION" orelse sName = "STORAGE-CONDITION"
        orelse builtinSubtype (sub', clSym "ERROR")
      else if tName = "ERROR" then
        List.exists (fn nm => sName = nm) [
          "ERROR", "CONTROL-ERROR", "PROGRAM-ERROR", "TYPE-ERROR",
          "CELL-ERROR", "UNBOUND-VARIABLE", "UNDEFINED-FUNCTION", "UNBOUND-SLOT",
          "ARITHMETIC-ERROR", "DIVISION-BY-ZERO", "FLOATING-POINT-OVERFLOW",
          "FLOATING-POINT-UNDERFLOW", "FLOATING-POINT-INEXACT", "FLOATING-POINT-INVALID-OPERATION",
          "SIMPLE-ERROR", "SIMPLE-TYPE-ERROR", "FILE-ERROR", "STREAM-ERROR",
          "END-OF-FILE", "PACKAGE-ERROR", "PARSE-ERROR", "READER-ERROR",
          "PRINT-NOT-READABLE"
        ]
      else if tName = "CELL-ERROR" then
        sName = "CELL-ERROR" orelse sName = "UNBOUND-VARIABLE"
        orelse sName = "UNDEFINED-FUNCTION" orelse sName = "UNBOUND-SLOT"
      else if tName = "ARITHMETIC-ERROR" then
        sName = "ARITHMETIC-ERROR" orelse sName = "DIVISION-BY-ZERO"
        orelse sName = "FLOATING-POINT-OVERFLOW" orelse sName = "FLOATING-POINT-UNDERFLOW"
        orelse sName = "FLOATING-POINT-INEXACT" orelse sName = "FLOATING-POINT-INVALID-OPERATION"
      else if tName = "STREAM-ERROR" then
        sName = "STREAM-ERROR" orelse sName = "END-OF-FILE" orelse sName = "READER-ERROR"
      else if tName = "PARSE-ERROR" then
        sName = "PARSE-ERROR" orelse sName = "READER-ERROR"
      else if tName = "WARNING" then
        sName = "WARNING" orelse sName = "STYLE-WARNING" orelse sName = "SIMPLE-WARNING"
      else if tName = "SIMPLE-CONDITION" then
        sName = "SIMPLE-CONDITION" orelse sName = "SIMPLE-ERROR"
        orelse sName = "SIMPLE-WARNING" orelse sName = "SIMPLE-TYPE-ERROR"
      else false
    end

  fun condMatchesType (vm : vm, applyFn : value * value list * C.span -> value list, condVal : value, targetType : C.sym_ref) : bool =
    case !(#condSubtypeHook (unVM vm)) of
      SOME pred => pred (condVal, targetType)
    | NONE =>
        (case !(#condSubtypeFn (unVM vm)) of
           SOME sf =>
             (case applyFn (sf, [condVal, internSym (vm, targetType)], C.noSpan) of
                VNil :: _ => false
              | [] => false
              | _ => true)
         | NONE =>
             (case condVal of
                VCondition {condType, ...} => builtinSubtype (condType, targetType)
              | _ => #name (normalizeSymRef targetType) = "T"))

  (* ---- Constant datum materialization (including cyclic CGraph) ---- *)

  fun constToRealVal (d : C.const_datum) : real_val =
    case d of
      C.CFix z => RInt z
    | C.CRat (p, q) =>
        let val r = Rational.make (p, q) in
          if Rational.isInt r then RInt (Rational.num r) else RRat r
        end
    | C.CSFloat r => RSFlo (roundF32 r)
    | C.CDFloat r => RDFlo r
    | _ => RInt 0

  fun makeRatVal (p : IntInf.int, q : IntInf.int) : value =
    let val r = Rational.make (p, q) in
      if Rational.isInt r then VFix (Rational.num r) else VRat r
    end

  fun realValToValue (RInt z : real_val) : value = VFix z
    | realValToValue (RRat r) = VRat r
    | realValToValue (RSFlo r) = VSFloat r
    | realValToValue (RDFlo r) = VDFloat r

  fun realValToDouble (RInt z) = Rational.toReal (Rational.fromIntInf z)
    | realValToDouble (RRat r) = Rational.toReal r
    | realValToDouble (RSFlo r) = r
    | realValToDouble (RDFlo r) = r

  fun makeComplexVal (re : real_val, im : real_val) : value =
    case (re, im) of
      (RInt _, RInt 0) => realValToValue re
    | (RRat _, RInt 0) => realValToValue re
    | (RDFlo r, _) => VComp (RDFlo r, RDFlo (realValToDouble im))
    | (_, RDFlo i) => VComp (RDFlo (realValToDouble re), RDFlo i)
    | (RSFlo r, _) => VComp (RSFlo r, RSFlo (roundF32 (realValToDouble im)))
    | (_, RSFlo i) => VComp (RSFlo (roundF32 (realValToDouble re)), RSFlo i)
    | _ => VComp (re, im)

  (* ---- Interpreter stream runtime (all 7 ANSI stream classes) ---- *)

  fun iStreamVal (s : istream) : value = VOpaque (ExInterpStream s)

  fun iFail (errFn : string * string * (string * value) list -> exn, ty, msg, slots) =
    raise (errFn (ty, msg, slots))

  fun iResolveStdCell (vm : vm, sr : C.sym_ref, fallback : istream) : istream =
    case getSpecial (vm, sr) of
      SOME (VOpaque (ExInterpStream s)) => s
    | _ => fallback

  fun iCurStdIn vm = iResolveStdCell (vm, clSym "*STANDARD-INPUT*", stdInIStream)
  fun iCurStdOut vm = iResolveStdCell (vm, clSym "*STANDARD-OUTPUT*", stdOutIStream)
  fun iCurErrOut vm = iResolveStdCell (vm, clSym "*ERROR-OUTPUT*", stdErrIStream)
  fun iCurTraceOut vm = iResolveStdCell (vm, clSym "*TRACE-OUTPUT*", stdOutIStream)
  fun iCurTermIo vm = iResolveStdCell (vm, clSym "*TERMINAL-IO*", defaultTermIoIStream)
  fun iCurDebugIo vm = iResolveStdCell (vm, clSym "*DEBUG-IO*", defaultTermIoIStream)
  fun iCurQueryIo vm = iResolveStdCell (vm, clSym "*QUERY-IO*", defaultTermIoIStream)

  fun iDerefSyn (errFn, s as IStream r : istream) : istream =
    case #backing r of
      ISynonym cell =>
        (case !(#value cell) of
           SOME (VOpaque (ExInterpStream inner)) => iDerefSyn (errFn, inner)
         | _ => iFail (errFn, "STREAM-ERROR", "SYNONYM-STREAM symbol does not hold a stream", [("STREAM", iStreamVal s)]))
    | _ => s

  fun iStreamPathOpt (v : value) : string option =
    let
      fun pathOf (IStream r) =
        case #backing r of
          IFile f => SOME (#path f)
        | ISynonym cell =>
            (case !(#value cell) of
               SOME (VOpaque (ExInterpStream inner)) => pathOf inner
             | _ => NONE)
        | _ => NONE
    in
      case v of
        VOpaque (ExInterpStream s) => pathOf s
      | _ => NONE
    end

  fun iCheckOpen (errFn, s as IStream r : istream) : unit =
    if !(#closed r) then iFail (errFn, "STREAM-ERROR", "Stream is closed", [("STREAM", iStreamVal s)])
    else ()

  fun iInputP (errFn, s as IStream r : istream) : bool =
    case #backing r of
      ISynonym _ => iInputP (errFn, iDerefSyn (errFn, s))
    | IBroadcast _ => false
    | IConcatenated _ => true
    | ITwoWay _ => true
    | IEcho _ => true
    | _ => (#dir r = ISIn orelse #dir r = ISInOut)

  fun iOutputP (errFn, s as IStream r : istream) : bool =
    case #backing r of
      ISynonym _ => iOutputP (errFn, iDerefSyn (errFn, s))
    | IBroadcast _ => true
    | IConcatenated _ => false
    | ITwoWay _ => true
    | IEcho _ => true
    | _ => (#dir r = ISOut orelse #dir r = ISInOut)

  fun iOpenP (IStream r : istream) : bool = not (!(#closed r))

  fun iInteractiveP (errFn, s as IStream r : istream) : bool =
    case #backing r of
      ISynonym _ => iInteractiveP (errFn, iDerefSyn (errFn, s))
    | IStdIn => true
    | ITwoWay {input, output} => iInteractiveP (errFn, input) orelse iInteractiveP (errFn, output)
    | IEcho {input, output} => iInteractiveP (errFn, input) orelse iInteractiveP (errFn, output)
    | _ => false

  fun iElemType (vm : vm, errFn, s as IStream r : istream) : value =
    case #backing r of
      ISynonym _ => iElemType (vm, errFn, iDerefSyn (errFn, s))
    | IBroadcast [] => VT
    | IBroadcast xs => iElemType (vm, errFn, List.last xs)
    | IConcatenated rxs =>
        (case !rxs of [] => VNil | x :: _ => iElemType (vm, errFn, x))
    | ITwoWay {input, ...} => iElemType (vm, errFn, input)
    | IEcho {input, ...} => iElemType (vm, errFn, input)
    | IStringOut {elemType, ...} => elemType
    | IFile f =>
        if #elemCharP f then internSym (vm, clSym "CHARACTER")
        else
          let val head = internSym (vm, clSym (if #signedP f then "SIGNED-BYTE" else "UNSIGNED-BYTE")) in
            valuesToList [head, VFix (IntInf.fromInt (#elemBits f))]
          end
    | _ => internSym (vm, clSym "CHARACTER")

  fun iExtFmt (vm : vm, errFn, s as IStream r : istream) : value =
    case #backing r of
      ISynonym _ => iExtFmt (vm, errFn, iDerefSyn (errFn, s))
    | IBroadcast [] => internSym (vm, kwSym "DEFAULT")
    | IBroadcast xs => iExtFmt (vm, errFn, List.last xs)
    | IConcatenated rxs =>
        (case !rxs of [] => internSym (vm, kwSym "DEFAULT") | x :: _ => iExtFmt (vm, errFn, x))
    | ITwoWay {input, ...} => iExtFmt (vm, errFn, input)
    | IEcho {input, ...} => iExtFmt (vm, errFn, input)
    | IFile f => internSym (vm, kwSym (#externalFormat f))
    | _ => internSym (vm, kwSym "DEFAULT")

  val iDefaultFilePerm =
    Posix.FileSys.S.flags [
      Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr,
      Posix.FileSys.S.irgrp, Posix.FileSys.S.iwgrp,
      Posix.FileSys.S.iroth, Posix.FileSys.S.iwoth
    ]

  fun iOpenFile (errFn, path : string, dir : istream_dir, elemBits : int, signedP : bool, elemCharP : bool,
                 ifExists : string, ifDoesNotExist : string, extFmt : string) : istream option =
    let
      val exists = OS.FileSys.access (path, []) handle OS.SysErr _ => false
      val isDir = if exists then (OS.FileSys.isDir path handle OS.SysErr _ => false) else false
      val effDne =
        if ifDoesNotExist <> "DEFAULT" then ifDoesNotExist
        else
          case dir of
            ISIn => "ERROR"
          | ISProbe => "NIL"
          | _ => if ifExists = "OVERWRITE" orelse ifExists = "APPEND" then "ERROR" else "CREATE"
      val effEx = if ifExists = "DEFAULT" then "NEW-VERSION" else ifExists
      fun mkFile (fdOpt, delAbort, bak, closedInit) =
        let
          val strm as IStream r = makeIStream (dir, IFile {
            path = path, fd = ref fdOpt, elemBits = if elemCharP then 0 else elemBits,
            signedP = signedP, elemCharP = elemCharP, externalFormat = extFmt,
            deleteOnAbort = delAbort, backupPath = bak,
            inBuf = ref (Word8Vector.fromList []), inPos = ref 0
          })
          val () = #closed r := closedInit
        in
          SOME strm
        end
      fun fileFail msg = iFail (errFn, "FILE-ERROR", msg, [("PATHNAME", VPath path)])
    in
      case dir of
        ISProbe =>
          if not exists then
            case effDne of
              "NIL" => NONE
            | "CREATE" =>
                let
                  val fd = Posix.FileSys.createf (path, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [], iDefaultFilePerm)
                    handle OS.SysErr (msg, _) => fileFail ("Cannot create file " ^ path ^ ": " ^ msg)
                in
                  (Posix.IO.close fd handle OS.SysErr _ => ());
                  mkFile (NONE, false, NONE, true)
                end
            | _ => fileFail ("File does not exist: " ^ path)
          else mkFile (NONE, false, NONE, true)
      | ISIn =>
          if not exists then
            case effDne of
              "NIL" => NONE
            | "CREATE" =>
                let
                  val fdW = Posix.FileSys.createf (path, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [], iDefaultFilePerm)
                    handle OS.SysErr (msg, _) => fileFail ("Cannot create file " ^ path ^ ": " ^ msg)
                  val () = Posix.IO.close fdW handle OS.SysErr _ => ()
                  val fd = Posix.FileSys.openf (path, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
                    handle OS.SysErr (msg, _) => fileFail ("Cannot open input " ^ path ^ ": " ^ msg)
                in
                  mkFile (SOME fd, true, NONE, false)
                end
            | _ => fileFail ("File does not exist: " ^ path)
          else if isDir then fileFail ("Cannot open directory for input: " ^ path)
          else
            let
              val fd = Posix.FileSys.openf (path, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
                handle OS.SysErr (msg, _) => fileFail ("Cannot open input " ^ path ^ ": " ^ msg)
            in
              mkFile (SOME fd, false, NONE, false)
            end
      | _ =>
          let
            val mode = case dir of ISInOut => Posix.FileSys.O_RDWR | _ => Posix.FileSys.O_WRONLY
          in
            if isDir then fileFail ("Cannot open directory for output: " ^ path)
            else if exists then
              case effEx of
                "ERROR" => fileFail ("File already exists: " ^ path)
              | "NIL" => NONE
              | "OVERWRITE" =>
                  let val fd = Posix.FileSys.openf (path, mode, Posix.FileSys.O.flags [])
                        handle OS.SysErr (msg, _) => fileFail ("Cannot open file " ^ path ^ ": " ^ msg)
                  in mkFile (SOME fd, false, NONE, false) end
              | "APPEND" =>
                  let
                    val fd = Posix.FileSys.openf (path, mode, Posix.FileSys.O.flags [])
                      handle OS.SysErr (msg, _) => fileFail ("Cannot open file " ^ path ^ ": " ^ msg)
                    val _ = Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_END) handle OS.SysErr _ => Position.fromInt 0
                  in mkFile (SOME fd, false, NONE, false) end
              | "RENAME" =>
                  let
                    val bak = path ^ ".bak"
                    val () = (OS.FileSys.remove bak handle OS.SysErr _ => ())
                    val () = OS.FileSys.rename {old = path, new = bak}
                      handle OS.SysErr (msg, _) => fileFail ("Cannot rename file " ^ path ^ ": " ^ msg)
                    val fd = Posix.FileSys.createf (path, mode, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], iDefaultFilePerm)
                      handle OS.SysErr (msg, _) => fileFail ("Cannot create file " ^ path ^ ": " ^ msg)
                  in mkFile (SOME fd, true, SOME bak, false) end
              | "RENAME-AND-DELETE" =>
                  let
                    val bak = path ^ ".tmp-del-bak"
                    val () = (OS.FileSys.remove bak handle OS.SysErr _ => ())
                    val () = OS.FileSys.rename {old = path, new = bak}
                      handle OS.SysErr (msg, _) => fileFail ("Cannot rename file " ^ path ^ ": " ^ msg)
                    val fd = Posix.FileSys.createf (path, mode, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], iDefaultFilePerm)
                      handle OS.SysErr (msg, _) => fileFail ("Cannot create file " ^ path ^ ": " ^ msg)
                    val () = (OS.FileSys.remove bak handle OS.SysErr _ => ())
                  in mkFile (SOME fd, true, NONE, false) end
              | _ =>
                  let val fd = Posix.FileSys.createf (path, mode, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], iDefaultFilePerm)
                        handle OS.SysErr (msg, _) => fileFail ("Cannot supersede file " ^ path ^ ": " ^ msg)
                  in mkFile (SOME fd, false, NONE, false) end
            else
              case effDne of
                "NIL" => NONE
              | "CREATE" =>
                  let val fd = Posix.FileSys.createf (path, mode, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], iDefaultFilePerm)
                        handle OS.SysErr (msg, _) => fileFail ("Cannot create file " ^ path ^ ": " ^ msg)
                  in mkFile (SOME fd, true, NONE, false) end
              | _ => fileFail ("File does not exist: " ^ path)
          end
    end

  fun iClose (IStream r : istream, abortP : bool) : bool =
    let
      val wasOpen = not (!(#closed r))
    in
      #closed r := true;
      (case #backing r of
         IFile f =>
           (case !(#fd f) of
              SOME fd =>
                ((Posix.IO.close fd handle OS.SysErr _ => ());
                 #fd f := NONE;
                 if abortP then (
                   (if #deleteOnAbort f then (OS.FileSys.remove (#path f) handle OS.SysErr _ => ()) else ());
                   (case #backupPath f of
                      SOME bp => (OS.FileSys.rename {old = bp, new = #path f} handle OS.SysErr _ => ())
                    | NONE => ())
                 ) else ())
            | NONE => ())
       | _ => ());
      wasOpen
    end

  fun iSyncInBuf (inBuf, inPos, fd) : unit =
    let
      val rem = Word8Vector.length (!inBuf) - (!inPos)
    in
      if rem > 0 then (ignore (Posix.IO.lseek (fd, Position.fromInt (~rem), Posix.IO.SEEK_CUR)) handle OS.SysErr _ => ()) else ();
      inBuf := Word8Vector.fromList [];
      inPos := 0
    end

  fun iReadByteFd (errFn, inBuf, inPos, fd, strm) : Word8.word option =
    let val pos = !inPos val buf = !inBuf in
      if pos < Word8Vector.length buf then (inPos := pos + 1; SOME (Word8Vector.sub (buf, pos)))
      else
        let val vec = Posix.IO.readVec (fd, 4096) handle OS.SysErr (m, _) => iFail (errFn, "STREAM-ERROR", "Read error: " ^ m, [("STREAM", iStreamVal strm)]) in
          if Word8Vector.length vec = 0 then NONE
          else (inBuf := vec; inPos := 1; SOME (Word8Vector.sub (vec, 0)))
        end
    end

  fun iWriteAllFd (errFn, fd, v : Word8Vector.vector, strm) : unit =
    let
      val total = Word8Vector.length v
      fun lp off =
        if off >= total then ()
        else
          let val n = Posix.IO.writeVec (fd, Word8VectorSlice.slice (v, off, NONE))
                handle OS.SysErr (m, _) => iFail (errFn, "STREAM-ERROR", "Write error: " ^ m, [("STREAM", iStreamVal strm)])
          in if n <= 0 then iFail (errFn, "STREAM-ERROR", "Short write error", [("STREAM", iStreamVal strm)]) else lp (off + n) end
    in lp 0 end

  fun iUnreadBytesFd (inBuf, inPos, bs : Word8.word list) : unit =
    case bs of
      [] => ()
    | _ =>
        let
          val cur = !inBuf
          val pos = !inPos
          val rem =
            if pos >= Word8Vector.length cur then Word8Vector.fromList []
            else Word8VectorSlice.vector (Word8VectorSlice.slice (cur, pos, NONE))
        in
          inBuf := Word8Vector.concat [Word8Vector.fromList bs, rem];
          inPos := 0
        end

  fun iReadCharFd (errFn, extFmt, inBuf, inPos, fd, strm) : int option =
    case iReadByteFd (errFn, inBuf, inPos, fd, strm) of
      NONE => NONE
    | SOME b0 =>
        if extFmt = "LATIN-1" orelse extFmt = "ISO-8859-1" then SOME (Word8.toInt b0)
        else
          let val i0 = Word8.toInt b0 in
            if i0 < 128 then SOME i0
            else
              case Utf8.leadWidth i0 of
                NONE => SOME Utf8.replacement
              | SOME w =>
                  let
                    fun readRest (k, acc) =
                      if k <= 0 then List.rev acc
                      else
                        case iReadByteFd (errFn, inBuf, inPos, fd, strm) of
                          NONE => List.rev acc
                        | SOME b => readRest (k - 1, b :: acc)
                    val bs = b0 :: readRest (w - 1, [])
                    val s = Byte.bytesToString (Word8Vector.fromList bs)
                  in
                    case Utf8.decode (s, 0) of
                      SOME (cp, _) => SOME cp
                    | NONE =>
                        let
                          val (_, consumed) = Utf8.next (s, 0)
                          val extra =
                            if consumed < List.length bs then List.drop (bs, consumed)
                            else []
                        in
                          iUnreadBytesFd (inBuf, inPos, extra);
                          SOME Utf8.replacement
                        end
                  end
          end

  fun iBpe f = if #elemCharP f then 1 else Int.max (1, (#elemBits f + 7) div 8)

  fun iIsWs cp = cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 13 orelse cp = 12

  fun iReadChar (errFn, s as IStream r : istream) : int option =
    let val () = iCheckOpen (errFn, s) in
      case #backing r of
        ISynonym _ => iReadChar (errFn, iDerefSyn (errFn, s))
      | ITwoWay {input, ...} => iReadChar (errFn, input)
      | IEcho {input, output} =>
          (case !(#echoBuf r) of
             (cp, shouldEcho) :: rest =>
               (#echoBuf r := rest;
                if shouldEcho then iWriteChar (errFn, cp, output) else ();
                SOME cp)
           | [] =>
               (case iReadChar (errFn, input) of
                  NONE => NONE
                | SOME cp => (iWriteChar (errFn, cp, output); SOME cp)))
      | IConcatenated rxs =>
          (case !(#unreadChars r) of
             c :: rest => (#unreadChars r := rest; SOME c)
           | [] =>
               let fun step () =
                     case !rxs of [] => NONE
                     | cur :: rest => (case iReadChar (errFn, cur) of SOME cp => SOME cp | NONE => (rxs := rest; step ()))
               in step () end)
      | _ =>
          if not (iInputP (errFn, s)) then iFail (errFn, "STREAM-ERROR", "Not an input stream", [("STREAM", iStreamVal s)])
          else
            case !(#unreadChars r) of
              c :: rest => (#unreadChars r := rest; SOME c)
            | [] =>
                case #backing r of
                  IStdIn => (case TextIO.input1 TextIO.stdIn of SOME ch => SOME (Char.ord ch) | NONE => NONE)
                | IStringIn {codes, cursor, endIdx} =>
                    let val i = !cursor in
                      if i < endIdx then (cursor := i + 1; SOME (Array.sub (codes, i))) else NONE
                    end
                | IStreamOps ops => #readChar ops ()
                | IFile f =>
                    if not (#elemCharP f) then iFail (errFn, "TYPE-ERROR", "read-char: not a character stream", [("DATUM", iStreamVal s)])
                    else
                      (case !(#fd f) of
                         SOME fd => iReadCharFd (errFn, #externalFormat f, #inBuf f, #inPos f, fd, s)
                       | NONE => iFail (errFn, "STREAM-ERROR", "Stream is closed", [("STREAM", iStreamVal s)]))
                | _ => iFail (errFn, "STREAM-ERROR", "read-char not supported on stream", [("STREAM", iStreamVal s)])
    end

  and iWriteChar (errFn, cp : int, s as IStream r : istream) : unit =
    let
      val () = iCheckOpen (errFn, s)
      fun bump () = if cp = 10 then #column r := 0 else #column r := !(#column r) + 1
    in
      case #backing r of
        ISynonym _ => iWriteChar (errFn, cp, iDerefSyn (errFn, s))
      | IBroadcast xs => List.app (fn sub => iWriteChar (errFn, cp, sub)) xs
      | ITwoWay {output, ...} => iWriteChar (errFn, cp, output)
      | IEcho {output, ...} => iWriteChar (errFn, cp, output)
      | _ =>
          if not (iOutputP (errFn, s)) then iFail (errFn, "STREAM-ERROR", "Not an output stream", [("STREAM", iStreamVal s)])
          else
            case #backing r of
              IStdOut => (TextIO.output (TextIO.stdOut, Utf8.encode cp); bump ())
            | IStdErr => (TextIO.output (TextIO.stdErr, Utf8.encode cp); bump ())
            | IStringOut {chunks, len, ...} => (chunks := [cp] :: (!chunks); len := !len + 1; bump ())
            | IFile f =>
                if not (#elemCharP f) then iFail (errFn, "TYPE-ERROR", "write-char: not a character stream", [("DATUM", iStreamVal s)])
                else
                  (case !(#fd f) of
                     SOME fd =>
                       let
                         val bytes =
                           if #externalFormat f = "LATIN-1" orelse #externalFormat f = "ISO-8859-1" then
                             if cp < 0 orelse cp > 255 then iFail (errFn, "STREAM-ERROR", "Character out of LATIN-1 range", [("STREAM", iStreamVal s)])
                             else Word8Vector.fromList [Word8.fromInt cp]
                           else Byte.stringToBytes (Utf8.encode cp)
                       in
                         iSyncInBuf (#inBuf f, #inPos f, fd);
                         iWriteAllFd (errFn, fd, bytes, s);
                         bump ()
                       end
                   | NONE => iFail (errFn, "STREAM-ERROR", "Stream is closed", [("STREAM", iStreamVal s)]))
            | _ => iFail (errFn, "STREAM-ERROR", "write-char not supported on stream", [("STREAM", iStreamVal s)])
    end

  and iWriteStr (errFn, str : string, s as IStream r : istream) : unit =
    let
      val () = iCheckOpen (errFn, s)
      fun updateCol () =
        let
          val cps = Utf8.explode str
          fun go ([], col) = col
            | go (10 :: rest, _) = go (rest, 0)
            | go (_ :: rest, col) = go (rest, col + 1)
        in
          #column r := go (cps, !(#column r))
        end
    in
      case #backing r of
        ISynonym _ => iWriteStr (errFn, str, iDerefSyn (errFn, s))
      | IBroadcast xs => List.app (fn sub => iWriteStr (errFn, str, sub)) xs
      | ITwoWay {output, ...} => iWriteStr (errFn, str, output)
      | IEcho {output, ...} => iWriteStr (errFn, str, output)
      | _ =>
          if not (iOutputP (errFn, s)) then iFail (errFn, "STREAM-ERROR", "Not an output stream", [("STREAM", iStreamVal s)])
          else
            case #backing r of
              IStdOut => (TextIO.output (TextIO.stdOut, str); updateCol ())
            | IStdErr => (TextIO.output (TextIO.stdErr, str); updateCol ())
            | IStringOut {chunks, len, ...} =>
                let val cps = Utf8.explode str in
                  chunks := cps :: (!chunks); len := !len + List.length cps; updateCol ()
                end
            | IFile f =>
                if not (#elemCharP f) then iFail (errFn, "TYPE-ERROR", "write-string: not a character stream", [("DATUM", iStreamVal s)])
                else
                  (case !(#fd f) of
                     SOME fd =>
                       let
                         val bytes =
                           if #externalFormat f = "LATIN-1" orelse #externalFormat f = "ISO-8859-1" then
                             Word8Vector.fromList (List.map (fn cp =>
                               if cp < 0 orelse cp > 255 then iFail (errFn, "STREAM-ERROR", "Character out of LATIN-1 range", [("STREAM", iStreamVal s)])
                               else Word8.fromInt cp) (Utf8.explode str))
                           else Byte.stringToBytes str
                       in
                         iSyncInBuf (#inBuf f, #inPos f, fd);
                         iWriteAllFd (errFn, fd, bytes, s);
                         updateCol ()
                       end
                   | NONE => iFail (errFn, "STREAM-ERROR", "Stream is closed", [("STREAM", iStreamVal s)]))
            | _ => iFail (errFn, "STREAM-ERROR", "write-string not supported on stream", [("STREAM", iStreamVal s)])
    end

  and iUnreadChar (errFn, cp : int, s as IStream r : istream) : unit =
    let val () = iCheckOpen (errFn, s) in
      case #backing r of
        ISynonym _ => iUnreadChar (errFn, cp, iDerefSyn (errFn, s))
      | ITwoWay {input, ...} => iUnreadChar (errFn, cp, input)
      | IEcho _ => #echoBuf r := (cp, false) :: (!(#echoBuf r))
      | IStringIn {codes, cursor, ...} =>
          if !cursor > 0 andalso Array.sub (codes, !cursor - 1) = cp then cursor := !cursor - 1
          else #unreadChars r := cp :: (!(#unreadChars r))
      | IStreamOps ops => #unreadChar ops cp
      | _ =>
          if not (iInputP (errFn, s)) then iFail (errFn, "STREAM-ERROR", "Not an input stream", [("STREAM", iStreamVal s)])
          else #unreadChars r := cp :: (!(#unreadChars r))
    end

  and iListen (errFn, s as IStream r : istream) : bool =
    let val () = iCheckOpen (errFn, s) in
      case #backing r of
        ISynonym _ => iListen (errFn, iDerefSyn (errFn, s))
      | ITwoWay {input, ...} => iListen (errFn, input)
      | IEcho {input, ...} => not (List.null (!(#echoBuf r))) orelse iListen (errFn, input)
      | IConcatenated rxs =>
          not (List.null (!(#unreadChars r))) orelse
          let fun ck [] = false | ck (x :: xs) = iListen (errFn, x) orelse ck xs in ck (!rxs) end
      | _ =>
          if not (iInputP (errFn, s)) then iFail (errFn, "STREAM-ERROR", "Not an input stream", [("STREAM", iStreamVal s)])
          else if not (List.null (!(#unreadChars r))) then true
          else
            case #backing r of
              IStringIn {cursor, endIdx, ...} => !cursor < endIdx
            | IStdIn => (case TextIO.canInput (TextIO.stdIn, 1) of SOME n => n > 0 | NONE => false)
            | IFile f =>
                if !(#inPos f) < Word8Vector.length (!(#inBuf f)) then true
                else
                  (case !(#fd f) of
                     SOME fd =>
                       (let val st = Posix.FileSys.fstat fd in
                          if Posix.FileSys.ST.isReg st then
                            Position.< (Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_CUR), Posix.FileSys.ST.size st)
                          else
                            case OS.IO.pollDesc (Posix.FileSys.fdToIOD fd) of
                              SOME pd => not (List.null (OS.IO.poll ([OS.IO.pollIn pd], SOME Time.zeroTime)))
                            | NONE => false
                        end handle OS.SysErr _ => false)
                   | NONE => false)
            | _ => false
    end

  and iReadCharNoHang (errFn, s as IStream r : istream) : {eof : bool, ch : int option} =
    let val () = iCheckOpen (errFn, s) in
      case #backing r of
        ISynonym _ => iReadCharNoHang (errFn, iDerefSyn (errFn, s))
      | ITwoWay {input, ...} => iReadCharNoHang (errFn, input)
      | IEcho {input, output} =>
          (case !(#echoBuf r) of
             (cp, shouldEcho) :: rest =>
               (#echoBuf r := rest;
                if shouldEcho then iWriteChar (errFn, cp, output) else ();
                {eof = false, ch = SOME cp})
           | [] =>
               let val res = iReadCharNoHang (errFn, input) in
                 case #ch res of SOME cp => (iWriteChar (errFn, cp, output); res) | NONE => res
               end)
      | IConcatenated rxs =>
          (case !(#unreadChars r) of
             c :: rest => (#unreadChars r := rest; {eof = false, ch = SOME c})
           | [] =>
               let fun step () =
                     case !rxs of [] => {eof = true, ch = NONE}
                     | cur :: rest =>
                         let val res = iReadCharNoHang (errFn, cur) in
                           if #eof res then (rxs := rest; step ()) else res
                         end
               in step () end)
      | _ =>
          if not (iInputP (errFn, s)) then iFail (errFn, "STREAM-ERROR", "Not an input stream", [("STREAM", iStreamVal s)])
          else if not (List.null (!(#unreadChars r))) then {eof = false, ch = iReadChar (errFn, s)}
          else
            case #backing r of
              IStringIn _ => (case iReadChar (errFn, s) of SOME c => {eof = false, ch = SOME c} | NONE => {eof = true, ch = NONE})
            | IStdIn =>
                (case TextIO.canInput (TextIO.stdIn, 1) of
                   SOME 0 => {eof = false, ch = NONE}
                 | _ => (case iReadChar (errFn, s) of SOME c => {eof = false, ch = SOME c} | NONE => {eof = true, ch = NONE}))
            | IFile f =>
                if !(#inPos f) < Word8Vector.length (!(#inBuf f)) then
                  (case iReadChar (errFn, s) of SOME c => {eof = false, ch = SOME c} | NONE => {eof = true, ch = NONE})
                else
                  (case !(#fd f) of
                     SOME fd =>
                       let
                         val ready =
                           (let val st = Posix.FileSys.fstat fd in
                              if Posix.FileSys.ST.isReg st then true
                              else case OS.IO.pollDesc (Posix.FileSys.fdToIOD fd) of
                                     SOME pd => not (List.null (OS.IO.poll ([OS.IO.pollIn pd], SOME Time.zeroTime)))
                                   | NONE => true
                            end) handle OS.SysErr _ => true
                       in
                         if not ready then {eof = false, ch = NONE}
                         else (case iReadChar (errFn, s) of SOME c => {eof = false, ch = SOME c} | NONE => {eof = true, ch = NONE})
                       end
                   | NONE => iFail (errFn, "STREAM-ERROR", "Stream is closed", [("STREAM", iStreamVal s)]))
            | _ => (case iReadChar (errFn, s) of SOME c => {eof = false, ch = SOME c} | NONE => {eof = true, ch = NONE})
    end

  and iPeekChar (errFn, peekType : value, s as IStream r : istream) : int option =
    let val () = iCheckOpen (errFn, s) in
      case #backing r of
        ISynonym _ => iPeekChar (errFn, peekType, iDerefSyn (errFn, s))
      | ITwoWay {input, ...} => iPeekChar (errFn, peekType, input)
      | IEcho {input, output} =>
          let
            fun nextPair () =
              case !(#echoBuf r) of
                p :: rest => (#echoBuf r := rest; SOME p)
              | [] => (case iReadChar (errFn, input) of SOME cp => SOME (cp, true) | NONE => NONE)
            fun skip pred =
              case nextPair () of
                NONE => NONE
              | SOME (cp, shouldEcho) =>
                  if pred cp then (if shouldEcho then iWriteChar (errFn, cp, output) else (); skip pred)
                  else (#echoBuf r := (cp, shouldEcho) :: (!(#echoBuf r)); SOME cp)
          in
            case peekType of
              VNil => (case nextPair () of NONE => NONE | SOME (cp, se) => (#echoBuf r := (cp, se) :: (!(#echoBuf r)); SOME cp))
            | VChar target => skip (fn cp => cp <> target)
            | _ => skip iIsWs
          end
      | _ =>
          case peekType of
            VNil => (case iReadChar (errFn, s) of NONE => NONE | SOME cp => (iUnreadChar (errFn, cp, s); SOME cp))
          | VChar target =>
              let fun lp () = case iReadChar (errFn, s) of NONE => NONE | SOME cp => if cp = target then (iUnreadChar (errFn, cp, s); SOME cp) else lp () in
                lp ()
              end
          | _ =>
              let fun lp () = case iReadChar (errFn, s) of NONE => NONE | SOME cp => if not (iIsWs cp) then (iUnreadChar (errFn, cp, s); SOME cp) else lp () in
                lp ()
              end
    end

  and iReadLine (errFn, s : istream) : (string * bool) option =
    case iReadChar (errFn, s) of
      NONE => NONE
    | SOME first =>
        let
          fun lp (cp, acc) =
            if cp = 10 then (String.concat (List.rev acc), false)
            else
              case iReadChar (errFn, s) of
                NONE => (String.concat (List.rev (Utf8.encode cp :: acc)), true)
              | SOME nxt => lp (nxt, Utf8.encode cp :: acc)
        in
          SOME (lp (first, []))
        end

  and iFreshLine (errFn, s as IStream r : istream) : bool =
    let val () = iCheckOpen (errFn, s) in
      case #backing r of
        ISynonym _ => iFreshLine (errFn, iDerefSyn (errFn, s))
      | IBroadcast [] => false
      | IBroadcast xs => List.foldl (fn (sub, acc) => iFreshLine (errFn, sub) orelse acc) false xs
      | ITwoWay {output, ...} => iFreshLine (errFn, output)
      | IEcho {output, ...} => iFreshLine (errFn, output)
      | _ =>
          if not (iOutputP (errFn, s)) then iFail (errFn, "STREAM-ERROR", "Not an output stream", [("STREAM", iStreamVal s)])
          else if !(#column r) = 0 then false
          else (iWriteChar (errFn, 10, s); true)
    end

  and iFinishOutput (errFn, s as IStream r : istream) : unit =
    if !(#closed r) then ()
    else
      case #backing r of
        ISynonym _ => iFinishOutput (errFn, iDerefSyn (errFn, s))
      | IBroadcast xs => List.app (fn sub => iFinishOutput (errFn, sub)) xs
      | ITwoWay {output, ...} => iFinishOutput (errFn, output)
      | IEcho {output, ...} => iFinishOutput (errFn, output)
      | IStdOut => TextIO.flushOut TextIO.stdOut
      | IStdErr => TextIO.flushOut TextIO.stdErr
      | _ => ()

  and iClearInput (errFn, s as IStream r : istream) : unit =
    let val () = iCheckOpen (errFn, s) in
      case #backing r of
        ISynonym _ => iClearInput (errFn, iDerefSyn (errFn, s))
      | ITwoWay {input, ...} => iClearInput (errFn, input)
      | IEcho {input, ...} => (#echoBuf r := []; #echoByteBuf r := []; iClearInput (errFn, input))
      | IConcatenated rxs => (#unreadChars r := []; case !rxs of [] => () | c :: _ => iClearInput (errFn, c))
      | _ =>
          if not (iInputP (errFn, s)) then iFail (errFn, "STREAM-ERROR", "Not an input stream", [("STREAM", iStreamVal s)])
          else #unreadChars r := []
    end

  and iClearOutput (errFn, s as IStream r : istream) : unit =
    let val () = iCheckOpen (errFn, s) in
      case #backing r of
        ISynonym _ => iClearOutput (errFn, iDerefSyn (errFn, s))
      | IBroadcast xs => List.app (fn sub => iClearOutput (errFn, sub)) xs
      | ITwoWay {output, ...} => iClearOutput (errFn, output)
      | IEcho {output, ...} => iClearOutput (errFn, output)
      | _ => ()
    end

  and iReadByteInt (errFn, s as IStream r : istream) : IntInf.int option =
    let val () = iCheckOpen (errFn, s) in
      case #backing r of
        ISynonym _ => iReadByteInt (errFn, iDerefSyn (errFn, s))
      | ITwoWay {input, ...} => iReadByteInt (errFn, input)
      | IEcho {input, output} =>
          (case !(#echoByteBuf r) of
             (v, se) :: rest => (#echoByteBuf r := rest; if se then iWriteByteInt (errFn, v, output) else (); SOME v)
           | [] => (case iReadByteInt (errFn, input) of NONE => NONE | SOME v => (iWriteByteInt (errFn, v, output); SOME v)))
      | IConcatenated rxs =>
          let fun step () =
                case !rxs of [] => NONE
                | cur :: rest => (case iReadByteInt (errFn, cur) of SOME v => SOME v | NONE => (rxs := rest; step ()))
          in step () end
      | IFile f =>
          if not (iInputP (errFn, s)) then iFail (errFn, "STREAM-ERROR", "Not an input stream", [("STREAM", iStreamVal s)])
          else if #elemCharP f then iFail (errFn, "TYPE-ERROR", "read-byte: not a binary stream", [("DATUM", iStreamVal s)])
          else
            (case !(#fd f) of
               SOME fd =>
                 let
                   val nBytes = iBpe f
                   val bits = #elemBits f
                   fun readLe (i, shift, acc) =
                     if i >= nBytes then SOME acc
                     else case iReadByteFd (errFn, #inBuf f, #inPos f, fd, s) of
                            NONE => if i = 0 then NONE else iFail (errFn, "STREAM-ERROR", "Unexpected EOF mid-element", [("STREAM", iStreamVal s)])
                          | SOME b => readLe (i + 1, shift + 8, IntInf.+ (acc, IntInf.<< (IntInf.fromInt (Word8.toInt b), Word.fromInt shift)))
                 in
                   case readLe (0, 0, IntInf.fromInt 0) of
                     NONE => NONE
                   | SOME uval =>
                       if #signedP f andalso bits > 0 then
                         let
                           val sb = IntInf.<< (IntInf.fromInt 1, Word.fromInt (bits - 1))
                           val m = IntInf.<< (IntInf.fromInt 1, Word.fromInt bits)
                         in if IntInf.>= (uval, sb) then SOME (IntInf.- (uval, m)) else SOME uval end
                       else SOME uval
                 end
             | NONE => iFail (errFn, "STREAM-ERROR", "Stream is closed", [("STREAM", iStreamVal s)]))
      | _ => iFail (errFn, "TYPE-ERROR", "read-byte: not a binary stream", [("DATUM", iStreamVal s)])
    end

  and iWriteByteInt (errFn, z : IntInf.int, s as IStream r : istream) : unit =
    let val () = iCheckOpen (errFn, s) in
      case #backing r of
        ISynonym _ => iWriteByteInt (errFn, z, iDerefSyn (errFn, s))
      | IBroadcast xs => List.app (fn sub => iWriteByteInt (errFn, z, sub)) xs
      | ITwoWay {output, ...} => iWriteByteInt (errFn, z, output)
      | IEcho {output, ...} => iWriteByteInt (errFn, z, output)
      | IFile f =>
          if not (iOutputP (errFn, s)) then iFail (errFn, "STREAM-ERROR", "Not an output stream", [("STREAM", iStreamVal s)])
          else if #elemCharP f then iFail (errFn, "TYPE-ERROR", "write-byte: not a binary stream", [("DATUM", iStreamVal s)])
          else
            (case !(#fd f) of
               SOME fd =>
                 let
                   val bits = #elemBits f
                   val nBytes = iBpe f
                   val m = IntInf.<< (IntInf.fromInt 1, Word.fromInt bits)
                   val lo = if #signedP f then IntInf.~ (IntInf.<< (IntInf.fromInt 1, Word.fromInt (bits - 1))) else IntInf.fromInt 0
                   val hi = if #signedP f then IntInf.<< (IntInf.fromInt 1, Word.fromInt (bits - 1)) else m
                   val () = if IntInf.< (z, lo) orelse IntInf.>= (z, hi) then
                              iFail (errFn, "TYPE-ERROR", "write-byte: integer out of range", [("DATUM", VFix z)])
                            else ()
                   val u = if IntInf.< (z, IntInf.fromInt 0) then IntInf.+ (z, m) else z
                   fun mkBytes (i, cur, acc) =
                     if i >= nBytes then Word8Vector.fromList (List.rev acc)
                     else mkBytes (i + 1, IntInf.~>> (cur, 0w8),
                                   Word8.fromInt (IntInf.toInt (IntInf.andb (cur, IntInf.fromInt 255))) :: acc)
                 in
                   iSyncInBuf (#inBuf f, #inPos f, fd);
                   iWriteAllFd (errFn, fd, mkBytes (0, u, []), s)
                 end
             | NONE => iFail (errFn, "STREAM-ERROR", "Stream is closed", [("STREAM", iStreamVal s)]))
      | _ => iFail (errFn, "TYPE-ERROR", "write-byte: not a binary stream", [("DATUM", iStreamVal s)])
    end

  fun iFileLength (errFn, s as IStream r : istream) : IntInf.int option =
    case #backing r of
      ISynonym _ => iFileLength (errFn, iDerefSyn (errFn, s))
    | IBroadcast [] => SOME (IntInf.fromInt 0)
    | IBroadcast xs => iFileLength (errFn, List.last xs)
    | IFile f =>
        (case !(#fd f) of
           SOME fd =>
             let
               val st = Posix.FileSys.fstat fd handle OS.SysErr (m, _) => iFail (errFn, "FILE-ERROR", "file-length failed: " ^ m, [("PATHNAME", VPath (#path f))])
               val sz = IntInf.fromLarge (Position.toLarge (Posix.FileSys.ST.size st))
             in SOME (IntInf.quot (sz, IntInf.fromInt (iBpe f))) end
         | NONE =>
             (let val sz = IntInf.fromLarge (Position.toLarge (OS.FileSys.fileSize (#path f)))
              in SOME (IntInf.quot (sz, IntInf.fromInt (iBpe f))) end handle OS.SysErr _ => NONE))
    | _ => iFail (errFn, "TYPE-ERROR", "file-length: expected file-stream", [("DATUM", iStreamVal s)])

  fun iFilePosGet (errFn, s as IStream r : istream) : IntInf.int option =
    case #backing r of
      ISynonym _ => iFilePosGet (errFn, iDerefSyn (errFn, s))
    | IBroadcast [] => SOME (IntInf.fromInt 0)
    | IBroadcast xs => iFilePosGet (errFn, List.last xs)
    | IStringIn {cursor, ...} => SOME (IntInf.fromInt (Int.max (0, !cursor - List.length (!(#unreadChars r)))))
    | IStringOut {len, ...} => SOME (IntInf.fromInt (!len))
    | IFile f =>
        (case !(#fd f) of
           SOME fd =>
             (let
                val osOff = Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_CUR)
                val rem = Int.max (0, Word8Vector.length (!(#inBuf f)) - !(#inPos f))
                val unreadD =
                  if #elemCharP f then
                    let val l1 = (#externalFormat f = "LATIN-1" orelse #externalFormat f = "ISO-8859-1") in
                      List.foldl (fn (cp, acc) => acc + (if l1 then 1 else String.size (Utf8.encode cp))) 0 (!(#unreadChars r))
                    end
                  else 0
                val bOff = IntInf.- (IntInf.fromLarge (Position.toLarge osOff), IntInf.fromInt (rem + unreadD))
                val bOff' = if IntInf.< (bOff, IntInf.fromInt 0) then IntInf.fromInt 0 else bOff
              in SOME (IntInf.quot (bOff', IntInf.fromInt (iBpe f))) end handle OS.SysErr _ => NONE)
         | NONE => iFail (errFn, "STREAM-ERROR", "file-position: stream is closed", [("STREAM", iStreamVal s)]))
    | _ => NONE

  fun iFilePosSet (errFn, s as IStream r : istream, posSpec : value) : bool =
    let
      fun isKw target = case posSpec of VSym {pkg = SOME "KEYWORD", name, ...} => name = target | _ => false
    in
      case #backing r of
        ISynonym _ => iFilePosSet (errFn, iDerefSyn (errFn, s), posSpec)
      | IBroadcast xs => List.foldl (fn (sub, acc) => iFilePosSet (errFn, sub, posSpec) andalso acc) true xs
      | IStringIn {cursor, endIdx, ...} =>
          (iCheckOpen (errFn, s); #unreadChars r := [];
           if isKw "START" then (cursor := 0; true)
           else if isKw "END" then (cursor := endIdx; true)
           else case posSpec of
                  VFix z =>
                    let val n = IntInf.toInt z handle Overflow => ~1 in
                      if n >= 0 andalso n <= endIdx then (cursor := n; true) else false
                    end
                | _ => iFail (errFn, "TYPE-ERROR", "file-position: invalid position spec", [("DATUM", posSpec)]))
      | IStringOut {chunks, len, ...} =>
          (iCheckOpen (errFn, s);
           if isKw "START" then (chunks := []; len := 0; #column r := 0; true)
           else if isKw "END" then true
           else case posSpec of
                  VFix z => if z = 0 then (chunks := []; len := 0; #column r := 0; true)
                            else z = IntInf.fromInt (!len)
                | _ => false)
      | IFile f =>
          (iCheckOpen (errFn, s);
           case !(#fd f) of
             SOME fd =>
               (let
                  val () = (#unreadChars r := []; #inBuf f := Word8Vector.fromList []; #inPos f := 0)
                  val bpe = IntInf.fromInt (iBpe f)
                in
                  if isKw "START" then ((ignore (Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_SET)); true) handle OS.SysErr _ => false)
                  else if isKw "END" then ((ignore (Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_END)); true) handle OS.SysErr _ => false)
                  else
                    case posSpec of
                      VFix idx =>
                        if IntInf.< (idx, IntInf.fromInt 0) then false
                        else ((ignore (Posix.IO.lseek (fd, Position.fromLarge (IntInf.toLarge (IntInf.* (idx, bpe))), Posix.IO.SEEK_SET)); true)
                              handle OS.SysErr _ => false | Overflow => false)
                    | _ => iFail (errFn, "TYPE-ERROR", "file-position: invalid position spec", [("DATUM", posSpec)])
                end)
           | NONE => iFail (errFn, "STREAM-ERROR", "file-position: stream is closed", [("STREAM", iStreamVal s)]))
      | _ => false
    end

  fun iFileStringLength (errFn, s as IStream r : istream, obj : value) : IntInf.int option =
    case #backing r of
      ISynonym _ => iFileStringLength (errFn, iDerefSyn (errFn, s), obj)
    | IBroadcast [] => SOME (IntInf.fromInt 1)
    | IBroadcast xs => iFileStringLength (errFn, List.last xs, obj)
    | _ =>
        let
          val isLatin1 =
            case #backing r of
              IFile f => if not (#elemCharP f) then ~1
                         else if #externalFormat f = "LATIN-1" orelse #externalFormat f = "ISO-8859-1" then 1 else 0
            | _ => 0
        in
          if isLatin1 < 0 then NONE
          else
            case obj of
              VChar cp => SOME (IntInf.fromInt (if isLatin1 = 1 then 1 else String.size (Utf8.encode cp)))
            | _ =>
                case interpStrOpt obj of
                  SOME str => SOME (IntInf.fromInt (if isLatin1 = 1 then List.length (Utf8.explode str) else String.size str))
                | NONE => iFail (errFn, "TYPE-ERROR", "file-string-length: expected character or string", [("DATUM", obj)])
        end

  fun constToValue (vm : vm, d : C.const_datum) : value =
    case d of
      C.CNil => VNil
    | C.CT => VT
    | C.CChar c => VChar c
    | C.CStr s => makeStr s
    | C.CSym sr => internSym (vm, sr)
    | C.CFix z => VFix z
    | C.CRat (p, q) => makeRatVal (p, q)
    | C.CSFloat r => VSFloat (roundF32 r)
    | C.CDFloat r => VDFloat r
    | C.CComp (re, im) => makeComplexVal (constToRealVal re, constToRealVal im)
    | C.CCons (a, b) =>
        VCons {id = allocUid (), car = ref (constToValue (vm, a)), cdr = ref (constToValue (vm, b)), host = ref NONE}
    | C.CVec v =>
        VVec {id = allocUid (), elems = Array.tabulate (Vector.length v, fn i => constToValue (vm, Vector.sub (v, i)))}
    | C.CBitVec bv =>
        VBitVec {id = allocUid (), bits = Array.tabulate (Vector.length bv, fn i => Vector.sub (bv, i))}
    | C.CPath s => VPath s
    | C.CGraph {root, nodes} =>
        let
          val n = Vector.length nodes
          val shells = Array.tabulate (n, fn i =>
            case Vector.sub (nodes, i) of
              C.GAtom atom => constToValue (vm, atom)
            | C.GCons _ => VCons {id = allocUid (), car = ref VNil, cdr = ref VNil, host = ref NONE}
            | C.GVec v => VVec {id = allocUid (), elems = Array.array (Vector.length v, VNil)})
          fun patch i =
            if i >= n then ()
            else (
              case (Vector.sub (nodes, i), Array.sub (shells, i)) of
                (C.GCons (a, b), VCons {car, cdr, ...}) => (
                  car := Array.sub (shells, a);
                  cdr := Array.sub (shells, b)
                )
              | (C.GVec v, VVec {elems, ...}) =>
                  Vector.appi (fn (j, idx) => Array.update (elems, j, Array.sub (shells, idx))) v
              | _ => ();
              patch (i + 1)
            )
        in
          patch 0;
          Array.sub (shells, root)
        end

  (* ---- Numeric tower arithmetic ---- *)

  datatype num_class =
      NInt of IntInf.int
    | NRat of Rational.t
    | NSF of real
    | NDF of real
    | NComp of real_val * real_val

  fun classifyNum (v : value) : num_class option =
    case v of
      VFix z => SOME (NInt z)
    | VRat r => SOME (NRat r)
    | VSFloat r => SOME (NSF r)
    | VDFloat r => SOME (NDF r)
    | VComp (re, im) => SOME (NComp (re, im))
    | _ => NONE

  fun numToRealVal (v : value) : real_val option =
    case v of
      VFix z => SOME (RInt z)
    | VRat r => SOME (RRat r)
    | VSFloat r => SOME (RSFlo r)
    | VDFloat r => SOME (RDFlo r)
    | _ => NONE

  fun realValToRational (RInt z) = Rational.fromIntInf z
    | realValToRational (RRat r) = r
    | realValToRational _ = Rational.zero

  fun isExactRealVal (RInt _) = true
    | isExactRealVal (RRat _) = true
    | isExactRealVal _ = false

  fun realValToExactRat (RInt z) = SOME (Rational.fromIntInf z)
    | realValToExactRat (RRat r) = SOME r
    | realValToExactRat (RSFlo f) = Rational.fromRealExact f
    | realValToExactRat (RDFlo f) = Rational.fromRealExact f

  fun isZeroRealVal (RInt z) = z = 0
    | isZeroRealVal (RRat r) = Rational.isZero r
    | isZeroRealVal (RSFlo f) = Real.== (f, 0.0)
    | isZeroRealVal (RDFlo f) = Real.== (f, 0.0)

  fun isExactZeroRealVal (RInt 0) = true
    | isExactZeroRealVal (RRat r) = Rational.isZero r
    | isExactZeroRealVal _ = false

  fun realValAdd (a : real_val, b : real_val) : real_val =
    case (a, b) of
      (RInt x, RInt y) => RInt (x + y)
    | (RDFlo x, _) => RDFlo (x + realValToDouble b)
    | (_, RDFlo y) => RDFlo (realValToDouble a + y)
    | (RSFlo x, _) => RSFlo (roundF32 (x + realValToDouble b))
    | (_, RSFlo y) => RSFlo (roundF32 (realValToDouble a + y))
    | _ =>
        let val r = Rational.+ (realValToRational a, realValToRational b) in
          if Rational.isInt r then RInt (Rational.num r) else RRat r
        end

  fun realValSub (a : real_val, b : real_val) : real_val =
    case (a, b) of
      (RInt x, RInt y) => RInt (x - y)
    | (RDFlo x, _) => RDFlo (x - realValToDouble b)
    | (_, RDFlo y) => RDFlo (realValToDouble a - y)
    | (RSFlo x, _) => RSFlo (roundF32 (x - realValToDouble b))
    | (_, RSFlo y) => RSFlo (roundF32 (realValToDouble a - y))
    | _ =>
        let val r = Rational.- (realValToRational a, realValToRational b) in
          if Rational.isInt r then RInt (Rational.num r) else RRat r
        end

  fun realValMul (a : real_val, b : real_val) : real_val =
    case (a, b) of
      (RInt x, RInt y) => RInt (x * y)
    | (RDFlo x, _) => RDFlo (x * realValToDouble b)
    | (_, RDFlo y) => RDFlo (realValToDouble a * y)
    | (RSFlo x, _) => RSFlo (roundF32 (x * realValToDouble b))
    | (_, RSFlo y) => RSFlo (roundF32 (realValToDouble a * y))
    | _ =>
        let val r = Rational.* (realValToRational a, realValToRational b) in
          if Rational.isInt r then RInt (Rational.num r) else RRat r
        end

  fun realValDiv (a : real_val, b : real_val) : real_val option =
    case (a, b) of
      (_, RInt 0) => NONE
    | (RDFlo x, _) =>
        let val y = realValToDouble b in
          if Real.== (y, 0.0) then NONE else SOME (RDFlo (x / y))
        end
    | (_, RDFlo y) =>
        if Real.== (y, 0.0) then NONE else SOME (RDFlo (realValToDouble a / y))
    | (RSFlo x, _) =>
        let val y = realValToDouble b in
          if Real.== (y, 0.0) then NONE else SOME (RSFlo (roundF32 (x / y)))
        end
    | (_, RSFlo y) =>
        if Real.== (y, 0.0) then NONE else SOME (RSFlo (roundF32 (realValToDouble a / y)))
    | _ =>
        let
          val rb = realValToRational b
        in
          if Rational.isZero rb then NONE
          else
            let val r = Rational./ (realValToRational a, rb) in
              SOME (if Rational.isInt r then RInt (Rational.num r) else RRat r)
            end
        end

  fun numAdd (a : value, b : value) : value option =
    case (a, b) of
      (VComp (ar, ai), VComp (br, bi)) =>
        SOME (makeComplexVal (realValAdd (ar, br), realValAdd (ai, bi)))
    | (VComp (ar, ai), _) =>
        Option.map (fn br => makeComplexVal (realValAdd (ar, br), ai)) (numToRealVal b)
    | (_, VComp (br, bi)) =>
        Option.map (fn ar => makeComplexVal (realValAdd (ar, br), bi)) (numToRealVal a)
    | _ =>
        (case (numToRealVal a, numToRealVal b) of
           (SOME x, SOME y) => SOME (realValToValue (realValAdd (x, y)))
         | _ => NONE)

  fun numSub (a : value, b : value) : value option =
    case (a, b) of
      (VComp (ar, ai), VComp (br, bi)) =>
        SOME (makeComplexVal (realValSub (ar, br), realValSub (ai, bi)))
    | (VComp (ar, ai), _) =>
        Option.map (fn br => makeComplexVal (realValSub (ar, br), ai)) (numToRealVal b)
    | (_, VComp (br, bi)) =>
        Option.map (fn ar => makeComplexVal (realValSub (ar, br), realValSub (RInt 0, bi))) (numToRealVal a)
    | _ =>
        (case (numToRealVal a, numToRealVal b) of
           (SOME x, SOME y) => SOME (realValToValue (realValSub (x, y)))
         | _ => NONE)

  fun numMul (a : value, b : value) : value option =
    case (a, b) of
      (VComp (ar, ai), VComp (br, bi)) =>
        let
          val re = realValSub (realValMul (ar, br), realValMul (ai, bi))
          val im = realValAdd (realValMul (ar, bi), realValMul (ai, br))
        in
          SOME (makeComplexVal (re, im))
        end
    | (VComp (ar, ai), _) =>
        Option.map (fn br => makeComplexVal (realValMul (ar, br), realValMul (ai, br))) (numToRealVal b)
    | (_, VComp (br, bi)) =>
        Option.map (fn ar => makeComplexVal (realValMul (ar, br), realValMul (ar, bi))) (numToRealVal a)
    | _ =>
        (case (numToRealVal a, numToRealVal b) of
           (SOME x, SOME y) => SOME (realValToValue (realValMul (x, y)))
         | _ => NONE)

  datatype ('a, 'b) result = OK of 'a | ERR of 'b

  fun numDiv (a : value, b : value) : (value, string) result =
    case (a, b) of
      (VComp (ar, ai), VComp (br, bi)) =>
        let
          val denom = realValAdd (realValMul (br, br), realValMul (bi, bi))
          val reNum = realValAdd (realValMul (ar, br), realValMul (ai, bi))
          val imNum = realValSub (realValMul (ai, br), realValMul (ar, bi))
        in
          case (realValDiv (reNum, denom), realValDiv (imNum, denom)) of
            (SOME re, SOME im) => OK (makeComplexVal (re, im))
          | _ => ERR "DIVISION-BY-ZERO"
        end
    | (VComp (ar, ai), _) =>
        (case numToRealVal b of
           NONE => ERR "TYPE-ERROR"
         | SOME br =>
             (case (realValDiv (ar, br), realValDiv (ai, br)) of
                (SOME re, SOME im) => OK (makeComplexVal (re, im))
              | _ => ERR "DIVISION-BY-ZERO"))
    | (_, VComp (br, bi)) =>
        (case numToRealVal a of
           NONE => ERR "TYPE-ERROR"
         | SOME ar =>
             let
               val denom = realValAdd (realValMul (br, br), realValMul (bi, bi))
               val reNum = realValMul (ar, br)
               val imNum = realValSub (RInt 0, realValMul (ar, bi))
             in
               case (realValDiv (reNum, denom), realValDiv (imNum, denom)) of
                 (SOME re, SOME im) => OK (makeComplexVal (re, im))
               | _ => ERR "DIVISION-BY-ZERO"
             end)
    | _ =>
        (case (numToRealVal a, numToRealVal b) of
           (SOME x, SOME y) =>
             (case realValDiv (x, y) of
                SOME q => OK (realValToValue q)
              | NONE => ERR "DIVISION-BY-ZERO")
         | _ => ERR "TYPE-ERROR")

  fun realValCompare (x : real_val, y : real_val) : order option =
    if isExactRealVal x andalso isExactRealVal y then
      SOME (Rational.compare (realValToRational x, realValToRational y))
    else
      let
        val rx = realValToDouble x
        val ry = realValToDouble y
      in
        if Real.isNan rx orelse Real.isNan ry then NONE
        else if not (Real.isFinite rx) orelse not (Real.isFinite ry) then
          SOME (Real.compare (rx, ry))
        else if isExactRealVal x then
          case Rational.fromRealExact ry of
            SOME qy => SOME (Rational.compare (realValToRational x, qy))
          | NONE => NONE
        else if isExactRealVal y then
          case Rational.fromRealExact rx of
            SOME qx => SOME (Rational.compare (qx, realValToRational y))
          | NONE => NONE
        else
          SOME (Real.compare (rx, ry))
      end

  fun realCompare (a : value, b : value) : order option =
    case (numToRealVal a, numToRealVal b) of
      (SOME x, SOME y) => realValCompare (x, y)
    | _ => NONE

  fun numEq (a : value, b : value) : bool option =
    case (a, b) of
      (VComp (ar, ai), VComp (br, bi)) =>
        SOME (realValCompare (ar, br) = SOME EQUAL andalso realValCompare (ai, bi) = SOME EQUAL)
    | (VComp (ar, ai), _) =>
        (case numToRealVal b of
           NONE => NONE
         | SOME br =>
             SOME (realValCompare (ar, br) = SOME EQUAL andalso realValCompare (ai, RInt 0) = SOME EQUAL))
    | (_, VComp (br, bi)) =>
        (case numToRealVal a of
           NONE => NONE
         | SOME ar =>
             SOME (realValCompare (ar, br) = SOME EQUAL andalso realValCompare (bi, RInt 0) = SOME EQUAL))
    | _ => Option.map (fn ord => ord = EQUAL) (realCompare (a, b))

  val nanVal = Real.posInf - Real.posInf

  fun numToComp (v : value) : (real_val * real_val * bool * bool) option =
    case v of
      VComp (re, im) =>
        let
          val isDF = (case (re, im) of (RDFlo _, _) => true | (_, RDFlo _) => true | _ => false)
        in
          SOME (re, im, true, isDF)
        end
    | VDFloat _ => SOME (RDFlo (realValToDouble (valOf (numToRealVal v))), RInt 0, false, true)
    | _ => Option.map (fn r => (r, RInt 0, false, false)) (numToRealVal v)

  fun toFloatResult (re : real, im : real, forceComplex : bool, isDF : bool) : value =
    if isDF then
      if not forceComplex andalso Real.== (im, 0.0) then VDFloat re
      else VComp (RDFlo re, RDFlo im)
    else
      let
        val sre = roundF32 re
        val sim = roundF32 im
      in
        if not forceComplex andalso Real.== (sim, 0.0) then VSFloat sre
        else VComp (RSFlo sre, RSFlo sim)
      end

  val cexp : Complex.t -> Complex.t = Complex.exp
  val cln : Complex.t -> Complex.t = Complex.ln
  val csqrt : Complex.t -> Complex.t = Complex.sqrt

  fun casin (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) andalso Real.abs x <= 1.0 then
      {re = Math.asin x, im = y}
    else
      let
        val w = Complex.asin z
        val imMag = Real.abs (#im w)
        val imSigned =
          if Real.== (y, 0.0) then
            if x > 1.0 then ~imMag else imMag
          else if y < 0.0 then ~imMag
          else imMag
      in
        {re = #re w, im = imSigned}
      end

  fun cacos (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) andalso Real.abs x <= 1.0 then
      {re = Math.acos x, im = ~y}
    else
      let
        val w = Complex.acos z
        val imMag = Real.abs (#im w)
        val imSigned =
          if Real.== (y, 0.0) then
            if x > 1.0 then imMag else ~imMag
          else if y < 0.0 then imMag
          else ~imMag
      in
        {re = #re w, im = imSigned}
      end

  fun catan (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) then
      {re = Math.atan x, im = y}
    else if Real.== (x, 0.0) andalso Real.abs y > 1.0 then
      let
        val rePart = Real.copySign (0.5 * Math.pi, x)
        val w = Complex.atan z
      in
        {re = rePart, im = #im w}
      end
    else
      Complex.atan z

  fun casinh ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) then
      let
        val ax = Real.abs x
        val r =
          if ax < 1.0e8 then Math.ln (ax + Math.sqrt (ax * ax + 1.0))
          else Math.ln ax + Math.ln 2.0
      in
        {re = if Real.signBit x then ~r else r, im = y}
      end
    else
      let
        val iz = {re = ~y, im = x}
        val w = casin iz
      in
        {re = #im w, im = ~(#re w)}
      end

  fun cacosh ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) andalso x >= 1.0 then
      {re = Math.ln (x + Math.sqrt (x * x - 1.0)), im = 0.0}
    else
      let
        val zp1 = csqrt {re = 0.5 * (x + 1.0), im = 0.5 * y}
        val zm1 = csqrt {re = 0.5 * (x - 1.0), im = 0.5 * y}
        val w = cln (Complex.add (zp1, zm1))
      in
        {re = 2.0 * #re w, im = 2.0 * #im w}
      end

  fun catanh ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) andalso Real.abs x < 1.0 then
      {re = 0.5 * Math.ln ((1.0 + x) / (1.0 - x)), im = y}
    else
      let
        val l1 = cln {re = 1.0 + x, im = y}
        val l2 = cln {re = 1.0 - x, im = ~y}
        val d = Complex.sub (l1, l2)
      in
        {re = 0.5 * #re d, im = 0.5 * #im d}
      end

  val gcdIntInf : IntInf.int * IntInf.int -> IntInf.int = Rational.gcd
  val lcmIntInf : IntInf.int * IntInf.int -> IntInf.int = Rational.lcm

  fun isqrtIntInf (n : IntInf.int) : IntInf.int =
    if n = 0 then 0
    else
      let
        val bits = IntInf.log2 n
        val g0 = IntInf.<< (1, Word.fromInt (bits div 2 + 1))
        fun newton x =
          let val y = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), 2) in
            if y >= x then x else newton y
          end
      in
        newton g0
      end

  fun isExactSquare (n : IntInf.int) : IntInf.int option =
    if n < 0 then NONE
    else
      let val s = isqrtIntInf n in
        if s * s = n then SOME s else NONE
      end

  (* ---- Core evaluator ---- *)

  fun primaryOf ([] : value list) : value = VNil
    | primaryOf (v :: _) = v

  fun isTruthy (VNil : value) : bool = false
    | isTruthy _ = true

  fun symRefMatchesVal (vm : vm, target : C.sym_ref, v : value) : bool =
    let
      val target' = normalizeSymRef target
    in
      case valueToSymCell (vm, v) of
        NONE => false
      | SOME c =>
          (case #sym c of
             VNil => #pkg target' = SOME "COMMON-LISP" andalso #name target' = "NIL"
           | VT => #pkg target' = SOME "COMMON-LISP" andalso #name target' = "T"
           | VSym {pkg, name, ...} => pkg = #pkg target' andalso name = #name target'
           | _ => false)
    end

  fun valueToFunName (vm : vm, v : value) : C.fun_name option =
    case valueToSymRef v of
      SOME sr => SOME (C.FunSym sr)
    | NONE =>
        (case listToValues v of
           SOME [head, target] =>
             if symRefMatchesVal (vm, clSym "SETF", head) then
               Option.map C.FunSetf (valueToSymRef target)
             else NONE
         | _ => NONE)

  fun bindLambdaSpec (vm : vm,
                      evalFn : value ref IntMap.map * (int * bool ref) IntMap.map * (int * bool ref) IntMap.map * C.cl_exp -> value list,
                      closureEnv : value ref IntMap.map,
                      blockEnv : (int * bool ref) IntMap.map,
                      tagEnv : (int * bool ref) IntMap.map,
                      spec : C.lambda_spec,
                      args : value list,
                      span : C.span) : value ref IntMap.map =
    case (#opt spec, #rest spec, #key spec, #allowOtherKeys spec, #aux spec) of
      ([], NONE, [], false, []) =>
      let
        fun errProg msg =
          raise ExCondition (makeCond (clSym "PROGRAM-ERROR", msg ^ " at " ^ C.formatSpan span, []))
      in
        case (#req spec, args) of
          ([], []) => closureEnv
        | ([v1], [a1]) => IntMap.insert (closureEnv, v1, ref a1)
        | ([v1, v2], [a1, a2]) => IntMap.insert (IntMap.insert (closureEnv, v1, ref a1), v2, ref a2)
        | ([v1, v2, v3], [a1, a2, a3]) =>
            IntMap.insert (IntMap.insert (IntMap.insert (closureEnv, v1, ref a1), v2, ref a2), v3, ref a3)
        | _ =>
            let
              fun bindReqs ([], [], env) = env
                | bindReqs (_ :: _, [], _) = errProg "Too few arguments"
                | bindReqs ([], _ :: _, _) = errProg "Too many arguments"
                | bindReqs (v :: vs, a :: restArgs, env) =
                    bindReqs (vs, restArgs, IntMap.insert (env, v, ref a))
            in
              bindReqs (#req spec, args, closureEnv)
            end
      end
    | _ =>
    let
      fun errProg msg =
        raise ExCondition (makeCond (clSym "PROGRAM-ERROR", msg ^ " at " ^ C.formatSpan span, []))

      fun bindReqs ([], restArgs, env) = (restArgs, env)
        | bindReqs (_ :: _, [], _) = errProg "Too few arguments"
        | bindReqs (v :: vs, a :: restArgs, env) =
            bindReqs (vs, restArgs, IntMap.insert (env, v, ref a))

      val (afterReq, env1) = bindReqs (#req spec, args, closureEnv)

      fun bindOpts ([], restArgs, env) = (restArgs, env)
        | bindOpts ({var, init, suppliedP} :: opts, restArgs, env) =
            let
              val (valBound, spVal, rem) =
                case restArgs of
                  a :: r => (a, VT, r)
                | [] => (primaryOf (evalFn (env, blockEnv, tagEnv, init)), VNil, [])
              val env' = IntMap.insert (env, var, ref valBound)
              val env'' =
                case suppliedP of
                  NONE => env'
                | SOME sp => IntMap.insert (env', sp, ref spVal)
            in
              bindOpts (opts, rem, env'')
            end

      val (afterOpt, env2) = bindOpts (#opt spec, afterReq, env1)

      val env3 =
        case #rest spec of
          NONE => env2
        | SOME rVar => IntMap.insert (env2, rVar, ref (valuesToList afterOpt))

      val hasKeys = not (List.null (#key spec)) orelse #allowOtherKeys spec

      val () =
        if not (Option.isSome (#rest spec)) andalso not hasKeys andalso not (List.null afterOpt) then
          errProg "Too many arguments"
        else ()

      fun parseKeywordPairs ([], acc) = List.rev acc
        | parseKeywordPairs ([_], _) = errProg "Odd number of keyword arguments"
        | parseKeywordPairs (k :: v :: rest, acc) =
            (case k of
               VNil => parseKeywordPairs (rest, (k, v) :: acc)
             | VT => parseKeywordPairs (rest, (k, v) :: acc)
             | VSym _ => parseKeywordPairs (rest, (k, v) :: acc)
             | _ => errProg ("Non-symbol keyword argument: " ^ valueToString k))

      fun findFirstKw (target : C.sym_ref, []) : value option = NONE
        | findFirstKw (target, (k, v) :: rest) =
            if symRefMatchesVal (vm, target, k) then SOME v
            else findFirstKw (target, rest)

      val env4 =
        if not hasKeys then env3
        else
          let
            val pairs = parseKeywordPairs (afterOpt, [])
            val allowOther =
              #allowOtherKeys spec orelse
              (case findFirstKw (kwSym "ALLOW-OTHER-KEYS", pairs) of
                 SOME v => isTruthy v
               | NONE => false)
            val knownKeyRefs = List.map #key (#key spec)
            val () =
              if allowOther then ()
              else
                List.app (fn (k, _) =>
                  if symRefMatchesVal (vm, kwSym "ALLOW-OTHER-KEYS", k)
                     orelse List.exists (fn kr => symRefMatchesVal (vm, kr, k)) knownKeyRefs
                  then ()
                  else errProg ("Unknown keyword argument: " ^ valueToString k)
                ) pairs
            fun bindKeys ([], env) = env
              | bindKeys ({key, var, init, suppliedP} :: ks, env) =
                  let
                    val (valBound, spVal) =
                      case findFirstKw (key, pairs) of
                        SOME v => (v, VT)
                      | NONE => (primaryOf (evalFn (env, blockEnv, tagEnv, init)), VNil)
                    val env' = IntMap.insert (env, var, ref valBound)
                    val env'' =
                      case suppliedP of
                        NONE => env'
                      | SOME sp => IntMap.insert (env', sp, ref spVal)
                  in
                    bindKeys (ks, env'')
                  end
          in
            bindKeys (#key spec, env3)
          end

      val env5 =
        List.foldl (fn ({var, init}, env) =>
          let val v = primaryOf (evalFn (env, blockEnv, tagEnv, init)) in
            IntMap.insert (env, var, ref v)
          end
        ) env4 (#aux spec)
    in
      env5
    end

  fun runStepHook (vm : vm, exp : C.cl_exp, dbgEnv : debug_env) : unit =
    case !(#stepHook (unVM vm)) of
      NONE =>
        (case #onStep (!(#debug (unVM vm))) of
           NONE => ()
         | SOME cb =>
             (case cb (exp, dbgEnv) of
                StepContinue => setStepHook (vm, NONE)
              | StepInto => #stepOverDepth (unVM vm) := NONE
              | StepOver => #stepOverDepth (unVM vm) := SOME (List.length (!(#rawFrames (unVM vm))))
              | StepAbort =>
                  raise ExCondition (makeCond (clSym "SIMPLE-ERROR", "Execution aborted by debugger step", []))))
    | SOME cb =>
        let
          val curDepth = List.length (!(#rawFrames (unVM vm)))
          val shouldStop =
            case !(#stepOverDepth (unVM vm)) of
              NONE => true
            | SOME d => curDepth <= d
        in
          if not shouldStop then ()
          else
            case cb (exp, dbgEnv) of
              StepContinue => (
                #stepHook (unVM vm) := NONE;
                #stepOverDepth (unVM vm) := NONE;
                refreshHasDebug vm
              )
            | StepInto => #stepOverDepth (unVM vm) := NONE
            | StepOver => #stepOverDepth (unVM vm) := SOME curDepth
            | StepAbort =>
                raise ExCondition (makeCond (clSym "SIMPLE-ERROR", "Execution aborted by debugger step", []))
        end

  fun emitTrace (vm : vm, line : string) : unit =
    case !(#traceOutHook (unVM vm)) of
      SOME f => f line
    | NONE => TextIO.print (line ^ "\n")

  fun isTracedName (vm : vm, nameOpt : C.fun_name option) : bool =
    case nameOpt of
      NONE => false
    | SOME nm => List.exists (fn x => C.funNameEq (x, nm)) (!(#tracedFuns (unVM vm)))

  fun signalCondition (vm : vm,
                       applyFn : value * value list * C.span -> value list,
                       condVal : value,
                       span : C.span) : value list =
    let
      val () =
        case #onSignal (!(#debug (unVM vm))) of
          SOME f => f (condVal, span)
        | NONE => ()
      val hooks = #hooks (unVM vm)
      val savedHandlers = #getHandlers hooks ()
      fun tryClusters [] = [VNil]
        | tryClusters (cluster :: outerClusters) =
            let
              fun tryCluster [] = tryClusters outerClusters
                | tryCluster ({condType, handler} :: rest) =
                    if condMatchesType (vm, applyFn, condVal, condType) then (
                      #setHandlers hooks outerClusters;
                      (ignore (applyFn (handler, [condVal], span));
                       #setHandlers hooks savedHandlers)
                      handle ex => (#setHandlers hooks savedHandlers; raise ex);
                      tryCluster rest
                    ) else
                      tryCluster rest
            in
              tryCluster cluster
            end
    in
      tryClusters savedHandlers
    end

  fun raiseErrorCondition (vm : vm,
                           applyFn : value * value list * C.span -> value list,
                           condVal : value,
                           span : C.span) : value list =
    let
      val _ = signalCondition (vm, applyFn, condVal, span)
    in
      case !(#debuggerHook (unVM vm)) of
        SOME dbgFn =>
          (case dbgFn (vm, condVal, activeRestarts vm) of
             SOME mv => mv
           | NONE => raise ExCondition condVal)
      | NONE => raise ExCondition condVal
    end


  type prim_ctx = {
    vm : vm,
    applyVal : value * value list * C.span -> value list,
    execPrim : string * value list * C.span -> value list,
    nm : string,
    span : C.span
  }

  val builtinPrimTable : (prim_ctx * value list -> value list) StringTable.table =
    let
      val tbl : (prim_ctx * value list -> value list) StringTable.table = StringTable.new 1024
      fun reg (name : string, f : prim_ctx * value list -> value list) : unit =
        StringTable.insert (tbl, name, f)
      fun errPrim (vm, applyVal, span, ty, msg) : 'a =
        let val cond = makeCond (clSym ty, msg, []) in
          ignore (raiseErrorCondition (vm, applyVal, cond, span));
          raise ExCondition cond
        end
      fun errTypePrim (vm, applyVal, span, msg, datum, expType) : 'a =
        let val cond = makeCond (clSym "TYPE-ERROR", msg, [("DATUM", datum), ("EXPECTED-TYPE", #sym (getSymCell (vm, clSym expType)))]) in
          ignore (raiseErrorCondition (vm, applyVal, cond, span));
          raise ExCondition cond
        end
      fun boolVal b = if b then VT else VNil
      fun iDivRoundMode (vm, applyVal, nm, span, mode : string, numVal : value, denVal : value) : value list =
        let
          fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
          fun extractNum (v : value) : Rational.t * bool * bool =
            case v of
              VFix z => (Rational.fromIntInf z, false, false)
            | VRat r => (r, false, false)
            | VSFloat x =>
                (case Rational.fromRealExact x of
                   SOME r => (r, true, true)
                 | NONE => err ("ARITHMETIC-ERROR", nm ^ ": non-finite float"))
            | VDFloat x =>
                (case Rational.fromRealExact x of
                   SOME r => (r, true, false)
                 | NONE => err ("ARITHMETIC-ERROR", nm ^ ": non-finite float"))
            | _ => err ("TYPE-ERROR", nm ^ ": expected real number")
          val (rNum, isFloat, isSF) = extractNum numVal
          val (rDen, isFloat2, isSF2) = extractNum denVal
          val () = if Rational.isZero rDen then err ("DIVISION-BY-ZERO", nm ^ ": division by zero") else ()
          val qRat = Rational./ (rNum, rDen)
          val qInt =
            case mode of
              "floor" => Rational.floor qRat
            | "ceiling" => Rational.ceil qRat
            | "truncate" => Rational.trunc qRat
            | _ => Rational.round qRat
          val remRat = Rational.- (rNum, Rational.* (Rational.fromIntInf qInt, rDen))
          val remVal =
            if isFloat orelse isFloat2 then
              let val rr = Rational.toReal remRat in
                if not isFloat andalso isSF2 orelse (isFloat andalso isSF andalso not (isFloat2 andalso not isSF2)) then
                  VSFloat (roundF32 rr)
                else VDFloat rr
              end
            else if Rational.isInt remRat then VFix (Rational.num remRat)
            else VRat remRat
        in
          [VFix qInt, remVal]
        end
      fun makeStreamCondFn (vm, applyVal, span) (ty, msg, slots) =
        let val c = makeCond (clSym ty, msg, slots) in
          ignore (raiseErrorCondition (vm, applyVal, c, span));
          ExCondition c
        end
      fun needStream (vm, applyVal, nm, span) v =
        case v of
          VOpaque (ExInterpStream s) => s
        | _ => errPrim (vm, applyVal, span, "TYPE-ERROR", nm ^ ": expected stream")
      fun resolveInStream (vm, applyVal, nm, span) v =
        case v of
          VNil => iCurStdIn vm
        | VT => iCurTermIo vm
        | VOpaque (ExInterpStream s) => s
        | _ => errPrim (vm, applyVal, span, "TYPE-ERROR", nm ^ ": expected input stream")
      fun resolveOutStream (vm, applyVal, nm, span) v =
        case v of
          VNil => iCurStdOut vm
        | VT => iCurTermIo vm
        | VOpaque (ExInterpStream s) => s
        | _ => errPrim (vm, applyVal, span, "TYPE-ERROR", nm ^ ": expected output stream")
    in
      reg ("$apply", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            f :: rest => 
              let
                fun gather [last] =
                      (case listToValues last of
                         SOME xs => xs
                       | NONE => err ("TYPE-ERROR", "apply: last argument must be a proper list"))
                  | gather (x :: xs) = x :: gather xs
                  | gather [] = []
              in
                applyVal (f, gather rest, span)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("apply", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            f :: rest => 
              let
                fun gather [last] =
                      (case listToValues last of
                         SOME xs => xs
                       | NONE => err ("TYPE-ERROR", "apply: last argument must be a proper list"))
                  | gather (x :: xs) = x :: gather xs
                  | gather [] = []
              in
                applyVal (f, gather rest, span)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$funcall", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            f :: rest => applyVal (f, rest, span)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("funcall", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            f :: rest => applyVal (f, rest, span)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$values-list", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [lst] => 
              (case listToValues lst of
                 SOME xs => xs
               | NONE => err ("TYPE-ERROR", "values-list: expected proper list"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("values-list", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [lst] => 
              (case listToValues lst of
                 SOME xs => xs
               | NONE => err ("TYPE-ERROR", "values-list: expected proper list"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("values", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            xs => xs
      );
      reg ("$handler-bind", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
          fun parseHandlerPairs (VNil, acc) = List.rev acc
            | parseHandlerPairs (VCons {car, cdr, ...}, acc) =
                (case !car of
                   VCons {car = tyVal, cdr = fnCell, ...} =>
                     let
                       val fnVal =
                         case !fnCell of
                           VCons {car = f, ...} => !f
                         | f => f
                       val tyRef =
                         case valueToSymCell (vm, !tyVal) of
                           SOME c =>
                             (case #sym c of
                                VNil => clSym "NIL"
                              | VT => clSym "T"
                              | VSym {pkg, name, ...} => {pkg = pkg, name = name}
                              | _ => clSym "T")
                         | NONE => err ("TYPE-ERROR", "$handler-bind: type specifier must be a symbol")
                     in
                       parseHandlerPairs (!cdr, {condType = tyRef, handler = fnVal} :: acc)
                     end
                 | _ => err ("TYPE-ERROR", "$handler-bind: expected handler pair"))
            | parseHandlerPairs _ = err ("TYPE-ERROR", "$handler-bind: handler list must be proper list")

        in
          case args of
            [hList, thunk] => 
              let
                val cluster = parseHandlerPairs (hList, [])
                val hooks = #hooks (unVM vm)
                val saved = #getHandlers hooks ()
                val () = #setHandlers hooks (cluster :: saved)
                fun pop () = #setHandlers hooks saved
              in
                (applyVal (thunk, [], span) before pop ())
                handle ex => (pop (); raise ex)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$restart-bind", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
          fun parseRestartSpecs (VNil, acc) : restart_frame list = List.rev acc
            | parseRestartSpecs (VCons {car, cdr, ...}, acc) =
                (case listToValues (!car) of
                   SOME (nmVal :: fnVal :: opts) =>
                     let
                       val nmRef =
                         case valueToSymCell (vm, nmVal) of
                           SOME c =>
                             (case #sym c of
                                VNil => clSym "NIL"
                              | VT => clSym "T"
                              | VSym {pkg, name, ...} => {pkg = pkg, name = name}
                              | _ => clSym "RESTART")
                         | NONE => err ("TYPE-ERROR", "$restart-bind: restart name must be a symbol")
                       val (interOpt, repOpt, testOpt) =
                         case opts of
                           [] => (NONE, NONE, NONE)
                         | [i] => (if isTruthy i then SOME i else NONE, NONE, NONE)
                         | [i, r] => (if isTruthy i then SOME i else NONE, if isTruthy r then SOME r else NONE, NONE)
                         | i :: r :: t :: _ =>
                             (if isTruthy i then SOME i else NONE,
                              if isTruthy r then SOME r else NONE,
                              if isTruthy t then SOME t else NONE)
                       val rf : restart_frame = {
                         name = nmRef,
                         function = fnVal,
                         interactive = interOpt,
                         report = repOpt,
                         test = testOpt,
                         conditions = ref []
                       }
                     in
                       parseRestartSpecs (!cdr, rf :: acc)
                     end
                 | _ => err ("TYPE-ERROR", "$restart-bind: invalid restart spec"))
            | parseRestartSpecs _ = err ("TYPE-ERROR", "$restart-bind: restart list must be proper list")

        in
          case args of
            [rList, thunk] => 
              let
                val cluster = parseRestartSpecs (rList, [])
                val hooks = #hooks (unVM vm)
                val saved = #getRestarts hooks ()
                val () = #setRestarts hooks (cluster :: saved)
                fun pop () = #setRestarts hooks saved
              in
                (applyVal (thunk, [], span) before pop ())
                handle ex => (pop (); raise ex)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$with-condition-restarts", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [condVal, rList, thunk] => 
              let
                val names =
                  case listToValues rList of
                    SOME xs => xs
                  | NONE => err ("TYPE-ERROR", "with-condition-restarts: expected list")
                val allR = activeRestarts vm
                val matched = List.filter (fn r =>
                  List.exists (fn n => symRefMatchesVal (vm, #name r, n)) names) allR
                val () = List.app (fn r => #conditions r := condVal :: !(#conditions r)) matched
                fun pop () =
                  List.app (fn r =>
                    #conditions r := List.filter (fn c => not (isEq (c, condVal))) (!(#conditions r))) matched
              in
                (applyVal (thunk, [], span) before pop ())
                handle ex => (pop (); raise ex)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$signal", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            datum :: _ => 
              let
                val c =
                  case datum of
                    VCondition _ => datum
                  | VStr (arr, _) => makeCond (clSym "SIMPLE-CONDITION", strToSml arr, [])
                  | VSym {pkg, name, ...} => makeCond ({pkg = pkg, name = name}, name, [])
                  | _ => makeCond (clSym "SIMPLE-CONDITION", valueToString datum, [])
              in
                signalCondition (vm, applyVal, c, span)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$error", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            datum :: _ => 
              let
                val c =
                  case datum of
                    VCondition _ => datum
                  | VStr (arr, _) => makeCond (clSym "SIMPLE-ERROR", strToSml arr, [])
                  | VSym {pkg, name, ...} => makeCond ({pkg = pkg, name = name}, name, [])
                  | _ => makeCond (clSym "SIMPLE-ERROR", valueToString datum, [])
              in
                raiseErrorCondition (vm, applyVal, c, span)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("error", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [datum] =>
              let
                val c =
                  case datum of
                    VCondition _ => datum
                  | VStr (arr, _) => makeCond (clSym "SIMPLE-ERROR", strToSml arr, [])
                  | VSym {pkg, name, ...} => makeCond ({pkg = pkg, name = name}, name, [])
                  | _ => makeCond (clSym "SIMPLE-ERROR", valueToString datum, [])
              in
                raiseErrorCondition (vm, applyVal, c, span)
              end
          | datum :: _ =>
              let
                val _ = tryLoadMissing vm
              in
                case getFun (vm, C.FunSym (clSym "ERROR")) of
                  SOME fv =>
                    (case fv of
                       VFun (FPrim _) =>
                         let
                           val c =
                             case datum of
                               VCondition _ => datum
                             | VStr (arr, _) => makeCond (clSym "SIMPLE-ERROR", strToSml arr, [])
                             | VSym {pkg, name, ...} => makeCond ({pkg = pkg, name = name}, name, [])
                             | _ => makeCond (clSym "SIMPLE-ERROR", valueToString datum, [])
                         in
                           raiseErrorCondition (vm, applyVal, c, span)
                         end
                     | _ => applyVal (fv, args, span))
                | NONE =>
                    let
                      val c =
                        case datum of
                          VCondition _ => datum
                        | VStr (arr, _) => makeCond (clSym "SIMPLE-ERROR", strToSml arr, [])
                        | VSym {pkg, name, ...} => makeCond ({pkg = pkg, name = name}, name, [])
                        | _ => makeCond (clSym "SIMPLE-ERROR", valueToString datum, [])
                    in
                      raiseErrorCondition (vm, applyVal, c, span)
                    end
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$cerror", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            continueMsg :: datum :: _ => 
              let
                val c =
                  case datum of
                    VCondition _ => datum
                  | VStr (arr, _) => makeCond (clSym "SIMPLE-ERROR", strToSml arr, [])
                  | VSym {pkg, name, ...} => makeCond ({pkg = pkg, name = name}, name, [])
                  | _ => makeCond (clSym "SIMPLE-ERROR", valueToString datum, [])
                val tok = allocUid ()
                val contRestart : restart_frame = {
                  name = clSym "CONTINUE",
                  function = VFun (FClosure {
                    id = 0, uid = allocUid (), name = SOME (C.FunSym (clSym "CONTINUE")),
                    spec = C.simpleLambdaSpec [],
                    body = C.Lit C.CNil,
                    env = IntMap.empty, blockEnv = IntMap.empty, tagEnv = IntMap.empty, span = span
                  }),
                  interactive = NONE,
                  report = SOME continueMsg,
                  test = NONE,
                  conditions = ref [c]
                }
                val hooks = #hooks (unVM vm)
                val saved = #getRestarts hooks ()
                val () = #setRestarts hooks ([contRestart] :: saved)
                fun pop () = #setRestarts hooks saved
                val _ = tok
              in
                (raiseErrorCondition (vm, applyVal, c, span) before pop ())
                handle ex => (pop (); raise ex)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$compute-restarts", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
          fun restartVisible (r : restart_frame, condOpt : value option) : bool =
            let
              val condOk =
                case (condOpt, !(#conditions r)) of
                  (NONE, _) => true
                | (SOME _, []) => true
                | (SOME c, cs) => List.exists (fn c2 => isEq (c, c2)) cs
              val testOk =
                case #test r of
                  NONE => true
                | SOME tFn =>
                    let val testArgs = case condOpt of NONE => [VNil] | SOME c => [c] in
                      isTruthy (primaryOf (applyVal (tFn, testArgs, span)))
                    end
            in
              condOk andalso testOk
            end

fun restartToValue (r : restart_frame) : value = internSym (vm, #name r)
        in
          case args of
            opt => 
              let
                val condOpt = case opt of [VNil] => NONE | [c] => SOME c | _ => NONE
                val vis = List.filter (fn r => restartVisible (r, condOpt)) (activeRestarts vm)
              in
                [valuesToList (List.map restartToValue vis)]
              end
        end
      );
      reg ("$find-restart", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
          fun restartVisible (r : restart_frame, condOpt : value option) : bool =
            let
              val condOk =
                case (condOpt, !(#conditions r)) of
                  (NONE, _) => true
                | (SOME _, []) => true
                | (SOME c, cs) => List.exists (fn c2 => isEq (c, c2)) cs
              val testOk =
                case #test r of
                  NONE => true
                | SOME tFn =>
                    let val testArgs = case condOpt of NONE => [VNil] | SOME c => [c] in
                      isTruthy (primaryOf (applyVal (tFn, testArgs, span)))
                    end
            in
              condOk andalso testOk
            end

fun restartToValue (r : restart_frame) : value = internSym (vm, #name r)
        in
          case args of
            nmVal :: opt => 
              let
                val condOpt = case opt of [VNil] => NONE | [c] => SOME c | _ => NONE
                val vis = List.filter (fn r => restartVisible (r, condOpt)) (activeRestarts vm)
                val found = List.find (fn r => symRefMatchesVal (vm, #name r, nmVal)) vis
              in
                case found of
                  SOME r => [restartToValue r]
                | NONE => [VNil]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$invoke-restart", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
          fun restartVisible (r : restart_frame, condOpt : value option) : bool =
            let
              val condOk =
                case (condOpt, !(#conditions r)) of
                  (NONE, _) => true
                | (SOME _, []) => true
                | (SOME c, cs) => List.exists (fn c2 => isEq (c, c2)) cs
              val testOk =
                case #test r of
                  NONE => true
                | SOME tFn =>
                    let val testArgs = case condOpt of NONE => [VNil] | SOME c => [c] in
                      isTruthy (primaryOf (applyVal (tFn, testArgs, span)))
                    end
            in
              condOk andalso testOk
            end

        in
          case args of
            nmVal :: restArgs => 
              let
                val vis = List.filter (fn r => restartVisible (r, NONE)) (activeRestarts vm)
              in
                case List.find (fn r => symRefMatchesVal (vm, #name r, nmVal)) vis of
                  SOME r => applyVal (#function r, restArgs, span)
                | NONE => err ("CONTROL-ERROR", "Restart " ^ valueToString nmVal ^ " is not active")
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$invoke-debugger", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [condVal] => 
              (case !(#debuggerHook (unVM vm)) of
                 SOME dbgFn =>
                   (case dbgFn (vm, condVal, activeRestarts vm) of
                      SOME mv => mv
                    | NONE => raise ExCondition condVal)
               | NONE => raise ExCondition condVal)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$make-condition", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            tyVal :: rest => 
              (case !(#makeConditionFn (unVM vm)) of
                 SOME mf =>
                   (case applyVal (mf, [tyVal, valuesToList rest], span) of
                      c :: _ => [c]
                    | [] => [VNil])
               | NONE =>
                   let
                     val tyRef =
                       case valueToSymCell (vm, tyVal) of
                         SOME c =>
                           (case #sym c of
                              VSym {pkg, name, ...} => {pkg = pkg, name = name}
                            | _ => clSym "CONDITION")
                       | NONE => err ("TYPE-ERROR", "$make-condition: type must be a symbol")
                     fun parsePairs [] = []
                       | parsePairs [_] = []
                       | parsePairs (k :: v :: xs) =
                           (case k of
                              VSym {name, ...} => (name, v) :: parsePairs xs
                            | _ => parsePairs xs)
                     val (msg, slots) =
                       case rest of
                         [VStr (arr, _)] => (strToSml arr, [])
                       | (VSym _ :: _) =>
                           let val ss = parsePairs rest in
                             (case List.find (fn (nm, _) => nm = "FORMAT-CONTROL") ss of
                                SOME (_, VStr (arr, _)) => strToSml arr
                              | _ => C.symRefToString tyRef,
                              ss)
                           end
                       | _ => (C.symRefToString tyRef, [])
                   in
                     [makeCond (tyRef, msg, slots)]
                   end)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$defun", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [nmVal, fnVal] => 
              (case valueToFunName (vm, nmVal) of
                 SOME fnm => (setFun (vm, fnm, fnVal); [nmVal])
               | NONE => err ("TYPE-ERROR", "$defun: expected function name"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$set-fdefinition", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [nmVal, fnVal] => 
              (case valueToFunName (vm, nmVal) of
                 SOME fnm => (setFun (vm, fnm, fnVal); [fnVal])
               | NONE =>
                   case valueToSymCell (vm, nmVal) of
                     SOME cell => (#funVal cell := SOME fnVal; [fnVal])
                   | NONE => err ("TYPE-ERROR", "$set-fdefinition: expected function name"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$fdefinition", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [nmVal] => 
              (case valueToFunName (vm, nmVal) of
                 SOME fnm =>
                   (case getFun (vm, fnm) of
                      SOME f => [f]
                    | NONE =>
                        (ignore (tryLoadMissing vm);
                         case getFun (vm, fnm) of
                           SOME f => [f]
                         | NONE => err ("UNDEFINED-FUNCTION", "Undefined function " ^ valueToString nmVal)))
               | NONE =>
                   case valueToSymCell (vm, nmVal) of
                     SOME cell =>
                       (case !(#funVal cell) of
                          SOME f => [f]
                        | NONE =>
                            (ignore (tryLoadMissing vm);
                             case !(#funVal cell) of
                               SOME f => [f]
                             | NONE => err ("UNDEFINED-FUNCTION", "Undefined function " ^ valueToString nmVal)))
                   | NONE => err ("TYPE-ERROR", "$fdefinition: expected function name"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$fboundp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [nmVal] => 
              (case valueToFunName (vm, nmVal) of
                 SOME fnm =>
                   (case getFun (vm, fnm) of
                      SOME _ => [VT]
                    | NONE => (ignore (tryLoadMissing vm); [boolVal (Option.isSome (getFun (vm, fnm)))]))
               | NONE =>
                   case valueToSymCell (vm, nmVal) of
                     SOME cell =>
                       (case !(#funVal cell) of
                          SOME _ => [VT]
                        | NONE => (ignore (tryLoadMissing vm); [boolVal (Option.isSome (!(#funVal cell)))]))
                   | NONE => err ("TYPE-ERROR", "$fboundp: expected function name"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$fmakunbound", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [nmVal] => 
              (case valueToFunName (vm, nmVal) of
                 SOME fnm => (clearFun (vm, fnm); [nmVal])
               | NONE =>
                   case valueToSymCell (vm, nmVal) of
                     SOME cell => (#funVal cell := NONE; [nmVal])
                   | NONE => err ("TYPE-ERROR", "$fmakunbound: expected function name"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$register-macro", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [symVal, _] => [symVal]
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$register-compiler-macro", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [nmVal, _] => [nmVal]
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$set-doc", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [_, _, docVal] => [docVal]
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$boundp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal] => 
              (case valueToSymCell (vm, symVal) of
                 SOME c =>
                   (case !(#value c) of
                      SOME _ => [VT]
                    | NONE => (ignore (tryLoadMissing vm); [boolVal (Option.isSome (!(#value c)))]))
               | NONE => err ("TYPE-ERROR", "$boundp: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$makunbound", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal] => 
              (case valueToSymCell (vm, symVal) of
                 SOME c =>
                   if !(#constant c) then err ("PROGRAM-ERROR", "Cannot makunbound constant")
                   else (#value c := NONE; [symVal])
               | NONE => err ("TYPE-ERROR", "$makunbound: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$symbol-value", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal] => 
              (case valueToSymCell (vm, symVal) of
                 SOME c =>
                   (case !(#value c) of
                      SOME v => [v]
                    | NONE =>
                        (ignore (tryLoadMissing vm);
                         case !(#value c) of
                           SOME v => [v]
                         | NONE => err ("UNBOUND-VARIABLE", "Unbound variable " ^ valueToString symVal)))
               | NONE => err ("TYPE-ERROR", "$symbol-value: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$set-symbol-value", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal, newVal] => 
              (case valueToSymCell (vm, symVal) of
                 SOME c =>
                   if !(#constant c) then err ("PROGRAM-ERROR", "Cannot set constant symbol")
                   else (#value c := SOME newVal; [newVal])
               | NONE => err ("TYPE-ERROR", "$set-symbol-value: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$proclaim-special", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal] => 
              (case valueToSymCell (vm, symVal) of
                 SOME c => (#special c := true; [symVal])
               | NONE => err ("TYPE-ERROR", "$proclaim-special: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$proclaim-inline", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [fnVal] => [fnVal]
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$proclaim-notinline", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [fnVal] => [fnVal]
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$proclaim-constant", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal, newVal] =>
              (case valueToSymCell (vm, symVal) of
                 SOME c =>
                   if !(#constant c) then
                     (case !(#value c) of
                        SOME cur =>
                          if isEql (cur, newVal) then [newVal]
                          else err ("PROGRAM-ERROR", "Cannot redefine constant symbol with non-EQL value")
                      | NONE => (#value c := SOME newVal; [newVal]))
                   else (#value c := SOME newVal; #constant c := true; [newVal])
               | NONE => err ("TYPE-ERROR", "$proclaim-constant: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("special-operator-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal] =>
              (case valueToSymRef symVal of
                 SOME {pkg = SOME p, name} =>
                   let
                     val isCl = (p = "COMMON-LISP")
                     val isSp = isCl andalso
                       (name = "BLOCK" orelse name = "CATCH" orelse name = "EVAL-WHEN" orelse name = "FLET"
                        orelse name = "FUNCTION" orelse name = "GO" orelse name = "IF" orelse name = "LABELS"
                        orelse name = "LET" orelse name = "LET*" orelse name = "LOAD-TIME-VALUE" orelse name = "LOCALLY"
                        orelse name = "MACROLET" orelse name = "MULTIPLE-VALUE-CALL" orelse name = "MULTIPLE-VALUE-PROG1"
                        orelse name = "PROGN" orelse name = "PROGV" orelse name = "QUOTE" orelse name = "RETURN-FROM"
                        orelse name = "SETQ" orelse name = "SYMBOL-MACROLET" orelse name = "TAGBODY" orelse name = "THE"
                        orelse name = "THROW" orelse name = "UNWIND-PROTECT")
                   in [boolVal isSp] end
               | SOME _ => [VNil]
               | NONE => err ("TYPE-ERROR", "special-operator-p: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$box", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v] => [VCons {id = allocUid (), car = ref v, cdr = ref VNil, host = ref NONE}]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$box-ref", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VCons {car, ...}] => [!car]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$box-set", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VCons {car, ...}, v] => (car := v; [v])

          (* Type predicates *)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("null", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VNil] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("not", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VNil] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("consp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VCons _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("atom", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VCons _] => [VNil]
          | [_] => [VT]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("listp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VNil] => [VT]
          | [VCons _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("symbolp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VNil] => [VT]
          | [VT] => [VT]
          | [VSym _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("keywordp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VSym {pkg = SOME "KEYWORD", ...}] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("numberp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v] => [boolVal (Option.isSome (classifyNum v))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("integerp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VFix _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("fixnump", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VFix z] => 
              [boolVal (z >= IntInf.~ (IntInf.pow (2, 62)) andalso z <= IntInf.pow (2, 62) - 1)]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("bignump", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VFix z] => 
              [boolVal (z < IntInf.~ (IntInf.pow (2, 62)) orelse z > IntInf.pow (2, 62) - 1)]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("ratiop", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VRat _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("rationalp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VFix _] => [VT]
          | [VRat _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("realp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v] => [boolVal (Option.isSome (numToRealVal v))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("floatp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VSFloat _] => [VT]
          | [VDFloat _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("short-float-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VSFloat _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("single-float-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VSFloat _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("double-float-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VDFloat _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("long-float-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VDFloat _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("complexp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VComp _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("characterp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("stringp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VStr _] => [VT]
          | [v] =>
              (case taggedClArray1dInfo v of
                 SOME (_, et) =>
                   [boolVal (et = "CHARACTER" orelse et = "BASE-CHAR" orelse et = "STANDARD-CHAR" orelse et = "EXTENDED-CHAR" orelse et = "NIL")]
               | NONE => [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("vectorp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v as VVec _] =>
              if isInterpStructInstance v then [VNil]
              else if isTaggedClArray v then
                [boolVal (Option.isSome (taggedClArray1dInfo v))]
              else [VT]
          | [VStr _] => [VT]
          | [VBitVec _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("bit-vector-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VBitVec _] => [VT]
          | [v] =>
              (case taggedClArray1dInfo v of
                 SOME (_, "BIT") => [VT]
               | _ => [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$cl-interp-tagged-array-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v] => [boolVal (isTaggedClArray v)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$struct-instance-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v] => [boolVal (isInterpStructInstance v)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("arrayp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v as VVec _] => if isInterpStructInstance v then [VNil] else [VT]
          | [VStr _] => [VT]
          | [VBitVec _] => [VT]
          | [VArray _] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("functionp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VFun _] => [VT]
          | [VOpaque (InterpClosInstance inst)] => 
              [boolVal (Option.isSome (!(#funcallable inst)))]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("hash-table-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VHashTab _] => [VT]
          | [VVec {elems, ...}] =>
              if Array.length elems = 7 then
                (case Array.sub (elems, 0) of
                   VSym {name = "%CL-HASH-TABLE", ...} => [VT]
                 | _ => [VNil])
              else [VNil]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("random-state-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpRandomState _)] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("compiled-function-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VFun (FPrim _)] => [VT]
          | [_] => [VNil]

          (* Equivalence & identity *)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("eq", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [a, b] => [boolVal (isEq (a, b))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("eql", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [a, b] => [boolVal (isEql (a, b))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("equal", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [a, b] => [boolVal (valueEq (a, b))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("equalp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [a, b] => [boolVal (isEqualp (a, b))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("identity", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [x] => [x]

          (* Conses & lists *)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("cons", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [a, b] => [VCons {id = allocUid (), car = ref a, cdr = ref b, host = ref NONE}]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("car", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VNil] => [VNil]
          | [VCons {car, ...}] => [!car]
          | [x] => err ("TYPE-ERROR", "car: expected list, got " ^ valueToString x)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("cdr", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VNil] => [VNil]
          | [VCons {cdr, ...}] => [!cdr]
          | [x] => err ("TYPE-ERROR", "cdr: expected list, got " ^ valueToString x)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("rplaca", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [cell as VCons {car, ...}, v] => (car := v; [cell])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("rplacd", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [cell as VCons {cdr, ...}, v] => (cdr := v; [cell])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("list", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            xs => [valuesToList xs]
      );
      reg ("list*", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            xs => 
              let
                fun mk [last] = last
                  | mk (x :: rest) = VCons {id = allocUid (), car = ref x, cdr = ref (mk rest), host = ref NONE}
                  | mk [] = VNil
              in
                [mk xs]
              end
      );
      reg ("length", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VNil] => [VFix 0]
          | [lst as VCons _] => 
              (case listToValues lst of
                 SOME xs => [VFix (IntInf.fromInt (List.length xs))]
               | NONE => errTypePrim (vm, applyVal, span, "length: dotted list", lst, "LIST"))
          | [v as VVec {elems, ...}] =>
              (case taggedClArray1dInfo v of
                 SOME (len, _) => [VFix (IntInf.fromInt len)]
               | NONE =>
                   if isTaggedClArray v then errTypePrim (vm, applyVal, span, "length: expected sequence", v, "SEQUENCE")
                   else [VFix (IntInf.fromInt (Array.length elems))])
          | [VStr (arr, _)] => [VFix (IntInf.fromInt (Array.length arr))]
          | [VBitVec {bits, ...}] => [VFix (IntInf.fromInt (Array.length bits))]
          | [v] => errTypePrim (vm, applyVal, span, "length: expected sequence", v, "SEQUENCE")
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("append", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [] => [VNil]
          | xs => 
              let
                fun app [] = VNil
                  | app [last] = last
                  | app (l :: rest) =
                      case listToValues l of
                        SOME elts =>
                          List.foldr (fn (e, acc) => VCons {id = allocUid (), car = ref e, cdr = ref acc, host = ref NONE})
                                     (app rest) elts
                      | NONE => err ("TYPE-ERROR", "append: expected proper list")
              in
                [app xs]
              end
        end
      );
      reg ("reverse", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
          fun fallback v =
            let
              val inSelf =
                case !(#rawFrames (unVM vm)) of
                  {name = SOME (C.FunSym sr), ...} :: _ => #name sr = "REVERSE"
                | _ => false
            in
              if inSelf then errTypePrim (vm, applyVal, span, "reverse: expected sequence", v, "SEQUENCE")
              else
                case getFun (vm, C.FunSym (clSym "REVERSE")) of
                  SOME fv => applyVal (fv, [v], span)
                | NONE => errTypePrim (vm, applyVal, span, "reverse: expected sequence", v, "SEQUENCE")
            end
        in
          case args of
            [VNil] => [VNil]
          | [lst as VCons _] =>
              (case listToValues lst of
                 SOME xs => [valuesToList (List.rev xs)]
               | NONE => err ("TYPE-ERROR", "reverse: expected proper list"))
          | [v as VVec {elems, ...}] =>
              if isTaggedClArray v orelse isInterpStructInstance v then fallback v
              else
                let
                  val n = Array.length elems
                  val out = Array.tabulate (n, fn i => Array.sub (elems, n - 1 - i))
                in
                  [VVec {id = allocUid (), elems = out}]
                end
          | [VStr (arr, _)] =>
              let
                val n = Array.length arr
                val out = Array.tabulate (n, fn i => Array.sub (arr, n - 1 - i))
              in
                [VStr (out, true)]
              end
          | [VBitVec {bits, ...}] =>
              let
                val n = Array.length bits
                val out = Array.tabulate (n, fn i => Array.sub (bits, n - 1 - i))
              in
                [VBitVec {id = allocUid (), bits = out}]
              end
          | [v] => fallback v
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("nreverse", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun fallback v =
            let
              val inSelf =
                case !(#rawFrames (unVM vm)) of
                  {name = SOME (C.FunSym sr), ...} :: _ => #name sr = "NREVERSE"
                | _ => false
            in
              if inSelf then errTypePrim (vm, applyVal, span, "nreverse: expected sequence", v, "SEQUENCE")
              else
                case getFun (vm, C.FunSym (clSym "NREVERSE")) of
                  SOME fv => applyVal (fv, [v], span)
                | NONE => errTypePrim (vm, applyVal, span, "nreverse: expected sequence", v, "SEQUENCE")
            end
        in
        case args of
          [VNil] => [VNil]
        | [lst as VCons _] =>
            let
              fun checkProper VNil = ()
                | checkProper (VCons {cdr, ...}) = checkProper (!cdr)
                | checkProper bad = errTypePrim (vm, applyVal, span, "nreverse: expected proper list", bad, "LIST")
              val () = checkProper lst
              fun rev (VNil, prev) = prev
                | rev (cur as VCons {cdr, ...}, prev) =
                    let val nxt = !cdr in
                      cdr := prev;
                      rev (nxt, cur)
                    end
                | rev (_, prev) = prev
            in
              [rev (lst, VNil)]
            end
        | [v as VVec {elems, ...}] =>
            if isTaggedClArray v orelse isInterpStructInstance v then
              fallback v
            else
              let
                fun swap (i, j) =
                  if i >= j then ()
                  else
                    let val tmp = Array.sub (elems, i) in
                      Array.update (elems, i, Array.sub (elems, j));
                      Array.update (elems, j, tmp);
                      swap (i + 1, j - 1)
                    end
              in
                swap (0, Array.length elems - 1);
                [v]
              end
        | [v as VStr (arr, _)] =>
            let
              fun swap (i, j) =
                if i >= j then ()
                else
                  let val tmp = Array.sub (arr, i) in
                    Array.update (arr, i, Array.sub (arr, j));
                    Array.update (arr, j, tmp);
                    swap (i + 1, j - 1)
                  end
            in
              swap (0, Array.length arr - 1);
              [v]
            end
        | [v as VBitVec {bits, ...}] =>
            let
              fun swap (i, j) =
                if i >= j then ()
                else
                  let val tmp = Array.sub (bits, i) in
                    Array.update (bits, i, Array.sub (bits, j));
                    Array.update (bits, j, tmp);
                    swap (i + 1, j - 1)
                  end
            in
              swap (0, Array.length bits - 1);
              [v]
            end
        | [v as VOpaque _] =>
            (case StringTable.find (#extraPrimTable (unVM vm), "$bridge-nreverse") of
               SOME f =>
                 (case f [v] of
                    PrimMV vs => vs
                  | PrimSignal cond => raiseErrorCondition (vm, applyVal, cond, span))
             | NONE => fallback v)
        | [v] => fallback v
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("nth", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [nVal, lst] =>
            let
              val n =
                case nVal of
                  VFix z =>
                    if z < 0 then errTypePrim (vm, applyVal, span, "nth: negative index", nVal, "UNSIGNED-BYTE")
                    else z
                | _ => errTypePrim (vm, applyVal, span, "nth: expected non-negative integer", nVal, "UNSIGNED-BYTE")
              fun lp (_, VNil) = [VNil]
                | lp (k, VCons {car, cdr, ...}) =
                    if k = 0 then [!car]
                    else lp (k - 1, !cdr)
                | lp (_, v) = errTypePrim (vm, applyVal, span, "nth: expected list", v, "LIST")
            in
              lp (n, lst)
            end
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("nthcdr", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [nVal, lst] =>
            let
              val n =
                case nVal of
                  VFix z =>
                    if z < 0 then errTypePrim (vm, applyVal, span, "nthcdr: negative index", nVal, "UNSIGNED-BYTE")
                    else z
                | _ => errTypePrim (vm, applyVal, span, "nthcdr: expected non-negative integer", nVal, "UNSIGNED-BYTE")
              fun lp (k, cur) =
                if k = 0 then [cur]
                else
                  case cur of
                    VNil => [VNil]
                  | VCons {cdr, ...} => lp (k - 1, !cdr)
                  | v => errTypePrim (vm, applyVal, span, "nthcdr: expected list", v, "LIST")
            in
              lp (n, lst)
            end
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("last", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          lst :: opt =>
            let
              val n =
                case opt of
                  [] => 1 : IntInf.int
                | [nv] =>
                    (case nv of
                       VFix z =>
                         if z < 0 then errTypePrim (vm, applyVal, span, "last: negative count", nv, "UNSIGNED-BYTE")
                         else z
                     | _ => errTypePrim (vm, applyVal, span, "last: expected non-negative integer", nv, "UNSIGNED-BYTE"))
                | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "last: too many args")
            in
              case lst of
                VNil => [VNil]
              | VCons _ =>
                  let
                    fun lenAndTail (VCons {cdr, ...}, c) = lenAndTail (!cdr, c + 1)
                      | lenAndTail (_, c) = c
                    val total = lenAndTail (lst, 0 : IntInf.int)
                    fun drop (cur, k) =
                      if k <= 0 then cur
                      else
                        case cur of
                          VCons {cdr, ...} => drop (!cdr, k - 1)
                        | _ => cur
                  in
                    [if n >= total then lst else drop (lst, total - n)]
                  end
              | _ => errTypePrim (vm, applyVal, span, "last: expected list", lst, "LIST")
            end
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("copy-list", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [VNil] => [VNil]
        | [lst as VCons _] =>
            let
              fun copy (VCons {car, cdr, ...}) =
                    VCons {id = allocUid (), car = ref (!car), cdr = ref (copy (!cdr)), host = ref NONE}
                | copy tail = tail
            in
              [copy lst]
            end
        | [v] => errTypePrim (vm, applyVal, span, "copy-list: expected list", v, "LIST")
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("endp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VNil] => [VT]
          | [VCons _] => [VNil]
          | [x] => err ("TYPE-ERROR", "endp: expected list, got " ^ valueToString x)

          (* Numeric tower *)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("+", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun foldBinNum (init : value, f : value * value -> value option, xs : value list) = let fun lp (acc, []) = [acc] | lp (acc, x :: rest) = case f (acc, x) of SOME r => lp (r, rest) | NONE => err ("TYPE-ERROR", nm ^ ": expected number") in lp (init, xs) end
        in
          case args of
            xs => foldBinNum (VFix 0, numAdd, xs)
        end
      );
      reg ("-", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun foldBinNum (init : value, f : value * value -> value option, xs : value list) = let fun lp (acc, []) = [acc] | lp (acc, x :: rest) = case f (acc, x) of SOME r => lp (r, rest) | NONE => err ("TYPE-ERROR", nm ^ ": expected number") in lp (init, xs) end
        in
          case args of
            [x] => 
              (case x of
                 VSFloat f => [VSFloat (Real.~ f)]
               | VDFloat f => [VDFloat (Real.~ f)]
               | VComp (re, im) =>
                   let
                     fun negRV (RInt z) = RInt (IntInf.~ z)
                       | negRV (RRat q) = RRat (Rational.~ q)
                       | negRV (RSFlo f) = RSFlo (Real.~ f)
                       | negRV (RDFlo f) = RDFlo (Real.~ f)
                   in
                     [makeComplexVal (negRV re, negRV im)]
                   end
               | _ =>
                   case numSub (VFix 0, x) of
                     SOME r => [r]
                   | NONE => err ("TYPE-ERROR", "-: expected number"))
          | x :: xs => foldBinNum (x, numSub, xs)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("*", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun foldBinNum (init : value, f : value * value -> value option, xs : value list) = let fun lp (acc, []) = [acc] | lp (acc, x :: rest) = case f (acc, x) of SOME r => lp (r, rest) | NONE => err ("TYPE-ERROR", nm ^ ": expected number") in lp (init, xs) end
        in
          case args of
            xs => foldBinNum (VFix 1, numMul, xs)
        end
      );
      reg ("/", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [x] => 
              (case numDiv (VFix 1, x) of
                 OK r => [r]
               | ERR e => err (e, "/: invalid operand"))
          | x :: xs => 
              let
                fun lp (acc, []) = [acc]
                  | lp (acc, y :: rest) =
                      case numDiv (acc, y) of
                        OK r => lp (r, rest)
                      | ERR e => err (e, "/: invalid operand")
              in
                lp (x, xs)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("1+", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [x] => 
              (case numAdd (x, VFix 1) of
                 SOME r => [r]
               | NONE => err ("TYPE-ERROR", "1+: expected number"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("1-", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [x] => 
              (case numSub (x, VFix 1) of
                 SOME r => [r]
               | NONE => err ("TYPE-ERROR", "1-: expected number"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("=", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            x :: xs => 
              let
                fun lp [] = [VT]
                  | lp (y :: rest) =
                      case numEq (x, y) of
                        SOME true => lp rest
                      | SOME false => [VNil]
                      | NONE => err ("TYPE-ERROR", "=: expected numbers")
              in
                lp xs
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("/=", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            xs => 
              let
                fun lp [] = [VT]
                  | lp (a :: rest) =
                      if List.exists (fn b =>
                           case numEq (a, b) of
                             SOME eq => eq
                           | NONE => err ("TYPE-ERROR", "/=: expected numbers")) rest
                      then [VNil]
                      else lp rest
              in
                lp xs
              end
        end
      );
      reg ("<", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun checkChain (cmp : order -> bool, xs : value list) : value list = case xs of [] => [VT] | [_] => [VT] | a :: (rest as b :: _) => (case realCompare (a, b) of SOME ord => if cmp ord then checkChain (cmp, rest) else [VNil] | NONE => err ("TYPE-ERROR", nm ^ ": expected real numbers"))
        in
          case args of
            xs => checkChain (fn ord => ord = LESS, xs)
        end
      );
      reg (">", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun checkChain (cmp : order -> bool, xs : value list) : value list = case xs of [] => [VT] | [_] => [VT] | a :: (rest as b :: _) => (case realCompare (a, b) of SOME ord => if cmp ord then checkChain (cmp, rest) else [VNil] | NONE => err ("TYPE-ERROR", nm ^ ": expected real numbers"))
        in
          case args of
            xs => checkChain (fn ord => ord = GREATER, xs)
        end
      );
      reg ("<=", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun checkChain (cmp : order -> bool, xs : value list) : value list = case xs of [] => [VT] | [_] => [VT] | a :: (rest as b :: _) => (case realCompare (a, b) of SOME ord => if cmp ord then checkChain (cmp, rest) else [VNil] | NONE => err ("TYPE-ERROR", nm ^ ": expected real numbers"))
        in
          case args of
            xs => checkChain (fn ord => ord <> GREATER, xs)
        end
      );
      reg (">=", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun checkChain (cmp : order -> bool, xs : value list) : value list = case xs of [] => [VT] | [_] => [VT] | a :: (rest as b :: _) => (case realCompare (a, b) of SOME ord => if cmp ord then checkChain (cmp, rest) else [VNil] | NONE => err ("TYPE-ERROR", nm ^ ": expected real numbers"))
        in
          case args of
            xs => checkChain (fn ord => ord <> LESS, xs)
        end
      );
      reg ("zerop", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [x] => 
              (case numEq (x, VFix 0) of
                 SOME b => [boolVal b]
               | NONE => err ("TYPE-ERROR", "zerop: expected number"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("plusp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [x] => 
              (case realCompare (x, VFix 0) of
                 SOME GREATER => [VT]
               | SOME _ => [VNil]
               | NONE => err ("TYPE-ERROR", "plusp: expected real number"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("minusp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [x] => 
              (case realCompare (x, VFix 0) of
                 SOME LESS => [VT]
               | SOME _ => [VNil]
               | NONE => err ("TYPE-ERROR", "minusp: expected real number"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("evenp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VFix z] => [boolVal (IntInf.rem (z, 2) = 0)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("oddp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VFix z] => [boolVal (IntInf.rem (z, 2) <> 0)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("abs", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [x] => 
              (case x of
                 VFix z => [VFix (IntInf.abs z)]
               | VRat r => [VRat (Rational.abs r)]
               | VSFloat r => [VSFloat (Real.abs r)]
               | VDFloat r => [VDFloat (Real.abs r)]
               | VComp (re, im) =>
                   let val m = Complex.abs {re = realValToDouble re, im = realValToDouble im} in
                     case (re, im) of
                       (RDFlo _, _) => [VDFloat m]
                     | (_, RDFlo _) => [VDFloat m]
                     | _ => [VSFloat (roundF32 m)]
                   end
               | _ => err ("TYPE-ERROR", "abs: expected number"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("min", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            x :: xs => 
              let
                fun isDF (VDFloat _) = true | isDF _ = false
                fun isSF (VSFloat _) = true | isSF _ = false
                fun promote (v, hasDF, hasSF) =
                  case numToRealVal v of
                    NONE => err ("TYPE-ERROR", "min: expected real number")
                  | SOME r =>
                      if hasDF then VDFloat (realValToDouble r)
                      else if hasSF then VSFloat (roundF32 (realValToDouble r))
                      else v
                fun lp (best, hasDF, hasSF, []) = [promote (best, hasDF, hasSF)]
                  | lp (best, hasDF, hasSF, y :: ys) =
                      case realCompare (y, best) of
                        SOME LESS => lp (y, hasDF orelse isDF y, hasSF orelse isSF y, ys)
                      | SOME _ => lp (best, hasDF orelse isDF y, hasSF orelse isSF y, ys)
                      | NONE => err ("TYPE-ERROR", "min: expected real numbers")
                val _ = case numToRealVal x of SOME _ => () | NONE => err ("TYPE-ERROR", "min: expected real number")
              in
                lp (x, isDF x, isSF x, xs)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("max", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            x :: xs => 
              let
                fun isDF (VDFloat _) = true | isDF _ = false
                fun isSF (VSFloat _) = true | isSF _ = false
                fun promote (v, hasDF, hasSF) =
                  case numToRealVal v of
                    NONE => err ("TYPE-ERROR", "max: expected real number")
                  | SOME r =>
                      if hasDF then VDFloat (realValToDouble r)
                      else if hasSF then VSFloat (roundF32 (realValToDouble r))
                      else v
                fun lp (best, hasDF, hasSF, []) = [promote (best, hasDF, hasSF)]
                  | lp (best, hasDF, hasSF, y :: ys) =
                      case realCompare (y, best) of
                        SOME GREATER => lp (y, hasDF orelse isDF y, hasSF orelse isSF y, ys)
                      | SOME _ => lp (best, hasDF orelse isDF y, hasSF orelse isSF y, ys)
                      | NONE => err ("TYPE-ERROR", "max: expected real numbers")
                val _ = case numToRealVal x of SOME _ => () | NONE => err ("TYPE-ERROR", "max: expected real number")
              in
                lp (x, isDF x, isSF x, xs)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("gcd", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
        in
          case args of
            xs => 
              [VFix (List.foldl (fn (v, acc) => gcdIntInf (acc, fixInt v)) 0 xs)]
        end
      );
      reg ("lcm", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
        in
          case args of
            xs => 
              [VFix (List.foldl (fn (v, acc) => lcmIntInf (acc, fixInt v)) 1 xs)]
        end
      );
      let
        fun regDivRound (name : string, mode : string, remOnly : bool) : unit =
          reg (name, fn ({vm, applyVal, execPrim, nm, span}, args) =>
            case (remOnly, args) of
              (false, [x]) => iDivRoundMode (vm, applyVal, nm, span, mode, x, VFix 1)
            | (false, [x, y]) => iDivRoundMode (vm, applyVal, nm, span, mode, x, y)
            | (true, [x, y]) => [List.nth (iDivRoundMode (vm, applyVal, nm, span, mode, x, y), 1)]
            | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm))
      in
        regDivRound ("floor", "floor", false);
        regDivRound ("ceiling", "ceiling", false);
        regDivRound ("truncate", "truncate", false);
        regDivRound ("round", "round", false);
        regDivRound ("mod", "floor", true);
        regDivRound ("rem", "truncate", true)
      end;
      reg ("ash", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun extractIntPair (a, b) = case (a, b) of (VFix x, VFix y) => (x, y) | _ => err ("TYPE-ERROR", nm ^ ": expected integers")
        in
          case args of
            [a, b] => 
              let
                val (z, sh) = extractIntPair (a, b)
              in
                if z = 0 then [VFix 0]
                else
                  let val shInt = IntInf.toInt sh in
                    if shInt >= 0 then [VFix (IntInf.<< (z, Word.fromInt shInt))]
                    else [VFix (IntInf.~>> (z, Word.fromInt (~shInt)))]
                  end handle Overflow =>
                    if sh < 0 then [VFix (if z < 0 then ~1 else 0)]
                    else err ("ARITHMETIC-ERROR", "ash: shift overflow")
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("logand", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun fixInt v = case v of VFix z => z | _ => errTypePrim (vm, applyVal, span, nm ^ ": expected integer, got " ^ valueToString v, v, "INTEGER")
        in
          case args of
            xs => 
              [VFix (List.foldl (fn (v, acc) => IntInf.andb (acc, fixInt v)) ~1 xs)]
        end
      );
      reg ("logior", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun fixInt v = case v of VFix z => z | _ => errTypePrim (vm, applyVal, span, nm ^ ": expected integer, got " ^ valueToString v, v, "INTEGER")
        in
          case args of
            xs => 
              [VFix (List.foldl (fn (v, acc) => IntInf.orb (acc, fixInt v)) 0 xs)]
        end
      );
      reg ("logxor", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun fixInt v = case v of VFix z => z | _ => errTypePrim (vm, applyVal, span, nm ^ ": expected integer, got " ^ valueToString v, v, "INTEGER")
        in
          case args of
            xs => 
              [VFix (List.foldl (fn (v, acc) => IntInf.xorb (acc, fixInt v)) 0 xs)]
        end
      );
      reg ("lognot", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun fixInt v = case v of VFix z => z | _ => errTypePrim (vm, applyVal, span, nm ^ ": expected integer, got " ^ valueToString v, v, "INTEGER")
        in
          case args of
            [v] => [VFix (IntInf.notb (fixInt v))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("logbitp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        in
          case args of
            [idxVal, nVal] => 
              let
                val idx = case idxVal of VFix x => x | _ => errTypePrim (vm, applyVal, span, "logbitp: expected non-negative integer index", idxVal, "UNSIGNED-BYTE")
                val n = case nVal of VFix y => y | _ => errTypePrim (vm, applyVal, span, "logbitp: expected integer", nVal, "INTEGER")
              in
                if idx < 0 then errTypePrim (vm, applyVal, span, "logbitp: negative bit index", idxVal, "UNSIGNED-BYTE")
                else
                  (let
                     val i = IntInf.toInt idx
                     val an = IntInf.abs n
                     val maxBit = if an = 0 then 0 else IntInf.log2 an + 2
                   in
                     if i > maxBit then [boolVal (n < 0)]
                     else [boolVal (IntInf.andb (IntInf.~>> (n, Word.fromInt i), 1) <> 0)]
                   end handle Overflow => [boolVal (n < 0)])
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("integer-length", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun fixInt v = case v of VFix z => z | _ => errTypePrim (vm, applyVal, span, nm ^ ": expected integer, got " ^ valueToString v, v, "INTEGER")
        in
          case args of
            [v] => 
              let
                val z = fixInt v
                val norm = if z < 0 then IntInf.notb z else z
                val len = if norm = 0 then 0 else IntInf.log2 norm + 1
              in
                [VFix (IntInf.fromInt len)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("numerator", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VFix z] => [VFix z]
          | [VRat r] => [VFix (Rational.num r)]
          | [v] => errTypePrim (vm, applyVal, span, "numerator: expected rational", v, "RATIONAL")
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("denominator", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VFix _] => [VFix 1]
          | [VRat r] => [VFix (Rational.den r)]
          | [v] => errTypePrim (vm, applyVal, span, "denominator: expected rational", v, "RATIONAL")
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("realpart", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        in
          case args of
            [v] => 
              (case numToComp v of
                 SOME (re, _, _, _) => [realValToValue re]
               | NONE => errTypePrim (vm, applyVal, span, "realpart: expected number", v, "NUMBER"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("imagpart", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        in
          case args of
            [v] => 
              (case v of
                 VComp (_, im) => [realValToValue im]
               | VSFloat f => [VSFloat (Real.copySign (0.0, f))]
               | VDFloat f => [VDFloat (Real.copySign (0.0, f))]
               | VFix _ => [VFix 0]
               | VRat _ => [VFix 0]
               | _ => errTypePrim (vm, applyVal, span, "imagpart: expected number", v, "NUMBER"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("complex", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            reVal :: rest => 
              let
                val imVal = case rest of [] => VFix 0 | [im] => im | _ => err ("PROGRAM-ERROR", "complex: too many args")
              in
                case (numToRealVal reVal, numToRealVal imVal) of
                  (SOME re, SOME im) => [makeComplexVal (re, im)]
                | _ => err ("TYPE-ERROR", "complex: expected real numbers")
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("float", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            xVal :: rest => 
              (case numToRealVal xVal of
                 NONE => err ("TYPE-ERROR", "float: expected real number")
               | SOME rx =>
                   case rest of
                     [] =>
                       (case rx of
                          RDFlo _ => [xVal]
                        | _ => [VSFloat (roundF32 (realValToDouble rx))])
                   | [VSFloat _] => [VSFloat (roundF32 (realValToDouble rx))]
                   | [VDFloat _] => [VDFloat (realValToDouble rx)]
                   | [_] => err ("TYPE-ERROR", "float: prototype must be a float")
                   | _ => err ("PROGRAM-ERROR", "float: too many args"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("rational", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [xVal] => 
              (case numToRealVal xVal of
                 NONE => err ("TYPE-ERROR", "rational: expected real number")
               | SOME rx =>
                   case realValToExactRat rx of
                     SOME q => [if Rational.isInt q then VFix (Rational.num q) else VRat q]
                   | NONE => err ("ARITHMETIC-ERROR", "rational: non-finite float"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("rationalize", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [xVal] => 
              (case numToRealVal xVal of
                 NONE => err ("TYPE-ERROR", "rationalize: expected real number")
               | SOME (RInt z) => [VFix z]
               | SOME (RRat q) => [VRat q]
               | SOME (RSFlo f) =>
                   (case Rational.fromRealExact f of
                      NONE => err ("ARITHMETIC-ERROR", "rationalize: non-finite float")
                    | SOME q =>
                        let
                          val lo = Real32.toLarge (Real32.nextAfter (Real32.fromLarge IEEEReal.TO_NEAREST f, Real32.negInf))
                          val hi = Real32.toLarge (Real32.nextAfter (Real32.fromLarge IEEEReal.TO_NEAREST f, Real32.posInf))
                          val eps =
                            case (Rational.fromRealExact lo, Rational.fromRealExact hi) of
                              (SOME qlo, SOME qhi) =>
                                Rational.* (Rational.min (Rational.abs (Rational.- (q, qlo)),
                                                          Rational.abs (Rational.- (qhi, q))),
                                            Rational.make (1, 2))
                            | _ => Rational.zero
                          val r = Option.getOpt (Rational.rationalizeExact (q, eps), q)
                        in
                          [if Rational.isInt r then VFix (Rational.num r) else VRat r]
                        end)
               | SOME (RDFlo f) =>
                   (case Rational.fromRealExact f of
                      NONE => err ("ARITHMETIC-ERROR", "rationalize: non-finite float")
                    | SOME q =>
                        let
                          val lo = Real.nextAfter (f, Real.negInf)
                          val hi = Real.nextAfter (f, Real.posInf)
                          val eps =
                            case (Rational.fromRealExact lo, Rational.fromRealExact hi) of
                              (SOME qlo, SOME qhi) =>
                                Rational.* (Rational.min (Rational.abs (Rational.- (q, qlo)),
                                                          Rational.abs (Rational.- (qhi, q))),
                                            Rational.make (1, 2))
                            | _ => Rational.zero
                          val r = Option.getOpt (Rational.rationalizeExact (q, eps), q)
                        in
                          [if Rational.isInt r then VFix (Rational.num r) else VRat r]
                        end))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("sqrt", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              (case v of
                 VFix z =>
                   if z >= 0 then
                     (case isExactSquare z of
                        SOME s => [VFix s]
                      | NONE => [VSFloat (roundF32 (Math.sqrt (Rational.toReal (Rational.fromIntInf z))))])
                   else
                     let val r = roundF32 (Math.sqrt (Rational.toReal (Rational.fromIntInf (IntInf.~ z)))) in
                       [VComp (RSFlo 0.0, RSFlo r)]
                     end
               | VRat q =>
                   if Rational.sign q >= 0 then
                     (case (isExactSquare (Rational.num q), isExactSquare (Rational.den q)) of
                        (SOME sn, SOME sd) => [makeRatVal (sn, sd)]
                      | _ => [VSFloat (roundF32 (Math.sqrt (Rational.toReal q)))])
                   else
                     let val r = roundF32 (Math.sqrt (~(Rational.toReal q))) in
                       [VComp (RSFlo 0.0, RSFlo r)]
                     end
               | VSFloat f =>
                   if Real.isNan f then [VSFloat f]
                   else if f >= 0.0 then [VSFloat (roundF32 (Math.sqrt f))]
                   else [VComp (RSFlo 0.0, RSFlo (roundF32 (Math.sqrt (~f))))]
               | VDFloat f =>
                   if Real.isNan f then [VDFloat f]
                   else if f >= 0.0 then [VDFloat (Math.sqrt f)]
                   else [VComp (RDFlo 0.0, RDFlo (Math.sqrt (~f)))]
               | VComp (re, im) =>
                   let
                     val isDF = (case (re, im) of (RDFlo _, _) => true | (_, RDFlo _) => true | _ => false)
                     val z = csqrt {re = realValToDouble re, im = realValToDouble im}
                   in
                     [toFloatResult (#re z, #im z, true, isDF)]
                   end
               | _ => err ("TYPE-ERROR", "sqrt: expected number"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("expt", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [a, b] => 
              (case (numToComp a, numToComp b) of
                 (SOME (r1, i1, isC1, isDF1), SOME (r2, i2, isC2, isDF2)) =>
                   let
                     val exactA = isExactRealVal r1 andalso isExactRealVal i1
                     val exactB = isExactRealVal r2 andalso isExactRealVal i2
                     val isDF = isDF1 orelse isDF2
                     val isComp = isC1 orelse isC2
                     fun checkFiniteVal v =
                       case v of
                         VDFloat f => if Real.isFinite f then [v] else err ("FLOATING-POINT-OVERFLOW", "expt: floating-point overflow")
                       | VSFloat f => if Real.isFinite f then [v] else err ("FLOATING-POINT-OVERFLOW", "expt: floating-point overflow")
                       | VComp (RDFlo r, RDFlo i) =>
                           if Real.isFinite r andalso Real.isFinite i then [v]
                           else err ("FLOATING-POINT-OVERFLOW", "expt: floating-point overflow")
                       | VComp (RSFlo r, RSFlo i) =>
                           if Real.isFinite r andalso Real.isFinite i then [v]
                           else err ("FLOATING-POINT-OVERFLOW", "expt: floating-point overflow")
                       | _ => [v]
                   in
                     if isZeroRealVal r2 andalso isZeroRealVal i2 then
                       if exactA andalso exactB then [VFix 1]
                       else if isComp then
                         if isDF then [VComp (RDFlo 1.0, RDFlo 0.0)]
                         else [VComp (RSFlo 1.0, RSFlo 0.0)]
                       else if isDF then [VDFloat 1.0]
                       else [VSFloat 1.0]
                     else if exactA andalso exactB andalso isExactZeroRealVal i2 andalso
                             (case r2 of RInt _ => true | _ => false) then
                       let val e = case r2 of RInt z => z | _ => 0 in
                         if isExactZeroRealVal i1 then
                           (let
                              val qa = realValToRational r1
                              val ei = IntInf.toInt e handle Overflow => raise Domain
                              val res = Rational.pow (qa, ei)
                            in
                              [if Rational.isInt res then VFix (Rational.num res) else VRat res]
                            end handle Rational.DivByZero => err ("DIVISION-BY-ZERO", "expt: zero to negative power")
                                     | Domain => err ("ARITHMETIC-ERROR", "expt: exponent too large"))
                         else
                           let
                             val neg = e < 0
                             val absN = IntInf.abs e
                             fun mulC ((x1, y1), (x2, y2)) =
                               (realValSub (realValMul (x1, x2), realValMul (y1, y2)),
                                realValAdd (realValMul (x1, y2), realValMul (y1, x2)))
                             fun lp (base, k, acc) =
                               if k = 0 then acc
                               else
                                 let val acc' = if IntInf.rem (k, 2) = 1 then mulC (acc, base) else acc in
                                   if k = 1 then acc'
                                   else lp (mulC (base, base), IntInf.quot (k, 2), acc')
                                 end
                             val (rr, ri) = lp ((r1, i1), absN, (RInt 1, RInt 0))
                             val res = makeComplexVal (rr, ri)
                           in
                             if neg then
                               case numDiv (VFix 1, res) of
                                 OK q => [q]
                               | ERR eTy => err (eTy, "expt: division error")
                             else [res]
                           end
                       end
                     else if isZeroRealVal r1 andalso isZeroRealVal i1 then
                       if realValCompare (r2, RInt 0) = SOME GREATER then
                         if exactA andalso exactB then [VFix 0]
                         else if isComp then
                           if isDF then [VComp (RDFlo 0.0, RDFlo 0.0)]
                           else [VComp (RSFlo 0.0, RSFlo 0.0)]
                         else if isDF then [VDFloat 0.0]
                         else [VSFloat 0.0]
                       else
                         err ("DIVISION-BY-ZERO", "expt: zero to non-positive power")
                     else
                       let
                         val z1c = {re = realValToDouble r1, im = realValToDouble i1}
                         val z2c = {re = realValToDouble r2, im = realValToDouble i2}
                         val w = cexp (Complex.mul (z2c, cln z1c))
                         val forceC = isC1 orelse isC2 orelse not (Real.== (#im w, 0.0))
                       in
                         if isExactZeroRealVal i1 andalso isExactZeroRealVal i2 andalso #re z1c >= 0.0 then
                           let val p = Math.pow (#re z1c, #re z2c) in
                             checkFiniteVal (if isDF then VDFloat p else VSFloat (roundF32 p))
                           end
                         else
                           checkFiniteVal (toFloatResult (#re w, #im w, forceC, isDF))
                       end
                   end
               | _ => err ("TYPE-ERROR", "expt: expected numbers"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("exp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              (case numToComp v of
                 SOME (re, im, isC, isDF) =>
                   let
                     val w = cexp {re = realValToDouble re, im = realValToDouble im}
                     val rv = toFloatResult (#re w, #im w, isC, isDF)
                   in
                     case rv of
                       VDFloat f => if Real.isFinite f then [rv] else err ("FLOATING-POINT-OVERFLOW", "exp: floating-point overflow")
                     | VSFloat f => if Real.isFinite f then [rv] else err ("FLOATING-POINT-OVERFLOW", "exp: floating-point overflow")
                     | VComp (RDFlo r, RDFlo i) =>
                         if Real.isFinite r andalso Real.isFinite i then [rv]
                         else err ("FLOATING-POINT-OVERFLOW", "exp: floating-point overflow")
                     | VComp (RSFlo r, RSFlo i) =>
                         if Real.isFinite r andalso Real.isFinite i then [rv]
                         else err ("FLOATING-POINT-OVERFLOW", "exp: floating-point overflow")
                     | _ => [rv]
                   end
               | NONE => err ("TYPE-ERROR", "exp: expected number"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("log", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              (case numToComp v of
                 SOME (re, im, isC, isDF) =>
                   if isZeroRealVal re andalso isZeroRealVal im then
                     err ("DIVISION-BY-ZERO", "log: logarithm of zero")
                   else
                     let val w = cln {re = realValToDouble re, im = realValToDouble im} in
                       [toFloatResult (#re w, #im w, isC, isDF)]
                     end
               | NONE => err ("TYPE-ERROR", "log: expected number"))
          | [v, base] => 
              let
                fun lnOne x =
                  case numToComp x of
                    SOME (re, im, isC, isDF) =>
                      if isZeroRealVal re andalso isZeroRealVal im then
                        err ("DIVISION-BY-ZERO", "log: logarithm of zero")
                      else
                        let val w = cln {re = realValToDouble re, im = realValToDouble im} in
                          toFloatResult (#re w, #im w, isC, isDF)
                        end
                  | NONE => err ("TYPE-ERROR", "log: expected number")
              in
                case numDiv (lnOne v, lnOne base) of
                  OK q => [q]
                | ERR eTy => err (eTy, "log: invalid base")
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("sin", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              (case numToComp v of
                 SOME (re, im, isC, isDF) =>
                   let val w = Complex.sin {re = realValToDouble re, im = realValToDouble im} in
                     [toFloatResult (#re w, #im w, isC, isDF)]
                   end
               | NONE => err ("TYPE-ERROR", "sin: expected number"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("cos", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              (case numToComp v of
                 SOME (re, im, isC, isDF) =>
                   let val w = Complex.cos {re = realValToDouble re, im = realValToDouble im} in
                     [toFloatResult (#re w, #im w, isC, isDF)]
                   end
               | NONE => err ("TYPE-ERROR", "cos: expected number"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("tan", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              (case numToComp v of
                 SOME (re, im, isC, isDF) =>
                   let val w = Complex.tan {re = realValToDouble re, im = realValToDouble im} in
                     [toFloatResult (#re w, #im w, isC, isDF)]
                   end
               | NONE => err ("TYPE-ERROR", "tan: expected number"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      let
        fun regTrans1 (name : string, f : Complex.t -> Complex.t) =
          reg (name, fn ({vm, applyVal, execPrim, nm, span}, args) =>
            case args of
              [v] =>
                (case numToComp v of
                   SOME (re, im, isC, isDF) =>
                     let
                       val w = f {re = realValToDouble re, im = realValToDouble im}
                       val rv = toFloatResult (#re w, #im w, isC, isDF)
                       val ok =
                         case rv of
                           VDFloat x => Real.isFinite x
                         | VSFloat x => Real.isFinite x
                         | VComp (RDFlo r, RDFlo i) => Real.isFinite r andalso Real.isFinite i
                         | VComp (RSFlo r, RSFlo i) => Real.isFinite r andalso Real.isFinite i
                         | _ => true
                     in
                       if ok then [rv]
                       else errPrim (vm, applyVal, span, "FLOATING-POINT-OVERFLOW", name ^ ": floating-point overflow")
                     end
                 | NONE => errTypePrim (vm, applyVal, span, name ^ ": expected number", v, "NUMBER"))
            | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
          )
      in
        regTrans1 ("asin", casin);
        regTrans1 ("acos", cacos);
        regTrans1 ("sinh", Complex.sinh);
        regTrans1 ("cosh", Complex.cosh);
        regTrans1 ("tanh", Complex.tanh);
        regTrans1 ("asinh", casinh);
        regTrans1 ("acosh", cacosh);
        regTrans1 ("atanh", catanh)
      end;
      reg ("atan", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [v] =>
            (case numToComp v of
               SOME (re, im, isC, isDF) =>
                 let val w = catan {re = realValToDouble re, im = realValToDouble im} in
                   [toFloatResult (#re w, #im w, isC, isDF)]
                 end
             | NONE => errTypePrim (vm, applyVal, span, "atan: expected number", v, "NUMBER"))
        | [yv, xv] =>
            (case (numToRealVal yv, numToRealVal xv) of
               (SOME ry, SOME rx) =>
                 let
                   val isDF = (case (yv, xv) of (VDFloat _, _) => true | (_, VDFloat _) => true | _ => false)
                   val r = Math.atan2 (realValToDouble ry, realValToDouble rx)
                 in
                   [if isDF then VDFloat r else VSFloat (roundF32 r)]
                 end
             | (NONE, _) => errTypePrim (vm, applyVal, span, "atan: expected real", yv, "REAL")
             | (_, NONE) => errTypePrim (vm, applyVal, span, "atan: expected real", xv, "REAL"))
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("make-random-state", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun resolveCur () =
            case getSpecial (vm, clSym "*RANDOM-STATE*") of
              SOME (VOpaque (InterpRandomState r)) => r
            | _ => defaultInterpRandomState
        in
          case args of
            [] => [VOpaque (InterpRandomState (ref (!(resolveCur ()))))]
          | [VNil] => [VOpaque (InterpRandomState (ref (!(resolveCur ()))))]
          | [VT] => [VOpaque (InterpRandomState (ref (Random.fromEntropy ())))]
          | [VSym {pkg = SOME "COMMON-LISP", name = "T", ...}] =>
              [VOpaque (InterpRandomState (ref (Random.fromEntropy ())))]
          | [VOpaque (InterpRandomState r)] =>
              [VOpaque (InterpRandomState (ref (!r)))]
          | [bad] =>
              errTypePrim (vm, applyVal, span, "make-random-state: expected NIL, T, or random-state",
                           bad, "(OR (MEMBER NIL T) RANDOM-STATE)")
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("random", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun resolveSt opt =
            case opt of
              NONE =>
                (case getSpecial (vm, clSym "*RANDOM-STATE*") of
                   SOME (VOpaque (InterpRandomState r)) => r
                 | _ => defaultInterpRandomState)
            | SOME (VOpaque (InterpRandomState r)) => r
            | SOME bad => errTypePrim (vm, applyVal, span, "random: expected random-state", bad, "RANDOM-STATE")
          fun runRand (lim, stOpt) =
            let val stRef = resolveSt stOpt in
              case lim of
                VFix z =>
                  if IntInf.<= (z, 0) then
                    errTypePrim (vm, applyVal, span, "random: limit must be positive",
                                 lim, "(OR (INTEGER 1 *) (FLOAT (0.0) *))")
                  else if IntInf.< (z, IntInf.<< (1, 0w62)) then
                    let val (w, g') = Random.below (Word64.fromLargeInt z) (!stRef) in
                      stRef := g';
                      [VFix (Word64.toLargeInt w)]
                    end
                  else
                    let
                      val bits = IntInf.log2 z + 64
                      fun drawBits (k, acc, g) =
                        if k <= 0 then (acc, g)
                        else
                          let
                            val (w, g') = Random.word64 g
                            val wi = Word64.toLargeInt w
                          in
                            drawBits (k - 64, IntInf.+ (IntInf.<< (acc, 0w64), wi), g')
                          end
                      val (raw, g') = drawBits (bits, 0, !stRef)
                      val () = stRef := g'
                    in
                      [VFix (IntInf.rem (raw, z))]
                    end
              | VSFloat f =>
                  if not (Real.isFinite f) orelse f <= 0.0 then
                    errTypePrim (vm, applyVal, span, "random: limit must be positive",
                                 lim, "(OR (INTEGER 1 *) (FLOAT (0.0) *))")
                  else
                    let
                      val (u, g') = Random.real (!stRef)
                      val r = roundF32 (u * f)
                    in
                      stRef := g';
                      [VSFloat (if r >= f then 0.0 else r)]
                    end
              | VDFloat f =>
                  if not (Real.isFinite f) orelse f <= 0.0 then
                    errTypePrim (vm, applyVal, span, "random: limit must be positive",
                                 lim, "(OR (INTEGER 1 *) (FLOAT (0.0) *))")
                  else
                    let
                      val (u, g') = Random.real (!stRef)
                      val r = u * f
                    in
                      stRef := g';
                      [VDFloat (if r >= f then 0.0 else r)]
                    end
              | _ =>
                  errTypePrim (vm, applyVal, span, "random: expected positive integer or float",
                               lim, "(OR (INTEGER 1 *) (FLOAT (0.0) *))")
            end
        in
          case args of
            [lim] => runRand (lim, NONE)
          | [lim, st] => runRand (lim, SOME st)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("char-code", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar c] => [VFix (IntInf.fromInt c)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("code-char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [v] => 
              (case v of
                 VFix z =>
                   (let val c = IntInf.toInt z in
                      if Utf8.isScalar c then [VChar c]
                      else [VNil]
                    end handle Overflow => [VNil])
               | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("char=", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            xs => 
              let
                fun needCh (VChar c) = c
                  | needCh v = err ("TYPE-ERROR", "char=: expected character, got " ^ valueToString v)
                val cps = List.map needCh xs
                fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a = b andalso lp r
              in
                if List.null cps then err ("PROGRAM-ERROR", "char=: expected at least 1 argument")
                else [boolVal (lp cps)]
              end
        end
      );
      reg ("char<", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            xs => 
              let
                fun needCh (VChar c) = c
                  | needCh v = err ("TYPE-ERROR", "char<: expected character, got " ^ valueToString v)
                val cps = List.map needCh xs
                fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a < b andalso lp r
              in
                if List.null cps then err ("PROGRAM-ERROR", "char<: expected at least 1 argument")
                else [boolVal (lp cps)]
              end
        end
      );
      reg ("char>", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            xs => 
              let
                fun needCh (VChar c) = c
                  | needCh v = err ("TYPE-ERROR", "char>: expected character, got " ^ valueToString v)
                val cps = List.map needCh xs
                fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a > b andalso lp r
              in
                if List.null cps then err ("PROGRAM-ERROR", "char>: expected at least 1 argument")
                else [boolVal (lp cps)]
              end
        end
      );
      reg ("char<=", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            xs => 
              let
                fun needCh (VChar c) = c
                  | needCh v = err ("TYPE-ERROR", "char<=: expected character, got " ^ valueToString v)
                val cps = List.map needCh xs
                fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a <= b andalso lp r
              in
                if List.null cps then err ("PROGRAM-ERROR", "char<=: expected at least 1 argument")
                else [boolVal (lp cps)]
              end
        end
      );
      reg ("char>=", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            xs => 
              let
                fun needCh (VChar c) = c
                  | needCh v = err ("TYPE-ERROR", "char>=: expected character, got " ^ valueToString v)
                val cps = List.map needCh xs
                fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a >= b andalso lp r
              in
                if List.null cps then err ("PROGRAM-ERROR", "char>=: expected at least 1 argument")
                else [boolVal (lp cps)]
              end
        end
      );
      reg ("char-upcase", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar c] => [VChar (CodePoint.toUpper c)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("char-downcase", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar c] => [VChar (CodePoint.toLower c)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [strV, idxVal] => 
              (case interpCharArrayOpt strV of
                 SOME arr =>
                   let val i = smallInt idxVal in
                     if i >= 0 andalso i < Array.length arr then [VChar (Array.sub (arr, i))]
                     else err ("TYPE-ERROR", "char: index out of bounds")
                   end
               | NONE => err ("TYPE-ERROR", "char: expected string"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("schar", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [strV, idxVal] => 
              (case interpCharArrayOpt strV of
                 SOME arr =>
                   let val i = smallInt idxVal in
                     if i >= 0 andalso i < Array.length arr then [VChar (Array.sub (arr, i))]
                     else err ("TYPE-ERROR", "schar: index out of bounds")
                   end
               | NONE => err ("TYPE-ERROR", "schar: expected string"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("set-char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [VStr (arr, _), idxVal, VChar ch] => 
              let val i = smallInt idxVal in
                if i >= 0 andalso i < Array.length arr then (Array.update (arr, i, ch); [VChar ch])
                else err ("TYPE-ERROR", "set-char: index out of bounds")
              end
          | [strV, idxVal, VChar ch] =>
              let val i = smallInt idxVal in
                if setTaggedClCharAt (strV, i, ch) then [VChar ch]
                else err ("TYPE-ERROR", "set-char: expected string or index out of bounds")
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("make-string", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [szVal] => 
              let val sz = smallInt szVal in
                if sz < 0 then err ("TYPE-ERROR", "make-string: negative size")
                else [VStr (Array.array (sz, Char.ord #" "), true)]
              end
          | [szVal, VChar ch] => 
              let val sz = smallInt szVal in
                if sz < 0 then err ("TYPE-ERROR", "make-string: negative size")
                else [VStr (Array.array (sz, ch), true)]
              end
          | szVal :: kws =>
              let
                val sz = smallInt szVal
                val () = if sz < 0 then err ("TYPE-ERROR", "make-string: negative size") else ()
                val fillCh = ref (Char.ord #" ")
                fun symNm (VSym {name, ...}) = name | symNm _ = ""
                fun parseKws [] = ()
                  | parseKws [_] = err ("PROGRAM-ERROR", "make-string: odd keyword arguments")
                  | parseKws (k :: v :: rest) =
                      (if symNm k = "INITIAL-ELEMENT" then
                         (case v of VChar c => fillCh := c | _ => err ("TYPE-ERROR", "make-string: :initial-element must be character"))
                       else ();
                       parseKws rest)
                val () = parseKws kws
              in
                [VStr (Array.array (sz, !fillCh), true)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("string=", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            s1 :: s2 :: kws => 
              let
                fun strDesig VNil = Array.fromList (Utf8.explode "NIL")
                  | strDesig VT = Array.fromList (Utf8.explode "T")
                  | strDesig (VSym {name, ...}) = Array.fromList (Utf8.explode name)
                  | strDesig (VChar c) = Array.fromList [c]
                  | strDesig v =
                      (case interpCharArrayOpt v of
                         SOME arr => arr
                       | NONE => err ("TYPE-ERROR", "string=: expected string designator, got " ^ valueToString v))
                val a1 = strDesig s1
                val a2 = strDesig s2
                val l1 = Array.length a1
                val l2 = Array.length a2
                val st1 = ref 0
                val en1 = ref l1
                val st2 = ref 0
                val en2 = ref l2
                fun symNm (VNil) = "NIL"
                  | symNm (VT) = "T"
                  | symNm (VSym {name, ...}) = name
                  | symNm _ = ""
                fun parseKws [] = ()
                  | parseKws [_] = err ("PROGRAM-ERROR", "string=: odd keyword arguments")
                  | parseKws (k :: v :: rest) =
                      let val kn = symNm k in
                        if kn = "START1" then st1 := smallInt v
                        else if kn = "END1" then (case v of VNil => () | _ => en1 := smallInt v)
                        else if kn = "START2" then st2 := smallInt v
                        else if kn = "END2" then (case v of VNil => () | _ => en2 := smallInt v)
                        else ();
                        parseKws rest
                      end
                val () = parseKws kws
                val i1 = Int.max (0, Int.min (l1, !st1))
                val e1 = Int.max (i1, Int.min (l1, !en1))
                val i2 = Int.max (0, Int.min (l2, !st2))
                val e2 = Int.max (i2, Int.min (l2, !en2))
                val n = e1 - i1
                fun lp k = k >= n orelse (Array.sub (a1, i1 + k) = Array.sub (a2, i2 + k) andalso lp (k + 1))
              in
                [boolVal (n = e2 - i2 andalso lp 0)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("string-equal", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            s1 :: s2 :: kws => 
              let
                fun strDesig VNil = Array.fromList (Utf8.explode "NIL")
                  | strDesig VT = Array.fromList (Utf8.explode "T")
                  | strDesig (VSym {name, ...}) = Array.fromList (Utf8.explode name)
                  | strDesig (VChar c) = Array.fromList [c]
                  | strDesig v =
                      (case interpCharArrayOpt v of
                         SOME arr => arr
                       | NONE => err ("TYPE-ERROR", "string-equal: expected string designator, got " ^ valueToString v))
                val a1 = strDesig s1
                val a2 = strDesig s2
                val l1 = Array.length a1
                val l2 = Array.length a2
                val st1 = ref 0
                val en1 = ref l1
                val st2 = ref 0
                val en2 = ref l2
                fun symNm (VNil) = "NIL"
                  | symNm (VT) = "T"
                  | symNm (VSym {name, ...}) = name
                  | symNm _ = ""
                fun parseKws [] = ()
                  | parseKws [_] = err ("PROGRAM-ERROR", "string-equal: odd keyword arguments")
                  | parseKws (k :: v :: rest) =
                      let val kn = symNm k in
                        if kn = "START1" then st1 := smallInt v
                        else if kn = "END1" then (case v of VNil => () | _ => en1 := smallInt v)
                        else if kn = "START2" then st2 := smallInt v
                        else if kn = "END2" then (case v of VNil => () | _ => en2 := smallInt v)
                        else ();
                        parseKws rest
                      end
                val () = parseKws kws
                val i1 = Int.max (0, Int.min (l1, !st1))
                val e1 = Int.max (i1, Int.min (l1, !en1))
                val i2 = Int.max (0, Int.min (l2, !st2))
                val e2 = Int.max (i2, Int.min (l2, !en2))
                val n = e1 - i1
                fun lp k =
                  k >= n orelse
                  (CaseFold.foldCodePoint (Array.sub (a1, i1 + k)) =
                   CaseFold.foldCodePoint (Array.sub (a2, i2 + k)) andalso lp (k + 1))
              in
                [boolVal (n = e2 - i2 andalso lp 0)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("string-upcase", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            s :: kws => 
              let
                fun strDesig VNil = Array.fromList (Utf8.explode "NIL")
                  | strDesig VT = Array.fromList (Utf8.explode "T")
                  | strDesig (VSym {name, ...}) = Array.fromList (Utf8.explode name)
                  | strDesig (VChar c) = Array.fromList [c]
                  | strDesig v =
                      (case interpCharArrayOpt v of
                         SOME arr => arr
                       | NONE => err ("TYPE-ERROR", "string-upcase: expected string designator"))
                val arr = strDesig s
                val n = Array.length arr
                val st = ref 0
                val en = ref n
                fun symNm (VSym {name, ...}) = name | symNm _ = ""
                fun parseKws [] = ()
                  | parseKws [_] = err ("PROGRAM-ERROR", "string-upcase: odd keyword arguments")
                  | parseKws (k :: v :: rest) =
                      (if symNm k = "START" then st := smallInt v
                       else if symNm k = "END" then (case v of VNil => () | _ => en := smallInt v)
                       else ();
                       parseKws rest)
                val () = parseKws kws
                val s0 = Int.max (0, Int.min (n, !st))
                val e0 = Int.max (s0, Int.min (n, !en))
                val out = Array.tabulate (n, fn i =>
                  let val c = Array.sub (arr, i) in
                    if i >= s0 andalso i < e0 then CodePoint.toUpper c else c
                  end)
              in
                [VStr (out, true)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("string-downcase", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            s :: kws => 
              let
                fun strDesig VNil = Array.fromList (Utf8.explode "NIL")
                  | strDesig VT = Array.fromList (Utf8.explode "T")
                  | strDesig (VSym {name, ...}) = Array.fromList (Utf8.explode name)
                  | strDesig (VChar c) = Array.fromList [c]
                  | strDesig v =
                      (case interpCharArrayOpt v of
                         SOME arr => arr
                       | NONE => err ("TYPE-ERROR", "string-downcase: expected string designator"))
                val arr = strDesig s
                val n = Array.length arr
                val st = ref 0
                val en = ref n
                fun symNm (VSym {name, ...}) = name | symNm _ = ""
                fun parseKws [] = ()
                  | parseKws [_] = err ("PROGRAM-ERROR", "string-downcase: odd keyword arguments")
                  | parseKws (k :: v :: rest) =
                      (if symNm k = "START" then st := smallInt v
                       else if symNm k = "END" then (case v of VNil => () | _ => en := smallInt v)
                       else ();
                       parseKws rest)
                val () = parseKws kws
                val s0 = Int.max (0, Int.min (n, !st))
                val e0 = Int.max (s0, Int.min (n, !en))
                val out = Array.tabulate (n, fn i =>
                  let val c = Array.sub (arr, i) in
                    if i >= s0 andalso i < e0 then CodePoint.toLower c else c
                  end)
              in
                [VStr (out, true)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("concatenate-strings", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            xs => 
              let
                fun asStr v =
                  case interpStrOpt v of
                    SOME s => s
                  | NONE => err ("TYPE-ERROR", "concatenate-strings: expected string, got " ^ valueToString v)
              in
                [makeStr (String.concat (List.map asStr xs))]
              end
        end
      );
      reg ("intern", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            args => 
              let
                val (strV, pkgOpt) =
                  case args of
                    [sv] => (sv, NONE)
                  | [sv, pv] => (sv, SOME pv)
                  | _ => err ("PROGRAM-ERROR", "intern: expected 1 or 2 arguments")
                val nameStr =
                  case interpStrOpt strV of
                    SOME s => s
                  | NONE => err ("TYPE-ERROR", "intern: expected string")
                val reg = #pkgReg (unVM vm)
                val pkg =
                  case pkgOpt of
                    NONE =>
                      (case getSpecial (vm, clSym "*PACKAGE*") of
                         SOME (VOpaque (ExInterpPkg pk)) => pk
                       | SOME VT => (case P.findPackage (reg, "T") of SOME pk => pk | NONE => P.clUserPackage reg)
                       | SOME (VSym {name, ...}) => (case P.findPackage (reg, normalizePkgName name) of SOME pk => pk | NONE => P.clUserPackage reg)
                       | SOME pv =>
                           (case interpStrOpt pv of
                              SOME s => (case P.findPackage (reg, normalizePkgName s) of SOME pk => pk | NONE => P.clUserPackage reg)
                            | NONE => P.clUserPackage reg)
                       | NONE => P.clUserPackage reg)
                  | SOME (VOpaque (ExInterpPkg pk)) => pk
                  | SOME pv =>
                      let
                        val nm =
                          case pv of
                            VNil => "NIL"
                          | VT => "T"
                          | VChar cp => Utf8.encode cp
                          | VSym {name, ...} => name
                          | _ =>
                              case interpStrOpt pv of
                                SOME s => s
                              | NONE => err ("PACKAGE-ERROR", "intern: invalid package designator")
                      in
                        case P.findPackage (reg, nm) of
                          SOME pk => pk
                        | NONE => err ("PACKAGE-ERROR", "intern: no such package: " ^ nm)
                      end
                val (sym, stOpt) =
                  P.intern (reg, nameStr, pkg)
                  handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)
                val sr =
                  if Sym.isNil sym then clSym "NIL"
                  else if Sym.isT sym then clSym "T"
                  else
                    case Sym.homePkgId sym of
                      NONE => {pkg = NONE, name = Sym.name sym}
                    | SOME pid =>
                        let
                          val pnm =
                            case List.find (fn pk => P.packageId pk = pid) (P.listAllPackages reg) of
                              SOME pk => P.packageName pk
                            | NONE =>
                                if pid = Sym.clPkgId then SOME "COMMON-LISP"
                                else if pid = Sym.clUserPkgId then SOME "COMMON-LISP-USER"
                                else if pid = Sym.keywordPkgId then SOME "KEYWORD"
                                else NONE
                        in
                          {pkg = pnm, name = Sym.name sym}
                        end
                val st =
                  case stOpt of
                    NONE => VNil
                  | SOME P.Internal => internSym (vm, kwSym "INTERNAL")
                  | SOME P.External => internSym (vm, kwSym "EXTERNAL")
                  | SOME P.Inherited => internSym (vm, kwSym "INHERITED")
              in
                [internSym (vm, sr), st]
              end
        end
      );
      reg ("symbol-name", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              (case valueToSymCell (vm, v) of
                 SOME c =>
                   (case #sym c of
                      VNil => [makeStr "NIL"]
                    | VT => [makeStr "T"]
                    | VSym {name, ...} => [makeStr name]
                    | _ => [makeStr ""])
               | NONE =>
                   (case v of
                      VSym {name, ...} => [makeStr name]
                    | _ => err ("TYPE-ERROR", "symbol-name: expected symbol")))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("gensym", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            opt => 
              let
                val prefix =
                  case opt of
                    [VStr (arr, _)] => strToSml arr
                  | _ => "G"
                val n = !(#gensymCounter (unVM vm))
              in
                #gensymCounter (unVM vm) := n + 1;
                [#sym (makeSymCell {pkg = NONE, name = prefix ^ Int.toString n})]
              end
      );
      reg ("make-symbol", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VStr (arr, _)] =>
              [#sym (makeSymCell {pkg = NONE, name = strToSml arr})]
          | [_] => err ("TYPE-ERROR", "make-symbol: expected string")
          | _ => err ("PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("vector", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            xs => [VVec {id = allocUid (), elems = Array.fromList xs}]
      );
      reg ("svref", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [VVec {elems, ...}, idxVal] => 
              let val i = smallInt idxVal in
                if i >= 0 andalso i < Array.length elems then [Array.sub (elems, i)]
                else err ("TYPE-ERROR", "svref: index out of bounds")
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("aref", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun isClArr elems =
            Array.length elems > 0 andalso
            (case Array.sub (elems, 0) of VSym {name = "%CL-ARRAY", ...} => true | _ => false)
          fun fallback () =
            case getFun (vm, C.FunSym (clSym "AREF")) of
              SOME fv => applyVal (fv, args, span)
            | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        in
          case args of
            [VVec {elems, ...}, VFix z] =>
              if isClArr elems then fallback ()
              else
                let val i = IntInf.toInt z handle Overflow => ~1 in
                  if i >= 0 andalso i < Array.length elems then [Array.sub (elems, i)]
                  else fallback ()
                end
          | [VStr (arr, _), VFix z] =>
              let val i = IntInf.toInt z handle Overflow => ~1 in
                if i >= 0 andalso i < Array.length arr then [VChar (Array.sub (arr, i))]
                else fallback ()
              end
          | [VBitVec {bits, ...}, VFix z] =>
              let val i = IntInf.toInt z handle Overflow => ~1 in
                if i >= 0 andalso i < Array.length bits then [VFix (if Array.sub (bits, i) then 1 else 0)]
                else fallback ()
              end
          | _ => fallback ()
        end
      );
      reg ("set-aref", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun isClArr elems =
            Array.length elems > 0 andalso
            (case Array.sub (elems, 0) of VSym {name = "%CL-ARRAY", ...} => true | _ => false)
          fun fallback () =
            case getFun (vm, C.FunSetf (clSym "AREF")) of
              SOME fv =>
                (case args of
                   arr :: idxArgs =>
                     let val rev = List.rev idxArgs in
                       case rev of
                         newVal :: restRev => applyVal (fv, newVal :: arr :: List.rev restRev, span)
                       | [] => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "set-aref: missing arguments")
                     end
                 | [] => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "set-aref: missing arguments"))
            | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        in
          case args of
            [VVec {elems, ...}, VFix z, v] =>
              if isClArr elems then fallback ()
              else
                let val i = IntInf.toInt z handle Overflow => ~1 in
                  if i >= 0 andalso i < Array.length elems then (Array.update (elems, i, v); [v])
                  else fallback ()
                end
          | [VStr (arr, _), VFix z, VChar ch] =>
              let val i = IntInf.toInt z handle Overflow => ~1 in
                if i >= 0 andalso i < Array.length arr then (Array.update (arr, i, ch); [VChar ch])
                else fallback ()
              end
          | [VBitVec {bits, ...}, VFix z, VFix b] =>
              let val i = IntInf.toInt z handle Overflow => ~1 in
                if i >= 0 andalso i < Array.length bits andalso (b = 0 orelse b = 1) then
                  (Array.update (bits, i, b = 1); [VFix b])
                else fallback ()
              end
          | _ => fallback ()
        end
      );
      reg ("make-hash-table", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun fallback () =
            case getFun (vm, C.FunSym (clSym "MAKE-HASH-TABLE")) of
              SOME fv => applyVal (fv, args, span)
            | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
          fun normTest v =
            case v of
              VSym {name = "EQ", ...} => SOME "eq"
            | VSym {name = "EQL", ...} => SOME "eql"
            | VSym {name = "EQUAL", ...} => SOME "equal"
            | VSym {name = "EQUALP", ...} => SOME "equalp"
            | VFun (FPrim "eq") => SOME "eq"
            | VFun (FPrim "eql") => SOME "eql"
            | VFun (FPrim "equal") => SOME "equal"
            | VFun (FPrim "equalp") => SOME "equalp"
            | _ => NONE
          fun parseKw ([], t, sz, rs, rt, rtR) = SOME (t, sz, rs, rt, rtR)
            | parseKw (VSym {pkg = SOME "KEYWORD", name = kw, ...} :: v :: rest, t, sz, rs, rt, rtR) =
                (case kw of
                   "TEST" => (case normTest v of SOME t' => parseKw (rest, t', sz, rs, rt, rtR) | NONE => NONE)
                 | "SIZE" =>
                     (case v of
                        VFix z =>
                          if z >= 0 then
                            (parseKw (rest, t, Int.max (1, IntInf.toInt z), rs, rt, rtR) handle Overflow => NONE)
                          else NONE
                      | _ => NONE)
                 | "REHASH-SIZE" =>
                     (case v of
                        VFix z => if z >= 1 then parseKw (rest, t, sz, v, rt, rtR) else NONE
                      | VSFloat r => if Real.> (r, 1.0) then parseKw (rest, t, sz, v, rt, rtR) else NONE
                      | VDFloat r => if Real.> (r, 1.0) then parseKw (rest, t, sz, v, rt, rtR) else NONE
                      | VRat q =>
                          let val r = Rational.toReal q in
                            if Real.> (r, 1.0) then parseKw (rest, t, sz, v, rt, rtR) else NONE
                          end
                      | _ => NONE)
                 | "REHASH-THRESHOLD" =>
                     let
                       val rOpt =
                         case v of
                           VFix z => SOME (Real.fromLargeInt z)
                         | VSFloat r => SOME r
                         | VDFloat r => SOME r
                         | VRat q => SOME (Rational.toReal q)
                         | _ => NONE
                     in
                       case rOpt of
                         SOME r =>
                           if Real.>= (r, 0.0) andalso Real.<= (r, 1.0) then
                             parseKw (rest, t, sz, rs, v, r)
                           else NONE
                       | NONE => NONE
                     end
                 | _ => NONE)
            | parseKw _ = NONE
        in
          case parseKw (args, "eql", 16, VDFloat 1.5, VDFloat 0.75, 0.75) of
            NONE => fallback ()
          | SOME (tStr, cap, rsVal, rtVal, rtR) =>
              let
                val id = allocUid ()
                val ht : native_ht = {
                  test = tStr,
                  cap = ref cap,
                  count = ref 0,
                  rehashSize = rsVal,
                  rehashThreshold = rtVal,
                  rehashThreshReal = rtR,
                  buckets = ref (Array.array (cap, []))
                }
                val () = #nativeHts (unVM vm) := IntMap.insert (!(#nativeHts (unVM vm)), id, ht)
              in
                [VHashTab {id = id, test = tStr, entries = ref []}]
              end
        end
      );
      reg ("gethash", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun fallback () =
            case getFun (vm, C.FunSym (clSym "GETHASH")) of
              SOME fv => applyVal (fv, args, span)
            | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
          fun doLookup (key, VHashTab {id, test, entries}, defVal) =
                let
                  val ht = ensureNativeHt (vm, id, test, entries)
                  val bArr = !(#buckets ht)
                  val idx = htBucketIdx (#test ht, key, !(#cap ht))
                  fun find [] = [defVal, VNil]
                    | find ((k, v) :: rest) =
                        if htMatch (#test ht, k, key) then [v, VT]
                        else find rest
                in
                  find (Array.sub (bArr, idx))
                end
            | doLookup _ = fallback ()
        in
          case args of
            [key, ht as VHashTab _] => doLookup (key, ht, VNil)
          | [key, ht as VHashTab _, defVal] => doLookup (key, ht, defVal)
          | _ => fallback ()
        end
      );
      reg ("set-gethash", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun fallback () =
            case getFun (vm, C.FunSetf (clSym "GETHASH")) of
              SOME fv =>
                (case args of
                   [k, ht, nv] => applyVal (fv, [nv, k, ht], span)
                 | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "set-gethash: expected 3 args"))
            | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        in
          case args of
            [key, VHashTab {id, test, entries}, newVal] =>
              let
                val ht = ensureNativeHt (vm, id, test, entries)
                val bArr = !(#buckets ht)
                val cap = !(#cap ht)
                val idx = htBucketIdx (#test ht, key, cap)
                val bucket = Array.sub (bArr, idx)
                val found = ref false
                fun upd [] = []
                  | upd ((pair as (k, _)) :: rest) =
                      if htMatch (#test ht, k, key) then (found := true; (k, newVal) :: rest)
                      else pair :: upd rest
                val bucket' = upd bucket
              in
                if !found then
                  Array.update (bArr, idx, bucket')
                else (
                  Array.update (bArr, idx, (key, newVal) :: bucket);
                  #count ht := !(#count ht) + 1;
                  if Real.> (Real.fromInt (!(#count ht)), Real.fromInt cap * #rehashThreshReal ht) then
                    htRehash ht
                  else ()
                );
                [newVal]
              end
          | _ => fallback ()
        end
      );
      reg ("remhash", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun fallback () =
            case getFun (vm, C.FunSym (clSym "REMHASH")) of
              SOME fv => applyVal (fv, args, span)
            | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        in
          case args of
            [key, VHashTab {id, test, entries}] =>
              let
                val ht = ensureNativeHt (vm, id, test, entries)
                val bArr = !(#buckets ht)
                val idx = htBucketIdx (#test ht, key, !(#cap ht))
                val removed = ref false
                fun rm [] = []
                  | rm ((pair as (k, _)) :: rest) =
                      if htMatch (#test ht, k, key) then (removed := true; rest)
                      else pair :: rm rest
                val bucket' = rm (Array.sub (bArr, idx))
              in
                if !removed then (
                  Array.update (bArr, idx, bucket');
                  #count ht := !(#count ht) - 1;
                  [VT]
                ) else [VNil]
              end
          | _ => fallback ()
        end
      );
      reg ("clrhash", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun fallback () =
            case getFun (vm, C.FunSym (clSym "CLRHASH")) of
              SOME fv => applyVal (fv, args, span)
            | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        in
          case args of
            [htVal as VHashTab {id, test, entries}] =>
              let
                val ht = ensureNativeHt (vm, id, test, entries)
              in
                Array.modify (fn _ => []) (!(#buckets ht));
                #count ht := 0;
                [htVal]
              end
          | _ => fallback ()
        end
      );
      reg ("hash-table-count", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [VHashTab {id, test, entries}] =>
            let val ht = ensureNativeHt (vm, id, test, entries) in
              [VFix (IntInf.fromInt (!(#count ht)))]
            end
        | _ =>
            (case getFun (vm, C.FunSym (clSym "HASH-TABLE-COUNT")) of
               SOME fv => applyVal (fv, args, span)
             | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm))
      );
      reg ("hash-table-test", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [VHashTab {id, test, entries}] =>
            let
              val ht = ensureNativeHt (vm, id, test, entries)
              val tSym = String.map Char.toUpper (#test ht)
            in
              [internSym (vm, clSym tSym)]
            end
        | _ =>
            (case getFun (vm, C.FunSym (clSym "HASH-TABLE-TEST")) of
               SOME fv => applyVal (fv, args, span)
             | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm))
      );
      reg ("hash-table-size", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [VHashTab {id, test, entries}] =>
            let val ht = ensureNativeHt (vm, id, test, entries) in
              [VFix (IntInf.fromInt (!(#cap ht)))]
            end
        | _ =>
            (case getFun (vm, C.FunSym (clSym "HASH-TABLE-SIZE")) of
               SOME fv => applyVal (fv, args, span)
             | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm))
      );
      reg ("hash-table-rehash-size", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [VHashTab {id, test, entries}] =>
            let val ht = ensureNativeHt (vm, id, test, entries) in
              [#rehashSize ht]
            end
        | _ =>
            (case getFun (vm, C.FunSym (clSym "HASH-TABLE-REHASH-SIZE")) of
               SOME fv => applyVal (fv, args, span)
             | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm))
      );
      reg ("hash-table-rehash-threshold", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [VHashTab {id, test, entries}] =>
            let val ht = ensureNativeHt (vm, id, test, entries) in
              [#rehashThreshold ht]
            end
        | _ =>
            (case getFun (vm, C.FunSym (clSym "HASH-TABLE-REHASH-THRESHOLD")) of
               SOME fv => applyVal (fv, args, span)
             | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm))
      );
      reg ("%ht-entries", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [VHashTab {id, test, entries}] =>
            let
              val ht = ensureNativeHt (vm, id, test, entries)
              val bArr = !(#buckets ht)
              val cap = !(#cap ht)
              val acc = ref []
              fun walk i =
                if i >= cap then ()
                else (
                  List.app (fn (k, v) =>
                    acc := VCons {id = allocUid (), car = ref k, cdr = ref v, host = ref NONE} :: !acc)
                    (Array.sub (bArr, i));
                  walk (i + 1)
                )
              val () = walk 0
            in
              [valuesToList (List.rev (!acc))]
            end
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("sxhash", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [v] =>
            let val h = Word.toInt (Word.andb (htHash ("equal", v), 0wx3FFFFFFF)) in
              [VFix (IntInf.fromInt h)]
            end
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("make-array", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
          fun fallback () =
            case getFun (vm, C.FunSym (clSym "MAKE-ARRAY")) of
              SOME fv => applyVal (fv, args, span)
            | NONE => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        in
          case args of
            [VFix z] =>
              if IntInf.>= (z, 0) then
                [VVec {id = allocUid (), elems = Array.array (IntInf.toInt z, VNil)}]
              else fallback ()
          | [VFix z, VSym {pkg = SOME "KEYWORD", name = "INITIAL-ELEMENT", ...}, initVal] =>
              if IntInf.>= (z, 0) then
                [VVec {id = allocUid (), elems = Array.array (IntInf.toInt z, initVal)}]
              else fallback ()
          | _ => fallback ()
        end
      );
      reg ("set-svref", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [VVec {elems, ...}, idxVal, v] => 
              let val i = smallInt idxVal in
                if i >= 0 andalso i < Array.length elems then (Array.update (elems, i, v); [v])
                else err ("TYPE-ERROR", "set-svref: index out of bounds")
              end
          | [VStr (arr, _), idxVal, VChar ch] => 
              let val i = smallInt idxVal in
                if i >= 0 andalso i < Array.length arr then (Array.update (arr, i, ch); [VChar ch])
                else err ("TYPE-ERROR", "set-svref: string index out of bounds")
              end
          | [VBitVec {bits, ...}, idxVal, VFix b] => 
              let val i = smallInt idxVal in
                if i >= 0 andalso i < Array.length bits andalso (b = 0 orelse b = 1) then
                  (Array.update (bits, i, b = 1); [VFix b])
                else err ("TYPE-ERROR", "set-svref: bit-vector index/value error")
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("write-to-string", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v as VOpaque (InterpClosInstance _)] =>
              (ignore (tryLoadMissing vm);
               case getFun (vm, C.FunSym (clSym "WRITE-TO-STRING")) of
                 SOME (fv as VFun (FClosure _)) => applyVal (fv, args, span)
               | _ => [makeStr (valueToString v)])
          | [v] => [makeStr (valueToString v)]
          | _ =>
              (ignore (tryLoadMissing vm);
               case getFun (vm, C.FunSym (clSym "WRITE-TO-STRING")) of
                 SOME (fv as VFun (FClosure _)) => applyVal (fv, args, span)
               | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm))
      );
      reg ("princ-to-string", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v as VOpaque (InterpClosInstance _)] =>
              (ignore (tryLoadMissing vm);
               case getFun (vm, C.FunSym (clSym "PRINC-TO-STRING")) of
                 SOME (fv as VFun (FClosure _)) => applyVal (fv, args, span)
               | _ => [makeStr (valueToString v)])
          | [v] =>
              (case interpStrOpt v of
                 SOME s => [makeStr s]
               | NONE => [makeStr (valueToString v)])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("prin1-to-string", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v as VOpaque (InterpClosInstance _)] =>
              (ignore (tryLoadMissing vm);
               case getFun (vm, C.FunSym (clSym "PRIN1-TO-STRING")) of
                 SOME (fv as VFun (FClosure _)) => applyVal (fv, args, span)
               | _ => [makeStr (valueToString v)])
          | [v] => [makeStr (valueToString v)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("pathnamep", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VPath _] => [VT]
          | [v as VVec _] => [boolVal (Option.isSome (pnVecKey v))]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("pathname", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v as VPath _] => [v]
          | [v as VVec _] => 
              (case pnVecNamestring v of
                 SOME s => [VPath s]
               | NONE => err ("TYPE-ERROR", "pathname: expected pathname designator"))
          | [v] => 
              (case iStreamPathOpt v of
                 SOME s => [VPath s]
               | NONE =>
                   (case interpStrOpt v of
                      SOME s => [VPath s]
                    | NONE => err ("TYPE-ERROR", "pathname: expected pathname designator")))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("namestring", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VPath s] => [makeStr s]
          | [v as VVec _] => 
              (case pnVecNamestring v of
                 SOME s => [makeStr s]
               | NONE => err ("TYPE-ERROR", "namestring: expected pathname designator"))
          | [v] => 
              (case iStreamPathOpt v of
                 SOME s => [makeStr s]
               | NONE =>
                   (case interpStrOpt v of
                      SOME s => [makeStr s]
                    | NONE => err ("TYPE-ERROR", "namestring: expected pathname designator")))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("probe-file", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val s =
                  case v of
                    VPath ps => ps
                  | _ =>
                      (case iStreamPathOpt v of
                         SOME ps => ps
                       | NONE =>
                           (case pnVecNamestring v of
                              SOME ps => ps
                            | NONE =>
                                (case interpStrOpt v of
                                   SOME ps => ps
                                 | NONE => err ("TYPE-ERROR", "probe-file: expected pathname designator"))))
                fun hasWild x = CharVector.exists (fn c => c = #"*") x
              in
                if hasWild s then [VNil]
                else
                  ((let
                      val full = OS.FileSys.fullPath s
                      val isD = OS.FileSys.isDir full handle OS.SysErr _ => false
                      val out = if isD andalso String.size full > 1 andalso String.sub (full, String.size full - 1) <> #"/"
                                then full ^ "/" else full
                    in
                      [VPath out]
                    end) handle OS.SysErr _ => [VNil])
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("truename", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val s =
                  case v of
                    VPath ps => ps
                  | _ =>
                      (case iStreamPathOpt v of
                         SOME ps => ps
                       | NONE =>
                           (case pnVecNamestring v of
                              SOME ps => ps
                            | NONE =>
                                (case interpStrOpt v of
                                   SOME ps => ps
                                 | NONE => err ("TYPE-ERROR", "truename: expected pathname designator"))))
              in
                if CharVector.exists (fn c => c = #"*") s then
                  raiseErrorCondition (vm, applyVal, makeCond (clSym "FILE-ERROR", "Wildcard not allowed in truename", [("PATHNAME", VPath s)]), span)
                else
                  ((let
                      val full = OS.FileSys.fullPath s
                      val isD = OS.FileSys.isDir full handle OS.SysErr _ => false
                      val out = if isD andalso String.size full > 1 andalso String.sub (full, String.size full - 1) <> #"/"
                                then full ^ "/" else full
                    in
                      [VPath out]
                    end)
                   handle OS.SysErr (msg, _) =>
                     raiseErrorCondition (vm, applyVal, makeCond (clSym "FILE-ERROR", "truename failed: " ^ msg, [("PATHNAME", VPath s)]), span))
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("directory", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            v :: _ => 
              let
                val s =
                  case v of
                    VPath ps => ps
                  | _ =>
                      (case pnVecNamestring v of
                         SOME ps => ps
                       | NONE =>
                           (case interpStrOpt v of
                              SOME ps => ps
                            | NONE => err ("TYPE-ERROR", "directory: expected pathname designator")))
                val absS =
                  if String.size s > 0 andalso String.sub (s, 0) = #"/" then s
                  else
                    let val cwd = OS.FileSys.getDir () in
                      if cwd = "/" then "/" ^ s else cwd ^ "/" ^ s
                    end
                val parts = pnSplitChar (#"/", String.substring (absS, 1, String.size absS - 1))
                val rev = List.rev parts
                val filePart = List.hd rev
                val dirSegs = List.filter (fn seg => seg <> "" andalso seg <> ".") (List.rev (List.tl rev))
                val (nmPat, tpPat) =
                  if filePart = "" then (NONE, NONE)
                  else
                    let
                      val n = String.size filePart
                      fun dotIdx i = if i <= 0 then NONE else if String.sub (filePart, i) = #"." then SOME i else dotIdx (i - 1)
                    in
                      case dotIdx (n - 1) of
                        NONE => (SOME filePart, NONE)
                      | SOME di => (SOME (String.substring (filePart, 0, di)), SOME (String.substring (filePart, di + 1, n - di - 1)))
                    end
                fun matchGlob (pat : string, txt : string) : bool =
                  let
                    val globs = pnSplitChar (#"*", pat)
                    fun hasPrefix (p, t) = String.size t >= String.size p andalso String.substring (t, 0, String.size p) = p
                    fun hasSuffix (p, t) = String.size t >= String.size p andalso String.substring (t, String.size t - String.size p, String.size p) = p
                    fun findSub (sub, startIdx, t) =
                      let val slen = String.size sub val tlen = String.size t in
                        if startIdx + slen > tlen then NONE
                        else if String.substring (t, startIdx, slen) = sub then SOME (startIdx + slen)
                        else findSub (sub, startIdx + 1, t)
                      end
                    fun midMatch ([], _) = true
                      | midMatch ([last], t) = hasSuffix (last, t)
                      | midMatch (g :: rest, t) =
                          case findSub (g, 0, t) of
                            SOME idx => midMatch (rest, String.substring (t, idx, String.size t - idx))
                          | NONE => false
                  in
                    case globs of
                      [] => txt = ""
                    | [exact] => txt = exact
                    | hd :: tl => hasPrefix (hd, txt) andalso midMatch (tl, String.substring (txt, String.size hd, String.size txt - String.size hd))
                  end
                fun matchCompPat (NONE, NONE) = true
                  | matchCompPat (NONE, SOME "") = true
                  | matchCompPat (SOME "*", _) = true
                  | matchCompPat (SOME pat, SOME txt) = matchGlob (pat, txt)
                  | matchCompPat (SOME pat, NONE) = matchGlob (pat, "")
                  | matchCompPat (NONE, SOME _) = false
                fun joinP (base, seg) = if base = "/" then "/" ^ seg else base ^ "/" ^ seg
                fun listEnts (dPath, onlyDirs) =
                  let
                    val ds = OS.FileSys.openDir dPath
                    fun lp acc =
                      case OS.FileSys.readDir ds of
                        NONE => (OS.FileSys.closeDir ds; List.rev acc)
                      | SOME e =>
                          if e = "." orelse e = ".." then lp acc
                          else if not onlyDirs then lp (e :: acc)
                          else
                            let
                              val p = joinP (dPath, e)
                              val isLnk = (OS.FileSys.isLink p) handle OS.SysErr _ => false
                              val isD = (not isLnk) andalso ((OS.FileSys.isDir p) handle OS.SysErr _ => false)
                            in
                              if isD then lp (e :: acc) else lp acc
                            end
                  in
                    lp [] handle exn => (OS.FileSys.closeDir ds handle _ => (); raise exn)
                  end handle OS.SysErr _ => []
                val wantDirsOnly = not (Option.isSome nmPat) andalso not (Option.isSome tpPat)
                fun collectLeaf (curDir, acc) =
                  if wantDirsOnly then
                    ((let
                        val full = OS.FileSys.fullPath curDir
                        val isD = OS.FileSys.isDir full handle OS.SysErr _ => false
                        val out = if full = "/" then "/" else full ^ "/"
                      in
                        if isD then out :: acc else acc
                      end) handle OS.SysErr _ => acc)
                  else
                    let
                      val ents = listEnts (curDir, false)
                      fun step (e, a) =
                        let
                          val n = String.size e
                          fun dIdx i = if i <= 0 then NONE else if String.sub (e, i) = #"." then SOME i else dIdx (i - 1)
                          val (en, et) =
                            case dIdx (n - 1) of
                              NONE => (SOME e, NONE)
                            | SOME di => (SOME (String.substring (e, 0, di)), SOME (String.substring (e, di + 1, n - di - 1)))
                        in
                          if matchCompPat (nmPat, en) andalso matchCompPat (tpPat, et) then
                            ((let
                                val full = OS.FileSys.fullPath (joinP (curDir, e))
                                val isD = OS.FileSys.isDir full handle OS.SysErr _ => false
                                val out = if isD andalso String.size full > 1 andalso String.sub (full, String.size full - 1) <> #"/"
                                          then full ^ "/" else full
                              in out :: a end) handle OS.SysErr _ => a)
                          else a
                        end
                    in
                      List.foldl step acc ents
                    end
                fun walk (curDir, [], acc) = collectLeaf (curDir, acc)
                  | walk (curDir, seg :: rest, acc) =
                      if seg = "**" then
                        let
                          val a0 = walk (curDir, rest, acc)
                          val subs = listEnts (curDir, true)
                        in
                          List.foldl (fn (sub, a) => walk (joinP (curDir, sub), "**" :: rest, a)) a0 subs
                        end
                      else if seg = ".." then walk (joinP (curDir, ".."), rest, acc)
                      else if CharVector.exists (fn c => c = #"*") seg then
                        let val subs = listEnts (curDir, true) in
                          List.foldl (fn (sub, a) => if matchGlob (seg, sub) then walk (joinP (curDir, sub), rest, a) else a) acc subs
                        end
                      else
                        let val next = joinP (curDir, seg) in
                          if ((OS.FileSys.isDir next) handle OS.SysErr _ => false) then walk (next, rest, acc) else acc
                        end
                val paths = ListSort.sortUnique String.compare (walk ("/", dirSegs, []))
              in
                [valuesToList (List.map VPath paths)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("ensure-directories-exist", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            v :: _ => 
              let
                val s =
                  case v of
                    VPath ps => ps
                  | _ =>
                      (case iStreamPathOpt v of
                         SOME ps => ps
                       | NONE =>
                           (case pnVecNamestring v of
                              SOME ps => ps
                            | NONE =>
                                (case interpStrOpt v of
                                   SOME ps => ps
                                 | NONE => err ("TYPE-ERROR", "ensure-directories-exist: expected pathname designator"))))
              in
                if CharVector.exists (fn c => c = #"*") s then
                  raiseErrorCondition (vm, applyVal, makeCond (clSym "FILE-ERROR", "Wildcard not allowed in ensure-directories-exist", [("PATHNAME", VPath s)]), span)
                else
                  let
                    val isAbs = String.size s > 0 andalso String.sub (s, 0) = #"/"
                    val trimmed = if isAbs then String.substring (s, 1, String.size s - 1) else s
                    val parts = pnSplitChar (#"/", trimmed)
                    val dirSegs = List.filter (fn seg => seg <> "" andalso seg <> ".") (List.rev (List.tl (List.rev parts)))
                    val created = ref false
                    fun mkStep (seg, cur) =
                      let
                        val next = if cur = "" then seg else if cur = "/" then "/" ^ seg else cur ^ "/" ^ seg
                        val ex = (OS.FileSys.isDir next) handle OS.SysErr _ => false
                      in
                        if ex then next
                        else
                          (OS.FileSys.mkDir next; created := true; next)
                          handle ex2 =>
                            if ((OS.FileSys.isDir next) handle OS.SysErr _ => false) then next
                            else raise ex2
                      end
                  in
                    (ignore (List.foldl mkStep (if isAbs then "/" else "") dirSegs);
                     [VPath s, boolVal (!created)])
                    handle OS.SysErr (msg, _) =>
                      raiseErrorCondition (vm, applyVal, makeCond (clSym "FILE-ERROR", "ensure-directories-exist failed: " ^ msg, [("PATHNAME", VPath s)]), span)
                  end
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("rename-file", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [oldV, newV] => 
              let
                fun asPS x =
                  case x of
                    VPath ps => ps
                  | _ =>
                      (case iStreamPathOpt x of
                         SOME ps => ps
                       | NONE =>
                           (case pnVecNamestring x of
                              SOME ps => ps
                            | NONE =>
                                (case interpStrOpt x of
                                   SOME ps => ps
                                 | NONE => err ("TYPE-ERROR", "rename-file: expected pathname designator"))))
                val oldS = asPS oldV
                val newS = asPS newV
                fun normD p =
                  if ((OS.FileSys.isDir p) handle OS.SysErr _ => false)
                     andalso String.size p > 1 andalso String.sub (p, String.size p - 1) <> #"/"
                  then p ^ "/" else p
              in
                ((let
                    val oldTrue = OS.FileSys.fullPath oldS
                    val () = OS.FileSys.rename {old = oldS, new = newS}
                    val newTrue = (OS.FileSys.fullPath newS) handle OS.SysErr _ => newS
                  in
                    [VPath newS, VPath (normD oldTrue), VPath (normD newTrue)]
                  end)
                 handle OS.SysErr (msg, _) =>
                   raiseErrorCondition (vm, applyVal, makeCond (clSym "FILE-ERROR", "rename-file failed: " ^ msg, [("PATHNAME", VPath oldS)]), span))
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("delete-file", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val s =
                  case v of
                    VPath ps => ps
                  | _ =>
                      (case iStreamPathOpt v of
                         SOME ps => ps
                       | NONE =>
                           (case pnVecNamestring v of
                              SOME ps => ps
                            | NONE =>
                                (case interpStrOpt v of
                                   SOME ps => ps
                                 | NONE => err ("TYPE-ERROR", "delete-file: expected pathname designator"))))
              in
                (OS.FileSys.remove s; [VT])
                handle OS.SysErr (msg, _) =>
                  raiseErrorCondition (vm, applyVal, makeCond (clSym "FILE-ERROR", "delete-file failed: " ^ msg, [("PATHNAME", VPath s)]), span)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("file-author", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val s =
                  case v of
                    VPath ps => ps
                  | _ =>
                      (case iStreamPathOpt v of
                         SOME ps => ps
                       | NONE =>
                           (case pnVecNamestring v of
                              SOME ps => ps
                            | NONE =>
                                (case interpStrOpt v of
                                   SOME ps => ps
                                 | NONE => err ("TYPE-ERROR", "file-author: expected pathname designator"))))
              in
                (let
                   val stOpt =
                     (SOME (Posix.FileSys.stat s))
                     handle OS.SysErr (msg, _) =>
                       (ignore (raiseErrorCondition (vm, applyVal, makeCond (clSym "FILE-ERROR", "file-author failed for " ^ s ^ ": " ^ msg, [("PATHNAME", VPath s)]), span));
                        NONE)
                 in
                   case stOpt of
                     NONE => [VNil]
                   | SOME st =>
                       ((let val pw = Posix.SysDB.getpwuid (Posix.FileSys.ST.uid st) in
                           [makeStr (Posix.SysDB.Passwd.name pw)]
                         end) handle OS.SysErr _ => [VNil])
                 end)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("file-write-date", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val s =
                  case v of
                    VPath ps => ps
                  | _ =>
                      (case iStreamPathOpt v of
                         SOME ps => ps
                       | NONE =>
                           (case pnVecNamestring v of
                              SOME ps => ps
                            | NONE =>
                                (case interpStrOpt v of
                                   SOME ps => ps
                                 | NONE => err ("TYPE-ERROR", "file-write-date: expected pathname designator"))))
              in
                ((let
                    val t = OS.FileSys.modTime s
                    val secs = IntInf.fromLarge (Time.toSeconds t)
                  in
                    [VFix (IntInf.+ (secs, IntInf.fromLarge 2208988800))]
                  end)
                 handle OS.SysErr (msg, _) =>
                   raiseErrorCondition (vm, applyVal, makeCond (clSym "FILE-ERROR", "file-write-date failed: " ^ msg, [("PATHNAME", VPath s)]), span))
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("user-homedir-pathname", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            _ => 
              let
                val home =
                  case OS.Process.getEnv "HOME" of
                    SOME h =>
                      if String.size h > 0 andalso String.sub (h, String.size h - 1) = #"/" then h else h ^ "/"
                  | NONE => "/"
              in
                [VPath home]
              end
          (* ---- CLOS %clos-* primitives (M17/M18) ---- *)
      );
      reg ("%clos-make-wrapper", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            args => 
              let
                val (clsObj, clsNameV, slotNamesV, updOpt) =
                  case args of
                    [a, b, c] => (a, b, c, NONE)
                  | [a, b, c, d] => (a, b, c, SOME d)
                  | _ => err ("PROGRAM-ERROR", "%clos-make-wrapper: expected 3 or 4 arguments")
                val slotsList =
                  case listToValues slotNamesV of
                    SOME xs => xs
                  | NONE => err ("TYPE-ERROR", "%clos-make-wrapper: slot-names must be a proper list")
                val uOpt = case updOpt of NONE => NONE | SOME VNil => NONE | SOME f => SOME f
                val w : clos_wrapper = {
                  id = allocUid (),
                  classObj = ref clsObj,
                  className = clsNameV,
                  slotNames = Vector.fromList slotsList,
                  obsolete = ref false,
                  updateFn = ref uOpt
                }
              in
                [VOpaque (InterpClosWrapper w)]
              end
        end
      );
      reg ("%clos-wrapper-id", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosWrapper w)] => [VFix (IntInf.fromInt (#id w))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-wrapper-obsolete-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosWrapper w)] => [boolVal (!(#obsolete w))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-mark-obsolete", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosWrapper w)] => (#obsolete w := true; [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-wrapper-class", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosWrapper w)] => [!(#classObj w)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-set-wrapper-class", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosWrapper w), cls] => (#classObj w := cls; [cls])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-wrapper-class-name", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosWrapper w)] => [#className w]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-wrapper-slot-names", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosWrapper w)] => 
              [valuesToList (Vector.foldr (op ::) [] (#slotNames w))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-set-wrapper-update-fn", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosWrapper w), fnV] => 
              (#updateFn w := (case fnV of VNil => NONE | _ => SOME fnV); [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-make-instance", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            args => 
              let
                val (wV, nV, fnOptV) =
                  case args of
                    [a, b] => (a, b, NONE)
                  | [a, b, c] => (a, b, SOME c)
                  | _ => err ("PROGRAM-ERROR", "%clos-make-instance: expected 2 or 3 arguments")
                val w =
                  case wV of
                    VOpaque (InterpClosWrapper wr) => wr
                  | _ => err ("TYPE-ERROR", "%clos-make-instance: expected wrapper")
                val nSlots = Int.max (0, smallInt nV)
                val fOpt = case fnOptV of NONE => NONE | SOME VNil => NONE | SOME f => SOME f
                val inst : clos_instance = {
                  id = allocUid (),
                  wrapper = ref w,
                  slots = ref (Array.array (nSlots, VOpaque InterpUnboundSlot)),
                  funcallable = ref fOpt
                }
              in
                [VOpaque (InterpClosInstance inst)]
              end
        end
      );
      reg ("%clos-instance-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosInstance _)] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-ensure-current", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosInstance inst)] => 
              let
                val w = !(#wrapper inst)
                val w' =
                  if !(#obsolete w) then
                    (case !(#updateFn w) of
                       SOME f => (ignore (applyVal (f, [VOpaque (InterpClosInstance inst)], span)); !(#wrapper inst))
                     | NONE => w)
                  else w
              in
                [VOpaque (InterpClosWrapper w')]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-instance-wrapper", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosInstance inst)] => [VOpaque (InterpClosWrapper (!(#wrapper inst)))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-instance-class", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosInstance inst)] => 
              let
                val w = !(#wrapper inst)
                val w' =
                  if !(#obsolete w) then
                    (case !(#updateFn w) of
                       SOME f => (ignore (applyVal (f, [VOpaque (InterpClosInstance inst)], span)); !(#wrapper inst))
                     | NONE => w)
                  else w
              in
                [!(#classObj w')]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-instance-slot-count", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosInstance inst)] => 
              [VFix (IntInf.fromInt (Array.length (!(#slots inst))))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-slot-index", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosWrapper w), symV] => 
              let
                val names = #slotNames w
                val n = Vector.length names
                fun lp i =
                  if i >= n then VNil
                  else if isEq (Vector.sub (names, i), symV) then VFix (IntInf.fromInt i)
                  else lp (i + 1)
              in
                [lp 0]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-slot-ref-or", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [VOpaque (InterpClosInstance inst), idxV, fallback] => 
              let
                val arr = !(#slots inst)
                val idx = smallInt idxV
              in
                if idx < 0 orelse idx >= Array.length arr then
                  err ("CELL-ERROR", "%clos-slot-ref-or: slot index out of range")
                else
                  case Array.sub (arr, idx) of
                    VOpaque InterpUnboundSlot => [fallback]
                  | v => [v]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%clos-slot-set-at", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [VOpaque (InterpClosInstance inst), idxV, v] => 
              let
                val arr = !(#slots inst)
                val idx = smallInt idxV
              in
                if idx < 0 orelse idx >= Array.length arr then
                  err ("CELL-ERROR", "%clos-slot-set-at: slot index out of range")
                else (Array.update (arr, idx, v); [v])
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%clos-slot-boundp-at", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [VOpaque (InterpClosInstance inst), idxV] => 
              let
                val arr = !(#slots inst)
                val idx = smallInt idxV
              in
                if idx < 0 orelse idx >= Array.length arr then [VNil]
                else
                  case Array.sub (arr, idx) of
                    VOpaque InterpUnboundSlot => [VNil]
                  | _ => [VT]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%clos-slot-makunbound-at", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [v as VOpaque (InterpClosInstance inst), idxV] => 
              let
                val arr = !(#slots inst)
                val idx = smallInt idxV
              in
                if idx < 0 orelse idx >= Array.length arr then
                  err ("CELL-ERROR", "%clos-slot-makunbound-at: slot index out of range")
                else
                  (Array.update (arr, idx, VOpaque InterpUnboundSlot);
                   [v])
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%clos-reset-slots", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [v as VOpaque (InterpClosInstance inst), VOpaque (InterpClosWrapper newW), newLenV, alistV] => 
              let
                val n = Int.max (0, smallInt newLenV)
                val arr = Array.array (n, VOpaque InterpUnboundSlot)
                val pairs =
                  case listToValues alistV of
                    SOME xs => xs
                  | NONE => err ("TYPE-ERROR", "%clos-reset-slots: expected alist")
                val () =
                  List.app (fn pr =>
                    case pr of
                      VCons {car, cdr, ...} =>
                        let val idx = smallInt (!car) in
                          if idx >= 0 andalso idx < n then Array.update (arr, idx, !cdr)
                          else err ("CELL-ERROR", "%clos-reset-slots: index out of range")
                        end
                    | _ => err ("TYPE-ERROR", "%clos-reset-slots: expected cons pair")) pairs
              in
                #slots inst := arr;
                #wrapper inst := newW;
                [v]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%clos-set-funcallable-fn", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v as VOpaque (InterpClosInstance inst), fnV] => 
              (#funcallable inst := (case fnV of VNil => NONE | _ => SOME fnV); [v])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-funcallable-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosInstance inst)] => 
              [boolVal (Option.isSome (!(#funcallable inst)))]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-make-pic4", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [arV, resFn] => 
              let
                val p : clos_pic4 = {
                  id = allocUid (),
                  arity = smallInt arV,
                  keys = Array.array (4, Vector.fromList []),
                  fns = Array.array (4, NONE),
                  nextSlot = ref 0,
                  resolve = resFn
                }
              in
                [VOpaque (InterpClosPic4 p)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%clos-invalidate-pic4", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (InterpClosPic4 p)] => 
              let
                fun clr i =
                  if i >= 4 then ()
                  else (Array.update (#keys p, i, Vector.fromList []);
                        Array.update (#fns p, i, NONE);
                        clr (i + 1))
              in
                clr 0;
                #nextSlot p := 0;
                [VNil]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%clos-pic4-dispatch", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            VOpaque (InterpClosPic4 p) :: pArgs => 
              let
                fun keyOfVal v =
                  case v of
                    VOpaque (InterpClosInstance inst) =>
                      let
                        val w = !(#wrapper inst)
                        val w' =
                          if !(#obsolete w) then
                            (case !(#updateFn w) of
                               SOME f => (ignore (applyVal (f, [v], span)); !(#wrapper inst))
                             | NONE => w)
                          else w
                      in
                        #id w'
                      end
                  | VNil => ~10
                  | VT => ~11
                  | VFix _ => ~12
                  | VRat _ => ~13
                  | VSFloat _ => ~14
                  | VDFloat _ => ~15
                  | VComp _ => ~16
                  | VChar _ => ~17
                  | VSym _ => ~18
                  | VStr _ => ~19
                  | VCons _ => ~20
                  | VVec _ => ~21
                  | VBitVec _ => ~22
                  | VArray _ => ~23
                  | VHashTab _ => ~24
                  | VFun _ => ~25
                  | VPath _ => ~26
                  | VCondition _ => ~9999
                  | VOpaque _ => ~9999 (* uncacheable *)
                val ar = #arity p
                val n = List.length pArgs
                fun vecEq (a, b) =
                  Vector.length a = Vector.length b andalso
                  let fun lp i = i >= Vector.length a orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso lp (i + 1))
                  in lp 0 end
              in
                if ar < 0 orelse n < ar then
                  let val rfn = case applyVal (#resolve p, [valuesToList pArgs], span) of f :: _ => f | [] => VNil in
                    applyVal (rfn, pArgs, span)
                  end
                else
                  let
                    val ks = Vector.tabulate (ar, fn i => keyOfVal (List.nth (pArgs, i)))
                    val uncacheable = Vector.exists (fn k => k = ~9999) ks
                  in
                    if uncacheable then
                      let val rfn = case applyVal (#resolve p, [valuesToList pArgs], span) of f :: _ => f | [] => VNil in
                        applyVal (rfn, pArgs, span)
                      end
                    else
                      let
                        val keysArr = #keys p
                        val fnsArr = #fns p
                        fun scan i =
                          if i >= 4 then NONE
                          else if Option.isSome (Array.sub (fnsArr, i)) andalso vecEq (Array.sub (keysArr, i), ks) then
                            Array.sub (fnsArr, i)
                          else scan (i + 1)
                      in
                        case scan 0 of
                          SOME f => applyVal (f, pArgs, span)
                        | NONE =>
                            let
                              val rfn = case applyVal (#resolve p, [valuesToList pArgs], span) of f :: _ => f | [] => VNil
                              val slot = !(#nextSlot p)
                            in
                              Array.update (keysArr, slot, ks);
                              Array.update (fnsArr, slot, SOME rfn);
                              #nextSlot p := (slot + 1) mod 4;
                              applyVal (rfn, pArgs, span)
                            end
                      end
                  end
              end

          (* ---- Condition hooks ---- *)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$set-cond-hooks", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [sfV, mfV] => 
              (#condSubtypeFn (unVM vm) := (case sfV of VNil => NONE | _ => SOME sfV);
               #makeConditionFn (unVM vm) := (case mfV of VNil => NONE | _ => SOME mfV);
               [VNil])

          (* ---- Symbols, plists & packages ---- *)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("boundp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal] => 
              (case valueToSymCell (vm, symVal) of
                 SOME c => [boolVal (Option.isSome (!(#value c)))]
               | NONE => err ("TYPE-ERROR", "boundp: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("symbol-value", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal] => 
              (case valueToSymCell (vm, symVal) of
                 SOME c =>
                   (case !(#value c) of
                      SOME v => [v]
                    | NONE =>
                        raiseErrorCondition (vm, applyVal,
                          makeCond (clSym "UNBOUND-VARIABLE", "Unbound variable " ^ valueToString symVal, [("NAME", symVal)]),
                          span))
               | NONE => err ("TYPE-ERROR", "symbol-value: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("constantp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            form :: _ => 
              let
                val res =
                  case form of
                    VNil => true
                  | VT => true
                  | VSym {pkg = SOME "KEYWORD", ...} => true
                  | VSym _ =>
                      (case valueToSymCell (vm, form) of
                         SOME c => !(#constant c)
                       | NONE => false)
                  | VCons {car, cdr, ...} =>
                      (case (!car, !cdr) of
                         (VSym {pkg = SOME p, name = "QUOTE", ...}, VCons {cdr = ref VNil, ...}) =>
                           p = "COMMON-LISP" orelse p = "CL"
                       | _ => false)
                  | _ => true
              in
                [boolVal res]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("symbol-package", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val reg = #pkgReg (unVM vm)
                fun pkgByName nm =
                  case P.findPackage (reg, nm) of
                    SOME p => VOpaque (ExInterpPkg p)
                  | NONE => VNil
              in
                case v of
                  VNil => [pkgByName "COMMON-LISP"]
                | VT => [pkgByName "COMMON-LISP"]
                | VSym {pkg = NONE, ...} => [VNil]
                | VSym {pkg = SOME p, ...} => [pkgByName p]
                | _ => err ("TYPE-ERROR", "symbol-package: expected symbol")
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("symbol-plist", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal] => 
              (case valueToSymCell (vm, symVal) of
                 SOME c => [!(#plist c)]
               | NONE => err ("TYPE-ERROR", "symbol-plist: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("set-symbol-plist", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal, pl] => 
              (case valueToSymCell (vm, symVal) of
                 SOME c => (#plist c := pl; [pl])
               | NONE => err ("TYPE-ERROR", "set-symbol-plist: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("get", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            symVal :: indVal :: rest => 
              let
                val defVal = case rest of d :: _ => d | [] => VNil
                val c = case valueToSymCell (vm, symVal) of SOME x => x | NONE => err ("TYPE-ERROR", "get: expected symbol")
                fun findProp (VCons {car = kRef, cdr = ref (VCons {car = vRef, cdr = tlRef, ...}), ...}) =
                      if isEq (!kRef, indVal) then !vRef else findProp (!tlRef)
                  | findProp _ = defVal
              in
                [findProp (!(#plist c))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("put", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal, indVal, v] => 
              let
                val c = case valueToSymCell (vm, symVal) of SOME x => x | NONE => err ("TYPE-ERROR", "put: expected symbol")
                fun setProp (VCons {car = kRef, cdr = ref (VCons {car = vRef, cdr = tlRef, ...}), ...}) =
                      if isEq (!kRef, indVal) then (vRef := v; true) else setProp (!tlRef)
                  | setProp _ = false
              in
                if not (setProp (!(#plist c))) then
                  #plist c := VCons {id = allocUid (), car = ref indVal, cdr = ref (VCons {id = allocUid (), car = ref v, cdr = ref (!(#plist c)), host = ref NONE}), host = ref NONE}
                else ();
                [v]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("remprop", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [symVal, indVal] => 
              let
                val c = case valueToSymCell (vm, symVal) of SOME x => x | NONE => err ("TYPE-ERROR", "remprop: expected symbol")
                val items = Option.getOpt (listToValues (!(#plist c)), [])
                fun filterPairs ([], acc, found) = (found, List.rev acc)
                  | filterPairs (k :: v :: rest, acc, found) =
                      if isEq (k, indVal) then filterPairs (rest, acc, true)
                      else filterPairs (rest, v :: k :: acc, found)
                  | filterPairs ([k], acc, found) = (found, List.rev (k :: acc))
                val (found, items') = filterPairs (items, [], false)
              in
                if found then #plist c := valuesToList items' else ();
                [boolVal found]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("packagep", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (ExInterpPkg _)] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("find-package", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val reg = #pkgReg (unVM vm)
              in
                case v of
                  VOpaque (ExInterpPkg p) => [if Option.isSome (P.packageName p) then v else VNil]
                | _ =>
                    let
                      val nm =
                        case v of
                          VNil => "NIL"
                        | VT => "T"
                        | VChar cp => Utf8.encode cp
                        | VSym {name, ...} => name
                        | _ => case interpStrOpt v of SOME s => s | NONE => err ("TYPE-ERROR", "find-package: expected package designator")
                    in
                      case P.findPackage (reg, nm) of
                        SOME p => [VOpaque (ExInterpPkg p)]
                      | NONE => [VNil]
                    end
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("list-all-packages", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              [valuesToList (List.map (fn p => VOpaque (ExInterpPkg p)) (P.listAllPackages (#pkgReg (unVM vm))))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("package-name", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val reg = #pkgReg (unVM vm)
                val p =
                  case v of
                    VOpaque (ExInterpPkg pk) => pk
                  | _ =>
                      let val nm = case v of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt v of SOME s => s | NONE => err ("TYPE-ERROR", "package-name: expected package")
                      in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "package-name: no such package") end
              in
                case P.packageName p of SOME s => [makeStr s] | NONE => [VNil]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("package-nicknames", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val reg = #pkgReg (unVM vm)
                val p =
                  case v of
                    VOpaque (ExInterpPkg pk) => pk
                  | _ =>
                      let val nm = case v of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt v of SOME s => s | NONE => err ("TYPE-ERROR", "package-nicknames: expected package")
                      in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "package-nicknames: no such package") end
              in
                [valuesToList (List.map makeStr (P.packageNicknames p))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("package-use-list", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val reg = #pkgReg (unVM vm)
                val p =
                  case v of
                    VOpaque (ExInterpPkg pk) => pk
                  | _ =>
                      let val nm = case v of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt v of SOME s => s | NONE => err ("TYPE-ERROR", "package-use-list: expected package")
                      in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "package-use-list: no such package") end
              in
                [valuesToList (List.map (fn x => VOpaque (ExInterpPkg x)) (P.packageUseList p handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("package-used-by-list", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val reg = #pkgReg (unVM vm)
                val p =
                  case v of
                    VOpaque (ExInterpPkg pk) => pk
                  | _ =>
                      let val nm = case v of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt v of SOME s => s | NONE => err ("TYPE-ERROR", "package-used-by-list: expected package")
                      in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "package-used-by-list: no such package") end
              in
                [valuesToList (List.map (fn x => VOpaque (ExInterpPkg x)) (P.packageUsedByList p handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("package-shadowing-symbols", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] =>
              let
                val reg = #pkgReg (unVM vm)
                val p =
                  case v of
                    VOpaque (ExInterpPkg pk) => pk
                  | _ =>
                      let val nm = case v of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt v of SOME s => s | NONE => err ("TYPE-ERROR", "package-shadowing-symbols: expected package")
                      in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "package-shadowing-symbols: no such package") end
                fun clSymToInterp (s : Sym.sym) : value =
                  if Sym.isNil s then VNil
                  else if Sym.isT s then VT
                  else
                    case Sym.homePkgId s of
                      NONE => VSym {id = allocUid (), pkg = NONE, name = Sym.name s, uninterned = true}
                    | SOME pid =>
                        let
                          val pnm =
                            case List.find (fn pk => P.packageId pk = pid) (P.listAllPackages reg) of
                              SOME pk => P.packageName pk
                            | NONE => if pid = Sym.clPkgId then SOME "COMMON-LISP"
                                      else if pid = Sym.clUserPkgId then SOME "COMMON-LISP-USER"
                                      else if pid = Sym.keywordPkgId then SOME "KEYWORD"
                                      else NONE
                        in internSym (vm, {pkg = pnm, name = Sym.name s}) end
              in
                [valuesToList (List.map clSymToInterp (P.packageShadowingSymbols p))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("rename-package", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          let
            val (pkgV, newNameV, nicksV) =
              case args of
                [p, nn] => (p, nn, VNil)
              | [p, nn, nks] => (p, nn, nks)
              | _ => err ("PROGRAM-ERROR", "rename-package: expected 2 or 3 arguments")
            val reg = #pkgReg (unVM vm)
            fun strDes x =
              case x of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                      | _ => case interpStrOpt x of SOME s => s | NONE => err ("TYPE-ERROR", "rename-package: expected string designator")
            val p =
              case pkgV of
                VOpaque (ExInterpPkg pk) => pk
              | _ => case P.findPackage (reg, strDes pkgV) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "rename-package: no such package")
            val newName = strDes newNameV
            val nicks = List.map strDes (Option.getOpt (listToValues nicksV, []))
          in
            [VOpaque (ExInterpPkg (P.renamePackage (reg, p, newName, nicks) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)))]
          end
        end
      );
      reg ("find-all-symbols", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [strV] =>
              let
                val reg = #pkgReg (unVM vm)
                val symName =
                  case strV of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                             | _ => case interpStrOpt strV of SOME s => s | NONE => err ("TYPE-ERROR", "find-all-symbols: expected string designator")
                fun clSymToInterp (s : Sym.sym) : value =
                  if Sym.isNil s then VNil
                  else if Sym.isT s then VT
                  else
                    case Sym.homePkgId s of
                      NONE => VSym {id = allocUid (), pkg = NONE, name = Sym.name s, uninterned = true}
                    | SOME pid =>
                        let
                          val pnm =
                            case List.find (fn pk => P.packageId pk = pid) (P.listAllPackages reg) of
                              SOME pk => P.packageName pk
                            | NONE => if pid = Sym.clPkgId then SOME "COMMON-LISP"
                                      else if pid = Sym.clUserPkgId then SOME "COMMON-LISP-USER"
                                      else if pid = Sym.keywordPkgId then SOME "KEYWORD"
                                      else NONE
                        in internSym (vm, {pkg = pnm, name = Sym.name s}) end
              in
                [valuesToList (List.map clSymToInterp (P.findAllSymbols (reg, symName)))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("gentemp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          let
            val (prefix, pkgOpt) =
              case args of
                [] => ("T", NONE)
              | [pv] => (case interpStrOpt pv of SOME s => (s, NONE) | NONE => err ("TYPE-ERROR", "gentemp: expected string"))
              | [pv, pkv] => (case interpStrOpt pv of SOME s => (s, SOME pkv) | NONE => err ("TYPE-ERROR", "gentemp: expected string"))
              | _ => err ("PROGRAM-ERROR", "gentemp: expected 0 to 2 arguments")
            val reg = #pkgReg (unVM vm)
            val p =
              case pkgOpt of
                NONE => (case getSpecial (vm, clSym "*PACKAGE*") of SOME (VOpaque (ExInterpPkg pk)) => pk | _ => P.clUserPackage reg)
              | SOME (VOpaque (ExInterpPkg pk)) => pk
              | SOME pv =>
                  let val pnm = case pv of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt pv of SOME s => s | NONE => err ("TYPE-ERROR", "gentemp: expected package")
                  in case P.findPackage (reg, pnm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "gentemp: no such package") end
            val s = P.gentemp (reg, prefix, p) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)
            val pnm = Option.getOpt (P.packageName p, "COMMON-LISP-USER")
          in
            [internSym (vm, {pkg = SOME pnm, name = Sym.name s})]
          end
        end
      );
      reg ("readtablep", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [VOpaque (ExInterpReadtable _)] => [VT]
        | [_] => [VNil]
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "readtablep: expected 1 argument")
      );
      let
        fun rtErr (vm, applyVal, span, ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        fun currentDynRt vm =
          case getSpecial (vm, clSym "*READTABLE*") of
            SOME (VOpaque (ExInterpReadtable (_, rt))) => SOME rt
          | _ => NONE
        fun resolveRt (vm, applyVal, span, v) =
          case v of
            VNil => Option.getOpt (currentDynRt vm, Rt.standardReadtable ())
          | VOpaque (ExInterpReadtable (_, rt)) => rt
          | _ => rtErr (vm, applyVal, span, "TYPE-ERROR", "Expected readtable")
        fun mkRtVal rt = VOpaque (ExInterpReadtable (allocUid (), rt))
        fun readerCfg vm =
          let
            val reg = #pkgReg (unVM vm)
            val cfg = R.defaultConfig reg
            val pkg =
              case getSpecial (vm, clSym "*PACKAGE*") of
                SOME (VOpaque (ExInterpPkg pk)) => pk
              | _ => P.clUserPackage reg
            val rt = Option.getOpt (currentDynRt vm, Rt.standardReadtable ())
            val re = case getSpecial (vm, clSym "*READ-EVAL*") of SOME VNil => false | _ => true
            val rb =
              case getSpecial (vm, clSym "*READ-BASE*") of
                SOME (VFix z) =>
                  let val n = IntInf.toInt z handle Overflow => 10 in
                    if n >= 2 andalso n <= 36 then n else 10
                  end
              | _ => 10
            val rs = case getSpecial (vm, clSym "*READ-SUPPRESS*") of SOME VNil => false | NONE => false | SOME _ => true
            val ff =
              case getSpecial (vm, clSym "*READ-DEFAULT-FLOAT-FORMAT*") of
                SOME (VSym {name = "SHORT-FLOAT", ...}) => R.ShortFloat
              | SOME (VSym {name = "DOUBLE-FLOAT", ...}) => R.DoubleFloat
              | SOME (VSym {name = "LONG-FLOAT", ...}) => R.LongFloat
              | _ => R.SingleFloat
          in
            #package cfg := pkg;
            #readtable cfg := rt;
            #readEval cfg := re;
            #readBase cfg := rb;
            #readSuppress cfg := rs;
            #defaultFloatFormat cfg := ff;
            cfg
          end
        fun spToVal (vm, applyVal, span, sp0 : R.spanned) : value =
          let
            val reg = #pkgReg (unVM vm)
            val labels : value IntMap.map ref = ref IntMap.empty
            fun symToV (s : Sym.sym) : value =
              if Sym.isNil s then VNil
              else if Sym.isT s then VT
              else
                case Sym.homePkgId s of
                  NONE => VSym {id = allocUid (), pkg = NONE, name = Sym.name s, uninterned = true}
                | SOME pid =>
                    let val pnm =
                      case List.find (fn pk => P.packageId pk = pid) (P.listAllPackages reg) of
                        SOME pk => P.packageName pk
                      | NONE => if pid = Sym.clPkgId then SOME "COMMON-LISP"
                                else if pid = Sym.clUserPkgId then SOME "COMMON-LISP-USER"
                                else if pid = Sym.keywordPkgId then SOME "KEYWORD"
                                else NONE
                    in internSym (vm, {pkg = pnm, name = Sym.name s}) end
            fun numToV (R.NumInt z) = VFix z
              | numToV (R.NumRat (p, q)) = makeRatVal (p, q)
              | numToV (R.NumSFloat r) = VSFloat (roundF32 r)
              | numToV (R.NumDFloat r) = VDFloat r
              | numToV (R.NumComp (re, im)) =
                  let fun toRV (R.NumInt z) = RInt z
                        | toRV (R.NumRat (p, q)) = RRat (Rational.make (p, q))
                        | toRV (R.NumSFloat r) = RSFlo (roundF32 r)
                        | toRV (R.NumDFloat r) = RDFlo r
                        | toRV _ = RInt 0
                  in makeComplexVal (toRV re, toRV im) end
            fun defLabels (ns : int list, bsp : R.spanned) : value =
              case R.nodeOf bsp of
                R.SLabelDef (m, inner) => defLabels (m :: ns, inner)
              | R.SCons (a, d) =>
                  let
                    val car = ref VNil
                    val cdr = ref VNil
                    val cell = VCons {id = allocUid (), car = car, cdr = cdr, host = ref NONE}
                    val () = List.app (fn n => labels := IntMap.insert (!labels, n, cell)) ns
                  in
                    car := go a;
                    cdr := go d;
                    cell
                  end
              | R.SVec vs =>
                  let
                    val arr = Array.array (Vector.length vs, VNil)
                    val vecVal = VVec {id = allocUid (), elems = arr}
                    val () = List.app (fn n => labels := IntMap.insert (!labels, n, vecVal)) ns
                    fun fill i =
                      if i >= Vector.length vs then ()
                      else (Array.update (arr, i, go (Vector.sub (vs, i))); fill (i + 1))
                  in
                    fill 0;
                    vecVal
                  end
              | _ =>
                  let val v = go bsp in
                    List.app (fn n => labels := IntMap.insert (!labels, n, v)) ns;
                    v
                  end
            and go (sp : R.spanned) : value =
              case R.nodeOf sp of
                R.SAtom R.ANil => VNil
              | R.SAtom R.AT => VT
              | R.SAtom (R.ASym s) => symToV s
              | R.SAtom (R.AChar c) => VChar c
              | R.SAtom (R.ANum nl) => numToV nl
              | R.SStr s => makeStr s
              | R.SCons (a, d) =>
                  let val car = ref VNil val cdr = ref VNil in
                    car := go a; cdr := go d;
                    VCons {id = allocUid (), car = car, cdr = cdr, host = ref NONE}
                  end
              | R.SVec vs => VVec {id = allocUid (), elems = Array.tabulate (Vector.length vs, fn i => go (Vector.sub (vs, i)))}
              | R.SBitVec bs => VBitVec {id = allocUid (), bits = Array.tabulate (Vector.length bs, fn i => Vector.sub (bs, i))}
              | R.SPath s => VPath s
              | R.SLabelDef (n, body) => defLabels ([n], body)
              | R.SLabelRef n =>
                  (case IntMap.find (!labels, n) of SOME v => v | NONE => VNil)
              | R.SStruct _ => rtErr (vm, applyVal, span, "READER-ERROR", "Unsupported #S in ClInterp reader")
              | R.SArray _ => rtErr (vm, applyVal, span, "READER-ERROR", "Unsupported #A in ClInterp reader")
          in
            go sp0
          end
        fun valToSp (vm, applyVal, span, v0 : value) : R.spanned =
          let
            val reg = #pkgReg (unVM vm)
            fun toSym (VNil) = Sym.nilSym
              | toSym (VT) = Sym.tSym
              | toSym (VSym {pkg = NONE, name, ...}) = Sym.makeSymbol name
              | toSym (VSym {pkg = SOME pnm, name, ...}) =
                  let val pk = case P.findPackage (reg, pnm) of SOME p => p | NONE => P.clUserPackage reg
                  in #1 (P.intern (reg, name, pk)) end
              | toSym _ = Sym.nilSym
            fun go v =
              let val nd =
                case v of
                  VNil => R.SAtom R.ANil
                | VT => R.SAtom R.AT
                | VChar c => R.SAtom (R.AChar c)
                | VFix z => R.SAtom (R.ANum (R.NumInt z))
                | VRat r => R.SAtom (R.ANum (R.NumRat (Rational.num r, Rational.den r)))
                | VSFloat r => R.SAtom (R.ANum (R.NumSFloat r))
                | VDFloat r => R.SAtom (R.ANum (R.NumDFloat r))
                | VSym _ => R.SAtom (R.ASym (toSym v))
                | VCons {car, cdr, ...} => R.SCons (go (!car), go (!cdr))
                | VVec {elems, ...} => R.SVec (Vector.tabulate (Array.length elems, fn i => go (Array.sub (elems, i))))
                | VBitVec {bits, ...} => R.SBitVec (Vector.tabulate (Array.length bits, fn i => Array.sub (bits, i)))
                | VPath s => R.SPath s
                | _ =>
                    case interpStrOpt v of
                      SOME s => R.SStr s
                    | NONE => R.SAtom R.ANil
              in R.Spanned (nd, ClSource.noSpan) end
          in
            go v0
          end
        fun wrapOpsStream (ops : R.spanned Rt.stream_ops) : value =
          iStreamVal (makeIStream (ISIn, IStreamOps ops))
        fun wrapUserMac (vm, applyVal, span, fnV) : R.spanned Rt.macro_handler =
          Rt.UserMacro (fn (ops, cp) =>
            case applyVal (fnV, [wrapOpsStream ops, VChar cp], span) of
              [] => Rt.MacroNoValue
            | v :: _ => Rt.MacroValue (valToSp (vm, applyVal, span, v)))
        fun wrapUserDisp (vm, applyVal, span, fnV) : R.spanned Rt.dispatch_handler =
          Rt.UserDispatch (fn (ops, subCp, argOpt) =>
            let val av = case argOpt of SOME n => VFix n | NONE => VNil in
              case applyVal (fnV, [wrapOpsStream ops, VChar subCp, av], span) of
                [] => Rt.MacroNoValue
              | v :: _ => Rt.MacroValue (valToSp (vm, applyVal, span, v))
            end)
        fun readOneStream (vm, applyVal, span, preserving, args) =
          let
            val strm =
              case args of
                [] => iCurStdIn vm
              | VNil :: _ => iCurStdIn vm
              | VT :: _ => iCurTermIo vm
              | VOpaque (ExInterpStream s) :: _ => s
              | v :: _ => rtErr (vm, applyVal, span, "TYPE-ERROR", "read: expected input stream, got " ^ valueToString v)
            val eofErr = case args of (_ :: VNil :: _) => false | _ => true
            val eofVal = case args of (_ :: _ :: ev :: _) => ev | _ => VNil
            val IStream sr = strm
            fun raiseStreamErr (ty, msg, slots) =
              let val c = makeCond (clSym ty, msg, slots) in
                ignore (raiseErrorCondition (vm, applyVal, c, span)); ExCondition c
              end
          in
            case #backing sr of
              IStreamOps ops =>
                (let val sp = if preserving then #readPreservingWhitespace ops () else #read ops () in
                   [spToVal (vm, applyVal, span, sp)]
                 end handle R.ReadError err => rtErr (vm, applyVal, span, "READER-ERROR", R.formatError err))
            | _ =>
                let
                  val cfg = readerCfg vm
                  fun slurp acc =
                    case iReadChar (raiseStreamErr, strm) of
                      NONE => Utf8.implode (List.rev acc)
                    | SOME cp => slurp (cp :: acc)
                  val txt = slurp []
                  val (opt, nextByte) =
                    (if preserving then R.readFromStringRange (cfg, txt, 0, NONE, true)
                     else R.readFromString (cfg, txt))
                    handle R.ReadError err => rtErr (vm, applyVal, span, "READER-ERROR", R.formatError err)
                in
                  if nextByte < String.size txt then
                    let val rem = Utf8.explode (String.extract (txt, nextByte, NONE))
                        fun pushRev [] = () | pushRev (c :: r) = (pushRev r; iUnreadChar (raiseStreamErr, c, strm))
                    in pushRev rem end
                  else ();
                  case opt of
                    SOME sp => [spToVal (vm, applyVal, span, sp)]
                  | NONE => if eofErr then rtErr (vm, applyVal, span, "END-OF-FILE", "EOF during READ") else [eofVal]
                end
          end
      in
        reg ("copy-readtable", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          let
            val fromOpt =
              case args of
                [] => currentDynRt vm
              | VNil :: _ => NONE
              | v :: _ => SOME (resolveRt (vm, applyVal, span, v))
          in
            case args of
              [_, VNil] => [mkRtVal (Rt.copyReadtable fromOpt)]
            | [_, toV as VOpaque (ExInterpReadtable (_, toRt))] =>
                (ignore (Rt.copyReadtableInto (fromOpt, toRt)); [toV])
            | [] => [mkRtVal (Rt.copyReadtable fromOpt)]
            | [_] => [mkRtVal (Rt.copyReadtable fromOpt)]
            | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "copy-readtable: invalid arguments")
          end
        );
        reg ("readtable-case", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v] =>
              let val rt = resolveRt (vm, applyVal, span, v) in
                [internSym (vm, kwSym (case Rt.readtableCase rt of Rt.Upcase => "UPCASE" | Rt.Downcase => "DOWNCASE" | Rt.Preserve => "PRESERVE" | Rt.Invert => "INVERT"))]
              end
          | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "readtable-case: expected 1 argument")
        );
        reg ("$set-readtable-case", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [modeV, rtV] =>
              let
                val rt = resolveRt (vm, applyVal, span, rtV)
                val m =
                  case modeV of
                    VSym {name = "UPCASE", ...} => Rt.Upcase
                  | VSym {name = "DOWNCASE", ...} => Rt.Downcase
                  | VSym {name = "PRESERVE", ...} => Rt.Preserve
                  | VSym {name = "INVERT", ...} => Rt.Invert
                  | _ => rtErr (vm, applyVal, span, "TYPE-ERROR", "(setf readtable-case): invalid mode")
              in
                Rt.setReadtableCase (rt, m); [modeV]
              end
          | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "$set-readtable-case: expected 2 arguments")
        );
        reg ("get-macro-character", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            VChar cp :: rest =>
              let
                val rt = case rest of [] => resolveRt (vm, applyVal, span, VNil) | [rv] => resolveRt (vm, applyVal, span, rv) | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "get-macro-character: bad args")
                val (hOpt, nonTerm) = Rt.getMacroCharacter (rt, cp)
                val fv = case hOpt of NONE => VNil | SOME _ => VFun (FPrim "identity")
              in
                [fv, boolVal nonTerm]
              end
          | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "get-macro-character: expected char [readtable]")
        );
        reg ("set-macro-character", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            VChar cp :: fnV :: rest =>
              let
                val nonTerm = case rest of [] => false | nt :: _ => isTruthy nt
                val rt = case rest of (_ :: rv :: _) => resolveRt (vm, applyVal, span, rv) | _ => resolveRt (vm, applyVal, span, VNil)
              in
                Rt.setMacroCharacter (rt, cp, wrapUserMac (vm, applyVal, span, fnV), nonTerm);
                [VT]
              end
          | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "set-macro-character: bad args")
        );
        reg ("make-dispatch-macro-character", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            VChar cp :: rest =>
              let
                val nonTerm = case rest of [] => false | nt :: _ => isTruthy nt
                val rt = case rest of (_ :: rv :: _) => resolveRt (vm, applyVal, span, rv) | _ => resolveRt (vm, applyVal, span, VNil)
              in
                Rt.makeDispatchMacroCharacter (rt, cp, nonTerm);
                [VT]
              end
          | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "make-dispatch-macro-character: bad args")
        );
        reg ("get-dispatch-macro-character", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            VChar dcp :: VChar scp :: rest =>
              let val rt = case rest of [] => resolveRt (vm, applyVal, span, VNil) | [rv] => resolveRt (vm, applyVal, span, rv) | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "get-dispatch-macro-character: bad args") in
                (case Rt.getDispatchMacroCharacter (rt, dcp, scp) of
                   NONE => [VNil]
                 | SOME _ => [VFun (FPrim "identity")])
                handle Rt.ReadtableError msg => rtErr (vm, applyVal, span, "SIMPLE-ERROR", msg)
              end
          | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "get-dispatch-macro-character: bad args")
        );
        reg ("set-dispatch-macro-character", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            VChar dcp :: VChar scp :: fnV :: rest =>
              let
                val rt = case rest of [] => resolveRt (vm, applyVal, span, VNil) | [rv] => resolveRt (vm, applyVal, span, rv) | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "set-dispatch-macro-character: bad args")
                val hOpt = case fnV of VNil => NONE | _ => SOME (wrapUserDisp (vm, applyVal, span, fnV))
              in
                (Rt.setDispatchMacroCharacter (rt, dcp, scp, hOpt);
                 [VT])
                handle Rt.ReadtableError msg => rtErr (vm, applyVal, span, "SIMPLE-ERROR", msg)
              end
          | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "set-dispatch-macro-character: bad args")
        );
        reg ("set-syntax-from-char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            VChar tcp :: VChar fcp :: rest =>
              let
                val toRt = case rest of [] => resolveRt (vm, applyVal, span, VNil) | trv :: _ => resolveRt (vm, applyVal, span, trv)
                val fromRt = case rest of (_ :: VNil :: _) => Rt.standardReadtable () | (_ :: frv :: _) => resolveRt (vm, applyVal, span, frv) | _ => Rt.standardReadtable ()
              in
                Rt.setSyntaxFromChar (toRt, tcp, fromRt, fcp);
                [VT]
              end
          | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "set-syntax-from-char: bad args")
        );
        reg ("read-delimited-list", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            VChar dcp :: rest =>
              let
                val strm = case rest of [] => iCurStdIn vm | VNil :: _ => iCurStdIn vm | VT :: _ => iCurTermIo vm | VOpaque (ExInterpStream s) :: _ => s | _ => rtErr (vm, applyVal, span, "TYPE-ERROR", "read-delimited-list: expected stream")
                val recP = case rest of (_ :: r :: _) => isTruthy r | _ => false
                val IStream sr = strm
                fun raiseStreamErr (ty, msg, slots) =
                  let val c = makeCond (clSym ty, msg, slots) in
                    ignore (raiseErrorCondition (vm, applyVal, c, span)); ExCondition c
                  end
              in
                case #backing sr of
                  IStreamOps ops =>
                    ([valuesToList (List.map (fn sp => spToVal (vm, applyVal, span, sp)) (#readDelimitedList ops (dcp, recP)))]
                     handle R.ReadError err => rtErr (vm, applyVal, span, "READER-ERROR", R.formatError err))
                | _ =>
                    let
                      val cfg = readerCfg vm
                      fun slurp acc =
                        case iReadChar (raiseStreamErr, strm) of
                          NONE => Utf8.implode (List.rev acc)
                        | SOME cp => slurp (cp :: acc)
                      val txt = slurp []
                      val rStrm = R.openString (cfg, "<read-delimited-list>", txt)
                      val items =
                        R.readDelimitedList (rStrm, dcp, recP)
                        handle R.ReadError err => rtErr (vm, applyVal, span, "READER-ERROR", R.formatError err)
                      val nextByte = #offset (R.streamPos rStrm)
                    in
                      if nextByte < String.size txt then
                        let val rem = Utf8.explode (String.extract (txt, nextByte, NONE))
                            fun pushRev [] = () | pushRev (c :: r) = (pushRev r; iUnreadChar (raiseStreamErr, c, strm))
                        in pushRev rem end
                      else ();
                      [valuesToList (List.map (fn sp => spToVal (vm, applyVal, span, sp)) items)]
                    end
              end
          | _ => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "read-delimited-list: bad args")
        );
        reg ("read", fn ({vm, applyVal, execPrim, nm, span}, args) => readOneStream (vm, applyVal, span, false, args));
        reg ("read-preserving-whitespace", fn ({vm, applyVal, execPrim, nm, span}, args) => readOneStream (vm, applyVal, span, true, args));
        reg ("read-from-string", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            strV :: rest =>
              let
                val s = case interpStrOpt strV of SOME txt => txt | NONE => rtErr (vm, applyVal, span, "TYPE-ERROR", "read-from-string: expected string")
                val eofErr = case rest of (VNil :: _) => false | _ => true
                val eofVal = case rest of (_ :: ev :: _) => ev | _ => VNil
                val kwList = case rest of (_ :: _ :: kws) => kws | _ => []
                fun parseK ([], sp, ep, pw) = (sp, ep, pw)
                  | parseK ([_], sp, ep, pw) = (sp, ep, pw)
                  | parseK (k :: v :: ks, sp, ep, pw) =
                      case k of
                        VSym {name = "START", ...} => (case v of VFix z => parseK (ks, IntInf.toInt z, ep, pw) | _ => parseK (ks, sp, ep, pw))
                      | VSym {name = "END", ...} => (case v of VNil => parseK (ks, sp, NONE, pw) | VFix z => parseK (ks, sp, SOME (IntInf.toInt z), pw) | _ => parseK (ks, sp, ep, pw))
                      | VSym {name = "PRESERVE-WHITESPACE", ...} => parseK (ks, sp, ep, isTruthy v)
                      | _ => parseK (ks, sp, ep, pw)
                val (startPos, endPos, preserveWs) = parseK (kwList, 0, NONE, false)
                val cfg = readerCfg vm
                val (opt, nextPos) = R.readFromStringRange (cfg, s, startPos, endPos, preserveWs)
                  handle R.ReadError err => rtErr (vm, applyVal, span, "READER-ERROR", R.formatError err)
              in
                case opt of
                  SOME sp => [spToVal (vm, applyVal, span, sp), VFix (IntInf.fromInt nextPos)]
                | NONE => if eofErr then rtErr (vm, applyVal, span, "END-OF-FILE", "EOF in read-from-string") else [eofVal, VFix (IntInf.fromInt nextPos)]
              end
          | [] => rtErr (vm, applyVal, span, "PROGRAM-ERROR", "read-from-string: expected string")
        )
      end;
      reg ("make-package", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            nmV :: kws => 
              let
                val reg = #pkgReg (unVM vm)
                fun strDes x =
                  case x of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                          | _ => case interpStrOpt x of SOME s => s | NONE => err ("TYPE-ERROR", "make-package: expected string designator")
                fun resolveP x =
                  case x of VOpaque (ExInterpPkg pk) => pk
                          | _ => case P.findPackage (reg, strDes x) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "make-package: unknown use package")
                val nicks = ref []
                val uses = ref [P.clPackage reg]
                fun lp [] = ()
                  | lp [_] = err ("PROGRAM-ERROR", "make-package: odd keyword arguments")
                  | lp (k :: v :: rest) =
                      let val kw = case k of VSym {name, ...} => name | _ => "" in
                        if kw = "NICKNAMES" then nicks := List.map strDes (Option.getOpt (listToValues v, []))
                        else if kw = "USE" then uses := List.map resolveP (Option.getOpt (listToValues v, []))
                        else ();
                        lp rest
                      end
                val () = lp kws
                val pk = P.makePackage (reg, {name = strDes nmV, nicknames = !nicks, use = !uses})
                  handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)
              in
                [VOpaque (ExInterpPkg pk)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("delete-package", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val reg = #pkgReg (unVM vm)
                val p =
                  case v of
                    VOpaque (ExInterpPkg pk) => pk
                  | _ =>
                      let val nm = case v of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt v of SOME s => s | NONE => err ("TYPE-ERROR", "delete-package: expected package")
                      in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "delete-package: no such package") end
              in
                [boolVal (P.deletePackage (reg, p) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("find-symbol", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            args => 
              let
                val (strV, pkgOpt) = case args of [sv] => (sv, NONE) | [sv, pv] => (sv, SOME pv) | _ => err ("PROGRAM-ERROR", "find-symbol: expected 1 or 2 arguments")
                val nameStr = case interpStrOpt strV of SOME s => s | NONE => err ("TYPE-ERROR", "find-symbol: expected string")
                val reg = #pkgReg (unVM vm)
                val pkg =
                  case pkgOpt of
                    NONE =>
                      (case getSpecial (vm, clSym "*PACKAGE*") of
                         SOME (VOpaque (ExInterpPkg pk)) => pk
                       | SOME (VSym {name, ...}) => (case P.findPackage (reg, normalizePkgName name) of SOME pk => pk | NONE => P.clUserPackage reg)
                       | SOME pv => (case interpStrOpt pv of SOME s => (case P.findPackage (reg, normalizePkgName s) of SOME pk => pk | NONE => P.clUserPackage reg) | NONE => P.clUserPackage reg)
                       | _ => P.clUserPackage reg)
                  | SOME (VOpaque (ExInterpPkg pk)) => pk
                  | SOME pv =>
                      let val nm = case pv of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt pv of SOME s => s | NONE => err ("TYPE-ERROR", "find-symbol: expected package")
                      in case P.findPackage (reg, normalizePkgName nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "find-symbol: no such package") end
                fun clSymToInterp (s : Sym.sym) : value =
                  if Sym.isNil s then VNil
                  else if Sym.isT s then VT
                  else
                    case Sym.homePkgId s of
                      NONE => VSym {id = allocUid (), pkg = NONE, name = Sym.name s, uninterned = true}
                    | SOME pid =>
                        let
                          val pnm =
                            case List.find (fn pk => P.packageId pk = pid) (P.listAllPackages reg) of
                              SOME pk => P.packageName pk
                            | NONE => if pid = Sym.clPkgId then SOME "COMMON-LISP"
                                      else if pid = Sym.clUserPkgId then SOME "COMMON-LISP-USER"
                                      else if pid = Sym.keywordPkgId then SOME "KEYWORD"
                                      else NONE
                        in
                          internSym (vm, {pkg = pnm, name = Sym.name s})
                        end
                fun stKw P.Internal = internSym (vm, kwSym "INTERNAL")
                  | stKw P.External = internSym (vm, kwSym "EXTERNAL")
                  | stKw P.Inherited = internSym (vm, kwSym "INHERITED")
              in
                case (P.findSymbol (nameStr, pkg) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)) of
                  NONE => [VNil, VNil]
                | SOME (sym, st) => [clSymToInterp sym, stKw st]
              end
        end
      );
      reg ("unintern", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            args => 
              let
                val (symV, pkgOpt) = case args of [sv] => (sv, NONE) | [sv, pv] => (sv, SOME pv) | _ => err ("PROGRAM-ERROR", "unintern: expected 1 or 2 arguments")
                val reg = #pkgReg (unVM vm)
                fun toClSym x =
                  case x of VNil => Sym.nilSym | VT => Sym.tSym
                          | VSym {pkg = NONE, name, ...} => Sym.makeSymbol name
                          | VSym {pkg = SOME p, name, ...} =>
                              (case P.findPackage (reg, p) of SOME pk => #1 (P.intern (reg, name, pk)) | NONE => Sym.makeSymbol name)
                          | _ => err ("TYPE-ERROR", "unintern: expected symbol")
                val pkg =
                  case pkgOpt of
                    NONE => (case getSpecial (vm, clSym "*PACKAGE*") of SOME (VOpaque (ExInterpPkg pk)) => pk | _ => P.clUserPackage reg)
                  | SOME (VOpaque (ExInterpPkg pk)) => pk
                  | SOME pv =>
                      let val nm = case pv of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt pv of SOME s => s | NONE => err ("TYPE-ERROR", "unintern: expected package")
                      in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "unintern: no such package") end
              in
                [boolVal (P.unintern (reg, toClSym symV, pkg) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message))]
              end
        end
      );
      reg ("export", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            args => 
              let
                val (symsV, pkgOpt) = case args of [sv] => (sv, NONE) | [sv, pv] => (sv, SOME pv) | _ => err ("PROGRAM-ERROR", "export: expected 1 or 2 arguments")
                val reg = #pkgReg (unVM vm)
                fun toClSym x =
                  case x of VNil => Sym.nilSym | VT => Sym.tSym
                          | VSym {pkg = NONE, name, ...} => Sym.makeSymbol name
                          | VSym {pkg = SOME p, name, ...} =>
                              (case P.findPackage (reg, p) of SOME pk => #1 (P.intern (reg, name, pk)) | NONE => Sym.makeSymbol name)
                          | _ => err ("TYPE-ERROR", "export: expected symbol")
                val syms = case symsV of VNil => [] | VCons _ => List.map toClSym (Option.getOpt (listToValues symsV, [])) | _ => [toClSym symsV]
                val pkg =
                  case pkgOpt of
                    NONE => (case getSpecial (vm, clSym "*PACKAGE*") of SOME (VOpaque (ExInterpPkg pk)) => pk | _ => P.clUserPackage reg)
                  | SOME (VOpaque (ExInterpPkg pk)) => pk
                  | SOME pv =>
                      let val nm = case pv of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt pv of SOME s => s | NONE => err ("TYPE-ERROR", "export: expected package")
                      in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "export: no such package") end
              in
                P.export (reg, syms, pkg) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message);
                [VT]
              end
        end
      );
      reg ("unexport", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            args => 
              let
                val (symsV, pkgOpt) = case args of [sv] => (sv, NONE) | [sv, pv] => (sv, SOME pv) | _ => err ("PROGRAM-ERROR", "unexport: expected 1 or 2 arguments")
                val reg = #pkgReg (unVM vm)
                fun toClSym x =
                  case x of VNil => Sym.nilSym | VT => Sym.tSym
                          | VSym {pkg = NONE, name, ...} => Sym.makeSymbol name
                          | VSym {pkg = SOME p, name, ...} =>
                              (case P.findPackage (reg, p) of SOME pk => #1 (P.intern (reg, name, pk)) | NONE => Sym.makeSymbol name)
                          | _ => err ("TYPE-ERROR", "unexport: expected symbol")
                val syms = case symsV of VNil => [] | VCons _ => List.map toClSym (Option.getOpt (listToValues symsV, [])) | _ => [toClSym symsV]
                val pkg =
                  case pkgOpt of
                    NONE => (case getSpecial (vm, clSym "*PACKAGE*") of SOME (VOpaque (ExInterpPkg pk)) => pk | _ => P.clUserPackage reg)
                  | SOME (VOpaque (ExInterpPkg pk)) => pk
                  | SOME pv =>
                      let val nm = case pv of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt pv of SOME s => s | NONE => err ("TYPE-ERROR", "unexport: expected package")
                      in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "unexport: no such package") end
              in
                P.unexport (syms, pkg) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message);
                [VT]
              end
        end
      );
      reg ("import", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            args => 
              let
                val (symsV, pkgOpt) = case args of [sv] => (sv, NONE) | [sv, pv] => (sv, SOME pv) | _ => err ("PROGRAM-ERROR", "import: expected 1 or 2 arguments")
                val reg = #pkgReg (unVM vm)
                fun toClSym x =
                  case x of VNil => Sym.nilSym | VT => Sym.tSym
                          | VSym {pkg = NONE, name, ...} => Sym.makeSymbol name
                          | VSym {pkg = SOME p, name, ...} =>
                              (case P.findPackage (reg, p) of SOME pk => #1 (P.intern (reg, name, pk)) | NONE => Sym.makeSymbol name)
                          | _ => err ("TYPE-ERROR", "import: expected symbol")
                val syms = case symsV of VNil => [] | VCons _ => List.map toClSym (Option.getOpt (listToValues symsV, [])) | _ => [toClSym symsV]
                val pkg =
                  case pkgOpt of
                    NONE => (case getSpecial (vm, clSym "*PACKAGE*") of SOME (VOpaque (ExInterpPkg pk)) => pk | _ => P.clUserPackage reg)
                  | SOME (VOpaque (ExInterpPkg pk)) => pk
                  | SOME pv =>
                      let val nm = case pv of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt pv of SOME s => s | NONE => err ("TYPE-ERROR", "import: expected package")
                      in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "import: no such package") end
              in
                P.import (reg, syms, pkg) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message);
                [VT]
              end
        end
      );
      reg ("shadow", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            args => 
              let
                val (symsV, pkgOpt) = case args of [sv] => (sv, NONE) | [sv, pv] => (sv, SOME pv) | _ => err ("PROGRAM-ERROR", "shadow: expected 1 or 2 arguments")
                val reg = #pkgReg (unVM vm)
                fun strDes x = case x of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                       | _ => case interpStrOpt x of SOME s => s | NONE => err ("TYPE-ERROR", "shadow: expected string designator")
                val nms = case symsV of VNil => [] | VCons _ => List.map strDes (Option.getOpt (listToValues symsV, [])) | _ => [strDes symsV]
                val pkg =
                  case pkgOpt of
                    NONE => (case getSpecial (vm, clSym "*PACKAGE*") of SOME (VOpaque (ExInterpPkg pk)) => pk | _ => P.clUserPackage reg)
                  | SOME (VOpaque (ExInterpPkg pk)) => pk
                  | SOME pv => case P.findPackage (reg, strDes pv) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "shadow: no such package")
              in
                P.shadow (reg, nms, pkg) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message);
                [VT]
              end
        end
      );
      reg ("shadowing-import", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            args => 
              let
                val (symsV, pkgOpt) = case args of [sv] => (sv, NONE) | [sv, pv] => (sv, SOME pv) | _ => err ("PROGRAM-ERROR", "shadowing-import: expected 1 or 2 arguments")
                val reg = #pkgReg (unVM vm)
                fun toClSym x =
                  case x of VNil => Sym.nilSym | VT => Sym.tSym
                          | VSym {pkg = NONE, name, ...} => Sym.makeSymbol name
                          | VSym {pkg = SOME p, name, ...} =>
                              (case P.findPackage (reg, p) of SOME pk => #1 (P.intern (reg, name, pk)) | NONE => Sym.makeSymbol name)
                          | _ => err ("TYPE-ERROR", "shadowing-import: expected symbol")
                val syms = case symsV of VNil => [] | VCons _ => List.map toClSym (Option.getOpt (listToValues symsV, [])) | _ => [toClSym symsV]
                val pkg =
                  case pkgOpt of
                    NONE => (case getSpecial (vm, clSym "*PACKAGE*") of SOME (VOpaque (ExInterpPkg pk)) => pk | _ => P.clUserPackage reg)
                  | SOME (VOpaque (ExInterpPkg pk)) => pk
                  | SOME pv =>
                      let val nm = case pv of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                         | _ => case interpStrOpt pv of SOME s => s | NONE => err ("TYPE-ERROR", "shadowing-import: expected package")
                      in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "shadowing-import: no such package") end
              in
                P.shadowingImport (reg, syms, pkg) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message);
                [VT]
              end
        end
      );
      reg ("use-package", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            args => 
              let
                val (usesV, pkgOpt) = case args of [uv] => (uv, NONE) | [uv, pv] => (uv, SOME pv) | _ => err ("PROGRAM-ERROR", "use-package: expected 1 or 2 arguments")
                val reg = #pkgReg (unVM vm)
                fun resP pv =
                  case pv of VOpaque (ExInterpPkg pk) => pk
                           | _ => let val nm = case pv of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                                        | _ => case interpStrOpt pv of SOME s => s | NONE => err ("TYPE-ERROR", "use-package: expected package")
                                  in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "use-package: no such package") end
                val uses = case usesV of VNil => [] | VCons _ => List.map resP (Option.getOpt (listToValues usesV, [])) | _ => [resP usesV]
                val pkg = case pkgOpt of NONE => (case getSpecial (vm, clSym "*PACKAGE*") of SOME (VOpaque (ExInterpPkg pk)) => pk | _ => P.clUserPackage reg) | SOME pv => resP pv
              in
                P.usePackage (reg, uses, pkg) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message);
                [VT]
              end
        end
      );
      reg ("unuse-package", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            args => 
              let
                val (usesV, pkgOpt) = case args of [uv] => (uv, NONE) | [uv, pv] => (uv, SOME pv) | _ => err ("PROGRAM-ERROR", "unuse-package: expected 1 or 2 arguments")
                val reg = #pkgReg (unVM vm)
                fun resP pv =
                  case pv of VOpaque (ExInterpPkg pk) => pk
                           | _ => let val nm = case pv of VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                                        | _ => case interpStrOpt pv of SOME s => s | NONE => err ("TYPE-ERROR", "unuse-package: expected package")
                                  in case P.findPackage (reg, nm) of SOME pk => pk | NONE => err ("PACKAGE-ERROR", "unuse-package: no such package") end
                val uses = case usesV of VNil => [] | VCons _ => List.map resP (Option.getOpt (listToValues usesV, [])) | _ => [resP usesV]
                val pkg = case pkgOpt of NONE => (case getSpecial (vm, clSym "*PACKAGE*") of SOME (VOpaque (ExInterpPkg pk)) => pk | _ => P.clUserPackage reg) | SOME pv => resP pv
              in
                P.unusePackage (uses, pkg) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message);
                [VT]
              end
        end
      );
      reg ("$defpackage", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [VVec {elems, ...}] => 
              let
                val reg = #pkgReg (unVM vm)
                fun asStr x = case interpStrOpt x of SOME s => s | NONE => err ("TYPE-ERROR", "$defpackage: expected string")
                fun asStrList x = List.map asStr (Option.getOpt (listToValues x, []))
                fun asPairList x =
                  List.map (fn pr => case pr of VCons {car, cdr, ...} => (asStr (!car), asStrList (!cdr)) | _ => err ("TYPE-ERROR", "$defpackage: expected pair"))
                    (Option.getOpt (listToValues x, []))
                val uses =
                  case Array.sub (elems, 6) of
                    VSym {pkg = SOME "KEYWORD", name = "UNSPECIFIED", ...} => NONE
                  | v => SOME (asStrList v)
                val localNicks =
                  List.map (fn pr => case pr of VCons {car, cdr, ...} => (asStr (!car), asStr (!cdr)) | _ => err ("TYPE-ERROR", "$defpackage: expected pair"))
                    (Option.getOpt (listToValues (Array.sub (elems, 10)), []))
                val _ = if not (List.null localNicks) then P.setPlnEnabled (reg, true) else ()
                val spec : P.defpackage_spec = {
                  name = asStr (Array.sub (elems, 0)),
                  nicknames = asStrList (Array.sub (elems, 1)),
                  documentation = (case Array.sub (elems, 2) of VNil => NONE | s => SOME (asStr s)),
                  size = (case Array.sub (elems, 3) of VNil => NONE | n => SOME (smallInt n)),
                  shadows = asStrList (Array.sub (elems, 4)),
                  shadowingImportFrom = asPairList (Array.sub (elems, 5)),
                  use = uses,
                  importFrom = asPairList (Array.sub (elems, 7)),
                  interns = asStrList (Array.sub (elems, 8)),
                  exports = asStrList (Array.sub (elems, 9)),
                  localNicknames = localNicks
                }
                val pk = P.defpackage (reg, spec) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)
              in
                [VOpaque (ExInterpPkg pk)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$in-package", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val reg = #pkgReg (unVM vm)
                val nm = case v of VOpaque (ExInterpPkg pk) => Option.getOpt (P.packageName pk, "")
                                 | VNil => "NIL" | VT => "T" | VChar cp => Utf8.encode cp | VSym {name, ...} => name
                                 | _ => case interpStrOpt v of SOME s => s | NONE => err ("TYPE-ERROR", "$in-package: expected package designator")
              in
                case P.findPackage (reg, nm) of
                  SOME pk =>
                    let val cell = getSymCell (vm, clSym "*PACKAGE*") in
                      #special cell := true;
                      #value cell := SOME (VOpaque (ExInterpPkg pk));
                      [VOpaque (ExInterpPkg pk)]
                    end
                | NONE => err ("PACKAGE-ERROR", "IN-PACKAGE: no such package " ^ nm)
              end

          (* ---- %EVAL-* and %ENV-* (M25) ---- *)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%eval-eval", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [form] => 
              (case StringTable.find (#extraPrimTable (unVM vm), "eval") of
                 SOME _ => execPrim ("eval", [form], span)
               | NONE => err ("CONTROL-ERROR", "eval: requires REPL/eval hook"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%eval-load", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VVec {elems, ...}] => 
              let
                val pathV = if Array.length elems >= 1 then Array.sub (elems, 0) else err ("PROGRAM-ERROR", "%eval-load: missing path")
                val path =
                  case pathV of
                    VPath s => s
                  | _ =>
                      (case interpStrOpt pathV of
                         SOME s => s
                       | NONE =>
                           (case pnVecNamestring pathV of
                              SOME s => s
                            | NONE => err ("TYPE-ERROR", "%eval-load: expected pathname")))
              in
                case StringTable.find (#extraPrimTable (unVM vm), "load") of
                  SOME _ => execPrim ("load", [pathV], span)
                | NONE =>
                    (case StringTable.find (#extraPrimTable (unVM vm), "eval") of
                       SOME _ =>
                         let
                           fun raiseCond (cond : value) : 'a = (
                             ignore (raiseErrorCondition (vm, applyVal, cond, span));
                             raise ExCondition cond
                           )
                           val txt =
                             FileIo.readText path
                             handle OS.SysErr (msg, _) =>
                                      raiseCond (makeCond (clSym "FILE-ERROR", "load: cannot open " ^ path ^ ": " ^ msg, [("PATHNAME", pathV)]))
                                  | IO.Io {name, ...} =>
                                      raiseCond (makeCond (clSym "FILE-ERROR", "load: I/O error reading " ^ name, [("PATHNAME", pathV)]))
                           val pkgCell = getSymCell (vm, clSym "*PACKAGE*")
                           val rtCell = getSymCell (vm, clSym "*READTABLE*")
                           val savedPkg = !(#value pkgCell)
                           val savedRt = !(#value rtCell)
                           fun restoreState () = (
                             #value pkgCell := savedPkg;
                             #value rtCell := savedRt
                           )
                           val printOut = Array.length elems >= 3 andalso isTruthy (Array.sub (elems, 2))
                           val txtV = makeStr txt
                           val eofId = allocUid ()
                           val eofSentinel = VSym {id = eofId, pkg = NONE, name = "EOF", uninterned = true}
                           val kwStart = internSym (vm, {pkg = SOME "KEYWORD", name = "START"})
                           fun loopPos posV =
                             case execPrim ("read-from-string", [txtV, VNil, eofSentinel, kwStart, posV], span) of
                               formVal :: nextPosV :: _ =>
                                 (case formVal of
                                    VSym {id, uninterned = true, ...} =>
                                      if id = eofId then ()
                                      else
                                        let val vs = execPrim ("eval", [formVal], span) in
                                          if printOut then
                                            List.app (fn v => ignore (execPrim ("print", [v], span))) vs
                                          else ();
                                          loopPos nextPosV
                                        end
                                  | _ =>
                                      let val vs = execPrim ("eval", [formVal], span) in
                                        if printOut then
                                          List.app (fn v => ignore (execPrim ("print", [v], span))) vs
                                        else ();
                                        loopPos nextPosV
                                      end)
                             | _ => ()
                         in
                           (loopPos (VFix (IntInf.fromInt 0)) before restoreState ())
                           handle ex => (restoreState (); raise ex);
                           [VT]
                         end
                     | NONE =>
                         raiseErrorCondition (vm, applyVal,
                           makeCond (clSym "FILE-ERROR", "load: requires REPL/eval load hook for " ^ path, [("PATHNAME", pathV)]),
                           span))
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%eval-compile", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VVec {elems, ...}] => 
              let
                val n = Array.length elems
                val nameV = if n >= 1 then Array.sub (elems, 0) else VNil
                val defV = if n >= 2 then SOME (Array.sub (elems, 1)) else NONE
              in
                case defV of
                  SOME (fnV as VFun _) => [case nameV of VNil => fnV | _ => nameV, VNil, VNil]
                | _ => [case nameV of VNil => VNil | _ => nameV, VNil, VNil]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%eval-compile-file", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VVec {elems, ...}] => 
              let
                val inPn = if Array.length elems >= 1 then Array.sub (elems, 0) else VNil
                val outPn =
                  if Array.length elems >= 2 then
                    (case Array.sub (elems, 1) of VNil => inPn | v => v)
                  else inPn
              in
                [outPn, VNil, VNil]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("get-internal-real-time", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              [VFix (LargeInt.quot (Time.toNanoseconds (Time.now ()), LargeInt.fromInt 1000))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-internal-run-time", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              let
                val {usr, sys} = Timer.checkCPUTimer (Timer.totalCPUTimer ())
              in
                [VFix (LargeInt.+ (Time.toMicroseconds usr, Time.toMicroseconds sys))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-local-tz", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
        in
          case args of
            [utVal] => 
              let
                val utCl = fixInt utVal
                val unixSec = IntInf.- (utCl, IntInf.fromInt 2208988800)
                val safeSec =
                  if unixSec < IntInf.fromInt 0 then LargeInt.fromInt 0
                  else if unixSec > IntInf.fromInt 4102444800 then LargeInt.fromInt 4102444800
                  else LargeInt.fromLarge unixSec
                val dstBool =
                  (case Date.isDst (Date.fromTimeLocal (Time.fromSeconds safeSec)) of SOME true => true | _ => false)
                  handle _ => false
                val offSec = LargeInt.toLarge (Time.toSeconds (Date.localOffset ()))
                val rawTz = Rational.make (offSec, IntInf.fromInt 3600)
                val stdTz = if dstBool then Rational.+ (rawTz, Rational.one) else rawTz
              in
                [makeRatVal (Rational.num stdTz, Rational.den stdTz), boolVal dstBool]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%env-sleep", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [secV] => 
              let
                val us : LargeInt.int =
                  case secV of
                    VFix z => if z <= 0 then LargeInt.fromInt 0 else LargeInt.fromLarge (IntInf.* (z, IntInf.fromInt 1000000))
                  | VRat q =>
                      let val f = Real.fromLargeInt (Rational.num q) / Real.fromLargeInt (Rational.den q) in
                        if f <= 0.0 then LargeInt.fromInt 0 else Real.toLargeInt IEEEReal.TO_NEAREST (f * 1000000.0)
                      end
                  | VSFloat f => if f <= 0.0 then LargeInt.fromInt 0 else Real.toLargeInt IEEEReal.TO_NEAREST (f * 1000000.0)
                  | VDFloat f => if f <= 0.0 then LargeInt.fromInt 0 else Real.toLargeInt IEEEReal.TO_NEAREST (f * 1000000.0)
                  | _ => err ("TYPE-ERROR", "%env-sleep: expected real number")
              in
                if us > LargeInt.fromInt 0 then ignore (Posix.Process.sleep (Time.fromMicroseconds us)) else ();
                [VNil]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%env-consing-bytes", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => [VFix (IntInf.fromInt (#bytes (Runtime.stats ())))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-room-stats", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              let val st = Runtime.stats () in
                [valuesToList [
                  internSym (vm, kwSym "BYTES"), VFix (IntInf.fromInt (#bytes st)),
                  internSym (vm, kwSym "LIVE"), VFix (IntInf.fromInt (#live st)),
                  internSym (vm, kwSym "HEAP-SIZE"), VFix (IntInf.fromInt (#heapSize st)),
                  internSym (vm, kwSym "OBJECTS"), VFix (IntInf.fromInt (#objects st)),
                  internSym (vm, kwSym "COLLECTIONS"), VFix (IntInf.fromInt (#collections st))
                ]]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-impl-version", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => [makeStr "0.1.0"]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-machine-type", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              (case List.find (fn (k, _) => k = "machine") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "x86_64"])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-machine-version", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              (case List.find (fn (k, _) => k = "machine") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "x86_64"])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-machine-instance", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              (case List.find (fn (k, _) => k = "nodename") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "localhost"])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-software-type", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              (case List.find (fn (k, _) => k = "sysname") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "Linux"])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-software-version", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              (case List.find (fn (k, _) => k = "release") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "POSIX"])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-short-site-name", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              (case List.find (fn (k, _) => k = "nodename") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "localhost"])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-long-site-name", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              (case List.find (fn (k, _) => k = "nodename") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "localhost"])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-package-symbols", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [pkgV, extOnlyV] => 
              let
                val reg = #pkgReg (unVM vm)
                val p = case pkgV of VOpaque (ExInterpPkg pk) => pk | _ => err ("TYPE-ERROR", "%env-package-symbols: expected package")
                val syms =
                  case extOnlyV of
                    VNil => List.map #1 (P.presentSymbols p) @ P.inheritedSymbols p
                  | _ => P.externalSymbols p
                fun clSymToInterp (s : Sym.sym) : value =
                  if Sym.isNil s then VNil
                  else if Sym.isT s then VT
                  else
                    case Sym.homePkgId s of
                      NONE => VSym {id = allocUid (), pkg = NONE, name = Sym.name s, uninterned = true}
                    | SOME pid =>
                        let
                          val pnm =
                            case List.find (fn pk => P.packageId pk = pid) (P.listAllPackages reg) of
                              SOME pk => P.packageName pk
                            | NONE => if pid = Sym.clPkgId then SOME "COMMON-LISP"
                                      else if pid = Sym.clUserPkgId then SOME "COMMON-LISP-USER"
                                      else if pid = Sym.keywordPkgId then SOME "KEYWORD"
                                      else NONE
                        in
                          internSym (vm, {pkg = pnm, name = Sym.name s})
                        end
              in
                [valuesToList (List.map clSymToInterp syms)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%env-disassemble", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v] => [makeStr ("; disassembly for " ^ valueToString v ^ "\n")]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%env-ed", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            _ => [VNil]

          (* ---- Unicode Character Predicates & Case-Insensitive Comparisons ---- *)
      );
      reg ("alpha-char-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar c] => [boolVal (CodePoint.major (CodePoint.category c) = CodePoint.Letter)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("upper-case-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar c] => 
              [boolVal (CodePoint.category c = CodePoint.UppercaseLetter orelse
                        (CodePoint.toLower c <> c andalso CodePoint.toUpper c = c))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("lower-case-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar c] => 
              [boolVal (CodePoint.category c = CodePoint.LowercaseLetter orelse
                        (CodePoint.toUpper c <> c andalso CodePoint.toLower c = c))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("both-case-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar c] => 
              let val cat = CodePoint.category c in
                [boolVal (cat = CodePoint.UppercaseLetter orelse cat = CodePoint.LowercaseLetter orelse
                          CodePoint.toLower c <> c orelse CodePoint.toUpper c <> c)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("graphic-char-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar c] => 
              let val cat = CodePoint.category c in
                [boolVal (c >= 32 andalso c <> 127 andalso not (c >= 128 andalso c <= 159)
                          andalso cat <> CodePoint.Control andalso cat <> CodePoint.Surrogate
                          andalso cat <> CodePoint.LineSeparator andalso cat <> CodePoint.ParagraphSeparator)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("alphanumericp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar c] => 
              [boolVal (CodePoint.major (CodePoint.category c) = CodePoint.Letter orelse (c >= 48 andalso c <= 57))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("standard-char-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar c] => [boolVal (c = 10 orelse (c >= 32 andalso c <= 126))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("char-int", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VChar c] => [VFix (IntInf.fromInt c)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("char/=", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            c0 :: rest => 
              let
                fun ch v = case v of VChar cp => cp | _ => err ("TYPE-ERROR", "char/=: expected character")
                val cs = List.map ch (c0 :: rest)
                fun allDiff [] = true | allDiff (x :: xs) = List.all (fn y => x <> y) xs andalso allDiff xs
              in [boolVal (allDiff cs)] end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("char-equal", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            c0 :: rest => 
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-equal: expected character")
                val k0 = ch c0
              in [boolVal (List.all (fn x => ch x = k0) rest)] end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("char-not-equal", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            c0 :: rest => 
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-not-equal: expected character")
                val ks = List.map ch (c0 :: rest)
                fun allDiff [] = true | allDiff (x :: xs) = List.all (fn y => x <> y) xs andalso allDiff xs
              in [boolVal (allDiff ks)] end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("char-lessp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            c0 :: rest => 
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-lessp: expected character")
                fun lp (_, []) = true | lp (prev, x :: xs) = let val n = ch x in prev < n andalso lp (n, xs) end
              in [boolVal (lp (ch c0, rest))] end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("char-greaterp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            c0 :: rest => 
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-greaterp: expected character")
                fun lp (_, []) = true | lp (prev, x :: xs) = let val n = ch x in prev > n andalso lp (n, xs) end
              in [boolVal (lp (ch c0, rest))] end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("char-not-greaterp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            c0 :: rest => 
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-not-greaterp: expected character")
                fun lp (_, []) = true | lp (prev, x :: xs) = let val n = ch x in prev <= n andalso lp (n, xs) end
              in [boolVal (lp (ch c0, rest))] end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("char-not-lessp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            c0 :: rest => 
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-not-lessp: expected character")
                fun lp (_, []) = true | lp (prev, x :: xs) = let val n = ch x in prev >= n andalso lp (n, xs) end
              in [boolVal (lp (ch c0, rest))] end

          (* ---- Package-Local Nicknames (`%pln-*`) ---- *)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%pln-local-nicknames", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VOpaque (ExInterpPkg p)] => 
              let val reg = #pkgReg (unVM vm) in
                P.setPlnEnabled (reg, true);
                [valuesToList (List.map (fn (nick, tgt) =>
                   VCons {id = allocUid (), car = ref (makeStr nick), cdr = ref (VOpaque (ExInterpPkg tgt)), host = ref NONE})
                   (P.packageLocalNicknames (reg, p) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%pln-locally-nicknamed-by-list", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VOpaque (ExInterpPkg target)] => 
              let val reg = #pkgReg (unVM vm) in
                P.setPlnEnabled (reg, true);
                [valuesToList (List.map (fn pk => VOpaque (ExInterpPkg pk))
                   (P.packageLocallyNicknamedByList (reg, target) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%pln-add-local-nickname", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [nickV, VOpaque (ExInterpPkg target), VOpaque (ExInterpPkg inPkg)] => 
              let
                val reg = #pkgReg (unVM vm)
                val nick = case interpStrOpt nickV of SOME s => s | NONE => err ("TYPE-ERROR", "%pln-add-local-nickname: expected string")
              in
                P.setPlnEnabled (reg, true);
                P.addPackageLocalNickname (reg, nick, target, inPkg)
                  handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message);
                [VOpaque (ExInterpPkg inPkg)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%pln-remove-local-nickname", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [nickV, VOpaque (ExInterpPkg inPkg)] => 
              let
                val reg = #pkgReg (unVM vm)
                val nick = case interpStrOpt nickV of SOME s => s | NONE => err ("TYPE-ERROR", "%pln-remove-local-nickname: expected string")
              in
                P.setPlnEnabled (reg, true);
                [boolVal (P.removePackageLocalNickname (reg, nick, inPkg)
                  handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message))]
              end

          (* ---- OS, Environment & Subprocess (`%os-*`) ---- *)
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-getenv", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [kV] => 
              let
                val key = case interpStrOpt kV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-getenv: expected string")
                val ov = #osEnvOverlay (unVM vm)
                val res =
                  case List.find (fn (k, _) => k = key) (!ov) of
                    SOME (_, SOME v) => makeStr v
                  | SOME (_, NONE) => VNil
                  | NONE => (case OS.Process.getEnv key of SOME v => makeStr v | NONE => VNil)
              in
                [res]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-setenv", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [kV, vV, owV] => 
              let
                val key = case interpStrOpt kV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-setenv: expected string")
                val valStr = case interpStrOpt vV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-setenv: expected string")
                val ow = case owV of VNil => false | _ => true
                val ov = #osEnvOverlay (unVM vm)
                val cur =
                  case List.find (fn (k, _) => k = key) (!ov) of
                    SOME (_, vOpt) => vOpt
                  | NONE => OS.Process.getEnv key
              in
                case cur of
                  SOME existing =>
                    if ow then (ov := (key, SOME valStr) :: List.filter (fn (k, _) => k <> key) (!ov); [makeStr valStr])
                    else [makeStr existing]
                | NONE => (ov := (key, SOME valStr) :: List.filter (fn (k, _) => k <> key) (!ov); [makeStr valStr])
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-unsetenv", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [kV] => 
              let
                val key = case interpStrOpt kV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-unsetenv: expected string")
                val ov = #osEnvOverlay (unVM vm)
                val cur =
                  case List.find (fn (k, _) => k = key) (!ov) of
                    SOME (_, vOpt) => vOpt
                  | NONE => OS.Process.getEnv key
              in
                ov := (key, NONE) :: List.filter (fn (k, _) => k <> key) (!ov);
                [boolVal (Option.isSome cur)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-environ", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => 
              let
                val ov = !(#osEnvOverlay (unVM vm))
                fun entryKey s =
                  let fun lp i = if i >= String.size s then s else if String.sub (s, i) = #"=" then String.substring (s, 0, i) else lp (i + 1)
                  in lp 0 end
                val baseFiltered = List.filter (fn e => not (List.exists (fn (k, _) => k = entryKey e) ov)) (Posix.ProcEnv.environ ())
                val added = List.mapPartial (fn (k, SOME v) => SOME (k ^ "=" ^ v) | (_, NONE) => NONE) ov
              in
                [valuesToList (List.map makeStr (baseFiltered @ added))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%os-argv", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [] => [valuesToList (List.map makeStr (CommandLine.arguments ()))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("%os-exit", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [codeV, abortV] => 
              let
                val code = Int.mod (smallInt codeV, 256)
                val abortP = case abortV of VNil => false | _ => true
              in
                if abortP then Posix.Process.exit (Word8.fromInt code)
                else (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr;
                      if code = 0 then OS.Process.exit OS.Process.success else Posix.Process.exit (Word8.fromInt code))
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-getcwd", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [] => 
              [(makeStr (OS.FileSys.getDir ()) handle OS.SysErr (msg, _) => err ("FILE-ERROR", "%os-getcwd: " ^ msg))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-chdir", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [dirV] => 
              let val dir = case interpStrOpt dirV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-chdir: expected string") in
                [(OS.FileSys.chDir dir; makeStr dir) handle OS.SysErr (msg, _) => err ("FILE-ERROR", "%os-chdir: " ^ msg)]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-stat", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [pathV, followV] => 
              let
                val path = case interpStrOpt pathV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-stat: expected string")
                val stOpt =
                  (SOME (if (case followV of VNil => false | _ => true) then Posix.FileSys.stat path else Posix.FileSys.lstat path))
                  handle OS.SysErr _ => NONE
              in
                case stOpt of
                  NONE => [VNil]
                | SOME st =>
                    let
                      val kindKw =
                        if Posix.FileSys.ST.isReg st then "REGULAR-FILE"
                        else if Posix.FileSys.ST.isDir st then "DIRECTORY"
                        else if Posix.FileSys.ST.isLink st then "SYMBOLIC-LINK"
                        else if Posix.FileSys.ST.isFIFO st then "FIFO"
                        else if Posix.FileSys.ST.isSock st then "SOCKET"
                        else if Posix.FileSys.ST.isChr st then "CHARACTER-DEVICE"
                        else if Posix.FileSys.ST.isBlk st then "BLOCK-DEVICE"
                        else "OTHER"
                    in
                      [valuesToList [
                        internSym (vm, kwSym "KIND"), internSym (vm, kwSym kindKw),
                        internSym (vm, kwSym "SIZE"), VFix (Position.toLarge (Posix.FileSys.ST.size st)),
                        internSym (vm, kwSym "MODE"), VFix (SysWord.toLargeInt (Posix.FileSys.S.toWord (Posix.FileSys.ST.mode st))),
                        internSym (vm, kwSym "MTIME"), VFix (Time.toSeconds (Posix.FileSys.ST.mtime st)),
                        internSym (vm, kwSym "ATIME"), VFix (Time.toSeconds (Posix.FileSys.ST.atime st)),
                        internSym (vm, kwSym "CTIME"), VFix (Time.toSeconds (Posix.FileSys.ST.ctime st))
                      ]]
                    end
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-mkdir", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [pathV, modeV] => 
              let
                val path = case interpStrOpt pathV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-mkdir: expected string")
                val mode = smallInt modeV
              in
                (Posix.FileSys.mkdir (path, Posix.FileSys.S.fromWord (SysWord.fromInt mode)); [VT])
                handle OS.SysErr (msg, _) => err ("FILE-ERROR", "%os-mkdir: " ^ msg)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-rmdir", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [pathV] => 
              let val path = case interpStrOpt pathV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-rmdir: expected string") in
                (OS.FileSys.rmDir path; [VT]) handle OS.SysErr (msg, _) => err ("FILE-ERROR", "%os-rmdir: " ^ msg)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-waitpid", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [pidV, nonblockV] => 
              let
                val pid = smallInt pidV
                fun decSt st =
                  case st of
                    Posix.Process.W_EXITED => 0
                  | Posix.Process.W_EXITSTATUS w => Word8.toInt w
                  | Posix.Process.W_SIGNALED s => 128 + SysWord.toInt (Posix.Signal.toWord s)
                  | Posix.Process.W_STOPPED s => 128 + SysWord.toInt (Posix.Signal.toWord s)
              in
                if (case nonblockV of VNil => false | _ => true) then
                  (case Subprocess.poll (SOME pid) of
                     SOME e => [VFix (IntInf.fromInt (decSt (#status e)))]
                   | NONE => [VNil])
                  handle OS.SysErr (msg, _) => err ("PROGRAM-ERROR", "%os-waitpid: " ^ msg)
                else
                  let val e = Subprocess.wait (SOME pid) handle OS.SysErr (msg, _) => err ("PROGRAM-ERROR", "%os-waitpid: " ^ msg) in
                    [VFix (IntInf.fromInt (decSt (#status e)))]
                  end
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-kill", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [pidV, sigV] => 
              ((Posix.Process.kill (Posix.Process.K_PROC (Posix.Process.wordToPid (SysWord.fromInt (smallInt pidV))),
                                    Posix.Signal.fromWord (SysWord.fromInt (smallInt sigV)));
                [VT])
               handle OS.SysErr (msg, _) => err ("PROGRAM-ERROR", "%os-kill: " ^ msg))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("%os-run-program", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [progV, argsV, envSpecV, dirSpecV, searchV, inSpecV, outSpecV, errSpecV, waitV] => 
              let
                val prog = case interpStrOpt progV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-run-program: expected program string")
                val args = List.map (fn x => case interpStrOpt x of SOME s => s | NONE => err ("TYPE-ERROR", "%os-run-program: expected string arg")) (Option.getOpt (listToValues argsV, []))
                val waitP = case waitV of VNil => false | _ => true
                val search = case searchV of VNil => false | _ => true
                val dirOpt = case dirSpecV of VNil => NONE | d => interpStrOpt d
                val ov = !(#osEnvOverlay (unVM vm))
                val envOpt =
                  case envSpecV of
                    VNil => SOME []
                  | VCons _ => SOME (List.map (fn x => case interpStrOpt x of SOME s => s | NONE => err ("TYPE-ERROR", "%os-run-program: expected env string")) (Option.getOpt (listToValues envSpecV, [])))
                  | _ =>
                      if List.null ov then NONE
                      else
                        let
                          fun entryKey s = let fun lp i = if i >= String.size s then s else if String.sub (s, i) = #"=" then String.substring (s, 0, i) else lp (i + 1) in lp 0 end
                          val baseFiltered = List.filter (fn e => not (List.exists (fn (k, _) => k = entryKey e) ov)) (Posix.ProcEnv.environ ())
                          val added = List.mapPartial (fn (k, SOME v) => SOME (k ^ "=" ^ v) | (_, NONE) => NONE) ov
                        in
                          SOME (baseFiltered @ added)
                        end
                val rwMode = Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr, Posix.FileSys.S.irgrp, Posix.FileSys.S.iroth]
                val openFds : Posix.IO.file_desc list ref = ref []
                val tmpFiles : string list ref = ref []
                fun trackFd fd = (openFds := fd :: !openFds; SysWord.toInt (Posix.FileSys.fdToWord fd))
                fun cleanupFds () = (List.app (fn fd => (Posix.IO.close fd handle _ => ())) (!openFds); openFds := [])
                fun cleanupTmps () = (List.app (fn p => (OS.FileSys.remove p handle _ => ())) (!tmpFiles); tmpFiles := [])
                fun fileTuplePath (VCons {car, cdr = ref (VCons {car = c2, ...}), ...}) =
                      (case !car of VSym {name = "FILE", ...} => interpStrOpt (!c2) | _ => NONE)
                  | fileTuplePath _ = NONE
                fun isKw (VSym {pkg = SOME "KEYWORD", name, ...}, nm) = name = nm
                  | isKw _ = false
                val inFdOpt =
                  case inSpecV of
                    VNil => SOME (trackFd (Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])))
                  | VT => NONE
                  | _ =>
                      (case fileTuplePath inSpecV of
                         SOME p => SOME (trackFd (Posix.FileSys.openf (p, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])))
                       | NONE =>
                           let
                             val s = case interpStrOpt inSpecV of SOME x => x | NONE => err ("TYPE-ERROR", "%os-run-program: bad input spec")
                             val tmp = OS.FileSys.tmpName ()
                             val () = FileIo.writeText (tmp, s)
                             val () = tmpFiles := tmp :: !tmpFiles
                           in
                             SOME (trackFd (Posix.FileSys.openf (tmp, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])))
                           end)
                val outCapPath : string option ref = ref NONE
                val outFdOpt =
                  case outSpecV of
                    VNil => SOME (trackFd (Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [])))
                  | VT => NONE
                  | _ =>
                      if isKw (outSpecV, "STRING") then
                        if waitP then
                          let val tmp = OS.FileSys.tmpName () in
                            tmpFiles := tmp :: !tmpFiles; outCapPath := SOME tmp;
                            SOME (trackFd (Posix.FileSys.createf (tmp, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], rwMode)))
                          end
                        else SOME (trackFd (Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [])))
                      else case fileTuplePath outSpecV of
                             SOME p => SOME (trackFd (Posix.FileSys.createf (p, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], rwMode)))
                           | NONE => NONE
                val errCapPath : string option ref = ref NONE
                val errFdOpt =
                  case errSpecV of
                    VNil => SOME (trackFd (Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [])))
                  | VT => NONE
                  | _ =>
                      if isKw (errSpecV, "OUTPUT") then outFdOpt
                      else if isKw (errSpecV, "STRING") then
                        if waitP then
                          let val tmp = OS.FileSys.tmpName () in
                            tmpFiles := tmp :: !tmpFiles; errCapPath := SOME tmp;
                            SOME (trackFd (Posix.FileSys.createf (tmp, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], rwMode)))
                          end
                        else SOME (trackFd (Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [])))
                      else case fileTuplePath errSpecV of
                             SOME p => SOME (trackFd (Posix.FileSys.createf (p, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], rwMode)))
                           | NONE => NONE
                val pid =
                  (Subprocess.spawn {
                     program = prog, args = prog :: args, env = envOpt, search = search,
                     dir = dirOpt, stdin = inFdOpt, stdout = outFdOpt, stderr = errFdOpt,
                     group = false, limits = Subprocess.unlimited
                   } handle e => (cleanupFds (); cleanupTmps (); raise e))
                val () = cleanupFds ()
                fun decSt st =
                  case st of Posix.Process.W_EXITED => 0 | Posix.Process.W_EXITSTATUS w => Word8.toInt w
                           | Posix.Process.W_SIGNALED s => 128 + SysWord.toInt (Posix.Signal.toWord s)
                           | Posix.Process.W_STOPPED s => 128 + SysWord.toInt (Posix.Signal.toWord s)
                fun readTmp p = FileIo.readText p
              in
                if waitP then
                  let
                    val ended = Subprocess.wait (SOME pid) handle e => (cleanupTmps (); raise e)
                    val outV = case !outCapPath of SOME p => makeStr (readTmp p) | NONE => VNil
                    val errV = case !errCapPath of SOME p => makeStr (readTmp p) | NONE => VNil
                    val () = cleanupTmps ()
                  in
                    [valuesToList [outV, errV, VFix (IntInf.fromInt (decSt (#status ended)))]]
                  end
                else
                  (cleanupTmps ();
                   [valuesToList [VFix (IntInf.fromInt pid)]])
              end

          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("streamp", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (ExInterpStream _)] => [VT]
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$stream-std-var", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              let
                val s = case v of VSym {name, ...} => name | _ => err ("TYPE-ERROR", "$stream-std-var: expected keyword")
              in
                if s = "STANDARD-INPUT" then [iStreamVal (iCurStdIn vm)]
                else if s = "STANDARD-OUTPUT" then [iStreamVal (iCurStdOut vm)]
                else if s = "ERROR-OUTPUT" then [iStreamVal (iCurErrOut vm)]
                else if s = "TRACE-OUTPUT" then [iStreamVal (iCurTraceOut vm)]
                else if s = "TERMINAL-IO" then [iStreamVal (iCurTermIo vm)]
                else if s = "DEBUG-IO" then [iStreamVal (iCurDebugIo vm)]
                else if s = "QUERY-IO" then [iStreamVal (iCurQueryIo vm)]
                else err ("PROGRAM-ERROR", "$stream-std-var: unknown " ^ s)
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-class-tag", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [VOpaque (ExInterpStream (IStream r))] => 
              let
                val tag =
                  case #backing r of
                    IFile _ => "FILE-STREAM"
                  | IStringIn _ => "STRING-STREAM"
                  | IStringOut _ => "STRING-STREAM"
                  | ISynonym _ => "SYNONYM-STREAM"
                  | IBroadcast _ => "BROADCAST-STREAM"
                  | IConcatenated _ => "CONCATENATED-STREAM"
                  | ITwoWay _ => "TWO-WAY-STREAM"
                  | IEcho _ => "ECHO-STREAM"
                  | _ => "STREAM"
              in
                [internSym (vm, kwSym tag)]
              end
          | [_] => [VNil]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$stream-pathname-str", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [v] => 
              (case iStreamPathOpt v of SOME p => [makeStr p] | NONE => [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$stream-open", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            [pathV, dirV, bitsV, signedV, charPV, ifExV, ifDneV, extFmtV] => 
              let
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)
                val path = case interpStrOpt pathV of SOME p => p | NONE => err ("TYPE-ERROR", "open: expected pathname")
                val dirNm = case dirV of VSym {name, ...} => name | _ => "INPUT"
                val dir = if dirNm = "INPUT" then ISIn else if dirNm = "OUTPUT" then ISOut else if dirNm = "IO" then ISInOut else ISProbe
                val bits = smallInt bitsV
                fun notNil (VNil) = false | notNil _ = true
                val signedP = notNil signedV
                val charP = notNil charPV
                val ifEx = case ifExV of VNil => "NIL" | VSym {name, ...} => name | _ => "DEFAULT"
                val ifDne = case ifDneV of VNil => "NIL" | VSym {name, ...} => name | _ => "DEFAULT"
                val extFmt = case extFmtV of VSym {name, ...} => name | _ => "UTF-8"
              in
                case iOpenFile (raiseStreamCond, path, dir, bits, signedP, charP, ifEx, ifDne, extFmt) of
                  SOME s => [iStreamVal s]
                | NONE => [VNil]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-close", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v, abortV] => 
              (case v of
                 VOpaque (ExInterpStream s) => [boolVal (iClose (s, case abortV of VNil => false | _ => true))]
               | _ => err ("TYPE-ERROR", "close: expected stream"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("close", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            v :: rest => 
              (case v of
                 VOpaque (ExInterpStream s) =>
                   let val ab = case rest of [] => false | [VNil] => false | [_] => true | _ => err ("PROGRAM-ERROR", "close: too many arguments") in
                     [boolVal (iClose (s, ab))]
                   end
               | _ => err ("TYPE-ERROR", "close: expected stream"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-make-string-output", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            [et] => 
              [iStreamVal (makeIStream (ISOut, IStringOut {chunks = ref [], len = ref 0, elemType = et}))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$stream-make-broadcast", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [lstV] => 
              let
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)
                val xs =
                  case listToValues lstV of
                    SOME vs => vs
                  | NONE => err ("TYPE-ERROR", "make-broadcast-stream: expected stream list")
                val strms = List.map (fn v =>
                  case v of
                    VOpaque (ExInterpStream s) =>
                      if iOutputP (raiseStreamCond, s) then s
                      else err ("TYPE-ERROR", "make-broadcast-stream: expected output stream")
                  | _ => err ("TYPE-ERROR", "make-broadcast-stream: expected stream")) xs
              in
                [iStreamVal (makeIStream (ISOut, IBroadcast strms))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-make-concatenated", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [lstV] => 
              let
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)
                val xs =
                  case listToValues lstV of
                    SOME vs => vs
                  | NONE => err ("TYPE-ERROR", "make-concatenated-stream: expected stream list")
                val strms = List.map (fn v =>
                  case v of
                    VOpaque (ExInterpStream s) =>
                      if iInputP (raiseStreamCond, s) then s
                      else err ("TYPE-ERROR", "make-concatenated-stream: expected input stream")
                  | _ => err ("TYPE-ERROR", "make-concatenated-stream: expected stream")) xs
              in
                [iStreamVal (makeIStream (ISIn, IConcatenated (ref strms)))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("make-string-output-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
          case args of
            _ => 
              [iStreamVal (makeIStream (ISOut, IStringOut {chunks = ref [], len = ref 0, elemType = internSym (vm, clSym "CHARACTER")}))]
      );
      reg ("make-string-input-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
        in
          case args of
            args0 => 
              let
                val (s, st, enOpt) =
                  case args0 of
                    [sv] => (case interpStrOpt sv of SOME x => (x, 0, NONE) | NONE => err ("TYPE-ERROR", "make-string-input-stream: expected string"))
                  | [sv, stV] => (case interpStrOpt sv of SOME x => (x, smallInt stV, NONE) | NONE => err ("TYPE-ERROR", "make-string-input-stream: expected string"))
                  | [sv, stV, VNil] => (case interpStrOpt sv of SOME x => (x, smallInt stV, NONE) | NONE => err ("TYPE-ERROR", "make-string-input-stream: expected string"))
                  | [sv, stV, enV] => (case interpStrOpt sv of SOME x => (x, smallInt stV, SOME (smallInt enV)) | NONE => err ("TYPE-ERROR", "make-string-input-stream: expected string"))
                  | _ => err ("PROGRAM-ERROR", "make-string-input-stream: invalid arguments")
                val all = Array.fromList (Utf8.explode s)
                val len = Array.length all
                val en = case enOpt of NONE => len | SOME e => e
              in
                if st < 0 orelse en < st orelse en > len then err ("PROGRAM-ERROR", "make-string-input-stream: invalid bounds")
                else
                  let val sl = en - st val arr = Array.tabulate (sl, fn i => Array.sub (all, st + i)) in
                    [iStreamVal (makeIStream (ISIn, IStringIn {codes = arr, cursor = ref 0, endIdx = sl}))]
                  end
              end
        end
      );
      reg ("get-output-stream-string", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VOpaque (ExInterpStream (IStream r))] => 
              (case #backing r of
                 IStringOut {chunks, len, ...} =>
                   let val cps = List.concat (List.rev (!chunks)) in
                     chunks := []; len := 0; #column r := 0;
                     [makeStr (Utf8.implode cps)]
                   end
               | _ => err ("TYPE-ERROR", "get-output-stream-string: expected output string-stream"))
          | [_] => err ("TYPE-ERROR", "get-output-stream-string: expected string-stream")
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("make-synonym-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [v] => 
              (case valueToSymCell (vm, v) of
                 SOME cell => [iStreamVal (makeIStream (ISInOut, ISynonym cell))]
               | NONE => err ("TYPE-ERROR", "make-synonym-stream: expected symbol"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("synonym-stream-symbol", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VOpaque (ExInterpStream (IStream r))] => 
              (case #backing r of ISynonym cell => [#sym cell] | _ => err ("TYPE-ERROR", "synonym-stream-symbol: expected synonym-stream"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("make-broadcast-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            xs => 
              let
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)
                val strms = List.map (fn v =>
                  case v of
                    VOpaque (ExInterpStream s) =>
                      if iOutputP (raiseStreamCond, s) then s
                      else err ("TYPE-ERROR", "make-broadcast-stream: expected output stream")
                  | _ => err ("TYPE-ERROR", "make-broadcast-stream: expected stream")) xs
              in
                [iStreamVal (makeIStream (ISOut, IBroadcast strms))]
              end
        end
      );
      reg ("broadcast-stream-streams", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VOpaque (ExInterpStream (IStream r))] => 
              (case #backing r of IBroadcast xs => [valuesToList (List.map iStreamVal xs)]
               | _ => err ("TYPE-ERROR", "broadcast-stream-streams: expected broadcast-stream"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("make-concatenated-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            xs => 
              let
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)
                val strms = List.map (fn v =>
                  case v of
                    VOpaque (ExInterpStream s) =>
                      if iInputP (raiseStreamCond, s) then s
                      else err ("TYPE-ERROR", "make-concatenated-stream: expected input stream")
                  | _ => err ("TYPE-ERROR", "make-concatenated-stream: expected stream")) xs
              in
                [iStreamVal (makeIStream (ISIn, IConcatenated (ref strms)))]
              end
        end
      );
      reg ("concatenated-stream-streams", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VOpaque (ExInterpStream (IStream r))] => 
              (case #backing r of IConcatenated rxs => [valuesToList (List.map iStreamVal (!rxs))]
               | _ => err ("TYPE-ERROR", "concatenated-stream-streams: expected concatenated-stream"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("make-two-way-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [inpV, outpV] => 
              let
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)
                val inp = case inpV of VOpaque (ExInterpStream s) => if iInputP (raiseStreamCond, s) then s else err ("TYPE-ERROR", "make-two-way-stream: expected input stream")
                                     | _ => err ("TYPE-ERROR", "make-two-way-stream: expected stream")
                val outp = case outpV of VOpaque (ExInterpStream s) => if iOutputP (raiseStreamCond, s) then s else err ("TYPE-ERROR", "make-two-way-stream: expected output stream")
                                       | _ => err ("TYPE-ERROR", "make-two-way-stream: expected stream")
              in
                [iStreamVal (makeIStream (ISInOut, ITwoWay {input = inp, output = outp}))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("two-way-stream-input-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VOpaque (ExInterpStream (IStream r))] => 
              (case #backing r of ITwoWay {input, ...} => [iStreamVal input] | _ => err ("TYPE-ERROR", "expected two-way-stream"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("two-way-stream-output-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VOpaque (ExInterpStream (IStream r))] => 
              (case #backing r of ITwoWay {output, ...} => [iStreamVal output] | _ => err ("TYPE-ERROR", "expected two-way-stream"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("make-echo-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [inpV, outpV] => 
              let
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)
                val inp = case inpV of VOpaque (ExInterpStream s) => if iInputP (raiseStreamCond, s) then s else err ("TYPE-ERROR", "make-echo-stream: expected input stream")
                                     | _ => err ("TYPE-ERROR", "make-echo-stream: expected stream")
                val outp = case outpV of VOpaque (ExInterpStream s) => if iOutputP (raiseStreamCond, s) then s else err ("TYPE-ERROR", "make-echo-stream: expected output stream")
                                       | _ => err ("TYPE-ERROR", "make-echo-stream: expected stream")
              in
                [iStreamVal (makeIStream (ISInOut, IEcho {input = inp, output = outp}))]
              end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("echo-stream-input-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VOpaque (ExInterpStream (IStream r))] => 
              (case #backing r of IEcho {input, ...} => [iStreamVal input] | _ => err ("TYPE-ERROR", "expected echo-stream"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("echo-stream-output-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VOpaque (ExInterpStream (IStream r))] => 
              (case #backing r of IEcho {output, ...} => [iStreamVal output] | _ => err ("TYPE-ERROR", "expected echo-stream"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("stream-error-stream", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
        in
          case args of
            [VCondition {condType, slots, ...}] => 
              if builtinSubtype (condType, clSym "STREAM-ERROR") then
                case List.find (fn (k, _) => k = "STREAM") slots of
                  SOME (_, sv) => [sv]
                | NONE => [VNil]
              else err ("TYPE-ERROR", "stream-error-stream: expected STREAM-ERROR")
          | [v as VOpaque (InterpClosInstance inst)] => 
              if condMatchesType (vm, applyVal, v, clSym "STREAM-ERROR") then
                let
                  val w = !(#wrapper inst)
                  val names = #slotNames w
                  val n = Vector.length names
                  fun findIdx i =
                    if i >= n then NONE
                    else case Vector.sub (names, i) of
                           VSym {name = "STREAM", ...} => SOME i
                         | _ => findIdx (i + 1)
                in
                  case findIdx 0 of
                    SOME idx =>
                      let val sv = Array.sub (!(#slots inst), idx) in
                        case sv of VOpaque InterpUnboundSlot => [VNil] | _ => [sv]
                      end
                  | NONE => [VNil]
                end
              else err ("TYPE-ERROR", "stream-error-stream: expected STREAM-ERROR")
          | [_] => err ("TYPE-ERROR", "stream-error-stream: expected STREAM-ERROR")
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("input-stream-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [v] => [boolVal (iInputP (raiseStreamCond, needS v))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("output-stream-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [v] => [boolVal (iOutputP (raiseStreamCond, needS v))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("open-stream-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [v] => [boolVal (iOpenP (needS v))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("interactive-stream-p", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [v] => [boolVal (iInteractiveP (raiseStreamCond, needS v))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("stream-element-type", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [v] => [iElemType (vm, raiseStreamCond, needS v)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("stream-external-format", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [v] => [iExtFmt (vm, raiseStreamCond, needS v)]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("file-length", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [v] => 
                    (case iFileLength (raiseStreamCond, needS v) of SOME z => [VFix z] | NONE => [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("file-position", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [v] => 
                    (case iFilePosGet (raiseStreamCond, needS v) of SOME z => [VFix z] | NONE => [VNil])
          | [v, p] => [boolVal (iFilePosSet (raiseStreamCond, needS v, p))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("file-string-length", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [v, obj] => 
                    (case iFileStringLength (raiseStreamCond, needS v, obj) of SOME z => [VFix z] | NONE => [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-read-char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

                fun isTruthyV VNil = false | isTruthyV _ = true

        in
          case args of
            [sv, eofErrV, eofVal, _] => 
                    let val s = resolveIn sv in
                      case iReadChar (raiseStreamCond, s) of
                        SOME cp => [VChar cp]
                      | NONE => if isTruthyV eofErrV then raise (raiseStreamCond ("END-OF-FILE", "End of file in read-char", [("STREAM", iStreamVal s)])) else [eofVal]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("read-char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

        in
          case args of
            opt => 
                    let val s = resolveIn (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "read-char: too many args")) in
                      case iReadChar (raiseStreamCond, s) of
                        SOME cp => [VChar cp]
                      | NONE => raise (raiseStreamCond ("END-OF-FILE", "End of file in read-char", [("STREAM", iStreamVal s)]))
                    end
        end
      );
      reg ("$stream-read-char-no-hang", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

                fun isTruthyV VNil = false | isTruthyV _ = true

        in
          case args of
            [sv, eofErrV, eofVal, _] => 
                    let val s = resolveIn sv in
                      case iReadCharNoHang (raiseStreamCond, s) of
                        {eof = true, ...} => if isTruthyV eofErrV then raise (raiseStreamCond ("END-OF-FILE", "End of file in read-char-no-hang", [("STREAM", iStreamVal s)])) else [eofVal]
                      | {eof = false, ch = NONE} => [VNil]
                      | {ch = SOME cp, ...} => [VChar cp]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("read-char-no-hang", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

        in
          case args of
            opt => 
                    let val s = resolveIn (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "read-char-no-hang: too many args")) in
                      case iReadCharNoHang (raiseStreamCond, s) of
                        {eof = true, ...} => raise (raiseStreamCond ("END-OF-FILE", "End of file in read-char-no-hang", [("STREAM", iStreamVal s)]))
                      | {eof = false, ch = NONE} => [VNil]
                      | {ch = SOME cp, ...} => [VChar cp]
                    end
        end
      );
      reg ("$stream-peek-char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

                fun isTruthyV VNil = false | isTruthyV _ = true

        in
          case args of
            [ptV, sv, eofErrV, eofVal, _] => 
                    let val s = resolveIn sv in
                      case iPeekChar (raiseStreamCond, ptV, s) of
                        SOME cp => [VChar cp]
                      | NONE => if isTruthyV eofErrV then raise (raiseStreamCond ("END-OF-FILE", "End of file in peek-char", [("STREAM", iStreamVal s)])) else [eofVal]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("peek-char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

        in
          case args of
            opt => 
                    let
                      val (pt, sv) = case opt of [] => (VNil, VNil) | [p] => (p, VNil) | [p, s] => (p, s) | _ => err ("PROGRAM-ERROR", "peek-char: too many args")
                      val s = resolveIn sv
                    in
                      case iPeekChar (raiseStreamCond, pt, s) of
                        SOME cp => [VChar cp]
                      | NONE => raise (raiseStreamCond ("END-OF-FILE", "End of file in peek-char", [("STREAM", iStreamVal s)]))
                    end
        end
      );
      reg ("$stream-unread-char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

        in
          case args of
            [chV, sv] => 
                    (case chV of
                       VChar cp => (iUnreadChar (raiseStreamCond, cp, resolveIn sv); [VNil])
                     | _ => err ("TYPE-ERROR", "unread-char: expected character"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("unread-char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

        in
          case args of
            chV :: opt => 
                    let val s = resolveIn (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "unread-char: too many args")) in
                      case chV of VChar cp => (iUnreadChar (raiseStreamCond, cp, s); [VNil]) | _ => err ("TYPE-ERROR", "unread-char: expected character")
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-read-line-pair", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

                fun isTruthyV VNil = false | isTruthyV _ = true

        in
          case args of
            [sv, eofErrV, eofVal, _] => 
                    let val s = resolveIn sv in
                      case iReadLine (raiseStreamCond, s) of
                        SOME (line, missP) => [VCons {id = allocUid (), car = ref (makeStr line), cdr = ref (boolVal missP), host = ref NONE}]
                      | NONE =>
                          if isTruthyV eofErrV then raise (raiseStreamCond ("END-OF-FILE", "End of file in read-line", [("STREAM", iStreamVal s)]))
                          else [VCons {id = allocUid (), car = ref eofVal, cdr = ref VT, host = ref NONE}]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-listen", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

        in
          case args of
            [sv] => [boolVal (iListen (raiseStreamCond, resolveIn sv))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("listen", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

        in
          case args of
            opt => [boolVal (iListen (raiseStreamCond, resolveIn (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "listen: too many args"))))]
        end
      );
      reg ("$stream-clear-input", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

        in
          case args of
            [sv] => (iClearInput (raiseStreamCond, resolveIn sv); [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("clear-input", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveIn = resolveInStream (vm, applyVal, nm, span)

        in
          case args of
            opt => (iClearInput (raiseStreamCond, resolveIn (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "clear-input: too many args"))); [VNil])
        end
      );
      reg ("$stream-write-char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            [chV, sv] => 
                    (case chV of VChar cp => (iWriteChar (raiseStreamCond, cp, resolveOut sv); [chV]) | _ => err ("TYPE-ERROR", "write-char: expected character"))
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("write-char", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            chV :: opt => 
                    let val s = resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "write-char: too many args")) in
                      case chV of VChar cp => (iWriteChar (raiseStreamCond, cp, s); [chV]) | _ => err ("TYPE-ERROR", "write-char: expected character")
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-write-string", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            [strV, sv, startV, endV] => 
                    let
                      val str = case interpStrOpt strV of SOME x => x | NONE => err ("TYPE-ERROR", "write-string: expected string")
                      val cps = Array.fromList (Utf8.explode str)
                      val len = Array.length cps
                      val st = smallInt startV
                      val en = case endV of VNil => len | _ => smallInt endV
                      val () = if st < 0 orelse en < st orelse en > len then err ("PROGRAM-ERROR", "write-string: invalid bounds") else ()
                      val sub = Utf8.implode (List.tabulate (en - st, fn i => Array.sub (cps, st + i)))
                    in
                      iWriteStr (raiseStreamCond, sub, resolveOut sv);
                      [strV]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("write-string", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            strV :: opt => 
                    let
                      val str = case interpStrOpt strV of SOME x => x | NONE => err ("TYPE-ERROR", "write-string: expected string")
                      val s = resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "write-string: too many args"))
                    in
                      iWriteStr (raiseStreamCond, str, s);
                      [strV]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-write-line", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            [strV, sv, startV, endV] => 
                    let
                      val str = case interpStrOpt strV of SOME x => x | NONE => err ("TYPE-ERROR", "write-line: expected string")
                      val cps = Array.fromList (Utf8.explode str)
                      val len = Array.length cps
                      val st = smallInt startV
                      val en = case endV of VNil => len | _ => smallInt endV
                      val () = if st < 0 orelse en < st orelse en > len then err ("PROGRAM-ERROR", "write-line: invalid bounds") else ()
                      val sub = Utf8.implode (List.tabulate (en - st, fn i => Array.sub (cps, st + i)))
                      val s = resolveOut sv
                    in
                      iWriteStr (raiseStreamCond, sub, s);
                      iWriteChar (raiseStreamCond, 10, s);
                      [strV]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("write-line", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            strV :: opt => 
                    let
                      val str = case interpStrOpt strV of SOME x => x | NONE => err ("TYPE-ERROR", "write-line: expected string")
                      val s = resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "write-line: too many args"))
                    in
                      iWriteStr (raiseStreamCond, str, s);
                      iWriteChar (raiseStreamCond, 10, s);
                      [strV]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-terpri", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            [sv] => (iWriteChar (raiseStreamCond, 10, resolveOut sv); [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("terpri", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            opt => (iWriteChar (raiseStreamCond, 10, resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "terpri: too many args"))); [VNil])
        end
      );
      reg ("$stream-fresh-line", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            [sv] => [boolVal (iFreshLine (raiseStreamCond, resolveOut sv))]
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("fresh-line", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            opt => [boolVal (iFreshLine (raiseStreamCond, resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "fresh-line: too many args"))))]
        end
      );
      reg ("$stream-finish-output", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            [sv] => (iFinishOutput (raiseStreamCond, resolveOut sv); [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("finish-output", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            opt => (iFinishOutput (raiseStreamCond, resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "finish-output: too many args"))); [VNil])
        end
      );
      reg ("$stream-force-output", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            [sv] => (iFinishOutput (raiseStreamCond, resolveOut sv); [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("force-output", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            opt => (iFinishOutput (raiseStreamCond, resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "force-output: too many args"))); [VNil])
        end
      );
      reg ("$stream-clear-output", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            [sv] => (iClearOutput (raiseStreamCond, resolveOut sv); [VNil])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("clear-output", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            opt => (iClearOutput (raiseStreamCond, resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "clear-output: too many args"))); [VNil])
        end
      );
      reg ("$stream-read-byte", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

                fun isTruthyV VNil = false | isTruthyV _ = true

        in
          case args of
            [sv, eofErrV, eofVal] => 
                    let val s = needS sv in
                      case iReadByteInt (raiseStreamCond, s) of
                        SOME z => [VFix z]
                      | NONE => if isTruthyV eofErrV then raise (raiseStreamCond ("END-OF-FILE", "End of file in read-byte", [("STREAM", iStreamVal s)])) else [eofVal]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("read-byte", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [sv] => 
                    let val s = needS sv in
                      case iReadByteInt (raiseStreamCond, s) of
                        SOME z => [VFix z]
                      | NONE => raise (raiseStreamCond ("END-OF-FILE", "End of file in read-byte", [("STREAM", iStreamVal s)]))
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-write-byte", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [bv, sv] => 
                    let val z = fixInt bv val s = needS sv in
                      iWriteByteInt (raiseStreamCond, z, s);
                      [bv]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("write-byte", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

        in
          case args of
            [bv, sv] => 
                    let val z = fixInt bv val s = needS sv in
                      iWriteByteInt (raiseStreamCond, z, s);
                      [bv]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-read-sequence", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

                fun isCharEt v =
                  case v of VSym {name, ...} => (name = "CHARACTER" orelse name = "BASE-CHAR" orelse name = "STANDARD-CHAR") | _ => false

        in
          case args of
            [seqV, sv, startV, endV] => 
                    let
                      val s = needS sv
                      val st = smallInt startV
                      val charP = isCharEt (iElemType (vm, raiseStreamCond, s))
                      fun readEl () = if charP then Option.map VChar (iReadChar (raiseStreamCond, s))
                                      else Option.map VFix (iReadByteInt (raiseStreamCond, s))
                    in
                      case seqV of
                        VStr (arr, _) =>
                          let
                            val len = Array.length arr
                            val en = case endV of VNil => len | _ => smallInt endV
                            val () = if st < 0 orelse en < st orelse en > len then err ("PROGRAM-ERROR", "read-sequence: invalid bounds") else ()
                            fun lp i =
                              if i >= en then i
                              else case readEl () of
                                     NONE => i
                                   | SOME (VChar cp) => (Array.update (arr, i, cp); lp (i + 1))
                                   | SOME _ => err ("TYPE-ERROR", "read-sequence: cannot store non-char into string")
                          in [VFix (IntInf.fromInt (lp st))] end
                      | VVec {elems, ...} =>
                          if Array.length elems >= 1 andalso (case Array.sub (elems, 0) of VSym {name = "%CL-ARRAY", ...} => true | _ => false) then
                            [internSym (vm, kwSym "FALLBACK")]
                          else
                            let
                              val len = Array.length elems
                              val en = case endV of VNil => len | _ => smallInt endV
                              val () = if st < 0 orelse en < st orelse en > len then err ("PROGRAM-ERROR", "read-sequence: invalid bounds") else ()
                              fun lp i =
                                if i >= en then i
                                else case readEl () of NONE => i | SOME el => (Array.update (elems, i, el); lp (i + 1))
                            in [VFix (IntInf.fromInt (lp st))] end
                      | VBitVec {bits, ...} =>
                          let
                            val len = Array.length bits
                            val en = case endV of VNil => len | _ => smallInt endV
                            val () = if st < 0 orelse en < st orelse en > len then err ("PROGRAM-ERROR", "read-sequence: invalid bounds") else ()
                            fun lp i =
                              if i >= en then i
                              else case readEl () of
                                     NONE => i
                                   | SOME (VFix 0) => (Array.update (bits, i, false); lp (i + 1))
                                   | SOME (VFix 1) => (Array.update (bits, i, true); lp (i + 1))
                                   | SOME _ => err ("TYPE-ERROR", "read-sequence: expected bit 0 or 1")
                          in [VFix (IntInf.fromInt (lp st))] end
                      | VNil => [VFix (IntInf.fromInt st)]
                      | VCons _ =>
                          let
                            fun gather (VNil, acc) = List.rev acc
                              | gather (VCons {car, cdr, ...}, acc) = gather (!cdr, car :: acc)
                              | gather _ = err ("TYPE-ERROR", "read-sequence: improper list")
                            val cells = gather (seqV, [])
                            val len = List.length cells
                            val en = case endV of VNil => len | _ => smallInt endV
                            val () = if st < 0 orelse en < st orelse en > len then err ("PROGRAM-ERROR", "read-sequence: invalid bounds") else ()
                            fun drop (0, xs) = xs | drop (k, _ :: xs) = drop (k - 1, xs) | drop (_, []) = []
                            fun lp (i, []) = i
                              | lp (i, c :: rest) =
                                  if i >= en then i
                                  else case readEl () of NONE => i | SOME el => (c := el; lp (i + 1, rest))
                          in [VFix (IntInf.fromInt (lp (st, drop (st, cells))))] end
                      | _ => [internSym (vm, kwSym "FALLBACK")]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-write-sequence", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
fun fixInt v = case v of VFix z => z | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
fun smallInt v = IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val needS = needStream (vm, applyVal, nm, span)

                fun isCharEt v =
                  case v of VSym {name, ...} => (name = "CHARACTER" orelse name = "BASE-CHAR" orelse name = "STANDARD-CHAR") | _ => false

        in
          case args of
            [seqV, sv, startV, endV] => 
                    let
                      val s = needS sv
                      val st = smallInt startV
                      val charP = isCharEt (iElemType (vm, raiseStreamCond, s))
                      fun writeEl el =
                        if charP then (case el of VChar cp => iWriteChar (raiseStreamCond, cp, s) | _ => err ("TYPE-ERROR", "write-sequence: expected character"))
                        else (case el of VFix z => iWriteByteInt (raiseStreamCond, z, s) | _ => err ("TYPE-ERROR", "write-sequence: expected integer"))
                    in
                      (case seqV of
                         VStr (arr, _) =>
                           let
                             val len = Array.length arr
                             val en = case endV of VNil => len | _ => smallInt endV
                             val () = if st < 0 orelse en < st orelse en > len then err ("PROGRAM-ERROR", "write-sequence: invalid bounds") else ()
                           in
                             if charP then
                               iWriteStr (raiseStreamCond, Utf8.implode (List.tabulate (en - st, fn i => Array.sub (arr, st + i))), s)
                             else
                               err ("TYPE-ERROR", "write-sequence: cannot write string to binary stream");
                             [seqV]
                           end
                       | VVec {elems, ...} =>
                           if Array.length elems >= 1 andalso (case Array.sub (elems, 0) of VSym {name = "%CL-ARRAY", ...} => true | _ => false) then
                             [internSym (vm, kwSym "FALLBACK")]
                           else
                             let
                               val len = Array.length elems
                               val en = case endV of VNil => len | _ => smallInt endV
                               val () = if st < 0 orelse en < st orelse en > len then err ("PROGRAM-ERROR", "write-sequence: invalid bounds") else ()
                               fun lp i = if i >= en then () else (writeEl (Array.sub (elems, i)); lp (i + 1))
                             in lp st; [seqV] end
                       | VBitVec {bits, ...} =>
                           let
                             val len = Array.length bits
                             val en = case endV of VNil => len | _ => smallInt endV
                             val () = if st < 0 orelse en < st orelse en > len then err ("PROGRAM-ERROR", "write-sequence: invalid bounds") else ()
                             fun lp i = if i >= en then () else (writeEl (VFix (IntInf.fromInt (if Array.sub (bits, i) then 1 else 0))); lp (i + 1))
                           in lp st; [seqV] end
                       | VNil => [seqV]
                       | VCons _ =>
                           (case listToValues seqV of
                              SOME xs =>
                                let
                                  val len = List.length xs
                                  val en = case endV of VNil => len | _ => smallInt endV
                                  val () = if st < 0 orelse en < st orelse en > len then err ("PROGRAM-ERROR", "write-sequence: invalid bounds") else ()
                                  fun lp (_, []) = () | lp (i, x :: rest) = if i >= en then () else (if i >= st then writeEl x else (); lp (i + 1, rest))
                                in lp (0, xs); [seqV] end
                            | NONE => err ("TYPE-ERROR", "write-sequence: improper list"))
                       | _ => [internSym (vm, kwSym "FALLBACK")])
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-prin1", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            [v, sv] => (iWriteStr (raiseStreamCond, valueToString v, resolveOut sv); [v])
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-princ", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            [v, sv] => 
                    let val s = resolveOut sv in
                      (case interpStrOpt v of
                         SOME str => iWriteStr (raiseStreamCond, str, s)
                       | NONE =>
                           case v of
                             VChar cp => iWriteChar (raiseStreamCond, cp, s)
                           | _ => iWriteStr (raiseStreamCond, valueToString v, s));
                      [v]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-print", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        let
        fun err (ty, msg) = errPrim (vm, applyVal, span, ty, msg)
                val raiseStreamCond = makeStreamCondFn (vm, applyVal, span)

                val resolveOut = resolveOutStream (vm, applyVal, nm, span)

        in
          case args of
            [v, sv] => 
                    let val s = resolveOut sv in
                      iWriteChar (raiseStreamCond, 10, s);
                      iWriteStr (raiseStreamCond, valueToString v, s);
                      iWriteChar (raiseStreamCond, 32, s);
                      [v]
                    end
          | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
        end
      );
      reg ("$stream-col", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [_] => [VNil]
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$fast-write-to-string", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [_, _] => [VNil]
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$fast-write-object", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [_, _, _] => [VNil]
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      reg ("$fmt-write-int", fn ({vm, applyVal, execPrim, nm, span}, args) =>
        case args of
          [_, _, _, _, _] => [VNil]
        | _ => errPrim (vm, applyVal, span, "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
      );
      tbl
    end

  fun evalCore (vm : vm,
                initEnv : value ref IntMap.map,
                initBlocks : (int * bool ref) IntMap.map,
                initTags : (int * bool ref) IntMap.map,
                rootExp : C.cl_exp) : value list =
    let
      val vmRec = unVM vm
      val stepsRef = #stepsTaken vmRec
      val stepCheckRef = #stepCheckNeeded vmRec
      val hasDebugRef = #hasDebug vmRec
      val rawFramesRef = #rawFrames vmRec
      val hasExtra = #hasExtraPrims vmRec
      val extraTbl = #extraPrimTable vmRec
      val useFastPrim = not (#hasFastExtraOverride vmRec)

      fun slowStepTick (exp : C.cl_exp, env, blocks, tags) : unit =
        let
          val () =
            if !(#hasInterruptPoll vmRec) then
              case !(#interruptPollHook vmRec) of SOME f => f () | NONE => ()
            else ()
          val () =
            if #hasBudget vmRec then
              let val n = !stepsRef in
                case #stepLimit vmRec of
                  SOME lim => if n > lim then raise ExStepLimit else ()
                | NONE => ()
              end
            else ()
        in
          if !hasDebugRef then
            runStepHook (vm, exp, {lex = env, blocks = blocks, tags = tags})
          else ()
        end

      fun eval (env : value ref IntMap.map,
                blockEnv : (int * bool ref) IntMap.map,
                tagEnv : (int * bool ref) IntMap.map,
                exp : C.cl_exp) : value list =
        let
          val () = stepsRef := !stepsRef + 1
          val () = if !stepCheckRef then slowStepTick (exp, env, blockEnv, tagEnv) else ()
        in
          case exp of
            C.Lit d => [constToValue (vm, d)]
          | C.LexRef v =>
              (case IntMap.find (env, v) of
                 SOME r => [!r]
               | NONE =>
                   raiseErrorCondition (vm, applyVal,
                     makeCond (clSym "UNBOUND-VARIABLE",
                       "Unbound lexical variable stamp " ^ Int.toString v, []),
                     C.noSpan))
          | C.LexSet (v, rhs) =>
              let val sv = primaryOf (eval (env, blockEnv, tagEnv, rhs)) in
                case IntMap.find (env, v) of
                  SOME r => (r := sv; [sv])
                | NONE =>
                    raiseErrorCondition (vm, applyVal,
                      makeCond (clSym "UNBOUND-VARIABLE",
                        "Unbound lexical variable stamp " ^ Int.toString v, []),
                      C.noSpan)
              end
          | C.SpecRef sr =>
              let val cell = getSymCell (vm, sr) in
                case !(#value cell) of
                  SOME v => [v]
                | NONE =>
                    (ignore (tryLoadMissing vm);
                     case !(#value cell) of
                       SOME v => [v]
                     | NONE =>
                         raiseErrorCondition (vm, applyVal,
                           makeCond (clSym "UNBOUND-VARIABLE",
                             "Unbound variable " ^ C.symRefToString sr,
                             [("NAME", internSym (vm, sr))]),
                           C.noSpan))
              end
          | C.SpecSet (sr, rhs) =>
              let
                val sv = primaryOf (eval (env, blockEnv, tagEnv, rhs))
                val cell = getSymCell (vm, sr)
              in
                if !(#constant cell) then
                  raiseErrorCondition (vm, applyVal,
                    makeCond (clSym "PROGRAM-ERROR",
                      "Cannot assign constant symbol " ^ C.symRefToString sr, []),
                    C.noSpan)
                else (
                  #value cell := SOME sv;
                  [sv]
                )
              end
          | C.SpecBind ([(sr, rhs)], body) =>
              let
                val newVal = eval1 (env, blockEnv, tagEnv, rhs)
                val hooks = #hooks vmRec
                val savedTrail = #getDynTrail hooks ()
                val savedFrames = !rawFramesRef
                val cell = getSymCell (vm, sr)
                val prev = !(#value cell)
                val () = #value cell := SOME newVal
                val () = #setDynTrail hooks ((sr, prev) :: savedTrail)
              in
                (eval (env, blockEnv, tagEnv, body)
                 before (#value cell := prev; #setDynTrail hooks savedTrail))
                handle ex => (rawFramesRef := savedFrames; #value cell := prev; #setDynTrail hooks savedTrail; raise ex)
              end
          | C.SpecBind (bs, body) =>
              let
                val evaluated = List.map (fn (sr, rhs) =>
                  (sr, eval1 (env, blockEnv, tagEnv, rhs))) bs
                val hooks = #hooks vmRec
                val savedTrail = #getDynTrail hooks ()
                val savedFrames = !rawFramesRef
                val savedOlds =
                  List.map (fn (sr, newVal) =>
                    let val cell = getSymCell (vm, sr) val prev = !(#value cell) in
                      #value cell := SOME newVal;
                      (sr, cell, prev)
                    end
                  ) evaluated
                val () = #setDynTrail hooks (List.map (fn (sr, _, prev) => (sr, prev)) savedOlds @ savedTrail)
                fun restore () = (
                  List.app (fn (_, cell, prev) => #value cell := prev) (List.rev savedOlds);
                  #setDynTrail hooks savedTrail
                )
              in
                (eval (env, blockEnv, tagEnv, body) before restore ())
                handle ex => (rawFramesRef := savedFrames; restore (); raise ex)
              end
          | C.Progv (symsExp, valsExp, body) =>
              let
                val symsVal = eval1 (env, blockEnv, tagEnv, symsExp)
                val valsVal = eval1 (env, blockEnv, tagEnv, valsExp)
                val symList =
                  case listToValues symsVal of
                    SOME xs => xs
                  | NONE =>
                      (ignore (raiseErrorCondition (vm, applyVal,
                         makeCond (clSym "TYPE-ERROR", "PROGV symbols argument must be a proper list", []),
                         C.noSpan));
                       [])
                val valList =
                  case listToValues valsVal of
                    SOME xs => xs
                  | NONE =>
                      (ignore (raiseErrorCondition (vm, applyVal,
                         makeCond (clSym "TYPE-ERROR", "PROGV values argument must be a proper list", []),
                         C.noSpan));
                       [])
                val hooks = #hooks vmRec
                val savedTrail = #getDynTrail hooks ()
                val savedFrames = !rawFramesRef
                fun pairBind ([], _, acc) = List.rev acc
                  | pairBind (sv :: sRest, vRest, acc) =
                      let
                        val cell =
                          case valueToSymCell (vm, sv) of
                            SOME c => c
                          | NONE =>
                              (ignore (raiseErrorCondition (vm, applyVal,
                                 makeCond (clSym "TYPE-ERROR", "PROGV symbol element must be a symbol", []),
                                 C.noSpan));
                               #nilCell vmRec)
                        val prev = !(#value cell)
                        val (newOpt, nextVals) =
                          case vRest of
                            [] => (NONE, [])
                          | v :: vr => (SOME v, vr)
                        val () =
                          if !(#constant cell) then
                            ignore (raiseErrorCondition (vm, applyVal,
                              makeCond (clSym "PROGRAM-ERROR", "Cannot bind constant symbol in PROGV", []),
                              C.noSpan))
                          else #value cell := newOpt
                      in
                        pairBind (sRest, nextVals, (sv, cell, prev) :: acc)
                      end
                val bound = pairBind (symList, valList, [])
                fun restore () = (
                  List.app (fn (_, cell, prev) => #value cell := prev) (List.rev bound);
                  #setDynTrail hooks savedTrail
                )
              in
                (eval (env, blockEnv, tagEnv, body) before restore ())
                handle ex => (rawFramesRef := savedFrames; restore (); raise ex)
              end
          | C.FunRef fnName =>
              (case getFun (vm, fnName) of
                 SOME f => [f]
               | NONE =>
                   (ignore (tryLoadMissing vm);
                    case getFun (vm, fnName) of
                      SOME f => [f]
                    | NONE =>
                        raiseErrorCondition (vm, applyVal,
                          makeCond (clSym "UNDEFINED-FUNCTION",
                            "Undefined function " ^ C.funNameToString fnName,
                            [("NAME", case fnName of C.FunSym sr => internSym (vm, sr)
                                                   | C.FunSetf sr => valuesToList [internSym (vm, clSym "SETF"), internSym (vm, sr)])]),
                          C.noSpan)))
          | C.Lam {id, name, spec, body, span} =>
              [VFun (FClosure {
                id = id,
                uid = allocUid (),
                name = name,
                spec = spec,
                body = body,
                env = env,
                blockEnv = blockEnv,
                tagEnv = tagEnv,
                span = span
              })]
          | C.App (fnExp, argExps, span) =>
              let
                val fnVal =
                  case fnExp of
                    C.FunRef fnName =>
                      (case getFun (vm, fnName) of
                         SOME f => f
                       | NONE => eval1 (env, blockEnv, tagEnv, fnExp))
                  | _ => eval1 (env, blockEnv, tagEnv, fnExp)
                val argVals =
                  case argExps of
                    [] => []
                  | [a1] => [eval1 (env, blockEnv, tagEnv, a1)]
                  | [a1, a2] =>
                      let val v1 = eval1 (env, blockEnv, tagEnv, a1) in
                        [v1, eval1 (env, blockEnv, tagEnv, a2)]
                      end
                  | [a1, a2, a3] =>
                      let
                        val v1 = eval1 (env, blockEnv, tagEnv, a1)
                        val v2 = eval1 (env, blockEnv, tagEnv, a2)
                      in
                        [v1, v2, eval1 (env, blockEnv, tagEnv, a3)]
                      end
                  | _ => List.map (fn a => eval1 (env, blockEnv, tagEnv, a)) argExps
              in
                applyVal (fnVal, argVals, span)
              end
          | C.MVCall (fnExp, argExps, span) =>
              let
                val fnVal = eval1 (env, blockEnv, tagEnv, fnExp)
                val allArgs = List.concat (List.map (fn a => eval (env, blockEnv, tagEnv, a)) argExps)
              in
                applyVal (fnVal, allArgs, span)
              end
          | C.MVProg1 (firstExp, restExps) =>
              let
                val savedMV = eval (env, blockEnv, tagEnv, firstExp)
              in
                List.app (fn r => ignore (eval (env, blockEnv, tagEnv, r))) restExps;
                savedMV
              end
          | C.Values es =>
              List.map (fn e => eval1 (env, blockEnv, tagEnv, e)) es
          | C.If (cExp, tExp, eExp) =>
              if isTruthy (eval1 (env, blockEnv, tagEnv, cExp)) then
                eval (env, blockEnv, tagEnv, tExp)
              else
                eval (env, blockEnv, tagEnv, eExp)
          | C.Progn [] => [VNil]
          | C.Progn [e] => eval (env, blockEnv, tagEnv, e)
          | C.Progn es =>
              let
                fun evalSeq [] = [VNil]
                  | evalSeq [e] = eval (env, blockEnv, tagEnv, e)
                  | evalSeq (e :: rest) = (ignore (eval1 (env, blockEnv, tagEnv, e)); evalSeq rest)
              in
                evalSeq es
              end
          | C.Let ([(v, rhs)], body) =>
              eval (IntMap.insert (env, v, ref (eval1 (env, blockEnv, tagEnv, rhs))), blockEnv, tagEnv, body)
          | C.Let ([(v1, r1), (v2, r2)], body) =>
              let
                val s1 = eval1 (env, blockEnv, tagEnv, r1)
                val s2 = eval1 (env, blockEnv, tagEnv, r2)
                val env' = IntMap.insert (IntMap.insert (env, v1, ref s1), v2, ref s2)
              in
                eval (env', blockEnv, tagEnv, body)
              end
          | C.Let ([(v1, r1), (v2, r2), (v3, r3)], body) =>
              let
                val s1 = eval1 (env, blockEnv, tagEnv, r1)
                val s2 = eval1 (env, blockEnv, tagEnv, r2)
                val s3 = eval1 (env, blockEnv, tagEnv, r3)
                val env' = IntMap.insert (IntMap.insert (IntMap.insert (env, v1, ref s1), v2, ref s2), v3, ref s3)
              in
                eval (env', blockEnv, tagEnv, body)
              end
          | C.Let (bs, body) =>
              let
                val vals = List.map (fn (v, rhs) =>
                  (v, eval1 (env, blockEnv, tagEnv, rhs))) bs
                val env' = List.foldl (fn ((v, sv), m) => IntMap.insert (m, v, ref sv)) env vals
              in
                eval (env', blockEnv, tagEnv, body)
              end
          | C.Labels (bs, body) =>
              let
                val cells = List.map (fn (v, lam) => (v, lam, ref VNil)) bs
                val env' = List.foldl (fn ((v, _, r), m) => IntMap.insert (m, v, r)) env cells
                val () =
                  List.app (fn (_, {id, name, spec, body = lBody, span}, r) =>
                    r := VFun (FClosure {
                      id = id,
                      uid = allocUid (),
                      name = name,
                      spec = spec,
                      body = lBody,
                      env = env',
                      blockEnv = blockEnv,
                      tagEnv = tagEnv,
                      span = span
                    })
                  ) cells
              in
                eval (env', blockEnv, tagEnv, body)
              end
          | C.Block {id, body, ...} =>
              let
                val tok = allocUid ()
                val alive = ref true
                val savedFrames = !rawFramesRef
                val blockEnv' = IntMap.insert (blockEnv, id, (tok, alive))
                val res =
                  (eval (env, blockEnv', tagEnv, body)
                   handle ExBlockExit {tok = t, vals} =>
                     if t = tok then (rawFramesRef := savedFrames; vals)
                     else (rawFramesRef := savedFrames; alive := false; raise ExBlockExit {tok = t, vals = vals})
                   | ex => (rawFramesRef := savedFrames; alive := false; raise ex))
              in
                alive := false;
                res
              end
          | C.ReturnFrom {id, value, span} =>
              let
                val vals = eval (env, blockEnv, tagEnv, value)
              in
                case IntMap.find (blockEnv, id) of
                  NONE =>
                    raiseErrorCondition (vm, applyVal,
                      makeCond (clSym "CONTROL-ERROR",
                        "RETURN-FROM target block id " ^ Int.toString id ^ " not in scope", []),
                      span)
                | SOME (tok, alive) =>
                    if not (!alive) then
                      raiseErrorCondition (vm, applyVal,
                        makeCond (clSym "CONTROL-ERROR",
                          "RETURN-FROM attempted on expired BLOCK extent", []),
                        span)
                    else
                      raise ExBlockExit {tok = tok, vals = vals}
              end
          | C.Tagbody {id, entry, segments, span, ...} =>
              let
                val tok = allocUid ()
                val alive = ref true
                val savedFrames = !rawFramesRef
                val tagEnv' = IntMap.insert (tagEnv, id, (tok, alive))
                fun evalTailForGo (e : C.cl_exp) : int option =
                  let
                    val () = stepsRef := !stepsRef + 1
                    val () = if !stepCheckRef then slowStepTick (e, env, blockEnv, tagEnv') else ()
                  in
                    case e of
                      C.Go {tagbodyId, segId, ...} =>
                        if tagbodyId = id then SOME segId
                        else (ignore (eval1 (env, blockEnv, tagEnv', e)); NONE)
                    | C.Progn es => evalTailProgn es
                    | C.If (cExp, tExp, eExp) =>
                        if isTruthy (eval1 (env, blockEnv, tagEnv', cExp)) then evalTailForGo tExp
                        else evalTailForGo eExp
                    | _ => (ignore (eval1 (env, blockEnv, tagEnv', e)); NONE)
                  end
                and evalTailProgn [] = NONE
                  | evalTailProgn [e] = evalTailForGo e
                  | evalTailProgn (e :: rest) = (ignore (eval1 (env, blockEnv, tagEnv', e)); evalTailProgn rest)
              in
                case segments of
                  [] =>
                    (ignore (eval1 (env, blockEnv, tagEnv', entry))
                     handle ExTagbodyGo {tok = t, segId} =>
                       if t = tok then (
                         rawFramesRef := savedFrames;
                         alive := false;
                         ignore (raiseErrorCondition (vm, applyVal,
                           makeCond (clSym "CONTROL-ERROR",
                             "Unknown TAGBODY segment id " ^ Int.toString segId, []),
                           span))
                       ) else (rawFramesRef := savedFrames; alive := false; raise ExTagbodyGo {tok = t, segId = segId})
                     | ex => (rawFramesRef := savedFrames; alive := false; raise ex);
                     alive := false;
                     [VNil])
                | _ =>
                    let
                      fun makeRun segments =
                        let
                          datatype 'a tb_step =
                              NextTail of 'a list
                            | JumpSeg of int
                            | DoneSeg
                          fun findSegTail (segId, []) = NONE
                            | findSegTail (segId, segs as ((sid, _, _) :: rest)) =
                                if sid = segId then SOME segs else findSegTail (segId, rest)
                          fun runList curOpt : value list =
                            let
                              val step =
                                (case curOpt of
                                   NONE =>
                                     (case evalTailForGo entry of
                                        SOME sid => JumpSeg sid
                                      | NONE => NextTail segments)
                                 | SOME ((_, _, segBody) :: rest) =>
                                     (case evalTailForGo segBody of
                                        SOME sid => JumpSeg sid
                                      | NONE => (case rest of [] => DoneSeg | _ => NextTail rest))
                                 | SOME [] => DoneSeg)
                                handle ExTagbodyGo {tok = t, segId} =>
                                  if t = tok then (rawFramesRef := savedFrames; JumpSeg segId)
                                  else (rawFramesRef := savedFrames; alive := false; raise ExTagbodyGo {tok = t, segId = segId})
                                | ex => (rawFramesRef := savedFrames; alive := false; raise ex)
                            in
                              case step of
                                DoneSeg => (alive := false; [VNil])
                              | NextTail nxt => runList (SOME nxt)
                              | JumpSeg segId =>
                                  (case findSegTail (segId, segments) of
                                     SOME targetTail => runList (SOME targetTail)
                                   | NONE => (
                                       alive := false;
                                       ignore (raiseErrorCondition (vm, applyVal,
                                         makeCond (clSym "CONTROL-ERROR",
                                           "Unknown TAGBODY segment id " ^ Int.toString segId, []),
                                         span));
                                       [VNil]
                                     ))
                            end
                        in
                          runList NONE
                        end
                    in
                      makeRun segments
                    end
              end
          | C.Go {tagbodyId, segId, span} =>
              (case IntMap.find (tagEnv, tagbodyId) of
                 NONE =>
                   raiseErrorCondition (vm, applyVal,
                     makeCond (clSym "CONTROL-ERROR",
                       "GO target tagbody id " ^ Int.toString tagbodyId ^ " not in scope", []),
                     span)
               | SOME (tok, alive) =>
                   if not (!alive) then
                     raiseErrorCondition (vm, applyVal,
                       makeCond (clSym "CONTROL-ERROR",
                         "GO attempted on expired TAGBODY extent", []),
                       span)
                   else
                     raise ExTagbodyGo {tok = tok, segId = segId})
          | C.Catch (tagExp, bodyExp, _) =>
              let
                val tagVal = eval1 (env, blockEnv, tagEnv, tagExp)
                val tok = allocUid ()
                val hooks = #hooks vmRec
                val saved = #getCatchStack hooks ()
                val savedFrames = !rawFramesRef
                val () = #setCatchStack hooks ((tok, tagVal) :: saved)
                fun pop () = #setCatchStack hooks saved
              in
                (eval (env, blockEnv, tagEnv, bodyExp) before pop ())
                handle ExCatchThrow {tok = t, vals} => (
                  rawFramesRef := savedFrames;
                  pop ();
                  if t = tok then vals
                  else raise ExCatchThrow {tok = t, vals = vals}
                )
                | ex => (rawFramesRef := savedFrames; pop (); raise ex)
              end
          | C.Throw (tagExp, valExp, span) =>
              let
                val tagVal = eval1 (env, blockEnv, tagEnv, tagExp)
                val vals = eval (env, blockEnv, tagEnv, valExp)
                val stack = #getCatchStack (#hooks vmRec) ()
                fun findMatch [] = NONE
                  | findMatch ((tok, t) :: rest) =
                      if isEq (t, tagVal) then SOME tok
                      else findMatch rest
              in
                case findMatch stack of
                  SOME tok => raise ExCatchThrow {tok = tok, vals = vals}
                | NONE =>
                    raiseErrorCondition (vm, applyVal,
                      makeCond (clSym "CONTROL-ERROR",
                        "THROW for unknown catch tag " ^ valueToString tagVal, []),
                      span)
              end
          | C.UnwindProtect (protExp, cleanExp, _) =>
              let
                val savedFrames = !rawFramesRef
                val vals =
                  eval (env, blockEnv, tagEnv, protExp)
                  handle ex => (
                    rawFramesRef := savedFrames;
                    ignore (eval (env, blockEnv, tagEnv, cleanExp));
                    raise ex
                  )
              in
                ignore (eval (env, blockEnv, tagEnv, cleanExp));
                vals
              end
          | C.LoadTimeValue {id, form, ...} =>
              (case IntMap.find (!(#ltvCache vmRec), id) of
                 SOME mv => mv
               | NONE =>
                   let val mv = eval (IntMap.empty, IntMap.empty, IntMap.empty, form) in
                     #ltvCache vmRec := IntMap.insert (!(#ltvCache vmRec), id, mv);
                     mv
                   end)
          | C.PrimOp (nm, argExps, span) =>
              evalPrim (env, blockEnv, tagEnv, nm, argExps, span)
        end

      and eval1 (env : value ref IntMap.map,
                 blockEnv : (int * bool ref) IntMap.map,
                 tagEnv : (int * bool ref) IntMap.map,
                 exp : C.cl_exp) : value =
        let
          val () = stepsRef := !stepsRef + 1
          val () = if !stepCheckRef then slowStepTick (exp, env, blockEnv, tagEnv) else ()
        in
          case exp of
            C.Lit d => constToValue (vm, d)
          | C.LexRef v =>
              (case IntMap.find (env, v) of
                 SOME r => !r
               | NONE => primaryOf (eval (env, blockEnv, tagEnv, exp)))
          | C.LexSet (v, rhs) =>
              let val sv = eval1 (env, blockEnv, tagEnv, rhs) in
                case IntMap.find (env, v) of
                  SOME r => (r := sv; sv)
                | NONE =>
                    primaryOf (raiseErrorCondition (vm, applyVal,
                      makeCond (clSym "UNBOUND-VARIABLE",
                        "Unbound lexical variable stamp " ^ Int.toString v, []),
                      C.noSpan))
              end
          | C.SpecRef sr =>
              let val cell = getSymCell (vm, sr) in
                case !(#value cell) of
                  SOME v => v
                | NONE => primaryOf (eval (env, blockEnv, tagEnv, exp))
              end
          | C.SpecSet (sr, rhs) =>
              let
                val sv = eval1 (env, blockEnv, tagEnv, rhs)
                val cell = getSymCell (vm, sr)
              in
                if !(#constant cell) then
                  primaryOf (raiseErrorCondition (vm, applyVal,
                    makeCond (clSym "PROGRAM-ERROR",
                      "Cannot assign constant symbol " ^ C.symRefToString sr, []),
                    C.noSpan))
                else (
                  #value cell := SOME sv;
                  sv
                )
              end
          | C.FunRef fnName =>
              (case getFun (vm, fnName) of
                 SOME f => f
               | NONE => primaryOf (eval (env, blockEnv, tagEnv, exp)))
          | C.Lam {id, name, spec, body, span} =>
              VFun (FClosure {
                id = id,
                uid = allocUid (),
                name = name,
                spec = spec,
                body = body,
                env = env,
                blockEnv = blockEnv,
                tagEnv = tagEnv,
                span = span
              })
          | C.App (fnExp, argExps, span) =>
              let
                val fnVal =
                  case fnExp of
                    C.FunRef fnName =>
                      (case getFun (vm, fnName) of
                         SOME f => f
                       | NONE => eval1 (env, blockEnv, tagEnv, fnExp))
                  | _ => eval1 (env, blockEnv, tagEnv, fnExp)
                val argVals =
                  case argExps of
                    [] => []
                  | [a1] => [eval1 (env, blockEnv, tagEnv, a1)]
                  | [a1, a2] =>
                      let val v1 = eval1 (env, blockEnv, tagEnv, a1) in
                        [v1, eval1 (env, blockEnv, tagEnv, a2)]
                      end
                  | [a1, a2, a3] =>
                      let
                        val v1 = eval1 (env, blockEnv, tagEnv, a1)
                        val v2 = eval1 (env, blockEnv, tagEnv, a2)
                      in
                        [v1, v2, eval1 (env, blockEnv, tagEnv, a3)]
                      end
                  | _ => List.map (fn a => eval1 (env, blockEnv, tagEnv, a)) argExps
              in
                applyVal1 (fnVal, argVals, span)
              end
          | C.If (cExp, tExp, eExp) =>
              if isTruthy (eval1 (env, blockEnv, tagEnv, cExp)) then
                eval1 (env, blockEnv, tagEnv, tExp)
              else
                eval1 (env, blockEnv, tagEnv, eExp)
          | C.Progn [] => VNil
          | C.Progn [e] => eval1 (env, blockEnv, tagEnv, e)
          | C.Progn es => eval1Seq (env, blockEnv, tagEnv, es)
          | C.Let ([(v, rhs)], body) =>
              eval1 (IntMap.insert (env, v, ref (eval1 (env, blockEnv, tagEnv, rhs))), blockEnv, tagEnv, body)
          | C.Let ([(v1, r1), (v2, r2)], body) =>
              let
                val s1 = eval1 (env, blockEnv, tagEnv, r1)
                val s2 = eval1 (env, blockEnv, tagEnv, r2)
                val env' = IntMap.insert (IntMap.insert (env, v1, ref s1), v2, ref s2)
              in
                eval1 (env', blockEnv, tagEnv, body)
              end
          | C.Let ([(v1, r1), (v2, r2), (v3, r3)], body) =>
              let
                val s1 = eval1 (env, blockEnv, tagEnv, r1)
                val s2 = eval1 (env, blockEnv, tagEnv, r2)
                val s3 = eval1 (env, blockEnv, tagEnv, r3)
                val env' = IntMap.insert (IntMap.insert (IntMap.insert (env, v1, ref s1), v2, ref s2), v3, ref s3)
              in
                eval1 (env', blockEnv, tagEnv, body)
              end
          | C.Let (bs, body) =>
              let
                val vals = List.map (fn (v, rhs) =>
                  (v, eval1 (env, blockEnv, tagEnv, rhs))) bs
                val env' = List.foldl (fn ((v, sv), m) => IntMap.insert (m, v, ref sv)) env vals
              in
                eval1 (env', blockEnv, tagEnv, body)
              end
          | C.SpecBind ([(sr, rhs)], body) =>
              let
                val newVal = eval1 (env, blockEnv, tagEnv, rhs)
                val hooks = #hooks vmRec
                val savedTrail = #getDynTrail hooks ()
                val savedFrames = !rawFramesRef
                val cell = getSymCell (vm, sr)
                val prev = !(#value cell)
                val () = #value cell := SOME newVal
                val () = #setDynTrail hooks ((sr, prev) :: savedTrail)
              in
                (eval1 (env, blockEnv, tagEnv, body)
                 before (#value cell := prev; #setDynTrail hooks savedTrail))
                handle ex => (rawFramesRef := savedFrames; #value cell := prev; #setDynTrail hooks savedTrail; raise ex)
              end
          | C.Block {id, body, ...} =>
              let
                val tok = allocUid ()
                val alive = ref true
                val savedFrames = !rawFramesRef
                val blockEnv' = IntMap.insert (blockEnv, id, (tok, alive))
                val res =
                  (eval1 (env, blockEnv', tagEnv, body)
                   handle ExBlockExit {tok = t, vals} =>
                     if t = tok then (rawFramesRef := savedFrames; primaryOf vals)
                     else (rawFramesRef := savedFrames; alive := false; raise ExBlockExit {tok = t, vals = vals})
                   | ex => (rawFramesRef := savedFrames; alive := false; raise ex))
              in
                alive := false;
                res
              end
          | C.Tagbody _ => (ignore (eval (env, blockEnv, tagEnv, exp)); VNil)
          | C.PrimOp (nm, argExps, span) =>
              eval1Prim (env, blockEnv, tagEnv, nm, argExps, span)
          | _ => primaryOf (eval (env, blockEnv, tagEnv, exp))
        end

      and eval1Seq (env, blockEnv, tagEnv, []) = VNil
        | eval1Seq (env, blockEnv, tagEnv, [e]) = eval1 (env, blockEnv, tagEnv, e)
        | eval1Seq (env, blockEnv, tagEnv, e :: rest) =
            (ignore (eval1 (env, blockEnv, tagEnv, e));
             eval1Seq (env, blockEnv, tagEnv, rest))

      and eval1Prim (env, blockEnv, tagEnv, nm : string, argExps : C.cl_exp list, span : C.span) : value =
        if not useFastPrim orelse String.size nm = 0 then
          primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span))
        else
          case String.sub (nm, 0) of
            #"c" =>
              (case (nm, argExps) of
                 ("car", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of
                      VNil => VNil
                    | VCons {car, ...} => !car
                    | v1 => primaryOf (execPrim (nm, [v1], span)))
               | ("cdr", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of
                      VNil => VNil
                    | VCons {cdr, ...} => !cdr
                    | v1 => primaryOf (execPrim (nm, [v1], span)))
               | ("cons", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     VCons {id = allocUid (), car = ref v1, cdr = ref v2, host = ref NONE}
                   end
               | ("consp", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of VCons _ => VT | _ => VNil)
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"e" =>
              (case (nm, argExps) of
                 ("eq", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     if isEq (v1, v2) then VT else VNil
                   end
               | ("endp", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of
                      VNil => VT
                    | VCons _ => VNil
                    | v1 => primaryOf (execPrim (nm, [v1], span)))
               | ("eql", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     case (v1, v2) of
                       (VFix x, VFix y) => if x = y then VT else VNil
                     | (VChar c1, VChar c2) => if c1 = c2 then VT else VNil
                     | (VNil, VNil) => VT
                     | (VT, VT) => VT
                     | (VCons {id = id1, ...}, VCons {id = id2, ...}) => if id1 = id2 then VT else VNil
                     | (VSym {id = id1, ...}, VSym {id = id2, ...}) => if id1 = id2 then VT else VNil
                     | _ => primaryOf (execPrim (nm, [v1, v2], span))
                   end
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"n" =>
              (case (nm, argExps) of
                 ("null", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of VNil => VT | _ => VNil)
               | ("not", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of VNil => VT | _ => VNil)
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"%" =>
              (case (nm, argExps) of
                 ("%clos-slot-ref-or", [a1, a2, a3]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                     val v3 = eval1 (env, blockEnv, tagEnv, a3)
                   in
                     case (v1, v2) of
                       (VOpaque (InterpClosInstance inst), VFix z) =>
                         let
                           val arr = !(#slots inst)
                           val idx = IntInf.toInt z handle Overflow => ~1
                         in
                           if idx >= 0 andalso idx < Array.length arr then
                             (case Array.sub (arr, idx) of
                                VOpaque InterpUnboundSlot => v3
                              | sv => sv)
                           else primaryOf (execPrim (nm, [v1, v2, v3], span))
                         end
                     | _ => primaryOf (execPrim (nm, [v1, v2, v3], span))
                   end
               | ("%clos-slot-set-at", [a1, a2, a3]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                     val v3 = eval1 (env, blockEnv, tagEnv, a3)
                   in
                     case (v1, v2) of
                       (VOpaque (InterpClosInstance inst), VFix z) =>
                         let
                           val arr = !(#slots inst)
                           val idx = IntInf.toInt z handle Overflow => ~1
                         in
                           if idx >= 0 andalso idx < Array.length arr then
                             (Array.update (arr, idx, v3); v3)
                           else primaryOf (execPrim (nm, [v1, v2, v3], span))
                         end
                     | _ => primaryOf (execPrim (nm, [v1, v2, v3], span))
                   end
               | ("%clos-instance-p", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of
                      VOpaque (InterpClosInstance _) => VT
                    | _ => VNil)
               | ("%clos-slot-boundp-at", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     case (v1, v2) of
                       (VOpaque (InterpClosInstance inst), VFix z) =>
                         let
                           val arr = !(#slots inst)
                           val idx = IntInf.toInt z handle Overflow => ~1
                         in
                           if idx < 0 orelse idx >= Array.length arr then VNil
                           else case Array.sub (arr, idx) of VOpaque InterpUnboundSlot => VNil | _ => VT
                         end
                     | _ => primaryOf (execPrim (nm, [v1, v2], span))
                   end
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"g" =>
              (case (nm, argExps) of
                 ("gethash", [a1, a2]) =>
                   let
                     val key = eval1 (env, blockEnv, tagEnv, a1)
                     val htVal = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     case htVal of
                       VHashTab {id, test, entries} =>
                         let
                           val ht = ensureNativeHt (vm, id, test, entries)
                           val bArr = !(#buckets ht)
                           val idx = htBucketIdx (#test ht, key, !(#cap ht))
                           fun find [] = VNil
                             | find ((k, v) :: rest) =
                                 if htMatch (#test ht, k, key) then v else find rest
                         in
                           find (Array.sub (bArr, idx))
                         end
                     | _ => primaryOf (execPrim (nm, [key, htVal], span))
                   end
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"s" =>
              (case (nm, argExps) of
                 ("set-gethash", [a1, a2, a3]) =>
                   let
                     val key = eval1 (env, blockEnv, tagEnv, a1)
                     val htVal = eval1 (env, blockEnv, tagEnv, a2)
                     val newVal = eval1 (env, blockEnv, tagEnv, a3)
                   in
                     case htVal of
                       VHashTab {id, test, entries} =>
                         let
                           val ht = ensureNativeHt (vm, id, test, entries)
                           val bArr = !(#buckets ht)
                           val cap = !(#cap ht)
                           val idx = htBucketIdx (#test ht, key, cap)
                           val bucket = Array.sub (bArr, idx)
                           val found = ref false
                           fun upd [] = []
                             | upd ((pair as (k, _)) :: rest) =
                                 if htMatch (#test ht, k, key) then (found := true; (k, newVal) :: rest)
                                 else pair :: upd rest
                           val bucket' = upd bucket
                         in
                           if !found then
                             Array.update (bArr, idx, bucket')
                           else (
                             Array.update (bArr, idx, (key, newVal) :: bucket);
                             #count ht := !(#count ht) + 1;
                             if Real.> (Real.fromInt (!(#count ht)), Real.fromInt cap * #rehashThreshReal ht) then
                               htRehash ht
                             else ()
                           );
                           newVal
                         end
                     | _ => primaryOf (execPrim (nm, [key, htVal, newVal], span))
                   end
               | ("svref", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     case (v1, v2) of
                       (VVec {elems, ...}, VFix z) =>
                         let val i = IntInf.toInt z handle Overflow => ~1 in
                           if i >= 0 andalso i < Array.length elems then Array.sub (elems, i)
                           else primaryOf (execPrim (nm, [v1, v2], span))
                         end
                     | _ => primaryOf (execPrim (nm, [v1, v2], span))
                   end
               | ("set-svref", [a1, a2, a3]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                     val v3 = eval1 (env, blockEnv, tagEnv, a3)
                   in
                     case (v1, v2) of
                       (VVec {elems, ...}, VFix z) =>
                         let val i = IntInf.toInt z handle Overflow => ~1 in
                           if i >= 0 andalso i < Array.length elems then (Array.update (elems, i, v3); v3)
                           else primaryOf (execPrim (nm, [v1, v2, v3], span))
                         end
                     | _ => primaryOf (execPrim (nm, [v1, v2, v3], span))
                   end
               | ("symbolp", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of
                      VNil => VT | VT => VT | VSym _ => VT | _ => VNil)
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"l" =>
              (case (nm, argExps) of
                 ("list", []) => VNil
               | ("list", [a1]) =>
                   VCons {id = allocUid (), car = ref (eval1 (env, blockEnv, tagEnv, a1)), cdr = ref VNil, host = ref NONE}
               | ("list", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     VCons {id = allocUid (), car = ref v1, cdr = ref (VCons {id = allocUid (), car = ref v2, cdr = ref VNil, host = ref NONE}), host = ref NONE}
                   end
               | ("list", [a1, a2, a3]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                     val v3 = eval1 (env, blockEnv, tagEnv, a3)
                   in
                     VCons {id = allocUid (), car = ref v1,
                       cdr = ref (VCons {id = allocUid (), car = ref v2,
                         cdr = ref (VCons {id = allocUid (), car = ref v3, cdr = ref VNil, host = ref NONE}), host = ref NONE}), host = ref NONE}
                   end
               | ("listp", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of
                      VNil => VT
                    | VCons _ => VT
                    | _ => VNil)
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"1" =>
              (case (nm, argExps) of
                 ("1+", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of
                      VFix z => VFix (z + 1)
                    | v1 => primaryOf (execPrim (nm, [v1], span)))
               | ("1-", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of
                      VFix z => VFix (z - 1)
                    | v1 => primaryOf (execPrim (nm, [v1], span)))
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"r" =>
              (case (nm, argExps) of
                 ("rplaca", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     case v1 of
                       VCons {car, ...} => (car := v2; v1)
                     | _ => primaryOf (execPrim (nm, [v1, v2], span))
                   end
               | ("rplacd", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     case v1 of
                       VCons {cdr, ...} => (cdr := v2; v1)
                     | _ => primaryOf (execPrim (nm, [v1, v2], span))
                   end
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"a" =>
              (case (nm, argExps) of
                 ("atom", [a1]) =>
                   (case eval1 (env, blockEnv, tagEnv, a1) of VCons _ => VNil | _ => VT)
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"+" =>
              (case (nm, argExps) of
                 ("+", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     case (v1, v2) of
                       (VFix x, VFix y) => VFix (x + y)
                     | _ => primaryOf (execPrim (nm, [v1, v2], span))
                   end
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"<" =>
              (case (nm, argExps) of
                 ("<", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     case (v1, v2) of
                       (VFix x, VFix y) => (if IntInf.< (x, y) then VT else VNil)
                     | _ => primaryOf (execPrim (nm, [v1, v2], span))
                   end
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #">" =>
              (case (nm, argExps) of
                 (">", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     case (v1, v2) of
                       (VFix x, VFix y) => (if IntInf.> (x, y) then VT else VNil)
                     | _ => primaryOf (execPrim (nm, [v1, v2], span))
                   end
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | #"=" =>
              (case (nm, argExps) of
                 ("=", [a1, a2]) =>
                   let
                     val v1 = eval1 (env, blockEnv, tagEnv, a1)
                     val v2 = eval1 (env, blockEnv, tagEnv, a2)
                   in
                     case (v1, v2) of
                       (VFix x, VFix y) => (if x = y then VT else VNil)
                     | _ => primaryOf (execPrim (nm, [v1, v2], span))
                   end
               | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)))
          | _ => primaryOf (evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span))

      and evalPrimSlow (env, blockEnv, tagEnv, nm : string, argExps : C.cl_exp list, span : C.span) : value list =
        let
          val argVals =
            case argExps of
              [] => []
            | [a1] => [eval1 (env, blockEnv, tagEnv, a1)]
            | [a1, a2] =>
                let val v1 = eval1 (env, blockEnv, tagEnv, a1) in
                  [v1, eval1 (env, blockEnv, tagEnv, a2)]
                end
            | [a1, a2, a3] =>
                let
                  val v1 = eval1 (env, blockEnv, tagEnv, a1)
                  val v2 = eval1 (env, blockEnv, tagEnv, a2)
                in
                  [v1, v2, eval1 (env, blockEnv, tagEnv, a3)]
                end
            | _ => List.map (fn a => eval1 (env, blockEnv, tagEnv, a)) argExps
        in
          execPrim (nm, argVals, span)
        end

      and evalPrim (env, blockEnv, tagEnv, nm : string, argExps : C.cl_exp list, span : C.span) : value list =
        if useFastPrim andalso nm = "gethash" then
          (case argExps of
             [a1, a2] =>
               let
                 val key = eval1 (env, blockEnv, tagEnv, a1)
                 val htVal = eval1 (env, blockEnv, tagEnv, a2)
               in
                 case htVal of
                   VHashTab {id, test, entries} =>
                     let
                       val ht = ensureNativeHt (vm, id, test, entries)
                       val bArr = !(#buckets ht)
                       val idx = htBucketIdx (#test ht, key, !(#cap ht))
                       fun find [] = [VNil, VNil]
                         | find ((k, v) :: rest) =
                             if htMatch (#test ht, k, key) then [v, VT] else find rest
                     in
                       find (Array.sub (bArr, idx))
                     end
                 | _ => execPrim (nm, [key, htVal], span)
               end
           | _ => evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span))
        else
          evalPrimSlow (env, blockEnv, tagEnv, nm, argExps, span)

      and execPrim (nm : string, args : value list, span : C.span) : value list =
        if hasExtra then
          case StringTable.find (extraTbl, nm) of
            SOME extraFn =>
              (case extraFn args of
                 PrimMV mv => mv
               | PrimSignal cond => raiseErrorCondition (vm, applyVal, cond, span))
          | NONE => execBuiltinPrim (nm, args, span)
        else
          execBuiltinPrim (nm, args, span)

      and execBuiltinPrim (nm : string, args : value list, span : C.span) : value list =
        case StringTable.find (builtinPrimTable, nm) of
          SOME handler =>
            handler ({vm = vm, applyVal = applyVal, execPrim = execPrim, nm = nm, span = span}, args)
        | NONE =>
            let
              val curFunOpt =
                case !(#rawFrames (unVM vm)) of
                  {name = SOME (C.FunSym sr), ...} :: _ => SOME (#name sr)
                | _ => NONE
              val upperNm = String.map Char.toUpper nm
              val isSelf = case curFunOpt of SOME cf => cf = upperNm | NONE => false
              val fallbackOpt =
                if isSelf then NONE
                else if nm = "set-gethash" then
                  (case args of
                     [k, ht, v] =>
                       (case getFun (vm, C.FunSetf (clSym "GETHASH")) of
                          SOME fv => SOME (fv, [v, k, ht])
                        | NONE =>
                            (ignore (tryLoadMissing vm);
                             case getFun (vm, C.FunSetf (clSym "GETHASH")) of
                               SOME fv => SOME (fv, [v, k, ht])
                             | NONE => NONE))
                   | _ => NONE)
                else if String.size nm > 0 andalso String.sub (nm, 0) <> #"$" andalso String.sub (nm, 0) <> #"%" then
                  (case getFun (vm, C.FunSym (clSym upperNm)) of
                     SOME (fv as VFun (FPrim p)) => if p = nm then NONE else SOME (fv, args)
                   | SOME fv => SOME (fv, args)
                   | NONE =>
                       (ignore (tryLoadMissing vm);
                        case getFun (vm, C.FunSym (clSym upperNm)) of
                          SOME (fv as VFun (FPrim p)) => if p = nm then NONE else SOME (fv, args)
                        | SOME fv => SOME (fv, args)
                        | NONE => NONE))
                else NONE
            in
              case fallbackOpt of
                SOME (fv, fargs) => applyVal (fv, fargs, span)
              | NONE =>
                  let val cond = makeCond (clSym "PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm, []) in
                    ignore (raiseErrorCondition (vm, applyVal, cond, span));
                    raise ExCondition cond
                  end
            end

      and applyVal1 (fnVal : value, args : value list, span : C.span) : value =
        case fnVal of
          VFun (FClosure {id = _, uid = _, name, spec, body, env, blockEnv, tagEnv, span = fnSpan}) =>
            if not (!hasDebugRef) then
              let
                val boundEnv = bindLambdaSpec (vm, eval, env, blockEnv, tagEnv, spec, args, fnSpan)
                val frame : raw_frame = {
                  name = name,
                  span = span,
                  args = args,
                  lex = boundEnv,
                  blocks = blockEnv,
                  tags = tagEnv
                }
                val savedFrames = !rawFramesRef
                val () = rawFramesRef := frame :: savedFrames
                val res = eval1 (boundEnv, blockEnv, tagEnv, body)
                val () = rawFramesRef := savedFrames
              in
                res
              end
            else primaryOf (applyVal (fnVal, args, span))
        | VFun (FPrim "funcall") =>
            if useFastPrim then
              (case args of
                 f :: rest => applyVal1 (f, rest, span)
               | _ => primaryOf (execPrim ("funcall", args, span)))
            else primaryOf (applyVal (fnVal, args, span))
        | VOpaque (InterpClosInstance inst) =>
            (case !(#funcallable inst) of
               SOME fnInner => applyVal1 (fnInner, args, span)
             | NONE => primaryOf (applyVal (fnVal, args, span)))
        | _ => primaryOf (applyVal (fnVal, args, span))

      and applyVal (fnVal : value, args : value list, span : C.span) : value list =
        case fnVal of
          VFun (FClosure {id = _, uid = _, name, spec, body, env, blockEnv, tagEnv, span = fnSpan}) =>
            let
              val dbg = !hasDebugRef
            in
              if not dbg then
                let
                  val boundEnv = bindLambdaSpec (vm, eval, env, blockEnv, tagEnv, spec, args, fnSpan)
                  val frame : raw_frame = {
                    name = name,
                    span = span,
                    args = args,
                    lex = boundEnv,
                    blocks = blockEnv,
                    tags = tagEnv
                  }
                  val savedFrames = !rawFramesRef
                  val () = rawFramesRef := frame :: savedFrames
                  val res = eval (boundEnv, blockEnv, tagEnv, body)
                  val () = rawFramesRef := savedFrames
                in
                  res
                end
              else
                let
                  val fnDisplayName =
                    case name of
                      SOME nm => C.funNameToString nm
                    | NONE => "<lambda>"
                  val () =
                    case #onCall (!(#debug vmRec)) of
                      SOME cb => cb (fnDisplayName, span, args)
                    | NONE => ()
                  val traced = isTracedName (vm, name)
                  val tDepth = !(#traceDepth vmRec)
                  val () =
                    if traced then (
                      emitTrace (vm,
                        CharVector.tabulate (tDepth * 2, fn _ => #" ") ^
                        Int.toString tDepth ^ ": (" ^ fnDisplayName ^
                        (if List.null args then "" else " " ^ String.concatWith " " (List.map valueToString args)) ^ ")");
                      #traceDepth vmRec := tDepth + 1
                    ) else ()
                  val boundEnv = bindLambdaSpec (vm, eval, env, blockEnv, tagEnv, spec, args, fnSpan)
                  val frame : raw_frame = {
                    name = name,
                    span = span,
                    args = args,
                    lex = boundEnv,
                    blocks = blockEnv,
                    tags = tagEnv
                  }
                  val savedFrames = !rawFramesRef
                  val () = rawFramesRef := frame :: savedFrames
                  fun cleanup () = (
                    rawFramesRef := savedFrames;
                    if traced then #traceDepth vmRec := tDepth else ()
                  )
                  val res =
                    (eval (boundEnv, blockEnv, tagEnv, body) before cleanup ())
                    handle ex => (cleanup (); raise ex)
                  val () =
                    if traced then
                      emitTrace (vm,
                        CharVector.tabulate (tDepth * 2, fn _ => #" ") ^
                        Int.toString tDepth ^ ": " ^ fnDisplayName ^ " returned " ^
                        String.concatWith ", " (List.map valueToString res))
                    else ()
                  val () =
                    case #onReturn (!(#debug vmRec)) of
                      SOME cb => cb (fnDisplayName, span, res)
                    | NONE => ()
                in
                  res
                end
            end
        | VFun (FPrim nm) => execPrim (nm, args, span)
        | VOpaque (InterpClosInstance inst) =>
            (case !(#funcallable inst) of
               SOME fnInner => applyVal (fnInner, args, span)
             | NONE =>
                 raiseErrorCondition (vm, applyVal,
                   makeCond (clSym "TYPE-ERROR", "CLOS instance is not funcallable: " ^ valueToString fnVal, []),
                   span))
        | VOpaque _ =>
            (case #applyOpaque vmRec of
               SOME appFn =>
                 (case appFn (fnVal, args, span) of
                    SOME mv => mv
                  | NONE =>
                      raiseErrorCondition (vm, applyVal,
                        makeCond (clSym "TYPE-ERROR", "Not a callable function: " ^ valueToString fnVal, []),
                        span))
             | NONE =>
                 raiseErrorCondition (vm, applyVal,
                   makeCond (clSym "TYPE-ERROR", "Not a callable function: " ^ valueToString fnVal, []),
                   span))
        | VNil =>
            (case getFun (vm, C.FunSym (clSym "NIL")) of
               SOME (f as (VFun _)) => applyVal (f, args, span)
             | SOME (f as (VOpaque _)) => applyVal (f, args, span)
             | _ =>
                 if hasExtra andalso Option.isSome (StringTable.find (extraTbl, "funcall")) then
                   execPrim ("funcall", fnVal :: args, span)
                 else
                   raiseErrorCondition (vm, applyVal,
                     makeCond (clSym "UNDEFINED-FUNCTION", "Undefined function NIL", [("NAME", fnVal)]),
                     span))
        | VT =>
            (case getFun (vm, C.FunSym (clSym "T")) of
               SOME (f as (VFun _)) => applyVal (f, args, span)
             | SOME (f as (VOpaque _)) => applyVal (f, args, span)
             | _ =>
                 if hasExtra andalso Option.isSome (StringTable.find (extraTbl, "funcall")) then
                   execPrim ("funcall", fnVal :: args, span)
                 else
                   raiseErrorCondition (vm, applyVal,
                     makeCond (clSym "UNDEFINED-FUNCTION", "Undefined function T", [("NAME", fnVal)]),
                     span))
        | VSym {pkg, name, uninterned, ...} =>
            if uninterned then
              (case valueToSymCell (vm, fnVal) of
                 SOME cell =>
                   (case !(#funVal cell) of
                      SOME (f as (VFun _)) => applyVal (f, args, span)
                    | SOME (f as (VOpaque _)) => applyVal (f, args, span)
                    | _ =>
                        if hasExtra andalso Option.isSome (StringTable.find (extraTbl, "funcall")) then
                          execPrim ("funcall", fnVal :: args, span)
                        else
                          raiseErrorCondition (vm, applyVal,
                            makeCond (clSym "UNDEFINED-FUNCTION", "Undefined function " ^ valueToString fnVal, [("NAME", fnVal)]),
                            span))
               | NONE =>
                   if hasExtra andalso Option.isSome (StringTable.find (extraTbl, "funcall")) then
                     execPrim ("funcall", fnVal :: args, span)
                   else
                     raiseErrorCondition (vm, applyVal,
                       makeCond (clSym "UNDEFINED-FUNCTION", "Undefined function " ^ valueToString fnVal, [("NAME", fnVal)]),
                       span))
            else
              (case getFun (vm, C.FunSym {pkg = pkg, name = name}) of
                 SOME (f as (VFun _)) => applyVal (f, args, span)
               | SOME (f as (VOpaque _)) => applyVal (f, args, span)
               | _ =>
                   if hasExtra andalso Option.isSome (StringTable.find (extraTbl, "funcall")) then
                     execPrim ("funcall", fnVal :: args, span)
                   else
                     raiseErrorCondition (vm, applyVal,
                       makeCond (clSym "UNDEFINED-FUNCTION", "Undefined function " ^ valueToString fnVal, [("NAME", fnVal)]),
                       span))
        | _ =>
            raiseErrorCondition (vm, applyVal,
              makeCond (clSym "TYPE-ERROR", "Not a function: " ^ valueToString fnVal, []),
              span)
    in
      eval (initEnv, initBlocks, initTags, rootExp)
    end
  fun createWithHooks (prog : C.program, cfg : config, hooks : runtime_hooks) : vm =
    let
      val nilCell = makeSymCell (clSym "NIL")
      val tCell = makeSymCell (clSym "T")
      val extraTbl = StringTable.new 32
      val () = List.app (fn (nm, fnPrim) => StringTable.insert (extraTbl, nm, fnPrim)) (#extraPrims cfg)
      val hasExtra = not (List.null (#extraPrims cfg))
      val hasFastExtraOverride =
        List.exists (fn (nm, _) =>
          nm = "car" orelse nm = "cdr" orelse nm = "cons" orelse nm = "eq"
          orelse nm = "null" orelse nm = "not" orelse nm = "consp" orelse nm = "atom"
          orelse nm = "symbolp" orelse nm = "rplaca" orelse nm = "rplacd"
          orelse nm = "list" orelse nm = "1+" orelse nm = "1-" orelse nm = "+"
          orelse nm = "<" orelse nm = ">" orelse nm = "="
          orelse nm = "svref" orelse nm = "set-svref"
          orelse nm = "%clos-instance-p" orelse nm = "%clos-slot-boundp-at"
          orelse nm = "%clos-slot-ref-or" orelse nm = "%clos-slot-set-at"
          orelse nm = "gethash" orelse nm = "set-gethash") (#extraPrims cfg)
      val dbgOn = debugEnabled (#debug cfg)
      val hasBudg = Option.isSome (#steps cfg)
      val vm = VM {
        prog = ref prog,
        pkgReg = P.newRegistryWith {plnEnabled = true},
        clSymbols = StringTable.new 1024,
        kwSymbols = StringTable.new 512,
        pkgSymbols = StringTable.new 64,
        lastPkgCache = ref NONE,
        nilCell = nilCell,
        tCell = tCell,
        uninternedCells = ref IntMap.empty,
        setfFuns = StringTable.new 32,
        ltvCache = ref IntMap.empty,
        nativeHts = ref IntMap.empty,
        missingSymbolHook = ref NONE,
        stepLimit = #steps cfg,
        hasBudget = hasBudg,
        stepsTaken = ref 0,
        debug = ref (#debug cfg),
        stepHook = ref (#onStep (#debug cfg)),
        stepOverDepth = ref NONE,
        hasDebug = ref dbgOn,
        debuggerHook = ref NONE,
        interruptPollHook = ref NONE,
        hasInterruptPoll = ref false,
        stepCheckNeeded = ref (hasBudg orelse dbgOn),
        condSubtypeHook = ref NONE,
        condSubtypeFn = ref NONE,
        makeConditionFn = ref NONE,
        traceOutHook = ref NONE,
        tracedFuns = ref [],
        traceDepth = ref 0,
        rawFrames = ref [],
        evalDepth = ref 0,
        hooks = hooks,
        extraPrimTable = extraTbl,
        hasExtraPrims = hasExtra,
        hasFastExtraOverride = hasFastExtraOverride,
        applyOpaque = #applyOpaque cfg,
        gensymCounter = ref 1,
        osEnvOverlay = ref []
      }
      val termCell = getSymCell (vm, clSym "*TERMINAL-IO*")
      val initPkg =
        case #package prog of
          SOME nm => (case P.findPackage (#pkgReg (unVM vm), normalizePkgName nm) of SOME pk => pk | NONE => P.clUserPackage (#pkgReg (unVM vm)))
        | NONE => P.clUserPackage (#pkgReg (unVM vm))
      val pkgCell = getSymCell (vm, clSym "*PACKAGE*")
      val () = (#special pkgCell := true; #value pkgCell := SOME (VOpaque (ExInterpPkg initPkg)))
      fun bindStd (nm, strm) =
        let val c = getSymCell (vm, clSym nm) in
          #special c := true;
          #value c := SOME (iStreamVal strm)
        end
    in
      bindStd ("*STANDARD-INPUT*", stdInIStream);
      bindStd ("*STANDARD-OUTPUT*", stdOutIStream);
      bindStd ("*ERROR-OUTPUT*", stdErrIStream);
      bindStd ("*TRACE-OUTPUT*", stdOutIStream);
      bindStd ("*TERMINAL-IO*", defaultTermIoIStream);
      bindStd ("*DEBUG-IO*", makeIStream (ISInOut, ISynonym termCell));
      bindStd ("*QUERY-IO*", makeIStream (ISInOut, ISynonym termCell));
      (let
         val rtCell = getSymCell (vm, clSym "*READTABLE*")
         val rbCell = getSymCell (vm, clSym "*READ-BASE*")
         val ffCell = getSymCell (vm, clSym "*READ-DEFAULT-FLOAT-FORMAT*")
         val reCell = getSymCell (vm, clSym "*READ-EVAL*")
         val rsCell = getSymCell (vm, clSym "*READ-SUPPRESS*")
         val rtcHook = getSymCell (vm, clSym "*%EVAL-SET-READTABLE-CASE-HOOK*")
       in
         #special rtCell := true;
         #value rtCell := SOME (VOpaque (ExInterpReadtable (allocUid (), Rt.standardReadtable ())));
         #special rbCell := true;
         #value rbCell := SOME (VFix 10);
         #special ffCell := true;
         #value ffCell := SOME (internSym (vm, clSym "SINGLE-FLOAT"));
         #special reCell := true;
         #value reCell := SOME VT;
         #special rsCell := true;
         #value rsCell := SOME VNil;
         #special rtcHook := true;
         #value rtcHook := SOME (VFun (FPrim "$set-readtable-case"))
       end);
      List.app (fn (clNm, primNm) =>
        setFun (vm, C.FunSym (clSym clNm), VFun (FPrim primNm)))
        [("READ", "read"),
         ("READ-PRESERVING-WHITESPACE", "read-preserving-whitespace"),
         ("READ-FROM-STRING", "read-from-string"),
         ("READ-DELIMITED-LIST", "read-delimited-list"),
         ("COPY-READTABLE", "copy-readtable"),
         ("READTABLEP", "readtablep"),
         ("READTABLE-CASE", "readtable-case"),
         ("SET-MACRO-CHARACTER", "set-macro-character"),
         ("GET-MACRO-CHARACTER", "get-macro-character"),
         ("MAKE-DISPATCH-MACRO-CHARACTER", "make-dispatch-macro-character"),
         ("SET-DISPATCH-MACRO-CHARACTER", "set-dispatch-macro-character"),
         ("GET-DISPATCH-MACRO-CHARACTER", "get-dispatch-macro-character"),
         ("SET-SYNTAX-FROM-CHAR", "set-syntax-from-char"),
         ("%OS-GETENV", "%os-getenv"),
         ("%OS-SETENV", "%os-setenv"),
         ("%OS-UNSETENV", "%os-unsetenv"),
         ("%OS-ENVIRON", "%os-environ"),
         ("%OS-ARGV", "%os-argv"),
         ("%OS-EXIT", "%os-exit"),
         ("%OS-GETCWD", "%os-getcwd"),
         ("%OS-CHDIR", "%os-chdir"),
         ("%OS-STAT", "%os-stat"),
         ("%OS-MKDIR", "%os-mkdir"),
         ("%OS-RMDIR", "%os-rmdir"),
         ("%OS-WAITPID", "%os-waitpid"),
         ("%OS-KILL", "%os-kill"),
         ("%OS-RUN-PROGRAM", "%os-run-program")];
      vm
    end

  fun create (prog : C.program, cfg : config) : vm =
    createWithHooks (prog, cfg, defaultRuntimeHooks ())

  fun runWithContext (vm : vm,
                      lexEnv : value ref IntMap.map,
                      blockEnv : (int * bool ref) IntMap.map,
                      tagEnv : (int * bool ref) IntMap.map,
                      exp : C.cl_exp) : outcome =
    let
      val () = #stepsTaken (unVM vm) := 0
      val savedFrames = !(#rawFrames (unVM vm))
      val depthRef = #evalDepth (unVM vm)
      val savedDepth = !depthRef
      val () = depthRef := savedDepth + 1
      fun restore () = (
        depthRef := savedDepth;
        #rawFrames (unVM vm) := savedFrames
      )
    in
      (Done (evalCore (vm, lexEnv, blockEnv, tagEnv, exp))
       before (depthRef := savedDepth))
      handle ExCondition cond => (restore (); Uncaught cond)
           | ExStepLimit => (restore (); StepLimit)
           | ex as ExBlockExit _ =>
               (restore ();
                if savedDepth > 0 then raise ex
                else Uncaught (makeCond (clSym "CONTROL-ERROR", "Uncaught BLOCK exit", [])))
           | ex as ExTagbodyGo _ =>
               (restore ();
                if savedDepth > 0 then raise ex
                else Uncaught (makeCond (clSym "CONTROL-ERROR", "Uncaught TAGBODY GO", [])))
           | ex as ExCatchThrow _ =>
               (restore ();
                if savedDepth > 0 then raise ex
                else Uncaught (makeCond (clSym "CONTROL-ERROR", "Uncaught THROW", [])))
           | ex => (restore (); raise ex)
    end

  fun run (vm : vm) : outcome =
    runWithContext (vm, IntMap.empty, IntMap.empty, IntMap.empty, #init (!(#prog (unVM vm))))

  fun runProgram (prog : C.program, cfg : config) : outcome =
    run (create (prog, cfg))

  fun evalExp (vm : vm, exp : C.cl_exp) : outcome =
    runWithContext (vm, IntMap.empty, IntMap.empty, IntMap.empty, exp)

  fun evalWithEnv (vm : vm, binds : (int * value) list, exp : C.cl_exp) : outcome =
    let
      val env = List.foldl (fn ((k, v), m) => IntMap.insert (m, k, ref v)) IntMap.empty binds
    in
      runWithContext (vm, env, IntMap.empty, IntMap.empty, exp)
    end

  fun apply (vm : vm, func : value, args : value list) : outcome =
    let
      val argExps = List.map (fn i => C.LexRef (1000000 + i)) (List.tabulate (List.length args, fn i => i))
      val binds = List.tabulate (List.length args, fn i => (1000000 + i, List.nth (args, i)))
      val callExp = C.App (C.LexRef 999999, argExps, C.noSpan)
    in
      evalWithEnv (vm, (999999, func) :: binds, callExp)
    end

  fun applyUnwinding (vm : vm, func : value, args : value list) : outcome =
    let
      val argExps = List.map (fn i => C.LexRef (1000000 + i)) (List.tabulate (List.length args, fn i => i))
      val binds = List.tabulate (List.length args, fn i => (1000000 + i, List.nth (args, i)))
      val callExp = C.App (C.LexRef 999999, argExps, C.noSpan)
      val env = List.foldl (fn ((k, v), m) => IntMap.insert (m, k, ref v)) IntMap.empty ((999999, func) :: binds)
      val savedFrames = !(#rawFrames (unVM vm))
    in
      (Done (evalCore (vm, env, IntMap.empty, IntMap.empty, callExp))
       handle ExCondition cond => (#rawFrames (unVM vm) := savedFrames; Uncaught cond)
            | ExStepLimit => (#rawFrames (unVM vm) := savedFrames; StepLimit)
            | ex => (#rawFrames (unVM vm) := savedFrames; raise ex))
    end

  fun loadProgram (vm : vm, unitProg : C.program) : outcome = (
    #prog (unVM vm) := unitProg;
    runWithContext (vm, IntMap.empty, IntMap.empty, IntMap.empty, #init unitProg)
  )

  fun evalInFrame (vm : vm, frame : frame_info, exp : C.cl_exp) : outcome =
    let
      val dbgEnv = #env frame
    in
      runWithContext (vm, #lex dbgEnv, #blocks dbgEnv, #tags dbgEnv, exp)
    end
end

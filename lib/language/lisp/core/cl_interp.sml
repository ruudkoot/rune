(* Implements: CL_INTERP *)
structure ClInterp :> CL_INTERP =
struct
  structure C = ClCore
  structure P = ClPackage
  structure Sym = ClSym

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
    | VCons of {id : int, car : value ref, cdr : value ref}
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
  exception ExInterpPkg of P.package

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

  datatype vm = VM of {
    prog : C.program ref,
    pkgReg : P.registry,
    symbols : sym_cell StringTable.table,
    nilCell : sym_cell,
    tCell : sym_cell,
    setfFuns : value StringTable.table,
    ltvCache : value list IntMap.map ref,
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
    condSubtypeHook : (value * C.sym_ref -> bool) option ref,
    condSubtypeFn : value option ref,
    makeConditionFn : value option ref,
    traceOutHook : (string -> unit) option ref,
    tracedFuns : C.fun_name list ref,
    traceDepth : int ref,
    frames : frame_info list ref,
    hooks : runtime_hooks,
    extraPrims : (value list -> prim_result) StringMap.map,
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

  fun getSymCell (vm : vm, sr0 : C.sym_ref) : sym_cell =
    let
      val sr = normalizeSymRef sr0
    in
      case (#pkg sr, #name sr) of
        (SOME "COMMON-LISP", "NIL") => #nilCell (unVM vm)
      | (SOME "COMMON-LISP", "T") => #tCell (unVM vm)
      | (NONE, name) => makeSymCell {pkg = NONE, name = name}
      | (SOME pkgName, symName) =>
          let val k = symTableKey sr in
            case StringTable.find (#symbols (unVM vm), k) of
              SOME c => c
            | NONE =>
                let
                  val c = makeSymCell sr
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
                  StringTable.insert (#symbols (unVM vm), k, c);
                  c
                end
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

  fun refreshHasDebug (vm : vm) : unit =
    #hasDebug (unVM vm) :=
      (debugEnabled (!(#debug (unVM vm)))
       orelse Option.isSome (!(#stepHook (unVM vm)))
       orelse not (List.null (!(#tracedFuns (unVM vm)))))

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
    #hasInterruptPoll (unVM vm) := Option.isSome h
  )

  fun setConditionSubtypeHook (vm : vm, h : (value * C.sym_ref -> bool) option) : unit =
    #condSubtypeHook (unVM vm) := h

  fun setTraceOutputHook (vm : vm, h : (string -> unit) option) : unit =
    #traceOutHook (unVM vm) := h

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

  fun backtrace (vm : vm) : frame_info list = !(#frames (unVM vm))

  fun frameLocals (f : frame_info) : (int * value) list =
    List.map (fn (k, r) => (k, !r)) (IntMap.listItemsi (#lex (#env f)))

  fun activeRestarts (vm : vm) : restart_frame list =
    List.concat (#getRestarts (#hooks (unVM vm)) ())

  fun hasHandlers (vm : vm) : bool =
    not (List.null (#getHandlers (#hooks (unVM vm)) ()))

  fun stepsUsed (vm : vm) : int = !(#stepsTaken (unVM vm))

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
    List.foldr (fn (x, acc) => VCons {id = allocUid (), car = ref x, cdr = ref acc}) VNil vs

  fun roundF32 (r : real) : real =
    BinaryFloat.getF32BE (BinaryFloat.encodeF32 (Binary.BigEndian, r), 0)

  fun valueToString (v : value) : string =
    let
      fun showPair (seen : IntSet.set, id : int, a : value, b : value) : string =
        let
          val seen' = IntSet.add (seen, id)
          fun tail (VNil) = ""
            | tail (VCons {id = cid, car, cdr}) =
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
        | VCons {id, car, cdr} =>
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
        | VOpaque ex => "#<OPAQUE " ^ General.exnName ex ^ ">"
    in
      show (IntSet.empty, v)
    end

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
    | (VOpaque (InterpClosWrapper w1), VOpaque (InterpClosWrapper w2)) => #id w1 = #id w2
    | (VOpaque (InterpClosInstance c1), VOpaque (InterpClosInstance c2)) => #id c1 = #id c2
    | (VOpaque (InterpClosPic4 p1), VOpaque (InterpClosPic4 p2)) => #id p1 = #id p2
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
              case (x, y) of
                (VBitVec b1, VBitVec b2) =>
                  let val x1 = #bits b1 val x2 = #bits b2 val n = Array.length x1 in
                    n = Array.length x2 andalso
                    let fun lp i = i >= n orelse (Array.sub (x1, i) = Array.sub (x2, i) andalso lp (i + 1)) in
                      lp 0
                    end
                  end
              | (VCons c1, VCons c2) =>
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
              | _ => false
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
          case (a, b) of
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
      | (VBitVec b1, VBitVec b2) =>
          let val x1 = #bits b1 val x2 = #bits b2 val n = Array.length x1 in
            n = Array.length x2 andalso
            let fun lp i = i >= n orelse (Array.sub (x1, i) = Array.sub (x2, i) andalso lp (i + 1)) in
              lp 0
            end
          end
      | (VPath a, VPath b) => pnParseKey a = pnParseKey b
      | (VPath a, v as VVec _) =>
          (case pnVecKey v of SOME k => pnParseKey a = k | NONE => false)
      | (v as VVec _, VPath b) =>
          (case pnVecKey v of SOME k => k = pnParseKey b | NONE => false)
      | _ => false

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

  fun iReadCharFd (errFn, extFmt, inBuf, inPos, fd, strm) : int option =
    case iReadByteFd (errFn, inBuf, inPos, fd, strm) of
      NONE => NONE
    | SOME b0 =>
        if extFmt = "LATIN-1" orelse extFmt = "ISO-8859-1" then SOME (Word8.toInt b0)
        else
          let val i0 = Word8.toInt b0 in
            if i0 < 128 then SOME i0
            else if i0 >= 192 andalso i0 < 224 then
              (case iReadByteFd (errFn, inBuf, inPos, fd, strm) of
                 SOME b1 => SOME (Word.toInt (Word.orb (Word.<< (Word.andb (Word.fromInt i0, 0wx1F), 0w6), Word.andb (Word.fromInt (Word8.toInt b1), 0wx3F))))
               | NONE => SOME 0xFFFD)
            else if i0 >= 224 andalso i0 < 240 then
              (case (iReadByteFd (errFn, inBuf, inPos, fd, strm), iReadByteFd (errFn, inBuf, inPos, fd, strm)) of
                 (SOME b1, SOME b2) =>
                   SOME (Word.toInt (Word.orb (Word.<< (Word.andb (Word.fromInt i0, 0wx0F), 0w12),
                         Word.orb (Word.<< (Word.andb (Word.fromInt (Word8.toInt b1), 0wx3F), 0w6), Word.andb (Word.fromInt (Word8.toInt b2), 0wx3F)))))
               | _ => SOME 0xFFFD)
            else if i0 >= 240 andalso i0 < 248 then
              (case (iReadByteFd (errFn, inBuf, inPos, fd, strm), iReadByteFd (errFn, inBuf, inPos, fd, strm), iReadByteFd (errFn, inBuf, inPos, fd, strm)) of
                 (SOME b1, SOME b2, SOME b3) =>
                   SOME (Word.toInt (Word.orb (Word.<< (Word.andb (Word.fromInt i0, 0wx07), 0w18),
                         Word.orb (Word.<< (Word.andb (Word.fromInt (Word8.toInt b1), 0wx3F), 0w12),
                         Word.orb (Word.<< (Word.andb (Word.fromInt (Word8.toInt b2), 0wx3F), 0w6), Word.andb (Word.fromInt (Word8.toInt b3), 0wx3F))))))
               | _ => SOME 0xFFFD)
            else SOME 0xFFFD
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
        VCons {id = allocUid (), car = ref (constToValue (vm, a)), cdr = ref (constToValue (vm, b))}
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
            | C.GCons _ => VCons {id = allocUid (), car = ref VNil, cdr = ref VNil}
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
        let
          val ra = makeComplexVal (ar, RInt 0)
          val rb = makeComplexVal (br, RInt 0)
          val ia = makeComplexVal (ai, RInt 0)
          val ib = makeComplexVal (bi, RInt 0)
        in
          SOME (realCompare (ra, rb) = SOME EQUAL andalso realCompare (ia, ib) = SOME EQUAL)
        end
    | (VComp (ar, ai), _) =>
        (case numToRealVal b of
           NONE => NONE
         | SOME _ =>
             let
               val ra = makeComplexVal (ar, RInt 0)
               val ia = makeComplexVal (ai, RInt 0)
             in
               SOME (realCompare (ra, b) = SOME EQUAL andalso realCompare (ia, VFix 0) = SOME EQUAL)
             end)
    | (_, VComp (br, bi)) =>
        (case numToRealVal a of
           NONE => NONE
         | SOME _ =>
             let
               val rb = makeComplexVal (br, RInt 0)
               val ib = makeComplexVal (bi, RInt 0)
             in
               SOME (realCompare (a, rb) = SOME EQUAL andalso realCompare (ib, VFix 0) = SOME EQUAL)
             end)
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

  fun cexp ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.== (y, 0.0) then {re = Math.exp x, im = y}
    else
      let val r = Math.exp x in
        {re = r * Math.cos y, im = r * Math.sin y}
      end

  fun cln ({re = x, im = y} : Complex.t) : Complex.t =
    let
      val r =
        if (not (Real.isFinite x) andalso not (Real.isNan x))
           orelse (not (Real.isFinite y) andalso not (Real.isNan y)) then
          Real.posInf
        else if Real.isNan x orelse Real.isNan y then
          nanVal
        else
          let
            val ax = Real.abs x
            val ay = Real.abs y
            val m = Real.max (ax, ay)
            val n = Real.min (ax, ay)
          in
            if Real.== (m, 0.0) then Real.negInf
            else let val ratio = n / m in Math.ln m + 0.5 * Math.ln (1.0 + ratio * ratio) end
          end
      val theta = Math.atan2 (y, x)
    in
      {re = r, im = theta}
    end

  fun csqrt ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then
      {re = 0.0, im = Real.copySign (0.0, y)}
    else if (not (Real.isFinite y)) andalso (not (Real.isNan y)) then
      {re = Real.posInf, im = y}
    else if (not (Real.isFinite x)) andalso (not (Real.isNan x)) then
      if x < 0.0 then {re = 0.0, im = Real.copySign (Real.posInf, y)}
      else {re = Real.posInf, im = Real.copySign (0.0, y)}
    else
      let val r = Complex.abs {re = x, im = y} in
        if x >= 0.0 then
          let
            val u = Math.sqrt (0.5 * r + 0.5 * x)
            val v = if Real.== (u, 0.0) then Real.copySign (0.0, y) else y / (2.0 * u)
          in
            {re = u, im = v}
          end
        else
          let
            val vMag = Math.sqrt (0.5 * r - 0.5 * x)
            val v = Real.copySign (vMag, y)
            val u = if Real.== (vMag, 0.0) then 0.0 else Real.abs y / (2.0 * vMag)
          in
            {re = u, im = v}
          end
      end

  fun gcdIntInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun g (x, y) =
        if y = 0 then x
        else g (y, IntInf.rem (x, y))
    in
      g (IntInf.abs a, IntInf.abs b)
    end

  fun lcmIntInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = 0 orelse b = 0 then 0
    else IntInf.abs (IntInf.* (IntInf.quot (a, gcdIntInf (a, b)), b))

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
              | StepOver => #stepOverDepth (unVM vm) := SOME (List.length (!(#frames (unVM vm))))
              | StepAbort =>
                  raise ExCondition (makeCond (clSym "SIMPLE-ERROR", "Execution aborted by debugger step", []))))
    | SOME cb =>
        let
          val curDepth = List.length (!(#frames (unVM vm)))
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

  fun evalCore (vm : vm,
                initEnv : value ref IntMap.map,
                initBlocks : (int * bool ref) IntMap.map,
                initTags : (int * bool ref) IntMap.map,
                rootExp : C.cl_exp) : value list =
    let
      fun stepTick (exp : C.cl_exp, env, blocks, tags) : unit =
        let
          val () =
            if !(#hasInterruptPoll (unVM vm)) then
              case !(#interruptPollHook (unVM vm)) of SOME f => f () | NONE => ()
            else ()
          val () =
            if #hasBudget (unVM vm) then
              let val n = !(#stepsTaken (unVM vm)) + 1 in
                #stepsTaken (unVM vm) := n;
                case #stepLimit (unVM vm) of
                  SOME lim => if n > lim then raise ExStepLimit else ()
                | NONE => ()
              end
            else
              #stepsTaken (unVM vm) := !(#stepsTaken (unVM vm)) + 1
        in
          if !(#hasDebug (unVM vm)) then
            runStepHook (vm, exp, {lex = env, blocks = blocks, tags = tags})
          else ()
        end

      fun eval (env : value ref IntMap.map,
                blockEnv : (int * bool ref) IntMap.map,
                tagEnv : (int * bool ref) IntMap.map,
                exp : C.cl_exp) : value list =
        let
          val () = stepTick (exp, env, blockEnv, tagEnv)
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
                    raiseErrorCondition (vm, applyVal,
                      makeCond (clSym "UNBOUND-VARIABLE",
                        "Unbound variable " ^ C.symRefToString sr,
                        [("NAME", internSym (vm, sr))]),
                      C.noSpan)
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
          | C.SpecBind (bs, body) =>
              let
                val evaluated = List.map (fn (sr, rhs) =>
                  (sr, primaryOf (eval (env, blockEnv, tagEnv, rhs)))) bs
                val hooks = #hooks (unVM vm)
                val savedTrail = #getDynTrail hooks ()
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
                handle ex => (restore (); raise ex)
              end
          | C.Progv (symsExp, valsExp, body) =>
              let
                val symsVal = primaryOf (eval (env, blockEnv, tagEnv, symsExp))
                val valsVal = primaryOf (eval (env, blockEnv, tagEnv, valsExp))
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
                val hooks = #hooks (unVM vm)
                val savedTrail = #getDynTrail hooks ()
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
                               #nilCell (unVM vm))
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
                handle ex => (restore (); raise ex)
              end
          | C.FunRef fnName =>
              (case getFun (vm, fnName) of
                 SOME f => [f]
               | NONE =>
                   raiseErrorCondition (vm, applyVal,
                     makeCond (clSym "UNDEFINED-FUNCTION",
                       "Undefined function " ^ C.funNameToString fnName,
                       [("NAME", case fnName of C.FunSym sr => internSym (vm, sr)
                                              | C.FunSetf sr => valuesToList [internSym (vm, clSym "SETF"), internSym (vm, sr)])]),
                     C.noSpan))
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
                val fnVal = primaryOf (eval (env, blockEnv, tagEnv, fnExp))
                val argVals = List.map (fn a => primaryOf (eval (env, blockEnv, tagEnv, a))) argExps
              in
                applyVal (fnVal, argVals, span)
              end
          | C.MVCall (fnExp, argExps, span) =>
              let
                val fnVal = primaryOf (eval (env, blockEnv, tagEnv, fnExp))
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
              List.map (fn e => primaryOf (eval (env, blockEnv, tagEnv, e))) es
          | C.If (cExp, tExp, eExp) =>
              if isTruthy (primaryOf (eval (env, blockEnv, tagEnv, cExp))) then
                eval (env, blockEnv, tagEnv, tExp)
              else
                eval (env, blockEnv, tagEnv, eExp)
          | C.Progn [] => [VNil]
          | C.Progn [e] => eval (env, blockEnv, tagEnv, e)
          | C.Progn (e :: rest) => (
              ignore (eval (env, blockEnv, tagEnv, e));
              eval (env, blockEnv, tagEnv, C.Progn rest)
            )
          | C.Let (bs, body) =>
              let
                val vals = List.map (fn (v, rhs) =>
                  (v, primaryOf (eval (env, blockEnv, tagEnv, rhs)))) bs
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
                val blockEnv' = IntMap.insert (blockEnv, id, (tok, alive))
                val res =
                  (eval (env, blockEnv', tagEnv, body)
                   handle ExBlockExit {tok = t, vals} =>
                     if t = tok then vals
                     else (alive := false; raise ExBlockExit {tok = t, vals = vals})
                   | ex => (alive := false; raise ex))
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
                val tagEnv' = IntMap.insert (tagEnv, id, (tok, alive))
                val segVec = Vector.fromList segments
                val numSegs = Vector.length segVec
                val segIdxMap =
                  #2 (Vector.foldl (fn ((sid, _, _), (idx, m)) =>
                        (idx + 1, IntMap.insert (m, sid, idx)))
                      (0, IntMap.empty) segVec)
                datatype tb_step = NextSeg of int option | DoneSeg
                fun runLoop (curOpt : int option) : value list =
                  let
                    val step =
                      (case curOpt of
                         NONE => (
                           ignore (eval (env, blockEnv, tagEnv', entry));
                           if numSegs > 0 then NextSeg (SOME 0) else DoneSeg
                         )
                       | SOME idx =>
                           let val (_, _, segBody) = Vector.sub (segVec, idx) in
                             ignore (eval (env, blockEnv, tagEnv', segBody));
                             if idx + 1 < numSegs then NextSeg (SOME (idx + 1)) else DoneSeg
                           end)
                      handle ExTagbodyGo {tok = t, segId} =>
                        if t = tok then
                          case IntMap.find (segIdxMap, segId) of
                            SOME targetIdx => NextSeg (SOME targetIdx)
                          | NONE => (
                              alive := false;
                              ignore (raiseErrorCondition (vm, applyVal,
                                makeCond (clSym "CONTROL-ERROR",
                                  "Unknown TAGBODY segment id " ^ Int.toString segId, []),
                                span));
                              DoneSeg
                            )
                        else (alive := false; raise ExTagbodyGo {tok = t, segId = segId})
                      | ex => (alive := false; raise ex)
                  in
                    case step of
                      DoneSeg => (alive := false; [VNil])
                    | NextSeg nxt => runLoop nxt
                  end
              in
                runLoop NONE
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
                val tagVal = primaryOf (eval (env, blockEnv, tagEnv, tagExp))
                val tok = allocUid ()
                val hooks = #hooks (unVM vm)
                val saved = #getCatchStack hooks ()
                val () = #setCatchStack hooks ((tok, tagVal) :: saved)
                fun pop () = #setCatchStack hooks saved
              in
                (eval (env, blockEnv, tagEnv, bodyExp) before pop ())
                handle ExCatchThrow {tok = t, vals} => (
                  pop ();
                  if t = tok then vals
                  else raise ExCatchThrow {tok = t, vals = vals}
                )
                | ex => (pop (); raise ex)
              end
          | C.Throw (tagExp, valExp, span) =>
              let
                val tagVal = primaryOf (eval (env, blockEnv, tagEnv, tagExp))
                val vals = eval (env, blockEnv, tagEnv, valExp)
                val stack = #getCatchStack (#hooks (unVM vm)) ()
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
                val vals =
                  eval (env, blockEnv, tagEnv, protExp)
                  handle ex => (
                    ignore (eval (env, blockEnv, tagEnv, cleanExp));
                    raise ex
                  )
              in
                ignore (eval (env, blockEnv, tagEnv, cleanExp));
                vals
              end
          | C.LoadTimeValue {id, form, ...} =>
              (case IntMap.find (!(#ltvCache (unVM vm)), id) of
                 SOME mv => mv
               | NONE =>
                   let val mv = eval (IntMap.empty, IntMap.empty, IntMap.empty, form) in
                     #ltvCache (unVM vm) := IntMap.insert (!(#ltvCache (unVM vm)), id, mv);
                     mv
                   end)
          | C.PrimOp (nm, argExps, span) =>
              evalPrim (env, blockEnv, tagEnv, nm, argExps, span)
        end

      and evalPrim (env, blockEnv, tagEnv, nm : string, argExps : C.cl_exp list, span : C.span) : value list =
        let
          val argVals = List.map (fn a => primaryOf (eval (env, blockEnv, tagEnv, a))) argExps
        in
          execPrim (nm, argVals, span)
        end

      and execPrim (nm : string, args : value list, span : C.span) : value list =
        case StringMap.find (#extraPrims (unVM vm), nm) of
          SOME extraFn =>
            (case extraFn args of
               PrimMV mv => mv
             | PrimSignal cond => raiseErrorCondition (vm, applyVal, cond, span))
        | NONE => execBuiltinPrim (nm, args, span)

      and applyVal (fnVal : value, args : value list, span : C.span) : value list =
        case fnVal of
          VFun (FClosure {id = _, uid = _, name, spec, body, env, blockEnv, tagEnv, span = fnSpan}) =>
            let
              val fnDisplayName =
                case name of
                  SOME nm => C.funNameToString nm
                | NONE => "<lambda>"
              val () =
                case #onCall (!(#debug (unVM vm))) of
                  SOME cb => cb (fnDisplayName, span, args)
                | NONE => ()
              val traced = isTracedName (vm, name)
              val tDepth = !(#traceDepth (unVM vm))
              val () =
                if traced then (
                  emitTrace (vm,
                    CharVector.tabulate (tDepth * 2, fn _ => #" ") ^
                    Int.toString tDepth ^ ": (" ^ fnDisplayName ^
                    (if List.null args then "" else " " ^ String.concatWith " " (List.map valueToString args)) ^ ")");
                  #traceDepth (unVM vm) := tDepth + 1
                ) else ()
              val boundEnv = bindLambdaSpec (vm, eval, env, blockEnv, tagEnv, spec, args, fnSpan)
              val frame : frame_info = {
                id = allocUid (),
                name = fnDisplayName,
                span = span,
                args = args,
                env = {lex = boundEnv, blocks = blockEnv, tags = tagEnv}
              }
              val savedFrames = !(#frames (unVM vm))
              val () = #frames (unVM vm) := frame :: savedFrames
              fun cleanup () = (
                #frames (unVM vm) := savedFrames;
                if traced then #traceDepth (unVM vm) := tDepth else ()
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
                case #onReturn (!(#debug (unVM vm))) of
                  SOME cb => cb (fnDisplayName, span, res)
                | NONE => ()
            in
              res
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
            (case #applyOpaque (unVM vm) of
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
        | _ =>
            raiseErrorCondition (vm, applyVal,
              makeCond (clSym "TYPE-ERROR", "Not a function: " ^ valueToString fnVal, []),
              span)

      and execBuiltinPrim (nm : string, args : value list, span : C.span) : value list =
        let
          fun err (ty, msg) : 'a =
            let val cond = makeCond (clSym ty, msg, []) in
              ignore (raiseErrorCondition (vm, applyVal, cond, span));
              raise ExCondition cond
            end
          fun boolVal b = if b then VT else VNil
          fun fixInt v =
            case v of
              VFix z => z
            | _ => err ("TYPE-ERROR", nm ^ ": expected integer, got " ^ valueToString v)
          fun smallInt v =
            IntInf.toInt (fixInt v) handle Overflow => err ("TYPE-ERROR", nm ^ ": integer out of range")
          fun foldBinNum (init : value, f : value * value -> value option, xs : value list) =
            let
              fun lp (acc, []) = [acc]
                | lp (acc, x :: rest) =
                    case f (acc, x) of
                      SOME r => lp (r, rest)
                    | NONE => err ("TYPE-ERROR", nm ^ ": expected number")
            in
              lp (init, xs)
            end
          fun checkChain (cmp : order -> bool, xs : value list) : value list =
            case xs of
              [] => [VT]
            | [_] => [VT]
            | a :: (rest as b :: _) =>
                (case realCompare (a, b) of
                   SOME ord => if cmp ord then checkChain (cmp, rest) else [VNil]
                 | NONE => err ("TYPE-ERROR", nm ^ ": expected real numbers"))
          fun extractIntPair (a, b) =
            case (a, b) of
              (VFix x, VFix y) => (x, y)
            | _ => err ("TYPE-ERROR", nm ^ ": expected integers")
          fun divRoundMode (mode : string, numVal : value, denVal : value) : value list =
            let
              val (rNum, isFloat, isSF) =
                case numVal of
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
              val (rDen, isFloat2, isSF2) =
                case denVal of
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
          fun restartToValue (r : restart_frame) : value =
            internSym (vm, #name r)
        in
          case (nm, args) of
            ("$apply", f :: rest) =>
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
          | ("apply", f :: rest) =>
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
          | ("$funcall", f :: rest) => applyVal (f, rest, span)
          | ("funcall", f :: rest) => applyVal (f, rest, span)
          | ("$values-list", [lst]) =>
              (case listToValues lst of
                 SOME xs => xs
               | NONE => err ("TYPE-ERROR", "values-list: expected proper list"))
          | ("values-list", [lst]) =>
              (case listToValues lst of
                 SOME xs => xs
               | NONE => err ("TYPE-ERROR", "values-list: expected proper list"))
          | ("values", xs) => xs
          | ("$handler-bind", [hList, thunk]) =>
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
          | ("$restart-bind", [rList, thunk]) =>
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
          | ("$with-condition-restarts", [condVal, rList, thunk]) =>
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
          | ("$signal", datum :: _) =>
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
          | ("$error", datum :: _) =>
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
          | ("error", datum :: _) =>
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
          | ("$cerror", continueMsg :: datum :: _) =>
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
          | ("$compute-restarts", opt) =>
              let
                val condOpt = case opt of [VNil] => NONE | [c] => SOME c | _ => NONE
                val vis = List.filter (fn r => restartVisible (r, condOpt)) (activeRestarts vm)
              in
                [valuesToList (List.map restartToValue vis)]
              end
          | ("$find-restart", nmVal :: opt) =>
              let
                val condOpt = case opt of [VNil] => NONE | [c] => SOME c | _ => NONE
                val vis = List.filter (fn r => restartVisible (r, condOpt)) (activeRestarts vm)
                val found = List.find (fn r => symRefMatchesVal (vm, #name r, nmVal)) vis
              in
                case found of
                  SOME r => [restartToValue r]
                | NONE => [VNil]
              end
          | ("$invoke-restart", nmVal :: restArgs) =>
              let
                val vis = List.filter (fn r => restartVisible (r, NONE)) (activeRestarts vm)
              in
                case List.find (fn r => symRefMatchesVal (vm, #name r, nmVal)) vis of
                  SOME r => applyVal (#function r, restArgs, span)
                | NONE => err ("CONTROL-ERROR", "Restart " ^ valueToString nmVal ^ " is not active")
              end
          | ("$invoke-debugger", [condVal]) =>
              (case !(#debuggerHook (unVM vm)) of
                 SOME dbgFn =>
                   (case dbgFn (vm, condVal, activeRestarts vm) of
                      SOME mv => mv
                    | NONE => raise ExCondition condVal)
               | NONE => raise ExCondition condVal)
          | ("$make-condition", tyVal :: rest) =>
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
          | ("$defun", [nmVal, fnVal]) =>
              (case valueToFunName (vm, nmVal) of
                 SOME fnm => (setFun (vm, fnm, fnVal); [nmVal])
               | NONE => err ("TYPE-ERROR", "$defun: expected function name"))
          | ("$set-fdefinition", [nmVal, fnVal]) =>
              (case valueToFunName (vm, nmVal) of
                 SOME fnm => (setFun (vm, fnm, fnVal); [fnVal])
               | NONE => err ("TYPE-ERROR", "$set-fdefinition: expected function name"))
          | ("$fdefinition", [nmVal]) =>
              (case valueToFunName (vm, nmVal) of
                 SOME fnm =>
                   (case getFun (vm, fnm) of
                      SOME f => [f]
                    | NONE => err ("UNDEFINED-FUNCTION", "Undefined function " ^ valueToString nmVal))
               | NONE => err ("TYPE-ERROR", "$fdefinition: expected function name"))
          | ("$fboundp", [nmVal]) =>
              (case valueToFunName (vm, nmVal) of
                 SOME fnm => [boolVal (Option.isSome (getFun (vm, fnm)))]
               | NONE => err ("TYPE-ERROR", "$fboundp: expected function name"))
          | ("$fmakunbound", [nmVal]) =>
              (case valueToFunName (vm, nmVal) of
                 SOME fnm => (clearFun (vm, fnm); [nmVal])
               | NONE => err ("TYPE-ERROR", "$fmakunbound: expected function name"))
          | ("$boundp", [symVal]) =>
              (case valueToSymCell (vm, symVal) of
                 SOME c => [boolVal (Option.isSome (!(#value c)))]
               | NONE => err ("TYPE-ERROR", "$boundp: expected symbol"))
          | ("$makunbound", [symVal]) =>
              (case valueToSymCell (vm, symVal) of
                 SOME c =>
                   if !(#constant c) then err ("PROGRAM-ERROR", "Cannot makunbound constant")
                   else (#value c := NONE; [symVal])
               | NONE => err ("TYPE-ERROR", "$makunbound: expected symbol"))
          | ("$symbol-value", [symVal]) =>
              (case valueToSymCell (vm, symVal) of
                 SOME c =>
                   (case !(#value c) of
                      SOME v => [v]
                    | NONE => err ("UNBOUND-VARIABLE", "Unbound variable " ^ valueToString symVal))
               | NONE => err ("TYPE-ERROR", "$symbol-value: expected symbol"))
          | ("$set-symbol-value", [symVal, newVal]) =>
              (case valueToSymCell (vm, symVal) of
                 SOME c =>
                   if !(#constant c) then err ("PROGRAM-ERROR", "Cannot set constant symbol")
                   else (#value c := SOME newVal; [newVal])
               | NONE => err ("TYPE-ERROR", "$set-symbol-value: expected symbol"))
          | ("$proclaim-special", [symVal]) =>
              (case valueToSymCell (vm, symVal) of
                 SOME c => (#special c := true; [symVal])
               | NONE => err ("TYPE-ERROR", "$proclaim-special: expected symbol"))
          | ("$box", [v]) => [VCons {id = allocUid (), car = ref v, cdr = ref VNil}]
          | ("$box-ref", [VCons {car, ...}]) => [!car]
          | ("$box-set", [VCons {car, ...}, v]) => (car := v; [v])

          (* Type predicates *)
          | ("null", [VNil]) => [VT]
          | ("null", [_]) => [VNil]
          | ("not", [VNil]) => [VT]
          | ("not", [_]) => [VNil]
          | ("consp", [VCons _]) => [VT]
          | ("consp", [_]) => [VNil]
          | ("atom", [VCons _]) => [VNil]
          | ("atom", [_]) => [VT]
          | ("listp", [VNil]) => [VT]
          | ("listp", [VCons _]) => [VT]
          | ("listp", [_]) => [VNil]
          | ("symbolp", [VNil]) => [VT]
          | ("symbolp", [VT]) => [VT]
          | ("symbolp", [VSym _]) => [VT]
          | ("symbolp", [_]) => [VNil]
          | ("keywordp", [VSym {pkg = SOME "KEYWORD", ...}]) => [VT]
          | ("keywordp", [_]) => [VNil]
          | ("numberp", [v]) => [boolVal (Option.isSome (classifyNum v))]
          | ("integerp", [VFix _]) => [VT]
          | ("integerp", [_]) => [VNil]
          | ("fixnump", [VFix z]) =>
              [boolVal (z >= IntInf.~ (IntInf.pow (2, 62)) andalso z <= IntInf.pow (2, 62) - 1)]
          | ("fixnump", [_]) => [VNil]
          | ("bignump", [VFix z]) =>
              [boolVal (z < IntInf.~ (IntInf.pow (2, 62)) orelse z > IntInf.pow (2, 62) - 1)]
          | ("bignump", [_]) => [VNil]
          | ("ratiop", [VRat _]) => [VT]
          | ("ratiop", [_]) => [VNil]
          | ("rationalp", [VFix _]) => [VT]
          | ("rationalp", [VRat _]) => [VT]
          | ("rationalp", [_]) => [VNil]
          | ("realp", [v]) => [boolVal (Option.isSome (numToRealVal v))]
          | ("floatp", [VSFloat _]) => [VT]
          | ("floatp", [VDFloat _]) => [VT]
          | ("floatp", [_]) => [VNil]
          | ("short-float-p", [VSFloat _]) => [VT]
          | ("short-float-p", [_]) => [VNil]
          | ("single-float-p", [VSFloat _]) => [VT]
          | ("single-float-p", [_]) => [VNil]
          | ("double-float-p", [VDFloat _]) => [VT]
          | ("double-float-p", [_]) => [VNil]
          | ("long-float-p", [VDFloat _]) => [VT]
          | ("long-float-p", [_]) => [VNil]
          | ("complexp", [VComp _]) => [VT]
          | ("complexp", [_]) => [VNil]
          | ("characterp", [VChar _]) => [VT]
          | ("characterp", [_]) => [VNil]
          | ("stringp", [VStr _]) => [VT]
          | ("stringp", [_]) => [VNil]
          | ("vectorp", [VVec _]) => [VT]
          | ("vectorp", [VStr _]) => [VT]
          | ("vectorp", [VBitVec _]) => [VT]
          | ("vectorp", [_]) => [VNil]
          | ("bit-vector-p", [VBitVec _]) => [VT]
          | ("bit-vector-p", [_]) => [VNil]
          | ("arrayp", [VVec _]) => [VT]
          | ("arrayp", [VStr _]) => [VT]
          | ("arrayp", [VBitVec _]) => [VT]
          | ("arrayp", [VArray _]) => [VT]
          | ("arrayp", [_]) => [VNil]
          | ("functionp", [VFun _]) => [VT]
          | ("functionp", [VOpaque (InterpClosInstance inst)]) =>
              [boolVal (Option.isSome (!(#funcallable inst)))]
          | ("functionp", [_]) => [VNil]
          | ("hash-table-p", [VHashTab _]) => [VT]
          | ("hash-table-p", [_]) => [VNil]
          | ("compiled-function-p", [VFun (FPrim _)]) => [VT]
          | ("compiled-function-p", [_]) => [VNil]

          (* Equivalence & identity *)
          | ("eq", [a, b]) => [boolVal (isEq (a, b))]
          | ("eql", [a, b]) => [boolVal (isEql (a, b))]
          | ("equal", [a, b]) => [boolVal (valueEq (a, b))]
          | ("equalp", [a, b]) => [boolVal (isEqualp (a, b))]
          | ("identity", [x]) => [x]

          (* Conses & lists *)
          | ("cons", [a, b]) => [VCons {id = allocUid (), car = ref a, cdr = ref b}]
          | ("car", [VNil]) => [VNil]
          | ("car", [VCons {car, ...}]) => [!car]
          | ("car", [x]) => err ("TYPE-ERROR", "car: expected list, got " ^ valueToString x)
          | ("cdr", [VNil]) => [VNil]
          | ("cdr", [VCons {cdr, ...}]) => [!cdr]
          | ("cdr", [x]) => err ("TYPE-ERROR", "cdr: expected list, got " ^ valueToString x)
          | ("rplaca", [cell as VCons {car, ...}, v]) => (car := v; [cell])
          | ("rplacd", [cell as VCons {cdr, ...}, v]) => (cdr := v; [cell])
          | ("list", xs) => [valuesToList xs]
          | ("list*", xs) =>
              let
                fun mk [last] = last
                  | mk (x :: rest) = VCons {id = allocUid (), car = ref x, cdr = ref (mk rest)}
                  | mk [] = VNil
              in
                [mk xs]
              end
          | ("length", [VNil]) => [VFix 0]
          | ("length", [lst as VCons _]) =>
              (case listToValues lst of
                 SOME xs => [VFix (IntInf.fromInt (List.length xs))]
               | NONE => err ("TYPE-ERROR", "length: dotted list"))
          | ("length", [VVec {elems, ...}]) => [VFix (IntInf.fromInt (Array.length elems))]
          | ("length", [VStr (arr, _)]) => [VFix (IntInf.fromInt (Array.length arr))]
          | ("length", [VBitVec {bits, ...}]) => [VFix (IntInf.fromInt (Array.length bits))]
          | ("append", []) => [VNil]
          | ("append", xs) =>
              let
                fun app [] = VNil
                  | app [last] = last
                  | app (l :: rest) =
                      case listToValues l of
                        SOME elts =>
                          List.foldr (fn (e, acc) => VCons {id = allocUid (), car = ref e, cdr = ref acc})
                                     (app rest) elts
                      | NONE => err ("TYPE-ERROR", "append: expected proper list")
              in
                [app xs]
              end
          | ("reverse", [lst]) =>
              (case listToValues lst of
                 SOME xs => [valuesToList (List.rev xs)]
               | NONE => err ("TYPE-ERROR", "reverse: expected proper list"))
          | ("nreverse", [lst]) =>
              (case listToValues lst of
                 SOME xs => [valuesToList (List.rev xs)]
               | NONE => err ("TYPE-ERROR", "nreverse: expected proper list"))
          | ("nth", [nVal, lst]) =>
              let
                val n = smallInt nVal
                fun lp (0, VCons {car, ...}) = [!car]
                  | lp (_, VNil) = [VNil]
                  | lp (k, VCons {cdr, ...}) = lp (k - 1, !cdr)
                  | lp (_, v) = err ("TYPE-ERROR", "nth: expected list, got " ^ valueToString v)
              in
                if n < 0 then err ("TYPE-ERROR", "nth: negative index")
                else lp (n, lst)
              end
          | ("nthcdr", [nVal, lst]) =>
              let
                val n = smallInt nVal
                fun lp (0, cur) = [cur]
                  | lp (_, VNil) = [VNil]
                  | lp (k, VCons {cdr, ...}) = lp (k - 1, !cdr)
                  | lp (_, v) = err ("TYPE-ERROR", "nthcdr: expected list, got " ^ valueToString v)
              in
                if n < 0 then err ("TYPE-ERROR", "nthcdr: negative index")
                else lp (n, lst)
              end
          | ("last", lst :: opt) =>
              let
                val n = case opt of [] => 1 | [nv] => smallInt nv | _ => err ("PROGRAM-ERROR", "last: too many args")
                val () = if n < 0 then err ("TYPE-ERROR", "last: negative count") else ()
                fun lenAndTail (VCons {cdr, ...}, c) = lenAndTail (!cdr, c + 1)
                  | lenAndTail (_, c) = c
                val total = lenAndTail (lst, 0)
                fun drop (cur, 0) = cur
                  | drop (VCons {cdr, ...}, k) = drop (!cdr, k - 1)
                  | drop (cur, _) = cur
              in
                [if n >= total then lst else drop (lst, total - n)]
              end
          | ("copy-list", [VNil]) => [VNil]
          | ("copy-list", [lst]) =>
              let
                fun copy (VCons {car, cdr, ...}) =
                      VCons {id = allocUid (), car = ref (!car), cdr = ref (copy (!cdr))}
                  | copy tail = tail
              in
                [copy lst]
              end
          | ("endp", [VNil]) => [VT]
          | ("endp", [VCons _]) => [VNil]
          | ("endp", [x]) => err ("TYPE-ERROR", "endp: expected list, got " ^ valueToString x)

          (* Numeric tower *)
          | ("+", xs) => foldBinNum (VFix 0, numAdd, xs)
          | ("-", [x]) =>
              (case numSub (VFix 0, x) of
                 SOME r => [r]
               | NONE => err ("TYPE-ERROR", "-: expected number"))
          | ("-", x :: xs) => foldBinNum (x, numSub, xs)
          | ("*", xs) => foldBinNum (VFix 1, numMul, xs)
          | ("/", [x]) =>
              (case numDiv (VFix 1, x) of
                 OK r => [r]
               | ERR e => err (e, "/: invalid operand"))
          | ("/", x :: xs) =>
              let
                fun lp (acc, []) = [acc]
                  | lp (acc, y :: rest) =
                      case numDiv (acc, y) of
                        OK r => lp (r, rest)
                      | ERR e => err (e, "/: invalid operand")
              in
                lp (x, xs)
              end
          | ("1+", [x]) =>
              (case numAdd (x, VFix 1) of
                 SOME r => [r]
               | NONE => err ("TYPE-ERROR", "1+: expected number"))
          | ("1-", [x]) =>
              (case numSub (x, VFix 1) of
                 SOME r => [r]
               | NONE => err ("TYPE-ERROR", "1-: expected number"))
          | ("=", x :: xs) =>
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
          | ("/=", xs) =>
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
          | ("<", xs) => checkChain (fn ord => ord = LESS, xs)
          | (">", xs) => checkChain (fn ord => ord = GREATER, xs)
          | ("<=", xs) => checkChain (fn ord => ord <> GREATER, xs)
          | (">=", xs) => checkChain (fn ord => ord <> LESS, xs)
          | ("zerop", [x]) =>
              (case numEq (x, VFix 0) of
                 SOME b => [boolVal b]
               | NONE => err ("TYPE-ERROR", "zerop: expected number"))
          | ("plusp", [x]) =>
              (case realCompare (x, VFix 0) of
                 SOME GREATER => [VT]
               | SOME _ => [VNil]
               | NONE => err ("TYPE-ERROR", "plusp: expected real number"))
          | ("minusp", [x]) =>
              (case realCompare (x, VFix 0) of
                 SOME LESS => [VT]
               | SOME _ => [VNil]
               | NONE => err ("TYPE-ERROR", "minusp: expected real number"))
          | ("evenp", [VFix z]) => [boolVal (IntInf.rem (z, 2) = 0)]
          | ("oddp", [VFix z]) => [boolVal (IntInf.rem (z, 2) <> 0)]
          | ("abs", [x]) =>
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
          | ("min", x :: xs) =>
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
          | ("max", x :: xs) =>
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
          | ("gcd", xs) =>
              [VFix (List.foldl (fn (v, acc) => gcdIntInf (acc, fixInt v)) 0 xs)]
          | ("lcm", xs) =>
              [VFix (List.foldl (fn (v, acc) => lcmIntInf (acc, fixInt v)) 1 xs)]
          | ("floor", [x]) => divRoundMode ("floor", x, VFix 1)
          | ("floor", [x, y]) => divRoundMode ("floor", x, y)
          | ("ceiling", [x]) => divRoundMode ("ceiling", x, VFix 1)
          | ("ceiling", [x, y]) => divRoundMode ("ceiling", x, y)
          | ("truncate", [x]) => divRoundMode ("truncate", x, VFix 1)
          | ("truncate", [x, y]) => divRoundMode ("truncate", x, y)
          | ("round", [x]) => divRoundMode ("round", x, VFix 1)
          | ("round", [x, y]) => divRoundMode ("round", x, y)
          | ("mod", [x, y]) => [List.nth (divRoundMode ("floor", x, y), 1)]
          | ("rem", [x, y]) => [List.nth (divRoundMode ("truncate", x, y), 1)]
          | ("ash", [a, b]) =>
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
          | ("logand", xs) =>
              [VFix (List.foldl (fn (v, acc) => IntInf.andb (acc, fixInt v)) ~1 xs)]
          | ("logior", xs) =>
              [VFix (List.foldl (fn (v, acc) => IntInf.orb (acc, fixInt v)) 0 xs)]
          | ("logxor", xs) =>
              [VFix (List.foldl (fn (v, acc) => IntInf.xorb (acc, fixInt v)) 0 xs)]
          | ("lognot", [v]) => [VFix (IntInf.notb (fixInt v))]
          | ("logbitp", [idxVal, nVal]) =>
              let
                val (idx, n) = extractIntPair (idxVal, nVal)
              in
                if idx < 0 then err ("ARITHMETIC-ERROR", "logbitp: negative bit index")
                else
                  (let val i = IntInf.toInt idx in
                     [boolVal (IntInf.andb (IntInf.~>> (n, Word.fromInt i), 1) <> 0)]
                   end handle Overflow => [boolVal (n < 0)])
              end
          | ("integer-length", [v]) =>
              let
                val z = fixInt v
                val norm = if z < 0 then IntInf.notb z else z
                val len = if norm = 0 then 0 else IntInf.log2 norm + 1
              in
                [VFix (IntInf.fromInt len)]
              end
          | ("numerator", [VFix z]) => [VFix z]
          | ("numerator", [VRat r]) => [VFix (Rational.num r)]
          | ("denominator", [VFix _]) => [VFix 1]
          | ("denominator", [VRat r]) => [VFix (Rational.den r)]
          | ("realpart", [v]) =>
              (case numToComp v of
                 SOME (re, _, _, _) => [realValToValue re]
               | NONE => err ("TYPE-ERROR", "realpart: expected number"))
          | ("imagpart", [v]) =>
              (case v of
                 VComp (_, im) => [realValToValue im]
               | VSFloat _ => [VSFloat 0.0]
               | VDFloat _ => [VDFloat 0.0]
               | VFix _ => [VFix 0]
               | VRat _ => [VFix 0]
               | _ => err ("TYPE-ERROR", "imagpart: expected number"))
          | ("complex", reVal :: rest) =>
              let
                val imVal = case rest of [] => VFix 0 | [im] => im | _ => err ("PROGRAM-ERROR", "complex: too many args")
              in
                case (numToRealVal reVal, numToRealVal imVal) of
                  (SOME re, SOME im) => [makeComplexVal (re, im)]
                | _ => err ("TYPE-ERROR", "complex: expected real numbers")
              end
          | ("float", xVal :: rest) =>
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
          | ("rational", [xVal]) =>
              (case numToRealVal xVal of
                 NONE => err ("TYPE-ERROR", "rational: expected real number")
               | SOME rx =>
                   case realValToExactRat rx of
                     SOME q => [if Rational.isInt q then VFix (Rational.num q) else VRat q]
                   | NONE => err ("ARITHMETIC-ERROR", "rational: non-finite float"))
          | ("rationalize", [xVal]) =>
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
          | ("sqrt", [v]) =>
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
          | ("expt", [a, b]) =>
              (case (numToComp a, numToComp b) of
                 (SOME (r1, i1, isC1, isDF1), SOME (r2, i2, isC2, isDF2)) =>
                   let
                     val exactA = isExactRealVal r1 andalso isExactRealVal i1
                     val exactB = isExactRealVal r2 andalso isExactRealVal i2
                     val isDF = isDF1 orelse isDF2
                   in
                     if isZeroRealVal r2 andalso isZeroRealVal i2 then
                       if exactB then [VFix 1]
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
                             [if isDF then VDFloat p else VSFloat (roundF32 p)]
                           end
                         else
                           [toFloatResult (#re w, #im w, forceC, isDF)]
                       end
                   end
               | _ => err ("TYPE-ERROR", "expt: expected numbers"))
          | ("exp", [v]) =>
              (case numToComp v of
                 SOME (re, im, isC, isDF) =>
                   let val w = cexp {re = realValToDouble re, im = realValToDouble im} in
                     [toFloatResult (#re w, #im w, isC, isDF)]
                   end
               | NONE => err ("TYPE-ERROR", "exp: expected number"))
          | ("log", [v]) =>
              (case numToComp v of
                 SOME (re, im, isC, isDF) =>
                   if isZeroRealVal re andalso isZeroRealVal im then
                     err ("DIVISION-BY-ZERO", "log: logarithm of zero")
                   else
                     let val w = cln {re = realValToDouble re, im = realValToDouble im} in
                       [toFloatResult (#re w, #im w, isC, isDF)]
                     end
               | NONE => err ("TYPE-ERROR", "log: expected number"))
          | ("log", [v, base]) =>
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
          | ("sin", [v]) =>
              (case numToComp v of
                 SOME (re, im, isC, isDF) =>
                   let val w = Complex.sin {re = realValToDouble re, im = realValToDouble im} in
                     [toFloatResult (#re w, #im w, isC, isDF)]
                   end
               | NONE => err ("TYPE-ERROR", "sin: expected number"))
          | ("cos", [v]) =>
              (case numToComp v of
                 SOME (re, im, isC, isDF) =>
                   let val w = Complex.cos {re = realValToDouble re, im = realValToDouble im} in
                     [toFloatResult (#re w, #im w, isC, isDF)]
                   end
               | NONE => err ("TYPE-ERROR", "cos: expected number"))
          | ("tan", [v]) =>
              (case numToComp v of
                 SOME (re, im, isC, isDF) =>
                   let val w = Complex.tan {re = realValToDouble re, im = realValToDouble im} in
                     [toFloatResult (#re w, #im w, isC, isDF)]
                   end
               | NONE => err ("TYPE-ERROR", "tan: expected number"))

          (* Characters, strings, vectors, symbols *)
          | ("char-code", [VChar c]) => [VFix (IntInf.fromInt c)]
          | ("code-char", [v]) =>
              let val c = smallInt v in
                if c >= 0 andalso c <= 0x10FFFF then [VChar c]
                else [VNil]
              end
          | ("char=", xs) =>
              let
                fun needCh (VChar c) = c
                  | needCh v = err ("TYPE-ERROR", "char=: expected character, got " ^ valueToString v)
                val cps = List.map needCh xs
                fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a = b andalso lp r
              in
                if List.null cps then err ("PROGRAM-ERROR", "char=: expected at least 1 argument")
                else [boolVal (lp cps)]
              end
          | ("char<", xs) =>
              let
                fun needCh (VChar c) = c
                  | needCh v = err ("TYPE-ERROR", "char<: expected character, got " ^ valueToString v)
                val cps = List.map needCh xs
                fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a < b andalso lp r
              in
                if List.null cps then err ("PROGRAM-ERROR", "char<: expected at least 1 argument")
                else [boolVal (lp cps)]
              end
          | ("char>", xs) =>
              let
                fun needCh (VChar c) = c
                  | needCh v = err ("TYPE-ERROR", "char>: expected character, got " ^ valueToString v)
                val cps = List.map needCh xs
                fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a > b andalso lp r
              in
                if List.null cps then err ("PROGRAM-ERROR", "char>: expected at least 1 argument")
                else [boolVal (lp cps)]
              end
          | ("char<=", xs) =>
              let
                fun needCh (VChar c) = c
                  | needCh v = err ("TYPE-ERROR", "char<=: expected character, got " ^ valueToString v)
                val cps = List.map needCh xs
                fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a <= b andalso lp r
              in
                if List.null cps then err ("PROGRAM-ERROR", "char<=: expected at least 1 argument")
                else [boolVal (lp cps)]
              end
          | ("char>=", xs) =>
              let
                fun needCh (VChar c) = c
                  | needCh v = err ("TYPE-ERROR", "char>=: expected character, got " ^ valueToString v)
                val cps = List.map needCh xs
                fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a >= b andalso lp r
              in
                if List.null cps then err ("PROGRAM-ERROR", "char>=: expected at least 1 argument")
                else [boolVal (lp cps)]
              end
          | ("char-upcase", [VChar c]) => [VChar (CodePoint.toUpper c)]
          | ("char-downcase", [VChar c]) => [VChar (CodePoint.toLower c)]
          | ("char", [strV, idxVal]) =>
              (case interpCharArrayOpt strV of
                 SOME arr =>
                   let val i = smallInt idxVal in
                     if i >= 0 andalso i < Array.length arr then [VChar (Array.sub (arr, i))]
                     else err ("TYPE-ERROR", "char: index out of bounds")
                   end
               | NONE => err ("TYPE-ERROR", "char: expected string"))
          | ("schar", [strV, idxVal]) =>
              (case interpCharArrayOpt strV of
                 SOME arr =>
                   let val i = smallInt idxVal in
                     if i >= 0 andalso i < Array.length arr then [VChar (Array.sub (arr, i))]
                     else err ("TYPE-ERROR", "schar: index out of bounds")
                   end
               | NONE => err ("TYPE-ERROR", "schar: expected string"))
          | ("set-char", [VStr (arr, _), idxVal, VChar ch]) =>
              let val i = smallInt idxVal in
                if i >= 0 andalso i < Array.length arr then (Array.update (arr, i, ch); [VChar ch])
                else err ("TYPE-ERROR", "set-char: index out of bounds")
              end
          | ("make-string", [szVal]) =>
              let val sz = smallInt szVal in
                if sz < 0 then err ("TYPE-ERROR", "make-string: negative size")
                else [VStr (Array.array (sz, Char.ord #" "), true)]
              end
          | ("make-string", [szVal, VChar ch]) =>
              let val sz = smallInt szVal in
                if sz < 0 then err ("TYPE-ERROR", "make-string: negative size")
                else [VStr (Array.array (sz, ch), true)]
              end
          | ("string=", s1 :: s2 :: kws) =>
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
          | ("string-equal", s1 :: s2 :: kws) =>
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
          | ("string-upcase", s :: kws) =>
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
          | ("string-downcase", s :: kws) =>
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
          | ("concatenate-strings", xs) =>
              let
                fun asStr v =
                  case interpStrOpt v of
                    SOME s => s
                  | NONE => err ("TYPE-ERROR", "concatenate-strings: expected string, got " ^ valueToString v)
              in
                [makeStr (String.concat (List.map asStr xs))]
              end
          | ("intern", args) =>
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
          | ("symbol-name", [v]) =>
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
          | ("gensym", opt) =>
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
          | ("vector", xs) => [VVec {id = allocUid (), elems = Array.fromList xs}]
          | ("svref", [VVec {elems, ...}, idxVal]) =>
              let val i = smallInt idxVal in
                if i >= 0 andalso i < Array.length elems then [Array.sub (elems, i)]
                else err ("TYPE-ERROR", "svref: index out of bounds")
              end
          | ("set-svref", [VVec {elems, ...}, idxVal, v]) =>
              let val i = smallInt idxVal in
                if i >= 0 andalso i < Array.length elems then (Array.update (elems, i, v); [v])
                else err ("TYPE-ERROR", "set-svref: index out of bounds")
              end
          | ("set-svref", [VStr (arr, _), idxVal, VChar ch]) =>
              let val i = smallInt idxVal in
                if i >= 0 andalso i < Array.length arr then (Array.update (arr, i, ch); [VChar ch])
                else err ("TYPE-ERROR", "set-svref: string index out of bounds")
              end
          | ("set-svref", [VBitVec {bits, ...}, idxVal, VFix b]) =>
              let val i = smallInt idxVal in
                if i >= 0 andalso i < Array.length bits andalso (b = 0 orelse b = 1) then
                  (Array.update (bits, i, b = 1); [VFix b])
                else err ("TYPE-ERROR", "set-svref: bit-vector index/value error")
              end
          | ("write-to-string", [v]) => [makeStr (valueToString v)]
          | ("princ-to-string", [v]) =>
              (case interpStrOpt v of
                 SOME s => [makeStr s]
               | NONE => [makeStr (valueToString v)])
          | ("prin1-to-string", [v]) => [makeStr (valueToString v)]
          | ("pathnamep", [VPath _]) => [VT]
          | ("pathnamep", [v as VVec _]) => [boolVal (Option.isSome (pnVecKey v))]
          | ("pathnamep", [_]) => [VNil]
          | ("pathname", [v as VPath _]) => [v]
          | ("pathname", [v as VVec _]) =>
              (case pnVecNamestring v of
                 SOME s => [VPath s]
               | NONE => err ("TYPE-ERROR", "pathname: expected pathname designator"))
          | ("pathname", [v]) =>
              (case iStreamPathOpt v of
                 SOME s => [VPath s]
               | NONE =>
                   (case interpStrOpt v of
                      SOME s => [VPath s]
                    | NONE => err ("TYPE-ERROR", "pathname: expected pathname designator")))
          | ("namestring", [VPath s]) => [makeStr s]
          | ("namestring", [v as VVec _]) =>
              (case pnVecNamestring v of
                 SOME s => [makeStr s]
               | NONE => err ("TYPE-ERROR", "namestring: expected pathname designator"))
          | ("namestring", [v]) =>
              (case iStreamPathOpt v of
                 SOME s => [makeStr s]
               | NONE =>
                   (case interpStrOpt v of
                      SOME s => [makeStr s]
                    | NONE => err ("TYPE-ERROR", "namestring: expected pathname designator")))
          | ("probe-file", [v]) =>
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
          | ("truename", [v]) =>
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
          | ("directory", v :: _) =>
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
                          else if ((OS.FileSys.isDir (joinP (dPath, e))) handle OS.SysErr _ => false) then lp (e :: acc)
                          else lp acc
                  in lp [] end handle OS.SysErr _ => []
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
                fun insertSort (x, []) = [x]
                  | insertSort (x, y :: ys) =
                      case String.compare (x, y) of
                        LESS => x :: y :: ys
                      | EQUAL => y :: ys
                      | GREATER => y :: insertSort (x, ys)
                val paths = List.foldl insertSort [] (walk ("/", dirSegs, []))
              in
                [valuesToList (List.map VPath paths)]
              end
          | ("ensure-directories-exist", v :: _) =>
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
          | ("rename-file", [oldV, newV]) =>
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
          | ("delete-file", [v]) =>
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
          | ("file-author", [v]) =>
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
          | ("file-write-date", [v]) =>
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
          | ("user-homedir-pathname", _) =>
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
          | ("%clos-make-wrapper", args) =>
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
          | ("%clos-wrapper-id", [VOpaque (InterpClosWrapper w)]) => [VFix (IntInf.fromInt (#id w))]
          | ("%clos-wrapper-obsolete-p", [VOpaque (InterpClosWrapper w)]) => [boolVal (!(#obsolete w))]
          | ("%clos-mark-obsolete", [VOpaque (InterpClosWrapper w)]) => (#obsolete w := true; [VNil])
          | ("%clos-wrapper-class", [VOpaque (InterpClosWrapper w)]) => [!(#classObj w)]
          | ("%clos-set-wrapper-class", [VOpaque (InterpClosWrapper w), cls]) => (#classObj w := cls; [cls])
          | ("%clos-wrapper-class-name", [VOpaque (InterpClosWrapper w)]) => [#className w]
          | ("%clos-wrapper-slot-names", [VOpaque (InterpClosWrapper w)]) =>
              [valuesToList (Vector.foldr (op ::) [] (#slotNames w))]
          | ("%clos-set-wrapper-update-fn", [VOpaque (InterpClosWrapper w), fnV]) =>
              (#updateFn w := (case fnV of VNil => NONE | _ => SOME fnV); [VNil])
          | ("%clos-make-instance", args) =>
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
          | ("%clos-instance-p", [VOpaque (InterpClosInstance _)]) => [VT]
          | ("%clos-instance-p", [_]) => [VNil]
          | ("%clos-ensure-current", [VOpaque (InterpClosInstance inst)]) =>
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
          | ("%clos-instance-wrapper", [VOpaque (InterpClosInstance inst)]) => [VOpaque (InterpClosWrapper (!(#wrapper inst)))]
          | ("%clos-instance-class", [VOpaque (InterpClosInstance inst)]) =>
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
          | ("%clos-instance-slot-count", [VOpaque (InterpClosInstance inst)]) =>
              [VFix (IntInf.fromInt (Array.length (!(#slots inst))))]
          | ("%clos-slot-index", [VOpaque (InterpClosWrapper w), symV]) =>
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
          | ("%clos-slot-ref-or", [VOpaque (InterpClosInstance inst), idxV, fallback]) =>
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
          | ("%clos-slot-set-at", [VOpaque (InterpClosInstance inst), idxV, v]) =>
              let
                val arr = !(#slots inst)
                val idx = smallInt idxV
              in
                if idx < 0 orelse idx >= Array.length arr then
                  err ("CELL-ERROR", "%clos-slot-set-at: slot index out of range")
                else (Array.update (arr, idx, v); [v])
              end
          | ("%clos-slot-boundp-at", [VOpaque (InterpClosInstance inst), idxV]) =>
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
          | ("%clos-slot-makunbound-at", [v as VOpaque (InterpClosInstance inst), idxV]) =>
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
          | ("%clos-reset-slots", [v as VOpaque (InterpClosInstance inst), VOpaque (InterpClosWrapper newW), newLenV, alistV]) =>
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
          | ("%clos-set-funcallable-fn", [v as VOpaque (InterpClosInstance inst), fnV]) =>
              (#funcallable inst := (case fnV of VNil => NONE | _ => SOME fnV); [v])
          | ("%clos-funcallable-p", [VOpaque (InterpClosInstance inst)]) =>
              [boolVal (Option.isSome (!(#funcallable inst)))]
          | ("%clos-funcallable-p", [_]) => [VNil]
          | ("%clos-make-pic4", [arV, resFn]) =>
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
          | ("%clos-invalidate-pic4", [VOpaque (InterpClosPic4 p)]) =>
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
          | ("%clos-pic4-dispatch", VOpaque (InterpClosPic4 p) :: pArgs) =>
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
          | ("$set-cond-hooks", [sfV, mfV]) =>
              (#condSubtypeFn (unVM vm) := (case sfV of VNil => NONE | _ => SOME sfV);
               #makeConditionFn (unVM vm) := (case mfV of VNil => NONE | _ => SOME mfV);
               [VNil])

          (* ---- Symbols, plists & packages ---- *)
          | ("boundp", [symVal]) =>
              (case valueToSymCell (vm, symVal) of
                 SOME c => [boolVal (Option.isSome (!(#value c)))]
               | NONE => err ("TYPE-ERROR", "boundp: expected symbol"))
          | ("symbol-value", [symVal]) =>
              (case valueToSymCell (vm, symVal) of
                 SOME c =>
                   (case !(#value c) of
                      SOME v => [v]
                    | NONE =>
                        raiseErrorCondition (vm, applyVal,
                          makeCond (clSym "UNBOUND-VARIABLE", "Unbound variable " ^ valueToString symVal, [("NAME", symVal)]),
                          span))
               | NONE => err ("TYPE-ERROR", "symbol-value: expected symbol"))
          | ("constantp", form :: _) =>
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
          | ("symbol-package", [v]) =>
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
          | ("symbol-plist", [symVal]) =>
              (case valueToSymCell (vm, symVal) of
                 SOME c => [!(#plist c)]
               | NONE => err ("TYPE-ERROR", "symbol-plist: expected symbol"))
          | ("set-symbol-plist", [symVal, pl]) =>
              (case valueToSymCell (vm, symVal) of
                 SOME c => (#plist c := pl; [pl])
               | NONE => err ("TYPE-ERROR", "set-symbol-plist: expected symbol"))
          | ("get", symVal :: indVal :: rest) =>
              let
                val defVal = case rest of d :: _ => d | [] => VNil
                val c = case valueToSymCell (vm, symVal) of SOME x => x | NONE => err ("TYPE-ERROR", "get: expected symbol")
                fun findProp (VCons {car = kRef, cdr = ref (VCons {car = vRef, cdr = tlRef, ...}), ...}) =
                      if isEq (!kRef, indVal) then !vRef else findProp (!tlRef)
                  | findProp _ = defVal
              in
                [findProp (!(#plist c))]
              end
          | ("put", [symVal, indVal, v]) =>
              let
                val c = case valueToSymCell (vm, symVal) of SOME x => x | NONE => err ("TYPE-ERROR", "put: expected symbol")
                fun setProp (VCons {car = kRef, cdr = ref (VCons {car = vRef, cdr = tlRef, ...}), ...}) =
                      if isEq (!kRef, indVal) then (vRef := v; true) else setProp (!tlRef)
                  | setProp _ = false
              in
                if not (setProp (!(#plist c))) then
                  #plist c := VCons {id = allocUid (), car = ref indVal, cdr = ref (VCons {id = allocUid (), car = ref v, cdr = ref (!(#plist c))})}
                else ();
                [v]
              end
          | ("remprop", [symVal, indVal]) =>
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
          | ("packagep", [VOpaque (ExInterpPkg _)]) => [VT]
          | ("packagep", [_]) => [VNil]
          | ("find-package", [v]) =>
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
          | ("list-all-packages", []) =>
              [valuesToList (List.map (fn p => VOpaque (ExInterpPkg p)) (P.listAllPackages (#pkgReg (unVM vm))))]
          | ("package-name", [v]) =>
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
          | ("package-nicknames", [v]) =>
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
          | ("package-use-list", [v]) =>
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
          | ("package-used-by-list", [v]) =>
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
          | ("make-package", nmV :: kws) =>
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
          | ("delete-package", [v]) =>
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
          | ("find-symbol", args) =>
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
          | ("unintern", args) =>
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
          | ("export", args) =>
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
          | ("unexport", args) =>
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
          | ("import", args) =>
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
          | ("shadow", args) =>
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
          | ("shadowing-import", args) =>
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
          | ("use-package", args) =>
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
          | ("unuse-package", args) =>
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
          | ("$defpackage", [VVec {elems, ...}]) =>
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
          | ("$in-package", [v]) =>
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
          | ("%eval-eval", [form]) =>
              (case StringMap.find (#extraPrims (unVM vm), "eval") of
                 SOME _ => execPrim ("eval", [form], span)
               | NONE => err ("CONTROL-ERROR", "eval: requires REPL/eval hook"))
          | ("%eval-load", [VVec {elems, ...}]) =>
              let
                val pathV = if Array.length elems >= 1 then Array.sub (elems, 0) else err ("PROGRAM-ERROR", "%eval-load: missing path")
                val path = case pathV of VPath s => s | _ => (case interpStrOpt pathV of SOME s => s | NONE => err ("TYPE-ERROR", "%eval-load: expected pathname"))
              in
                case StringMap.find (#extraPrims (unVM vm), "load") of
                  SOME _ => execPrim ("load", [pathV], span)
                | NONE => err ("FILE-ERROR", "load: requires REPL/eval load hook for " ^ path)
              end
          | ("%eval-compile", [VVec {elems, ...}]) =>
              let
                val n = Array.length elems
                val nameV = if n >= 1 then Array.sub (elems, 0) else VNil
                val defV = if n >= 2 then SOME (Array.sub (elems, 1)) else NONE
              in
                case defV of
                  SOME (fnV as VFun _) => [case nameV of VNil => fnV | _ => nameV, VNil, VNil]
                | _ => [case nameV of VNil => VNil | _ => nameV, VNil, VNil]
              end
          | ("%eval-compile-file", [VVec {elems, ...}]) =>
              let
                val inPn = if Array.length elems >= 1 then Array.sub (elems, 0) else VNil
                val outPn =
                  if Array.length elems >= 2 then
                    (case Array.sub (elems, 1) of VNil => inPn | v => v)
                  else inPn
              in
                [outPn, VNil, VNil]
              end
          | ("get-internal-real-time", []) =>
              [VFix (LargeInt.quot (Time.toNanoseconds (Time.now ()), LargeInt.fromInt 1000))]
          | ("%env-internal-run-time", []) =>
              let
                val {usr, sys} = Timer.checkCPUTimer (Timer.totalCPUTimer ())
              in
                [VFix (LargeInt.+ (Time.toMicroseconds usr, Time.toMicroseconds sys))]
              end
          | ("%env-local-tz", [utVal]) =>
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
          | ("%env-sleep", [secV]) =>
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
          | ("%env-consing-bytes", []) => [VFix (IntInf.fromInt (#bytes (Runtime.stats ())))]
          | ("%env-room-stats", []) =>
              let val st = Runtime.stats () in
                [valuesToList [
                  internSym (vm, kwSym "BYTES"), VFix (IntInf.fromInt (#bytes st)),
                  internSym (vm, kwSym "LIVE"), VFix (IntInf.fromInt (#live st)),
                  internSym (vm, kwSym "HEAP-SIZE"), VFix (IntInf.fromInt (#heapSize st)),
                  internSym (vm, kwSym "OBJECTS"), VFix (IntInf.fromInt (#objects st)),
                  internSym (vm, kwSym "COLLECTIONS"), VFix (IntInf.fromInt (#collections st))
                ]]
              end
          | ("%env-impl-version", []) => [makeStr "0.1.0"]
          | ("%env-machine-type", []) =>
              (case List.find (fn (k, _) => k = "machine") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "x86_64"])
          | ("%env-machine-version", []) =>
              (case List.find (fn (k, _) => k = "machine") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "x86_64"])
          | ("%env-machine-instance", []) =>
              (case List.find (fn (k, _) => k = "nodename") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "localhost"])
          | ("%env-software-type", []) =>
              (case List.find (fn (k, _) => k = "sysname") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "Linux"])
          | ("%env-software-version", []) =>
              (case List.find (fn (k, _) => k = "release") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "POSIX"])
          | ("%env-short-site-name", []) =>
              (case List.find (fn (k, _) => k = "nodename") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "localhost"])
          | ("%env-long-site-name", []) =>
              (case List.find (fn (k, _) => k = "nodename") (Posix.ProcEnv.uname () handle _ => []) of
                 SOME (_, v) => [makeStr v] | NONE => [makeStr "localhost"])
          | ("%env-package-symbols", [pkgV, extOnlyV]) =>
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
          | ("%env-disassemble", [v]) => [makeStr ("; disassembly for " ^ valueToString v ^ "\n")]
          | ("%env-ed", _) => [VNil]

          (* ---- Unicode Character Predicates & Case-Insensitive Comparisons ---- *)
          | ("alpha-char-p", [VChar c]) => [boolVal (CodePoint.major (CodePoint.category c) = CodePoint.Letter)]
          | ("upper-case-p", [VChar c]) =>
              [boolVal (CodePoint.category c = CodePoint.UppercaseLetter orelse
                        (CodePoint.toLower c <> c andalso CodePoint.toUpper c = c))]
          | ("lower-case-p", [VChar c]) =>
              [boolVal (CodePoint.category c = CodePoint.LowercaseLetter orelse
                        (CodePoint.toUpper c <> c andalso CodePoint.toLower c = c))]
          | ("both-case-p", [VChar c]) =>
              let val cat = CodePoint.category c in
                [boolVal (cat = CodePoint.UppercaseLetter orelse cat = CodePoint.LowercaseLetter orelse
                          CodePoint.toLower c <> c orelse CodePoint.toUpper c <> c)]
              end
          | ("graphic-char-p", [VChar c]) =>
              let val cat = CodePoint.category c in
                [boolVal (c >= 32 andalso c <> 127 andalso not (c >= 128 andalso c <= 159)
                          andalso cat <> CodePoint.Control andalso cat <> CodePoint.Surrogate
                          andalso cat <> CodePoint.LineSeparator andalso cat <> CodePoint.ParagraphSeparator)]
              end
          | ("alphanumericp", [VChar c]) =>
              [boolVal (CodePoint.major (CodePoint.category c) = CodePoint.Letter orelse (c >= 48 andalso c <= 57))]
          | ("standard-char-p", [VChar c]) => [boolVal (c = 10 orelse (c >= 32 andalso c <= 126))]
          | ("char-int", [VChar c]) => [VFix (IntInf.fromInt c)]
          | ("char/=", c0 :: rest) =>
              let
                fun ch v = case v of VChar cp => cp | _ => err ("TYPE-ERROR", "char/=: expected character")
                val cs = List.map ch (c0 :: rest)
                fun allDiff [] = true | allDiff (x :: xs) = List.all (fn y => x <> y) xs andalso allDiff xs
              in [boolVal (allDiff cs)] end
          | ("char-equal", c0 :: rest) =>
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-equal: expected character")
                val k0 = ch c0
              in [boolVal (List.all (fn x => ch x = k0) rest)] end
          | ("char-not-equal", c0 :: rest) =>
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-not-equal: expected character")
                val ks = List.map ch (c0 :: rest)
                fun allDiff [] = true | allDiff (x :: xs) = List.all (fn y => x <> y) xs andalso allDiff xs
              in [boolVal (allDiff ks)] end
          | ("char-lessp", c0 :: rest) =>
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-lessp: expected character")
                fun lp (_, []) = true | lp (prev, x :: xs) = let val n = ch x in prev < n andalso lp (n, xs) end
              in [boolVal (lp (ch c0, rest))] end
          | ("char-greaterp", c0 :: rest) =>
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-greaterp: expected character")
                fun lp (_, []) = true | lp (prev, x :: xs) = let val n = ch x in prev > n andalso lp (n, xs) end
              in [boolVal (lp (ch c0, rest))] end
          | ("char-not-greaterp", c0 :: rest) =>
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-not-greaterp: expected character")
                fun lp (_, []) = true | lp (prev, x :: xs) = let val n = ch x in prev <= n andalso lp (n, xs) end
              in [boolVal (lp (ch c0, rest))] end
          | ("char-not-lessp", c0 :: rest) =>
              let
                fun ch v = case v of VChar cp => CodePoint.toUpper cp | _ => err ("TYPE-ERROR", "char-not-lessp: expected character")
                fun lp (_, []) = true | lp (prev, x :: xs) = let val n = ch x in prev >= n andalso lp (n, xs) end
              in [boolVal (lp (ch c0, rest))] end

          (* ---- Package-Local Nicknames (`%pln-*`) ---- *)
          | ("%pln-local-nicknames", [VOpaque (ExInterpPkg p)]) =>
              let val reg = #pkgReg (unVM vm) in
                P.setPlnEnabled (reg, true);
                [valuesToList (List.map (fn (nick, tgt) =>
                   VCons {id = allocUid (), car = ref (makeStr nick), cdr = ref (VOpaque (ExInterpPkg tgt))})
                   (P.packageLocalNicknames (reg, p) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)))]
              end
          | ("%pln-locally-nicknamed-by-list", [VOpaque (ExInterpPkg target)]) =>
              let val reg = #pkgReg (unVM vm) in
                P.setPlnEnabled (reg, true);
                [valuesToList (List.map (fn pk => VOpaque (ExInterpPkg pk))
                   (P.packageLocallyNicknamedByList (reg, target) handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message)))]
              end
          | ("%pln-add-local-nickname", [nickV, VOpaque (ExInterpPkg target), VOpaque (ExInterpPkg inPkg)]) =>
              let
                val reg = #pkgReg (unVM vm)
                val nick = case interpStrOpt nickV of SOME s => s | NONE => err ("TYPE-ERROR", "%pln-add-local-nickname: expected string")
              in
                P.setPlnEnabled (reg, true);
                P.addPackageLocalNickname (reg, nick, target, inPkg)
                  handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message);
                [VOpaque (ExInterpPkg inPkg)]
              end
          | ("%pln-remove-local-nickname", [nickV, VOpaque (ExInterpPkg inPkg)]) =>
              let
                val reg = #pkgReg (unVM vm)
                val nick = case interpStrOpt nickV of SOME s => s | NONE => err ("TYPE-ERROR", "%pln-remove-local-nickname: expected string")
              in
                P.setPlnEnabled (reg, true);
                [boolVal (P.removePackageLocalNickname (reg, nick, inPkg)
                  handle P.PackageError {message, ...} => err ("PACKAGE-ERROR", message))]
              end

          (* ---- OS, Environment & Subprocess (`%os-*`) ---- *)
          | ("%os-getenv", [kV]) =>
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
          | ("%os-setenv", [kV, vV, owV]) =>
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
          | ("%os-unsetenv", [kV]) =>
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
          | ("%os-environ", []) =>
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
          | ("%os-argv", []) => [valuesToList (List.map makeStr (CommandLine.arguments ()))]
          | ("%os-exit", [codeV, abortV]) =>
              let
                val code = Int.mod (smallInt codeV, 256)
                val abortP = case abortV of VNil => false | _ => true
              in
                if abortP then Posix.Process.exit (Word8.fromInt code)
                else (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr;
                      if code = 0 then OS.Process.exit OS.Process.success else Posix.Process.exit (Word8.fromInt code))
              end
          | ("%os-getcwd", []) =>
              [(makeStr (OS.FileSys.getDir ()) handle OS.SysErr (msg, _) => err ("FILE-ERROR", "%os-getcwd: " ^ msg))]
          | ("%os-chdir", [dirV]) =>
              let val dir = case interpStrOpt dirV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-chdir: expected string") in
                [(OS.FileSys.chDir dir; makeStr dir) handle OS.SysErr (msg, _) => err ("FILE-ERROR", "%os-chdir: " ^ msg)]
              end
          | ("%os-stat", [pathV, followV]) =>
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
          | ("%os-mkdir", [pathV, modeV]) =>
              let
                val path = case interpStrOpt pathV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-mkdir: expected string")
                val mode = smallInt modeV
              in
                (Posix.FileSys.mkdir (path, Posix.FileSys.S.fromWord (SysWord.fromInt mode)); [VT])
                handle OS.SysErr (msg, _) => err ("FILE-ERROR", "%os-mkdir: " ^ msg)
              end
          | ("%os-rmdir", [pathV]) =>
              let val path = case interpStrOpt pathV of SOME s => s | NONE => err ("TYPE-ERROR", "%os-rmdir: expected string") in
                (OS.FileSys.rmDir path; [VT]) handle OS.SysErr (msg, _) => err ("FILE-ERROR", "%os-rmdir: " ^ msg)
              end
          | ("%os-waitpid", [pidV, nonblockV]) =>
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
          | ("%os-kill", [pidV, sigV]) =>
              ((Posix.Process.kill (Posix.Process.K_PROC (Posix.Process.wordToPid (SysWord.fromInt (smallInt pidV))),
                                    Posix.Signal.fromWord (SysWord.fromInt (smallInt sigV)));
                [VT])
               handle OS.SysErr (msg, _) => err ("PROGRAM-ERROR", "%os-kill: " ^ msg))
          | ("%os-run-program", [progV, argsV, envSpecV, dirSpecV, searchV, inSpecV, outSpecV, errSpecV, waitV]) =>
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
                             val outs = TextIO.openOut tmp
                             val () = (TextIO.output (outs, s); TextIO.closeOut outs)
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
                fun readTmp p = let val ins = TextIO.openIn p in TextIO.inputAll ins before TextIO.closeIn ins end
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

          | ("streamp", [VOpaque (ExInterpStream _)]) => [VT]
          | ("streamp", [_]) => [VNil]
          | ("$stream-std-var", [v]) =>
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
          | ("$stream-class-tag", [VOpaque (ExInterpStream (IStream r))]) =>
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
          | ("$stream-class-tag", [_]) => [VNil]
          | ("$stream-pathname-str", [v]) =>
              (case iStreamPathOpt v of SOME p => [makeStr p] | NONE => [VNil])
          | ("$stream-open", [pathV, dirV, bitsV, signedV, charPV, ifExV, ifDneV, extFmtV]) =>
              let
                fun raiseStreamCond (ty, msg, slots) =
                  let val c = makeCond (clSym ty, msg, slots) in
                    ignore (raiseErrorCondition (vm, applyVal, c, span));
                    ExCondition c
                  end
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
          | ("$stream-close", [v, abortV]) =>
              (case v of
                 VOpaque (ExInterpStream s) => [boolVal (iClose (s, case abortV of VNil => false | _ => true))]
               | _ => err ("TYPE-ERROR", "close: expected stream"))
          | ("close", v :: rest) =>
              (case v of
                 VOpaque (ExInterpStream s) =>
                   let val ab = case rest of [] => false | [VNil] => false | [_] => true | _ => err ("PROGRAM-ERROR", "close: too many arguments") in
                     [boolVal (iClose (s, ab))]
                   end
               | _ => err ("TYPE-ERROR", "close: expected stream"))
          | ("$stream-make-string-output", [et]) =>
              [iStreamVal (makeIStream (ISOut, IStringOut {chunks = ref [], len = ref 0, elemType = et}))]
          | ("$stream-make-broadcast", [lstV]) =>
              let
                fun raiseStreamCond (ty, msg, slots) =
                  let val c = makeCond (clSym ty, msg, slots) in
                    ignore (raiseErrorCondition (vm, applyVal, c, span));
                    ExCondition c
                  end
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
          | ("$stream-make-concatenated", [lstV]) =>
              let
                fun raiseStreamCond (ty, msg, slots) =
                  let val c = makeCond (clSym ty, msg, slots) in
                    ignore (raiseErrorCondition (vm, applyVal, c, span));
                    ExCondition c
                  end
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
          | ("make-string-output-stream", _) =>
              [iStreamVal (makeIStream (ISOut, IStringOut {chunks = ref [], len = ref 0, elemType = internSym (vm, clSym "CHARACTER")}))]
          | ("make-string-input-stream", args0) =>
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
          | ("get-output-stream-string", [VOpaque (ExInterpStream (IStream r))]) =>
              (case #backing r of
                 IStringOut {chunks, len, ...} =>
                   let val cps = List.concat (List.rev (!chunks)) in
                     chunks := []; len := 0; #column r := 0;
                     [makeStr (Utf8.implode cps)]
                   end
               | _ => err ("TYPE-ERROR", "get-output-stream-string: expected output string-stream"))
          | ("get-output-stream-string", [_]) => err ("TYPE-ERROR", "get-output-stream-string: expected string-stream")
          | ("make-synonym-stream", [v]) =>
              (case valueToSymCell (vm, v) of
                 SOME cell => [iStreamVal (makeIStream (ISInOut, ISynonym cell))]
               | NONE => err ("TYPE-ERROR", "make-synonym-stream: expected symbol"))
          | ("synonym-stream-symbol", [VOpaque (ExInterpStream (IStream r))]) =>
              (case #backing r of ISynonym cell => [#sym cell] | _ => err ("TYPE-ERROR", "synonym-stream-symbol: expected synonym-stream"))
          | ("make-broadcast-stream", xs) =>
              let
                fun raiseStreamCond (ty, msg, slots) =
                  let val c = makeCond (clSym ty, msg, slots) in
                    ignore (raiseErrorCondition (vm, applyVal, c, span));
                    ExCondition c
                  end
                val strms = List.map (fn v =>
                  case v of
                    VOpaque (ExInterpStream s) =>
                      if iOutputP (raiseStreamCond, s) then s
                      else err ("TYPE-ERROR", "make-broadcast-stream: expected output stream")
                  | _ => err ("TYPE-ERROR", "make-broadcast-stream: expected stream")) xs
              in
                [iStreamVal (makeIStream (ISOut, IBroadcast strms))]
              end
          | ("broadcast-stream-streams", [VOpaque (ExInterpStream (IStream r))]) =>
              (case #backing r of IBroadcast xs => [valuesToList (List.map iStreamVal xs)]
               | _ => err ("TYPE-ERROR", "broadcast-stream-streams: expected broadcast-stream"))
          | ("make-concatenated-stream", xs) =>
              let
                fun raiseStreamCond (ty, msg, slots) =
                  let val c = makeCond (clSym ty, msg, slots) in
                    ignore (raiseErrorCondition (vm, applyVal, c, span));
                    ExCondition c
                  end
                val strms = List.map (fn v =>
                  case v of
                    VOpaque (ExInterpStream s) =>
                      if iInputP (raiseStreamCond, s) then s
                      else err ("TYPE-ERROR", "make-concatenated-stream: expected input stream")
                  | _ => err ("TYPE-ERROR", "make-concatenated-stream: expected stream")) xs
              in
                [iStreamVal (makeIStream (ISIn, IConcatenated (ref strms)))]
              end
          | ("concatenated-stream-streams", [VOpaque (ExInterpStream (IStream r))]) =>
              (case #backing r of IConcatenated rxs => [valuesToList (List.map iStreamVal (!rxs))]
               | _ => err ("TYPE-ERROR", "concatenated-stream-streams: expected concatenated-stream"))
          | ("make-two-way-stream", [inpV, outpV]) =>
              let
                fun raiseStreamCond (ty, msg, slots) =
                  let val c = makeCond (clSym ty, msg, slots) in
                    ignore (raiseErrorCondition (vm, applyVal, c, span));
                    ExCondition c
                  end
                val inp = case inpV of VOpaque (ExInterpStream s) => if iInputP (raiseStreamCond, s) then s else err ("TYPE-ERROR", "make-two-way-stream: expected input stream")
                                     | _ => err ("TYPE-ERROR", "make-two-way-stream: expected stream")
                val outp = case outpV of VOpaque (ExInterpStream s) => if iOutputP (raiseStreamCond, s) then s else err ("TYPE-ERROR", "make-two-way-stream: expected output stream")
                                       | _ => err ("TYPE-ERROR", "make-two-way-stream: expected stream")
              in
                [iStreamVal (makeIStream (ISInOut, ITwoWay {input = inp, output = outp}))]
              end
          | ("two-way-stream-input-stream", [VOpaque (ExInterpStream (IStream r))]) =>
              (case #backing r of ITwoWay {input, ...} => [iStreamVal input] | _ => err ("TYPE-ERROR", "expected two-way-stream"))
          | ("two-way-stream-output-stream", [VOpaque (ExInterpStream (IStream r))]) =>
              (case #backing r of ITwoWay {output, ...} => [iStreamVal output] | _ => err ("TYPE-ERROR", "expected two-way-stream"))
          | ("make-echo-stream", [inpV, outpV]) =>
              let
                fun raiseStreamCond (ty, msg, slots) =
                  let val c = makeCond (clSym ty, msg, slots) in
                    ignore (raiseErrorCondition (vm, applyVal, c, span));
                    ExCondition c
                  end
                val inp = case inpV of VOpaque (ExInterpStream s) => if iInputP (raiseStreamCond, s) then s else err ("TYPE-ERROR", "make-echo-stream: expected input stream")
                                     | _ => err ("TYPE-ERROR", "make-echo-stream: expected stream")
                val outp = case outpV of VOpaque (ExInterpStream s) => if iOutputP (raiseStreamCond, s) then s else err ("TYPE-ERROR", "make-echo-stream: expected output stream")
                                       | _ => err ("TYPE-ERROR", "make-echo-stream: expected stream")
              in
                [iStreamVal (makeIStream (ISInOut, IEcho {input = inp, output = outp}))]
              end
          | ("echo-stream-input-stream", [VOpaque (ExInterpStream (IStream r))]) =>
              (case #backing r of IEcho {input, ...} => [iStreamVal input] | _ => err ("TYPE-ERROR", "expected echo-stream"))
          | ("echo-stream-output-stream", [VOpaque (ExInterpStream (IStream r))]) =>
              (case #backing r of IEcho {output, ...} => [iStreamVal output] | _ => err ("TYPE-ERROR", "expected echo-stream"))
          | ("stream-error-stream", [VCondition {condType, slots, ...}]) =>
              if builtinSubtype (condType, clSym "STREAM-ERROR") then
                case List.find (fn (k, _) => k = "STREAM") slots of
                  SOME (_, sv) => [sv]
                | NONE => [VNil]
              else err ("TYPE-ERROR", "stream-error-stream: expected STREAM-ERROR")
          | ("stream-error-stream", [v as VOpaque (InterpClosInstance inst)]) =>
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
          | ("stream-error-stream", [_]) => err ("TYPE-ERROR", "stream-error-stream: expected STREAM-ERROR")
          | _ =>
              let
                fun raiseStreamCond (ty, msg, slots) =
                  let val c = makeCond (clSym ty, msg, slots) in
                    ignore (raiseErrorCondition (vm, applyVal, c, span));
                    ExCondition c
                  end
                fun resolveIn v =
                  case v of
                    VNil => iCurStdIn vm
                  | VT => iCurTermIo vm
                  | VOpaque (ExInterpStream s) => s
                  | _ => err ("TYPE-ERROR", nm ^ ": expected input stream")
                fun resolveOut v =
                  case v of
                    VNil => iCurStdOut vm
                  | VT => iCurTermIo vm
                  | VOpaque (ExInterpStream s) => s
                  | _ => err ("TYPE-ERROR", nm ^ ": expected output stream")
                fun needS v =
                  case v of VOpaque (ExInterpStream s) => s | _ => err ("TYPE-ERROR", nm ^ ": expected stream")
                fun isTruthyV VNil = false | isTruthyV _ = true
                fun isCharEt v =
                  case v of VSym {name, ...} => (name = "CHARACTER" orelse name = "BASE-CHAR" orelse name = "STANDARD-CHAR") | _ => false
              in
                case (nm, args) of
                  ("input-stream-p", [v]) => [boolVal (iInputP (raiseStreamCond, needS v))]
                | ("output-stream-p", [v]) => [boolVal (iOutputP (raiseStreamCond, needS v))]
                | ("open-stream-p", [v]) => [boolVal (iOpenP (needS v))]
                | ("interactive-stream-p", [v]) => [boolVal (iInteractiveP (raiseStreamCond, needS v))]
                | ("stream-element-type", [v]) => [iElemType (vm, raiseStreamCond, needS v)]
                | ("stream-external-format", [v]) => [iExtFmt (vm, raiseStreamCond, needS v)]
                | ("file-length", [v]) =>
                    (case iFileLength (raiseStreamCond, needS v) of SOME z => [VFix z] | NONE => [VNil])
                | ("file-position", [v]) =>
                    (case iFilePosGet (raiseStreamCond, needS v) of SOME z => [VFix z] | NONE => [VNil])
                | ("file-position", [v, p]) => [boolVal (iFilePosSet (raiseStreamCond, needS v, p))]
                | ("file-string-length", [v, obj]) =>
                    (case iFileStringLength (raiseStreamCond, needS v, obj) of SOME z => [VFix z] | NONE => [VNil])
                | ("$stream-read-char", [sv, eofErrV, eofVal, _]) =>
                    let val s = resolveIn sv in
                      case iReadChar (raiseStreamCond, s) of
                        SOME cp => [VChar cp]
                      | NONE => if isTruthyV eofErrV then raise (raiseStreamCond ("END-OF-FILE", "End of file in read-char", [("STREAM", iStreamVal s)])) else [eofVal]
                    end
                | ("read-char", opt) =>
                    let val s = resolveIn (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "read-char: too many args")) in
                      case iReadChar (raiseStreamCond, s) of
                        SOME cp => [VChar cp]
                      | NONE => raise (raiseStreamCond ("END-OF-FILE", "End of file in read-char", [("STREAM", iStreamVal s)]))
                    end
                | ("$stream-read-char-no-hang", [sv, eofErrV, eofVal, _]) =>
                    let val s = resolveIn sv in
                      case iReadCharNoHang (raiseStreamCond, s) of
                        {eof = true, ...} => if isTruthyV eofErrV then raise (raiseStreamCond ("END-OF-FILE", "End of file in read-char-no-hang", [("STREAM", iStreamVal s)])) else [eofVal]
                      | {eof = false, ch = NONE} => [VNil]
                      | {ch = SOME cp, ...} => [VChar cp]
                    end
                | ("read-char-no-hang", opt) =>
                    let val s = resolveIn (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "read-char-no-hang: too many args")) in
                      case iReadCharNoHang (raiseStreamCond, s) of
                        {eof = true, ...} => raise (raiseStreamCond ("END-OF-FILE", "End of file in read-char-no-hang", [("STREAM", iStreamVal s)]))
                      | {eof = false, ch = NONE} => [VNil]
                      | {ch = SOME cp, ...} => [VChar cp]
                    end
                | ("$stream-peek-char", [ptV, sv, eofErrV, eofVal, _]) =>
                    let val s = resolveIn sv in
                      case iPeekChar (raiseStreamCond, ptV, s) of
                        SOME cp => [VChar cp]
                      | NONE => if isTruthyV eofErrV then raise (raiseStreamCond ("END-OF-FILE", "End of file in peek-char", [("STREAM", iStreamVal s)])) else [eofVal]
                    end
                | ("peek-char", opt) =>
                    let
                      val (pt, sv) = case opt of [] => (VNil, VNil) | [p] => (p, VNil) | [p, s] => (p, s) | _ => err ("PROGRAM-ERROR", "peek-char: too many args")
                      val s = resolveIn sv
                    in
                      case iPeekChar (raiseStreamCond, pt, s) of
                        SOME cp => [VChar cp]
                      | NONE => raise (raiseStreamCond ("END-OF-FILE", "End of file in peek-char", [("STREAM", iStreamVal s)]))
                    end
                | ("$stream-unread-char", [chV, sv]) =>
                    (case chV of
                       VChar cp => (iUnreadChar (raiseStreamCond, cp, resolveIn sv); [VNil])
                     | _ => err ("TYPE-ERROR", "unread-char: expected character"))
                | ("unread-char", chV :: opt) =>
                    let val s = resolveIn (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "unread-char: too many args")) in
                      case chV of VChar cp => (iUnreadChar (raiseStreamCond, cp, s); [VNil]) | _ => err ("TYPE-ERROR", "unread-char: expected character")
                    end
                | ("$stream-read-line-pair", [sv, eofErrV, eofVal, _]) =>
                    let val s = resolveIn sv in
                      case iReadLine (raiseStreamCond, s) of
                        SOME (line, missP) => [VCons {id = allocUid (), car = ref (makeStr line), cdr = ref (boolVal missP)}]
                      | NONE =>
                          if isTruthyV eofErrV then raise (raiseStreamCond ("END-OF-FILE", "End of file in read-line", [("STREAM", iStreamVal s)]))
                          else [VCons {id = allocUid (), car = ref eofVal, cdr = ref VT}]
                    end
                | ("$stream-listen", [sv]) => [boolVal (iListen (raiseStreamCond, resolveIn sv))]
                | ("listen", opt) => [boolVal (iListen (raiseStreamCond, resolveIn (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "listen: too many args"))))]
                | ("$stream-clear-input", [sv]) => (iClearInput (raiseStreamCond, resolveIn sv); [VNil])
                | ("clear-input", opt) => (iClearInput (raiseStreamCond, resolveIn (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "clear-input: too many args"))); [VNil])
                | ("$stream-write-char", [chV, sv]) =>
                    (case chV of VChar cp => (iWriteChar (raiseStreamCond, cp, resolveOut sv); [chV]) | _ => err ("TYPE-ERROR", "write-char: expected character"))
                | ("write-char", chV :: opt) =>
                    let val s = resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "write-char: too many args")) in
                      case chV of VChar cp => (iWriteChar (raiseStreamCond, cp, s); [chV]) | _ => err ("TYPE-ERROR", "write-char: expected character")
                    end
                | ("$stream-write-string", [strV, sv, startV, endV]) =>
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
                | ("write-string", strV :: opt) =>
                    let
                      val str = case interpStrOpt strV of SOME x => x | NONE => err ("TYPE-ERROR", "write-string: expected string")
                      val s = resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "write-string: too many args"))
                    in
                      iWriteStr (raiseStreamCond, str, s);
                      [strV]
                    end
                | ("$stream-write-line", [strV, sv, startV, endV]) =>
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
                | ("write-line", strV :: opt) =>
                    let
                      val str = case interpStrOpt strV of SOME x => x | NONE => err ("TYPE-ERROR", "write-line: expected string")
                      val s = resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "write-line: too many args"))
                    in
                      iWriteStr (raiseStreamCond, str, s);
                      iWriteChar (raiseStreamCond, 10, s);
                      [strV]
                    end
                | ("$stream-terpri", [sv]) => (iWriteChar (raiseStreamCond, 10, resolveOut sv); [VNil])
                | ("terpri", opt) => (iWriteChar (raiseStreamCond, 10, resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "terpri: too many args"))); [VNil])
                | ("$stream-fresh-line", [sv]) => [boolVal (iFreshLine (raiseStreamCond, resolveOut sv))]
                | ("fresh-line", opt) => [boolVal (iFreshLine (raiseStreamCond, resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "fresh-line: too many args"))))]
                | ("$stream-finish-output", [sv]) => (iFinishOutput (raiseStreamCond, resolveOut sv); [VNil])
                | ("finish-output", opt) => (iFinishOutput (raiseStreamCond, resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "finish-output: too many args"))); [VNil])
                | ("$stream-force-output", [sv]) => (iFinishOutput (raiseStreamCond, resolveOut sv); [VNil])
                | ("force-output", opt) => (iFinishOutput (raiseStreamCond, resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "force-output: too many args"))); [VNil])
                | ("$stream-clear-output", [sv]) => (iClearOutput (raiseStreamCond, resolveOut sv); [VNil])
                | ("clear-output", opt) => (iClearOutput (raiseStreamCond, resolveOut (case opt of [] => VNil | [x] => x | _ => err ("PROGRAM-ERROR", "clear-output: too many args"))); [VNil])
                | ("$stream-read-byte", [sv, eofErrV, eofVal]) =>
                    let val s = needS sv in
                      case iReadByteInt (raiseStreamCond, s) of
                        SOME z => [VFix z]
                      | NONE => if isTruthyV eofErrV then raise (raiseStreamCond ("END-OF-FILE", "End of file in read-byte", [("STREAM", iStreamVal s)])) else [eofVal]
                    end
                | ("read-byte", [sv]) =>
                    let val s = needS sv in
                      case iReadByteInt (raiseStreamCond, s) of
                        SOME z => [VFix z]
                      | NONE => raise (raiseStreamCond ("END-OF-FILE", "End of file in read-byte", [("STREAM", iStreamVal s)]))
                    end
                | ("$stream-write-byte", [bv, sv]) =>
                    let val z = fixInt bv val s = needS sv in
                      iWriteByteInt (raiseStreamCond, z, s);
                      [bv]
                    end
                | ("write-byte", [bv, sv]) =>
                    let val z = fixInt bv val s = needS sv in
                      iWriteByteInt (raiseStreamCond, z, s);
                      [bv]
                    end
                | ("$stream-read-sequence", [seqV, sv, startV, endV]) =>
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
                | ("$stream-write-sequence", [seqV, sv, startV, endV]) =>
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
                | ("$stream-prin1", [v, sv]) => (iWriteStr (raiseStreamCond, valueToString v, resolveOut sv); [v])
                | ("$stream-princ", [v, sv]) =>
                    let val s = resolveOut sv in
                      (case interpStrOpt v of
                         SOME str => iWriteStr (raiseStreamCond, str, s)
                       | NONE =>
                           case v of
                             VChar cp => iWriteChar (raiseStreamCond, cp, s)
                           | _ => iWriteStr (raiseStreamCond, valueToString v, s));
                      [v]
                    end
                | ("$stream-print", [v, sv]) =>
                    let val s = resolveOut sv in
                      iWriteChar (raiseStreamCond, 10, s);
                      iWriteStr (raiseStreamCond, valueToString v, s);
                      iWriteChar (raiseStreamCond, 32, s);
                      [v]
                    end
                | _ => err ("PROGRAM-ERROR", "Unsupported or invalid primop call: " ^ nm)
              end
        end
    in
      eval (initEnv, initBlocks, initTags, rootExp)
    end

  fun createWithHooks (prog : C.program, cfg : config, hooks : runtime_hooks) : vm =
    let
      val nilCell = makeSymCell (clSym "NIL")
      val tCell = makeSymCell (clSym "T")
      val extraMap =
        List.foldl (fn ((nm, fnPrim), m) => StringMap.insert (m, nm, fnPrim))
                   StringMap.empty (#extraPrims cfg)
      val vm = VM {
        prog = ref prog,
        pkgReg = P.newRegistryWith {plnEnabled = true},
        symbols = StringTable.create 64,
        nilCell = nilCell,
        tCell = tCell,
        setfFuns = StringTable.create 16,
        ltvCache = ref IntMap.empty,
        stepLimit = #steps cfg,
        hasBudget = Option.isSome (#steps cfg),
        stepsTaken = ref 0,
        debug = ref (#debug cfg),
        stepHook = ref (#onStep (#debug cfg)),
        stepOverDepth = ref NONE,
        hasDebug = ref (debugEnabled (#debug cfg)),
        debuggerHook = ref NONE,
        interruptPollHook = ref NONE,
        hasInterruptPoll = ref false,
        condSubtypeHook = ref NONE,
        condSubtypeFn = ref NONE,
        makeConditionFn = ref NONE,
        traceOutHook = ref NONE,
        tracedFuns = ref [],
        traceDepth = ref 0,
        frames = ref [],
        hooks = hooks,
        extraPrims = extraMap,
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
      val savedFrames = !(#frames (unVM vm))
    in
      Done (evalCore (vm, lexEnv, blockEnv, tagEnv, exp))
      handle ExCondition cond => (#frames (unVM vm) := savedFrames; Uncaught cond)
           | ExStepLimit => (#frames (unVM vm) := savedFrames; StepLimit)
           | ExBlockExit _ =>
               (#frames (unVM vm) := savedFrames;
                Uncaught (makeCond (clSym "CONTROL-ERROR", "Uncaught BLOCK exit", [])))
           | ExTagbodyGo _ =>
               (#frames (unVM vm) := savedFrames;
                Uncaught (makeCond (clSym "CONTROL-ERROR", "Uncaught TAGBODY GO", [])))
           | ExCatchThrow _ =>
               (#frames (unVM vm) := savedFrames;
                Uncaught (makeCond (clSym "CONTROL-ERROR", "Uncaught THROW", [])))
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
      val savedFrames = !(#frames (unVM vm))
    in
      (Done (evalCore (vm, env, IntMap.empty, IntMap.empty, callExp))
       handle ExCondition cond => (#frames (unVM vm) := savedFrames; Uncaught cond)
            | ExStepLimit => (#frames (unVM vm) := savedFrames; StepLimit)
            | ex => (#frames (unVM vm) := savedFrames; raise ex))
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

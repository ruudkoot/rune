(* Shared Common Lisp primitive table and direct execution (`CL_PRIMS`).

   Implements: CL_PRIMS *)
structure ClPrims :> CL_PRIMS =
struct
  structure V = ClVal
  structure N = ClNum
  structure E = ClEqual
  structure Sp = ClSpecial
  structure C = ClControl
  structure A = ClArray
  structure H = ClHashtab
  structure St = ClSubtype
  structure ClosRt = ClClosRt
  structure Strm = ClStream
  structure Pn = ClPathname

  val subsysSetf : int = 0
  val subsysPathnames : int = 1
  val subsysClos : int = 2
  val subsysConditions : int = 3
  val subsysXpPprint : int = 4
  val subsysFormat : int = 5
  val subsysMop : int = 6
  val subsysGray : int = 7
  val subsysExtSeq : int = 8
  val subsysCount : int = 9

  val subsysInits : V.cl_val option array = Array.array (subsysCount, NONE)
  (* 0 = pending, 1 = running, 2 = done *)
  val subsysStates : int array = Array.array (subsysCount, 0)

  datatype fun_guard_state = GuardUnseen | GuardSingle | GuardOverridden
  val funGuardMap : (bool ref * fun_guard_state ref) IntMap.map ref = ref IntMap.empty
  val setfGuardMap : (bool ref * fun_guard_state ref) IntMap.map ref = ref IntMap.empty

  fun getOrCreateGuard (isSetf : bool, s : ClSym.sym) : bool ref * fun_guard_state ref =
    let
      val tbl = if isSetf then setfGuardMap else funGuardMap
      val sid = ClSym.id s
    in
      case IntMap.find (!tbl, sid) of
        SOME entry => entry
      | NONE =>
          let val entry = (ref false, ref GuardUnseen) in
            tbl := IntMap.insert (!tbl, sid, entry);
            entry
          end
    end

  fun funGuardRef (s : ClSym.sym) : bool ref = #1 (getOrCreateGuard (false, s))
  fun setfFunGuardRef (s : ClSym.sym) : bool ref = #1 (getOrCreateGuard (true, s))

  fun noteFunDefun (isSetf : bool, s : ClSym.sym) : unit =
    let val (validRef, stRef) = getOrCreateGuard (isSetf, s) in
      case !stRef of
        GuardUnseen => (stRef := GuardSingle; validRef := true)
      | GuardSingle => (stRef := GuardOverridden; validRef := false)
      | GuardOverridden => validRef := false
    end

  fun noteFunMutated (isSetf : bool, s : ClSym.sym) : unit =
    let val (validRef, stRef) = getOrCreateGuard (isSetf, s) in
      stRef := GuardOverridden;
      validRef := false
    end

  fun subsysDeps (id : int) : int list =
    case id of
      3 => [subsysClos]
    | 6 => [subsysClos, subsysConditions]
    | 7 => [subsysClos, subsysConditions, subsysXpPprint, subsysMop]
    | 8 => [subsysClos, subsysConditions, subsysMop]
    | _ => []

  fun registerSubsys (id : int, fnVal : V.cl_val) : unit =
    if id >= 0 andalso id < subsysCount then (
      Array.update (subsysInits, id, SOME fnVal);
      Array.update (subsysStates, id, 0)
    ) else ()

  fun resetSubsystems () : unit =
    let
      fun lp i =
        if i >= subsysCount then ()
        else (
          Array.update (subsysInits, i, NONE);
          Array.update (subsysStates, i, 0);
          lp (i + 1)
        )
    in
      lp 0;
      IntMap.app (fn (validRef, stRef) => (validRef := false; stRef := GuardUnseen)) (!funGuardMap);
      IntMap.app (fn (validRef, stRef) => (validRef := false; stRef := GuardUnseen)) (!setfGuardMap);
      ClSym.resetLazyFuns V.symRegistry
    end

  fun ensureSubsysBool (id : int) : bool =
    if id < 0 orelse id >= subsysCount then false
    else if Array.sub (subsysStates, id) <> 0 then false
    else
      case Array.sub (subsysInits, id) of
        NONE => false
      | SOME fnVal =>
          let
            val _ = List.app (fn dep => ignore (ensureSubsysBool dep)) (subsysDeps id)
          in
            if Array.sub (subsysStates, id) <> 0 then false
            else (
              Array.update (subsysStates, id, 1);
              (ignore (C.callVal (fnVal, Vector.fromList [])))
              handle ex => (Array.update (subsysStates, id, 0); raise ex);
              Array.update (subsysStates, id, 2);
              true
            )
          end

  fun ensureSubsys (id : int) : unit =
    ignore (ensureSubsysBool id)

  fun ensureSubsystems (mask : int) : unit =
    let
      val w = Word.fromInt mask
      fun lp i =
        if i >= subsysCount then ()
        else (
          if Word.andb (w, Word.<< (0w1, Word.fromInt i)) <> 0w0 then
            ensureSubsys i
          else ();
          lp (i + 1)
        )
    in
      lp 0
    end

  fun ensureAllSubsystems () : unit =
    let
      fun lp i =
        if i >= subsysCount then ()
        else (ensureSubsys i; lp (i + 1))
    in
      lp 0
    end

  fun pkgIdMatches (pid : int, names : string list) : bool =
    List.exists (fn nm =>
      case ClPackage.findPackage (V.pkgRegistry, nm) of
        SOME p => ClPackage.packageId p = pid
      | NONE => false) names

  fun ensureSubsysForSym (s : ClSym.sym) : bool =
    case ClSym.homePkgId s of
      NONE => false
    | SOME pid =>
        if pid = ClSym.clPkgId then
          case ClSym.name s of
            "MAKE-LOAD-FORM" => ensureSubsysBool subsysClos
          | "MAKE-LOAD-FORM-SAVING-SLOTS" => ensureSubsysBool subsysClos
          | "SIMPLE-CONDITION-FORMAT-CONTROL" => ensureSubsysBool subsysConditions
          | "SIMPLE-CONDITION-FORMAT-ARGUMENTS" => ensureSubsysBool subsysConditions
          | "TYPE-ERROR-DATUM" => ensureSubsysBool subsysConditions
          | "TYPE-ERROR-EXPECTED-TYPE" => ensureSubsysBool subsysConditions
          | "CELL-ERROR-NAME" => ensureSubsysBool subsysConditions
          | "PACKAGE-ERROR-PACKAGE" => ensureSubsysBool subsysConditions
          | "STREAM-ERROR-STREAM" => ensureSubsysBool subsysConditions
          | "FILE-ERROR-PATHNAME" => ensureSubsysBool subsysConditions
          | "ARITHMETIC-ERROR-OPERATION" => ensureSubsysBool subsysConditions
          | "ARITHMETIC-ERROR-OPERANDS" => ensureSubsysBool subsysConditions
          | "PRINT-NOT-READABLE-OBJECT" => ensureSubsysBool subsysConditions
          | "UNBOUND-SLOT-INSTANCE" => ensureSubsysBool subsysConditions
          | _ => false
        else if pid <= ClSym.keywordPkgId then
          false
        else if Array.sub (subsysStates, subsysMop) = 0
             andalso pkgIdMatches (pid, ["RLISP-MOP", "MOP", "CLOSER-MOP", "SB-MOP"]) then
          ensureSubsysBool subsysMop
        else if Array.sub (subsysStates, subsysGray) = 0
             andalso pkgIdMatches (pid, ["RLISP-GRAY", "GRAY-STREAMS", "GRAY", "TRIVIAL-GRAY-STREAMS"]) then
          ensureSubsysBool subsysGray
        else if Array.sub (subsysStates, subsysExtSeq) = 0
             andalso pkgIdMatches (pid, ["RLISP-SEQUENCE", "RLISP-SEQUENCE-IMPL", "SEQUENCE", "TRIVIAL-EXTENSIBLE-SEQUENCES", "ORG.SHIRAKUMO.TRIVIAL-EXTENSIBLE-SEQUENCES"]) then
          ensureSubsysBool subsysExtSeq
        else if Array.sub (subsysStates, subsysClos) = 0
             andalso pkgIdMatches (pid, ["RLISP-CLOS"]) then
          ensureSubsysBool subsysClos
        else if Array.sub (subsysStates, subsysConditions) = 0
             andalso pkgIdMatches (pid, ["RLISP-CONDITIONS"]) then
          ensureSubsysBool subsysConditions
        else false

  val gensymState : ClSym.gensym_state = ClSym.newGensymState ()
  val osEnvOverlay : (string * string option) list ref = ref []
  val runtimeMacroMap : V.cl_val IntMap.map ref = ref IntMap.empty
  val runtimeInlineMap : bool StringMap.map ref = ref StringMap.empty
  val runtimeInlineHook : (string * bool -> unit) option ref = ref NONE
  val runtimeMacroHooks : {hasMacro : ClSym.sym -> bool, undefMacro : ClSym.sym -> unit} option ref = ref NONE
  val streamOrigPathnameTable : V.cl_pathname IntMap.map ref = ref IntMap.empty

  fun registerRuntimeMacro (sym : ClSym.sym, fnVal : V.cl_val) : unit =
    (runtimeMacroMap := IntMap.insert (!runtimeMacroMap, ClSym.id sym, fnVal);
     case !runtimeMacroHooks of
       SOME {undefMacro, ...} => undefMacro sym
     | NONE => ())

  fun unregisterRuntimeMacro (sym : ClSym.sym) : unit =
    (runtimeMacroMap := IntMap.remove (!runtimeMacroMap, ClSym.id sym);
     case !runtimeMacroHooks of
       SOME {undefMacro, ...} => undefMacro sym
     | NONE => ())

  fun lookupRuntimeMacro (sym : ClSym.sym) : V.cl_val option =
    IntMap.find (!runtimeMacroMap, ClSym.id sym)

  fun isSpecialOpSym (s : ClSym.sym) : bool =
    ClSym.homePkgId s = SOME ClSym.clPkgId andalso
    (case ClSym.name s of
       "BLOCK" => true | "CATCH" => true | "EVAL-WHEN" => true | "FLET" => true
     | "FUNCTION" => true | "GO" => true | "IF" => true | "LABELS" => true
     | "LET" => true | "LET*" => true | "LOAD-TIME-VALUE" => true | "LOCALLY" => true
     | "MACROLET" => true | "MULTIPLE-VALUE-CALL" => true | "MULTIPLE-VALUE-PROG1" => true
     | "PROGN" => true | "PROGV" => true | "QUOTE" => true | "RETURN-FROM" => true
     | "SETQ" => true | "SYMBOL-MACROLET" => true | "TAGBODY" => true | "THE" => true
     | "THROW" => true | "UNWIND-PROTECT" => true
     | _ => false)

  fun isCoreBuiltinMacroSym (s : ClSym.sym) : bool =
    ClSym.homePkgId s = SOME ClSym.clPkgId andalso
    (case ClSym.name s of
       "COND" => true | "AND" => true | "OR" => true | "PROG1" => true | "PROG2" => true
     | "LAMBDA" => true | "DEFUN" => true | "DEFMACRO" => true
     | "DEFINE-SYMBOL-MACRO" => true | "DEFINE-COMPILER-MACRO" => true
     | "DECLAIM" => true | "DEFVAR" => true | "DEFPARAMETER" => true | "DEFCONSTANT" => true
     | "IN-PACKAGE" => true | "DEFPACKAGE" => true | "PSETQ" => true
     | _ => false)

  fun hasAnyMacro (sym : ClSym.sym) : bool =
    Option.isSome (IntMap.find (!runtimeMacroMap, ClSym.id sym))
    orelse isCoreBuiltinMacroSym sym
    orelse (case !runtimeMacroHooks of
              SOME {hasMacro, ...} => hasMacro sym
            | NONE => false)

  fun registerRuntimeInline (fnKey : string, isInline : bool) : unit =
    (runtimeInlineMap := StringMap.insert (!runtimeInlineMap, fnKey, isInline);
     case !runtimeInlineHook of
       SOME f => f (fnKey, isInline)
     | NONE => ())

  fun lookupRuntimeInline (fnKey : string) : bool option =
    StringMap.find (!runtimeInlineMap, fnKey)

  fun setRuntimeInlineHook (h : (string * bool -> unit) option) : unit =
    runtimeInlineHook := h

  fun setRuntimeMacroHooks (h : {hasMacro : ClSym.sym -> bool, undefMacro : ClSym.sym -> unit} option) : unit =
    runtimeMacroHooks := h

  fun symPkgNameForKey (s : ClSym.sym) : string option =
    if ClSym.isNil s orelse ClSym.isT s then SOME "COMMON-LISP"
    else
      case ClSym.homePkgId s of
        NONE => NONE
      | SOME pid =>
          if pid = ClSym.clPkgId then SOME "COMMON-LISP"
          else if pid = ClSym.clUserPkgId then SOME "COMMON-LISP-USER"
          else if pid = ClSym.keywordPkgId then SOME "KEYWORD"
          else
            case List.find (fn p => ClPackage.packageId p = pid) (ClPackage.listAllPackages V.pkgRegistry) of
              SOME p => ClPackage.packageName p
            | NONE => NONE

  fun funNameKeyOfVal (v : V.cl_val) : string option =
    let
      fun keyOf (prefix : string, s : ClSym.sym) : string =
        prefix ^ (case symPkgNameForKey s of NONE => "\001" | SOME p => p ^ "\000") ^ ClSym.name s
    in
      case V.resolveSym v of
        SOME s => SOME (keyOf ("F:", s))
      | NONE =>
          case V.listToSml v of
            SOME [h, t] =>
              (case (V.resolveSym h, V.resolveSym t) of
                 (SOME hs, SOME ts) =>
                   if ClSym.homePkgId hs = SOME ClSym.clPkgId andalso ClSym.name hs = "SETF" then
                     SOME (keyOf ("S:", ts))
                   else NONE
               | _ => NONE)
          | _ => NONE
    end

  fun osOverlayLookup (key : string) : string option option =
    case List.find (fn (k, _) => k = key) (!osEnvOverlay) of
      SOME (_, vOpt) => SOME vOpt
    | NONE => NONE

  fun osGetenv (key : string) : string option =
    case osOverlayLookup key of
      SOME vOpt => vOpt
    | NONE => OS.Process.getEnv key

  fun osSetenv (key : string, valStr : string, overwrite : bool) : string =
    case osGetenv key of
      SOME existing =>
        if overwrite then
          (osEnvOverlay := (key, SOME valStr) :: List.filter (fn (k, _) => k <> key) (!osEnvOverlay);
           valStr)
        else existing
    | NONE =>
        (osEnvOverlay := (key, SOME valStr) :: List.filter (fn (k, _) => k <> key) (!osEnvOverlay);
         valStr)

  fun osUnsetenv (key : string) : bool =
    let
      val had = Option.isSome (osGetenv key)
    in
      osEnvOverlay := (key, NONE) :: List.filter (fn (k, _) => k <> key) (!osEnvOverlay);
      had
    end

  fun osEffectiveEnviron () : string list =
    let
      val base = Posix.ProcEnv.environ ()
      fun entryKey s =
        let
          val n = String.size s
          fun lp i =
            if i >= n then s
            else if String.sub (s, i) = #"=" then String.substring (s, 0, i)
            else lp (i + 1)
        in
          lp 0
        end
      val baseFiltered = List.filter (fn e => not (Option.isSome (osOverlayLookup (entryKey e)))) base
      val added =
        List.mapPartial (fn (k, SOME v) => SOME (k ^ "=" ^ v) | (_, NONE) => NONE) (!osEnvOverlay)
    in
      baseFiltered @ added
    end

  fun decodeExitStatus (st : Posix.Process.exit_status) : int =
    case st of
      Posix.Process.W_EXITED => 0
    | Posix.Process.W_EXITSTATUS w => Word8.toInt w
    | Posix.Process.W_SIGNALED s => 128 + SysWord.toInt (Posix.Signal.toWord s)
    | Posix.Process.W_STOPPED s => 128 + SysWord.toInt (Posix.Signal.toWord s)

  fun parseTypeSpec (spec : string) : V.cl_val =
    let
      val n = String.size spec
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun skipWs i = if i < n andalso isWs (String.sub (spec, i)) then skipWs (i + 1) else i
      fun atomVal tok =
        if tok = "NIL" then V.Nil
        else if tok = "T" then V.tVal
        else if String.size tok > 1 andalso String.sub (tok, 0) = #":" then
          V.internKw (String.extract (tok, 1, NONE))
        else
          case Int.fromString (String.map (fn #"-" => #"~" | c => c) tok) of
            SOME k => V.Fixnum k
          | NONE =>
              if CharVector.exists (fn c => c = #".") tok then
                (case Real.fromString (String.map (fn #"-" => #"~" | c => c) tok) of
                   SOME r => V.SFloat (V.realToSingle r)
                 | NONE => V.internCl tok)
              else V.internCl tok
      fun readOne i0 =
        let val i = skipWs i0 in
          if i >= n then (V.Nil, i)
          else if String.sub (spec, i) = #"(" then
            let
              fun readList (j0, acc) =
                let val j = skipWs j0 in
                  if j >= n then (V.smlToList (List.rev acc), j)
                  else if String.sub (spec, j) = #")" then (V.smlToList (List.rev acc), j + 1)
                  else
                    let val (el, j') = readOne j in
                      readList (j', el :: acc)
                    end
                end
            in
              readList (i + 1, [])
            end
          else
            let
              fun scanTok j =
                if j >= n then j
                else
                  let val c = String.sub (spec, j) in
                    if isWs c orelse c = #"(" orelse c = #")" then j
                    else scanTok (j + 1)
                  end
              val j = scanTok i
            in
              (atomVal (String.substring (spec, i, j - i)), j)
            end
        end
    in
      if n > 0 andalso String.sub (spec, 0) = #"(" then #1 (readOne 0)
      else atomVal spec
    end

  fun sigType (msg : string, datum : V.cl_val, expType : string) : 'a =
    C.error (C.makeSimpleCondition ("TYPE-ERROR", msg, [("DATUM", datum), ("EXPECTED-TYPE", parseTypeSpec expType)]))

  fun sigFile (msg : string, path : string) : 'a =
    C.error (C.makeSimpleCondition ("FILE-ERROR", msg, [("PATHNAME", V.makeString path)]))

  fun sigPkg (msg : string, pkgVal : V.cl_val) : 'a =
    C.error (C.makeSimpleCondition ("PACKAGE-ERROR", msg, [("PACKAGE", pkgVal)]))

  fun sigProg (msg : string) : 'a =
    C.error (C.makeSimpleCondition ("PROGRAM-ERROR", msg, []))

  fun sigCtrl (msg : string) : 'a =
    C.error (C.makeSimpleCondition ("CONTROL-ERROR", msg, []))

  fun sigUndefFun (nameVal : V.cl_val) : 'a =
    C.error (C.makeSimpleCondition ("UNDEFINED-FUNCTION", "Undefined function", [("NAME", nameVal)]))

  fun sigUnboundVar (symVal : V.cl_val) : 'a =
    C.error (C.makeSimpleCondition ("UNBOUND-VARIABLE", "Unbound variable", [("NAME", symVal)]))

  fun numErrToCondition (opName : string, err : N.num_err, msg : string) : 'a =
    case err of
      N.ErrTypeOf (datum, expType) => sigType (msg, datum, expType)
    | N.ErrType =>
        C.error (C.makeSimpleCondition ("TYPE-ERROR", msg, [("DATUM", V.Nil), ("EXPECTED-TYPE", V.internCl "NUMBER")]))
    | N.ErrProgram => sigProg msg
    | _ =>
        let
          val condName =
            case err of
              N.ErrDivZero => "DIVISION-BY-ZERO"
            | N.ErrDomain => "ARITHMETIC-ERROR"
            | N.ErrOverflow => "FLOATING-POINT-OVERFLOW"
            | _ => "ARITHMETIC-ERROR"
        in
          C.error (C.makeSimpleCondition (condName, msg, [("OPERATION", V.internCl opName)]))
        end

  fun checkNum (opName : string, res : 'a N.num_res) : 'a =
    case res of
      N.NumOk v => v
    | N.NumErr (e, msg) => numErrToCondition (opName, e, msg)

  fun needSymCell (who : string, v : V.cl_val) : V.cl_val ClSym.cell =
    case V.resolveSym v of
      SOME s => ClSym.cellOf (V.symRegistry, s)
    | NONE => sigType (who ^ ": expected symbol", v, "SYMBOL")

  fun isStructInstanceArr (V.ClArray r : V.cl_array) : bool =
    #elemType r = V.ElemT andalso !(#dims r) = [3] andalso not (Option.isSome (!(#fillPtr r)))
    andalso not (Option.isSome (!(#displacedTo r))) andalso
    (case !(#data r) of
       V.DataT arr =>
         Array.length arr = 3 andalso
         (case Array.sub (arr, 0) of
            V.Sym c => ClSym.name (ClSym.cellSym c) = "%__RLISP-STRUCT-INSTANCE__"
          | _ => false)
     | _ => false)

  fun needArray (who : string, v : V.cl_val) : V.cl_array =
    case v of
      V.Arr a =>
        if isStructInstanceArr a then sigType (who ^ ": expected array", v, "ARRAY")
        else a
    | _ => sigType (who ^ ": expected array", v, "ARRAY")

  fun dispatchExtSeq (opName : string, arg : V.cl_val, fallbackMsg : string) : V.cl_val =
    let
      val cell = ClSym.cellOf (V.symRegistry, #1 (ClPackage.intern (V.pkgRegistry, "*%SEQUENCE-DISPATCH-HOOK*", ClPackage.clPackage V.pkgRegistry)))
    in
      case Sp.getSpecialVal cell of
        SOME hookVal =>
          if V.isTruthy hookVal then
            C.callFun2 (C.toFun hookVal, V.internCl opName, V.smlToList [arg])
          else sigType (fallbackMsg, arg, "SEQUENCE")
      | NONE => sigType (fallbackMsg, arg, "SEQUENCE")
    end

  fun needStr (who : string, v : V.cl_val) : string =
    case v of
      V.Arr a =>
        if A.isString a then A.stringToUtf8 a
        else sigType (who ^ ": expected string", v, "STRING")
    | _ => sigType (who ^ ": expected string", v, "STRING")

  fun pathnameOfDesignator (who : string, v : V.cl_val) : V.cl_pathname =
    case v of
      V.Pathname p => p
    | V.Arr a =>
        if A.isString a then Pn.parseNamestring (A.stringToUtf8 a)
        else sigType (who ^ ": expected pathname designator", v, "(OR PATHNAME STRING FILE-STREAM)")
    | V.Stream s =>
        let
          fun pathOf (V.ClStream sr) =
            case IntMap.find (!streamOrigPathnameTable, #id sr) of
              SOME origPn => origPn
            | NONE =>
                (case #backing sr of
                   V.StreamTextFileIn {path, ...} => Pn.parseNamestring path
                 | V.StreamTextFileOut {path, ...} => Pn.parseNamestring path
                 | V.StreamBinFileIn {path, ...} => Pn.parseNamestring path
                 | V.StreamBinFileOut {path, ...} => Pn.parseNamestring path
                 | V.StreamSynonym cell =>
                     (case Sp.getSpecialVal cell of
                        SOME (V.Stream inner) => pathOf inner
                      | _ => sigType (who ^ ": synonym stream target is not a stream", v, "(OR PATHNAME STRING FILE-STREAM)"))
                 | _ => sigType (who ^ ": stream is not associated with a pathname", v, "(OR PATHNAME STRING FILE-STREAM)"))
        in
          pathOf s
        end
    | _ => sigType (who ^ ": expected pathname designator", v, "(OR PATHNAME STRING FILE-STREAM)")

  fun kwNameOf (who : string, v : V.cl_val) : string =
    case V.resolveSym v of
      SOME s => ClSym.name s
    | NONE => sigType (who ^ ": expected keyword symbol", v, "SYMBOL")

  fun parseCaseArg (who : string, v : V.cl_val) : Pn.path_case =
    case kwNameOf (who, v) of
      "LOCAL" => Pn.CaseLocal
    | "COMMON" => Pn.CaseCommon
    | _ => sigType (who ^ ": :CASE must be :LOCAL or :COMMON", v, "(MEMBER :LOCAL :COMMON)")

  fun pathCompToVal (c : V.path_comp) : V.cl_val =
    case c of
      V.PathNil => V.Nil
    | V.PathUnspec => V.internKw "UNSPECIFIC"
    | V.PathWild => V.internKw "WILD"
    | V.PathExact s => V.makeString s
    | V.PathWildStr {prefix, suffix} => V.makeString (prefix ^ "*" ^ suffix)

  fun valToPathComp (who : string, v : V.cl_val) : V.path_comp =
    case v of
      V.Nil => V.PathNil
    | V.Sym _ =>
        (case kwNameOf (who, v) of
           "UNSPECIFIC" => V.PathUnspec
         | "WILD" => V.PathWild
         | _ => sigType (who ^ ": invalid component symbol", v, "(OR STRING (MEMBER NIL :WILD :UNSPECIFIC))"))
    | V.Arr a =>
        if A.isString a then
          let val s = A.stringToUtf8 a in
            if s = "*" then V.PathWild
            else
              let
                val n = String.size s
                fun findStar i =
                  if i >= n then NONE
                  else if String.sub (s, i) = #"*" then SOME i
                  else findStar (i + 1)
              in
                case findStar 0 of
                  NONE => V.PathExact s
                | SOME idx =>
                    V.PathWildStr {
                      prefix = String.substring (s, 0, idx),
                      suffix = String.substring (s, idx + 1, n - idx - 1)
                    }
              end
          end
        else sigType (who ^ ": expected string component", v, "STRING")
    | _ => sigType (who ^ ": expected pathname component", v, "(OR STRING (MEMBER NIL :WILD :UNSPECIFIC))")

  fun dirItemToVal (it : V.path_dir_item) : V.cl_val =
    case it of
      V.DirLit s => V.makeString s
    | V.DirWild => V.internKw "WILD"
    | V.DirWildInferiors => V.internKw "WILD-INFERIORS"
    | V.DirUp => V.internKw "UP"
    | V.DirBack => V.internKw "BACK"

  fun pathDirToVal (d : V.path_dir) : V.cl_val =
    case d of
      V.DirUnspec => V.Nil
    | V.DirAbs items => V.smlToList (V.internKw "ABSOLUTE" :: List.map dirItemToVal items)
    | V.DirRel items => V.smlToList (V.internKw "RELATIVE" :: List.map dirItemToVal items)

  fun valToPathDir (who : string, v : V.cl_val) : V.path_dir =
    case v of
      V.Nil => V.DirUnspec
    | V.Sym _ =>
        (case kwNameOf (who, v) of
           "UNSPECIFIC" => V.DirUnspec
         | "WILD" => V.DirAbs [V.DirWildInferiors]
         | _ => sigType (who ^ ": invalid :DIRECTORY symbol", v, "(OR LIST STRING (MEMBER NIL :WILD :UNSPECIFIC))"))
    | V.Arr a =>
        if A.isString a then V.DirAbs [V.DirLit (A.stringToUtf8 a)]
        else sigType (who ^ ": invalid :DIRECTORY", v, "(OR LIST STRING (MEMBER NIL :WILD :UNSPECIFIC))")
    | V.Cons _ =>
        let
          val items =
            case V.listToSml v of
              SOME xs => xs
            | NONE => sigType (who ^ ": expected proper list", v, "LIST")
          fun mapItem x =
            case x of
              V.Arr a =>
                if A.isString a then
                  let val s = A.stringToUtf8 a in
                    if s = "*" then V.DirWild
                    else if s = "**" then V.DirWildInferiors
                    else V.DirLit s
                  end
                else sigType (who ^ ": invalid directory item", x, "(OR STRING KEYWORD)")
            | V.Sym _ =>
                (case kwNameOf (who, x) of
                   "WILD" => V.DirWild
                 | "WILD-INFERIORS" => V.DirWildInferiors
                 | "UP" => V.DirUp
                 | "BACK" => V.DirBack
                 | _ => sigType (who ^ ": invalid directory keyword", x, "(MEMBER :WILD :WILD-INFERIORS :UP :BACK)"))
            | _ => sigType (who ^ ": invalid directory item", x, "(OR STRING KEYWORD)")
        in
          case items of
            [] => V.DirUnspec
          | hd :: tl =>
              (case kwNameOf (who, hd) of
                 "ABSOLUTE" => V.DirAbs (List.map mapItem tl)
               | "RELATIVE" => V.DirRel (List.map mapItem tl)
               | _ => sigType (who ^ ": directory list must start with :ABSOLUTE or :RELATIVE", v, "LIST"))
        end
    | _ => sigType (who ^ ": invalid :DIRECTORY", v, "(OR LIST STRING (MEMBER NIL :WILD :UNSPECIFIC))")

  fun pathVerToVal (ver : V.path_version) : V.cl_val =
    case ver of
      V.VerNil => V.Nil
    | V.VerUnspec => V.internKw "UNSPECIFIC"
    | V.VerNewest => V.internKw "NEWEST"
    | V.VerWild => V.internKw "WILD"
    | V.VerInt n => V.Fixnum n

  fun valToPathVer (who : string, v : V.cl_val) : V.path_version =
    case v of
      V.Nil => V.VerNil
    | V.Sym _ =>
        (case kwNameOf (who, v) of
           "UNSPECIFIC" => V.VerUnspec
         | "NEWEST" => V.VerNewest
         | "WILD" => V.VerWild
         | _ => sigType (who ^ ": invalid :VERSION symbol", v, "(OR (INTEGER 1) (MEMBER NIL :NEWEST :WILD :UNSPECIFIC))"))
    | _ =>
        case V.valToIntInf v of
          SOME z =>
            if IntInf.> (z, IntInf.fromInt 0) then
              V.VerInt (IntInf.toInt z handle Overflow => sigType (who ^ ": version too large", v, "FIXNUM"))
            else sigType (who ^ ": :VERSION must be positive", v, "(INTEGER 1)")
        | NONE => sigType (who ^ ": invalid :VERSION", v, "(OR (INTEGER 1) (MEMBER NIL :NEWEST :WILD :UNSPECIFIC))")

  fun parseKwPairs (who : string, xs : V.cl_val list) : (string * V.cl_val) list =
    case xs of
      [] => []
    | [k] => sigProg (who ^ ": odd number of keyword arguments after " ^ kwNameOf (who, k))
    | k :: v :: rest => (kwNameOf (who, k), v) :: parseKwPairs (who, rest)

  fun findKw (kws : (string * V.cl_val) list, name : string) : V.cl_val option =
    Option.map #2 (List.find (fn (k, _) => k = name) kws)

  fun logicalHostNameOf (who : string, v : V.cl_val) : string =
    case v of
      V.Pathname (V.ClPathname r) =>
        (case #host r of
           SOME h => h
         | NONE => sigType (who ^ ": pathname has no host", v, "LOGICAL-PATHNAME"))
    | V.Arr a =>
        if A.isString a then A.stringToUtf8 a
        else sigType (who ^ ": expected logical host string", v, "STRING")
    | _ => sigType (who ^ ": expected logical host", v, "(OR STRING LOGICAL-PATHNAME)")

  fun needIntInf (who : string, v : V.cl_val) : IntInf.int =
    case V.valToIntInf v of
      SOME z => z
    | NONE => sigType (who ^ ": expected integer", v, "INTEGER")

  fun needInt (who : string, v : V.cl_val) : int =
    case V.valToIntInf v of
      SOME z => (IntInf.toInt z handle Overflow => sigType (who ^ ": fixnum out of range", v, "FIXNUM"))
    | NONE => sigType (who ^ ": expected integer", v, "INTEGER")

  fun needChar (who : string, v : V.cl_val) : int =
    case v of
      V.Char c => c
    | _ => sigType (who ^ ": expected character", v, "CHARACTER")

  fun needStreamOut (opt : V.cl_val option) : V.cl_stream =
    case opt of
      NONE => Strm.currentStandardOutput ()
    | SOME V.Nil => Strm.currentStandardOutput ()
    | SOME (V.Stream s) => s
    | SOME v =>
        if V.isTruthy v andalso (case V.resolveSym v of SOME s => ClSym.isT s | NONE => false) then
          Strm.currentTerminalIo ()
        else sigType ("expected output stream", v, "STREAM")

  fun needStreamIn (opt : V.cl_val option) : V.cl_stream =
    case opt of
      NONE => Strm.currentStandardInput ()
    | SOME V.Nil => Strm.currentStandardInput ()
    | SOME (V.Stream s) => s
    | SOME v =>
        if V.isTruthy v andalso (case V.resolveSym v of SOME s => ClSym.isT s | NONE => false) then
          Strm.currentTerminalIo ()
        else sigType ("expected input stream", v, "STREAM")

  fun needStreamVal (who : string, v : V.cl_val) : V.cl_stream =
    case v of
      V.Stream s => s
    | _ => sigType (who ^ ": expected stream", v, "STREAM")

  fun sigEof (strm : V.cl_stream, msg : string) : 'a =
    C.error (C.makeSimpleCondition ("END-OF-FILE", msg, [("STREAM", V.Stream strm)]))

  fun isCharElementType (v : V.cl_val) : bool =
    case V.resolveSym v of
      SOME sym =>
        let val nm = ClSym.name sym in
          nm = "CHARACTER" orelse nm = "BASE-CHAR" orelse nm = "STANDARD-CHAR"
        end
    | NONE => false

  local
    fun clCell nm =
      let val (s, _) = ClPackage.intern (V.pkgRegistry, nm, ClPackage.clPackage V.pkgRegistry) in
        ClSym.cellOf (V.symRegistry, s)
      end
    val printEscapeCell = clCell "*PRINT-ESCAPE*"
    val printReadablyCell = clCell "*PRINT-READABLY*"
    val printBaseCell = clCell "*PRINT-BASE*"
    val printRadixCell = clCell "*PRINT-RADIX*"
    val printCaseCell = clCell "*PRINT-CASE*"
    val printLevelCell = clCell "*PRINT-LEVEL*"
    val printLengthCell = clCell "*PRINT-LENGTH*"
    val printArrayCell = clCell "*PRINT-ARRAY*"
    val printGensymCell = clCell "*PRINT-GENSYM*"
    val readBaseCell = clCell "*READ-BASE*"
    val pkgCell = clCell "*PACKAGE*"
    val readtableCell = clCell "*READTABLE*"

    fun boolSpec (cell, def) =
      case Sp.getSpecialVal cell of
        SOME v => V.isTruthy v
      | NONE => def

    fun optIntSpec cell =
      case Sp.getSpecialVal cell of
        NONE => NONE
      | SOME V.Nil => NONE
      | SOME (V.Fixnum n) => SOME n
      | SOME (V.Bignum z) => SOME (IntInf.toInt z handle Overflow => 1000000)
      | SOME _ => NONE

    fun baseSpec (cell, def) =
      case Sp.getSpecialVal cell of
        SOME (V.Fixnum n) => n
      | SOME (V.Bignum z) => (IntInf.toInt z handle Overflow => def)
      | _ => def
  in
    fun readPrintOpts (escapeOpt : bool option) =
      let
        val esc = case escapeOpt of SOME b => b | NONE => boolSpec (printEscapeCell, true)
        val rdb = case escapeOpt of SOME false => false | _ => boolSpec (printReadablyCell, false)
        val rtUpcaseP =
          case Sp.getSpecialVal readtableCell of
            SOME (V.Readtable (V.ClReadtable {caseMode, ...})) => !caseMode = 0
          | _ => true
        val caseNm =
          if not rtUpcaseP then "OTHER"
          else
            case Sp.getSpecialVal printCaseCell of
              SOME v => (case V.resolveSym v of SOME s => ClSym.name s | NONE => "OTHER")
            | NONE => "UPCASE"
        val curPkg =
          case Sp.getSpecialVal pkgCell of
            SOME (V.Pkg p) => SOME p
          | _ => SOME (ClPackage.clUserPackage V.pkgRegistry)
      in
        {
          escape = esc,
          readably = rdb,
          base = baseSpec (printBaseCell, 10),
          radix = boolSpec (printRadixCell, false),
          caseMode = caseNm,
          level = optIntSpec printLevelCell,
          length = optIntSpec printLengthCell,
          array = boolSpec (printArrayCell, true),
          gensym = boolSpec (printGensymCell, true),
          defaultFloat = "SINGLE-FLOAT",
          readBase = baseSpec (readBaseCell, 10),
          curPkg = curPkg
        }
      end
  end

  fun resolveNativeOutOpt (sv : V.cl_val) : V.cl_stream option =
    case sv of
      V.Stream s =>
        if Strm.openStreamP s andalso Strm.outputStreamP s then SOME s else NONE
    | V.Nil =>
        let val s = Strm.currentStandardOutput () in
          if Strm.openStreamP s andalso Strm.outputStreamP s then SOME s else NONE
        end
    | _ =>
        (case V.resolveSym sv of
           SOME sym =>
             if ClSym.isT sym then
               let val s = Strm.currentTerminalIo () in
                 if Strm.openStreamP s andalso Strm.outputStreamP s then SOME s else NONE
               end
             else NONE
         | NONE => NONE)

  fun formatIntPadded (v : V.cl_val, base : int, mincol : int, padCp : int) : string option =
    if base < 2 orelse base > 36 orelse padCp < 0 orelse padCp >= 128 then NONE
    else
      let
        fun digitCh d = if d < 10 then Char.chr (48 + d) else Char.chr (55 + d)
        val rawOpt =
          case v of
            V.Fixnum n =>
              let
                fun lpPos (q, acc) =
                  let val d = digitCh (q mod base)
                      val q' = q div base
                  in
                    if q' = 0 then String.implode (d :: acc)
                    else lpPos (q', d :: acc)
                  end
                fun lpNeg (q, acc) =
                  let val d = digitCh (~(Int.rem (q, base)))
                      val q' = Int.quot (q, base)
                  in
                    if q' = 0 then String.implode (#"-" :: d :: acc)
                    else lpNeg (q', d :: acc)
                  end
              in
                if n = 0 then SOME "0"
                else if n > 0 then SOME (lpPos (n, []))
                else SOME (lpNeg (n, []))
              end
          | V.Bignum z =>
              let
                val zero = IntInf.fromInt 0
                val b = IntInf.fromInt base
                fun lp (q, acc) =
                  let
                    val (q', rem) = IntInf.quotRem (q, b)
                    val d = digitCh (IntInf.toInt (IntInf.abs rem))
                  in
                    if q' = zero then d :: acc
                    else lp (q', d :: acc)
                  end
                fun lp0 q =
                  let
                    val (q', rem) = IntInf.quotRem (q, b)
                    val d = digitCh (IntInf.toInt (IntInf.abs rem))
                  in
                    if q' = zero then [d] else lp (q', [d])
                  end
              in
                if z = zero then SOME "0"
                else if IntInf.< (z, zero) then SOME (String.implode (#"-" :: lp0 z))
                else SOME (String.implode (lp0 z))
              end
          | _ => NONE
      in
        case rawOpt of
          NONE => NONE
        | SOME s =>
            let val slen = String.size s in
              if mincol <= slen then SOME s
              else
                let
                  val padN = mincol - slen
                  val padCh = Char.chr padCp
                  val pad = CharVector.tabulate (padN, fn _ => padCh)
                in
                  SOME (pad ^ s)
                end
            end
      end

  fun extractSubstrBounds (who : string, a : V.cl_array, startVal : V.cl_val, endVal : V.cl_val) : string =
    case (startVal, endVal) of
      (V.Fixnum 0, V.Nil) => A.stringToUtf8 a
    | _ =>
        let
          val len = A.length a
          val st = needInt (who, startVal)
          val en = case endVal of V.Nil => len | _ => needInt (who, endVal)
        in
          if st < 0 orelse en < st orelse en > len then
            sigProg (who ^ ": invalid :start/:end bounds")
          else
            let
              val cps = List.tabulate (en - st, fn i =>
                case A.rowMajorAref (a, st + i) of V.Char cp => cp | _ => 0)
            in
              String.concat (List.map Utf8.encode cps)
            end
        end

  fun primReadSequence (seq : V.cl_val, strm : V.cl_stream, startVal : V.cl_val, endVal : V.cl_val) : V.cl_val =
    let
      val st = needInt ("read-sequence", startVal)
      val charP = isCharElementType (Strm.streamElementType strm)
      fun readElem () : V.cl_val option =
        if charP then Option.map V.Char (Strm.readChar strm)
        else Option.map V.intInfToVal (Strm.readByteInt strm)
    in
      case seq of
        V.Arr a =>
          if isStructInstanceArr a orelse A.rank a <> 1 then sigType ("read-sequence: expected 1D sequence", seq, "SEQUENCE")
          else
            let
              val len = A.length a
              val en = case endVal of V.Nil => len | _ => needInt ("read-sequence", endVal)
              val () =
                if st < 0 orelse st > len then sigType ("read-sequence: invalid :start bound", startVal, "(INTEGER 0 " ^ Int.toString len ^ ")")
                else if en < st orelse en > len then sigType ("read-sequence: invalid :end bound", endVal, "(INTEGER " ^ Int.toString st ^ " " ^ Int.toString len ^ ")")
                else ()
              fun loop i =
                if i >= en then i
                else
                  case readElem () of
                    NONE => i
                  | SOME v => (A.rowMajorAset (a, i, v); loop (i + 1))
            in
              V.Fixnum (loop st)
            end
      | V.Nil =>
          let
            val en = case endVal of V.Nil => 0 | _ => needInt ("read-sequence", endVal)
          in
            if st < 0 orelse st > 0 then sigType ("read-sequence: invalid :start bound", startVal, "(INTEGER 0 0)")
            else if en < st orelse en > 0 then sigType ("read-sequence: invalid :end bound", endVal, "(INTEGER 0 0)")
            else V.Fixnum st
          end
      | V.Cons _ =>
          let
            val cells =
              let
                fun gather (cur, acc) =
                  case cur of
                    V.Nil => List.rev acc
                  | V.Cons (ca, cd) => gather (!cd, ca :: acc)
                  | bad => sigType ("read-sequence: improper list", bad, "LIST")
              in
                gather (seq, [])
              end
            val len = List.length cells
            val en = case endVal of V.Nil => len | _ => needInt ("read-sequence", endVal)
            val () =
              if st < 0 orelse st > len then sigType ("read-sequence: invalid :start bound", startVal, "(INTEGER 0 " ^ Int.toString len ^ ")")
              else if en < st orelse en > len then sigType ("read-sequence: invalid :end bound", endVal, "(INTEGER " ^ Int.toString st ^ " " ^ Int.toString len ^ ")")
              else ()
            fun drop (0, xs) = xs
              | drop (k, _ :: xs) = drop (k - 1, xs)
              | drop (_, []) = []
            fun loop (i, []) = i
              | loop (i, cell :: rest) =
                  if i >= en then i
                  else
                    case readElem () of
                      NONE => i
                    | SOME v => (cell := v; loop (i + 1, rest))
          in
            V.Fixnum (loop (st, drop (st, cells)))
          end
      | _ => sigType ("read-sequence: expected sequence", seq, "SEQUENCE")
    end

  fun primWriteSequence (seq : V.cl_val, strm : V.cl_stream, startVal : V.cl_val, endVal : V.cl_val) : V.cl_val =
    let
      val st = needInt ("write-sequence", startVal)
      val charP = isCharElementType (Strm.streamElementType strm)
      fun writeElem (v : V.cl_val) : unit =
        if charP then
          case v of
            V.Char cp => Strm.writeChar (cp, strm)
          | _ => sigType ("write-sequence: expected character element for character stream", v, "CHARACTER")
        else
          case v of
            V.Fixnum n => Strm.writeByteInt (IntInf.fromInt n, strm)
          | V.Bignum z => Strm.writeByteInt (z, strm)
          | _ => sigType ("write-sequence: expected integer element for binary stream", v, "INTEGER")
    in
      (case seq of
         V.Arr a =>
           if isStructInstanceArr a orelse A.rank a <> 1 then sigType ("write-sequence: expected 1D sequence", seq, "SEQUENCE")
           else if A.isString a andalso charP then
             Strm.writeString (extractSubstrBounds ("write-sequence", a, startVal, endVal), strm)
           else
             let
               val len = A.length a
               val en = case endVal of V.Nil => len | _ => needInt ("write-sequence", endVal)
               val () =
                 if st < 0 orelse st > len then sigType ("write-sequence: invalid :start bound", startVal, "(INTEGER 0 " ^ Int.toString len ^ ")")
                 else if en < st orelse en > len then sigType ("write-sequence: invalid :end bound", endVal, "(INTEGER " ^ Int.toString st ^ " " ^ Int.toString len ^ ")")
                 else ()
               fun loop i = if i >= en then () else (writeElem (A.rowMajorAref (a, i)); loop (i + 1))
             in
               loop st
             end
       | V.Nil =>
           let val en = case endVal of V.Nil => 0 | _ => needInt ("write-sequence", endVal) in
             if st < 0 orelse st > 0 then sigType ("write-sequence: invalid :start bound", startVal, "(INTEGER 0 0)")
             else if en < st orelse en > 0 then sigType ("write-sequence: invalid :end bound", endVal, "(INTEGER 0 0)")
             else ()
           end
       | V.Cons _ =>
           let
             fun gather (V.Nil, acc) = List.rev acc
               | gather (V.Cons (ca, cd), acc) = gather (!cd, !ca :: acc)
               | gather (bad, _) = sigType ("write-sequence: improper list", bad, "LIST")
             val xs = gather (seq, [])
             val len = List.length xs
             val en = case endVal of V.Nil => len | _ => needInt ("write-sequence", endVal)
             val () =
               if st < 0 orelse st > len then sigType ("write-sequence: invalid :start bound", startVal, "(INTEGER 0 " ^ Int.toString len ^ ")")
               else if en < st orelse en > len then sigType ("write-sequence: invalid :end bound", endVal, "(INTEGER " ^ Int.toString st ^ " " ^ Int.toString len ^ ")")
               else ()
             fun loop (_, []) = ()
               | loop (i, x :: rest) =
                   if i >= en then ()
                   else (if i >= st then writeElem x else (); loop (i + 1, rest))
           in
             loop (0, xs)
           end
       | _ => sigType ("write-sequence: expected sequence", seq, "SEQUENCE"));
      seq
    end

  fun improperTail (V.Cons (_, cd)) = improperTail (!cd)
    | improperTail v = v

  fun needList (who : string, v : V.cl_val) : V.cl_val list =
    case V.listToSml v of
      SOME xs => xs
    | NONE => sigType (who ^ ": expected proper list", improperTail v, "LIST")

  fun gatherApplyArgs (who : string, args : V.cl_val list) : V.cl_val vector =
    let
      fun loop [last] = needList (who, last)
        | loop (x :: xs) = x :: loop xs
        | loop [] = []
    in
      Vector.fromList (loop args)
    end

  fun parseHandlerPairs (V.Nil, acc) = List.rev acc
    | parseHandlerPairs (V.Cons (ca, cd), acc) =
        (case !ca of
           V.Cons (tyCell, fnCell) =>
             let
               val fnVal =
                 case !fnCell of
                   V.Cons (f, _) => !f
                 | f => f
               val entry : C.handler_entry = {
                 condType = !tyCell,
                 handler = C.toFun fnVal
               }
             in
               parseHandlerPairs (!cd, entry :: acc)
             end
         | v => sigType ("$handler-bind: expected handler pair", v, "CONS"))
    | parseHandlerPairs (v, _) = sigType ("$handler-bind: expected handler list", v, "LIST")

  fun parseRestartSpecs (V.Nil, acc) : V.cl_restart list = List.rev acc
    | parseRestartSpecs (V.Cons (ca, cd), acc) =
        (case needList ("$restart-bind", !ca) of
           nmVal :: fnVal :: opts =>
             let
               val nmSym =
                 case V.resolveSym nmVal of
                   SOME s => s
                 | NONE => sigType ("$restart-bind: restart name must be symbol", nmVal, "SYMBOL")
               fun optFun NONE = NONE
                 | optFun (SOME V.Nil) = NONE
                 | optFun (SOME v) = SOME (C.toFun v)
               val (interOpt, repOpt, testOpt) =
                 case opts of
                   [] => (NONE, NONE, NONE)
                 | [i] => (optFun (SOME i), NONE, NONE)
                 | [i, r] => (optFun (SOME i), optFun (SOME r), NONE)
                 | i :: r :: t :: _ => (optFun (SOME i), optFun (SOME r), optFun (SOME t))
               val rf = V.ClRestart {
                 id = V.freshObjId (),
                 name = nmSym,
                 function = C.toFun fnVal,
                 interactive = interOpt,
                 report = repOpt,
                 test = testOpt,
                 conditions = ref []
               }
             in
               parseRestartSpecs (!cd, rf :: acc)
             end
         | _ => sigProg "$restart-bind: invalid restart spec")
    | parseRestartSpecs (v, _) = sigType ("$restart-bind: expected restart list", v, "LIST")

  fun isGraphicCharCode (c : int) : bool =
    let val cat = CodePoint.category c in
      c >= 32 andalso c <> 127 andalso not (c >= 128 andalso c <= 159)
      andalso cat <> CodePoint.Control andalso cat <> CodePoint.Surrogate
      andalso cat <> CodePoint.LineSeparator andalso cat <> CodePoint.ParagraphSeparator
    end

  fun isUpperCharCode (c : int) : bool =
    if not (isGraphicCharCode c) orelse CodePoint.major (CodePoint.category c) <> CodePoint.Letter then false
    else
      let val lo = CodePoint.toLower c in
        lo <> c andalso CodePoint.toUpper lo = c
        andalso isGraphicCharCode lo
        andalso CodePoint.major (CodePoint.category lo) = CodePoint.Letter
      end

  fun isLowerCharCode (c : int) : bool =
    if not (isGraphicCharCode c) orelse CodePoint.major (CodePoint.category c) <> CodePoint.Letter then false
    else
      let val hi = CodePoint.toUpper c in
        hi <> c andalso CodePoint.toLower hi = c
        andalso isGraphicCharCode hi
        andalso CodePoint.major (CodePoint.category hi) = CodePoint.Letter
      end

  fun clCharUpcase (c : int) : int =
    if isLowerCharCode c then CodePoint.toUpper c else c

  fun clCharDowncase (c : int) : int =
    if isUpperCharCode c then CodePoint.toLower c else c

  fun needStrDesignator (who : string, v : V.cl_val) : string =
    case v of
      V.Arr a =>
        if A.isString a then A.stringToUtf8 a
        else sigType (who ^ ": expected string designator", v, "(OR STRING SYMBOL CHARACTER)")
    | V.Char cp => Utf8.encode cp
    | V.Nil => "NIL"
    | V.Sym c => ClSym.name (ClSym.cellSym c)
    | _ => sigType (who ^ ": expected string designator", v, "(OR STRING SYMBOL CHARACTER)")

  fun symNameEq (v : V.cl_val, target : string) : bool =
    case V.resolveSym v of
      SOME s => ClSym.name s = target
    | NONE => false

  fun parseCheckedKws (who : string, allowed : string list, kws : V.cl_val list) : (string * V.cl_val) list =
    let
      fun splitRaw ([], acc) = List.rev acc
        | splitRaw ([x], _) = sigProg (who ^ ": odd keyword arguments (" ^ Strm.formatSimple x ^ ")")
        | splitRaw (k :: v :: rest, acc) = splitRaw (rest, (k, v) :: acc)
      val rawPairs = splitRaw (kws, [])
      fun kwNameOf k =
        case V.resolveSym k of
          SOME s => if ClSym.isKeyword s then SOME (ClSym.name s) else NONE
        | NONE => NONE
      val allowOther =
        case List.find (fn (k, _) => kwNameOf k = SOME "ALLOW-OTHER-KEYS") rawPairs of
          SOME (_, v) => V.isTruthy v
        | NONE => false
      val pairs =
        List.mapPartial (fn (k, v) =>
          case kwNameOf k of
            SOME nm =>
              if allowOther orelse nm = "ALLOW-OTHER-KEYS" orelse List.exists (fn a => a = nm) allowed then
                SOME (nm, v)
              else sigProg (who ^ ": unknown keyword :" ^ nm)
          | NONE =>
              if allowOther then NONE
              else sigProg (who ^ ": invalid keyword argument " ^ Strm.formatSimple k)) rawPairs
    in
      pairs
    end

  fun lookupFirstKw (pairs : (string * V.cl_val) list, target : string) : V.cl_val option =
    case List.find (fn (nm, _) => nm = target) pairs of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun parseStringRangeArgs (who : string, s1 : V.cl_val, s2 : V.cl_val, kws : V.cl_val list) =
    let
      val a = needStrDesignator (who, s1)
      val b = needStrDesignator (who, s2)
      val cpsA = Vector.fromList (Utf8.explode a)
      val cpsB = Vector.fromList (Utf8.explode b)
      val lenA = Vector.length cpsA
      val lenB = Vector.length cpsB
      val pairs = parseCheckedKws (who, ["START1", "END1", "START2", "END2"], kws)
      val s1i = case lookupFirstKw (pairs, "START1") of NONE => 0 | SOME v => needInt (who, v)
      val e1i = case lookupFirstKw (pairs, "END1") of NONE => lenA | SOME V.Nil => lenA | SOME v => needInt (who, v)
      val s2i = case lookupFirstKw (pairs, "START2") of NONE => 0 | SOME v => needInt (who, v)
      val e2i = case lookupFirstKw (pairs, "END2") of NONE => lenB | SOME V.Nil => lenB | SOME v => needInt (who, v)
      val () =
        if s1i < 0 orelse e1i > lenA orelse s1i > e1i orelse
           s2i < 0 orelse e2i > lenB orelse s2i > e2i then
          sigProg (who ^ ": invalid :start/:end bounds")
        else ()
    in
      (cpsA, s1i, e1i, cpsB, s2i, e2i)
    end

  fun parseOneStringRange (who : string, s : V.cl_val, kws : V.cl_val list) =
    let
      val str = needStrDesignator (who, s)
      val cps = Vector.fromList (Utf8.explode str)
      val len = Vector.length cps
      val pairs = parseCheckedKws (who, ["START", "END"], kws)
      val si = case lookupFirstKw (pairs, "START") of NONE => 0 | SOME v => needInt (who, v)
      val ei = case lookupFirstKw (pairs, "END") of NONE => len | SOME V.Nil => len | SOME v => needInt (who, v)
      val () =
        if si < 0 orelse ei > len orelse si > ei then
          sigProg (who ^ ": invalid :start/:end bounds")
        else ()
    in
      (cps, si, ei)
    end

  fun arrayElemTypeToVal (et : V.cl_array_elem_type) : V.cl_val =
    case et of
      V.ElemNil => V.Nil
    | V.ElemBit => V.internCl "BIT"
    | V.ElemU8 => V.smlToList [V.internCl "UNSIGNED-BYTE", V.Fixnum 8]
    | V.ElemChar => V.internCl "CHARACTER"
    | V.ElemDFloat => V.internCl "DOUBLE-FLOAT"
    | V.ElemT => V.tVal

  fun upgradedValToElemType (u : V.cl_val) : V.cl_array_elem_type =
    case u of
      V.Nil => V.ElemNil
    | _ =>
        if symNameEq (u, "BIT") then V.ElemBit
        else if symNameEq (u, "CHARACTER") orelse symNameEq (u, "BASE-CHAR") then V.ElemChar
        else if symNameEq (u, "DOUBLE-FLOAT") orelse symNameEq (u, "LONG-FLOAT") then V.ElemDFloat
        else
          case V.listToSml u of
            SOME [hd, V.Fixnum 8] =>
              if symNameEq (hd, "UNSIGNED-BYTE") then V.ElemU8 else V.ElemT
          | _ => V.ElemT

  fun resolveDynamicRandomState () : V.cl_val option =
    let
      val sym = #1 (ClPackage.intern (V.pkgRegistry, "*RANDOM-STATE*", ClPackage.clPackage V.pkgRegistry))
      val cell = ClSym.cellOf (V.symRegistry, sym)
    in
      Sp.getSpecialVal cell
    end

  val primMapRef : (V.cl_val list -> V.cl_val) StringMap.map option ref = ref NONE
  val upperPrimMapRef : (string * (V.cl_val list -> V.cl_val)) StringMap.map option ref = ref NONE
  val callPrimRef : (string * V.cl_val list -> V.cl_val) ref =
    ref (fn (name, _) => sigProg ("Uninitialized runtime primitive table: " ^ name))

  fun callPrim (name : string, args : V.cl_val list) : V.cl_val =
    !callPrimRef (name, args)

  fun buildPrimList () : (string * (V.cl_val list -> V.cl_val)) list = [
    ("$apply", fn (f :: rest) => C.callVal (f, gatherApplyArgs ("apply", rest))
                | _ => sigProg "$apply: requires at least 2 arguments"),
    ("$funcall", fn (f :: rest) => C.callVal (f, Vector.fromList rest)
                  | _ => sigProg "$funcall: requires at least 1 argument"),
    ("apply", fn (f :: rest) => C.callVal (f, gatherApplyArgs ("apply", rest))
               | _ => sigProg "apply: requires at least 2 arguments"),
    ("funcall", fn (f :: rest) => C.callVal (f, Vector.fromList rest)
                 | _ => sigProg "funcall: requires at least 1 argument"),
    ("$values-list", fn [lst] => C.setValuesList (needList ("values-list", lst))
                      | _ => sigProg "values-list: expected 1 argument"),
    ("values-list", fn [lst] => C.setValuesList (needList ("values-list", lst))
                     | _ => sigProg "values-list: expected 1 argument"),
    ("values", fn xs => C.setValuesList xs),

    ("$defun", fn [nameVal, fnVal] =>
                 (case V.resolveSym nameVal of
                    SOME s =>
                      (unregisterRuntimeMacro s;
                       noteFunDefun (false, s);
                       ClSym.setSymbolFunction (V.symRegistry, s, fnVal);
                       nameVal)
                  | NONE =>
                      (case V.listToSml nameVal of
                         SOME [hdV, symV] =>
                           (case (V.resolveSym hdV, V.resolveSym symV) of
                              (SOME h, SOME s) =>
                                if ClSym.homePkgId h = SOME ClSym.clPkgId andalso ClSym.name h = "SETF" then
                                  (noteFunDefun (true, s);
                                   ClSym.setSymbolSetfFunction (V.symRegistry, s, fnVal);
                                   nameVal)
                                else
                                  sigType ("$defun: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")
                            | _ => sigType ("$defun: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))
                       | _ => sigType ("$defun: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")))
                | _ => sigProg "$defun: expected 2 arguments"),
    ("$set-fdefinition", fn [nameVal, fnVal] =>
                           let
                             val isFn =
                               case fnVal of
                                 V.Fun _ => true
                               | V.Clos (V.ClClosInstance i) => Option.isSome (!(#funcallable i))
                               | _ => false
                             val () = if isFn then () else sigType ("(setf fdefinition): expected function", fnVal, "FUNCTION")
                           in
                             case V.resolveSym nameVal of
                               SOME s =>
                                 (unregisterRuntimeMacro s;
                                  noteFunMutated (false, s);
                                  ClSym.setSymbolFunction (V.symRegistry, s, fnVal);
                                  fnVal)
                             | NONE =>
                                 (case V.listToSml nameVal of
                                    SOME [hdV, symV] =>
                                      (case (V.resolveSym hdV, V.resolveSym symV) of
                                         (SOME h, SOME s) =>
                                           if ClSym.homePkgId h = SOME ClSym.clPkgId andalso ClSym.name h = "SETF" then
                                             (noteFunMutated (true, s);
                                              ClSym.setSymbolSetfFunction (V.symRegistry, s, fnVal);
                                              fnVal)
                                           else
                                             sigType ("(setf fdefinition): invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")
                                       | _ => sigType ("(setf fdefinition): invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))
                                  | _ => sigType ("(setf fdefinition): invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))
                           end
                          | _ => sigProg "$set-fdefinition: expected 2 arguments"),
    ("$fdefinition", fn [nameVal] =>
                       (case V.resolveSym nameVal of
                          SOME s =>
                            (ClSym.symbolFunction (V.symRegistry, s)
                             handle ClSym.UndefinedFunction _ =>
                               if isSpecialOpSym s then
                                 V.cons (V.internKw "SPECIAL-OPERATOR", nameVal)
                               else if hasAnyMacro s then
                                 V.cons (V.internKw "MACRO", nameVal)
                               else sigUndefFun nameVal)
                        | NONE =>
                            (case V.listToSml nameVal of
                               SOME [hdV, symV] =>
                                 (case (V.resolveSym hdV, V.resolveSym symV) of
                                    (SOME h, SOME s) =>
                                      if ClSym.homePkgId h = SOME ClSym.clPkgId andalso ClSym.name h = "SETF" then
                                        (ignore (ensureSubsysForSym s);
                                         (ClSym.symbolSetfFunction (V.symRegistry, s)
                                          handle ClSym.UndefinedFunction _ => sigUndefFun nameVal))
                                      else
                                        sigType ("fdefinition: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")
                                  | _ => sigType ("fdefinition: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))
                             | _ => sigType ("fdefinition: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")))
                      | _ => sigProg "$fdefinition: expected 1 argument"),
    ("$fboundp", fn [nameVal] =>
                   (case V.resolveSym nameVal of
                      SOME s =>
                        V.boolVal (ClSym.fboundp (V.symRegistry, s)
                                   orelse isSpecialOpSym s
                                   orelse hasAnyMacro s)
                    | NONE =>
                        (case V.listToSml nameVal of
                           SOME [hdV, symV] =>
                             (case (V.resolveSym hdV, V.resolveSym symV) of
                                (SOME h, SOME s) =>
                                  if ClSym.homePkgId h = SOME ClSym.clPkgId andalso ClSym.name h = "SETF" then
                                    (if ClSym.setfBoundp (V.symRegistry, s) then V.tVal
                                     else (ignore (ensureSubsysForSym s);
                                           V.boolVal (ClSym.setfBoundp (V.symRegistry, s))))
                                  else
                                    sigType ("fboundp: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")
                              | _ => sigType ("fboundp: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))
                         | _ => sigType ("fboundp: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")))
                  | _ => sigProg "$fboundp: expected 1 argument"),
    ("$fmakunbound", fn [nameVal] =>
                       (case V.resolveSym nameVal of
                          SOME s =>
                            (noteFunMutated (false, s);
                             ignore (ClSym.fmakunbound (V.symRegistry, s));
                             unregisterRuntimeMacro s;
                             nameVal)
                        | NONE =>
                            (case V.listToSml nameVal of
                               SOME [hdV, symV] =>
                                 (case (V.resolveSym hdV, V.resolveSym symV) of
                                    (SOME h, SOME s) =>
                                      if ClSym.homePkgId h = SOME ClSym.clPkgId andalso ClSym.name h = "SETF" then
                                        (ignore (ensureSubsysForSym s);
                                         noteFunMutated (true, s);
                                         ignore (ClSym.fmakunboundSetf (V.symRegistry, s));
                                         nameVal)
                                      else
                                        sigType ("fmakunbound: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")
                                  | _ => sigType ("fmakunbound: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))"))
                             | _ => sigType ("fmakunbound: invalid function name", nameVal, "(OR SYMBOL (CONS (EQL SETF) (CONS SYMBOL NULL)))")))
                      | _ => sigProg "$fmakunbound: expected 1 argument"),
    ("$boundp", fn [symVal] =>
                  let val cell = needSymCell ("$boundp", symVal) in
                    V.boolVal (Option.isSome (Sp.getSpecialVal cell))
                  end
                 | _ => sigProg "$boundp: expected 1 argument"),
    ("$makunbound", fn [symVal] =>
                      let val cell = needSymCell ("$makunbound", symVal) in
                        ignore (Sp.setSpecialVal (cell, V.Unbound)
                          handle Sp.ConstantBinding _ => sigProg "Cannot makunbound constant symbol");
                        symVal
                      end
                     | _ => sigProg "$makunbound: expected 1 argument"),
    ("$register-macro", fn [symVal, fnVal] =>
                          let
                            val cell = needSymCell ("$register-macro", symVal)
                            val sym = ClSym.cellSym cell
                          in
                            ClSym.setMacro (sym, true);
                            noteFunMutated (false, sym);
                            ignore (ClSym.fmakunbound (V.symRegistry, sym));
                            registerRuntimeMacro (sym, fnVal);
                            symVal
                          end
                         | _ => sigProg "$register-macro: expected 2 arguments"),
    ("$register-compiler-macro", fn [nameVal, fnVal] =>
                                   let
                                     val cmfSym = #1 (ClPackage.intern (V.pkgRegistry, "COMPILER-MACRO-FUNCTION", ClPackage.clPackage V.pkgRegistry))
                                   in
                                     if ClSym.setfBoundp (V.symRegistry, cmfSym) then
                                       let val setfFn = ClSym.symbolSetfFunction (V.symRegistry, cmfSym) in
                                         ignore (C.callVal (setfFn, Vector.fromList [fnVal, nameVal]))
                                       end
                                     else ();
                                     nameVal
                                   end
                                  | _ => sigProg "$register-compiler-macro: expected 2 arguments"),
    ("$set-doc", fn [xVal, docTypeVal, docVal] =>
                   let
                     val fnSym = #1 (ClPackage.intern (V.pkgRegistry, "%ENV-SET-DOCUMENTATION-IMPL", ClPackage.clPackage V.pkgRegistry))
                   in
                     if ClSym.fboundp (V.symRegistry, fnSym) then
                       let val setDocFn = ClSym.symbolFunction (V.symRegistry, fnSym) in
                         ignore (C.callVal (setDocFn, Vector.fromList [docVal, xVal, docTypeVal]))
                       end
                     else ();
                     docVal
                   end
                  | _ => sigProg "$set-doc: expected 3 arguments"),
    ("%symbol-macro-p", fn [symVal] =>
                          (case V.resolveSym symVal of
                             SOME s => V.boolVal (hasAnyMacro s)
                           | NONE => V.Nil)
                         | _ => sigProg "%symbol-macro-p: expected 1 argument"),
    ("$symbol-value", fn [symVal] =>
                        let val cell = needSymCell ("$symbol-value", symVal) in
                          case Sp.getSpecialVal cell of
                            SOME v => v
                          | NONE => sigUnboundVar symVal
                        end
                       | _ => sigProg "$symbol-value: expected 1 argument"),
    ("$set-symbol-value", fn [symVal, newVal] =>
                            let val cell = needSymCell ("$set-symbol-value", symVal) in
                              Sp.setSpecialVal (cell, newVal)
                              handle Sp.ConstantBinding _ => sigProg "Cannot assign constant symbol"
                            end
                           | _ => sigProg "$set-symbol-value: expected 2 arguments"),
    ("$proclaim-special", fn [symVal] =>
                            let val cell = needSymCell ("$proclaim-special", symVal) in
                              ClSym.setSpecial (ClSym.cellSym cell, true);
                              symVal
                            end
                           | _ => sigProg "$proclaim-special: expected 1 argument"),
    ("$proclaim-inline", fn [fnVal] =>
                           (case funNameKeyOfVal fnVal of
                              SOME k => (registerRuntimeInline (k, true); fnVal)
                            | NONE => sigType ("$proclaim-inline: invalid function name", fnVal, "(OR SYMBOL (CONS (EQL SETF)))"))
                          | _ => sigProg "$proclaim-inline: expected 1 argument"),
    ("$proclaim-notinline", fn [fnVal] =>
                              (case funNameKeyOfVal fnVal of
                                 SOME k => (registerRuntimeInline (k, false); fnVal)
                               | NONE => sigType ("$proclaim-notinline: invalid function name", fnVal, "(OR SYMBOL (CONS (EQL SETF)))"))
                             | _ => sigProg "$proclaim-notinline: expected 1 argument"),
    ("$proclaim-constant", fn [symVal, newVal] =>
                            let
                              val cell = needSymCell ("$proclaim-constant", symVal)
                              val s = ClSym.cellSym cell
                            in
                              if ClSym.isNil s orelse ClSym.isT s orelse ClSym.isKeyword s then
                                sigProg ("Cannot redefine constant " ^ ClSym.name s)
                              else if ClSym.isConstant s then
                                (case Sp.getSpecialVal cell of
                                   SOME cur =>
                                     if E.eql (cur, newVal) then newVal
                                     else sigProg ("Cannot redefine constant " ^ ClSym.name s ^ " with non-EQL value")
                                 | NONE =>
                                     (ClSym.cellValRef cell := newVal;
                                      ClSym.cellBoundRef cell := true;
                                      newVal))
                              else
                                (ClSym.cellValRef cell := newVal;
                                 ClSym.cellBoundRef cell := true;
                                 ClSym.setConstant (s, true);
                                 newVal)
                            end
                           | _ => sigProg "$proclaim-constant: expected 2 arguments"),
    ("special-operator-p", fn [symVal] =>
      (case V.resolveSym symVal of
         SOME s => V.boolVal (isSpecialOpSym s)
       | NONE => sigType ("special-operator-p: expected symbol", symVal, "SYMBOL"))
      | _ => sigProg "special-operator-p: expected 1 argument"),
    ("$box", fn [v] => V.cons (v, V.Nil) | _ => sigProg "$box: expected 1 argument"),
    ("$box-ref", fn [V.Cons (ca, _)] => !ca | [v] => sigType ("$box-ref: expected box", v, "CONS") | _ => sigProg "$box-ref: expected 1 argument"),
    ("$box-set", fn [V.Cons (ca, _), v] => (ca := v; v) | [x, _] => sigType ("$box-set: expected box", x, "CONS") | _ => sigProg "$box-set: expected 2 arguments"),

    ("$handler-bind", fn [hList, thunk] =>
                        let
                          val () = ensureSubsys subsysConditions
                          val cluster = parseHandlerPairs (hList, [])
                          val f = C.toFun thunk
                        in
                          C.withHandlerBind (cluster, fn () => C.callFun0 f)
                        end
                       | _ => sigProg "$handler-bind: expected 2 arguments"),
    ("$restart-bind", fn [rList, thunk] =>
                        let
                          val () = ensureSubsys subsysConditions
                          val cluster = parseRestartSpecs (rList, [])
                          val f = C.toFun thunk
                        in
                          C.withRestartBind (cluster, fn () => C.callFun0 f)
                        end
                       | _ => sigProg "$restart-bind: expected 2 arguments"),
    ("$with-condition-restarts", fn [condVal, rList, thunk] =>
                                   let
                                     val () = ensureSubsys subsysConditions
                                     val items = needList ("$with-condition-restarts", rList)
                                     val all = C.computeRestarts NONE
                                     val matched = List.filter (fn (V.ClRestart r) =>
                                       List.exists (fn item =>
                                         case item of
                                           V.Restart (V.ClRestart r2) => #id r = #id r2
                                         | _ => case V.resolveSym item of SOME s => ClSym.equal (#name r, s) | NONE => false) items) all
                                     val f = C.toFun thunk
                                   in
                                     C.withConditionRestarts (condVal, matched, fn () => C.callFun0 f)
                                   end
                                  | _ => sigProg "$with-condition-restarts: expected 3 arguments"),
    ("$compute-restarts", fn opt =>
                            let
                              val () = ensureSubsys subsysConditions
                              val condOpt = case opt of [] => NONE | [V.Nil] => NONE | [c] => SOME c | _ => sigProg "$compute-restarts: too many arguments"
                            in
                              V.smlToList (List.map V.Restart (C.computeRestarts condOpt))
                            end),
    ("$find-restart", fn (d :: opt) =>
                        let
                          val () = ensureSubsys subsysConditions
                          val condOpt = case opt of [] => NONE | [V.Nil] => NONE | [c] => SOME c | _ => sigProg "$find-restart: too many arguments"
                        in
                          case C.findRestart (d, condOpt) of SOME r => V.Restart r | NONE => V.Nil
                        end
                       | _ => sigProg "$find-restart: expected at least 1 argument"),
    ("$invoke-restart", fn (d :: args) => (ensureSubsys subsysConditions; C.invokeRestart (d, args))
                         | _ => sigProg "$invoke-restart: expected at least 1 argument"),
    ("$invoke-debugger", fn [c] => (ensureSubsys subsysConditions; C.error c) | _ => sigProg "$invoke-debugger: expected 1 argument"),
    ("$make-condition", fn (ty :: args) => (ensureSubsys subsysConditions; (!C.makeConditionHook) (ty, args))
                         | _ => sigProg "$make-condition: expected at least 1 argument"),
    ("$signal", fn (datum :: rest) =>
                  let
                    val isCondObj =
                      C.isConditionStruct datum orelse
                      (case datum of V.Clos _ => C.condMatchesType (datum, V.internCl "CONDITION") | _ => false)
                    val c =
                      if isCondObj then datum
                      else
                        case V.resolveSym datum of
                          SOME _ => (!C.makeConditionHook) (datum, rest)
                        | NONE => C.makeSimpleCondition ("SIMPLE-CONDITION", Strm.formatSimple datum, [])
                  in
                    C.signal c
                  end
                 | _ => sigProg "$signal: expected at least 1 argument"),
    ("$error", fn (datum :: rest) =>
                 let
                   val isCondObj =
                     C.isConditionStruct datum orelse
                     (case datum of V.Clos _ => C.condMatchesType (datum, V.internCl "CONDITION") | _ => false)
                   val c =
                     if isCondObj then datum
                     else
                       case V.resolveSym datum of
                         SOME _ => (!C.makeConditionHook) (datum, rest)
                       | NONE =>
                           case datum of
                             V.Arr a =>
                               if A.isString a then C.makeSimpleCondition ("SIMPLE-ERROR", A.stringToUtf8 a, [])
                               else C.makeSimpleCondition ("SIMPLE-ERROR", Strm.formatSimple datum, [])
                           | _ => C.makeSimpleCondition ("SIMPLE-ERROR", Strm.formatSimple datum, [])
                 in
                   C.error c
                 end
                | _ => sigProg "$error: expected at least 1 argument"),
    ("error", fn (datum :: rest) => callPrim ("$error", datum :: rest) | _ => sigProg "error: expected at least 1 argument"),
    ("$cerror", fn (cMsg :: datum :: rest) =>
                  let
                    val msg = needStr ("cerror", cMsg)
                    val isCondObj =
                      C.isConditionStruct datum orelse
                      (case datum of V.Clos _ => C.condMatchesType (datum, V.internCl "CONDITION") | _ => false)
                    val c =
                      if isCondObj then datum
                      else
                        case V.resolveSym datum of
                          SOME _ => (!C.makeConditionHook) (datum, rest)
                        | NONE => C.makeSimpleCondition ("SIMPLE-ERROR", Strm.formatSimple datum, [])
                  in
                    C.cerror (msg, c)
                  end
                 | _ => sigProg "$cerror: expected at least 2 arguments"),
    ("$warn", fn (datum :: rest) =>
                let
                  val isCondObj =
                    C.isConditionStruct datum orelse
                    (case datum of V.Clos _ => C.condMatchesType (datum, V.internCl "CONDITION") | _ => false)
                  val c =
                    if isCondObj then datum
                    else
                      case V.resolveSym datum of
                        SOME _ => (!C.makeConditionHook) (datum, rest)
                      | NONE => C.makeSimpleCondition ("SIMPLE-WARNING", Strm.formatSimple datum, [])
                in
                  C.warn c
                end
               | _ => sigProg "$warn: expected at least 1 argument"),
    ("warn", fn xs => callPrim ("$warn", xs)),
    ("break", fn _ => (Strm.writeLine ("; Break", Strm.currentErrorOutput ()); V.Nil)),

    (* Type predicates *)
    ("null", fn [V.Nil] => V.tVal | [_] => V.Nil | _ => sigProg "null: expected 1 argument"),
    ("not", fn [V.Nil] => V.tVal | [_] => V.Nil | _ => sigProg "not: expected 1 argument"),
    ("consp", fn [V.Cons _] => V.tVal | [_] => V.Nil | _ => sigProg "consp: expected 1 argument"),
    ("atom", fn [V.Cons _] => V.Nil | [_] => V.tVal | _ => sigProg "atom: expected 1 argument"),
    ("listp", fn [V.Nil] => V.tVal | [V.Cons _] => V.tVal | [_] => V.Nil | _ => sigProg "listp: expected 1 argument"),
    ("symbolp", fn [v] => V.boolVal (Option.isSome (V.resolveSym v)) | _ => sigProg "symbolp: expected 1 argument"),
    ("keywordp", fn [v] => V.boolVal (case V.resolveSym v of SOME s => ClSym.isKeyword s | NONE => false) | _ => sigProg "keywordp: expected 1 argument"),
    ("numberp", fn [v] => V.boolVal (N.isNumber v) | _ => sigProg "numberp: expected 1 argument"),
    ("integerp", fn [v] => V.boolVal (N.isInteger v) | _ => sigProg "integerp: expected 1 argument"),
    ("fixnump", fn [v] => V.boolVal (N.isFixnum v) | _ => sigProg "fixnump: expected 1 argument"),
    ("bignump", fn [v] => V.boolVal (N.isBignum v) | _ => sigProg "bignump: expected 1 argument"),
    ("ratiop", fn [v] => V.boolVal (N.isRatio v) | _ => sigProg "ratiop: expected 1 argument"),
    ("rationalp", fn [v] => V.boolVal (N.isRational v) | _ => sigProg "rationalp: expected 1 argument"),
    ("realp", fn [v] => V.boolVal (N.isReal v) | _ => sigProg "realp: expected 1 argument"),
    ("floatp", fn [v] => V.boolVal (N.isFloat v) | _ => sigProg "floatp: expected 1 argument"),
    ("short-float-p", fn [v] => V.boolVal (N.isSingleFloat v) | _ => sigProg "short-float-p: expected 1 argument"),
    ("single-float-p", fn [v] => V.boolVal (N.isSingleFloat v) | _ => sigProg "single-float-p: expected 1 argument"),
    ("double-float-p", fn [v] => V.boolVal (N.isDoubleFloat v) | _ => sigProg "double-float-p: expected 1 argument"),
    ("long-float-p", fn [v] => V.boolVal (N.isDoubleFloat v) | _ => sigProg "long-float-p: expected 1 argument"),
    ("complexp", fn [v] => V.boolVal (N.isComplex v) | _ => sigProg "complexp: expected 1 argument"),
    ("characterp", fn [V.Char _] => V.tVal | [_] => V.Nil | _ => sigProg "characterp: expected 1 argument"),
    ("stringp", fn [V.Arr a] => V.boolVal (A.isString a) | [_] => V.Nil | _ => sigProg "stringp: expected 1 argument"),
    ("vectorp", fn [V.Arr a] => V.boolVal (A.isVector a andalso not (isStructInstanceArr a)) | [_] => V.Nil | _ => sigProg "vectorp: expected 1 argument"),
    ("bit-vector-p", fn [V.Arr a] => V.boolVal (A.isBitVector a) | [_] => V.Nil | _ => sigProg "bit-vector-p: expected 1 argument"),
    ("arrayp", fn [V.Arr a] => V.boolVal (not (isStructInstanceArr a)) | [_] => V.Nil | _ => sigProg "arrayp: expected 1 argument"),
    ("$struct-instance-p", fn [V.Arr a] => V.boolVal (isStructInstanceArr a) | [_] => V.Nil | _ => sigProg "$struct-instance-p: expected 1 argument"),
    ("$raw-svref", fn [V.Arr a, idx] => A.aref (a, [needInt ("$raw-svref", idx)]) | [x, _] => sigType ("$raw-svref: expected simple-vector", x, "SIMPLE-VECTOR") | _ => sigProg "$raw-svref: expected 2 arguments"),
    ("$cl-interp-tagged-array-p", fn [_] => V.Nil | _ => sigProg "$cl-interp-tagged-array-p: expected 1 argument"),
    ("functionp", fn [V.Fun _] => V.tVal | [V.Clos (V.ClClosInstance i)] => V.boolVal (Option.isSome (!(#funcallable i))) | [_] => V.Nil | _ => sigProg "functionp: expected 1 argument"),
    ("compiled-function-p", fn [V.Fun _] => V.tVal | [_] => V.Nil | _ => sigProg "compiled-function-p: expected 1 argument"),
    ("hash-table-p", fn [V.HashTab _] => V.tVal | [_] => V.Nil | _ => sigProg "hash-table-p: expected 1 argument"),
    ("packagep", fn [V.Pkg _] => V.tVal | [_] => V.Nil | _ => sigProg "packagep: expected 1 argument"),
    ("streamp", fn [V.Stream _] => V.tVal | [_] => V.Nil | _ => sigProg "streamp: expected 1 argument"),
    ("pathnamep", fn [V.Pathname _] => V.tVal | [_] => V.Nil | _ => sigProg "pathnamep: expected 1 argument"),
    ("random-state-p", fn [V.RandomState _] => V.tVal | [_] => V.Nil | _ => sigProg "random-state-p: expected 1 argument"),

    ("typep", fn [x, sp] => V.boolVal (St.typep (x, sp)) | _ => sigProg "typep: expected 2 arguments"),
    ("subtypep", fn [t1, t2] =>
                   let val (sub, cert) = St.subtypep (t1, t2) in
                     C.setValues2 (V.boolVal sub, V.boolVal cert)
                   end
                  | _ => sigProg "subtypep: expected 2 arguments"),
    ("%prim-subtypep", fn [t1, t2] =>
                         let val (sub, cert) = St.subtypep (t1, t2) in
                           C.setValues2 (V.boolVal sub, V.boolVal cert)
                         end
                        | _ => sigProg "%prim-subtypep: expected 2 arguments"),
    ("type-of", fn [x] => St.typeOf x | _ => sigProg "type-of: expected 1 argument"),
    ("coerce", fn [x, sp] => St.coerce (x, sp) | _ => sigProg "coerce: expected 2 arguments"),

    (* Equality & identity *)
    ("eq", fn [a, b] => V.boolVal (E.eq (a, b)) | _ => sigProg "eq: expected 2 arguments"),
    ("eql", fn [a, b] => V.boolVal (E.eql (a, b)) | _ => sigProg "eql: expected 2 arguments"),
    ("equal", fn [a, b] => V.boolVal (E.equal (a, b)) | _ => sigProg "equal: expected 2 arguments"),
    ("equalp", fn [a, b] => V.boolVal (E.equalp (a, b)) | _ => sigProg "equalp: expected 2 arguments"),
    ("identity", fn [x] => x | _ => sigProg "identity: expected 1 argument"),

    (* Conses & lists *)
    ("cons", fn [a, b] => V.cons (a, b) | _ => sigProg "cons: expected 2 arguments"),
    ("car", fn [V.Nil] => V.Nil | [V.Cons (ca, _)] => !ca | [v] => sigType ("car: expected list", v, "LIST") | _ => sigProg "car: expected 1 argument"),
    ("cdr", fn [V.Nil] => V.Nil | [V.Cons (_, cd)] => !cd | [v] => sigType ("cdr: expected list", v, "LIST") | _ => sigProg "cdr: expected 1 argument"),
    ("rplaca", fn [cell as V.Cons (ca, _), v] => (ca := v; cell) | [x, _] => sigType ("rplaca: expected cons", x, "CONS") | _ => sigProg "rplaca: expected 2 arguments"),
    ("rplacd", fn [cell as V.Cons (_, cd), v] => (cd := v; cell) | [x, _] => sigType ("rplacd: expected cons", x, "CONS") | _ => sigProg "rplacd: expected 2 arguments"),
    ("list", fn xs => V.smlToList xs),
    ("list*", fn [] => sigProg "list*: expected at least 1 argument"
               | [x] => x
               | xs =>
                   let
                     fun lp [last] = last
                       | lp (x :: rest) = V.cons (x, lp rest)
                       | lp [] = V.Nil
                   in
                     lp xs
                   end),
    ("length", fn [V.Nil] => V.Fixnum 0
                | [v as V.Cons _] => V.Fixnum (List.length (needList ("length", v)))
                | [v as V.Arr a] =>
                    if A.isVector a andalso not (isStructInstanceArr a) then V.Fixnum (A.length a)
                    else dispatchExtSeq ("LENGTH", v, "length: expected sequence")
                | [v] => dispatchExtSeq ("LENGTH", v, "length: expected sequence")
                | _ => sigProg "length: expected 1 argument"),
    ("append", fn [] => V.Nil
                | xs =>
                    let
                      fun app [] = V.Nil
                        | app [last] = last
                        | app (l :: rest) =
                            List.foldr V.cons (app rest) (needList ("append", l))
                    in
                      app xs
                    end),
    ("reverse", fn [V.Nil] => V.Nil
                 | [v as V.Cons _] => V.smlToList (List.rev (needList ("reverse", v)))
                 | [v as V.Arr a] =>
                     if A.isVector a andalso not (isStructInstanceArr a) then
                       let
                         val n = A.length a
                         val elems = List.tabulate (n, fn i => A.rowMajorAref (a, n - 1 - i))
                       in
                         V.Arr (A.makeArray {
                           dims = [n], elemType = A.elemType a, initialElement = NONE,
                           initialContents = SOME (V.smlToList elems), fillPtr = NONE,
                           adjustable = false, displacedTo = NONE, displacedOffset = 0
                         })
                       end
                     else dispatchExtSeq ("REVERSE", v, "reverse: expected sequence")
                 | [v] => dispatchExtSeq ("REVERSE", v, "reverse: expected sequence")
                 | _ => sigProg "reverse: expected 1 argument"),
    ("nreverse", fn [V.Nil] => V.Nil
                  | [lst as V.Cons _] =>
                      let
                        fun lp (V.Nil, prev) = prev
                          | lp (cur as V.Cons (_, cd), prev) =
                              let val nxt = !cd in
                                cd := prev;
                                lp (nxt, cur)
                              end
                          | lp (bad, _) = sigType ("nreverse: expected proper list", bad, "LIST")
                      in
                        lp (lst, V.Nil)
                      end
                  | [v as V.Arr a] =>
                      if A.isVector a andalso not (isStructInstanceArr a) then
                        let
                          val n = A.length a
                          fun swap (i, j) =
                            if i >= j then ()
                            else
                              let
                                val vi = A.rowMajorAref (a, i)
                                val vj = A.rowMajorAref (a, j)
                              in
                                ignore (A.rowMajorAset (a, i, vj));
                                ignore (A.rowMajorAset (a, j, vi));
                                swap (i + 1, j - 1)
                              end
                        in
                          swap (0, n - 1);
                          v
                        end
                      else dispatchExtSeq ("NREVERSE", v, "nreverse: expected sequence")
                  | [v] => dispatchExtSeq ("NREVERSE", v, "nreverse: expected sequence")
                  | _ => sigProg "nreverse: expected 1 argument"),
    ("nth", fn [nVal, lst] =>
              let
                val z = needIntInf ("nth", nVal)
                val () = if IntInf.< (z, IntInf.fromInt 0) then sigType ("nth: index must be non-negative", nVal, "UNSIGNED-BYTE") else ()
                fun lp (k, V.Cons (ca, _)) =
                      if IntInf.compare (k, IntInf.fromInt 0) = EQUAL then !ca
                      else (case lst of _ => V.Nil)
                  | lp (_, V.Nil) = V.Nil
                  | lp (_, v) = sigType ("nth: expected list", v, "LIST")
                fun walk (k, cur) =
                  case cur of
                    V.Nil => V.Nil
                  | V.Cons (ca, cd) =>
                      if IntInf.compare (k, IntInf.fromInt 0) = EQUAL then !ca
                      else walk (IntInf.- (k, IntInf.fromInt 1), !cd)
                  | v => sigType ("nth: expected list", v, "LIST")
                val _ = lp
              in
                walk (z, lst)
              end
             | _ => sigProg "nth: expected 2 arguments"),
    ("nthcdr", fn [nVal, lst] =>
                 let
                   val z = needIntInf ("nthcdr", nVal)
                   val () = if IntInf.< (z, IntInf.fromInt 0) then sigType ("nthcdr: index must be non-negative", nVal, "UNSIGNED-BYTE") else ()
                   fun walk (k, cur) =
                     if IntInf.compare (k, IntInf.fromInt 0) = EQUAL then cur
                     else
                       case cur of
                         V.Nil => V.Nil
                       | V.Cons (_, cd) => walk (IntInf.- (k, IntInf.fromInt 1), !cd)
                       | v => sigType ("nthcdr: expected list", v, "LIST")
                 in
                   walk (z, lst)
                 end
                | _ => sigProg "nthcdr: expected 2 arguments"),
    ("last", fn (lst :: opt) =>
               let
                 val () = case lst of V.Nil => () | V.Cons _ => () | _ => sigType ("last: expected list", lst, "LIST")
                 val nz =
                   case opt of
                     [] => IntInf.fromInt 1
                   | [nv] =>
                       let val z = needIntInf ("last", nv) in
                         if IntInf.< (z, IntInf.fromInt 0) then sigType ("last: count must be non-negative", nv, "UNSIGNED-BYTE")
                         else z
                       end
                   | _ => sigProg "last: too many arguments"
                 fun lenAndTail (cur, count) =
                   case cur of
                     V.Cons (_, cd) => lenAndTail (!cd, count + 1)
                   | _ => count
                 val total = lenAndTail (lst, 0)
                 fun drop (cur, 0) = cur
                   | drop (V.Cons (_, cd), k) = drop (!cd, k - 1)
                   | drop (cur, _) = cur
               in
                 if IntInf.>= (nz, IntInf.fromInt total) then lst
                 else drop (lst, total - IntInf.toInt nz)
               end
              | _ => sigProg "last: expected 1 or 2 arguments"),
    ("copy-list", fn [V.Nil] => V.Nil
                   | [lst as V.Cons _] =>
                       let
                         fun copy (V.Cons (ca, cd)) = V.cons (!ca, copy (!cd))
                           | copy tail = tail
                       in
                         copy lst
                       end
                   | [v] => sigType ("copy-list: expected list", v, "LIST")
                   | _ => sigProg "copy-list: expected 1 argument"),
    ("endp", fn [V.Nil] => V.tVal | [V.Cons _] => V.Nil | [v] => sigType ("endp: expected list", v, "LIST") | _ => sigProg "endp: expected 1 argument"),

    (* Numeric tower *)
    ("+", fn xs => checkNum ("+", N.add xs)),
    ("-", fn xs => checkNum ("-", N.sub xs)),
    ("*", fn xs => checkNum ("*", N.mul xs)),
    ("/", fn xs => checkNum ("/", N.divNums xs)),
    ("1+", fn [x] => checkNum ("1+", N.add [x, V.Fixnum 1]) | _ => sigProg "1+: expected 1 argument"),
    ("1-", fn [x] => checkNum ("1-", N.sub [x, V.Fixnum 1]) | _ => sigProg "1-: expected 1 argument"),
    ("=", fn xs => V.boolVal (checkNum ("=", N.numEq xs))),
    ("/=", fn xs => V.boolVal (checkNum ("/=", N.numNeq xs))),
    ("<", fn xs => V.boolVal (checkNum ("<", N.numLt xs))),
    (">", fn xs => V.boolVal (checkNum (">", N.numGt xs))),
    ("<=", fn xs => V.boolVal (checkNum ("<=", N.numLe xs))),
    (">=", fn xs => V.boolVal (checkNum (">=", N.numGe xs))),
    ("zerop", fn [x] => V.boolVal (checkNum ("zerop", N.zerop x)) | _ => sigProg "zerop: expected 1 argument"),
    ("plusp", fn [x] => V.boolVal (checkNum ("plusp", N.plusp x)) | _ => sigProg "plusp: expected 1 argument"),
    ("minusp", fn [x] => V.boolVal (checkNum ("minusp", N.minusp x)) | _ => sigProg "minusp: expected 1 argument"),
    ("evenp", fn [x] => V.boolVal (checkNum ("evenp", N.evenp x)) | _ => sigProg "evenp: expected 1 argument"),
    ("oddp", fn [x] => V.boolVal (checkNum ("oddp", N.oddp x)) | _ => sigProg "oddp: expected 1 argument"),
    ("abs", fn [x] => checkNum ("abs", N.abs x) | _ => sigProg "abs: expected 1 argument"),
    ("signum", fn [x] => checkNum ("signum", N.signum x) | _ => sigProg "signum: expected 1 argument"),
    ("conjugate", fn [x] => checkNum ("conjugate", N.conjugate x) | _ => sigProg "conjugate: expected 1 argument"),
    ("phase", fn [x] => checkNum ("phase", N.phase x) | _ => sigProg "phase: expected 1 argument"),
    ("cis", fn [x] => checkNum ("cis", N.cis x) | _ => sigProg "cis: expected 1 argument"),
    ("min", fn xs => checkNum ("min", N.min xs)),
    ("max", fn xs => checkNum ("max", N.max xs)),
    ("gcd", fn xs => checkNum ("gcd", N.gcd xs)),
    ("lcm", fn xs => checkNum ("lcm", N.lcm xs)),
    ("isqrt", fn [x] => checkNum ("isqrt", N.isqrt x) | _ => sigProg "isqrt: expected 1 argument"),
    ("floor", fn [x] => let val (q, r) = checkNum ("floor", N.floor (x, V.Fixnum 1)) in C.setValues2 (q, r) end
               | [x, y] => let val (q, r) = checkNum ("floor", N.floor (x, y)) in C.setValues2 (q, r) end
               | _ => sigProg "floor: expected 1 or 2 arguments"),
    ("ceiling", fn [x] => let val (q, r) = checkNum ("ceiling", N.ceiling (x, V.Fixnum 1)) in C.setValues2 (q, r) end
                 | [x, y] => let val (q, r) = checkNum ("ceiling", N.ceiling (x, y)) in C.setValues2 (q, r) end
                 | _ => sigProg "ceiling: expected 1 or 2 arguments"),
    ("truncate", fn [x] => let val (q, r) = checkNum ("truncate", N.truncate (x, V.Fixnum 1)) in C.setValues2 (q, r) end
                  | [x, y] => let val (q, r) = checkNum ("truncate", N.truncate (x, y)) in C.setValues2 (q, r) end
                  | _ => sigProg "truncate: expected 1 or 2 arguments"),
    ("round", fn [x] => let val (q, r) = checkNum ("round", N.round (x, V.Fixnum 1)) in C.setValues2 (q, r) end
               | [x, y] => let val (q, r) = checkNum ("round", N.round (x, y)) in C.setValues2 (q, r) end
               | _ => sigProg "round: expected 1 or 2 arguments"),
    ("ffloor", fn [x] => let val (q, r) = checkNum ("ffloor", N.ffloor (x, V.Fixnum 1)) in C.setValues2 (q, r) end
                | [x, y] => let val (q, r) = checkNum ("ffloor", N.ffloor (x, y)) in C.setValues2 (q, r) end
                | _ => sigProg "ffloor: expected 1 or 2 arguments"),
    ("fceiling", fn [x] => let val (q, r) = checkNum ("fceiling", N.fceiling (x, V.Fixnum 1)) in C.setValues2 (q, r) end
                  | [x, y] => let val (q, r) = checkNum ("fceiling", N.fceiling (x, y)) in C.setValues2 (q, r) end
                  | _ => sigProg "fceiling: expected 1 or 2 arguments"),
    ("ftruncate", fn [x] => let val (q, r) = checkNum ("ftruncate", N.ftruncate (x, V.Fixnum 1)) in C.setValues2 (q, r) end
                   | [x, y] => let val (q, r) = checkNum ("ftruncate", N.ftruncate (x, y)) in C.setValues2 (q, r) end
                   | _ => sigProg "ftruncate: expected 1 or 2 arguments"),
    ("fround", fn [x] => let val (q, r) = checkNum ("fround", N.fround (x, V.Fixnum 1)) in C.setValues2 (q, r) end
                | [x, y] => let val (q, r) = checkNum ("fround", N.fround (x, y)) in C.setValues2 (q, r) end
                | _ => sigProg "fround: expected 1 or 2 arguments"),
    ("mod", fn [x, y] => checkNum ("mod", N.modOp (x, y)) | _ => sigProg "mod: expected 2 arguments"),
    ("rem", fn [x, y] => checkNum ("rem", N.remOp (x, y)) | _ => sigProg "rem: expected 2 arguments"),
    ("ash", fn [a, b] => checkNum ("ash", N.ash (a, b)) | _ => sigProg "ash: expected 2 arguments"),
    ("boole", fn [opV, a, b] => checkNum ("boole", N.boole (needInt ("boole", opV), a, b)) | _ => sigProg "boole: expected 3 arguments"),
    ("logand", fn xs => checkNum ("logand", N.logand xs)),
    ("logior", fn xs => checkNum ("logior", N.logior xs)),
    ("logxor", fn xs => checkNum ("logxor", N.logxor xs)),
    ("logeqv", fn xs => checkNum ("logeqv", N.logeqv xs)),
    ("lognand", fn [a, b] => checkNum ("lognand", N.lognand (a, b)) | _ => sigProg "lognand: expected 2 arguments"),
    ("lognor", fn [a, b] => checkNum ("lognor", N.lognor (a, b)) | _ => sigProg "lognor: expected 2 arguments"),
    ("logandc1", fn [a, b] => checkNum ("logandc1", N.logandc1 (a, b)) | _ => sigProg "logandc1: expected 2 arguments"),
    ("logandc2", fn [a, b] => checkNum ("logandc2", N.logandc2 (a, b)) | _ => sigProg "logandc2: expected 2 arguments"),
    ("logorc1", fn [a, b] => checkNum ("logorc1", N.logorc1 (a, b)) | _ => sigProg "logorc1: expected 2 arguments"),
    ("logorc2", fn [a, b] => checkNum ("logorc2", N.logorc2 (a, b)) | _ => sigProg "logorc2: expected 2 arguments"),
    ("lognot", fn [x] => checkNum ("lognot", N.lognot x) | _ => sigProg "lognot: expected 1 argument"),
    ("logtest", fn [a, b] => V.boolVal (checkNum ("logtest", N.logtest (a, b))) | _ => sigProg "logtest: expected 2 arguments"),
    ("logbitp", fn [i, n] => V.boolVal (checkNum ("logbitp", N.logbitp (i, n))) | _ => sigProg "logbitp: expected 2 arguments"),
    ("logcount", fn [n] => checkNum ("logcount", N.logcount n) | _ => sigProg "logcount: expected 1 argument"),
    ("integer-length", fn [n] => checkNum ("integer-length", N.integerLength n) | _ => sigProg "integer-length: expected 1 argument"),
    ("ldb", fn [sz, pos, n] => checkNum ("ldb", N.ldb (needInt ("ldb", sz), needInt ("ldb", pos), n)) | _ => sigProg "ldb: expected 3 arguments"),
    ("ldb-test", fn [sz, pos, n] => V.boolVal (checkNum ("ldb-test", N.ldbTest (needInt ("ldb-test", sz), needInt ("ldb-test", pos), n))) | _ => sigProg "ldb-test: expected 3 arguments"),
    ("mask-field", fn [sz, pos, n] => checkNum ("mask-field", N.maskField (needInt ("mask-field", sz), needInt ("mask-field", pos), n)) | _ => sigProg "mask-field: expected 3 arguments"),
    ("dpb", fn [nb, sz, pos, n] => checkNum ("dpb", N.dpb (nb, needInt ("dpb", sz), needInt ("dpb", pos), n)) | _ => sigProg "dpb: expected 4 arguments"),
    ("deposit-field", fn [nb, sz, pos, n] => checkNum ("deposit-field", N.depositField (nb, needInt ("deposit-field", sz), needInt ("deposit-field", pos), n)) | _ => sigProg "deposit-field: expected 4 arguments"),
    ("numerator", fn [x] => checkNum ("numerator", N.numerator x) | _ => sigProg "numerator: expected 1 argument"),
    ("denominator", fn [x] => checkNum ("denominator", N.denominator x) | _ => sigProg "denominator: expected 1 argument"),
    ("realpart", fn [x] => checkNum ("realpart", N.realpart x) | _ => sigProg "realpart: expected 1 argument"),
    ("imagpart", fn [x] => checkNum ("imagpart", N.imagpart x) | _ => sigProg "imagpart: expected 1 argument"),
    ("complex", fn [re] => checkNum ("complex", N.complex (re, NONE)) | [re, im] => checkNum ("complex", N.complex (re, SOME im)) | _ => sigProg "complex: expected 1 or 2 arguments"),
    ("float", fn [x] => checkNum ("float", N.floatConv (x, NONE)) | [x, p] => checkNum ("float", N.floatConv (x, SOME p)) | _ => sigProg "float: expected 1 or 2 arguments"),
    ("rational", fn [x] => checkNum ("rational", N.rational x) | _ => sigProg "rational: expected 1 argument"),
    ("rationalize", fn [x] => checkNum ("rationalize", N.rationalize x) | _ => sigProg "rationalize: expected 1 argument"),
    ("sqrt", fn [x] => checkNum ("sqrt", N.sqrt x) | _ => sigProg "sqrt: expected 1 argument"),
    ("expt", fn [b, e] => checkNum ("expt", N.expt (b, e)) | _ => sigProg "expt: expected 2 arguments"),
    ("exp", fn [x] => checkNum ("exp", N.exp x) | _ => sigProg "exp: expected 1 argument"),
    ("log", fn [x] => checkNum ("log", N.ln (x, NONE)) | [x, b] => checkNum ("log", N.ln (x, SOME b)) | _ => sigProg "log: expected 1 or 2 arguments"),
    ("sin", fn [x] => checkNum ("sin", N.sin x) | _ => sigProg "sin: expected 1 argument"),
    ("cos", fn [x] => checkNum ("cos", N.cos x) | _ => sigProg "cos: expected 1 argument"),
    ("tan", fn [x] => checkNum ("tan", N.tan x) | _ => sigProg "tan: expected 1 argument"),
    ("asin", fn [x] => checkNum ("asin", N.asin x) | _ => sigProg "asin: expected 1 argument"),
    ("acos", fn [x] => checkNum ("acos", N.acos x) | _ => sigProg "acos: expected 1 argument"),
    ("atan", fn [x] => checkNum ("atan", N.atan1 x) | [y, x] => checkNum ("atan", N.atan2 (y, x)) | _ => sigProg "atan: expected 1 or 2 arguments"),
    ("sinh", fn [x] => checkNum ("sinh", N.sinh x) | _ => sigProg "sinh: expected 1 argument"),
    ("cosh", fn [x] => checkNum ("cosh", N.cosh x) | _ => sigProg "cosh: expected 1 argument"),
    ("tanh", fn [x] => checkNum ("tanh", N.tanh x) | _ => sigProg "tanh: expected 1 argument"),
    ("asinh", fn [x] => checkNum ("asinh", N.asinh x) | _ => sigProg "asinh: expected 1 argument"),
    ("acosh", fn [x] => checkNum ("acosh", N.acosh x) | _ => sigProg "acosh: expected 1 argument"),
    ("atanh", fn [x] => checkNum ("atanh", N.atanh x) | _ => sigProg "atanh: expected 1 argument"),
    ("decode-float", fn [x] => let val (s, e, sg) = checkNum ("decode-float", N.decodeFloat x) in C.setValues3 (s, e, sg) end | _ => sigProg "decode-float: expected 1 argument"),
    ("integer-decode-float", fn [x] => let val (m, e, sg) = checkNum ("integer-decode-float", N.integerDecodeFloat x) in C.setValues3 (m, e, sg) end | _ => sigProg "integer-decode-float: expected 1 argument"),
    ("scale-float", fn [f, k] => checkNum ("scale-float", N.scaleFloat (f, k)) | _ => sigProg "scale-float: expected 2 arguments"),
    ("float-radix", fn [f] => checkNum ("float-radix", N.floatRadix f) | _ => sigProg "float-radix: expected 1 argument"),
    ("float-sign", fn [f] => checkNum ("float-sign", N.floatSign (f, NONE)) | [f1, f2] => checkNum ("float-sign", N.floatSign (f1, SOME f2)) | _ => sigProg "float-sign: expected 1 or 2 arguments"),
    ("float-digits", fn [f] => checkNum ("float-digits", N.floatDigits f) | _ => sigProg "float-digits: expected 1 argument"),
    ("float-precision", fn [f] => checkNum ("float-precision", N.floatPrecision f) | _ => sigProg "float-precision: expected 1 argument"),
    ("random", fn [lim] => checkNum ("random", N.random (lim, resolveDynamicRandomState ()))
                | [lim, st] => checkNum ("random", N.random (lim, SOME st))
                | _ => sigProg "random: expected 1 or 2 arguments"),
    ("make-random-state", fn [] => checkNum ("make-random-state", N.makeRandomState (resolveDynamicRandomState ()))
                           | [V.Nil] => checkNum ("make-random-state", N.makeRandomState (resolveDynamicRandomState ()))
                           | [st] => checkNum ("make-random-state", N.makeRandomState (SOME st))
                           | _ => sigProg "make-random-state: expected 0 or 1 arguments"),
    ("%random-state-to-string", fn [V.RandomState r] => V.makeString (Random.toString (!r))
                                 | [v] => sigType ("%random-state-to-string: expected random-state", v, "RANDOM-STATE")
                                 | _ => sigProg "%random-state-to-string: expected 1 argument"),
    ("%make-random-state-from-string", fn [v] =>
                                         let val s = needStr ("%make-random-state-from-string", v) in
                                           case Random.fromString s of
                                             SOME g => V.RandomState (ref g)
                                           | NONE => sigCtrl ("invalid random-state string: " ^ s)
                                         end
                                       | _ => sigProg "%make-random-state-from-string: expected 1 argument"),
    ("%float-shortest-digits", fn [V.SFloat f] =>
                                 let val (d, e) = N.floatShortestDigits (true, f) in
                                   V.cons (V.makeString d, V.Fixnum e)
                                 end
                                | [V.DFloat f] =>
                                 let val (d, e) = N.floatShortestDigits (false, f) in
                                   V.cons (V.makeString d, V.Fixnum e)
                                 end
                                | [v] => sigType ("%float-shortest-digits: expected float", v, "FLOAT")
                                | _ => sigProg "%float-shortest-digits: expected 1 argument"),

    (* Characters & strings *)
    ("char-code", fn [v] => V.Fixnum (needChar ("char-code", v)) | _ => sigProg "char-code: expected 1 argument"),
    ("code-char", fn [v] =>
                    (case V.valToIntInf v of
                       SOME z =>
                         (let val n = IntInf.toInt z in
                            if Utf8.isScalar n then V.Char n else V.Nil
                          end handle Overflow => V.Nil)
                     | NONE => sigType ("code-char: expected integer", v, "INTEGER"))
                   | _ => sigProg "code-char: expected 1 argument"),
    ("char=", fn xs =>
                 let
                   val cps = List.map (fn c => needChar ("char=", c)) xs
                   fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a = b andalso lp r
                 in
                   if List.null cps then sigProg "char=: expected at least 1 argument" else V.boolVal (lp cps)
                 end),
    ("char<", fn xs =>
                 let
                   val cps = List.map (fn c => needChar ("char<", c)) xs
                   fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a < b andalso lp r
                 in
                   if List.null cps then sigProg "char<: expected at least 1 argument" else V.boolVal (lp cps)
                 end),
    ("char>", fn xs =>
                 let
                   val cps = List.map (fn c => needChar ("char>", c)) xs
                   fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a > b andalso lp r
                 in
                   if List.null cps then sigProg "char>: expected at least 1 argument" else V.boolVal (lp cps)
                 end),
    ("char<=", fn xs =>
                  let
                    val cps = List.map (fn c => needChar ("char<=", c)) xs
                    fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a <= b andalso lp r
                  in
                    if List.null cps then sigProg "char<=: expected at least 1 argument" else V.boolVal (lp cps)
                  end),
    ("char>=", fn xs =>
                  let
                    val cps = List.map (fn c => needChar ("char>=", c)) xs
                    fun lp [] = true | lp [_] = true | lp (a :: (r as b :: _)) = a >= b andalso lp r
                  in
                    if List.null cps then sigProg "char>=: expected at least 1 argument" else V.boolVal (lp cps)
                  end),
    ("char-upcase", fn [v] => V.Char (clCharUpcase (needChar ("char-upcase", v))) | _ => sigProg "char-upcase: expected 1 argument"),
    ("char-downcase", fn [v] => V.Char (clCharDowncase (needChar ("char-downcase", v))) | _ => sigProg "char-downcase: expected 1 argument"),
    ("char", fn [V.Arr a, idx] =>
               if A.isString a then A.aref (a, [needInt ("char", idx)])
               else sigType ("char: expected string", V.Arr a, "STRING")
              | [x, _] => sigType ("char: expected string", x, "STRING")
              | _ => sigProg "char: expected 2 arguments"),
    ("schar", fn [V.Arr a, idx] =>
                if A.isString a andalso A.isSimpleArray a then A.aref (a, [needInt ("schar", idx)])
                else sigType ("schar: expected simple-string", V.Arr a, "SIMPLE-STRING")
               | [x, _] => sigType ("schar: expected simple-string", x, "SIMPLE-STRING")
               | _ => sigProg "schar: expected 2 arguments"),
    ("set-char", fn [V.Arr a, idx, ch] =>
                   if A.isString a then A.aset (a, [needInt ("set-char", idx)], ch)
                   else sigType ("set-char: expected string", V.Arr a, "STRING")
                  | [x, _, _] => sigType ("set-char: expected string", x, "STRING")
                  | _ => sigProg "set-char: expected 3 arguments"),
    ("make-string", fn (sz :: rest) =>
                      let
                        val n = needInt ("make-string", sz)
                        val () = if n < 0 then sigType ("make-string: size must be non-negative", sz, "UNSIGNED-BYTE") else ()
                      in
                        case rest of
                          [] => V.Arr (A.makeString (n, Char.ord #" "))
                        | [V.Char cp] => V.Arr (A.makeString (n, cp))
                        | kws =>
                            let
                              val pairs = parseCheckedKws ("make-string", ["INITIAL-ELEMENT", "ELEMENT-TYPE"], kws)
                              val ieOpt = lookupFirstKw (pairs, "INITIAL-ELEMENT")
                              val isNilElem =
                                case lookupFirstKw (pairs, "ELEMENT-TYPE") of
                                  NONE => false
                                | SOME etV =>
                                    let val (sub, _) = St.subtypep (etV, V.internCl "CHARACTER") in
                                      if sub then
                                        upgradedValToElemType (St.upgradedArrayElementType etV) = V.ElemNil
                                      else sigType ("make-string: :element-type must be subtype of CHARACTER", etV, "TYPE-SPECIFIER")
                                    end
                            in
                              if isNilElem then
                                (case ieOpt of
                                   SOME ieV => sigType ("make-string: cannot supply :initial-element for element-type NIL", ieV, "NIL")
                                 | NONE =>
                                     V.Arr (A.makeArray {
                                       dims = [n],
                                       elemType = V.ElemNil,
                                       initialElement = NONE,
                                       initialContents = NONE,
                                       fillPtr = NONE,
                                       adjustable = false,
                                       displacedTo = NONE,
                                       displacedOffset = 0
                                     }))
                              else
                                let
                                  val fillCp =
                                    case ieOpt of
                                      NONE => Char.ord #" "
                                    | SOME chV => needChar ("make-string", chV)
                                in
                                  V.Arr (A.makeString (n, fillCp))
                                end
                            end
                      end
                     | [] => sigProg "make-string: expected at least 1 argument"),
    ("string=", fn (s1 :: s2 :: kws) =>
                   let
                     val (c1, s1i, e1i, c2, s2i, e2i) = parseStringRangeArgs ("string=", s1, s2, kws)
                     val n = e1i - s1i
                     fun lp k = k >= n orelse (Vector.sub (c1, s1i + k) = Vector.sub (c2, s2i + k) andalso lp (k + 1))
                   in
                     V.boolVal (n = e2i - s2i andalso lp 0)
                   end
                  | _ => sigProg "string=: expected at least 2 arguments"),
    ("string-equal", fn (s1 :: s2 :: kws) =>
                        let
                          val (c1, s1i, e1i, c2, s2i, e2i) = parseStringRangeArgs ("string-equal", s1, s2, kws)
                          val n = e1i - s1i
                          fun lp k =
                            k >= n orelse
                            (clCharUpcase (Vector.sub (c1, s1i + k)) =
                             clCharUpcase (Vector.sub (c2, s2i + k)) andalso lp (k + 1))
                        in
                          V.boolVal (n = e2i - s2i andalso lp 0)
                        end
                       | _ => sigProg "string-equal: expected at least 2 arguments"),
    ("string-upcase", fn (s :: kws) =>
                        let
                          val (cps, si, ei) = parseOneStringRange ("string-upcase", s, kws)
                          val len = Vector.length cps
                          val out = List.tabulate (len, fn i =>
                            let val c = Vector.sub (cps, i) in
                              if i >= si andalso i < ei then clCharUpcase c else c
                            end)
                        in
                          V.makeString (Utf8.implode out)
                        end
                       | [] => sigProg "string-upcase: expected at least 1 argument"),
    ("string-downcase", fn (s :: kws) =>
                          let
                            val (cps, si, ei) = parseOneStringRange ("string-downcase", s, kws)
                            val len = Vector.length cps
                            val out = List.tabulate (len, fn i =>
                              let val c = Vector.sub (cps, i) in
                                if i >= si andalso i < ei then clCharDowncase c else c
                              end)
                          in
                            V.makeString (Utf8.implode out)
                          end
                         | [] => sigProg "string-downcase: expected at least 1 argument"),
    ("concatenate-strings", fn xs => V.makeString (String.concat (List.map (fn s => needStr ("concatenate-strings", s)) xs))),

    (* Symbols *)
    ("symbol-name", fn [v] =>
                      (case V.resolveSym v of
                         SOME s => V.makeString (ClSym.name s)
                       | NONE => sigType ("symbol-name: expected symbol", v, "SYMBOL"))
                     | _ => sigProg "symbol-name: expected 1 argument"),
    ("symbol-package", fn [v] =>
                         (case V.resolveSym v of
                            SOME s =>
                              (case ClSym.homePkgId s of
                                 NONE => V.Nil
                               | SOME pid =>
                                   case List.find (fn p => ClPackage.packageId p = pid) (ClPackage.listAllPackages V.pkgRegistry) of
                                     SOME p => V.Pkg p
                                   | NONE => V.Nil)
                          | NONE => sigType ("symbol-package: expected symbol", v, "SYMBOL"))
                        | _ => sigProg "symbol-package: expected 1 argument"),
    ("make-symbol", fn [v] => V.makeUninterned (needStr ("make-symbol", v)) | _ => sigProg "make-symbol: expected 1 argument"),
    ("intern", fn args =>
      let
        val (strV, pkgOpt) =
          case args of
            [sv] => (sv, NONE)
          | [sv, pv] => (sv, SOME pv)
          | _ => sigProg "intern: expected 1 or 2 arguments"
        val nameStr = needStr ("intern", strV)
        val pkg =
          case pkgOpt of
            NONE =>
              (case V.internCl "*PACKAGE*" of
                 V.Sym cell =>
                   (case Sp.getSpecialVal cell of
                      SOME (V.Pkg p) => p
                    | _ => ClPackage.clUserPackage V.pkgRegistry)
               | _ => ClPackage.clUserPackage V.pkgRegistry)
          | SOME pv =>
              (case pv of
                 V.Pkg p => p
               | V.Char cp =>
                   let val nm = Utf8.implode [cp] in
                     case ClPackage.findPackage (V.pkgRegistry, nm) of
                       SOME p => p
                     | NONE => C.error (C.makeSimpleCondition ("PACKAGE-ERROR", "No package named " ^ nm, [("PACKAGE", pv)]))
                   end
               | V.Arr a =>
                   if A.isString a then
                     let val nm = A.stringToUtf8 a in
                       case ClPackage.findPackage (V.pkgRegistry, nm) of
                         SOME p => p
                       | NONE => C.error (C.makeSimpleCondition ("PACKAGE-ERROR", "No package named " ^ nm, [("PACKAGE", pv)]))
                     end
                   else sigType ("intern: invalid package designator", pv, "(OR PACKAGE STRING SYMBOL CHARACTER)")
               | _ =>
                   (case V.resolveSym pv of
                      SOME s =>
                        let val nm = ClSym.name s in
                          case ClPackage.findPackage (V.pkgRegistry, nm) of
                            SOME p => p
                          | NONE => C.error (C.makeSimpleCondition ("PACKAGE-ERROR", "No package named " ^ nm, [("PACKAGE", pv)]))
                        end
                    | NONE => sigType ("intern: invalid package designator", pv, "(OR PACKAGE STRING SYMBOL CHARACTER)")))
        val (sym, stOpt) =
          (ClPackage.intern (V.pkgRegistry, nameStr, pkg))
          handle ClPackage.PackageError {message, ...} =>
            C.error (C.makeSimpleCondition ("PACKAGE-ERROR", message, []))
        val stVal =
          case stOpt of
            NONE => V.Nil
          | SOME ClPackage.Internal => V.internKw "INTERNAL"
          | SOME ClPackage.External => V.internKw "EXTERNAL"
          | SOME ClPackage.Inherited => V.internKw "INHERITED"
      in
        C.setValues2 (V.symToVal sym, stVal)
      end),
    ("gensym", fn args =>
                 let
                   val cntSym = #1 (ClPackage.intern (V.pkgRegistry, "*GENSYM-COUNTER*", ClPackage.clPackage V.pkgRegistry))
                   val () = ClSym.setSpecial (cntSym, true)
                   val cntCell = ClSym.cellOf (V.symRegistry, cntSym)
                   fun readAndBumpCounter () =
                     let
                       val curVal =
                         case Sp.getSpecialVal cntCell of
                           SOME cv => cv
                         | NONE => V.Fixnum 0
                       val z =
                         case V.valToIntInf curVal of
                           SOME n =>
                             if n >= 0 then n
                             else sigType ("gensym: *gensym-counter* must be a non-negative integer", curVal, "UNSIGNED-BYTE")
                         | NONE => sigType ("gensym: *gensym-counter* must be a non-negative integer", curVal, "UNSIGNED-BYTE")
                     in
                       ignore (Sp.setSpecialVal (cntCell, V.intInfToVal (z + 1)));
                       z
                     end
                 in
                   case args of
                     [] =>
                       let val z = readAndBumpCounter () in
                         V.symToVal (ClSym.makeSymbol ("G" ^ IntInf.toString z))
                       end
                   | [v] =>
                       (case V.valToIntInf v of
                          SOME z =>
                            if z >= 0 then V.symToVal (ClSym.makeSymbol ("G" ^ IntInf.toString z))
                            else sigType ("gensym: expected string or non-negative integer", v, "(OR STRING UNSIGNED-BYTE)")
                        | NONE =>
                            (case v of
                               V.Arr a =>
                                 if A.isString a then
                                   let val z = readAndBumpCounter () in
                                     V.symToVal (ClSym.makeSymbol (A.stringToUtf8 a ^ IntInf.toString z))
                                   end
                                 else sigType ("gensym: expected string or non-negative integer", v, "(OR STRING UNSIGNED-BYTE)")
                             | _ => sigType ("gensym: expected string or non-negative integer", v, "(OR STRING UNSIGNED-BYTE)")))
                   | _ => sigProg "gensym: expected 0 or 1 arguments"
                 end),
    ("get", fn [symVal, indVal] => callPrim ("get", [symVal, indVal, V.Nil])
             | [symVal, indVal, defVal] =>
                 let
                   val cell = needSymCell ("get", symVal)
                   val ind = case V.resolveSym indVal of SOME s => s | NONE => sigType ("get: indicator must be symbol", indVal, "SYMBOL")
                 in
                   case ClSym.getProp (V.symRegistry, ClSym.cellSym cell, ind) of
                     SOME v => v
                   | NONE => defVal
                 end
             | _ => sigProg "get: expected 2 or 3 arguments"),
    ("put", fn [symVal, indVal, valV] =>
                 let
                   val cell = needSymCell ("put", symVal)
                   val ind = case V.resolveSym indVal of SOME s => s | NONE => sigType ("put: indicator must be symbol", indVal, "SYMBOL")
                 in
                   ClSym.putProp (V.symRegistry, ClSym.cellSym cell, ind, valV)
                 end
             | _ => sigProg "put: expected 3 arguments"),
    ("remprop", fn [symVal, indVal] =>
                 let
                   val cell = needSymCell ("remprop", symVal)
                   val ind = case V.resolveSym indVal of SOME s => s | NONE => sigType ("remprop: indicator must be symbol", indVal, "SYMBOL")
                 in
                   V.boolVal (ClSym.remProp (V.symRegistry, ClSym.cellSym cell, ind))
                 end
             | _ => sigProg "remprop: expected 2 arguments"),
    ("symbol-plist", fn [symVal] =>
                       let val cell = needSymCell ("symbol-plist", symVal) in
                         List.foldr (fn ((k, v), acc) => V.cons (V.symToVal k, V.cons (v, acc)))
                           V.Nil (ClSym.symbolPlist (V.symRegistry, ClSym.cellSym cell))
                       end
                      | _ => sigProg "symbol-plist: expected 1 argument"),
    ("set-symbol-plist", fn [symVal, plistVal] =>
                           let
                             val cell = needSymCell ("set-symbol-plist", symVal)
                             val items = needList ("set-symbol-plist", plistVal)
                             fun pairs [] = []
                               | pairs [k] = sigProg ("set-symbol-plist: odd plist (" ^ Strm.formatSimple k ^ ")")
                               | pairs (k :: v :: rest) =
                                   case V.resolveSym k of
                                     SOME s => (s, v) :: pairs rest
                                   | NONE => sigType ("set-symbol-plist: indicator must be symbol", k, "SYMBOL")
                           in
                             ClSym.setSymbolPlist (V.symRegistry, ClSym.cellSym cell, pairs items);
                             plistVal
                           end
                          | _ => sigProg "set-symbol-plist: expected 2 arguments"),

    (* Arrays, vectors, bit-vectors *)
    ("vector", fn xs => V.Arr (A.makeVector xs)),
    ("svref", fn [v as V.Arr a, idx] =>
                  if A.isVector a andalso A.isSimpleArray a andalso A.elemType a = V.ElemT andalso not (isStructInstanceArr a) then
                    A.aref (a, [needInt ("svref", idx)])
                  else sigType ("svref: expected simple-vector", v, "SIMPLE-VECTOR")
               | [x, _] => sigType ("svref: expected simple-vector", x, "SIMPLE-VECTOR")
               | _ => sigProg "svref: expected 2 arguments"),
    ("set-svref", fn [v as V.Arr a, idx, valV] =>
                      if A.isVector a andalso A.isSimpleArray a andalso A.elemType a = V.ElemT andalso not (isStructInstanceArr a) then
                        A.aset (a, [needInt ("set-svref", idx)], valV)
                      else sigType ("(setf svref): expected simple-vector", v, "SIMPLE-VECTOR")
                   | [x, _, _] => sigType ("(setf svref): expected simple-vector", x, "SIMPLE-VECTOR")
                   | _ => sigProg "set-svref: expected 3 arguments"),
    ("aref", fn (x :: subs) => A.aref (needArray ("aref", x), List.map (fn s => needInt ("aref", s)) subs)
              | _ => sigProg "aref: expected at least 1 argument"),
    ("set-aref", fn (x :: rest) =>
                   let val a = needArray ("(setf aref)", x) in
                     case List.rev rest of
                       v :: revSubs => A.aset (a, List.map (fn s => needInt ("set-aref", s)) (List.rev revSubs), v)
                     | [] => sigProg "set-aref: missing value"
                   end
                  | _ => sigProg "set-aref: expected at least 2 arguments"),
    ("make-array", fn (dimsVal :: kws) =>
                     let
                       val dims =
                         case dimsVal of
                           V.Fixnum n =>
                             if n < 0 then sigType ("make-array: negative dimension", dimsVal, "UNSIGNED-BYTE")
                             else [n]
                         | V.Nil => []
                         | V.Cons _ =>
                             List.map (fn d =>
                               let val n = needInt ("make-array", d) in
                                 if n < 0 then sigType ("make-array: negative dimension", d, "UNSIGNED-BYTE")
                                 else n
                               end) (needList ("make-array", dimsVal))
                         | _ => sigType ("make-array: invalid dimensions", dimsVal, "(OR UNSIGNED-BYTE LIST)")
                       val pairs =
                         parseCheckedKws ("make-array",
                           ["ELEMENT-TYPE", "INITIAL-ELEMENT", "INITIAL-CONTENTS",
                            "ADJUSTABLE", "FILL-POINTER", "DISPLACED-TO", "DISPLACED-INDEX-OFFSET"],
                           kws)
                       val elemType =
                         case lookupFirstKw (pairs, "ELEMENT-TYPE") of
                           NONE => V.ElemT
                         | SOME etV => upgradedValToElemType (St.upgradedArrayElementType etV)
                       val initElem = lookupFirstKw (pairs, "INITIAL-ELEMENT")
                       val initCont = lookupFirstKw (pairs, "INITIAL-CONTENTS")
                       val () =
                         if Option.isSome initElem andalso Option.isSome initCont then
                           sigProg "make-array: cannot supply both :initial-element and :initial-contents"
                         else ()
                       val adj =
                         case lookupFirstKw (pairs, "ADJUSTABLE") of
                           NONE => false
                         | SOME v => V.isTruthy v
                       val total = List.foldl op* 1 dims
                       val fillPtr =
                         case lookupFirstKw (pairs, "FILL-POINTER") of
                           NONE => NONE
                         | SOME V.Nil => NONE
                         | SOME (V.Fixnum fp) => SOME fp
                         | SOME v =>
                             if V.isTruthy v then
                               (case V.resolveSym v of
                                  SOME s =>
                                    if ClSym.isT s then SOME total
                                    else sigType ("make-array: invalid :fill-pointer", v, "(OR (MEMBER NIL T) UNSIGNED-BYTE)")
                                | NONE => sigType ("make-array: invalid :fill-pointer", v, "(OR (MEMBER NIL T) UNSIGNED-BYTE)"))
                             else NONE
                       val dispTo =
                         case lookupFirstKw (pairs, "DISPLACED-TO") of
                           NONE => NONE
                         | SOME V.Nil => NONE
                         | SOME (V.Arr da) => SOME da
                         | SOME v => sigType ("make-array: :displaced-to must be array or NIL", v, "(OR NULL ARRAY)")
                       val dispOff =
                         case lookupFirstKw (pairs, "DISPLACED-INDEX-OFFSET") of
                           NONE => 0
                         | SOME v =>
                             let val n = needInt ("make-array", v) in
                               if n < 0 then sigType ("make-array: negative :displaced-index-offset", v, "UNSIGNED-BYTE")
                               else n
                             end
                       val () =
                         if Option.isSome dispTo andalso (Option.isSome initElem orelse Option.isSome initCont) then
                           sigProg "make-array: cannot supply :initial-element or :initial-contents with :displaced-to"
                         else ()
                     in
                       V.Arr (A.makeArray {
                         dims = dims,
                         elemType = elemType,
                         initialElement = initElem,
                         initialContents = initCont,
                         fillPtr = fillPtr,
                         adjustable = adj,
                         displacedTo = dispTo,
                         displacedOffset = dispOff
                       })
                     end
                    | _ => sigProg "make-array: expected at least 1 argument"),
    ("array-dimension", fn [x, ax] => V.Fixnum (A.dimension (needArray ("array-dimension", x), needInt ("array-dimension", ax))) | _ => sigProg "array-dimension: expected 2 arguments"),
    ("array-dimensions", fn [x] => V.smlToList (List.map V.Fixnum (A.dimensions (needArray ("array-dimensions", x)))) | _ => sigProg "array-dimensions: expected 1 argument"),
    ("array-rank", fn [x] => V.Fixnum (A.rank (needArray ("array-rank", x))) | _ => sigProg "array-rank: expected 1 argument"),
    ("array-total-size", fn [x] => V.Fixnum (A.totalSize (needArray ("array-total-size", x))) | _ => sigProg "array-total-size: expected 1 argument"),
    ("array-element-type", fn [x] => arrayElemTypeToVal (A.elemType (needArray ("array-element-type", x))) | _ => sigProg "array-element-type: expected 1 argument"),
    ("upgraded-array-element-type", fn [sp] => St.upgradedArrayElementType sp | [sp, _] => St.upgradedArrayElementType sp | _ => sigProg "upgraded-array-element-type: expected 1 or 2 arguments"),
    ("adjustable-array-p", fn [x] => V.boolVal (A.adjustableP (needArray ("adjustable-array-p", x))) | _ => sigProg "adjustable-array-p: expected 1 argument"),
    ("array-has-fill-pointer-p", fn [x] => V.boolVal (A.hasFillPointer (needArray ("array-has-fill-pointer-p", x))) | _ => sigProg "array-has-fill-pointer-p: expected 1 argument"),
    ("array-displacement", fn [x] =>
                             let val (dt, off) = A.displacement (needArray ("array-displacement", x)) in
                               C.setValues2 (case dt of SOME t => V.Arr t | NONE => V.Nil, V.Fixnum off)
                             end
                            | _ => sigProg "array-displacement: expected 1 argument"),
    ("array-in-bounds-p", fn (x :: subs) =>
                            let
                              val a = needArray ("array-in-bounds-p", x)
                              val ds = A.dimensions a
                              val () = if List.length subs <> List.length ds then sigProg "array-in-bounds-p: rank mismatch" else ()
                              fun check ([], []) = true
                                | check (d :: drest, sv :: srest) =
                                    (case V.valToIntInf sv of
                                       SOME z =>
                                         IntInf.>= (z, IntInf.fromInt 0) andalso IntInf.< (z, IntInf.fromInt d)
                                         andalso check (drest, srest)
                                     | NONE => sigType ("array-in-bounds-p: expected integer subscript", sv, "INTEGER"))
                                | check _ = false
                            in
                              V.boolVal (check (ds, subs))
                            end
                           | [] => sigProg "array-in-bounds-p: expected at least 1 argument"),
    ("array-row-major-index", fn (x :: subs) =>
                                V.Fixnum (A.rowMajorIndex (needArray ("array-row-major-index", x), List.map (fn s => needInt ("array-row-major-index", s)) subs))
                               | [] => sigProg "array-row-major-index: expected at least 1 argument"),
    ("row-major-aref", fn [x, idx] => A.rowMajorAref (needArray ("row-major-aref", x), needInt ("row-major-aref", idx))
                        | _ => sigProg "row-major-aref: expected 2 arguments"),
    ("set-row-major-aref", fn [x, idx, v] => A.rowMajorAset (needArray ("(setf row-major-aref)", x), needInt ("set-row-major-aref", idx), v)
                            | _ => sigProg "set-row-major-aref: expected 3 arguments"),
    ("simple-vector-p", fn [V.Arr a] => V.boolVal (A.isVector a andalso A.isSimpleArray a andalso A.elemType a = V.ElemT andalso not (isStructInstanceArr a))
                         | [_] => V.Nil
                         | _ => sigProg "simple-vector-p: expected 1 argument"),
    ("simple-bit-vector-p", fn [V.Arr a] => V.boolVal (A.isBitVector a andalso A.isSimpleArray a)
                             | [_] => V.Nil
                             | _ => sigProg "simple-bit-vector-p: expected 1 argument"),
    ("simple-string-p", fn [V.Arr a] => V.boolVal (A.isString a andalso A.isSimpleArray a)
                         | [_] => V.Nil
                         | _ => sigProg "simple-string-p: expected 1 argument"),
    ("%bit-op", fn [opV, a1V, a2V, targetV] =>
                  let
                    val opCode = needInt ("%bit-op", opV)
                    val a1 = case a1V of V.Arr a => a | _ => sigType ("%bit-op: expected bit-array", a1V, "(ARRAY BIT)")
                    val a2 = case a2V of V.Arr a => a | _ => sigType ("%bit-op: expected bit-array", a2V, "(ARRAY BIT)")
                    val tgt =
                      case targetV of
                        V.Nil => A.BitFresh
                      | V.Arr d => A.BitInto d
                      | v =>
                          if V.isTruthy v andalso (case V.resolveSym v of SOME s => ClSym.isT s | NONE => false) then
                            A.BitInPlace
                          else sigType ("%bit-op: invalid target", v, "(OR (MEMBER NIL T) (ARRAY BIT))")
                  in
                    V.Arr (A.bitOp (opCode, a1, a2, tgt))
                  end
                 | _ => sigProg "%bit-op: expected 4 arguments"),
    ("%bit-not", fn [aV, targetV] =>
                   let
                     val a = case aV of V.Arr arr => arr | _ => sigType ("bit-not: expected bit-array", aV, "(ARRAY BIT)")
                     val tgt =
                       case targetV of
                         V.Nil => A.BitFresh
                       | V.Arr d => A.BitInto d
                       | v =>
                           if V.isTruthy v andalso (case V.resolveSym v of SOME s => ClSym.isT s | NONE => false) then
                             A.BitInPlace
                           else sigType ("bit-not: invalid target", v, "(OR (MEMBER NIL T) (ARRAY BIT))")
                   in
                     V.Arr (A.bitNot (a, tgt))
                   end
                  | _ => sigProg "%bit-not: expected 2 arguments"),
    ("fill-pointer", fn [V.Arr a] => V.Fixnum (A.fillPointer a) | [x] => sigType ("fill-pointer: expected array with fill-pointer", x, "(AND VECTOR (SATISFIES ARRAY-HAS-FILL-POINTER-P))") | _ => sigProg "fill-pointer: expected 1 argument"),
    ("set-fill-pointer", fn [V.Arr a, fp] => V.Fixnum (A.setFillPointer (a, needInt ("set-fill-pointer", fp))) | [x, _] => sigType ("set-fill-pointer: expected array with fill-pointer", x, "(AND VECTOR (SATISFIES ARRAY-HAS-FILL-POINTER-P))") | _ => sigProg "set-fill-pointer: expected 2 arguments"),
    ("vector-push", fn [v, V.Arr a] => (case A.vectorPush (v, a) of SOME i => V.Fixnum i | NONE => V.Nil) | [_, x] => sigType ("vector-push: expected vector with fill-pointer", x, "(AND VECTOR (SATISFIES ARRAY-HAS-FILL-POINTER-P))") | _ => sigProg "vector-push: expected 2 arguments"),
    ("vector-push-extend", fn [v, V.Arr a] => V.Fixnum (A.vectorPushExtend (v, a, NONE))
                           | [v, V.Arr a, ext] => V.Fixnum (A.vectorPushExtend (v, a, SOME (needInt ("vector-push-extend", ext))))
                           | [_, x] => sigType ("vector-push-extend: expected vector with fill-pointer", x, "(AND VECTOR (SATISFIES ARRAY-HAS-FILL-POINTER-P))")
                           | [_, x, _] => sigType ("vector-push-extend: expected vector with fill-pointer", x, "(AND VECTOR (SATISFIES ARRAY-HAS-FILL-POINTER-P))")
                           | _ => sigProg "vector-push-extend: expected 2 or 3 arguments"),
    ("vector-pop", fn [V.Arr a] => A.vectorPop a | [x] => sigType ("vector-pop: expected vector with fill-pointer", x, "(AND VECTOR (SATISFIES ARRAY-HAS-FILL-POINTER-P))") | _ => sigProg "vector-pop: expected 1 argument"),
    ("%adjust-array", fn [aVal, dimsVal, ieP, ieVal, icP, icVal, fpP, fpVal, dispToVal, dispOffVal] =>
                          let
                            val a = needArray ("adjust-array", aVal)
                            val dims =
                              case dimsVal of
                                V.Fixnum n => [n]
                              | V.Nil => []
                              | V.Cons _ => List.map (fn d => needInt ("%adjust-array", d)) (needList ("%adjust-array", dimsVal))
                              | _ => sigType ("%adjust-array: invalid dimensions", dimsVal, "(OR UNSIGNED-BYTE LIST)")
                            val dispTo =
                              case dispToVal of
                                V.Nil => NONE
                              | V.Arr da => SOME da
                              | _ => sigType ("%adjust-array: :displaced-to must be array", dispToVal, "(OR NULL ARRAY)")
                            val total = List.foldl op* 1 dims
                            val fpSpec =
                              if not (V.isTruthy fpP) then NONE
                              else
                                case fpVal of
                                  V.Nil => SOME NONE
                                | V.Fixnum fp => SOME (SOME fp)
                                | v =>
                                    if V.isTruthy v andalso (case V.resolveSym v of SOME s => ClSym.isT s | NONE => false) then
                                      SOME (SOME total)
                                    else sigType ("%adjust-array: invalid :fill-pointer", v, "(OR (MEMBER NIL T) UNSIGNED-BYTE)")
                          in
                            V.Arr (A.adjustArray (a, {
                              dims = dims,
                              initialElement = if V.isTruthy ieP then SOME ieVal else NONE,
                              initialContents = if V.isTruthy icP then SOME icVal else NONE,
                              fillPtr = fpSpec,
                              displacedTo = dispTo,
                              displacedOffset = needInt ("%adjust-array", dispOffVal)
                            }))
                          end
                       | _ => sigProg "%adjust-array: expected 10 arguments"),
    ("bit", fn (V.Arr a :: subs) =>
              if A.elemType a = V.ElemBit then A.aref (a, List.map (fn s => needInt ("bit", s)) subs)
              else sigType ("bit: expected bit-array", V.Arr a, "(ARRAY BIT)")
             | (x :: _) => sigType ("bit: expected bit-array", x, "(ARRAY BIT)")
             | _ => sigProg "bit: expected array and subscripts"),
    ("sbit", fn (V.Arr a :: subs) =>
               if A.elemType a = V.ElemBit andalso A.isSimpleArray a then A.aref (a, List.map (fn s => needInt ("sbit", s)) subs)
               else sigType ("sbit: expected simple-array of bit", V.Arr a, "(SIMPLE-ARRAY BIT)")
              | (x :: _) => sigType ("sbit: expected simple-array of bit", x, "(SIMPLE-ARRAY BIT)")
              | _ => sigProg "sbit: expected array and subscripts"),
    ("set-bit", fn (V.Arr a :: rest) =>
                  if A.elemType a <> V.ElemBit then sigType ("set-bit: expected bit-array", V.Arr a, "(ARRAY BIT)")
                  else
                    (case List.rev rest of
                       v :: revSubs => A.aset (a, List.map (fn s => needInt ("set-bit", s)) (List.rev revSubs), v)
                     | [] => sigProg "set-bit: missing value")
                 | (x :: _) => sigType ("set-bit: expected bit-array", x, "(ARRAY BIT)")
                 | _ => sigProg "set-bit: expected array and subscripts"),

    (* Hash tables *)
    ("make-hash-table", fn kws =>
                          let
                            val pairs =
                              parseCheckedKws ("make-hash-table", ["TEST", "SIZE", "REHASH-SIZE", "REHASH-THRESHOLD"], kws)
                            fun funOfCl name =
                              let val s = #1 (ClPackage.intern (V.pkgRegistry, name, ClPackage.clPackage V.pkgRegistry)) in
                                if ClSym.fboundp (V.symRegistry, s) then SOME (ClSym.symbolFunction (V.symRegistry, s))
                                else NONE
                              end
                            fun sameFn (v, name) =
                              case funOfCl name of
                                SOME fv => E.eq (v, fv)
                              | NONE => false
                            val test =
                              case lookupFirstKw (pairs, "TEST") of
                                NONE => V.HtEql
                              | SOME v =>
                                  if symNameEq (v, "EQ") orelse sameFn (v, "EQ") then V.HtEq
                                  else if symNameEq (v, "EQL") orelse sameFn (v, "EQL") then V.HtEql
                                  else if symNameEq (v, "EQUAL") orelse sameFn (v, "EQUAL") then V.HtEqual
                                  else if symNameEq (v, "EQUALP") orelse sameFn (v, "EQUALP") then V.HtEqualp
                                  else sigType ("make-hash-table: invalid :test", v, "(MEMBER EQ EQL EQUAL EQUALP)")
                            val size =
                              case lookupFirstKw (pairs, "SIZE") of
                                NONE => 16
                              | SOME v =>
                                  let val z = needIntInf ("make-hash-table", v) in
                                    if IntInf.< (z, IntInf.fromInt 0) then
                                      sigType ("make-hash-table: negative :size", v, "(INTEGER 0 *)")
                                    else
                                      (IntInf.toInt z handle Overflow => 65536)
                                  end
                            val (rehashSize, rehashSizeVal) =
                              case lookupFirstKw (pairs, "REHASH-SIZE") of
                                NONE => (1.5, SOME (V.SFloat (V.realToSingle 1.5)))
                              | SOME (v as V.Fixnum n) =>
                                  if n >= 1 then (Real.fromInt n, SOME v)
                                  else sigType ("make-hash-table: invalid :rehash-size", v, "(OR (INTEGER 1 *) (FLOAT (1.0) *))")
                              | SOME (v as V.Bignum z) =>
                                  if IntInf.>= (z, IntInf.fromInt 1) then (65536.0, SOME v)
                                  else sigType ("make-hash-table: invalid :rehash-size", v, "(OR (INTEGER 1 *) (FLOAT (1.0) *))")
                              | SOME (v as V.SFloat f) =>
                                  if Real.isFinite f andalso f > 1.0 then (f, SOME v)
                                  else sigType ("make-hash-table: invalid :rehash-size", v, "(OR (INTEGER 1 *) (FLOAT (1.0) *))")
                              | SOME (v as V.DFloat f) =>
                                  if Real.isFinite f andalso f > 1.0 then (f, SOME v)
                                  else sigType ("make-hash-table: invalid :rehash-size", v, "(OR (INTEGER 1 *) (FLOAT (1.0) *))")
                              | SOME v =>
                                  sigType ("make-hash-table: invalid :rehash-size", v, "(OR (INTEGER 1 *) (FLOAT (1.0) *))")
                            val rehashThresh =
                              case lookupFirstKw (pairs, "REHASH-THRESHOLD") of
                                NONE => 0.75
                              | SOME v =>
                                  let
                                    val r =
                                      case v of
                                        V.Fixnum n => Real.fromInt n
                                      | V.Bignum z => Rational.toReal (Rational.fromIntInf z)
                                      | V.Rat q => Rational.toReal q
                                      | V.SFloat f => f
                                      | V.DFloat f => f
                                      | _ => sigType ("make-hash-table: invalid :rehash-threshold", v, "(REAL 0 1)")
                                  in
                                    if Real.isFinite r andalso r >= 0.0 andalso r <= 1.0 then r
                                    else sigType ("make-hash-table: invalid :rehash-threshold", v, "(REAL 0 1)")
                                  end
                          in
                            V.HashTab (H.makeHashTable {
                              test = test,
                              size = size,
                              rehashSize = rehashSize,
                              rehashSizeVal = rehashSizeVal,
                              rehashThreshold = rehashThresh
                            })
                          end),
    ("gethash", fn [k, V.HashTab ht] =>
                   let val (res, found) = H.gethash (ht, k, V.Nil) in
                     C.setValues2 (res, V.boolVal found)
                   end
                 | [k, V.HashTab ht, defV] =>
                   let val (res, found) = H.gethash (ht, k, defV) in
                     C.setValues2 (res, V.boolVal found)
                   end
                 | [_, x] => sigType ("gethash: expected hash-table", x, "HASH-TABLE")
                 | [_, x, _] => sigType ("gethash: expected hash-table", x, "HASH-TABLE")
                 | _ => sigProg "gethash: expected 2 or 3 arguments"),
    ("set-gethash", fn [k, V.HashTab ht, v] => H.puthash (ht, k, v)
                     | [_, x, _] => sigType ("(setf gethash): expected hash-table", x, "HASH-TABLE")
                     | _ => sigProg "set-gethash: expected 3 arguments"),
    ("remhash", fn [k, V.HashTab ht] => V.boolVal (H.remhash (ht, k))
                 | [_, x] => sigType ("remhash: expected hash-table", x, "HASH-TABLE")
                 | _ => sigProg "remhash: expected 2 arguments"),
    ("clrhash", fn [V.HashTab ht] => V.HashTab (H.clrhash ht)
                 | [x] => sigType ("clrhash: expected hash-table", x, "HASH-TABLE")
                 | _ => sigProg "clrhash: expected 1 argument"),
    ("hash-table-count", fn [V.HashTab ht] => V.Fixnum (H.count ht)
                          | [x] => sigType ("hash-table-count: expected hash-table", x, "HASH-TABLE")
                          | _ => sigProg "hash-table-count: expected 1 argument"),
    ("hash-table-test", fn [V.HashTab ht] =>
                          (case H.test ht of
                             V.HtEq => V.internCl "EQ"
                           | V.HtEql => V.internCl "EQL"
                           | V.HtEqual => V.internCl "EQUAL"
                           | V.HtEqualp => V.internCl "EQUALP")
                         | [x] => sigType ("hash-table-test: expected hash-table", x, "HASH-TABLE")
                         | _ => sigProg "hash-table-test: expected 1 argument"),
    ("hash-table-size", fn [V.HashTab ht] => V.Fixnum (H.size ht)
                         | [x] => sigType ("hash-table-size: expected hash-table", x, "HASH-TABLE")
                         | _ => sigProg "hash-table-size: expected 1 argument"),
    ("hash-table-rehash-size", fn [V.HashTab ht] => H.rehashSizeVal ht
                                | [x] => sigType ("hash-table-rehash-size: expected hash-table", x, "HASH-TABLE")
                                | _ => sigProg "hash-table-rehash-size: expected 1 argument"),
    ("hash-table-rehash-threshold", fn [V.HashTab ht] => V.SFloat (V.realToSingle (H.rehashThreshold ht))
                                     | [x] => sigType ("hash-table-rehash-threshold: expected hash-table", x, "HASH-TABLE")
                                     | _ => sigProg "hash-table-rehash-threshold: expected 1 argument"),
    ("%ht-entries", fn [V.HashTab ht] =>
                      V.smlToList (List.map (fn (k, v) => V.cons (k, v)) (H.entries ht))
                     | [x] => sigType ("%ht-entries: expected hash-table", x, "HASH-TABLE")
                     | _ => sigProg "%ht-entries: expected 1 argument"),
    ("sxhash", fn [v] => V.Fixnum (E.sxhash v) | _ => sigProg "sxhash: expected 1 argument"),

    (* Output & environment *)
    ("write-to-string", fn [v] => V.makeString (Strm.formatSimple v) | _ => sigProg "write-to-string: expected 1 argument"),
    ("princ-to-string", fn [V.Arr a] =>
                          if A.isString a then V.makeString (A.stringToUtf8 a)
                          else V.makeString (Strm.formatSimple (V.Arr a))
                        | [v] => V.makeString (Strm.formatSimple v)
                        | _ => sigProg "princ-to-string: expected 1 argument"),
    ("prin1-to-string", fn [v] => V.makeString (Strm.formatSimple v) | _ => sigProg "prin1-to-string: expected 1 argument"),
    ("print", fn (v :: opt) =>
                let val s = needStreamOut (case opt of [] => NONE | [x] => SOME x | _ => sigProg "print: too many arguments") in
                  Strm.terpri s;
                  Strm.writeString (Strm.formatSimple v, s);
                  Strm.writeChar (32, s);
                  v
                end
               | _ => sigProg "print: expected 1 or 2 arguments"),
    ("prin1", fn (v :: opt) =>
                let val s = needStreamOut (case opt of [] => NONE | [x] => SOME x | _ => sigProg "prin1: too many arguments") in
                  Strm.writeString (Strm.formatSimple v, s);
                  v
                end
               | _ => sigProg "prin1: expected 1 or 2 arguments"),
    ("princ", fn (v :: opt) =>
                let val s = needStreamOut (case opt of [] => NONE | [x] => SOME x | _ => sigProg "princ: too many arguments") in
                  (case v of
                     V.Arr a =>
                       if A.isString a then Strm.writeString (A.stringToUtf8 a, s)
                       else Strm.writeString (Strm.formatSimple v, s)
                   | V.Char cp => Strm.writeChar (cp, s)
                   | _ => Strm.writeString (Strm.formatSimple v, s));
                  v
                end
               | _ => sigProg "princ: expected 1 or 2 arguments"),
    ("terpri", fn opt => (Strm.terpri (needStreamOut (case opt of [] => NONE | [x] => SOME x | _ => sigProg "terpri: too many arguments")); V.Nil)),
    ("fresh-line", fn opt => V.boolVal (Strm.freshLine (needStreamOut (case opt of [] => NONE | [x] => SOME x | _ => sigProg "fresh-line: too many arguments")))),
    ("write-char", fn (ch :: opt) =>
                     (Strm.writeChar (needChar ("write-char", ch), needStreamOut (case opt of [] => NONE | [x] => SOME x | _ => sigProg "write-char: too many arguments")); ch)
                    | _ => sigProg "write-char: expected 1 or 2 arguments"),
    ("write-string", fn (str :: opt) =>
                       (Strm.writeString (needStr ("write-string", str), needStreamOut (case opt of [] => NONE | [x] => SOME x | _ => sigProg "write-string: too many arguments")); str)
                      | _ => sigProg "write-string: expected 1 or 2 arguments"),
    ("write-line", fn (str :: opt) =>
                     (Strm.writeLine (needStr ("write-line", str), needStreamOut (case opt of [] => NONE | [x] => SOME x | _ => sigProg "write-line: too many arguments")); str)
                    | _ => sigProg "write-line: expected 1 or 2 arguments"),
    ("read-char", fn opt =>
                    let val s = needStreamIn (case opt of [] => NONE | [x] => SOME x | _ => sigProg "read-char: too many arguments") in
                      case Strm.readChar s of
                        SOME cp => V.Char cp
                      | NONE => sigEof (s, "End of file in read-char")
                    end),
    ("read-char-no-hang", fn opt =>
                            let val s = needStreamIn (case opt of [] => NONE | [x] => SOME x | _ => sigProg "read-char-no-hang: too many arguments") in
                              case Strm.readCharNoHang s of
                                {eof = true, ...} => sigEof (s, "End of file in read-char-no-hang")
                              | {eof = false, ch = NONE} => V.Nil
                              | {ch = SOME cp, ...} => V.Char cp
                            end),
    ("peek-char", fn opt =>
                    let
                      val (pt, strmOpt) =
                        case opt of
                          [] => (V.Nil, NONE)
                        | [pt0] => (pt0, NONE)
                        | [pt0, st] => (pt0, SOME st)
                        | _ => sigProg "peek-char: too many arguments"
                      val s = needStreamIn strmOpt
                    in
                      case Strm.peekChar (pt, s) of
                        SOME cp => V.Char cp
                      | NONE => sigEof (s, "End of file in peek-char")
                    end),
    ("unread-char", fn (ch :: opt) =>
                      let val s = needStreamIn (case opt of [] => NONE | [x] => SOME x | _ => sigProg "unread-char: too many arguments") in
                        Strm.unreadChar (needChar ("unread-char", ch), s);
                        V.Nil
                      end
                     | _ => sigProg "unread-char: expected 1 or 2 arguments"),
    ("listen", fn opt => V.boolVal (Strm.listen (needStreamIn (case opt of [] => NONE | [x] => SOME x | _ => sigProg "listen: too many arguments")))),
    ("clear-input", fn opt => (Strm.clearInput (needStreamIn (case opt of [] => NONE | [x] => SOME x | _ => sigProg "clear-input: too many arguments")); V.Nil)),
    ("finish-output", fn opt => (Strm.finishOutput (needStreamOut (case opt of [] => NONE | [x] => SOME x | _ => sigProg "finish-output: too many arguments")); V.Nil)),
    ("force-output", fn opt => (Strm.forceOutput (needStreamOut (case opt of [] => NONE | [x] => SOME x | _ => sigProg "force-output: too many arguments")); V.Nil)),
    ("clear-output", fn opt => (Strm.clearOutput (needStreamOut (case opt of [] => NONE | [x] => SOME x | _ => sigProg "clear-output: too many arguments")); V.Nil)),
    ("close", fn [V.Stream s] => V.boolVal (Strm.closeStream (s, false))
               | [V.Stream s, abortV] => V.boolVal (Strm.closeStream (s, V.isTruthy abortV))
               | [v] => sigType ("close: expected stream", v, "STREAM")
               | [v, _] => sigType ("close: expected stream", v, "STREAM")
               | _ => sigProg "close: expected 1 or 2 arguments"),
    ("input-stream-p", fn [v] => V.boolVal (Strm.inputStreamP (needStreamVal ("input-stream-p", v)))
                        | _ => sigProg "input-stream-p: expected 1 argument"),
    ("output-stream-p", fn [v] => V.boolVal (Strm.outputStreamP (needStreamVal ("output-stream-p", v)))
                         | _ => sigProg "output-stream-p: expected 1 argument"),
    ("open-stream-p", fn [v] => V.boolVal (Strm.openStreamP (needStreamVal ("open-stream-p", v)))
                       | _ => sigProg "open-stream-p: expected 1 argument"),
    ("interactive-stream-p", fn [v] => V.boolVal (Strm.interactiveStreamP (needStreamVal ("interactive-stream-p", v)))
                              | _ => sigProg "interactive-stream-p: expected 1 argument"),
    ("stream-element-type", fn [v] => Strm.streamElementType (needStreamVal ("stream-element-type", v))
                             | _ => sigProg "stream-element-type: expected 1 argument"),
    ("stream-external-format", fn [v] => Strm.streamExternalFormat (needStreamVal ("stream-external-format", v))
                                | _ => sigProg "stream-external-format: expected 1 argument"),
    ("make-string-input-stream", fn args =>
      (case args of
         [sv] => V.Stream (Strm.makeStringInputStream (needStr ("make-string-input-stream", sv), 0, NONE))
       | [sv, stv] => V.Stream (Strm.makeStringInputStream (needStr ("make-string-input-stream", sv), needInt ("make-string-input-stream", stv), NONE))
       | [sv, stv, V.Nil] => V.Stream (Strm.makeStringInputStream (needStr ("make-string-input-stream", sv), needInt ("make-string-input-stream", stv), NONE))
       | [sv, stv, env] => V.Stream (Strm.makeStringInputStream (needStr ("make-string-input-stream", sv), needInt ("make-string-input-stream", stv), SOME (needInt ("make-string-input-stream", env))))
       | _ => sigProg "make-string-input-stream: expected 1 to 3 arguments")),
    ("make-string-output-stream", fn _ => V.Stream (Strm.makeStringOutputStream ())),
    ("get-output-stream-string", fn [v] =>
      let
        val s = needStreamVal ("get-output-stream-string", v)
        val out = Strm.getOutputStreamString s
        val et = Strm.streamElementType s
      in
        if String.size out = 0 andalso upgradedValToElemType (St.upgradedArrayElementType et) = V.ElemNil then
          V.Arr (A.makeArray {
            dims = [0],
            elemType = V.ElemNil,
            initialElement = NONE,
            initialContents = NONE,
            fillPtr = NONE,
            adjustable = false,
            displacedTo = NONE,
            displacedOffset = 0
          })
        else
          V.makeString out
      end
                                  | _ => sigProg "get-output-stream-string: expected 1 argument"),
    ("make-synonym-stream", fn [v] => V.Stream (Strm.makeSynonymStream (needSymCell ("make-synonym-stream", v)))
                             | _ => sigProg "make-synonym-stream: expected 1 argument"),
    ("synonym-stream-symbol", fn [v] => Strm.synonymStreamSymbol (needStreamVal ("synonym-stream-symbol", v))
                               | _ => sigProg "synonym-stream-symbol: expected 1 argument"),
    ("make-broadcast-stream", fn args =>
      V.Stream (Strm.makeBroadcastStream (List.map (fn v => needStreamVal ("make-broadcast-stream", v)) args))),
    ("broadcast-stream-streams", fn [v] =>
      V.smlToList (List.map V.Stream (Strm.broadcastStreamStreams (needStreamVal ("broadcast-stream-streams", v))))
      | _ => sigProg "broadcast-stream-streams: expected 1 argument"),
    ("make-concatenated-stream", fn args =>
      V.Stream (Strm.makeConcatenatedStream (List.map (fn v => needStreamVal ("make-concatenated-stream", v)) args))),
    ("concatenated-stream-streams", fn [v] =>
      V.smlToList (List.map V.Stream (Strm.concatenatedStreamStreams (needStreamVal ("concatenated-stream-streams", v))))
      | _ => sigProg "concatenated-stream-streams: expected 1 argument"),
    ("make-two-way-stream", fn [inp, outp] =>
      V.Stream (Strm.makeTwoWayStream (needStreamVal ("make-two-way-stream", inp), needStreamVal ("make-two-way-stream", outp)))
      | _ => sigProg "make-two-way-stream: expected 2 arguments"),
    ("two-way-stream-input-stream", fn [v] => V.Stream (Strm.twoWayStreamInputStream (needStreamVal ("two-way-stream-input-stream", v)))
                                     | _ => sigProg "two-way-stream-input-stream: expected 1 argument"),
    ("two-way-stream-output-stream", fn [v] => V.Stream (Strm.twoWayStreamOutputStream (needStreamVal ("two-way-stream-output-stream", v)))
                                      | _ => sigProg "two-way-stream-output-stream: expected 1 argument"),
    ("make-echo-stream", fn [inp, outp] =>
      V.Stream (Strm.makeEchoStream (needStreamVal ("make-echo-stream", inp), needStreamVal ("make-echo-stream", outp)))
      | _ => sigProg "make-echo-stream: expected 2 arguments"),
    ("echo-stream-input-stream", fn [v] => V.Stream (Strm.echoStreamInputStream (needStreamVal ("echo-stream-input-stream", v)))
                                  | _ => sigProg "echo-stream-input-stream: expected 1 argument"),
    ("echo-stream-output-stream", fn [v] => V.Stream (Strm.echoStreamOutputStream (needStreamVal ("echo-stream-output-stream", v)))
                                   | _ => sigProg "echo-stream-output-stream: expected 1 argument"),
    ("read-byte", fn [v] =>
      let val s = needStreamVal ("read-byte", v) in
        case Strm.readByteInt s of
          SOME z => V.intInfToVal z
        | NONE => sigEof (s, "End of file in read-byte")
      end
      | _ => sigProg "read-byte: expected 1 argument"),
    ("write-byte", fn [bv, sv] =>
      let
        val z = needIntInf ("write-byte", bv)
        val s = needStreamVal ("write-byte", sv)
      in
        Strm.writeByteInt (z, s);
        bv
      end
      | _ => sigProg "write-byte: expected 2 arguments"),
    ("file-length", fn [v] =>
      (case Strm.fileLength (needStreamVal ("file-length", v)) of
         SOME z => V.intInfToVal z
       | NONE => V.Nil)
      | _ => sigProg "file-length: expected 1 argument"),
    ("file-position", fn [v] =>
      (case Strm.filePositionGet (needStreamVal ("file-position", v)) of
         SOME z => V.intInfToVal z
       | NONE => V.Nil)
      | [v, pos] => V.boolVal (Strm.filePositionSet (needStreamVal ("file-position", v), pos))
      | _ => sigProg "file-position: expected 1 or 2 arguments"),
    ("file-string-length", fn [v, obj] =>
      (case Strm.fileStringLength (needStreamVal ("file-string-length", v), obj) of
         SOME z => V.intInfToVal z
       | NONE => V.Nil)
      | _ => sigProg "file-string-length: expected 2 arguments"),
    ("stream-error-stream", fn [v] =>
      (case v of
         V.Struct (V.ClStruct s) =>
           let
             val V.ClStructDesc d = #desc s
             fun hasStreamErr (V.ClStructDesc r) =
               ClSym.name (#name r) = "STREAM-ERROR" orelse
               ClSym.name (#name r) = "READER-ERROR" orelse
               (case #parent r of SOME p => hasStreamErr p | NONE => false)
             fun findSlot i =
               if i >= Vector.length (#slotNames d) then V.Nil
               else if ClSym.name (Vector.sub (#slotNames d, i)) = "STREAM" then
                 Array.sub (#slots s, i)
               else findSlot (i + 1)
           in
             if hasStreamErr (#desc s) then findSlot 0
             else sigType ("stream-error-stream: expected STREAM-ERROR condition", v, "STREAM-ERROR")
           end
       | V.Clos inst =>
           if C.condMatchesType (v, V.internCl "STREAM-ERROR") then
             let val streamSym = #1 (ClPackage.intern (V.pkgRegistry, "STREAM", ClPackage.clPackage V.pkgRegistry)) in
               if ClosRt.slotBoundp (inst, streamSym) then ClosRt.slotValue (inst, streamSym)
               else V.Nil
             end
           else sigType ("stream-error-stream: expected STREAM-ERROR condition", v, "STREAM-ERROR")
       | _ => sigType ("stream-error-stream: expected STREAM-ERROR condition", v, "STREAM-ERROR"))
      | _ => sigProg "stream-error-stream: expected 1 argument"),
    ("$stream-std-var", fn [v] =>
      let val nm = kwNameOf ("$stream-std-var", v) in
        if nm = "STANDARD-INPUT" then V.Stream (Strm.currentStandardInput ())
        else if nm = "STANDARD-OUTPUT" then V.Stream (Strm.currentStandardOutput ())
        else if nm = "ERROR-OUTPUT" then V.Stream (Strm.currentErrorOutput ())
        else if nm = "TRACE-OUTPUT" then V.Stream (Strm.currentTraceOutput ())
        else if nm = "TERMINAL-IO" then V.Stream (Strm.currentTerminalIo ())
        else if nm = "DEBUG-IO" then V.Stream (Strm.currentDebugIo ())
        else if nm = "QUERY-IO" then V.Stream (Strm.currentQueryIo ())
        else sigProg ("$stream-std-var: unknown standard stream " ^ nm)
      end
      | _ => sigProg "$stream-std-var: expected 1 argument"),
    ("$stream-class-tag", fn [V.Stream (V.ClStream r)] =>
      (case #backing r of
         V.StreamTextFileIn _ => V.internKw "FILE-STREAM"
       | V.StreamTextFileOut _ => V.internKw "FILE-STREAM"
       | V.StreamBinFileIn _ => V.internKw "FILE-STREAM"
       | V.StreamBinFileOut _ => V.internKw "FILE-STREAM"
       | V.StreamStringIn _ => V.internKw "STRING-STREAM"
       | V.StreamStringOut _ => V.internKw "STRING-STREAM"
       | V.StreamSynonym _ => V.internKw "SYNONYM-STREAM"
       | V.StreamBroadcast _ => V.internKw "BROADCAST-STREAM"
       | V.StreamConcatenated _ => V.internKw "CONCATENATED-STREAM"
       | V.StreamTwoWay _ => V.internKw "TWO-WAY-STREAM"
       | V.StreamEcho _ => V.internKw "ECHO-STREAM"
       | _ => V.internKw "STREAM")
      | [_] => V.Nil
      | _ => sigProg "$stream-class-tag: expected 1 argument"),
    ("$stream-pathname-str", fn [v] =>
      (case v of
         V.Stream s =>
           let
             fun pathOf (V.ClStream sr) =
               case IntMap.find (!streamOrigPathnameTable, #id sr) of
                 SOME origPn => SOME (Pn.namestring origPn)
               | NONE =>
                   (case #backing sr of
                      V.StreamTextFileIn {path, ...} => SOME path
                    | V.StreamTextFileOut {path, ...} => SOME path
                    | V.StreamBinFileIn {path, ...} => SOME path
                    | V.StreamBinFileOut {path, ...} => SOME path
                    | V.StreamSynonym cell =>
                        (case !(ClSym.cellValRef cell) of V.Stream inner => pathOf inner | _ => NONE)
                    | _ => NONE)
           in
             case pathOf s of SOME p => V.makeString p | NONE => V.Nil
           end
       | _ => V.Nil)
      | _ => sigProg "$stream-pathname-str: expected 1 argument"),
    ("$stream-open", fn [pathV, dirV, bitsV, signedV, charPV, ifExV, ifDneV, extFmtV] =>
      let
        val (path, origPnOpt) =
          case pathV of
            V.Pathname origPn =>
              let
                val physPn =
                  if Pn.isLogical origPn then Pn.translateLogicalPathname origPn
                  else origPn
              in
                (Pn.namestring physPn, if Pn.isLogical origPn then SOME origPn else NONE)
              end
          | _ => (needStr ("open", pathV), NONE)
        val dir =
          case kwNameOf ("open", dirV) of
            "INPUT" => V.StreamIn
          | "OUTPUT" => V.StreamOut
          | "IO" => V.StreamInOut
          | "PROBE" => V.StreamProbe
          | d => sigProg ("open: invalid :direction " ^ d)
        val elemBits = needInt ("open", bitsV)
        val signedP = V.isTruthy signedV
        val elemCharP = V.isTruthy charPV
        val ifExists = case ifExV of V.Nil => "NIL" | _ => kwNameOf ("open", ifExV)
        val ifDoesNotExist = case ifDneV of V.Nil => "NIL" | _ => kwNameOf ("open", ifDneV)
        val extFmt = kwNameOf ("open", extFmtV)
      in
        case Strm.openFileStreamOpts {
               path = path, dir = dir, elemBits = elemBits, signedP = signedP,
               elemCharP = elemCharP, ifExists = ifExists, ifDoesNotExist = ifDoesNotExist,
               externalFormat = extFmt
             } of
          SOME (strm as V.ClStream sr) =>
            (case origPnOpt of
               SOME origPn => streamOrigPathnameTable := IntMap.insert (!streamOrigPathnameTable, #id sr, origPn)
             | NONE => ();
             V.Stream strm)
        | NONE => V.Nil
      end
      | _ => sigProg "$stream-open: expected 8 arguments"),
    ("$stream-close", fn [v, abortV] =>
      V.boolVal (Strm.closeStream (needStreamVal ("close", v), V.isTruthy abortV))
      | _ => sigProg "$stream-close: expected 2 arguments"),
    ("$stream-make-string-output", fn [etV] =>
      V.Stream (Strm.makeStringOutputStreamWithType etV)
      | _ => sigProg "$stream-make-string-output: expected 1 argument"),
    ("$stream-make-broadcast", fn [lstV] =>
      let
        fun gather (V.Nil, acc) = List.rev acc
          | gather (V.Cons (ca, cd), acc) = gather (!cd, needStreamVal ("make-broadcast-stream", !ca) :: acc)
          | gather _ = sigType ("make-broadcast-stream: expected list of streams", lstV, "LIST")
      in
        V.Stream (Strm.makeBroadcastStream (gather (lstV, [])))
      end
      | _ => sigProg "$stream-make-broadcast: expected 1 argument"),
    ("$stream-make-concatenated", fn [lstV] =>
      let
        fun gather (V.Nil, acc) = List.rev acc
          | gather (V.Cons (ca, cd), acc) = gather (!cd, needStreamVal ("make-concatenated-stream", !ca) :: acc)
          | gather _ = sigType ("make-concatenated-stream: expected list of streams", lstV, "LIST")
      in
        V.Stream (Strm.makeConcatenatedStream (gather (lstV, [])))
      end
      | _ => sigProg "$stream-make-concatenated: expected 1 argument"),
    ("$stream-read-char", fn [sv, eofErrV, eofVal, _] =>
      let val s = needStreamIn (case sv of V.Nil => NONE | _ => SOME sv) in
        case Strm.readChar s of
          SOME cp => V.Char cp
        | NONE => if V.isTruthy eofErrV then sigEof (s, "End of file in read-char") else eofVal
      end
      | _ => sigProg "$stream-read-char: expected 4 arguments"),
    ("$stream-read-char-no-hang", fn [sv, eofErrV, eofVal, _] =>
      let val s = needStreamIn (case sv of V.Nil => NONE | _ => SOME sv) in
        case Strm.readCharNoHang s of
          {eof = true, ...} => if V.isTruthy eofErrV then sigEof (s, "End of file in read-char-no-hang") else eofVal
        | {eof = false, ch = NONE} => V.Nil
        | {ch = SOME cp, ...} => V.Char cp
      end
      | _ => sigProg "$stream-read-char-no-hang: expected 4 arguments"),
    ("$stream-peek-char", fn [ptV, sv, eofErrV, eofVal, _] =>
      let val s = needStreamIn (case sv of V.Nil => NONE | _ => SOME sv) in
        case Strm.peekChar (ptV, s) of
          SOME cp => V.Char cp
        | NONE => if V.isTruthy eofErrV then sigEof (s, "End of file in peek-char") else eofVal
      end
      | _ => sigProg "$stream-peek-char: expected 5 arguments"),
    ("$stream-unread-char", fn [chV, sv] =>
      let val s = needStreamIn (case sv of V.Nil => NONE | _ => SOME sv) in
        Strm.unreadChar (needChar ("unread-char", chV), s);
        V.Nil
      end
      | _ => sigProg "$stream-unread-char: expected 2 arguments"),
    ("$stream-read-line-pair", fn [sv, eofErrV, eofVal, _] =>
      let val s = needStreamIn (case sv of V.Nil => NONE | _ => SOME sv) in
        case Strm.readLine s of
          SOME (line, missingP) => V.Cons (ref (V.makeString line), ref (V.boolVal missingP))
        | NONE =>
            if V.isTruthy eofErrV then sigEof (s, "End of file in read-line")
            else V.Cons (ref eofVal, ref V.tVal)
      end
      | _ => sigProg "$stream-read-line-pair: expected 4 arguments"),
    ("$stream-listen", fn [sv] =>
      V.boolVal (Strm.listen (needStreamIn (case sv of V.Nil => NONE | _ => SOME sv)))
      | _ => sigProg "$stream-listen: expected 1 argument"),
    ("$stream-clear-input", fn [sv] =>
      (Strm.clearInput (needStreamIn (case sv of V.Nil => NONE | _ => SOME sv)); V.Nil)
      | _ => sigProg "$stream-clear-input: expected 1 argument"),
    ("$stream-write-char", fn [chV, sv] =>
      let val s = needStreamOut (case sv of V.Nil => NONE | _ => SOME sv) in
        Strm.writeChar (needChar ("write-char", chV), s);
        chV
      end
      | _ => sigProg "$stream-write-char: expected 2 arguments"),
    ("$stream-write-string", fn [strV, sv, startV, endV] =>
      let
        val a = case strV of V.Arr arr => if A.isString arr then arr else sigType ("write-string: expected string", strV, "STRING")
                           | _ => sigType ("write-string: expected string", strV, "STRING")
        val s = needStreamOut (case sv of V.Nil => NONE | _ => SOME sv)
      in
        Strm.writeString (extractSubstrBounds ("write-string", a, startV, endV), s);
        strV
      end
      | _ => sigProg "$stream-write-string: expected 4 arguments"),
    ("$stream-write-line", fn [strV, sv, startV, endV] =>
      let
        val a = case strV of V.Arr arr => if A.isString arr then arr else sigType ("write-line: expected string", strV, "STRING")
                           | _ => sigType ("write-line: expected string", strV, "STRING")
        val s = needStreamOut (case sv of V.Nil => NONE | _ => SOME sv)
      in
        Strm.writeLine (extractSubstrBounds ("write-line", a, startV, endV), s);
        strV
      end
      | _ => sigProg "$stream-write-line: expected 4 arguments"),
    ("$stream-terpri", fn [sv] =>
      (Strm.terpri (needStreamOut (case sv of V.Nil => NONE | _ => SOME sv)); V.Nil)
      | _ => sigProg "$stream-terpri: expected 1 argument"),
    ("$stream-fresh-line", fn [sv] =>
      V.boolVal (Strm.freshLine (needStreamOut (case sv of V.Nil => NONE | _ => SOME sv)))
      | _ => sigProg "$stream-fresh-line: expected 1 argument"),
    ("$stream-finish-output", fn [sv] =>
      (Strm.finishOutput (needStreamOut (case sv of V.Nil => NONE | _ => SOME sv)); V.Nil)
      | _ => sigProg "$stream-finish-output: expected 1 argument"),
    ("$stream-force-output", fn [sv] =>
      (Strm.forceOutput (needStreamOut (case sv of V.Nil => NONE | _ => SOME sv)); V.Nil)
      | _ => sigProg "$stream-force-output: expected 1 argument"),
    ("$stream-clear-output", fn [sv] =>
      (Strm.clearOutput (needStreamOut (case sv of V.Nil => NONE | _ => SOME sv)); V.Nil)
      | _ => sigProg "$stream-clear-output: expected 1 argument"),
    ("$stream-read-byte", fn [sv, eofErrV, eofVal] =>
      let val s = needStreamVal ("read-byte", sv) in
        case Strm.readByteInt s of
          SOME z => V.intInfToVal z
        | NONE => if V.isTruthy eofErrV then sigEof (s, "End of file in read-byte") else eofVal
      end
      | _ => sigProg "$stream-read-byte: expected 3 arguments"),
    ("$stream-write-byte", fn [bv, sv] =>
      let
        val z = needIntInf ("write-byte", bv)
        val s = needStreamVal ("write-byte", sv)
      in
        Strm.writeByteInt (z, s);
        bv
      end
      | _ => sigProg "$stream-write-byte: expected 2 arguments"),
    ("$stream-read-sequence", fn [seqV, sv, startV, endV] =>
      primReadSequence (seqV, needStreamVal ("read-sequence", sv), startV, endV)
      | _ => sigProg "$stream-read-sequence: expected 4 arguments"),
    ("$stream-write-sequence", fn [seqV, sv, startV, endV] =>
      primWriteSequence (seqV, needStreamVal ("write-sequence", sv), startV, endV)
      | _ => sigProg "$stream-write-sequence: expected 4 arguments"),
    ("$stream-prin1", fn [v, sv] =>
      let val s = needStreamOut (case sv of V.Nil => NONE | _ => SOME sv) in
        Strm.writeString (Strm.formatSimple v, s);
        v
      end
      | _ => sigProg "$stream-prin1: expected 2 arguments"),
    ("$stream-princ", fn [v, sv] =>
      let val s = needStreamOut (case sv of V.Nil => NONE | _ => SOME sv) in
        (case v of
           V.Arr a =>
             if A.isString a then Strm.writeString (A.stringToUtf8 a, s)
             else Strm.writeString (Strm.formatSimple v, s)
         | V.Char cp => Strm.writeChar (cp, s)
         | _ => Strm.writeString (Strm.formatSimple v, s));
        v
      end
      | _ => sigProg "$stream-princ: expected 2 arguments"),
    ("$stream-print", fn [v, sv] =>
      let val s = needStreamOut (case sv of V.Nil => NONE | _ => SOME sv) in
        Strm.terpri s;
        Strm.writeString (Strm.formatSimple v, s);
        Strm.writeChar (32, s);
        v
      end
      | _ => sigProg "$stream-print: expected 2 arguments"),
    ("$stream-col", fn [sv] =>
      (case resolveNativeOutOpt sv of
         SOME s => V.Fixnum (Strm.streamColumn s)
       | NONE => V.Nil)
      | _ => sigProg "$stream-col: expected 1 argument"),
    ("$fast-write-to-string", fn [obj, escModeV] =>
      let
        val escOpt =
          case escModeV of
            V.Nil => SOME false
          | V.Fixnum 0 => NONE
          | _ => SOME true
        val {escape, readably, base, radix, caseMode, level, length, array, gensym, defaultFloat, readBase, curPkg} =
          readPrintOpts escOpt
      in
        case Strm.writeObjectFast {
               obj = obj, escape = escape, readably = readably, base = base,
               radix = radix, caseMode = caseMode, level = level, length = length,
               array = array, gensym = gensym, defaultFloat = defaultFloat,
               readBase = readBase, curPkg = curPkg
             } of
          SOME str => V.makeString str
        | NONE => V.Nil
      end
      | _ => sigProg "$fast-write-to-string: expected 2 arguments"),
    ("$fast-write-object", fn [obj, sv, escModeV] =>
      (case resolveNativeOutOpt sv of
         NONE => V.Nil
       | SOME s =>
           let
             val escOpt =
               case escModeV of
                 V.Nil => SOME false
               | V.Fixnum 0 => NONE
               | _ => SOME true
             val {escape, readably, base, radix, caseMode, level, length, array, gensym, defaultFloat, readBase, curPkg} =
               readPrintOpts escOpt
           in
             case Strm.writeObjectFast {
                    obj = obj, escape = escape, readably = readably, base = base,
                    radix = radix, caseMode = caseMode, level = level, length = length,
                    array = array, gensym = gensym, defaultFloat = defaultFloat,
                    readBase = readBase, curPkg = curPkg
                  } of
               SOME str => (Strm.writeString (str, s); V.tVal)
             | NONE => V.Nil
           end)
      | _ => sigProg "$fast-write-object: expected 3 arguments"),
    ("$fmt-write-int", fn [valV, baseV, mincolV, padV, sv] =>
      (case (resolveNativeOutOpt sv, baseV) of
         (SOME s, V.Fixnum b) =>
           let
             val mcOpt =
               case mincolV of
                 V.Nil => SOME 0
               | V.Fixnum m => SOME m
               | _ => NONE
             val padOpt =
               case padV of
                 V.Nil => SOME 32
               | V.Char cp => SOME cp
               | _ => NONE
           in
             case (mcOpt, padOpt) of
               (SOME mc, SOME padCp) =>
                 (case formatIntPadded (valV, b, mc, padCp) of
                    SOME text => (Strm.writeString (text, s); V.tVal)
                  | NONE => V.Nil)
             | _ => V.Nil
           end
       | _ => V.Nil)
      | _ => sigProg "$fmt-write-int: expected 5 arguments"),
    ("logical-pathname-p", fn [V.Pathname p] => V.boolVal (Pn.isLogical p)
                            | [_] => V.Nil
                            | _ => sigProg "logical-pathname-p: expected 1 argument"),
    ("pathname", fn [v] => V.Pathname (pathnameOfDesignator ("pathname", v))
                  | _ => sigProg "pathname: expected 1 argument"),
    ("make-pathname", fn args =>
      let
        val kws = parseKwPairs ("make-pathname", args)
        val caseMode =
          case findKw (kws, "CASE") of
            NONE => Pn.CaseLocal
          | SOME v => parseCaseArg ("make-pathname", v)
        val defaultsOpt =
          case findKw (kws, "DEFAULTS") of
            NONE => NONE
          | SOME V.Nil => NONE
          | SOME dv => SOME (pathnameOfDesignator ("make-pathname", dv))
        val hostOpt = Option.map (fn v => valToPathComp ("make-pathname", v)) (findKw (kws, "HOST"))
        val logicalOpt =
          case hostOpt of
            SOME (V.PathExact h) =>
              if Pn.isLogicalHostDefined h then SOME true
              else (case defaultsOpt of SOME d => SOME (Pn.isLogical d) | NONE => SOME false)
          | _ => NONE
        val devOpt = Option.map (fn v => valToPathComp ("make-pathname", v)) (findKw (kws, "DEVICE"))
        val dirOpt = Option.map (fn v => valToPathDir ("make-pathname", v)) (findKw (kws, "DIRECTORY"))
        val nameOpt = Option.map (fn v => valToPathComp ("make-pathname", v)) (findKw (kws, "NAME"))
        val typeOpt = Option.map (fn v => valToPathComp ("make-pathname", v)) (findKw (kws, "TYPE"))
        val verOpt = Option.map (fn v => valToPathVer ("make-pathname", v)) (findKw (kws, "VERSION"))
      in
        V.Pathname (Pn.makePathnameWithCase {
          host = hostOpt,
          device = devOpt,
          directory = dirOpt,
          name = nameOpt,
          ptype = typeOpt,
          version = verOpt,
          logical = logicalOpt,
          caseMode = caseMode,
          defaults = defaultsOpt
        })
      end),
    ("$make-pathname-spec", fn [specV] =>
      (case needList ("$make-pathname-spec", specV) of
         [hp, h, dp, d, dirp, dir, np, n, tp, t, vp, v, defs, caseV] =>
           let
             val caseMode = parseCaseArg ("make-pathname", caseV)
             val defaultsOpt =
               case defs of
                 V.Nil => NONE
               | dv => SOME (pathnameOfDesignator ("make-pathname", dv))
             val hostOpt = if V.isTruthy hp then SOME (valToPathComp ("make-pathname", h)) else NONE
             val logicalOpt =
               case hostOpt of
                 SOME (V.PathExact hs) =>
                   if Pn.isLogicalHostDefined hs then SOME true
                   else (case defaultsOpt of SOME df => SOME (Pn.isLogical df) | NONE => SOME false)
               | _ => NONE
           in
             V.Pathname (Pn.makePathnameWithCase {
               host = hostOpt,
               device = if V.isTruthy dp then SOME (valToPathComp ("make-pathname", d)) else NONE,
               directory = if V.isTruthy dirp then SOME (valToPathDir ("make-pathname", dir)) else NONE,
               name = if V.isTruthy np then SOME (valToPathComp ("make-pathname", n)) else NONE,
               ptype = if V.isTruthy tp then SOME (valToPathComp ("make-pathname", t)) else NONE,
               version = if V.isTruthy vp then SOME (valToPathVer ("make-pathname", v)) else NONE,
               logical = logicalOpt,
               caseMode = caseMode,
               defaults = defaultsOpt
             })
           end
       | _ => sigProg "$make-pathname-spec: expected 14-element spec list")
      | _ => sigProg "$make-pathname-spec: expected 1 argument"),
    ("pathname-host", fn (v :: rest) =>
      let
        val p = pathnameOfDesignator ("pathname-host", v)
        val kws = parseKwPairs ("pathname-host", rest)
        val cm = case findKw (kws, "CASE") of NONE => Pn.CaseLocal | SOME cv => parseCaseArg ("pathname-host", cv)
      in
        pathCompToVal (Pn.pathnameHost (p, cm))
      end
      | _ => sigProg "pathname-host: expected at least 1 argument"),
    ("pathname-device", fn (v :: rest) =>
      let
        val p = pathnameOfDesignator ("pathname-device", v)
        val kws = parseKwPairs ("pathname-device", rest)
        val cm = case findKw (kws, "CASE") of NONE => Pn.CaseLocal | SOME cv => parseCaseArg ("pathname-device", cv)
      in
        pathCompToVal (Pn.pathnameDevice (p, cm))
      end
      | _ => sigProg "pathname-device: expected at least 1 argument"),
    ("pathname-directory", fn (v :: rest) =>
      let
        val p = pathnameOfDesignator ("pathname-directory", v)
        val kws = parseKwPairs ("pathname-directory", rest)
        val cm = case findKw (kws, "CASE") of NONE => Pn.CaseLocal | SOME cv => parseCaseArg ("pathname-directory", cv)
      in
        pathDirToVal (Pn.pathnameDirectory (p, cm))
      end
      | _ => sigProg "pathname-directory: expected at least 1 argument"),
    ("pathname-name", fn (v :: rest) =>
      let
        val p = pathnameOfDesignator ("pathname-name", v)
        val kws = parseKwPairs ("pathname-name", rest)
        val cm = case findKw (kws, "CASE") of NONE => Pn.CaseLocal | SOME cv => parseCaseArg ("pathname-name", cv)
      in
        pathCompToVal (Pn.pathnameName (p, cm))
      end
      | _ => sigProg "pathname-name: expected at least 1 argument"),
    ("pathname-type", fn (v :: rest) =>
      let
        val p = pathnameOfDesignator ("pathname-type", v)
        val kws = parseKwPairs ("pathname-type", rest)
        val cm = case findKw (kws, "CASE") of NONE => Pn.CaseLocal | SOME cv => parseCaseArg ("pathname-type", cv)
      in
        pathCompToVal (Pn.pathnameType (p, cm))
      end
      | _ => sigProg "pathname-type: expected at least 1 argument"),
    ("pathname-version", fn [v] => pathVerToVal (Pn.pathnameVersion (pathnameOfDesignator ("pathname-version", v)))
                          | _ => sigProg "pathname-version: expected 1 argument"),
    ("parse-namestring", fn (thing :: rest) =>
      let
        val (hostOpt, defOpt, kwArgs) =
          case rest of
            [] => (NONE, NONE, [])
          | [h] => (SOME h, NONE, [])
          | h :: d :: kws =>
              if (case V.resolveSym h of SOME s => ClSym.isKeyword s | NONE => false) then
                (NONE, NONE, rest)
              else (SOME h, SOME d, kws)
        val hostStrOpt =
          case hostOpt of
            NONE => NONE
          | SOME V.Nil => NONE
          | SOME hv => SOME (logicalHostNameOf ("parse-namestring", hv))
        val defs =
          case defOpt of
            NONE => Pn.defaultPathnameDefaults ()
          | SOME V.Nil => Pn.defaultPathnameDefaults ()
          | SOME dv => pathnameOfDesignator ("parse-namestring", dv)
        val kws = parseKwPairs ("parse-namestring", kwArgs)
        val startIdx = case findKw (kws, "START") of NONE => 0 | SOME sv => needInt ("parse-namestring", sv)
        val endOpt = case findKw (kws, "END") of NONE => NONE | SOME V.Nil => NONE | SOME ev => SOME (needInt ("parse-namestring", ev))
        val junkAllowed = case findKw (kws, "JUNK-ALLOWED") of NONE => false | SOME jv => V.isTruthy jv
      in
        case thing of
          V.Pathname p =>
            (case (hostStrOpt, p) of
               (SOME h, V.ClPathname r) =>
                 if #host r <> SOME h then
                   C.error (C.makeSimpleCondition ("PARSE-ERROR", "Host mismatch in parse-namestring", []))
                 else ()
             | _ => ();
             C.setValues2 (V.Pathname p, V.Fixnum startIdx))
        | V.Stream _ =>
            let val p = pathnameOfDesignator ("parse-namestring", thing) in
              C.setValues2 (V.Pathname p, V.Fixnum startIdx)
            end
        | V.Arr a =>
            if A.isString a then
              let
                val raw = A.stringToUtf8 a
                val (resOpt, pos) = Pn.parseNamestringWithOpts {
                  raw = raw,
                  host = hostStrOpt,
                  defaults = defs,
                  start = startIdx,
                  stop = endOpt,
                  junkAllowed = junkAllowed
                }
                val pnVal = case resOpt of NONE => V.Nil | SOME p => V.Pathname p
              in
                C.setValues2 (pnVal, V.Fixnum pos)
              end
            else sigType ("parse-namestring: expected pathname designator", thing, "(OR STRING PATHNAME FILE-STREAM)")
        | _ => sigType ("parse-namestring: expected pathname designator", thing, "(OR STRING PATHNAME FILE-STREAM)")
      end
      | [] => sigProg "parse-namestring: expected at least 1 argument"),
    ("merge-pathnames", fn [pv] =>
      V.Pathname (Pn.mergePathnamesWithVer (pathnameOfDesignator ("merge-pathnames", pv), Pn.defaultPathnameDefaults (), V.VerNewest))
      | [pv, dv] =>
          V.Pathname (Pn.mergePathnamesWithVer (pathnameOfDesignator ("merge-pathnames", pv), pathnameOfDesignator ("merge-pathnames", dv), V.VerNewest))
      | [pv, dv, dvv] =>
          V.Pathname (Pn.mergePathnamesWithVer (pathnameOfDesignator ("merge-pathnames", pv), pathnameOfDesignator ("merge-pathnames", dv), valToPathVer ("merge-pathnames", dvv)))
      | _ => sigProg "merge-pathnames: expected 1 to 3 arguments"),
    ("namestring", fn [v] => V.makeString (Pn.namestring (pathnameOfDesignator ("namestring", v)))
                    | _ => sigProg "namestring: expected 1 argument"),
    ("file-namestring", fn [v] => V.makeString (Pn.fileNamestring (pathnameOfDesignator ("file-namestring", v)))
                         | _ => sigProg "file-namestring: expected 1 argument"),
    ("directory-namestring", fn [v] => V.makeString (Pn.directoryNamestring (pathnameOfDesignator ("directory-namestring", v)))
                              | _ => sigProg "directory-namestring: expected 1 argument"),
    ("host-namestring", fn [v] => V.makeString (Pn.hostNamestring (pathnameOfDesignator ("host-namestring", v)))
                         | _ => sigProg "host-namestring: expected 1 argument"),
    ("enough-namestring", fn [pv] =>
      V.makeString (Pn.enoughNamestring (pathnameOfDesignator ("enough-namestring", pv), Pn.defaultPathnameDefaults ()))
      | [pv, dv] =>
          V.makeString (Pn.enoughNamestring (pathnameOfDesignator ("enough-namestring", pv), pathnameOfDesignator ("enough-namestring", dv)))
      | _ => sigProg "enough-namestring: expected 1 or 2 arguments"),
    ("wild-pathname-p", fn [pv] => V.boolVal (Pn.wildPathnameP (pathnameOfDesignator ("wild-pathname-p", pv)))
      | [pv, fv] =>
          let
            val p = pathnameOfDesignator ("wild-pathname-p", pv)
            val field =
              case fv of
                V.Nil => Pn.WildAny
              | V.Sym _ =>
                  (case kwNameOf ("wild-pathname-p", fv) of
                     "HOST" => Pn.WildHost
                   | "DEVICE" => Pn.WildDevice
                   | "DIRECTORY" => Pn.WildDirectory
                   | "NAME" => Pn.WildName
                   | "TYPE" => Pn.WildType
                   | "VERSION" => Pn.WildVersion
                   | _ => sigType ("wild-pathname-p: invalid field key", fv, "(MEMBER NIL :HOST :DEVICE :DIRECTORY :NAME :TYPE :VERSION)"))
              | _ => sigType ("wild-pathname-p: invalid field key", fv, "(MEMBER NIL :HOST :DEVICE :DIRECTORY :NAME :TYPE :VERSION)")
          in
            V.boolVal (Pn.wildPathnameFieldP (p, field))
          end
      | _ => sigProg "wild-pathname-p: expected 1 or 2 arguments"),
    ("pathname-match-p", fn [pv, wv] =>
      V.boolVal (Pn.pathnameMatchP (pathnameOfDesignator ("pathname-match-p", pv), pathnameOfDesignator ("pathname-match-p", wv)))
      | _ => sigProg "pathname-match-p: expected 2 arguments"),
    ("translate-pathname", fn (sv :: fv :: tv :: rest) =>
      let
        val _ = parseKwPairs ("translate-pathname", rest)
      in
        V.Pathname (Pn.translatePathname (
          pathnameOfDesignator ("translate-pathname", sv),
          pathnameOfDesignator ("translate-pathname", fv),
          pathnameOfDesignator ("translate-pathname", tv)))
      end
      | _ => sigProg "translate-pathname: expected at least 3 arguments"),
    ("logical-pathname", fn [v] =>
      (case v of
         V.Pathname p =>
           if Pn.isLogical p then v
           else sigType ("logical-pathname: pathname is not a logical pathname", v, "LOGICAL-PATHNAME")
       | V.Arr a =>
           if A.isString a then
             (case Pn.parseLogicalNamestringOpt (A.stringToUtf8 a, NONE) of
                SOME lp => V.Pathname lp
              | NONE => sigType ("logical-pathname: invalid logical pathname namestring", v, "LOGICAL-PATHNAME"))
           else sigType ("logical-pathname: expected logical pathname designator", v, "(OR LOGICAL-PATHNAME STRING FILE-STREAM)")
       | V.Stream _ =>
           let val p = pathnameOfDesignator ("logical-pathname", v) in
             if Pn.isLogical p then V.Pathname p
             else sigType ("logical-pathname: stream is not associated with a logical pathname", v, "LOGICAL-PATHNAME")
           end
       | _ => sigType ("logical-pathname: expected logical pathname designator", v, "(OR LOGICAL-PATHNAME STRING FILE-STREAM)"))
      | _ => sigProg "logical-pathname: expected 1 argument"),
    ("logical-pathname-translations", fn [hv] =>
      let
        val host = logicalHostNameOf ("logical-pathname-translations", hv)
        val rules = Pn.getLogicalTranslations host
      in
        V.smlToList (List.map (fn (fp, tp) => V.smlToList [V.Pathname fp, V.Pathname tp]) rules)
      end
      | _ => sigProg "logical-pathname-translations: expected 1 argument"),
    ("$set-logical-pathname-translations", fn [hv, tv] =>
      let
        val host = logicalHostNameOf ("logical-pathname-translations", hv)
        val rows = needList ("logical-pathname-translations", tv)
        fun parseRow row =
          case needList ("logical-pathname-translations", row) of
            [fp, tp] =>
              let
                val fromPn =
                  case fp of
                    V.Pathname p => p
                  | V.Arr a =>
                      if A.isString a then Pn.parseLogicalNamestring (A.stringToUtf8 a, SOME host)
                      else sigType ("logical-pathname-translations: expected logical pattern", fp, "(OR LOGICAL-PATHNAME STRING)")
                  | _ => sigType ("logical-pathname-translations: expected logical pattern", fp, "(OR LOGICAL-PATHNAME STRING)")
                val toPn = pathnameOfDesignator ("logical-pathname-translations", tp)
              in
                (fromPn, toPn)
              end
          | _ => sigProg "logical-pathname-translations: each translation must be a 2-element list (from to)"
        val () = Pn.setLogicalTranslationsPns (host, List.map parseRow rows)
      in
        tv
      end
      | _ => sigProg "$set-logical-pathname-translations: expected 2 arguments"),
    ("translate-logical-pathname", fn (pv :: rest) =>
      let val _ = parseKwPairs ("translate-logical-pathname", rest) in
        V.Pathname (Pn.translateLogicalPathname (pathnameOfDesignator ("translate-logical-pathname", pv)))
      end
      | [] => sigProg "translate-logical-pathname: expected at least 1 argument"),
    ("load-logical-pathname-translations", fn [hv] =>
      V.boolVal (Pn.loadLogicalPathnameTranslations (needStr ("load-logical-pathname-translations", hv)))
      | _ => sigProg "load-logical-pathname-translations: expected 1 argument"),
    ("probe-file", fn [v] =>
      (case Pn.probeFile (pathnameOfDesignator ("probe-file", v)) of
         NONE => V.Nil
       | SOME tp => V.Pathname tp)
      | _ => sigProg "probe-file: expected 1 argument"),
    ("truename", fn [v] => V.Pathname (Pn.truename (pathnameOfDesignator ("truename", v)))
                  | _ => sigProg "truename: expected 1 argument"),
    ("directory", fn (v :: rest) =>
      let val _ = parseKwPairs ("directory", rest) in
        V.smlToList (List.map V.Pathname (Pn.directory (pathnameOfDesignator ("directory", v))))
      end
      | [] => sigProg "directory: expected at least 1 argument"),
    ("ensure-directories-exist", fn (v :: rest) =>
      let
        val _ = parseKwPairs ("ensure-directories-exist", rest)
        val p = pathnameOfDesignator ("ensure-directories-exist", v)
        val (outP, created) = Pn.ensureDirectoriesExist p
      in
        C.setValues2 (V.Pathname outP, V.boolVal created)
      end
      | [] => sigProg "ensure-directories-exist: expected at least 1 argument"),
    ("rename-file", fn [oldV, newV] =>
      let
        val (mergedNew, oldTrue, newTrue) =
          Pn.renameFile (pathnameOfDesignator ("rename-file", oldV), pathnameOfDesignator ("rename-file", newV))
      in
        C.setValues3 (V.Pathname mergedNew, V.Pathname oldTrue, V.Pathname newTrue)
      end
      | _ => sigProg "rename-file: expected 2 arguments"),
    ("delete-file", fn [v] => V.boolVal (Pn.deleteFile (pathnameOfDesignator ("delete-file", v)))
                     | _ => sigProg "delete-file: expected 1 argument"),
    ("file-author", fn [v] =>
      (case Pn.fileAuthor (pathnameOfDesignator ("file-author", v)) of
         NONE => V.Nil
       | SOME s => V.makeString s)
      | _ => sigProg "file-author: expected 1 argument"),
    ("file-write-date", fn [v] =>
      (case Pn.fileWriteDate (pathnameOfDesignator ("file-write-date", v)) of
         NONE => V.Nil
       | SOME z => V.intInfToVal z)
      | _ => sigProg "file-write-date: expected 1 argument"),
    ("user-homedir-pathname", fn opt =>
      (case opt of
         [] => V.Pathname (Pn.userHomedirPathname ())
       | [V.Nil] => V.Pathname (Pn.userHomedirPathname ())
       | [_] => V.Pathname (Pn.userHomedirPathname ())
       | _ => sigProg "user-homedir-pathname: expected 0 or 1 arguments")),
    ("get-internal-real-time", fn [] =>
                                 let
                                   val ns = Time.toNanoseconds (Time.now ())
                                 in
                                   V.intInfToVal (LargeInt.quot (ns, LargeInt.fromInt 1000))
                                 end
                                | _ => sigProg "get-internal-real-time: expected 0 arguments"),

    (* ---- CLOS wrapper / instance / PIC4 primitives (M17/M18) ---- *)
    ("%clos-make-wrapper", fn args =>
      let
        val (clsObj, clsNameV, slotNamesV, updOpt) =
          case args of
            [a, b, c] => (a, b, c, NONE)
          | [a, b, c, d] => (a, b, c, SOME d)
          | _ => sigProg "%clos-make-wrapper: expected 3 or 4 arguments"
        val clsSym =
          case V.resolveSym clsNameV of
            SOME s => s
          | NONE => sigType ("%clos-make-wrapper: class-name must be symbol", clsNameV, "SYMBOL")
        val slotSyms =
          List.map (fn sv =>
            case V.resolveSym sv of
              SOME s => s
            | NONE => sigType ("%clos-make-wrapper: slot name must be symbol", sv, "SYMBOL"))
            (needList ("%clos-make-wrapper", slotNamesV))
        val updateFn =
          case updOpt of
            NONE => NONE
          | SOME V.Nil => NONE
          | SOME fv =>
              let val f = C.toFun fv in
                SOME (fn inst => ignore (C.callFun1 (f, V.Clos inst)))
              end
        val w = ClosRt.makeWrapper {
          classObj = clsObj,
          className = clsSym,
          slotNames = slotSyms,
          updateFn = updateFn
        }
      in
        V.Fixnum (ClosRt.wrapperId w)
      end),
    ("%clos-wrapper-id", fn [wV] => V.Fixnum (ClosRt.wrapperId (ClosRt.lookupWrapper (needInt ("%clos-wrapper-id", wV))))
                          | _ => sigProg "%clos-wrapper-id: expected 1 argument"),
    ("%clos-wrapper-obsolete-p", fn [wV] => V.boolVal (ClosRt.isObsolete (ClosRt.lookupWrapper (needInt ("%clos-wrapper-obsolete-p", wV))))
                                  | _ => sigProg "%clos-wrapper-obsolete-p: expected 1 argument"),
    ("%clos-mark-obsolete", fn [wV] => (ClosRt.markObsolete (ClosRt.lookupWrapper (needInt ("%clos-mark-obsolete", wV))); V.Nil)
                             | _ => sigProg "%clos-mark-obsolete: expected 1 argument"),
    ("%clos-wrapper-class", fn [wV] => ClosRt.wrapperClassObj (ClosRt.lookupWrapper (needInt ("%clos-wrapper-class", wV)))
                             | _ => sigProg "%clos-wrapper-class: expected 1 argument"),
    ("%clos-set-wrapper-class", fn [wV, cls] => (ClosRt.setWrapperClassObj (ClosRt.lookupWrapper (needInt ("%clos-set-wrapper-class", wV)), cls); cls)
                                 | _ => sigProg "%clos-set-wrapper-class: expected 2 arguments"),
    ("%clos-wrapper-class-name", fn [wV] => V.symToVal (ClosRt.wrapperClassName (ClosRt.lookupWrapper (needInt ("%clos-wrapper-class-name", wV))))
                                  | _ => sigProg "%clos-wrapper-class-name: expected 1 argument"),
    ("%clos-wrapper-slot-names", fn [wV] => V.smlToList (List.map V.symToVal (ClosRt.wrapperSlotNames (ClosRt.lookupWrapper (needInt ("%clos-wrapper-slot-names", wV)))))
                                  | _ => sigProg "%clos-wrapper-slot-names: expected 1 argument"),
    ("%clos-set-wrapper-update-fn", fn [wV, fnV] =>
      let
        val w = ClosRt.lookupWrapper (needInt ("%clos-set-wrapper-update-fn", wV))
        val upd =
          case fnV of
            V.Nil => NONE
          | _ =>
              let val f = C.toFun fnV in
                SOME (fn inst => ignore (C.callFun1 (f, V.Clos inst)))
              end
      in
        ClosRt.setWrapperUpdateFn (w, upd);
        V.Nil
      end
      | _ => sigProg "%clos-set-wrapper-update-fn: expected 2 arguments"),
    ("%clos-make-instance", fn args =>
      let
        val (wV, nV, fnOptV) =
          case args of
            [a, b] => (a, b, NONE)
          | [a, b, c] => (a, b, SOME c)
          | _ => sigProg "%clos-make-instance: expected 2 or 3 arguments"
        val w = ClosRt.lookupWrapper (needInt ("%clos-make-instance", wV))
        val nSlots = needInt ("%clos-make-instance", nV)
        val fOpt =
          case fnOptV of
            NONE => NONE
          | SOME V.Nil => NONE
          | SOME fv => SOME (C.toFun fv)
      in
        V.Clos (ClosRt.makeUnboundInstance (w, nSlots, fOpt))
      end),
    ("%clos-instance-p", fn [V.Clos _] => V.tVal | [_] => V.Nil | _ => sigProg "%clos-instance-p: expected 1 argument"),
    ("%clos-ensure-current", fn [V.Clos inst] => V.Fixnum (ClosRt.wrapperId (ClosRt.ensureCurrent inst))
                              | [x] => sigType ("%clos-ensure-current: expected CLOS instance", x, "STANDARD-OBJECT")
                              | _ => sigProg "%clos-ensure-current: expected 1 argument"),
    ("%clos-instance-wrapper", fn [V.Clos inst] => V.Fixnum (ClosRt.wrapperId (ClosRt.instanceWrapper inst))
                                | [x] => sigType ("%clos-instance-wrapper: expected CLOS instance", x, "STANDARD-OBJECT")
                                | _ => sigProg "%clos-instance-wrapper: expected 1 argument"),
    ("%clos-instance-class", fn [V.Clos inst] => ClosRt.instanceClassObj inst
                              | [x] => sigType ("%clos-instance-class: expected CLOS instance", x, "STANDARD-OBJECT")
                              | _ => sigProg "%clos-instance-class: expected 1 argument"),
    ("%clos-instance-slot-count", fn [V.Clos inst] => V.Fixnum (ClosRt.instanceSlotCount inst)
                                   | [x] => sigType ("%clos-instance-slot-count: expected CLOS instance", x, "STANDARD-OBJECT")
                                   | _ => sigProg "%clos-instance-slot-count: expected 1 argument"),
    ("%clos-slot-index", fn [wV, symV] =>
      let
        val w = ClosRt.lookupWrapper (needInt ("%clos-slot-index", wV))
        val s = case V.resolveSym symV of SOME x => x | NONE => sigType ("%clos-slot-index: expected symbol", symV, "SYMBOL")
      in
        case ClosRt.slotIndexOpt (w, s) of
          SOME i => V.Fixnum i
        | NONE => V.Nil
      end
      | _ => sigProg "%clos-slot-index: expected 2 arguments"),
    ("%clos-slot-ref-or", fn [V.Clos inst, idxV, fallback] =>
      ClosRt.instanceSlotAtOr (inst, needInt ("%clos-slot-ref-or", idxV), fallback)
      | [x, _, _] => sigType ("%clos-slot-ref-or: expected CLOS instance", x, "STANDARD-OBJECT")
      | _ => sigProg "%clos-slot-ref-or: expected 3 arguments"),
    ("%clos-slot-set-at", fn [V.Clos inst, idxV, v] =>
      ClosRt.setInstanceSlotAt (inst, needInt ("%clos-slot-set-at", idxV), v)
      | [x, _, _] => sigType ("%clos-slot-set-at: expected CLOS instance", x, "STANDARD-OBJECT")
      | _ => sigProg "%clos-slot-set-at: expected 3 arguments"),
    ("%clos-slot-boundp-at", fn [V.Clos inst, idxV] =>
      V.boolVal (ClosRt.instanceSlotBoundpAt (inst, needInt ("%clos-slot-boundp-at", idxV)))
      | [x, _] => sigType ("%clos-slot-boundp-at: expected CLOS instance", x, "STANDARD-OBJECT")
      | _ => sigProg "%clos-slot-boundp-at: expected 2 arguments"),
    ("%clos-slot-makunbound-at", fn [V.Clos inst, idxV] =>
      (ClosRt.instanceSlotMakunboundAt (inst, needInt ("%clos-slot-makunbound-at", idxV)); V.Clos inst)
      | [x, _] => sigType ("%clos-slot-makunbound-at: expected CLOS instance", x, "STANDARD-OBJECT")
      | _ => sigProg "%clos-slot-makunbound-at: expected 2 arguments"),
    ("%clos-reset-slots", fn [V.Clos inst, newWV, newLenV, alistV] =>
      let
        val newW = ClosRt.lookupWrapper (needInt ("%clos-reset-slots", newWV))
        val newLen = needInt ("%clos-reset-slots", newLenV)
        val pairs =
          List.map (fn pairV =>
            case pairV of
              V.Cons (ca, cd) => (needInt ("%clos-reset-slots", !ca), !cd)
            | _ => sigType ("%clos-reset-slots: expected (idx . val) pair", pairV, "CONS"))
            (needList ("%clos-reset-slots", alistV))
      in
        V.Clos (ClosRt.resetSlots (inst, newW, newLen, pairs))
      end
      | [x, _, _, _] => sigType ("%clos-reset-slots: expected CLOS instance", x, "STANDARD-OBJECT")
      | _ => sigProg "%clos-reset-slots: expected 4 arguments"),
    ("%clos-set-funcallable-fn", fn [V.Clos (inst as V.ClClosInstance r), fnV] =>
      (case fnV of
         V.Nil => #funcallable r := NONE
       | _ => ClosRt.setFuncallableInstanceFunction (inst, C.toFun fnV);
       V.Clos inst)
      | [x, _] => sigType ("%clos-set-funcallable-fn: expected CLOS instance", x, "STANDARD-OBJECT")
      | _ => sigProg "%clos-set-funcallable-fn: expected 2 arguments"),
    ("%clos-funcallable-p", fn [V.Clos inst] => V.boolVal (ClosRt.isFuncallableInstance inst)
                              | [_] => V.Nil
                              | _ => sigProg "%clos-funcallable-p: expected 1 argument"),
    ("%clos-make-pic4", fn [arV, resV] =>
      let
        val ar = needInt ("%clos-make-pic4", arV)
        val rf = C.toFun resV
        fun resolveVec (vec : V.cl_val vector) : V.cl_fun =
          let
            val argList = V.smlToList (Vector.foldr (op ::) [] vec)
            val resFn = C.callFun1 (rf, argList)
          in
            C.toFun resFn
          end
      in
        V.Fixnum (ClosRt.makePic4Id (ar, resolveVec))
      end
      | _ => sigProg "%clos-make-pic4: expected 2 arguments"),
    ("%clos-invalidate-pic4", fn [pV] => (ClosRt.invalidatePic4Id (needInt ("%clos-invalidate-pic4", pV)); V.Nil)
                               | _ => sigProg "%clos-invalidate-pic4: expected 1 argument"),
    ("%clos-pic4-dispatch", fn (pV :: args) =>
      ClosRt.dispatchPic4Id (needInt ("%clos-pic4-dispatch", pV), Vector.fromList args)
      | [] => sigProg "%clos-pic4-dispatch: expected at least 1 argument"),

    (* ---- Condition hooks (M20) ---- *)
    ("$set-cond-hooks", fn [sfV, mfV] =>
      (case sfV of
         V.Nil => C.condSubtypeHook := C.defaultCondSubtype
       | _ =>
           let val sf = C.toFun sfV in
             C.condSubtypeHook := (fn (c, ts) => V.isTruthy (C.callFun2 (sf, c, ts)))
           end;
       case mfV of
         V.Nil => C.makeConditionHook := C.defaultMakeCond
       | _ =>
           let val mf = C.toFun mfV in
             C.makeConditionHook := (fn (ty, args) => C.callFun2 (mf, ty, V.smlToList args))
           end;
       V.Nil)
      | _ => sigProg "$set-cond-hooks: expected 2 arguments"),

    (* ---- Symbols & Packages (Chapter 10 & 11) ---- *)
    ("boundp", fn [symVal] =>
      let val cell = needSymCell ("boundp", symVal) in
        V.boolVal (Option.isSome (Sp.getSpecialVal cell))
      end
      | _ => sigProg "boundp: expected 1 argument"),
    ("symbol-value", fn [symVal] =>
      let val cell = needSymCell ("symbol-value", symVal) in
        case Sp.getSpecialVal cell of
          SOME v => v
        | NONE => sigUnboundVar symVal
      end
      | _ => sigProg "symbol-value: expected 1 argument"),
    ("constantp", fn args =>
      let
        val form =
          case args of
            [f] => f
          | [f, _] => f
          | _ => sigProg "constantp: expected 1 or 2 arguments"
      in
        V.boolVal (case form of
          V.Nil => true
        | V.Sym cell =>
            let val s = ClSym.cellSym cell in
              ClSym.isNil s orelse ClSym.isT s orelse ClSym.isKeyword s orelse ClSym.isConstant s
            end
        | V.Cons (ca, cd) =>
            (case (V.resolveSym (!ca), !cd) of
               (SOME hs, V.Cons (_, ref V.Nil)) =>
                 ClSym.homePkgId hs = SOME ClSym.clPkgId andalso ClSym.name hs = "QUOTE"
             | _ => false)
        | _ => true)
      end),
    ("find-package", fn [v] =>
      (case v of
         V.Pkg p => if Option.isSome (ClPackage.packageName p) then V.Pkg p else V.Nil
       | _ =>
           let
             val nm =
               case v of
                 V.Char cp => Utf8.implode [cp]
               | V.Arr a => if A.isString a then A.stringToUtf8 a
                          else sigType ("find-package: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
               | _ =>
                   (case V.resolveSym v of
                      SOME s => ClSym.name s
                    | NONE => sigType ("find-package: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)"))
           in
             case ClPackage.findPackage (V.pkgRegistry, nm) of
               SOME p => V.Pkg p
             | NONE => V.Nil
           end)
      | _ => sigProg "find-package: expected 1 argument"),
    ("list-all-packages", fn [] =>
      V.smlToList (List.map V.Pkg (ClPackage.listAllPackages V.pkgRegistry))
      | _ => sigProg "list-all-packages: expected 0 arguments"),
    ("package-name", fn [v] =>
      let
        val p =
          case v of
            V.Pkg p => p
          | _ =>
              let val nm =
                case v of
                  V.Char cp => Utf8.implode [cp]
                | V.Arr a => if A.isString a then A.stringToUtf8 a
                           else sigType ("package-name: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
                | _ => case V.resolveSym v of SOME s => ClSym.name s
                       | NONE => sigType ("package-name: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
              in
                case ClPackage.findPackage (V.pkgRegistry, nm) of
                  SOME pk => pk
                | NONE => sigPkg ("package-name: no such package", v)
              end
      in
        case ClPackage.packageName p of SOME s => V.makeString s | NONE => V.Nil
      end
      | _ => sigProg "package-name: expected 1 argument"),
    ("package-nicknames", fn [v] =>
      let
        val p =
          case v of
            V.Pkg p => p
          | _ =>
              let val nm =
                case v of
                  V.Char cp => Utf8.implode [cp]
                | V.Arr a => if A.isString a then A.stringToUtf8 a
                           else sigType ("package-nicknames: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
                | _ => case V.resolveSym v of SOME s => ClSym.name s
                       | NONE => sigType ("package-nicknames: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
              in
                case ClPackage.findPackage (V.pkgRegistry, nm) of
                  SOME pk => pk
                | NONE => sigPkg ("package-nicknames: no such package", v)
              end
      in
        V.smlToList (List.map V.makeString (ClPackage.packageNicknames p))
      end
      | _ => sigProg "package-nicknames: expected 1 argument"),
    ("package-use-list", fn [v] =>
      let
        val p =
          case v of
            V.Pkg pk => pk
          | _ =>
              let val nm =
                case v of
                  V.Char cp => Utf8.implode [cp]
                | V.Arr a => if A.isString a then A.stringToUtf8 a
                           else sigType ("package-use-list: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
                | _ => case V.resolveSym v of SOME s => ClSym.name s
                       | NONE => sigType ("package-use-list: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
              in
                case ClPackage.findPackage (V.pkgRegistry, nm) of
                  SOME pk => pk
                | NONE => sigPkg ("package-use-list: no such package", v)
              end
      in
        V.smlToList (List.map V.Pkg (ClPackage.packageUseList p handle ClPackage.PackageError {message, ...} => sigPkg (message, v)))
      end
      | _ => sigProg "package-use-list: expected 1 argument"),
    ("package-used-by-list", fn [v] =>
      let
        val p =
          case v of
            V.Pkg pk => pk
          | _ =>
              let val nm =
                case v of
                  V.Char cp => Utf8.implode [cp]
                | V.Arr a => if A.isString a then A.stringToUtf8 a
                           else sigType ("package-used-by-list: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
                | _ => case V.resolveSym v of SOME s => ClSym.name s
                       | NONE => sigType ("package-used-by-list: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
              in
                case ClPackage.findPackage (V.pkgRegistry, nm) of
                  SOME pk => pk
                | NONE => sigPkg ("package-used-by-list: no such package", v)
              end
      in
        V.smlToList (List.map V.Pkg (ClPackage.packageUsedByList p handle ClPackage.PackageError {message, ...} => sigPkg (message, v)))
      end
      | _ => sigProg "package-used-by-list: expected 1 argument"),
    ("package-shadowing-symbols", fn [v] =>
      let
        val p =
          case v of
            V.Pkg pk => pk
          | _ =>
              let val nm =
                case v of
                  V.Char cp => Utf8.implode [cp]
                | V.Arr a => if A.isString a then A.stringToUtf8 a
                           else sigType ("package-shadowing-symbols: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
                | _ => case V.resolveSym v of SOME s => ClSym.name s
                       | NONE => sigType ("package-shadowing-symbols: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
              in
                case ClPackage.findPackage (V.pkgRegistry, nm) of
                  SOME pk => pk
                | NONE => sigPkg ("package-shadowing-symbols: no such package", v)
              end
      in
        V.smlToList (List.map V.symToVal (ClPackage.packageShadowingSymbols p))
      end
      | _ => sigProg "package-shadowing-symbols: expected 1 argument"),
    ("rename-package", fn args =>
      let
        val (pkgV, newNameV, nicksV) =
          case args of
            [p, nn] => (p, nn, V.Nil)
          | [p, nn, nks] => (p, nn, nks)
          | _ => sigProg "rename-package: expected 2 or 3 arguments"
        fun resolveP pv =
          case pv of
            V.Pkg pk => pk
          | _ =>
              let val nm = case pv of V.Char cp => Utf8.implode [cp] | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("rename-package: expected package", pv, "PACKAGE")
                                    | _ => case V.resolveSym pv of SOME sy => ClSym.name sy | NONE => sigType ("rename-package: expected package", pv, "PACKAGE")
              in case ClPackage.findPackage (V.pkgRegistry, nm) of SOME pk => pk | NONE => sigPkg ("rename-package: no such package", pv) end
        fun strDes x =
          case x of
            V.Char cp => Utf8.implode [cp]
          | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("rename-package: expected string designator", x, "STRING-DESIGNATOR")
          | _ => case V.resolveSym x of SOME s => ClSym.name s | NONE => sigType ("rename-package: expected string designator", x, "STRING-DESIGNATOR")
        val p = resolveP pkgV
        val newName = strDes newNameV
        val newNicks = List.map strDes (needList ("rename-package", nicksV))
      in
        V.Pkg (ClPackage.renamePackage (V.pkgRegistry, p, newName, newNicks)
               handle ClPackage.PackageError {message, ...} => sigPkg (message, pkgV))
      end),
    ("find-all-symbols", fn [strV] =>
      let
        val nm =
          case strV of
            V.Char cp => Utf8.implode [cp]
          | V.Arr a => if A.isString a then A.stringToUtf8 a
                     else sigType ("find-all-symbols: expected string designator", strV, "STRING-DESIGNATOR")
          | _ => case V.resolveSym strV of SOME s => ClSym.name s
                 | NONE => sigType ("find-all-symbols: expected string designator", strV, "STRING-DESIGNATOR")
      in
        V.smlToList (List.map V.symToVal (ClPackage.findAllSymbols (V.pkgRegistry, nm)))
      end
      | _ => sigProg "find-all-symbols: expected 1 argument"),
    ("gentemp", fn args =>
      let
        val (prefix, pkgOpt) =
          case args of
            [] => ("T", NONE)
          | [pv] => (needStr ("gentemp", pv), NONE)
          | [pv, pkv] => (needStr ("gentemp", pv), SOME pkv)
          | _ => sigProg "gentemp: expected 0 to 2 arguments"
        val p =
          case pkgOpt of
            NONE =>
              (case V.internCl "*PACKAGE*" of
                 V.Sym cell => (case Sp.getSpecialVal cell of SOME (V.Pkg pk) => pk | _ => ClPackage.clUserPackage V.pkgRegistry)
               | _ => ClPackage.clUserPackage V.pkgRegistry)
          | SOME (V.Pkg pk) => pk
          | SOME pv =>
              let val nm = case pv of V.Char cp => Utf8.implode [cp] | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("gentemp: expected package", pv, "PACKAGE")
                                    | _ => case V.resolveSym pv of SOME sy => ClSym.name sy | NONE => sigType ("gentemp: expected package", pv, "PACKAGE")
              in case ClPackage.findPackage (V.pkgRegistry, nm) of SOME pk => pk | NONE => sigPkg ("gentemp: no such package", pv) end
      in
        V.symToVal (ClPackage.gentemp (V.pkgRegistry, prefix, p)
                    handle ClPackage.PackageError {message, ...} => sigPkg (message, V.Nil))
      end),
    ("readtablep", fn [V.Readtable _] => V.tVal | [_] => V.Nil | _ => sigProg "readtablep: expected 1 argument"),
    ("make-package", fn args =>
      (case args of
         [] => sigProg "make-package: expected at least 1 argument"
       | nmV :: kws =>
           let
             fun sigPkgCont (contMsg : string, msg : string, pkgV : V.cl_val) : unit =
               let
                 val cerrorSym = case V.internCl "CERROR" of V.Sym c => ClSym.cellSym c | _ => raise Fail "CERROR"
               in
                 if ClSym.fboundp (V.symRegistry, cerrorSym) then
                   let
                     val cerrorFn = ClSym.symbolFunction (V.symRegistry, cerrorSym)
                     val condVal =
                       let val mkSym = case V.internCl "MAKE-CONDITION" of V.Sym c => ClSym.cellSym c | _ => raise Fail "MC" in
                         if ClSym.fboundp (V.symRegistry, mkSym) then
                           ClControl.callVal (ClSym.symbolFunction (V.symRegistry, mkSym),
                             Vector.fromList [V.internCl "PACKAGE-ERROR", V.internKw "PACKAGE", pkgV])
                         else
                           ClControl.makeSimpleCondition ("PACKAGE-ERROR", msg, [("PACKAGE", pkgV)])
                       end
                   in
                     ignore (ClControl.callVal (cerrorFn, Vector.fromList [V.makeString contMsg, condVal]))
                   end
                 else
                   ignore (sigPkg (msg, pkgV))
               end
             fun strDes (who, v) =
               case v of
                 V.Char cp => Utf8.implode [cp]
               | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType (who ^ ": expected string designator", v, "STRING-DESIGNATOR")
               | _ => case V.resolveSym v of SOME s => ClSym.name s | NONE => sigType (who ^ ": expected string designator", v, "STRING-DESIGNATOR")
             fun resolveP (who, v) =
               case v of
                 V.Pkg pk => pk
               | _ =>
                   let val nm = strDes (who, v) in
                     case ClPackage.findPackage (V.pkgRegistry, nm) of
                       SOME pk => pk
                     | NONE => sigPkg (who ^ ": no such package: " ^ nm, v)
                   end
             val name = strDes ("make-package", nmV)
             val allowOther =
               let
                 fun scan [] = false
                   | scan [_] = sigProg "make-package: odd keyword arguments"
                   | scan (k :: v :: rest) =
                       case V.resolveSym k of
                         SOME s =>
                           if ClSym.isKeyword s andalso ClSym.name s = "ALLOW-OTHER-KEYS" then
                             V.isTruthy v
                           else scan rest
                       | NONE => scan rest
               in
                 scan kws
               end
             val nicks = ref []
             val nicksSet = ref false
             val uses = ref [ClPackage.clPackage V.pkgRegistry]
             val usesSet = ref false
             fun lp [] = ()
               | lp [_] = sigProg "make-package: odd keyword arguments"
               | lp (k :: v :: rest) =
                   let
                     val kwOpt =
                       case V.resolveSym k of
                         SOME s => if ClSym.isKeyword s then SOME (ClSym.name s) else NONE
                       | NONE => NONE
                   in
                     case kwOpt of
                       SOME "NICKNAMES" =>
                         (if not (!nicksSet) then
                            (nicks := List.map (fn x => strDes ("make-package", x)) (needList ("make-package", v));
                             nicksSet := true)
                          else ();
                          lp rest)
                     | SOME "USE" =>
                         (if not (!usesSet) then
                            (uses := List.map (fn x => resolveP ("make-package", x)) (needList ("make-package", v));
                             usesSet := true)
                          else ();
                          lp rest)
                     | SOME "ALLOW-OTHER-KEYS" => lp rest
                     | _ =>
                         if allowOther then lp rest
                         else sigProg "make-package: unrecognized keyword argument"
                   end
             val () = lp kws
             fun findConflict [] = NONE
               | findConflict (n :: rest) =
                   (case ClPackage.findPackage (V.pkgRegistry, n) of
                      SOME ex => SOME (n, ex)
                    | NONE => findConflict rest)
           in
             case findConflict (name :: !nicks) of
               SOME (cn, exPkg) =>
                 (sigPkgCont ("Use existing package", "package name or nickname already exists: " ^ cn, V.Pkg exPkg);
                  V.Pkg exPkg)
             | NONE =>
                 let
                   val pk = ClPackage.makePackage (V.pkgRegistry, {name = name, nicknames = !nicks, use = !uses})
                     handle ClPackage.PackageError {message, ...} => sigPkg (message, nmV)
                 in
                   V.Pkg pk
                 end
           end)),
    ("delete-package", fn [v] =>
      let
        fun sigPkgCont (contMsg : string, msg : string, pkgV : V.cl_val) : unit =
          let
            val cerrorSym = case V.internCl "CERROR" of V.Sym c => ClSym.cellSym c | _ => raise Fail "CERROR"
          in
            if ClSym.fboundp (V.symRegistry, cerrorSym) then
              let
                val cerrorFn = ClSym.symbolFunction (V.symRegistry, cerrorSym)
                val condVal =
                  let val mkSym = case V.internCl "MAKE-CONDITION" of V.Sym c => ClSym.cellSym c | _ => raise Fail "MC" in
                    if ClSym.fboundp (V.symRegistry, mkSym) then
                      ClControl.callVal (ClSym.symbolFunction (V.symRegistry, mkSym),
                        Vector.fromList [V.internCl "PACKAGE-ERROR", V.internKw "PACKAGE", pkgV])
                    else
                      ClControl.makeSimpleCondition ("PACKAGE-ERROR", msg, [("PACKAGE", pkgV)])
                  end
              in
                ignore (ClControl.callVal (cerrorFn, Vector.fromList [V.makeString contMsg, condVal]))
              end
            else
              ignore (sigPkg (msg, pkgV))
          end
        val pOpt =
          case v of
            V.Pkg pk => SOME pk
          | _ =>
              let val nm =
                case v of
                  V.Char cp => Utf8.implode [cp]
                | V.Arr a => if A.isString a then A.stringToUtf8 a
                           else sigType ("delete-package: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
                | _ => case V.resolveSym v of SOME s => ClSym.name s
                       | NONE => sigType ("delete-package: expected package designator", v, "(OR PACKAGE STRING SYMBOL CHARACTER)")
              in
                ClPackage.findPackage (V.pkgRegistry, nm)
              end
      in
        case pOpt of
          NONE =>
            (sigPkgCont ("Ignore deletion of nonexistent package", "delete-package: no such package", v);
             V.Nil)
        | SOME p =>
            if ClPackage.isDeleted p then V.Nil
            else if not (List.null (ClPackage.packageUsedByList p)) then
              (sigPkgCont ("Unuse and delete package", "delete-package: package is used by other packages", V.Pkg p);
               V.boolVal (ClPackage.deletePackageWith (V.pkgRegistry, fn _ => ClPackage.ContinueAction, p)
                 handle ClPackage.PackageError {message, ...} => sigPkg (message, v)))
            else
              V.boolVal (ClPackage.deletePackage (V.pkgRegistry, p)
                handle ClPackage.PackageError {message, ...} => sigPkg (message, v))
      end
      | _ => sigProg "delete-package: expected 1 argument"),
    ("find-symbol", fn args =>
      let
        val (strV, pkgOpt) =
          case args of
            [sv] => (sv, NONE)
          | [sv, pv] => (sv, SOME pv)
          | _ => sigProg "find-symbol: expected 1 or 2 arguments"
        val nameStr = needStr ("find-symbol", strV)
        val pkg =
          case pkgOpt of
            NONE =>
              (case V.internCl "*PACKAGE*" of
                 V.Sym cell =>
                   (case Sp.getSpecialVal cell of
                      SOME (V.Pkg p) => p
                    | _ => ClPackage.clUserPackage V.pkgRegistry)
               | _ => ClPackage.clUserPackage V.pkgRegistry)
          | SOME (V.Pkg p) => p
          | SOME pv =>
              let val nm =
                case pv of
                  V.Char cp => Utf8.implode [cp]
                | V.Arr a => if A.isString a then A.stringToUtf8 a
                           else sigType ("find-symbol: invalid package designator", pv, "(OR PACKAGE STRING SYMBOL CHARACTER)")
                | _ => case V.resolveSym pv of SOME s => ClSym.name s
                       | NONE => sigType ("find-symbol: invalid package designator", pv, "(OR PACKAGE STRING SYMBOL CHARACTER)")
              in
                case ClPackage.findPackage (V.pkgRegistry, nm) of
                  SOME p => p
                | NONE => sigPkg ("No package named " ^ nm, pv)
              end
        fun stToKw ClPackage.Internal = V.internKw "INTERNAL"
          | stToKw ClPackage.External = V.internKw "EXTERNAL"
          | stToKw ClPackage.Inherited = V.internKw "INHERITED"
      in
        case (ClPackage.findSymbol (nameStr, pkg)
              handle ClPackage.PackageError {message, ...} => sigPkg (message, strV)) of
          NONE => C.setValues2 (V.Nil, V.Nil)
        | SOME (sym, st) => C.setValues2 (V.symToVal sym, stToKw st)
      end),
    ("unintern", fn args =>
      let
        val (symV, pkgOpt) = case args of [s] => (s, NONE) | [s, p] => (s, SOME p) | _ => sigProg "unintern: expected 1 or 2 arguments"
        val s = case V.resolveSym symV of SOME sy => sy | NONE => sigType ("unintern: expected symbol", symV, "SYMBOL")
        val p =
          case pkgOpt of
            NONE =>
              (case V.internCl "*PACKAGE*" of
                 V.Sym cell => (case Sp.getSpecialVal cell of SOME (V.Pkg pk) => pk | _ => ClPackage.clUserPackage V.pkgRegistry)
               | _ => ClPackage.clUserPackage V.pkgRegistry)
          | SOME (V.Pkg pk) => pk
          | SOME pv =>
              let val nm =
                case pv of V.Char cp => Utf8.implode [cp] | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("unintern: expected package", pv, "PACKAGE")
                         | _ => case V.resolveSym pv of SOME sy => ClSym.name sy | NONE => sigType ("unintern: expected package", pv, "PACKAGE")
              in case ClPackage.findPackage (V.pkgRegistry, nm) of SOME pk => pk | NONE => sigPkg ("unintern: no such package", pv) end
      in
        V.boolVal (ClPackage.unintern (V.pkgRegistry, s, p)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, symV))
      end),
    ("export", fn args =>
      let
        val (symsV, pkgOpt) = case args of [s] => (s, NONE) | [s, p] => (s, SOME p) | _ => sigProg "export: expected 1 or 2 arguments"
        val syms =
          case symsV of
            V.Nil => []
          | V.Cons _ => List.map (fn x => case V.resolveSym x of SOME s => s | NONE => sigType ("export: expected symbol", x, "SYMBOL")) (needList ("export", symsV))
          | _ => [case V.resolveSym symsV of SOME s => s | NONE => sigType ("export: expected symbol or list", symsV, "(OR SYMBOL LIST)")]
        val p =
          case pkgOpt of
            NONE => (case V.internCl "*PACKAGE*" of V.Sym cell => (case Sp.getSpecialVal cell of SOME (V.Pkg pk) => pk | _ => ClPackage.clUserPackage V.pkgRegistry) | _ => ClPackage.clUserPackage V.pkgRegistry)
          | SOME (V.Pkg pk) => pk
          | SOME pv =>
              let val nm = case pv of V.Char cp => Utf8.implode [cp] | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("export: expected package", pv, "PACKAGE")
                                    | _ => case V.resolveSym pv of SOME sy => ClSym.name sy | NONE => sigType ("export: expected package", pv, "PACKAGE")
              in case ClPackage.findPackage (V.pkgRegistry, nm) of SOME pk => pk | NONE => sigPkg ("export: no such package", pv) end
      in
        ClPackage.export (V.pkgRegistry, syms, p)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, symsV);
        V.tVal
      end),
    ("unexport", fn args =>
      let
        val (symsV, pkgOpt) = case args of [s] => (s, NONE) | [s, p] => (s, SOME p) | _ => sigProg "unexport: expected 1 or 2 arguments"
        val syms =
          case symsV of
            V.Nil => []
          | V.Cons _ => List.map (fn x => case V.resolveSym x of SOME s => s | NONE => sigType ("unexport: expected symbol", x, "SYMBOL")) (needList ("unexport", symsV))
          | _ => [case V.resolveSym symsV of SOME s => s | NONE => sigType ("unexport: expected symbol or list", symsV, "(OR SYMBOL LIST)")]
        val p =
          case pkgOpt of
            NONE => (case V.internCl "*PACKAGE*" of V.Sym cell => (case Sp.getSpecialVal cell of SOME (V.Pkg pk) => pk | _ => ClPackage.clUserPackage V.pkgRegistry) | _ => ClPackage.clUserPackage V.pkgRegistry)
          | SOME (V.Pkg pk) => pk
          | SOME pv =>
              let val nm = case pv of V.Char cp => Utf8.implode [cp] | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("unexport: expected package", pv, "PACKAGE")
                                    | _ => case V.resolveSym pv of SOME sy => ClSym.name sy | NONE => sigType ("unexport: expected package", pv, "PACKAGE")
              in case ClPackage.findPackage (V.pkgRegistry, nm) of SOME pk => pk | NONE => sigPkg ("unexport: no such package", pv) end
      in
        ClPackage.unexport (syms, p)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, symsV);
        V.tVal
      end),
    ("import", fn args =>
      let
        val (symsV, pkgOpt) = case args of [s] => (s, NONE) | [s, p] => (s, SOME p) | _ => sigProg "import: expected 1 or 2 arguments"
        val syms =
          case symsV of
            V.Nil => []
          | V.Cons _ => List.map (fn x => case V.resolveSym x of SOME s => s | NONE => sigType ("import: expected symbol", x, "SYMBOL")) (needList ("import", symsV))
          | _ => [case V.resolveSym symsV of SOME s => s | NONE => sigType ("import: expected symbol or list", symsV, "(OR SYMBOL LIST)")]
        val p =
          case pkgOpt of
            NONE => (case V.internCl "*PACKAGE*" of V.Sym cell => (case Sp.getSpecialVal cell of SOME (V.Pkg pk) => pk | _ => ClPackage.clUserPackage V.pkgRegistry) | _ => ClPackage.clUserPackage V.pkgRegistry)
          | SOME (V.Pkg pk) => pk
          | SOME pv =>
              let val nm = case pv of V.Char cp => Utf8.implode [cp] | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("import: expected package", pv, "PACKAGE")
                                    | _ => case V.resolveSym pv of SOME sy => ClSym.name sy | NONE => sigType ("import: expected package", pv, "PACKAGE")
              in case ClPackage.findPackage (V.pkgRegistry, nm) of SOME pk => pk | NONE => sigPkg ("import: no such package", pv) end
      in
        (ClPackage.import (V.pkgRegistry, syms, p)
         handle ClPackage.PackageError {message, ...} =>
           let
             val cerrorSym = case V.internCl "CERROR" of V.Sym c => ClSym.cellSym c | _ => raise Fail "CERROR"
           in
             if ClSym.fboundp (V.symRegistry, cerrorSym) then
               let
                 val cerrorFn = ClSym.symbolFunction (V.symRegistry, cerrorSym)
                 val condVal =
                   let val mkSym = case V.internCl "MAKE-CONDITION" of V.Sym c => ClSym.cellSym c | _ => raise Fail "MC" in
                     if ClSym.fboundp (V.symRegistry, mkSym) then
                       ClControl.callVal (ClSym.symbolFunction (V.symRegistry, mkSym),
                         Vector.fromList [V.internCl "PACKAGE-ERROR", V.internKw "PACKAGE", V.Pkg p])
                     else
                       ClControl.makeSimpleCondition ("PACKAGE-ERROR", message, [("PACKAGE", V.Pkg p)])
                   end
               in
                 ignore (ClControl.callVal (cerrorFn, Vector.fromList [V.makeString "Shadowing-import conflicting symbols", condVal]));
                 ClPackage.shadowingImport (V.pkgRegistry, syms, p)
               end
             else
               ignore (sigPkg (message, symsV))
           end);
        V.tVal
      end),
    ("shadow", fn args =>
      let
        val (symsV, pkgOpt) = case args of [s] => (s, NONE) | [s, p] => (s, SOME p) | _ => sigProg "shadow: expected 1 or 2 arguments"
        fun strDes v =
          case v of V.Char cp => Utf8.implode [cp] | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("shadow: expected string designator", v, "STRING-DESIGNATOR")
                  | _ => case V.resolveSym v of SOME sy => ClSym.name sy | NONE => sigType ("shadow: expected string designator", v, "STRING-DESIGNATOR")
        val names =
          case symsV of
            V.Nil => []
          | V.Cons _ => List.map strDes (needList ("shadow", symsV))
          | _ => [strDes symsV]
        val p =
          case pkgOpt of
            NONE => (case V.internCl "*PACKAGE*" of V.Sym cell => (case Sp.getSpecialVal cell of SOME (V.Pkg pk) => pk | _ => ClPackage.clUserPackage V.pkgRegistry) | _ => ClPackage.clUserPackage V.pkgRegistry)
          | SOME (V.Pkg pk) => pk
          | SOME pv =>
              let val nm = strDes pv in
                case ClPackage.findPackage (V.pkgRegistry, nm) of SOME pk => pk | NONE => sigPkg ("shadow: no such package", pv)
              end
      in
        ClPackage.shadow (V.pkgRegistry, names, p)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, symsV);
        V.tVal
      end),
    ("shadowing-import", fn args =>
      let
        val (symsV, pkgOpt) = case args of [s] => (s, NONE) | [s, p] => (s, SOME p) | _ => sigProg "shadowing-import: expected 1 or 2 arguments"
        val syms =
          case symsV of
            V.Nil => []
          | V.Cons _ => List.map (fn x => case V.resolveSym x of SOME s => s | NONE => sigType ("shadowing-import: expected symbol", x, "SYMBOL")) (needList ("shadowing-import", symsV))
          | _ => [case V.resolveSym symsV of SOME s => s | NONE => sigType ("shadowing-import: expected symbol or list", symsV, "(OR SYMBOL LIST)")]
        val p =
          case pkgOpt of
            NONE => (case V.internCl "*PACKAGE*" of V.Sym cell => (case Sp.getSpecialVal cell of SOME (V.Pkg pk) => pk | _ => ClPackage.clUserPackage V.pkgRegistry) | _ => ClPackage.clUserPackage V.pkgRegistry)
          | SOME (V.Pkg pk) => pk
          | SOME pv =>
              let val nm = case pv of V.Char cp => Utf8.implode [cp] | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("shadowing-import: expected package", pv, "PACKAGE")
                                    | _ => case V.resolveSym pv of SOME sy => ClSym.name sy | NONE => sigType ("shadowing-import: expected package", pv, "PACKAGE")
              in case ClPackage.findPackage (V.pkgRegistry, nm) of SOME pk => pk | NONE => sigPkg ("shadowing-import: no such package", pv) end
      in
        ClPackage.shadowingImport (V.pkgRegistry, syms, p)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, symsV);
        V.tVal
      end),
    ("use-package", fn args =>
      let
        val (usesV, pkgOpt) = case args of [u] => (u, NONE) | [u, p] => (u, SOME p) | _ => sigProg "use-package: expected 1 or 2 arguments"
        fun resolveP pv =
          case pv of
            V.Pkg pk => pk
          | _ =>
              let val nm = case pv of V.Char cp => Utf8.implode [cp] | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("use-package: expected package", pv, "PACKAGE")
                                    | _ => case V.resolveSym pv of SOME sy => ClSym.name sy | NONE => sigType ("use-package: expected package", pv, "PACKAGE")
              in case ClPackage.findPackage (V.pkgRegistry, nm) of SOME pk => pk | NONE => sigPkg ("use-package: no such package", pv) end
        val uses = case usesV of V.Nil => [] | V.Cons _ => List.map resolveP (needList ("use-package", usesV)) | _ => [resolveP usesV]
        val p =
          case pkgOpt of
            NONE => (case V.internCl "*PACKAGE*" of V.Sym cell => (case Sp.getSpecialVal cell of SOME (V.Pkg pk) => pk | _ => ClPackage.clUserPackage V.pkgRegistry) | _ => ClPackage.clUserPackage V.pkgRegistry)
          | SOME pv => resolveP pv
      in
        ClPackage.usePackage (V.pkgRegistry, uses, p)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, usesV);
        V.tVal
      end),
    ("unuse-package", fn args =>
      let
        val (usesV, pkgOpt) = case args of [u] => (u, NONE) | [u, p] => (u, SOME p) | _ => sigProg "unuse-package: expected 1 or 2 arguments"
        fun resolveP pv =
          case pv of
            V.Pkg pk => pk
          | _ =>
              let val nm = case pv of V.Char cp => Utf8.implode [cp] | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("unuse-package: expected package", pv, "PACKAGE")
                                    | _ => case V.resolveSym pv of SOME sy => ClSym.name sy | NONE => sigType ("unuse-package: expected package", pv, "PACKAGE")
              in case ClPackage.findPackage (V.pkgRegistry, nm) of SOME pk => pk | NONE => sigPkg ("unuse-package: no such package", pv) end
        val uses = case usesV of V.Nil => [] | V.Cons _ => List.map resolveP (needList ("unuse-package", usesV)) | _ => [resolveP usesV]
        val p =
          case pkgOpt of
            NONE => (case V.internCl "*PACKAGE*" of V.Sym cell => (case Sp.getSpecialVal cell of SOME (V.Pkg pk) => pk | _ => ClPackage.clUserPackage V.pkgRegistry) | _ => ClPackage.clUserPackage V.pkgRegistry)
          | SOME pv => resolveP pv
      in
        ClPackage.unusePackage (uses, p)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, usesV);
        V.tVal
      end),
    ("$defpackage", fn [V.Arr a] =>
      let
        fun at i = A.aref (a, [i])
        val name = needStr ("$defpackage", at 0)
        val nicknames = List.map (fn x => needStr ("$defpackage", x)) (needList ("$defpackage", at 1))
        val doc = case at 2 of V.Nil => NONE | s => SOME (needStr ("$defpackage", s))
        val size = case at 3 of V.Nil => NONE | n => SOME (needInt ("$defpackage", n))
        val shadows = List.map (fn x => needStr ("$defpackage", x)) (needList ("$defpackage", at 4))
        fun unpackPairList v =
          List.map (fn pr =>
            case pr of
              V.Cons (ca, cd) => (needStr ("$defpackage", !ca), List.map (fn x => needStr ("$defpackage", x)) (needList ("$defpackage", !cd)))
            | _ => sigType ("$defpackage: expected pair", pr, "CONS"))
            (needList ("$defpackage", v))
        val shadowImports = unpackPairList (at 5)
        val uses =
          case V.resolveSym (at 6) of
            SOME s => if ClSym.isKeyword s andalso ClSym.name s = "UNSPECIFIED" then NONE
                      else SOME (List.map (fn x => needStr ("$defpackage", x)) (needList ("$defpackage", at 6)))
          | NONE => SOME (List.map (fn x => needStr ("$defpackage", x)) (needList ("$defpackage", at 6)))
        val imports = unpackPairList (at 7)
        val interns = List.map (fn x => needStr ("$defpackage", x)) (needList ("$defpackage", at 8))
        val exports = List.map (fn x => needStr ("$defpackage", x)) (needList ("$defpackage", at 9))
        val localNicks =
          List.map (fn pr =>
            case pr of
              V.Cons (ca, cd) => (needStr ("$defpackage", !ca), needStr ("$defpackage", !cd))
            | _ => sigType ("$defpackage: expected local-nickname pair", pr, "CONS"))
            (needList ("$defpackage", at 10))
        val _ = if not (List.null localNicks) then ClPackage.setPlnEnabled (V.pkgRegistry, true) else ()
        val spec : ClPackage.defpackage_spec = {
          name = name, nicknames = nicknames, documentation = doc, size = size,
          shadows = shadows, shadowingImportFrom = shadowImports, use = uses,
          importFrom = imports, interns = interns, exports = exports,
          localNicknames = localNicks
        }
        val _ =
          let
            fun sigPkgCont (contMsg : string, msg : string, pkgV : V.cl_val) : unit =
              let
                val cerrorSym = case V.internCl "CERROR" of V.Sym c => ClSym.cellSym c | _ => raise Fail "CERROR"
              in
                if ClSym.fboundp (V.symRegistry, cerrorSym) then
                  let
                    val cerrorFn = ClSym.symbolFunction (V.symRegistry, cerrorSym)
                    val condVal =
                      let val mkSym = case V.internCl "MAKE-CONDITION" of V.Sym c => ClSym.cellSym c | _ => raise Fail "MC" in
                        if ClSym.fboundp (V.symRegistry, mkSym) then
                          ClControl.callVal (ClSym.symbolFunction (V.symRegistry, mkSym),
                            Vector.fromList [V.internCl "PACKAGE-ERROR", V.internKw "PACKAGE", pkgV])
                        else
                          ClControl.makeSimpleCondition ("PACKAGE-ERROR", msg, [("PACKAGE", pkgV)])
                      end
                  in
                    ignore (ClControl.callVal (cerrorFn, Vector.fromList [V.makeString contMsg, condVal]))
                  end
                else
                  ignore (sigPkg (msg, pkgV))
              end
            fun checkImportPairs pairs =
              List.app (fn (fromPkgName, symNames) =>
                case ClPackage.findPackage (V.pkgRegistry, fromPkgName) of
                  NONE => ()
                | SOME fromPkg =>
                    List.app (fn sname =>
                      case ClPackage.findSymbol (sname, fromPkg) of
                        SOME _ => ()
                      | NONE =>
                          (sigPkgCont ("Intern symbol " ^ sname ^ " in package " ^ fromPkgName,
                                       "defpackage " ^ name ^ ": symbol " ^ sname ^ " not found in " ^ fromPkgName,
                                       V.Pkg fromPkg);
                           ignore (ClPackage.intern (V.pkgRegistry, sname, fromPkg))))
                      symNames) pairs
          in
            checkImportPairs shadowImports;
            checkImportPairs imports
          end
        val pk = ClPackage.defpackage (V.pkgRegistry, spec)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, at 0)
      in
        V.Pkg pk
      end
      | _ => sigProg "$defpackage: expected spec vector"),
    ("$in-package", fn [v] =>
      let
        val nm =
          case v of
            V.Pkg pk => Option.getOpt (ClPackage.packageName pk, "")
          | V.Char cp => Utf8.implode [cp]
          | V.Arr a => if A.isString a then A.stringToUtf8 a else sigType ("$in-package: expected package designator", v, "STRING-DESIGNATOR")
          | _ => case V.resolveSym v of SOME s => ClSym.name s | NONE => sigType ("$in-package: expected package designator", v, "STRING-DESIGNATOR")
      in
        case ClPackage.findPackage (V.pkgRegistry, nm) of
          SOME pk =>
            let val pkgSym = V.internCl "*PACKAGE*" in
              (case pkgSym of
                 V.Sym cell => ignore (Sp.setSpecialVal (cell, V.Pkg pk))
               | _ => ());
              V.Pkg pk
            end
        | NONE => sigPkg ("IN-PACKAGE: no such package " ^ nm, v)
      end
      | _ => sigProg "$in-package: expected 1 argument"),

    (* ---- %EVAL-* hooks (M10 / M25) ---- *)
    ("%eval-eval", fn [form] => (!C.evalHook) form | _ => sigProg "%eval-eval: expected 1 argument"),
    ("%eval-load", fn [V.Arr a] =>
      let val vec = Vector.tabulate (A.length a, fn i => A.aref (a, [i])) in
        (!C.loadHook) vec
      end
      | [x] => sigType ("%eval-load: expected vector", x, "VECTOR")
      | _ => sigProg "%eval-load: expected 1 argument"),
    ("%eval-compile", fn [V.Arr a] =>
      let val vec = Vector.tabulate (A.length a, fn i => A.aref (a, [i])) in
        (!C.compileHook) vec
      end
      | [x] => sigType ("%eval-compile: expected vector", x, "VECTOR")
      | _ => sigProg "%eval-compile: expected 1 argument"),
    ("%eval-compile-file", fn [V.Arr a] =>
      let
        val n = A.length a
        val vec =
          if n >= 2 then
            let val inPn = A.aref (a, [0]) val outPn = A.aref (a, [1]) in
              case outPn of
                V.Nil => Vector.fromList [inPn]
              | _ => Vector.fromList [inPn, V.internKw "OUTPUT-FILE", outPn]
            end
          else Vector.tabulate (n, fn i => A.aref (a, [i]))
      in
        (!C.compileFileHook) vec
      end
      | [x] => sigType ("%eval-compile-file: expected vector", x, "VECTOR")
      | _ => sigProg "%eval-compile-file: expected 1 argument"),

    (* ---- %ENV-* Environment & Time Primitives (M25) ---- *)
    ("%env-internal-run-time", fn [] =>
      let
        val {usr, sys} = Timer.checkCPUTimer (Timer.totalCPUTimer ())
        val us = LargeInt.+ (Time.toMicroseconds usr, Time.toMicroseconds sys)
      in
        V.intInfToVal us
      end
      | _ => sigProg "%env-internal-run-time: expected 0 arguments"),
    ("%env-local-tz", fn [utVal] =>
      let
        val utCl = needIntInf ("%env-local-tz", utVal)
        val unixEpochSec = IntInf.- (utCl, IntInf.fromInt 2208988800)
        val safeSec =
          if unixEpochSec < IntInf.fromInt 0 then LargeInt.fromInt 0
          else if unixEpochSec > IntInf.fromInt 4102444800 then LargeInt.fromInt 4102444800
          else LargeInt.fromLarge unixEpochSec
        val dstBool =
          (case Date.isDst (Date.fromTimeLocal (Time.fromSeconds safeSec)) of
             SOME true => true
           | _ => false)
          handle _ => false
        val offSec = LargeInt.toLarge (Time.toSeconds (Date.localOffset ()))
        val rawTz = Rational.make (offSec, IntInf.fromInt 3600)
        val stdTz = if dstBool then Rational.+ (rawTz, Rational.one) else rawTz
      in
        C.setValues2 (V.ratToVal stdTz, V.boolVal dstBool)
      end
      | _ => sigProg "%env-local-tz: expected 1 argument"),
    ("%env-sleep", fn [secV] =>
      let
        val us : LargeInt.int =
          case V.valToIntInf secV of
            SOME z =>
              if z <= 0 then LargeInt.fromInt 0
              else LargeInt.fromLarge (IntInf.* (z, IntInf.fromInt 1000000))
          | NONE =>
              (case V.valToReal secV of
                 SOME r =>
                   let
                     val f =
                       case r of
                         V.Fix z => Real.fromInt z
                       | V.Big z => Real.fromLargeInt z
                       | V.Ratio q => Rational.toReal q
                       | V.SingleFloat x => x
                       | V.DoubleFloat x => x
                   in
                     if f <= 0.0 then LargeInt.fromInt 0
                     else Real.toLargeInt IEEEReal.TO_NEAREST (f * 1000000.0)
                   end
               | NONE => sigType ("%env-sleep: expected non-negative real", secV, "(REAL 0 *)"))
      in
        if us > LargeInt.fromInt 0 then ignore (Posix.Process.sleep (Time.fromMicroseconds us)) else ();
        V.Nil
      end
      | _ => sigProg "%env-sleep: expected 1 argument"),
    ("%env-consing-bytes", fn [] => V.intInfToVal (IntInf.fromInt (#bytes (Runtime.stats ())))
                             | _ => sigProg "%env-consing-bytes: expected 0 arguments"),
    ("%env-room-stats", fn [] =>
      let val st = Runtime.stats () in
        V.smlToList [
          V.internKw "BYTES", V.intInfToVal (IntInf.fromInt (#bytes st)),
          V.internKw "LIVE", V.intInfToVal (IntInf.fromInt (#live st)),
          V.internKw "HEAP-SIZE", V.intInfToVal (IntInf.fromInt (#heapSize st)),
          V.internKw "OBJECTS", V.intInfToVal (IntInf.fromInt (#objects st)),
          V.internKw "COLLECTIONS", V.intInfToVal (IntInf.fromInt (#collections st))
        ]
      end
      | _ => sigProg "%env-room-stats: expected 0 arguments"),
    ("%env-impl-version", fn [] => V.makeString "0.1.0" | _ => sigProg "%env-impl-version: expected 0 arguments"),
    ("%env-machine-type", fn [] =>
      let val u = Posix.ProcEnv.uname () handle _ => [] in
        case List.find (fn (k, _) => k = "machine") u of
          SOME (_, v) => V.makeString v | NONE => V.makeString "x86_64"
      end | _ => sigProg "%env-machine-type: expected 0 arguments"),
    ("%env-machine-version", fn [] =>
      let val u = Posix.ProcEnv.uname () handle _ => [] in
        case List.find (fn (k, _) => k = "machine") u of
          SOME (_, v) => V.makeString v | NONE => V.makeString "x86_64"
      end | _ => sigProg "%env-machine-version: expected 0 arguments"),
    ("%env-machine-instance", fn [] =>
      let val u = Posix.ProcEnv.uname () handle _ => [] in
        case List.find (fn (k, _) => k = "nodename") u of
          SOME (_, v) => V.makeString v | NONE => V.makeString "localhost"
      end | _ => sigProg "%env-machine-instance: expected 0 arguments"),
    ("%env-software-type", fn [] =>
      let val u = Posix.ProcEnv.uname () handle _ => [] in
        case List.find (fn (k, _) => k = "sysname") u of
          SOME (_, v) => V.makeString v | NONE => V.makeString "Linux"
      end | _ => sigProg "%env-software-type: expected 0 arguments"),
    ("%env-software-version", fn [] =>
      let val u = Posix.ProcEnv.uname () handle _ => [] in
        case List.find (fn (k, _) => k = "release") u of
          SOME (_, v) => V.makeString v | NONE => V.makeString "POSIX"
      end | _ => sigProg "%env-software-version: expected 0 arguments"),
    ("%env-short-site-name", fn [] =>
      let val u = Posix.ProcEnv.uname () handle _ => [] in
        case List.find (fn (k, _) => k = "nodename") u of
          SOME (_, v) => V.makeString v | NONE => V.makeString "localhost"
      end | _ => sigProg "%env-short-site-name: expected 0 arguments"),
    ("%env-long-site-name", fn [] =>
      let val u = Posix.ProcEnv.uname () handle _ => [] in
        case List.find (fn (k, _) => k = "nodename") u of
          SOME (_, v) => V.makeString v | NONE => V.makeString "localhost"
      end | _ => sigProg "%env-long-site-name: expected 0 arguments"),
    ("%env-package-symbols", fn [pkgV, extOnlyV] =>
      let
        val p =
          case pkgV of
            V.Pkg pk => pk
          | _ => sigType ("%env-package-symbols: expected package", pkgV, "PACKAGE")
        val syms =
          if V.isTruthy extOnlyV then
            ClPackage.externalSymbols p
          else
            List.map #1 (ClPackage.presentSymbols p) @ ClPackage.inheritedSymbols p
      in
        V.smlToList (List.map V.symToVal syms)
      end
      | _ => sigProg "%env-package-symbols: expected 2 arguments"),
    ("%env-disassemble", fn [v] => V.makeString ("; disassembly for " ^ Strm.formatSimple v ^ "\n")
                          | _ => sigProg "%env-disassemble: expected 1 argument"),
    ("%env-ed", fn _ => V.Nil),

    (* ---- Unicode Character Predicates & Case-Insensitive Comparisons (Chapter 13) ---- *)
    ("alpha-char-p", fn [v] =>
      let val c = needChar ("alpha-char-p", v) in
        V.boolVal (CodePoint.major (CodePoint.category c) = CodePoint.Letter)
      end | _ => sigProg "alpha-char-p: expected 1 argument"),
    ("upper-case-p", fn [v] =>
      V.boolVal (isUpperCharCode (needChar ("upper-case-p", v)))
      | _ => sigProg "upper-case-p: expected 1 argument"),
    ("lower-case-p", fn [v] =>
      V.boolVal (isLowerCharCode (needChar ("lower-case-p", v)))
      | _ => sigProg "lower-case-p: expected 1 argument"),
    ("both-case-p", fn [v] =>
      let val c = needChar ("both-case-p", v) in
        V.boolVal (isUpperCharCode c orelse isLowerCharCode c)
      end | _ => sigProg "both-case-p: expected 1 argument"),
    ("graphic-char-p", fn [v] =>
      V.boolVal (isGraphicCharCode (needChar ("graphic-char-p", v)))
      | _ => sigProg "graphic-char-p: expected 1 argument"),
    ("alphanumericp", fn [v] =>
      let val c = needChar ("alphanumericp", v) in
        V.boolVal (CodePoint.major (CodePoint.category c) = CodePoint.Letter orelse (c >= 48 andalso c <= 57))
      end | _ => sigProg "alphanumericp: expected 1 argument"),
    ("standard-char-p", fn [v] =>
      let val c = needChar ("standard-char-p", v) in
        V.boolVal (c = 10 orelse (c >= 32 andalso c <= 126))
      end | _ => sigProg "standard-char-p: expected 1 argument"),
    ("char-int", fn [v] => V.Fixnum (needChar ("char-int", v))
                   | _ => sigProg "char-int: expected 1 argument"),
    ("char/=", fn (c0 :: rest) =>
      let
        val cs = List.map (fn x => needChar ("char/=", x)) (c0 :: rest)
        fun allDiff [] = true
          | allDiff (x :: xs) = List.all (fn y => x <> y) xs andalso allDiff xs
      in V.boolVal (allDiff cs) end
      | [] => sigProg "char/=: expected at least 1 argument"),
    ("char-equal", fn (c0 :: rest) =>
      let
        val ks = List.map (fn x => clCharUpcase (needChar ("char-equal", x))) (c0 :: rest)
        val k0 = hd ks
      in
        V.boolVal (List.all (fn k => k = k0) (tl ks))
      end | [] => sigProg "char-equal: expected at least 1 argument"),
    ("char-not-equal", fn (c0 :: rest) =>
      let
        val ks = List.map (fn x => clCharUpcase (needChar ("char-not-equal", x))) (c0 :: rest)
        fun allDiff [] = true
          | allDiff (x :: xs) = List.all (fn y => x <> y) xs andalso allDiff xs
      in V.boolVal (allDiff ks) end
      | [] => sigProg "char-not-equal: expected at least 1 argument"),
    ("char-lessp", fn (c0 :: rest) =>
      let
        val ks = List.map (fn x => clCharUpcase (needChar ("char-lessp", x))) (c0 :: rest)
        fun lp (_, []) = true
          | lp (prev, nxt :: xs) = prev < nxt andalso lp (nxt, xs)
      in V.boolVal (lp (hd ks, tl ks)) end
      | [] => sigProg "char-lessp: expected at least 1 argument"),
    ("char-greaterp", fn (c0 :: rest) =>
      let
        val ks = List.map (fn x => clCharUpcase (needChar ("char-greaterp", x))) (c0 :: rest)
        fun lp (_, []) = true
          | lp (prev, nxt :: xs) = prev > nxt andalso lp (nxt, xs)
      in V.boolVal (lp (hd ks, tl ks)) end
      | [] => sigProg "char-greaterp: expected at least 1 argument"),
    ("char-not-greaterp", fn (c0 :: rest) =>
      let
        val ks = List.map (fn x => clCharUpcase (needChar ("char-not-greaterp", x))) (c0 :: rest)
        fun lp (_, []) = true
          | lp (prev, nxt :: xs) = prev <= nxt andalso lp (nxt, xs)
      in V.boolVal (lp (hd ks, tl ks)) end
      | [] => sigProg "char-not-greaterp: expected at least 1 argument"),
    ("char-not-lessp", fn (c0 :: rest) =>
      let
        val ks = List.map (fn x => clCharUpcase (needChar ("char-not-lessp", x))) (c0 :: rest)
        fun lp (_, []) = true
          | lp (prev, nxt :: xs) = prev >= nxt andalso lp (nxt, xs)
      in V.boolVal (lp (hd ks, tl ks)) end
      | [] => sigProg "char-not-lessp: expected at least 1 argument"),

    (* ---- Package-Local Nicknames (M27B) ---- *)
    ("%pln-local-nicknames", fn [V.Pkg p] =>
      (ClPackage.setPlnEnabled (V.pkgRegistry, true);
       V.smlToList (List.map (fn (nick, target) => V.cons (V.makeString nick, V.Pkg target))
         (ClPackage.packageLocalNicknames (V.pkgRegistry, p)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, V.Pkg p))))
      | [x] => sigType ("%pln-local-nicknames: expected package", x, "PACKAGE")
      | _ => sigProg "%pln-local-nicknames: expected 1 argument"),
    ("%pln-locally-nicknamed-by-list", fn [V.Pkg target] =>
      (ClPackage.setPlnEnabled (V.pkgRegistry, true);
       V.smlToList (List.map V.Pkg
         (ClPackage.packageLocallyNicknamedByList (V.pkgRegistry, target)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, V.Pkg target))))
      | [x] => sigType ("%pln-locally-nicknamed-by-list: expected package", x, "PACKAGE")
      | _ => sigProg "%pln-locally-nicknamed-by-list: expected 1 argument"),
    ("%pln-add-local-nickname", fn [nickV, V.Pkg target, V.Pkg inPkg] =>
      let val nick = needStr ("%pln-add-local-nickname", nickV) in
        ClPackage.setPlnEnabled (V.pkgRegistry, true);
        ClPackage.addPackageLocalNickname (V.pkgRegistry, nick, target, inPkg)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, V.Pkg inPkg);
        V.Pkg inPkg
      end
      | _ => sigProg "%pln-add-local-nickname: expected (nick, target-pkg, in-pkg)"),
    ("%pln-remove-local-nickname", fn [nickV, V.Pkg inPkg] =>
      let val nick = needStr ("%pln-remove-local-nickname", nickV) in
        ClPackage.setPlnEnabled (V.pkgRegistry, true);
        V.boolVal (ClPackage.removePackageLocalNickname (V.pkgRegistry, nick, inPkg)
          handle ClPackage.PackageError {message, ...} => sigPkg (message, V.Pkg inPkg))
      end
      | _ => sigProg "%pln-remove-local-nickname: expected (nick, in-pkg)"),

    (* ---- OS, Environment & Subprocess Primitives (M27B) ---- *)
    ("%os-getenv", fn [kV] =>
      (case osGetenv (needStr ("%os-getenv", kV)) of
         SOME v => V.makeString v
       | NONE => V.Nil)
      | _ => sigProg "%os-getenv: expected 1 argument"),
    ("%os-setenv", fn [kV, vV, owV] =>
      V.makeString (osSetenv (needStr ("%os-setenv", kV), needStr ("%os-setenv", vV), V.isTruthy owV))
      | _ => sigProg "%os-setenv: expected 3 arguments"),
    ("%os-unsetenv", fn [kV] => V.boolVal (osUnsetenv (needStr ("%os-unsetenv", kV)))
                      | _ => sigProg "%os-unsetenv: expected 1 argument"),
    ("%os-environ", fn [] => V.smlToList (List.map V.makeString (osEffectiveEnviron ()))
                     | _ => sigProg "%os-environ: expected 0 arguments"),
    ("%os-argv", fn [] => V.smlToList (List.map V.makeString (CommandLine.arguments ()))
                  | _ => sigProg "%os-argv: expected 0 arguments"),
    ("%os-exit", fn [codeV, abortV] =>
      let
        val rawCode = needInt ("%os-exit", codeV)
        val code = Int.mod (rawCode, 256)
        val abortP = V.isTruthy abortV
      in
        if abortP then Posix.Process.exit (Word8.fromInt code)
        else (
          Strm.finishOutput (Strm.currentStandardOutput ());
          Strm.finishOutput (Strm.currentErrorOutput ());
          TextIO.flushOut TextIO.stdOut;
          TextIO.flushOut TextIO.stdErr;
          if code = 0 then OS.Process.exit OS.Process.success
          else Posix.Process.exit (Word8.fromInt code)
        )
      end
      | _ => sigProg "%os-exit: expected 2 arguments"),
    ("%os-getcwd", fn [] =>
      (V.makeString (OS.FileSys.getDir ())
       handle OS.SysErr (msg, _) => sigFile ("%os-getcwd: " ^ msg, "."))
      | _ => sigProg "%os-getcwd: expected 0 arguments"),
    ("%os-chdir", fn [dirV] =>
      let val dir = needStr ("%os-chdir", dirV) in
        (OS.FileSys.chDir dir; V.makeString dir)
        handle OS.SysErr (msg, _) => sigFile ("%os-chdir: " ^ msg, dir)
      end
      | _ => sigProg "%os-chdir: expected 1 argument"),
    ("%os-stat", fn [pathV, followV] =>
      let
        val path = needStr ("%os-stat", pathV)
        val follow = V.isTruthy followV
        val stOpt =
          (SOME (if follow then Posix.FileSys.stat path else Posix.FileSys.lstat path))
          handle OS.SysErr _ => NONE
      in
        case stOpt of
          NONE => V.Nil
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
              val sz = Position.toLarge (Posix.FileSys.ST.size st)
              val modeInt = SysWord.toLargeInt (Posix.FileSys.S.toWord (Posix.FileSys.ST.mode st))
              val mtimeSec = Time.toSeconds (Posix.FileSys.ST.mtime st)
              val atimeSec = Time.toSeconds (Posix.FileSys.ST.atime st)
              val ctimeSec = Time.toSeconds (Posix.FileSys.ST.ctime st)
            in
              V.smlToList [
                V.internKw "KIND", V.internKw kindKw,
                V.internKw "SIZE", V.intInfToVal sz,
                V.internKw "MODE", V.intInfToVal modeInt,
                V.internKw "MTIME", V.intInfToVal mtimeSec,
                V.internKw "ATIME", V.intInfToVal atimeSec,
                V.internKw "CTIME", V.intInfToVal ctimeSec
              ]
            end
      end
      | _ => sigProg "%os-stat: expected 2 arguments"),
    ("%os-mkdir", fn [pathV, modeV] =>
      let
        val path = needStr ("%os-mkdir", pathV)
        val mode = needInt ("%os-mkdir", modeV)
      in
        (Posix.FileSys.mkdir (path, Posix.FileSys.S.fromWord (SysWord.fromInt mode)); V.tVal)
        handle OS.SysErr (msg, _) => sigFile ("%os-mkdir: " ^ msg, path)
      end
      | _ => sigProg "%os-mkdir: expected 2 arguments"),
    ("%os-rmdir", fn [pathV] =>
      let val path = needStr ("%os-rmdir", pathV) in
        (OS.FileSys.rmDir path; V.tVal)
        handle OS.SysErr (msg, _) => sigFile ("%os-rmdir: " ^ msg, path)
      end
      | _ => sigProg "%os-rmdir: expected 1 argument"),
    ("%os-waitpid", fn [pidV, nonblockV] =>
      let
        val pid = needInt ("%os-waitpid", pidV)
        val nonblock = V.isTruthy nonblockV
      in
        if nonblock then
          (case Subprocess.poll (SOME pid) of
             SOME ended => V.Fixnum (decodeExitStatus (#status ended))
           | NONE => V.Nil)
          handle OS.SysErr (msg, _) => sigProg ("%os-waitpid: " ^ msg)
        else
          let val ended = Subprocess.wait (SOME pid)
              handle OS.SysErr (msg, _) => sigProg ("%os-waitpid: " ^ msg)
          in V.Fixnum (decodeExitStatus (#status ended)) end
      end
      | _ => sigProg "%os-waitpid: expected 2 arguments"),
    ("%os-kill", fn [pidV, sigV] =>
      let
        val pid = needInt ("%os-kill", pidV)
        val sigNum = needInt ("%os-kill", sigV)
      in
        (Posix.Process.kill (Posix.Process.K_PROC (Posix.Process.wordToPid (SysWord.fromInt pid)),
                             Posix.Signal.fromWord (SysWord.fromInt sigNum));
         V.tVal)
        handle OS.SysErr (msg, _) => sigProg ("%os-kill: " ^ msg)
      end
      | _ => sigProg "%os-kill: expected 2 arguments"),
    ("%os-run-program", fn [progV, argsV, envSpecV, dirSpecV, searchV, inSpecV, outSpecV, errSpecV, waitV] =>
      (let
        val prog = needStr ("%os-run-program", progV)
        val args = List.map (fn a => needStr ("%os-run-program", a)) (needList ("%os-run-program", argsV))
        val search = V.isTruthy searchV
        val waitP = V.isTruthy waitV
        val dirOpt = case dirSpecV of V.Nil => NONE | d => SOME (needStr ("%os-run-program", d))
        val envOpt =
          case envSpecV of
            V.Nil => SOME []
          | V.Cons _ => SOME (List.map (fn e => needStr ("%os-run-program", e)) (needList ("%os-run-program", envSpecV)))
          | _ =>
              if List.null (!osEnvOverlay) then NONE
              else SOME (osEffectiveEnviron ())
        fun writeTempInput (s : string) : string =
          let
            val tmp = OS.FileSys.tmpName ()
            val outs = TextIO.openOut tmp
          in
            (TextIO.output (outs, s); TextIO.closeOut outs; tmp)
            handle e => (TextIO.closeOut outs handle _ => (); OS.FileSys.remove tmp handle _ => (); raise e)
          end
        fun readTempOutput (p : string) : string =
          let val ins = TextIO.openIn p in
            (TextIO.inputAll ins before TextIO.closeIn ins)
            handle e => (TextIO.closeIn ins handle _ => (); raise e)
          end
        fun fileTuplePath (v : V.cl_val) : string option =
          case v of
            V.Cons (ca, cd) =>
              (case (V.resolveSym (!ca), !cd) of
                 (SOME s, V.Cons (cb, _)) =>
                   if ClSym.name s = "FILE" then SOME (needStr ("%os-run-program", !cb))
                   else NONE
               | _ => NONE)
          | _ => NONE
        fun isKw (v : V.cl_val, nm : string) : bool =
          case V.resolveSym v of
            SOME s => ClSym.isKeyword s andalso ClSym.name s = nm
          | NONE => false
        val rwMode = Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr, Posix.FileSys.S.irgrp, Posix.FileSys.S.iroth]
        val openFds : Posix.IO.file_desc list ref = ref []
        val tmpFiles : string list ref = ref []
        fun trackFd fd = (openFds := fd :: !openFds; SysWord.toInt (Posix.FileSys.fdToWord fd))
        fun cleanupFds () = (List.app (fn fd => (Posix.IO.close fd handle _ => ())) (!openFds); openFds := [])
        fun cleanupTmps () = (List.app (fn p => (OS.FileSys.remove p handle _ => ())) (!tmpFiles); tmpFiles := [])
        val inFdOpt =
          case inSpecV of
            V.Nil => SOME (trackFd (Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])))
          | _ =>
              if (case V.resolveSym inSpecV of SOME s => ClSym.isT s | NONE => false) then NONE
              else
                case fileTuplePath inSpecV of
                  SOME p => SOME (trackFd (Posix.FileSys.openf (p, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])))
                | NONE =>
                    let
                      val s = needStr ("%os-run-program", inSpecV)
                      val tmp = writeTempInput s
                      val () = tmpFiles := tmp :: !tmpFiles
                    in
                      SOME (trackFd (Posix.FileSys.openf (tmp, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])))
                    end
        val outCapPath : string option ref = ref NONE
        val outFdOpt =
          case outSpecV of
            V.Nil => SOME (trackFd (Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [])))
          | _ =>
              if (case V.resolveSym outSpecV of SOME s => ClSym.isT s | NONE => false) then NONE
              else if isKw (outSpecV, "STRING") then
                if waitP then
                  let
                    val tmp = OS.FileSys.tmpName ()
                    val () = tmpFiles := tmp :: !tmpFiles
                    val () = outCapPath := SOME tmp
                    val fd = Posix.FileSys.createf (tmp, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], rwMode)
                  in
                    SOME (trackFd fd)
                  end
                else SOME (trackFd (Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [])))
              else
                case fileTuplePath outSpecV of
                  SOME p => SOME (trackFd (Posix.FileSys.createf (p, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], rwMode)))
                | NONE => NONE
        val errCapPath : string option ref = ref NONE
        val errFdOpt =
          case errSpecV of
            V.Nil => SOME (trackFd (Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [])))
          | _ =>
              if (case V.resolveSym errSpecV of SOME s => ClSym.isT s | NONE => false) then NONE
              else if isKw (errSpecV, "OUTPUT") then outFdOpt
              else if isKw (errSpecV, "STRING") then
                if waitP then
                  let
                    val tmp = OS.FileSys.tmpName ()
                    val () = tmpFiles := tmp :: !tmpFiles
                    val () = errCapPath := SOME tmp
                    val fd = Posix.FileSys.createf (tmp, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], rwMode)
                  in
                    SOME (trackFd fd)
                  end
                else SOME (trackFd (Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [])))
              else
                case fileTuplePath errSpecV of
                  SOME p => SOME (trackFd (Posix.FileSys.createf (p, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], rwMode)))
                | NONE => NONE
        val pid =
          (Subprocess.spawn {
            program = prog,
            args = prog :: args,
            env = envOpt,
            search = search,
            dir = dirOpt,
            stdin = inFdOpt,
            stdout = outFdOpt,
            stderr = errFdOpt,
            group = false,
            limits = Subprocess.unlimited
          } handle e => (cleanupFds (); cleanupTmps (); raise e))
        val () = cleanupFds ()
      in
        if waitP then
          let
            val ended = Subprocess.wait (SOME pid)
              handle e => (cleanupTmps (); raise e)
            val outVal = case !outCapPath of SOME p => V.makeString (readTempOutput p) | NONE => V.Nil
            val errVal = case !errCapPath of SOME p => V.makeString (readTempOutput p) | NONE => V.Nil
            val codeVal = V.Fixnum (decodeExitStatus (#status ended))
            val () = cleanupTmps ()
          in
            V.smlToList [outVal, errVal, codeVal]
          end
        else
          (cleanupTmps ();
           V.smlToList [V.Fixnum pid])
      end
      handle OS.SysErr (msg, _) => sigProg ("%os-run-program: " ^ msg))
      | _ => sigProg "%os-run-program: expected 9 arguments"),
    ("%register-subsys", fn [V.Fixnum id, fnVal] => (registerSubsys (id, fnVal); V.Nil)
                          | _ => sigProg "%register-subsys: expected fixnum id and function"),
    ("%ensure-subsys", fn [V.Fixnum id] => (ensureSubsys id; V.Nil)
                        | _ => sigProg "%ensure-subsys: expected fixnum id")
  ]

  fun ensurePrimMaps () : (V.cl_val list -> V.cl_val) StringMap.map * (string * (V.cl_val list -> V.cl_val)) StringMap.map =
    case (!primMapRef, !upperPrimMapRef) of
      (SOME pm, SOME um) => (pm, um)
    | _ =>
        let
          val plist = buildPrimList ()
          val (pm, um) =
            List.foldl (fn ((k, f), (pm, um)) =>
              let
                val pm' = StringMap.insert (pm, k, f)
                val um' =
                  if String.isPrefix "$" k then um
                  else StringMap.insert (um, String.map Char.toUpper k, (k, f))
              in
                (pm', um')
              end) (StringMap.empty, StringMap.empty) plist
        in
          primMapRef := SOME pm;
          upperPrimMapRef := SOME um;
          (pm, um)
        end

  fun callPrimImpl (name : string, args : V.cl_val list) : V.cl_val =
    let
      val (pm, _) = ensurePrimMaps ()
    in
      case StringMap.find (pm, name) of
        SOME f => f args
      | NONE => sigProg ("Unknown runtime primitive: " ^ name)
    end

  val () = callPrimRef := callPrimImpl

  fun hasPrim (name : string) : bool =
    let
      val (pm, _) = ensurePrimMaps ()
    in
      Option.isSome (StringMap.find (pm, name))
    end

  fun primNames () : string list =
    let
      val (pm, _) = ensurePrimMaps ()
    in
      List.map #1 (StringMap.toList pm)
    end

  fun lazyFunCheck (s : ClSym.sym) : bool =
    if ensureSubsysForSym s then
      ClSym.fboundp (V.symRegistry, s)
    else if ClSym.homePkgId s = SOME ClSym.clPkgId then
      let
        val (_, um) = ensurePrimMaps ()
      in
        Option.isSome (StringMap.find (um, ClSym.name s))
      end
    else false

  fun lazyFunLookup (s : ClSym.sym) : V.cl_val option =
    let
      val didInit = ensureSubsysForSym s
    in
      if didInit andalso ClSym.fboundp (V.symRegistry, s) then
        SOME (ClSym.symbolFunction (V.symRegistry, s))
      else if ClSym.homePkgId s = SOME ClSym.clPkgId then
        let
          val (_, um) = ensurePrimMaps ()
        in
          case StringMap.find (um, ClSym.name s) of
            SOME (_, f) =>
              SOME (V.Fun (V.FunN (fn args => f (Vector.foldr op:: [] args))))
          | NONE => NONE
        end
      else NONE
    end

  val () =
    ClSym.setLazyFunHooks (V.symRegistry, {
      check = lazyFunCheck,
      lookup = lazyFunLookup,
      beforeUnbind = fn s => ignore (ensureSubsysForSym s)
    })
end
